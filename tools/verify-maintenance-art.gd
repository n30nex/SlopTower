extends SceneTree
## Godot --headless --path benchmark --script ../tools/verify-maintenance-art.gd
## Add -- --service-art-capture=<absolute folder> on a graphical display for images.
const House = preload("res://career/station_house.gd")
const Board = preload("res://career/board.gd")
const Equipment = preload("res://career/art/service_equipment.gd")
const Actors = preload("res://career/actors.gd")
var board: Board
var failures: Array[String] = []
var checks := 0
var output := ""
var metrics := {}

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--service-art-capture="): output = arg.trim_prefix("--service-art-capture=")
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok: failures.append(message)
	return ok

func photographed(h, unit: int) -> Equipment:
	var location := Equipment.anchor_for(h,unit)
	board.house = h
	board.rebuild()
	board.highlight(unit)
	board.focus = Vector2(location.x+2.14,location.y+1.80)
	board.goal_focus = board.focus
	board.span = 8.75
	board.goal_span = board.span
	board.apply_camera()
	var index: int = House.Plan.floor_of(unit)/board.GROUP
	return board.groups[index].detail.get_node_or_null("MaintenanceEquipment") as Equipment

func draw(h, seconds: float):
	board.lighting.update_time(h.clock_minute)
	board.redraw_traffic(1.0,seconds)

func until_minute(h, target: int):
	for tick in 4000:
		if h.phase<0 or h.clock_minute>=target: return
		h.tick()

func capture(stem := "") -> Image:
	if output.is_empty(): return null
	for i in 7: await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if not stem.is_empty():
		check(image.get_size()==Vector2i(1920,1080) and image.save_png(output.path_join(stem+".png"))==OK,"Capture "+stem+" in the native 1920 x 1080 game camera")
	return image

func difference(one: Image, two: Image, first: Vector3, other: Vector3, threshold := 12) -> int:
	var pixels := Vector2(one.get_size())/root.get_visible_rect().size
	var a := board.camera.unproject_position(first)*pixels
	var b := board.camera.unproject_position(other)*pixels
	var bounds := Rect2i(Vector2i(a.min(b)),Vector2i(a.max(b)-a.min(b))).intersection(Rect2i(Vector2i.ZERO,one.get_size()))
	var changed := 0
	for y in range(bounds.position.y,bounds.end.y):
		for x in range(bounds.position.x,bounds.end.x):
			var c := one.get_pixel(x,y)
			var d := two.get_pixel(x,y)
			if maxi(absi(c.r8-d.r8),maxi(absi(c.g8-d.g8),absi(c.b8-d.b8)))>threshold: changed += 1
	return changed

func prop_count(batch: MultiMesh) -> int:
	return batch.visible_instance_count if batch else 0

func stage_bounds(group: Equipment, unit: int):
	var index := group.units.find(unit)
	if not check(index>=0,"The selected office has its own air handler in the floor slice"): return
	var at := group.anchors[index]
	var west: float = board.house.layout.column_of(unit)*House.Plan.TILE
	var east: float = west+board.house.layout.width(unit)*House.Plan.TILE
	check(at.x-1.32>west and at.x+.93<east,"The cabinet, repair cart and human approach fit within the occupied tenant footprint")
	check(at==Equipment.anchor_for(board.house,unit),"The worker and cabinet use the same anchor across camera changes")
	var joints := {}
	var surface := group.cabinets.mesh.surface_get_arrays(0)
	for uv: Vector2 in surface[Mesh.ARRAY_TEX_UV]: joints[roundi(uv.x)] = true
	check(joints.has(1) and joints.has(2) and joints.has(3),"The appliance mesh has an impeller, vertical service-door hinge and status lamp")
	check(group.cabinets.mesh.get_surface_count()==1 and group.cabinets.mesh.surface_get_material(0)==board.interior_art.equipment_finish,"All tenant cabinets draw in one instanced mesh with a shared material")

