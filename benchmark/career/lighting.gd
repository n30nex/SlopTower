extends Node3D

var environment := Environment.new()
var sun := DirectionalLight3D.new()
var moon := DirectionalLight3D.new()
var sky_quad := QuadMesh.new()
var sky_ink := ShaderMaterial.new()
var window_light := StandardMaterial3D.new()
var strip_light := StandardMaterial3D.new()
var practicals: Array[OmniLight3D] = []
var night := 0.0
var last_minute := -1000.0
var close_shadows := true
var sunlight := false

func setup(camera: Camera3D):
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#657f9c")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_sky_contribution = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.86
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		environment.ssao_enabled = true
		environment.ssao_radius = 1.25
		environment.ssao_intensity = 1.3
		environment.glow_enabled = true
		environment.glow_intensity = 0.48
		environment.glow_hdr_threshold = 1.5
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	for light in [sun, moon]:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		light.directional_shadow_max_distance = 245
		light.shadow_bias = 0.032
		light.shadow_normal_bias = 0.55
		add_child(light)
	sun.light_angular_distance = 0.35
	moon.light_color = Color("#a9c8ff")
	moon.rotation_degrees = Vector3(-38, 131, 0)
	var shader := Shader.new()
	shader.code = "shader_type spatial;
		render_mode unshaded, fog_disabled;
		uniform vec4 high_color : source_color;
		uniform vec4 low_color : source_color;
		uniform float darkness;
		uniform float hour;
		float hash(vec2 p) {
			uvec2 cell=uvec2(ivec2(p));
			uint n=cell.x*1664525u+cell.y*1013904223u;
			n=(n^(n>>16u))*2246822519u;
			return float((n^(n>>13u))&65535u)/65535.0;
		}
		void fragment() {
			float up = 1.0-UV.y;
			vec3 c=mix(low_color.rgb,high_color.rgb,smoothstep(0.03,0.93,up));
			vec2 uv=UV*vec2(6.5,4.0)+vec2(hour*0.024,0);
			float vapor=.38*sin(uv.x*1.41+.60*sin(uv.y*2.1))+.25*sin(uv.y*4.2+uv.x*.52+1.18*sin(uv.x*.93))+.11*sin(uv.x*2.7+uv.y*4.9);
			float clouds=smoothstep(.02,.66,vapor);
			c=mix(c,low_color.rgb*1.07,clouds*.24*smoothstep(.25,.85,up));
			vec2 cell=UV*vec2(300,140), star=fract(cell)-0.5;
			float sparkle=step(0.985,hash(floor(cell)))*(1.0-smoothstep(0.03,0.21,length(star)));
			ALBEDO=c+vec3(0.6,0.7,0.87)*sparkle*darkness*smoothstep(0.2,0.85,up);
		}"
	sky_ink.shader = shader
	sky_quad.material = sky_ink
	var sky := MeshInstance3D.new()
	sky.mesh = sky_quad
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(sky)
	sky.position.z = -3500
	for material in [window_light,strip_light]:
		material.emission_enabled = true
		material.roughness = 0.44
	window_light.albedo_color = Color("#79a0a5")
	window_light.emission = Color("#ffca84")
	strip_light.albedo_color = Color("#e2bd86")
	strip_light.emission = Color("#ffd49b")
	update_time(360)

func fit_lights(center_y: float, floor_count: int, span: float, aspect: float, center_x: float, plan):
	sky_quad.size = Vector2(span*maxf(2.0,aspect)*1.06,span*1.06)
	var nearest := clampi(roundi(center_y/3.8-0.5),0,floor_count-1)
	var covered := mini(5,floor_count)
	var first := clampi(nearest-covered/2,0,floor_count-covered)
	close_shadows = span<115.0
	sun.shadow_enabled = close_shadows and sunlight
	moon.shadow_enabled = close_shadows and night>0.6
	while practicals.size() < covered*2:
		var i := practicals.size()
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("#ffca8f") if i%2 == 0 else Color("#ffddac")
		lamp.omni_range = 7.6
		lamp.omni_attenuation = 1.2
		lamp.shadow_bias = 0.04
		lamp.light_energy = lerpf(0.34,2.65,night)
		practicals.append(lamp)
		add_child(lamp)
	for i in practicals.size():
		var f := first+i/2
		var lamp := practicals[i]
		var x := center_x+(-9.5 if i%2==0 else 9.5)
		if f<floor_count: x = clampf(x,(plan.left[f]+.5)*plan.TILE,(plan.right[f]-.5)*plan.TILE)
		lamp.position = Vector3(x,f*3.8+2.66,1.6)
		lamp.visible = close_shadows and f<floor_count and plan.right[f]>plan.left[f] and absf(f*3.8+1.9-center_y)<span*.64+3.8
		lamp.shadow_enabled = lamp.visible and f==nearest

func update_time(minutes: float):
	if absf(minutes-last_minute) < 0.3: return
	last_minute = minutes
	var fraction := fposmod(minutes,1440.0)/1440.0
	var angle := (fraction-0.25)*TAU
	var altitude := sin(angle)
	var daylight := smoothstep(-0.18,0.46,altitude)
	night = 1.0-smoothstep(-0.20,0.16,altitude)
	var gold := (1.0-smoothstep(0.06,0.56,absf(altitude)))*(1.0-night*0.85)
	sun.rotation_degrees = Vector3(-maxf(1.6,rad_to_deg(asin(clampf(altitude*.88,-1,1)))), -78+fraction*315, 0)
	sun.light_energy = (0.14+1.12*maxf(0,altitude))*smoothstep(-0.08,0.11,altitude)
	sun.light_color = Color("#fff2d2").lerp(Color("#ffb37b"),gold)
	sunlight = altitude > 0.035
	sun.shadow_enabled = close_shadows and sunlight
	moon.light_energy = 0.18*night
	moon.shadow_enabled = close_shadows and night > 0.6
	environment.ambient_light_color = Color("#91aedb").lerp(Color("#e1e8ef"),daylight)
	environment.ambient_light_energy = lerpf(0.32,0.69,daylight)
	sky_ink.set_shader_parameter("high_color",Color("#0d1a35").lerp(Color("#609dc2"),daylight))
	sky_ink.set_shader_parameter("low_color",Color("#253750").lerp(Color("#dfdad0"),daylight).lerp(Color("#e9a989"),gold*0.75))
	sky_ink.set_shader_parameter("darkness",night)
	sky_ink.set_shader_parameter("hour",minutes/60.0)
	window_light.emission_energy_multiplier = lerpf(0.04,1.18,night)
	strip_light.emission_energy_multiplier = lerpf(0.35,2.25,night)
	for lamp in practicals:
		lamp.light_energy = lerpf(0.34,2.65,night)
