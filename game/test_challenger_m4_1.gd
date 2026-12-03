extends SceneTree

# ==============================================================================
# EMPIRICAL ADVERSARIAL STRESS TEST SUITE: test_challenger_m4_1.gd
# Challenger: teamwork_challenger_m4_1_replacement
# Scope: Mouse-Aim Virtual Instructor Solver & Auto-Gimbal Geometry
# ==============================================================================

const MouseAim = preload("res://mouse_aim.gd")

var total_tests := 0
var passed_tests := 0
var failed_tests := 0
var failure_log := []

func _initialize() -> void:
	call_deferred("_run_adversarial_suite")

func record_result(test_name: String, passed: bool, detail: String = "") -> void:
	total_tests += 1
	if passed:
		passed_tests += 1
		print("  [PASS] %s" % test_name)
	else:
		failed_tests += 1
		var msg := "  [FAIL] %s - %s" % [test_name, detail]
		print(msg)
		failure_log.append(msg)

func _run_adversarial_suite() -> void:
	print("======================================================================")
	print("  STARTING EMPIRICAL ADVERSARIAL STRESS TEST SUITE: test_challenger_m4_1")
	print("======================================================================")
	
	_test_scenario_1_opposite_heading_180()
	_test_scenario_2_pure_vertical_climbs_dives()
	_test_scenario_3_inverted_flight_dynamics()
	_test_scenario_4_delta_time_extremes()
	_test_scenario_5_degenerate_and_nan_inputs()
	_test_scenario_6_auto_gimbal_boundary_geometry()
	_test_scenario_7_multi_target_selection_stress()
	
	print("======================================================================")
	print("  ADVERSARIAL STRESS TEST RESULTS:")
	print("  Total Tests:  %d" % total_tests)
	print("  Passed Tests: %d" % passed_tests)
	print("  Failed Tests: %d" % failed_tests)
	if failed_tests > 0:
		print("  FAILURES DETECTED:")
		for f in failure_log:
			print("    " + f)
	print("======================================================================")
	
	quit(0 if failed_tests == 0 else 1)

# ------------------------------------------------------------------------------
# SCENARIO 1: Opposite Heading (180° Reversal / Behind Nose)
# ------------------------------------------------------------------------------
func _test_scenario_1_opposite_heading_180() -> void:
	print("\n--- SCENARIO 1: Opposite Heading (180° Reversal) Stress ---")
	var state := {}
	var basis := Basis.IDENTITY # forward = (0, 0, -1), up = (0, 1, 0), right = (1, 0, 0)
	var rear := Vector3(0, 0, 1) # exactly 180° behind
	
	# 1A: Exact 180° rear static solver
	var res_exact: Dictionary = MouseAim.solve_instructor(basis, rear, 0.016, state)
	var no_nan := not is_nan(res_exact.pitch) and not is_nan(res_exact.roll) and not is_nan(res_exact.yaw)
	var no_inf := not is_inf(res_exact.pitch) and not is_inf(res_exact.roll) and not is_inf(res_exact.yaw)
	var bounded := absf(res_exact.pitch) <= 1.0 and absf(res_exact.roll) <= 1.0 and absf(res_exact.yaw) <= 1.0
	record_result("1A_exact_180_no_nan_inf_bounded", no_nan and no_inf and bounded,
		"pitch=%f, roll=%f, yaw=%f" % [res_exact.pitch, res_exact.roll, res_exact.yaw])
	
	# 1B: Perturbations around 180° rear (check derivative and control stability)
	var perturbations := [
		Vector3(0.001, 0, 1).normalized(),
		Vector3(-0.001, 0, 1).normalized(),
		Vector3(0, 0.001, 1).normalized(),
		Vector3(0, -0.001, 1).normalized(),
		Vector3(0.001, 0.001, 1).normalized()
	]
	var pert_stable := true
	for p in perturbations:
		var st := {}
		var r: Dictionary = MouseAim.solve_instructor(basis, p, 0.016, st)
		if is_nan(r.pitch) or is_nan(r.roll) or is_nan(r.yaw) or absf(r.pitch) > 1.0 or absf(r.roll) > 1.0 or absf(r.yaw) > 1.0:
			pert_stable = false
			break
	record_result("1B_perturbed_180_rear_stability", pert_stable)
	
	# 1C: Dynamic 180° reversal simulation over 180 frames (3.0s)
	# Aircraft starts heading -Z, aim vector placed at +Z.
	# Should pull pitch/yaw smoothly and rotate towards target without divergence.
	var curr_basis := Basis.IDENTITY
	var target_rear := Vector3(0, 0, 1)
	var sim_state := {}
	var sim_stable := true
	var dt := 1.0 / 60.0
	
	for frame in 180:
		var ctrl: Dictionary = MouseAim.solve_instructor(curr_basis, target_rear, dt, sim_state)
		if is_nan(ctrl.pitch) or is_nan(ctrl.roll) or is_nan(ctrl.yaw):
			sim_stable = false
			break
		# Apply Interceptor angular rates
		curr_basis = curr_basis.rotated(curr_basis.x, ctrl.pitch * 1.55 * dt)
		curr_basis = curr_basis.rotated(curr_basis.z, -ctrl.roll * 3.80 * dt)
		curr_basis = curr_basis.rotated(curr_basis.y, -ctrl.yaw * 2.20 * dt)
		curr_basis = curr_basis.orthonormalized()
	
	var final_nose := -curr_basis.z
	var angle_to_rear: float = acos(clampf(final_nose.dot(target_rear), -1.0, 1.0))
	var converged: bool = angle_to_rear < deg_to_rad(20.0) # Within 20 deg of completing 180 reversal in 3s
	record_result("1C_dynamic_180_reversal_convergence", sim_stable and converged,
		"Final angle to target: %f deg (expected < 20 deg)" % rad_to_deg(angle_to_rear))

