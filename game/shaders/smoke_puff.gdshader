shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec4 lit_color : source_color = vec4(0.95, 0.96, 0.98, 0.62);
uniform vec4 shadow_color : source_color = vec4(0.56, 0.60, 0.66, 0.62);

varying float v_seed;

void vertex() {
	v_seed = fract(sin(dot(NODE_POSITION_WORLD.xz, vec2(12.9898, 78.233))) * 43758.5453);
	// Camera-facing billboard preserving per-instance scale
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * sc.x,
		INV_VIEW_MATRIX[1] * sc.y,
		INV_VIEW_MATRIX[2] * sc.z,
		MODEL_MATRIX[3]
	);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float dist = length(p);
	vec2 n_uv = UV * 3.8 + vec2(v_seed * 11.3, v_seed * 7.1) + vec2(TIME * 0.18, -TIME * 0.22);
	float fbm = noise2(n_uv) * 0.58 + noise2(n_uv * 2.15 + vec2(2.4, 1.7)) * 0.30 + noise2(n_uv * 4.3) * 0.12;

	// Soft billowy silhouette perturbed by volumetric FBM noise
	float density = smoothstep(0.49, 0.08, dist + (fbm - 0.5) * 0.26);
	float alpha = density * lit_color.a * (0.68 + 0.42 * fbm);
	if (alpha < 0.015) {
		discard;
	}
	// Fake top-down volumetric lighting so puffs read as soft 3D clouds
	float top_shade = clamp(0.55 - p.y * 1.15 + (fbm - 0.5) * 0.45, 0.0, 1.0);
	ALBEDO = mix(shadow_color.rgb, lit_color.rgb, top_shade);
	ALPHA = clamp(alpha, 0.0, 0.85);
}
