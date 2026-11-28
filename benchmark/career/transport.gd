extends RefCounted
## Buildable express service and public escalator pairs.
const BUILD_COST := 3800
const STOP_COST := 250
const DAILY_COST := 145
const EXPRESS_SEATS := 8
const EXPRESS_SPEED := 3
const ORIGINAL_LEVELS := 12
const ESCALATOR_COST := 1100
const ESCALATOR_UPKEEP := 24

var express_stops: Array[bool] = []
var escalator_links: Array[bool] = [] # Entry f connects floors f and f+1 in both directions.

func _init(levels: int):
	express_stops.resize(levels)
	escalator_links.resize(levels)

func built() -> bool:
	return not express_stops.is_empty() and express_stops[0]

func upkeep() -> int:
	return (DAILY_COST if built() else 0) + escalator_links.count(true) * ESCALATOR_UPKEEP

func action_text(floor_index: int) -> String:
	if floor_index < 0 or floor_index >= express_stops.size():
		return "Select a built upper floor"
	if floor_index == 0:
		return "Express lobby stop" if built() else "Select an upper floor for express"
	if not built():
		return "Build express bank  $3,800"
	return "Close express stop" if express_stops[floor_index] else "Add express stop  $250"

func edit_cost(floor_index: int) -> int:
	if not built():
		return BUILD_COST
	return 0 if express_stops[floor_index] else STOP_COST

func can_edit(house, floor_index: int) -> bool:
	var col := floori(house.layout.express_x()/house.Plan.TILE)
	return house.phase == -1 and (built() or house.layout.lift_installed) and floor_index > 0 and floor_index < house.floors_built and house.layout.covers(floor_index,col,col+1) and house.can_afford(edit_cost(floor_index))

func edit(house, floor_index: int) -> bool:
	if not can_edit(house, floor_index) or not house.purchase(edit_cost(floor_index)):
		return false
	express_stops[0] = true
	express_stops[floor_index] = not express_stops[floor_index]
	refresh_planning_service(house)
	return true

func refresh_planning_service(house):
	var previous = house.sim
	house.sim = house.make_transit([])
	for i in mini(previous.cars.size(),house.sim.cars.size()):
		var top: int = express_stops.rfind(true) if house.sim.cars[i].is_express else house.layout.lift_top
		var level := clampi(previous.cars[i].floor_index,0,top)
		house.sim.cars[i].floor_index = level
		house.sim.cars[i].previous_floor = level

func escalator_text(upper: int) -> String:
	if upper <= 0 or upper >= escalator_links.size():
		return "Select an upper floor for escalators"
	return "Remove escalator pair" if escalator_links[upper-1] else "Build escalator pair  $1,100"

func can_edit_escalator(house, upper: int) -> bool:
	return house.phase == -1 and upper > 0 and upper < house.floors_built and house.can_afford(0 if escalator_links[upper-1] else ESCALATOR_COST)

func edit_escalator(house, upper: int) -> bool:
	if not can_edit_escalator(house,upper):
		return false
	var link := upper-1
	if not house.purchase(0 if escalator_links[link] else ESCALATOR_COST):
		return false
	escalator_links[link] = not escalator_links[link]
	if escalator_links[link]:
		var col := clampi(3,house.layout.left[upper],house.layout.right[upper]-1)
		house.layout.escalator_columns[link] = house.Plan.DEFAULT_COLUMN if col == 3 else col
	else: house.layout.escalator_columns[link] = house.Plan.DEFAULT_COLUMN
	refresh_planning_service(house)
	return true

func configure(settings: Dictionary):
	if escalator_links.has(true):
		settings["escalator_links"] = escalator_links.duplicate()
	if built():
		settings["express_stops"] = express_stops.duplicate()
		if not settings.has("express_capacity"):
			settings["express_capacity"] = EXPRESS_SEATS
		if not settings.has("express_speed"):
			settings["express_speed"] = EXPRESS_SPEED

func restore_stops(values, built_floors: int) -> bool:
	if not values is Array:
		return false
	if values.is_empty():
		express_stops.fill(false)
		return true
	var legacy: bool = values.size() == ORIGINAL_LEVELS and built_floors <= ORIGINAL_LEVELS and express_stops.size() > ORIGINAL_LEVELS
	if values.size() != express_stops.size() and not legacy:
		return false
	for f in values.size():
		if not values[f] is bool:
			return false
		if values[f] and (not values[0] or f >= built_floors):
			return false
	express_stops.fill(false)
	for f in values.size():
		express_stops[f] = values[f]
	return true

func restore_escalators(values, built_floors: int) -> bool:
	if not values is Array or values.size() > escalator_links.size():
		return false
	if not values.is_empty() and values.size() < built_floors:
		return false
	for f in values.size():
		if not values[f] is bool or (values[f] and f+1 >= built_floors):
			return false
	escalator_links.fill(false)
	for f in values.size():
		escalator_links[f] = values[f]
	return true
