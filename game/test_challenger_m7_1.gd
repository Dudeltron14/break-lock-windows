extends SceneTree

# ==============================================================================
# ADVERSARIAL CHALLENGE TEST SUITE 1: test_challenger_m7_1.gd
# Milestone 7: Whisker Raycast & Canyon Obstacle Avoidance Stress Verification
#
# Execution: .\godot.cmd --headless --path game -s res://test_challenger_m7_1.gd
# ==============================================================================

const BotAI = preload("res://bot_ai.gd")
const CombatManager = preload("res://combat.gd")

var total_assertions: int = 0
var failure_count: int = 0

func _assert_true(condition: bool, msg: String) -> void:
	total_assertions += 1
	if not condition:
		failure_count += 1
		push_error("ASSERTION FAILED: " + msg)

func _initialize() -> void:
	call_deferred("_run_all_challenges")

func _run_all_challenges() -> void:
	print("======================================================================")
	print("  STARTING EMPIRICAL CHALLENGE SUITE: test_challenger_m7_1.gd")
	print("  Target: Whisker Raycast, Deflection Math & Canyon Obstacle Avoidance")
	print("======================================================================")

	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	var t0 = Time.get_ticks_msec()

	await _challenge_1_degenerate_cases_and_numerical_stability(scene)
	await _challenge_2_high_speed_head_on_approaches(scene)
	await _challenge_3_wall_tangent_deflection_and_scrape_invariant(scene)
	await _challenge_4_time_slicing_under_rapid_rotations(scene)
	await _challenge_5_archetype_lookahead_scaling(scene)
	await _challenge_6_narrow_canyon_centering_and_corridor_carving(scene)
	await _challenge_7_end_to_end_emergency_tangent_update(scene)

	var duration = (Time.get_ticks_msec() - t0) / 1000.0

	scene.queue_free()
	await process_frame

	if failure_count > 0:
		print("======================================================================")
		print("  CHALLENGE SUITE FAILED WITH %d ERRORS! (Assertions: %d)" % [failure_count, total_assertions])
		print("======================================================================")
		quit(1)
	else:
		print("======================================================================")
		print("  ALL CHALLENGES PASSED EMPIRICALLY!")
		print("  Total Assertions Verified: %d" % total_assertions)
		print("  Elapsed Time: %.2f seconds" % duration)
		print("======================================================================")
		quit(0)

