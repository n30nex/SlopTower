extends Node3D
## One cabinet batch per loaded ten-floor slice. Only open calls allocate stand
## or cart instances; other stores in the slice share the healthy cabinet mesh.
const Plan = preload("res://career/floor_plan.gd")
const AirHandler = preload("res://career/art/air_handler.gd")
const HEIGHT := 3.8
const WALL_Z := -2.40
var house
var shared_meshes: Dictionary
var finish: Material
var units: Array[int]
var anchors: Array[Vector3] = []
var cabinets: MultiMesh
var signs: MultiMesh
var carts: MultiMesh
var shown_revision := -1

static func clearance(h, f: int, x: float) -> float:
	var distance := INF
	if h.layout.lift_installed and f<=h.layout.lift_top: distance = absf(x-h.layout.lift_x())-1.75
	if h.transport.built() and f<=h.transport.express_stops.rfind(true): distance = minf(distance,absf(x-h.layout.express_x())-1.03)
	for bank: Dictionary in h.transport.extra_banks:
		if f>=bank.bottom and f<=bank.top: distance = minf(distance,absf(x-Plan.world_x(bank.column))-1.79)
	for link in range(maxi(0,f-1),mini(h.floors_built-1,f+1)):
		if h.stairs[link]: distance = minf(distance,absf(x-h.layout.stair_x(link))-1.83)
		if h.transport.escalator_links[link]: distance = minf(distance,absf(x-h.layout.escalator_x(link))-2.17)
	return distance

static func anchor_for(h, unit: int) -> Vector3:
	var f := Plan.floor_of(unit)
	var west: float = h.layout.column_of(unit)*Plan.TILE
	var width: float = h.layout.width(unit)*Plan.TILE
	# Stay at a room edge whenever possible, clear of its sign and central furniture.
	var inset := minf(1.59,width*.26)
	var best := west+inset
	var best_clear := -INF
	for x: float in [west+inset,west+width-inset,west+width*.33,west+width*.67]:
		var clear := clearance(h,f,x)
		if clear>=1.85:
			best = x
			break
		if clear>best_clear:
			best = x
			best_clear = clear
	return Vector3(best,f*HEIGHT,WALL_Z)

func mount(model, tenants: Array[int], material: Material, cache: Dictionary):
	name = "MaintenanceEquipment"
	house = model
	units = tenants
	shared_meshes = cache
	finish = material
	cabinets = make_batch("AirHandlers",true)
	cabinets.instance_count = units.size()
	for i in units.size():
		var point := anchor_for(house,units[i])
		anchors.append(point)
		cabinets.set_instance_transform(i,Transform3D(Basis.IDENTITY,point))
	refresh()

func make_batch(design: String, custom: bool) -> MultiMesh:
	if not shared_meshes.has(design):
		var author := AirHandler.new()
		match design:
			"AirHandlers": shared_meshes[design] = author.cabinet(finish)
			"CallStands": shared_meshes[design] = author.call_stand(finish)
			"ServiceCarts": shared_meshes[design] = author.tool_cart(finish)
	var result := MultiMesh.new()
	result.transform_format = MultiMesh.TRANSFORM_3D
	result.use_custom_data = custom
	result.mesh = shared_meshes[design]
	var display := MultiMeshInstance3D.new()
	display.name = design
	display.multimesh = result
	add_child(display)
	return result

func _process(_delta: float):
	if is_visible_in_tree() and shown_revision!=house.maintenance.revision: refresh()

func refresh():
	var maintenance = house.maintenance
	shown_revision = maintenance.revision
	var unresolved := PackedInt32Array()
	var working := PackedInt32Array()
	for i in units.size():
		var unit := units[i]
		var stage := 0
		if maintenance.orders.has(unit):
			if maintenance.state(unit)=="working":
				stage = 2
				working.append(i)
			else:
				stage = 1
				unresolved.append(i)
		cabinets.set_instance_custom_data(i,Color(posmod(unit*37,101)/101.0,stage*.5,float(maintenance.arrived_at.get(unit,0))/2048.0,1))
	if signs==null and not unresolved.is_empty(): signs = make_batch("CallStands",false)
	if carts==null and not working.is_empty(): carts = make_batch("ServiceCarts",false)
	fill_props(signs,unresolved)
	fill_props(carts,working)

func fill_props(batch: MultiMesh, indices: PackedInt32Array):
	if batch==null: return
	if batch.instance_count<indices.size(): batch.instance_count = indices.size()
	for i in indices.size(): batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,anchors[indices[i]]))
	batch.visible_instance_count = indices.size()
