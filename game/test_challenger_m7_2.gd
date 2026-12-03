extends SceneTree

# ==============================================================================
# ADVERSARIAL CHALLENGE TEST SUITE: test_challenger_m7_2.gd
# Milestone 7: Whisker Raycast AI Bots, Multi-Aircraft Dogfight Stability & Lobby
#
# Execution: .\godot.cmd --headless --path game -s res://test_challenger_m7_2.gd
# ==============================================================================

const BotAI = preload("res://bot_ai.gd")
const CombatManager = preload("res://combat.gd")

var total_assertions: int = 0

func _assert_true(condition: bool, message: String) -> void:
	total_assertions += 1
	if not condition:
		push_error("CHALLENGER FAILURE: %s" % message)
		assert(condition, message)

func _initialize() -> void:
	call_deferred("_run_adversarial_challenges")

func _run_adversarial_challenges() -> void:
	print("======================================================================")
	print("  STARTING EMPIRICAL ADVERSARIAL CHALLENGE SUITE: CHALLENGER M7-2")
	print("======================================================================")
	
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	
	# Run 4 rigorous challenge tests
	await _challenge_1_extended_multibot_dogfight_simulation(scene)
	await _challenge_2_combat_state_machine_cycle_stress(scene)
	await _challenge_3_lead_pursuit_mathematical_stress()
	await _challenge_4_lobby_mode_and_dynamic_bot_fill_stress(scene)
	
	print("======================================================================")
	print("  ALL ADVERSARIAL CHALLENGES PASSED! Total Assertions Verified: %d" % total_assertions)
	print("======================================================================")
	
	scene.queue_free()
	await process_frame
	quit(0)

# ==============================================================================
# CHALLENGE 1: Extended Multi-Bot Combat Simulation (8 Aircraft, 300 Physics Frames)
# ==============================================================================
func _challenge_1_extended_multibot_dogfight_simulation(scene: Node3D) -> void:
	print("\n[CHALLENGE 1] Extended Multi-Bot Dogfight Simulation (8 aircraft over 300 physics frames)...")
	
	# Host on dedicated test port
	scene._host(7410, false)
	scene._spawn_server_player(1, 3) # Host as Interceptor (Team 1)
	scene._setup_bots(7, scene.GameMode.URBAN_FFA) # 7 AI bots = 8 concurrent aircraft
	
	_assert_true(scene.players.size() == 8, "Must simulate exactly 8 aircraft concurrently")
	_assert_true(scene.bot_instances.size() == 7, "Must instantiate exactly 7 bot AI controllers")
	
	var frames_to_simulate := 300 # Exceeds 250+ requirement (~5.0s real physics at 60 Hz)
	var checks_performed := 0
	
	for frame in range(frames_to_simulate):
		await scene.get_tree().physics_frame
		
		# Validate data integrity for every concurrent aircraft
		for pid in scene.players:
			var p: Dictionary = scene.players[pid]
			var node: Node3D = p.get("node")
			_assert_true(is_instance_valid(node), "Frame %d: Aircraft %d Node3D must be valid" % [frame, pid])
			
			var pos: Vector3 = node.global_position
			var vel: Vector3 = p.get("velocity", Vector3.ZERO)
			var basis: Basis = node.global_basis
			var speed: float = float(p.get("speed", 0.0))
			var hp: float = float(p.get("hp", 0.0))
			var controls: Vector3 = p.get("controls", Vector3.ZERO)
			var throttle_target: float = float(p.get("throttle_target", 0.5))
			
			_assert_true(pos.is_finite(), "Frame %d: Aircraft %d position must be finite: %s" % [frame, pid, str(pos)])
			_assert_true(vel.is_finite(), "Frame %d: Aircraft %d velocity must be finite: %s" % [frame, pid, str(vel)])
			_assert_true(controls.is_finite(), "Frame %d: Aircraft %d controls must be finite" % [frame, pid])
			
			# Speed envelope check (speeds should be non-negative and not exploding towards infinity)
			_assert_true(speed >= 0.0 and speed <= 450.0, "Frame %d: Aircraft %d speed %f out of envelope" % [frame, pid, speed])
			
			# Basis determinant check (non-degenerate, non-zero, finite)
			var det: float = basis.determinant()
			_assert_true(not is_nan(det) and not is_inf(det), "Frame %d: Aircraft %d basis determinant is NaN/Inf" % [frame, pid])
			_assert_true(det > 0.01 and det < 2.0, "Frame %d: Aircraft %d basis determinant %f degenerate" % [frame, pid, det])
			
			# HP integrity
			_assert_true(not is_nan(hp) and not is_inf(hp) and hp >= 0.0, "Frame %d: Aircraft %d HP %f corrupted" % [frame, pid, hp])
			
			# Fix format string
			_assert_true(throttle_target >= 0.0 and throttle_target <= 1.0, "Frame %d: Aircraft %d Throttle %f out of bounds" % [frame, pid, throttle_target])
			
			checks_performed += 1
			
		# Check active projectiles if any spawned during dogfight
		if scene.combat_manager:
			for proj in scene.combat_manager.active_projectiles:
				var ppos: Vector3 = proj.get("pos", Vector3.ZERO)
				var pvel: Vector3 = proj.get("vel", Vector3.ZERO)
				_assert_true(ppos.is_finite(), "Frame %d: Projectile pos must be finite" % frame)
				_assert_true(pvel.is_finite(), "Frame %d: Projectile vel must be finite" % frame)
	
	print("  -> Passed 300 physics frames (%d aircraft-frame validations). Transforms finite, no NaN/Inf, zero crashes." % checks_performed)
	
	# Teardown multi-bot simulation
	scene._setup_bots(0, scene.GameMode.URBAN_FFA)
	_assert_true(scene.bot_instances.is_empty(), "All bots must be cleanly removed")
	if scene.multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		(scene.multiplayer.multiplayer_peer as ENetMultiplayerPeer).close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	await scene.get_tree().physics_frame

