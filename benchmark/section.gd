extends Node3D
## The cutaway uses original modular geometry, batched in ten-floor groups.
const H := 3.8
const GROUP := 10
const VIEWS := ["Lobby", "Room", "Skyline"]
const SHIRTS := [Color("#e8ac66"), Color("#cf6954"), Color("#56b2ad"), Color("#a2b6c6"), Color("#d6caa0"), Color("#8496bd")]
const WALLS := [Color("#779197"), Color("#a68776"), Color("#91967b"), Color("#8e9ba7")]
const DARK := Color("#304855")
const STEEL := Color("#69868c")
const BRASS := Color("#ce9855")
const LIGHT := Color("#ffdc9d")
const TILE := Color("#e1cdb0")

var sim
var camera := Camera3D.new()
var backdrop := QuadMesh.new()
var surface := StandardMaterial3D.new()
var cube := BoxMesh.new()
var groups: Array[Dictionary] = []
var signs: Array[Label3D] = []
var stair_geometry: MultiMeshInstance3D
var closed_sign: Label3D
var people := MultiMeshInstance3D.new()
var car_mesh := MultiMeshInstance3D.new()
var markers: MultiMeshInstance3D
var selected_band: MeshInstance3D
var sun: DirectionalLight3D
var selection := 0
var view_name := "Lobby"
var span := 37.0
var focus := Vector2(-6.0, 9.0)
var drawn_people := 0
var aggregate_floors := 0
var visible_low := 0
var visible_high := 0
var light_detail := true

func half_width(f: int) -> float:
	return 50.0 - 3.5 * floorf(float(f) / 44.0)

func shaft_x(bank: int) -> float:
	return -15.3 + 3.4 * bank if bank < sim.districts else -19.1

func box(parts: Array, x: float, y: float, z: float, w: float, h: float, d: float, color: Color):
	parts.append([Transform3D(Basis.from_scale(Vector3(w, h, d)), Vector3(x, y, z)), color])

func batch(parts: Array, parent: Node) -> MultiMeshInstance3D:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.mesh = cube
	mesh.instance_count = parts.size()
	for i in parts.size():
		mesh.set_instance_transform(i, parts[i][0])
		mesh.set_instance_color(i, parts[i][1])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mesh
	parent.add_child(node)
	return node

func build(model):
	sim = model
	sun = DirectionalLight3D.new()
	markers = MultiMeshInstance3D.new()
	selected_band = MeshInstance3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.roughness = 0.9
	cube.material = surface
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#748697")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d0dce4")
	environment.ambient_light_energy = 0.95
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun.rotation_degrees = Vector3(-48, -27, 0)
	sun.light_color = Color("#ffe2bb")
	sun.light_energy = 0.76
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 120
	add_child(sun)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 4000
	camera.current = true
	var sky_shader := Shader.new()
	sky_shader.code = "shader_type spatial;
		render_mode unshaded, fog_disabled;
		void fragment() {
			float rise = smoothstep(0.03, 0.94, 1.0 - UV.y);
			ALBEDO = mix(vec3(0.68, 0.62, 0.58), vec3(0.12, 0.24, 0.34), rise);
		}"
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = sky_shader
	backdrop.material = atmosphere
	var sky_plane := MeshInstance3D.new()
	sky_plane.mesh = backdrop
	sky_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(sky_plane)
	sky_plane.position.z = -3500
	build_city()
	for start in range(0, sim.floors, GROUP):
		var shell: Array = []
		var interiors: Array = []
		var windows: Array = []
		for f in range(start, mini(start + GROUP, sim.floors)):
			add_floor(f, shell, interiors, windows)
		groups.append({"start": start, "shell": batch(shell, self), "inside": batch(interiors, self), "far": batch(windows, self)})
	var crown: Array = []
	var roof: float = sim.floors * H
	box(crown, 0, roof, 0, 2 * half_width(sim.floors - 1) + 1, 1, 10, STEEL)
	box(crown, 0, roof + 3, -1, 40, 5.5, 6.5, DARK)
	box(crown, 0, roof + 6.2, -1, 41, 0.65, 7, BRASS)
	for x in [-12.0, 12.0]:
		box(crown, x, roof + 16, -1, 0.8, 23, 0.8, STEEL)
		box(crown, x, roof + 28, -1, 1.2, 1.1, 1.2, LIGHT)
	batch(crown, self)
	add_wayfinding()
	prepare_dynamic(people, make_person(), 1150, true)
	prepare_dynamic(car_mesh, cube, 70, false)
	prepare_dynamic(markers, cube, sim.floors, false)
	var band := BoxMesh.new()
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#83e9cb")
	band.material = ink
	selected_band.mesh = band
	selected_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(selected_band)
	preset("Lobby")

