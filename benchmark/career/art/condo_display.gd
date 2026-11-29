extends Node3D
## One display per loaded floor slice. Each arrangement shares one instanced
## mesh across all its condos. Titles and the pullout update in the existing slice.
const CondoRoom = preload("res://career/art/condo_room.gd")
var house
var layouts: Array
var material: Material
var shared_meshes: Dictionary
var batches := {}
var shown_revision := -1
var night := false
var has_owner := false

func mount(model, bays: Array, finish: Material, cache: Dictionary):
	name = "CondoFurnishings"
	house = model
	layouts = bays
	material = finish
	shared_meshes = cache
	refresh()

func _process(_delta: float):
	if shown_revision!=house.condos.ownership_revision or (has_owner and night!=bedtime()):
		refresh()

func bedtime() -> bool:
	return house.clock_minute>=1260 or house.clock_minute<=390

func refresh():
	shown_revision = house.condos.ownership_revision
	night = bedtime()
	has_owner = false
	var members := {}
	for bay: Array in layouts:
		var owned: bool = house.condos.owned(bay[0])
		has_owner = has_owner or owned
		var room: String = bay[1]
		var unfold := owned and night and room=="Study"
		var design := ("Home" if owned else "Showroom")+room+("Night" if unfold else "")
		if not members.has(design): members[design] = []
		members[design].append(bay)
		if not batches.has(design):
			if not shared_meshes.has(design):
				shared_meshes[design] = CondoRoom.new().bake_home(owned,room,unfold,material)
			var packed := MultiMesh.new()
			packed.transform_format = MultiMesh.TRANSFORM_3D
			packed.use_custom_data = true
			packed.mesh = shared_meshes[design]
			var display := MultiMeshInstance3D.new()
			display.name = design
			display.multimesh = packed
			add_child(display)
			batches[design] = packed
	for design: String in batches:
		var packed: MultiMesh = batches[design]
		var bays: Array = members.get(design,[])
		if packed.instance_count < bays.size(): packed.instance_count = bays.size()
		for i in bays.size():
			packed.set_instance_transform(i,bays[i][2])
			packed.set_instance_custom_data(i,Color(bays[i][3],0,0,1))
		packed.visible_instance_count = bays.size()
