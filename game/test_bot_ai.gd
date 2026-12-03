extends SceneTree

# ==============================================================================
# HEADLESS TEST SUITE: test_bot_ai.gd
# Milestone 7: Whisker Raycast AI Bots, Combat Tactics & Multiplayer Lobby
#
# Execution: .\godot.cmd --headless --path game -s res://test_bot_ai.gd
# ==============================================================================

const BotAI = preload("res://bot_ai.gd")
const CombatManager = preload("res://combat.gd")

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("======================================================================")
	print("  STARTING HEADLESS TEST SUITE: test_bot_ai.gd")
	print("======================================================================")
	
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	
	await _test_1_whisker_obstacle_detection_and_repulsion(scene)
	await _test_2_glancing_scrape_vs_emergency_evasion(scene)
	await _test_3_loiter_high_altitude_patrol_and_energy_retention(scene)
	await _test_4_pursuit_predictive_lead_aiming(scene)
	await _test_5_weapon_firing_cone_and_missile_release(scene)
	await _test_6_defensive_reaction_flares_and_trench_dive(scene)
	await _test_7_lobby_configuration_and_bot_lifecycle(scene)
	await _test_8_headless_multibot_dogfight_simulation_stability(scene)
	
	print("======================================================================")
	print("  ALL 8 BOT AI & MULTIPLAYER LOBBY TESTS PASSED CLEANLY!")
	print("======================================================================")
	scene.queue_free()
	await process_frame
	quit(0)

# ------------------------------------------------------------------------------
# TEST 1: Whisker Obstacle Detection & Repulsion Steering
# ------------------------------------------------------------------------------
func _test_1_whisker_obstacle_detection_and_repulsion(scene: Node3D) -> void:
	print("[TEST 1] Verifying whisker obstacle detection & repulsion steering...")
	
	# Create synthetic building collider directly in front of aircraft (-Z)
	var static_body := StaticBody3D.new()
	static_body.name = "TestBuilding_1"
	var col_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 200, 40)
	col_shape.shape = box
	static_body.add_child(col_shape)
	static_body.position = Vector3(0, 300, -120)
	scene.add_child(static_body)
	await scene.get_tree().physics_frame
	
	var bot_ai := BotAI.new()
	bot_ai.setup(101, 3, 0, scene)
	
	# Mock plane state at (0, 300, 0) flying straight toward the obstacle (-Z)
	var mock_node := Node3D.new()
	mock_node.position = Vector3(0, 300, 0)
	mock_node.basis = Basis.IDENTITY
	scene.add_child(mock_node)
	
	var bot_state := {
		"node": mock_node, "speed": 180.0, "velocity": Vector3(0, 0, -180.0),
		"controls": Vector3.ZERO, "throttle": 0.8, "type": 3, "hp": 60.0, "destroyed": false
	}
	
	var space := scene.get_world_3d().direct_space_state
	bot_ai.update_whiskers(mock_node.global_position, mock_node.global_basis, bot_state.velocity, space)
	
	assert(bot_ai.obstacle_detected, "Whiskers should have detected building ahead")
	assert(bot_ai.repulsion_vector.length() > 0.1, "Repulsion vector should be non-zero")
	assert(bot_ai.repulsion_vector.z > 0.0 or bot_ai.repulsion_vector.y > 0.0, "Repulsion must direct plane away from obstacle")
	
	# Verify steering output converts repulsion into pitch-up or turn
	var steering: Vector3 = bot_ai.compute_whisker_steering(mock_node.global_basis)
	assert(abs(steering.x) > 0.2 or abs(steering.y) > 0.2 or abs(steering.z) > 0.2, "Steering controls should deflect away from obstacle")
	
	# Cleanup
	mock_node.queue_free()
	static_body.queue_free()
	await scene.get_tree().physics_frame
	print("  -> TEST 1 PASSED: Whisker obstacle detection and repulsion steering verified.")