func add_floor(f: int, shell: Array, detail: Array, far: Array):
	var y := f * H
	var w := half_width(f)
	var accent: Color = WALLS[(f / 4) % WALLS.size()]
	box(shell, 0, y - 0.12, 0, w * 2 + 0.7, 0.3, 9.3, DARK)
	box(shell, 0, y + 0.07, 0.05, w * 2, 0.16, 9, TILE)
	box(shell, 0, y + 1.85, -4.35, w * 2, 3.55, 0.32, accent.darkened(0.24))
	for side in [-1, 1]:
		box(shell, side * w, y + 1.8, -0.1, 0.44, H, 8.8, STEEL)
	box(shell, 0, y - 0.14, 4.57, w * 2 + 1.0, 0.13, 0.25, BRASS if f % 11 == 0 else STEEL)
	for i in 8:
		var cell := w * 0.25
		var x := -w + (i + 0.5) * cell
		var lit := (i * 17 + f * 11) % 13
		var tint := accent.lerp(LIGHT, 0.42) if lit > 3 else DARK
		box(far, x, y + 1.75, 2.4, cell - 0.9, 2.55, 0.32, tint)
		box(far, x - cell * 0.46, y + 1.8, 3.0, 0.45, 3.5, 1.6, STEEL)
		box(detail, x - cell * 0.5, y + 1.82, -1.85, 0.22, 3.55, 4.5, TILE)
		box(detail, x, y + 2.15, -4.03, cell - 1.1, 2.46, 0.22, tint)
		box(detail, x, y + 3.38, -2.55, cell * 0.64, 0.11, 0.28, LIGHT)
		if absf(x) <= 17.0:
			continue
		for station in [-1, 1]:
			var sx: float = x + station * cell * 0.21
			var kind := (f / 4 + i) % 4
			match kind:
				0: # Desk, monitor, pedestal and upholstered chair.
					box(detail, sx, y + 0.95, -1.0, 2.45, 0.17, 1.35, TILE)
					box(detail, sx - 0.75, y + 0.5, -1.0, 0.55, 0.85, 0.95, STEEL)
					box(detail, sx, y + 1.37, -1.4, 0.94, 0.59, 0.14, DARK)
					box(detail, sx, y + 1.39, -1.32, 0.75, 0.37, 0.03, Color("#75aaa9"))
					box(detail, sx, y + 0.64, 0.13, 0.77, 0.17, 0.59, Color("#587f7d"))
					box(detail, sx, y + 0.91, 0.43, 0.76, 0.57, 0.14, Color("#587f7d"))
					box(detail, sx, y + 0.31, 0.13, 0.18, 0.54, 0.19, DARK)
					box(detail, sx, y + 0.11, 0.13, 0.65, 0.12, 0.42, DARK)
				1: # Hotel bed, headboard, linen and a bedside reading light.
					box(detail, sx, y + 0.46, -1.27, 2.14, 0.62, 3.44, accent)
					box(detail, sx, y + 0.83, -1.45, 2.1, 0.17, 2.25, TILE)
					box(detail, sx, y + 0.96, -2.53, 1.54, 0.23, 0.54, LIGHT)
					box(detail, sx, y + 1.04, -3.04, 2.25, 1.87, 0.2, BRASS)
				2: # Dining booth and central table.
					box(detail, sx, y + 0.64, -2.33, 2.4, 1.0, 0.86, accent.darkened(0.25))
					box(detail, sx, y + 1.0, -0.75, 1.83, 0.16, 1.12, BRASS)
					box(detail, sx, y + 0.52, -0.75, 0.28, 0.85, 0.36, DARK)
					box(detail, sx, y + 0.39, 0.15, 1.62, 0.59, 0.66, accent)
				3: # Shop display with tiers of merchandise.
					box(detail, sx, y + 1.03, -2.65, 2.23, 1.92, 0.66, DARK)
					for tier in 3:
						box(detail, sx, y + 0.48 + tier * 0.53, -2.18, 1.86, 0.24, 0.33, LIGHT if tier % 2 else BRASS)
		if i % 2 == 0:
			box(detail, x + cell * 0.36, y + 0.48, 1.7, 0.83, 0.78, 0.85, TILE)
			var px: float = x + cell * 0.36
			box(detail, px, y + 1.05, 1.7, 0.13, 0.65, 0.14, BRASS)
			box(detail, px - 0.18, y + 1.28, 1.7, 0.56, 0.46, 0.53, Color("#537958"))
			box(detail, px + 0.16, y + 1.48, 1.69, 0.52, 0.59, 0.52, Color("#739568"))
	for b in sim.districts:
		var x := shaft_x(b)
		box(detail, x, y + 1.68, -3.56, 2.88, 3.2, 0.48, DARK)
		for side in [-1, 1]:
			box(detail, x + side * 1.31, y + 1.68, -3.06, 0.09, 3.21, 0.19, BRASS)
		box(detail, x, y + 2.94, -3.22, 0.55, 0.13, 0.2, LIGHT)
		box(detail, x, y + 1.46, -3.27, 0.055, 2.64, 0.08, STEEL)
		box(detail, x + 1.06, y + 1.23, -3.22, 0.13, 0.29, 0.11, LIGHT)

