shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform vec4 high_color : source_color;
uniform vec4 low_color : source_color;
uniform float darkness;
uniform float hour;
uniform float twilight;
uniform vec2 sun_uv;
uniform vec2 moon_uv;
uniform sampler2D weather_tile : repeat_enable, filter_linear_mipmap;
uniform vec4 sun_tint : source_color = vec4(1.0, 0.86, 0.64, 1.0);
uniform vec4 dusk_tint : source_color = vec4(1.0, 0.59, 0.37, 1.0);
uniform vec4 moon_tint : source_color = vec4(0.81, 0.88, 0.99, 1.0);

float random_cell(vec2 position) {
	vec3 p = fract(position.xyx * vec3(.1031,.1137,.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	float rise = 1.0-UV.y;
	float daylight = 1.0-darkness;
	float aspect = max(2.0, VIEWPORT_SIZE.x / VIEWPORT_SIZE.y);
	vec2 metric = vec2(aspect,1.0);
	vec2 from_sun = (UV-sun_uv)*metric;
	vec2 from_moon = (UV-moon_uv)*metric;
	float sun_radius = length(from_sun);
	float moon_radius = length(from_moon);
	vec3 air = mix(low_color.rgb, high_color.rgb, smoothstep(.05,.94,rise));
	vec3 sunlight = mix(sun_tint.rgb,dusk_tint.rgb,twilight*.85);
	air += sunlight * (daylight*.32+twilight*.19) * exp(-5.5*sun_radius);
	air += moon_tint.rgb * darkness*.065 * exp(-11.0*moon_radius);

	vec2 star_grid = UV*vec2(235.0,118.0);
	vec2 star_cell = floor(star_grid);
	float magnitude = random_cell(star_cell);
	vec2 star_pos = vec2(random_cell(star_cell+13.2),random_cell(star_cell+45.7))*.6+.2;
	float star = 1.0-smoothstep(.005,.165,length(fract(star_grid)-star_pos));
	air += moon_tint.rgb * star * smoothstep(.955,.998,magnitude) * darkness * smoothstep(.17,.83,rise);
	float sun_disc = 1.0-smoothstep(.031,.033,sun_radius);
	air += sunlight*(sun_disc*2.6 + .38*exp(-38.0*sun_radius))*smoothstep(-.04,.16,daylight);
	float moon_disc = 1.0-smoothstep(.022,.0235,moon_radius);
	float lunar_shadow = smoothstep(.020,.023,length(from_moon-vec2(.011,-.003)));
	air += moon_tint.rgb*moon_disc*(.22+.95*lunar_shadow)*darkness;

	// The same wind field feeds a high veil and a bank of lower, self-shaded cloud.
	vec2 flow = vec2(hour*.009, hour*.0016);
	vec2 weather_uv = UV*vec2(.93,1.52)+flow+vec2(.19,.37);
	float bulk = texture(weather_tile,weather_uv).r;
	float curl = texture(weather_tile,weather_uv*2.85+vec2(.48,.12)-flow*.38).r;
	float leeward = texture(weather_tile,weather_uv+vec2(.014,-.029)).r;
	float veil = texture(weather_tile,UV*vec2(1.45,5.8)+vec2(.62,.23)+flow*.42).r;
	float body = bulk*.77+curl*.23;
	float coverage = smoothstep(.465,.585,body)*smoothstep(.04,.32,rise);
	float fringe = smoothstep(.385,.56,body)*(1.0-smoothstep(.53,.66,body));
	float light = clamp(.47+(bulk-leeward)*4.0,0.0,1.0);
	vec3 cloud_base = mix(high_color.rgb*.92, low_color.rgb, .48);
	vec3 cloud_top = mix(vec3(.67,.79,.92),sunlight,.43+twilight*.29);
	vec3 cloud = mix(cloud_base,cloud_top,light*(.48+.51*daylight));
	cloud = mix(cloud, mix(high_color.rgb,moon_tint.rgb,.064+light*.070), darkness);
	air = mix(air,cloud,coverage*(.84-.16*darkness));
	air += sunlight*fringe*twilight*.105*(1.0-darkness*.72);
	float cirrus = smoothstep(.54,.79,veil)*smoothstep(.32,.93,rise);
	ALBEDO = mix(air,mix(air,moon_tint.rgb,.44),cirrus*(.54-.37*darkness));
}
