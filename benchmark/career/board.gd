extends "res://section.gd"
const Lighting = preload("res://career/lighting.gd")
const SkyArt = preload("res://career/sky_art.gd")
const InteriorArt = preload("res://career/interior_art.gd")
const ServiceEquipment = preload("res://career/art/service_equipment.gd")
const Actors = preload("res://career/actors.gd")
const Plan = preload("res://career/floor_plan.gd")
const SubgradeArt = preload("res://career/art/subgrade_art.gd")
const DETAIL_SPAN := 105.0
const HALL_ROW_SEATS := 10
const EXPRESS_INK := Color("#63bdaf")
const BANK_INKS := [Color("#a993d5"),Color("#85b4d5"),Color("#dd977e"),Color("#adc67e")]

var house
var subgrade := SubgradeArt.new()
var native_soil := []
var basement_cell := Vector2i(0,0)
var architecture: Node3D
var worksite_groups := {}
var sign_parent: Node3D
var outer_city := Node3D.new()
var cursor := MeshInstance3D.new()
var picked := 4
var lighting := Lighting.new()
var sky_art := SkyArt.new()
var interior_art := InteriorArt.new()
var actors := Actors.new()
var belongings := MultiMeshInstance3D.new()
var repair_tools := MultiMeshInstance3D.new()
var doors := MultiMeshInstance3D.new()
var bank_labels := Node2D.new()
const StreetSite = preload("res://career/street_site.gd")
var view_bias := 0.0
var goal_span := 32.0
var goal_focus := Vector2.ZERO
signal camera_navigated
var framed := false
var actor_count := 0
var carried_count := 0
var repair_tool_count := 0
var watched_person := -1
var visible_people := {}
var person_axes := {}
var person_ring := MeshInstance3D.new()
var watched_foot := Vector3.ZERO
var linear_palette := false
var escalator_mesh := BoxMesh.new()
var escalator_finish := ShaderMaterial.new()
const ESCALATOR_RUN := 4.25
const TREADS := 14
var room_origin := 0.0
var room_scale := 1.0

func box(parts: Array, x: float, y: float, z: float, w: float, h: float, d: float, color: Color):
	super.box(parts,room_origin+x*room_scale,y,z,w*room_scale,h,d,color.srgb_to_linear() if linear_palette else color)

func rod(parts: Array, a: Vector3, b: Vector3, width: float, color: Color):
	a.x = room_origin+a.x*room_scale
	b.x = room_origin+b.x*room_scale
	var edge := b-a
	var basis := Basis(Quaternion(Vector3.UP,edge.normalized()))*Basis.from_scale(Vector3(width,edge.length(),width))
	parts.append([Transform3D(basis,(a+b)*0.5),color.srgb_to_linear() if linear_palette else color])

func setup(model):
	house = model
	sim = house.sim
	linear_palette = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	surface.vertex_color_use_as_albedo = true
	surface.roughness = 0.9
	cube.material = surface
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 4200
	camera.current = true
	add_child(lighting)
	lighting.setup(camera)
	sky_art.install(lighting)
	subgrade.setup(self)
	build_city()
	var moving_tread := Shader.new()
	moving_tread.code = "shader_type spatial;
		uniform float travel_time;
		varying float top;
		void vertex() {
			float dir=INSTANCE_CUSTOM.b>.5 ? -1.0 : 1.0;
			float travel=fract(INSTANCE_CUSTOM.r+travel_time*dir);
			float rise=INSTANCE_CUSTOM.g>.5 ? -1.0 : 1.0;
			VERTEX=VERTEX*vec3(.38,.15,.74)+vec3((travel-.5)*4.25*rise,travel*3.8,0.0);
			top=UV.y;
		}
		void fragment(){
			vec3 tread=mix(vec3(.16,.21,.23),vec3(.39,.43,.43),smoothstep(.03,.18,top));
			ALBEDO=OUTPUT_IS_SRGB ? tread : pow(tread,vec3(2.2)); ROUGHNESS=.63; METALLIC=.20;
		}"
	escalator_finish.shader = moving_tread
	escalator_mesh.material = escalator_finish
	prepare_dynamic(people, actors.mesh(), 520, true)
	people.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	prepare_dynamic(belongings,actors.carried_mesh(),people.multimesh.instance_count,true)
	belongings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	prepare_dynamic(repair_tools,actors.ratchet_mesh(),house.maintenance.MAX_CREW,true)
	prepare_dynamic(car_mesh, cube, 16, false)
	car_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	prepare_dynamic(doors,cube,house.LEVELS*8,false)
	markers = MultiMeshInstance3D.new()
	prepare_dynamic(markers,cube,house.LEVELS,false)
	var bounds := AABB(Vector3(Plan.WEST*Plan.TILE-4,-3*H-2,-8),Vector3((Plan.EAST-Plan.WEST)*Plan.TILE+8,(house.LEVELS+3)*H+16,24))
	for node: MultiMeshInstance3D in [people,belongings,repair_tools,doors,car_mesh,markers]: node.multimesh.custom_aabb = bounds
	add_child(bank_labels)
	bank_labels.draw.connect(draw_bank_labels)
	bank_labels.hide()
	var edge := BoxMesh.new()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color("#92ffe0")
	edge.material = paint
	cursor.mesh = edge
	cursor.scale = Vector3(16.1,0.17,0.14)
	add_child(cursor)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.33
	ring.outer_radius = 0.47
	ring.rings = 16
	ring.ring_segments = 6
	ring.material = paint
	person_ring.mesh = ring
	person_ring.scale.y = 0.45
	person_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	person_ring.hide()
	add_child(person_ring)
	rebuild()

func title_3d(caption: String, pos: Vector3, height: float) -> Label3D:
	var sign := Label3D.new()
	sign.text = caption
	sign.font_size = 64
	sign.pixel_size = height / 64
	sign.outline_size = 0
	sign.modulate = Color("#f4e3bc")
	pos.x = room_origin+pos.x*room_scale
	sign.position = pos
	sign.scale *= minf(1.0,room_scale)
	sign.double_sided = false
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign_parent.add_child(sign)
	return sign

func build_city():
	var blocks: Array = []
	var lit_windows: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 9024
	for layer in 2:
		for i in range(-8,9):
			var x := i * 13.0 + layer * 6.0
			var height := rng.randf_range(6,22) + layer*5
			var width := rng.randf_range(8,12)
			var z := -20.0-layer*22.0
			var facade := Color("#708494").lightened(rng.randf_range(0.0,0.15))
			box(blocks,x,height/2-1,z,width,height,7,facade)
			box(blocks,x,height-0.6,z,width+0.4,0.5,7.2,STEEL)
			if (i+layer)%3 == 0:
				box(blocks,x+width*0.15,height+0.05,z-0.5,width*0.34,1.7,2.8,facade.darkened(0.12))
			for tier in range(1,int(height/3)):
				for col in [-1,0,1]:
					var target: Array = lit_windows if (i+col+tier+layer*7)%3 != 0 else blocks
					box(target,x+col*width*0.29,tier*2.9,z+3.54,width*0.18,1.25,0.1,facade.darkened(0.16))
	# A continuous soil section grounds even the empty parcel when the camera is low.
	box(native_soil,0,-305,-9,580,610,25,Color("#485756"))
	box(native_soil,0,-3.65,-8.3,300,2.6,23.9,Color("#586766"))
	box(native_soil,0,-6.1,-8.3,300,1.55,24.0,Color("#64706a"))
	for seam in 54:
		var px := -132.0+seam*5.1+rng.randf_range(-1.3,1.3)
		var py := rng.randf_range(-16.5,-7.4)
		box(native_soil,px,py,3.56,rng.randf_range(.45,2.7),rng.randf_range(.10,.24),.14,Color("#67716a"))
	box(native_soil,0,-.31,.5,(Plan.EAST-Plan.WEST)*Plan.TILE,.38,8.5,Color("#647b78"))
	box(native_soil,0,-1.35,0,43,2.4,10.2,DARK)
	for x in range(-19,20,4):
		box(native_soil,x,-1.4,5.17,3.1,0.75,0.11,Color("#8faeaa"))
	batch(blocks,self)
	batch(lit_windows,self).material_override = sky_art.glass
	add_child(outer_city)
	# Three increasingly distant street grids give the full-height view a horizon.
	var horizon: Array = []
	var glazing: Array = []
	box(horizon,0,-9,-170,4500,6,700,Color("#647d7d"))
	var skyline_colors := [Color("#71868b"),Color("#809397"),Color("#96a6a5")]
	for band in 3:
		var z := -88.0-band*95.0
		for block in range(-31,32):
			var x := block*31.0+band*13.0+rng.randf_range(-5,5)
			var width := rng.randf_range(10,28)
			var h := rng.randf_range(9.0,43.0)+band*9.0
			if (absi(block)*5+band*13)%9==0:
				h *= 1.6
			var body: Color = skyline_colors[band].lightened(rng.randf_range(.0,.10))
			box(horizon,x,h*.5-6.0,z,width,h,13,body)
			if block%3==0:
				box(horizon,x+width*.1,h-4,z,width*.67,5.2,11,body)
			for course in range(1,int(h/8.0)):
				if (course+block+band)%3!=0:
					box(glazing,x,course*7.0-5,z+6.55,width*.67,1.3,.15,body)
	batch(horizon,outer_city)
	batch(glazing,outer_city).material_override = sky_art.glass

