shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
#include "res://shaders/surface_noise.gdshaderinc"

uniform float replay_time = -1.0;
uniform float rain_intensity = 1.0;

// ponytail: one depth-tested rain sheet; use world particles if true rain parallax matters.
void vertex() {
    vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
    POSITION = vec4(VERTEX.xy * 2.0, clip.z / clip.w, 1.0);
}

float streaks(vec2 uv, vec2 grid, float speed) {
    float clock = replay_time < 0.0 ? TIME : replay_time;
    vec2 p = vec2(uv.x - 0.27 * uv.y, uv.y - clock * speed) * grid;
    vec2 id = floor(p);
    float seed = hash12(id);
    vec2 f = fract(p) - vec2(mix(0.23, 0.77, hash12(id + vec2(52.0, 1.0))), 0.5);
    float aa = fwidth(p.x);
    float width = 1.0 - smoothstep(0.015, max(0.018, aa * 0.65), abs(f.x));
    float tail = smoothstep(-0.36, 0.23, f.y) * (1.0 - smoothstep(0.23, 0.38, f.y));
    return width * tail * smoothstep(0.66, 1.0, seed);
}

void fragment() {
    vec2 uv = vec2(UV.x * VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, UV.y);
    float rain = 0.34 * streaks(uv, vec2(70.0, 41.0), 1.08);
    rain += 0.46 * streaks(uv + vec2(0.31, 0.13), vec2(37.0, 25.0), 1.65);
    ALBEDO = vec3(0.49, 0.64, 0.81);
    ALPHA = rain * clamp(rain_intensity, 0.0, 1.0) * (1.0 - 0.86 * smoothstep(0.70, 0.95, UV.y));
}
