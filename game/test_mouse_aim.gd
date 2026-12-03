extends SceneTree

# ==============================================================================
# HEADLESS TEST SUITE: test_mouse_aim.gd
# Verifies:
#   1. Mouse-Aim virtual instructor convergence mathematics & bank-to-turn.
#   2. WASDQE manual keyboard overrides overriding virtual instructor inputs.
#   3. Server-side raw-stick 1.15x turn-rate ceiling buff in _fly.
#   4. 2.5° auto-gimbal convergence cone deflection math.
#   5. Network control packet serialization & device tagging.
#   6. Runtime Camera3D projection, cursor centering, clamping & heading sync.
# ==============================================================================

const MouseAim = preload("res://mouse_aim.gd")

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("======================================================================")
	print("  STARTING HEADLESS TEST SUITE: test_mouse_aim.gd")
	print("======================================================================")
	
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	
	await _test_1_instructor_convergence()
	await _test_2_wasdqe_manual_overrides()
	await _test_3_raw_stick_turn_ceiling_buff(scene)
	await _test_4_auto_gimbal_cone_deflection()
	await _test_5_network_tagging_and_integration(scene)
	await _test_6_runtime_cursor_and_camera_projection(scene)
	
	print("======================================================================")
	print("  ALL 6 MOUSE-AIM & RAW-STICK TESTS PASSED SUCCESSFULLY!")
	print("======================================================================")
	scene.queue_free()
	await process_frame
	quit(0)

# ------------------------------------------------------------------------------
# TEST 1: Virtual Instructor Convergence & Bank-to-Turn
# ------------------------------------------------------------------------------
func _test_1_instructor_convergence() -> void:
	print("[TEST 1] Verifying Mouse-Aim Virtual Instructor convergence math...")
	var state := {}
	
	# Case 1A: Perfectly aligned (boresight -Z, level wings)
	var basis_level := Basis.IDENTITY
	var aim_aligned := Vector3(0, 0, -1)
	var res_aligned: Dictionary = MouseAim.solve_instructor(basis_level, aim_aligned, 0.016, state)
	assert(absf(res_aligned.pitch) < 0.05, "Pitch error should be ~0 when aligned, got: %f" % res_aligned.pitch)
	assert(absf(res_aligned.roll) < 0.05, "Roll error should be ~0 when aligned, got: %f" % res_aligned.roll)
	assert(absf(res_aligned.yaw) < 0.05, "Yaw error should be ~0 when aligned, got: %f" % res_aligned.yaw)
	
	# Case 1B: Pure pitch-up command (+20 deg above nose)
	state.clear()
	var pitch_angle: float = deg_to_rad(20.0)
	var aim_pitch_up := Vector3(0, sin(pitch_angle), -cos(pitch_angle))
	var res_pitch: Dictionary = MouseAim.solve_instructor(basis_level, aim_pitch_up, 0.016, state)
	assert(res_pitch.pitch > 0.6, "Pitch command should be strongly positive (>0.6), got: %f" % res_pitch.pitch)
	assert(absf(res_pitch.roll) < 0.05, "Roll should remain near 0 on pure pitch, got: %f" % res_pitch.roll)
	assert(absf(res_pitch.yaw) < 0.05, "Yaw should remain near 0 on pure pitch, got: %f" % res_pitch.yaw)
	
	# Case 1C: Fine Yaw vs Large Bank-to-Turn
	# Small angle: 2 deg right (within micro-rudder cone)
	state.clear()
	var aim_fine_right := Vector3(sin(deg_to_rad(2.0)), 0, -cos(deg_to_rad(2.0)))
	var res_fine: Dictionary = MouseAim.solve_instructor(basis_level, aim_fine_right, 0.016, state)
	assert(res_fine.yaw > 0.03, "Fine yaw should track small azimuth offset, got: %f" % res_fine.yaw)
	assert(absf(res_fine.roll) < 0.08, "Roll should not trigger on small 2 deg offset, got: %f" % res_fine.roll)
	
	# Large angle: 45 deg right (bank-to-turn must engage)
	state.clear()
	var aim_large_right := Vector3(sin(deg_to_rad(45.0)), 0, -cos(deg_to_rad(45.0)))
	var res_large: Dictionary = MouseAim.solve_instructor(basis_level, aim_large_right, 0.016, state)
	assert(res_large.roll > 0.7, "Bank-to-turn must trigger strong right roll (>0.7), got: %f" % res_large.roll)
	
	# Case 1D: Wings-level stabilization from a 30 deg bank
	state.clear()
	var basis_banked := Basis.IDENTITY.rotated(Vector3.FORWARD, deg_to_rad(30.0))
	var res_level: Dictionary = MouseAim.solve_instructor(basis_banked, Vector3(0, 0, -1), 0.016, state)
	assert(res_level.roll < -0.4, "Wings-level must command left roll (< -0.4) to counter right bank, got: %f" % res_level.roll)
	
	# Case 1E: Dynamic convergence over 60 simulation frames
	state.clear()
	var curr_basis := Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(40.0)) # 40 deg heading offset
	var target_aim := Vector3(0, 0, -1)
	for frame in 60:
		var dt := 1.0 / 60.0
		var ctrl: Dictionary = MouseAim.solve_instructor(curr_basis, target_aim, dt, state)
		# Simulate aircraft angular rates matching Interceptor (handling.pitch=1.55, roll=3.80, yaw=2.20)
		curr_basis = curr_basis.rotated(curr_basis.x, ctrl.pitch * 1.55 * dt)
		curr_basis = curr_basis.rotated(curr_basis.z, -ctrl.roll * 3.80 * dt)
		curr_basis = curr_basis.rotated(curr_basis.y, -ctrl.yaw * 2.20 * dt)
		curr_basis = curr_basis.orthonormalized()
	
	var final_nose := -curr_basis.z
	var final_err: float = acos(clampf(final_nose.dot(target_aim), -1.0, 1.0))
	assert(final_err < deg_to_rad(3.5), "Dynamic convergence should reduce error below 3.5 deg, got: %f deg" % rad_to_deg(final_err))
	print("  -> TEST 1 PASSED: Virtual instructor convergence math verified.")