func sign_text(title: String, pos: Vector3, text_height: float, color: Color) -> Label3D:
	var sign := Label3D.new()
	sign.text = title
	sign.font_size = 64
	sign.pixel_size = text_height / 64.0
	sign.outline_size = 0
	sign.modulate = color
	sign.position = pos
	sign.double_sided = false
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sign)
	signs.append(sign)
	return sign

func add_wayfinding():
	var trim: Array = []
	# Concourse fascia, service boards and the upper floor directories face the cutaway.
	box(trim, 0, -1.34, 7.62, 20, 1.82, 0.26, DARK)
	sign_text("M E T R O    /    C O N C O U R S E", Vector3(0, -1.28, 7.78), 0.78, LIGHT)
	for b in sim.districts:
		var lo: int = 2 + b * int(sim.spec.district_height)
		var hi := mini(sim.floors, lo + int(sim.spec.district_height) - 1)
		box(trim, shaft_x(b), 3.13, -2.9, 2.95, 0.59, 0.15, DARK)
		sign_text("%03d–%03d" % [lo, hi], Vector3(shaft_x(b), 3.12, -2.8), 0.31, LIGHT)
	for f in [0, 4, 8, 12, 16, 20]:
		var x := -27.7
		var y: float = f * H
		box(trim, x, y + 2.58, -3.43, 7.55, 1.10, 0.2, DARK)
		var title := "ARRIVALS" if f == 0 else "LEVEL  %03d" % (f + 1)
		sign_text(title, Vector3(x, y + 2.6, -3.30), 0.65, LIGHT)
		for slat in 5:
			box(trim, x + 4.3 + slat * 0.37, y + 1.82, -3.55, 0.16, 2.9, 0.28, BRASS)
	batch(trim, self)
	var steps: Array = []
	for flight in 2:
		for i in 13:
			var x := -24.9 + (i if flight == 0 else 12 - i) * 0.38
			box(steps, x, flight * H + (i + 1) * H / 13.0, 1.5, 0.42, 0.2, 1.3, BRASS)
	stair_geometry = batch(steps, self)
	closed_sign = sign_text("003   /   CLOSED", Vector3(-13, H * 2 + 2.5, 3.8), 0.75, LIGHT)

func build_city():
	var parts: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 44048
	var colors := [Color("#677784"), Color("#536e7a"), Color("#7e8486"), Color("#879296")]
	for layer in 3:
		for i in range(-14, 15):
			var x := i * 59.0 + rng.randf_range(-18, 18)
			var w := rng.randf_range(22, 55)
			var h := rng.randf_range(48, 280) + layer * 30.0
			var z := -83.0 - layer * 99.0 - rng.randf_range(0, 40)
			var c: Color = colors[rng.randi() % colors.size()].lightened(layer * 0.055)
			box(parts, x, h / 2.0 - 4, z, w, h, 26, c)
			box(parts, x + w * 0.08, h - 1, z - 1.0, w * 0.75, 12, 23, c)
			for strip in range(1, int(h / 12)):
				box(parts, x, strip * 12, z + 13.2, w * 0.88, 1.7, 0.45, c.lightened(0.18))
			if i % 3 == 0:
				box(parts, x + w * 0.2, h + 11, z, 0.75, 20, 0.75, c)
	box(parts, 0, -5.7, -8, 2400, 4.5, 800, Color("#475965"))
	box(parts, 0, -1.95, 0, 130, 3.55, 14, DARK)
	for x in range(-57, 59, 6):
		box(parts, x, -1.45, 7.15, 4.9, 1.52, 0.27, Color("#81a7a0"))
	box(parts, 0, -2.87, 8.5, 170, 0.21, 2.2, BRASS)
	batch(parts, self)

