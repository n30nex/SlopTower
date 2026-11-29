shader_type spatial;

uniform float motion_seconds;
uniform float clock_minute = 360.0;
varying float surface_finish;
varying float pilot;

void vertex() {
	// Every cabinet shares one mesh. Its instance records condition and the
	// actual minute a technician reached its door.
	int condition = int(round(INSTANCE_CUSTOM.g * 2.0));
	int joint = int(round(UV.x));
	pilot = joint == 3 ? float(condition + 1) : 0.0;
	surface_finish = UV.y;
	if (joint == 1 && condition == 0) {
		float angle = motion_seconds * 4.7 + INSTANCE_CUSTOM.r * 6.2831853;
		float c = cos(angle), s = sin(angle);
		mat2 rotation = mat2(vec2(c,s),vec2(-s,c));
		VERTEX.xy = UV2 + rotation * (VERTEX.xy-UV2);
		NORMAL.xy = rotation * NORMAL.xy;
	}
	if (joint == 2 && condition == 2) {
		float elapsed = clock_minute - INSTANCE_CUSTOM.b * 2048.0;
		float angle = 1.21 * smoothstep(0.0,8.0,elapsed);
		float c = cos(angle), s = sin(angle);
		mat2 rotation = mat2(vec2(c,s),vec2(-s,c));
		VERTEX.xz = UV2 + rotation * (VERTEX.xz-UV2);
		NORMAL.xz = rotation * NORMAL.xz;
	}
}

void fragment() {
	vec3 ink = COLOR.rgb;
	if (pilot > .5) {
		ink = pilot < 1.5 ? vec3(.32,.79,.65) : (pilot < 2.5 ? vec3(1.0,.53,.13) : vec3(.90,.80,.50));
	}
	vec3 linear_ink = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
	ALBEDO = linear_ink;
	METALLIC = surface_finish > .5 && surface_finish < 1.5 ? .53 : .03;
	ROUGHNESS = METALLIC > .1 ? .36 : .74;
	if (pilot > .5 || surface_finish > 2.5) EMISSION = linear_ink * .64;
}
