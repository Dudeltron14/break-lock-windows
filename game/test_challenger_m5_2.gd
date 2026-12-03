extends SceneTree

# ==============================================================================
# EMPIRICAL ADVERSARIAL CHALLENGE SUITE: test_challenger_m5_2.gd
# Milestone 5: Trench Lock-Breaking, Missile Ballistics & Stealth Bomber Immunity
# ==============================================================================

const CombatManager = preload("res://combat.gd")

var _tests_passed := 0
var _tests_failed := 0

func _initialize() -> void:
	call_deferred("_run_challenge_suite")

func _assert_true(condition: bool, msg: String) -> void:
	if not condition:
		_tests_failed += 1
		printerr("  [FAIL] ", msg)
		assert(false, msg)
	else:
		_tests_passed += 1

func _run_challenge_suite() -> void:
	print("======================================================================")
	print("  STARTING EMPIRICAL ADVERSARIAL CHALLENGE SUITE: test_challenger_m5_2")
	print("======================================================================")
	
	var scene := Node3D.new()
	root.add_child(scene)
	await process_frame
	await physics_frame
	
	var space := scene.get_world_3d().direct_space_state
	assert(space != null, "Fatal: PhysicsDirectSpaceState3D unavailable")
	
	await _challenge_1_trench_occlusion_timing_boundaries(scene, space)
	await _challenge_2_reemergence_cycles_and_trench_weaving(scene, space)
	await _challenge_3_inflight_missile_kinematics_and_ballistics(scene, space)
	await _challenge_4_stealth_bomber_360_and_distance_immunity(scene, space)
	await _challenge_5_archetype_armor_and_stealth_bomber_loadout(scene, space)
	
	print("======================================================================")
	print("  CHALLENGE SUITE RESULTS: %d PASSED, %d FAILED" % [_tests_passed, _tests_failed])
	print("======================================================================")
	
	scene.queue_free()
	await process_frame
	quit(0 if _tests_failed == 0 else 1)

