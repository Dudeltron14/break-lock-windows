shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 vapor_color : source_color = vec4(0.92, 0.96, 1.0, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	// Godot CylinderMesh maps barrel UV.y across [0.0 .. 0.5]; remap to [0..1] so BOTH nose and aft edges fade smoothly to 0!
	float t_ax = clamp(UV.y * 2.0, 0.0, 1.0);
	float axial = pow(sin(t_ax * 3.14159265), 2.4);
	// Soft grazing-angle fade so viewing straight from behind never creates an opaque flat disc
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_fade = smoothstep(0.10, 0.45, ndv) * (1.0 - smoothstep(0.62, 0.96, ndv));
	// High-speed streaming wispy condensation streaks
	float streak = noise(vec2(UV.x * 18.0, t_ax * 4.5 - TIME * 16.0));
	float wisp = mix(0.40, 1.0, streak);
	float alpha = axial * edge_fade * wisp * intensity * 0.36;
	ALBEDO = vapor_color.rgb;
	ALPHA = clamp(alpha, 0.0, 0.30);
}
