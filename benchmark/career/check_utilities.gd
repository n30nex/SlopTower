extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const Utilities = preload("res://career/utilities.gd")

var mistakes: Array[String] = []
var results := {}

func expect(condition: bool, label: String):
	if not condition:
		mistakes.append(label)

func expanded_station():
	var h = House.new()
	# Give the comparison tower a development budget and fast lifts so that the
	# shop and office on the upper circuit can each collect their full billings.
	h.cash = 90000
	h.rating = 5
	expect(h.build_unit(3, "Office"), "Open the vacant second-floor office")
	for floor_id in range(3, 6):
		expect(h.add_floor() and h.toggle_stop(floor_id), "Construct and connect a test floor")
		expect(h.build_unit(floor_id * 2, "Office"), "Open the first upper-floor office")
		var tenant := "Shop" if floor_id == 5 else "Office"
		expect(h.build_unit(floor_id * 2 + 1, tenant), "Open the second upper-floor unit")
	for floor_id in range(1, 6):
		expect(h.add_stair(floor_id), "Install a stair link for the comparison")
	expect(h.add_car() and h.add_car(), "Add local cars for both demand cases")
	return h

func operating_day(h) -> Dictionary:
	expect(h.start_day(), "Start the electrical service forecast")
	var before: int = h.cash
	expect(not h.utilities.upgrade(h) and h.cash == before, "An open day rejects utility construction without a charge")
	var tick_count := 0
	while h.phase >= 0 and tick_count < 12000:
		h.tick()
		tick_count += 1
	expect(h.phase < 0, "The utility comparison settles its daily accounts")
	return h.receipt

func run() -> Array[String]:
	for site: String in ["interchange", "waterfront"]:
		var starter = House.new(site)
		expect(starter.utilities.demand(starter) == 70 and starter.utilities.capacity() == 160,
			"The original sites open with adequate electrical capacity")
		expect(starter.utilities.upkeep() == 0, "Starter service carries no new daily charge")
		starter.cash = Utilities.UPGRADE_COST - 1
		expect(not starter.utilities.upgrade(starter) and starter.cash == Utilities.UPGRADE_COST - 1,
			"An unaffordable upgrade preserves the money and capacity")
	var restricted = expanded_station()
	var initial: Dictionary = Saves.snapshot(restricted)
	var restored = Saves.restore(JSON.parse_string(JSON.stringify(initial)))
	expect(restored != null, "The electrical comparison restores its starting tower")
	if restored == null:
		return mistakes
	var utility = restricted.utilities
	expect(utility.demand(restricted) == 188 and utility.status(restricted).contains("Floor 06"),
		"The operating forecast locates the first restricted floor")
	expect(utility.unit_status(restricted, 10).contains("26%") and utility.unit_status(restricted, 11).contains("26%"),
		"Both businesses on a shared circuit report their supply")
	expect(utility.unit_status(restricted, 8).is_empty(), "The fully supplied lower floor has no utility penalty")
	var lighter = Saves.restore(initial)
	if lighter != null:
		expect(lighter.demolish(6) and lighter.demolish(7) and lighter.utilities.demand(lighter) == 156
			and lighter.utilities.unit_status(lighter, 10).is_empty() and lighter.utilities.upgrades == 0,
			"Removing lower-floor demand can also restore service without buying capacity")
	var cash_before: int = restored.cash
	expect(restored.utilities.upgrade(restored) and restored.cash == cash_before - Utilities.UPGRADE_COST,
		"A capacity upgrade charges its quoted cost once")
	expect(restored.utilities.capacity() == 260 and restored.utilities.unit_status(restored, 11).is_empty(),
		"A planning upgrade clears the affected floor before opening")
	var upgraded_save: Dictionary = JSON.parse_string(JSON.stringify(Saves.snapshot(restored)))
	var reloaded = Saves.restore(upgraded_save)
	expect(reloaded != null and reloaded.utilities.capacity() == 260, "A purchased electric service survives save and load")
	if reloaded == null:
		return mistakes
	var healthy := operating_day(reloaded)
	var weak := operating_day(restricted)
	expect(operating_day(restored) == healthy, "A reloaded service upgrade reproduces the entire day")
	expect(healthy.utility_upkeep == Utilities.DAILY_UPKEEP and weak.utility_upkeep == 0,
		"The daily ledger books an upgrade's operating cost")
	expect(weak.utility_lost_sales > 0 and healthy.utility_lost_sales == 0 and healthy.rents > weak.rents,
		"Electrical recovery restores lost tenant income")
	expect(healthy.shop_visits == weak.shop_visits and healthy.retail_sales > weak.retail_sales,
		"The same customers yield more realized retail sales on a supplied circuit")
	expect(reloaded.satisfaction[10] > restricted.satisfaction[10] and reloaded.satisfaction[8] == restricted.satisfaction[8],
		"Power restoration raises upper tenant satisfaction and preserves the lower floor")
	expect(healthy.net - weak.net == weak.utility_lost_sales - Utilities.DAILY_UPKEEP,
		"Operating gains equal restored billings less the new electrical expense")
	results = {"load_kw":188, "base_kw":Utilities.BASE_KW, "first_short_floor":6,
		"lost_revenue":weak.utility_lost_sales,"restored_net_gain":healthy.net - weak.net,
		"weak_satisfaction":restricted.satisfaction[10],"restored_satisfaction":reloaded.satisfaction[10]}
	upgraded_save.utilities.upgrades = -1
	expect(Saves.restore(upgraded_save) == null, "Corrupt electrical capacity is rejected")
	initial.erase("utilities")
	var legacy = Saves.restore(initial)
	expect(legacy != null and legacy.utilities.upgrades == 0, "Earlier saves inherit the original supply")
	return mistakes
