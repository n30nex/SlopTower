extends SceneTree
## Godot --headless --path benchmark --script ../tools/verify-condo-interiors.gd
## A graphical run also accepts -- --condo-art-capture=<absolute folder>.
const House = preload("res://career/station_house.gd")
const Board = preload("res://career/board.gd")
const OpenHouse = preload("res://career/open_house.gd")
var failures: Array[String] = []
var checks := 0
var output := ""
var board
var changed_pixels := 0
var measured_pixels := 0

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--condo-art-capture="): output = arg.trim_prefix("--condo-art-capture=")
	run.call_deferred()

func check(value: bool, message: String) -> bool:
	checks += 1
	if not value: failures.append(message)
	return value

func advance_to(h, minute: int):
	for tick in 4000:
		if h.phase<0 or h.clock_minute>=minute: return
		h.tick()

func visible_count(gallery: Node, design: String) -> int:
	var display := gallery.get_node_or_null(design) as MultiMeshInstance3D
	return display.multimesh.visible_instance_count if display else 0

func capture(stem: String) -> Image:
	if output.is_empty(): return null
	for frame in 8: await RenderingServer.frame_post_draw
	var view := root.get_texture().get_image()
	if view:
		check(view.save_png(output.path_join(stem+".png"))==OK,"Write the "+stem+" screenshot.")
	else: check(false,"Read the native game viewport.")
	await process_frame
	return view

func inspect_meshes(gallery: Node):
	for display: MultiMeshInstance3D in gallery.get_children():
		var mesh: ArrayMesh = display.multimesh.mesh
		check(mesh.get_surface_count()==1 and mesh.surface_get_material(0)==board.interior_art.finish,"One shared native material for "+display.name+".")
		var box := mesh.get_aabb()
		check(box.position.x>=-2.08 and box.end.x<=2.11 and box.position.y>=.10 and box.end.y<2.68 and box.end.z<.59,"Furniture clears the walls, ceiling and front aisle in %s (%s)." % [display.name,box])
		var joints: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var chime := false
		for joint in joints:
			if roundi(joint.x)==5:
				chime = true
				break
		check(chime==(display.name=="HomeWindow"),"The home owns the animated chime on its window bracket.")

func compare_window(first: Image, second: Image, gallery: Node):
	var model := gallery.get_node("HomeWindow") as MultiMeshInstance3D
	var xf := model.multimesh.get_instance_transform(0)
	var top: Vector2 = board.camera.unproject_position(xf*Vector3(-1.94,2.51,-2.12))
	var bottom: Vector2 = board.camera.unproject_position(xf*Vector3(1.99,.14,.47))
	# Camera coordinates use the logical viewport; PNGs use the actual render size.
	var scale := Vector2(first.get_size())/root.get_visible_rect().size
	var crop := Rect2i(Vector2i((top*scale).floor()),Vector2i(((bottom-top)*scale).ceil()))
	crop = crop.intersection(Rect2i(Vector2i.ZERO,first.get_size()))
	if not check(crop.size.x>30 and crop.size.y>12,"The window suite is visible in the rendered game camera."): return
	for y in range(crop.position.y,crop.end.y):
		for x in range(crop.position.x,crop.end.x):
			var a := first.get_pixel(x,y)
			var b := second.get_pixel(x,y)
			if maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>.07: changed_pixels += 1
	measured_pixels = crop.get_area()
	check(changed_pixels>measured_pixels*.07,"At least seven percent of the rendered window suite changes on move-in.")

