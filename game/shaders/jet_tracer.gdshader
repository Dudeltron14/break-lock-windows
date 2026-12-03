shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 halo_color : source_color = vec4(1.0, 0.55, 0.14, 1.0);

void vertex() {
    // Face the viewer around the flight axis, not across it. Keep model scale for warmup.
    vec3 origin = MODELVIEW_MATRIX[3].xyz;
    vec3 axis = MODELVIEW_MATRIX[1].xyz;
    vec3 side = cross(axis, -origin);
    side = dot(side, side) > 1e-12 ? normalize(side) : normalize(MODELVIEW_MATRIX[0].xyz);
    MODELVIEW_MATRIX[0] = vec4(side * length(MODELVIEW_MATRIX[0].xyz) * 2.4, 0.0);
}

void fragment() {
    float along = 1.0 - UV.y; // 0 at the moving head, 1 at the tail.
    float across = abs(UV.x * 2.0 - 1.0) / mix(1.0, 0.25, along);
    float streak = smoothstep(0.0, 0.10, along) * (1.0 - smoothstep(0.24, 1.0, along));
    float core = 1.0 - smoothstep(0.09, 0.34, across);
    float halo = 1.0 - smoothstep(0.08, 0.58, across);
    float fringe = 1.0 - smoothstep(0.0, 1.0, across);
    ALBEDO = halo_color.rgb * (1.1 + halo * 1.5) + vec3(1.0, 0.96, 0.79) * (core * 3.8);
    ALPHA = streak * (core * 0.66 + halo * 0.24 + fringe * 0.10);
}
