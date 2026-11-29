extends "verify-tower-desk.gd"
## Photographs a live purchase and the same room when the following morning opens it.
const House = preload("res://career/station_house.gd")
const NEW_ROOMS := {"Office":-11,"Apartment":-7,"Condo":-4,"Café":0,"Hotel":2,"Shop":4,"Music Hall":7}

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--worksite-capture="): capture_directory = arg.trim_prefix("--worksite-capture=")
	verify.call_deferred()

func packed_with(detail: Node3D, design: Mesh) -> MultiMesh:
	if design == null: return null
	var gallery := detail.get_node_or_null("FurnishedRooms")
	if gallery != null:
		for item in gallery.get_children():
			if item is MultiMeshInstance3D and item.multimesh.mesh == design: return item.multimesh
	return null

func run_worksite() -> bool:
	await scene()
	var h := House.new()
	h.set_mode("plot")
	h.rating = 3
	h.cash = 120000
	for purchase in [["Lobby",-20,0,19,0],["Floor",-20,1,19,1],["Shaft",-19,0,-19,1],["Apartment",-16,1,-16,1]]:
		var q: Dictionary = h.layout.apply(h,purchase[0],Vector2i(purchase[1],purchase[2]),Vector2i(purchase[3],purchase[4]))
		if not check(q.ok,"Build the incumbent street, second floor, lift and apartment: "+str(q.reason)): return false
	station.replace_house(h,true)
	station.refresh()
	var board = station.board
	var meshes: Dictionary = board.interior_art.meshes
	if not check(not meshes.has("Fit-out/feature"),"A planning tower with a furnished apartment never allocates the building-site prop mesh"): return false
	press(station.open_button)
	if not check(h.phase >= 0,"Open the doors using the player control"): return false
	station.set_inspector_visible(false)
	board.goal_span = 23.0
	board.goal_focus = Vector2(Plan.world_x(-10),1.5*board.H)
	board.camera_step(2.0)
	if not await palette("Tenants","Office"): return false
	var cell := Vector2i(-11,1)
	var preview := begin_stroke(cell,cell)
	if not check(preview.get("ok",false),"The on-screen construction preview accepts the Office"): return false
	mouse(world(cell.x,cell.y),false)
	var unit: int = h.layout.room_at(h,1,-11)
	if not check(unit>=0 and h.rooms[unit]=="Office" and h.opening_tomorrow.has(unit) and h.occupancy[unit]==0,"The actual pointer purchase installs an empty Office for the next opening"): return false
	var opening_capacity := int(h.opening_tomorrow[unit])
	press(station.construction.inspect_button)
	await process_frame
	click_at(world(-10,1))
	if not check(station.selected==unit and station.unit_name.text.contains("Office"),"The player can pick and identify the unfinished Office"): return false
	for kind: String in NEW_ROOMS:
		if kind == "Office": continue
		cell = Vector2i(NEW_ROOMS[kind],1)
		station.construction.commit_stroke(kind,cell,cell)
		var pending: int = h.layout.room_at(h,1,cell.x)
		if not check(pending>=0 and h.rooms[pending]==kind and h.opening_tomorrow.has(pending),"Stage the "+kind+" at its own actual room width"): return false
	station.focus_camera()
	board.camera_step(2.0)
	pointer(Vector2(12,82))
	var detail: Node3D = board.groups[0].detail
	var staging: ArrayMesh = meshes.get("Fit-out/feature")
	var batch := packed_with(detail,staging)
	if not check(staging != null and batch != null and batch.instance_count==NEW_ROOMS.size(),"All seven rooms share one real fitted-out mesh batch"): return false
	var bounds := staging.get_aabb()
	if not check(bounds.size.y>2 and bounds.position.y>=0 and bounds.end.y<board.H and bounds.position.x>=-9.5 and bounds.end.x<=9.5 and bounds.position.z>=-3.8 and bounds.end.z<=3.8,"Room-scale installations fit the shared bay footprint and ceiling"): return false
	if not check(staging.get_surface_count()==1 and staging.surface_get_material(0)==board.interior_art.finish,"The paint, plans and lamp share the existing single room-art material"): return false
	if not check(packed_with(detail,meshes.get("Office/feature"))==null and packed_with(detail,meshes.get("Apartment/feature"))!=null,"Only the incumbent apartment keeps its furnished interior during work"): return false
	if DisplayServer.get_name()!="headless":
		var seen := {}
		for n in batch.instance_count:
			var xf := batch.get_instance_transform(n)
			var staged: int = h.layout.room_at(h,1,floori(xf.origin.x/Plan.TILE))
			if not check(staged>=0 and h.opening_tomorrow.has(staged) and is_equal_approx(xf.basis.x.length(),minf(1.5,h.layout.width(staged)*.25)),"Each native installation is centered and scaled to its own room"): return false
			seen[staged]=true
		if not check(seen.size()==NEW_ROOMS.size(),"Each native drawing belongs to a different completed purchase"): return false
	var architecture_id: int = board.architecture.get_instance_id()
	var working_detail_id := detail.get_instance_id()
	for frame in 3: station._process(1.0/60.0)
	if not check(board.groups[0].detail.get_instance_id()==working_detail_id,"The worksite persists across operating frames without replacement"): return false
	observed["working"]={"kind":h.rooms[unit],"room":unit,"instances":batch.instance_count,"occupancy":h.occupancy[unit]}
	await capture("worksite-fitting")
	var previous_day: int = h.day
	for transition in 12:
		if h.phase<0: break
		press(station.next_button)
		for frame in 800:
			if station.skip_phase<0: break
			station._process(1.0/60.0)
	if not check(h.phase==-1 and h.day==previous_day+1 and h.opening_tomorrow.is_empty() and opening_capacity>0 and h.occupancy[unit]==opening_capacity,"Next period opens the completed Office at dawn with its planned tenancy"): return false
	detail = board.groups[0].detail
	if not check(board.architecture.get_instance_id()==architecture_id and detail.get_instance_id()!=working_detail_id and board.worksite_groups.is_empty(),"Opening the rooms replaces the affected visual slice without rebuilding the tower"): return false
	if not check(packed_with(detail,staging)==null and packed_with(detail,meshes.get("Office/feature"))!=null and packed_with(detail,meshes.get("Music Hall/feature"))!=null,"The plans and lamp leave the floor and completed Office and Music Hall furniture appear"): return false
	var ready_id := detail.get_instance_id()
	for frame in 3: station._process(1.0/60.0)
	if not check(board.groups[0].detail.get_instance_id()==ready_id and station.selected==unit,"The morning keeps the furnished slice and the player's selected room"): return false
	observed["open"]={"kind":h.rooms[unit],"room":unit,"day":h.day,"occupancy":h.occupancy[unit]}
	await capture("worksite-open")
	var tall := House.new()
	tall.set_mode("example")
	station.replace_house(tall,true)
	board.fit_tower(true)
	station.draw_scene()
	return check(tall.floors_built==220 and not board.light_detail and board.worksite_groups.is_empty(),"The 220-floor skyline retains its existing level of detail")

func verify():
	if DisplayServer.get_name()=="headless": root.size=Vector2i(1280,720)
	save_directory=OS.get_temp_dir().path_join("sloptower-worksite-%d" % OS.get_process_id())
	if capture_directory.is_empty() or check(DirAccess.make_dir_recursive_absolute(capture_directory)==OK,"Create the worksite photograph directory"):
		check(await run_worksite(),"Exercise the live purchase, furnished dawn and skyline")
	if is_instance_valid(station):
		station.set_process(false)
		station.sound.release_voices()
		await create_timer(0.45,true,false,true).timeout
		station.queue_free()
	await process_frame
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"observed":observed}))
	quit(0 if failures.is_empty() else 1)
