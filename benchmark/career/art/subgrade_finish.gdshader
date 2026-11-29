shader_type spatial;
render_mode cull_back;
uniform bool masonry = true;
uniform vec2 cut_limits = vec2(-100000.0,100000.0);
varying vec3 world;
varying vec4 paint;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	paint = COLOR;
}
void fragment(){
	if(world.x < cut_limits.x || world.x > cut_limits.y){ discard; }
	vec3 color = paint.rgb;
	if(masonry){
		vec2 wall = vec2(world.x + world.z*0.32,world.y);
		vec2 course = vec2(wall.x/1.34 + mod(floor(wall.y/0.47),2.0)*0.5,wall.y/0.47);
		vec2 joints = abs(fract(course)-0.5);
		vec2 feather = max(fwidth(course),vec2(0.018));
		vec2 edge = smoothstep(vec2(0.455)-feather,vec2(0.48)+feather,joints);
		float joint = max(edge.x,edge.y) * (1.0-smoothstep(0.14,0.6,max(feather.x,feather.y)));
		color *= 1.0-joint*0.27;
	}
	ALBEDO = color;
	EMISSION = color * (masonry ? 0.20 : 0.10);
	ROUGHNESS = masonry ? 0.90 : 0.54;
}