# ==============================================================================
# CHALLENGE 2: Combat State Machine Cycle Stress & Deadlock Verification (50 Cycles)
# ==============================================================================
func _challenge_2_combat_state_machine_cycle_stress(scene: Node3D) -> void:
	print("\n[CHALLENGE 2] Combat State Machine Cycle Stress (50 consecutive state cycles)...")
	
	var bot_ai := BotAI.new()
	bot_ai.setup(101, 3, 0, scene)
	
	var bot_node := Node3D.new()
	bot_node.position = Vector3(0, 380, 0)
	bot_node.basis = Basis.IDENTITY # Facing -Z
	scene.add_child(bot_node)
	
	var target_node := Node3D.new()
	target_node.position = Vector3(0, 380, -500) # 500m ahead
	target_node.basis = Basis.IDENTITY
	scene.add_child(target_node)
	
	var bot_state := {
		"node": bot_node, "speed": 180.0, "velocity": Vector3(0, 0, -180.0),
		"controls": Vector3.ZERO, "throttle": 0.7, "throttle_target": 0.7,
		"type": 3, "hp": 100.0, "max_hp": 100.0, "destroyed": false,
		"boost": 1.0, "boosting": false
	}
	
	var target_state := {
		"node": target_node, "speed": 180.0, "velocity": Vector3(0, 0, -180.0),
		"controls": Vector3.ZERO, "throttle": 0.7, "throttle_target": 0.7,
		"type": 1, "hp": 100.0, "max_hp": 100.0, "destroyed": false,
		"team": 1
	}
	
	var players_dict := {
		101: bot_state,
		1: target_state
	}
	
	var space := scene.get_world_3d().direct_space_state
	var completed_cycles := 0
	
	for cycle in range(50):
		# --- Phase A: Ensure Bot starts in LOITER ---
		bot_ai._enter_state(BotAI.State.LOITER)
		bot_ai.target_id = 0
		bot_ai.incoming_missile_id = 0
		_assert_true(bot_ai.current_state == BotAI.State.LOITER, "Cycle %d: Must be in LOITER" % cycle)
		
		# --- Phase B: Transition LOITER -> PURSUIT upon target discovery ---
		target_node.position = Vector3(0, 380, -500) # In detection range (500m)
		target_state["destroyed"] = false
		bot_ai.evaluate_state_machine(bot_state, players_dict, space, 0.05, BotAI.GameMode.URBAN_FFA)
		_assert_true(bot_ai.current_state == BotAI.State.PURSUIT, "Cycle %d: Expected transition to PURSUIT, got %d" % [cycle, bot_ai.current_state])
		_assert_true(bot_ai.target_id == 1, "Cycle %d: Target ID must be 1" % cycle)
		# Next tick in PURSUIT evaluates throttle and navigation
		bot_ai.evaluate_state_machine(bot_state, players_dict, space, 0.05, BotAI.GameMode.URBAN_FFA)
		_assert_true(bot_ai.commanded_throttle >= 0.9, "Cycle %d: Pursuit throttle must be high" % cycle)
		
		# --- Phase C: Transition PURSUIT -> ENGAGEMENT when closing in boresight ---
		target_node.position = Vector3(0, 380, -250) # Within 650m engagement range, 0 deg off boresight
		bot_ai.evaluate_state_machine(bot_state, players_dict, space, 0.05, BotAI.GameMode.URBAN_FFA)
		_assert_true(bot_ai.current_state == BotAI.State.ENGAGEMENT, "Cycle %d: Expected transition to ENGAGEMENT, got %d" % [cycle, bot_ai.current_state])
		
		# --- Phase D: Transition ENGAGEMENT -> DEFENSIVE_TRENCH_BREAK on missile threat ---
		bot_ai.incoming_missile_id = 888
		bot_ai.process_threat_warnings(bot_state, [{"id": 888}], 0.05)
		_assert_true(bot_ai.current_state == BotAI.State.DEFENSIVE_TRENCH_BREAK, "Cycle %d: Expected DEFENSIVE_TRENCH_BREAK, got %d" % [cycle, bot_ai.current_state])
		_assert_true(bot_ai.request_deploy_flares == true, "Cycle %d: Flare deployment requested" % cycle)
		_assert_true(bot_ai.target_altitude <= 100.0, "Cycle %d: Target altitude commanded dive" % cycle)
		
		# --- Phase E: Transition DEFENSIVE_TRENCH_BREAK -> LOITER upon evasion & timer ---
		bot_ai.incoming_missile_id = 0
		bot_state["hp"] = 40.0 # Below recovery ratio (50%) to force Loiter recovery
		# Advance state time past required occlusion time (0.5 + 0.3 = 0.8s)
		bot_ai.state_time = 0.90
		bot_ai.evaluate_state_machine(bot_state, players_dict, space, 0.05, BotAI.GameMode.URBAN_FFA)
		_assert_true(bot_ai.current_state == BotAI.State.LOITER, "Cycle %d: Expected transition back to LOITER, got %d" % [cycle, bot_ai.current_state])
		# Next tick in LOITER restores patrol altitude
		bot_ai.evaluate_state_machine(bot_state, players_dict, space, 0.05, BotAI.GameMode.URBAN_FFA)
		_assert_true(bot_ai.target_altitude >= 380.0, "Cycle %d: Altitude restored to skyline" % cycle)
		
		bot_state["hp"] = 100.0
		completed_cycles += 1
		
	# Adversarial edge cases: Target abruptly destroyed or removed from dictionary
	# 1. Target destroyed while in Pursuit
	bot_ai._enter_state(BotAI.State.PURSUIT)
	bot_ai.target_id = 1
	target_state["destroyed"] = true
	bot_ai.evaluate_state_machine(bot_state, players_dict, space, 0.05, BotAI.GameMode.URBAN_FFA)
	_assert_true(bot_ai.current_state == BotAI.State.LOITER, "Bot must drop to LOITER if target destroyed in Pursuit")
	_assert_true(bot_ai.target_id == 0, "Target ID must be cleared")
	
	# 2. Target erased from dictionary while in Engagement
	bot_ai._enter_state(BotAI.State.ENGAGEMENT)
	bot_ai.target_id = 999 # Missing target
	bot_ai.evaluate_state_machine(bot_state, players_dict, space, 0.05, BotAI.GameMode.URBAN_FFA)
	_assert_true(bot_ai.current_state == BotAI.State.LOITER, "Bot must drop to LOITER if target missing in Engagement")
	
	bot_node.queue_free()
	target_node.queue_free()
	print("  -> Passed 50 consecutive state cycles + edge recoveries. Clean transitions, zero deadlocks.")

