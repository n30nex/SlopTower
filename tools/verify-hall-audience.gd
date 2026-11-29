extends "verify-tower-desk.gd"
## Compare the rendered audience to actual admissions through a normal operating day.
const House = preload("res://career/station_house.gd")
const HALL := 3
const OTHER_HALL := 5

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--audience-capture="): capture_directory = arg.trim_prefix("--audience-capture=")
	verify.call_deferred()

func admitted_inside(h, unit: int) -> Array[int]:
	var inside: Array[int] = []
	for person: int in h.venues.destinations:
		if h.venues.destinations[person] == unit and h.current_unit[person] == unit and h.venues.admission_decided.has(person):
			inside.append(person)
	return inside

func in_bay(h, point: Vector3, unit: int) -> bool:
	var left: int = h.layout.column_of(unit)
	return floori(point.y/station.board.H) == Plan.floor_of(unit) and point.x >= left*Plan.TILE and point.x < (left+h.layout.width(unit))*Plan.TILE

func verify_seats(h, unit: int) -> bool:
	var board = station.board
	var ids := admitted_inside(h,unit)
	var positions: Array[Vector2] = []
	var blocked := false
	var spacing := INF
	var meter: float = board.camera.unproject_position(Vector3.ZERO).distance_to(board.camera.unproject_position(Vector3.UP))
	for person: int in ids:
		if not board.visible_people.has(person) or not in_bay(h,board.visible_people[person],unit):
			blocked = true
			continue
		var at: Vector2 = board.camera.unproject_position(board.visible_people[person])
		for other: Vector2 in positions: spacing = minf(spacing,at.distance_to(other)/maxf(.001,meter))
		positions.append(at)
	observed["hall_%d" % unit] = {"admitted":h.venues.program_status(h,unit).admitted,"drawn":positions.size(),"min_head_spacing":snappedf(spacing,.001) if positions.size()>1 else 0.0}
	if not check(not blocked and positions.size() == h.venues.program_status(h,unit).admitted,"Every admitted patron physically in hall %d is individually drawn in that hall" % unit): return false
	return check(positions.size()<2 or spacing >= .30,"Heads in separate seats stay distinguishable from the normal cutaway camera")

func run_audience() -> bool:
	await scene()
	var h := House.new("waterfront")
	h.rating = 3
	h.day = 6
	h.cash = 24000
	if not check(h.build_unit(HALL,"Music Hall") and h.build_unit(OTHER_HALL,"Music Hall") and h.venues.book_program(h,HALL,2),"Set up two independent licensed performances on the waterfront"): return false
	station.construction.reset()
	station.replace_house(h,true)
	station.pick(HALL)
	station.focus_camera()
	station.board.camera_step(2.0)
	station.refresh()
	await process_frame
	press(station.open_button)
	station.set_speed(8)
	if not check(h.phase >= 0,"Open the day through the game clock"): return false
	var early := {}
	for frame in 690:
		station._process(1.0/(station.TICKS_PER_SECOND*station.speed))
		if h.venues.stage_cue(h,HALL) < 0: continue
		var inside := admitted_inside(h,HALL)
		if early.is_empty() and inside.size() >= 4:
			for person: int in inside:
				if station.board.visible_people.has(person): early[person] = station.board.visible_people[person]
		if inside.size() >= 15 and admitted_inside(h,OTHER_HALL).size() >= 4: break
	if not check(h.clock_minute<h.Venues.ENCORE_END and admitted_inside(h,HALL).size()>=15 and admitted_inside(h,OTHER_HALL).size()>=4,"Real lift trips deliver a live audience larger than six and also fill the neighboring hall"): return false
	if not verify_seats(h,HALL) or not verify_seats(h,OTHER_HALL): return false
	var stayed_put := early.size()>=4
	for person: int in early:
		if not station.board.visible_people.has(person) or not early[person].is_equal_approx(station.board.visible_people[person]): stayed_put=false
	if not check(stayed_put,"The first patrons keep the same chairs as more tickets are collected"): return false
	await capture("hall-audience-live")
	for transition in 5:
		if h.phase<0: break
		press(station.next_button)
		for frame in 600:
			if station.skip_phase<0: break
			station._process(1.0/60.0)
	if not check(h.phase<0 and h.clock_minute==House.DAWN and h.day==7,"The normal Next period action settles the performance and redraws morning planning"): return false
	var in_halls := 0
	var residents := 0
	for point: Vector3 in station.board.visible_people.values():
		if in_bay(h,point,HALL) or in_bay(h,point,OTHER_HALL): in_halls+=1
		if in_bay(h,point,2): residents+=1
	observed["dawn"] = {"hall_people":in_halls,"apartment_people":residents}
	if not check(in_halls==0 and residents>0,"At dawn both auditoriums empty while people remain visible in the apartment"): return false
	await capture("hall-audience-dawn")
	var tall := House.new()
	tall.set_mode("example")
	station.replace_house(tall,true)
	station.board.fit_tower(true)
	station.draw_scene()
	return check(tall.floors_built==220 and not station.board.light_detail and station.board.actor_count==0,"The 220-floor skyline skips individual seats and actors")

func verify():
	if DisplayServer.get_name()=="headless": root.size=Vector2i(1280,720)
	save_directory=OS.get_temp_dir().path_join("sloptower-audience-%d" % OS.get_process_id())
	if capture_directory.is_empty() or check(DirAccess.make_dir_recursive_absolute(capture_directory)==OK,"Create the native photograph directory"):
		check(await run_audience(),"Exercise live seating, settled morning and skyline detail")
	if is_instance_valid(station):
		station.set_process(false)
		station.sound.release_voices()
		await create_timer(0.45,true,false,true).timeout
		station.queue_free()
	await process_frame
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
