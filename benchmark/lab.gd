extends Node3D

const Simulation = preload("res://simulation.gd")
const Section = preload("res://section.gd")
const PanelUI = preload("res://panel.gd")
const Recorder = preload("res://recorder.gd")
var sim
var section
var hud
var speed := 1
var paused := false
var status := ""
var debt := 0.0
var last_usec := 0
var crowd_clock := 0.0
var hud_clock := 0.0
var drag := false
var moved := false
var press_pos := Vector2.ZERO
var recording
var phase := "play"
var warm_start := 0
var previous_view := "Lobby"
var frames_recorded := 0
var next_probe := 0
var probe_started := 0
var probe_floor := -1
var probe_view := ""
var probe_accepted := false
var probe_serial := 0
var output_dir := ""
var requested_dir := ""
var automated := false
var has_report := false
var gallery := false
var gallery_index := -1
var gallery_frames := 0
var startup_error := false

func _ready():
	if "--verify" in OS.get_cmdline_user_args():
		set_process(false)
		var result: Dictionary = preload("res://verify.gd").new().run()
		print(JSON.stringify(result))
		get_tree().quit(0 if result.passed else 1)
		return
	var layout := "baseline"
	for arg in OS.get_cmdline_user_args():
		if arg == "--capture":
			automated = true
		elif arg == "--gallery":
			gallery = true
		elif arg.begins_with("--out="):
			requested_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--layout="):
			layout = arg.trim_prefix("--layout=")
	if layout not in Simulation.VARIANTS:
		printerr("Unknown layout: " + layout)
		get_tree().quit(2)
		startup_error = true
		return
	sim = Simulation.new(layout)
	section = Section.new()
	add_child(section)
	section.build(sim)
	hud = PanelUI.new()
	add_child(hud)
	hud.build(self)
	hud.sync_controls()
	hud.refresh()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	RenderingServer.frame_post_draw.connect(post_draw)
	Engine.max_fps = 60
	last_usec = Time.get_ticks_usec()
	if automated:
		start_capture()
	elif gallery:
		if not prepare_output():
			get_tree().quit(2)
			return
		paused = true
		for i in 28:
			sim.tick()
		advance_gallery()

func measuring() -> bool:
	return phase in ["warmup", "capture", "between"]

func reset_sim(layout: String):
	sim = Simulation.new(layout)
	section.sim = sim
	section.update_camera()
	section.refresh_people()
	section.refresh_cars(1.0)
	debt = 0
	hud.plot.history.clear()
	hud.last_plot_tick = -1
	hud_clock = 1.0
	crowd_clock = 1.0

func change_layout(index: int):
	if measuring():
		return
	reset_sim(Simulation.VARIANTS[index])
	paused = false
	status = ""
	hud.sync_controls()

func change_view(which: String, automatic := false):
	if measuring() and not automatic:
		return
	section.preset(which)
	if which == "Room":
		section.select_floor(12)
	elif which == "Lobby":
		section.select_floor(0)
	section.refresh_people()
	section.refresh_cars(1)
	hud.sync_controls()
	hud.update_floor()

func step_floor(amount: int):
	if measuring():
		return
	var floor_no := clampi(int(section.selection) + amount, 0, sim.floors - 1)
	section.focus.y = floor_no * Section.H + Section.H * 0.5
	section.view_name = "Free"
	section.update_camera()
	section.select_floor(floor_no)
	section.refresh_people()
	hud.sync_controls()
	hud.update_floor()

func set_speed(value: int):
	if not measuring():
		speed = value
		hud.sync_controls()

func toggle_pause():
	if not measuring():
		paused = not paused
		hud.sync_controls()

func toggle_capture():
	if measuring():
		phase = "play"
		recording = null
		probe_started = 0
		speed = 1
		status = "Benchmark canceled"
		Engine.max_fps = 60
		hud.sync_controls()
	else:
		start_capture()

func prepare_output() -> bool:
	if requested_dir.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace(":", "-")
		output_dir = "user://captures".path_join(stamp + "-" + str(OS.get_process_id()) + "-" + str(Time.get_ticks_msec()))
	else:
		output_dir = requested_dir
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	if err != OK:
		status = "Capture folder unavailable"
		printerr(status + ": " + error_string(err))
	return err == OK

func open_results():
	if has_report:
		OS.shell_open(ProjectSettings.globalize_path(output_dir))

func start_capture():
	if not prepare_output():
		if automated:
			get_tree().quit(2)
		return
	has_report = false
	phase = "warmup"
	status = "Benchmark warming up"
	paused = false
	Engine.max_fps = 0
	warm_start = Time.get_ticks_usec()
	hud.sync_controls()

func start_pass(rate: int):
	speed = rate
	reset_sim("baseline")
	change_view("Lobby", true)
	phase = "capture"
	status = "Benchmark running   ·   %d×" % speed
	recording = Recorder.new(speed, output_dir)
	last_usec = Time.get_ticks_usec()
	previous_view = "Lobby"
	frames_recorded = 0
	next_probe = last_usec + 450000
	probe_started = 0
	probe_serial = 0
	hud.sync_controls()