func floor_plate(parts: Array, f: int, y: float, west: float, east: float, height: float, depth: float, ink: Color):
	var cuts: Array[float] = []
	if f <= 0:
		for room: Dictionary in house.substructure.facilities:
			if room.kind == "Access passage" and room.depth == 1-f:
				cuts.append(Plan.world_x(room.column))
	if f>0 and house.stairs[f-1]: cuts.append(house.layout.stair_x(f-1))
	if f>0 and house.transport.escalator_links[f-1]: cuts.append(house.layout.escalator_x(f-1))
	var center := (west+east)*.5
	if cuts.is_empty():
		box(parts,center,y,0,east-west,height,depth,ink)
		return
	cuts.sort()
	var back_edge := -depth*.5
	var front_edge := depth*.5
	var opening_z := 1.24
	box(parts,center,y,(back_edge+opening_z)*.5,east-west,height,opening_z-back_edge,ink)
	var z := (opening_z+front_edge)*.5
	var edge := west
	for cut in cuts:
		var end := clampf(cut-1.82,west,east)
		if end > edge: box(parts,(edge+end)*.5,y,z,end-edge,height,front_edge-opening_z,ink)
		edge = maxf(edge,minf(east,cut+1.82))
	if east>edge: box(parts,(edge+east)*.5,y,z,east-edge,height,front_edge-opening_z,ink)

func rebuild():
	worksite_groups.clear()
	if is_instance_valid(architecture):
		architecture.visible = false
		architecture.queue_free()
	architecture = Node3D.new()
	add_child(architecture)
	subgrade.rebuild(architecture,native_soil)
	if not house.layout.street_ready(house): StreetSite.install(self,architecture)
	groups.clear()
	var express_top: int = house.transport.express_stops.rfind(true)
	for first in range(0,house.floors_built,GROUP):
		var last := mini(first+GROUP,house.floors_built)
		var shell: Array = []
		var facade: Array = []
		var panes: Array = []
		for f in range(first,last):
			var y := f*H
			var west: float = house.layout.left[f]*Plan.TILE
			var east: float = house.layout.right[f]*Plan.TILE
			if east <= west: continue
			var x := (west+east)*.5
			floor_plate(shell,f,y-.16,west,east,.38,8,DARK)
			floor_plate(shell,f,y+.06,west+.05,east-.05,.15,7.9,TILE)
			box(shell,x,y+1.72,-3.7,east-west-.2,3.4,0.22,Color("#6f8688"))
			box(shell,x,y-0.10,3.99,east-west+.2,.13,.18,BRASS if f%10==0 else STEEL)
			for end_x in [west+.16,east-.16]:
				box(shell,end_x,y+1.8,-.65,.33,3.6,6.7,STEEL)
			for section: Vector3i in house.layout.sections(house,f):
				for col in range(section.x,section.x+section.y):
					var target: Array = panes if section.z >= 0 and posmod(f+col,3)!=0 else facade
					box(target,Plan.world_x(col),y+1.8,2.5,Plan.TILE-.45,2.47,.29,Color("#547783"))
			if house.layout.lift_installed and f <= house.layout.lift_top:
				far_shaft(facade,house.layout.lift_x(),y,BRASS,house.stops[f],3.3)
			if f <= express_top:
				far_shaft(facade,house.layout.express_x(),y,EXPRESS_INK,house.transport.express_stops[f],1.6)
			for bank: Dictionary in house.transport.extra_banks:
				if f >= bank.bottom and f <= bank.top:
					far_shaft(facade,Plan.world_x(bank.column),y,lot_color(bank.column),bank.stops[f],3.5)
			# Cap exposed ledges as well as the roof of a setback tower.
			var next_west: float = house.layout.left[f+1]*Plan.TILE if f+1<house.floors_built else east
			var next_east: float = house.layout.right[f+1]*Plan.TILE if f+1<house.floors_built else east
			if next_west>west: box(shell,(west+next_west)*.5,y+H-.13,0,next_west-west,.31,8.2,STEEL)
			if east>next_east: box(shell,(east+next_east)*.5,y+H-.13,0,east-next_east,.31,8.2,STEEL)
		var distant := Node3D.new()
		architecture.add_child(distant)
		batch(facade,distant)
		if not panes.is_empty():
			batch(panes,distant).material_override = sky_art.glass
		groups.append({"start":first,"end":last,"shell":batch(shell,architecture),"far":distant,"detail":null})
	var crown: Array = []
	var roof: float = house.floors_built*H
	var top: int = house.floors_built-1
	if house.floors_built>=18 and house.layout.right[top]-house.layout.left[top]>=6:
		room_origin = (house.layout.right[top]+house.layout.left[top])*Plan.TILE*.5
		box(crown,-1.6,roof+1.5,-.64,23,2.8,6.3,DARK)
		box(crown,-1.6,roof+3.07,-.64,23.4,.32,6.6,BRASS)
		box(crown,-2.9,roof+4.03,-.71,12,1.7,4.2,STEEL)
		for mast in [-6.3,1.3]:
			box(crown,mast,roof+6.92,-.8,.30,5.9,.33,BRASS)
			box(crown,mast,roof+9.9,-.8,.49,.37,.51,LIGHT)
		room_origin = 0
	if not crown.is_empty(): batch(crown,architecture)
	if not framed:
		fit_tower(true)
	update_visible_geometry()
	if basement_cell.y < 0 and house.substructure.covers(-basement_cell.y,basement_cell.x,basement_cell.x+1):
		highlight_basement(basement_cell.y,basement_cell.x)
	else: highlight(picked)
	bank_labels.queue_redraw()
	redraw_traffic()

func lot_color(column: int) -> Color:
	return BANK_INKS[posmod(house.transport.extra_at(column),BANK_INKS.size())]

func far_shaft(facade: Array, x: float, y: float, ink: Color, stop: bool, width: float):
	box(facade,x,y+H*.5,3.03,width,H,.22,DARK)
	box(facade,x-width*.40,y+H*.5,3.19,.28,H,.14,ink)
	if stop: box(facade,x,y+.53,3.22,width*.74,.28,.15,ink)

func update_visible_geometry():
	visible_low = clampi(floori((focus.y-span*.56)/H)-2,0,house.floors_built-1)
	visible_high = clampi(ceili((focus.y+span*.56)/H)+2,visible_low,house.floors_built-1)
	light_detail = span < DETAIL_SPAN
	outer_city.visible = span>54.0
	for group in groups:
		var in_view: bool = group.start<=visible_high and group.end>visible_low
		group.shell.visible = in_view
		group.far.visible = in_view and not light_detail
		if in_view and light_detail and group.detail==null:
			build_detail(group)
		if group.detail!=null:
			group.detail.visible = in_view and light_detail
			if group.end<visible_low-2*GROUP or group.start>visible_high+2*GROUP:
				group.detail.queue_free()
				group.detail = null

