extends RefCounted
const Transit = preload("res://simulation.gd")
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
var errors: Array[String] = []
var results := {}

func check(ok: bool, message: String):
	if not ok and not errors.has(message): errors.append(message)

func stops(levels: int, open_floors: Array) -> Array[bool]:
	var mask: Array[bool] = []
	mask.resize(levels)
	for level: int in open_floors: mask[level] = true
	return mask

func wing(levels: int, col: int, open_floors: Array, count := 1) -> Dictionary:
	return {"column":col,"x":(col+.5)*4.75,"bottom":open_floors.front(),"top":open_floors.back(),
		"stops":stops(levels,open_floors),"cars":count,"active":true}

func fixture(levels: int, local: Array, extra: Array, trips: Array, express: Array = []) -> Transit:
	var settings := {"floors":levels,"population":trips.size(),"wave_size":maxi(1,trips.size()),
		"district_height":levels,"car_capacity":6,"cars_per_district":1,"floors_per_second":1,"door_seconds":3,
		"served_stops":stops(levels,local),"stairs_above":stops(levels,[]),"local_x":0.0,"local_top":local.back(),
		"extra_banks":extra}
	if not express.is_empty():
		settings.merge({"express_stops":stops(levels,express),"express_x":2.48,"express_capacity":8,"express_speed":3})
	return Transit.new("baseline",4061,settings,trips)

func finish(sim: Transit) -> Dictionary:
	while not sim.finished() and sim.now<24000: sim.tick()
	check(sim.finished(),"All bank dispatch and walking events settle")
	return sim.summary()

func check_connections():
	const N := 12
	var legs := [wing(N,4,[2,5]),wing(N,-3,[5,8],2)]
	var trips := []
	for i in 24:
		var up := i%2==0
		trips.append([0 if up else 8,8 if up else 0,i,Transit.STEP_FREE_ROUTE,0,0,0.0,-10.0])
	trips.append([0,10,24,Transit.STEP_FREE_ROUTE])
	var sim := fixture(N,[0,2],legs,trips)
	var count := trips.size()
	var seen_crossings := PackedInt32Array()
	var in_crossing := PackedByteArray()
	var seen_ends := {}
	seen_crossings.resize(count)
	in_crossing.resize(count)
	sim.tick()
	check(sim.bank_for[0]==0 and sim.bank_for[1]==2 and sim.approach_mode(0)==Transit.RIDING,"The walking route identifies its first actual shaft in both directions")
	while not sim.finished() and sim.now<24000:
		sim.tick()
		var physical := PackedByteArray()
		physical.resize(count)
		for f in sim.floors:
			for id: int in sim.floor_people[f]: physical[id] += 1
		for car in sim.cars:
			check(car.floor_index>=car.home_floor and car.floor_index<=car.top_floor and car.riders.size()<=car.capacity,"Every car stays inside its own shaft with a valid load")
			for id: int in car.riders: physical[id] += 1
		for id in count:
			var moving := sim.state[id] not in [sim.DONE,sim.UNREACHABLE,sim.SCHEDULED]
			check(physical[id]==int(moving),"Every moving traveler is on exactly one floor or car")
			if sim.transfer_from_bank[id] >= 0:
				if not in_crossing[id]: seen_crossings[id] += 1
				in_crossing[id] = 1
				var previous := sim.transfer_from_bank[id]
				var next := sim.bank_for[id]
				check(previous!=next and sim.state[id]==sim.WALK_IN and sim.bank_serves(previous,sim.ride_from[id]) and sim.bank_serves(next,sim.ride_from[id]),"Each crossing physically connects two open platforms on the same floor")
				var walk := maxi(4,ceili(absf(sim.bank_x(previous)-sim.bank_x(next))/1.5))
				check(sim.crossing_seconds(id)==walk,"Each transfer walks its own measured shaft separation")
			else: in_crossing[id] = 0
		for id in sim.settled_this_tick:
			check(not seen_ends.has(id),"Each traveler delivers exactly one final outcome")
			seen_ends[id]=true
	check(sim.finished() and sim.counts[sim.DONE]==24 and sim.counts[sim.UNREACHABLE]==1 and seen_ends.size()==count,"Three connected banks deliver every reachable trip and report the isolated destination")
	check(sim.transfers==48 and sim.boardings==72 and sim.boardings_by_bank==PackedInt32Array([24,24,24]),"Two transfers and three physical boardings are recorded per reachable passenger")
	for id in 24: check(seen_crossings[id]==2,"Each successful rider walks both interchanges")
	check(sim.approaching==PackedInt32Array([0,0,0]),"Predicted arrivals clear after each passenger joins a real queue")
	var replay := fixture(N,[0,2],legs,trips)
	check(finish(replay).digest==sim.summary().digest,"The same wing layout and demand replay identically")
	results["three_banks"] = {"completed":sim.counts[sim.DONE],"unreachable":sim.counts[sim.UNREACHABLE],
		"boardings":sim.boardings,"transfers":sim.transfers,"wait_p95_s":sim.summary().wait_p95_s}
	legs[0].active = false
	var off_duty := fixture(N,[0,2],legs,trips)
	finish(off_duty)
	check(off_duty.counts[sim.UNREACHABLE]==count and off_duty.boardings==0 and off_duty.cars[1].floor_index==2,
		"A parked off-shift middle bank cuts the transfer chain")
	check(not off_duty.bank_active(1) and off_duty.bank_serves(1,5),"An off-shift shaft retains its installed doors")
	legs[0].active = true
	legs[0].stops[5] = false
	var blocked := fixture(N,[0,2],legs,trips)
	finish(blocked)
	check(blocked.counts[sim.UNREACHABLE]==count,"Closing the only shared stop strands everyone across that interchange")

