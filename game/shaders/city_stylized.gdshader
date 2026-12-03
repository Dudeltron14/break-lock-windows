shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D photo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D facade_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D vegetation_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 palette_0 : source_color = vec4(0.65, 0.62, 0.60, 1.0);
uniform vec4 palette_1 : source_color = vec4(0.68, 0.62, 0.58, 1.0);
uniform vec4 palette_2 : source_color = vec4(0.62, 0.64, 0.68, 1.0);
uniform vec4 palette_3 : source_color = vec4(0.70, 0.63, 0.58, 1.0);
uniform vec4 vegetation_color : source_color = vec4(0.22, 0.45, 0.18, 1.0);
uniform float ground_height = 0.0;
varying vec3 world_position;

vec3 rgb_to_hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

float hash2(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 facade_detail(vec2 p) {
    // ponytail: fixed world-space blocks are not building segmentation; use
    // authored building masks if windows must align to captured structures.
    vec2 block = floor(vec2(p.x / 28.0, world_position.y / 160.0));
    float style = hash2(block);
    vec3 base = style < 0.25 ? palette_0.rgb : (style < 0.5 ? palette_1.rgb : (style < 0.75 ? palette_2.rgb : palette_3.rgb));
    base *= mix(0.82, 1.18, hash2(block + 19.0));
    float width = mix(2.1, 3.8, hash2(block + 7.0));
    float floor_height = mix(3.0, 4.3, hash2(block + 31.0));
    vec2 grid = vec2(p.x / width, p.y / floor_height);
    vec2 cell = fract(grid);
    vec2 edge = min(cell, 1.0 - cell);
    vec2 aa = max(fwidth(grid), vec2(0.001));
    float window = smoothstep(0.13, 0.13 + aa.x, edge.x) * smoothstep(0.19, 0.19 + aa.y, edge.y);
    float glass = hash2(floor(grid) + block * 13.0);
    vec3 glass_color = mix(base * 0.48, vec3(0.32, 0.42, 0.48), 0.5 + glass * 0.25);
    vec3 result = mix(base, glass_color, window * 0.78);
    float mullion = 1.0 - smoothstep(0.012, 0.012 + aa.x, abs(cell.x - 0.5));
    result = mix(result, base * 0.8, mullion * window * 0.7);
    float sill = 1.0 - smoothstep(0.035, 0.035 + aa.y, abs(cell.y - 0.12));
    result = mix(result, base * 1.12, sill * 0.5);
    vec3 grain = texture(facade_tex, p / 16.0).rgb;
    return result * mix(vec3(1.0), grain * 1.25, 0.12);
}

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    // Face derivatives also work on captured surfaces that have no vertex normals.
    vec3 face_view = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
    NORMAL = face_view;
    vec3 n = abs(normalize((INV_VIEW_MATRIX * vec4(face_view, 0.0)).xyz));
    vec2 weights = n.xz / max(n.x + n.z, 0.0001);
    vec3 facade = facade_detail(world_position.zy) * weights.x + facade_detail(world_position.xy) * weights.y;
    vec3 ground = texture(ground_tex, world_position.xz / 24.0).rgb;
    vec3 vegetation = texture(vegetation_tex, world_position.xz / 18.0).rgb;
    // Sample raw photogrammetry reference texture
    vec4 photo_raw = texture(photo_tex, UV);
    vec3 photo_rgb = photo_raw.rgb;
    float photo_lum = dot(photo_rgb, vec3(0.299, 0.587, 0.114));

    // Retinex Shadow De-lighting: lift deep canyon shadows and neutralize blue skylight cast
    float shadow_thresh = 155.0 / 255.0;
    vec3 delit_rgb = photo_rgb;
    if (photo_lum > 0.015 && photo_lum < shadow_thresh) {
        float lum_lifted = shadow_thresh * pow(photo_lum / shadow_thresh, 0.55);
        vec3 lifted = photo_rgb * (lum_lifted / max(photo_lum, 0.001));
        float blue_excess = max(0.0, lifted.b - lifted.r);
        float shadow_depth = clamp((shadow_thresh - photo_lum) / shadow_thresh, 0.0, 1.0);
        delit_rgb = mix(lifted, vec3(lum_lifted), 0.35 * shadow_depth * blue_excess);
    }

    // Real-time Foliage Classification from photogrammetry reference
    // 1. Excess Green Index: ExG = (2G - R - B) / (R + G + B)
    float rgb_sum = delit_rgb.r + delit_rgb.g + delit_rgb.b;
    float exg = rgb_sum > 0.02 ? (2.0 * delit_rgb.g - delit_rgb.r - delit_rgb.b) / rgb_sum : 0.0;

    // 2. HSV foliage hue [65°, 160°] and saturation threshold (> 0.16)
    vec3 hsv = rgb_to_hsv(delit_rgb);
    float hue_deg = hsv.x * 360.0;
    float hue_mask = smoothstep(55.0, 68.0, hue_deg) * (1.0 - smoothstep(155.0, 168.0, hue_deg));
    float sat_mask = smoothstep(0.14, 0.20, hsv.y);
    float val_mask = smoothstep(0.08, 0.16, hsv.z);
    float exg_mask = smoothstep(0.03, 0.09, exg);
    float foliage_chroma = hue_mask * sat_mask * val_mask * exg_mask;

    // 3. Normal slope inclination (dome/canopy vs sheer vertical facade)
    float slope_mask = smoothstep(0.25, 0.65, n.y);

    // 4. Relative height gating (foliage exists near ground, not on 300m spires)
    float rel_h = world_position.y - ground_height;
    float height_gate = smoothstep(-2.0, 4.0, rel_h) * (1.0 - smoothstep(45.0, 75.0, rel_h));

    // Combined foliage classification factor
    float foliage = clamp(foliage_chroma * 2.2, 0.0, 1.0) * slope_mask * height_gate;

    // Blend vegetation texture with extracted city vegetation palette
    vec3 foliage_surface = mix(vegetation, vegetation_color.rgb, 0.45);
    float horizontal = smoothstep(0.48, 0.8, n.y);

    // Final PBR Albedo output; compatible with diffuse_burley dynamic shadows
    vec3 ground_or_veg = mix(ground, foliage_surface, foliage);
    ALBEDO = mix(facade, ground_or_veg, horizontal) * 0.62;
    ROUGHNESS = 0.88;
}
