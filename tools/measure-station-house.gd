extends Node
## Release-scene observer packaged by Measure-StationHouse.ps1.

const RATES := {1:KEY_1, 2:KEY_2, 4:KEY_4, 8:KEY_8}
var station
var results_dir := ""
var pack_sha := ""
var floor_count := 3
var rate := 1
var frames_warmed := 0
var warm_deadline := 0
var started_at := 0
var last_frame := 0
var initial := {}
var camera_phase := 0
var peak_actors := 0
var peak_riders := 0
var peak_queue := 0
var peak_stairs := 0
var lightest := 1.0
var darkest := 0.0
var saw_sun_shadows := false
var saw_moon_shadows := false
var intervals := PackedInt32Array()
var cpu_times := PackedFloat32Array()
var gpu_times := PackedFloat32Array()
var draw_calls := PackedInt32Array()
var clock_minutes := PackedInt32Array()
var camera_positions := PackedInt32Array()

func _ready():
	var pack := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="): pack = arg.trim_prefix("--pack=")
		if arg.begins_with("--results="): results_dir = arg.trim_prefix("--results=")
		if arg.begins_with("--floors="): floor_count = int(arg.trim_prefix("--floors="))
		if arg.begins_with("--speed="): rate = int(arg.trim_prefix("--speed="))
	if not RATES.has(rate) or floor_count not in [3,12,220] or not results_dir.is_absolute_path():
		fail("Supply an absolute results folder, a supported floor count (3/12/220) and a speed (1/2/4/8).")
		return
	if DirAccess.make_dir_recursive_absolute(results_dir) != OK or not ProjectSettings.load_resource_pack(pack,true):
		fail("Could not open the requested output directory or game pack.")
		return
	pack_sha = FileAccess.get_sha256(pack)
	station = load("res://career/station.tscn").instantiate()
	if "start_vacant" in station: station.start_vacant = false
	add_child(station)
	if not is_instance_valid(station.board):
		fail("Station House did not initialize its rendering board.")
		return
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	if floor_count == 220:
		station.house.set_mode("example")
	elif floor_count == 12 and not build_paid_tower():
		fail("The career simulation could not fund the reference 12-floor layout.")
		return
	if floor_count != 3:
		station.board.rebuild()
		station.board.fit_tower(true)
		station.refresh()
	warm_deadline = Time.get_ticks_usec()+2500000

func earn_day() -> bool:
	var h = station.house
	if not h.start_day(): return false
	for tick in 24000:
		h.tick()
		if h.phase < 0: return true
	return false

func fund(cost: int) -> bool:
	for day in 365:
		if station.house.cash >= cost: return true
		if not earn_day(): break
	return false

func build_paid_tower() -> bool:
	var h = station.house
	h.add_stair(1)
	h.add_stair(2)
	h.build_unit(3,"Office")
	for day in 18:
		if not earn_day(): return false
	var rooms := ["Apartment","Office","Hotel","Office","Café","Office"]
	while h.floors_built < floor_count:
		if not fund(1300) or not h.add_floor(): return false
		var floor_id: int = h.floors_built-1
		h.toggle_stop(floor_id)
		for side in 2:
			var unit := floor_id*2+side
			var kind: String = rooms[unit % rooms.size()]
			if not fund(h.ROOMS[kind][0]) or not h.build_unit(unit,kind): return false
	while h.cars < 3:
		if not fund(2700) or not h.add_car(): return false
	if h.rating >= 2:
		h.set_housekeeping(3)
		for floor_id in [4,8]: h.transport.edit(h,floor_id)
	for day in 3:
		if not earn_day(): return false
	return true

func press_key(code: Key):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event,true)

func start_operating_day(now: int):
	var h = station.house
	var rooms := {}
	for unit in h.floors_built*2:
		var kind: String = h.rooms[unit]
		rooms[kind] = int(rooms.get(kind,0))+1
	var population := 0
	for count in h.occupancy: population += count
	initial = {"floors":h.floors_built,"residents_and_workers":population,"cars":h.cars,
		"express":h.transport.built(),"rooms":rooms,"rating":h.rating,"day":h.day}
	press_key(KEY_SPACE)
	press_key(RATES[rate])
	initial["speed_set"] = station.speed
	if h.phase < 0 or station.speed != rate:
		fail("The shipped time controls did not start the requested operating day.")
		return
	started_at = now
	last_frame = now

