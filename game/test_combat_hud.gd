extends SceneTree

# ==============================================================================
# HEADLESS TEST SUITE: test_combat_hud.gd
# Milestone 6: Unified Combat HUD & Visual Readability Validation Suite
#
# Runs under: .\godot.cmd --headless --path game -s res://test_combat_hud.gd
# ==============================================================================

const CombatHUD = preload("res://combat_hud.gd")
const CombatManager = preload("res://combat.gd")
const Cockpit = preload("res://cockpit.gd")

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("======================================================================")
	print("  STARTING HEADLESS TEST SUITE: test_combat_hud.gd")
	print("======================================================================")

	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	if not _test_flight_tape_span(scene.combat_hud):
		quit(1)
		return
	await _test_1_screen_unprojection_and_border_clamping(scene)
	await _test_2_target_diamond_states(scene)
	await _test_3_lock_on_progression_sweep()
	await _test_4_incoming_missile_warnings()
	await _test_5_telemetry_normalization_and_formatting()
	await _test_6_diegetic_mfd_data_provider()
	await _test_7_headless_viewport_and_draw_robustness(scene)
	await _test_8_cockpit_feed_integration(scene)

	print("======================================================================")
	print("  ALL 8 COMBAT HUD & READABILITY TESTS PASSED CLEANLY!")
	print("======================================================================")
	scene.queue_free()
	await process_frame
	quit(0)

func _test_flight_tape_span(hud: Control) -> bool:
	if not hud.has_method("_flight_tape_ticks"):
		push_error("FLIGHT_TAPE_FAIL no panel-relative tick layout")
		return false
	for h in [180.0, 330.0, 500.0]:
		for sample in [Vector2(215, 20), Vector2(1104, 20), Vector2(2362, 200), Vector2(18007, 200), Vector2(0, 20), Vector2(0, 200)]:
			var ticks: PackedVector2Array = hud.call("_flight_tape_ticks", 24.0, h, sample.x, int(sample.y))
			if ticks.size() < 6 or ticks[-1].y > 24.0 + h * 0.1 or ticks[0].y > 24.0 + h or ticks[-1].y < 24.0 or ticks[0].x < 0.0:
				push_error("FLIGHT_TAPE_FAIL tick bounds or density at %s (%s px)" % [sample, h])
				return false
			if sample.x >= sample.y * 5.0 and ticks[0].y < 24.0 + h * 0.9:
				push_error("FLIGHT_TAPE_FAIL tick range does not use the lower tape at %s" % sample)
				return false
			for i in range(1, ticks.size()):
				if ticks[i].x - ticks[i - 1].x != sample.y or not is_equal_approx(ticks[i - 1].y - ticks[i].y, h / 12.0):
					push_error("FLIGHT_TAPE_FAIL uneven tick spacing at %s" % sample)
					return false
	print("FLIGHT_TAPE_SPAN_OK")
	return true

# ------------------------------------------------------------------------------
# TEST 1: 2D Camera Screen Unprojection & Offscreen Border Clamping
# ------------------------------------------------------------------------------
func _test_1_screen_unprojection_and_border_clamping(scene: Node3D) -> void:
	print("[TEST 1] Verifying 2D camera screen unprojection & border clamping...")
	var camera: Camera3D = scene.camera
	camera.global_transform = Transform3D.IDENTITY
	var screen_size := Vector2(1280, 720)
	var center := screen_size * 0.5
	var margin := 35.0

	# 1A: Target in front along boresight
	var pos_fwd := Vector3(0, 0, -150)
	assert(not camera.is_position_behind(pos_fwd), "Target along -Z should not be behind camera")
	var res_fwd: Dictionary = CombatHUD.project_world_to_screen(camera, pos_fwd, screen_size, margin)
	assert(res_fwd.is_behind == false, "res_fwd.is_behind must be false")
	assert(res_fwd.is_clamped == false, "Centered target must not be clamped")
	assert(res_fwd.screen_pos.distance_to(center) < 1.0, "Centered target should project near viewport center")

	# 1B: Target behind camera
	var pos_behind := Vector3(0, 0, 150)
	assert(camera.is_position_behind(pos_behind), "Target along +Z must be behind camera")
	var res_behind: Dictionary = CombatHUD.project_world_to_screen(camera, pos_behind, screen_size, margin)
	assert(res_behind.is_behind == true, "res_behind.is_behind must be true")
	assert(res_behind.is_clamped == true, "Target behind camera must be clamped to border")

	# 1C: Target far offscreen right
	var pos_right := Vector3(1000, 0, -100)
	var res_right: Dictionary = CombatHUD.project_world_to_screen(camera, pos_right, screen_size, margin)
	assert(res_right.is_clamped == true, "Far right target must be clamped")
	assert(is_equal_approx(res_right.screen_pos.x, screen_size.x - margin), "Clamped X must equal screen_size.x - margin")
	assert(is_equal_approx(res_right.screen_angle, 0.0), "Angle pointing right must be 0.0 rad")

	# 1D: Target far offscreen top
	var pos_top := Vector3(0, 1000, -100)
	var res_top: Dictionary = CombatHUD.project_world_to_screen(camera, pos_top, screen_size, margin)
	assert(res_top.is_clamped == true, "Far top target must be clamped")
	assert(is_equal_approx(res_top.screen_pos.y, margin), "Clamped Y must equal top margin")
	assert(is_equal_approx(res_top.screen_angle, -PI * 0.5), "Angle pointing top must be -PI/2 rad")

	print("  -> TEST 1 PASSED: Unprojection, behind-camera culling, and border clamping verified.")

