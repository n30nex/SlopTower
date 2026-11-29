extends RefCounted
const Plan = preload("res://career/floor_plan.gd")
const Finish = preload("res://career/art/subgrade_finish.gdshader")
const CONCRETE := Color("#85938d")
const SHADOW := Color("#354747")
const STEEL := Color("#536c6c")
const STRIPE := Color("#ddb765")
const TILE := Color("#a4bab2")
const TEAL := Color("#388982")
const WARM := Color("#ffe3a1")
const IRON := Color("#28383b")
const CARS := [Color("#b95e46"),Color("#568ba8"),Color("#b1ada0"),Color("#5f9a7e"),Color("#c89d58"),Color("#77779f")]
var board
var root: Node3D
var trains := {}
var parking := {}
var gate_arms := {}
var recent_arrivals := {}
var last_tick := -1
var labels := {}
var barriers := {}
var light_material := StandardMaterial3D.new()
var wall_material := ShaderMaterial.new()

func setup(host):
	board = host
	wall_material.shader = Finish
	light_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light_material.vertex_color_use_as_albedo = true

func deepest() -> int:
	return board.house.substructure.deepest()

func chopped(rect: Rect2, opening: Rect2, result: Array[Rect2]):
	var hit := rect.intersection(opening)
	if not hit.has_area():
		result.append(rect)
		return
	for strip in [Rect2(rect.position,Vector2(rect.size.x,hit.position.y-rect.position.y)),
		Rect2(Vector2(rect.position.x,hit.end.y),Vector2(rect.size.x,rect.end.y-hit.end.y)),
		Rect2(Vector2(rect.position.x,hit.position.y),Vector2(hit.position.x-rect.position.x,hit.size.y)),
		Rect2(Vector2(hit.end.x,hit.position.y),Vector2(rect.end.x-hit.end.x,hit.size.y))]:
		if strip.has_area(): result.append(strip)

func terrain(original: Array) -> Array:
	if deepest() == 0: return original
	var plan = board.house.substructure
	var earth := []
	for part: Array in original:
		var pose: Transform3D = part[0]
		var extent := pose.basis.get_scale()
		var size := Vector2(extent.x,extent.y)
		var rows: Array[Rect2] = [Rect2(Vector2(pose.origin.x,pose.origin.y)-size*.5,size)]
		for d in range(1,deepest()+1):
			var opening := Rect2(plan.left[d]*Plan.TILE,-d*board.H,(plan.right[d]-plan.left[d])*Plan.TILE,board.H)
			var next: Array[Rect2] = []
			for rect: Rect2 in rows: chopped(rect,opening,next)
			rows = next
		for rect: Rect2 in rows:
			var center := rect.get_center()
			earth.append([Transform3D(Basis.from_scale(Vector3(rect.size.x,rect.size.y,extent.z)),Vector3(center.x,center.y,pose.origin.z)),part[1]])
	return earth

func rebuild(architecture: Node3D, original: Array):
	root = Node3D.new()
	root.name = "Subgrade"
	architecture.add_child(root)
	trains.clear()
	parking.clear()
	gate_arms.clear()
	recent_arrivals.clear()
	last_tick = -1
	labels.clear()
	barriers.clear()
	board.batch(terrain(original),root)
	if deepest() == 0: return
	var plan = board.house.substructure
	var masonry := []
	var trim := []
	var lamps := []
	for d in range(1,deepest()+1):
		var west: float = plan.left[d]*Plan.TILE
		var east: float = plan.right[d]*Plan.TILE
		var y: float = -d*board.H
		var middle := (west+east)*.5
		board.box(masonry,middle,y+1.83,-3.54,east-west,3.55,.32,CONCRETE)
		board.floor_plate(masonry,-d,y+.05,west,east,.22,7.85,SHADOW)
		board.floor_plate(trim,-d,y+.19,west+.06,east-.06,.10,7.4,TILE)
		board.floor_plate(masonry,1-d,y+board.H-.08,west,east,.19,7.85,STEEL)
		board.box(trim,middle,y+1.18,-3.29,east-west-.10,.19,.11,TEAL)
		board.box(trim,middle,y+3.08,-3.20,east-west-.12,.13,.17,STRIPE)
		for edge in [west+.10,east-.10]:
			board.box(masonry,edge,y+1.90,0,.20,3.60,7.75,CONCRETE)
		for col in range(plan.left[d],plan.right[d]):
			var x := Plan.world_x(col)
			board.box(trim,x,y+3.37,-1.15,2.24,.18,.39,IRON)
			board.box(lamps,x,y+3.25,-1.12,1.96,.09,.35,WARM)
	for facility: Dictionary in plan.facilities:
		var x: float = (float(facility.column)+facility.width*.5)*Plan.TILE
		var y: float = -facility.depth*board.H
		match facility.kind:
			"Access passage": passage(trim,lamps,facility,x,y)
			"Parking garage": garage(trim,lamps,facility,x,y)
			"Transit platform": platform(trim,lamps,facility,x,y)
	board.batch(masonry,root).material_override = wall_material
	board.batch(trim,root)
	board.batch(lamps,root).material_override = light_material

