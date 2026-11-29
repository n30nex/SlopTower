extends SceneTree
## godot --headless --path benchmark --script ../tools/verify-sky-art.gd
## With a graphical renderer, append -- --sky-art-capture=<absolute folder> for paired views and GPU times.
const Lighting = preload("res://career/lighting.gd")
const VIEWS := [[735,"day"],[1065,"evening"],[1395,"night"]]
var station
var output := ""
var failures: Array[String] = []
var windows: Array[MultiMeshInstance3D] = []
var previous: Lighting
var comparison_camera: Camera3D
var samples := {}
var checks := 0
var completed := false

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sky-art-capture="): output = arg.trim_prefix("--sky-art-capture=")
	run.call_deferred()

func check(passed: bool, message: String) -> bool:
	checks += 1
	if not passed: failures.append(message)
	return passed

func apply_look(current: bool):
	var board = station.board
	board.lighting.sky_quad.material = board.lighting.sky_ink if current else previous.sky_ink
	for node in windows:
		node.material_override = board.sky_art.glass if current else board.lighting.window_light

func read_view(name_of_view: String) -> Image:
	var target := root.get_viewport_rid()
	var times: Array[float] = []
	for index in 22:
		await RenderingServer.frame_post_draw
		if index>=8: times.append(RenderingServer.viewport_get_measured_render_time_gpu(target))
	times.sort()
	samples[name_of_view] = {"median_gpu_ms":snappedf(times[times.size()/2],.01),
		"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}
	var image := root.get_texture().get_image()
	check(image!=null and image.save_png(output.path_join(name_of_view+".png"))==OK,"Capture the rendered "+name_of_view)
	await process_frame
	return image

func sky_patch(image: Image) -> PackedByteArray:
	var size_of_image := image.get_size()
	return image.get_region(Rect2i(int(size_of_image.x*.54),int(size_of_image.y*.11),int(size_of_image.x*.21),int(size_of_image.y*.13))).get_data()

func verify():
	station = load("res://career/station.tscn").instantiate()
	if not check("start_vacant" in station,"The playable Station House script initializes"):
		station.free()
		return
	station.start_vacant = false
	root.add_child(station)
	await process_frame
	station.set_process(false)
	var board = station.board
	if not check("sky_art" in board and board.lighting.sky_ink.shader.resource_path.ends_with("atmosphere.gdshader"),"The native tower uses the authored sky shader"): return
	for node in board.find_children("*","MultiMeshInstance3D",true,false):
		if node.material_override==board.sky_art.glass: windows.append(node)
	if not check(windows.size()>=3 and board.sky_art.glass.shader.resource_path.ends_with("glazing.gdshader"),"City and tower glazing share one native material"): return
	var tile: Texture2D = board.lighting.sky_ink.get_shader_parameter("weather_tile")
	check(tile!=null and tile.get_width()==256,"A single repeatable weather texture is available at scene startup")
	var capture := not output.is_empty()
	if capture and not check(DisplayServer.get_name()!="headless" and output.is_absolute_path() and DirAccess.make_dir_recursive_absolute(output)==OK,"The rendered comparison has a writable output and a real display"): return
	if capture:
		previous = Lighting.new()
		comparison_camera = Camera3D.new()
		previous.setup(comparison_camera)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	board.goal_span = 44
	board.goal_focus = Vector2(-1,16)
	board.camera_step(2.0)
	station.start()
	station.clock_action()
	if not check(station.paused and station.house.phase>=0,"The scenic check pauses an operating career"): return
	for view in VIEWS:
		for tick in 11000:
			if station.house.phase<0 or station.house.clock_minute>=view[0]: break
			station.house.tick()
		if not check(station.house.phase>=0 and station.house.clock_minute>=view[0],"Reach the live "+view[1]+" operating period"): return
		station.draw_scene()
		station.refresh()
		var minute: float = station.display_minute()
		var clock_hour: float = board.sky_art.glass.get_shader_parameter("hour")
		var solar_pos: Vector2 = board.lighting.sky_ink.get_shader_parameter("sun_uv")
		check(absf(fposmod(minute,1440.)/60.-clock_hour)<.01 and absf(board.sky_art.last_minute-minute)<.3,"Sky and glazing follow the simulation clock during "+view[1])
		if capture:
			previous.update_time(minute)
			apply_look(false)
			var old_view := await read_view("before-"+view[1])
			apply_look(true)
			var new_view := await read_view("after-"+view[1])
			check(sky_patch(old_view)!=sky_patch(new_view),"The authored "+view[1]+" sky visibly changes the same view")
			station._process(.35)
			for idle_frame in 3: await RenderingServer.frame_post_draw
			check(sky_patch(new_view)==sky_patch(root.get_texture().get_image()),"The "+view[1]+" sky pixels hold while the game is paused")
			await process_frame
		else: station._process(.35)
		check(is_equal_approx(minute,station.display_minute()) and is_equal_approx(clock_hour,board.sky_art.glass.get_shader_parameter("hour")) and solar_pos==board.lighting.sky_ink.get_shader_parameter("sun_uv"),"Pausing holds the glazing and orbit during "+view[1])
	completed = true

func run():
	await verify()
	if not completed and failures.is_empty(): check(false,"The environment verification reached its final operating period")
	if is_instance_valid(comparison_camera): comparison_camera.free()
	if is_instance_valid(previous): previous.free()
	windows.clear()
	# Headless ticks can queue both ambience beds before the first audio mix.
	await create_timer(.15,true,false,true).timeout
	if is_instance_valid(station): station.free()
	await process_frame
	await create_timer(.40,true,false,true).timeout
	var report := {"passed":failures.is_empty(),"checks":checks,"failures":failures,"render":samples}
	if not output.is_empty() and DirAccess.dir_exists_absolute(output):
		var file := FileAccess.open(output.path_join("sky-art-report.json"),FileAccess.WRITE)
		if file: file.store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
