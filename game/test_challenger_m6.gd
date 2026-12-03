extends SceneTree

# ==============================================================================
# ADVERSARIAL STRESS TEST: test_challenger_m6.gd
# Stress-testing CombatHUD and Cockpit for edge cases, malformed inputs,
# and high-load performance.
# ==============================================================================

const CombatHUD = preload("res://combat_hud.gd")
const Cockpit = preload("res://cockpit.gd")

func _initialize() -> void:
	call_deferred("_run_adversarial_tests")

func _run_adversarial_tests() -> void:
	print("======================================================================")
	print("  STARTING ADVERSARIAL STRESS TEST: test_challenger_m6.gd")
	print("======================================================================")

	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	_test_extreme_and_degenerate_projections(scene)
	_test_malformed_and_empty_telemetry()
	_test_high_density_missiles_and_contacts()
	_test_cockpit_resilience_to_empty_feeds()
	_test_rapid_camera_toggles_and_viewport_state(scene)

	print("======================================================================")
	print("  ALL ADVERSARIAL STRESS TESTS COMPLETED SUCCESSFULLY!")
	print("======================================================================")
	scene.queue_free()
	await process_frame
	quit(0)

func _test_extreme_and_degenerate_projections(scene: Node3D) -> void:
	print("[ADV TEST 1] Stress-testing projection edge cases (NaN, Inf, Zero, Behind)...")
	var cam: Camera3D = scene.camera

	# 1A: Target exactly at camera eye
	var at_cam := cam.global_position
	var res_at_cam := CombatHUD.project_world_to_screen(cam, at_cam, Vector2(1920, 1080))
	assert(not res_at_cam.is_empty(), "Result at camera position should not be empty")

	# 1B: Extreme coordinates
	var far_away := Vector3(1e8, 1e8, 1e8)
	var res_far := CombatHUD.project_world_to_screen(cam, far_away, Vector2(1920, 1080))
	assert(res_far.is_clamped == true, "Extremely far target must be clamped")
	assert(not is_nan(res_far.screen_pos.x) and not is_nan(res_far.screen_pos.y), "Screen position must not be NaN")
	assert(not is_inf(res_far.screen_pos.x) and not is_inf(res_far.screen_pos.y), "Screen position must not be Inf")

	# 1C: Viewport size zero or negative
	var res_zero_vp := CombatHUD.project_world_to_screen(cam, Vector3(0, 0, -100), Vector2(-100, 0))
	assert(res_zero_vp.screen_pos == Vector2.ZERO, "Negative or zero viewport must return Vector2.ZERO")

	# 1D: Margin larger than half screen size
	var res_huge_margin := CombatHUD.project_world_to_screen(cam, Vector3(500, 0, -100), Vector2(800, 600), 500.0)
	assert(not is_nan(res_huge_margin.screen_pos.x), "Oversized margin must not produce NaN")

	print("  -> ADV TEST 1 PASSED: Extreme projections handled safely.")

func _test_malformed_and_empty_telemetry() -> void:
	print("[ADV TEST 2] Stress-testing malformed and boundary telemetry...")
	
	# Zero max_hp, negative HP
	var t_zero := CombatHUD.format_telemetry(-50.0, 0.0, -10.0, false, -5.0, 0.0, -2.0, 0.0)
	assert(t_zero.hp_percent == 0.0, "Zero max_hp should safely produce 0.0 hp_percent")
	assert(t_zero.heat_percent == 0.0, "Negative heat should clamp to 0.0")
	assert(t_zero.secondary_ready == true, "Negative cooldown should count as ready")

	# Infinite / overflow values
	var t_huge := CombatHUD.format_telemetry(999999.0, 100.0, 500.0, true, 999.0, 5.0, 999.0, 12.0)
	assert(t_huge.hp_percent == 1.0, "Over-max HP should clamp to 1.0")
	assert(t_huge.heat_percent == 1.0, "Over-100 heat should clamp to 1.0")
	assert(t_huge.secondary_progress == 0.0, "Massive cooldown should clamp to 0.0 progress")

	# Diamond with negative or huge distances
	var d_neg := CombatHUD.evaluate_target_diamond(true, -50.0)
	assert(d_neg.size_px == 32.0, "Negative distance should clamp diamond to max size (32px)")
	var d_huge := CombatHUD.evaluate_target_diamond(false, 100000.0)
	assert(d_huge.size_px == 14.0, "Massive distance should clamp diamond to min size (14px)")

	print("  -> ADV TEST 2 PASSED: Malformed and boundary telemetry normalized cleanly.")