# ------------------------------------------------------------------------------
# TEST 2: Target Diamond States (Solid Clear LOS vs Dashed Occluded LOS)
# ------------------------------------------------------------------------------
func _test_2_target_diamond_states(scene: Node3D) -> void:
	print("[TEST 2] Verifying target diamond states (solid vs dashed LOS)...")
	var space := scene.get_world_3d().direct_space_state
	var shooter_pos := Vector3(0, 50, 0)
	var target_pos := Vector3(0, 50, -200)

	# 2A: Clear LOS
	var q_clear := PhysicsRayQueryParameters3D.create(shooter_pos, target_pos)
	q_clear.collision_mask = 1
	var has_los_clear: bool = space.intersect_ray(q_clear).is_empty()
	assert(has_los_clear == true, "Clear path must have has_los = true")
	var d_clear: Dictionary = CombatHUD.evaluate_target_diamond(has_los_clear, 200.0)
	assert(d_clear.style == "solid", "Clear LOS must produce 'solid' diamond style")
	assert(d_clear.has_los == true, "has_los flag must be true")
	assert(d_clear.range_text == "656 FT", "Range text mismatch: %s" % d_clear.range_text)

	# 2B: Occluded by building obstacle
	var obstacle := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 60, 10)
	col.shape = box
	obstacle.add_child(col)
	scene.add_child(obstacle)
	obstacle.global_position = Vector3(0, 50, -100)
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame

	var q_occ := PhysicsRayQueryParameters3D.create(shooter_pos, target_pos)
	q_occ.collision_mask = 1
	var has_los_occ: bool = space.intersect_ray(q_occ).is_empty()
	assert(has_los_occ == false, "Occluded path must have has_los = false")
	var d_occ: Dictionary = CombatHUD.evaluate_target_diamond(has_los_occ, 200.0)
	assert(d_occ.style == "dashed", "Occluded LOS must produce 'dashed' diamond style")
	assert(d_occ.has_los == false, "has_los flag must be false")

	# 2C: Distance scaling check
	var d_close: Dictionary = CombatHUD.evaluate_target_diamond(true, 100.0)
	var d_far: Dictionary = CombatHUD.evaluate_target_diamond(true, 1000.0)
	assert(d_close.size_px > d_far.size_px, "Close targets must have larger diamond than far targets")
	assert(d_close.size_px <= 32.0 and d_far.size_px >= 14.0, "Diamond size must be clamped in [14, 32]")

	obstacle.queue_free()
	await scene.get_tree().physics_frame
	print("  -> TEST 2 PASSED: Target diamond LOS states and distance scaling verified.")

