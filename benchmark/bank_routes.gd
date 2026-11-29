extends RefCounted
## Passing a stop on the same car costs no dwell. Within a run of floors
## served by exactly the same banks, a transfer can slide to either end
## without making a route longer: vertical cost is linear on either side.
## Keep run endpoints, offer direct rides and connect the actual origin and
## destination to both ends. Riders share lazy reverse shortest-path trees.
const SCALE := 60
const INFINITE_COST := 0x3fffffff
enum { PUBLIC, STAFF_ONLY }

class Frontier:
	var entries: Array[Vector2i] = [] # (cost in sixtieths of a second, platform)

	func before(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x or (a.x == b.x and a.y < b.y)

	func push(item: Vector2i):
		var index := entries.size()
		entries.append(item)
		while index > 0:
			var parent := (index-1)/2
			if not before(item,entries[parent]): break
			entries[index] = entries[parent]
			index = parent
		entries[index] = item

	func pop() -> Vector2i:
		var head := entries[0]
		var tail: Vector2i = entries.pop_back()
		var index := 0
		while index*2+1 < entries.size():
			var child := index*2+1
			if child+1 < entries.size() and before(entries[child+1],entries[child]):
				child += 1
			if not before(entries[child],tail): break
			entries[index] = entries[child]
			index = child
		if not entries.is_empty(): entries[index] = tail
		return head

class RouteTree:
	var destination: int
	var costs := PackedInt32Array()
	var first_change := PackedInt32Array()
	var settled := PackedByteArray()
	var frontier := Frontier.new()

	func _init(target: int, nodes: int):
		destination = target
		costs.resize(nodes)
		costs.fill(INFINITE_COST)
		first_change.resize(nodes)
		first_change.fill(-1)
		settled.resize(nodes)

	func relax(node: int, cost: int, change: int):
		if cost >= costs[node]: return
		costs[node] = cost
		first_change[node] = change
		frontier.push(Vector2i(cost,node))

var levels: int
var up := PackedInt32Array()
var down := PackedInt32Array()
var lower_gate := PackedInt32Array()
var upper_gate := PackedInt32Array()
var banks_at_floor: Array[Array] = []
var bank_x := PackedFloat32Array()
var speed := PackedInt32Array()
var transfer_cost: Array[PackedInt32Array] = []
var trees := {}

func _init(floors: int, stops: Array, positions: PackedFloat32Array, speeds: PackedInt32Array, door_seconds: int):
	levels = floors
	bank_x = positions
	speed = speeds
	up.resize(levels*stops.size())
	down.resize(up.size())
	up.fill(-1)
	down.fill(-1)
	lower_gate = down.duplicate()
	upper_gate = up.duplicate()
	for f in levels: banks_at_floor.append([])
	for bank in stops.size():
		for f in levels:
			if stops[bank][f]: banks_at_floor[f].append(bank)
	var endpoint := PackedByteArray()
	endpoint.resize(levels)
	for f in levels:
		endpoint[f] = int(f==0 or f==levels-1 or banks_at_floor[f] != banks_at_floor[f-1] or banks_at_floor[f] != banks_at_floor[f+1])
	for bank in stops.size():
		var previous := -1
		for f in levels:
			if not stops[bank][f]: continue
			var node := bank*levels+f
			if endpoint[f]:
				if previous >= 0:
					up[previous] = node
					down[node] = previous
				previous = node
			lower_gate[node] = previous
		var next := -1
		for f in range(levels-1,-1,-1):
			if not stops[bank][f]: continue
			var node := bank*levels+f
			if endpoint[f]: next = node
			upper_gate[node] = next
		var costs := PackedInt32Array()
		for other in stops.size():
			costs.append((crossing(bank_x[bank],bank_x[other])+2*door_seconds)*SCALE)
		transfer_cost.append(costs)

static func crossing(first_x: float, second_x: float) -> int:
	return maxi(4,ceili(absf(first_x-second_x)/1.5))

static func approach_seconds(room_x: float, shaft_x: float, base_walk: int) -> int:
	return base_walk if is_nan(room_x) else maxi(base_walk,ceili(absf(room_x-shaft_x)/1.5))

func tree_for(target: int) -> RouteTree:
	if not trees.has(target):
		var tree := RouteTree.new(target,up.size())
		for gate: int in [lower_gate[target],upper_gate[target]]:
			if gate >= 0: tree.relax(gate,ride_cost(target,gate),-1)
		trees[target] = tree
	return trees[target]

func ride_cost(source: int, target: int) -> int:
	return ceili(float(absi(source-target)*SCALE)/speed[source/levels])

func reach(tree: RouteTree, source: int):
	while not tree.settled[source] and not tree.frontier.entries.is_empty():
		var edge := tree.frontier.pop()
		var node := edge.y
		if tree.settled[node]: continue
		tree.settled[node] = 1
		var bank := node/levels
		var f := node%levels
		for adjacent: int in [up[node],down[node]]:
			if adjacent >= 0:
				tree.relax(adjacent,edge.x+ride_cost(node,adjacent),tree.first_change[node])
		# A rider can walk from any arrival bank straight to their destination.
		# A forced last transfer would be a spurious boarding with no ride.
		if f == tree.destination%levels: continue
		for other: int in banks_at_floor[f]:
			if other != bank:
				tree.relax(other*levels+f,edge.x+transfer_cost[other][bank],node)

func find(from: int, to: int, source_x: float, dest_x: float, base_walk: int, boarding_delay: Callable) -> Array[Vector2i]:
	var legs: Array[Vector2i] = []
	var best := INF
	var start_node := -1
	var chosen: RouteTree
	# At busy times a direct car can beat the structurally fastest transfer.
	# Compare its real pickup estimate even when the reverse tree changes shafts.
	for first: int in banks_at_floor[from]:
		if not banks_at_floor[to].has(first): continue
		var cost := float(absi(to-from))/speed[first]
		cost += approach_seconds(source_x,bank_x[first],base_walk)+approach_seconds(dest_x,bank_x[first],base_walk)
		cost += float(boarding_delay.call(first,from,to))
		if cost < best:
			best = cost
			legs.assign([Vector2i(first,to)])
	for last: int in banks_at_floor[to]:
		var exit_walk := approach_seconds(dest_x,bank_x[last],base_walk)
		var tree := tree_for(last*levels+to)
		for first: int in banks_at_floor[from]:
			var source := first*levels+from
			var access_walk := approach_seconds(source_x,bank_x[first],base_walk)+exit_walk
			var previous_gate := -1
			for gate: int in [lower_gate[source],upper_gate[source]]:
				if gate<0 or gate==previous_gate: continue
				previous_gate = gate
				reach(tree,gate)
				if not tree.settled[gate]: continue
				var change := tree.first_change[gate]
				if change < 0 or change%levels == from: continue
				var cost: float = float(ride_cost(source,gate)+tree.costs[gate])/SCALE + access_walk
				if cost >= best: continue
				cost += float(boarding_delay.call(first,from,change%levels))
				if cost < best:
					best = cost
					start_node = gate
					chosen = tree
	# The tree already compressed every run of adjacent stops into one ride.
	if start_node >= 0: legs.clear()
	while start_node >= 0:
		var next := chosen.first_change[start_node]
		legs.append(Vector2i(start_node/levels,to if next < 0 else next%levels))
		start_node = next
	return legs
