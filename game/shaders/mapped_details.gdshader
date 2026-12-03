shader_type spatial;

uniform sampler2D surface_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 base_color : source_color = vec4(1.0);
uniform int kind = 0; // 0 asphalt, 1 dirt trail, 2 stucco wall, 3 tiled roof
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
    float facade_x = abs(world_normal.x) > abs(world_normal.z) ? world_pos.z : world_pos.x;
    vec2 uv = kind == 2 ? vec2(facade_x, world_pos.y) * 0.20 : world_pos.xz * (kind == 3 ? 0.11 : 0.08);
    float grain = texture(surface_tex, uv).r;
    ALBEDO = base_color.rgb * (0.58 + 0.55 * grain);
    if (kind == 2) {
        // Inferred schematic windows: mapped OSM footprint, not observed facade geometry.
        float u = abs(fract(facade_x / 3.2) - 0.5);
        float v = abs(fract(world_pos.y / 3.2) - 0.5);
        float window = (1.0 - smoothstep(0.14, 0.18 + fwidth(u), u)) *
                       (1.0 - smoothstep(0.17, 0.21 + fwidth(v), v));
        ALBEDO = mix(ALBEDO, vec3(0.025, 0.055, 0.075), 0.78 * window);
    }
    ROUGHNESS = kind == 2 ? 0.85 : 0.92 - 0.10 * grain;
}