# ------------------------------------------------------------------------------
# TEST 3: Lock-On Progression Ring Sweep Calculation
# ------------------------------------------------------------------------------
func _test_3_lock_on_progression_sweep() -> void:
	print("[TEST 3] Verifying lock-on progression radial sweep calculation...")
	# 3A: Sweep angles
	var r0: Dictionary = CombatHUD.calculate_lock_ring(1, 0.0)
	assert(r0.visible == true and is_equal_approx(r0.sweep_angle, 0.0), "0% progress sweep should be 0.0")
	assert(is_equal_approx(r0.start_angle, -PI * 0.5), "start_angle must be -PI/2 (12 o'clock)")

	var r_quarter: Dictionary = CombatHUD.calculate_lock_ring(1, 0.25)
	assert(is_equal_approx(r_quarter.sweep_angle, PI * 0.5), "25% progress sweep should be PI/2")

	var r_half: Dictionary = CombatHUD.calculate_lock_ring(1, 0.50)
	assert(is_equal_approx(r_half.sweep_angle, PI), "50% progress sweep should be PI (180 deg)")

	var r_full: Dictionary = CombatHUD.calculate_lock_ring(2, 1.0)
	assert(r_full.is_locked == true, "State 2 must be LOCKED")
	assert(is_equal_approx(r_full.sweep_angle, TAU), "LOCKED sweep must complete 360 deg (TAU)")
	assert(r_full.color == Color(1.0, 0.2, 0.2), "LOCKED color should be Alert Red")

	var r_none: Dictionary = CombatHUD.calculate_lock_ring(0, 0.0)
	assert(r_none.visible == false, "NONE state must hide the lock ring")
	print("  -> TEST 3 PASSED: Radial sweep math and lock transitions verified.")

# ------------------------------------------------------------------------------
# TEST 4: Incoming Missile Warnings (Azimuth Bearing & Urgency Thresholds)
# ------------------------------------------------------------------------------
func _test_4_incoming_missile_warnings() -> void:
	print("[TEST 4] Verifying incoming missile RWR bearings & distance alerts...")
	var plane_pos := Vector3(0, 100, 0)
	var plane_basis := Basis.IDENTITY

	# 4A: Directional Bearing Angles
	# Ahead (12 o'clock): (0, 100, -500)
	var m_fwd := {"id": 101, "pos": Vector3(0, 100, -500), "speed": 320.0}
	var a_fwd: Dictionary = CombatHUD.calculate_missile_alert(plane_pos, plane_basis, m_fwd)
	assert(is_equal_approx(a_fwd.bearing, 0.0), "Ahead bearing should be 0.0 rad")

	# Starboard (3 o'clock): (500, 100, 0)
	var m_star := {"id": 102, "pos": Vector3(500, 100, 0), "speed": 320.0}
	var a_star: Dictionary = CombatHUD.calculate_missile_alert(plane_pos, plane_basis, m_star)
	assert(is_equal_approx(a_star.bearing, PI * 0.5), "Starboard bearing should be +PI/2 rad")

	# Astern (6 o'clock): (0, 100, 500)
	var m_aft := {"id": 103, "pos": Vector3(0, 100, 500), "speed": 320.0}
	var a_aft: Dictionary = CombatHUD.calculate_missile_alert(plane_pos, plane_basis, m_aft)
	assert(absf(absf(a_aft.bearing) - PI) < 0.001, "Astern bearing should be +-PI rad")

	# Port (9 o'clock): (-500, 100, 0)
	var m_port := {"id": 104, "pos": Vector3(-500, 100, 0), "speed": 320.0}
	var a_port: Dictionary = CombatHUD.calculate_missile_alert(plane_pos, plane_basis, m_port)
	assert(is_equal_approx(a_port.bearing, -PI * 0.5), "Port bearing should be -PI/2 rad")

	# 4B: Distance Urgency Thresholds
	var m_far := {"id": 105, "pos": Vector3(0, 100, 750), "speed": 320.0}
	var a_far: Dictionary = CombatHUD.calculate_missile_alert(plane_pos, plane_basis, m_far)
	assert(a_far.urgency == 0, "Distance 750m (>600m) must be CAUTION (urgency 0)")

	var m_mid := {"id": 106, "pos": Vector3(0, 100, 450), "speed": 320.0}
	var a_mid: Dictionary = CombatHUD.calculate_missile_alert(plane_pos, plane_basis, m_mid)
	assert(a_mid.urgency == 1, "Distance 450m (300-600m) must be WARNING (urgency 1)")

	var m_close := {"id": 107, "pos": Vector3(0, 100, 200), "speed": 320.0}
	var a_close: Dictionary = CombatHUD.calculate_missile_alert(plane_pos, plane_basis, m_close)
	assert(a_close.urgency == 2, "Distance 200m (<300m) must be IMMINENT (urgency 2)")

	# 4C: Multiple Missile Prioritization
	var alerts := CombatHUD.evaluate_missile_threats(plane_pos, plane_basis, [m_far, m_close, m_mid])
	assert(alerts.size() == 3, "Must track all 3 active incoming missiles")
	assert(alerts[0].id == 107, "Closest missile (200m) must be prioritized first")
	print("  -> TEST 4 PASSED: Incoming missile RWR bearings and threat prioritization verified.")

