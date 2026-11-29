extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
var mistakes: Array[String] = []

func expect(value: bool, label: String):
	if not value: mistakes.append(label)

func close_day(house) -> Dictionary:
	var before: int = house.cash
	house.start_day()
	expect(not house.add_floor() and not house.set_rent(4,2), "No duplicate charges or edits during an open day")
	var steps := 0
	while house.phase >= 0 and steps < 10000:
		house.tick()
		steps += 1
	expect(steps < 10000, "Every phase drains")
	var r: Dictionary = house.receipt
	var income: int = r.rents + r.sales + r.get("condo_sales",0) + r.get("condo_dues",0)
	expect(r.net == income - r.upkeep and before + r.net == house.cash, "Daily ledger balances")
	return r

func run() -> Array:
	var first := House.new()
	var base := close_day(first)
	expect(base.sales > 0 and base.rents > 0 and base.unreachable == 0, "Occupied offices actually reach lunch")
	expect(first.rating == 1, "Default service leaves a reason to improve")
	expect(close_day(House.new()) == base, "The same day replays deterministically")
	var closed := House.new()
	closed.toggle_stop(2)
	var misses := close_day(closed)
	expect(misses.unreachable > 0 and misses.sales < base.sales and misses.rents < base.rents, "A missing lift stop reduces income")
	var stepped := House.new()
	var cash_before := stepped.cash
	expect(stepped.add_stair(1) and stepped.add_stair(2) and not stepped.add_stair(2), "Stair links are charged once")
	expect(cash_before - stepped.cash == 900, "Construction charges")
	var better := close_day(stepped)
	expect(better.quality > base.quality, "Short-trip stair access improves satisfaction")
	expect(better.population > base.population and better.upkeep == base.upkeep+16, "Better service attracts extra tenants at a running cost")
	expect(stepped.rating == 2, "Good service and positive cash flow unlock the hotel")
	var build := House.new()
	expect(not build.build_unit(3,"Hotel"), "Hotel uses rating unlock")
	expect(build.build_unit(3,"Office") and not build.build_unit(3,"Office"), "Build a bay once")
	expect(build.add_floor() and build.build_unit(6,"Apartment") and build.toggle_stop(3), "Extend a floor and connect it")
	expect(build.demolish(6) and not build.demolish(0), "Clear a tenant bay and retain the lobby")
	var expensive := House.new()
	expensive.set_rent(4,2)
	var high := close_day(expensive)
	expect(high.rents > base.rents and expensive.satisfaction[4] < first.satisfaction[4], "Rent trades occupancy pressure for income")
	var encoded := JSON.stringify(Saves.snapshot(stepped))
	var loaded = Saves.restore(JSON.parse_string(encoded))
	expect(loaded != null and close_day(loaded) == close_day(stepped), "Shared save reproduces the next day")
	var invalid: Dictionary = JSON.parse_string(encoded)
	invalid.units[0][0] = "Office"
	expect(Saves.restore(invalid) == null, "Damaged save is rejected")
	check_hospitality()
	mistakes.append_array(preload("res://career/check_construction.gd").new().run())
	mistakes.append_array(preload("res://career/check_substructure.gd").new().run())
	var exchange := preload("res://career/check_concourse_traffic.gd").new()
	mistakes.append_array(exchange.run())
	print("Underground passenger accounts ",JSON.stringify(exchange.results))
	var tenants := preload("res://career/check_tenant_query.gd").new()
	mistakes.append_array(tenants.run())
	print("Office commute and renewals ",JSON.stringify(tenants.results))
	mistakes.append_array(preload("res://career/check_transport.gd").new().run())
	mistakes.append_array(preload("res://career/check_banks.gd").new().run())
	var midday := preload("res://career/check_midday.gd").new()
	mistakes.append_array(midday.run())
	print("Operating save profile ",JSON.stringify(midday.results))
	mistakes.append_array(preload("res://career/check_night_shift.gd").new().run())
	var timetable := preload("res://career/check_timetable.gd").new()
	mistakes.append_array(timetable.run())
	print("Bank timetable ",JSON.stringify(timetable.results))
	mistakes.append_array(preload("res://career/check_growth.gd").new().run())
	mistakes.append_array(preload("res://career/check_credit.gd").new().run())
	mistakes.append_array(preload("res://career/check_condos.gd").new().run())
	mistakes.append_array(preload("res://career/check_open_house.gd").new().run())
	mistakes.append_array(preload("res://career/check_maintenance.gd").new().run())
	mistakes.append_array(preload("res://career/check_service_call.gd").new().run())
	mistakes.append_array(preload("res://career/check_venues.gd").new().run())
	var playbills := preload("res://career/check_playbills.gd").new()
	mistakes.append_array(playbills.run())
	print("Playbill comparison ",JSON.stringify(playbills.results))
	var live_build := preload("res://career/check_live_building.gd").new()
	mistakes.append_array(live_build.run())
	print("Operating construction ",JSON.stringify(live_build.results))
	var civic := preload("res://career/check_civic_inspection.gd").new()
	mistakes.append_array(civic.run())
	print("City access inspection ",JSON.stringify(civic.results))
	mistakes.append_array(preload("res://career/check_utilities.gd").new().run())
	mistakes.append_array(preload("res://career/check_calendar.gd").new().run())
	return mistakes