# ------------------------------------------------------------------------------
# TEST 2: WASDQE Manual Overrides
# ------------------------------------------------------------------------------
func _test_2_wasdqe_manual_overrides() -> void:
	print("[TEST 2] Verifying WASDQE manual overrides overriding virtual instructor...")
	var instructor := {"pitch": -0.65, "roll": -0.80, "yaw": 0.35}
	
	# Case 2A: Manual pitch up overrides instructor pitch down
	var manual_pitch := Vector3(1.0, 0.0, 0.0)
	var eff_pitch: Vector3 = MouseAim.apply_manual_overrides(instructor, manual_pitch)
	assert(is_equal_approx(eff_pitch.x, 1.0), "Manual pitch (1.0) must override instructor, got: %f" % eff_pitch.x)
	assert(is_equal_approx(eff_pitch.y, -0.80), "Roll should remain instructor guided (-0.80), got: %f" % eff_pitch.y)
	assert(is_equal_approx(eff_pitch.z, 0.35), "Yaw should remain instructor guided (0.35), got: %f" % eff_pitch.z)
	
	# Case 2B: Manual roll right overrides instructor roll left
	var manual_roll := Vector3(0.0, 1.0, 0.0)
	var eff_roll: Vector3 = MouseAim.apply_manual_overrides(instructor, manual_roll)
	assert(is_equal_approx(eff_roll.x, -0.65), "Pitch should remain instructor guided, got: %f" % eff_roll.x)
	assert(is_equal_approx(eff_roll.y, 1.0), "Manual roll (1.0) must override instructor, got: %f" % eff_roll.y)
	assert(is_equal_approx(eff_roll.z, 0.35), "Yaw should remain instructor guided, got: %f" % eff_roll.z)
	
	# Case 2C: Manual yaw left overrides instructor yaw right
	var manual_yaw := Vector3(0.0, 0.0, -1.0)
	var eff_yaw: Vector3 = MouseAim.apply_manual_overrides(instructor, manual_yaw)
	assert(is_equal_approx(eff_yaw.z, -1.0), "Manual yaw (-1.0) must override instructor, got: %f" % eff_yaw.z)
	
	# Case 2D: Neutral manual inputs preserve all instructor commands
	var eff_neutral: Vector3 = MouseAim.apply_manual_overrides(instructor, Vector3.ZERO)
	assert(is_equal_approx(eff_neutral.x, -0.65) and is_equal_approx(eff_neutral.y, -0.80) and is_equal_approx(eff_neutral.z, 0.35),
		"Zero manual input must preserve instructor controls exactly")
	print("  -> TEST 2 PASSED: Manual overrides cleanly take precedence per active axis.")

