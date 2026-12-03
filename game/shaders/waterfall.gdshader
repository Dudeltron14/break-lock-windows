shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform float speed = 1.65;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	// Horizontal feather so waterfall ribbon blends softly into the rock face
	float edge_x = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
	edge_x = pow(edge_x, 1.4);
	// Soft top lip + billowing white mist expansion near bottom splash
	float top_fade = smoothstep(0.0, 0.08, UV.y);
	float bot_fade = 1.0 - smoothstep(0.88, 1.0, UV.y);
	float s1 = noise(vec2(UV.x * 10.0, UV.y * 6.0 - TIME * speed));
	float s2 = noise(vec2(UV.x * 22.0, UV.y * 12.0 - TIME * speed * 1.8));
	float foam = mix(0.55, 1.0, s1 * 0.6 + s2 * 0.4);
	// Brighter aerated mist at the bottom impact zone
	float mist_boost = smoothstep(0.70, 0.94, UV.y) * 0.35;
	vec3 col = mix(vec3(0.76, 0.90, 0.96), vec3(0.96, 0.99, 1.0), clamp(foam + mist_boost, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(edge_x * top_fade * bot_fade * (0.62 + 0.32 * foam), 0.0, 0.92);
}
