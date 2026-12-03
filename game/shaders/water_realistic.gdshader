shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/water_lighting.gdshaderinc"

uniform vec3 deep_color : source_color = vec3(0.055, 0.22, 0.34);
uniform vec3 shallow_color : source_color = vec3(0.13, 0.44, 0.53);
uniform float wave_scale = 0.015;
uniform float wave_speed = 0.35;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv1 = v_world_pos.xz * wave_scale + vec2(TIME * wave_speed, TIME * wave_speed * 0.6);
	vec2 uv2 = v_world_pos.xz * (wave_scale * 1.9) - vec2(TIME * wave_speed * 0.8, -TIME * wave_speed * 0.5);
	float w = sin(uv1.x * 6.283) * cos(uv1.y * 6.283) * 0.5 + sin(uv2.x * 6.283 + uv2.y * 6.283) * 0.5;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	vec3 sky_refl = vec3(0.64, 0.86, 0.98);
	vec3 col = mix(deep_color, shallow_color, clamp(0.38 + w * 0.20 + fresnel * 0.38, 0.0, 1.0));
	col = mix(col, sky_refl, clamp(fresnel * 0.74, 0.0, 0.82));
	ALBEDO = col;
	ROUGHNESS = 0.028 + abs(w) * 0.032;
	METALLIC = 0.36;
	SPECULAR = 0.98;
	if (coastal_reflection) {
		float footprint = length(fwidth(v_world_pos.xz));
		vec2 slope = coastal_slope(v_world_pos.xz, TIME, footprint) * 0.60;
		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(-slope.x, 1.0, -slope.y));
		float coastal_fresnel = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 2.4);
		float filtered_wave = w * (1.0 - smoothstep(2.0, 10.0, footprint));
		vec3 c_col = mix(deep_color, shallow_color, clamp(0.38 + filtered_wave * 0.20 + coastal_fresnel * 0.42, 0.0, 1.0));
		ALBEDO = mix(c_col, sky_refl, clamp(coastal_fresnel * 0.70, 0.0, 0.80));
		METALLIC = 0.34;
		SPECULAR = max(coastal_specular, 0.96);
		ROUGHNESS = mix(0.026 + 0.028 * abs(filtered_wave), 0.10, smoothstep(3.0, 27.0, footprint));
	}
}
