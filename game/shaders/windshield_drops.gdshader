shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
#include "res://shaders/surface_noise.gdshaderinc"

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform float replay_time = -1.0;
uniform float rain_intensity = 1.0;

void fragment() {
    float clock = replay_time < 0.0 ? TIME : replay_time;
    vec2 grid = UV * vec2(28.0, 17.0);
    vec2 id = floor(grid);
    float seed = hash12(id);
    float life = fract(clock * mix(0.48, 0.92, seed) + hash12(id + vec2(44.0, 7.0)));
    // Impact flattens briefly; the bead holds, then accelerates aft and leaves a thinning tail.
    float impact = 1.0 - smoothstep(0.0, 0.11, life);
    float sweep = smoothstep(0.24, 0.94, life);
    vec2 center = vec2(mix(0.21, 0.79, hash12(id + vec2(19.0, 21.0))), 0.27 + 0.51 * sweep);
    vec2 d = fract(grid) - center;
    float radius = mix(0.046, 0.131, seed * seed);
    vec2 lens = d / (radius * vec2(0.84 + impact * 0.50, 0.74 + sweep * 0.53));
    float r = length(lens);
    float aa = clamp(length(fwidth(grid)) / radius * 0.65, 0.09, 0.76);
    float bead = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
    float wake = (1.0 - smoothstep(0.09, 0.32 + aa * 0.3, abs(lens.x)))
        * smoothstep(-0.40 * sweep - 0.025, -0.025, d.y) * (1.0 - smoothstep(-0.03, 0.014, d.y)) * sweep;
    float rim = smoothstep(0.40, 0.86, r) * clamp(-lens.y - lens.x * 0.35, 0.0, 1.0);
    float opacity = (bead * 0.84 + wake * 0.33) * smoothstep(0.0, 0.035, life) * (1.0 - smoothstep(0.87, 1.0, life)) * clamp(rain_intensity, 0.0, 1.0);
    vec2 bend = dFdx(grid) * lens.x + dFdy(grid) * lens.y;
    if (opacity < 0.012) {
        discard;
    }

    vec2 offset = clamp(bend * 30.0, vec2(-3.0), vec2(3.0)) / VIEWPORT_SIZE;
    vec3 bg = textureLod(scene_color, SCREEN_UV - offset, 0.0).rgb;
    ALBEDO = bg * (0.59 + 0.18 * wake) + vec3(0.42, 0.49, 0.55) * (rim * 0.78 + impact * 0.16);
    ALPHA = min(0.92, opacity);
}
