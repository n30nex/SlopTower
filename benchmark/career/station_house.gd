extends RefCounted
const Transit = preload("res://simulation.gd")
const Sites = preload("res://career/sites.gd")
const HotelService = preload("res://career/operations.gd")
const Transport = preload("res://career/transport.gd")
const Growth = preload("res://career/growth.gd")
const Venues = preload("res://career/venues.gd")
const Credit = preload("res://career/credit.gd")
const CondoMarket = preload("res://career/condos.gd")
const Utilities = preload("res://career/utilities.gd")
const Maintenance = preload("res://career/maintenance.gd")
const Plan = preload("res://career/floor_plan.gd")
const NightShift = preload("res://career/night_shift.gd")
const OpenHouse = preload("res://career/open_house.gd")
const ServiceCall = preload("res://career/service_call.gd")
const RushHour = preload("res://career/rush_hour.gd")
const TenantQuery = preload("res://career/tenant_query.gd")
const Substructure = preload("res://career/substructure.gd")
const ConcourseTraffic = preload("res://career/concourse_traffic.gd")
const TransitExchange = preload("res://career/transit_exchange.gd")
const FourthNight = preload("res://career/fourth_night.gd")
const CivicInspection = preload("res://career/civic_inspection.gd")
const InspectionDay = preload("res://career/inspection_day.gd")
const LEVELS := Growth.MAX_LEVELS
const PHASES := ["Morning arrivals", "Lunch at the café", "Back to work", "Evening departures", "Overnight"]
const DEPARTURES := [420, 705, 795, 1040]
const DAWN := 360
const NEXT_DAWN := 1800
const ROOMS := {
	"Office": [3200, 18, 58, 80],
	"Apartment": [2600, 10, 82, 65],
	"Condo": CondoMarket.ROOM,
	"Café": [1900, 0, 0, 70],
	"Hotel": [4000, 14, 95, 150],
	"Shop": Venues.SHOP_ROOM,
	"Music Hall": Venues.HALL_ROOM}
const PRICES := ["Value", "Standard", "Premium"]
const RATE := [0.78, 1.0, 1.30]
var rooms: Array[String] = []
var rent := PackedInt32Array()
var occupancy := PackedInt32Array()
var satisfaction := PackedInt32Array()
var findings: Array[String] = []
var stops: Array[bool] = []
var stairs: Array[bool] = []
var floors_built := 3
var cars := 1
var cash := 16500
var day := 1
var rating := 1
var phase := -1
var clock_minute := DAWN
var cohort_started := false
var sim
var trips: Array = []
var home := PackedInt32Array()
var current_unit := PackedInt32Array()
var visits := PackedInt32Array()
var wait_total := PackedInt32Array()
var attempted := PackedInt32Array()
var missed := PackedInt32Array()
var summary := "Plan the morning, then open the station."
var receipt := {}
var site_id := "interchange"
var creative := false
var layout := Plan.new()
var operations := HotelService.new(Plan.SLOTS)
var transport := Transport.new(LEVELS)
var venues := Venues.new()
var credit := Credit.new()
var condos := CondoMarket.new()
var utilities := Utilities.new()
var maintenance := Maintenance.new()
var tenant_query := TenantQuery.new()
var substructure := Substructure.new()
var concourse := ConcourseTraffic.new()
var civic := CivicInspection.new()
var night_stage := 0
var crew_by_person := {}
var visitor_by_person := {}
var evening_guest_start := 0
var service_misses := 0
var visitor_misses := 0
var visitor_sales := 0
var visitor_purchases := PackedInt32Array()
var day_cafes: Array[int] = []
var dawn_checkpoint := {}
var elapsed_ticks := 0
var live_build_events: Array[Dictionary] = []
var opening_tomorrow := {} # Installed room -> initial occupancy when its first service day opens.
var service_build_spend := 0
var service_floor_count := 0
var service_deck_upkeep := 0
var service_hotel_wages := 0

