extends SceneTree
## Real scene, signed camera picking, holes cut in the soil, and timetable-driven models.
## -- --subgrade-capture=ABSOLUTE_DIRECTORY optionally records the native game view.
const House = preload("res://career/station_house.gd")
const Plan = preload("res://career/floor_plan.gd")
var station
var checks := 0
var failures: Array[String] = []
var observations := {}
var destination := ""
var finished := false

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--subgrade-capture="): destination = arg.trim_prefix("--subgrade-capture=")
	verify.call_deferred()

func check(value: bool, message: String) -> bool:
	checks += 1
	if not value: failures.append(message)
	return value

func click(at: Vector2):
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		root.push_input(event,true)

func frame_capture(filename: String):
	if destination.is_empty(): return
	if not check(DisplayServer.get_name()!="headless" and destination.is_absolute_path(),"Native GPU capture directory"): return
	DirAccess.make_dir_recursive_absolute(destination)
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if check(frame != null,"Rendered game viewport"):
		check(frame.save_png(destination.path_join(filename+".png")) == OK,"Save "+filename)
		observations["frame"] = [frame.get_width(),frame.get_height()]
	await process_frame

func excavate(h, depth: int, west: int, east: int) -> bool:
	return h.layout.apply(h,"Excavate",Vector2i(west,-depth),Vector2i(east-1,-depth)).ok

