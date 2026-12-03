extends SceneTree

# ==============================================================================
# EMPIRICAL ADVERSARIAL STRESS TEST SUITE: test_challenger_m5_1.gd
# Challenger: teamwork_challenger_m5_1
# Milestone 5: Combat Edge Cases, Overheat Thresholds, Seeker Contention & Auto-Gimbal
# ==============================================================================

const CombatManager = preload("res://combat.gd")
const MouseAim = preload("res://mouse_aim.gd")

var total_tests := 0
var passed_tests := 0
var failed_tests := 0
var failure_log: Array[String] = []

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
	print("  STARTING EMPIRICAL ADVERSARIAL STRESS TEST SUITE: test_challenger_m5_1")
	print("======================================================================")
	
	_test_domain_1_rapid_trigger_tap_near_overheat()
	_test_domain_2_seeker_head_multi_target_contention()
	_test_domain_3_seeker_candidate_death_and_despawn()
	_test_domain_4_seeker_cone_boundary_and_cosine_extremes()
	_test_domain_5_auto_gimbal_deflection_clamping()
	_test_domain_6_flares_and_missile_decoy_edge_cases()
	_test_domain_7_main_scene_and_script_compilation()

	print("======================================================================")
	print("  ADVERSARIAL STRESS TEST RESULTS:")
	print("  Total Tests:  %d" % total_tests)
	print("  Passed Tests: %d" % passed_tests)
	print("  Failed Tests: %d" % failed_tests)
	if failed_tests > 0:
		print("  FAILURES DETECTED (%d):" % failed_tests)
		for f in failure_log:
			print(f)
	else:
		print("  ALL TESTS PASSED CLEANLY.")
	print("======================================================================")
	
	if failed_tests > 0:
		quit(1)
	else:
		quit(0)

# ==============================================================================
# DOMAIN 1: Rapid Trigger Tap / Release Edge Conditions Near Overheat (99.0 - 100.0)
# ==============================================================================
func _test_domain_1_rapid_trigger_tap_near_overheat() -> void:
	print("\n--- DOMAIN 1: Rapid Trigger Tap / Release Edge Conditions (99.0 - 100.0 Heat) ---")
	var cm := CombatManager.new()
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	var cs: Dictionary = cm.get_state(1)
	
	# 1A: Advance heat to 99.0 exactly
	cs.gun_heat = 99.0
	cs.is_overheated = false
	cs.primary_timer = 0.0
	cs.cool_delay_timer = 0.0
	
	# Fire one shot at 99.0 heat: should fire and push heat to 100.0 with overheat = true
	var res1: Dictionary = cm.update_gun_heat_and_cooldowns(1, 1.0 / 60.0, true)
	var pass_1a: bool = res1.can_fire == true and is_equal_approx(res1.heat, 100.0) and res1.is_overheated == true and cs.is_overheated == true
	record_result("1A_threshold_transition_fires_final_shot_and_locks_at_100", pass_1a,
		"Expected can_fire=true, heat=100.0, overheated=true. Got can_fire=%s, heat=%f, overheated=%s" % [res1.can_fire, res1.heat, res1.is_overheated])
	
	# 1B: Immediate next frame trigger held: MUST NOT fire, heat dissipates along lockout cooling
	var res1b: Dictionary = cm.update_gun_heat_and_cooldowns(1, 1.0 / 60.0, true)
	var pass_1b: bool = res1b.can_fire == false and res1b.is_overheated == true and res1b.heat < 100.0
	record_result("1B_lockout_persists_under_held_trigger", pass_1b,
		"Expected can_fire=false, overheated=true, heat < 100. Got can_fire=%s, overheated=%s, heat=%f" % [res1b.can_fire, res1b.is_overheated, res1b.heat])
	
	# 1C: Rapid tap/release micro-pulses right at 99.5 heat
	cs.gun_heat = 99.5
	cs.is_overheated = false
	cs.primary_timer = 0.05
	cs.cool_delay_timer = 0.18
	
	var res1c: Dictionary = cm.update_gun_heat_and_cooldowns(1, 1.0 / 60.0, true)
	var pass_1c: bool = res1c.can_fire == false and is_equal_approx(res1c.heat, 99.5) and res1c.is_overheated == false
	record_result("1C_rapid_tap_respects_rate_of_fire_timer_without_heat_accumulation", pass_1c,
		"Expected can_fire=false, heat=99.5, overheated=false. Got can_fire=%s, heat=%f" % [res1c.can_fire, res1c.heat])
	
	# 1D: Cool-delay timer preservation
	cs.gun_heat = 99.0
	cs.is_overheated = false
	cs.primary_timer = 0.0
	cs.cool_delay_timer = 0.15
	
	cm.update_gun_heat_and_cooldowns(1, 0.05, false)
	var pass_1d_cool: bool = is_equal_approx(cs.gun_heat, 99.0) and cs.cool_delay_timer > 0.05
	record_result("1D_cool_delay_prevents_premature_dissipation_near_threshold", pass_1d_cool,
		"Heat dissipated prematurely during cool_delay: heat=%f, timer=%f" % [cs.gun_heat, cs.cool_delay_timer])
		
	# 1E: Exact zero recovery boundary - verify combat.gd line 243 return value consistency
	cs.gun_heat = 0.0005
	cs.is_overheated = true
	var res1e: Dictionary = cm.update_gun_heat_and_cooldowns(1, 1.0 / 60.0, false)
	# Check whether returned dictionary reports overheated=false when heat reaches 0.0
	var pass_1e: bool = (res1e.heat == 0.0) and (res1e.is_overheated == false) and (cs.is_overheated == false)
	record_result("1E_lockout_clears_strictly_at_zero_epsilon", pass_1e,
		"combat.gd line 243 off-by-one bug: return dict reports is_overheated=%s when heat is %f and internal cs.is_overheated is %s" % [res1e.is_overheated, res1e.heat, cs.is_overheated])