func verify():
	if not output.is_empty() and not check(DisplayServer.get_name()!="headless" and output.is_absolute_path() and DirAccess.make_dir_recursive_absolute(output)==OK,"Use a graphical display and a writable absolute capture folder."): return
	var h := House.new("interchange")
	OpenHouse.setup(h)
	var floor_index := OpenHouse.CONDO_FLOOR
	var unit: int = h.layout.anchor(floor_index,OpenHouse.CONDO_COLUMN)
	if not check(h.rooms[unit]=="Condo" and h.toggle_stop(floor_index),"Open the actual listing's street-lift landing."): return
	board = Board.new()
	root.add_child(board)
	board.setup(h)
	board.highlight(unit)
	board.goal_span = 11.9
	board.goal_focus = Vector2(h.layout.center(unit)-board.goal_span*root.get_visible_rect().size.aspect()*.115,(floor_index+.48)*board.H)
	board.camera_step(2)
	var gallery: Node = board.architecture.find_child("CondoFurnishings",true,false)
	if not check(gallery!=null,"The board mounts a batched condo display."): return
	check(visible_count(gallery,"ShowroomWindow")==1 and visible_count(gallery,"ShowroomStudy")==1 and visible_count(gallery,"ShowroomBedroom")==1 and visible_count(gallery,"HomeWindow")==0,"The day's unsold unit has three distinct staged rooms.")
	var shell: Node = board.architecture
	h.start_day()
	advance_to(h,660)
	if not check(h.phase>=0 and h.clock_minute==660 and not h.condos.owned(unit),"The first 11:00 view precedes the scheduled tour."): return
	board.lighting.update_time(h.clock_minute)
	board.redraw_traffic(1,4.5)
	var staged: Image = await capture("condo-showroom")
	advance_to(h,h.NEXT_DAWN+1)
	if not check(h.phase<0 and h.condos.owned(unit) and h.occupancy[unit]>0,"The buyer's actual return trip and settlement issue the deed."): return
	await process_frame
	await process_frame
	check(board.architecture==shell and gallery==shell.find_child("CondoFurnishings",true,false),"Settlement preserves the tower and the existing display.")
	check(visible_count(gallery,"HomeWindow")==1 and visible_count(gallery,"HomeBedroom")==1 and visible_count(gallery,"ShowroomWindow")==0 and visible_count(gallery,"ShowroomStudy")==0,"The owner's furnishings replace the listing without a rebuild.")
	h.start_day()
	advance_to(h,660)
	if not check(h.phase>=0 and h.clock_minute==660,"The occupied view uses the same operating minute."): return
	board.lighting.update_time(h.clock_minute)
	board.redraw_traffic(1,4.5)
	await process_frame
	await process_frame
	check(visible_count(gallery,"HomeStudy")==1 and visible_count(gallery,"HomeStudyNight")==0,"During business hours the family's pullout is stowed in the study.")
	var occupied: Image = await capture("condo-occupied")
	if staged!=null and occupied!=null: compare_window(staged,occupied,gallery)
	advance_to(h,1300)
	await process_frame
	await process_frame
	check(visible_count(gallery,"HomeStudy")==0 and visible_count(gallery,"HomeStudyNight")==1,"The study opens its pullout in time for the household to sleep.")
	inspect_meshes(gallery)
	board.lighting.update_time(h.clock_minute)
	board.redraw_traffic(1,5.5)
	await capture("condo-pullout")
	advance_to(h,h.NEXT_DAWN+1)
	if not check(h.phase<0 and h.condos.buyback(h,unit),"Complete the owner's second day and buy back the title."): return
	await process_frame
	await process_frame
	check(visible_count(gallery,"ShowroomWindow")==1 and visible_count(gallery,"HomeWindow")==0 and gallery.get_child_count()==7,"Relisting reuses the existing showroom batches.")

func run():
	await verify()
	if is_instance_valid(board): board.free()
	await process_frame
	var report := {"passed":failures.is_empty(),"checks":checks,"failures":failures,"changed_window_pixels":changed_pixels,"window_pixels":measured_pixels}
	if not output.is_empty() and DirAccess.dir_exists_absolute(output):
		var file := FileAccess.open(output.path_join("condo-interiors-report.json"),FileAccess.WRITE)
		if file: file.store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
