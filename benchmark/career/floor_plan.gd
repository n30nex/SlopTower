extends RefCounted
## Half-open frontage intervals on a street-aligned grid. The two original
## bay IDs per storey stay stable in shared saves and traveler itineraries.
const LEVELS = preload("res://career/growth.gd").MAX_LEVELS
const Basement = preload("res://career/substructure.gd")
const WEST := -24
const EAST := 24
const TILE := 4.75
const ORIGINAL := LEVELS * 2
const SLOTS := ORIGINAL + (EAST - WEST) * LEVELS
const DEFAULT_COLUMN := -100
const FLOOR_COST := 150
const NEW_STOREY := 100
const LOBBY_COST := 1000
const STARTER_LOBBY_TILES := 4
const SHAFT_COST := 1600
const STOP_COST := 250
const CLEAR_COST := 150
const WIDTH := {"Office":4, "Apartment":3, "Condo":4, "Café":2, "Hotel":2, "Shop":3, "Music Hall":6}

var left := PackedInt32Array()
var right := PackedInt32Array()
var widths := {}
var extra_units: Array[Array] = []
var lobby_column := -4
var lift_installed := true
var lift_column := DEFAULT_COLUMN
var lift_top := 2
var express_column := DEFAULT_COLUMN
var stair_columns := PackedInt32Array()
var escalator_columns := PackedInt32Array()

func _init():
	left.resize(LEVELS)
	right.resize(LEVELS)
	left.fill(-4)
	right.fill(4)
	stair_columns.resize(LEVELS)
	escalator_columns.resize(LEVELS)
	stair_columns.fill(DEFAULT_COLUMN)
	escalator_columns.fill(DEFAULT_COLUMN)
	for f in LEVELS: extra_units.append([])

static func floor_of(unit: int) -> int:
	return unit / 2 if unit < ORIGINAL else (unit - ORIGINAL) % LEVELS

func column_of(unit: int) -> int:
	if unit == 0: return lobby_column
	if unit < ORIGINAL: return -4 if unit % 2 == 0 else 0
	return WEST + (unit - ORIGINAL) / LEVELS

func anchor(f: int, col: int) -> int:
	if f == 0 and col == lobby_column: return 0
	if col == -4 and f > 0: return f * 2
	if col == 0: return f * 2 + 1
	return ORIGINAL + (col - WEST) * LEVELS + f

func units_on(f: int) -> Array:
	return [f*2, f*2+1] + extra_units[f]

func width(unit: int) -> int:
	return widths.get(unit,4)

func remember(unit: int, tiles: int):
	if tiles != 4: widths[unit] = tiles
	else: widths.erase(unit)
	if unit >= ORIGINAL:
		var row := extra_units[floor_of(unit)]
		if not row.has(unit): row.insert(row.bsearch(unit),unit)

func forget(unit: int):
	widths.erase(unit)
	if unit >= ORIGINAL: extra_units[floor_of(unit)].erase(unit)

func covers(f: int, a: int, b: int) -> bool:
	return f >= 0 and f < LEVELS and left[f] <= a and a < b and b <= right[f]

func room_at(h, f: int, col: int) -> int:
	return room_in(h,f,col,col+1)

func room_in(h, f: int, a: int, b: int) -> int:
	for unit: int in units_on(f):
		if h.rooms[unit] == "Empty": continue
		var start := column_of(unit)
		if a < start + width(unit) and start < b: return unit
	return -1

func available(h, f: int, a: int, b: int) -> bool:
	return covers(f,a,b) and room_in(h,f,a,b)<0 and not transport_in_room(h,f,a,b)