# ==============================================================================
# DOMAIN 2: Seeker Head Multi-Target Contention & Priority Scoring
# ==============================================================================
func _test_domain_2_seeker_head_multi_target_contention() -> void:
	print("\n--- DOMAIN 2: Seeker Head Multi-Plane Contention & Priority Scoring ---")
	var cm := CombatManager.new()
	cm.register_player(10, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(11, CombatManager.Archetype.TRAINER) # Candidate A (5 deg off boresight)
	cm.register_player(12, CombatManager.Archetype.TRAINER) # Candidate B (18 deg off boresight)
	cm.register_player(13, CombatManager.Archetype.TRAINER) # Candidate C (30 deg off boresight)
	
	var shooter_pos := Vector3(0, 100, 0)
	var shooter_fwd := Vector3(0, 0, -1)
	
	var pos_a := Vector3(26.24, 100, -300)
	var pos_b := Vector3(97.47, 100, -300)
	var pos_c := Vector3(173.2, 100, -300)
	
	var all_players := {
		10: {"p": shooter_pos, "destroyed": false},
		11: {"p": pos_a, "destroyed": false},
		12: {"p": pos_b, "destroyed": false},
		13: {"p": pos_c, "destroyed": false},
	}
	
	# 2A: Seeker head must pick Candidate A (smallest angle) among multiple candidates
	var res2a: Dictionary = cm.update_heat_seeker_lock(10, shooter_pos, shooter_fwd, all_players, null, 1.0 / 60.0)
	var pass_2a: bool = res2a.lock_state == CombatManager.LockState.ACQUIRING and res2a.target_id == 11
	record_result("2A_seeker_selects_closest_boresight_candidate", pass_2a,
		"Expected target 11 (5 deg), got target %d (state=%d)" % [res2a.target_id, res2a.lock_state])
		
	# 2B: Lock retention: Candidate B moves closer (2 deg) while A is being acquired
	all_players[12]["p"] = Vector3(10.47, 100, -300)
	var res2b: Dictionary = cm.update_heat_seeker_lock(10, shooter_pos, shooter_fwd, all_players, null, 0.2)
	var pass_2b: bool = res2b.target_id == 11 and res2b.lock_state == CombatManager.LockState.ACQUIRING and res2b.progress > 0.2
	record_result("2B_seeker_maintains_tracking_on_acquired_target_without_thrashing", pass_2b,
		"Seeker thrashed target during acquisition: target=%d, progress=%f" % [res2b.target_id, res2b.progress])

# ==============================================================================
# DOMAIN 3: Seeker Target Death & Despawn Handling During ACQUIRING & LOCKED
# ==============================================================================
func _test_domain_3_seeker_candidate_death_and_despawn() -> void:
	print("\n--- DOMAIN 3: Seeker Target Death & Despawn During ACQUIRING & LOCKED ---")
	var cm := CombatManager.new()
	cm.register_player(20, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(21, CombatManager.Archetype.TRAINER)
	cm.register_player(22, CombatManager.Archetype.TRAINER)
	
	var shooter_pos := Vector3(0, 50, 0)
	var shooter_fwd := Vector3(0, 0, -1)
	var pos_primary := Vector3(0, 50, -200)
	var pos_sec := Vector3(20, 50, -200)
	
	var all_players := {
		20: {"p": shooter_pos, "destroyed": false},
		21: {"p": pos_primary, "destroyed": false},
		22: {"p": pos_sec, "destroyed": false},
	}
	
	# 3A: Candidate destroyed during ACQUIRING (0.4s progress)
	for i in 24:
		cm.update_heat_seeker_lock(20, shooter_pos, shooter_fwd, all_players, null, 1.0 / 60.0)
	
	all_players[21]["destroyed"] = true
	var res3a: Dictionary = cm.update_heat_seeker_lock(20, shooter_pos, shooter_fwd, all_players, null, 1.0 / 60.0)
	var pass_3a: bool = res3a.target_id == 22 and res3a.lock_state == CombatManager.LockState.ACQUIRING and res3a.progress == 0.0
	record_result("3A_target_destroyed_during_acquiring_switches_to_next_candidate_with_zero_progress", pass_3a,
		"Expected target 22, progress 0.0. Got target %d, progress %f" % [res3a.target_id, res3a.progress])
		
	# 3B: Candidate despawned during LOCKED state
	for i in 55:
		cm.update_heat_seeker_lock(20, shooter_pos, shooter_fwd, all_players, null, 1.0 / 60.0)
	assert(cm.get_state(20).lock_target_id == 22 and cm.get_state(20).lock_state == CombatManager.LockState.LOCKED)
	
	all_players.erase(22)
	var res3b: Dictionary = cm.update_heat_seeker_lock(20, shooter_pos, shooter_fwd, all_players, null, 1.0 / 60.0)
	var pass_3b: bool = res3b.target_id == 0 and res3b.lock_state == CombatManager.LockState.NONE and res3b.progress == 0.0
	record_result("3B_target_despawned_during_locked_cleans_state_to_none", pass_3b,
		"Expected target 0, state NONE. Got target %d, state %d, progress %f" % [res3b.target_id, res3b.lock_state, res3b.progress])
		
	# 3C: Weapon firing rejection after target despawn
	var launch_res: Dictionary = cm.fire_secondary(20, shooter_pos, shooter_fwd, Vector3.ZERO, all_players)
	var pass_3c: bool = launch_res.success == false and launch_res.get("reason", "") == "not_locked"
	record_result("3C_firing_secondary_rejected_immediately_when_target_despawns", pass_3c,
		"Secondary launch did not reject with not_locked: %s" % str(launch_res))

# ==============================================================================
# DOMAIN 4: Extreme Forward Cone Angle Boundary (±25° Cosine Threshold)
# ==============================================================================
func _test_domain_4_seeker_cone_boundary_and_cosine_extremes() -> void:
	print("\n--- DOMAIN 4: Forward Cone Angle Boundary & Cosine Extremes ---")
	var cm := CombatManager.new()
	cm.register_player(40, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(41, CombatManager.Archetype.TRAINER)
	
	var shooter_pos := Vector3.ZERO
	var shooter_fwd := Vector3(0, 0, -1)
	var range_dist := 500.0
	
	# 4A: Exactly 24.9 degrees off boresight (INSIDE cone)
	var ang_in := deg_to_rad(24.9)
	var pos_in := Vector3(range_dist * sin(ang_in), 0, -range_dist * cos(ang_in))
	var players_in := {40: {"p": shooter_pos, "destroyed": false}, 41: {"p": pos_in, "destroyed": false}}
	var res_in: Dictionary = cm.update_heat_seeker_lock(40, shooter_pos, shooter_fwd, players_in, null, 0.016)
	var pass_4a: bool = res_in.lock_state == CombatManager.LockState.ACQUIRING and res_in.target_id == 41
	record_result("4A_candidate_at_24_9_deg_is_valid_inside_cone", pass_4a,
		"Expected candidate inside cone, got state=%d, target=%d" % [res_in.lock_state, res_in.target_id])
		
	# 4B: Exactly 25.1 degrees off boresight (OUTSIDE cone)
	cm.get_state(40).lock_state = CombatManager.LockState.NONE
	cm.get_state(40).lock_target_id = 0
	var ang_out := deg_to_rad(25.1)
	var pos_out := Vector3(range_dist * sin(ang_out), 0, -range_dist * cos(ang_out))
	var players_out := {40: {"p": shooter_pos, "destroyed": false}, 41: {"p": pos_out, "destroyed": false}}
	var res_out: Dictionary = cm.update_heat_seeker_lock(40, shooter_pos, shooter_fwd, players_out, null, 0.016)
	var pass_4b: bool = res_out.lock_state == CombatManager.LockState.NONE and res_out.target_id == 0
	record_result("4B_candidate_at_25_1_deg_is_strictly_rejected_outside_cone", pass_4b,
		"Expected candidate outside cone to be rejected, got state=%d, target=%d" % [res_out.lock_state, res_out.target_id])
		
	# 4C: Exactly 180 degrees behind nose (opposite heading)
	var pos_rear := Vector3(0, 0, 300.0)
	var players_rear := {40: {"p": shooter_pos, "destroyed": false}, 41: {"p": pos_rear, "destroyed": false}}
	var res_rear: Dictionary = cm.update_heat_seeker_lock(40, shooter_pos, shooter_fwd, players_rear, null, 0.016)
	var pass_4c: bool = res_rear.lock_state == CombatManager.LockState.NONE and res_rear.target_id == 0
	record_result("4C_candidate_at_180_deg_rear_no_acos_nan_and_rejected", pass_4c,
		"Expected 180 rear candidate rejected, got state=%d, target=%d" % [res_rear.lock_state, res_rear.target_id])
		
	# 4D: Exact boundary break during active lock: target leaves 25.0 cone
	cm.get_state(40).lock_state = CombatManager.LockState.LOCKED
	cm.get_state(40).lock_target_id = 41
	cm.get_state(40).lock_progress = 1.0
	var ang_break := deg_to_rad(25.5)
	players_in[41]["p"] = Vector3(range_dist * sin(ang_break), 0, -range_dist * cos(ang_break))
	var res_break: Dictionary = cm.update_heat_seeker_lock(40, shooter_pos, shooter_fwd, players_in, null, 0.016)
	var pass_4d: bool = res_break.lock_state == CombatManager.LockState.NONE and res_break.target_id == 0
	record_result("4D_active_lock_breaks_immediately_when_target_exits_cone", pass_4d,
		"Expected lock break outside 25 deg cone, got state=%d, target=%d" % [res_break.lock_state, res_break.target_id])

# ==============================================================================
# DOMAIN 5: Auto-Gimbal Deflection Clamping at 2.4° vs 2.6° vs 45°
# ==============================================================================
func _test_domain_5_auto_gimbal_deflection_clamping() -> void:
	print("\n--- DOMAIN 5: Auto-Gimbal Deflection Clamping (2.4° vs 2.6° vs 45°) ---")
	var origin := Vector3.ZERO
	var forward := Vector3(0, 0, -1)
	var max_gimbal_deg := 2.5
	var max_rad := deg_to_rad(max_gimbal_deg)
	
	# 5A: Target at 2.4° (< 2.5° limit): fire direction should point EXACTLY at target
	var ang_24 := deg_to_rad(2.4)
	var t_24 := Vector3(100.0 * sin(ang_24), 0, -100.0 * cos(ang_24))
	var dir_24: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_24, true, max_gimbal_deg)
	var target_dir_24 := (t_24 - origin).normalized()
	var pass_5a: bool = dir_24.is_equal_approx(target_dir_24)
	record_result("5A_auto_gimbal_at_2_4_deg_tracks_target_completely", pass_5a,
		"Dir differs from target dir by %f rad" % [dir_24.angle_to(target_dir_24)])
		
	# 5B: Target at 2.6° (> 2.5° limit): deflection must clamp to PRECISELY 2.5°
	var ang_26 := deg_to_rad(2.6)
	var t_26 := Vector3(100.0 * sin(ang_26), 0, -100.0 * cos(ang_26))
	var dir_26: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_26, true, max_gimbal_deg)
	var deflection_26 := dir_26.angle_to(forward)
	var pass_5b: bool = is_equal_approx(deflection_26, max_rad) and deflection_26 <= max_rad + 0.0001
	record_result("5B_auto_gimbal_at_2_6_deg_clamps_exactly_to_2_5_deg", pass_5b,
		"Expected deflection %f rad, got %f rad (diff=%f)" % [max_rad, deflection_26, absf(deflection_26 - max_rad)])
		
	# 5C: Target at 45.0° (wide offset): deflection must still clamp to PRECISELY 2.5°
	var ang_45 := deg_to_rad(45.0)
	var t_45 := Vector3(100.0 * sin(ang_45), 0, -100.0 * cos(ang_45))
	var dir_45: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, t_45, true, max_gimbal_deg)
	var deflection_45 := dir_45.angle_to(forward)
	var pass_5c: bool = is_equal_approx(deflection_45, max_rad) and deflection_45 <= max_rad + 0.0001
	record_result("5C_auto_gimbal_at_45_deg_clamps_strictly_to_2_5_deg", pass_5c,
		"Expected deflection %f rad, got %f rad (diff=%f)" % [max_rad, deflection_45, absf(deflection_45 - max_rad)])
		
	# 5D: C0 Continuity: delta between 2.499° and 2.501° must be continuous without jump
	var ang_lo := deg_to_rad(2.499)
	var ang_hi := deg_to_rad(2.501)
	var dir_lo: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, Vector3(100.0 * sin(ang_lo), 0, -100.0 * cos(ang_lo)), true, max_gimbal_deg)
	var dir_hi: Vector3 = MouseAim.compute_auto_gimbal_dir(origin, forward, Vector3(100.0 * sin(ang_hi), 0, -100.0 * cos(ang_hi)), true, max_gimbal_deg)
	var step_diff := dir_lo.angle_to(dir_hi)
	var pass_5d: bool = step_diff < deg_to_rad(0.005)
	record_result("5D_auto_gimbal_boundary_c0_continuity", pass_5d,
		"Discontinuity detected across 2.5 deg threshold: %f rad" % step_diff)