func finish_pass():
	var result: Dictionary = recording.finish(sim, get_viewport(), debt)
	if result.has("error"):
		printerr(result.error)
		status = result.error
		phase = "play"
		recording = null
		if automated:
			get_tree().quit(2)
		return
	print("Captured %dx: %d ticks, %s" % [speed, sim.now, result.travel.digest])
	probe_started = 0
	recording = null
	if speed == 1:
		phase = "between"
		return
	phase = "play"
	has_report = true
	paused = true
	status = "Benchmark complete   ·   Results saved"
	Engine.max_fps = 60
	hud.sync_controls()
	hud.refresh()
	if automated:
		get_tree().quit(0)

func try_probe():
	# Choose a visible floor, then send a press and release through the normal viewport.
	probe_serial += 1
	var span_f: int = maxi(1, floori(section.span * 0.25 / Section.H))
	var middle := roundi(section.focus.y / Section.H)
	var f := clampi(middle + (1 if probe_serial % 2 else -1) * (1 + probe_serial % span_f), 0, sim.floors - 1)
	if f == section.selection:
		f = mini(f + 1, sim.floors - 1)
	var x: float = clampf(section.focus.x, -section.half_width(f) + 1, section.half_width(f) - 1)
	var point: Vector2 = section.camera.unproject_position(Vector3(x, (f + 0.48) * Section.H, 4.7))
	probe_floor = f
	probe_view = section.view_name
	probe_accepted = false
	recording.views[probe_view].attempted += 1
	probe_started = Time.get_ticks_usec()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event, true)

func post_draw():
	if probe_started and recording != null:
		if probe_accepted and section.selection == probe_floor:
			recording.views[probe_view].selection.append((Time.get_ticks_usec() - probe_started) / 1000.0)
		probe_started = 0
	if gallery and gallery_index >= 0:
		gallery_frames += 1
		if gallery_frames == 12:
			var image := get_viewport().get_texture().get_image()
			var path := output_dir.path_join(Section.VIEWS[gallery_index].to_lower() + ".jpg")
			if image.save_jpg(path, 0.91) != OK:
				get_tree().quit(2)
				return
			advance_gallery.call_deferred()

func advance_gallery():
	gallery_index += 1
	gallery_frames = 0
	if gallery_index == Section.VIEWS.size():
		gallery = false
		get_tree().quit()
		return
	change_view(Section.VIEWS[gallery_index])
	hud.refresh()

func _process(_delta):
	if startup_error:
		return
	var current := Time.get_ticks_usec()
	var elapsed := (current - last_usec) / 1000000.0
	last_usec = current
	if phase == "warmup":
		var age := (current - warm_start) / 1000000.0
		if age >= 2.4:
			start_pass(1)
			return
		var view: String = Section.VIEWS[mini(2, int(age / 0.8))]
		if view != section.view_name:
			change_view(view, true)
		return
	if phase == "between":
		start_pass(4)
		return
	if recording != null:
		if frames_recorded > 0:
			var rid := get_viewport().get_viewport_rid()
			recording.frame(previous_view, elapsed * 1000.0,
				RenderingServer.viewport_get_measured_render_time_cpu(rid), RenderingServer.viewport_get_measured_render_time_gpu(rid),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), sim)
		frames_recorded += 1
		if sim.finished():
			finish_pass()
			return
	if not paused and not sim.finished():
		var frequency: float = float(sim.spec.simulation_seconds_per_real_second) * speed
		debt += elapsed
		var steps := 0
		while debt >= 1.0 / frequency and steps < 64 and not sim.finished():
			var start_tick := Time.get_ticks_usec()
			sim.tick()
			if recording != null:
				recording.tick_times.append((Time.get_ticks_usec() - start_tick) / 1000.0)
			debt -= 1.0 / frequency
			steps += 1
		section.refresh_cars(clampf(debt * frequency, 0, 1))
	if recording != null:
		var view: String = Section.VIEWS[(int(sim.now) / 140) % 3]
		if section.view_name != view:
			change_view(view, true)
		previous_view = view
		if speed == 4 and current >= next_probe and not sim.finished():
			try_probe()
			next_probe = current + 450000
	crowd_clock += elapsed
	hud_clock += elapsed
	if crowd_clock >= 1.0 / 20.0:
		section.refresh_people()
		crowd_clock = 0.0
	if hud_clock >= 0.2:
		hud.refresh()
		hud_clock = 0.0

func _unhandled_input(event: InputEvent):
	if hud == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: change_view("Lobby")
			KEY_2: change_view("Room")
			KEY_3: change_view("Skyline")
			KEY_SPACE: toggle_pause()
			KEY_R: change_layout(Simulation.VARIANTS.find(sim.variant))
			KEY_B: toggle_capture()
			KEY_ESCAPE:
				if measuring():
					toggle_capture()
			KEY_F11:
				var fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				drag = true
				moved = false
				press_pos = event.position
			else:
				if drag and not moved and event.button_index == MOUSE_BUTTON_LEFT:
					var f: int = section.floor_at(event.position)
					if f >= 0:
						section.select_floor(f)
						hud.update_floor()
						if probe_started and f == probe_floor:
							probe_accepted = true
				drag = false
		elif event.pressed and not measuring():
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				section.zoom(0.79)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				section.zoom(1.0 / 0.79)
			hud.sync_controls()
	elif event is InputEventMouseMotion and drag and not measuring():
		if event.position.distance_to(press_pos) > 4:
			moved = true
		if moved:
			section.pan(event.relative)
			hud.sync_controls()