func _init(site := "interchange"):
	site_id = site if site in Sites.IDS else "interchange"
	rooms.resize(Plan.SLOTS)
	rooms.fill("Empty")
	findings.resize(rooms.size())
	findings.fill("No journeys recorded yet.")
	rent.resize(rooms.size())
	rent.fill(1)
	occupancy.resize(rooms.size())
	satisfaction.resize(rooms.size())
	satisfaction.fill(75)
	stops.resize(LEVELS)
	stairs.resize(LEVELS)
	for f in floors_built:
		stops[f] = true
	rooms[0] = "Lobby"
	rooms[1] = "Café"
	rooms[2] = "Apartment"
	rooms[4] = "Office"
	rooms[5] = "Office"
	occupancy[2] = 8
	occupancy[4] = 15
	occupancy[5] = 15
	Sites.configure(self, site_id)
	layout.lift_top = floors_built-1
	sim = make_transit([])

func make_transit(itinerary: Array):
	var grade := 4 if creative else rating-1
	var settings := {"floors": LEVELS, "population": itinerary.size(), "wave_size": maxi(1, itinerary.size()),
		"district_height": LEVELS, "cars_per_district": cars, "car_capacity": Growth.LOCAL_SEATS[grade],
		"floors_per_second": 1, "door_seconds": 3, "served_stops": stops.duplicate(), "stairs_above": stairs.duplicate()}
	transport.configure(settings)
	transport.configure_extra(settings,self)
	if transport.built():
		settings.express_capacity = Growth.EXPRESS_SEATS[grade]
		settings.transfer_walk_seconds = ceili(absf(layout.express_x()-layout.lift_x())/1.5)
	return Transit.new("baseline", 4061, settings, itinerary)

func set_mode(mode: String):
	creative = mode in ["creative","example","creative_plot"]
	if mode in ["plot","creative_plot"]:
		civic.cancel(self)
		layout.blank(self)
		summary = "Click or drag a street lobby to start your tower."
		sim = make_transit([])
	elif mode == "example":
		Growth.example(self)
		layout.lift_top = floors_built-1
	elif mode == "night_shift":
		NightShift.setup(self)
	elif mode == "open_house":
		OpenHouse.setup(self)
	elif mode == "service_call":
		ServiceCall.setup(self)
	elif mode == "rush_hour":
		RushHour.setup(self)
	elif mode == "transit_exchange":
		TransitExchange.setup(self)
	elif mode == "fourth_night":
		FourthNight.setup(self)
	elif mode == "inspection_day":
		InspectionDay.setup(self)
	else: sim = make_transit([])

func units_in_use() -> Array:
	var units := []
	for f in floors_built: units.append_array(layout.units_on(f))
	return units

func can_afford(cost: int) -> bool:
	return creative or cash >= cost

static func money(value: int) -> String:
	var digits := str(absi(value))
	var split := digits.length()-3
	while split > 0:
		digits = digits.insert(split,",")
		split -= 3
	return ("-$" if value < 0 else "$")+digits

func floor_limit() -> int:
	return LEVELS if creative else int(Growth.LIMITS[rating-1])

func rating_text() -> String:
	return Growth.next_goal(self)

func can_build_hotel() -> bool:
	return can_build_kind("Hotel")

func room_unlock_rating(kind: String) -> int:
	match kind:
		"Shop", "Hotel": return 2
		"Music Hall": return 3
	return 1

func can_build_kind(kind: String) -> bool:
	return ROOMS.has(kind) and (creative or rating >= room_unlock_rating(kind))

func purchase(cost: int, quoted_placement := false) -> bool:
	if (phase != -1 and not quoted_placement) or not can_afford(cost):
		return false
	if not creative: cash -= cost
	return true

