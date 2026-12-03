shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
#include "res://shaders/surface_noise.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.9, 0.94, 1.0, 1.0);

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float ragged = (valueNoise(UV * 7.0) - 0.5) * 0.22;
    float shape = 1.0 - smoothstep(0.49, 0.96, length(p) + ragged);
    float wisps = 0.64 + 0.36 * valueNoise(UV * 12.0 + vec2(TIME * 0.002, 0.0));
    ALBEDO = tint.rgb;
    ALPHA = shape * wisps * 0.48;
}