func check_choice_and_parking():
	const N := 12
	var parallel := wing(N,3,[0,6,10])
	var same_side := [[0,10,0,Transit.STEP_FREE_ROUTE,0,0,float(parallel.x),float(parallel.x)]]
	var nearby := fixture(N,[0,6,10],[parallel],same_side)
	nearby.tick()
	check(nearby.bank_for[0]==1 and nearby.ride_to[0]==10,"A lone rider chooses the closer bank at both ends")
	var rush := []
	for person in 120:
		rush.append([0,10,person,Transit.STEP_FREE_ROUTE,0,0,float(parallel.x)*.5,float(parallel.x)*.5])
	var dual := fixture(N,[0,6,10],[parallel],rush)
	var dual_result := finish(dual)
	parallel.active = false
	var single := fixture(N,[0,6,10],[parallel],rush)
	var single_result := finish(single)
	check(dual.boardings==120 and dual.boardings_by_bank[0]>0 and dual.boardings_by_bank[1]>0 and dual.transfers==0,
		"Forecast queues distribute a shared rush over both directly accessible shafts")
	check(single.boardings_by_bank[1]==0 and dual_result.wait_p95_s<single_result.wait_p95_s,"Opening the second shaft reduces the measured high-percentile wait")
	results["parallel"]={"local_only_p95_s":single_result.wait_p95_s,"both_p95_s":dual_result.wait_p95_s,"boardings":Array(dual.boardings_by_bank)}
	parallel.active = true
	var low := wing(N,-5,[1,2,4],2)
	var original := fixture(N,[0,6,10],[parallel,low],[])
	original.cars[1].floor_index = 9
	original.cars[2].floor_index = 3
	original.cars[3].floor_index = 4
	var rebuilt := fixture(N,[0,6,10],[low,parallel],[],[0,8])
	rebuilt.inherit_car_positions(original)
	check(rebuilt.cars[1].is_express and rebuilt.cars[1].floor_index==0,"A new express car starts in its own shaft")
	check(rebuilt.cars[2].floor_index==3 and rebuilt.cars[3].floor_index==4 and rebuilt.cars[4].floor_index==9,"Existing cars keep their floors by shaft and car slot after a fleet reorder")
	check(rebuilt.extra_index(2)==0 and rebuilt.bank_name(2).contains("20"),"A bank inspector identifies the player's physical lot")

func check_tall_site():
	const N := 220
	var all := range(N)
	var extra := [wing(N,-8,all),wing(N,12,all)]
	var trips := []
	for i in 240: trips.append([i%50,219-(i%3),i,Transit.STEP_FREE_ROUTE])
	var tower := fixture(N,all,extra,trips,[0,110,217,218,219])
	var report := finish(tower)
	check(report.states.completed==trips.size(),"A full-height four-bank network reaches all high-floor destinations")
	check(tower.routing.trees.size()<=12,"Riders with the same destinations reuse shortest-path trees across all origin floors")

