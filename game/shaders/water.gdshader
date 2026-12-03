shader_type spatial;
#include "res://shaders/surface_noise.gdshaderinc"
#include "res://shaders/water_lighting.gdshaderinc"

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float organic_swell(vec2 xz, float t) {
	// Domain-warped non-orthogonal wave octaves to eliminate mid-distance parallel moire banding
	vec2 warp = vec2(
		valueNoise(xz * 0.0055 + vec2(t * 0.04, -t * 0.03)) - 0.5,
		valueNoise(xz * 0.0055 + vec2(-t * 0.03, t * 0.05) + vec2(19.3, 7.1)) - 0.5
	) * 28.0;
	vec2 p = xz + warp;
	float w1 = sin(dot(p, vec2(0.023, 0.015)) + t * 0.75);
	float w2 = sin(dot(p, vec2(-0.019, 0.029)) - t * 0.62);
	float w3 = sin(dot(p, vec2(0.011, -0.034)) + t * 0.48);
	return (w1 * 0.42 + w2 * 0.35 + w3 * 0.23);
}

void fragment() {
	float footprint = length(fwidth(world_xz));
	float swell_fade = 1.0 - smoothstep(2.0, 16.0, footprint);
	float fine_fade = 1.0 - smoothstep(0.9, 6.5, footprint);

	float swell = organic_swell(world_xz, TIME) * swell_fade;
	float fine_a = valueNoise(world_xz * 0.068 + vec2(TIME * 0.14, -TIME * 0.09));
	float fine_b = valueNoise(world_xz * 0.115 + vec2(-TIME * 0.11, TIME * 0.13) + vec2(11.7, 5.3));
	float fine = mix(0.5, fine_a * 0.6 + fine_b * 0.4, fine_fade);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.6);
	float glint = smoothstep(0.56, 0.86, 0.5 + 0.14 * swell + 0.16 * fine) * (0.35 + 0.65 * fine_fade);

	vec3 deep_teal = vec3(0.055, 0.23, 0.35);
	vec3 bright_teal = vec3(0.13, 0.44, 0.54);
	vec3 sky_mirror = vec3(0.64, 0.86, 0.98);
	vec3 col = mix(deep_teal, bright_teal, clamp(0.45 + 0.16 * swell + 0.14 * (fine - 0.5), 0.0, 1.0));
	col = mix(col, sky_mirror, clamp(fresnel * 0.72, 0.0, 0.80));
	ALBEDO = col;
	ROUGHNESS = mix(0.048 + 0.050 * fine, 0.125, smoothstep(3.0, 24.0, footprint));
	METALLIC = 0.34;
	SPECULAR = 0.98;
	EMISSION = vec3(0.16, 0.28, 0.34) * glint * 0.20;

	if (coastal_reflection) {
		float slope_fade = 1.0 - smoothstep(1.2, 8.5, footprint);
		vec2 slope = coastal_slope(world_xz, TIME, footprint) * 0.45 * slope_fade;
		// Add isotropic noise-based capillary tilt so reflections break up organically without parallel bands
		float eps = 1.6;
		float n0 = valueNoise(world_xz * 0.085 + vec2(TIME * 0.18, -TIME * 0.12));
		float nx = valueNoise((world_xz + vec2(eps, 0.0)) * 0.085 + vec2(TIME * 0.18, -TIME * 0.12));
		float nz = valueNoise((world_xz + vec2(0.0, eps)) * 0.085 + vec2(TIME * 0.18, -TIME * 0.12));
		slope += vec2(n0 - nx, n0 - nz) * 0.22 * fine_fade;

		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(-slope.x, 1.0, -slope.y));
		float c_fres = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 2.5);
		vec3 c_col = mix(vec3(0.045, 0.20, 0.31), vec3(0.11, 0.39, 0.49), clamp(0.45 + 0.14 * swell + c_fres * 0.35, 0.0, 1.0));
		ALBEDO = mix(c_col, sky_mirror, clamp(c_fres * 0.68, 0.0, 0.78));
		METALLIC = 0.32;
		SPECULAR = max(coastal_specular, 0.96);
		ROUGHNESS = mix(0.036 + 0.035 * fine, 0.13, smoothstep(2.5, 22.0, footprint));
		EMISSION = vec3(0.08, 0.15, 0.20) * c_fres * 0.16;
	}
}
