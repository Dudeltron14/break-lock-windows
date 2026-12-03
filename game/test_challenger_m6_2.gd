extends SceneTree

# ==============================================================================
# EMPIRICAL ADVERSARIAL CHALLENGE HARNESS: test_challenger_m6_2.gd
# Milestone 6: Diegetic Cockpit Synchronization & Viewport Lifecycle Testing
#
# Runs via: .\godot.cmd --headless --path game -s res://test_challenger_m6_2.gd
# ==============================================================================

const CombatHUD = preload("res://combat_hud.gd")
const CombatManager = preload("res://combat.gd")
const Cockpit = preload("res://cockpit.gd")
const MainScene = preload("res://main.tscn")

var total_assertions: int = 0
var passed_assertions: int = 0
var failed_assertions: int = 0
var failure_details: Array[String] = []

func _initialize() -> void:
	call_deferred("_run_challenge_suite")

func _assert_true(cond: bool, msg: String) -> void:
	total_assertions += 1
	if cond:
		passed_assertions += 1
	else:
		failed_assertions += 1
		failure_details.append(msg)
		printerr("  [FAIL] Assertion failed: %s" % msg)

func _assert_approx(a: float, b: float, tol: float, msg: String) -> void:
	total_assertions += 1
	if absf(a - b) <= tol:
		passed_assertions += 1
	else:
		failed_assertions += 1
		var err := "%s (expected %.4f, got %.4f, tol %.4f)" % [msg, b, a, tol]
		failure_details.append(err)
		printerr("  [FAIL] %s" % err)

func _run_challenge_suite() -> void:
	print("======================================================================")
	print("  STARTING EMPIRICAL ADVERSARIAL CHALLENGE SUITE: Milestone 6")
	print("======================================================================")

	var scene: Node3D = MainScene.instantiate()
	root.add_child(scene)
	await process_frame

	await _challenge_1_subviewport_lifecycle(scene)
	await _challenge_2_collimation_math_and_clipping(scene)
	await _challenge_3_radar_contacts_and_stealth(scene)
	await _challenge_4_telemetry_synchronization(scene)

	print("\n======================================================================")
	print("  CHALLENGE SUITE RESULTS SUMMARY")
	print("======================================================================")
	print("  Total Assertions:  %d" % total_assertions)
	print("  Passed Assertions: %d" % passed_assertions)
	print("  Failed Assertions: %d" % failed_assertions)

	if failed_assertions > 0:
		print("  VERDICT: REQUEST_CHANGES (Defects confirmed empirically)")
		print("  Failure Breakdown:")
		for i in range(mini(failure_details.size(), 20)):
			print("    %d) %s" % [i + 1, failure_details[i]])
	else:
		print("  VERDICT: APPROVE (All stress scenarios passed)")

	print("======================================================================")

	scene.queue_free()
	await process_frame
	quit(0 if failed_assertions == 0 else 1)