func check_closed_services():
	const N := 8
	var sky := wing(N,-2,[2,4,7])
	var stairs := stops(N,[0,1,2,3])
	var demand := [[0,2,0,Transit.STEP_FREE_ROUTE],[2,7,1,Transit.STEP_FREE_ROUTE],
		[0,2,2,Transit.GENERAL_ROUTE],[0,2,3,Transit.PUBLIC_ROUTE]]
	var setup := {"floors":N,"district_height":N,"population":4,"wave_size":4,"cars_per_district":1,
		"car_capacity":6,"floors_per_second":1,"door_seconds":3,"local_installed":false,
		"served_stops":stops(N,[0,2]),"stairs_above":stairs,"escalator_links":stairs,"extra_banks":[sky]}
	var operating := Transit.new("baseline",4061,setup,demand)
	sky.active = false
	sky.stops.fill(false)
	var parked := Transit.new("baseline",4061,setup,demand)
	sky.active = true
	var shut := Transit.new("baseline",4061,setup,demand)
	for sim: Transit in [operating,parked,shut]:
		finish(sim)
		check(sim.state[0]==Transit.UNREACHABLE and sim.boardings_by_bank[0]==0,"A physically absent primary lift cannot serve a step-free trip")
		check(sim.arrival_mode[2]==Transit.STAIRS and sim.arrival_mode[3]==Transit.ESCALATOR,"Independent pedestrian routes survive the suspension of every lift")
	check(operating.state[1]==Transit.DONE and operating.boardings_by_bank[1]==1,"An in-flight cohort retains the upper bank's timetable and every open stop")
	check(parked.state[1]==Transit.UNREACHABLE and shut.state[1]==Transit.UNREACHABLE,"A suspended bank and an active bank with every stop closed both finish without stranded events")

func check_service_transfers():
	const N := 10
	var service := wing(N,4,[2,5])
	service.access = 1
	var sky := wing(N,-3,[5,8])
	var demand := [[0,8,0,Transit.GENERAL_ROUTE],[0,8,1,Transit.PUBLIC_ROUTE],[8,0,2,Transit.STEP_FREE_ROUTE],
		[0,8,3,Transit.GENERAL_ROUTE,0,0,NAN,NAN,true],[8,0,4,Transit.GENERAL_ROUTE,0,0,NAN,NAN,true],
		[0,2,5,Transit.STEP_FREE_ROUTE]]
	var restricted := fixture(N,[0,2],[service,sky],demand)
	restricted.tick()
	service.access = 0
	var open := fixture(N,[0,2],[service,sky],demand)
	finish(restricted)
	finish(open)
	check(restricted.bank_staff_only(1) and not restricted.bank_staff_only(0) and not open.bank_staff_only(1),
		"The active cohort keeps its own access rules through the final transfer")
	for id in 3:
		check(restricted.state[id]==Transit.UNREACHABLE and restricted.planned_legs[id].is_empty(),
			"Guests, commuters and public visitors cannot pass through a staff-only interchange")
	check(restricted.counts[Transit.DONE]==3 and restricted.boardings_by_bank==PackedInt32Array([3,2,2])
		and restricted.transfers==4,"Both cleaners can transfer between three distinct shafts in either direction")
	check(open.counts[Transit.DONE]==6 and open.boardings_by_bank[1]==5,
		"Opening that same interchange lets every traveler ride through it")
	service.access = 1
	var alternate := fixture(N,[0,2],[service,sky,wing(N,12,[0,8])],demand)
	finish(alternate)
	for id in 3:
		check(alternate.state[id]==Transit.DONE and alternate.planned_legs[id]==[Vector2i(3,alternate.destination[id])],
			"Public passengers find the independent public bypass in both directions")