static func hall_seat_position(index: int) -> Vector3:
	var row := index / HALL_ROW_SEATS
	var place := index % HALL_ROW_SEATS
	var side := -1.0 if place % 2 == 0 else 1.0
	var x := side*(1.34+(place/2)*1.12)+(row-1)*.52
	return Vector3(x,row*.42,.26+row*1.02)

func visible_hall_seats() -> Dictionary:
	var seats := {}
	if house.phase != 4 or not house.venues.has_show: return seats
	var next_by_hall := {}
	# Keep each invitation's seat as arrivals trickle in and neighbors depart.
	for person: int in house.venues.destinations:
		var unit: int = house.venues.destinations[person]
		var floor_id := Plan.floor_of(unit)
		if floor_id < visible_low or floor_id > visible_high or house.rooms[unit] != "Music Hall": continue
		var index: int = next_by_hall.get(unit,0)
		seats[person] = index
		next_by_hall[unit] = index+1
	return seats

func build_detail(group: Dictionary):
	var detail := Node3D.new()
	group.detail = detail
	architecture.add_child(detail)
	sign_parent = detail
	var kit: Array = []
	var lamps: Array = []
	var moving_flights: Array[int] = []
	var express_top: int = house.transport.express_stops.rfind(true)
	for f: int in range(group.start,group.end):
		var y: float = f * H
		for section: Vector3i in house.layout.sections(house,f):
			var unit := section.z
			var kind: String = house.rooms[unit] if unit >= 0 else "Empty"
			var fitting_out: bool = house.opening_tomorrow.has(unit)
			room_origin = (section.x+section.y*.5)*Plan.TILE
			room_scale = minf(1.5,section.y*.25)
			var x := 0.0
			if kind != "Empty" and not fitting_out:
				for lamp_x in [-4.5,3.5]:
					box(lamps,x+lamp_x,y+3.26,-0.4,3.8,0.11,0.24,LIGHT)
			var accent := Color("#758e91") if posmod(section.x,8)<4 else Color("#b68a68")
			box(kit,x,y+0.96,-3.4,16.2,1.69,0.13,accent.darkened(0.11))
			var sign_x := room_sign_x(section,f)
			if is_finite(sign_x):
				box(kit,sign_x,y+2.05,-3.02,7.0,0.82,0.18,DARK)
				title_3d("CONCOURSE" if kind == "Lobby" else ("FOR LEASE" if kind == "Empty" else kind.to_upper()),Vector3(sign_x,y+2.06,-2.86),0.49)
			if fitting_out:
				worksite_groups[group.start] = group
				continue
			if kind!="Empty":
				for side_panel in [-1,1]:
					box(kit,x+side_panel*5.9,y+2.14,-3.03,3.25,1.28,0.10,Color("#679aa8"))
					box(kit,x+side_panel*5.9,y+2.14,-2.94,.085,1.31,.14,STEEL)
					box(kit,x+side_panel*5.9,y+1.52,-2.97,3.4,.12,.33,TILE)
				var plant := x+6.89
				box(kit,plant,y+0.37,1.23,0.61,0.54,0.60,Color("#b98461"))
				rod(kit,Vector3(plant,y+0.57,1.23),Vector3(plant-.13,y+1.37,1.23),.10,Color("#686d42"))
				rod(kit,Vector3(plant-.05,y+0.86,1.23),Vector3(plant+.27,y+1.29,1.23),.23,Color("#65916a"))
				rod(kit,Vector3(plant-.07,y+1.03,1.20),Vector3(plant-.39,y+1.47,1.19),.26,Color("#537552"))
			var feature_x := interior_art.feature_x(house,section,f)
			for offset: float in [-4.8, 0.0, 4.8]:
				if offset == feature_x: continue
				var px: float = x + offset
				match kind:
					"Office":
						box(kit,px,y+0.99,-0.7,2.8,0.19,1.4,TILE)
						box(kit,px-0.9,y+0.51,-0.7,0.49,0.92,0.91,STEEL)
						box(kit,px,y+1.42,-1.13,1.08,0.65,0.15,DARK)
						box(kit,px,y+1.44,-1.04,0.82,0.43,0.08,Color("#75aba6"))
						box(kit,px,y+.57,.51,.74,.14,.66,Color("#447e7a"))
						box(kit,px,y+0.91,0.82,.75,.53,.13,Color("#447e7a"))
						box(kit,px,y+.32,.50,.16,.43,.18,DARK)
						box(kit,px,y+.16,.50,.59,.08,.45,DARK)
					"Apartment", "Hotel":
						var fabric := Color("#b6785e") if kind == "Apartment" else Color("#65869a")
						box(kit,px,y+0.53,-0.8,2.63,0.69,2.94,fabric)
						box(kit,px,y+0.93,-0.9,2.53,0.16,1.75,TILE)
						box(kit,px,y+1.03,-1.88,1.86,0.27,0.56,LIGHT)
						box(kit,px+1.58,y+0.68,-1.43,0.42,1.26,0.42,BRASS)
					"Café":
						box(kit,px,y+1.0,-0.56,1.96,0.16,1.32,BRASS)
						box(kit,px,y+0.53,-0.56,0.33,0.91,0.39,DARK)
						for j in [-1.0,1.0]:
							box(kit,px+j*1.36,y+0.47,-0.53,0.63,0.78,0.72,Color("#ab6c57"))
						box(kit,px-.26,y+1.16,-.52,.44,.08,.38,Color("#dee0c5"))
						box(kit,px+.39,y+1.21,-.53,.21,.27,.18,Color("#657b7a"))
					"Shop":
						box(kit,px,y+1.04,-1.33,2.9,1.93,.42,Color("#48545b"))
						for tier in 3:
							var shelf_y := y+.39+tier*.55
							box(kit,px,shelf_y,-.92,3.01,.12,.83,TILE)
							for stock in 4:
								var merchandise: Color = SHIRTS[(stock+tier+f)%SHIRTS.size()]
								box(kit,px+(stock-1.5)*.61,shelf_y+.21,-.84,.42,.30+(stock%2)*.10,.33,merchandise)
					"Music Hall":
						box(kit,px,y+.29,-1.50,4.8,.40,2.73,Color("#926d52"))
						box(kit,px-1.92,y+1.69,-2.48,.63,2.50,.44,Color("#884b53"))
						if offset != 0.0:
							box(kit,px,y+.99,-1.76,.67,1.02,.49,DARK)
							box(kit,px,y+1.04,-1.48,.45,.50,.08,Color("#69767b"))
						else:
							rod(kit,Vector3(px,y+.52,-.96),Vector3(px,y+1.78,-.96),.08,STEEL)
							rod(kit,Vector3(px,y+1.74,-.96),Vector3(px+.30,y+1.89,-.90),.10,DARK)
						box(lamps,px,y+2.97,-1.21,.44,.21,.45,LIGHT)
					"Lobby":
						box(kit,px,y+0.81,0.5,0.38,1.35,1.08,STEEL)
						box(kit,px,y+1.54,0.5,0.46,0.16,1.21,Color("#89d4bc"))
			if kind=="Shop":
				box(kit,x+5.69,y+.67,.78,1.89,.97,1.05,BRASS)
				box(kit,x+5.69,y+1.21,.78,2.0,.15,1.15,TILE)
				box(kit,x+5.66,y+1.50,.62,.48,.43,.28,DARK)
			elif kind=="Music Hall":
				var capacity: int = house.Venues.CAPACITY["Music Hall"]
				for row in range(1,capacity/HALL_ROW_SEATS):
					for side in 2:
						var inner := hall_seat_position(row*HALL_ROW_SEATS+side)
						var outer := hall_seat_position(row*HALL_ROW_SEATS+side+HALL_ROW_SEATS-2)
						var middle := x+(inner.x+outer.x)*.5
						var width := absf(outer.x-inner.x)+1.02
						box(kit,middle,y+.12+inner.y*.5,inner.z,width,inner.y,1.02,Color("#9e7b66"))
						box(kit,middle,y+.14+inner.y,inner.z+.48,width,.06,.07,Color("#e2ba86"))
				for index in capacity:
					var chair := hall_seat_position(index)
					box(kit,x+chair.x,y+chair.y+.51,chair.z,.72,.16,.63,Color("#cb8377"))
					box(kit,x+chair.x,y+chair.y+.68,chair.z+.27,.62,.26,.13,Color("#bd796e"))
					box(kit,x+chair.x,y+chair.y+.30,chair.z,.18,.38,.31,STEEL)
		room_scale = 1
		room_origin = house.layout.lift_x()
		if house.layout.lift_installed and f <= house.layout.lift_top:
			box(kit,0,y+1.67,-2.7,3.4,3.21,0.44,DARK)
			for edge_x in [-1.5,1.5]:
				box(kit,edge_x,y+1.6,-2.35,0.15,3.18,0.28,BRASS)
			box(kit,0,y+3.09,-2.21,0.88,0.19,0.2,LIGHT if house.stops[f] else DARK)
		if f <= express_top:
			room_origin = house.layout.express_x()-2.48
			box(kit,2.48,y+1.61,-2.7,1.57,3.15,.35,DARK)
			for rail in [-.67,.67]:
				box(kit,2.48+rail,y+1.77,-1.88,.105,3.51,.16,Color("#6eaeaa"))
			if house.transport.express_stops[f]:
				title_3d("E",Vector3(2.48,y+2.95,-1.1),.33)
		room_origin = 0
		for bank: Dictionary in house.transport.extra_banks:
			if f >= bank.bottom and f <= bank.top: extra_landing(kit,bank,f,y)
		if f > 0 and house.stairs[f-1]:
			var stair: float = house.layout.stair_x(f-1)
			for step in 10:
				var along := step if (f-1)%2==0 else 9-step
				box(kit,stair-1.62+along*0.36,y-H+(step+1)*H/10,2.68,0.42,0.25,1.18,BRASS)
			var left := Vector3(stair-1.62,y-H+1.14,3.15)
			var top := Vector3(stair+1.62,y+1.10,3.15)
			if (f-1)%2==1:
				left.x = stair+1.62
				top.x = stair-1.62
			rod(kit,left,top,.085,BRASS)
			for t in [0.0,0.5,1.0]:
				var at := left.lerp(top,t)
				rod(kit,at-Vector3.UP*.84,at,.075,STEEL)
		if f>0 and house.transport.escalator_links[f-1]:
			var floor_below := f-1
			moving_flights.append(floor_below)
			var sign_x := 1.0 if floor_below%2==0 else -1.0
			var flight_x: float = house.layout.escalator_x(floor_below)
			for side in [1.40,2.31,3.22]:
				var start := Vector3(flight_x-sign_x*ESCALATOR_RUN*.5,y-H+.24,side)
				var end := Vector3(flight_x+sign_x*ESCALATOR_RUN*.5,y+.24,side)
				rod(kit,start,end,.28,STEEL)
				rod(kit,start+Vector3.UP*.85,end+Vector3.UP*.85,.12,DARK)
				for rail_at in [0.04,0.50,0.96]:
					var footing := start.lerp(end,rail_at)
					rod(kit,footing,footing+Vector3.UP*.80,.09,BRASS)
	batch(kit,detail)
	if not lamps.is_empty():
		batch(lamps,detail).material_override = lighting.strip_light
	if not moving_flights.is_empty():
		build_escalator_treads(detail,moving_flights)
	interior_art.mount_group(detail,house,group.start,group.end)