# ------------------------------------------------------------------------------
# TEST 2: Glancing Scrape Handling vs Emergency Evasive Maneuvers
# ------------------------------------------------------------------------------
func _test_2_glancing_scrape_vs_emergency_evasion(scene: Node3D) -> void:
	print("[TEST 2] Verifying glancing scrape handling vs emergency evasive maneuvers...")
	
	var bot_ai := BotAI.new()
	bot_ai.setup(101, 1, 0, scene)
	
	# Scenario A: Direct Impact Trajectory (head-on to wall, dot ~ -1.0, high v_perp)
	var impact_normal := Vector3(0, 0, 1) # Wall facing +Z
	var direct_vel := Vector3(0, 0, -190.0) # Heading directly into wall
	var direct_res := bot_ai.evaluate_collision_trajectory(direct_vel, impact_normal, 45.0)
	
	assert(direct_res.is_emergency == true, "Head-on collision must trigger emergency evasion")
	assert(direct_res.steering_intensity >= 0.9, "Emergency evasion requires maximum control deflection")
	
	# Scenario B: Shallow Glancing Trajectory (parallel to wall, low v_perp)
	var shallow_vel := Vector3(4.0, 0, -190.0) # Velocity nearly parallel to wall at X
	var wall_normal := Vector3(-1, 0, 0)
	var shallow_res := bot_ai.evaluate_collision_trajectory(shallow_vel, wall_normal, 8.0)
	
	assert(shallow_res.is_emergency == false, "Shallow glancing approach must not trigger panic stall")
	assert(shallow_res.steering_intensity < 0.5, "Glancing scrape requires smooth, proportional correction")
	
	print("  -> TEST 2 PASSED: Glancing scrape handling vs emergency evasion cleanly differentiated.")

# ------------------------------------------------------------------------------
# TEST 3: Loiter High-Altitude Patrol and Energy Retention
# ------------------------------------------------------------------------------
func _test_3_loiter_high_altitude_patrol_and_energy_retention(scene: Node3D) -> void:
	print("[TEST 3] Verifying loiter high-altitude patrol and energy retention...")
	
	var bot_ai := BotAI.new()
	bot_ai.setup(101, 3, 0, scene)
	
	var mock_node := Node3D.new()
	mock_node.position = Vector3(0, 450, 0)
	mock_node.basis = Basis.IDENTITY
	scene.add_child(mock_node)
	
	var bot_state := {
		"node": mock_node, "speed": 160.0, "velocity": Vector3(0, 0, -160.0),
		"controls": Vector3.ZERO, "throttle": 0.7, "type": 3, "hp": 60.0, "destroyed": false,
		"boost": 1.0, "boosting": false
	}
	
	# With no hostiles in target list, bot must loiter
	bot_ai.evaluate_state_machine(bot_state, {}, scene.get_world_3d().direct_space_state, 0.05)
	
	assert(bot_ai.current_state == BotAI.State.LOITER, "Bot must be in LOITER state when no targets present")
	assert(bot_ai.commanded_throttle >= 0.65 and bot_ai.commanded_throttle <= 0.85, "Loiter must maintain cruise throttle")
	assert(bot_ai.commanded_boosting == false, "Loiter must preserve boost energy")
	assert(bot_ai.target_altitude >= 350.0, "Loiter target altitude must remain above rooftop skyline")
	
	mock_node.queue_free()
	print("  -> TEST 3 PASSED: High-altitude patrol loiter and energy retention verified.")

# ------------------------------------------------------------------------------
# TEST 4: Pursuit and Predictive Lead Aiming Against Moving Target
# ------------------------------------------------------------------------------
func _test_4_pursuit_predictive_lead_aiming(scene: Node3D) -> void:
	print("[TEST 4] Verifying pursuit and predictive lead aiming against moving target...")
	
	var bot_ai := BotAI.new()
	bot_ai.setup(101, 3, 0, scene)
	
	var shooter_pos := Vector3(0, 300, 0)
	var target_pos := Vector3(150, 300, -300)
	var target_vel := Vector3(100, 0, 0) # Moving right at 100 m/s
	var bullet_speed := 900.0 # Standard MG speed
	
	var lead_pos := bot_ai.compute_predictive_lead(shooter_pos, target_pos, target_vel, bullet_speed)
	
	# Analytical verification: distance ~ 335.4m -> tof ~ 0.394s -> target displacement ~ +39.4m in X
	assert(lead_pos.x > target_pos.x + 30.0, "Lead position must lead moving target in flight direction")
	assert(is_equal_approx(lead_pos.y, target_pos.y), "Lead Y should match horizontal trajectory")
	
	var aim_dir := (lead_pos - shooter_pos).normalized()
	var direct_dir := (target_pos - shooter_pos).normalized()
	assert(aim_dir.dot(direct_dir) < 0.999, "Lead aiming direction must differ from lagging direct LOS vector")
	
	print("  -> TEST 4 PASSED: Predictive lead aiming math and interception calculation verified.")