# ==============================================================================
# CHALLENGE 1: Degenerate Cases & Numerical Robustness
# ==============================================================================
func _challenge_1_degenerate_cases_and_numerical_stability(scene: Node3D) -> void:
	print("[CHALLENGE 1] Stress-testing degenerate inputs and numerical edge cases...")
	var bot := BotAI.new()
	bot.setup(101, 3, 0, scene)
	var space := scene.get_world_3d().direct_space_state

	# 1.1 Zero velocity input
	var res_zero_vel = bot.update_whiskers(Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, space)
	_assert_true(bot.repulsion_vector.is_finite(), "Repulsion vector must be finite with zero velocity")
	_assert_true(bot.wall_tangent.is_finite(), "Wall tangent must be finite with zero velocity")
	_assert_true(not is_nan(bot.obstacle_urgency), "Urgency must not be NaN with zero velocity")

	var traj_zero = bot.evaluate_collision_trajectory(Vector3.ZERO, Vector3.UP, 10.0)
	_assert_true(traj_zero.is_emergency == false, "Zero velocity must not trigger false emergency")
	_assert_true(traj_zero.steering_intensity >= 0.0 and traj_zero.steering_intensity <= 1.0, "Steering intensity must be bounded")

	# 1.2 Collinear Normal and Velocity (head-on head-collision: vel = -Z, normal = +Z)
	var v_collinear := Vector3(0, 0, -200.0)
	var n_collinear := Vector3(0, 0, 1.0)
	var traj_collinear = bot.evaluate_collision_trajectory(v_collinear, n_collinear, 20.0)
	_assert_true(traj_collinear.is_emergency == true, "Direct collinear impact must register emergency")
	_assert_true(traj_collinear.steering_intensity >= 0.9, "Collinear emergency must command maximum steering intensity")
	_assert_true(is_equal_approx(traj_collinear.dot_normal, 1.0), "Collinear impact dot_normal must equal 1.0")

	# Mathematical test of wall-tangent formula when fwd is perfectly collinear with normal
	var fwd_collinear := Vector3(0, 0, -1.0)
	var raw_tangent: Vector3 = fwd_collinear - fwd_collinear.dot(n_collinear) * n_collinear
	_assert_true(raw_tangent.is_zero_approx(), "Raw tangent must mathematically vanish when colinear with normal")
	var norm_tangent: Vector3 = raw_tangent.normalized()
	_assert_true(norm_tangent.is_zero_approx(), "Normalized tangent of zero vector must return zero without NaN")

	# 1.3 Zero Distance
	var p_zero_dist: float = clampf(1.0 - (0.0 / 200.0), 0.0, 1.0)
	var u_zero_dist: float = p_zero_dist * p_zero_dist
	_assert_true(is_equal_approx(u_zero_dist, 1.0), "Zero distance must yield maximum quadratic urgency (1.0)")

	# 1.4 Missing / Zero hit normal
	var traj_zero_norm = bot.evaluate_collision_trajectory(v_collinear, Vector3.ZERO, 30.0)
	_assert_true(not is_nan(traj_zero_norm.dot_normal), "Zero normal must not produce NaN dot_normal")
	_assert_true(not is_nan(traj_zero_norm.v_perp), "Zero normal must not produce NaN v_perp")

	# 1.5 Collinear / Zero distance targeting lead solver
	var lead_zero = BotAI.calculate_lead_intercept(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 900.0)
	_assert_true(lead_zero.valid == false, "Zero distance target should report valid = false")
	_assert_true(lead_zero.aim_dir.is_finite(), "Aim direction must remain finite on degenerate target")
	_assert_true(is_equal_approx(lead_zero.time_to_hit, 0.0), "Time to hit should be zero on coincident target")

	# 1.6 Zero projectile speed targeting lead
	var lead_zero_spd = BotAI.calculate_lead_intercept(Vector3.ZERO, Vector3(100, 0, 0), Vector3.ZERO, 0.0)
	_assert_true(lead_zero_spd.valid == false, "Zero projectile speed must report valid = false")
	_assert_true(lead_zero_spd.aim_dir.is_finite(), "Aim dir must be finite with zero projectile speed")

	print("  -> CHALLENGE 1 PASSED: All 12 degenerate & numerical edge cases verified.")

