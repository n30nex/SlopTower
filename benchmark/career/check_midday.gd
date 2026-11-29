extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
var errors: Array[String] = []
var results := {}

func check(value: bool, message: String):
	if not value and not errors.has(message): errors.append(message)

func state(h: House) -> Array:
	var sim = h.sim
	var fleets := []
	for car in sim.cars:
		fleets.append([car.fleet_id,car.slot,car.floor_index,car.previous_floor,car.target,car.phase,car.assigned_queue,car.direction,car.ready_at,car.riders])
	var queues := []
	for index in sim.queues.size():
		var q = sim.queues[index]
		if q!=null: queues.append([index,q.ids,q.head,q.reserved])
	return [h.day,h.elapsed_ticks,h.phase,h.night_stage,h.clock_minute,h.cohort_started,h.cash,h.receipt,h.trips,h.home,h.current_unit,h.occupancy,
		h.visits,h.wait_total,h.attempted,h.missed,h.crew_by_person,h.service_misses,h.visitor_sales,h.venues.records,h.venues.admission_decided,
		h.operations.on_site,h.operations.job,h.operations.due,h.operations.dirty,h.operations.cleaned,h.operations.bookings,h.operations.arrived,
		sim.now,sim.wave,sim.admitted,sim.counts,sim.state,sim.events,sim.floor_people,sim.ride_from,sim.ride_to,sim.bank_for,
		sim.transfer_from_bank,sim.planned_legs,sim.wait_seconds,sim.finished_at,sim.transfers,sim.boardings_by_bank,fleets,queues]

func resume(h: House, moment: String) -> House:
	var stored: Dictionary = JSON.parse_string(JSON.stringify(Saves.snapshot(h)))
	check(stored.get("schema")==6 and stored.elapsed_ticks==h.elapsed_ticks,"An operating save records its exact dispatch step")
	var restored = Saves.restore(stored)
	check(restored!=null and state(restored)==state(h),"The complete station state resumes "+moment)
	return restored

func check_disk(h: House):
	var name := "sloptower-midday-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	var path := ProjectSettings.globalize_path("user://").path_join(name)
	var ticks := h.elapsed_ticks
	check(Saves.write_slot(h,path,{"selected":73}),"An active station writes a recoverable disk slot")
	var readback = Saves.load_slot(path)
	check(readback!=null and state(readback)==state(h) and readback.get_meta(&"saved_view",{}).get("selected")==73,"The disk slot retains the operating day and camera selection")
	if readback!=null:
		readback.tick()
		check(Saves.write_slot(readback,path,{"selected":74}),"The next save rotates the previous one to backup")
		var broken := FileAccess.open(path,FileAccess.WRITE)
		if broken!=null:
			broken.store_string("{")
			broken.close()
		var recovered = Saves.load_slot(path)
		check(recovered!=null and recovered.elapsed_ticks==ticks and recovered.get_meta(&"saved_view",{}).get("selected")==73,"An unreadable active slot recovers its previous operating save")
	for candidate in [path,path+".bak"]:
		if FileAccess.file_exists(candidate): DirAccess.remove_absolute(candidate)

func check_corruption(h: House):
	var stored := Saves.snapshot(h)
	for ticks in [-1,1.5,Saves.MAX_REPLAY_TICKS+1]:
		var bad_length := stored.duplicate(true)
		bad_length.elapsed_ticks = ticks
		check(Saves.restore(bad_length)==null,"Invalid and excessive replay lengths are rejected")
	var damaged := stored.duplicate(true)
	damaged.dawn.cash += 1
	check(Saves.restore(damaged)==null,"A damaged dawn checkpoint fails its integrity check")
	damaged = stored.duplicate(true)
	damaged.phase = 4
	damaged.checksum = Saves.replay_checksum(damaged)
	check(Saves.restore(damaged)==null,"A cursor inconsistent with operations is rejected after replay")
	damaged.dawn.schema = 6
	check(Saves.restore(damaged)==null,"A replay can only start from a planning checkpoint")

