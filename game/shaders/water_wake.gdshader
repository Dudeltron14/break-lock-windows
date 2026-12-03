shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 1.0);
uniform vec3 mist_color : source_color = vec3(0.76, 0.90, 0.97);

varying float v_view_z;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_view_z = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	float x_centered = abs(UV.x - 0.5) * 2.0; // 0 at center, 1 at outer wake edge
	// Sculpted V-wake profile: twin bright outer chevron crests + turbulent jetwash center core
	float outer_crest = exp(-pow((x_centered - 0.68) * 3.8, 2.0));
	float center_wash = exp(-pow(x_centered * 2.4, 2.0)) * 0.85;
	float edge_feather = smoothstep(1.0, 0.72, x_centered);

	// World-anchored dual-octave sea-foam streaks (UV.y is world meters, so ripples stay pinned in the water!)
	float age_t = COLOR.g;
	float n1 = noise2(vec2(UV.x * 8.0, UV.y * 2.2) + vec2(0.0, TIME * 0.35));
	float n2 = noise2(vec2(UV.x * 18.0 + 3.1, UV.y * 4.5) - vec2(TIME * 0.25, TIME * 0.55));
	float foam_tex = n1 * 0.62 + n2 * 0.38;

	float shape = (outer_crest * 1.15 + center_wash) * edge_feather;
	// Start right beneath the jet (tiny 0.04 age taper) and fade smoothly by true age at tail
	float head_in = smoothstep(0.0, 0.045, age_t);
	float tail_out = pow(clamp(1.0 - age_t, 0.0, 1.0), 1.45);

	// Fade smoothly near screen edges & camera lens
	float screen_fade = smoothstep(0.0, 0.12, SCREEN_UV.x)
		* smoothstep(1.0, 0.88, SCREEN_UV.x)
		* smoothstep(0.0, 0.14, SCREEN_UV.y)
		* smoothstep(1.0, 0.86, SCREEN_UV.y);
	float near_fade = smoothstep(2.0, 6.0, v_view_z);

	float density = shape * (0.45 + 0.85 * foam_tex);
	float alpha = clamp(density * COLOR.a * head_in * tail_out * screen_fade * near_fade, 0.0, 0.90);
	if (alpha < 0.008) {
		discard;
	}
	ALBEDO = mix(mist_color, foam_color, clamp(outer_crest * 0.7 + foam_tex * 0.6, 0.0, 1.0));
	ALPHA = alpha;
}