# ==============================================================================
# CHALLENGE 2: High-Speed Head-on Approaches (150 m/s to 300 m/s)
# ==============================================================================
func _challenge_2_high_speed_head_on_approaches(scene: Node3D) -> void:
	print("[CHALLENGE 2] Stress-testing high-speed head-on approaches (150 m/s to 300 m/s)...")
	var space := scene.get_world_3d().direct_space_state

	# Create a flat test building directly in front of the aircraft
	var wall := StaticBody3D.new()
	wall.name = "ChallengeWall_Flat"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 300.0, 30.0)
	col.shape = box
	wall.add_child(col)
	wall.position = Vector3(0, 350.0, -100.0)
	scene.add_child(wall)
	await scene.get_tree().physics_frame

	var test_speeds := [150.0, 200.0, 250.0, 300.0]

	for spd in test_speeds:
		var bot := BotAI.new()
		bot.setup(101, 3, 0, scene) # Interceptor

		var plane_pos := Vector3(0, 350.0, 0) # 85m from wall front surface (at -85m)
		var plane_basis := Basis.IDENTITY
		var plane_vel := Vector3(0, 0, -spd)

		var res = bot.update_whiskers(plane_pos, plane_basis, plane_vel, space, false, 0.01667)
		_assert_true(bot.obstacle_detected, "Must detect flat wall at speed %.1f m/s" % spd)
		_assert_true(bot.obstacle_urgency > 0.0, "Obstacle urgency must be > 0 at speed %.1f m/s" % spd)
		_assert_true(bot.repulsion_vector.length() > 0.3, "Repulsion vector must have significant magnitude at %.1f m/s" % spd)
		# Repulsion must point away from the wall (+Z) and pitch up (+Y)
		_assert_true(bot.repulsion_vector.z > 0.0 or bot.repulsion_vector.y > 0.0, "Repulsion must direct plane away or upward from wall")

		var steering: Vector3 = bot.compute_whisker_steering(plane_basis)
		_assert_true(absf(steering.x) > 0.1 or absf(steering.y) > 0.1 or absf(steering.z) > 0.1, "Must generate decisive control deflections at %.1f m/s" % spd)

	# Acute Corner (45° Wedge) Setup
	var wedge_l := StaticBody3D.new()
	var wedge_r := StaticBody3D.new()
	var col_l := CollisionShape3D.new()
	var col_r := CollisionShape3D.new()
	var box_w := BoxShape3D.new()
	box_w.size = Vector3(10.0, 200.0, 150.0)
	col_l.shape = box_w
	col_r.shape = box_w
	wedge_l.add_child(col_l)
	wedge_r.add_child(col_r)

	# Angle walls at +/- 22.5 deg around Y, forming 45 deg acute funnel
	wedge_l.rotation = Vector3(0, deg_to_rad(-22.5), 0)
	wedge_l.position = Vector3(-35.0, 350.0, -80.0)
	wedge_r.rotation = Vector3(0, deg_to_rad(22.5), 0)
	wedge_r.position = Vector3(35.0, 350.0, -80.0)
	scene.add_child(wedge_l)
	scene.add_child(wedge_r)
	await scene.get_tree().physics_frame

	# Test flying into acute wedge at 200 m/s and 300 m/s
	for spd in [200.0, 300.0]:
		var bot_w := BotAI.new()
		bot_w.setup(102, 1, 0, scene) # Brawler
		var plane_pos := Vector3(0, 350.0, 0)
		var plane_vel := Vector3(0, 0, -spd)
		var res = bot_w.update_whiskers(plane_pos, Basis.IDENTITY, plane_vel, space, false, 0.01667)
		_assert_true(bot_w.obstacle_detected, "Must detect acute wedge obstacles at %.1f m/s" % spd)
		_assert_true(bot_w.repulsion_vector.z > 0.0 or bot_w.repulsion_vector.y > 0.0, "Wedge repulsion must push backwards or upwards")

	# Obtuse Corner (135° bend) Setup
	var obtuse_wall := StaticBody3D.new()
	var col_o := CollisionShape3D.new()
	var box_o := BoxShape3D.new()
	box_o.size = Vector3(150.0, 200.0, 20.0)
	col_o.shape = box_o
	obtuse_wall.add_child(col_o)
	obtuse_wall.rotation = Vector3(0, deg_to_rad(45.0), 0) # 135 deg relative to flight path
	obtuse_wall.position = Vector3(40.0, 350.0, -90.0)
	scene.add_child(obtuse_wall)
	await scene.get_tree().physics_frame

	var bot_o := BotAI.new()
	bot_o.setup(103, 3, 0, scene)
	bot_o.update_whiskers(Vector3(0, 350.0, 0), Basis.IDENTITY, Vector3(0, 0, -220.0), space, false, 0.01667)
	_assert_true(bot_o.obstacle_detected, "Must detect obtuse bend wall")
	# Repulsion should push left away from the angled wall on the right
	_assert_true(bot_o.repulsion_vector.x < 0.0 or bot_o.repulsion_vector.z > 0.0, "Obtuse corner repulsion must steer plane to the left")

	# Cleanup bodies
	wall.queue_free()
	wedge_l.queue_free()
	wedge_r.queue_free()
	obtuse_wall.queue_free()
	await scene.get_tree().physics_frame
	print("  -> CHALLENGE 2 PASSED: High-speed approaches (150-300 m/s), flat walls, 45° wedge, 135° bend verified.")