# ------------------------------------------------------------------------------
# SCENARIO 2: Pure Vertical Climbs and Dives (Gimbal Lock & Pole Stress)
# ------------------------------------------------------------------------------
func _test_scenario_2_pure_vertical_climbs_dives() -> void:
	print("\n--- SCENARIO 2: Pure Vertical Climbs & Dives (Gimbal Lock) Stress ---")
	
	# 2A: Exact Pure Vertical Climb (boresight colinear with +Y world UP)
	var basis_climb := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.UP) # forward = -basis.z = UP (0, 1, 0)
	var state_climb := {}
	var res_climb: Dictionary = MouseAim.solve_instructor(basis_climb, Vector3.UP, 0.016, state_climb)
	var climb_clean := not is_nan(res_climb.pitch) and not is_nan(res_climb.roll) and not is_nan(res_climb.yaw)
	climb_clean = climb_clean and absf(res_climb.roll) < 0.1 # Should NOT spin violently when aiming straight up
	record_result("2A_pure_vertical_climb_no_nan_no_spin", climb_clean,
		"pitch=%f, roll=%f, yaw=%f" % [res_climb.pitch, res_climb.roll, res_climb.yaw])
	
	# 2B: Pure Vertical Dive (boresight colinear with -Y world DOWN)
	var basis_dive := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.DOWN) # forward = DOWN (0, -1, 0)
	var state_dive := {}
	var res_dive: Dictionary = MouseAim.solve_instructor(basis_dive, Vector3.DOWN, 0.016, state_dive)
	var dive_clean := not is_nan(res_dive.pitch) and not is_nan(res_dive.roll) and not is_nan(res_dive.yaw)
	dive_clean = dive_clean and absf(res_dive.roll) < 0.1
	record_result("2B_pure_vertical_dive_no_nan_no_spin", dive_clean,
		"pitch=%f, roll=%f, yaw=%f" % [res_dive.pitch, res_dive.roll, res_dive.yaw])
	
	# 2C: Full 360° Vertical Pitch Loop Simulation (checking continuity across poles)
	# Rotate pitch from 0 to 360 degrees in 1-degree increments with forward aim
	var loop_clean := true
	var state_loop := {}
	for deg in 360:
		var pitch_rad: float = deg_to_rad(float(deg))
		var b: Basis = Basis.IDENTITY.rotated(Vector3.RIGHT, pitch_rad)
		var aim_fwd := -b.z
		var r: Dictionary = MouseAim.solve_instructor(b, aim_fwd, 0.016, state_loop)
		if is_nan(r.pitch) or is_nan(r.roll) or is_nan(r.yaw):
			loop_clean = false
			break
		if is_inf(r.pitch) or is_inf(r.roll) or is_inf(r.yaw):
			loop_clean = false
			break
		# When aim is colinear with nose, controls should be near zero throughout entire 360 loop
		if absf(r.pitch) > 0.05 or absf(r.yaw) > 0.05:
			loop_clean = false
			break
	record_result("2C_full_360_vertical_loop_continuity", loop_clean)

