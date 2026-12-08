shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 low_color : source_color = vec3(0.20, 0.32, 0.17);
uniform vec3 mid_color : source_color = vec3(0.14, 0.25, 0.14);
uniform vec3 rock_color : source_color = vec3(0.30, 0.29, 0.28);
uniform vec3 high_color : source_color = vec3(0.90, 0.93, 0.96);
uniform vec3 shore_color : source_color = vec3(0.56, 0.50, 0.39);
uniform float water_level = 0.0;
uniform float snow_line = 380.0;
uniform float snow_blend = 140.0;
uniform float shore_height = 14.0;
uniform float urban_grid_strength = 0.0;
uniform vec2 volcano_center = vec2(0.0, 0.0);
uniform float volcano_radius = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.04 + vec2(17.3, 9.2);
		a *= 0.5;
	}
	return v;
}

float tri_fbm(vec3 p, vec3 w, float scale) {
	float nx = fbm(p.zy * scale);
	float ny = fbm(p.xz * scale);
	float nz = fbm(p.xy * scale);
	return nx * w.x + ny * w.y + nz * w.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = v_world_pos.y;
	vec3 wn = normalize(v_world_normal);
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float footprint = length(fwidth(v_world_pos.xz));

	// Smooth tri-planar blend weights to prevent vertical texture stretching on sheer cliffs
	vec3 tri_w = pow(abs(wn), vec3(4.0));
	tri_w /= max(tri_w.x + tri_w.y + tri_w.z, 0.0001);

	// Multi-scale organic detail
	float macro_n = fbm(v_world_pos.xz * 0.0042);
	float detail_n = fbm(v_world_pos.xz * 0.032);
	float micro_n = vnoise(v_world_pos.xz * 0.16);

	// Natural fractured granite/slate rock shading (tri-planar, zero periodic zebra-banding!)
	float rock_macro = tri_fbm(v_world_pos, tri_w, 0.0065);
	float rock_detail = tri_fbm(v_world_pos, tri_w, 0.028);
	float rock_crack = smoothstep(0.32, 0.68, rock_detail);
	// Very subtle non-periodic mineral/weathering drift
	float mineral_t = fbm(vec2((v_world_pos.x - v_world_pos.z) * 0.0055, (h + (rock_macro - 0.5) * 90.0) * 0.009));
	vec3 rock_slate = rock_color * vec3(0.92, 0.96, 1.03);
	vec3 rock_granite = mix(rock_color * 1.18, vec3(0.46, 0.43, 0.39), 0.45);
	vec3 rock_crevice = rock_color * 0.68;
	vec3 rock_layered = mix(rock_slate, rock_granite, smoothstep(0.28, 0.72, mineral_t));
	rock_layered = mix(rock_crevice, rock_layered, 0.45 + 0.55 * rock_crack);
	rock_layered *= 0.88 + 0.24 * rock_macro;

	// Sunlit vibrant alpine vegetation gradient by altitude
	float mid_t = smoothstep(water_level + 35.0, snow_line * 0.72, h + (macro_n - 0.5) * 65.0);
	vec3 col = mix(low_color * 1.18, mid_color * 1.15, mid_t);
	// Forest canopy mottling
	col *= 0.86 + 0.28 * detail_n;

	// Optional subtle urban street-grid fabric on flat low-altitude zones (Greater Seattle)
	if (urban_grid_strength > 0.01) {
		float flat_mask = (1.0 - smoothstep(0.08, 0.24, slope)) * smoothstep(water_level + 3.0, water_level + 16.0, h) * (1.0 - smoothstep(140.0, 260.0, h));
		vec2 road_uv = abs(fract(v_world_pos.xz * 0.0095) - 0.5);
		float road_line = 1.0 - smoothstep(0.41, 0.46, max(road_uv.x, road_uv.y));
		float block_tone = 0.78 + 0.28 * hash21(floor(v_world_pos.xz * 0.0095));
		vec3 urban_col = mix(vec3(0.24, 0.26, 0.28), vec3(0.32, 0.33, 0.32) * block_tone, road_line);
		col = mix(col, urban_col, flat_mask * urban_grid_strength * (0.45 + 0.55 * macro_n));
	}

	// Bright sunlit pebble / gravel riverbanks & beaches
	float shore_t = 1.0 - smoothstep(water_level - 2.0, water_level + shore_height + macro_n * 10.0, h);
	vec3 gravel_col = mix(shore_color * 1.16, vec3(0.72, 0.71, 0.67), 0.42);
	col = mix(col, gravel_col * (0.88 + 0.22 * micro_n), shore_t * 0.96);

	// Steep cliff faces become natural tri-planar alpine/coastal rock
	float rock_t = smoothstep(0.18, 0.44, slope + (macro_n - 0.5) * 0.14);
	col = mix(col, rock_layered, rock_t);

	// Optional volcanic caldera zone (Pacific Archipelago): transitions jungle -> volcanic scree -> stratified charred basalt cliffs + inward crater underglow
	float volc_rock = 0.0;
	vec3 volc_emit = vec3(0.0);
	if (volcano_radius > 1.0) {
		vec2 v_delta = v_world_pos.xz - volcano_center;
		float vdist = length(v_delta);
		vec2 to_center = (vdist > 0.01) ? (-v_delta / vdist) : vec2(0.0);
		float inward_face = clamp(dot(normalize(vec2(wn.x, wn.z) + vec2(1e-5)), to_center), 0.0, 1.0);
		float v_n = vdist + (macro_n - 0.5) * volcano_radius * 0.28 + (detail_n - 0.5) * volcano_radius * 0.10;
		float ash_t = 1.0 - smoothstep(volcano_radius * 0.62, volcano_radius * 1.08, v_n);
		float inner_t = 1.0 - smoothstep(volcano_radius * 0.36, volcano_radius * 0.72, v_n);

		// Fractured non-periodic volcanic basalt & ash dusting (zero artificial contour stripes!)
		float v_strata = fbm(vec2(v_world_pos.x * 0.008 - v_world_pos.z * 0.006, h * 0.032 + rock_macro * 1.8));
		float strata_ledge = smoothstep(0.46, 0.78, v_strata);
		float sharp_crack = smoothstep(0.22, 0.66, rock_detail);
		vec3 volcanic_scree = mix(vec3(0.11, 0.10, 0.095), vec3(0.19, 0.165, 0.15), detail_n);
		vec3 basalt_dark = vec3(0.048, 0.048, 0.056);
		vec3 basalt_face = vec3(0.125, 0.122, 0.130);
		vec3 ash_dust = vec3(0.205, 0.192, 0.184);
		vec3 obsidian_wall = mix(basalt_dark, basalt_face, 0.30 + 0.70 * sharp_crack);
		obsidian_wall = mix(obsidian_wall, ash_dust, strata_ledge * 0.32 + smoothstep(0.65, 0.90, rock_detail) * 0.22 + (1.0 - slope) * 0.20);
		obsidian_wall *= 0.80 + 0.34 * rock_macro;

		col = mix(col, volcanic_scree, ash_t * 0.94);
		col = mix(col, obsidian_wall, clamp(inner_t + ash_t * slope * 0.92, 0.0, 1.0));
		volc_rock = ash_t;

		// Tight warm molten bounce ONLY on steep inward-facing lower caldera cliff walls (never muddying flat floors or outer flanks!)
		float glow_t = (1.0 - smoothstep(volcano_radius * 0.20, volcano_radius * 0.50, vdist))
			* (1.0 - smoothstep(235.0, 330.0, h))
			* smoothstep(0.16, 0.52, slope)
			* inward_face;
		volc_emit = vec3(1.0, 0.28, 0.04) * glow_t * (0.25 + 0.45 * sharp_crack);
	}

	// Crisp bright alpine snow peaks (reduced on sheer vertical cliffs, clean high-altitude drifts)
	float snow_t = smoothstep(snow_line - snow_blend * 0.55, snow_line + snow_blend * 0.45, h + (macro_n - 0.5) * 70.0);
	snow_t *= (1.0 - smoothstep(0.48, 0.74, slope));
	col = mix(col, vec3(0.95, 0.97, 1.0) * (0.95 + 0.06 * detail_n), snow_t);

	// Distance-filtered analytic tri-planar micro-normal perturbation (extended range for volcanic cliffs!)
	float bump_max = mix(28.0, 110.0, volc_rock);
	float bump_fade = 1.0 - smoothstep(4.0, bump_max, footprint);
	if (bump_fade > 0.01) {
		float eps = mix(2.2, 3.2, volc_rock);
		float freq = mix(0.038, 0.026, volc_rock);
		float h_c = tri_fbm(v_world_pos, tri_w, freq);
		float h_x = tri_fbm(v_world_pos + vec3(eps, 0.0, 0.0), tri_w, freq);
		float h_y = tri_fbm(v_world_pos + vec3(0.0, eps, 0.0), tri_w, freq);
		float h_z = tri_fbm(v_world_pos + vec3(0.0, 0.0, eps), tri_w, freq);
		float bump_str = mix(0.24, mix(0.56, 0.82, volc_rock), max(rock_t, volc_rock)) * (1.0 - snow_t * 0.55) * bump_fade;
		vec3 grad = vec3(h_c - h_x, (h_c - h_y) * max(rock_t, volc_rock) * 0.65, h_c - h_z);
		vec3 perturbed_w = normalize(wn + grad * bump_str);
		NORMAL = normalize((VIEW_MATRIX * vec4(perturbed_w, 0.0)).xyz);
	}

	// Crevice darkening / micro-AO
	float ao = mix(0.86, 1.04, mix(detail_n, rock_detail, max(rock_t, volc_rock)));
	ALBEDO = col * ao;
	EMISSION = volc_emit;
	ROUGHNESS = mix(0.90, 0.58, snow_t);
	SPECULAR = mix(0.18, 0.38, snow_t);
}