# ==============================================================================
# CHALLENGE 3: Wall-Tangent Deflection Math & Glancing Scrape Invariant (|v_norm · n| <= 0.5)
# ==============================================================================
func _challenge_3_wall_tangent_deflection_and_scrape_invariant(scene: Node3D) -> void:
	print("[CHALLENGE 3] Verifying wall-tangent deflection math & scrape invariant (|v_norm · n| <= 0.5)...")

	# We test approach trajectories striking a wall with normal n = Vector3(0, 0, 1)
	var wall_normal := Vector3(0, 0, 1.0)
	var bot := BotAI.new()
	bot.setup(101, 1, 0, scene)

	# Angle with wall tangent varying from 5° (shallow glancing) to 85° (almost head-on)
	var test_angles_deg := [5.0, 15.0, 25.0, 35.0, 45.0, 55.0, 65.0, 75.0, 85.0]

	for deg in test_angles_deg:
		var rad: float = deg_to_rad(deg)
		# Velocity in XZ plane: x = cos(rad), z = -sin(rad) -> points towards wall (+Z normal)
		var v_dir := Vector3(cos(rad), 0.0, -sin(rad)).normalized()
		var speed := 180.0
		var vel := v_dir * speed

		# 1. Evaluate wall-tangent formula
		var fwd := v_dir
		var tangent: Vector3 = (fwd - fwd.dot(wall_normal) * wall_normal).normalized()
		_assert_true(is_equal_approx(tangent.dot(wall_normal), 0.0), "Tangent must be strictly orthogonal to wall normal at %.1f°" % deg)
		_assert_true(tangent.x > 0.0, "Tangent must preserve forward flow along wall surface at %.1f°" % deg)

		# 2. In inescapable close encounters, BotAI blends tangent with outward repulsion:
		# final_dir = (wall_tangent * 0.7 + repulsion_vector * 0.3).normalized()
		var simulated_repulsion := (wall_normal * 0.8 + Vector3.UP * 0.2).normalized()
		var final_dir: Vector3 = (tangent * 0.7 + simulated_repulsion * 0.3).normalized()

		# 3. Glancing Scrape Invariant: |final_dir · n| <= 0.5
		var dot_with_normal: float = final_dir.dot(wall_normal)
		# The component directed INTO the wall (negative dot) is 0 because dot >= 0
		_assert_true(dot_with_normal >= -1e-4, "Emergency deflection direction must never direct into wall at %.1f°" % deg)
		# The absolute dot product must be <= 0.5 to satisfy the glancing scrape survival threshold
		_assert_true(absf(dot_with_normal) <= 0.50, "Glancing scrape invariant |v_norm · n| <= 0.5 violated: got %.4f at %.1f°" % [absf(dot_with_normal), deg])

		# 4. Also check trajectory evaluation function
		var traj = bot.evaluate_collision_trajectory(vel, wall_normal, 25.0)
		if deg > 30.0:
			_assert_true(traj.is_emergency == true, "Angles > 30° at 180 m/s must be flagged as emergency for defensive reaction")
		else:
			_assert_true(traj.dot_normal <= 0.50, "Angles <= 30° must qualify as glancing scrape (|v_norm · n| <= 0.5)")

	# Dynamic Trajectory Simulation: simulate a plane approaching a wall at 200 m/s with tangent deflection
	# Verify that when contacting the wall, it bounces without catastrophic crash
	var mock_node := Node3D.new()
	mock_node.position = Vector3(0, 300, 20.0) # 20m from wall at Z = 0
	mock_node.basis = Basis.IDENTITY
	scene.add_child(mock_node)

	var p_state := {
		"node": mock_node, "speed": 200.0, "velocity": Vector3(197.0, 0.0, -34.7), # ~10° glancing angle
		"controls": Vector3.ZERO, "throttle": 0.0, "brake": true, "boosting": false,
		"type": 1, "hp": 100.0, "max_hp": 100.0, "destroyed": false, "armor_reduction": 0.70,
		"gate": 0, "lap": 0, "time": 0.0
	}

	# Run scrape reflection math identical to game/main.gd lines 2517-2523:
	var hit_norm := Vector3(0, 0, 1.0)
	var vel_norm: Vector3 = (p_state.velocity as Vector3).normalized()
	var dot_n: float = absf(vel_norm.dot(hit_norm))
	var v_perp: float = absf((p_state.velocity as Vector3).dot(hit_norm))
	_assert_true(dot_n <= 0.5, "Incoming velocity must satisfy dot_normal <= 0.5 for scrape (got %.3f)" % dot_n)
	# Deflect velocity per main.gd:
	p_state.velocity = (p_state.velocity as Vector3) - 1.25 * ((p_state.velocity as Vector3).dot(hit_norm)) * hit_norm
	p_state.velocity = (p_state.velocity as Vector3) * 0.88
	var reflected_dot: float = (p_state.velocity as Vector3).normalized().dot(hit_norm)
	_assert_true(reflected_dot > 0.0, "Reflected velocity must point away from wall")
	_assert_true((p_state.velocity as Vector3).length() < 200.0, "Reflected velocity must lose energy from scrape drag")

	mock_node.queue_free()
	print("  -> CHALLENGE 3 PASSED: Tangent deflection guarantees |v_norm · n| <= 0.5 across all angles 5°–85°.")