func wayfinding(title: String, pos: Vector3, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = title
	label.font_size = 48
	label.pixel_size = height/48
	label.outline_size = 0
	label.modulate = Color("#fff0c6")
	label.position = pos
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(label)
	return label

func passage(trim: Array, lamps: Array, facility: Dictionary, x: float, y: float):
	var side := 1.0 if int(facility.depth)%2 else -1.0
	# A switchback climbs over the same access column on successive decks.
	for step in 15:
		var progress := (step+.5)/15.0
		var sx := x+side*(progress-.5)*3.75
		var sy: float = y+.18+progress*(board.H-.03)
		board.box(trim,sx,sy,1.63,.28,.19,1.55,CONCRETE)
		board.box(trim,sx,sy+.095,2.40,.28,.045,.095,STRIPE)
		if step%3 == 0: board.box(trim,sx,sy+.50,2.48,.065,1.00,.065,TEAL)
	board.rod(trim,Vector3(x-side*1.87,y+1.13,2.48),Vector3(x+side*1.87,y+board.H+1.06,2.48),.095,STRIPE)
	board.box(trim,x,y+3.05,3.04,3.92,.67,.15,IRON)
	board.box(trim,x-1.56,y+3.49,3.03,.08,.37,.08,STEEL)
	board.box(trim,x+1.56,y+3.49,3.03,.08,.37,.08,STEEL)
	wayfinding("B%d  /  STREET" % facility.depth,Vector3(x+.14,y+3.06,3.14),.33)
	board.box(lamps,x-1.65,y+3.06,3.15,.22,.27,.055,TEAL)
	var barrier := []
	for sx in [-1.29,1.29]: board.box(barrier,x+sx,y+.88,2.80,.12,1.45,.22,IRON)
	board.box(barrier,x,y+1.31,2.80,2.66,.30,.16,Color("#d27c62"))
	board.box(barrier,x,y+.82,2.80,2.50,.11,.12,STEEL)
	barriers[facility.id] = board.batch(barrier,root)

func garage(trim: Array, lamps: Array, facility: Dictionary, x: float, y: float):
	var slots: Array[Node3D] = []
	var left: float = facility.column*Plan.TILE
	var capacity: int = board.house.concourse.SPACES
	var row_slots := ceili(capacity*.5)
	for slot in capacity:
		var column := slot%row_slots
		var stall_width := int(facility.width)*Plan.TILE/row_slots
		var center := left+(column+.5)*stall_width
		var z := -1.55 if slot >= row_slots else 1.45
		board.box(trim,center-.46*stall_width,y+.255,z,.11,.04,2.62,STRIPE)
		board.box(trim,center,y+.33,z-.96,1.70,.16,.28,IRON)
		var car := Node3D.new()
		root.add_child(car)
		car.position = Vector3(center,y+.27,z)
		var pieces := []
		var body: Color = CARS[(slot+int(facility.column)+Plan.EAST)%CARS.size()]
		board.box(pieces,0,.56,0,3.55,.57,1.48,body)
		board.box(pieces,-.17,.98,-.02,2.17,.44,1.23,Color("#8ba7ad"))
		board.box(pieces,-.22,1.20,-.02,1.76,.10,1.27,body)
		board.box(pieces,-.25,.96,.63,.12,.43,.08,body)
		board.box(pieces,0,.39,.76,3.25,.14,.10,body.lightened(.12))
		for sx in [-1.11,1.1]:
			for sz in [-.71,.72]: board.box(pieces,sx,.29,sz,.55,.50,.23,IRON)
			board.box(pieces,sx,.29,.84,.25,.25,.06,STEEL)
		board.box(pieces,1.66,.66,.72,.21,.16,.13,WARM)
		board.box(pieces,-1.65,.66,.72,.2,.16,.13,Color("#de785f"))
		board.batch(pieces,car)
		car.hide()
		slots.append(car)
	parking[facility.id] = slots
	board.box(trim,x,y+2.65,-3.10,6.26,.81,.24,TEAL)
	labels[facility.id] = wayfinding("PARKING",Vector3(x,y+2.67,-2.94),.39)
	board.box(trim,left+.41,y+1.02,2.9,.55,1.61,.51,IRON)
	board.box(lamps,left+.41,y+1.43,3.18,.29,.26,.06,STRIPE)
	var pivot := Node3D.new()
	root.add_child(pivot)
	pivot.position = Vector3(left+.45,y+1.16,2.85)
	var arm := []
	board.box(arm,1.12,0,0,2.26,.15,.17,STRIPE)
	for mark in [.35,.98,1.61]: board.box(arm,mark,0,.09,.24,.15,.035,IRON)
	board.batch(arm,pivot)
	gate_arms[facility.id] = pivot

func platform(trim: Array, lamps: Array, facility: Dictionary, x: float, y: float):
	var width: float = facility.width*Plan.TILE
	var left := x-width*.5
	board.box(trim,x,y+.37,1.87,width-.21,.32,3.32,CONCRETE)
	board.box(trim,x,y+.56,.33,width-.24,.08,.24,STRIPE)
	for i in int(width/.61):
		board.box(trim,left+.36+i*.61,y+.60,.31,.22,.045,.10,IRON)
	for z in [-2.73,-1.00]: board.box(trim,x,y+.37,z,width-.15,.15,.095,STEEL)
	for i in int(width/.9):
		board.box(trim,left+.52+i*.9,y+.27,-1.87,.22,.09,2.15,IRON)
	for col in [-.33,.31]:
		var seat_x: float = x+width*col
		board.box(trim,seat_x,y+1.08,2.80,2.44,.19,.55,TEAL)
		board.box(trim,seat_x,y+1.39,2.52,2.44,.53,.13,TEAL)
		for gap in [-.82,.82]: board.box(trim,seat_x+gap,y+.78,2.8,.12,.50,.43,STEEL)
	board.box(trim,x,y+2.91,2.66,7.10,.75,.22,IRON)
	labels[facility.id] = wayfinding("PLATFORM B%d" % facility.depth,Vector3(x,y+2.94,2.82),.39)
	board.box(lamps,x-3.24,y+2.92,2.82,.26,.32,.055,STRIPE)
	var train := Node3D.new()
	root.add_child(train)
	train.position = Vector3(x,y+.38,-1.82)
	var clip := ShaderMaterial.new()
	clip.shader = Finish
	clip.set_shader_parameter("masonry",false)
	clip.set_shader_parameter("cut_limits",Vector2(left+.12,left+width-.12))
	var car := []
	board.box(car,0,.40,0,13.72,.41,1.65,IRON)
	board.box(car,0,1.35,0,13.58,1.56,1.83,Color("#cad0bb"))
	board.box(car,0,.91,.93,13.48,.39,.09,TEAL)
	board.box(car,0,2.20,0,13.18,.16,1.91,STEEL)
	for i in [-5.76,-4.60,-1.66,-.53,.65,1.77,4.55,5.70]:
		board.box(car,i,1.66,.95,.94,.65,.09,Color("#52777e"))
		board.box(car,i,1.92,1.01,.83,.08,.04,WARM)
	for i in [-6.48,6.48]: board.box(car,i,1.09,1.0,.33,.13,.08,WARM)
	for door_x in [-3.17,3.17]: board.box(car,door_x,1.36,.96,1.44,1.60,.11,IRON)
	board.batch(car,train).material_override = clip
	var doors: Array[Node3D] = []
	for door_x in [-3.17,3.17]:
		for side in [-1,1]:
			var door := Node3D.new()
			train.add_child(door)
			door.position.x = door_x+side*.35
			var leaf := []
			board.box(leaf,0,1.37,1.10,.67,1.55,.11,Color("#b2bda8"))
			board.box(leaf,0,1.67,1.17,.43,.54,.04,Color("#577a80"))
			board.batch(leaf,door).material_override = clip
			doors.append(door)
	train.hide()
	trains[facility.id] = {"node":train,"doors":doors,"center":x,"width":width}

func update(subminute := 0.0):
	if deepest() == 0: return
	var h = board.house
	if last_tick != h.elapsed_ticks:
		last_tick = h.elapsed_ticks
		recent_arrivals.clear()
		for visitor: Dictionary in h.concourse.by_person.values():
			if visitor.parked:
				recent_arrivals[visitor.facility] = maxi(recent_arrivals.get(visitor.facility,-1),visitor.arrival)
	for id: int in barriers:
		barriers[id].visible = not h.substructure.facility(id).open
	for id: int in parking:
		var stats: Dictionary = h.concourse.facility_status(h,id)
		var cars: Array = parking[id]
		for i in cars.size(): cars[i].visible = i < int(stats.get("parked",0))
		var label: Label3D = labels[id]
		label.text = "P  %d / %d" % [stats.get("parked",0),stats.get("capacity",0)]
		var raised := 0.0
		if h.phase>=0 and recent_arrivals.has(id):
			var age: float = h.concourse.service_minute(h)+subminute-int(recent_arrivals[id])
			raised = smoothstep(-.25,.85,age)*(1.0-smoothstep(2.0,4.0,age))
		gate_arms[id].rotation.z = raised*1.21
	for id: int in trains:
		var train: Dictionary = trains[id]
		var state: Dictionary = h.concourse.train_state(h,id,subminute)
		train.node.visible = state.get("present",false)
		var label: Label3D = labels[id]
		var next: int = state.get("next_minute",-1)
		var opened: float = state.get("doors",0.0)
		label.text = "BOARDING" if opened>.55 else ("NEXT  %02d:%02d" % [(next/60)%24,next%60] if next>=0 else "NO SERVICE")
		if not train.node.visible: continue
		var progress: float = state.get("progress",0.5)
		var travel := (smoothstep(0,.10,progress)-1.0+smoothstep(.90,1,progress))*(float(train.width)+13.7)*.54
		train.node.position.x = train.center+travel
		for i in train.doors.size():
			var center := -3.17 if i<2 else 3.17
			train.doors[i].position.x = center+(-1.0 if i%2==0 else 1.0)*(.35+.69*opened)
