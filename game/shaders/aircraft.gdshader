shader_type spatial;
#include "res://shaders/surface_noise.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform float base_roughness : hint_range(0.0, 1.0) = 0.55;
uniform float base_metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy : hint_range(0.0, 16.0) = 0.0;
varying vec3 model_pos;

void vertex() {
    model_pos = VERTEX;
}
void fragment() {
    // Preserve each GLB panel's original livery and canopy material.
    float grain = valueNoise(model_pos.xz * 4.5);
    float footprint = length(fwidth(model_pos.xz));
    float seam = 1.0 - smoothstep(0.025, 0.06 + footprint, abs(fract(model_pos.z * 1.6) - 0.5) / 1.6);
    ALBEDO = base_color.rgb * (0.92 + 0.14 * grain) * (1.0 - 0.12 * seam);
    ROUGHNESS = clamp(base_roughness + 0.08 * (grain - 0.5), 0.12, 0.95);
    METALLIC = base_metallic;
    EMISSION = emission_color * emission_energy;
}
