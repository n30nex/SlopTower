extends RefCounted
## Underground coordinates are separate from tower bay IDs. A positive depth
## d is drawn on board row -d. Each dug row occupies [left[d], right[d]).
const DEPTHS := 3
const WEST := -24
const EAST := 24
const OPEN_ROW_COST := 150
const DAILY_TILE := 2
const CLEAR_COST := 150
const PASSAGE := "Access passage"
const GARAGE := "Parking garage"
const PLATFORM := "Transit platform"
const TOOLS := ["Excavate",PASSAGE,GARAGE,PLATFORM,"Clear basement"]
const WIDTH := {PASSAGE:1,GARAGE:4,PLATFORM:5}
const BUILD_COST := {PASSAGE:800,GARAGE:3200,PLATFORM:4800}
const DAILY_COST := {PASSAGE:20,GARAGE:60,PLATFORM:90}

var left := PackedInt32Array([0,0,0,0])
var right := PackedInt32Array([0,0,0,0])
var facilities: Array[Dictionary] = []

func clear():
	left.fill(0)
	right.fill(0)
	facilities.clear()

static func excavation_price(depth: int) -> int:
	return 150+50*depth

static func address(depth: int, column: int) -> int:
	return 1+(depth-1)*(EAST-WEST)+column-WEST

func deepest() -> int:
	for d in range(DEPTHS,0,-1):
		if left[d] < right[d]: return d
	return 0

func covers(depth: int, a: int, b: int) -> bool:
	return depth >= 1 and depth <= DEPTHS and left[depth] <= a and a < b and b <= right[depth]

func facility(id: int) -> Dictionary:
	for item: Dictionary in facilities:
		if item.id == id: return item
	return {}

func facility_at(depth: int, column: int) -> Dictionary:
	for item: Dictionary in facilities:
		if item.depth == depth and item.column <= column and column < item.column+item.width: return item
	return {}

func add_facility(kind: String, depth: int, column: int, opened: bool):
	var id := address(depth,column)
	var index := 0
	while index < facilities.size() and facilities[index].id < id: index += 1
	facilities.insert(index,{"id":id,"kind":kind,"depth":depth,"column":column,"width":WIDTH[kind],"open":opened})

func nearest_passage(depth: int, column: int) -> Dictionary:
	var nearest := {}
	var distance := EAST-WEST+1
	for item: Dictionary in facilities:
		if item.depth != depth or item.kind != PASSAGE or not item.open: continue
		var walk := absi(column-int(item.column))
		if walk < distance:
			nearest = item
			distance = walk
	return nearest

func connected(depth: int) -> bool:
	if depth < 1 or depth > DEPTHS: return false
	for d in range(1,depth+1):
		if nearest_passage(d,0).is_empty(): return false
	return true