# ------------------------------------------------------------------------------
# SCENARIO 3: Inverted Flight (Upside-Down / Roll Inversion Investigation)
# ------------------------------------------------------------------------------
func _test_scenario_3_inverted_flight_dynamics() -> void:
	print("\n--- SCENARIO 3: Inverted Flight & Roll Inversion Analysis ---")
	
	# Case 3A: Pure inverted flight (180° roll, wings level to horizon, upside down)
	# up = (0, -1, 0), right = (-1, 0, 0), forward = (0, 0, -1)
	var basis_inverted := Basis.IDENTITY.rotated(Vector3.FORWARD, deg_to_rad(180.0))
	var state_inv := {}
	var res_inv: Dictionary = MouseAim.solve_instructor(basis_inverted, Vector3(0, 0, -1), 0.016, state_inv)
	
	# Let's inspect what the solver does:
	# Does it roll to right itself (up = +Y)? Or does it treat right.y = 0 as settled?
	# In War Thunder / arcade flight, an inverted plane with cursor forward should either:
	# 1. Roll 180° to return wings upright (up.y > 0), OR
	# 2. Remain stable if wings are level.
	print("  [INFO 3A] Inverted (180 deg bank) with boresight aim: pitch=%f, roll=%f, yaw=%f, w_btt=%f" % [
		res_inv.pitch, res_inv.roll, res_inv.yaw, res_inv.w_btt
	])
	
	# Case 3B: Banked 170° (10° off inverted)
	var basis_170 := Basis.IDENTITY.rotated(Vector3.FORWARD, deg_to_rad(170.0))
	var state_170 := {}
	var res_170: Dictionary = MouseAim.solve_instructor(basis_170, Vector3(0, 0, -1), 0.016, state_170)
	print("  [INFO 3B] Banked 170 deg: roll_cmd=%f (right.y=%f)" % [res_170.roll, basis_170.x.y])
	
	# Case 3C: Dynamic inverted flight behavior under closed loop
	# Start at 170° bank and let instructor fly for 60 frames (1s)
	var curr_b := basis_170
	var state_dyn := {}
	var dt := 1.0 / 60.0
	for frame in 60:
		var ctrl: Dictionary = MouseAim.solve_instructor(curr_b, Vector3(0, 0, -1), dt, state_dyn)
		curr_b = curr_b.rotated(curr_b.z, -ctrl.roll * 3.80 * dt)
		curr_b = curr_b.orthonormalized()
	
	var final_up := curr_b.y
	print("  [INFO 3C] After 60 frames from 170 deg bank: up.y = %f (if > 0.0, rolled upright; if < 0.0, settled inverted)" % final_up.y)
	
	# Verify that inverted flight does not cause NaN or Inf or unbounded divergence
	var inv_safe := not is_nan(res_inv.pitch) and not is_nan(res_inv.roll) and not is_nan(res_inv.yaw)
	inv_safe = inv_safe and not is_nan(res_170.pitch) and not is_nan(res_170.roll) and not is_nan(res_170.yaw)
	record_result("3A_inverted_flight_no_nan_or_divergence", inv_safe)