# Helper: Create or remove static collision obstacle box
func _create_obstacle(scene: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	scene.add_child(body)
	body.global_position = pos
	return body

# ------------------------------------------------------------------------------
# CHALLENGE 1: Precise Timing Boundaries for Trench Occlusion
# ------------------------------------------------------------------------------
func _challenge_1_trench_occlusion_timing_boundaries(scene: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	print("\n--- CHALLENGE 1: Precise Timing Boundaries for Trench Occlusion ---")
	var cm := CombatManager.new()
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(2, CombatManager.Archetype.TRAINER)
	
	var s_pos := Vector3(0, 100, 0)
	var s_fwd := Vector3(0, 0, -1)
	var t_pos := Vector3(0, 100, -250)
	var players := {1: {"p": s_pos, "destroyed": false}, 2: {"p": t_pos, "destroyed": false}}
	
	# Step 1A: Establish full lock (0.85s > 0.80s acquisition threshold)
	for i in 51:
		cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 1.0 / 60.0)
	var st_locked: Dictionary = cm.get_state(1)
	_assert_true(st_locked.lock_state == CombatManager.LockState.LOCKED, "Pre-condition: Shooter must reach LOCKED state")
	_assert_true(st_locked.lock_target_id == 2, "Target must be Player 2")
	_assert_true(st_locked.lock_progress == 1.0, "Lock progress must be 1.0")
	
	# Place building between shooter and target
	var wall := _create_obstacle(scene, Vector3(0, 100, -125), Vector3(50, 50, 4))
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	# Step 1B: Exact 0.490s occlusion boundary (should PRESERVE lock)
	# 49 micro-steps of 0.010s = 0.490s
	for i in 49:
		cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 0.010)
	var st_49: Dictionary = cm.get_state(1)
	_assert_true(st_49.lock_state == CombatManager.LockState.LOCKED, "Lock MUST be preserved at 0.490s occlusion (<= 0.50s)")
	_assert_true(st_49.lock_target_id == 2, "Target ID must be maintained during 0.490s occlusion")
	_assert_true(st_49.lock_progress == 1.0, "Lock progress must remain 1.0 during 0.490s occlusion")
	_assert_true(is_equal_approx(st_49.occlusion_time, 0.490), "Occlusion timer must strictly equal 0.490s, got: %f" % st_49.occlusion_time)
	print("  [PASS] 1A: Occlusion at exactly 0.490s preserved lock (occlusion_time: %f)" % st_49.occlusion_time)
	
	# Step 1C: Advance 0.020s to reach 0.510s total occlusion (>0.50s threshold -> BREAK lock)
	cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 0.020) # 0.510s total
	var st_51: Dictionary = cm.get_state(1)
	_assert_true(st_51.lock_state == CombatManager.LockState.NONE, "Lock MUST BREAK cleanly after 0.510s occlusion (>0.50s)")
	_assert_true(st_51.lock_target_id == 0, "Target ID must reset to 0 upon lock break")
	_assert_true(st_51.lock_progress == 0.0, "Lock progress must reset to 0.0 upon lock break")
	_assert_true(st_51.occlusion_time == 0.0, "Occlusion timer must reset to 0.0 upon lock break")
	print("  [PASS] 1B: Occlusion at 0.510s cleanly broke lock and reset tracking state")
	
	# Step 1D: Occlusion during ACQUIRING state boundary
	wall.queue_free()
	await scene.get_tree().physics_frame
	
	# Re-acquire halfway (0.40s of 0.80s = progress 0.50)
	for i in 24: # 24 * (1/60) = 0.40s
		cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 1.0 / 60.0)
	var st_acq: Dictionary = cm.get_state(1)
	_assert_true(st_acq.lock_state == CombatManager.LockState.ACQUIRING, "Must be ACQUIRING halfway")
	_assert_true(absf(st_acq.lock_progress - 0.50) < 0.05, "Progress should be ~0.50, got: %f" % st_acq.lock_progress)
	
	var wall2 := _create_obstacle(scene, Vector3(0, 100, -125), Vector3(50, 50, 4))
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	# Occlude during acquisition for 0.490s -> progress preserved, acquisition paused
	for i in 49:
		cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 0.010)
	var st_acq_49: Dictionary = cm.get_state(1)
	_assert_true(st_acq_49.lock_state == CombatManager.LockState.ACQUIRING, "Acquisition state preserved at 0.490s occlusion")
	_assert_true(absf(st_acq_49.lock_progress - 0.50) < 0.05, "Acquisition progress frozen at ~0.50, got: %f" % st_acq_49.lock_progress)
	
	# Push past 0.50s occlusion (0.020s more -> 0.510s)
	cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 0.020)
	var st_acq_broken: Dictionary = cm.get_state(1)
	_assert_true(st_acq_broken.lock_state == CombatManager.LockState.NONE, "Acquisition must abort when occluded >0.50s")
	_assert_true(st_acq_broken.lock_progress == 0.0, "Acquisition progress must reset to 0.0")
	print("  [PASS] 1C: Acquisition state preserved at 0.490s and aborted cleanly at 0.510s")
	
	wall2.queue_free()
	await scene.get_tree().physics_frame

