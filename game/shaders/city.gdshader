shader_type spatial;
uniform vec4 tint : source_color = vec4(0.4,0.6,0.7,1.0);
uniform float neon = 0.0;
varying vec3 world;
varying vec3 normal_world;
void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    normal_world = normalize((MODEL_MATRIX * vec4(NORMAL,0.0)).xyz);
}
void fragment() {
    float horizontal = abs(normal_world.x) > abs(normal_world.z) ? world.z : world.x;
    vec2 grid = vec2(horizontal,world.y)/vec2(12.0,9.0);
    vec2 panel = abs(fract(grid)-0.5);
    vec2 pixel = max(fwidth(grid),vec2(0.005));
    vec2 panes = 1.0-smoothstep(vec2(0.34)-pixel,vec2(0.34)+pixel,panel);
    float window = mix(panes.x*panes.y,0.46,smoothstep(0.3,0.8,max(pixel.x,pixel.y)));
    window *= 1.0-step(0.5,abs(normal_world.y));
    ALBEDO = mix(tint.rgb*0.28,vec3(0.015,0.045,0.065),window*0.8);
    EMISSION = vec3(0.18,0.7,0.9)*window*neon;
    ROUGHNESS = 0.42;
}