func make_person() -> ArrayMesh:
	var mesh_builder := SurfaceTool.new()
	mesh_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var src := cube.get_mesh_arrays()
	var vertices: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var pieces := [
		[Vector3(-0.105, 0.32, 0), Vector3(0.15, 0.64, 0.22), Color("#324754")],
		[Vector3(0.105, 0.32, 0), Vector3(0.15, 0.64, 0.22), Color("#324754")],
		[Vector3(0, 0.94, 0), Vector3(0.48, 0.66, 0.29), Color(1, 0, 0)],
		[Vector3(0, 1.45, 0), Vector3(0.32, 0.36, 0.29), Color("#d5aa84")],
		[Vector3(0, 1.64, -0.02), Vector3(0.34, 0.09, 0.31), Color("#51463e")]]
	for piece: Array in pieces:
		for i in indices:
			mesh_builder.set_normal(normals[i])
			mesh_builder.set_uv(Vector2(pieces.find(piece), 0))
			mesh_builder.add_vertex(vertices[i] * piece[1] + piece[0])
	var mesh := mesh_builder.commit()
	var shader := Shader.new()
	shader.code = "shader_type spatial;
		render_mode unshaded;
		varying vec3 ink;
		void vertex() {
			float part = UV.x;
			vec3 base = part < 1.5 ? vec3(0.18, 0.27, 0.32) : INSTANCE_CUSTOM.rgb;
			if (part > 2.5) { base = vec3(0.87, 0.66, 0.47); }
			if (part > 3.5) { base = vec3(0.27, 0.23, 0.21); }
			ink = base * (0.68 + 0.32 * max(0.0, dot(NORMAL, normalize(vec3(-0.4, 0.8, 0.8)))));
			float stride = sin(TIME * 9.0 + MODEL_MATRIX[3].x * 7.0);
			VERTEX.x += float(VERTEX.y < 0.45) * sign(VERTEX.x) * stride * 0.14 * INSTANCE_CUSTOM.a;
		}
		void fragment() { ALBEDO = ink; }"
	var material := ShaderMaterial.new()
	material.shader = shader
	mesh.surface_set_material(0, material)
	return mesh

func prepare_dynamic(node: MultiMeshInstance3D, shape: Mesh, count: int, custom: bool):
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = not custom
	mesh.use_custom_data = custom
	mesh.mesh = shape
	mesh.instance_count = count
	mesh.visible_instance_count = 0
	mesh.custom_aabb = AABB(Vector3(-65, -5, -8), Vector3(130, sim.floors * H + 15, 20))
	node.multimesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func preset(which: String):
	view_name = which
	match which:
		"Lobby":
			span = 37.0
			focus = Vector2(-5.0, 8.0)
		"Room":
			span = 13.0
			focus = Vector2(-30.5, 12 * H + 1.8)
		"Skyline":
			span = sim.floors * H * 1.36
			focus = Vector2(0, sim.floors * H * 0.525)
	update_camera()

func update_camera():
	focus.y = clampf(focus.y, 3, sim.floors * H)
	focus.x = clampf(focus.x, -51, 51)
	var center := Vector3(focus.x + span * 0.14, focus.y - span * 0.018, 0)
	camera.size = span
	backdrop.size = Vector2(span * maxf(3.0, get_viewport().get_visible_rect().size.aspect() + 0.5), span * 1.01)
	camera.position = center + Vector3(0.135, 0.175, 1.0).normalized() * (span * 1.1 + 30.0)
	camera.look_at(center)
	visible_low = clampi(floori((focus.y - span * 0.64) / H) - 2, 0, sim.floors - 1)
	visible_high = clampi(ceili((focus.y + span * 0.64) / H) + 2, 0, sim.floors - 1)
	light_detail = span < 145
	sun.shadow_enabled = span < 68
	for group in groups:
		var in_view: bool = group.start <= visible_high and group.start + GROUP > visible_low
		group.shell.visible = in_view
		group.inside.visible = in_view and light_detail
		group.far.visible = in_view and not light_detail
	for sign in signs:
		sign.visible = light_detail and absf(sign.position.y - focus.y) < span * 0.7
	closed_sign.visible = closed_sign.visible and sim.variant == "closed_stop"
	stair_geometry.visible = light_detail and sim.variant == "stair_link"
	select_floor(selection)

func pan(delta: Vector2):
	var scale_factor := span / get_viewport().get_visible_rect().size.y
	focus += Vector2(-delta.x, delta.y) * scale_factor
	view_name = "Free"
	update_camera()