func build_unit(unit: int, kind: String) -> bool:
	if unit <= 0 or unit >= rooms.size() or not layout.street_ready(self) or rooms[unit] != "Empty" or not ROOMS.has(kind):
		return false
	var f := Plan.floor_of(unit)
	var col := layout.column_of(unit)
	var tiles: int = 4 if unit < Plan.ORIGINAL else Plan.WIDTH[kind]
	if f >= floors_built or unit != layout.anchor(f,col) or not layout.available(self,f,col,col+tiles) or not can_build_kind(kind):
		return false
	if not purchase(ROOMS[kind][0]):
		return false
	install_unit(unit,kind,tiles)
	return true

func install_unit(unit: int, kind: String, tiles: int):
	if kind=="Music Hall": venues.forecasts.clear()
	layout.remember(unit,tiles)
	rooms[unit] = kind
	occupancy[unit] = 0 if kind in ["Hotel","Condo"] else ceili(ROOMS[kind][1] * 0.55)
	operations.dirty[unit] = 0
	rent[unit] = 1
	satisfaction[unit] = 70
	findings[unit] = "Newly opened."
	if phase>=0:
		opening_tomorrow[unit]=occupancy[unit]
		occupancy[unit]=0
		findings[unit]="Fitting out. Opens tomorrow."

func demolish(unit: int) -> bool:
	if unit <= 0 or unit >= rooms.size() or rooms[unit] == "Empty" or condos.owned(unit) or not purchase(Plan.CLEAR_COST):
		return false
	clear_unit(unit)
	return true

func clear_unit(unit: int):
	if condos.owned(unit): return
	maintenance.remove_unit(unit)
	civic.remove_room(unit)
	layout.forget(unit)
	rooms[unit] = "Empty"
	occupancy[unit] = 0
	operations.dirty[unit] = 0
	venues.forget(self,unit)
	findings[unit] = "Available to build."

func next_floor_price() -> int:
	var top := floors_built-1
	return layout.deck_cost(layout.left[top],layout.right[top],true)

func add_floor() -> bool:
	if not layout.street_ready(self) or floors_built >= floor_limit() or not purchase(next_floor_price()):
		return false
	layout.left[floors_built] = layout.left[floors_built-1]
	layout.right[floors_built] = layout.right[floors_built-1]
	floors_built += 1
	return true

func copy_floor_price(f: int) -> int:
	if f <= 0 or f >= floors_built or floors_built >= floor_limit(): return -1
	if not layout.covers(floors_built-1,layout.left[f],layout.right[f]): return -1
	if stops[f]:
		var col := floori(layout.lift_x()/Plan.TILE)
		if not layout.covers(f,col,col+1) or transport.extra_blocks(col,layout.lift_top+1,floors_built): return -1
	var cost := layout.deck_cost(layout.left[f],layout.right[f],true) + (250 if stops[f] else 0)
	for unit: int in layout.units_on(f):
		var kind := rooms[unit]
		if kind != "Empty":
			if not can_build_kind(kind): return -1
			cost += int(ROOMS[kind][0])
	return cost

func copy_floor(f: int) -> bool:
	var cost := copy_floor_price(f)
	if cost < 0 or not purchase(cost): return false
	var new_floor := floors_built
	floors_built += 1
	layout.left[new_floor] = layout.left[f]
	layout.right[new_floor] = layout.right[f]
	stops[new_floor] = stops[f]
	if stops[f]: layout.lift_top = new_floor
	for source: int in layout.units_on(f):
		var kind := rooms[source]
		if kind == "Empty": continue
		var dest := layout.anchor(new_floor,layout.column_of(source))
		install_unit(dest,kind,layout.width(source))
		rent[dest] = rent[source]
	if stops[new_floor]: transport.refresh_planning_service(self)
	return true

func can_toggle_stop(f: int) -> bool:
	if phase >= 0 or f <= 0 or f >= floors_built or not layout.lift_installed: return false
	var col := floori(layout.lift_x()/Plan.TILE)
	if f > layout.lift_top and transport.extra_blocks(col,layout.lift_top+1,f): return false
	return layout.covers(f,col,col+1) and (stops[f] or can_afford(Transport.STOP_COST))

