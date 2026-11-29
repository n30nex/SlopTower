extends RefCounted
const House = preload("res://career/station_house.gd")
const NightShift = preload("res://career/night_shift.gd")
const Saves = preload("res://career/saves.gd")
var errors: Array[String] = []
var results := {}

func expect(ok: bool, message: String):
	if not ok: errors.append(message)

func operate(h, hotel: int) -> Dictionary:
	var opening_cash: int = h.cash
	if not h.start_day(): return {}
	var cleaning_transfers := {}
	var checkin_transfers := {}
	for tick in 4000:
		h.tick()
		if h.phase < 0: break
		if not h.cohort_started or h.phase not in [0,3]: continue
		for id in h.trips.size():
			if h.sim.ride_from[id] != NightShift.TRANSFER_FLOOR: continue
			if h.sim.state[id] not in [h.sim.WALK_IN,h.sim.QUEUED,h.sim.RIDING]: continue
			var person: int = h.trips[id][0]
			if h.home[person]!=hotel: continue
			if h.phase==0 and h.crew_by_person.has(person): cleaning_transfers[person] = true
			if h.phase==3 and person>=h.evening_guest_start: checkin_transfers[person] = true
	if h.phase >= 0: return {}
	var r: Dictionary = h.receipt
	expect(r.net==r.rents+r.sales-r.upkeep and h.cash==opening_cash+r.net,"The hotel scenario's statement and cash reconcile")
	return {"statement":r,"cleaners_at_interchange":cleaning_transfers.size(),"guests_at_interchange":checkin_transfers.size()}

func run() -> Array[String]:
	for site: String in House.Sites.IDS:
		var baseline := House.new(site)
		baseline.set_mode("night_shift")
		var upper := NightShift.HOTEL_FLOOR
		var hotel := baseline.layout.anchor(upper,NightShift.HOTEL_COLUMN)
		var bank: int = baseline.transport.extra_at(NightShift.BANK_COLUMN)
		expect(bank>=0 and not baseline.creative and baseline.floors_built==upper+1 and baseline.cash>=10000,
			"Both districts offer a furnished six-floor career with operating reserves")
		if bank<0: continue
		expect(baseline.rooms[hotel]=="Hotel" and baseline.occupancy[hotel]==NightShift.OPENING_GUESTS and
			baseline.stops[NightShift.TRANSFER_FLOOR] and not baseline.stops[upper] and baseline.utilities.demand(baseline)<=baseline.utilities.capacity(),
			"The hotel depends on the upper bank and starts with sufficient power")
		var saved: Dictionary = JSON.parse_string(JSON.stringify(Saves.snapshot(baseline)))
		var all_day = Saves.restore(saved)
		expect(all_day!=null,"The furnished scenario restores from a planning save")
		if all_day==null: continue
		var day_cost: int = baseline.transport.upkeep()
		expect(all_day.transport.set_bank_schedule(all_day,bank,0),"The player can extend the hotel shift during planning")
		var extra_cost: int = all_day.transport.upkeep()-day_cost
		var early := operate(baseline,hotel)
		var late := operate(all_day,hotel)
		expect(not early.is_empty() and not late.is_empty(),"Both hotel timetables settle through the next dawn")
		if early.is_empty() or late.is_empty(): continue
		var closed: Dictionary = early.statement
		var open: Dictionary = late.statement
		expect(early.cleaners_at_interchange>0 and early.cleaners_at_interchange==late.cleaners_at_interchange and
			closed.hotel_checkouts==NightShift.OPENING_GUESTS and closed.hotel_cleaned==NightShift.OPENING_GUESTS and closed.hotel_cleaned==open.hotel_cleaned,
			"Both shifts carry actual cleaners through floor 3, guests check out and rooms are turned over")
		expect(closed.hotel_checkins==0 and closed.hotel_income==0 and closed.hotel_unreachable>0,
			"Closing the upper bank at 17:00 leaves evening hotel reservations unpaid")
		expect(open.hotel_unreachable==0 and open.hotel_checkins==closed.hotel_unreachable and open.hotel_checkins==late.guests_at_interchange and
			open.hotel_income==open.hotel_checkins*House.ROOMS.Hotel[2],
			"All-day service delivers the evening guests via the transfer floor and collects each room charge once")
		expect(open.sales==closed.sales and open.rents-open.hotel_income==closed.rents and extra_cost>0 and
			open.upkeep-closed.upkeep==extra_cost and open.net-closed.net==open.hotel_income-extra_cost and open.net>closed.net,
			"The schedule's profit gain equals recovered bookings less additional lift operating cost")
		results[site] = {"cleaners_transferred":late.cleaners_at_interchange,"checkouts":open.hotel_checkouts,"cleaned":open.hotel_cleaned,
			"daytime_checkins":closed.hotel_checkins,"all_day_checkins":open.hotel_checkins,"hotel_income":open.hotel_income,
			"additional_upkeep":extra_cost,"profit_before":closed.net,"profit_after":open.net}
	return errors
