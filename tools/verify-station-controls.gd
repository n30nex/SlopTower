extends SceneTree
## Run from the repository root with Godot --headless --path benchmark --script ../tools/verify-station-controls.gd.
## The fixture only writes disposable saves below the system temp directory.

const Saves = preload("res://career/saves.gd")
var failed: Array[String] = []
var checks := 0
var station

func _initialize():
	verify.call_deferred()

func expect(ok: bool, caption: String):
	checks += 1
	if not ok:
		failed.append(caption)

func key(code: Key):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)

func pointer(position: Vector2, button: MouseButton, down: bool, double := false):
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = button
	event.pressed = down
	event.double_click = double
	root.push_input(event,true)

func drag(from: Vector2, to: Vector2):
	pointer(from,MOUSE_BUTTON_MIDDLE,true)
	var movement := InputEventMouseMotion.new()
	movement.position = to
	movement.global_position = to
	movement.relative = to-from
	movement.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	root.push_input(movement,true)
	pointer(to,MOUSE_BUTTON_MIDDLE,false)

func advance(seconds: float):
	for i in roundi(seconds*60):
		station._process(1.0/60.0)

func hold(code: Key, seconds: float):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		if down: advance(seconds)

func end_day(house):
	house.start_day()
	var ticks := 0
	while house.phase >= 0 and ticks < 12000:
		house.tick()
		ticks += 1
	return house.receipt.duplicate(true)