func toggle_stop(f: int) -> bool:
	if not can_toggle_stop(f) or not purchase(0 if stops[f] else Transport.STOP_COST): return false
	stops[f] = not stops[f]
	if stops[f]: layout.lift_top = maxi(f,layout.lift_top)
	transport.refresh_planning_service(self)
	return true

func add_stair(f: int) -> bool:
	if phase>=0 or f < 1 or f >= floors_built: return false
	var col := clampi(-4,layout.left[f],layout.right[f]-1)
	var placed := layout.apply(self,"Stairs",Vector2i(col,f),Vector2i(col,f))
	if placed.ok and col == -4: layout.stair_columns[f-1] = Plan.DEFAULT_COLUMN
	return placed.ok

func add_car() -> bool:
	if not layout.lift_installed or cars >= 3 or not purchase(2700):
		return false
	cars += 1
	transport.refresh_planning_service(self)
	return true

func set_rent(unit: int, band: int) -> bool:
	if phase != -1 or unit < 0 or unit >= rooms.size() or rooms[unit] not in ["Office","Apartment","Hotel","Condo"] or condos.owned(unit) or band < 0 or band > 2:
		return false
	rent[unit] = band
	return true

func set_housekeeping(count: int) -> bool:
	if phase != -1 or count < 0 or count > HotelService.MAX_CREW:
		return false
	operations.crew = count
	return true

func set_technicians(count: int) -> bool:
	return maintenance.set_crew(self,count)

func hotel_status(unit: int) -> String:
	if unit < 0 or unit >= rooms.size() or rooms[unit] != "Hotel": return ""
	return operations.status(self, unit)

func venue_status(unit: int) -> String:
	return venues.status(self,unit)

func person_role(person: int) -> String:
	if person>=0 and person==civic.person: return "City inspector"
	if concourse.by_person.has(person):
		return "Rail passenger" if concourse.by_person[person].kind==ConcourseTraffic.PLATFORM else "Garage visitor"
	if maintenance.by_person.has(person): return "Repair technician"
	if condos.viewing_by_person.has(person): return "Homebuyer"
	if crew_by_person.has(person): return "Housekeeper"
	if visitor_by_person.has(person): return "Visitor"
	match venues.kind_for_person(person):
		"Shop": return "Shopper"
		"Music Hall": return "Concertgoer"
	if person < 0 or person >= home.size(): return "Traveler"
	match rooms[home[person]]:
		"Hotel": return "Hotel guest"
		"Office": return "Office worker"
		"Apartment": return "Resident"
		"Condo": return "Condo owner"
	return "Traveler"

func mobility_for(person: int) -> int:
	if person>=0 and person==civic.person: return Transit.PUBLIC_ROUTE
	if concourse.by_person.has(person): return Transit.PUBLIC_ROUTE
	if person < 0 or person >= home.size() or crew_by_person.has(person) or maintenance.by_person.has(person): return Transit.GENERAL_ROUTE
	if visitor_by_person.has(person) or venues.destinations.has(person) or condos.viewing_by_person.has(person): return Transit.PUBLIC_ROUTE
	var kind := rooms[home[person]]
	if kind == "Hotel": return Transit.STEP_FREE_ROUTE
	if kind == "Condo": return Transit.PUBLIC_ROUTE
	if kind == "Office" and phase in [1,2]: return Transit.PUBLIC_ROUTE
	return Transit.GENERAL_ROUTE

