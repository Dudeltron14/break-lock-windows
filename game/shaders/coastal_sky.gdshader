shader_type sky;
#include "res://shaders/surface_noise.gdshaderinc"

uniform vec4 zenith : source_color = vec4(0.10, 0.16, 0.32, 1.0);
uniform vec4 haze_tint : source_color = vec4(0.56, 0.40, 0.42, 1.0);
uniform vec4 sun_tint : source_color = vec4(1.0, 0.65, 0.38, 1.0);
uniform vec3 sun_dir = vec3(-1.0, 0.0, 0.0);
uniform float sun_gain = 0.0;
uniform float twilight = 0.0;
uniform float cloud_fill = 1.0;
uniform float star_gain = 0.0;
uniform bool storm = false;
uniform float storm_blend = 0.0;
uniform sampler2D star_map : source_color, filter_linear, repeat_disable;

float cirrus_fbm(vec2 uv) {
    float f = 0.56 * valueNoise(uv);
    f += 0.28 * valueNoise(uv * 2.07 + vec2(3.7, 1.9));
    f += 0.16 * valueNoise(uv * 4.31 + vec2(8.3, 5.1));
    return f;
}

vec3 clear_sky(vec3 d, float above, bool cubemap_pass, vec2 sky_uv) {
    float towards_sun = clamp(dot(d, sun_dir), 0.0, 1.0);
    float daylight = clamp(1.0 - star_gain, 0.0, 1.0);

    // Three-band Rayleigh-style sky dome: luminous horizon -> crisp mid-sky -> deep zenith.
    vec3 mid_sky = mix(haze_tint.rgb, zenith.rgb, 0.48) + vec3(0.03, 0.07, 0.12) * daylight * (1.0 - twilight);
    float h_blend = smoothstep(0.0, 0.22, above);
    float z_blend = pow(smoothstep(0.10, 0.82, above), 0.72);
    vec3 base = mix(haze_tint.rgb, mid_sky, h_blend);
    base = mix(base, zenith.rgb, z_blend);

    // Subtle horizon glow + solar aureole + Mie scattering band.
    float halo = pow(towards_sun, 8.0);
    float tight_halo = pow(towards_sun, 42.0);
    float band = exp(-above * 11.0) * pow(towards_sun, 4.0);
    float disc = smoothstep(0.99993, 0.99998, towards_sun);
    // Clamp solar disc HDR intensity in the radiance cubemap pass to prevent specular fireflies on smooth water.
    float disc_gain = cubemap_pass ? 1.2 : 8.0;
    vec3 warm = sun_tint.rgb * sun_gain * (0.18 * halo + 0.22 * tight_halo + 0.46 * twilight * band + disc_gain * disc);

    // Soft, sunlit high-altitude cirrus wisps (bright ivory in daylight, warm apricot at dusk/dawn, faint at night).
    vec2 drift = vec2(TIME * 0.0022, TIME * 0.0009);
    vec2 p = d.xz / (above + 0.22) * vec2(2.1, 2.5) + drift;
    vec2 warp = vec2(valueNoise(p * 0.85 + vec2(1.4, 2.7)), valueNoise(p * 0.85 + vec2(6.2, 4.1))) - 0.5;
    float n = cirrus_fbm(p + warp * 0.65);
    float wisps = smoothstep(0.55, 0.82, n) * smoothstep(0.09, 0.34, above) * 0.36;

    vec3 day_cloud = mix(mix(zenith.rgb, vec3(0.84, 0.89, 0.95), 0.68), vec3(0.98, 0.98, 1.0), smoothstep(0.55, 0.80, n));
    vec3 dusk_cloud = mix(vec3(0.66, 0.56, 0.62), sun_tint.rgb * 1.05, 0.40 + 0.55 * halo);
    vec3 night_cloud = vec3(0.08, 0.12, 0.22);
    vec3 cloud_col = mix(day_cloud, dusk_cloud, clamp(twilight * 0.85, 0.0, 1.0));
    cloud_col = mix(cloud_col, night_cloud, star_gain);

    vec3 upper = mix(base, cloud_col, wisps * cloud_fill) + warm;
    // Stars stay completely invisible during daytime and only begin emerging at dusk as the sun dips near the horizon.
    float dusk_star_mask = smoothstep(0.22, 0.55, star_gain) * smoothstep(0.10, -0.04, sun_dir.y);
    upper += texture(star_map, sky_uv).rgb * dusk_star_mask * (1.0 - wisps * 0.8) * smoothstep(0.0, 0.14, above);
    return mix(haze_tint.rgb, upper, smoothstep(-0.035, 0.025, d.y));
}

void sky() {
    vec3 d = EYEDIR;
    float above = max(d.y, 0.0);
    float s_mix = storm ? 1.0 : clamp(storm_blend, 0.0, 1.0);
    if (s_mix <= 0.001) {
        COLOR = clear_sky(d, above, AT_CUBEMAP_PASS, SKY_COORDS);
    } else {
        // Reuse the cirrus noise for a much lower, thicker cloud ceiling.
        vec2 p = d.xz / (above + 0.16) * 2.3 + TIME * vec2(0.018, -0.007);
        float ceiling = cirrus_fbm(p + vec2(valueNoise(p * 0.55), valueNoise(p * 0.55 + 7.0)));
        vec3 cover = mix(zenith.rgb * 0.50, mix(zenith.rgb, haze_tint.rgb, 0.70), smoothstep(0.23, 0.78, ceiling));
        vec3 storm_col = mix(haze_tint.rgb, cover, smoothstep(0.0, 0.23, above));
        if (s_mix >= 0.999) {
            COLOR = storm_col;
        } else {
            COLOR = mix(clear_sky(d, above, AT_CUBEMAP_PASS, SKY_COORDS), storm_col, s_mix);
        }
    }
}