# ------------------------------------------------------------------------------
# TEST 3: Raw-Stick Turn-Rate Ceiling Multiplier (+15% / 1.15x) in _fly
# ------------------------------------------------------------------------------
func _test_3_raw_stick_turn_ceiling_buff(scene: Node3D) -> void:
	print("[TEST 3] Verifying server-side 1.15x turn-rate ceiling buff in _fly...")
	
	# Spawn Player 101 (Mouse-Aim, is_raw_stick = false) & Player 102 (Raw-Stick, is_raw_stick = true)
	scene._spawn_server_player(101, 3) # Interceptor
	scene._spawn_server_player(102, 3) # Interceptor
	var p_mouse: Dictionary = scene.players[101]
	var p_stick: Dictionary = scene.players[102]
	p_mouse.is_raw_stick = false
	p_stick.is_raw_stick = true
	
	# --- Subtest 3A: Pitch Rate Buff ---
	p_mouse.node.basis = Basis.IDENTITY
	p_stick.node.basis = Basis.IDENTITY
	p_mouse.controls = Vector3(1.0, 0, 0)
	p_stick.controls = Vector3(1.0, 0, 0)
	p_mouse.input_age = 0.0
	p_stick.input_age = 0.0
	p_mouse.velocity = -p_mouse.node.global_basis.z * scene.FLIGHT[3].cruise
	p_stick.velocity = -p_stick.node.global_basis.z * scene.FLIGHT[3].cruise
	
	scene._fly(p_mouse, 0.1)
	scene._fly(p_stick, 0.1)
	
	var d_pitch_mouse: float = absf(p_mouse.node.rotation.x)
	var d_pitch_stick: float = absf(p_stick.node.rotation.x)
	var pitch_ratio: float = d_pitch_stick / d_pitch_mouse
	assert(absf(pitch_ratio - 1.15) < 0.005, "Raw-stick pitch rate ratio should be 1.15, got: %f" % pitch_ratio)
	
	# --- Subtest 3B: Roll Rate Buff ---
	p_mouse.node.basis = Basis.IDENTITY
	p_stick.node.basis = Basis.IDENTITY
	p_mouse.controls = Vector3(0, 1.0, 0)
	p_stick.controls = Vector3(0, 1.0, 0)
	p_mouse.input_age = 0.0
	p_stick.input_age = 0.0
	p_mouse.velocity = -p_mouse.node.global_basis.z * scene.FLIGHT[3].cruise
	p_stick.velocity = -p_stick.node.global_basis.z * scene.FLIGHT[3].cruise
	
	scene._fly(p_mouse, 0.1)
	scene._fly(p_stick, 0.1)
	
	var d_roll_mouse: float = absf(p_mouse.node.rotation.z)
	var d_roll_stick: float = absf(p_stick.node.rotation.z)
	var roll_ratio: float = d_roll_stick / d_roll_mouse
	assert(absf(roll_ratio - 1.15) < 0.005, "Raw-stick roll rate ratio should be 1.15, got: %f" % roll_ratio)
	
	# --- Subtest 3C: Yaw Rate Buff ---
	p_mouse.node.basis = Basis.IDENTITY
	p_stick.node.basis = Basis.IDENTITY
	p_mouse.controls = Vector3(0, 0, 1.0)
	p_stick.controls = Vector3(0, 0, 1.0)
	p_mouse.input_age = 0.0
	p_stick.input_age = 0.0
	p_mouse.velocity = -p_mouse.node.global_basis.z * scene.FLIGHT[3].cruise
	p_stick.velocity = -p_stick.node.global_basis.z * scene.FLIGHT[3].cruise
	
	scene._fly(p_mouse, 0.1)
	scene._fly(p_stick, 0.1)
	
	var d_yaw_mouse: float = absf(p_mouse.node.rotation.y)
	var d_yaw_stick: float = absf(p_stick.node.rotation.y)
	var yaw_ratio: float = d_yaw_stick / d_yaw_mouse
	assert(absf(yaw_ratio - 1.15) < 0.005, "Raw-stick yaw rate ratio should be 1.15, got: %f" % yaw_ratio)
	
	p_mouse.node.queue_free()
	p_stick.node.queue_free()
	scene.players.erase(101)
	scene.players.erase(102)
	print("  -> TEST 3 PASSED: Server-side +15% turn-rate ceiling buff verified across all 3 axes.")

