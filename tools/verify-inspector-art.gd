extends SceneTree
## Godot --headless --path benchmark --script ../tools/verify-inspector-art.gd
## On a graphical display, add -- --inspector-art-capture=<absolute folder>.
const House = preload("res://career/station_house.gd")
const Actors = preload("res://career/actors.gd")

class ObservedBoard:
	extends "res://career/board.gd"
	var watched_draws: Array[Dictionary] = []
	var field_folios: Array[int] = []

	func actor(id: int, action: int, pos: Vector3, yaw: float, can_pick := true, carry := 0):
		var first := actor_count
		super.actor(id,action,pos,yaw,can_pick,carry)
		if actor_count==first: return
		if carry==Actors.FIELD_FOLIO: field_folios.append(id)
		if can_pick and id==watched_person:
			watched_draws.append({"action":action,"carry":carry,"foot":pos,"body":first,"prop":carried_count-1})

var board: ObservedBoard
var errors: Array[String] = []
var metrics := {}
var checks := 0
var output := ""

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--inspector-art-capture="): output = arg.trim_prefix("--inspector-art-capture=")
	run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok: errors.append(detail)
	return ok

func refresh(motion_time: float) -> Dictionary:
	board.watched_draws.clear()
	board.field_folios.clear()
	board.lighting.update_time(board.house.clock_minute)
	board.redraw_traffic(1.0,motion_time)
	return board.watched_draws[0] if board.watched_draws.size()==1 else {}

func focus_at(point: Vector2, view_size: float):
	board.focus = point
	board.goal_focus = point
	board.span = view_size
	board.goal_span = view_size
	board.apply_camera()

func verify_encoding():
	var previous := {}
	var legacy_ok := true
	var newer := {}
	for person in 24:
		for carry in range(Actors.EMPTY_HANDS,Actors.TOOL_CASE+1):
			for action in range(Actors.IDLE,Actors.REPAIR+1):
				if carry==Actors.TOOL_CASE and action not in [Actors.IDLE,Actors.WALK,Actors.CLIMB,Actors.QUEUE]: continue
				var pose := board.actors.pose_color(person,action,Color.WHITE,carry)
				var packed := roundi(pose.a*2048.0)
				var prior := (carry*16+action)*24
				if carry==Actors.TOOL_CASE: prior = 1920+(3 if action==Actors.QUEUE else action)*24
				legacy_ok = legacy_ok and packed==prior+posmod(person*37,24)
				previous[packed] = true
		for action: int in [Actors.IDLE,Actors.WALK,Actors.CLIMB,Actors.QUEUE,Actors.REVIEW]:
			var pose := board.actors.pose_color(person,action,Actors.INSPECTOR_COAT,Actors.FIELD_FOLIO)
			newer[roundi(pose.a*2048.0)] = true
	check(legacy_ok,"Passenger, audience and technician pose metadata retains every established value")
	var isolated := newer.size()==5*24
	for code: int in newer:
		isolated = isolated and not previous.has(code) and code>=0 and code<2048
	check(isolated,"Each of the five inspector states retains 24 distinct phases in the existing instance buffers")
	var body = board.people.multimesh.mesh
	var luggage = board.belongings.multimesh.mesh
	check(body.get_surface_count()==1 and luggage.get_surface_count()==1 and body.surface_get_material(0)==luggage.surface_get_material(0),"The field folio and jacket use the two existing instanced surfaces and one shared material")

func photograph(stem := "") -> Image:
	for frame in 5: await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if not stem.is_empty():
		check(image.save_png(output.path_join(stem+".png"))==OK,"Save "+stem+" from the native game camera")
	return image

func actor_crop(image: Image, foot: Vector3) -> Image:
	var ratio := Vector2(image.get_size())/root.get_visible_rect().size
	var area := Rect2(board.camera.unproject_position(foot)*ratio,Vector2.ZERO)
	for x: float in [-.6,.6]:
		for y: float in [-.05,1.85]:
			for z: float in [-.1,.75]:
				area = area.expand(board.camera.unproject_position(foot+Vector3(x,y,z))*ratio)
	var bounds := Rect2i(Vector2i(area.position.floor()),Vector2i(area.size.ceil())+Vector2i(2,2))
	return image.get_region(bounds.intersection(Rect2i(Vector2i.ZERO,image.get_size())))

func changed_pixels(a: Image, b: Image) -> int:
	var changes := 0
	for y in a.get_height():
		for x in a.get_width():
			var one := a.get_pixel(x,y)
			var two := b.get_pixel(x,y)
			if maxi(absi(one.r8-two.r8),maxi(absi(one.g8-two.g8),absi(one.b8-two.b8)))>=16: changes += 1
	return changes

func isolate_instance(batch: MultiMesh, index: int):
	if index!=0:
		var transform := batch.get_instance_transform(index)
		var pose := batch.get_instance_custom_data(index)
		batch.set_instance_transform(0,transform)
		batch.set_instance_custom_data(0,pose)
	batch.visible_instance_count = 1