func check_hospitality():
	var unstaffed := House.new("waterfront")
	expect(unstaffed.set_housekeeping(0), "Housekeeping budget is editable during planning")
	var lean := close_day(unstaffed)
	expect(lean.hotel_checkouts == 8 and lean.hotel_cleaned == 0 and unstaffed.operations.dirty[6] == 8, "Checkouts leave eight unavailable rooms")
	expect(lean.hotel_checkins == 6 and lean.hotel_income == 6*95 and lean.hotel_denied > 0, "Unready rooms lose paying bookings")
	var staffed := House.new("waterfront")
	staffed.set_housekeeping(2)
	staffed.start_day()
	expect(not staffed.set_housekeeping(0), "The current shift cannot be resized midway")
	var saw_job := false
	var saw_service_trip := false
	while staffed.phase >= 0:
		staffed.tick()
		if staffed.operations.in_progress(6) > 0:
			saw_job = true
		if staffed.cohort_started:
			for trip: Array in staffed.trips:
				if staffed.person_role(trip[0]) == "Housekeeper":
					saw_service_trip = true
					break
	var full := staffed.receipt
	expect(saw_job and saw_service_trip, "Real staff journeys and timed hotel cleaning jobs occur")
	expect(full.hotel_cleaned == 8 and full.hotel_checkins > lean.hotel_checkins and full.hotel_income > lean.hotel_income,
		"Additional cleaners turn rooms over for paying guests")
	expect(full.housekeeping == 2*staffed.operations.WAGE and full.hotel_income == full.hotel_checkins*95,
		"Crew pay and reached guest rooms reconcile")
	expect(full.visitor_sales == House.Sites.visitors("waterfront",1)*14 and full.sales >= full.visitor_sales,
		"Waterfront day visitors make a purchase only upon reaching a café")
	var blocked := House.new("waterfront")
	blocked.toggle_stop(3)
	var closed := close_day(blocked)
	expect(closed.hotel_income == 0 and closed.hotel_checkouts == 0 and closed.hotel_unreachable > 0 and blocked.occupancy[6] == 8,
		"An unreachable hotel retains stranded guests and collects no new room revenue")
	var stored: Dictionary = Saves.snapshot(unstaffed)
	var restored = Saves.restore(JSON.parse_string(JSON.stringify(stored)))
	expect(restored != null and restored.site_id == "waterfront" and restored.operations.crew == 0 and restored.operations.dirty[6] == 8,
		"Save restores site, crew budget and dirty inventory")
	expect(restored != null and close_day(restored) == close_day(unstaffed), "Hotel bookings replay after reloading")
	var legacy: Dictionary = Saves.snapshot(House.new())
	legacy.schema = 1
	for key in ["housekeeping","site_id","express_stops"]: legacy.erase(key)
	var migrated = Saves.restore(legacy)
	expect(migrated != null and migrated.site_id == "interchange" and migrated.operations.crew == 1 and migrated.operations.dirty[0] == 0,
		"Legacy planning saves receive a working site and empty cleaning queue")
	stored.housekeeping.dirty[6] = 14
	expect(Saves.restore(stored) == null, "An overbooked or inconsistent room inventory is rejected")
