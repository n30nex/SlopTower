extends RefCounted
const Transit = preload("res://simulation.gd")
const Transport = preload("res://career/transport.gd")
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
const LEVELS := 12

var errors: Array[String] = []
var results := {}

func check(ok: bool, message: String):
	if not ok and not errors.has(message):
		errors.append(message)

func simulate(local: Array, express: Array, itinerary: Array, stair_levels: Array = [], escalators: Array = []) -> Transit:
	var stops: Array[bool] = []
	var stairs: Array[bool] = []
	stops.resize(LEVELS)
	stairs.resize(LEVELS)
	for f in local:
		stops[f] = true
	for f in stair_levels:
		stairs[f] = true
	var setup := {"floors":LEVELS, "population":itinerary.size(), "wave_size":itinerary.size(),
		"district_height":LEVELS, "cars_per_district":1, "car_capacity":6, "floors_per_second":1,
		"door_seconds":3, "served_stops":stops, "stairs_above":stairs}
	var service := Transport.new(LEVELS)
	for f in express:
		service.express_stops[f] = true
	for f in escalators:
		service.escalator_links[f] = true
	service.configure(setup)
	return Transit.new("baseline", 4061, setup, itinerary)

func finish_rush(sim):
	while not sim.finished() and sim.now < 10000:
		sim.tick()
	check(sim.finished(),"Express fixture drains")
	return sim.summary()

func check_tall_example():
	var tower := House.new()
	tower.set_mode("example")
	var direct: Transit = tower.make_transit([[0,201,0]])
	var linked: Transit = tower.make_transit([[0,201,0]])
	# The express stops at floor 199. A local car parked there can feed floor 202.
	for sim in [direct,linked]:
		for car in sim.cars:
			if not car.is_express:
				car.floor_index = 198
				car.previous_floor = 198
	# Leave identical cars, parking, service and passenger demand in each trial.
	# Remove just the option to change banks in the direct control.
	direct.shared_stops.clear()
	var direct_trip: Dictionary = finish_rush(direct)
	var linked_trip: Dictionary = finish_rush(linked)
	check(direct.transfers == 0 and linked.transfers == 1 and linked.ride_from[0] == 198,"Traveler chooses the open upper interchange over an available direct car")
	check(linked_trip.trip_p95_s < direct_trip.trip_p95_s,"The optional connection reaches the same floor sooner in measured simulation time")
	# For a short direct ride with an idle local, the extra door and crossing time loses.
	var nearby: Transit = tower.make_transit([[0,12,0]])
	finish_rush(nearby)
	check(nearby.transfers == 0 and nearby.boardings == 1,"Shorter direct travel avoids an unnecessary interchange")
	tower.start_day()
	tower.begin_phase()
	var morning: Dictionary = finish_rush(tower.sim)
	check(morning.states.completed == tower.trips.size() and morning.transfers > 0,"The unmodified 220-floor example morning naturally uses successful transfer journeys")
	results["tall_tower"] = {"direct_trip_s":direct_trip.trip_p95_s,"connected_trip_s":linked_trip.trip_p95_s,
		"interchange_floor":linked.ride_from[0]+1,"morning_transfers":morning.transfers,"morning_arrivals":morning.states.completed}

func check_escalator_rush():
	var rush := []
	for i in 120:
		var preference := Transit.PUBLIC_ROUTE if i%5 < 3 else (Transit.STEP_FREE_ROUTE if i%5 == 3 else Transit.GENERAL_ROUTE)
		rush.append([0 if i%4 else 2,2 if i%4 else 0,i,preference])
	var direct := simulate([0,2],[],rush)
	var linked := simulate([0,2],[],rush,[],[0,1])
	var before: Dictionary = finish_rush(direct)
	var after: Dictionary = finish_rush(linked)
	check(after.states.completed == 120 and linked.escalator_trips == 72 and linked.boardings == 48,"Public escalators carry eligible riders in both directions while other travelers use the lift")
	for i in rush.size():
		var expected := Transit.ESCALATOR if rush[i][3] == Transit.PUBLIC_ROUTE else Transit.RIDING
		check(linked.arrival_mode[i] == expected,"Each rider reaches the matching lift or escalator landing")
		if expected == Transit.ESCALATOR:
			var travel := linked.finished_at[i] - linked.started[i] - 2 * linked.walk_length[i]
			check(travel == linked.escalator_seconds(0,2),"A two-floor escalator journey takes ten simulated seconds after entry")
	check(before.wait_p95_s > after.wait_p95_s,"Reducing lift demand with escalators cuts rush-hour waiting")
	results["escalator_rush"] = {"travelers":rush.size(),"escalator_trips":linked.escalator_trips,
		"lift_boardings":linked.boardings,"without_pair_wait_p95_s":before.wait_p95_s,"with_pair_wait_p95_s":after.wait_p95_s}
	var broken := simulate([0],[],[[0,2,0,Transit.PUBLIC_ROUTE]],[],[0])
	var long_trip := simulate([0],[],[[0,4,0,Transit.PUBLIC_ROUTE]],[],[0,1,2,3])
	finish_rush(broken)
	finish_rush(long_trip)
	check(broken.state[0] == Transit.UNREACHABLE and long_trip.state[0] == Transit.UNREACHABLE,"A missing segment or fourth floor prevents a public escalator route")

