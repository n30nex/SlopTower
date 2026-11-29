shader_type spatial;

uniform float motion_seconds;
uniform float clock_minutes = 360.0;
uniform bool music_live = false;
varying float finish_id;

mat2 turn(float a) {
	float c = cos(a), s = sin(a);
	return mat2(vec2(c,s), vec2(-s,c));
}

void vertex() {
	// UV carries the joint and surface finish. UV2 is the joint's local pivot.
	int joint = int(round(UV.x));
	finish_id = UV.y;
	float phase = INSTANCE_CUSTOM.r * 6.2831853;
	float angle = 0.0;
	if (joint == 1) {
		angle = -clock_minutes * .10471976;
	} else if (joint == 2) {
		angle = -clock_minutes * .0087266463;
	} else if (joint == 3) {
		angle = motion_seconds * 4.8 + phase;
	} else if (joint == 4) {
		float rise = max(VERTEX.y - UV2.y, 0.0);
		VERTEX.x += rise * (.11*sin(motion_seconds*2.4 + phase + 7.0*rise) + .04*sin(motion_seconds*1.7 - 4.1*rise));
		VERTEX.y += rise * .065 * sin(motion_seconds*2.4 + phase);
	} else if (joint == 5) {
		angle = .037*sin(motion_seconds*1.4 + phase) + .016*sin(motion_seconds*.73 + .6*phase);
	} else if (joint == 6 && music_live && INSTANCE_CUSTOM.g > .5) {
		float beat = fract(motion_seconds*1.5 + INSTANCE_CUSTOM.r);
		angle = sin(32.0*beat)*exp(-5.2*beat)*.065;
	}
	if (joint != 0 && joint != 4) {
		mat2 rotation = turn(angle);
		VERTEX.xy = UV2 + rotation*(VERTEX.xy - UV2);
		NORMAL.xy = rotation*NORMAL.xy;
	}
}

void fragment() {
	vec3 pigment = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	ALBEDO = pigment;
	ROUGHNESS = .78;
	if (finish_id > .5 && finish_id < 1.5) {
		METALLIC = .56;
		ROUGHNESS = .35;
	} else if (finish_id > 1.5 && finish_id < 2.5) {
		ROUGHNESS = .28;
		SPECULAR = .48;
	} else if (finish_id > 2.5) {
		EMISSION = pigment * (finish_id > 3.5 ? .30 : .67);
		ROUGHNESS = .53;
	}
}
