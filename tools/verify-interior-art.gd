extends SceneTree
## Uses the shipping career board, its actual orthographic camera and its paged room groups.
## With a display the test masks those groups and compares the resulting viewport pixels.
const House = preload("res://career/station_house.gd")
const Board = preload("res://career/board.gd")
const Plan = preload("res://career/floor_plan.gd")
const KINDS := ["Lobby","Office","Café","Hotel","Apartment","Shop","Music Hall"]
const MOVING_PROPS := {
	"Lobby":["concierge clock",Vector3(-1.33,1.98,-1.9),Vector2(.47,.47)],
	"Office":["desk fan",Vector3(-1.64,1.83,-.92),Vector2(.34,.34)],
	"Café":["espresso steam",Vector3(.80,2.12,-1.55),Vector2(.18,.31)],
	"Apartment":["hanging mobile",Vector3(-1.61,2.70,-.76),Vector2(.54,.39)],
	"Shop":["swing tag",Vector3(.48,1.79,-1.2),Vector2(.20,.25)],
	"Music Hall":["live cymbal",Vector3(-.99,1.93,-1.28),Vector2(.45,.13)]
}
var failures: Array[String] = []
var checks := 0
var captures := ""

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--interior-capture="): captures = arg.trim_prefix("--interior-capture=")
	verify.call_deferred()

func expect(ok: bool, message: String):
	checks += 1
	if not ok: failures.append(message)

func screenshot() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func changed_in(a: Image, b: Image, area: Rect2i, step: int) -> int:
	var count := 0
	area = area.intersection(Rect2i(Vector2i.ZERO,a.get_size()))
	for y in range(area.position.y,area.end.y,step):
		for x in range(area.position.x,area.end.x,step):
			var first := a.get_pixel(x,y)
			var second := b.get_pixel(x,y)
			if absf(first.r-second.r)+absf(first.g-second.g)+absf(first.b-second.b)>.080: count += 1
	return count

func prop_area(board, origin: Vector3, stretch: float, center: Vector3, radius: Vector2) -> Rect2i:
	var left: Vector2 = board.camera.unproject_position(origin+Vector3((center.x-radius.x)*stretch,center.y+radius.y,center.z))
	var right: Vector2 = board.camera.unproject_position(origin+Vector3((center.x+radius.x)*stretch,center.y-radius.y,center.z))
	return Rect2i(Vector2i(left.floor()),Vector2i((right-left).ceil()))