# ------------------------------------------------------------------------------
# TEST 5: Weapon Firing (Primary Guns Within Cone, Secondary Missile Release)
# ------------------------------------------------------------------------------
func _test_5_weapon_firing_cone_and_missile_release(scene: Node3D) -> void:
	print("[TEST 5] Verifying weapon firing cone constraints and secondary missile release...")
	
	var bot_ai := BotAI.new()
	bot_ai.setup(101, 3, 0, scene)
	
	# Case 5A: Target 20 degrees off boresight -> Gun fire prohibited
	var wide_target_dir := (Basis(Vector3.UP, deg_to_rad(20.0)) * Vector3.FORWARD).normalized()
	var fire_wide: bool = bot_ai.evaluate_primary_fire(Vector3.FORWARD, wide_target_dir, 300.0)
	assert(fire_wide == false, "Primary guns must not fire outside angular convergence cone")
	
	# Case 5B: Target 2 degrees off boresight -> Gun fire permitted
	var tight_target_dir := (Basis(Vector3.UP, deg_to_rad(2.0)) * Vector3.FORWARD).normalized()
	var fire_tight: bool = bot_ai.evaluate_primary_fire(Vector3.FORWARD, tight_target_dir, 300.0)
	assert(fire_tight == true, "Primary guns must fire when target lead vector is within cone")
	
	# Case 5C: Secondary missile release upon lock confirmation
	var can_launch_unlocked: bool = bot_ai.evaluate_secondary_launch(1, 0.4, 0.0, 500.0)
	assert(can_launch_unlocked == false, "Missile must not fire before lock is fully acquired")
	
	var can_launch_locked: bool = bot_ai.evaluate_secondary_launch(2, 1.0, 0.0, 500.0)
	assert(can_launch_locked == true, "Missile must fire immediately when lock state is LOCKED and cooldown is 0")
	
	print("  -> TEST 5 PASSED: Primary firing cone and secondary missile lock release verified.")

# ------------------------------------------------------------------------------
# TEST 6: Defensive Reaction (Flares on Missile Warning & Trench Dive)
# ------------------------------------------------------------------------------
func _test_6_defensive_reaction_flares_and_trench_dive(scene: Node3D) -> void:
	print("[TEST 6] Verifying defensive reaction: popping flares and trench dive...")
	
	var bot_ai := BotAI.new()
	bot_ai.setup(101, 3, 0, scene)
	
	var mock_node := Node3D.new()
	mock_node.position = Vector3(0, 420, 0)
	mock_node.basis = Basis.IDENTITY
	scene.add_child(mock_node)
	
	var bot_state := {
		"node": mock_node, "speed": 170.0, "velocity": Vector3(0, 0, -170.0),
		"controls": Vector3.ZERO, "throttle": 0.8, "type": 3, "hp": 60.0, "destroyed": false,
		"boost": 1.0, "boosting": false
	}
	
	# Inject incoming missile warning threat
	var incoming_threats := [{
		"id": 99, "type": "missile", "pos": Vector3(0, 420, 250), "distance": 250.0
	}]
	
	bot_ai.process_threat_warnings(bot_state, incoming_threats, 0.05)
	
	assert(bot_ai.current_state == BotAI.State.DEFENSIVE_TRENCH_BREAK, "Bot must switch to DEFENSIVE_TRENCH_BREAK upon missile warning")
	assert(bot_ai.request_deploy_flares == true, "Bot must immediately deploy flares upon missile alert")
	assert(bot_ai.target_altitude < 200.0, "Bot must command a descent into urban street canyon to occlude LOS")
	
	mock_node.queue_free()
	print("  -> TEST 6 PASSED: Defensive reaction, flare deployment, and trench dive verified.")