# ------------------------------------------------------------------------------
# SCENARIO 4: Delta Time Extremes (dt = 0.0, dt = 0.5, dt = 0.0001, dt < 0)
# ------------------------------------------------------------------------------
func _test_scenario_4_delta_time_extremes() -> void:
	print("\n--- SCENARIO 4: Delta Time Extremes Stress ---")
	var basis := Basis.IDENTITY
	var aim := Vector3(0.5, 0.5, -1.0).normalized()
	
	# 4A: dt = 0.0 (zero step / division by zero trap)
	var s0 := {"prev_pitch_err": 0.5, "prev_roll_err": 0.5, "prev_yaw_err": 0.5}
	var res_0: Dictionary = MouseAim.solve_instructor(basis, aim, 0.0, s0)
	var clean_0 := not is_nan(res_0.pitch) and not is_nan(res_0.roll) and not is_nan(res_0.yaw)
	clean_0 = clean_0 and not is_inf(res_0.pitch) and not is_inf(res_0.roll) and not is_inf(res_0.yaw)
	record_result("4A_dt_zero_division_guard", clean_0, "pitch=%f, roll=%f, yaw=%f" % [res_0.pitch, res_0.roll, res_0.yaw])
	
	# 4B: dt = 0.00001 (micro-step high derivative trap)
	var s_micro := {"prev_pitch_err": 0.1, "prev_roll_err": 0.1, "prev_yaw_err": 0.1}
	var res_micro: Dictionary = MouseAim.solve_instructor(basis, aim, 0.00001, s_micro)
	var clean_micro := absf(res_micro.pitch) <= 1.0 and absf(res_micro.roll) <= 1.0 and absf(res_micro.yaw) <= 1.0
	record_result("4B_dt_microstep_derivative_clamping", clean_micro,
		"pitch=%f, roll=%f, yaw=%f" % [res_micro.pitch, res_micro.roll, res_micro.yaw])
	
	# 4C: dt = 0.5 (macro lag spike 2 FPS)
	var s_macro := {"prev_pitch_err": 0.5, "prev_roll_err": 0.5, "prev_yaw_err": 0.5}
	var res_macro: Dictionary = MouseAim.solve_instructor(basis, aim, 0.5, s_macro)
	var clean_macro := not is_nan(res_macro.pitch) and not is_nan(res_macro.roll) and not is_nan(res_macro.yaw)
	record_result("4C_dt_macro_lag_spike_stability", clean_macro)
	
	# 4D: dt < 0.0 (negative dt trap)
	var s_neg := {"prev_pitch_err": 0.5, "prev_roll_err": 0.5, "prev_yaw_err": 0.5}
	var res_neg: Dictionary = MouseAim.solve_instructor(basis, aim, -0.016, s_neg)
	var clean_neg := not is_nan(res_neg.pitch) and not is_nan(res_neg.roll) and not is_nan(res_neg.yaw)
	record_result("4D_negative_dt_guard", clean_neg)

# ------------------------------------------------------------------------------
# SCENARIO 5: Degenerate & NaN / Inf Input Vectors
# ------------------------------------------------------------------------------
func _test_scenario_5_degenerate_and_nan_inputs() -> void:
	print("\n--- SCENARIO 5: Degenerate & NaN/Inf Input Stress ---")
	var basis := Basis.IDENTITY
	
	# 5A: Vector3.ZERO aim vector
	var s_zero := {}
	var res_zero: Dictionary = MouseAim.solve_instructor(basis, Vector3.ZERO, 0.016, s_zero)
	var clean_zero := not is_nan(res_zero.pitch) and not is_nan(res_zero.roll) and not is_nan(res_zero.yaw)
	record_result("5A_vector3_zero_aim_fallback", clean_zero,
		"pitch=%f, roll=%f, yaw=%f" % [res_zero.pitch, res_zero.roll, res_zero.yaw])
	
	# 5B: Vector3(NAN, NAN, NAN) aim vector
	var nan_vec := Vector3(NAN, NAN, NAN)
	var s_nan := {}
	var res_nan: Dictionary = MouseAim.solve_instructor(basis, nan_vec, 0.016, s_nan)
	var clean_nan := not is_nan(res_nan.pitch) and not is_nan(res_nan.roll) and not is_nan(res_nan.yaw)
	record_result("5B_nan_aim_vector_resilience", clean_nan,
		"pitch=%f, roll=%f, yaw=%f (WARNING: NaN propagation detected if false)" % [res_nan.pitch, res_nan.roll, res_nan.yaw])
	
	# 5C: Vector3(INF, 0, 0) aim vector
	var inf_vec := Vector3(INF, 0, 0)
	var s_inf := {}
	var res_inf: Dictionary = MouseAim.solve_instructor(basis, inf_vec, 0.016, s_inf)
	var clean_inf := not is_nan(res_inf.pitch) and not is_nan(res_inf.roll) and not is_nan(res_inf.yaw)
	record_result("5C_inf_aim_vector_resilience", clean_inf)