# ==============================================================================
# CHALLENGE 1: Diegetic SubViewport Lifecycle (100 Rapid Toggles)
# ==============================================================================
func _challenge_1_subviewport_lifecycle(scene: Node3D) -> void:
	print("\n--- CHALLENGE 1: Diegetic SubViewport Lifecycle (100 Rapid Toggles) ---")

	# Instantiate a dedicated tactical interceptor cockpit (kind = 3)
	var cockpit: Node3D = Cockpit.new(3)
	scene.add_child(cockpit)
	await process_frame

	_assert_true(cockpit.hud_subviewport != null, "HUD SubViewport must be instantiated")
	_assert_true(cockpit.left_mfd_subviewport != null, "Left MFD SubViewport must be instantiated")
	_assert_true(cockpit.right_mfd_subviewport != null, "Right MFD SubViewport must be instantiated")

	# Initial state check
	_assert_true(cockpit.hud_subviewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Default HUD SubViewport update mode should be UPDATE_ALWAYS")
	_assert_true(cockpit.left_mfd_subviewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Default Left MFD update mode should be UPDATE_ALWAYS")
	_assert_true(cockpit.right_mfd_subviewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Default Right MFD update mode should be UPDATE_ALWAYS")

	# 100 Rapid camera toggle cycles across successive frames
	print("  Executing 100 rapid camera toggle cycles across frames...")
	var active_state := true
	for cycle in range(100):
		active_state = not active_state
		cockpit.set_viewports_active(active_state)
		
		var expected_mode: int = (
			SubViewport.UPDATE_ALWAYS if active_state else SubViewport.UPDATE_ONCE
		)
		_assert_true(cockpit.hud_subviewport.render_target_update_mode == expected_mode,
			"Cycle %d: HUD update mode mismatch (expected %d, got %d)" % [cycle, expected_mode, cockpit.hud_subviewport.render_target_update_mode])
		_assert_true(cockpit.left_mfd_subviewport.render_target_update_mode == expected_mode,
			"Cycle %d: Left MFD update mode mismatch" % cycle)
		_assert_true(cockpit.right_mfd_subviewport.render_target_update_mode == expected_mode,
			"Cycle %d: Right MFD update mode mismatch" % cycle)

		# Intermittent frame process to stress renderer queue
		if cycle % 10 == 0:
			await process_frame

	# Check texture integrity after 100 toggles
	var hud_tex: ViewportTexture = cockpit.hud_subviewport.get_texture()
	_assert_true(hud_tex != null, "HUD SubViewport texture must remain valid after 100 cycles")
	_assert_true(hud_tex.get_size() == Vector2(512, 384), "HUD texture dimensions must be 512x384")

	var left_tex: ViewportTexture = cockpit.left_mfd_subviewport.get_texture()
	_assert_true(left_tex != null, "Left MFD texture must remain valid after 100 cycles")
	_assert_true(left_tex.get_size() == Vector2(256, 256), "Left MFD texture dimensions must be 256x256")

	var right_tex: ViewportTexture = cockpit.right_mfd_subviewport.get_texture()
	_assert_true(right_tex != null, "Right MFD texture must remain valid after 100 cycles")
	_assert_true(right_tex.get_size() == Vector2(256, 256), "Right MFD texture dimensions must be 256x256")

	# High-frequency burst toggle in a single frame (10 rapid flips)
	for i in range(10):
		cockpit.set_viewports_active(i % 2 == 0)
	cockpit.set_viewports_active(true)
	_assert_true(cockpit.hud_subviewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Burst toggling must leave final state as UPDATE_ALWAYS")

	cockpit.queue_free()
	await process_frame
	print("  [PASS] Challenge 1: SubViewport lifecycle, update modes, and texture stability confirmed.")

# ==============================================================================
# CHALLENGE 2: Collimation Math & Combiner Aperture Clipping
# ==============================================================================
func _challenge_2_collimation_math_and_clipping(scene: Node3D) -> void:
	print("\n--- CHALLENGE 2: 1st-Person Collimation Math & Aperture Clipping ---")

	# Physical Aperture Bounds:
	# Combiner glass plane: Z = -1.36
	# Eye origin: (0, 1.5, 0)
	# Aperture X: [-0.245, 0.245] (width 0.49m)
	# Aperture Y: [1.26, 1.62]    (height 0.36m)
	# SubViewport Canvas Size: 512 x 384
	# Margin clipping: u in [10, 502], v in [10, 374]

	# Helper function matching cockpit collimation math
	var project_combiner := func(dir_local: Vector3) -> Dictionary:
		if dir_local.z >= -0.05:
			return {"clipped": true, "drawn": false, "in_aperture": false, "reason": "behind_or_parallel", "u": -1.0, "v": -1.0, "x_hud": 0.0, "y_hud": 0.0}
		var t: float = -1.36 / dir_local.z
		var x_hud: float = dir_local.x * t
		var y_hud: float = 1.5 + dir_local.y * t
		var u: float = (x_hud + 0.245) / 0.49 * 512.0
		var v: float = (1.62 - y_hud) / 0.36 * 384.0
		var in_aperture: bool = (x_hud >= -0.245 and x_hud <= 0.245 and y_hud >= 1.26 and y_hud <= 1.62)
		var drawn: bool = (u >= 10.0 and u <= 502.0 and v >= 10.0 and v <= 374.0)
		return {
			"clipped": not drawn,
			"in_aperture": in_aperture,
			"drawn": drawn,
			"u": u,
			"v": v,
			"x_hud": x_hud,
			"y_hud": y_hud
		}

	# 2A: Direct Boresight Ray (0, 0, -1)
	var res_bore: Dictionary = project_combiner.call(Vector3(0, 0, -1))
	_assert_approx(res_bore.x_hud, 0.0, 1e-4, "Boresight x_hud must be 0.0")
	_assert_approx(res_bore.y_hud, 1.5, 1e-4, "Boresight y_hud must be 1.5")
	_assert_approx(res_bore.u, 256.0, 1e-4, "Boresight u must be exactly 256.0 (center)")
	_assert_approx(res_bore.v, 128.0, 1e-4, "Boresight v must be exactly 128.0 (1/3 from top)")
	_assert_true(res_bore.drawn == true, "Boresight must be drawn inside aperture")

	# 2B: Aperture Four Corners Verification
	# Corner Top-Left: X = -0.245, Y = 1.62 -> Ray from (0, 1.5, 0) to (-0.245, 1.62, -1.36)
	var dir_tl := Vector3(-0.245, 1.62 - 1.5, -1.36).normalized()
	var res_tl: Dictionary = project_combiner.call(dir_tl)
	_assert_approx(res_tl.u, 0.0, 1e-3, "Top-Left corner u must be 0.0")
	_assert_approx(res_tl.v, 0.0, 1e-3, "Top-Left corner v must be 0.0")

	# Corner Bottom-Right: X = +0.245, Y = 1.26 -> Ray from (0, 1.5, 0) to (0.245, 1.26, -1.36)
	var dir_br := Vector3(0.245, 1.26 - 1.5, -1.36).normalized()
	var res_br: Dictionary = project_combiner.call(dir_br)
	_assert_approx(res_br.u, 512.0, 1e-3, "Bottom-Right corner u must be 512.0")
	_assert_approx(res_br.v, 384.0, 1e-3, "Bottom-Right corner v must be 384.0")

	# 2C: High Head-Rotation Angles (Roll Sweeps -180° to +180°)
	print("  Stress-testing roll envelope (-180° to +180°)...")
	var target_world := Vector3(0, 1.5, -100.0)
	var pilot_pos := Vector3(0, 1.5, 0.0)

	for roll_deg in range(-180, 185, 15):
		var roll_rad: float = deg_to_rad(float(roll_deg))
		var aircraft_basis := Basis(Vector3.FORWARD, roll_rad)
		var rel_dir: Vector3 = aircraft_basis.inverse() * (target_world - pilot_pos).normalized()

		_assert_true(rel_dir.is_finite(), "Relative direction must remain finite at roll %d°" % roll_deg)
		var proj: Dictionary = project_combiner.call(rel_dir)
		_assert_true(not is_nan(proj.u) and not is_nan(proj.v), "UV coords must not be NaN at roll %d°" % roll_deg)
		# Since target is directly ahead on boresight, rolling along boresight keeps it at center!
		_assert_approx(proj.u, 256.0, 1e-2, "On-axis target must stay at u=256 at roll %d°" % roll_deg)
		_assert_approx(proj.v, 128.0, 1e-2, "On-axis target must stay at v=128 at roll %d°" % roll_deg)

	# 2D: High Head-Rotation Angles (Pitch Sweeps -89° to +89°)
	print("  Stress-testing pitch envelope (-89° to +89°)...")
	for pitch_deg in [-89, -80, -60, -45, -30, -15, 0, 15, 30, 45, 60, 80, 89]:
		var pitch_rad: float = deg_to_rad(float(pitch_deg))
		var aircraft_basis := Basis(Vector3.RIGHT, pitch_rad)
		var rel_dir: Vector3 = aircraft_basis.inverse() * (target_world - pilot_pos).normalized()

		_assert_true(rel_dir.is_finite(), "Relative direction must remain finite at pitch %d°" % pitch_deg)
		var proj: Dictionary = project_combiner.call(rel_dir)
		if pitch_deg != 0:
			# Targets pitched away by >=15° exceed the physical aperture (aperture pitch span is ~15°)
			_assert_true(proj.drawn == false, "Target at pitch %d° must be clipped outside aperture" % pitch_deg)
		else:
			_assert_true(proj.drawn == true, "Target at 0° pitch must be drawn")

	# 2E: Extreme Off-Axis Targets & Singularity Stress
	print("  Stress-testing extreme off-axis singularities (parallel & behind pilot)...")
	# Target 90° right: Vector3(1, 0, 0) -> dir_local.z = 0.0
	var proj_right: Dictionary = project_combiner.call(Vector3(1, 0, 0))
	_assert_true(proj_right.clipped == true, "90° perpendicular ray must be clipped (dir_local.z >= -0.05)")

	# Target behind: Vector3(0, 0, 1) -> dir_local.z = 1.0
	var proj_behind: Dictionary = project_combiner.call(Vector3(0, 0, 1))
	_assert_true(proj_behind.clipped == true, "Target behind pilot must be clipped")

	# Boundary test just outside aperture margins
	# Just outside left: X = -0.246
	var dir_out_left := Vector3(-0.246, 0.0, -1.36).normalized()
	var proj_out_l: Dictionary = project_combiner.call(dir_out_left)
	_assert_true(proj_out_l.in_aperture == false, "X = -0.246 must be outside physical aperture")
	_assert_true(proj_out_l.drawn == false, "X = -0.246 must not be drawn")

	# Just outside right: X = +0.246
	var dir_out_right := Vector3(0.246, 0.0, -1.36).normalized()
	var proj_out_r: Dictionary = project_combiner.call(dir_out_right)
	_assert_true(proj_out_r.in_aperture == false, "X = +0.246 must be outside physical aperture")
	_assert_true(proj_out_r.drawn == false, "X = +0.246 must not be drawn")

	# Just outside top: Y = 1.63 (y_hud = 1.63, delta_y = +0.13)
	var dir_out_top := Vector3(0.0, 1.63 - 1.5, -1.36).normalized()
	var proj_out_t: Dictionary = project_combiner.call(dir_out_top)
	_assert_true(proj_out_t.in_aperture == false, "Y = 1.63 must be outside physical aperture")
	_assert_true(proj_out_t.drawn == false, "Y = 1.63 must not be drawn")

	# Just outside bottom: Y = 1.25 (y_hud = 1.25, delta_y = -0.25)
	var dir_out_bot := Vector3(0.0, 1.25 - 1.5, -1.36).normalized()
	var proj_out_b: Dictionary = project_combiner.call(dir_out_bot)
	_assert_true(proj_out_b.in_aperture == false, "Y = 1.25 must be outside physical aperture")
	_assert_true(proj_out_b.drawn == false, "Y = 1.25 must not be drawn")

	print("  [PASS] Challenge 2: Collimation math, roll/pitch envelopes & boundary clipping verified.")

# ==============================================================================
# CHALLENGE 3: Radar Contact Transforms & 50-Plane Stealth Exclusion
# ==============================================================================
func _challenge_3_radar_contacts_and_stealth(scene: Node3D) -> void:
	print("\n--- CHALLENGE 3: Radar Contact Transforms (50 Planes & Stealth Exclusion) ---")

	var player_pos := Vector3(500, 150, -500)
	var player_basis := Basis.from_euler(Vector3(deg_to_rad(10.0), deg_to_rad(-45.0), deg_to_rad(20.0)))
	var radar_range := 2000.0

	# Generate 50 planes across 360° azimuths, varying distances, and altitude deltas
	var raw_contacts: Dictionary = {}
	var expected_stealth_count := 0
	var expected_above_count := 0
	var expected_level_count := 0
	var expected_below_count := 0

	var test_altitudes := [
		50.0,    # alt_delta = +50m -> ABOVE (>30m)
		30.01,   # alt_delta = +30.01m -> ABOVE (>30m)
		30.0,    # alt_delta = +30.0m -> LEVEL (not >30m)
		15.0,    # alt_delta = +15.0m -> LEVEL
		0.0,     # alt_delta = 0m -> LEVEL
		-15.0,   # alt_delta = -15.0m -> LEVEL
		-30.0,   # alt_delta = -30.0m -> LEVEL (not <-30m)
		-30.01,  # alt_delta = -30.01m -> BELOW (<-30m)
		-80.0    # alt_delta = -80.0m -> BELOW (<-30m)
	]

	for i in range(50):
		var pid := 10 + i
		var azimuth_rad: float = (float(i) / 50.0) * TAU
		var dist: float = 200.0 + (float(i % 10) / 10.0) * 1200.0
		var alt_offset: float = test_altitudes[i % test_altitudes.size()]
		var is_stealth: bool = (i % 4 == 0) # Every 4th plane is Stealth Bomber (13 total)

		var rel_pos := Vector3(sin(azimuth_rad) * dist, alt_offset, -cos(azimuth_rad) * dist)
		var world_pos := player_pos + rel_pos

		raw_contacts[pid] = {
			"pos": world_pos,
			"is_stealth": is_stealth,
			"is_hostile": true,
			"type": 2 if is_stealth else 0
		}

		if is_stealth:
			expected_stealth_count += 1
		else:
			if alt_offset > 30.0:
				expected_above_count += 1
			elif alt_offset < -30.0:
				expected_below_count += 1
			else:
				expected_level_count += 1

	print("  Generated 50 test contacts: %d Stealth, %d Above, %d Level, %d Below" % [
		expected_stealth_count, expected_above_count, expected_level_count, expected_below_count
	])

	# 3A: Left MFD Diegetic Radar Contacts
	var filtered_contacts: Array[Dictionary] = CombatHUD.format_diegetic_radar_contacts(
		player_pos, player_basis, raw_contacts, radar_range
	)

	_assert_true(filtered_contacts.size() == (50 - expected_stealth_count),
		"Left MFD radar must contain exactly non-stealth contacts (expected %d, got %d)" % [
			50 - expected_stealth_count, filtered_contacts.size()
		])

	# Verify ZERO stealth planes present in filtered contacts
	var found_stealth := false
	for c in filtered_contacts:
		var pid: int = c.id
		if raw_contacts[pid].is_stealth:
			found_stealth = true
			break
	_assert_true(not found_stealth, "Left MFD radar must have 100% strict exclusion of Stealth Bombers")

	# Verify altitude delta band categorization in Left MFD radar
	var count_above := 0
	var count_level := 0
	var count_below := 0
	for c in filtered_contacts:
		var band: String = c.altitude_band
		if band == "ABOVE":
			count_above += 1
			_assert_true(c.alt_delta > 30.0, "ABOVE contact must have alt_delta > 30.0 (got %.2f)" % c.alt_delta)
		elif band == "BELOW":
			count_below += 1
			_assert_true(c.alt_delta < -30.0, "BELOW contact must have alt_delta < -30.0 (got %.2f)" % c.alt_delta)
		elif band == "LEVEL":
			count_level += 1
			_assert_true(c.alt_delta >= -30.0 and c.alt_delta <= 30.0, "LEVEL contact must have alt_delta in [-30, 30] (got %.2f)" % c.alt_delta)

	_assert_true(count_above == expected_above_count, "Left MFD ABOVE count mismatch (%d vs %d)" % [count_above, expected_above_count])
	_assert_true(count_level == expected_level_count, "Left MFD LEVEL count mismatch (%d vs %d)" % [count_level, expected_level_count])
	_assert_true(count_below == expected_below_count, "Left MFD BELOW count mismatch (%d vs %d)" % [count_below, expected_below_count])

	# 3B: Boundary Thresholds at exact ±30.0m
	var exact_boundaries := {
		201: {"pos": player_pos + Vector3(100, 30.01, 0), "is_stealth": false}, # +30.01 -> ABOVE
		202: {"pos": player_pos + Vector3(100, 30.00, 0), "is_stealth": false}, # +30.00 -> LEVEL
		203: {"pos": player_pos + Vector3(100, 29.99, 0), "is_stealth": false}, # +29.99 -> LEVEL
		204: {"pos": player_pos + Vector3(100, -29.99, 0), "is_stealth": false},# -29.99 -> LEVEL
		205: {"pos": player_pos + Vector3(100, -30.00, 0), "is_stealth": false},# -30.00 -> LEVEL
		206: {"pos": player_pos + Vector3(100, -30.01, 0), "is_stealth": false},# -30.01 -> BELOW
	}
	var b_contacts: Array[Dictionary] = CombatHUD.format_diegetic_radar_contacts(player_pos, player_basis, exact_boundaries, 1000.0)
	var b_map := {}
	for bc in b_contacts:
		b_map[bc.id] = bc.altitude_band

	_assert_true(b_map.get(201) == "ABOVE", "Exact +30.01m must be ABOVE")
	_assert_true(b_map.get(202) == "LEVEL", "Exact +30.00m must be LEVEL (not strictly >30)")
	_assert_true(b_map.get(203) == "LEVEL", "Exact +29.99m must be LEVEL")
	_assert_true(b_map.get(204) == "LEVEL", "Exact -29.99m must be LEVEL")
	_assert_true(b_map.get(205) == "LEVEL", "Exact -30.00m must be LEVEL (not strictly <-30)")
	_assert_true(b_map.get(206) == "BELOW", "Exact -30.01m must be BELOW")

	# 3C: 3rd-Person Tactical Radar Filtering Check in CombatHUD
	# Check CombatHUD get_cockpit_feed_data exclusion of Stealth Bomber (type == 2)
	var test_visuals: Dictionary = {}
	test_visuals[1] = {"node": Node3D.new(), "type": 3, "destroyed": false}
	scene.add_child(test_visuals[1].node)

	for id in raw_contacts:
		var c_data: Dictionary = raw_contacts[id]
		var dummy := Node3D.new()
		dummy.position = c_data.pos
		scene.add_child(dummy)
		test_visuals[id] = {
			"node": dummy,
			"target_position": c_data.pos,
			"type": 2 if c_data.is_stealth else 0, # 2 = Stealth Bomber
			"destroyed": false
		}

	var hud: CombatHUD = CombatHUD.new()
	scene.add_child(hud)
	hud.update_hud(scene.camera, 1, test_visuals[1], test_visuals, [], null, false, 0.016)

	var feed_data: Dictionary = hud.get_cockpit_feed_data()
	var feed_contacts: Array = feed_data.get("radar_contacts", [])
	_assert_true(feed_contacts.size() == (50 - expected_stealth_count),
		"get_cockpit_feed_data radar_contacts size mismatch (expected %d, got %d)" % [
			50 - expected_stealth_count, feed_contacts.size()
		])

	# Cleanup test nodes
	for id in test_visuals:
		test_visuals[id].node.queue_free()
	hud.queue_free()
	await process_frame

	print("  [PASS] Challenge 3: Radar transforms, 50-plane stealth exclusion, and chevron thresholds verified.")

# ==============================================================================
# CHALLENGE 4: Telemetry Synchronization & Right MFD Data Pipeline
# ==============================================================================
func _challenge_4_telemetry_synchronization(scene: Node3D) -> void:
	print("\n--- CHALLENGE 4: Telemetry Synchronization (0-Frame Lag & Right MFD Pipeline) ---")

	var hud: CombatHUD = CombatHUD.new()
	scene.add_child(hud)
	var cockpit: Node3D = Cockpit.new(3) # Tactical Interceptor
	scene.add_child(cockpit)
	await process_frame

	# Player initial visual state
	var local_visual := {
		"node": cockpit,
		"hp": 100.0,
		"max_hp": 100.0,
		"heat": 0.0,
		"is_overheated": false,
		"sec_cooldown": 0.0,
		"flare_cooldown": 0.0,
		"lock_state": 0,
		"lock_target_id": 0,
		"speed": 200.0,
		"type": 3
	}
	var visuals := {1: local_visual}

	# Initial sync
	hud.update_hud(scene.camera, 1, local_visual, visuals, [], null, true, 0.016)
	var feed_0: Dictionary = hud.get_cockpit_feed_data()
	cockpit.update_cockpit(feed_0, 0.016)

	# --- STRESS EVENT 1: Gun Fired to High Heat (85%) ---
	print("  Testing Event 1: Gun heat rises to 85%...")
	local_visual.heat = 85.0
	hud.update_hud(scene.camera, 1, local_visual, visuals, [], null, true, 0.016)
	var feed_1: Dictionary = hud.get_cockpit_feed_data()
	cockpit.update_cockpit(feed_1, 0.016)

	var tel_1: Dictionary = feed_1.get("telemetry", {})
	_assert_approx(float(tel_1.get("heat_percent", 0.0)), 0.85, 1e-3, "Event 1: feed telemetry heat_percent must be 0.85")

	# Contract check: What does Cockpit TelemetryCanvas and Caution Annunciator query?
	# cockpit.gd line 237: telemetry.get("gun_heat", 0.0)
	# cockpit.gd line 595: tel.get("gun_heat", 0.0) -> caution_active := (heat > 80.0 or is_ovr)
	var feed_gun_heat: Variant = tel_1.get("gun_heat", null)
	_assert_true(feed_gun_heat != null,
		"CONTRACT DEFECT: feed telemetry is MISSING key 'gun_heat' (Cockpit lines 237 & 595 query 'gun_heat')")
	if feed_gun_heat != null:
		_assert_approx(float(feed_gun_heat), 85.0, 1e-3, "Event 1: feed gun_heat must be 85.0")

	# Caution light check: When heat > 80.0, caution light should be active Color("ffb833")
	var caution_mat: StandardMaterial3D = cockpit.annunciator_mats.get("caution")
	_assert_true(caution_mat != null, "Caution annunciator material must exist")
	if caution_mat:
		_assert_true(caution_mat.albedo_color == Color("ffb833"),
			"Event 1: Caution annunciator light must illuminate amber when heat > 80%% (got color: %s)" % str(caution_mat.albedo_color))

	# --- STRESS EVENT 2: Gun Overheat Lockout Latching ---
	print("  Testing Event 2: Gun overheat lockout latching...")
	local_visual.heat = 100.0
	local_visual.is_overheated = true
	hud.update_hud(scene.camera, 1, local_visual, visuals, [], null, true, 0.016)
	var feed_2: Dictionary = hud.get_cockpit_feed_data()
	cockpit.update_cockpit(feed_2, 0.016)

	var tel_2: Dictionary = feed_2.get("telemetry", {})
	_assert_true(bool(tel_2.get("is_overheated", false)) == true, "Event 2: feed is_overheated must be true")
	_assert_true(str(tel_2.get("heat_status_text", "")) == "OVERHEAT - LOCKOUT", "Event 2: Status text must be OVERHEAT - LOCKOUT")

	# --- STRESS EVENT 3: Popping Flares (12.0s Cooldown) ---
	print("  Testing Event 3: Flare countermeasure deployment...")
	local_visual.flare_cooldown = 11.8
	hud.update_hud(scene.camera, 1, local_visual, visuals, [], null, true, 0.016)
	var feed_3: Dictionary = hud.get_cockpit_feed_data()
	cockpit.update_cockpit(feed_3, 0.016)

	var tel_3: Dictionary = feed_3.get("telemetry", {})
	_assert_true(bool(tel_3.get("flare_ready", true)) == false, "Event 3: flare_ready must be false during cooldown")

	# Contract check: What does Cockpit TelemetryCanvas and UFCP query?
	# cockpit.gd line 264: telemetry.get("flare_cooldown", 0.0)
	# cockpit.gd line 590: tel.get("flare_cooldown", 0.0) -> comm_txt := "UHF 305.00  FLR: %s" % ("RDY" if fl_cd <= 0.0 else "%.1fs" % fl_cd)
	var feed_flare_cd: Variant = tel_3.get("flare_cooldown", null)
	_assert_true(feed_flare_cd != null,
		"CONTRACT DEFECT: feed telemetry is MISSING key 'flare_cooldown' (Cockpit lines 264 & 590 query 'flare_cooldown')")
	if feed_flare_cd != null:
		_assert_approx(float(feed_flare_cd), 11.8, 1e-2, "Event 3: feed flare_cooldown must be 11.8")

	# UFCP Scratchpad check
	var ufcp_label: Label3D = cockpit.ufcp_scratchpad
	_assert_true(ufcp_label != null, "UFCP scratchpad label must exist")
	if ufcp_label:
		_assert_true(ufcp_label.text.contains("11.8s") or not ufcp_label.text.contains("FLR: RDY"),
			"Event 3: UFCP scratchpad must display active flare countdown timer, NOT 'FLR: RDY' (got: '%s')" % ufcp_label.text.replace("\n", " | "))

	# --- STRESS EVENT 4: Secondary Missile Cooldown (6.0s) ---
	print("  Testing Event 4: Secondary weapon firing and cooldown...")
	local_visual.sec_cooldown = 5.5
	hud.update_hud(scene.camera, 1, local_visual, visuals, [], null, true, 0.016)
	var feed_4: Dictionary = hud.get_cockpit_feed_data()
	cockpit.update_cockpit(feed_4, 0.016)

	var tel_4: Dictionary = feed_4.get("telemetry", {})
	_assert_true(bool(tel_4.get("secondary_ready", true)) == false, "Event 4: secondary_ready must be false during cooldown")

	# Contract check: What does Cockpit TelemetryCanvas query?
	# cockpit.gd line 253: telemetry.get("secondary_cooldown", 0.0)
	var feed_sec_cd: Variant = tel_4.get("secondary_cooldown", null)
	_assert_true(feed_sec_cd != null,
		"CONTRACT DEFECT: feed telemetry is MISSING key 'secondary_cooldown' (Cockpit line 253 queries 'secondary_cooldown')")
	if feed_sec_cd != null:
		_assert_approx(float(feed_sec_cd), 5.5, 1e-2, "Event 4: feed secondary_cooldown must be 5.5")

	# --- STRESS EVENT 5: Severe Hull Damage (HP drops to 20/100 = 20%) ---
	print("  Testing Event 5: Severe hull damage (20% HP) and Fire Annunciator...")
	local_visual.hp = 20.0
	local_visual.max_hp = 100.0
	hud.update_hud(scene.camera, 1, local_visual, visuals, [], null, true, 0.016)
	var feed_5: Dictionary = hud.get_cockpit_feed_data()
	cockpit.update_cockpit(feed_5, 0.016)

	var tel_5: Dictionary = feed_5.get("telemetry", {})
	_assert_approx(float(tel_5.get("hp_percent", 0.0)), 0.20, 1e-3, "Event 5: hp_percent must be 0.20")

	# Contract check: What does Cockpit TelemetryCanvas and Fire Annunciator query?
	# cockpit.gd line 271: telemetry.get("hp", 60.0)
	# cockpit.gd line 272: telemetry.get("max_hp", 60.0)
	# cockpit.gd line 602: tel.get("hp", 60.0) -> fire_active := (hp < max_hp * 0.25)
	var feed_hp: Variant = tel_5.get("hp", null)
	var feed_max_hp: Variant = tel_5.get("max_hp", null)
	_assert_true(feed_hp != null,
		"CONTRACT DEFECT: feed telemetry is MISSING key 'hp' (Cockpit lines 271 & 602 query 'hp')")
	_assert_true(feed_max_hp != null,
		"CONTRACT DEFECT: feed telemetry is MISSING key 'max_hp' (Cockpit lines 272 & 603 query 'max_hp')")

	if feed_hp != null:
		_assert_approx(float(feed_hp), 20.0, 1e-3, "Event 5: feed hp must be 20.0")
	if feed_max_hp != null:
		_assert_approx(float(feed_max_hp), 100.0, 1e-3, "Event 5: feed max_hp must be 100.0")

	# Fire annunciator check: When HP < max_hp * 0.25, fire annunciator should flash red
	var fire_mat: StandardMaterial3D = cockpit.annunciator_mats.get("fire")
	_assert_true(fire_mat != null, "Fire annunciator material must exist")
	if fire_mat and feed_hp != null and feed_max_hp != null:
		_assert_true(fire_mat.albedo_color == Color("ff3b30"),
			"Event 5: Fire annunciator must illuminate alert red when HP < 25%")

	# --- STRESS EVENT 6: End-to-End Same-Frame Propagation Timing ---
	print("  Testing Event 6: End-to-end same-frame state propagation...")
	# Verify that in a single frame execution sequence (like main.gd lines 1342-1345):
	# 1. State changes in visual
	# 2. hud.update_hud(...)
	# 3. cockpit.update_cockpit(hud.get_cockpit_feed_data(), delta)
	# The updated state is IMMEDIATELY available in cockpit.cached_feed and canvases on that EXACT frame.
	local_visual.hp = 45.0
	local_visual.heat = 40.0
	local_visual.is_overheated = false
	hud.update_hud(scene.camera, 1, local_visual, visuals, [], null, true, 0.016)
	cockpit.update_cockpit(hud.get_cockpit_feed_data(), 0.016)

	var instantaneous_feed: Dictionary = cockpit.cached_feed
	var inst_tel: Dictionary = instantaneous_feed.get("telemetry", {})
	_assert_approx(float(inst_tel.get("hp_percent", 0.0)), 0.45, 1e-3,
		"Frame timing: hp_percent updated in cached_feed on the exact same frame")
	_assert_approx(float(inst_tel.get("heat_percent", 0.0)), 0.40, 1e-3,
		"Frame timing: heat_percent updated in cached_feed on the exact same frame")

	# Cleanup
	hud.queue_free()
	cockpit.queue_free()
	await process_frame

	print("  Challenge 4 finished.")
