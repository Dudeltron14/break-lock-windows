shader_type spatial;
#include "res://shaders/surface_noise.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 paint;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
    paint = COLOR;
}
void fragment() {
    // Real DEM geometry stays unchanged; tilted sedimentary cliff strata + bright pebble shores + sunlit sage/pine.
    float broad = valueNoise(world_pos.xz * 0.003);
    float footprint = length(fwidth(world_pos.xz));
    float fine = valueNoise(world_pos.xz * 0.025);
    fine = mix(0.5, fine, 1.0 - smoothstep(14.0, 65.0, footprint));
    float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
    // Angled sedimentary rock strata bands on coastal cliffs
    float tilt_h = world_pos.y + world_pos.x * 0.16 - world_pos.z * 0.12;
    float strata_wave = sin(tilt_h * 0.18 + broad * 4.5) * 0.5 + 0.5;
    vec3 gravel_shore = vec3(0.68, 0.65, 0.58);
    vec3 sage = vec3(0.24, 0.42, 0.24);
    vec3 pine_high = vec3(0.18, 0.34, 0.20);
    vec3 rock_slate = vec3(0.42, 0.41, 0.39);
    vec3 rock_ochre = vec3(0.56, 0.47, 0.36);
    vec3 stone = mix(rock_slate, rock_ochre, smoothstep(0.25, 0.78, strata_wave));
    vec3 veg = mix(sage, pine_high, smoothstep(80.0, 380.0, world_pos.y));
    vec3 surface = mix(gravel_shore, veg, smoothstep(4.0, 32.0, world_pos.y + (broad - 0.5) * 18.0));
    surface = mix(surface, stone, smoothstep(0.22, 0.54, slope + (broad - 0.5) * 0.14));
    // Crisp light alpine ridge highlights on highest coastal peaks
    surface = mix(surface, vec3(0.76, 0.78, 0.80), 0.36 * smoothstep(460.0, 820.0, world_pos.y) * (1.0 - slope * 0.6));
    ALBEDO = mix(paint.rgb * 0.62, surface, 0.84) * (0.86 + 0.24 * broad + 0.16 * (fine - 0.5));
    ROUGHNESS = 0.86 - 0.12 * fine;
}