func start_day() -> bool:
	if phase != -1 or not layout.street_ready(self):
		return false
	# Loading at runtime avoids a circular preload with the save reader.
	dawn_checkpoint = load("res://career/saves.gd").planning_snapshot(self)
	elapsed_ticks = 0
	service_floor_count=floors_built
	service_deck_upkeep=stairs.count(true)*8
	for f in service_floor_count: service_deck_upkeep+=ceili(58.0*(layout.right[f]-layout.left[f])/8)
	service_hotel_wages=operations.wages(self)
	visits.resize(rooms.size())
	visits.fill(0)
	visitor_purchases.resize(rooms.size())
	visitor_purchases.fill(0)
	wait_total.resize(rooms.size())
	wait_total.fill(0)
	attempted.resize(rooms.size())
	attempted.fill(0)
	missed.resize(rooms.size())
	missed.fill(0)
	home.clear()
	current_unit.clear()
	crew_by_person.clear()
	visitor_by_person.clear()
	service_misses = 0
	visitor_misses = 0
	visitor_sales = 0
	for unit: int in units_in_use():
		for person in occupancy[unit]:
			if rooms[unit] != "Hotel" and not Sites.attends(site_id, day, rooms[unit], person):
				continue
			home.append(unit)
			current_unit.append(unit if rooms[unit] in ["Apartment","Hotel","Condo"] else 0)
	operations.assign_workers(self)
	for worker in operations.crew:
		var target := operations.assigned_unit[worker]
		if target >= 0:
			crew_by_person[home.size()] = worker
			home.append(target)
			current_unit.append(0)
	day_cafes.clear()
	for unit: int in units_in_use():
		if rooms[unit] == "Café": day_cafes.append(unit)
	if not day_cafes.is_empty():
		for i in Sites.visitors(site_id,day):
			var cafe := day_cafes[(day+i)%day_cafes.size()]
			visitor_by_person[home.size()] = cafe
			home.append(cafe)
			current_unit.append(0)
	venues.prepare(self)
	condos.prepare(self)
	maintenance.prepare(self)
	concourse.prepare(self)
	civic.prepare(self)
	evening_guest_start = home.size()
	night_stage = 0
	phase = 0
	utilities.begin_day(self)
	clock_minute = DAWN
	cohort_started = false
	trips.clear()
	sim = make_transit([])
	tenant_query.begin_day(self)
	return true

func activity() -> String:
	if phase < 0: return "Planning"
	if phase == 4:
		if venues.has_show:
			if night_stage == 0 and cohort_started: return "Concert arrivals"
			if night_stage == 1: return "Audience departures" if cohort_started else "Evening performance"
		return "Overnight" if clock_minute >= 1200 else "Evening at home"
	if cohort_started: return PHASES[phase]
	return ["Before opening", "Morning at work", "Lunch service", "Afternoon at work"][phase]

func nearest_cafe(unit: int) -> int:
	var best := -1
	var distance := INF
	for i: int in day_cafes:
		var candidate := absf(Plan.floor_of(i)-Plan.floor_of(unit))*48 + absf(layout.center(i)-layout.center(unit))/Plan.TILE
		if candidate < distance:
			distance = candidate
			best = i
	return best

func begin_phase():
	cohort_started = true
	trips = []
	var itinerary: Array = []
	if phase == 3:
		for unit: int in units_in_use():
			if rooms[unit] == "Hotel" and not opening_tomorrow.has(unit):
				for i in operations.reserve(self, unit):
					home.append(unit)
					current_unit.append(0)
	for person in home.size():
		var unit := home[person]
		var kind := rooms[unit]
		var source := current_unit[person]
		var target := source
		if person==civic.person:
			target = civic.target(self,source)
		elif concourse.by_person.has(person):
			target = concourse.target(self,person,source)
		elif condos.viewing_by_person.has(person):
			target = condos.target(person,source,phase)
		elif venues.destinations.has(person):
			target = venues.target(person,source,phase,night_stage)
		elif crew_by_person.has(person) or maintenance.by_person.has(person):
			if phase == 0: target = unit
			elif phase == 3: target = 0
		elif visitor_by_person.has(person):
			if phase == 0: target = unit
			elif phase == 1: target = 0
		elif kind == "Hotel":
			if phase == 0: target = 0
			elif phase == 3 and person >= evening_guest_start: target = unit
		else:
			match phase:
				0:
					if kind == "Office": target = unit
					if kind in ["Apartment","Condo"]: target = 0
				1:
					if kind == "Office" and source == unit and person % 5 != 0:
						var cafe := nearest_cafe(unit)
						if cafe != -1: target = cafe
				2:
					if kind == "Office" and rooms[source] == "Café": target = unit
				3:
					target = 0 if kind == "Office" else unit
		if source == target:
			continue
		trips.append([person, source, target])
		var entrance_walk := extra_walk(source)
		var exit_walk := extra_walk(target)
		itinerary.append([Plan.floor_of(source), Plan.floor_of(target), person, mobility_for(person), entrance_walk, exit_walk,
			layout.center(source), layout.center(target), crew_by_person.has(person) or maintenance.by_person.has(person)])
	var old = sim
	sim = make_transit(itinerary)
	sim.inherit_car_positions(old)
	tenant_query.begin_cohort(self)