func _test_high_density_missiles_and_contacts() -> void:
	print("[ADV TEST 3] Stress-testing high density missile alerts & radar contacts...")
	var plane_pos := Vector3.ZERO
	var plane_basis := Basis.IDENTITY

	# 100 missiles approaching from all directions
	var missiles := []
	for i in range(100):
		var ang := float(i) * TAU / 100.0
		var d := 50.0 + float(i) * 15.0
		missiles.append({
			"id": 1000 + i,
			"pos": Vector3(cos(ang) * d, 10.0, sin(ang) * d),
			"speed": 350.0
		})

	var threats := CombatHUD.evaluate_missile_threats(plane_pos, plane_basis, missiles)
	assert(threats.size() == 100, "Must track and process all 100 missiles")
	for i in range(threats.size() - 1):
		assert(threats[i].dist <= threats[i + 1].dist, "Threats must be sorted strictly ascending by distance")
	assert(threats[0].dist < 51.0, "Closest threat must be at front")

	# 200 raw contacts with mixed stealth
	var raw_contacts := {}
	for i in range(200):
		raw_contacts[i + 1] = {
			"pos": Vector3(randf_range(-1500, 1500), randf_range(-100, 100), randf_range(-1500, 1500)),
			"is_stealth": (i % 3 == 0),
			"is_hostile": (i % 2 == 0)
		}
	var contacts := CombatHUD.format_diegetic_radar_contacts(plane_pos, plane_basis, raw_contacts, 1500.0)
	for c in contacts:
		assert((c.id - 1) % 3 != 0, "Stealth contacts must not appear in formatted radar list")
		assert(c.distance <= 1500.0, "Out of range contacts must be filtered")

	print("  -> ADV TEST 3 PASSED: High density missiles and contacts processed accurately.")

func _test_cockpit_resilience_to_empty_feeds() -> void:
	print("[ADV TEST 4] Stress-testing Cockpit instrumentation against empty feeds...")
	var cockpit := Cockpit.new(3) # Tactical Interceptor Section A-A
	root.add_child(cockpit)

	# Feed with completely empty dictionaries
	cockpit.update_cockpit({}, 0.016)
	cockpit.update_cockpit({"telemetry": {}, "targeting": {}, "radar_contacts": [], "warnings": {}}, 0.016)

	# Verify annunciators didn't crash
	assert(cockpit.annunciator_mats.has("caution"), "Caution annunciator must exist")
	assert(cockpit.annunciator_mats.has("fire"), "Fire annunciator must exist")
	assert(cockpit.annunciator_mats.has("lock"), "Lock annunciator must exist")
	assert(cockpit.annunciator_mats.has("rwr"), "RWR annunciator must exist")

	cockpit.queue_free()
	print("  -> ADV TEST 4 PASSED: Cockpit instrumentation resilient to empty data feeds.")

func _test_rapid_camera_toggles_and_viewport_state(scene: Node3D) -> void:
	print("[ADV TEST 5] Stress-testing rapid 1st/3rd camera toggle and SubViewport pausing...")
	scene.local_id = 1
	var plane: Node3D = scene._make_plane_visual(1, 3) # Interceptor
	var cockpit: Node3D = scene.visuals[1].cockpit

	# Toggle 50 times in rapid succession
	for i in range(50):
		scene._toggle_camera()
		if scene.first_person:
			assert(cockpit.visible == true, "Cockpit must be visible in 1st person")
			assert(cockpit.hud_subviewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "HUD SubViewport must be active in 1st person")
		else:
			assert(cockpit.visible == false, "Cockpit must be hidden in 3rd person")
			assert(cockpit.hud_subviewport.render_target_update_mode == SubViewport.UPDATE_ONCE, "HUD SubViewport must be paused in 3rd person")

	# Ensure final state is 3rd person
	if scene.first_person:
		scene._toggle_camera()

	plane.queue_free()
	print("  -> ADV TEST 5 PASSED: SubViewport lifecycle and camera toggle completely stable.")
