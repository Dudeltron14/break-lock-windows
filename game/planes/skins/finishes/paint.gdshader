shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

#include "paint_noise.gdshaderinc"
#include "res://shaders/animated_livery.gdshaderinc"

uniform bool animate_livery = true;
uniform sampler2D livery : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 paint_tint : source_color = vec4(1.0);
uniform int finish : hint_enum("Candy Clearcoat", "Ice Ceramic", "Electrolume", "Anodized Silk", "Jade and Brass", "Pearl Enamel") = 0;
uniform float source_roughness = 0.55;
uniform float source_metallic = 0.1;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.8;
uniform vec4 violet : source_color = vec4(0.29, 0.075, 0.55, 1.0);
uniform vec4 cyan : source_color = vec4(0.19, 0.83, 1.0, 1.0);
uniform vec4 brass : source_color = vec4(0.82, 0.48, 0.13, 1.0);
uniform vec4 copper : source_color = vec4(0.89, 0.31, 0.13, 1.0);

void fragment() {
    vec3 paint = texture(livery, UV).rgb * paint_tint.rgb;
    vec3 detail = texture(detail_map, UV).rgb;
    vec2 footprint = fwidth(UV);
    float pixel_span = max(footprint.x, footprint.y);
    float near_detail = 1.0 - smoothstep(0.002, 0.009, pixel_span);
    float grain = (hash12(UV * 420.0) - 0.5) * (1.0 - smoothstep(0.001, 0.004, pixel_span));
    float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.6);
    float satin = sin((UV.y + 0.38 * UV.x) * 390.0) * (1.0 - smoothstep(0.004, 0.010, pixel_span));
    float mask = detail.b;
    float roughness = source_roughness;
    float metalness = source_metallic;
    float specular = 0.48;
    vec3 emission = vec3(0.0);
    vec3 color = paint;
    if (finish == 0) {
        // Translucent candy-red paint over fine aluminum flakes; the stripes stay satin.
        float red = smoothstep(0.05, 0.23, paint.r - paint.g);
        color = paint * mix(0.96, 0.70 + 0.34 * rim + 0.19 * grain, red);
        color += vec3(0.16, 0.045, 0.015) * rim * red;
        roughness = mix(0.44, 0.22 + 0.08 * mask, red);
        metalness = mix(0.08, 0.28, red);
        specular = 0.73;
    } else if (finish == 1) {
        // Matte ceramic with cold speckling and slightly raised orange enamel panels.
        float orange = smoothstep(0.06, 0.27, paint.r - paint.b);
        color = paint * (0.79 + 0.10 * grain + 0.14 * mask);
        color += cyan.rgb * rim * (1.0 - orange) * 0.045;
        roughness = mix(0.78 - 0.13 * mask, 0.36, orange);
        metalness = 0.04;
    } else if (finish == 2) {
        // Purple-black composite; only the inlaid contacts and colored circuits emit.
        float trace = smoothstep(0.16, 0.44, max(paint.b, paint.g) - min(paint.r, paint.g));
        float weave = smoothstep(-0.45, 0.45, satin) * near_detail;
        color = paint * (0.52 + 0.28 * weave + 0.20 * mask);
        color += violet.rgb * rim * (0.09 + 0.20 * mask);
        emission = 0.26 * trace * paint + cyan.rgb * (0.075 * detail.g + 0.045 * rim * mask);
        roughness = 0.31 + 0.17 * weave;
        metalness = 0.34;
        if (animate_livery) {
            emission += animated_livery(UV, TIME, paint, detail);
        }
    } else if (finish == 3) {
        // Warm anodized metal with directional brushing and a copper-to-violet grazing shift.
        color = paint * (0.76 + 0.14 * satin + 0.19 * mask);
        color = mix(color, mix(copper.rgb, violet.rgb, rim), rim * 0.48);
        roughness = clamp(0.39 + 0.09 * satin - 0.08 * mask, 0.24, 0.54);
        metalness = 0.54;
        specular = 0.67;
    } else if (finish == 4) {
        // Gold seams and shaded jade mineral clouds rather than a flat green fill.
        float gold = smoothstep(0.09, 0.29, paint.r - paint.b);
        float ribbon = sin(43.0 * UV.y + 8.0 * sin(12.0 * UV.x + 6.0 * UV.y));
        color = mix(paint * (0.72 + 0.15 * ribbon + 0.12 * mask) + cyan.rgb * rim * 0.075,
                    mix(paint, brass.rgb, 0.38) * (1.0 + 0.30 * rim), gold);
        roughness = mix(0.49 + 0.055 * ribbon, 0.23, gold);
        metalness = mix(0.12, 0.67, gold);
    } else {
        // Screen-printed enamel with an angle-dependent pearl flare on the lighter panels.
        float paper = smoothstep(0.28, 0.70, max(paint.r, max(paint.g, paint.b)));
        color = paint * (0.88 + 0.13 * mask + 0.13 * grain);
        color = mix(color, mix(violet.rgb, cyan.rgb, rim), 0.25 * rim * paper);
        roughness = mix(0.58, 0.30, paper) + 0.11 * detail.r;
        metalness = 0.12;
        specular = 0.66;
    }
    // Ink and fasteners are selectively stamped in a packed, mipmapped data map.
    float strength = detail_strength * mix(0.60, 1.0, near_detail);
    color *= 1.0 - detail.r * strength * 0.46;
    color = mix(color, mix(color, vec3(0.72), 0.62), detail.g * strength * 0.65);
    ALBEDO = clamp(color, vec3(0.0), vec3(1.0));
    ROUGHNESS = clamp(mix(source_roughness, roughness, 0.91) + 0.09 * detail.r, 0.12, 0.93);
    METALLIC = clamp(mix(source_metallic, metalness, 0.92), 0.0, 1.0);
    SPECULAR = specular;
    EMISSION = emission;
}