func hotel_day(h: House, service: int, hotel: int) -> Dictionary:
	var cleaners := {}
	var guests := {}
	var other_riders := {}
	var cleaning := false
	check(h.start_day(),"A furnished service-lift plan opens for business")
	check(not h.transport.set_bank_access(h,service,0),"An operating day's lift permissions are locked")
	for tick in 4000:
		h.tick()
		if h.phase < 0: break
		if h.operations.in_progress(hotel)>0: cleaning = true
		if not h.cohort_started: continue
		for car in h.sim.cars:
			if h.sim.extra_index(car.bank)!=service: continue
			for id: int in car.riders:
				var person: int = h.trips[id][0]
				match h.person_role(person):
					"Housekeeper": cleaners[person] = true
					"Hotel guest": guests[person] = true
					_: other_riders[person] = true
	check(h.phase<0,"The service-lift operating day settles")
	return {"cleaners":cleaners.size(),"guests":guests.size(),"others":other_riders.size(),"cleaning":cleaning,
		"checkouts":h.receipt.get("hotel_checkouts",-1),"checkins":h.receipt.get("hotel_checkins",-1),
		"cleaned":h.receipt.get("hotel_cleaned",-1),"missed":h.receipt.get("hotel_unreachable",-1)}

func check_hotel_service():
	var h := House.new()
	h.set_mode("night_shift")
	var top := House.NightShift.HOTEL_FLOOR
	var hotel := h.layout.anchor(top,House.NightShift.HOTEL_COLUMN)
	var original := h.transport.extra_at(House.NightShift.BANK_COLUMN)
	var cell := Vector2i(-1,House.NightShift.TRANSFER_FLOOR)
	var built := h.layout.apply(h,"Lift bank",cell,Vector2i(cell.x,top))
	check(built.ok and h.transport.toggle_bank_stop(h,original,top),"The player can build a separate hotel shaft with its own upper-floor door")
	if not built.ok: return
	var service := h.transport.extra_at(cell.x)
	h.operations.dirty[hotel] = 2
	var save: Dictionary = JSON.parse_string(JSON.stringify(Saves.snapshot(h)))
	var public_plan = Saves.restore(save)
	var old := save.duplicate(true)
	for bank in old.extra_banks: bank.erase("access")
	var migrated = Saves.restore(old)
	check(public_plan!=null and migrated!=null and migrated.transport.extra_banks[service].access==0,"Schema 5 plans without access restrictions still load every bank as public")
	if public_plan==null or migrated==null: return
	var upkeep := h.transport.upkeep()
	var balance := h.cash
	check(h.transport.set_bank_access(h,service,1) and h.sim.bank_staff_only(h.sim.first_extra_bank+service)
		and h.cash==balance and h.transport.upkeep()==upkeep,"Reserving the new bank immediately updates the planning preview without altering its price")
	check(not h.layout.quote(h,"Shaft",cell,Vector2i(cell.x,top)).ok,"A housekeeping shaft still occupies its physical column")
	var restricted = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
	check(restricted!=null and restricted.transport.extra_banks[service].access==1 and restricted.transport.extra_banks[original].access==0,
		"The reservation survives a planning save and affects only its own shaft")
	if restricted==null: return
	for invalid in [-1,2,0.5,"Staff only"]:
		var bad := save.duplicate(true)
		bad.extra_banks[service].access = invalid
		check(Saves.restore(bad)==null,"Malformed access policies are rejected on load")
	var guests := hotel_day(public_plan,service,hotel)
	var legacy := hotel_day(migrated,service,hotel)
	var staff := hotel_day(restricted,service,hotel)
	check(legacy==guests and guests.guests>0 and guests.cleaners==2 and guests.checkouts==8 and guests.checkins>0,
		"New public banks and historical banks carry the same real guests and cleaning crew")
	check(staff.guests==0 and staff.others==0 and staff.cleaners==2 and staff.cleaning and staff.cleaned==2,
		"Only the two real housekeepers ride the dedicated car and complete the two waiting jobs upstairs")
	check(staff.checkouts==0 and staff.checkins==0 and staff.missed>0,
		"Guests unable to use the only upper-floor door leave their hotel reservations unfulfilled")
	results["service_lift"]={"public":guests,"staff_only":staff}

func run() -> Array[String]:
	check_connections()
	check_choice_and_parking()
	check_tall_site()
	check_closed_services()
	check_service_transfers()
	check_hotel_service()
	return errors