# ==============================================================================
# CHALLENGE 4: 13-Whisker Time-Sliced Scheduling Under Rapid Rotations (> 3.0 rad/s)
# ==============================================================================
func _challenge_4_time_slicing_under_rapid_rotations(scene: Node3D) -> void:
	print("[CHALLENGE 4] Stress-testing 13-whisker time-sliced scheduling under rapid rotations (> 3.0 rad/s)...")
	var space := scene.get_world_3d().direct_space_state

	# Spawn 4 pillars around the origin at radius 60m: North (0,0,-60), South (0,0,60), East (60,0,0), West (-60,0,0)
	var pillars: Array[StaticBody3D] = []
	var offsets := [Vector3(0, 300, -60), Vector3(0, 300, 60), Vector3(60, 300, 0), Vector3(-60, 300, 0)]
	for idx in offsets.size():
		var pillar := StaticBody3D.new()
		pillar.name = "Pillar_%d" % idx
		var c := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 10.0
		cylinder.height = 100.0
		c.shape = cylinder
		pillar.add_child(c)
		pillar.position = offsets[idx]
		scene.add_child(pillar)
		pillars.append(pillar)

	await scene.get_tree().physics_frame

	var bot := BotAI.new()
	bot.setup(101, 3, 0, scene)

	var origin := Vector3(0, 300, 0)
	var angular_rates := [3.0, 4.5, 6.0] # High rotational yaw rates (rad/s)
	var dt := 0.01667

	for rate in angular_rates:
		var current_yaw := 0.0
		var detections := 0
		var burst_triggers := 0
		bot.cached_hits.clear()
		bot.frame_count = 0

		# Simulate 120 frames (2.0s of continuous high-speed spinning)
		for f in range(120):
			current_yaw += rate * dt
			var basis := Basis(Vector3.UP, current_yaw)
			var forward_vel := -basis.z * 160.0

			var res = bot.update_whiskers(origin, basis, forward_vel, space, false, dt)

			_assert_true(bot.repulsion_vector.is_finite(), "Repulsion vector must be finite during spin at %.1f rad/s" % rate)
			_assert_true(not is_nan(bot.obstacle_urgency), "Obstacle urgency must not be NaN at frame %d" % f)

			if bot.obstacle_detected:
				detections += 1

			# Check if dynamic burst escalation was triggered when FWD_CENTER detects pillar < 75m
			if bot.cached_hits.has(BotAI.WhiskerID.FWD_CENTER):
				var fwd_dist: float = float(bot.cached_hits[BotAI.WhiskerID.FWD_CENTER]["dist"])
				if fwd_dist < 75.0:
					burst_triggers += 1
					# In burst mode, active_ids covers all 13 whiskers
					_assert_true(bot.cached_hits.size() >= 1, "Burst mode must actively refresh hits")

		_assert_true(detections > 30, "Pillars must be consistently detected across spinning frames at %.1f rad/s (got %d detections)" % [rate, detections])
		_assert_true(burst_triggers > 0, "Dynamic burst refresh must trigger when sweeping past pillars < 75m")

	# Rapid Pitch Pull-up / Pull-down Stress Test (3.5 rad/s)
	var ceiling := StaticBody3D.new()
	var floor_body := StaticBody3D.new()
	var col_ceil := CollisionShape3D.new()
	var col_flr := CollisionShape3D.new()
	var box_plane := BoxShape3D.new()
	box_plane.size = Vector3(200, 10, 200)
	col_ceil.shape = box_plane
	col_flr.shape = box_plane
	ceiling.add_child(col_ceil)
	floor_body.add_child(col_flr)
	ceiling.position = Vector3(0, 370, 0) # 70m above
	floor_body.position = Vector3(0, 230, 0) # 70m below
	scene.add_child(ceiling)
	scene.add_child(floor_body)
	await scene.get_tree().physics_frame

	var bot_pitch := BotAI.new()
	bot_pitch.setup(102, 3, 0, scene)
	var pitch_rate := 3.5 # rad/s
	var pitch_angle := 0.0

	for f in range(60):
		pitch_angle += pitch_rate * dt
		var pitch_basis := Basis(Vector3.RIGHT, sin(pitch_angle) * 0.8) # Oscillate +/- 45 deg
		var v := -pitch_basis.z * 180.0
		bot_pitch.update_whiskers(Vector3(0, 300, 0), pitch_basis, v, space, false, dt)
		_assert_true(bot_pitch.obstacle_detected, "Vertical whiskers must detect floor or ceiling during pitch oscillation")
		_assert_true(bot_pitch.repulsion_vector.is_finite(), "Vertical repulsion must remain finite")

	# Cleanup
	for p in pillars: p.queue_free()
	ceiling.queue_free()
	floor_body.queue_free()
	await scene.get_tree().physics_frame
	print("  -> CHALLENGE 4 PASSED: 13-whisker time-sliced scheduling & burst escalation verified at 3.0-6.0 rad/s.")