# ------------------------------------------------------------------------------
# TEST 5: Telemetry Normalization & Formatting
# ------------------------------------------------------------------------------
func _test_5_telemetry_normalization_and_formatting() -> void:
	print("[TEST 5] Verifying player telemetry data formatting & normalization...")
	# 5A: Full HP Interceptor
	var t1: Dictionary = CombatHUD.format_telemetry(60.0, 60.0, 0.0, false, 0.0, 6.0, 0.0, 12.0)
	assert(is_equal_approx(t1.hp_percent, 1.0), "HP percent should be 1.0")
	assert(t1.hp_text == "HP: 60/60 (100%)", "HP text mismatch: %s" % t1.hp_text)
	assert(is_equal_approx(t1.heat_percent, 0.0), "Heat percent should be 0.0")
	assert(t1.secondary_ready == true, "Secondary should be ready")
	assert(t1.flare_ready == true, "Flares should be ready")

	# 5B: Overheated Brawler
	var t2: Dictionary = CombatHUD.format_telemetry(110.0, 220.0, 100.0, true, 3.0, 4.0, 6.0, 12.0)
	assert(is_equal_approx(t2.hp_percent, 0.5), "HP percent should be 0.5")
	assert(t2.hp_text == "HP: 110/220 (50%)", "HP text mismatch: %s" % t2.hp_text)
	assert(is_equal_approx(t2.heat_percent, 1.0), "Heat percent should be 1.0")
	assert(t2.is_overheated == true, "is_overheated flag must be true")
	assert(t2.heat_status_text == "OVERHEAT - LOCKOUT", "Status text mismatch: %s" % t2.heat_status_text)
	assert(t2.secondary_ready == false, "Secondary must not be ready")
	assert(is_equal_approx(t2.secondary_progress, 0.25), "Secondary progress (1.0 - 3.0/4.0) should be 0.25")
	print("  -> TEST 5 PASSED: Telemetry bar percentages and overheat indicators verified.")

# ------------------------------------------------------------------------------
# TEST 6: Diegetic MFD Data Provider (Radar & Weapons Sync)
# ------------------------------------------------------------------------------
func _test_6_diegetic_mfd_data_provider() -> void:
	print("[TEST 6] Verifying diegetic MFD data provider transforms & stealth filtering...")
	var player_pos := Vector3(0, 100, 0)
	var player_basis := Basis.IDENTITY
	var radar_range := 2000.0

	var raw_contacts := {
		2: {"pos": Vector3(0, 220, -500), "is_stealth": false, "is_hostile": true}, # +120m -> ABOVE
		3: {"pos": Vector3(200, 105, -200), "is_stealth": false, "is_hostile": true},# +5m   -> LEVEL
		4: {"pos": Vector3(0, 20, 100), "is_stealth": false, "is_hostile": false},   # -80m  -> BELOW
		5: {"pos": Vector3(0, 150, -400), "is_stealth": true, "is_hostile": true},   # Stealth Bomber -> IMMUNE
	}

	var contacts: Array = CombatHUD.format_diegetic_radar_contacts(player_pos, player_basis, raw_contacts, radar_range)
	assert(contacts.size() == 3, "Stealth aircraft must be excluded from radar (expected 3, got: %d)" % contacts.size())

	var c_above: Dictionary = contacts[0]
	assert(c_above.id == 2 and c_above.altitude_band == "ABOVE", "Contact 2 altitude band must be ABOVE")
	assert(is_equal_approx(c_above.local_pos.z, -500.0), "Contact 2 local Z mismatch")

	var c_level: Dictionary = contacts[1]
	assert(c_level.id == 3 and c_level.altitude_band == "LEVEL", "Contact 3 altitude band must be LEVEL")

	var c_below: Dictionary = contacts[2]
	assert(c_below.id == 4 and c_below.altitude_band == "BELOW", "Contact 4 altitude band must be BELOW")
	print("  -> TEST 6 PASSED: 3D radar contact transforms, altitude bands & stealth immunity verified.")

