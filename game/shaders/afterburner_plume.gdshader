shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 core_color : source_color = vec3(1.0, 0.96, 0.85);
uniform vec3 outer_color : source_color = vec3(1.0, 0.45, 0.12);
uniform float power : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	// UV.y = 0 at nozzle exit, 1 at flame tip
	float along = clamp(UV.y, 0.0, 1.0);
	// Soft volumetric Fresnel so the plume cone has zero hard edges
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fresnel = pow(clamp(ndotv, 0.0, 1.0), 1.35);

	// Pulsing Mach shock diamonds traveling rapidly down the jet exhaust
	float diamonds = pow(0.5 + 0.5 * sin(along * 24.0 - TIME * 46.0), 3.0) * (1.0 - along);
	float flicker = 0.88 + 0.12 * sin(TIME * 63.0 + along * 9.0);

	float tip_fade = pow(clamp(1.0 - along, 0.0, 1.0), 1.45);
	float root_in = smoothstep(0.0, 0.08, along);

	vec3 col = mix(outer_color, core_color, clamp((1.0 - along * 0.85) * 0.65 + diamonds * 0.85, 0.0, 1.0));
	float intensity = (0.55 + 0.85 * diamonds) * fresnel * tip_fade * root_in * flicker * power;
	// Linear HDR radiance (>1.0) so Forward+ AgX bloom makes Mach shock diamonds glow cleanly
	ALBEDO = col * (1.85 + power * 1.15);
	ALPHA = clamp(intensity, 0.0, 0.95);
}
