shader_type canvas_item;

// Belly Targeting Pod (TGP) optical & FLIR post-process overlay
// flir_mode: 0 = Daylight TV, 1 = WHOT Thermal (White-Hot), 2 = NV-Green Thermal
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform int flir_mode = 1;
uniform float zoom_norm : hint_range(0.0, 1.0) = 0.0;
uniform float laser_active : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 src = texture(screen_texture, uv).rgb;
	float luma = dot(src, vec3(0.299, 0.587, 0.114));

	// Subtle high-frequency sensor grain (stronger at higher zoom)
	float grain = (hash21(floor(uv * vec2(480.0, 270.0)) + floor(TIME * 24.0)) - 0.5) * (0.045 + zoom_norm * 0.035);

	// Subtle CRT/sensor horizontal scanlines
	float scan = sin(uv.y * 540.0 * 3.14159) * 0.018;

	// Optical lens vignette
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered * vec2(1.15, 1.0));
	float vig = 1.0 - smoothstep(0.42, 0.78, dist) * 0.52;

	vec3 out_col = src;
	if (flir_mode == 0) {
		// Daylight Electro-Optical TV: crisp desaturated optics + slight cyan tint
		vec3 tv = mix(vec3(luma), src, 0.78);
		tv = pow(clamp(tv * 1.04, 0.0, 1.0), vec3(0.96));
		out_col = (tv + vec3(grain * 0.45) + scan * 0.5) * vig;
	} else if (flir_mode == 1) {
		// WHOT Thermal FLIR: cooler compressed terrain/sky + blazing white-hot signatures on heated jets & plumes
		float thermal = clamp((luma - 0.14) * 0.72, 0.0, 0.58);
		float hot_boost = smoothstep(0.82, 0.99, luma) * 0.58;
		float val = clamp(thermal + hot_boost + grain + scan, 0.0, 1.0);
		out_col = vec3(val * 0.97, val * 0.99, val) * vig;
	} else {
		// NV-GREEN FLIR: tactical phosphor green thermal with glowing hot aircraft signatures
		float thermal = clamp((luma - 0.12) * 0.72, 0.0, 0.56);
		float hot_boost = smoothstep(0.82, 0.99, luma) * 0.62;
		float val = clamp(thermal + hot_boost + grain + scan, 0.0, 1.0);
		out_col = vec3(val * 0.22 + hot_boost * 0.45, val * 0.99, val * 0.38 + hot_boost * 0.35) * vig;
	}

	// Subtle red-amber optical pulse along outer frame when laser designator is firing
	if (laser_active > 0.5) {
		float border_glow = smoothstep(0.45, 0.72, dist) * (0.08 + 0.04 * sin(TIME * 12.0));
		out_col += vec3(0.85, 0.25, 0.08) * border_glow;
	}

	COLOR = vec4(clamp(out_col, 0.0, 1.0), 1.0);
}
