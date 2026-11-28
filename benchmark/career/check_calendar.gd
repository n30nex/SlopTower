extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const Sites = preload("res://career/sites.gd")
var errors: Array[String] = []

func expect(ok: bool, message: String):
	if not ok: errors.append(message)

func operate(h):
	h.start_day()
	for step in 4000:
		if h.phase < 0: return
		h.tick()
	errors.append("Calendar operating day did not reach dawn")

func commuter_count(day: int) -> int:
	var h := House.new("interchange")
	h.day = day
	h.start_day()
	var workers := 0
	for person in h.home.size():
		if h.person_role(person) == "Office worker": workers += 1
	return workers

func fair_day(site: String, day: int, open: bool):
	var h := House.new(site)
	h.day = day
	expect(h.demolish(1) and h.build_unit(3,"Café"), "The fair has an upstairs café")
	if not open: expect(h.toggle_stop(1), "The fair café can lose its lift service")
	operate(h)
	return h

func premium_hotel(day: int):
	var h := House.new()
	h.day = day
	h.rating = 2
	expect(h.build_unit(3,"Hotel") and h.set_rent(3,2), "A new premium hotel can accept fair delegates")
	operate(h)
	return h

func run() -> Array:
	for day in range(1,8):
		for site: String in Sites.IDS:
			var waterfront := site == "waterfront"
			var weekend := Sites.is_weekend(day)
			var baseline := (24 if weekend else 8) if waterfront else (9 if weekend else 0)
			expect(Sites.visitors(site,day) == baseline and Sites.event_name(site,day).is_empty()
				and Sites.venue_adjustment(site,day,"Shop") == 0 and Sites.hotel_adjustment(site,day) == 0,
				"Opening-week visitors, shop trade and hotel reservations match the original site")
			for employee in 10:
				var attends := not weekend or posmod(employee+day,10) < (2 if waterfront else 3)
				expect(Sites.attends(site,day,"Office",employee) == attends,"Opening-week office rosters are preserved")
	expect([Sites.season(1),Sites.season(28),Sites.season(29),Sites.season(57),Sites.season(85),Sites.season(113)]
		== ["Spring","Spring","Summer","Autumn","Winter","Spring"], "Four 28-day seasons follow the weekly calendar")
	expect(Sites.visitors("waterfront",29) == 16 and Sites.visitors("waterfront",85) == 4
		and commuter_count(29) < commuter_count(1) and commuter_count(85) < commuter_count(29),
		"Season changes bring real waterfront visitors and ease station office traffic")
	expect(Sites.event_name("interchange",11) == "Interchange Design Fair" and Sites.event_name("interchange",39) == Sites.event_name("interchange",11)
		and Sites.event_name("waterfront",20) == "Harbour Book Fair" and Sites.event_name("waterfront",48) == Sites.event_name("waterfront",20),
		"Both original site fairs recur on the same weekday in the next season")
	expect(Sites.calendar_note("interchange",10).contains("day 11, Thursday") and Sites.calendar_note("waterfront",20).contains("16 extra"),
		"The calendar previews the next fair and announces its attendance boost on the day")
	var station = fair_day("interchange",11,true)
	var closed = fair_day("interchange",11,false)
	expect(station.visitor_by_person.size() == 14 and station.receipt.visitor_sales == 196
		and closed.visitor_by_person.size() == 14 and closed.receipt.visitor_sales == 0 and closed.visitor_misses == 14,
		"Fourteen fair delegates buy lunch only when they can reach the café")
	var books = fair_day("waterfront",20,true)
	var ordinary = fair_day("waterfront",13,true)
	expect(books.visitor_by_person.size() == 40 and books.receipt.visitor_sales-ordinary.receipt.visitor_sales == 16*14,
		"The Saturday book fair brings 16 additional paying visitors through the real waterfront lifts")
	var hotel = premium_hotel(11)
	var quiet = premium_hotel(7)
	expect(hotel.operations.requesting[3] == quiet.operations.requesting[3]+6 and hotel.receipt.hotel_checkins > quiet.receipt.hotel_checkins
		and hotel.receipt.hotel_income > quiet.receipt.hotel_income, "Design-fair hotel enquiries convert to real paid premium room nights")
	var ongoing := House.new("waterfront")
	for i in 27: operate(ongoing)
	var restored = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(ongoing))))
	expect(restored != null and ongoing.day == 28,"A live tower can be shared across the season boundary")
	if restored != null:
		for i in 7:
			operate(ongoing)
			operate(restored)
			expect(ongoing.receipt == restored.receipt and ongoing.cash == restored.cash
				and Sites.calendar_note(ongoing.site_id,ongoing.day) == Sites.calendar_note(restored.site_id,restored.day),
				"A cross-month save replays complete receipts and the next event from the site and date")
	return errors