func check_escalator_career():
	var harbour := House.new("waterfront")
	harbour.demolish(1)
	check(harbour.build_unit(5,"Café"),"The Harbour fixture moves its café to floor 3")
	var initial_cash: int = harbour.cash
	for upper in range(1,4):
		check(harbour.transport.edit_escalator(harbour,upper),"An escalator pair can connect adjoining built floors")
	check(harbour.cash == initial_cash-3*Transport.ESCALATOR_COST and harbour.transport.upkeep() == 3*Transport.ESCALATOR_UPKEEP,"Three pairs charge their construction and daily prices")
	check(not harbour.transport.edit_escalator(harbour,0) and not harbour.transport.edit_escalator(harbour,4),"Escalators cannot extend outside the building")
	for upper in range(1,4):
		harbour.add_stair(upper)
	var encoded: Dictionary = Saves.snapshot(harbour)
	var closed = Saves.restore(JSON.parse_string(JSON.stringify(encoded)))
	check(closed != null and closed.transport.escalator_links == harbour.transport.escalator_links,"A compact planning save restores its public escalator pairs")
	if closed == null:
		return
	encoded.escalator_links[3] = true
	check(Saves.restore(encoded) == null,"An escalator cannot continue beyond the saved tower")
	closed.toggle_stop(3)
	for building in [harbour,closed]:
		building.start_day()
		check(not building.transport.edit_escalator(building,1),"Open-day escalators retain their routing configuration")
		building.begin_phase()
		finish_rush(building.sim)
		var guests := 0
		var visitors := 0
		for id in building.trips.size():
			var role: String = building.person_role(building.trips[id][0])
			if role == "Hotel guest":
				guests += 1
				var step_free: bool = building.sim.access[id] == Transit.STEP_FREE_ROUTE
				var result: bool = building.sim.state[id] == Transit.UNREACHABLE if building == closed else building.sim.arrival_mode[id] == Transit.RIDING
				check(step_free and result,"Hotel guests require a working lift even with unbroken stairs and escalators")
			elif role == "Visitor":
				visitors += 1
				check(building.sim.access[id] == Transit.PUBLIC_ROUTE and building.sim.arrival_mode[id] == Transit.ESCALATOR,"Real café visitors reach the upper venue by escalator")
		check(guests == 8 and visitors == 8,"The Harbour morning tests eight hotel guests and eight actual café visitors")
	results["harbour_access"] = {"visitors_using_escalators":harbour.sim.escalator_trips,"guests_needing_lift":8}