# ------------------------------------------------------------------------------
# TEST 4: 2.5° Auto-Gimbal Cone Deflection Math
# ------------------------------------------------------------------------------
func _test_4_auto_gimbal_cone_deflection() -> void:
	print("[TEST 4] Verifying 2.5° cannon auto-gimbal convergence cone deflection math...")
	var origin := Vector3.ZERO
	var forward := Vector3(0, 0, -1)
	
	# Case 4A: Target within 2.5° cone (1.5° offset) -> Full convergence onto target
	var angle_in: float = deg_to_rad(1.5)
	var target_in := Vector3(sin(angle_in) * 100.0, 0, -cos(angle_in) * 100.0)
	var dir_stick_in: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, target_in, true, 2.5)
	var err_in: float = dir_stick_in.angle_to(target_in.normalized())
	assert(err_in < 0.0001, "Target within 2.5° cone should have 100%% convergence, got err: %f" % err_in)
	
	# Case 4B: Target outside 2.5° cone (6.0° offset) -> Deflection clamped to exactly 2.5°
	var angle_out: float = deg_to_rad(6.0)
	var target_out := Vector3(sin(angle_out) * 100.0, 0, -cos(angle_out) * 100.0)
	var dir_stick_out: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, target_out, true, 2.5)
	var deflection: float = forward.angle_to(dir_stick_out)
	assert(absf(deflection - deg_to_rad(2.5)) < 0.0002, "Deflection should equal max 2.5 deg, got: %f deg" % rad_to_deg(deflection))
	var remaining_gap: float = dir_stick_out.angle_to(target_out.normalized())
	assert(absf(remaining_gap - deg_to_rad(3.5)) < 0.0002, "Remaining angular gap should be 3.5 deg, got: %f deg" % rad_to_deg(remaining_gap))
	
	# Case 4C: Non-raw-stick player (is_raw_stick = false) receives ZERO gimbal deflection
	var dir_mouse: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, target_in, false, 2.5)
	assert(dir_mouse.is_equal_approx(forward), "Non-raw-stick player must fire strictly along boresight forward")
	
	# Case 4D: Target behind aircraft (rear hemisphere) -> Ignored, fires forward
	var target_rear := Vector3(0, 0, 100.0)
	var dir_rear: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, target_rear, true, 2.5)
	assert(dir_rear.is_equal_approx(forward), "Rear targets must be ignored by forward auto-gimbal")
	
	# Case 4E: Target directly on boresight (0.0° offset) -> Stable forward
	var target_bore := Vector3(0, 0, -100.0)
	var dir_bore: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, target_bore, true, 2.5)
	assert(dir_bore.is_equal_approx(forward), "Boresight target must fire forward without jitter")
	print("  -> TEST 4 PASSED: 2.5° auto-gimbal convergence cone deflection math verified.")

# ------------------------------------------------------------------------------
# TEST 5: Network Device Tagging & Target Selection Integration
# ------------------------------------------------------------------------------
func _test_5_network_tagging_and_integration(scene: Node3D) -> void:
	print("[TEST 5] Verifying network device tagging (is_raw_stick) and multi-target selection...")
	scene._spawn_server_player(103, 0)
	var state: Dictionary = scene.players[103]
	
	# Test 5A: _set_controls with is_raw_stick = true
	scene._set_controls(103, 0.5, -0.2, 0.1, 0.8, true, false, false, true)
	assert(state.is_raw_stick == true, "Player state must record is_raw_stick = true")
	assert(state.controls == Vector3(0.5, -0.2, 0.1), "Controls should be saved correctly")
	
	# Test 5B: _set_controls with is_raw_stick = false
	scene._set_controls(103, 0.0, 0.0, 0.0, 0.5, false, false, false, false)
	assert(state.is_raw_stick == false, "Player state must record is_raw_stick = false")
	
	# Test 5C: Multi-target selection picks closest target to boresight in forward hemisphere
	var shooter_origin := Vector3(0, 500, 0)
	var shooter_fwd := Vector3(0, 0, -1)
	var mock_targets := [
		{"node": Node3D.new(), "p": Vector3(200, 500, -200), "destroyed": false}, # 45 deg right
		{"node": Node3D.new(), "p": Vector3(10, 500, -500), "destroyed": false},  # ~1.1 deg right (best!)
		{"node": Node3D.new(), "p": Vector3(0, 500, 500), "destroyed": false},   # Behind
		{"node": Node3D.new(), "p": Vector3(5, 500, -500), "destroyed": true},   # Dead
	]
	for m in mock_targets:
		scene.add_child(m.node)
		m.node.global_position = m.p
	
	var best: Vector3 = MouseAim.find_best_auto_gimbal_target(shooter_origin, shooter_fwd, mock_targets)
	assert(best == Vector3(10, 500, -500), "Should pick closest living target in forward cone (10, 500, -500)")
	
	for m in mock_targets:
		m.node.queue_free()
	state.node.queue_free()
	scene.players.erase(103)
	print("  -> TEST 5 PASSED: Network device tagging and target selection fully operational.")