func photograph_review(id: int, foot: Vector3):
	focus_at(Vector2(foot.x,foot.y+.88),7.5)
	var phase := float(posmod(id*37,24))*.261799
	var writing_time := (TAU*2.0+PI*.5)/1.44-phase
	var draw := refresh(writing_time)
	if not check(not draw.is_empty() and draw.action==Actors.REVIEW,"The close camera keeps the same inspector and page"): return
	var original: Image = await photograph("inspector-checklist")
	var visible := actor_crop(original,foot)
	var batch := board.belongings.multimesh
	var index: int = draw.prop
	var saved := batch.get_instance_transform(index)
	batch.set_instance_transform(index,Transform3D(Basis.IDENTITY,Vector3(0,-5000,0)))
	var removed: Image = await photograph()
	batch.set_instance_transform(index,saved)
	metrics.folio_pixels = changed_pixels(visible,actor_crop(removed,foot))
	check(metrics.folio_pixels>=4,"The inspector's own checklist occupies visible pixels in the close cutaway")
	var raised_time := writing_time+PI/1.44
	refresh(raised_time)
	await photograph("inspector-looks-up")
	# Freeze the room and keep only the two authentic instances while measuring the gesture.
	draw = refresh(writing_time)
	isolate_instance(board.people.multimesh,draw.body)
	isolate_instance(board.belongings.multimesh,draw.prop)
	var writing: Image = await photograph()
	board.actors.material.set_shader_parameter("motion_time",raised_time)
	var raised: Image = await photograph()
	metrics.review_motion_pixels = changed_pixels(actor_crop(writing,foot),actor_crop(raised,foot))
	check(metrics.review_motion_pixels>=8,"Only the actual inspector and folio change pixels while writing and looking back up")
	var held: Image = await photograph()
	metrics.held_pixels = changed_pixels(actor_crop(raised,foot),actor_crop(held,foot))
	check(metrics.held_pixels<=4,"Holding the presentation clock holds the isolated inspector")
	refresh(raised_time)

func exercise():
	var h := House.new("interchange")
	h.set_mode("inspection_day")
	var unit: int = h.layout.anchor(2,-4)
	if not check(h.rooms[unit]=="Office" and h.toggle_stop(2) and h.civic.book(h,unit) and h.start_day(),"Open a booked inspection after restoring the actual F03 landing"): return
	var id: int = h.civic.person
	if not check(id>=0 and h.person_role(id)=="City inspector","One real traveler holds the inspector assignment"): return
	board.setup(h)
	board.watched_person = id
	verify_encoding()
	focus_at(Vector2(h.layout.center(unit),board.H*1.5),25)
	var seen := {}
	var photographed := false
	for tick in 900:
		if h.phase<0: break
		var stage: String = h.civic.live.get("stage","")
		var leg: int = h.tenant_query.active_trip(h,id)
		if leg>=0 and stage in ["outbound","returning"]:
			var state: int = h.sim.state[leg]
			if state in [h.sim.WALK_IN,h.sim.WALK_OUT,h.sim.RIDING]:
				var label := stage+("-car" if state==h.sim.RIDING else "-walk")
				if not seen.has(label):
					var draw := refresh(3.0)
					var action := Actors.IDLE if state==h.sim.RIDING else Actors.WALK
					if not draw.is_empty() and draw.action==action:
						var real_folio: bool = draw.carry==Actors.FIELD_FOLIO and board.field_folios==[id] and board.visible_people.has(id)
						check(real_folio and board.carried_item(h.trips[leg])==Actors.FIELD_FOLIO,"Only the actual inspector carries the field folio during "+label)
						seen[label] = true
		if stage=="onsite" and not seen.has(stage):
			var draw := refresh(3.0)
			var foot := board.inspector_spot(unit)
			var unique: bool = board.field_folios==[id] and h.current_unit[id]==unit and not draw.is_empty()
			if not check(unique and draw.action==Actors.REVIEW and draw.foot.distance_to(foot)<.005,"One reviewer stands at the addressed tenant independently of its desk seats"): return
			check(board.visible_people.has(id) and board.person_at(board.camera.unproject_position(board.visible_people[id]))==id,"The person in the checking pose can be selected at the actual room")
			seen[stage]=true
		if stage=="onsite" and not output.is_empty() and not photographed and h.clock_minute>=10*60:
			metrics.photographed_minute = h.clock_minute
			await photograph_review(id,board.inspector_spot(unit))
			focus_at(Vector2(h.layout.center(unit),board.H*1.5),25)
			photographed = true
		if stage in ["passed","denied"] and seen.has("onsite"):
			var draw := refresh(3.0)
			var at_lobby: bool = h.current_unit[id]==0 and not draw.is_empty() and draw.action==Actors.IDLE and board.field_folios==[id]
			check(at_lobby,"The booked round trip closes its clipboard and returns the same person to the street")
			seen["filed"]=at_lobby
			break
		h.tick()
	for label in ["outbound-walk","outbound-car","onsite","returning-walk","returning-car","filed"]:
		check(seen.get(label,false),"Observe "+label+" from the real simulated itinerary")
	if not output.is_empty(): check(photographed,"Photograph the onsite visit after the morning arrivals")
	metrics.observed = seen.keys()
	var highrise := House.new()
	highrise.set_mode("example")
	board.house = highrise
	board.watched_person = -1
	board.rebuild()
	board.fit_tower(true)
	refresh(0)
	check(highrise.floors_built==220 and not board.light_detail and board.people.multimesh.visible_instance_count==0 and board.belongings.multimesh.visible_instance_count==0,"The 220-floor overview keeps individual travelers and all carried items culled")

func run():
	if not output.is_empty() and not check(DisplayServer.get_name()!="headless" and output.is_absolute_path() and DirAccess.make_dir_recursive_absolute(output)==OK,"Use a writable absolute capture folder on a graphical display"):
		quit(2)
		return
	board = ObservedBoard.new()
	root.add_child(board)
	await exercise()
	metrics.renderer = RenderingServer.get_current_rendering_method()
	var report := {"passed":errors.is_empty(),"checks":checks,"failures":errors,"observed":metrics}
	if not output.is_empty():
		var file := FileAccess.open(output.path_join("inspector-art.json"),FileAccess.WRITE)
		if file: file.store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report))
	board.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
