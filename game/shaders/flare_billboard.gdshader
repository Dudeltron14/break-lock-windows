shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 core_color : source_color = vec4(1.0, 0.99, 0.92, 1.0);
uniform vec4 halo_color : source_color = vec4(1.0, 0.68, 0.22, 1.0);
uniform float intensity = 3.2;

void vertex() {
	// Camera-facing billboard preserving per-instance scale
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * sc.x,
		INV_VIEW_MATRIX[1] * sc.y,
		INV_VIEW_MATRIX[2] * sc.z,
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	// Incandescent hot core + soft radial bloom halo
	float core = exp(-r * r * 18.0);
	float inner_glow = exp(-r * r * 5.2);
	float outer_halo = pow(clamp(1.0 - r, 0.0, 1.0), 2.4) * 0.65;

	// Subtle 4-point diffraction starburst with gentle flicker
	float flicker = 0.90 + 0.10 * sin(TIME * 37.0 + NODE_POSITION_WORLD.x * 1.7 + NODE_POSITION_WORLD.z * 2.3);
	float spike_h = exp(-abs(p.y) * 14.0) * exp(-abs(p.x) * 3.0);
	float spike_v = exp(-abs(p.x) * 14.0) * exp(-abs(p.y) * 3.0);
	float starburst = (spike_h + spike_v) * 0.42 * flicker;

	float lum = (core * 1.6 + inner_glow * 0.95 + outer_halo + starburst) * flicker;
	vec3 col = mix(halo_color.rgb, core_color.rgb, clamp(core + inner_glow * 0.55, 0.0, 1.0));
	ALBEDO = col * intensity * lum;
	ALPHA = clamp(lum, 0.0, 1.0);
}