func transport_in_room(h, f: int, a: int, b: int) -> bool:
	if f >= h.floors_built: return false
	if lift_installed and f <= lift_top:
		if lift_column == DEFAULT_COLUMN:
			# The starter tower's shared core lies on the seam between its original bays.
			if a < 0 and b > 0: return true
		elif a <= lift_column and lift_column < b: return true
	if h.transport.built() and f <= h.transport.express_stops.rfind(true):
		if express_column == DEFAULT_COLUMN and lift_column == DEFAULT_COLUMN:
			if a < 0 and b > 0: return true
		else:
			var col := floori(express_x()/TILE)
			if a <= col and col < b: return true
	for bank: Dictionary in h.transport.extra_banks:
		if bank.bottom <= f and f <= bank.top and a <= bank.column and bank.column < b: return true
	for link: int in [f-1,f]:
		if link < 0 or link >= h.floors_built-1: continue
		# The original shared landings fit behind existing bays. Placed flights reserve their lot.
		if h.stairs[link] and a <= stair_columns[link] and stair_columns[link] < b: return true
		if h.transport.escalator_links[link] and a <= escalator_columns[link] and escalator_columns[link] < b: return true
	return false

func select_at(h, f: int, col: int) -> int:
	if not covers(f,col,col+1): return -1
	var room := room_at(h,f,col)
	if room >= 0: return room
	# Keep the quick-build inspector for intact four-tile starter bays.
	var start := -4 if col < 0 else 0
	if col >= start and col < start+4 and available(h,f,start,start+4):
		return anchor(f,start)
	return anchor(f,col)

func center(unit: int, tiles := -1) -> float:
	return (column_of(unit) + 0.5 * (width(unit) if tiles < 0 else tiles)) * TILE

func sections(h, f: int) -> Array[Vector3i]:
	# Each visible section is (first tile, width, tenant ID or -1).
	var tenants := {}
	for unit: int in units_on(f):
		if h.rooms[unit] != "Empty": tenants[column_of(unit)] = unit
	var result: Array[Vector3i] = []
	var col := left[f]
	while col < right[f]:
		var unit: int = tenants.get(col,-1)
		var tiles := 1
		if unit >= 0: tiles = width(unit)
		else:
			while tiles < 4 and col+tiles < right[f] and not tenants.has(col+tiles): tiles += 1
		result.append(Vector3i(col,tiles,unit))
		col += tiles
	return result

func address(unit: int) -> String:
	var f := floor_of(unit)
	if unit < ORIGINAL and column_of(unit) in [-4,0]:
		return "%02d%s" % [f+1,"A" if unit%2 == 0 else "B"]
	return "%02d · lot %d" % [f+1,column_of(unit)-WEST+1]

static func world_x(col: int) -> float:
	return (col + 0.5) * TILE

func lift_x() -> float:
	return 0.0 if lift_column == DEFAULT_COLUMN else world_x(lift_column)

func express_x() -> float:
	return lift_x()+2.48 if express_column == DEFAULT_COLUMN else world_x(express_column)

func main_shaft_in(h, col: int, first_floor: int) -> bool:
	# Both original banks run upward from the street, including closed stops.
	if lift_installed and floori(lift_x()/TILE) == col and first_floor <= lift_top: return true
	return h.transport.built() and floori(express_x()/TILE) == col and first_floor <= h.transport.express_stops.rfind(true)

func stair_x(link: int) -> float:
	return -16.38 if stair_columns[link] == DEFAULT_COLUMN else world_x(stair_columns[link])

func escalator_x(link: int) -> float:
	return 16.15 if escalator_columns[link] == DEFAULT_COLUMN else world_x(escalator_columns[link])

func street_ready(h) -> bool:
	return h.rooms[0] == "Lobby"

func blank(h):
	h.substructure.clear()
	h.concourse.clear_history()
	for unit: int in h.venues.programs.halls.keys(): h.venues.forget(h,unit)
	h.condos.deeds.clear()
	h.maintenance = h.Maintenance.new()
	h.rooms.fill("Empty")
	h.occupancy.fill(0)
	h.floors_built = 1
	h.stops.fill(false)
	h.stops[0] = true
	h.transport.extra_banks.clear()
	left[0] = 0
	right[0] = 0
	lift_installed = false
	lift_top = 0

func deck_cost(a: int, b: int, new_storey: bool) -> int:
	return (b-a)*FLOOR_COST + (NEW_STOREY if new_storey else 0)