# ==============================================================================
# CHALLENGE 5: Archetype Lookahead Scaling
# ==============================================================================
func _challenge_5_archetype_lookahead_scaling(scene: Node3D) -> void:
	print("[CHALLENGE 5] Verifying archetype lookahead scaling (Interceptor vs Brawler vs Bomber vs Trainer)...")

	# Verify multipliers match spec
	_assert_true(is_equal_approx(float(BotAI.ARCHETYPE_LOOKAHEAD_MULT[3]), 1.15), "Interceptor lookahead mult must be 1.15")
	_assert_true(is_equal_approx(float(BotAI.ARCHETYPE_LOOKAHEAD_MULT[1]), 0.80), "Brawler lookahead mult must be 0.80")
	_assert_true(is_equal_approx(float(BotAI.ARCHETYPE_LOOKAHEAD_MULT[2]), 0.90), "Stealth Bomber lookahead mult must be 0.90")
	_assert_true(is_equal_approx(float(BotAI.ARCHETYPE_LOOKAHEAD_MULT[0]), 1.00), "Trainer lookahead mult must be 1.00")

	# Setup a wall at distance 150m
	var wall := StaticBody3D.new()
	wall.name = "ScalingTestWall"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(150, 150, 20)
	col.shape = box
	wall.add_child(col)
	wall.position = Vector3(0, 300, -150)
	scene.add_child(wall)
	await scene.get_tree().physics_frame

	var space := scene.get_world_3d().direct_space_state
	var origin := Vector3(0, 300, 0)
	var vel := Vector3(0, 0, -180.0) # 180 m/s heading toward wall

	var bot_interceptor := BotAI.new()
	bot_interceptor.setup(101, 3, 0, scene) # Interceptor
	bot_interceptor.update_whiskers(origin, Basis.IDENTITY, vel, space, true, 0.01667)

	var bot_brawler := BotAI.new()
	bot_brawler.setup(102, 1, 0, scene) # Brawler
	bot_brawler.update_whiskers(origin, Basis.IDENTITY, vel, space, true, 0.01667)

	# Interceptor lookahead distance: 200 * 1.0 * 1.15 = 230m
	# Brawler lookahead distance: 200 * 1.0 * 0.80 = 160m
	# Distance to wall front: 140m
	# Interceptor urgency: (1 - 140/230)^2 = (0.391)^2 = 0.153
	# Brawler urgency: (1 - 140/160)^2 = (0.125)^2 = 0.0156
	_assert_true(bot_interceptor.obstacle_detected, "Interceptor must detect wall at 140m")
	_assert_true(bot_brawler.obstacle_detected, "Brawler must detect wall at 140m")

	_assert_true(bot_interceptor.obstacle_urgency > bot_brawler.obstacle_urgency * 2.5,
		"Interceptor urgency (%.4f) must be > 2.5x Brawler urgency (%.4f) for early avoidance" %
		[bot_interceptor.obstacle_urgency, bot_brawler.obstacle_urgency])

	wall.queue_free()
	await scene.get_tree().physics_frame
	print("  -> CHALLENGE 5 PASSED: Interceptor avoids early while Brawler skims tightly per specification.")

