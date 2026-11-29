extends RefCounted
const House = preload("res://career/station_house.gd")
const OpenHouse = preload("res://career/open_house.gd")
const Saves = preload("res://career/saves.gd")

var errors: Array[String] = []
var results := {}
var site_name := ""

func expect(ok: bool, message: String):
	if not ok: errors.append("%s — %s" % [site_name,message])

func restored(h):
	return Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))

func operate(h, condo: int) -> Dictionary:
	var opening_cash: int = h.cash
	expect(h.start_day(),"The tower opens for its scheduled day")
	if h.phase < 0: return {}
	var buyers: Array[int] = []
	var owners: Array[int] = []
	for person in h.home.size():
		if h.home[person] != condo: continue
		match h.person_role(person):
			"Homebuyer": buyers.append(person)
			"Condo owner": owners.append(person)
	var riding_phases := {}
	var visited := false
	var returned := false
	var owners_out := 0
	var owners_home := 0
	for tick in 4000:
		var phase: int = h.phase
		h.tick()
		if h.phase < 0: break
		if not buyers.is_empty() and h.cohort_started and phase in [1,2] and not riding_phases.has(phase):
			for trip in h.trips.size():
				if h.trips[trip][0] == buyers[0] and h.sim.state[trip] == h.sim.RIDING:
					expect(h.sim.access[trip] == h.sim.PUBLIC_ROUTE and h.sim.bank_for[trip] == 0,
						"The buyer rides the public street lift")
					riding_phases[phase] = true
					break
		if phase == h.phase: continue
		if phase == 1 and not buyers.is_empty(): visited = h.current_unit[buyers[0]] == condo
		if phase == 2 and not buyers.is_empty(): returned = visited and h.current_unit[buyers[0]] == 0
		if phase == 3 and not buyers.is_empty():
			expect(not h.condos.owned(condo) and h.condos.proceeds == 0,
				"Completing the viewing leaves the sale pending until the nightly statement")
		for person: int in owners:
			if phase == 0 and h.current_unit[person] == 0: owners_out += 1
			if phase == 3 and h.current_unit[person] == condo: owners_home += 1
	expect(h.phase < 0,"The day reaches the next planning period")
	if h.phase >= 0: return {}
	var r: Dictionary = h.receipt
	expect(r.net == r.rents+r.sales+r.condo_sales+r.condo_dues-r.upkeep and h.cash == opening_cash+r.net,
		"The closing proceeds, dues and operating entries reconcile to cash")
	expect(r.condo_upkeep == House.CondoMarket.ROOM[3],"One condo incurs its daily operating expense")
	return {"statement":r,"bookings":buyers.size(),"lift_legs":riding_phases.size(),"visited":visited,"returned":returned,
		"owners":owners.size(),"owners_out":owners_out,"owners_home":owners_home,"owner_trips":h.attempted[condo]}

func run() -> Array[String]:
	for site: String in House.Sites.IDS:
		var baseline := House.new(site)
		baseline.set_mode("open_house")
		check_site(baseline)
	return errors

func check_site(closed):
	site_name = House.Sites.title(closed.site_id)
	var floor := OpenHouse.CONDO_FLOOR
	var condo: int = closed.layout.anchor(floor,OpenHouse.CONDO_COLUMN)
	var furnished: bool = closed.floors_built == floor+1 and closed.rooms[condo] == "Condo"
	expect(furnished and closed.day == 1 and closed.phase < 0 and not closed.creative,
		"The career starts at dawn with the furnished fifth-floor home")
	if not furnished: return
	expect(not closed.condos.owned(condo) and closed.occupancy[condo] == 0 and not closed.stops[floor] and
		closed.layout.lift_top == floor and closed.can_toggle_stop(floor) and closed.utilities.demand(closed) <= closed.utilities.capacity(),
		"The vacant home has adequate power and a closed landing the player can afford to reopen")
	var price: int = closed.condos.asking(closed,condo)
	expect(price == House.CondoMarket.ASKING[1],"The advertised home starts at the standard asking price")
	var served = restored(closed)
	expect(served != null,"The unsold listing survives a dawn save")
	if served == null: return
	var opening_cash: int = closed.cash
	expect(served.toggle_stop(floor) and served.cash == opening_cash-House.Transport.STOP_COST,
		"Opening the floor-five street lift stop charges its posted construction price")
	var blocked := operate(closed,condo)
	var tour := operate(served,condo)
	if blocked.is_empty() or tour.is_empty(): return
	var no_sale: Dictionary = blocked.statement
	var signed: Dictionary = tour.statement
	expect(blocked.bookings == 1 and not blocked.visited and not blocked.returned and blocked.lift_legs == 0 and
		closed.condos.missed_trips == 1 and no_sale.condo_closings == 0 and no_sale.condo_sales == 0 and no_sale.condo_dues == 0 and
		not closed.condos.owned(condo) and closed.occupancy[condo] == 0,
		"The closed landing leaves an actual appointment stranded and the title available")
	expect(tour.bookings == 1 and tour.visited and tour.returned and tour.lift_legs == 2 and served.condos.missed_trips == 0 and
		signed.condo_closings == 1 and signed.condo_sales == price and signed.condo_dues == 0 and served.occupancy[condo] == 2,
		"One buyer rides both directions, signs at the advertised price and moves in a two-person household")
	expect(no_sale.rents == signed.rents and no_sale.sales == signed.sales and no_sale.upkeep == signed.upkeep and
		signed.net-no_sale.net == price and served.cash-closed.cash == price-House.Transport.STOP_COST,
		"The first-day cash difference equals the single closing less the price of the stop")
	var deed = restored(served)
	expect(deed != null and deed.condos.deeds.get(condo,{}) == {"price":price,"day":1} and
		deed.occupancy[condo] == 2 and deed.receipt == served.receipt,
		"The sale date, price, household and closing statement survive a save")
	if deed == null: return
	var owner_trips := 0
	var dues := 0
	for day in [2,3]:
		var follow := operate(deed,condo)
		if follow.is_empty(): return
		expect(follow.bookings == 0 and follow.owners == 2 and follow.owners_out == 2 and follow.owners_home == 2 and
			follow.owner_trips == 4 and deed.missed[condo] == 0, "Both owners leave for work and return on day %d" % day)
		expect(follow.statement.condo_sales == 0 and follow.statement.condo_closings == 0 and
			follow.statement.condo_dues == House.CondoMarket.DUES and deed.condos.owned(condo),
			"One household pays dues on day %d and retains its title" % day)
		owner_trips += follow.owner_trips
		dues += follow.statement.condo_dues
	expect(closed.toggle_stop(floor) and closed.set_rent(condo,0),
		"After missing day one, the player can reopen the stop and lower the asking price")
	var retry := operate(closed,condo)
	if retry.is_empty(): return
	expect(retry.visited and retry.returned and retry.statement.condo_closings == 1 and
		retry.statement.condo_sales == House.CondoMarket.ASKING[0] and retry.statement.condo_dues == 0,
		"The next day's affordable relisting closes through an ordinary viewing")
	results[closed.site_id] = {"opening_cash":opening_cash,"stop_cost":House.Transport.STOP_COST,"closed_net":no_sale.net,
		"open_net":signed.net,"closed_sales":no_sale.condo_sales,"open_sales":signed.condo_sales,"tour_lift_legs":tour.lift_legs,
		"owners":served.occupancy[condo],"owner_trips_days_2_3":owner_trips,"dues_days_2_3":dues,"daily_condo_upkeep":signed.condo_upkeep,
		"retry_sale_day_2":retry.statement.condo_sales}
