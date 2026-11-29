shader_type canvas_item;
render_mode unshaded;

uniform sampler2D room_states : filter_nearest, repeat_disable;
uniform sampler2D swatches : source_color, filter_nearest, repeat_disable;
uniform bool cutaway = false;

void fragment() {
	vec2 grid = vec2(textureSize(room_states, 0));
	vec2 cell = clamp(UV * grid, vec2(0.0), grid - vec2(0.0001));
	vec4 state = texelFetch(room_states, ivec2(cell), 0);
	int code = int(round(state.r * 255.0));
	vec3 ink = texelFetch(swatches, ivec2(code, 0), 0).rgb;
	vec2 inset = fract(cell);
	vec2 footprint = max(fwidth(cell), vec2(0.0001));
	// Fade seams below a screen pixel so far floors retain their signal.
	float edges = max(state.g * (1.0 - smoothstep(0.0, 0.07, inset.x)),
		state.b * smoothstep(0.93, 1.0, inset.x)) * (1.0 - smoothstep(0.10, 0.6, footprint.x));
	float floor_line = smoothstep(0.86, 0.98, inset.y) * (1.0 - smoothstep(0.10, 0.65, footprint.y));
	float alpha = step(0.01, state.a);
	bool stressed = alpha > 0.0 && state.a < 0.8;
	float hatch = stressed ? smoothstep(0.62, 0.78, fract(cell.x * 1.6 + cell.y * 1.5)) : 0.0;
	hatch *= 1.0 - smoothstep(0.12, 0.45, max(footprint.x, footprint.y));
	ink = mix(ink, vec3(1.0), 0.38 * hatch);
	if (cutaway) {
		// The colored sill stays legible over lit windows and moving occupants.
		float sill = smoothstep(0.77, 0.84, inset.y) * (1.0 - smoothstep(0.94, 0.98, inset.y));
		float far_view = smoothstep(0.10, 0.65, footprint.y);
		alpha *= code == 0 ? 0.0 : mix(0.13 + 0.18*hatch + 0.69*sill, 0.68, far_view);
	} else {
		ink *= 1.0 - 0.50 * max(edges, floor_line);
	}
	COLOR = vec4(ink, alpha);
}