func quote_deck(h, q: Dictionary) -> String:
	var f: int = q.floor
	var a: int = q.left
	var b: int = q.right
	if f > h.floors_built or (f > 0 and not covers(f-1,a,b)):
		return "Build a supporting floor directly below these tiles."
	if f == h.floors_built:
		q.deck_tiles = b-a
		q.storey_cost = NEW_STOREY
	else:
		if b < left[f] or a > right[f]: return "Join the existing floor at either edge."
		q.deck_tiles = maxi(0,left[f]-a) + maxi(0,b-right[f])
	q.deck_cost = deck_cost(0,q.deck_tiles,f == h.floors_built)
	return ""

func extend_deck(h, f: int, a: int, b: int):
	if f == h.floors_built:
		left[f] = a
		right[f] = b
		h.floors_built += 1
	else:
		left[f] = mini(left[f],a)
		right[f] = maxi(right[f],b)

static func live_tool(tool: String) -> bool:
	return tool in ["Floor","Stairs","Shaft"] or WIDTH.has(tool)

func quote(h, tool: String, start: Vector2i, end: Vector2i) -> Dictionary:
	if tool in Basement.TOOLS: return h.substructure.quote(h,tool,start,end)
	var f := start.y
	var a := mini(start.x,end.x)
	var b := maxi(start.x,end.x)+1
	var q := {"tool":tool,"floor":f,"top":f,"left":a,"right":b,"cost":0,"ok":false,"reason":"","count":1,
		"tenant_cost":0,"deck_tiles":0,"deck_cost":0,"storey_cost":0}
	if tool == "Lobby" and not street_ready(h) and start == end and a >= WEST and a < EAST:
		a = mini(a,EAST-STARTER_LOBBY_TILES)
		b = a+STARTER_LOBBY_TILES
		q.left = a
		q.right = b
	elif tool in WIDTH:
		var w: int = WIDTH[tool]
		var count := 1 + absi(end.x-start.x)/w
		a = start.x if end.x >= start.x else start.x-(count-1)*w
		b = a+count*w
		q.merge({"left":a,"right":b,"count":count},true)
	if tool in ["Shaft","Express","Lift bank","Stairs","Escalators","Remove","Remove link"]:
		a = start.x
		b = a+1
		q.left = a
		q.right = b
	if tool in ["Shaft","Express","Lift bank"]:
		q.floor = mini(f,end.y)
		q.top = maxi(f,end.y)
	if h.phase >= 0:
		if not live_tool(tool): return reject(q,"Schedule this work at dawn.")
		if tool=="Shaft" and (start!=end or not lift_installed or f<=0 or f>lift_top or h.stops[f]):
			return reject(q,"Select a closed landing on the existing local shaft. Other lift work reopens at dawn.")
		if tool=="Stairs" and (start!=end or f>=h.service_floor_count):
			return reject(q,"Choose a stair landing on two floors that were open this morning.")
	if a < WEST or b > EAST: return reject(q,"Outside the site boundary.")
	if q.floor < 0: return reject(q,"Build at street level or above.")
	if q.top >= h.floor_limit(): return reject(q,"Your permit covers %d floors." % h.floor_limit())
	if tool != "Lobby" and not street_ready(h): return reject(q,"Place the street lobby first.")
	match tool:
		"Lobby":
			if f != 0: return reject(q,"The entrance belongs at street level.")
			if street_ready(h):
				var old_end := lobby_column + width(0)
				if a > old_end or b < lobby_column: return reject(q,"Join the new lobby tiles to the existing entrance.")
				var added := maxi(0,lobby_column-a)+maxi(0,b-old_end)
				if added == 0: return reject(q,"The street lobby already covers these tiles.")
				for col in range(a,b):
					if room_at(h,0,col)>0: return reject(q,"A tenant occupies part of this lobby extension.")
				q.lobby_cost = added*100
				q.deck_tiles = maxi(0,left[0]-a)+maxi(0,b-right[0])
			else:
				q.lobby_cost = LOBBY_COST
				q.deck_tiles = b-a
			q.deck_cost = q.deck_tiles*FLOOR_COST
			q.cost = q.lobby_cost+q.deck_cost
		"Floor":
			var reason := quote_deck(h,q)
			if not reason.is_empty(): return reject(q,reason)
			if q.deck_tiles == 0: return reject(q,"Floor already built here.")
			q.cost = q.deck_cost
		"Shaft":
			if q.top >= h.floors_built: return reject(q,"Build floors before extending the lift.")
			if not lift_installed and q.floor != 0: return reject(q,"Start the first lift at street level.")
			if not lift_installed and h.transport.built() and a == floori(express_x()/TILE): return reject(q,"The express shaft occupies this column.")
			if h.transport.extra_blocks(a,q.floor,q.top): return reject(q,"An independent lift bank occupies part of this run.")
			if lift_installed:
				var shaft_col := 0 if lift_column == DEFAULT_COLUMN else lift_column
				if a != shaft_col: return reject(q,"Extend the local shaft in lot %d." % (shaft_col-WEST+1))
				if q.floor > lift_top+1: return reject(q,"Connect the run to the existing shaft.")
			for level in range(q.floor,q.top+1):
				if not covers(level,a,b): return reject(q,"The shaft needs floor space on every level.")
				if not h.stops[level]: q.cost += STOP_COST
			if not lift_installed: q.cost += SHAFT_COST
			elif start == end and f <= lift_top:
				if f == 0: return reject(q,"The street lift stop stays open.")
				q["stop_action"] = "close" if h.stops[f] else "open"
			elif q.cost == 0 and q.top <= lift_top: return reject(q,"These floors already have lift stops.")
		"Express":
			if q.top <= 0 or q.top >= h.floors_built: return reject(q,"Connect the express lift to a built upper floor.")
			if h.transport.extra_blocks(a,q.floor,q.top): return reject(q,"An independent lift bank occupies part of this run.")
			var installed: bool = h.transport.built()
			if installed:
				if a != floori(express_x()/TILE): return reject(q,"Extend the existing express shaft in lot %d." % (floori(express_x()/TILE)-WEST+1))
				if q.floor > h.transport.express_stops.rfind(true)+1: return reject(q,"Connect this run to the existing express shaft.")
			else:
				if q.floor != 0: return reject(q,"Start the express shaft at street level.")
				if lift_installed and a == floori(lift_x()/TILE): return reject(q,"The local shaft occupies this column.")
			for level in range(q.floor,q.top+1):
				if not covers(level,a,b): return reject(q,"The shaft needs floor space on every level.")
			q.cost = h.transport.BUILD_COST if not installed else 0
			if installed:
				if not h.transport.express_stops[q.floor]: q.cost += h.transport.STOP_COST
				if q.top != q.floor and not h.transport.express_stops[q.top]: q.cost += h.transport.STOP_COST
				if q.cost == 0: return reject(q,"These express stops are already open.")
		"Lift bank":
			if q.top >= h.floors_built: return reject(q,"Build floors before placing a lift bank.")
			if main_shaft_in(h,a,q.floor): return reject(q,"Another lift shaft occupies part of this run.")
			var index: int = h.transport.extra_at(a)
			var bank: Dictionary = {}
			if index < 0:
				if q.floor == q.top: return reject(q,"Drag vertically across at least two floors.")
				if h.transport.extra_banks.size() >= h.transport.MAX_BANKS: return reject(q,"All three independent banks are built.")
				q.cost = h.transport.BANK_BUILD_COST
			else:
				bank = h.transport.extra_banks[index]
				if q.top < bank.bottom-1 or q.floor > bank.top+1:
					return reject(q,"Join the existing bank at either end, or use another column.")
			for level: int in range(q.floor,q.top+1):
				if not covers(level,a,b): return reject(q,"The shaft needs floor space on every level.")
				if index < 0 or not bank.stops[level]: q.cost += h.transport.STOP_COST
			if q.cost == 0: return reject(q,"These bank stops are already open.")
		"Stairs","Escalators":
			if f < 1 or f >= h.floors_built or not covers(f-1,a,b) or not covers(f,a,b):
				return reject(q,"Click the upper floor of two stacked tiles.")
			if tool == "Stairs":
				if h.stairs[f-1]: return reject(q,"Stairs already connect these floors. Use Remove link to move them.")
				if h.transport.escalator_links[f-1] and floori(escalator_x(f-1)/TILE) == a: return reject(q,"The escalator occupies this landing.")
				q.cost = 450
			else:
				if h.transport.escalator_links[f-1]: return reject(q,"Escalators already connect these floors. Use Remove link to move them.")
				if h.stairs[f-1] and floori(stair_x(f-1)/TILE) == a: return reject(q,"The stairs occupy this landing.")
				q.cost = h.transport.ESCALATOR_COST
		"Remove link":
			if f >= h.floors_built: return reject(q,"Choose a built transport link.")
			if f > 0 and h.stairs[f-1] and a == floori(stair_x(f-1)/TILE): q["link"] = "Stairs"
			elif f > 0 and h.transport.escalator_links[f-1] and a == floori(escalator_x(f-1)/TILE): q["link"] = "Escalators"
			elif h.transport.extra_blocks(a,f,f):
				q["link"] = "Lift bank"
				q["bank"] = h.transport.extra_at(a)
				var bank: Dictionary = h.transport.extra_banks[q.bank]
				q.floor = bank.bottom if f <= bank.bottom+1 else f
				q.top = bank.top
			elif h.transport.built() and a == floori(express_x()/TILE) and f <= h.transport.express_stops.rfind(true):
				q["link"] = "Express"
				q.top = h.transport.express_stops.rfind(true)
			elif lift_installed and a == floori(lift_x()/TILE) and f <= lift_top:
				if h.transport.built() and express_column == DEFAULT_COLUMN and f == 0: return reject(q,"Remove the adjacent express shaft first.")
				q["link"] = "Shaft"
				q.top = lift_top
			else: return reject(q,"Click a shaft or the upper landing of a flight.")
			q.cost = CLEAR_COST
		"Remove":
			if f >= h.floors_built or not covers(f,a,b): return reject(q,"Choose a room or an exposed floor edge.")
			var unit := room_at(h,f,a)
			q["unit"] = unit
			if unit == 0: return reject(q,"The street entrance must stay connected.")
			if h.condos.owned(unit): return reject(q,"Buy back this owner-occupied condo for $%d in Bay before clearing it." % h.condos.buyback_cost(unit))
			if unit > 0:
				q.left = column_of(unit)
				q.right = q.left+width(unit)
			else:
				if a != left[f] and b != right[f]: return reject(q,"Remove empty flooring from its outer edge.")
				if f+1 < h.floors_built and covers(f+1,a,b): return reject(q,"This tile supports the floor above.")
				if f==0 and h.substructure.covers(1,a,b): return reject(q,"This street tile supports the basement below.")
				if transport_on(h,f,a): return reject(q,"This tile carries vertical transport.")
			q.cost = CLEAR_COST
		_:
			if not WIDTH.has(tool): return reject(q,"Choose a construction tool.")
			if not h.can_build_kind(tool): return reject(q,"Unlocks at rating %d." % h.room_unlock_rating(tool))
			var reason := quote_deck(h,q)
			if not reason.is_empty(): return reject(q,reason)
			q.tenant_cost = int(h.ROOMS[tool][0])*q.count
			q.cost = q.tenant_cost + q.deck_cost
			var unit := room_in(h,f,a,b)
			if h.condos.owned(unit): return reject(q,"An owner-occupied condo occupies part of this footprint.")
			if unit >= 0: return reject(q,"The footprint overlaps the %s." % h.rooms[unit].to_lower())
			if transport_in_room(h,f,a,b): return reject(q,"A lift or landing occupies part of this footprint.")
	if not h.can_afford(q.cost): return reject(q,"Insufficient funds for this placement.")
	q.ok = true
	return q