# ------------------------------------------------------------------------------
# TEST 7: Headless Robustness & Draw Lifecycle Stability
# ------------------------------------------------------------------------------
func _test_7_headless_viewport_and_draw_robustness(scene: Node3D) -> void:
	print("[TEST 7] Verifying headless SubViewport & Control drawing lifecycle...")
	var hud_node := CombatHUD.new()
	root.add_child(hud_node)

	# Simulate 30 frames of live updates and redraw requests
	for f in range(30):
		hud_node.queue_redraw()
		await process_frame

	# Verify null camera handling does not crash
	var null_res: Dictionary = CombatHUD.project_world_to_screen(null, Vector3.FORWARD, Vector2(1280, 720))
	assert(null_res.screen_pos == Vector2(640, 360), "Null camera should default to viewport center")

	# Verify zero viewport size does not cause division by zero
	var zero_res: Dictionary = CombatHUD.project_world_to_screen(scene.camera, Vector3.FORWARD, Vector2.ZERO)
	assert(zero_res.screen_pos == Vector2.ZERO, "Zero viewport size should return Vector2.ZERO")

	# Verify Match Leader banner rendering robustness
	hud_node.match_leader = {"name": "Bot 02", "kills": 5, "id": 102}
	hud_node.queue_redraw()
	await process_frame

	hud_node.queue_free()
	await process_frame
	print("  -> TEST 7 PASSED: Headless SubViewport and Control lifecycle completed cleanly.")

