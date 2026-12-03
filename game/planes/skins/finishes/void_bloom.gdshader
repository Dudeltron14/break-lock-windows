shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

#include "void_field.gdshaderinc"

uniform sampler2D livery : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 shadow_pigment : source_color = vec4(.045, .025, .16, 1.0);
uniform vec4 plum_pigment : source_color = vec4(.28, .105, .61, 1.0);
uniform vec4 violet_pigment : source_color = vec4(.39, .43, .88, 1.0);
uniform vec4 vein_pigment : source_color = vec4(.73, .77, 1.0, 1.0);
uniform vec4 ember_pigment : source_color = vec4(1.0, .43, .11, 1.0);
uniform float phase_offset = 0.0;
uniform float layer_depth : hint_range(0.0, 1.5, .01) = 1.0;

void fragment() {
    vec3 ink = texture(livery, UV).rgb;
    // The baked registration plates are low-chroma; only the purple paint receives the effect.
    float paint = smoothstep(.16, .50, (ink.b - ink.g) / max(ink.b, .015));
    // The airframe is a moving mask over a fixed screen-space pattern, not scrolling mesh UVs.
    vec2 plate = (SCREEN_UV - .5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0) * 15.0;
    float phase = mod(TIME, 12.0) * (TAU / 12.0) + phase_offset;
    vec3 eye = normalize(VIEW);
    vec3 shell = normalize(NORMAL);
    shell *= dot(shell, eye) < 0.0 ? -1.0 : 1.0;
    float facing = clamp(dot(shell, eye), 0.0, 1.0);
    vec3 into_coat = refract(-eye, shell, .69);
    // Shift within the pattern only. The hull remains opaque; markings keep their mesh UVs.
    vec2 shift = (into_coat.xy / max(.58, -into_coat.z) + eye.xy / max(.58, eye.z))
        * vec2(2.7, -2.7) * layer_depth;
    vec4 f = voidField(plate, shift, phase);
    vec2 sparks = voidSpecks(plate + .72 * shift, phase);
    float ember = sparks.y * (.92 + .08 * sin(phase + .8));
    vec3 pigment = mix(shadow_pigment.rgb, plum_pigment.rgb, f.x);
    pigment = mix(pigment, violet_pigment.rgb, f.y * .57);
    pigment = mix(pigment, vein_pigment.rgb, f.z * .42 + sparks.x * .19);
    float coat = min(layer_depth, 1.0) * paint;
    float grazing = pow(1.0 - facing, 3.0);
    pigment *= 1.0 - coat * (.25 * (1.0 - f.x) + .16 * grazing);
    ALBEDO = mix(ink, mix(pigment, ember_pigment.rgb, ember * .96), paint);
    EMISSION = paint * ((pigment * (.02 + .09 * f.y)
        + vein_pigment.rgb * (.34 * f.z + .16 * sparks.x)) * (1.0 - ember)
        + ember_pigment.rgb * ember * 1.55);
    ROUGHNESS = mix(.59, .23 + .06 * f.w, paint) - .075 * coat;
    METALLIC = .24 * paint;
    SPECULAR = mix(.42, .58, paint);
    CLEARCOAT = .52 * coat;
    CLEARCOAT_ROUGHNESS = .23;
}
