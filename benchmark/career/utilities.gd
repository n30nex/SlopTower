extends RefCounted
## Peak electrical demand is assigned floor by floor from the street supply.
const Venues = preload("res://career/venues.gd")
const Plan = preload("res://career/floor_plan.gd")
const BASE_KW := 160
const UPGRADE_KW := 100
const UPGRADE_COST := 2400
const DAILY_UPKEEP := 85
const MAX_UPGRADES := 220

var upgrades := 0
var day_supply := {}

func capacity() -> int:
	return BASE_KW + upgrades * UPGRADE_KW

func upkeep() -> int:
	return upgrades * DAILY_UPKEEP

func can_upgrade(house) -> bool:
	return house.phase < 0 and upgrades < MAX_UPGRADES and house.can_afford(UPGRADE_COST)

func upgrade(house) -> bool:
	if not can_upgrade(house) or not house.purchase(UPGRADE_COST):
		return false
	upgrades += 1
	return true

func bay_load(house, unit: int) -> int:
	var occupied: int = house.occupancy[unit]
	match house.rooms[unit]:
		"Lobby": return 4
		"Office": return 6 + occupied
		"Apartment","Condo": return 4 + occupied
		"Hotel": return 10 + 2 * occupied
		"Café": return 12
		"Shop": return 4 + int(Venues.CAPACITY["Shop"])
		"Music Hall": return 8 + int(Venues.CAPACITY["Music Hall"])
	return 0

func survey(house) -> Dictionary:
	var floors := PackedByteArray()
	floors.resize(house.floors_built)
	var available := capacity()
	var total := 0
	var first_short := -1
	for floor_id in house.floors_built:
		var load_kw := 0
		for unit: int in house.layout.units_on(floor_id): load_kw += bay_load(house,unit)
		var supplied := mini(available, load_kw)
		total += load_kw
		available -= supplied
		# Every tenant on a floor draws from the same circuit.
		floors[floor_id] = roundi(100.0 * supplied / load_kw) if load_kw else 100
		if first_short < 0 and supplied < load_kw:
			first_short = floor_id
	return {"total":total, "percent":floors, "first_short":first_short}

func begin_day(house):
	day_supply = survey(house)

func current_supply(house) -> Dictionary:
	if house.phase >= 0 and not day_supply.is_empty():
		return day_supply
	return survey(house)

func demand(house) -> int:
	return current_supply(house).total

func percent_for(supply: Dictionary, unit: int) -> int:
	if unit < 0 or supply.is_empty() or Plan.floor_of(unit) >= supply.percent.size():
		return 100
	return supply.percent[Plan.floor_of(unit)]

func quality_loss(unit: int) -> int:
	return satisfaction_loss(percent_for(day_supply, unit))

func satisfaction_loss(percent_supplied: int) -> int:
	return roundi((100 - percent_supplied) * 0.25)

func revenue_loss_percent(percent_supplied: int) -> int:
	# Only the peak-period share of the day's billings is at risk.
	return roundi((100 - percent_supplied) * 0.40)

func collected(unit: int, billed: int) -> int:
	var lost := revenue_loss_percent(percent_for(day_supply, unit))
	return roundi(billed * (100 - lost) / 100.0)

func status(house) -> String:
	var supply := current_supply(house)
	var label := "Peak power  %d / %d kW" % [supply.total, capacity()]
	if supply.first_short >= 0:
		label += "\nFloor %02d and above face peak cuts." % (int(supply.first_short) + 1)
	else:
		label += "\nAll occupied floors have full service."
	return label

func unit_status(house, unit: int) -> String:
	if unit < 0 or unit >= house.rooms.size() or Plan.floor_of(unit) >= house.floors_built or bay_load(house, unit) == 0:
		return ""
	var percent := percent_for(current_supply(house), unit)
	if percent >= 100:
		return ""
	var label := "Peak power %d%% · revenue −%d%%" % [percent, revenue_loss_percent(percent)]
	if house.rooms[unit] in ["Office","Apartment","Hotel","Condo"]:
		label += " · satisfaction −%d" % satisfaction_loss(percent)
	return label

func snapshot() -> Dictionary:
	return {"upgrades":upgrades}

func restore(data) -> bool:
	if not data is Dictionary or (not data.is_empty() and not data.has("upgrades")):
		return false
	var count = data.get("upgrades", 0)
	if not (count is int or count is float) or not is_finite(float(count)) or count != floorf(float(count)) or count < 0 or count > MAX_UPGRADES:
		return false
	upgrades = int(count)
	day_supply.clear()
	return true