func zoom(factor: float):
	span = clampf(span * factor, 7.5, sim.floors * H * 1.34)
	view_name = "Free"
	update_camera()

func floor_at(pos: Vector2) -> int:
	var ray_from := camera.project_ray_origin(pos)
	var ray_dir := camera.project_ray_normal(pos)
	var hit := ray_from + ray_dir * ((4.7 - ray_from.z) / ray_dir.z)
	var f := floori(hit.y / H)
	if f >= 0 and f < sim.floors and absf(hit.x) <= half_width(f) + 0.5:
		return f
	return -1

func select_floor(f: int):
	selection = clampi(f, 0, sim.floors - 1)
	selected_band.position = Vector3(0, selection * H + 0.12, 4.69)
	selected_band.scale = Vector3(2 * half_width(selection), maxf(0.13, span / 920.0), 0.13)

func refresh_people():
	drawn_people = 0
	aggregate_floors = 0
	var boxes := markers.multimesh
	for f in range(visible_low, visible_high + 1):
		var occupants: Dictionary = sim.floor_people[f]
		if occupants.is_empty():
			continue
		if not light_detail:
			var w := clampf(log(occupants.size() + 1) * 3.5, 2.5, 23)
			var basis := Basis.from_scale(Vector3(w, 1.1, 0.6))
			boxes.set_instance_transform(aggregate_floors, Transform3D(basis, Vector3(-half_width(f) + w / 2, f * H + 1.45, 4.62)))
			boxes.set_instance_color(aggregate_floors, LIGHT)
			aggregate_floors += 1
			continue
		var ranks := PackedInt32Array()
		ranks.resize(sim.districts + 1)
		for id: int in occupants:
			if drawn_people == people.multimesh.instance_count:
				break
			var b: int = sim.bank_for[id]
			var rank_no := ranks[b]
			var stage: int = sim.state[id]
			var x := shaft_x(b)
			var z := 0.0
			var y := f * H + 0.18
			var entry := (-1.0 if id % 2 == 0 else 1.0) * (half_width(f) - 2.0 - (id % 11) * 0.43)
			var t := clampf(float(sim.now - sim.state_since[id]) / sim.walk_length[id], 0, 1)
			match stage:
				sim.QUEUED:
					ranks[b] += 1
					# At peak, multiple travelers can share a waiting cell. Keep a readable front row.
					if rank_no >= 40:
						continue
					x += (rank_no % 5 - 2) * 0.62 + ((id * 31) % 11 - 5) * 0.044
					z = -0.7 + (rank_no / 5) * 0.60 + ((id * 7) % 9) * 0.035
				sim.WALK_IN, sim.WALK_OUT:
					x = lerpf(entry, x, t if stage == sim.WALK_IN else 1.0 - t)
					z = 1.55 + (id % 9) * 0.22
				sim.STAIRS:
					var progress := clampf(float(sim.now - sim.state_since[id]) / (7 * absi(sim.destination[id] - f)), 0, 1)
					y += (sim.destination[id] - f) * H * progress
					x = -23 + 4.0 * sin(progress * PI)
			var height := 0.87 + (id * 17 % 13) * 0.018
			var transform := Transform3D(Basis.from_scale(Vector3(1.0, height, 1.0)), Vector3(x, y, z))
			var color: Color = SHIRTS[id % SHIRTS.size()]
			color.a = 0 if stage == sim.QUEUED else 1
			people.multimesh.set_instance_transform(drawn_people, transform)
			people.multimesh.set_instance_custom_data(drawn_people, color)
			drawn_people += 1
	people.multimesh.visible_instance_count = drawn_people
	boxes.visible_instance_count = aggregate_floors

func refresh_cars(blend: float):
	var n := 0
	for i in sim.cars.size():
		var car = sim.cars[i]
		var f := lerpf(float(car.previous_floor), float(car.floor_index), blend)
		if f < visible_low - 1 or f > visible_high + 1:
			continue
		var x := shaft_x(car.bank) + (-0.67 if i % 2 == 0 else 0.67)
		var size := Vector3(1.14, 2.38, 1.05) if light_detail else Vector3(2.0, 2.85, 1.05)
		var z := -2.25 if light_detail else 3.85
		car_mesh.multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(size), Vector3(x, f * H + 1.44, z)))
		car_mesh.multimesh.set_instance_color(n, Color("#f7a255") if not car.riders.is_empty() else Color("#85bcb1"))
		n += 1
	car_mesh.multimesh.visible_instance_count = n
