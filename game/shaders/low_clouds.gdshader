shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_default, cull_disabled;
#include "res://shaders/surface_noise.gdshaderinc"

uniform vec4 lit_tint : source_color = vec4(0.98, 0.96, 0.92, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.62, 0.69, 0.80, 1.0);
uniform vec4 haze_tint : source_color = vec4(0.72, 0.78, 0.84, 1.0);
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.42;

varying vec4 v_custom;
varying float v_cam_dist;

void vertex() {
    v_custom = INSTANCE_CUSTOM;
    vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    v_cam_dist = length(CAMERA_POSITION_WORLD - world_pos);
}

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float seed = v_custom.x;
    float layer_lit = clamp(v_custom.y, 0.0, 1.0);
    float density_scale = v_custom.z > 0.01 ? v_custom.z : 1.0;

    // Soft misty marine-layer breakup so low coastal banks blend smoothly with the horizon haze.
    vec2 n_uv = UV * 3.8 + vec2(seed * 13.7 + TIME * 0.0012, seed * 7.3);
    float n1 = valueNoise(n_uv);
    float n2 = valueNoise(n_uv * 2.15 + vec2(3.1, 5.7));
    float noise = 0.68 * n1 + 0.32 * n2;
    float radial = length(p) + (noise - 0.5) * 0.38;
    float core = 1.0 - smoothstep(0.14, 0.96, radial);
    float wisp = 0.68 + 0.32 * n2;

    // Gentle near-camera fade so flying through a bank never pops, plus distance haze blend.
    float near_fade = smoothstep(35.0, 160.0, v_cam_dist);
    float dist_haze = smoothstep(1800.0, 7500.0, v_cam_dist) * 0.65;

    float lit_mix = clamp(layer_lit * 0.60 + (1.0 - UV.y) * 0.22 + (n1 - 0.5) * 0.18, 0.0, 1.0);
    vec3 col = mix(shade_tint.rgb, lit_tint.rgb, lit_mix);
    col = mix(col, haze_tint.rgb, dist_haze);

    ALBEDO = col;
    ALPHA = clamp(core * wisp * cloud_opacity * density_scale * near_fade, 0.0, 0.62);
}