# ==============================================================================
# DOMAIN 6: Flares & Missile Countermeasures Edge Cases
# ==============================================================================
func _test_domain_6_flares_and_missile_decoy_edge_cases() -> void:
	print("\n--- DOMAIN 6: Flares & Countermeasure Edge Cases ---")
	var cm := CombatManager.new()
	cm.register_player(60, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(61, CombatManager.Archetype.TRAINER)
	
	# 6A: Missile launched at player 61
	cm.active_projectiles.append({
		"id": 101,
		"type": CombatManager.ProjectileType.HEAT_SEEKER_MISSILE,
		"owner_id": 60,
		"position": Vector3(0, 100, -100),
		"prev_position": Vector3(0, 100, -100),
		"velocity": Vector3(0, 0, -300),
		"speed": 320.0,
		"turn_rate": deg_to_rad(65.0),
		"target_id": 61,
		"damage": 55.0,
		"proximity_radius": 4.0,
		"lifetime": 0.0,
		"max_lifetime": 4.5,
		"occlusion_timer": 0.0,
		"tracking_lost": false,
		"decoyed": false,
		"decoy_target_pos": Vector3.ZERO
	})
	
	# Deploy flares
	var ok: bool = cm.deploy_flares(61, Vector3(0, 100, -200), Basis.IDENTITY, Vector3(0, 0, -100))
	var pass_6a: bool = ok == true and cm.active_projectiles[0].decoyed == true
	record_result("6A_flare_deployment_tags_in_flight_missile_decoyed", pass_6a,
		"Missile not tagged decoyed after flare deployment")
		
	# 6B: Double flare deployment rejected during cooldown
	var double_flare: bool = cm.deploy_flares(61, Vector3(0, 100, -200), Basis.IDENTITY, Vector3.ZERO)
	var pass_6b: bool = double_flare == false
	record_result("6B_secondary_flare_deployment_rejected_during_cooldown", pass_6b,
		"Flares deployed twice without waiting for 12.0s cooldown")

	# 6C: Decoyed missile kinematics upon reaching decoy target position
	var p_decoy: Dictionary = cm.active_projectiles[0]
	p_decoy.position = p_decoy.decoy_target_pos + Vector3(0, 0, 0.5)
	p_decoy.velocity = Vector3(0, 0, -320.0)
	var all_players := {60: {"p": Vector3.ZERO}, 61: {"p": Vector3(0, 100, -200)}}
	
	# Advance 2 frames past decoy position
	cm.update_projectiles(0.016, null, all_players)
	cm.update_projectiles(0.016, null, all_players)
	var pass_6c: bool = not p_decoy.velocity.is_zero_approx() and p_decoy.velocity.is_finite()
	record_result("6C_decoyed_missile_maintains_finite_non_zero_velocity_past_decoy_point", pass_6c,
		"Decoyed missile velocity collapsed to zero or non-finite: %s" % str(p_decoy.velocity))

# ==============================================================================
# DOMAIN 7: Main Scene & Script Compilation Regression Integrity
# ==============================================================================
func _test_domain_7_main_scene_and_script_compilation() -> void:
	print("\n--- DOMAIN 7: Main Scene & Script Compilation Regression Integrity ---")
	
	# Test whether main.gd compiles cleanly and can be instantiated
	var main_script = load("res://main.gd")
	var can_inst: bool = (main_script != null) and main_script.can_instantiate()
	record_result("7A_main_gd_script_loads_and_compiles_without_parse_errors", can_inst,
		"res://main.gd has GDScript parse errors and cannot be instantiated (can_instantiate=false)")
		
	# Test whether main.tscn loads with valid script attached
	var scene_res = load("res://main.tscn")
	var pass_scene: bool = false
	if scene_res != null:
		var scene_node = scene_res.instantiate()
		if scene_node != null:
			pass_scene = scene_node.get_script() != null
			scene_node.free()
	record_result("7B_main_tscn_instantiates_with_valid_script_attached", pass_scene,
		"res://main.tscn instantiates without script attached due to script parse failure")