# ------------------------------------------------------------------------------
# TEST 7: Lobby Configuration & Bot Lifecycle
# ------------------------------------------------------------------------------
func _test_7_lobby_configuration_and_bot_lifecycle(scene: Node3D) -> void:
	print("[TEST 7] Verifying lobby configuration, bot fill, mode switching, and scoreboard...")
	
	# Mode switching
	scene.active_game_mode = scene.GameMode.URBAN_FFA
	assert(scene.active_game_mode == 0, "FFA mode mismatch")
	scene.active_game_mode = scene.GameMode.URBAN_TDM
	assert(scene.active_game_mode == 1, "TDM mode mismatch")
	scene.active_game_mode = scene.GameMode.GATE_RACE
	assert(scene.active_game_mode == 2, "Gate Race mode mismatch")
	
	# Bot fill clamping
	scene._setup_bots(4, scene.GameMode.URBAN_TDM)
	assert(scene.bot_instances.size() == 4, "Should spawn exactly 4 bots")
	assert(scene.players.size() == 4, "Players dict should contain all 4 bots")
	
	# Verify distinct slots and archetypes
	var slots := []
	for bid in scene.bot_instances:
		var p: Dictionary = scene.players[bid]
		assert(not slots.has(p.slot), "Bot slots must be distinct")
		slots.append(p.slot)
		assert(p.is_bot == true, "is_bot flag must be true")
		
	# Verify TDM team balancing
	var t1_count := 0
	var t2_count := 0
	for bid in scene.bot_instances:
		var team: int = scene.players[bid].team
		if team == 1: t1_count += 1
		elif team == 2: t2_count += 1
	assert(t1_count == 2 and t2_count == 2, "TDM teams must be evenly balanced")
	
	# Test Scoreboard aggregation
	var sb_data: Dictionary = scene.get_scoreboard_data()
	assert(sb_data.entries.size() == 4, "Scoreboard should list all 4 bots")
	assert(sb_data.has("team_1_score") and sb_data.has("team_2_score"), "Scoreboard must track team scores")
	
	# Clean bot removal
	scene._setup_bots(0, scene.GameMode.URBAN_FFA)
	assert(scene.bot_instances.is_empty(), "All bots should be cleanly removed")
	assert(scene.players.is_empty(), "Players dict should be empty after bot teardown")
	
	print("  -> TEST 7 PASSED: Lobby configuration, bot fill, mode switching, and scoreboard verified.")

# ------------------------------------------------------------------------------
# TEST 8: Headless Multi-Bot Dogfight Simulation Stability (120+ Frames)
# ------------------------------------------------------------------------------
func _test_8_headless_multibot_dogfight_simulation_stability(scene: Node3D) -> void:
	print("[TEST 8] Verifying headless multi-bot dogfight simulation stability (8 aircraft, 120+ frames)...")
	
	scene._host(7399, false)
	scene._spawn_server_player(1, 3) # Host as Interceptor
	scene._setup_bots(7, scene.GameMode.URBAN_FFA) # 7 AI bots = 8 total aircraft
	
	assert(scene.players.size() == 8, "Must simulate exactly 8 aircraft concurrently")
	
	# Run dogfight simulation for 120 physics frames (2.0s real physics at 60 Hz)
	for frame in range(120):
		await scene.get_tree().physics_frame
		
		# Validate data integrity across every aircraft
		for pid in scene.players:
			var p: Dictionary = scene.players[pid]
			var node: Node3D = p.node
			assert(is_instance_valid(node), "Plane node must remain valid")
			assert(node.global_position.is_finite(), "Aircraft position must never be NaN or INF")
			assert(p.velocity.is_finite(), "Aircraft velocity must never be NaN or INF")
			assert(node.global_basis.determinant() != 0.0, "Aircraft basis must not be degenerate")
			assert(p.hp >= 0.0, "Aircraft HP must remain non-negative")
			
	print("  -> TEST 8 PASSED: 8-aircraft dogfight simulation ran 120 frames with 0 crashes and 0 NaNs.")