func busy_day():
	var h := House.new()
	h.set_mode("night_shift")
	var bank := h.transport.extra_at(House.NightShift.BANK_COLUMN)
	h.transport.set_bank_schedule(h,bank,0)
	check(h.start_day(),"The busy hotel opens for testing")
	var at_open := resume(h,"at the instant of opening")
	if at_open==null: return
	var mirror: House
	var witnessed := {}
	var compare_until := -1
	var transfers := 0
	for interval in 4000:
		var phase := h.phase
		var old = h.sim
		h.tick()
		if mirror!=null: mirror.tick()
		if old!=h.sim: transfers += old.transfers
		if h.phase<0: break
		if h.cohort_started and h.sim.counts[h.sim.QUEUED]>0 and h.sim.counts[h.sim.RIDING]>0 and not witnessed.has("queue"):
			witnessed["queue"]=true
			mirror=resume(h,"with occupied cars and waiting queues")
			compare_until=h.elapsed_ticks+30
			check_disk(h)
			check_corruption(h)
		if h.cohort_started and h.sim.transfer_from_bank.count(-1)<h.sim.population and not witnessed.has("transfer"):
			witnessed["transfer"]=true
			resume(h,"while a guest is crossing between shafts")
		if h.operations.job.count(-1)<h.operations.job.size() and not witnessed.has("cleaning"):
			witnessed["cleaning"]=true
			resume(h,"while a housekeeper is turning over a room")
		if h.phase>0 and not h.cohort_started and not witnessed.has("between"):
			witnessed["between"]=true
			resume(h,"between departure periods")
		if mirror!=null and (h.elapsed_ticks<=compare_until or phase!=h.phase):
			check(state(mirror)==state(h),"The next hour and all later phase changes match uninterrupted operations")
	transfers += h.sim.transfers
	check(witnessed.size()==4 and h.phase<0 and transfers>0,"The day covers real queues, transfers, cleaning and idle periods")
	check(mirror!=null and mirror.cash==h.cash and mirror.receipt==h.receipt and Saves.snapshot(mirror)==Saves.snapshot(h),"Resumed stations collect identical cash, room outcomes and next-day plans")
	results["busy_hotel"]={"observed":witnessed.keys(),"transfers":transfers,"net":h.receipt.get("net",0),"cleaned":h.receipt.get("hotel_cleaned",0)}
	if h.start_day():
		for interval in 65: h.tick()
		resume(h,"on the next day with yesterday's room and cash statement")

func congested_clock():
	var tower := House.new()
	tower.cash = 600000
	while tower.floors_built<12:
		if not tower.add_floor(): break
	for floor_id in range(1,tower.floors_built):
		if not tower.stops[floor_id]: tower.toggle_stop(floor_id)
		for unit: int in tower.layout.units_on(floor_id):
			if tower.rooms[unit]=="Empty": tower.build_unit(unit,"Office")
			if tower.rooms[unit]=="Office": tower.occupancy[unit]=House.ROOMS.Office[1]
	tower.start_day()
	while tower.clock_minute<House.NEXT_DAWN and tower.phase>=0: tower.tick()
	check(tower.phase>=0 and tower.cohort_started,"A crowded lift keeps working after the clock reaches dawn")
	if tower.phase<0: return
	var old_ticks := tower.elapsed_ticks
	var first := resume(tower,"while late riders are still on the previous timetable")
	tower.tick()
	var second := resume(tower,"one dispatch step later at the same displayed time")
	check(first!=null and second!=null and first.clock_minute==second.clock_minute and second.elapsed_ticks==old_ticks+1,"Two late saves distinguish operating steps sharing a clock reading")

func tall_example():
	var tower := House.new("waterfront")
	tower.set_mode("example")
	tower.start_day()
	for interval in 10000:
		if tower.phase<0 or (tower.phase==4 and tower.night_stage==1): break
		tower.tick()
	check(tower.phase==4 and tower.night_stage==1,"The 220-floor example reaches its interval between concert journeys")
	if tower.phase<0: return
	var encoded := JSON.stringify(Saves.snapshot(tower))
	var start := Time.get_ticks_usec()
	var copy = Saves.restore(JSON.parse_string(encoded))
	var milliseconds := (Time.get_ticks_usec()-start)/1000.0
	check(copy!=null and state(copy)==state(tower),"A late 220-floor save recreates every active traveler")
	results["tall_example"]={"floors":tower.floors_built,"people":tower.home.size(),"elapsed_ticks":tower.elapsed_ticks,"restore_ms":milliseconds,"bytes":encoded.to_utf8_buffer().size()}
	if copy==null: return
	for interval in 10000:
		if tower.phase<0: break
		tower.tick()
		copy.tick()
	check(tower.phase<0 and copy.receipt==tower.receipt and copy.cash==tower.cash and copy.current_unit==tower.current_unit,"Both full-height towers settle identical concerts, finances and rooms")

func run() -> Array[String]:
	busy_day()
	congested_clock()
	tall_example()
	return errors
