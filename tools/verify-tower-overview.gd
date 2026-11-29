extends SceneTree
## Native survey input and dispatcher cross-check. Add -- --map-capture=ABSOLUTE_DIRECTORY to record gameplay views.
const House = preload("res://career/station_house.gd")
const Plan = preload("res://career/floor_plan.gd")
var station
var survey
var checks := 0
var failures: Array[String] = []
var samples := {}
var capture_dir := ""
var finished := false

func _initialize():
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--map-capture="): capture_dir = option.trim_prefix("--map-capture=")
	verify.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok: failures.append(note)
	return ok

func pointer(pos: Vector2):
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	root.push_input(move,true)

func button(pos: Vector2, down: bool, which := MOUSE_BUTTON_LEFT):
	var event := InputEventMouseButton.new()
	event.button_index = which
	event.pressed = down
	event.position = pos
	event.global_position = pos
	root.push_input(event,true)

func click(pos: Vector2):
	pointer(pos)
	button(pos,true)
	button(pos,false)

func map_pixel(column: float, level: float) -> Vector2:
	return survey.canvas.get_global_transform()*survey.canvas.map_point(column,level)

func image_capture(file: String):
	if capture_dir.is_empty(): return
	if not check(DisplayServer.get_name() != "headless" and capture_dir.is_absolute_path(),"Capture uses a graphical viewport and absolute output directory"): return
	DirAccess.make_dir_recursive_absolute(capture_dir)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if not check(image != null and image.get_size() == Vector2i(1920,1080),"Capture at native 1920 × 1080"): return
	check(image.save_png(capture_dir.path_join(file+".png")) == OK,"Write "+file)
	image.resize(960,540,Image.INTERPOLATE_LANCZOS)
	check(image.save_png(capture_dir.path_join(file+"-review.png")) == OK,"Write review "+file)

func check_room_shader(unit: int):
	if capture_dir.is_empty(): return
	var h = station.house
	var board = station.board
	var col: int = h.layout.column_of(unit)
	var f := Plan.floor_of(unit)
	var probes := PackedVector2Array()
	for tile in h.layout.width(unit):
		var probe: Vector2 = board.camera.unproject_position(Vector3(Plan.world_x(col+tile),(f+0.12)*board.H,4.06))
		if root.get_visible_rect().has_point(probe) and not survey.get_global_rect().has_point(probe): probes.append(probe)
	if not check(not probes.is_empty(),"A strained room has exposed frontage in the game camera"): return
	survey.set_process(false)
	await RenderingServer.frame_post_draw
	var with_colors := root.get_texture().get_image()
	survey.overlay.hide()
	await RenderingServer.frame_post_draw
	var normal := root.get_texture().get_image()
	survey.overlay.show()
	survey.set_process(true)
	var spread := 0.0
	for probe in probes:
		var pixel := Vector2i(probe)
		var a := with_colors.get_pixelv(pixel)
		var b := normal.get_pixelv(pixel)
		spread = maxf(spread,absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b))
	samples["rendered_frontage_rgb_difference"] = spread
	check(spread>0.22,"GPU diagnostic changes the rendered pixels on a measured room sill")

func occupied_tower():
	var h := House.new()
	h.set_mode("creative")
	for f in range(3,11): h.add_floor()
	for f in h.floors_built:
		h.layout.right[f] = 10 if f < 7 else 7
		h.layout.left[f] = -8 if f < 5 else -4
		h.stops[f] = true
		if f >= 2:
			var left_room: String = ["Office","Hotel","Apartment","Office"][f%4]
			h.build_unit(f*2,left_room)
		if f > 0: h.build_unit(f*2+1,"Office" if f%3 != 0 else "Apartment")
		if f < 5: h.build_unit(h.layout.anchor(f,-8),"Shop" if f == 0 else "Condo")
		if f < 7: h.build_unit(h.layout.anchor(f,5),"Hotel" if f%2 == 0 else "Office")
	h.cars = 1
	h.layout.lift_top = h.floors_built-1
	h.transport.extend_bank(4,0,6)
	h.sim = h.make_transit([])
	return h

