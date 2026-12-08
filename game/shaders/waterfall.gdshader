shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform float speed = 2.05;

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
	// Horizontal feather with subtle ragged spray breakup along chute sides
	float side_noise = noise(vec2(UV.x * 16.0, UV.y * 5.0 - TIME * speed * 1.1));
	float edge_x = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
	edge_x = pow(clamp(edge_x + (side_noise - 0.5) * 0.14, 0.0, 1.0), 0.95);
	// Smooth crest roll-over + gentle bottom dissolve into impact boil
	float top_fade = smoothstep(0.0, 0.05, UV.y);
	float bot_fade = 1.0 - smoothstep(0.92, 1.0, UV.y);

	// High-frequency anisotropic vertical whitewater streak filaments (luminous plunging water, NOT muddy smoke!)
	float s_broad = noise(vec2(UV.x * 14.0, UV.y * 4.2 - TIME * speed * 1.15));
	float s_fil1 = noise(vec2(UV.x * 34.0, UV.y * 8.5 - TIME * speed * 1.95));
	float s_fil2 = noise(vec2(UV.x * 58.0, UV.y * 13.0 - TIME * speed * 2.65));
	float streaks = clamp(s_broad * 0.35 + s_fil1 * 0.42 + s_fil2 * 0.23, 0.0, 1.0);
	float bright_ribs = smoothstep(0.38, 0.84, streaks);

	// Aerated bright white crest & heavy foaming bottom splash zone
	float crest_foam = (1.0 - smoothstep(0.02, 0.16, UV.y)) * 0.32;
	float splash_foam = smoothstep(0.72, 0.96, UV.y) * 0.42;
	float froth = clamp(bright_ribs * 0.72 + crest_foam + splash_foam, 0.0, 1.0);

	// Luminous sunlit tropical whitewater core (opaque enough that dark cliff behind never turns it muddy grey!)
	vec3 aqua_body = vec3(0.76, 0.93, 0.97);
	vec3 sunlit_foam = vec3(1.06, 1.09, 1.12);
	vec3 col = mix(aqua_body, sunlit_foam, froth);
	ALBEDO = col;
	ALPHA = clamp(edge_x * top_fade * bot_fade * (0.80 + 0.18 * froth), 0.0, 0.97);
}