func extra_walk(unit: int) -> int:
	var distance := absf(layout.center(unit)-layout.lift_x())
	return ceili(maxf(0.0,distance-2*Plan.TILE)/1.5)

func tick():
	if phase < 0:
		return
	elapsed_ticks += 1
	clock_minute = mini(NEXT_DAWN, clock_minute + 2)
	concourse.advance(self)
	operations.clean(self)
	maintenance.work(self)
	if phase == 4 and (not venues.has_show or night_stage == 2):
		if clock_minute >= NEXT_DAWN: settle()
		return
	if not cohort_started:
		var departure: int
		if phase == 4: departure = Venues.DOORS if night_stage == 0 else Venues.ENCORE_END
		else: departure = DEPARTURES[phase]
		if clock_minute < departure: return
		begin_phase()
	# Larger buildings cover more lift travel per clock interval. Every substep
	# still uses the same FIFO dispatcher, door dwell and recorded traveler states.
	var ticks_per_interval := maxi(1, ceili(service_floor_count/12.0))
	for step in ticks_per_interval:
		if sim.finished(): break
		sim.tick()
		register_arrivals()
	if sim.finished():
		if phase == 4: night_stage += 1
		else: phase += 1
		cohort_started = false

func register_arrivals():
	# Record each check-in or checkout when that traveler reaches the
	# destination. A busy lift elsewhere must not hold today's cleaning jobs.
	for id: int in sim.settled_this_tick:
		var trip: Array = trips[id]
		var person: int = trip[0]
		var unit := home[person]
		var reached: bool = sim.state[id] == sim.DONE
		tenant_query.settled(self,id,person,reached)
		if reached: current_unit[person] = trip[2]
		if person==civic.person:
			civic.arrive(self,reached,sim.wait_seconds[id])
			continue
		if concourse.by_person.has(person):
			concourse.complete(self,person,reached)
			continue
		if maintenance.by_person.has(person):
			maintenance.arrive(self,person,trip[2],reached)
			continue
		if condos.viewing_by_person.has(person):
			condos.arrive(person,trip[2],reached,sim.wait_seconds[id])
			continue
		if venues.destinations.has(person):
			venues.complete(person,trip[2],reached,clock_minute)
			continue
		if crew_by_person.has(person):
			if not reached: service_misses += 1
			operations.on_site[crew_by_person[person]] = int(phase == 0 and reached)
			continue
		if visitor_by_person.has(person):
			if not reached: visitor_misses += 1
			elif phase == 0:
				visits[unit] += 1
				visitor_purchases[unit] += 1
				visitor_sales += 14
			continue
		attempted[unit] += 1
		if rooms[unit] == "Hotel":
			if phase == 0 and reached: operations.checkout(self,unit)
			elif phase == 3: operations.checkin(self,unit,reached)
		if not reached:
			missed[unit] += 1
			continue
		wait_total[unit] += sim.wait_seconds[id]
		if phase == 1 and rooms[trip[2]] == "Café":
			visits[trip[2]] += 1