func run():
	station = load("res://career/station.tscn").instantiate()
	if not check("start_vacant" in station,"Playable station script loads"): return
	station.start_vacant = false
	root.add_child(station)
	await process_frame
	await process_frame
	station.set_process(false)
	var h := House.new()
	h.set_mode("transit_exchange")
	h.creative = true
	var street_gate := Vector2i(-2,-1)
	var garage: Dictionary = h.substructure.facility_at(1,-7)
	var platform: Dictionary = h.substructure.facility_at(1,1)
	if not check(not garage.is_empty() and not platform.is_empty(),"Commissioned transit exchange has both facilities"): return
	if not check(excavate(h,2,-6,6) and excavate(h,3,-3,3),"Build two additional supported basements"): return
	var lower_gate := Vector2i(0,-2)
	check(h.layout.apply(h,"Access passage",lower_gate,lower_gate).ok,"Install B2 passage")
	var lowest := Vector2i(-1,-3)
	check(h.layout.apply(h,"Access passage",lowest,lowest).ok,"Install B3 passage")
	station.replace_house(h,true)
	var b = station.board
	var art = b.subgrade
	check(art.deepest()==3 and art.trains.has(platform.id) and art.parking[garage.id].size()==h.concourse.SPACES,"Original models match every structural facility and real parking capacity")
	var earth: Array = art.terrain(b.native_soil)
	var void_clear := true
	var soil_preserved := false
	for part: Array in earth:
		var transform: Transform3D = part[0]
		var scale := transform.basis.get_scale()
		var face := Rect2(Vector2(transform.origin.x-scale.x*.5,transform.origin.y-scale.y*.5),Vector2(scale.x,scale.y))
		void_clear = void_clear and not face.has_point(Vector2(Plan.world_x(0),-2.5*b.H))
		soil_preserved = soil_preserved or face.has_point(Vector2(Plan.world_x(7),-2.5*b.H))
	check(void_clear and soil_preserved,"The B3 deck removes real soil while rock remains beyond its narrower footprint")
	check(art.barriers[h.substructure.facility_at(1,-2).id].visible,"Closed access has a physical gate")
	check(h.layout.apply(h,"Access passage",street_gate,street_gate).ok,"Open the route to street")
	b.rebuild()
	check(not art.barriers[h.substructure.facility_at(1,-2).id].visible,"Opening the actual passage removes its gate")
	b.fit_tower(true)
	var upper: Vector2 = b.camera.unproject_position(Vector3(0,h.floors_built*b.H,4.06))
	var bottom: Vector2 = b.camera.unproject_position(Vector3(0,-3*b.H,4.06))
	check(root.get_visible_rect().has_point(upper) and root.get_visible_rect().has_point(bottom),"Fit includes the tower roof and B3")
	station.overview.toggle_map()
	station.overview.set_mode(station.overview.data.CONCOURSE)
	await process_frame
	await process_frame
	var survey = station.overview
	survey.refresh(true)
	check(survey.canvas.first==-3 and survey.data.atlas.get_height()==h.floors_built+3,"The map atlas extends continuously below street")
	var pixel: Vector2 = survey.canvas.get_global_transform()*survey.canvas.map_point(-.5,-2.5)
	click(pixel)
	b.camera_step(2.0)
	check(station.selected_basement == Vector2i(-1,-3) and absf(b.focus.y+2.5*b.H)<.01,"Map click selects and focuses the exact B3 access bay")
	var point: Vector2 = b.camera.unproject_position(Vector3(Plan.world_x(-1),-2.5*b.H,4.06))
	check(b.grid_cell(point) == Vector2i(-1,-3),"World and map agree on the signed floor and lot")
	survey.close_map()
	survey.set_mode(survey.data.STRUCTURE)
	station.inspect_basement(-1,2)
	station.set_inspector_visible(false)
	b.goal_focus = Vector2(0,-.30*b.H)
	b.goal_span = 33.0
	b.camera_step(2.0)
	station.refresh()
	station.draw_scene()
	await frame_capture("exchange-section")
	var gate = art.gate_arms[garage.id]
	check(is_zero_approx(gate.rotation.z),"Garage barrier rests before admissions")
	if not check(h.start_day(),"Open the mixed tower to the morning schedule"): return
	var admission := false
	var door_open := false
	var later_closed := false
	var checked_pause := false
	var last_event := 0
	var matched_actor := false
	var max_cars := 0
	for step in 35:
		h.tick()
		b.redraw_traffic(0,float(step))
		var stats: Dictionary = h.concourse.facility_status(h,garage.id)
		var drawn := 0
		for model: Node3D in art.parking[garage.id]:
			if model.visible: drawn += 1
		if not check(drawn==stats.parked,"Every physical parked vehicle agrees with paid-space inventory at %d" % step): return
		max_cars = maxi(max_cars,drawn)
		if h.concourse.garage_sound_events>last_event:
			admission = admission or gate.rotation.z > 0
			last_event = h.concourse.garage_sound_events
		elif admission and is_zero_approx(gate.rotation.z): later_closed = true
		var train: Dictionary = art.trains[platform.id]
		var timetable: Dictionary = h.concourse.train_state(h,platform.id)
		if not check(train.node.visible==timetable.present,"Train visibility follows the real timetable"): return
		if timetable.present and timetable.doors>0:
			var aperture: float = train.doors[1].position.x-train.doors[0].position.x
			if not check(is_equal_approx(aperture,.70+1.38*float(timetable.doors)) and is_equal_approx(train.node.position.x,float(train.center)),"Doors open only after the train reaches its platform"): return
			if not door_open:
				station.paused = true
				station.refresh()
				station.draw_scene()
				var parked_pose: Transform3D = train.doors[0].transform
				var arm_pose: Transform3D = gate.transform
				b.redraw_traffic(0,120)
				b.redraw_traffic(0,135)
				checked_pause = train.doors[0].transform.is_equal_approx(parked_pose) and gate.transform.is_equal_approx(arm_pose)
				await frame_capture("exchange-arrival")
			door_open = true
		for entry: Dictionary in h.concourse.underground_people(h):
			var id: int = entry.person
			if not b.visible_people.has(id): continue
			var target: Vector2 = b.traveler_target(id,0)
			var body: Vector3 = b.visible_people[id]
			if b.person_at(b.camera.unproject_position(body)) == id and target.distance_to(Vector2(body.x,body.y))<.35:
				matched_actor = true
	check(admission and later_closed,"The barrier raises on an accepted garage entry and later returns to rest")
	check(door_open and checked_pause,"The train opens its real doors and a fixed simulation clock holds the train and barrier still")
	check(matched_actor,"Picking and Follow identify a real below-grade visitor")
	observations.merge({"depth":art.deepest(),"parking_spaces":art.parking[garage.id].size(),"peak_parked":max_cars,
		"garage_admissions":last_event,"animated_train":door_open,"visitor_picked":matched_actor})
	finished = true

func verify():
	await run()
	if not finished and failures.is_empty(): failures.append("Fixture stopped early")
	print(JSON.stringify({"passed":finished and failures.is_empty(),"checks":checks,"observed":observations,"failures":failures}))
	if is_instance_valid(station): station.queue_free()
	await process_frame
	await create_timer(.25,true,false,true).timeout
	quit(0 if finished and failures.is_empty() else 1)
