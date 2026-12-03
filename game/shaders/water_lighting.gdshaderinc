uniform bool coastal_reflection = false;
uniform float coastal_specular : hint_range(0.0, 1.0) = 0.53;
uniform float coastal_waves : hint_range(0.0, 1.5) = 1.0;

vec2 coastal_slope(vec2 xz, float time, float footprint) {
    vec2 a = vec2(0.21, 0.098);
    vec2 b = vec2(-0.115, 0.33);
    float da = cos(dot(xz, a) + 1.21 * time) * 0.24 * (1.0 - smoothstep(2.5, 12.0, footprint));
    float db = cos(dot(xz, b) - 1.49 * time) * 0.12 * (1.0 - smoothstep(1.0, 6.0, footprint));
    return (da * a + db * b) * coastal_waves;
}