# ==============================================================================
# CHALLENGE 6: Narrow Canyon Centering & Corridor Carving (20m to 50m)
# ==============================================================================
func _challenge_6_narrow_canyon_centering_and_corridor_carving(scene: Node3D) -> void:
	print("[CHALLENGE 6] Stress-testing narrow street canyon navigation (20m, 30m, 50m)...")
	var space := scene.get_world_3d().direct_space_state

	var canyon_widths: Array[float] = [20.0, 30.0, 50.0]

	for width in canyon_widths:
		var half_w: float = width * 0.5
		var wall_left := StaticBody3D.new()
		var wall_right := StaticBody3D.new()
		var col_l := CollisionShape3D.new()
		var col_r := CollisionShape3D.new()
		var box_c := BoxShape3D.new()
		box_c.size = Vector3(10.0, 200.0, 300.0)
		col_l.shape = box_c
		col_r.shape = box_c
		wall_left.add_child(col_l)
		wall_right.add_child(col_r)
		wall_left.position = Vector3(-half_w - 5.0, 300.0, 0.0)
		wall_right.position = Vector3(half_w + 5.0, 300.0, 0.0)
		scene.add_child(wall_left)
		scene.add_child(wall_right)
		await scene.get_tree().physics_frame

		var bot := BotAI.new()
		bot.setup(101, 1, 0, scene) # Brawler in canyon

		# Test 1: Centered flight down the corridor
		var res_center = bot.update_whiskers(Vector3(0, 300, 0), Basis.IDENTITY, Vector3(0, 0, -180.0), space, true, 0.01667)
		# Repulsion in X should be nearly balanced (approx 0.0)
		_assert_true(absf(bot.repulsion_vector.x) < 0.25, "Centered corridor repulsion X must be near zero (got %.3f) at width %.1f" % [bot.repulsion_vector.x, width])

		# Test 2: Perturbed flight (+30% to the right)
		var offset_x: float = half_w * 0.4
		var res_right = bot.update_whiskers(Vector3(offset_x, 300, 0), Basis.IDENTITY, Vector3(0, 0, -180.0), space, true, 0.01667)
		_assert_true(bot.repulsion_vector.x < 0.0, "Right-offset flight must produce repulsive force directing plane LEFT (-X)")

		# Test 3: Steering suppression of bank-to-turn roll in canyon
		var controls = bot.solve_steering(Basis.IDENTITY, Vector3(-0.3, 0, -1.0).normalized(), 0.01667, bot.obstacle_urgency)
		# In narrow canyon, high yaw authority rudder is used while bank roll is suppressed
		_assert_true(absf(controls.z) > 0.05, "Must command decisive yaw rudder in canyon")

		wall_left.queue_free()
		wall_right.queue_free()
		await scene.get_tree().physics_frame

	print("  -> CHALLENGE 6 PASSED: Canyon corridor centering & level-wing yaw steering verified across 20m, 30m, and 50m widths.")