func settle():
	var rents := 0
	var office_rent := 0
	var apartment_rent := 0
	var trade := 0
	var utility_loss := 0
	var visitor_receipts := 0
	var wages := service_hotel_wages
	var upkeep: int = (cars * 110 if layout.lift_installed else 0) + wages + maintenance.crew*Maintenance.WAGE + transport.upkeep() + credit.interest() + utilities.upkeep()
	upkeep += service_deck_upkeep
	var hotel_income := 0
	var condo_upkeep := 0
	var quality_total := 0
	var leased := 0
	var lost := service_misses + visitor_misses + maintenance.misses
	var population := 0
	for unit: int in units_in_use():
		var kind := rooms[unit]
		if opening_tomorrow.has(unit) or not ROOMS.has(kind):
			continue
		upkeep += ROOMS[kind][3]
		if Venues.CAPACITY.has(kind):
			var gross := venues.gross(unit)
			var supplied := utilities.collected(unit,gross)
			var collected := maintenance.collect(unit,supplied)
			venues.records[unit].proceeds = collected
			if kind=="Music Hall": venues.programs.finish(self,unit,venues.records[unit])
			utility_loss += gross-supplied
			trade += collected
			findings[unit] = venues.result(unit)
			continue
		if kind == "Café":
			var gross := visits[unit]*14
			var supplied := utilities.collected(unit,gross)
			var collected := maintenance.collect(unit,supplied)
			utility_loss += gross-supplied
			trade += collected
			if visits[unit] > 0:
				visitor_receipts += roundi(float(collected)*visitor_purchases[unit]/visits[unit])
			findings[unit] = "%d paying visits" % visits[unit]
			continue
		var report := tenant_query.scorecard(self,unit)
		var duration: int = report.mean_s
		var failures: float = report.failures
		var show_noise: int = report.show_noise
		var score: int = report.score
		if kind=="Condo":
			satisfaction[unit] = score
			condos.settle(self,unit,satisfaction[unit])
			condo_upkeep += CondoMarket.ROOM[3]
			lost += missed[unit]
			population += occupancy[unit]
			if condos.owned(unit):
				quality_total += satisfaction[unit]
				leased += 1
			continue
		satisfaction[unit] = score
		quality_total += score
		leased += 1
		if kind == "Hotel":
			var gross := roundi(operations.arrived[unit] * ROOMS[kind][2] * RATE[rent[unit]])
			var supplied := utilities.collected(unit,gross)
			var nightly := maintenance.collect(unit,supplied)
			utility_loss += gross-supplied
			hotel_income += nightly
			rents += nightly
			population += occupancy[unit]
			lost += missed[unit]
			findings[unit] = "%d checked in · %d cleaned · %d turned away" % [operations.arrived[unit],operations.cleaned[unit],operations.denied[unit]+operations.route_losses[unit]]
			if show_noise: findings[unit] += " · late music −%d" % show_noise
			continue
		var gross := roundi(occupancy[unit] * ROOMS[kind][2] * RATE[rent[unit]] * (1.0 - failures))
		var supplied := utilities.collected(unit,gross)
		var collected := maintenance.collect(unit,supplied)
		utility_loss += gross-supplied
		rents += collected
		if kind=="Office": office_rent += collected
		elif kind=="Apartment": apartment_rent += collected
		var change := 0
		if score >= 86: change = 2
		elif score >= 72: change = 1
		elif score < 48: change = -3
		if rent[unit] == 0 and score >= 60: change += 1
		var lost_renewal := tenant_query.renewal_loss(unit)
		change -= lost_renewal
		var previous := occupancy[unit]
		occupancy[unit] = clampi(previous + change, 0, ROOMS[kind][1])
		population += occupancy[unit]
		lost += missed[unit]
		var mean_wait := "%d s mean wait" % duration
		findings[unit] = report.reason if report.reason==mean_wait else "%s · %s" % [report.reason,mean_wait]
		findings[unit] += " · %d s p95 · %d missed trips" % [report.p95_s,missed[unit]]
		if report.people>0: findings[unit] += " · %d/%d high stress" % [report.high,report.people]
		if lost_renewal: findings[unit] += " · 1 renewal lost to stress"
		var difference := occupancy[unit] - previous
		if difference > 0: findings[unit] += " · %d moved in" % difference
		if difference < 0: findings[unit] += " · %d moved out" % -difference
		if report.cafe_noise: findings[unit] += " · café noise"
		if show_noise: findings[unit] += " · late music −%d" % show_noise
	var venue_totals := venues.totals()
	lost += venue_totals.venue_unreachable + condos.missed_trips
	visitor_sales = visitor_receipts
	concourse.close()
	var concourse_ledger := concourse.ledger()
	if not concourse_ledger.is_empty():
		trade += concourse_ledger.parking_fees+concourse_ledger.rail_receipts
		upkeep += concourse_ledger.concourse_upkeep
		lost += concourse_ledger.concourse_missed
	var civic_statement := civic.settle()
	if not civic_statement.is_empty() and civic.last.code in ["no_outbound","no_return"]: lost+=1
	var operating_net := rents + trade + condos.dues - upkeep
	var net := operating_net + condos.proceeds + int(civic_statement.get("civic_grant",0))
	cash += net
	var average := quality_total / maxi(1, leased)
	rating = Growth.earned(rating,population,average,operating_net,service_floor_count)
	receipt = {"day":day, "rents":rents,"sales":trade,"upkeep":upkeep,"net":net,"quality":average,"unreachable":lost,"population":population}
	if service_build_spend>0: receipt["service_construction"]=service_build_spend
	receipt.merge(venue_totals)
	receipt.merge(venues.programs.totals())
	receipt.merge(concourse_ledger)
	receipt.merge(civic_statement)
	maintenance.inspect(self)
	receipt.merge(maintenance.ledger())
	receipt.merge({"office_rent":office_rent,"apartment_rent":apartment_rent})
	if condo_upkeep>0:
		receipt.merge({"condo_sales":condos.proceeds,"condo_dues":condos.dues,"condo_closings":condos.closings,"condo_upkeep":condo_upkeep})
	receipt.merge({"hotel_income":hotel_income,"housekeeping":wages,"interest":credit.interest(),
		"utility_upkeep":utilities.upkeep(),"utility_lost_sales":utility_loss,"hotel_checkins":0,
		"hotel_checkouts":0,"hotel_cleaned":0,"hotel_denied":0,"hotel_unreachable":0,"visitor_sales":visitor_sales})
	for unit: int in units_in_use():
		receipt.hotel_checkins += operations.arrived[unit]
		receipt.hotel_checkouts += operations.departed[unit]
		receipt.hotel_cleaned += operations.cleaned[unit]
		receipt.hotel_denied += operations.denied[unit]
		receipt.hotel_unreachable += operations.route_losses[unit]
	summary = "Day %d closed   ·   Rent $%d   ·   Sales $%d" % [day,rents,trade]
	if not civic_statement.is_empty(): summary += "   ·   City grant $%d" % civic_statement.civic_grant
	if condo_upkeep>0: summary += "   ·   Condo sales $%d   ·   Dues $%d" % [condos.proceeds,condos.dues]
	summary += "   ·   Upkeep $%d   ·   Net $%d" % [upkeep,net]
	for unit: int in opening_tomorrow:
		occupancy[unit]=opening_tomorrow[unit]
		findings[unit]="Newly opened."
	opening_tomorrow.clear()
	live_build_events.clear()
	service_build_spend=0
	day += 1
	phase = -1
	clock_minute = DAWN
	dawn_checkpoint = {}
	elapsed_ticks = 0
	venues.programs.legacy_day=false