# ==============================================================================
# CHALLENGE 3: Lead Pursuit Mathematical Stress (500 Randomized Cases + Edge Cases)
# ==============================================================================
func _challenge_3_lead_pursuit_mathematical_stress() -> void:
	print("\n[CHALLENGE 3] Lead Pursuit Mathematical Stress (500 randomized cases + edge cases)...")
	
	var rng := RandomNumberGenerator.new()
	rng.seed = 987654321
	
	var valid_quadratic_solutions := 0
	var shooter_pos := Vector3(100.0, 350.0, -200.0)
	
	for i in range(500):
		# Random distance: 10m to 1500m
		var dist := rng.randf_range(10.0, 1500.0)
		
		# Random direction on unit sphere
		var u := rng.randf()
		var v := rng.randf()
		var theta := u * TAU
		var phi := acos(2.0 * v - 1.0)
		var rel_dir := Vector3(
			sin(phi) * cos(theta),
			sin(phi) * sin(theta),
			cos(phi)
		).normalized()
		var target_pos := shooter_pos + rel_dir * dist
		
		# Random velocity: 10 m/s to 350 m/s in random direction
		var target_speed := rng.randf_range(10.0, 350.0)
		var vel_u := rng.randf()
		var vel_v := rng.randf()
		var vel_theta := vel_u * TAU
		var vel_phi := acos(2.0 * vel_v - 1.0)
		var target_vel := Vector3(
			sin(vel_phi) * cos(vel_theta),
			sin(vel_phi) * sin(vel_theta),
			cos(vel_phi)
		).normalized() * target_speed
		
		var proj_speed := rng.randf_range(800.0, 950.0) # Machine gun speed
		var gravity := 0.0 if (i % 2 == 0) else 9.8
		
		var res: Dictionary = BotAI.calculate_lead_intercept(shooter_pos, target_pos, target_vel, proj_speed, gravity)
		
		var aim_dir: Vector3 = res.get("aim_dir", Vector3.ZERO)
		var pred_pos: Vector3 = res.get("predicted_pos", Vector3.ZERO)
		var tof: float = float(res.get("time_to_hit", 0.0))
		var valid: bool = bool(res.get("valid", false))
		
		# Numerical finiteness assertions
		_assert_true(aim_dir.is_finite(), "Iteration %d: aim_dir must be finite: %s" % [i, str(aim_dir)])
		_assert_true(pred_pos.is_finite(), "Iteration %d: predicted_pos must be finite" % i)
		_assert_true(not is_nan(tof) and not is_inf(tof) and tof >= 0.0, "Iteration %d: time_to_hit %f must be finite and >= 0" % [i, tof])
		_assert_true(absf(aim_dir.length() - 1.0) < 1e-3, "Iteration %d: aim_dir must be unit vector" % i)
		
		if valid:
			valid_quadratic_solutions += 1
			if gravity == 0.0:
				# Exact analytical quadratic root verification for bullet lead intercept:
				var expected_target_pos: Vector3 = target_pos + target_vel * tof
				var bullet_flight_pos: Vector3 = shooter_pos + aim_dir * (proj_speed * tof)
				var error_dist := bullet_flight_pos.distance_to(expected_target_pos)
				_assert_true(error_dist < 0.05, "Iteration %d: Intercept error too high: %f m" % [i, error_dist])
			else:
				# Ballistic gravity elevation verification:
				# predicted_pos has 0.5 * gravity * tof^2 vertical compensation
				var expected_elevated_y: float = target_pos.y + target_vel.y * tof + 0.5 * gravity * tof * tof
				_assert_true(absf(pred_pos.y - expected_elevated_y) < 0.01, "Iteration %d: Gravity compensation Y error" % i)
				# aim_dir points directly at predicted_pos
				var dir_to_pred := (pred_pos - shooter_pos).normalized()
				_assert_true(aim_dir.dot(dir_to_pred) > 0.9999, "Iteration %d: aim_dir does not point at elevated lead position" % i)
			
	_assert_true(valid_quadratic_solutions == 500, "All 500 sub-bullet speed cases must yield valid quadratic roots")
	
	# Extreme Edge Case 1: Target at zero distance
	var zero_dist_res := BotAI.calculate_lead_intercept(shooter_pos, shooter_pos, Vector3(50, 0, 0), 900.0)
	_assert_true(zero_dist_res.aim_dir.is_finite(), "Zero distance must produce finite aim_dir")
	_assert_true(zero_dist_res.time_to_hit == 0.0, "Zero distance must yield 0 time_to_hit")
	
	# Extreme Edge Case 2: Zero projectile speed
	var zero_spd_res := BotAI.calculate_lead_intercept(shooter_pos, shooter_pos + Vector3(0, 0, -100), Vector3(50, 0, 0), 0.0)
	_assert_true(zero_spd_res.aim_dir.is_finite(), "Zero projectile speed must produce finite aim_dir")
	_assert_true(zero_spd_res.valid == false, "Zero projectile speed must not be valid")
	
	# Extreme Edge Case 3: Target speed equal to bullet speed (A == 0 degenerate quadratic)
	var equal_spd_res := BotAI.calculate_lead_intercept(shooter_pos, shooter_pos + Vector3(0, 0, -100), Vector3(0, 0, 900.0), 900.0)
	_assert_true(equal_spd_res.aim_dir.is_finite(), "A=0 degenerate case must produce finite aim_dir")
	_assert_true(not is_nan(equal_spd_res.time_to_hit), "A=0 must not produce NaN time")
	
	# Extreme Edge Case 4: Target faster than bullet flying away (discriminant < 0)
	var fast_target_res := BotAI.calculate_lead_intercept(shooter_pos, shooter_pos + Vector3(0, 0, -500), Vector3(0, 0, -1200.0), 800.0)
	_assert_true(fast_target_res.aim_dir.is_finite(), "Escaping target must produce finite aim_dir")
	_assert_true(fast_target_res.valid == false, "Escaping target must gracefully flag valid=false")
	
	print("  -> Passed 500 random mathematical cases + 4 edge cases. 100%% finite, exact quadratic root accuracy.")