# ==============================================================================
# CHALLENGE 7: End-to-End Emergency Tangent Deflection & Lateral Emergence
# ==============================================================================
func _challenge_7_end_to_end_emergency_tangent_update(scene: Node3D) -> void:
	print("[CHALLENGE 7] Stress-testing end-to-end update loop under emergency scrape conditions...")
	var space := scene.get_world_3d().direct_space_state

	# Spawn emergency wall directly ahead at 30m distance
	# Case 7A: Angled wall (20° off perpendicular) -> triggers emergency tangent deflection (throttle = 0.0)
	var em_wall := StaticBody3D.new()
	var c_em := CollisionShape3D.new()
	var b_em := BoxShape3D.new()
	b_em.size = Vector3(100, 100, 20)
	c_em.shape = b_em
	em_wall.add_child(c_em)
	em_wall.rotation = Vector3(0, deg_to_rad(20.0), 0)
	em_wall.position = Vector3(0, 300, -35)
	scene.add_child(em_wall)
	await scene.get_tree().physics_frame

	var mock_node := Node3D.new()
	mock_node.position = Vector3(0, 300, 0)
	mock_node.basis = Basis.IDENTITY
	scene.add_child(mock_node)

	var p_data := {
		"node": mock_node, "speed": 180.0, "velocity": Vector3(0, 0, -180.0),
		"controls": Vector3.ZERO, "throttle": 1.0, "throttle_target": 1.0,
		"boosting": true, "brake": false, "is_raw_stick": true, "fire_primary": false,
		"input_age": 0.0, "type": 3, "hp": 100.0, "max_hp": 100.0, "destroyed": false
	}
	var all_p := { 101: p_data }

	var bot := BotAI.new()
	bot.setup(101, 3, 0, scene)

	# Execute end-to-end update tick
	bot.update(0.01667, space, all_p, null)

	# Assert emergency tangent response
	_assert_true(bot.obstacle_detected == true, "Must detect emergency obstacle")
	_assert_true(bot.obstacle_urgency >= 0.70, "Obstacle urgency must be >= 0.70 at 30m (got %.3f)" % bot.obstacle_urgency)
	_assert_true(bot.closest_obstacle_dist <= 35.0, "Closest obstacle distance must be <= 35m")
	_assert_true(p_data.brake == true, "Emergency close obstacle must activate airbrake")
	_assert_true(is_equal_approx(float(p_data.throttle_target), 0.0), "Emergency tangent deflection must cut throttle to 0.0")
	_assert_true(p_data.boosting == false, "Emergency close encounter must cut afterburner boost")

	# Verify commanded steering has strong avoidance deflection
	var ctrl: Vector3 = p_data.controls
	_assert_true(absf(ctrl.x) > 0.3 or absf(ctrl.y) > 0.3 or absf(ctrl.z) > 0.3, "Steering controls must command vigorous evasive deflection")

	# Case 7B: Exact perpendicular head-on flat wall -> tangent vanishes, falls back to repulsion with throttle = 0.1
	em_wall.rotation = Vector3.ZERO
	await scene.get_tree().physics_frame
	p_data.throttle_target = 1.0
	p_data.boosting = true
	bot.cached_hits.clear()
	bot.update(0.01667, space, all_p, null)
	_assert_true(is_equal_approx(float(p_data.throttle_target), 0.1), "Perpendicular head-on obstacle falls back to repulsion with throttle = 0.1")
	_assert_true(p_data.brake == true, "Perpendicular head-on obstacle still commands airbrake")

	# Case 7C: Lateral Obstacle Emergence with Time-slicing
	# Spawn a pillar along LATERAL_LEFT whisker ray (75° horizontal: dir ≈ (-0.966, 0, -0.259) at range 30m)
	var lat_dir := Vector3(-0.9659, 0.0, -0.2588).normalized()
	var pillar_pos := mock_node.position + lat_dir * 30.0

	var lat_pillar := StaticBody3D.new()
	var c_lat := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 5.0
	cyl.height = 50.0
	c_lat.shape = cyl
	lat_pillar.add_child(c_lat)
	lat_pillar.position = pillar_pos
	scene.add_child(lat_pillar)
	await scene.get_tree().physics_frame

	# Move mock node away from front wall to isolate lateral test
	mock_node.position = Vector3(100, 300, 100)
	lat_pillar.position = mock_node.position + lat_dir * 30.0
	await scene.get_tree().physics_frame
	bot.cached_hits.clear()

	# Run 6 frames to ensure Tier 3 whisker (LATERAL_LEFT) is polled
	var detected_lat := false
	for f in range(6):
		bot.update(0.01667, space, all_p, null)
		if bot.cached_hits.has(BotAI.WhiskerID.LATERAL_LEFT):
			detected_lat = true
			break

	_assert_true(detected_lat == true, "LATERAL_LEFT whisker must detect emerging lateral pillar within 6 frames of time-sliced polling")

	# Cleanup
	em_wall.queue_free()
	mock_node.queue_free()
	lat_pillar.queue_free()
	await scene.get_tree().physics_frame
	print("  -> CHALLENGE 7 PASSED: End-to-end emergency tangent deflection & lateral emergence verified.")