func verify():
	var h := House.new()
	h.rooms.fill("Empty")
	h.occupancy.fill(0)
	h.floors_built = KINDS.size()
	h.layout.lift_top = 2
	h.clock_minute = 780
	for f in KINDS.size(): h.rooms[f*2] = KINDS[f]
	var concert_unit := KINDS.find("Music Hall")*2
	h.rooms[concert_unit+1] = "Music Hall"
	h.sim = h.make_transit([])
	var board := Board.new()
	root.add_child(board)
	board.setup(h)
	await process_frame
	board.focus = Vector2(-9.5,10.5)
	board.span = 26.0
	board.apply_camera()
	var gallery: Node3D = board.groups[0].detail.get_node_or_null("FurnishedRooms")
	expect(gallery != null,"Close career slice mounts original interior geometry")
	if gallery == null:
		print(JSON.stringify({"passed":false,"checks":checks,"failures":failures}))
		quit(1)
		return
	var art = board.interior_art
	var instances := {}
	for node: MultiMeshInstance3D in gallery.get_children():
		var mm := node.multimesh
		expect(mm.instance_count>0 and mm.mesh!=null,"Each furnished batch has a nonempty design and placements")
		instances[mm.mesh] = mm.instance_count
	expect(instances.size()<=2*KINDS.size()+2,"The slice batches each original room and frame design once")
	for kind: String in KINDS:
		var feature: Mesh = art.mesh_for(kind,false)
		expect(instances.has(feature) and instances.has(art.mesh_for(kind,true)),kind+" has a mounted feature and secondary furnishings")
		var shape := feature.get_aabb()
		expect(shape.size.x>1.5 and shape.size.y>1.0 and shape.size.z>.5 and shape.end.y<3.72 and shape.end.z<1.0,kind+" fits between the storey's ceiling and public walkway")
	var station_print: QuadMesh = art.mural_mesh("interchange")
	var harbour_print: QuadMesh = art.mural_mesh("waterfront")
	expect(station_print.size.is_equal_approx(Vector2(3.69,1.23)) and station_print.material.albedo_texture!=null,"Station art retains its 3:1 composition")
	expect(harbour_print.material.albedo_texture!=null and harbour_print==art.mural_mesh("waterfront"),"Waterfront art resolves to a reusable print")
	if ResourceLoader.exists(art.HARBOUR_PATH):
		expect(harbour_print.material.albedo_texture.resource_path==art.HARBOUR_PATH and harbour_print.material.albedo_texture.get_size()==Vector2(768,256),"Waterfront rooms display the supplied 768×256 harbour illustration")
	if ResourceLoader.exists(art.MURAL_PATH):
		expect(station_print.material.albedo_texture.resource_path==art.MURAL_PATH and station_print.material.albedo_texture.get_size()==Vector2(768,256),"Station rooms display the supplied 768×256 station illustration")
	var graphic := DisplayServer.get_name()!="headless"
	if graphic and not captures.is_empty(): DirAccess.make_dir_recursive_absolute(captures)
	var pixels := {}
	var movement := {}
	for f in KINDS.size():
		var section: Vector3i = h.layout.sections(h,f)[0]
		var slot: float = art.feature_x(h,section,f)
		var x: float = h.layout.center(f*2)+slot*minf(1.5,section.y*.25)
		expect(is_finite(slot) and art.clear_of_lifts(h,f,x,2.42),"Chosen "+KINDS[f]+" bay clears the lift core")
		if not graphic: continue
		board.span = 7.5
		var aspect := root.get_visible_rect().size.aspect()
		board.focus = Vector2(x-board.span*aspect*.115,f*board.H+1.55)
		board.apply_camera()
		board.redraw_traffic(1.0,0.0)
		art.set_motion(0,h.clock_minute)
		gallery.show()
		var with_art := await screenshot()
		if not captures.is_empty():
			var name: String = ["lobby","office","cafe","hotel","apartment","shop","music-hall"][f]
			expect(with_art.save_png(captures.path_join(name+".png"))==OK,"Saved the real "+KINDS[f]+" close view")
		gallery.hide()
		var without_art := await screenshot()
		gallery.show()
		var size := with_art.get_size()
		var delta := changed_in(with_art,without_art,Rect2i(size.x/4,size.y/5,size.x/2,size.y*3/5),3)
		pixels[KINDS[f]] = delta
		expect(delta>=50,KINDS[f]+" furnishings change visible pixels in the career view")
		if not MOVING_PROPS.has(KINDS[f]): continue
		var prop: Array = MOVING_PROPS[KINDS[f]]
		var area := prop_area(board,Vector3(x,f*board.H,0),minf(1.5,section.y*.25),prop[1],prop[2])
		var seconds := .64
		if KINDS[f]=="Music Hall":
			art.set_motion(seconds,h.clock_minute)
			var silent := await screenshot()
			expect(changed_in(with_art,silent,area,1)<=2,"The empty concert stage stays still")
			h.phase = 4
			h.clock_minute = House.Venues.DOORS+1
			h.venues.records[concert_unit] = {"kind":"Music Hall","admitted":1}
			for stages: Array in art.stage_batches.values():
				for stage: Dictionary in stages:
					if stage.unit==concert_unit: seconds = fposmod((.044-float(stage.seed))/1.5,2.0/3.0)
		art.set_motion(seconds,h.clock_minute+17 if KINDS[f]=="Lobby" else h.clock_minute)
		var later := await screenshot()
		var moving := changed_in(with_art,later,area,1)
		movement[prop[0]] = moving
		expect(moving>=4,"Distinct phases of the "+str(prop[0])+" appear inside the prop's projected bounds")
	h.phase = 4
	h.clock_minute = House.Venues.DOORS+2
	h.venues.records[concert_unit] = {"kind":"Music Hall","admitted":1}
	art.set_motion(.5,h.clock_minute)
	var live_stages := {}
	for stages: Array in art.stage_batches.values():
		for stage: Dictionary in stages: live_stages[stage.unit] = stage.active
	expect(live_stages.get(concert_unit)==true and live_stages.get(concert_unit+1)==false,"Only the hall that admitted a guest starts playing")
	h.clock_minute = House.Venues.ENCORE_END
	art.set_motion(.5,h.clock_minute)
	expect(art.finish.get_shader_parameter("music_live")==false,"The last encore stops at closing time")
	board.span = 140.0
	board.apply_camera()
	expect(not gallery.is_visible_in_tree(),"Skyline zoom suppresses all detailed room instances")
	print(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures,"visible_pixel_samples":pixels,"animated_pixels":movement}))
	quit(0 if failures.is_empty() else 1)
