shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float hour;
uniform float darkness;
uniform vec4 blue_glass : source_color = vec4(.38,.58,.66,1.0);
uniform vec4 pale_glass : source_color = vec4(.71,.86,.87,1.0);
uniform vec4 late_sky : source_color = vec4(.13,.22,.30,1.0);
uniform vec4 tungsten : source_color = vec4(1.0,.73,.43,1.0);
uniform vec4 desk_lamp : source_color = vec4(.78,.90,.83,1.0);
varying vec2 pane_uv;
varying vec3 address;
varying float pane_count;

float room_seed(vec3 cell) {
	vec3 p = fract(cell * vec3(.1031,.1137,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

void vertex() {
	// BoxMesh uses a six-face UV atlas. Local coordinates keep these details in each pane.
	pane_uv = VERTEX.xy+vec2(.5);
	address = floor(MODEL_MATRIX[3].xyz*2.0);
	pane_count = clamp(floor(length(MODEL_MATRIX[0].xyz)/2.15+.55),1.0,9.0);
}

void fragment() {
	float course = pane_uv.x*pane_count;
	vec2 pane = vec2(fract(course),pane_uv.y);
	float room = room_seed(address+vec3(floor(course)*7.0,0.0,4.0));
	float tenant = room_seed(address+vec3(floor(course)*3.0,9.0,2.0));
	float pixel = max(fwidth(course),fwidth(pane_uv.y));
	float detail = 1.0-smoothstep(.10,.46,pixel);
	float frame_edge = min(min(pane.x,1.0-pane.x),min(pane.y,1.0-pane.y));
	float frame = (1.0-smoothstep(.024,.051+pixel*.45,frame_edge))*detail;
	float line = abs(pane.y-(.69+room*.12));
	float transom = (1.0-smoothstep(.010,.027+pixel*.32,line))*detail;
	float blind_height = .77-room*.53;
	float blind = smoothstep(blind_height,blind_height+.045+pixel*.30,pane.y)*step(.39,tenant);
	float slat = smoothstep(.54,.83,fract(pane.y*8.0+room))*(1.0-smoothstep(.035,.12,pixel));
	float glint = smoothstep(.37,.48,pane.x*.72+pane.y*.62+room*.21)*(1.0-smoothstep(.57,.78,pane.x*.72+pane.y*.62+room*.21));
	float sky_glow = .19+pane.y*.39+glint*.27*detail;
	vec3 day = mix(blue_glass.rgb,pale_glass.rgb,sky_glow);
	day = mix(day,day*mix(.68,.91,slat),blind*.62*detail);
	// Windows on neighboring floors keep different hours, with a gradual switch at each edge.
	float residence = step(.42,tenant);
	float late = smoothstep(16.8+room*2.7,17.3+room*2.7,hour);
	float early = 1.0-smoothstep(.55+room*4.4,1.05+room*4.4,hour);
	float office = smoothstep(5.3+room*2.9,5.9+room*2.9,hour)*(1.0-smoothstep(18.0+room*4.2,18.6+room*4.2,hour));
	float occupied = mix(office,max(late,early),residence);
	float lamp = max(occupied,step(.88,room)*.70);
	vec3 warmth = mix(tungsten.rgb,desk_lamp.rgb,smoothstep(.47,.92,room)*.85);
	float curtain = smoothstep(.04,.14,pane.x+(tenant-.5)*.15)*mix(.83,1.0,pane.y);
	float interior = mix(.84,curtain*(1.0-blind*(.33+.14*slat)),detail);
	vec3 night = mix(late_sky.rgb*.68,late_sky.rgb*1.42,sky_glow);
	vec3 surface = mix(day,night,darkness);
	float metal = max(frame,transom*.85);
	ALBEDO = mix(surface,surface*.36,metal);
	EMISSION = (mix(day,night,darkness)*(.30+.15*glint)+warmth*lamp*interior*(.025+darkness*1.18))*(1.0-metal*.83);
	ROUGHNESS = mix(.33,.78,metal);
	METALLIC = .12;
}
