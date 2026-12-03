shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 shield_color : source_color = vec4(0.16, 0.92, 1.0, 1.0);
uniform vec4 rim_accent : source_color = vec4(0.62, 0.98, 1.0, 1.0);
uniform float shield_alpha : hint_range(0.0, 1.0) = 0.85;
uniform float hex_scale = 18.0;

// Distance to nearest hexagonal cell edge (0 at edge, ~0.5 at cell center)
float hex_edge_dist(vec2 p) {
	p *= hex_scale;
	const vec2 r = vec2(1.0, 1.7320508);
	const vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	float d = max(abs(gv.x), dot(abs(gv), normalize(r)));
	return 0.5 - d;
}

void fragment() {
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Transparent in the center, crisp glowing energy rim around silhouette
	float fresnel = pow(clamp(1.0 - ndotv, 0.0, 1.0), 2.35);
	float outer_rim = pow(clamp(1.0 - ndotv, 0.0, 1.0), 4.8);

	// Scrolling hex lattice in spherical UV space
	vec2 scroll_uv = vec2(UV.x * 2.0 + TIME * 0.06, UV.y - TIME * 0.14);
	float edge = hex_edge_dist(scroll_uv);
	float hex_line = 1.0 - smoothstep(0.025, 0.085, edge);

	// Animated vertical energy scan wave
	float scan = 0.5 + 0.5 * sin(UV.y * 22.0 - TIME * 7.5);
	float scan_band = pow(scan, 4.0) * 0.45;

	float energy = fresnel * (0.55 + 0.85 * hex_line + scan_band) + outer_rim * 1.15;
	// Keep very subtle hex hint in the center so the bubble reads as an energy field without obscuring the jet
	energy += hex_line * 0.08 * (1.0 - fresnel);

	vec3 col = mix(shield_color.rgb, rim_accent.rgb, clamp(outer_rim + hex_line * 0.35, 0.0, 1.0));
	ALBEDO = col * (1.15 + 0.65 * outer_rim);
	ALPHA = clamp(energy * shield_alpha, 0.0, 0.95);
}