func operating_views():
	var h = occupied_tower()
	station.replace_house(h,true)
	station.set_inspector_visible(false)
	station.refresh()
	station.draw_scene()
	station.board.goal_span = 52
	station.board.goal_focus = Vector2(8,20)
	station.board.camera_step(2.0)
	click(station.map_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	if not check(survey.is_open(),"The shipped map button opens the survey"): return
	survey.refresh(true)
	check(survey.data.west == -8 and survey.data.east == 10,"Atlas takes the union of real, asymmetric floor intervals")
	var condo: int = h.layout.anchor(3,-8)
	pointer(map_pixel(-5.4,3.5))
	await image_capture("tower-map")
	survey.set_mode(survey.data.PRICES)
	h.set_rent(condo,2)
	survey.refresh()
	check(survey.data.colors[condo] == survey.data.CAUTION and survey.data.price_description(condo).contains("8,600"),"Premium listing uses its real asking price and service threshold")
	var hunit: int = h.layout.anchor(2,5)
	survey.set_mode(survey.data.HOTELS)
	h.operations.dirty[hunit] = 4
	survey.refresh()
	check(survey.data.colors[hunit] == survey.data.CAUTION and h.operations.ready(h,hunit) == 10,"Hotel overlay distinguishes four dirty rooms and ten ready rooms")
	h.operations.dirty[hunit] = 14
	survey.refresh()
	check(survey.data.colors[hunit] == survey.data.BAD,"Dirty rooms can block all new bookings")
	h.operations.dirty[hunit] = 0
	h.occupancy[hunit] = 14
	survey.refresh()
	check(survey.data.colors[hunit] == survey.data.FIXED,"A sold-out clean hotel has a distinct status from blocked rooms")
	var pixel: Vector2 = survey.overlay.grid*Vector2(5.0,2.0)
	var actual: Vector2 = station.board.camera.unproject_position(Vector3(5*Plan.TILE,2*station.board.H,4.06))
	check(pixel.distance_to(actual)<0.01 and survey.overlay.frontage.bound == survey.data.atlas,"Cutaway and map share the exact frontage atlas and projected world plane")
	survey.set_mode(survey.data.CONDITION)
	check(survey.data.colors[4] == survey.data.FIXED,"No invented tenant score before the first observation")
	survey.set_mode(survey.data.WAITS)
	if not check(h.start_day(),"Operating fixture opens for work"): return
	var saw_two := false
	var peak_age := 0
	var captured := false
	for tick in 1750:
		h.tick()
		survey.data.sample_queues()
		var sim = h.sim
		var observed := {}
		if h.phase >= 0 and h.cohort_started:
			for id in sim.population:
				if sim.state[id] != sim.QUEUED: continue
				var landing := Vector2i(sim.bank_for[id],sim.ride_from[id])
				var tally: Vector2i = observed.get(landing,Vector2i.ZERO)
				observed[landing] = Vector2i(tally.x+1,maxi(tally.y,sim.now-sim.state_since[id]))
		if not check(observed == survey.data.waiting,"Live FIFO wait values agree with all physical independently counted travelers at tick %d" % tick): break
		var busy := {}
		for landing: Vector2i in observed:
			busy[landing.x] = true
			peak_age = maxi(peak_age,observed[landing].y)
		saw_two = saw_two or busy.size() >= 2
		if not captured and peak_age >= 22 and saw_two:
			station.board.goal_span = 34
			station.board.goal_focus = Vector2(3,12)
			station.board.camera_step(2.0)
			station.paused = true
			station.refresh()
			station.draw_scene()
			survey.refresh(true)
			pointer(Vector2(960,720))
			await image_capture("lift-queues")
			captured = true
		if captured and h.phase >= 1 and not h.cohort_started: break
	check(captured and saw_two,"Simultaneous banks accumulate and clear measured waits during the morning")
	check(survey.data.waiting.is_empty(),"Finishing a cohort removes its live waits")
	survey.set_mode(survey.data.CONDITION)
	survey.refresh(true)
	var report: Dictionary = h.tenant_query.evaluation(h,4)
	check(report.observed and survey.data.description(-2,2,4).contains("%d/100" % report.score),"Completed trips supply live tenant scores and their actual reason")
	var worst := 101
	var stressed_unit := -1
	for unit: int in h.units_in_use():
		var service: Dictionary = h.tenant_query.evaluation(h,unit)
		if service.get("high",0) > 0 and service.score < worst:
			worst = service.score
			stressed_unit = unit
	if check(stressed_unit >= 0,"Delayed tenants register pressure at an actual room"):
		var floor_id := Plan.floor_of(stressed_unit)
		var col: int = h.layout.column_of(stressed_unit)
		var offset: int = ((h.floors_built-1-floor_id)*survey.data.WIDTH+col-Plan.WEST)*4
		check(survey.data.strain[stressed_unit] == 1 and survey.data.pixels[offset+3] == 160,"Strained tenants set the shader's hatch flag on their own room")
		station.board.goal_span = 37
		station.board.goal_focus = Vector2(h.layout.center(stressed_unit),clampf((floor_id+0.5)*station.board.H,12,25))
		station.board.camera_step(2.0)
		station.paused = true
		station.refresh()
		station.draw_scene()
		survey.refresh(true)
		pointer(map_pixel(col+0.5,floor_id+0.5))
		await image_capture("tenant-condition")
		await check_room_shader(stressed_unit)
	samples["morning"] = {"simultaneous_banks":saw_two,"peak_wait_s":peak_age,"office_score":report.score,"lowest_strained_score":worst}

func tall_navigation():
	var h := House.new()
	h.set_mode("example")
	for f in h.floors_built:
		h.layout.right[f] = 11
		if f < 40: h.layout.left[f] = -12
	var suite := h.layout.anchor(217,6)
	check(h.build_unit(suite,"Condo"),"A four-tile listing fits off-center near the roof")
	station.replace_house(h,true)
	station.set_inspector_visible(false)
	survey.set_mode(survey.data.PRICES)
	click(station.map_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	if not check(survey.is_open() and survey.canvas.count == 220,"The complete 220-floor tower fits the initial map"): return
	var rail: Rect2 = survey.canvas.rail_rect()
	var finger: Vector2 = survey.canvas.get_global_transform()*(rail.position+Vector2(4,1.0))
	click(finger)
	station.board.camera_step(2.0)
	click(survey.detail.get_global_rect().get_center())
	if not check(survey.canvas.first == 208 and survey.canvas.count == 12,"The rail and detail lens resolve all final twelve floors"): return
	var cash: int = h.cash
	var right_tile := map_pixel(9.5,217.5)
	station.construction.choose("Office")
	check(station.construction.over_controls(right_tile),"An armed construction tool yields to the floor map")
	click(right_tile)
	check(station.selected == suite and station.construction.tool.is_empty() and station.board.goal_focus.is_equal_approx(Vector2(h.layout.center(suite),217.5*station.board.H)),"Click on the far edge disarms construction and selects the exact four-tile listing")
	station.board.camera_step(2.0)
	survey.refresh()
	var from := map_pixel(7.0,217.5)
	var to := map_pixel(6.0,214.5)
	pointer(from)
	button(from,true)
	pointer(to)
	button(to,false)
	check(station.selected == suite and station.board.goal_focus.y < 215*station.board.H and h.cash == cash,"Dragging the camera rectangle pans floors without a selection or purchase")
	station.board.camera_step(2.0)
	survey.refresh()
	var view: PackedVector2Array = survey.canvas.outline
	check(view.size()==4 and Geometry2D.is_point_in_polygon(survey.canvas.grid*Vector2(station.board.focus.x/Plan.TILE,station.board.focus.y/station.board.H),view),"The map outlines the current projected camera extent")
	click(survey.detail.get_global_rect().get_center())
	click(map_pixel(-6,165.5))
	check(station.selected == suite,"Clicking outside a setback never purchases or selects an invisible bay")
	var stale: int = -8-Plan.WEST+(h.floors_built-1-165)*survey.data.WIDTH
	check(survey.data.pixels[4*stale+3]==0 and survey.data.atlas.get_height()==220,"Unbuilt space stays transparent at full height")
	survey.close_map()
	check(survey.overlay.visible and not survey.pointer_over(right_tile),"Closing the panel keeps the selected cutaway diagnostic and releases input")
	var saved: Dictionary = station.saved_view()
	survey.set_mode(survey.data.STRUCTURE)
	station.resume_view(saved)
	check(survey.get_mode()==survey.data.PRICES and survey.overlay.visible and not survey.is_open(),"Restoring the player's view preserves cutaway diagnostics and panel visibility")
	samples["navigation"] = {"floors":h.floors_built,"last_lens_first":209,"selected":h.layout.address(suite),"map_texels":survey.data.WIDTH*h.floors_built}

func run():
	station = load("res://career/station.tscn").instantiate()
	if not check("start_vacant" in station,"Game scene loads"): return
	station.start_vacant = false
	root.add_child(station)
	await process_frame
	await process_frame
	station.set_process(false)
	survey = station.overview
	await operating_views()
	if not capture_dir.is_empty():
		# The remaining tall-tower checks run identically in headless mode.
		print("Overview captures complete")
	await tall_navigation()
	finished = true

func verify():
	await run()
	print(JSON.stringify({"passed":finished and failures.is_empty(),"checks":checks,"measurements":samples,"errors":failures}))
	if DisplayServer.get_name() == "headless":
		if is_instance_valid(station): station.queue_free()
		await process_frame
		await create_timer(.25,true,false,true).timeout
	quit(0 if finished and failures.is_empty() else 1)
