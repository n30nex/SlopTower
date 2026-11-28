extends RefCounted
const Venues = preload("res://career/venues.gd")
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
var mistakes: Array[String] = []

class Market:
	var rooms: Array[String] = ["Lobby","Shop","Apartment","Music Hall","Shop","Hotel","Hotel","Apartment"]
	var home := PackedInt32Array()
	var current_unit := PackedInt32Array()
	var site_id := "waterfront"
	var day := 6
	var floors_built := 4
	var phase := -1
	var layout := House.Plan.new()
	func units_in_use() -> Array: return range(floors_built*2)

func expect(ok: bool, label: String):
	if not ok: mistakes.append(label)

func run() -> Array:
	var venues := Venues.new()
	var market := Market.new()
	venues.prepare(market)
	expect(Venues.demand("waterfront",6,"Shop") > Venues.demand("interchange",1,"Shop")
		and Venues.demand("waterfront",6,"Music Hall") > Venues.demand("waterfront",1,"Music Hall"),
		"Shops and performances draw different weekday, weekend and site audiences")
	expect(venues.records[1].demand + venues.records[4].demand == Venues.demand("waterfront",6,"Shop")
		and absi(venues.records[1].demand - venues.records[4].demand) <= 1,
		"Two shops divide district demand fairly")
	expect(venues.full_away(3) == 9 and venues.records[3].admitted == 0 and venues.noise(2,market) == 0,
		"A sold-out forecast produces neither ticket money nor noise before customers arrive")
	var denied_one := false
	for person in market.home.size():
		var unit := market.home[person]
		var kind := venues.kind_for_person(person)
		if kind == "Shop":
			expect(venues.target(person,0,1,0) == unit and venues.target(person,unit,2,0) == 0,
				"Shopper travels to the counter for lunch and returns to the street")
		else:
			expect(venues.target(person,0,3,0) == 0 and venues.target(person,0,4,0) == unit and venues.target(person,unit,4,1) == 0,
				"Music patrons wait for doors and return after the performance")
		var reached := kind == "Shop" or denied_one
		if not reached: denied_one = true
		venues.complete(person,unit,reached)
		venues.complete(person,unit,true)
		if reached: venues.complete(person,0,true)
	var counted := venues.totals()
	expect(counted.shop_visits == 30 and counted.retail_sales == 30*19 and counted.show_attendance == 29 and counted.ticket_sales == 29*27,
		"Each reached shop or show admission pays once, and a return trip cannot charge again")
	expect(counted.venue_full == 9 and counted.venue_unreachable == 1, "Separate capacity turnaways from broken routes")
	expect(venues.noise(2,market) == 18 and venues.noise(5,market) == 9 and venues.noise(6,market) == 0,
		"An attended late show disturbs adjacent apartments and hotels through common walls and floors")
	var loaded := Venues.new()
	var saved: Array = JSON.parse_string(JSON.stringify(venues.snapshot()))
	expect(loaded.restore(saved,market) and loaded.totals() == counted, "Per-venue attendance survives a planning save")
	saved[0][2] = 500
	expect(not loaded.restore(saved,market), "Impossible venue admissions are rejected")
	var late := Venues.new()
	var busy_market := Market.new()
	late.prepare(busy_market)
	for person in busy_market.home.size():
		if late.kind_for_person(person) == "Music Hall":
			late.complete(person,busy_market.home[person],true,Venues.ENCORE_END)
	expect(late.totals().venue_late == 30 and late.totals().ticket_sales == 0 and late.noise(2,busy_market) == 0,
		"Congestion that carries the audience beyond the last song loses the ticket and creates no concert noise")
	check_tower()
	return mistakes

func weekend(has_hall: bool, connected: bool):
	var tower := House.new("waterfront")
	tower.rating = 3
	tower.day = 6
	if has_hall: expect(tower.build_unit(3,"Music Hall"), "Music hall construction succeeds at three stars")
	expect(tower.build_unit(5,"Shop"), "Shop construction succeeds at three stars")
	if not connected:
		tower.toggle_stop(1)
		tower.toggle_stop(2)
	var at_open: int = tower.cash
	tower.start_day()
	var seated := -1
	var walked_home := false
	var early_sales := false
	for step in 4000:
		if tower.phase < 0: break
		tower.tick()
		if tower.phase < 0: break
		if has_hall and tower.clock_minute < Venues.DOORS and tower.venues.income(3) > 0: early_sales = true
		if has_hall and seated == -1 and tower.clock_minute >= 1200 and tower.clock_minute < Venues.ENCORE_END:
			for person: int in tower.venues.destinations:
				if tower.person_role(person) == "Concertgoer" and tower.current_unit[person] == 3:
					seated = person
					break
		if seated >= 0 and tower.clock_minute >= Venues.ENCORE_END and tower.current_unit[seated] == 0: walked_home = true
	expect(tower.phase < 0 and not early_sales, "A full show day reaches dawn and collects no tickets before doors")
	if has_hall and connected: expect(seated >= 0 and walked_home, "A concertgoer stays for the evening show and travels back after 22:00")
	expect(at_open+tower.receipt.net == tower.cash and tower.receipt.rents+tower.receipt.sales-tower.receipt.upkeep == tower.receipt.net,
		"Retail receipts, ticket sales and venue running costs reconcile at dawn")
	return tower

func check_tower():
	var locked := House.new()
	expect(not locked.build_unit(3,"Shop") and not locked.build_unit(3,"Music Hall"), "Career ratings lock undeveloped venues")
	locked.rating = 2
	expect(not locked.can_build_kind("Music Hall") and locked.build_unit(3,"Shop"), "A second star opens shops before the third-star music hall")
	var served = weekend(true,true)
	var quiet = weekend(false,true)
	var closed = weekend(true,false)
	expect(served.receipt.retail_sales == 18*19 and served.receipt.ticket_sales == 30*27 and served.receipt.venue_full == 21,
		"A market Saturday sells 18 purchases and 30 concert tickets, with unmet demand reported")
	expect(served.receipt.sales-quiet.receipt.sales == served.receipt.ticket_sales and served.receipt.upkeep-quiet.receipt.upkeep == Venues.HALL_ROOM[3],
		"Opening the extra music hall bills its tickets and daily expense once")
	expect(served.satisfaction[2]+18 == quiet.satisfaction[2] and served.findings[2].contains("late music"),
		"A neighboring apartment records the actual late performance and lower satisfaction")
	expect(closed.receipt.retail_sales == 0 and closed.receipt.ticket_sales == 0 and closed.receipt.venue_unreachable == 48,
		"Disconnected shopping and concert floors record 48 failed patron trips and zero purchases")
	var archive := Saves.snapshot(served)
	var recovered = Saves.restore(JSON.parse_string(JSON.stringify(archive)))
	expect(recovered != null and recovered.venue_status(3) == served.venue_status(3) and recovered.receipt == served.receipt,
		"Save and restore preserve each venue's income, admission counts and operating ledger")
	var old: Dictionary = archive.duplicate(true)
	old.erase("venues")
	expect(Saves.restore(old) != null, "Planning saves written before venue history remain readable")