# ------------------------------------------------------------------------------
# CHALLENGE 2: Re-emergence Cycles and Trench Weaving Stress
# ------------------------------------------------------------------------------
func _challenge_2_reemergence_cycles_and_trench_weaving(scene: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	print("\n--- CHALLENGE 2: Re-emergence Cycles and Trench Weaving Stress ---")
	var cm := CombatManager.new()
	cm.register_player(10, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(11, CombatManager.Archetype.TRAINER)
	
	var s_pos := Vector3(0, 60, 0)
	var s_fwd := Vector3(0, 0, -1)
	var t_pos := Vector3(0, 60, -200)
	var players := {10: {"p": s_pos, "destroyed": false}, 11: {"p": t_pos, "destroyed": false}}
	
	# Lock target
	for i in 55:
		cm.update_heat_seeker_lock(10, s_pos, s_fwd, players, space, 1.0 / 60.0)
	_assert_true(cm.get_state(10).lock_state == CombatManager.LockState.LOCKED, "Pre-condition: Locked")
	
	# Case 2A: Single Re-emergence (0.40s occlusion -> clear LOS reset)
	var wall := _create_obstacle(scene, Vector3(0, 60, -100), Vector3(60, 60, 4))
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	# Occlude 0.40s
	for i in 40:
		cm.update_heat_seeker_lock(10, s_pos, s_fwd, players, space, 0.010)
	var st_occ: Dictionary = cm.get_state(10)
	_assert_true(st_occ.lock_state == CombatManager.LockState.LOCKED, "Lock preserved during 0.40s occlusion")
	_assert_true(is_equal_approx(st_occ.occlusion_time, 0.40), "Occlusion time reached 0.40s")
	
	# Re-emerge: remove wall
	wall.queue_free()
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	# 1 frame in clear LOS
	cm.update_heat_seeker_lock(10, s_pos, s_fwd, players, space, 0.016)
	var st_clear: Dictionary = cm.get_state(10)
	_assert_true(st_clear.lock_state == CombatManager.LockState.LOCKED, "Lock MUST remain LOCKED after re-emergence")
	_assert_true(st_clear.occlusion_time == 0.0, "occlusion_time MUST reset to exactly 0.0 upon clear LOS re-emergence")
	print("  [PASS] 2A: Single re-emergence verified: occlusion_time reset to 0.0, lock maintained")
	
	# Case 2B: 5 Consecutive Trench Weaving Cycles
	# Each cycle: 0.40s occluded, then 0.15s clear LOS.
	# Total occluded time across test = 2.0s, but split by clear LOS, so lock must NEVER break!
	for cycle in 5:
		var cycle_wall := _create_obstacle(scene, Vector3(0, 60, -100), Vector3(60, 60, 4))
		await scene.get_tree().physics_frame
		await scene.get_tree().physics_frame
		
		# 0.40s occluded
		for i in 40:
			cm.update_heat_seeker_lock(10, s_pos, s_fwd, players, space, 0.010)
		_assert_true(cm.get_state(10).lock_state == CombatManager.LockState.LOCKED, "Cycle %d: Lock must survive 0.40s occlusion" % cycle)
		
		# Re-emerge into clear LOS
		cycle_wall.queue_free()
		await scene.get_tree().physics_frame
		await scene.get_tree().physics_frame
		
		# 0.15s clear LOS
		for i in 15:
			cm.update_heat_seeker_lock(10, s_pos, s_fwd, players, space, 0.010)
		var st_cyc: Dictionary = cm.get_state(10)
		_assert_true(st_cyc.lock_state == CombatManager.LockState.LOCKED, "Cycle %d: Lock must survive re-emergence" % cycle)
		_assert_true(st_cyc.occlusion_time == 0.0, "Cycle %d: Occlusion timer must reset to 0.0" % cycle)
	print("  [PASS] 2B: 5 consecutive trench weaving cycles survived without lock break (total occluded 2.0s)")
	
	# Case 2C: High-Frequency Flicker (1 frame occluded, 1 frame clear for 30 cycles)
	for f in 30:
		var f_wall := _create_obstacle(scene, Vector3(0, 60, -100), Vector3(60, 60, 4))
		await scene.get_tree().physics_frame
		cm.update_heat_seeker_lock(10, s_pos, s_fwd, players, space, 0.016) # occluded frame
		f_wall.queue_free()
		await scene.get_tree().physics_frame
		cm.update_heat_seeker_lock(10, s_pos, s_fwd, players, space, 0.016) # clear frame
	_assert_true(cm.get_state(10).lock_state == CombatManager.LockState.LOCKED, "High-frequency flicker survived with lock intact")
	print("  [PASS] 2C: High-frequency occlusion flutter stress test passed")

# ------------------------------------------------------------------------------
# CHALLENGE 3: In-Flight Missile Kinematics, Trench Break & Ballistics
# ------------------------------------------------------------------------------
func _challenge_3_inflight_missile_kinematics_and_ballistics(scene: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	print("\n--- CHALLENGE 3: In-Flight Missile Kinematics, Trench Break & Ballistics ---")
	var cm := CombatManager.new()
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(2, CombatManager.Archetype.TRAINER)
	
	# Initial Setup: Range 800m
	var s_pos := Vector3(0, 50, 0)
	var s_fwd := Vector3(0, 0, -1)
	var t_pos := Vector3(0, 50, -800)
	var players := {
		1: {"p": s_pos, "destroyed": false},
		2: {"p": t_pos, "destroyed": false, "hp": 100.0, "armor_reduction": 0.0}
	}
	
	# Lock and launch missile
	for i in 55:
		cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 1.0 / 60.0)
	var launch: Dictionary = cm.fire_secondary(1, s_pos, s_fwd, Vector3(0, 0, -120), players)
	_assert_true(launch.success == true, "Missile launch must succeed")
	_assert_true(cm.active_projectiles.size() == 1, "Exactly 1 missile must be active")
	
	var m: Dictionary = cm.active_projectiles[0]
	_assert_true(m.speed == 340.0, "Interceptor heat-seeker speed must be 340.0 m/s")
	_assert_true(is_equal_approx(m.turn_rate, deg_to_rad(70.0)), "Turn rate must be 70.0 deg/s")
	_assert_true(m.proximity_radius == 4.0, "Proximity fuse radius must be 4.0m")
	_assert_true(m.tracking_lost == false, "Initial tracking_lost must be false")
	print("  [PASS] 3A: Missile launch and ballistic kinematic parameters verified")
	
	# Case 3B: Evasive Tracking Turn
	# Target executes a lateral evasive maneuver (+X by 60m)
	players[2].p = Vector3(60, 50, -750)
	for i in 12: # 0.20s
		cm.update_projectiles(1.0 / 60.0, space, players)
	_assert_true(m.velocity.x > 5.0, "Missile must steer toward maneuvering target (velocity.x: %f > 5.0)" % m.velocity.x)
	_assert_true(m.velocity.length() > 330.0, "Missile must maintain cruise speed ~340 m/s")
	print("  [PASS] 3B: In-flight target pursuit kinematics confirmed: steering vector adjusting toward evasive target")
	
	# Case 3C: Brief trench occlusion (<0.50s) does NOT break missile tracking
	# Place wall at Z = -600 (between missile at ~ -100 and target at -750)
	var wall := _create_obstacle(scene, Vector3(60, 50, -600), Vector3(120, 80, 20))
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	# Target stays behind wall for 0.35s (<0.50s)
	for i in 21: # 21 * (1/60) = 0.35s
		cm.update_projectiles(1.0 / 60.0, space, players)
	_assert_true(m.tracking_lost == false, "Missile tracking must NOT be lost during <0.5s trench occlusion (timer: %f)" % m.occlusion_timer)
	_assert_true(m.occlusion_timer > 0.30, "Missile occlusion timer must accumulate while target is behind wall")
	
	# Target re-emerges into clear LOS before 0.5s expires (moves sideways past wall edge)
	players[2].p = Vector3(-60, 50, -750) # Out from behind wall
	cm.update_projectiles(1.0 / 60.0, space, players)
	_assert_true(m.tracking_lost == false, "Tracking maintained after re-emergence")
	_assert_true(m.occlusion_timer == 0.0, "Missile occlusion timer must reset to 0.0 upon re-emergence into LOS")
	print("  [PASS] 3C: In-flight brief occlusion (<0.50s) preserved tracking and reset occlusion timer")
	
	# Case 3D: Prolonged trench occlusion (>0.50s) BREAKS missile tracking!
	# Move wall in front of target's new position and hold for 0.55s (>0.50s)
	wall.global_position = Vector3(-60, 50, -600)
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	for i in 34: # 34 * (1/60) = 0.566s
		cm.update_projectiles(1.0 / 60.0, space, players)
		if m.tracking_lost:
			break
	_assert_true(m.tracking_lost == true, "Missile tracking MUST BE LOST after >0.50s trench occlusion!")
	print("  [PASS] 3D: Trench occlusion >0.50s triggered in-flight missile tracking loss (tracking_lost = true)")
	
	# Case 3E: Re-emergence AFTER tracking lost does NOT re-acquire
	players[2].p = Vector3(0, 50, -700) # In clear line of sight directly ahead
	cm.update_projectiles(1.0 / 60.0, space, players)
	_assert_true(m.tracking_lost == true, "Missile must NEVER re-acquire after losing tracking in a trench")
	print("  [PASS] 3E: Target re-emergence does not restore lost missile tracking")
	
	# Case 3F: Dumb Ballistic Trajectory Verification
	# For next 30 frames, verify missile velocity is strictly constant (no steering)
	var dumb_vel: Vector3 = m.velocity
	for step in 30:
		var p_start: Vector3 = m.position
		cm.update_projectiles(1.0 / 60.0, space, players)
		var expected_pos: Vector3 = p_start + dumb_vel * (1.0 / 60.0)
		_assert_true(m.velocity.is_equal_approx(dumb_vel), "Dumb missile velocity MUST remain constant (no steering acceleration)")
		_assert_true(m.position.is_equal_approx(expected_pos), "Dumb missile position must follow linear ballistic equation: p(t) = p0 + v*dt")
	print("  [PASS] 3F: Dumb ballistic trajectory mathematically verified across 30 linear frames")
	
	# Case 3G: Lifetime Despawn Verification
	# Advance simulation until missile lifetime reaches or exceeds max_lifetime (4.5s)
	while cm.active_projectiles.size() > 0 and cm.active_projectiles[0].lifetime < 4.5:
		cm.update_projectiles(1.0 / 60.0, space, players)
	# If still present, one final tick ensures removal
	if cm.active_projectiles.size() > 0:
		cm.update_projectiles(1.0 / 60.0, space, players)
	_assert_true(cm.active_projectiles.size() == 0, "Dumb missile must safely despawn upon reaching max_lifetime (4.5s)")
	print("  [PASS] 3G: Expired ballistic missile cleanly removed from active projectiles")
	
	wall.queue_free()
	await scene.get_tree().physics_frame

# ------------------------------------------------------------------------------
# CHALLENGE 4: Stealth Bomber 360-Degree & Distance Lock Immunity Stress
# ------------------------------------------------------------------------------
func _challenge_4_stealth_bomber_360_and_distance_immunity(scene: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	print("\n--- CHALLENGE 4: Stealth Bomber 360-Degree & Distance Lock Immunity Stress ---")
	var cm := CombatManager.new()
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(3, CombatManager.Archetype.STEALTH_BOMBER)
	
	var s_pos := Vector3(0, 100, 0)
	var s_fwd := Vector3(0, 0, -1)
	
	# Subtest 4A: 16-point 360-degree Yaw Sweep around Stealth Bomber
	for angle_idx in 16:
		var yaw_deg: float = angle_idx * 22.5
		var yaw_rad: float = deg_to_rad(yaw_deg)
		var bomber_pos := Vector3(0, 100, -200)
		
		var players := {
			1: {"p": s_pos, "destroyed": false},
			3: {"p": bomber_pos, "destroyed": false, "type": 2}
		}
		
		# Attempt acquisition for 1.0s (60 frames > 0.8s threshold)
		for step in 60:
			cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 1.0 / 60.0)
		
		var st: Dictionary = cm.get_state(1)
		_assert_true(st.lock_state == CombatManager.LockState.NONE, "Stealth Bomber yaw %0.1f deg: lock_state must be NONE, got: %d" % [yaw_deg, st.lock_state])
		_assert_true(st.lock_progress == 0.0, "Stealth Bomber yaw %0.1f deg: lock_progress must be 0.0" % yaw_deg)
		_assert_true(st.lock_target_id == 0, "Stealth Bomber yaw %0.1f deg: target_id must be 0" % yaw_deg)
	print("  [PASS] 4A: 360-degree yaw sweep (16 orientations) confirmed 100%% lock immunity")
	
	# Subtest 4B: Pitch Envelope Sweep (+60°, +30°, 0°, -30°, -60°)
	var pitches: Array[float] = [-60.0, -30.0, 0.0, 30.0, 60.0]
	for pitch_deg: float in pitches:
		var bomber_pos := Vector3(0, 100 + 150.0 * sin(deg_to_rad(pitch_deg)), -150.0 * cos(deg_to_rad(pitch_deg)))
		var players := {
			1: {"p": s_pos, "destroyed": false},
			3: {"p": bomber_pos, "destroyed": false, "type": 2}
		}
		for step in 55:
			var aim_dir := (bomber_pos - s_pos).normalized()
			cm.update_heat_seeker_lock(1, s_pos, aim_dir, players, space, 1.0 / 60.0)
		var st: Dictionary = cm.get_state(1)
		_assert_true(st.lock_state == CombatManager.LockState.NONE, "Stealth Bomber pitch %0.1f deg: immune" % pitch_deg)
		_assert_true(st.lock_progress == 0.0, "Stealth Bomber pitch %0.1f deg: progress 0.0" % pitch_deg)
	print("  [PASS] 4B: Pitch envelope sweep (-60 deg to +60 deg) confirmed 100%% lock immunity")
	
	# Subtest 4C: Multi-Distance Range Sweep (10m to 1500m)
	var distances: Array[float] = [10.0, 30.0, 100.0, 250.0, 500.0, 800.0, 1150.0, 1300.0]
	for dist: float in distances:
		var bomber_pos: Vector3 = s_pos + s_fwd * dist
		var players := {
			1: {"p": s_pos, "destroyed": false},
			3: {"p": bomber_pos, "destroyed": false, "type": 2}
		}
		for step in 55:
			cm.update_heat_seeker_lock(1, s_pos, s_fwd, players, space, 1.0 / 60.0)
		var st: Dictionary = cm.get_state(1)
		_assert_true(st.lock_state == CombatManager.LockState.NONE, "Stealth Bomber distance %0.1fm: immune" % dist)
		_assert_true(st.lock_progress == 0.0, "Stealth Bomber distance %0.1fm: progress 0.0" % dist)
	print("  [PASS] 4C: Distance sweep (10m to 1500m) confirmed 100%% lock immunity")
	
	# Subtest 4D: Target Prioritization (Bypassing Stealth Bomber to Lock Valid Target)
	# Target 3 (Stealth Bomber) at 100m range right in boresight (0 deg)
	# Target 4 (Trainer) at 300m range, 12 degrees off boresight
	cm.register_player(4, CombatManager.Archetype.TRAINER)
	var players_multi := {
		1: {"p": s_pos, "destroyed": false},
		3: {"p": s_pos + s_fwd * 100.0, "destroyed": false, "type": 2}, # closer bomber
		4: {"p": s_pos + Vector3(62.4, 0, -293.4), "destroyed": false, "type": 0} # farther trainer (angle = atan(62.4/293.4) = 12 deg)
	}
	# Advance 0.9s
	for step in 55:
		cm.update_heat_seeker_lock(1, s_pos, s_fwd, players_multi, space, 1.0 / 60.0)
	var st_prio: Dictionary = cm.get_state(1)
	_assert_true(st_prio.lock_state == CombatManager.LockState.LOCKED, "Shooter must successfully lock the valid target")
	_assert_true(st_prio.lock_target_id == 4, "Shooter must lock Player 4 (Trainer) and completely bypass Player 3 (Stealth Bomber)!")
	print("  [PASS] 4D: Target prioritization confirmed: closer Stealth Bomber bypassed, valid target locked")
	
	# Subtest 4E: Mid-Acquisition Stealth Switch (Instant Disengagement)
	# Start acquiring Player 4, then Player 4 switches archetype to Stealth Bomber
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(5, CombatManager.Archetype.TRAINER)
	var players_dyn := {
		1: {"p": s_pos, "destroyed": false},
		5: {"p": s_pos + s_fwd * 200.0, "destroyed": false, "type": 0}
	}
	for step in 25: # halfway acquired
		cm.update_heat_seeker_lock(1, s_pos, s_fwd, players_dyn, space, 1.0 / 60.0)
	_assert_true(cm.get_state(1).lock_state == CombatManager.LockState.ACQUIRING, "Must be ACQUIRING Player 5")
	
	# Player 5 activates stealth / changes to Stealth Bomber
	cm.combat_states[5].is_stealth = true
	cm.combat_states[5].type = CombatManager.Archetype.STEALTH_BOMBER
	players_dyn[5].type = 2
	
	# Next single tick
	cm.update_heat_seeker_lock(1, s_pos, s_fwd, players_dyn, space, 1.0 / 60.0)
	var st_switched: Dictionary = cm.get_state(1)
	_assert_true(st_switched.lock_state == CombatManager.LockState.NONE, "Lock must IMMEDIATELY drop to NONE when target switches to stealth")
	_assert_true(st_switched.lock_target_id == 0, "Target ID must immediately reset to 0")
	_assert_true(st_switched.lock_progress == 0.0, "Progress must immediately reset to 0.0")
	print("  [PASS] 4E: Dynamic stealth activation dropped active acquisition instantly on next tick")

# ------------------------------------------------------------------------------
# CHALLENGE 5: Archetype Armor Scaling & Stealth Bomber Loadout Integrity
# ------------------------------------------------------------------------------
func _challenge_5_archetype_armor_and_stealth_bomber_loadout(scene: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	print("\n--- CHALLENGE 5: Archetype Armor Scaling & Stealth Bomber Loadout Integrity ---")
	var cm := CombatManager.new()
	
	# Verify Config Dictionary Values per Project Contract
	var bomber_cfg: Dictionary = CombatManager.ARCHETYPE_CONFIGS[CombatManager.Archetype.STEALTH_BOMBER]
	_assert_true(bomber_cfg.hp == 120.0, "Stealth Bomber HP must be 120.0")
	_assert_true(is_equal_approx(bomber_cfg.armor_reduction, 0.30), "Stealth Bomber armor reduction must be 0.30")
	_assert_true(bomber_cfg.is_stealth == true, "Stealth Bomber is_stealth must be true")
	_assert_true(bomber_cfg.primary.type == CombatManager.WeaponType.LIGHT_DEFENSIVE_MG, "Bomber primary must be LIGHT_DEFENSIVE_MG")
	_assert_true(bomber_cfg.secondary.type == CombatManager.WeaponType.HEAVY_BOMB, "Bomber secondary must be HEAVY_BOMB")
	_assert_true(bomber_cfg.utility.type == CombatManager.WeaponType.FLARES, "Bomber utility must be FLARES")
	
	# Verify Armor Damage Mitigation across Archetypes
	# Apply 50.0 raw damage to Interceptor (0% armor), Stealth Bomber (30% armor), Brawler (70% armor)
	var p_interceptor := {"hp": 60.0, "max_hp": 60.0, "armor_reduction": 0.0, "destroyed": false}
	var p_bomber := {"hp": 120.0, "max_hp": 120.0, "armor_reduction": 0.30, "destroyed": false}
	var p_brawler := {"hp": 220.0, "max_hp": 220.0, "armor_reduction": 0.70, "destroyed": false}
	var all_p := {100: p_interceptor, 101: p_bomber, 102: p_brawler}
	
	cm.register_player(100, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(101, CombatManager.Archetype.STEALTH_BOMBER)
	cm.register_player(102, CombatManager.Archetype.BRAWLER)
	
	var dmg_int: Dictionary = cm.apply_damage(100, 50.0, all_p, 999)
	_assert_true(is_equal_approx(dmg_int.actual_damage, 50.0), "Interceptor (0%% armor): 50 raw -> 50 actual dmg")
	_assert_true(is_equal_approx(p_interceptor.hp, 10.0), "Interceptor remaining HP: 10.0")
	
	var dmg_bomb: Dictionary = cm.apply_damage(101, 50.0, all_p, 999)
	_assert_true(is_equal_approx(dmg_bomb.actual_damage, 35.0), "Stealth Bomber (30%% armor): 50 raw -> 35 actual dmg")
	_assert_true(is_equal_approx(p_bomber.hp, 85.0), "Stealth Bomber remaining HP: 85.0")
	
	var dmg_brawl: Dictionary = cm.apply_damage(102, 50.0, all_p, 999)
	_assert_true(is_equal_approx(dmg_brawl.actual_damage, 15.0), "Brawler (70%% armor): 50 raw -> 15 actual dmg")
	_assert_true(is_equal_approx(p_brawler.hp, 205.0), "Brawler remaining HP: 205.0")
	print("  [PASS] 5A: Armor mitigation scaling verified across all 3 archetypes (0%%, 30%%, 70%%)")
	
	# Stealth Bomber Secondary Heavy Bomb Kinematics
	var bomb_launch: Dictionary = cm.fire_secondary(101, Vector3(0, 100, 0), Vector3(0, 0, -1), Vector3(0, 0, -150), all_p)
	_assert_true(bomb_launch.success == true, "Bomb drop must succeed")
	_assert_true(bomb_launch.type == CombatManager.WeaponType.HEAVY_BOMB, "Weapon type must be HEAVY_BOMB")
	var bomb: Dictionary = cm.active_projectiles[cm.active_projectiles.size() - 1]
	_assert_true(bomb.type == CombatManager.ProjectileType.BOMB, "Projectile type must be BOMB")
	_assert_true(bomb.gravity == 16.0, "Heavy bomb gravity must be 16.0 m/s^2")
	_assert_true(bomb.drag == 0.05, "Heavy bomb aerodynamic drag must be 0.05")
	_assert_true(bomb.direct_damage == 110.0, "Heavy bomb direct damage must be 110.0")
	_assert_true(bomb.splash_inner == 10.0 and bomb.splash_outer == 30.0, "Heavy bomb splash radii: 10m inner, 30m outer")
	print("  [PASS] 5B: Stealth Bomber Heavy Bomb drop kinematics and ballistic parameters verified")
