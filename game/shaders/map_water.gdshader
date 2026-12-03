shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/surface_noise.gdshaderinc"
#include "res://shaders/water_lighting.gdshaderinc"

uniform vec3 deep_color : source_color = vec3(0.055, 0.22, 0.34);
uniform vec3 shallow_color : source_color = vec3(0.13, 0.44, 0.53);
uniform float wave_scale = 0.015;
uniform float wave_speed = 0.35;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float organic_wave(vec2 xz, float t) {
	vec2 warp = vec2(
		valueNoise(xz * 0.0048 + vec2(t * 0.04, -t * 0.03)) - 0.5,
		valueNoise(xz * 0.0048 + vec2(-t * 0.025, t * 0.045) + vec2(13.7, 27.1)) - 0.5
	) * 34.0;
	vec2 p = xz + warp;
	float w1 = sin(dot(p, vec2(0.021, 0.014)) + t * 0.80);
	float w2 = sin(dot(p, vec2(-0.017, 0.027)) - t * 0.64);
	float w3 = sin(dot(p, vec2(0.010, -0.031)) + t * 0.52);
	return w1 * 0.42 + w2 * 0.34 + w3 * 0.24;
}

void fragment() {
	float footprint = length(fwidth(v_world_pos.xz));
	float swell_fade = 1.0 - smoothstep(2.0, 15.0, footprint);
	float fine_fade = 1.0 - smoothstep(0.9, 6.5, footprint);

	float w = organic_wave(v_world_pos.xz, TIME) * swell_fade;
	float n0 = valueNoise(v_world_pos.xz * 0.072 + vec2(TIME * 0.16, -TIME * 0.11));
	float n1 = valueNoise(v_world_pos.xz * 0.125 + vec2(-TIME * 0.10, TIME * 0.14) + vec2(9.1, 4.7));
	float fine = mix(0.5, n0 * 0.6 + n1 * 0.4, fine_fade);

	// Distance-filtered isotropic capillary normal perturbation (zero mid-distance parallel moire!)
	vec2 slope = vec2(0.0);
	if (fine_fade > 0.01) {
		float eps = 1.8;
		float nx = valueNoise((v_world_pos.xz + vec2(eps, 0.0)) * 0.072 + vec2(TIME * 0.16, -TIME * 0.11));
		float nz = valueNoise((v_world_pos.xz + vec2(0.0, eps)) * 0.072 + vec2(TIME * 0.16, -TIME * 0.11));
		slope += vec2(n0 - nx, n0 - nz) * 0.26 * fine_fade;
	}
	if (coastal_reflection) {
		float c_fade = 1.0 - smoothstep(1.2, 8.0, footprint);
		slope += coastal_slope(v_world_pos.xz, TIME, footprint) * 0.35 * c_fade;
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(-slope.x, 1.0, -slope.y));

	float fresnel = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 2.5);
	vec3 sky_refl = vec3(0.64, 0.86, 0.98);
	vec3 col = mix(deep_color, shallow_color, clamp(0.40 + w * 0.15 + (fine - 0.5) * 0.12 + fresnel * 0.36, 0.0, 1.0));
	col = mix(col, sky_refl, clamp(fresnel * 0.72, 0.0, 0.80));
	ALBEDO = col;
	ROUGHNESS = mix(0.034 + 0.032 * fine, 0.125, smoothstep(2.5, 22.0, footprint));
	METALLIC = 0.34;
	SPECULAR = max(coastal_specular, 0.96);
}