func room_sign_x(section: Vector3i, floor_index: int) -> float:
	var reach := maxf(0,(section.y*Plan.TILE/room_scale-7)*.5-.16)
	for candidate: float in [0.0,reach,-reach]:
		var world_x := room_origin+candidate*room_scale
		var clear := true
		for bank: Dictionary in house.transport.extra_banks:
			if floor_index >= bank.bottom and floor_index <= bank.top and absf(world_x-Plan.world_x(bank.column)) < 3.5*room_scale+2.25:
				clear = false
				break
		if clear: return candidate
	return INF

func extra_landing(kit: Array, bank: Dictionary, f: int, y: float):
	var x := Plan.world_x(bank.column)
	var ink := lot_color(bank.column)
	box(kit,x,y+1.80,-2.68,3.83,H-.16,.53,DARK)
	for side in [-1,1]:
		box(kit,x+side*1.78,y+H*.50,-2.15,.13,H,.32,ink)
	if bank.stops[f]:
		box(kit,x,y+.16,-1.78,3.72,.13,1.43,STEEL)
		box(kit,x,y+2.51,-.98,3.72,.48,.23,DARK)
		box(kit,x,y+2.27,-.92,3.72,.06,.22,ink)
		var caption := "BANK %02d   F%02d" % [bank.column-Plan.WEST+1,f+1]
		if bank.get("access",0)==1: caption += "   STAFF"
		title_3d(caption,Vector3(x,y+2.52,-.81),.34).modulate = ink.lightened(.45)
	else:
		rod(kit,Vector3(x-1.60,y+.20,-2.24),Vector3(x+1.60,y+3.5,-2.24),.11,STEEL)
		rod(kit,Vector3(x+1.60,y+.20,-2.24),Vector3(x-1.60,y+3.5,-2.24),.11,STEEL)
	if f==bank.bottom or f==bank.top:
		var edge := y+.14 if f==bank.bottom else y+H-.21
		box(kit,x,edge,-2.32,3.86,.21,1.12,ink)

func build_escalator_treads(parent: Node3D, floors: Array[int]):
	var steps := MultiMesh.new()
	steps.transform_format = MultiMesh.TRANSFORM_3D
	steps.use_custom_data = true
	steps.mesh = escalator_mesh
	steps.instance_count = floors.size()*2*TREADS
	var bottom: int = floors.front()
	var top: int = floors.back()
	steps.custom_aabb = AABB(Vector3(Plan.WEST*Plan.TILE,bottom*H-0.5,1.2),Vector3((Plan.EAST-Plan.WEST)*Plan.TILE,(top-bottom+1)*H+1.5,2.3))
	var i := 0
	for f in floors:
		for lane in 2:
			var foot := Vector3(house.layout.escalator_x(f),f*H+.19,1.85+lane*.91)
			for step in TREADS:
				steps.set_instance_transform(i,Transform3D(Basis.IDENTITY,foot))
				steps.set_instance_custom_data(i,Color(float(step)/TREADS,float(f%2),float(lane),1.0))
				i+=1
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = steps
	parent.add_child(instance)

func highlight(unit: int):
	basement_cell = Vector2i.ZERO
	picked = unit
	var f := Plan.floor_of(unit)
	var col: int = house.layout.column_of(unit)
	cursor.visible = f < house.floors_built and house.layout.covers(f,col,col+1)
	var w: int = house.layout.width(unit) if house.rooms[unit] != "Empty" else mini(4 if unit < Plan.ORIGINAL else 1,house.layout.right[f]-col)
	cursor.position = Vector3(house.layout.center(unit,w),f*H+0.13,4.06)
	cursor.scale.x = maxf(1,w*Plan.TILE-.55)

func highlight_basement(floor_index: int, column: int):
	basement_cell = Vector2i(column,floor_index)
	var plan = house.substructure
	cursor.visible = plan.covers(-floor_index,column,column+1)
	if not cursor.visible: return
	var found: Dictionary = plan.facility_at(-floor_index,column)
	var first: int = found.get("column",column)
	var tiles: int = found.get("width",1)
	cursor.position = Vector3((first+tiles*.5)*Plan.TILE,floor_index*H+.21,4.06)
	cursor.scale.x = tiles*Plan.TILE-.24

func fit_tower(instant := false):
	camera_navigated.emit()
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var west: int = house.layout.left[0]
	var east: int = house.layout.right[0]
	var depth := subgrade.deepest()
	for d in range(1,depth+1):
		west = mini(west,house.substructure.left[d])
		east = maxi(east,house.substructure.right[d])
	var width: float = (east-west)*Plan.TILE
	if width == 0: width = 54.0
	goal_span = maxf((width+4.5) / maxf(0.55,aspect*0.73),(house.floors_built+depth)*H*1.24+5)
	goal_focus = Vector2((west+east)*Plan.TILE*.5,-depth*H+(house.floors_built+depth)*H*.48)
	if not house.layout.street_ready(house): goal_focus.y = minf(H+5.0,goal_span*.20)
	if instant:
		span = goal_span
		focus = goal_focus
		framed = true
		apply_camera()