func serving(kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in facilities:
		if item.kind == kind and item.open and connected(item.depth): result.append(item)
	return result

func route(id: int) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	var item := facility(id)
	if item.is_empty() or not item.open: return points
	var col := int(item.column)+int(item.width)/2
	points.append(Vector2i(col,-int(item.depth)))
	for d in range(int(item.depth),0,-1):
		var door := nearest_passage(d,col)
		if door.is_empty():
			points.clear()
			return points
		col = door.column
		var landing := Vector2i(col,-d)
		if points.back() != landing: points.append(landing)
		points.append(Vector2i(col,1-d))
	return points

func daily_upkeep() -> int:
	var cost := 0
	for d in range(1,DEPTHS+1): cost += (right[d]-left[d])*DAILY_TILE
	for item: Dictionary in facilities: cost += int(DAILY_COST[item.kind])
	return cost

func plan_excavation(h, q: Dictionary, depth: int) -> String:
	var a: int = q.left
	var b: int = q.right
	var supported: bool = h.layout.covers(0,a,b) if depth==1 else covers(depth-1,a,b)
	if not supported:
		return "Excavate beneath built street frontage." if depth==1 else "Excavate the full span on B%d first." % (depth-1)
	if left[depth] == right[depth]:
		q.excavation_tiles = b-a
		q.opening_cost = OPEN_ROW_COST
	else:
		if b < left[depth] or a > right[depth]: return "Join the excavated deck at either edge."
		q.excavation_tiles = maxi(0,left[depth]-a)+maxi(0,b-right[depth])
	q.excavation_cost = excavation_price(depth)*int(q.excavation_tiles)+int(q.opening_cost)
	q.daily_change = int(q.excavation_tiles)*DAILY_TILE
	return ""

func footprint_error(h, kind: String, depth: int, a: int, b: int) -> String:
	for item: Dictionary in facilities:
		if item.depth == depth and item.column < b and a < item.column+item.width:
			return "A %s occupies part of the footprint." % str(item.kind).to_lower()
		if kind != PASSAGE and item.depth == depth+1 and item.kind == PASSAGE and a <= item.column and item.column < b:
			return "Keep the upper passage landing clear."
	if kind == PASSAGE:
		if depth == 1:
			if a < h.layout.lobby_column or b > h.layout.lobby_column+h.layout.width(0):
				return "Connect the B1 passage directly beneath the street lobby."
		else:
			var upper := facility_at(depth-1,a)
			if not upper.is_empty() and upper.kind != PASSAGE: return "The upper passage landing needs clear floor space."
	return ""

func quote(h, tool: String, start: Vector2i, end: Vector2i) -> Dictionary:
	var depth := -start.y
	var a := mini(start.x,end.x)
	var b := maxi(start.x,end.x)+1
	var count := 1
	if tool == PASSAGE or tool == "Clear basement":
		a = start.x
		b = a+1
	elif WIDTH.has(tool):
		var w: int = WIDTH[tool]
		count = 1+absi(end.x-start.x)/w
		a = start.x if end.x >= start.x else start.x-(count-1)*w
		b = a+count*w
	var q := {"tool":tool,"floor":start.y,"top":start.y,"left":a,"right":b,"count":count,
		"depth":depth,"unit":-1,"action":"","cost":0,"ok":false,"reason":"",
		"excavation_tiles":0,"opening_cost":0,"excavation_cost":0,"facility_cost":0,"daily_change":0}
	if tool not in TOOLS: return reject(q,"Choose a basement tool.")
	if h.phase != -1: return reject(q,"Construction reopens at dawn.")
	if not h.layout.street_ready(h): return reject(q,"Place the street lobby first.")
	if depth < 1 or depth > DEPTHS: return reject(q,"Choose a basement level from B1 to B%d." % DEPTHS)
	if start.y != end.y: return reject(q,"Work on one basement level per stroke.")
	if a < WEST or b > EAST: return reject(q,"Outside the site boundary.")
	if tool == "Clear basement":
		if not covers(depth,a,b): return reject(q,"Choose a facility or an exposed basement edge.")
		var item := facility_at(depth,a)
		if item.is_empty():
			if a != left[depth] and b != right[depth]: return reject(q,"Backfill the excavated floor from its outer edge.")
			if covers(depth+1,a,b): return reject(q,"This tile supports the basement below.")
			q.daily_change = -DAILY_TILE
		else:
			q.unit = item.id
			q.left = item.column
			q.right = item.column+item.width
			q.daily_change = -int(DAILY_COST[item.kind])
		q.action = "remove"
		q.cost = CLEAR_COST
	elif tool == PASSAGE and start == end and facility_at(depth,a).get("kind") == PASSAGE:
		var passage := facility_at(depth,a)
		q.unit = passage.id
		q.action = "close" if passage.open else "open"
	else:
		var reason := plan_excavation(h,q,depth)
		if not reason.is_empty(): return reject(q,reason)
		if tool == "Excavate":
			if q.excavation_tiles == 0: return reject(q,"This deck has already been excavated.")
			q.action = "excavate"
		else:
			reason = footprint_error(h,tool,depth,a,b)
			if not reason.is_empty(): return reject(q,reason)
			q.action = "build"
			q.unit = address(depth,start.x)
			q.facility_cost = int(BUILD_COST[tool])*count
			q.daily_change += int(DAILY_COST[tool])*count
		q.cost = int(q.excavation_cost)+int(q.facility_cost)
	if q.cost > 0 and not h.can_afford(q.cost): return reject(q,"Insufficient funds for this placement.")
	q.ok = true
	return q

func reject(q: Dictionary, reason: String) -> Dictionary:
	q.reason = reason
	return q

func apply(h, tool: String, start: Vector2i, end: Vector2i) -> Dictionary:
	var q := quote(h,tool,start,end)
	if not q.ok: return q
	if q.cost > 0 and not h.purchase(q.cost):
		q.ok = false
		return reject(q,"The construction purchase could not be completed.")
	var d: int = q.depth
	var a: int = q.left
	var b: int = q.right
	match q.action:
		"open","close":
			var passage := facility(q.unit)
			passage.open = q.action == "open"
		"remove":
			if q.unit >= 0:
				facilities.erase(facility(q.unit))
				h.concourse.forget_facility(q.unit)
			else:
				if left[d] == a: left[d] += 1
				else: right[d] -= 1
				if left[d] == right[d]:
					left[d] = 0
					right[d] = 0
		_:
			if q.excavation_tiles > 0:
				if left[d] == right[d]:
					left[d] = a
					right[d] = b
				else:
					left[d] = mini(a,left[d])
					right[d] = maxi(b,right[d])
			if q.action == "build":
				for col in range(a,b,WIDTH[tool]): add_facility(tool,d,col,true)
	return q

func snapshot() -> Dictionary:
	var decks := []
	for d in range(1,deepest()+1): decks.append([left[d],right[d]])
	if decks.is_empty(): return {}
	var rows := []
	for item: Dictionary in facilities: rows.append([item.depth,item.column,item.kind,item.open])
	return {"decks":decks,"facilities":rows}

static func integer(value, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and floorf(float(value))==float(value) and value >= low and value <= high

func restore(h, value) -> bool:
	var staged = get_script().new()
	if not staged.read_state(h,value): return false
	left = staged.left
	right = staged.right
	facilities = staged.facilities
	return true

func read_state(h, value) -> bool:
	if not value is Dictionary: return false
	if value.is_empty(): return true
	if not h.layout.street_ready(h): return false
	var decks = value.get("decks")
	var rows = value.get("facilities")
	if not decks is Array or decks.is_empty() or decks.size()>DEPTHS: return false
	if not rows is Array or rows.size()>decks.size()*(EAST-WEST): return false
	for index: int in decks.size():
		var row = decks[index]
		if not row is Array or row.size()!=2 or not integer(row[0],WEST,EAST-1) or not integer(row[1],int(row[0])+1,EAST): return false
		var d := index+1
		left[d] = int(row[0])
		right[d] = int(row[1])
		if d==1:
			if not h.layout.covers(0,left[d],right[d]): return false
		elif not covers(d-1,left[d],right[d]): return false
	for row in rows:
		if not row is Array or row.size()!=4 or not integer(row[0],1,decks.size()) or not integer(row[1],WEST,EAST-1): return false
		if not row[2] is String or not WIDTH.has(row[2]) or not row[3] is bool: return false
		var d := int(row[0])
		var col := int(row[1])
		var kind: String = row[2]
		var end := col+int(WIDTH[kind])
		if not row[3] and kind != PASSAGE: return false
		if not covers(d,col,end) or not footprint_error(h,kind,d,col,end).is_empty(): return false
		add_facility(kind,d,col,row[3])
	return true