func reject(q: Dictionary, reason: String) -> Dictionary:
	q.ok = false
	q.reason = reason
	return q

func transport_on(h, f: int, col: int) -> bool:
	if main_shaft_in(h,col,f) or h.transport.extra_blocks(col,f,f): return true
	for link in [f-1,f]:
		if link < 0 or link >= h.floors_built-1: continue
		if h.stairs[link] and floori(stair_x(link)/TILE) == col: return true
		if h.transport.escalator_links[link] and floori(escalator_x(link)/TILE) == col: return true
	return false

func apply(h, tool: String, start: Vector2i, end: Vector2i) -> Dictionary:
	if tool in Basement.TOOLS: return h.substructure.apply(h,tool,start,end)
	var q := quote(h,tool,start,end)
	if not q.ok: return q
	if not h.purchase(q.cost,true): return reject(q,"The construction purchase could not be completed.")
	var f: int = q.floor
	var a: int = q.left
	var b: int = q.right
	match tool:
		"Lobby":
			if street_ready(h):
				b = maxi(b,lobby_column+width(0))
				a = mini(a,lobby_column)
				left[0] = mini(a,left[0])
				right[0] = maxi(b,right[0])
			else:
				left[0] = a
				right[0] = b
			lobby_column = a
			h.rooms[0] = "Lobby"
			remember(0,b-a)
		"Floor":
			extend_deck(h,f,a,b)
		"Shaft":
			if not lift_installed: lift_column = a
			lift_installed = true
			lift_top = maxi(lift_top,q.top)
			if q.get("stop_action") == "close": h.stops[f] = false
			else:
				for level in range(f,q.top+1): h.stops[level] = true
			if h.phase<0: h.transport.refresh_planning_service(h)
		"Express":
			if not h.transport.built(): express_column = a
			h.transport.express_stops[0] = true
			h.transport.express_stops[f] = true
			h.transport.express_stops[q.top] = true
			h.transport.refresh_planning_service(h)
		"Lift bank":
			h.transport.extend_bank(a,f,q.top)
			h.transport.refresh_planning_service(h)
		"Stairs":
			stair_columns[f-1] = a
			h.stairs[f-1] = true
		"Escalators":
			escalator_columns[f-1] = a
			h.transport.escalator_links[f-1] = true
			h.transport.refresh_planning_service(h)
		"Remove link":
			match q.link:
				"Lift bank":
					h.transport.trim_bank(q.bank,f)
				"Stairs":
					h.stairs[f-1] = false
					stair_columns[f-1] = DEFAULT_COLUMN
				"Escalators":
					h.transport.escalator_links[f-1] = false
					escalator_columns[f-1] = DEFAULT_COLUMN
				"Express":
					for level in range(f,q.top+1): h.transport.express_stops[level] = false
					if h.transport.express_stops.count(true) <= 1:
						h.transport.express_stops[0] = false
						express_column = DEFAULT_COLUMN
				"Shaft":
					for level in range(maxi(f,1),lift_top+1): h.stops[level] = false
					lift_top = maxi(0,f-1)
					if f == 0:
						lift_column = DEFAULT_COLUMN
						lift_installed = false
						h.cars = 1
			h.transport.refresh_planning_service(h)
		"Remove":
			if q.unit >= 0: h.clear_unit(q.unit)
			else:
				if a == left[f]: left[f] += 1
				else: right[f] -= 1
				if left[f] == right[f]: h.floors_built -= 1
		_:
			var w: int = WIDTH[tool]
			if q.deck_tiles > 0: extend_deck(h,f,a,b)
			for col in range(a,b,w):
				h.install_unit(anchor(f,col),tool,w)
	if h.phase>=0:
		# Horizontal strokes use the pressed storey. A trailing partial room past the boundary creates no extra facility.
		var endpoint:=clampi(end.x,WEST,EAST-1)
		h.live_build_events.append({"tick":h.elapsed_ticks,"tool":tool,"from":[start.x,start.y],"to":[endpoint,start.y],"cost":q.cost})
		if not h.creative: h.service_build_spend+=int(q.cost)
	return q