func focus_bay():
	camera_navigated.emit()
	goal_span = 13.0
	var floor_id := basement_cell.y if basement_cell.y < 0 else Plan.floor_of(picked)
	goal_focus = Vector2(cursor.position.x,(floor_id+0.5)*H)

func apply_camera():
	var aspect := get_viewport().get_visible_rect().size.aspect()
	camera.size = span
	var center := Vector3(focus.x+span*aspect*view_bias,focus.y,0)
	camera.position = center+Vector3(0.105,0.105,1.0).normalized()*(span+35)
	camera.look_at(center)
	lighting.fit_lights(focus.y,house.floors_built,span,aspect,focus.x,house.layout)
	update_visible_geometry()
	bank_labels.queue_redraw()

func camera_step(delta: float):
	goal_focus.x = clampf(goal_focus.x,Plan.WEST*Plan.TILE,Plan.EAST*Plan.TILE)
	goal_focus.y = clampf(goal_focus.y,-house.substructure.DEPTHS*H-2,house.floors_built*H+6)
	var k := 1.0-exp(-15.0*delta)
	if focus.distance_squared_to(goal_focus) > 0.000001 or absf(span-goal_span) > 0.0001:
		focus = focus.lerp(goal_focus,k)
		span = lerpf(span,goal_span,k)
		apply_camera()

func plane_point(point: Vector2) -> Vector3:
	var ray := camera.project_ray_origin(point)
	var direction := camera.project_ray_normal(point)
	return ray+direction*((4.06-ray.z)/direction.z)

func zoom_at(point: Vector2, factor: float):
	camera_navigated.emit()
	var before := plane_point(point)
	var new_span := clampf(goal_span*factor,7.5,maxf((Plan.EAST-Plan.WEST)*Plan.TILE,house.floors_built*H*1.42+12))
	var plane_axis := camera.global_basis.z*(4.06/camera.global_basis.z.z)
	var offset := Vector2(before.x-plane_axis.x,before.y-plane_axis.y)-focus
	goal_focus += offset*((goal_span-new_span)/span)
	goal_span = new_span

func pan_pixels(from: Vector2, to: Vector2):
	camera_navigated.emit()
	var difference := plane_point(from)-plane_point(to)
	goal_focus += Vector2(difference.x,difference.y)

func pick_unit(point: Vector2) -> int:
	var cell := grid_cell(point)
	return house.layout.select_at(house,cell.y,cell.x) if cell.y >= 0 and cell.y < house.floors_built else -1

func grid_cell(point: Vector2) -> Vector2i:
	var hit := plane_point(point)
	return Vector2i(floori(hit.x/Plan.TILE),floori(hit.y/H))

func carried_item(trip: Array) -> int:
	if trip[0]==house.civic.person: return Actors.FIELD_FOLIO
	if house.maintenance.by_person.has(trip[0]): return Actors.TOOL_CASE
	if span>38.0: return Actors.EMPTY_HANDS
	var person: int = trip[0]
	if house.crew_by_person.has(person): return Actors.CLEANING_CADDY
	if house.rooms[trip[1]]=="Shop": return Actors.SHOPPING_BAG
	if (trip[1]==0 or trip[2]==0) and person < house.home.size():
		match house.rooms[house.home[person]]:
			"Hotel": return Actors.SUITCASE
			"Office": return Actors.FOLIO if person%3!=0 else Actors.EMPTY_HANDS
	return Actors.EMPTY_HANDS

func actor(id: int, action: int, pos: Vector3, yaw: float, can_pick:=true, carry:=Actors.EMPTY_HANDS):
	if actor_count >= people.multimesh.instance_count: return
	if actor_count==people.multimesh.instance_count-1 and watched_person>=0 and id!=watched_person and not visible_people.has(watched_person): return
	var height := 0.89+(id*13%11)*0.017
	var basis := Basis(Vector3.UP,yaw).scaled(Vector3(1,height,1))
	var transform := Transform3D(basis,pos)
	var coat: Color = Actors.SERVICE_COAT if carry==Actors.TOOL_CASE or action==Actors.REPAIR else SHIRTS[id%SHIRTS.size()]
	if carry==Actors.FIELD_FOLIO: coat = Actors.INSPECTOR_COAT
	var pose := actors.pose_color(id,action,coat,carry)
	people.multimesh.set_instance_transform(actor_count,transform)
	people.multimesh.set_instance_custom_data(actor_count,pose)
	if carry!=Actors.EMPTY_HANDS:
		belongings.multimesh.set_instance_transform(carried_count,transform)
		belongings.multimesh.set_instance_custom_data(carried_count,pose)
		carried_count += 1
	if action==Actors.REPAIR:
		repair_tools.multimesh.set_instance_transform(repair_tool_count,transform)
		repair_tools.multimesh.set_instance_custom_data(repair_tool_count,pose)
		repair_tool_count += 1
	if can_pick:
		var seated := action in [Actors.DESK,Actors.DINE,Actors.CONCERT,Actors.REPAIR]
		var center := .68 if seated else .86
		visible_people[id] = pos+Vector3.UP*(.27 if action==Actors.SLEEP else center*height)
		person_axes[id] = basis.z*.72 if action==Actors.SLEEP else Vector3.UP*(.52 if seated else .61)*height
		if id==watched_person: watched_foot = pos
	actor_count += 1

func person_at(point: Vector2) -> int:
	if house.phase < 0:
		return -1
	var threshold := clampf(.31*get_viewport().get_visible_rect().size.y/span,4,25)
	var closest := -1
	var best := threshold*threshold
	for id: int in visible_people:
		var center: Vector3 = visible_people[id]
		var axis: Vector3 = person_axes[id]
		var start := camera.unproject_position(center-axis)
		var end := camera.unproject_position(center+axis)
		var closest_pixel := Geometry2D.get_closest_point_to_segment(point,start,end)
		var distance := closest_pixel.distance_squared_to(point)+.002*point.distance_squared_to((start+end)*.5)
		if distance < best:
			best = distance
			closest = id
	return closest

func traveler_target(person_id: int, alpha: float) -> Vector2:
	if not house.concourse.on_surface(person_id):
		var position_at_gate := concourse_target(person_id,alpha)
		if position_at_gate.is_finite(): return position_at_gate
	if visible_people.has(person_id):
		var body: Vector3 = visible_people[person_id]
		return Vector2(body.x,body.y)
	# Acquire the right floor before its paged interior has drawn the tracked actor.
	var unit: int = house.current_unit[person_id]
	var id: int = house.tenant_query.active_trip(house,person_id)
	if id >= 0:
		var state: int = sim.state[id]
		var origin: int = sim.ride_from[id]
		var dest: int = sim.destination[id]
		if state == sim.RIDING:
			for car in sim.cars:
				if id in car.riders:
					return Vector2(car_x(car),(lerpf(car.previous_floor,car.floor_index,alpha)+.4)*H)
		elif state == sim.QUEUED or state == sim.WALK_IN:
			var bank: int = sim.bank_for[id]
			var x: float = landing_x(bank) if bank >= 0 else house.layout.center(house.trips[id][1])
			return Vector2(x,(origin+.4)*H)
		elif state == sim.STAIRS or state == sim.ESCALATOR:
			var seconds: float = 7.0*absi(dest-origin) if state == sim.STAIRS else sim.escalator_seconds(origin,dest)
			var progress := clampf((sim.now-sim.state_since[id]+alpha)/maxf(1,seconds),0,1)
			var level := lerpf(origin,dest,progress)
			var lower := clampi(floori(level),0,house.floors_built-1)
			var x: float = house.layout.stair_x(lower) if state == sim.STAIRS else house.layout.escalator_x(lower)
			return Vector2(x,(level+.4)*H)
		elif state in [sim.WALK_OUT,sim.DONE]:
			unit = house.trips[id][2]
	return Vector2(house.layout.center(unit),(Plan.floor_of(unit)+.4)*H)