# ==============================================================================
# CHALLENGE 4: Lobby Mode Transitions & Dynamic Bot Fill Scaling Stress
# ==============================================================================
func _challenge_4_lobby_mode_and_dynamic_bot_fill_stress(scene: Node3D) -> void:
	print("\n[CHALLENGE 4] Lobby Mode Transitions & Dynamic Bot Fill Scaling...")
	
	# Sequence of modes to stress-test
	var mode_sequence: Array[int] = [
		scene.GameMode.URBAN_FFA,
		scene.GameMode.URBAN_TDM,
		scene.GameMode.GATE_RACE,
		scene.GameMode.URBAN_FFA,
		scene.GameMode.URBAN_TDM,
		scene.GameMode.GATE_RACE,
		scene.GameMode.URBAN_TDM
	]
	
	for m in mode_sequence:
		scene.active_game_mode = m
		_assert_true(scene.active_game_mode == m, "GameMode transition failed for mode %d" % m)
		if scene.mode_select:
			scene.mode_select.selected = m
			scene.mode_select.item_selected.emit(m)
			_assert_true(scene.active_game_mode == m, "OptionButton item_selected mismatch for mode %d" % m)
			
	# Dynamic Bot Fill scaling pattern: 0 -> 7 -> 3 -> 0 -> 7 -> 1 -> 5 -> 2 -> 6 -> 0 -> 7
	var scale_pattern: Array[int] = [0, 7, 3, 0, 7, 1, 5, 2, 6, 0, 7]
	
	# Spawn host player (ID 1, slot 0, Team 1)
	if not scene.players.has(1):
		scene._spawn_server_player(1, 3)
	scene.players[1]["team"] = 1
	
	for target_count in scale_pattern:
		scene.active_game_mode = scene.GameMode.URBAN_TDM
		scene._setup_bots(target_count, scene.GameMode.URBAN_TDM)
		await scene.get_tree().process_frame
		
		# 1. Bot count assertions
		_assert_true(scene.bot_instances.size() == target_count, "Bot instances count should be %d, got %d" % [target_count, scene.bot_instances.size()])
		_assert_true(scene.players.size() == target_count + 1, "Players dict should contain host + %d bots, got %d" % [target_count, scene.players.size()])
		
		# 2. Slot uniqueness and collision check
		var seen_slots: Array[int] = []
		for pid in scene.players:
			var slot: int = int(scene.players[pid].get("slot", -1))
			_assert_true(slot >= 0 and slot < scene.MAX_PLAYERS, "Slot %d out of bounds [0, %d)" % [slot, scene.MAX_PLAYERS])
			_assert_true(not seen_slots.has(slot), "Slot collision detected! Slot %d already allocated to another player" % slot)
			seen_slots.append(slot)
			
		# 3. TDM Team Balance check
		if target_count > 0:
			var t1_count := 0
			var t2_count := 0
			for pid in scene.players:
				var team: int = int(scene.players[pid].get("team", 0))
				if team == 1:
					t1_count += 1
				elif team == 2:
					t2_count += 1
			var total_tdm := t1_count + t2_count
			_assert_true(total_tdm == scene.players.size(), "All players must be on Team 1 or Team 2 in TDM")
			_assert_true(abs(t1_count - t2_count) <= 1, "TDM Team mismatch too large: T1=%d, T2=%d (target bots=%d)" % [t1_count, t2_count, target_count])
			
		# 4. Check for orphaned Racer Node3D instances in scene tree
		var active_player_nodes := 0
		for pid in scene.players:
			var pnode: Node3D = scene.players[pid].get("node")
			_assert_true(is_instance_valid(pnode), "Player %d node must be valid instance" % pid)
			_assert_true(pnode.is_inside_tree(), "Player %d node must be attached to scene tree" % pid)
			_assert_true(pnode.get_parent() == scene, "Player %d node must be direct child of scene" % pid)
			active_player_nodes += 1
		_assert_true(active_player_nodes == target_count + 1, "Active player nodes count %d must match expected %d" % [active_player_nodes, target_count + 1])
		
		# 5. Scoreboard verification
		var sb: Dictionary = scene.get_scoreboard_data()
		_assert_true(sb.has("entries"), "Scoreboard must contain entries array")
		_assert_true(sb.entries.size() == target_count + 1, "Scoreboard entries (%d) must match player count (%d)" % [sb.entries.size(), target_count + 1])
		_assert_true(sb.has("team_1_score") and sb.has("team_2_score"), "Scoreboard must track team scores in TDM")
		
	# Final teardown to 0 bots
	scene._setup_bots(0, scene.GameMode.URBAN_FFA)
	await scene.get_tree().process_frame
	_assert_true(scene.bot_instances.is_empty(), "Final bot teardown should result in empty bot_instances")
	_assert_true(scene.players.size() == 1, "Final bot teardown should leave only host player")
	
	print("  -> Passed all dynamic scaling transitions (0->7->3->0->7->1->5->2->6->0->7). Zero slot collisions, exact team balances, 0 orphaned nodes.")