func exercise_site(site: String, photographs: bool):
	var waiting := House.new(site)
	waiting.set_mode("service_call")
	var unit: int = waiting.layout.anchor(House.ServiceCall.OFFICE_FLOOR,House.ServiceCall.OFFICE_COLUMN)
	var queued := photographed(waiting,unit)
	if not check(queued!=null and waiting.rooms[unit]=="Office","Construct the playable district's third-floor office and its equipment"): return
	stage_bounds(queued,unit)
	check(queued.cabinets.instance_count==queued.units.size() and prop_count(queued.signs)==1 and prop_count(queued.carts)==0,"The reported air handler displays one field ticket and no technician cart")
	waiting.start_day()
	until_minute(waiting,540)
	draw(waiting,22)
	var anchor := Equipment.anchor_for(waiting,unit)
	var rotor_top := anchor+Vector3(-.65,1.48,.43)
	var rotor_bottom := anchor+Vector3(.25,.58,.43)
	var machine_top := anchor+Vector3(-1.43,1.88,.50)
	var machine_bottom := anchor+Vector3(1.02,.16,2.61)
	var stopped: Image
	if photographs and not output.is_empty():
		stopped = await capture("air-handler-reported")
		draw(waiting,22.36)
		var held: Image = await capture()
		metrics.stalled_rotor_pixels = difference(stopped,held,rotor_top,rotor_bottom,15)
		check(metrics.stalled_rotor_pixels<=5,"A reported fan stays stopped while other tower animations run")
	var funded := House.new(site)
	funded.set_mode("service_call")
	if not check(funded.set_technicians(1),"Staff the service shift using the career budget"): return
	var equipment := photographed(funded,unit)
	funded.start_day()
	var worker: int = funded.maintenance.technician_for(unit)
	board.watched_person = worker
	if not check(worker>=0 and funded.person_role(worker)=="Repair technician","The allocated person has an inspectable repair assignment"): return
	var transported := false
	for tick in 1500:
		if funded.maintenance.state(unit)=="working" or funded.phase<0: break
		funded.tick()
		if not funded.cohort_started: continue
		for leg in funded.trips.size():
			if funded.trips[leg][0]!=worker or funded.sim.state[leg]!=funded.sim.RIDING: continue
			draw(funded,6)
			transported = board.visible_people.has(worker) and board.carried_item(funded.trips[leg])==Actors.TOOL_CASE
	check(transported,"The named technician and tool case ride the actual car to the assigned office")
	until_minute(funded,540)
	await process_frame
	await process_frame
	draw(funded,22)
	if not check(funded.maintenance.state(unit)=="working" and funded.current_unit[worker]==unit and board.visible_people.has(worker),"The technician is on site before the working pose starts"): return
	check(prop_count(equipment.signs)==0 and prop_count(equipment.carts)==1 and board.repair_tool_count==1,"The ticket gives way to the open cabinet, tool cart and hand-held ratchet (%s: %d signs, %d carts, %d ratchets)" % [site,prop_count(equipment.signs),prop_count(equipment.carts),board.repair_tool_count])
	check(board.watched_foot.distance_to(anchor+Vector3(.43,.17,1.17))<.01,"The repair stance meets the assigned appliance")
	var arrived: int = funded.maintenance.arrived_at[unit]
	var due: int = funded.maintenance.due_at[unit]
	check(due-arrived==funded.maintenance.WORK_MINUTES,"The visible job uses the simulated service duration")
	if photographs and not output.is_empty():
		var working: Image = await capture("air-handler-repair")
		metrics.working_change_pixels = difference(stopped,working,machine_top,machine_bottom,18)
		check(metrics.working_change_pixels>650,"The active work changes the photographed equipment at the same clock minute")
		draw(funded,22)
		var paused: Image = await capture()
		var actor_top := anchor+Vector3(-.30,1.85,.98)
		var actor_bottom := anchor+Vector3(1.08,.16,1.55)
		metrics.paused_worker_pixels = difference(working,paused,actor_top,actor_bottom,12)
		check(metrics.paused_worker_pixels<=4,"Holding the presentation time holds the technician's pose and ratchet")
		draw(funded,22.52)
		var stroke: Image = await capture()
		metrics.ratchet_stroke_pixels = difference(working,stroke,actor_top,actor_bottom,12)
		check(metrics.ratchet_stroke_pixels>=14,"Two phases of the real repair stroke give different rendered silhouettes")
	until_minute(funded,due+2)
	await process_frame
	await process_frame
	draw(funded,27)
	check(funded.maintenance.state(unit)=="repaired" and prop_count(equipment.signs)==0 and prop_count(equipment.carts)==0 and board.repair_tool_count==0,"The equipment clears and the technician puts away the ratchet on real completion")
	if photographs and not output.is_empty():
		var restored: Image = await capture("air-handler-restored")
		draw(funded,27.16)
		var rotating: Image = await capture()
		metrics.working_rotor_pixels = difference(restored,rotating,rotor_top,rotor_bottom,14)
		check(metrics.working_rotor_pixels>=32,"The cleared impeller turns behind its closed guard")
	metrics[site] = {"technician":worker,"arrived":arrived,"completed":funded.maintenance.completed_at[unit]}
	board.watched_person = -1

func check_highrise():
	var large := House.new()
	large.set_mode("example")
	board.house = large
	board.rebuild()
	board.fit_tower(true)
	draw(large,1)
	var close_slices := 0
	for group in board.groups:
		if group.detail!=null and group.detail.is_visible_in_tree(): close_slices += 1
	check(large.floors_built==220 and close_slices==0 and not board.light_detail,"The 220-floor skyline draws no detailed cabinets or worker tools")
	var unit: int = large.layout.anchor(90,-4)
	board.highlight(unit)
	board.focus_bay()
	board.camera_step(2)
	var active_slices := 0
	var designs := {}
	for group in board.groups:
		if group.detail==null or not group.detail.is_visible_in_tree(): continue
		var equipment = group.detail.get_node_or_null("MaintenanceEquipment")
		if equipment:
			active_slices+=1
			designs[equipment.cabinets.mesh.get_rid()] = true
	check(active_slices>0 and active_slices<=3 and designs.size()==1,"Zoomed tower slices share one cabinet mesh and stream only the visible floors")
	metrics.highrise_visible_slices = active_slices

func run():
	if not output.is_empty() and not check(DisplayServer.get_name()!="headless" and output.is_absolute_path() and DirAccess.make_dir_recursive_absolute(output)==OK,"Capture to a writable folder using a graphical display"):
		quit(2)
		return
	board = Board.new()
	root.add_child(board)
	board.setup(House.new())
	await exercise_site("interchange",true)
	await exercise_site("waterfront",false)
	check_highrise()
	metrics.renderer = RenderingServer.get_current_rendering_method()
	metrics.device = RenderingServer.get_video_adapter_name()
	board.free()
	await process_frame
	var report := {"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":metrics}
	if not output.is_empty():
		var file := FileAccess.open(output.path_join("service-art.json"),FileAccess.WRITE)
		if file: file.store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