func concourse_target(person_id: int, _alpha: float) -> Vector2:
	var row: Dictionary = house.concourse.person(house,person_id)
	if row.is_empty() or house.concourse.on_surface(person_id): return Vector2(INF,INF)
	var foot := concourse_foot(row)
	return Vector2(foot.x,foot.y+.82)

func concourse_foot(row: Dictionary) -> Vector3:
	var floor_position: float = row.floor
	var column: float = row.column
	var x := (column+.5)*Plan.TILE
	var step := fposmod(floor_position,1.0)
	if step > .01 and step < .99:
		var direction := 1.0 if -floori(floor_position)%2 else -1.0
		x += direction*(step-.5)*3.75*smoothstep(0,.12,step)*(1.0-smoothstep(.88,1,step))
	return Vector3(x,floor_position*H+.27,1.42+(int(row.person)%4)*.33)

func draw_concourse_people():
	for row: Dictionary in house.concourse.underground_people(house):
		var person: int = row.person
		var level: float = row.floor
		var foot := concourse_foot(row)
		var moving: bool = row.state in ["inbound","outbound"]
		var action := Actors.IDLE
		if moving: action = Actors.CLIMB if absf(level-roundf(level))>.05 else Actors.WALK
		var face := -1.2 if row.state=="outbound" else 1.2
		actor(person,action,foot,face,true,Actors.FOLIO if person%3==0 else Actors.EMPTY_HANDS)

func approach_mode(id: int) -> int:
	var planned: int = sim.approach_mode(id)
	if planned >= 0: return planned
	var start: int = sim.ride_from[id]
	var finish: int = sim.destination[id]
	var distance := absi(finish-start)
	if distance==0 or start!=sim.origin[id] or sim.access[id]==sim.STEP_FREE_ROUTE:
		return sim.RIDING
	if distance<=sim.MAX_ESCALATOR_FLOORS and sim.access[id]==sim.PUBLIC_ROUTE and sim.spec.has("escalator_links") and sim.connected_links(house.transport.escalator_links,start,finish):
		return sim.ESCALATOR
	var near_enough: bool = distance<=2 or (distance<=4 and sim.express_bank<0 and not (house.stops[start] and house.stops[finish]))
	return sim.STAIRS if near_enough and sim.connected_links(house.stairs,start,finish) else sim.RIDING

func landing_x(bank: int) -> float:
	var x: float = sim.bank_x(bank)
	return x-.85+.51*(house.cars-1) if bank==0 else x

func physical_car(car) -> bool:
	return car.bank!=0 or house.layout.lift_installed

func car_x(car) -> float:
	var center: float = sim.bank_x(car.bank)
	if car.is_express: return center
	var extra: int = sim.extra_index(car.bank)
	if extra < 0: return center-.91+car.slot*1.03
	var fleet: int = house.transport.extra_banks[extra].cars
	return center+(car.slot-(fleet-1)*.5)*1.13

func bank_ink(bank: int) -> Color:
	var extra: int = sim.extra_index(bank)
	if extra >= 0: return lot_color(house.transport.extra_banks[extra].column)
	return EXPRESS_INK if bank == sim.express_bank else BRASS

func reserve_instances(mesh: MultiMesh, required: int):
	if mesh.instance_count < required:
		mesh.instance_count = required
		mesh.visible_instance_count = 0

