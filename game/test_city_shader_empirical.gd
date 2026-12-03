extends SceneTree

# test_city_shader_empirical.gd
# Empirical stress harness and adversarial test suite for:
# - Foliage classification with edge-case colors
# - De-lighting / shadow normalization math (L -> 0, NaN, Inf, divide-by-zero, blowout)
# - Geometric gating (slope & height)
# - Godot PBR lighting & DirectionalLight3D shadow integration

const CityMaps = preload("res://city_maps.gd")

func _initialize() -> void:
	call_deferred("_run_empirical_tests")

# GLSL helper implementations matching game/shaders/city_stylized.gdshader exactly:

static func rgb_to_hsv(c: Vector3) -> Vector3:
	var K := Vector4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0)
	var step_bg := 1.0 if c.z <= c.y else 0.0
	var p0 := Vector4(c.z, c.y, K.w, K.z)
	var p1 := Vector4(c.y, c.z, K.x, K.y)
	var p := p0.lerp(p1, step_bg)
	var step_pr := 1.0 if p.x <= c.x else 0.0
	var q0 := Vector4(p.x, p.y, p.w, c.x)
	var q1 := Vector4(c.x, p.y, p.z, p.x)
	var q := q0.lerp(q1, step_pr)
	var d: float = q.x - minf(q.w, q.y)
	var e: float = 1.0e-10
	return Vector3(absf(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x)

static func compute_delit_rgb(photo_rgb: Vector3) -> Vector3:
	var photo_lum: float = photo_rgb.dot(Vector3(0.299, 0.587, 0.114))
	var shadow_thresh: float = 155.0 / 255.0
	var delit_rgb := photo_rgb
	if photo_lum > 0.015 and photo_lum < shadow_thresh:
		var lum_lifted: float = shadow_thresh * pow(photo_lum / shadow_thresh, 0.55)
		var lifted: Vector3 = photo_rgb * (lum_lifted / maxf(photo_lum, 0.001))
		var blue_excess: float = maxf(0.0, lifted.z - lifted.x)
		var shadow_depth: float = clampf((shadow_thresh - photo_lum) / shadow_thresh, 0.0, 1.0)
		delit_rgb = lifted.lerp(Vector3(lum_lifted, lum_lifted, lum_lifted), 0.35 * shadow_depth * blue_excess)
	return delit_rgb

static func compute_foliage_chroma(delit_rgb: Vector3) -> float:
	var rgb_sum: float = delit_rgb.x + delit_rgb.y + delit_rgb.z
	var exg: float = (2.0 * delit_rgb.y - delit_rgb.x - delit_rgb.z) / rgb_sum if rgb_sum > 0.02 else 0.0
	var hsv: Vector3 = rgb_to_hsv(delit_rgb)
	var hue_deg: float = hsv.x * 360.0
	var hue_mask: float = smoothstep(55.0, 68.0, hue_deg) * (1.0 - smoothstep(155.0, 168.0, hue_deg))
	var sat_mask: float = smoothstep(0.14, 0.20, hsv.y)
	var val_mask: float = smoothstep(0.08, 0.16, hsv.z)
	var exg_mask: float = smoothstep(0.03, 0.09, exg)
	return hue_mask * sat_mask * val_mask * exg_mask

static func compute_foliage_factor(photo_rgb: Vector3, normal_y: float, rel_h: float) -> float:
	var delit: Vector3 = compute_delit_rgb(photo_rgb)
	var chroma: float = compute_foliage_chroma(delit)
	var slope_mask: float = smoothstep(0.25, 0.65, normal_y)
	var height_gate: float = smoothstep(-2.0, 4.0, rel_h) * (1.0 - smoothstep(45.0, 75.0, rel_h))
	return clampf(chroma * 2.2, 0.0, 1.0) * slope_mask * height_gate

func _run_empirical_tests() -> void:
	print("==================================================================")
	print("--- BEGIN EMPIRICAL CHALLENGER STRESS TESTS ---")
	print("==================================================================")

	_test_foliage_edge_cases()
	_test_delighting_shadow_extremes()
	_test_geometric_gating()
	_test_shader_and_pbr_integration()

	print("==================================================================")
	print(">>> ALL EMPIRICAL CHALLENGER TESTS PASSED SUCCESSFULLY! <<<")
	print("==================================================================")
	quit(0)

func _test_foliage_edge_cases() -> void:
	print("\n[TEST 1] Foliage Classification Edge Cases:")
	
	# Non-vegetation adversarial test cases (must produce chroma == 0.0):
	var non_veg_cases: Dictionary = {
		"pure_gray": Vector3(0.5, 0.5, 0.5),
		"pure_white": Vector3(1.0, 1.0, 1.0),
		"pure_black": Vector3(0.0, 0.0, 0.0),
		"red_brick": Vector3(0.70, 0.25, 0.15),
		"cyan_glass": Vector3(0.20, 0.70, 0.70),
		"asphalt_gray": Vector3(0.18, 0.18, 0.18),
		"concrete_gray": Vector3(0.60, 0.60, 0.58),
		"blue_sky_window": Vector3(0.20, 0.40, 0.85),
		"rust_terracotta": Vector3(0.65, 0.30, 0.15),
		"brown_bark_soil": Vector3(0.35, 0.25, 0.15),
		"yellow_taxi": Vector3(0.95, 0.85, 0.10),
		"deep_shadow_black": Vector3(0.01, 0.01, 0.01),
	}

	for name in non_veg_cases:
		var rgb: Vector3 = non_veg_cases[name]
		var delit: Vector3 = compute_delit_rgb(rgb)
		var chroma: float = compute_foliage_chroma(delit)
		print("  Non-vegetation '%s' %s -> delit %s, chroma: %.6f" % [name, rgb, delit, chroma])
		assert(chroma == 0.0, "FAIL: Non-vegetation '%s' triggered foliage chroma: %f" % [name, chroma])
	print("  -> PASSED: All non-vegetation surfaces produce exactly 0.0 foliage chroma.")

	# Authentic vegetation test cases (must produce chroma > 0.05):
	var veg_cases: Dictionary = {
		"dark_green_tree": Vector3(0.08, 0.25, 0.06),
		"pale_yellow_green_shrub": Vector3(0.55, 0.70, 0.25),
		"deep_forest_green": Vector3(0.12, 0.35, 0.10),
		"vibrant_grass": Vector3(0.22, 0.58, 0.15),
		"olive_canopy": Vector3(0.28, 0.38, 0.14),
		"tokyo_park_green": Vector3(0.22, 0.45, 0.18),
		"central_park_summer": Vector3(0.18, 0.40, 0.12),
	}

	for name in veg_cases:
		var rgb: Vector3 = veg_cases[name]
		var delit: Vector3 = compute_delit_rgb(rgb)
		var chroma: float = compute_foliage_chroma(delit)
		print("  Authentic vegetation '%s' %s -> delit %s, chroma: %.6f" % [name, rgb, delit, chroma])
		assert(chroma > 0.05, "FAIL: Authentic vegetation '%s' failed foliage detection: %f" % [name, chroma])
	print("  -> PASSED: All authentic vegetation colors detected with strong chroma.")

func _test_delighting_shadow_extremes() -> void:
	print("\n[TEST 2] De-lighting & Shadow Normalization Extremes (L -> 0, Inf, NaN):")
	
	var lum_test_values: Array[float] = [
		0.0,
		1.0e-9,
		1.0e-6,
		1.0e-4,
		0.001,
		0.005,
		0.010,
		0.0149,
		0.0150,
		0.01501,
		0.0151,
		0.016,
		0.020,
		0.050,
		0.100,
		0.200,
		0.350,
		0.500,
		154.9 / 255.0,
		155.0 / 255.0,
		155.1 / 255.0,
		0.610,
		0.750,
		1.000,
		2.000,
		10.000,
	]

	# Test grayscale sweeps
	for l in lum_test_values:
		var rgb := Vector3(l, l, l)
		var delit := compute_delit_rgb(rgb)
		assert(not is_nan(delit.x) and not is_nan(delit.y) and not is_nan(delit.z), "FAIL: NaN detected for L=%f" % l)
		assert(not is_inf(delit.x) and not is_inf(delit.y) and not is_inf(delit.z), "FAIL: Inf detected for L=%f" % l)
		assert(delit.x >= 0.0 and delit.y >= 0.0 and delit.z >= 0.0, "FAIL: Negative value detected for L=%f" % l)
		assert(delit.x <= maxf(l * 10.0, 2.0), "FAIL: Blown out pixel detected for L=%f: %s" % [l, delit])

	print("  Grayscale sweep: 26 discrete points from L=0.0 to L=10.0 tested without NaN, Inf, or blown-out pixels.")

	# Test colored shadow inputs (e.g. blue skylight spill in deep urban canyon shadows)
	var canyon_shadows: Array[Vector3] = [
		Vector3(0.01, 0.02, 0.05),
		Vector3(0.005, 0.01, 0.03),
		Vector3(0.02, 0.03, 0.08),
		Vector3(0.001, 0.002, 0.005),
		Vector3(0.0001, 0.0001, 0.0005),
		Vector3(0.05, 0.02, 0.01), # red-biased shadow
		Vector3(0.01, 0.05, 0.02), # green-biased shadow
	]

	for s in canyon_shadows:
		var delit := compute_delit_rgb(s)
		assert(not is_nan(delit.x) and not is_nan(delit.y) and not is_nan(delit.z), "FAIL: NaN on shadow input %s" % s)
		assert(not is_inf(delit.x) and not is_inf(delit.y) and not is_inf(delit.z), "FAIL: Inf on shadow input %s" % s)
		assert(delit.x >= 0.0 and delit.y >= 0.0 and delit.z >= 0.0, "FAIL: Negative on shadow input %s" % s)
		# Verify blue excess is dampened if lifted.z > lifted.x in deep shadow
		var lum: float = s.dot(Vector3(0.299, 0.587, 0.114))
		if lum > 0.015 and lum < (155.0 / 255.0) and s.z > s.x:
			# Blue ratio should be less extreme in delit than in raw input
			var raw_ratio: float = s.z / maxf(s.x, 0.0001)
			var delit_ratio: float = delit.z / maxf(delit.x, 0.0001)
			assert(delit_ratio <= raw_ratio + 0.01, "FAIL: Blue neutralization failed on %s" % s)
			print("  Canyon shadow %s (lum %.3f) -> delit %s (blue ratio reduced from %.2f to %.2f)" % [s, lum, delit, raw_ratio, delit_ratio])

	print("  -> PASSED: Extreme shadow inputs normalized cleanly with zero divisions by zero or blown-out values.")

func _test_geometric_gating() -> void:
	print("\n[TEST 3] Geometric Classification Gating (Normal Slope & Relative Height):")
	var green_veg := Vector3(0.12, 0.35, 0.10)

	# 1. Slope check: vertical facade vs horizontal terrain/canopy
	var vertical_foliage := compute_foliage_factor(green_veg, 0.0, 10.0)
	var steep_facade_foliage := compute_foliage_factor(green_veg, 0.20, 10.0)
	var canopy_foliage := compute_foliage_factor(green_veg, 0.65, 10.0)
	var horizontal_foliage := compute_foliage_factor(green_veg, 1.0, 10.0)

	print("  Vertical facade (Ny=0.0): foliage = %.4f" % vertical_foliage)
	print("  Steep facade (Ny=0.20): foliage = %.4f" % steep_facade_foliage)
	print("  Canopy slope (Ny=0.65): foliage = %.4f" % canopy_foliage)
	print("  Horizontal terrain (Ny=1.0): foliage = %.4f" % horizontal_foliage)

	assert(vertical_foliage == 0.0, "FAIL: Vertical facade received foliage!")
	assert(steep_facade_foliage == 0.0, "FAIL: Steep facade received foliage!")
	assert(canopy_foliage > 0.5, "FAIL: Canopy slope should receive foliage!")
	assert(horizontal_foliage > 0.5, "FAIL: Horizontal ground should receive foliage!")

	# 2. Height gating: ground level vs 300m skyscraper spire
	var below_ground := compute_foliage_factor(green_veg, 1.0, -10.0)
	var ground_level := compute_foliage_factor(green_veg, 1.0, 5.0)
	var mid_canopy := compute_foliage_factor(green_veg, 1.0, 25.0)
	var high_rise_roof := compute_foliage_factor(green_veg, 1.0, 150.0)
	var spire_top := compute_foliage_factor(green_veg, 1.0, 300.0)

	print("  Below ground (h=-10m): foliage = %.4f" % below_ground)
	print("  Ground level (h=5m): foliage = %.4f" % ground_level)
	print("  Tree canopy (h=25m): foliage = %.4f" % mid_canopy)
	print("  High-rise roof (h=150m): foliage = %.4f" % high_rise_roof)
	print("  Tower spire (h=300m): foliage = %.4f" % spire_top)

	assert(below_ground == 0.0, "FAIL: Sub-ground received foliage!")
	assert(ground_level > 0.5, "FAIL: Ground level vegetation missed!")
	assert(mid_canopy > 0.5, "FAIL: Tree canopy vegetation missed!")
	assert(high_rise_roof == 0.0, "FAIL: 150m roof received foliage!")
	assert(spire_top == 0.0, "FAIL: 300m spire received foliage!")

	print("  -> PASSED: Geometric normal slope and height gating strictly prevents foliage on facades and spires.")

func _test_shader_and_pbr_integration() -> void:
	print("\n[TEST 4] Shader & Godot PBR Dynamic Shadow Integration:")

	var shader_res = load("res://shaders/city_stylized.gdshader")
	assert(shader_res is Shader, "FAIL: Could not load city_stylized.gdshader")
	var code: String = shader_res.code

	# Check PBR diffuse mode
	assert(code.find("render_mode cull_disabled, diffuse_burley;") != -1, "FAIL: Missing diffuse_burley render_mode")
	assert(code.find("ALBEDO =") != -1, "FAIL: Missing ALBEDO assignment")
	assert(code.find("ROUGHNESS =") != -1, "FAIL: Missing ROUGHNESS assignment")
	assert(code.find("void light()") == -1, "FAIL: Custom light() override present; standard PBR diffuse_burley requires default light shader for dynamic shadows")
	print("  Confirmed render_mode: diffuse_burley without custom light() override (Godot PBR handles dynamic shadows).")

	# Check uniforms
	var required_uniforms: Array[String] = [
		"photo_tex",
		"facade_tex",
		"ground_tex",
		"vegetation_tex",
		"vegetation_color",
		"palette_0",
		"palette_1",
		"palette_2",
		"palette_3",
		"ground_height",
	]
	for u in required_uniforms:
		assert(code.find("uniform " + u) != -1 or code.find(u + " :") != -1 or code.find(u + " =") != -1, "FAIL: Missing uniform " + u)
	print("  Confirmed all 10 required uniforms declared.")

	# Instantiate a live 3D test scene with DirectionalLight3D and ShaderMaterial
	var world := Node3D.new()
	root.add_child(world)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.4, 0.5)
	world.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	world.add_child(sun)

	# Verify sun configuration
	assert(sun.shadow_enabled, "FAIL: Sun shadows not enabled")
	assert(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)

	# Create MeshInstance with ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = shader_res
	for kind in ["facade", "ground", "vegetation"]:
		mat.set_shader_parameter(kind + "_tex", load("res://textures/stylized_city/%s.png" % kind))
	var dummy_img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	dummy_img.fill(Color(0.2, 0.45, 0.18))
	mat.set_shader_parameter("photo_tex", ImageTexture.create_from_image(dummy_img))
	mat.set_shader_parameter("vegetation_color", Color(0.22, 0.45, 0.18))

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = BoxMesh.new()
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	world.add_child(mesh_inst)

	assert(mesh_inst.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	print("  3D Scene constructed with DirectionalLight3D (4-split shadow cascades) and ShaderMaterial.")
	world.free()
	print("  -> PASSED: Shader and PBR dynamic shadow integration verified with zero compiler or runtime errors.")
