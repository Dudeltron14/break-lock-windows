shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec4 tint : source_color = vec4(0.92, 0.97, 1.0, 0.48);

void vertex() {
	// Soft camera-facing billboard preserving per-instance scale
	vec3 scale_v = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * scale_v.x,
		INV_VIEW_MATRIX[1] * scale_v.y,
		INV_VIEW_MATRIX[2] * scale_v.z,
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
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered);
	float n = noise2(UV * 6.5 + vec2(TIME * 0.7, -TIME * 0.9)) * 0.65 + noise2(UV * 13.0) * 0.35;
	float radial = smoothstep(0.50, 0.10, dist + (n - 0.5) * 0.22);
	float a = radial * tint.a * (0.65 + 0.35 * n);
	if (a < 0.01) {
		discard;
	}
	ALBEDO = tint.rgb;
	ALPHA = a;
}