func redraw_traffic(alpha := 1.0, motion_time := 0.0):
	if not worksite_groups.is_empty() and house.opening_tomorrow.is_empty():
		# Only cached detail slices that contained fitting-out rooms change at dawn.
		for group: Dictionary in worksite_groups.values():
			if is_instance_valid(group.detail):
				group.detail.hide()
				group.detail.queue_free()
				group.detail = null
		worksite_groups.clear()
		update_visible_geometry()
	subgrade.update(2.0*clampf(alpha,0,.999) if house.phase>=0 else 0.0)
	sky_art.update_clock(lighting.last_minute,lighting.night)
	interior_art.set_motion(motion_time,lighting.last_minute)
	if sim != house.sim: bank_labels.queue_redraw()
	sim = house.sim
	actor_count = 0
	carried_count = 0
	repair_tool_count = 0
	visible_people.clear()
	person_axes.clear()
	actors.material.set_shader_parameter("motion_time",motion_time)
	var clock_ticks: float = (house.clock_minute-house.DAWN)*.5+alpha
	var stride := maxi(1,ceili(house.floors_built/12.0))
	escalator_finish.set_shader_parameter("travel_time",fposmod(clock_ticks*stride*.25,1.0))
	if not house.cohort_started: alpha = 1.0
	reserve_instances(car_mesh.multimesh,sim.cars.size()*4)
	bank_labels.visible = not light_detail
	if not light_detail:
		draw_skyline_traffic(alpha)
		return
	reserve_instances(doors.multimesh,2*sim.cars.size()*(visible_high-visible_low+1))
	markers.multimesh.visible_instance_count = 0
	var located: PackedInt32Array = house.current_unit.duplicate()
	if house.cohort_started and house.phase >= 0:
		for id in house.trips.size():
			var leg: Array = house.trips[id]
			if sim.state[id] == sim.DONE: located[leg[0]] = leg[2]
			elif sim.state[id] not in [sim.SCHEDULED,sim.UNREACHABLE]: located[leg[0]] = -1
	for f in range(visible_low,visible_high+1):
		var queue_ranks := {}
		for id: int in sim.floor_people[f]:
			if actor_count == people.multimesh.instance_count or id >= house.trips.size():
				break
			var trip: Array = house.trips[id]
			if not house.concourse.on_surface(trip[0]): continue
			var state: int = sim.state[id]
			var unit: int = trip[2] if state == sim.WALK_OUT else trip[1]
			var room_x: float = house.layout.center(unit) + (id%7-3)*0.49
			var room_z := 1.3+(id%5)*.36
			if house.maintenance.by_person.has(trip[0]):
				var spot := technician_spot(trip[0],unit,state==sim.WALK_OUT and unit!=0)
				room_x = spot.x
				room_z = spot.z
			elif trip[0]==house.civic.person:
				var spot := inspector_spot(unit)
				room_x = spot.x
				room_z = spot.z
			var bank: int = sim.bank_for[id]
			var boarding_x := landing_x(bank) if bank >= 0 else room_x
			if sim.origin[id] == sim.destination[id]:
				boarding_x = (house.layout.center(trip[1])+house.layout.center(trip[2]))*.5
			var changing: bool = state==sim.WALK_IN and sim.transfer_from_bank[id]>=0
			if changing: room_x = landing_x(sim.transfer_from_bank[id])
			var x := 0.0
			var z := room_z
			var landing_z := -.30
			var mode: int = sim.arrival_mode[id] if state==sim.WALK_OUT else (approach_mode(id) if state==sim.WALK_IN else state)
			match mode:
				sim.ESCALATOR:
					var other_floor: int = sim.ride_from[id] if state==sim.WALK_OUT else sim.destination[id]
					var link := maxi(0,f-1) if other_floor < f else f
					boarding_x = house.layout.escalator_x(link)+(-.5 if f%2==0 else .5)*ESCALATOR_RUN
					landing_z = 1.85 if sim.destination[id]>sim.ride_from[id] else 2.76
				sim.STAIRS:
					var other_floor: int = sim.ride_from[id] if state==sim.WALK_OUT else sim.destination[id]
					var link := maxi(0,f-1) if other_floor < f else f
					boarding_x = house.layout.stair_x(link)+(-1.62 if f%2==0 else 1.62)
					landing_z = 2.61
				sim.RIDING:
					if state==sim.WALK_OUT: landing_z = -1.6
			if state == sim.QUEUED:
				var rank_no: int = queue_ranks.get(bank,0)
				queue_ranks[bank] = rank_no+1
				if rank_no >= 40 and trip[0] != watched_person: continue
				x = boarding_x + (rank_no%5-2)*.55
				z = -.30 + mini(8,rank_no/5)*.48
			else:
				var seconds: int = sim.exit_walk_length[id] if state == sim.WALK_OUT else sim.walk_length[id]
				if changing: seconds = sim.crossing_seconds(id)
				var t := clampf((sim.now-sim.state_since[id]+alpha)/maxi(1,seconds),0,1)
				x = lerpf(room_x,boarding_x,1.0-t if state == sim.WALK_OUT else t)
				z = lerpf(z,landing_z,1.0-t if state==sim.WALK_OUT else t)
				if changing: z = lerpf(-1.60,landing_z,t)+1.6*sin(PI*t)
			var y: float = f*H+0.16
			var face := (1.15 if room_x < boarding_x else -1.15) * (-1.0 if state == sim.WALK_OUT else 1.0)
			if state == sim.STAIRS:
				var progress := clampf((sim.now-sim.state_since[id]+alpha)/(7*absi(sim.destination[id]-f)),0,1)
				var location := lerpf(f,sim.destination[id],progress)
				var lower := mini(floori(location),maxi(f,sim.destination[id])-1)
				var local := clampf(location-lower,0,1)
				var forward := lower%2==0
				x = house.layout.stair_x(lower)-1.62+3.24*(local if forward else 1.0-local)
				y = location*H+0.26
				z = 2.61
				face = 1.35 if forward == (sim.destination[id]>f) else -1.35
			var action := Actors.QUEUE if state == sim.QUEUED else (Actors.CLIMB if state == sim.STAIRS else Actors.WALK)
			if state==sim.QUEUED:
				face = PI-clampf((boarding_x-x)*.58+(id%5-2)*.10,-.85,.85)
			if state==sim.ESCALATOR:
				var origin: int = sim.ride_from[id]
				var dest: int = sim.destination[id]
				var elapsed: float = sim.now-sim.state_since[id]+alpha
				var progress := clampf((elapsed-2.0)/(sim.escalator_seconds(origin,dest)-2.0),0,1)
				var level := lerpf(origin,dest,progress)
				var floor_below := mini(floori(level),maxi(origin,dest)-1)
				var part := clampf(level-floor_below,0,1)
				var going_up := dest>origin
				var left_to_right := floor_below%2==0
				x = house.layout.escalator_x(floor_below)+((part if left_to_right else 1.0-part)-.5)*ESCALATOR_RUN
				y = level*H+.28
				z = 1.85 if going_up else 2.76
				face = 1.46 if left_to_right==going_up else -1.46
				action = Actors.IDLE
			actor(int(trip[0]),action,Vector3(x,y,z),face,true,carried_item(trip))
	var hall_seats := visible_hall_seats()
	var seated := PackedInt32Array()
	seated.resize(house.rooms.size())
	if house.phase < 0:
		located.clear()
		for f in range(visible_low,visible_high+1):
			for unit: int in house.layout.units_on(f):
				if house.rooms[unit] in ["Apartment","Hotel","Condo"]:
					for p in house.occupancy[unit]: located.append(unit)
	var watched_unit := located[watched_person] if house.phase>=0 and watched_person>=0 and watched_person<located.size() else -1
	for p in located.size():
		if house.phase >= 0 and not house.concourse.on_surface(p): continue
		var unit := located[p]
		if unit>=0 and house.phase>=0 and p==house.civic.person:
			var level := Plan.floor_of(unit)
			if level>=visible_low and level<=visible_high and (unit!=0 or p==watched_person):
				var checking: bool = unit!=0 and house.civic.live.get("stage","")=="onsite"
				actor(p,Actors.REVIEW if checking else Actors.IDLE,inspector_spot(unit),-.30,true,Actors.FIELD_FOLIO)
			continue
		if unit>=0 and house.phase>=0 and house.maintenance.by_person.has(p):
			var level := Plan.floor_of(unit)
			if level>=visible_low and level<=visible_high: draw_technician(p,unit)
			continue
		if unit < 0 or (unit==0 and p!=watched_person) or Plan.floor_of(unit)<visible_low or Plan.floor_of(unit)>visible_high: continue
		var kind: String = house.rooms[unit]
		var sleeping: bool = kind in ["Apartment","Hotel","Condo"] and (house.clock_minute>=1260 or house.clock_minute<=390)
		var cleaning := false
		if house.phase >= 0 and house.get("crew_by_person") != null and house.crew_by_person.has(p):
			cleaning = house.operations.is_cleaning_staff(house.crew_by_person[p])
			if not cleaning: sleeping = false
		if kind == "Music Hall" and not cleaning:
			if hall_seats.has(p) and house.venues.destinations[p] == unit:
				var chair := hall_seat_position(hall_seats[p])
				var scale_x := minf(1.5,house.layout.width(unit)*.25)
				var on_stage: bool = house.venues.stage_cue(house,unit) >= 0
				var feet := Vector3(house.layout.center(unit)+chair.x*scale_x,Plan.floor_of(unit)*H+chair.y+.15,chair.z)
				if on_stage: feet.y += .18
				var facing := PI+clampf(chair.x*.07,-.4,.4)
				actor(p,Actors.CONCERT if on_stage else Actors.IDLE,feet,facing)
			continue
		var limit := 3 if sleeping else (5 if kind=="Office" else 6)
		var reserve_last := unit==watched_unit and p<watched_person
		if not cleaning and seated[unit]>=limit-int(reserve_last): continue
		var seat := seated[unit]
		seated[unit] += 1
		var center_x: float = house.layout.center(unit)
		var x: float = center_x + (seat%3-1)*4.8
		var y := Plan.floor_of(unit)*H+0.15
		var z := 0.48
		var facing := 0.40 if seat%2==0 else -0.55
		var activity := Actors.IDLE
		if cleaning:
			activity = Actors.CLEAN
			x = center_x+2.0
			z = 0.70
			facing = -0.96
		elif sleeping:
			activity = Actors.SLEEP
			y += 0.90
			z = -0.86
			facing = PI
		elif kind=="Office" and seat < 3:
			activity = Actors.DESK
			y += 0.21
			facing = PI + (0.1 if seat%2==0 else -0.15)
		elif kind=="Café":
			activity = Actors.DINE
			var side := -1 if seat<3 else 1
			x += side*1.36
			z = -.53
			y += .23
			facing = -side*PI/2
		elif kind=="Shop":
			activity = Actors.BROWSE
			z = .60+(seat/3)*.6
			x += (seat/3)*1.32
			facing = 2.65 if seat%2==0 else -2.55
		else:
			x = center_x+(seat-3.5)*2.42 if seat>=3 else x+1.55
			z = 1.53 if seat%2==0 else 0.82
		x = center_x+(x-center_x)*minf(1.5,house.layout.width(unit)*.25)
		actor(p,activity,Vector3(x,y,z),facing)
	if house.phase==4 and house.clock_minute<1320:
		for unit: int in house.venues.records:
			if Plan.floor_of(unit)<visible_low or Plan.floor_of(unit)>visible_high or house.rooms[unit]!="Music Hall": continue
			if house.venues.records[unit].admitted>0:
				var stage_x: float = house.layout.center(unit)
				actor(21000+unit,Actors.PERFORM,Vector3(stage_x+.36,Plan.floor_of(unit)*H+.52,-1.40),.17,false)
	var n_doors := 0
	var n_car_parts := 0
	for car in sim.cars:
		var express: bool = car.is_express
		if not physical_car(car): continue
		var car_y := lerpf(car.previous_floor,car.floor_index,alpha)*H
		var cabin_x := car_x(car)
		var active: bool = sim.bank_active(car.bank)
		var ink := bank_ink(car.bank)
		if not active: ink = ink.darkened(.52)
		var center := Vector3(cabin_x,car_y,-2.05)
		for part in 4:
			var pos := center+Vector3(0,1.40,-.34)
			var size := Vector3(1.06,2.66,.15)
			var color := DARK
			match part:
				1:
					pos=center+Vector3(0,.22,0); size=Vector3(1.13,.15,1.14); color=ink
				2:
					pos=center+Vector3(0,2.61,0); size=Vector3(1.14,.14,1.16); color=ink
				3:
					pos=center+Vector3(-.47,1.37,-.12); size=Vector3(.095,2.42,.75); color=ink
			car_mesh.multimesh.set_instance_transform(n_car_parts,Transform3D(Basis.from_scale(size),pos))
			car_mesh.multimesh.set_instance_color(n_car_parts,color.srgb_to_linear() if linear_palette else color)
			n_car_parts+=1
		var tracked_rider := -1
		if watched_person>=0 and car.riders.size()>6:
			for passenger: int in car.riders:
				if house.trips[passenger][0]==watched_person: tracked_rider=passenger
		for rider in mini(6,car.riders.size()):
			var id: int = car.riders[rider]
			if rider==5 and tracked_rider>=0 and car.riders.find(tracked_rider)>=6: id = tracked_rider
			if car_y<visible_low*H-H or car_y>(visible_high+1)*H: break
			var boarded := clampf((sim.now-sim.state_since[id]+alpha)/1.3,0,1)
			var inside := Vector3(cabin_x+(rider%2-0.5)*0.42,car_y+0.27,-1.60-(rider/2)*0.26)
			var entrance := Vector3(cabin_x+(rider%3-1)*.39,car_y+0.19,0.87+(rider/3)*.37)
			var trip: Array = house.trips[id]
			if not house.concourse.on_surface(trip[0]): continue
			actor(int(trip[0]),Actors.IDLE if boarded>=1 else Actors.WALK,entrance.lerp(inside,boarded),0 if boarded>=1 else PI,true,carried_item(trip))
		for f in range(visible_low,visible_high+1):
			if not sim.bank_serves(car.bank,f): continue
			var door_open := 0.0
			if active and car.floor_index == f and car.previous_floor == f:
				var remaining: float = car.ready_at-sim.now-alpha
				if remaining > 0:
					door_open = clampf(minf(sim.door_seconds-remaining,remaining)*1.85,0,1)
			for side in [-1,1]:
				var dx: float = cabin_x + side*(0.32+door_open*0.41)
				doors.multimesh.set_instance_transform(n_doors,Transform3D(Basis.from_scale(Vector3(.40,2.53,.12)),Vector3(dx,f*H+1.4,-1.17)))
				var color := Color("#478f8b") if express else (Color("#526b70") if f!=car.floor_index else ink.darkened(.15))
				if not active: color = Color("#39474e")
				doors.multimesh.set_instance_color(n_doors,color.srgb_to_linear() if linear_palette else color)
				n_doors += 1
	doors.multimesh.visible_instance_count = n_doors
	if subgrade.deepest() > 0 and focus.y-span*.58 < 0: draw_concourse_people()
	people.multimesh.visible_instance_count = actor_count
	belongings.multimesh.visible_instance_count = carried_count
	repair_tools.multimesh.visible_instance_count = repair_tool_count
	car_mesh.multimesh.visible_instance_count = n_car_parts
	person_ring.visible = house.phase >= 0 and visible_people.has(watched_person)
	if person_ring.visible:
		person_ring.position = watched_foot+Vector3.UP*.06