# ------------------------------------------------------------------------------
# TEST 8: End-to-End CombatHUD Cockpit Data Feed & Diegetic Telemetry Integration
# ------------------------------------------------------------------------------
func _test_8_cockpit_feed_integration(scene: Node3D) -> void:
	print("[TEST 8] Verifying end-to-end CombatHUD -> Cockpit data feed & annunciators...")
	var hud := CombatHUD.new()
	root.add_child(hud)

	var cockpit := Cockpit.new(3)
	root.add_child(cockpit)

	var dummy_node := Node3D.new()
	root.add_child(dummy_node)

	# 8A: Feed non-default telemetry: high gun heat (>80%), low HP (<25%), active cooldowns
	var local_visual := {
		"node": dummy_node,
		"target_position": Vector3(100.0, 450.0, -120.0),
		"target_basis": Basis.IDENTITY,
		"speed": 140.0,
		"type": 3,
		"hp": 18.0,
		"max_hp": 100.0,
		"heat": 86.5,
		"is_overheated": false,
		"sec_cooldown": 2.4,
		"flare_cooldown": 5.2,
		"throttle": 0.95,
		"boost": 0.75,
		"lock_state": 2,
		"lock_target_id": 2,
		"lock_progress": 1.0
	}

	var all_visuals := {
		1: local_visual,
		2: {"node": Node3D.new(), "target_position": Vector3(100.0, 450.0, -420.0), "type": 0, "destroyed": false}
	}
	root.add_child(all_visuals[2]["node"])

	hud.update_hud(scene.camera, 1, local_visual, all_visuals, [], null, true, 0.0)
	var feed_data: Dictionary = hud.get_cockpit_feed_data()

	# Assert raw telemetry dictionary contracts
	var tel: Dictionary = feed_data.get("telemetry", {})
	assert(is_equal_approx(float(tel.get("gun_heat", -1.0)), 86.5), "feed_data.telemetry must contain exact gun_heat 86.5")
	assert(is_equal_approx(float(tel.get("secondary_cooldown", -1.0)), 2.4), "feed_data.telemetry must contain exact secondary_cooldown 2.4")
	assert(is_equal_approx(float(tel.get("flare_cooldown", -1.0)), 5.2), "feed_data.telemetry must contain exact flare_cooldown 5.2")
	assert(is_equal_approx(float(tel.get("hp", -1.0)), 18.0), "feed_data.telemetry must contain exact hp 18.0")
	assert(is_equal_approx(float(tel.get("max_hp", -1.0)), 100.0), "feed_data.telemetry must contain exact max_hp 100.0")

	# Update Cockpit diegetic displays
	cockpit.update_cockpit(feed_data, 0.0)

	# Assert Cockpit cached feed and TelemetryCanvas synchronization
	assert(cockpit.cached_feed == feed_data, "Cockpit cached_feed must match feed_data")
	assert(cockpit.telemetry_canvas != null, "Cockpit must possess a telemetry_canvas")
	var canvas_tel: Dictionary = cockpit.telemetry_canvas.telemetry
	assert(is_equal_approx(float(canvas_tel.get("gun_heat", -1.0)), 86.5), "TelemetryCanvas must reflect gun_heat 86.5")
	assert(is_equal_approx(float(canvas_tel.get("secondary_cooldown", -1.0)), 2.4), "TelemetryCanvas must reflect secondary_cooldown 2.4")
	assert(is_equal_approx(float(canvas_tel.get("flare_cooldown", -1.0)), 5.2), "TelemetryCanvas must reflect flare_cooldown 5.2")
	assert(is_equal_approx(float(canvas_tel.get("hp", -1.0)), 18.0), "TelemetryCanvas must reflect hp 18.0")
	assert(is_equal_approx(float(canvas_tel.get("max_hp", -1.0)), 100.0), "TelemetryCanvas must reflect max_hp 100.0")

	# Assert Eyebrow Annunciator Warning Lights
	# 1. CAUTION annunciator must be active amber because heat (86.5) > 80.0
	assert(cockpit.annunciator_mats.has("caution"), "Cockpit must have caution annunciator material")
	assert(cockpit.annunciator_mats["caution"].albedo_color == Color("ffb833"), "CAUTION light must be active amber (ffb833) when heat > 80.0")

	# 2. FIRE annunciator must be active flashing red because hp (18.0) < max_hp * 0.25 (25.0) on frame 0
	assert(cockpit.annunciator_mats.has("fire"), "Cockpit must have fire annunciator material")
	assert(cockpit.annunciator_mats["fire"].albedo_color == Color("ff3b30"), "FIRE light must be active red (ff3b30) when HP < 25%")

	# 3. Radar contact is_locked
	var contacts: Array = feed_data.get("radar_contacts", [])
	assert(contacts.size() == 1, "Expected 1 radar contact")
	assert(bool(contacts[0].get("is_locked", false)) == true, "Locked target contact must have is_locked = true")

	# 4. UFCP mode buttons
	assert(cockpit.mode_button_meshes.has("A-A") and cockpit.mode_button_meshes.has("A-G"), "Mode buttons must exist")
	var aa_mesh: MeshInstance3D = cockpit.mode_button_meshes["A-A"]
	var ag_mesh: MeshInstance3D = cockpit.mode_button_meshes["A-G"]
	assert((aa_mesh.material_override as StandardMaterial3D).albedo_color == Color("40d8ff"), "A-A button must be cyan for Interceptor")
	assert((ag_mesh.material_override as StandardMaterial3D).albedo_color == Color("334048"), "A-G button must be dark for Interceptor")

	# 8B: Reset to nominal conditions (heat 15.0, HP 100.0, secondary & flares ready)
	local_visual["heat"] = 15.0
	local_visual["hp"] = 100.0
	local_visual["sec_cooldown"] = 0.0
	local_visual["flare_cooldown"] = 0.0
	hud.update_hud(scene.camera, 1, local_visual, all_visuals, [], null, true, 0.0)
	var feed_nominal: Dictionary = hud.get_cockpit_feed_data()
	cockpit.update_cockpit(feed_nominal, 0.0)

	# Verify annunciators extinguish back to dark unlit states
	assert(cockpit.annunciator_mats["caution"].albedo_color == Color("554010"), "CAUTION light must deactivate to dark amber (554010)")
	assert(cockpit.annunciator_mats["fire"].albedo_color == Color("400808"), "FIRE light must deactivate to dark red (400808)")

	# 8C: Test Brawler archetype mode buttons (type != 3)
	local_visual["type"] = 1
	hud.update_hud(scene.camera, 1, local_visual, all_visuals, [], null, true, 0.0)
	cockpit.update_cockpit(hud.get_cockpit_feed_data(), 0.0)
	assert((aa_mesh.material_override as StandardMaterial3D).albedo_color == Color("334048"), "A-A button must be dark for Brawler")
	assert((ag_mesh.material_override as StandardMaterial3D).albedo_color == Color("ffb833"), "A-G button must be amber for Brawler")

	# Cleanup
	all_visuals[2]["node"].queue_free()
	dummy_node.queue_free()
	cockpit.queue_free()
	hud.queue_free()
	await process_frame
	print("  -> TEST 8 PASSED: CombatHUD -> Cockpit feed, TelemetryCanvas, CAUTION and FIRE annunciators verified.")
