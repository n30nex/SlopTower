extends RefCounted
## The career board already pages detail in ten-floor slices. Each slice gets
## one batch per furnishing design, with immutable mesh resources shared between slices.
const Plan = preload("res://career/floor_plan.gd")
const RoomSet = preload("res://career/art/interior_rooms.gd")
const CondoDisplay = preload("res://career/art/condo_display.gd")
const Equipment = preload("res://career/art/service_equipment.gd")
const AirFinish = preload("res://career/art/air_handler.gdshader")
const Finish = preload("res://career/art/interior_finish.gdshader")
const SLOTS := [-4.8,0.0,4.8]
const HEIGHT := 3.8
const MURAL_PATH := "res://career/art/station_mural.png"
const HARBOUR_PATH := "res://career/art/harbour_mural.png"
const MURAL_FALLBACK := preload("res://career/art/interior_print.gd")
var finish := ShaderMaterial.new()
var equipment_finish := ShaderMaterial.new()
var meshes := {}
var murals := {}
var mural_frame: Mesh
var station
var stage_batches := {}
var last_show_minute := -2

func _init():
	finish.shader = Finish
	equipment_finish.shader = AirFinish

func set_motion(seconds: float, minutes: float = 360.0):
	finish.set_shader_parameter("motion_seconds",seconds)
	finish.set_shader_parameter("clock_minutes",fposmod(minutes,1440.0))
	equipment_finish.set_shader_parameter("motion_seconds",seconds)
	equipment_finish.set_shader_parameter("clock_minute",minutes)
	if station == null: return
	var time: int = station.clock_minute
	var show_minute := time if station.phase == 4 and time >= station.Venues.DOORS and time < station.Venues.ENCORE_END else -1
	if show_minute == last_show_minute: return
	last_show_minute = show_minute
	finish.set_shader_parameter("music_live",show_minute >= 0)
	refresh_stages()

func refresh_stages(unit := -1):
	if station == null: return
	for batch: MultiMesh in stage_batches:
		for stage: Dictionary in stage_batches[batch]:
			if unit >= 0 and stage.unit != unit: continue
			var cue: int = station.venues.stage_cue(station,stage.unit)
			var active := cue >= 0
			var program: int = cue if active else station.venues.selected_program(stage.unit)
			if active != stage.active or program != stage.program:
				stage.active = active
				stage.program = program
				batch.set_instance_custom_data(stage.index,Color(stage.seed,float(active),program*.25,1))

func release_stage_batch(batch: MultiMesh):
	stage_batches.erase(batch)

func clear_of_lifts(h, floor_index: int, x: float, radius: float) -> bool:
	if h.layout.lift_installed and floor_index <= h.layout.lift_top and absf(x-h.layout.lift_x()) < radius+1.70: return false
	if h.transport.built() and floor_index <= h.transport.express_stops.rfind(true) and absf(x-h.layout.express_x()) < radius+.88: return false
	for bank: Dictionary in h.transport.extra_banks:
		if floor_index >= bank.bottom and floor_index <= bank.top and absf(x-Plan.world_x(bank.column)) < radius+1.80: return false
	return true

func feature_x(h, section: Vector3i, floor_index: int) -> float:
	if section.z < 0: return INF
	var center := (section.x+section.y*.5)*Plan.TILE
	var stretch := minf(1.5,section.y*.25)
	var side := -4.8 if posmod(section.x+floor_index,2)==0 else 4.8
	for x: float in [side,-side,0.0]:
		if x==0.0 and h.rooms[section.z]=="Music Hall": continue
		if clear_of_lifts(h,floor_index,center+x*stretch,2.42*stretch): return x
	return INF

func mural_mesh(site: String) -> QuadMesh:
	if murals.has(site): return murals[site]
	var art: Texture2D
	var paths := [HARBOUR_PATH,MURAL_PATH] if site == "waterfront" else [MURAL_PATH]
	for path: String in paths:
		var painted: Texture2D
		if ResourceLoader.exists(path):
			painted = load(path) as Texture2D
		elif FileAccess.file_exists(path):
			# A source checkout can have the PNG before the editor's first import.
			var original := Image.new()
			if original.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
				original.generate_mipmaps()
				painted = ImageTexture.create_from_image(original)
		if painted != null:
			art = painted
			break
	if art == null: art = MURAL_FALLBACK.texture()
	var mount := StandardMaterial3D.new()
	mount.albedo_texture = art
	mount.roughness = .89
	mount.texture_repeat = false
	mount.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mount.emission_enabled = true
	mount.emission_texture = art
	mount.emission = Color.WHITE
	mount.emission_energy_multiplier = .17
	var mural := QuadMesh.new()
	mural.size = Vector2(3.69,1.23)
	mural.material = mount
	murals[site] = mural
	return mural

