shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_tint : source_color = vec3(0.24, 0.31, 0.39);
uniform vec3 roof_color : source_color = vec3(0.30, 0.32, 0.34);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_inst_color;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 19.19);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_inst_color = COLOR.rgb;
}

void fragment() {
	vec3 tint = mix(base_tint, v_inst_color, step(0.01, length(v_inst_color - vec3(1.0))));
	if (v_world_normal.y > 0.65) {
		float roof_n = hash21(floor(v_world_pos.xz * 0.25));
		ALBEDO = roof_color * (0.88 + 0.20 * roof_n);
		ROUGHNESS = 0.86;
		METALLIC = 0.08;
	} else {
		float horiz = abs(v_world_normal.x) > 0.5 ? v_world_pos.z : v_world_pos.x;
		float floor_y = v_world_pos.y / 4.0;
		float bay_x = horiz / 3.4;
		float fy = fract(floor_y);
		float bx = fract(bay_x);
		float is_window = step(0.17, fy) * step(fy, 0.87) * step(0.13, bx) * step(bx, 0.89);
		float cell_rnd = hash21(floor(vec2(bay_x, floor_y)));
		vec3 glass = mix(tint * 0.70, tint * 1.32 + vec3(0.05, 0.09, 0.13), cell_rnd);
		vec3 mullion = tint * 0.40;
		vec3 col = mix(mullion, glass, is_window);
		float lit = step(0.80, cell_rnd) * is_window;
		ALBEDO = col;
		EMISSION = vec3(0.95, 0.83, 0.58) * lit * 0.22;
		ROUGHNESS = mix(0.68, 0.14, is_window);
		METALLIC = mix(0.22, 0.68, is_window);
	}
}
