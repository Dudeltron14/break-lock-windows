shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

varying float v_view_z;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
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
	// Soft aerodynamic vortex cross-section (zero hard strip edges)
	float cross_fade = smoothstep(0.0, 0.36, UV.x) * smoothstep(1.0, 0.64, UV.x);
	// Smooth attach at wingtip/nozzle & organic dissolve toward tail
	float tip_in = smoothstep(0.0, 0.05, UV.y);
	float tail_out = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.65);
	// Subtle wispy vapor turbulence along the ribbon
	float wisp = 0.72 + 0.28 * noise2(vec2(UV.x * 3.5, UV.y * 14.0 - TIME * 1.8));
	// Smooth fade as the trail approaches any edge of the player's screen
	float screen_fade = smoothstep(0.0, 0.14, SCREEN_UV.x)
		* smoothstep(1.0, 0.86, SCREEN_UV.x)
		* smoothstep(0.0, 0.16, SCREEN_UV.y)
		* smoothstep(1.0, 0.84, SCREEN_UV.y);
	// Soft near-camera fade so trails never clip harshly against the lens
	float near_fade = smoothstep(2.4, 7.2, v_view_z);

	float alpha = COLOR.a * cross_fade * tip_in * tail_out * wisp * screen_fade * near_fade;
	if (alpha < 0.005) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(alpha, 0.0, 0.92);
}