func inspector_spot(unit: int) -> Vector3:
	var offset := minf(1.45,house.layout.width(unit)*Plan.TILE*.18)
	return Vector3(house.layout.center(unit)+offset,Plan.floor_of(unit)*H+.16,1.48 if unit==0 else 2.18)

func technician_spot(person: int, unit: int, at_cabinet: bool) -> Vector3:
	if unit==0:
		return Vector3(house.layout.center(0)+.58*(person%4-1.5),.16,1.48)
	var cabinet := ServiceEquipment.anchor_for(house,unit)
	return cabinet+(Vector3(.43,.17,1.17) if at_cabinet else Vector3(-.23,.16,2.20))

func draw_technician(person: int, unit: int):
	var active: bool = unit!=0 and house.maintenance.state(unit)=="working"
	var at_cabinet: bool = active or (unit!=0 and not house.maintenance.completed_at.has(unit))
	var spot := technician_spot(person,unit,at_cabinet)
	if active: actor(person,Actors.REPAIR,spot,-2.54)
	else: actor(person,Actors.IDLE,spot,.54,true,Actors.TOOL_CASE)

func draw_skyline_traffic(alpha: float):
	people.multimesh.visible_instance_count = 0
	belongings.multimesh.visible_instance_count = 0
	repair_tools.multimesh.visible_instance_count = 0
	doors.multimesh.visible_instance_count = 0
	person_ring.hide()
	reserve_instances(markers.multimesh,2*sim.open_queues.size()*(visible_high-visible_low+1))
	var n := 0
	for bank in sim.open_queues.size():
		for key: int in sim.open_queues[bank]:
			var f: int = (key/2)%sim.floors
			if f < visible_low or f > visible_high: continue
			var queue = sim.queues[key]
			var waiting: int = queue.ids.size()-queue.head
			if waiting==0: continue
			var width := clampf(1.0+log(1.0+waiting)*1.2,1.5,7.5)
			var up := key%2==1
			var x := landing_x(bank)+(.56+width*.5)*(1 if up else -1)
			var pos := Vector3(x,f*H+(2.40 if up else .95),4.22)
			markers.multimesh.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(width,.95,.35)),pos))
			var ink := Color("#f3b568") if waiting < 30 else Color("#e07b5c")
			markers.multimesh.set_instance_color(n,ink.srgb_to_linear() if linear_palette else ink)
			n+=1
	markers.multimesh.visible_instance_count = n
	var car_count := 0
	for car in sim.cars:
		if not physical_car(car): continue
		var level := lerpf(car.previous_floor,car.floor_index,alpha)
		if level<visible_low-1 or level>visible_high+1: continue
		var cabin := Transform3D(Basis.from_scale(Vector3(1.10,2.6,.41)),Vector3(car_x(car),level*H+1.5,4.35))
		car_mesh.multimesh.set_instance_transform(car_count,cabin)
		var ink := bank_ink(car.bank).lightened(.40) if sim.bank_active(car.bank) else Color("#697678")
		car_mesh.multimesh.set_instance_color(car_count,ink.srgb_to_linear() if linear_palette else ink)
		car_count+=1
	car_mesh.multimesh.visible_instance_count = car_count

func draw_bank_labels():
	if light_detail or not is_instance_valid(camera): return
	var canvas := get_viewport().get_visible_rect().size
	var rows: Array[Dictionary] = []
	var font := ThemeDB.fallback_font
	var widest := 0.0
	var rightmost := 0.0
	for car in sim.cars:
		if car.slot != 0 or not physical_car(car): continue
		var bottom: int = car.home_floor
		var top: int = car.top_floor
		if car.bank == 0: top = house.layout.lift_top
		if top < visible_low or bottom > visible_high: continue
		var level := mini(top,visible_high)
		var point := camera.unproject_position(Vector3(sim.bank_x(car.bank),(level+.75)*H,3.25))
		if point.x < 0 or point.x > canvas.x*.77: continue
		point.y = clampf(point.y,canvas.y*.14,canvas.y*.90)
		var floors := "F%d–%d" % [bottom+1,top+1] if bottom!=top else "F%d" % (bottom+1)
		var caption := "%s   %s" % [sim.bank_name(car.bank),floors]
		if sim.bank_staff_only(car.bank): caption += "   Staff only"
		if not sim.bank_active(car.bank): caption += "   Off shift"
		var width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+18
		widest = maxf(widest,width)
		var edge: float = house.layout.right[level]*Plan.TILE
		rightmost = maxf(rightmost,camera.unproject_position(Vector3(edge,(level+.75)*H,3.25)).x)
		rows.append({"point":point,"ink":bank_ink(car.bank),"label":caption,"width":width})
	rows.sort_custom(func(a,b): return a.point.y < b.point.y)
	var label_x := clampf(rightmost+20,canvas.x*.42,canvas.x*.78-widest)
	var last_y := canvas.y*.14-26
	for i in rows.size():
		var row := rows[i]
		var y := clampf(row.point.y,last_y+26,canvas.y*.90-26*(rows.size()-1-i))
		last_y = y
		var lead := Vector2(label_x,y)
		bank_labels.draw_line(row.point,lead,Color(row.ink,.82),1.3,true)
		bank_labels.draw_circle(row.point,2.4,row.ink)
		bank_labels.draw_rect(Rect2(lead-Vector2(0,12),Vector2(row.width,24)),Color("#17272df5"))
		bank_labels.draw_rect(Rect2(lead-Vector2(0,12),Vector2(3,24)),row.ink)
		bank_labels.draw_string(font,lead+Vector2(10,5),row.label,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("#f1f1e8"))