func _process(_delta: float):
	if warm_deadline == 0: return
	var now := Time.get_ticks_usec()
	frames_warmed += 1
	if now < warm_deadline or frames_warmed < 120: return
	if started_at == 0:
		start_operating_day(now)
		return
	var h = station.house
	var viewport_rid := get_viewport().get_viewport_rid()
	intervals.append(now-last_frame)
	last_frame = now
	cpu_times.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid))
	gpu_times.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid))
	draw_calls.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	clock_minutes.append(h.clock_minute)
	camera_positions.append(camera_phase)
	peak_actors = maxi(peak_actors,station.board.actor_count)
	peak_riders = maxi(peak_riders,h.sim.counts[h.sim.RIDING])
	peak_queue = maxi(peak_queue,h.sim.counts[h.sim.QUEUED])
	peak_stairs = maxi(peak_stairs,h.sim.counts[h.sim.STAIRS])
	var lighting = station.board.lighting
	lightest = minf(lightest,lighting.night)
	darkest = maxf(darkest,lighting.night)
	saw_sun_shadows = saw_sun_shadows or (lighting.sun.shadow_enabled and lighting.sun.light_energy > 0.5)
	saw_moon_shadows = saw_moon_shadows or (lighting.moon.shadow_enabled and lighting.night > 0.9)
	if h.phase >= 0 and camera_phase == 0 and h.clock_minute >= 700:
		if floor_count == 220: station.pick((floor_count-1)*2)
		press_key(KEY_F)
		camera_phase = 1
	elif h.phase >= 0 and camera_phase == 1 and h.clock_minute >= 1160:
		press_key(KEY_HOME)
		camera_phase = 2
	if h.phase == -1 and h.day == initial.day+1:
		write_results(now)
	elif now-started_at > 300000000:
		fail("The operating day did not finish within five minutes.")

func write_results(now: int):
	warm_deadline = 0
	# Read back once after the final interval; this measures physical rendered pixels even on a scaled desktop.
	var size := get_viewport().get_texture().get_image().get_size()
	var lighting = station.board.lighting
	var result := {"pck_sha256":pack_sha,"release_runtime":not OS.is_debug_build(),
		"adapter":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"surface":[size.x,size.y],
		"cap":Engine.max_fps,"msaa_3d":get_viewport().msaa_3d,"shadow_atlas":ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size"),
		"soft_shadow_filter":ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"),
		"ssao":lighting.environment.ssao_enabled,"glow":lighting.environment.glow_enabled,
		"cumulative_darkness_range":[lightest,darkest],"daytime_sun_shadows":saw_sun_shadows,"nighttime_moon_shadows":saw_moon_shadows,
		"initial":initial,"speed":rate,"wall_seconds":(now-started_at)/1000000.0,"frames":intervals.size(),"complete_day":true,
		"receipt":station.house.receipt,"peak_actors":peak_actors,"peak_queued":peak_queue,"peak_riding":peak_riders,"peak_stairs":peak_stairs}
	var trace := FileAccess.open(results_dir.path_join("frames.csv"),FileAccess.WRITE)
	var report := FileAccess.open(results_dir.path_join("run.json"),FileAccess.WRITE)
	if trace == null or report == null:
		fail("Could not write the raw trace or run summary.")
		return
	trace.store_line("frame_us,viewport_cpu_ms,viewport_gpu_ms,draws,clock_minute,camera_phase")
	for i in intervals.size():
		trace.store_line("%d,%.4f,%.4f,%d,%d,%d" % [intervals[i],cpu_times[i],gpu_times[i],draw_calls[i],clock_minutes[i],camera_positions[i]])
	report.store_string(JSON.stringify(result,"\t"))
	trace.close()
	report.close()
	print(JSON.stringify(result))
	get_tree().quit()

func fail(message: String):
	warm_deadline = 0
	printerr(message)
	get_tree().quit(1)
