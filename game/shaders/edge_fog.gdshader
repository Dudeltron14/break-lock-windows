shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 tint : source_color = vec4(0.85, 0.9, 0.9, 1.0);
varying vec3 world_position;

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    ALBEDO = tint.rgb;
    float distance_fade = smoothstep(0.0, 600.0, distance(world_position, CAMERA_POSITION_WORLD));
    float height_fade = smoothstep(0.0, 0.65, UV.y);
    float end_fade = smoothstep(0.0, 0.12, UV.x) * smoothstep(0.0, 0.12, 1.0 - UV.x);
    float variation = 0.92 + 0.08 * sin(world_position.y * 0.004 + (world_position.x + world_position.z) * 0.001);
    ALPHA = 0.30 * distance_fade * height_fade * end_fade * variation;
}
