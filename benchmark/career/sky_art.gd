extends RefCounted
## Reuses the camera's sky quad and the board's existing window batches.
const ATMOSPHERE = preload("res://career/fx/atmosphere.gdshader")
const GLAZING = preload("res://career/fx/glazing.gdshader")

var glass := ShaderMaterial.new()
var sky: ShaderMaterial
var last_minute := -1000.0

func install(lighting):
	sky = lighting.sky_ink
	var previous := {}
	for parameter in ["high_color","low_color","darkness","hour"]:
		previous[parameter] = sky.get_shader_parameter(parameter)
	sky.shader = ATMOSPHERE
	for parameter in previous: sky.set_shader_parameter(parameter,previous[parameter])
	# One repeatable tile supplies all cloud scales. Generate it once, then let the GPU sample it.
	var wind := FastNoiseLite.new()
	wind.seed = 2873
	wind.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	wind.frequency = .026
	wind.fractal_octaves = 4
	var tile := wind.get_seamless_image(256,256,false,false,.16)
	tile.generate_mipmaps()
	sky.set_shader_parameter("weather_tile",ImageTexture.create_from_image(tile))
	glass.shader = GLAZING
	update_clock(lighting.last_minute,lighting.night)

func update_clock(minutes: float, darkness: float):
	if absf(minutes-last_minute)<.25: return
	last_minute = minutes
	var hour := fposmod(minutes,1440.0)/60.0
	var angle := (hour-6.)*TAU/24.
	# Orbit coordinates use the same dawn and dusk as the directional light.
	var orbit := Vector2(cos(angle)*.37,sin(angle)*.48)
	sky.set_shader_parameter("sun_uv",Vector2(.55,.65)-orbit)
	sky.set_shader_parameter("moon_uv",Vector2(.55,.65)+orbit)
	sky.set_shader_parameter("twilight",1.-smoothstep(.04,.55,absf(sin(angle))))
	glass.set_shader_parameter("hour",hour)
	glass.set_shader_parameter("darkness",darkness)