func run() -> Array[String]:
	var rush := []
	for person in 80:
		rush.append([0, 10 if person%4 else 2, person])
	for person in 24:
		rush.append([10, 0, 80+person])
	var local := simulate(range(LEVELS),[],rush)
	var enhanced := simulate(range(LEVELS),[0,10],rush)
	var local_result: Dictionary = finish_rush(local)
	var enhanced_result: Dictionary = finish_rush(enhanced)
	check(local_result.states.completed == rush.size() and enhanced_result.states.completed == rush.size(),"Direct bank delivers the same commuters")
	check(enhanced.express_boardings > 0 and enhanced.express_boardings < enhanced.boardings,"Both banks carry trips")
	check(enhanced_result.wait_p95_s < local_result.wait_p95_s,"Express service reduces the high-floor rush wait")
	results["direct"] = {"travelers":rush.size(),"local_wait_p95_s":local_result.wait_p95_s,
		"with_express_wait_p95_s":enhanced_result.wait_p95_s,"express_boardings":enhanced.express_boardings}
	var interchange := []
	for person in 36:
		interchange.append([3 if person%2 else 9, 9 if person%2 else 3, person])
	interchange.append([3,7,36])
	var sim = simulate([0,3],[0,9],interchange)
	var boarded := PackedInt32Array()
	var waited := PackedInt32Array()
	var settled := {}
	boarded.resize(interchange.size())
	waited.resize(interchange.size())
	while not sim.finished() and sim.now < 10000:
		var prior: PackedInt32Array = sim.state.duplicate()
		var since: PackedInt32Array = sim.state_since.duplicate()
		sim.tick()
		for id in sim.settled_this_tick:
			check(not settled.has(id) and sim.state[id] in [sim.DONE,sim.UNREACHABLE] and sim.finished_at[id] == sim.now,"Settlement events fire once at the end of each trip")
			settled[id] = true
		for i in interchange.size():
			if sim.state[i] == sim.RIDING and prior[i] != sim.RIDING:
				boarded[i] += 1
				if prior[i] == sim.QUEUED:
					waited[i] += sim.now-since[i]
			check(sim.origin[i] == interchange[i][0] and sim.destination[i] == interchange[i][1],"A transfer retains both original trip endpoints")
		var physical := 0
		for floor_list in sim.floor_people:
			physical += floor_list.size()
		for car in sim.cars:
			check(car.riders.size() <= car.capacity,"Express and local cars obey their capacity")
			physical += car.riders.size()
		check(physical == sim.active(),"Every active traveler occupies one floor or car through transfers")
	check(sim.finished() and sim.counts[sim.DONE] == 36 and sim.counts[sim.UNREACHABLE] == 1,"Mixed-bank trips reach only connected destinations")
	sim.tick()
	check(settled.size() == interchange.size() and sim.settled_this_tick.is_empty(),"Both arrivals and failed journeys are delivered once to the career")
	check(sim.transfers == 36 and sim.boardings == 72 and sim.express_boardings == 36,"One real interchange and two boardings per connected trip")
	for i in 36:
		check(boarded[i] == 2 and sim.ride_from[i] == 0,"Individual travelers transfer at the shared lobby")
		check(sim.wait_seconds[i] == waited[i],"Waiting time accumulates both queues")
	results["interchange"] = {"completed":sim.counts[sim.DONE],"unreachable":sim.counts[sim.UNREACHABLE],"transfers":sim.transfers,"boardings":sim.boardings}
	var upper := simulate([0,3,5],[0,5,9],[[3,9,0]])
	for car in upper.cars:
		car.floor_index = 5
		car.previous_floor = 5
	var upper_result: Dictionary = finish_rush(upper)
	check(upper_result.states.completed == 1 and upper.ride_from[0] == 5 and upper.transfers == 1,"Interchange can use a shared upper floor")
	results["upper_interchange_floor"] = upper.ride_from[0]+1
	var short_final_leg := simulate([0,2],[0,9],[[9,2,0]],[0,1])
	finish_rush(short_final_leg)
	check(short_final_leg.transfers == 1 and short_final_leg.boardings == 2,"A planned second lift is retained through the interchange")
	var house := House.new()
	var starting_cash: int = house.cash
	check(house.transport.edit(house,2) and house.sim.cars.size() == 2,"Express purchase immediately adds a visible second service")
	check(not house.transport.edit(house,0) and not house.transport.edit(house,5),"Lobby and unbuilt floors reject express edits")
	check(house.transport.edit(house,1) and house.cash == starting_cash-Transport.BUILD_COST-Transport.STOP_COST,"Buying the bank and one extra stop charges the quoted prices")
	var upgraded := {"express_capacity":16}
	house.transport.configure(upgraded)
	check(upgraded.express_capacity == 16,"Career upgrades can change the express car capacity")
	var encoded: Dictionary = JSON.parse_string(JSON.stringify(Saves.snapshot(house)))
	var saved = Saves.restore(encoded)
	check(saved != null and saved.cash == house.cash and saved.transport.express_stops == house.transport.express_stops,"Shareable save retains express service and cash")
	var migrated := Transport.new(220)
	var old_stops := house.transport.express_stops.slice(0,LEVELS)
	check(migrated.restore_stops(old_stops,3) and migrated.express_stops.size() == 220 and migrated.express_stops[2] and not migrated.express_stops[219],"The original twelve-floor express service migrates to a full-height tower")
	encoded.express_stops.append(true)
	check(Saves.restore(encoded) == null,"Save rejects express stops on unbuilt floors")
	house.start_day()
	check(not house.transport.edit(house,1) and house.transport.express_stops[1],"Open-day travel retains its service pattern")
	var creative := House.new()
	creative.set_mode("creative")
	creative.cash = 0
	check(creative.transport.edit(creative,2) and creative.cash == 0 and creative.sim.cars.back().capacity == House.Growth.EXPRESS_SEATS.back(),"Creative can build a full-capacity express without a cash balance")
	check_tall_example()
	check_escalator_rush()
	check_escalator_career()
	return errors