# ------------------------------------------------------------------------------
# SCENARIO 6: Auto-Gimbal Boundary Geometry (Exact 2.5°, Colinear, 90°, 180°)
# ------------------------------------------------------------------------------
func _test_scenario_6_auto_gimbal_boundary_geometry() -> void:
	print("\n--- SCENARIO 6: Auto-Gimbal Boundary Geometry Stress ---")
	var origin := Vector3.ZERO
	var forward := Vector3(0, 0, -1)
	
	# 6A: Target EXACTLY on 2.500000° boundary
	var angle_boundary: float = deg_to_rad(2.5)
	var target_boundary := Vector3(sin(angle_boundary) * 100.0, 0, -cos(angle_boundary) * 100.0)
	var dir_boundary: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, target_boundary, true, 2.5)
	var dev_boundary: float = forward.angle_to(dir_boundary)
	var is_exact_boundary := absf(dev_boundary - deg_to_rad(2.5)) < 0.0001
	record_result("6A_exact_2_5_deg_boundary_convergence", is_exact_boundary,
		"Deflection: %f deg (expected 2.500000)" % rad_to_deg(dev_boundary))
	
	# 6B: Target slightly outside (2.5001°) vs slightly inside (2.4999°) - Continuity check
	var t_inside := Vector3(sin(deg_to_rad(2.4999)) * 100.0, 0, -cos(deg_to_rad(2.4999)) * 100.0)
	var t_outside := Vector3(sin(deg_to_rad(2.5001)) * 100.0, 0, -cos(deg_to_rad(2.5001)) * 100.0)
	var dir_in: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_inside, true, 2.5)
	var dir_out: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_outside, true, 2.5)
	var angle_diff := dir_in.angle_to(dir_out)
	var is_continuous := angle_diff < deg_to_rad(0.001)
	record_result("6B_boundary_c0_continuity", is_continuous,
		"Angle difference across boundary: %f deg" % rad_to_deg(angle_diff))
	
	# 6C: Boresight colinear target (0.0° offset, origin offset)
	var t_boresight := Vector3(0, 0, -500.0)
	var dir_bore: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_boresight, true, 2.5)
	var is_bore_clean := dir_bore.is_equal_approx(forward)
	record_result("6C_boresight_colinear_stability", is_bore_clean)
	
	# 6D: Target exactly at shooter origin (distance = 0.0)
	var t_zero := Vector3.ZERO
	var dir_zero: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_zero, true, 2.5)
	var is_zero_clean := dir_zero.is_equal_approx(forward)
	record_result("6D_target_at_shooter_origin", is_zero_clean)
	
	# 6E: Target exactly at 90.0° azimuth (perpendicular: dot = 0.0)
	var t_90 := Vector3(100.0, 0, 0)
	var dir_90: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_90, true, 2.5)
	# Should NOT gimbal to 90 degrees; dot <= 0.0 must return boresight forward
	var is_90_clean := dir_90.is_equal_approx(forward)
	record_result("6E_perpendicular_90_deg_rejection", is_90_clean,
		"Expected forward (0,0,-1), got (%f, %f, %f)" % [dir_90.x, dir_90.y, dir_90.z])
	
	# 6F: Target at 180° rear (behind aircraft: dot = -1.0)
	var t_180 := Vector3(0, 0, 100.0)
	var dir_180: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_180, true, 2.5)
	var is_180_clean := dir_180.is_equal_approx(forward)
	record_result("6F_rear_180_deg_rejection", is_180_clean)

# ------------------------------------------------------------------------------
# SCENARIO 7: Multi-Target Selection Stress (Clutter, Range, Destroyed Status)
# ------------------------------------------------------------------------------
func _test_scenario_7_multi_target_selection_stress() -> void:
	print("\n--- SCENARIO 7: Multi-Target Selection Stress ---")
	var origin := Vector3(0, 100, 0)
	var forward := Vector3(0, 0, -1)
	
	# Empty array check
	var best_empty: Vector3 = MouseAim.find_best_auto_gimbal_target(origin, forward, [])
	record_result("7A_empty_targets_array", best_empty == Vector3.ZERO)
	
	# Cluttered targets list with invalid, out-of-range, behind, and destroyed targets
	var targets := [
		{"p": Vector3(0, 100, 500), "destroyed": false},          # 180° behind (invalid)
		{"p": Vector3(500, 100, 0), "destroyed": false},          # 90° right (invalid)
		{"p": Vector3(1, 100, -1500), "destroyed": false},        # 0.04° but 1500m (out of 1200m range)
		{"p": Vector3(0.5, 100, -200), "destroyed": true},        # 0.14° but destroyed (invalid)
		{"p": Vector3(20, 100, -300), "destroyed": false},        # ~3.8° living candidate
		{"p": Vector3(5, 100, -300), "destroyed": false},         # ~0.95° living candidate (BEST!)
	]
	var best_target: Vector3 = MouseAim.find_best_auto_gimbal_target(origin, forward, targets)
	var expected := Vector3(5, 100, -300)
	record_result("7B_cluttered_target_selection_prioritization", best_target == expected,
		"Expected %s, got %s" % [expected, best_target])