# ------------------------------------------------------------------------------
# TEST 6: Runtime Camera3D Projection, Cursor Centering & Heading Sync Persistence
# ------------------------------------------------------------------------------
func _test_6_runtime_cursor_and_camera_projection(scene: Node3D) -> void:
	print("[TEST 6] Verifying runtime Camera3D aim projection, cursor centering & heading sync...")
	
	scene.camera.global_transform = Transform3D.IDENTITY
	var vp: Viewport = scene.camera.get_viewport()
	var vp_size: Vector2 = vp.get_visible_rect().size if vp else Vector2(1280, 720)
	var center: Vector2 = vp_size * 0.5
	var max_radius: float = minf(vp_size.x, vp_size.y) * 0.42
	
	# Subtest 6A: Virtual Cursor Centering on First Relative Input
	# Before input, virtual_cursor is uninitialized (Vector2.ZERO).
	# A small mouse nudge must center the cursor first, preventing catastrophic snap to outer quadrant.
	var aim := MouseAim.new()
	assert(aim.virtual_cursor == Vector2.ZERO, "Virtual cursor should initially be Vector2.ZERO sentinel")
	aim.handle_mouse_motion(Vector2(2.0, 0.0), vp_size)
	var expected_pos := center + Vector2(2.0, 0.0)
	assert(aim.virtual_cursor.distance_to(expected_pos) < 0.01,
		"Cursor should smoothly move from center to (center + delta), got: %s (expected %s)" % [aim.virtual_cursor, expected_pos])
	print("  -> Subtest 6A passed: Virtual cursor initializes cleanly to viewport center upon relative motion.")
	
	# Subtest 6B: Circular Clamping Radius Boundary
	# Large input must clamp virtual_cursor precisely along the deflection vector at max_radius.
	aim.handle_mouse_motion(Vector2(5000.0, 0.0), vp_size)
	var dist_from_center: float = aim.virtual_cursor.distance_to(center)
	assert(absf(dist_from_center - max_radius) < 0.05,
		"Clamped cursor distance from center should equal max_radius (%f), got: %f" % [max_radius, dist_from_center])
	assert(is_equal_approx(aim.virtual_cursor.y, center.y),
		"Horizontal mouse motion should preserve Y center coordinate, got: %f" % aim.virtual_cursor.y)
	print("  -> Subtest 6B passed: Virtual cursor clamps smoothly to max radius circular perimeter.")
	
	# Subtest 6C: Runtime update_mouse_aim with Camera3D (Boresight & Zero Top-Left Bias)
	# Uninitialized cursor with a Camera3D must center cursor and project along boresight (0, 0, -1).
	var aim_cam := MouseAim.new()
	var plane_xform := Transform3D.IDENTITY
	var res_cam: Dictionary = aim_cam.update_mouse_aim(scene.camera, plane_xform, 0.016)
	assert(aim_cam.virtual_cursor == center,
		"update_mouse_aim must initialize virtual_cursor to viewport center, got: %s" % aim_cam.virtual_cursor)
	var boresight_err: float = res_cam.aim_dir.angle_to(Vector3(0, 0, -1))
	assert(boresight_err < 0.005,
		"Aim direction at center must align with boresight (0, 0, -1), angle error: %f rad" % boresight_err)
	assert(absf(res_cam.pitch) < 0.05 and absf(res_cam.roll) < 0.05 and absf(res_cam.yaw) < 0.05,
		"Centered boresight must produce near-zero control commands, got pitch=%f roll=%f yaw=%f" % [res_cam.pitch, res_cam.roll, res_cam.yaw])
	print("  -> Subtest 6C passed: update_mouse_aim projects cleanly through boresight without top-left bias.")
	
	# Subtest 6D: Heading Synchronization Persistence Across Consecutive Frames
	# After manual maneuvers (e.g. 30 deg yaw), sync_to_plane_heading must synchronize the cursor
	# so the next update_mouse_aim does not overwrite heading or command violent snap-back.
	var aim_sync := MouseAim.new()
	var turned_xform := Transform3D(Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(30.0)), Vector3.ZERO)
	var turned_fwd: Vector3 = -turned_xform.basis.z
	scene.camera.global_transform = turned_xform
	aim_sync.sync_to_plane_heading(turned_xform, scene.camera)
	var res_sync: Dictionary = aim_sync.update_mouse_aim(scene.camera, turned_xform, 0.016)
	var sync_err: float = res_sync.aim_dir.angle_to(turned_fwd)
	assert(sync_err < 0.01,
		"aim_dir must persist plane forward heading across frames without snapping back, angle error: %f rad" % sync_err)
	assert(absf(res_sync.pitch) < 0.05 and absf(res_sync.yaw) < 0.05,
		"Synchronized heading must not generate large pitch/yaw error commands, got pitch=%f yaw=%f" % [res_sync.pitch, res_sync.yaw])
	
	# Frame 2 check: consecutive frame without input continues to persist heading without snapback
	var res_sync2: Dictionary = aim_sync.update_mouse_aim(scene.camera, turned_xform, 0.016)
	var sync_err2: float = res_sync2.aim_dir.angle_to(turned_fwd)
	assert(sync_err2 < 0.01,
		"Heading must persist on subsequent frames, got angle error: %f rad" % sync_err2)
	assert(absf(res_sync2.pitch) < 0.05 and absf(res_sync2.yaw) < 0.05,
		"Frame 2 control commands must remain near 0")
	print("  -> Subtest 6D passed: Heading synchronization persists across consecutive update_mouse_aim frames.")

	# Subtest 6E: Deferred Sync (calling sync_to_plane_heading without camera)
	var aim_def := MouseAim.new()
	aim_def.handle_mouse_motion(Vector2(-100, 50), vp_size)
	aim_def.sync_to_plane_heading(turned_xform) # No camera passed
	assert(aim_def._pending_sync == true, "Pending sync should be set when camera is omitted")
	var def_res: Dictionary = aim_def.update_mouse_aim(scene.camera, turned_xform, 0.016)
	var def_err: float = def_res.aim_dir.angle_to(turned_fwd)
	assert(def_err < 0.01, "Deferred sync must align aim_dir on subsequent update_mouse_aim, error: %f rad" % def_err)
	assert(absf(def_res.pitch) < 0.05, "Deferred pitch command must be near 0")
	print("  -> Subtest 6E passed: Deferred heading sync without camera works correctly.")

	# Subtest 6F: Extreme target behind camera safely resets to screen center
	var rev_basis := Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(180.0))
	var rev_xform := Transform3D(rev_basis, Vector3.ZERO)
	aim_sync.sync_to_plane_heading(rev_xform, scene.camera)
	assert(aim_sync.virtual_cursor.distance_to(center) < 1.0,
		"Cursor should safely fallback to center if target is behind camera")
	print("  -> Subtest 6F passed: Target behind camera safely falls back to viewport center.")

	# Subtest 6G: Controller joystick input deflection and neutral auto-return
	var aim_stick := MouseAim.new()
	aim_stick.handle_stick_input(Vector2(1.0, 0.0), vp_size, 0.0)
	var expected_stick_pos := center + Vector2(max_radius, 0.0)
	assert(aim_stick.virtual_cursor.distance_to(expected_stick_pos) < 0.1,
		"Stick deflection must move virtual_cursor to max_radius right, got %s (expected %s)" % [aim_stick.virtual_cursor, expected_stick_pos])
	aim_stick.handle_stick_input(Vector2.ZERO, vp_size, 0.0)
	assert(aim_stick.virtual_cursor.distance_to(center) < 0.1,
		"Neutral stick must return virtual_cursor to center, got %s" % aim_stick.virtual_cursor)
	print("  -> Subtest 6G passed: Controller joystick input deflects targeting circle and auto-centers.")
	print("  -> TEST 6 PASSED: Runtime Camera3D projection, cursor centering & heading sync verified.")