func mesh_for(kind: String, accent: bool) -> Mesh:
	var key := kind+("/accent" if accent else "/feature")
	if not meshes.has(key):
		meshes[key] = RoomSet.new().bake(kind,accent,finish)
	return meshes[key]

func schedule(batch: Dictionary, mesh: Mesh, xf: Transform3D, seed: float, stage_unit := -1):
	if not batch.has(mesh): batch[mesh] = []
	batch[mesh].append([xf,seed,stage_unit])

func mount_group(parent: Node3D, house, first: int, end: int):
	station = house
	var batch := {}
	var condo_bays: Array = []
	var serviced_units: Array[int] = []
	for f in range(first,end):
		for section: Vector3i in house.layout.sections(house,f):
			if section.z < 0: continue
			var kind: String = house.rooms[section.z]
			if kind != "Lobby" and not house.ROOMS.has(kind): continue
			var center := (section.x+section.y*.5)*Plan.TILE
			var stretch := minf(1.5,section.y*.25)
			if house.opening_tomorrow.has(section.z):
				var fit_out := Transform3D(Basis.from_scale(Vector3(stretch,1,1)),Vector3(center,f*HEIGHT,0))
				schedule(batch,mesh_for("Fit-out",false),fit_out,0.0)
				continue
			if house.ROOMS.has(kind): serviced_units.append(section.z)
			var design := feature_x(house,section,f)
			for i in SLOTS.size():
				var slot: float = SLOTS[i]
				var x := center+slot*stretch
				var accent := slot != design
				if accent and not clear_of_lifts(house,f,x,1.77*stretch): continue
				var xf := Transform3D(Basis.from_scale(Vector3(stretch,1,1)),Vector3(x,f*HEIGHT,0))
				var phase := posmod(section.z*37+i*19,127)/127.0
				if kind=="Condo":
					var room := "Window"
					if accent: room = "Study" if slot==(4.8 if design==0 else 0.0) else "Bedroom"
					condo_bays.append([section.z,room,xf,phase])
					continue
				schedule(batch,mesh_for(kind,accent),xf,phase,section.z if kind=="Music Hall" and not accent else -1)
				if (kind=="Hotel" and not accent) or (kind=="Lobby" and accent and slot!=0.0):
					var available := section.y*Plan.TILE*.5-absf(slot*stretch)-.14
					var print_scale := minf(clampf(stretch,.70,.82),available/1.96)
					if not clear_of_lifts(house,f,x,1.96*print_scale):
						print_scale = minf(stretch,print_scale)
					if clear_of_lifts(house,f,x,1.96*print_scale):
						if mural_frame == null: mural_frame = RoomSet.new().frame_mesh(finish)
						var display_xf := Transform3D(Basis.from_scale(Vector3(print_scale,print_scale,1)),Vector3(x,f*HEIGHT+2.46-.695*print_scale,-2.427))
						schedule(batch,mural_frame,display_xf,phase)
						schedule(batch,mural_mesh(house.site_id),display_xf,phase)
	if not serviced_units.is_empty():
		var equipment := Equipment.new()
		equipment.mount(house,serviced_units,equipment_finish,meshes)
		parent.add_child(equipment)
	if not condo_bays.is_empty():
		var condos := CondoDisplay.new()
		condos.mount(house,condo_bays,finish,meshes)
		parent.add_child(condos)
	if batch.is_empty(): return
	var gallery := Node3D.new()
	gallery.name = "FurnishedRooms"
	parent.add_child(gallery)
	for design: Mesh in batch:
		var transforms: Array = batch[design]
		var packed := MultiMesh.new()
		packed.transform_format = MultiMesh.TRANSFORM_3D
		packed.use_custom_data = true
		packed.mesh = design
		packed.instance_count = transforms.size()
		var stages := []
		for i in transforms.size():
			packed.set_instance_transform(i,transforms[i][0])
			var unit: int = transforms[i][2]
			var seed: float = transforms[i][1]
			var active := false
			var program := 0
			if unit >= 0:
				var cue: int = house.venues.stage_cue(house,unit)
				active = cue >= 0
				program = cue if active else house.venues.selected_program(unit)
				stages.append({"unit":unit,"index":i,"seed":seed,"active":active,"program":program})
			packed.set_instance_custom_data(i,Color(seed,float(active),program*.25,1))
		var display := MultiMeshInstance3D.new()
		display.multimesh = packed
		if not stages.is_empty():
			stage_batches[packed] = stages
			display.tree_exiting.connect(release_stage_batch.bind(packed),CONNECT_ONE_SHOT)
		gallery.add_child(display)
