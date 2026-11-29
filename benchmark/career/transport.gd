extends RefCounted
## Passenger lift banks, their operating hours and public escalator pairs.
const BUILD_COST := 3800
const STOP_COST := 250
const DAILY_COST := 145
const EXPRESS_SEATS := 8
const EXPRESS_SPEED := 3
const ORIGINAL_LEVELS := 12
const ESCALATOR_COST := 1100
const ESCALATOR_UPKEEP := 24
const MAX_BANKS := 3
const MAX_BANK_CARS := 3
const BANK_BUILD_COST := 2400
const BANK_CAR_COST := 2700
const BANK_SCHEDULES := ["All day","Daytime","Overnight","Custom hours"]
const CUSTOM_HOURS := 3
const CLOCK_STEP := 15
const DAY_MINUTES := 24 * 60
const BANK_ACCESS := ["Public","Staff only"]
const BANK_DAILY_COSTS := [110,75,80]
const DAY_START := 6 * 60
const EVENING_START := 17 * 60

var express_stops: Array[bool] = []
var escalator_links: Array[bool] = [] # Entry f connects floors f and f+1 in both directions.
var extra_banks: Array[Dictionary] = []

func _init(levels: int):
	express_stops.resize(levels)
	escalator_links.resize(levels)

func built() -> bool:
	return not express_stops.is_empty() and express_stops[0]

func upkeep() -> int:
	var total := (DAILY_COST if built() else 0) + escalator_links.count(true) * ESCALATOR_UPKEEP
	for bank in extra_banks:
		total += bank.cars * car_daily_cost(bank)
	return total

static func car_daily_cost(bank: Dictionary) -> int:
	if bank.schedule != CUSTOM_HOURS: return BANK_DAILY_COSTS[bank.schedule]
	var minutes := posmod(int(bank.closes)-int(bank.opens),DAY_MINUTES)
	# Crew call-out plus running time. The curve also gives the preset shift tariffs.
	return 45 + roundi(65.0 * minutes / DAY_MINUTES)

static func clock_label(minute: int) -> String:
	return "%02d:%02d" % [minute/60,minute%60]

static func hours_label(bank: Dictionary) -> String:
	match int(bank.schedule):
		1: return "06:00–17:00"
		2: return "17:00–06:00"
		CUSTOM_HOURS: return "%s–%s" % [clock_label(bank.opens),clock_label(bank.closes)]
	return "All day"

func extra_at(column: int) -> int:
	for i in extra_banks.size():
		if extra_banks[i].column == column: return i
	return -1

func extra_blocks(column: int, bottom: int, top: int) -> bool:
	var i := extra_at(column)
	if i < 0: return false
	var bank := extra_banks[i]
	return bottom <= bank.top and bank.bottom <= top

func bank_active(index: int, minute: int) -> bool:
	if index < 0 or index >= extra_banks.size(): return false
	var clock := posmod(minute,DAY_MINUTES)
	var daytime := clock >= DAY_START and clock < EVENING_START
	match extra_banks[index].schedule:
		1: return daytime
		2: return not daytime
		CUSTOM_HOURS:
			var bank := extra_banks[index]
			if bank.opens < bank.closes: return clock >= bank.opens and clock < bank.closes
			return clock >= bank.opens or clock < bank.closes
	return true

func extend_bank(column: int, bottom: int, top: int):
	# floor_plan.apply has already validated the whole stroke and charged once.
	var i := extra_at(column)
	if i < 0:
		var stops: Array[bool] = []
		stops.resize(express_stops.size())
		extra_banks.append({"column":column,"bottom":bottom,"top":top,"stops":stops,"cars":1,"schedule":0,"access":0})
		i = extra_banks.size()-1
	var bank := extra_banks[i]
	bank.bottom = mini(bank.bottom,bottom)
	bank.top = maxi(bank.top,top)
	for f in range(bottom,top+1): bank.stops[f] = true

func trim_bank(index: int, first_removed: int):
	var bank := extra_banks[index]
	if first_removed <= bank.bottom+1:
		extra_banks.remove_at(index)
		return
	for f in range(first_removed,bank.top+1): bank.stops[f] = false
	bank.top = first_removed-1

func planning_bank(house, index: int) -> bool:
	return house.phase < 0 and index >= 0 and index < extra_banks.size()

func toggle_bank_stop(house, index: int, floor_index: int) -> bool:
	if not planning_bank(house,index): return false
	var bank := extra_banks[index]
	if floor_index < bank.bottom or floor_index > bank.top: return false
	if not bank.stops[floor_index] and not house.purchase(STOP_COST): return false
	bank.stops[floor_index] = not bank.stops[floor_index]
	refresh_planning_service(house)
	return true

func add_bank_car(house, index: int) -> bool:
	if not planning_bank(house,index) or extra_banks[index].cars >= MAX_BANK_CARS: return false
	if not house.purchase(BANK_CAR_COST): return false
	extra_banks[index].cars += 1
	refresh_planning_service(house)
	return true

func set_bank_schedule(house, index: int, period: int) -> bool:
	if not planning_bank(house,index) or period < 0 or period >= BANK_SCHEDULES.size(): return false
	var bank := extra_banks[index]
	if period == CUSTOM_HOURS:
		# Begin editing at the active shift's old times when switching from a preset.
		var night: bool = bank.schedule == 2
		return set_bank_hours(house,index,bank.get("opens",EVENING_START if night else DAY_START),
			bank.get("closes",DAY_START if night else EVENING_START))
	bank.schedule = period
	bank.erase("opens")
	bank.erase("closes")
	refresh_planning_service(house)
	return true

func set_bank_hours(house, index: int, opening: int, closing: int) -> bool:
	if not planning_bank(house,index) or opening == closing: return false
	if opening < 0 or closing < 0 or opening >= DAY_MINUTES or closing >= DAY_MINUTES: return false
	if opening % CLOCK_STEP or closing % CLOCK_STEP: return false
	var bank := extra_banks[index]
	bank.schedule = CUSTOM_HOURS
	bank.opens = opening
	bank.closes = closing
	refresh_planning_service(house)
	return true

func set_bank_access(house, index: int, access: int) -> bool:
	if not planning_bank(house,index) or access < 0 or access >= BANK_ACCESS.size(): return false
	extra_banks[index].access = access
	refresh_planning_service(house)
	return true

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
	return house.phase == -1 and (built() or house.layout.lift_installed) and floor_index > 0 and floor_index < house.floors_built and house.layout.covers(floor_index,col,col+1) and not extra_blocks(col,0,floor_index) and house.can_afford(edit_cost(floor_index))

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
	house.sim.inherit_car_positions(previous)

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

func configure_extra(settings: Dictionary, house):
	settings["local_x"] = house.layout.lift_x()
	settings["local_top"] = house.layout.lift_top
	settings["local_installed"] = house.layout.lift_installed
	settings["express_x"] = house.layout.express_x()
	var services: Array[Dictionary] = []
	for i in extra_banks.size():
		var bank := extra_banks[i].duplicate(true)
		bank["x"] = house.layout.world_x(bank.column)
		bank["active"] = bank_active(i,house.clock_minute)
		services.append(bank)
	settings["extra_banks"] = services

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