func verify():
	station = load("res://career/station.tscn").instantiate()
	station.start_vacant = false
	root.add_child(station)
	await process_frame
	# Explicit steps give keyboard and camera checks a repeatable frame interval.
	station.set_process(false)
	var board = station.board
	if not is_instance_valid(board):
		printerr("The station scene did not finish constructing its board.")
		quit(1)
		return
	var initial_span: float = board.span
	var target: Vector2 = board.camera.unproject_position(Vector3(10,board.H*1.45,4.06))
	pointer(target,MOUSE_BUTTON_LEFT,true)
	pointer(target,MOUSE_BUTTON_LEFT,false)
	expect(station.selected == 3, "Clicking the empty second-floor bay selects it")
	var anchor: Vector3 = board.plane_point(target)
	pointer(target,MOUSE_BUTTON_WHEEL_UP,true)
	advance(0.75)
	expect(board.span < initial_span, "Wheel zoom moves in")
	expect(board.plane_point(target).distance_to(anchor) < 0.15, "Wheel zoom preserves the point beneath the pointer")
	var before: Vector2 = board.focus
	drag(target,target+Vector2(62,28))
	advance(0.75)
	expect(board.focus.distance_to(before) > 0.25 and station.selected == 3, "Drag pans without selecting a new bay")
	key(KEY_F)
	advance(0.75)
	expect(board.span <= 14 and absf(board.focus.x-10.1)<1.0, "F focuses the selected bay")
	key(KEY_HOME)
	advance(0.75)
	expect(absf(board.span-initial_span)<0.03,"Home restores the whole building")
	before = board.focus
	hold(KEY_D,0.3)
	advance(0.3)
	expect(board.focus.x > before.x+0.4,"Holding D pans the camera right")
	key(KEY_HOME)
	advance(0.75)
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = target
	pinch.factor = 1.2
	anchor = board.plane_point(target)
	root.push_input(pinch,true)
	advance(0.75)
	expect(board.span < initial_span and board.plane_point(target).distance_to(anchor) < 0.15,"Pinch zoom preserves its target")
	pointer(target,MOUSE_BUTTON_LEFT,true,true)
	pointer(target,MOUSE_BUTTON_LEFT,false)
	advance(0.75)
	expect(station.selected == 3 and board.span <= 14,"Double-click focuses the bay beneath the pointer")
	key(KEY_HOME)
	advance(0.75)
	station.room_buttons["Office"].pressed.emit()
	expect(station.house.rooms[3] == "Office" and station.house.cash == 13300,"The selected bay builds once at the quoted price")
	var save_path := OS.get_temp_dir().path_join("station-controls-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()])
	var first_cash: int = station.house.cash
	expect(Saves.write_slot(station.house,save_path),"First save writes atomically")
	station.car_button.pressed.emit()
	expect(Saves.write_slot(station.house,save_path),"Replacing an existing save succeeds")
	var loaded = Saves.load_slot(save_path)
	expect(loaded != null and loaded.cash == first_cash-2700 and loaded.cars == 2,"A shareable slot restores the current layout and balance")
	var broken := FileAccess.open(save_path,FileAccess.WRITE)
	if broken != null:
		broken.store_string("{")
		broken.close()
	var backup = Saves.load_slot(save_path)
	expect(backup != null and backup.cash == first_cash and backup.cars == 1,"Corruption recovers the previous valid save")
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(save_path+suffix): DirAccess.remove_absolute(save_path+suffix)
	# Compare the regular day with periods completed by the time-navigation controls.
	var identical = Saves.restore(Saves.snapshot(station.house))
	var regular: Dictionary = end_day(identical)
	key(KEY_SPACE)
	expect(station.house.phase >= 0,"Space opens the day")
	var starting_minute: int = station.house.clock_minute
	advance(1.0)
	var normal_progress: int = station.house.clock_minute-starting_minute
	expect(normal_progress > 0,"The default clock advances")
	key(KEY_SPACE)
	var paused_minute: int = station.house.clock_minute
	var paused_tick: int = station.house.sim.now
	var paused_animation = board.actors.material.get_shader_parameter("motion_time")
	advance(1.0)
	expect(station.house.clock_minute == paused_minute and station.house.sim.now == paused_tick,"Pause freezes the clock and traveler simulation")
	expect(board.actors.material.get_shader_parameter("motion_time") == paused_animation,"Pause freezes skeletal motion")
	key(KEY_SPACE)
	key(KEY_8)
	var fast_minute: int = station.house.clock_minute
	advance(1.0)
	expect(station.speed==8 and station.house.clock_minute-fast_minute>=normal_progress*6,"8× advances the same clock at fast speed")
	for code in [KEY_1,KEY_2,KEY_4,KEY_8]:
		key(code)
		expect(station.speed == {KEY_1:1,KEY_2:2,KEY_4:4,KEY_8:8}[code],"Time speed key "+OS.get_keycode_string(code))
	if not board.visible_people.is_empty():
		var person: int = board.visible_people.keys()[0]
		var screen: Vector2 = board.camera.unproject_position(board.visible_people[person])
		var hit: int = board.person_at(screen)
		pointer(screen,MOUSE_BUTTON_LEFT,true)
		pointer(screen,MOUSE_BUTTON_LEFT,false)
		expect(hit >= 0 and board.watched_person == hit and station.inspector_tabs.current_tab == 1,"Clicking a visible traveler opens their inspector")
	else:
		expect(false,"Morning simulation renders travelers to inspect")
	for i in 24:
		if station.house.phase == -1: break
		key(KEY_N)
		for frame in 200:
			if station.skip_phase < 0: break
			station._process(1.0/60.0)
	expect(station.house.phase == -1 and station.house.day == 2,"Next-period input completes a 24-hour day")
	expect(station.house.receipt == regular,"Fast-forward preserves all journeys and the day-end ledger")
	station.inspector_tabs.current_tab = 2
	await process_frame
	var wallet: int = station.house.cash
	var kw: int = station.house.utilities.capacity()
	var upgrade: Vector2 = station.power_button.get_global_rect().get_center()
	pointer(upgrade,MOUSE_BUTTON_LEFT,true)
	pointer(upgrade,MOUSE_BUTTON_LEFT,false)
	expect(station.house.utilities.capacity() == kw+100 and station.house.cash == wallet-2400,"Clicking the Tower-tab electrical upgrade adds 100 kW for $2,400")
	station.site_picker.modes.select(2)
	station.site_picker.confirmed.emit()
	expect(station.house.creative and station.house.floors_built==220,"The new-tower dialog opens the populated 220-floor example")
	station.floor_picker.value = 220
	station.floor_picker.get_line_edit().text_submitted.emit("220")
	await process_frame
	advance(1.0)
	expect(int(station.selected/2)==219 and absf(board.focus.y-219.5*board.H)<0.4 and board.span<14,"The floor picker focuses an upper room on floor 220")
	key(KEY_HOME)
	advance(1.2)
	var roof: Vector2 = board.camera.unproject_position(Vector3(0,220*board.H,4.06))
	var lobby: Vector2 = board.camera.unproject_position(Vector3(0,0,4.06))
	var height: float = root.get_visible_rect().size.y
	expect(roof.y>height*0.04 and lobby.y<height*0.97 and roof.y<lobby.y,"Home fits the roof and lobby of a 220-floor tower")
	print(JSON.stringify({"checks":checks,"failures":failed,"passed":failed.is_empty()}))
	station.queue_free()
	await process_frame
	await create_timer(.25,true,false,true).timeout
	quit(0 if failed.is_empty() else 1)
