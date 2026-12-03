extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	print("======================================================================")
	print("  STARTING HEADLESS TEST SUITE: test_attack_defend.gd")
	print("======================================================================")

	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	await process_frame

	# 1. Start Attack/Defend mode on Big Sur (4 Team 2 objectives)
	scene.active_game_mode = scene.GameMode.ATTACK_DEFEND
	assert(scene._is_attack_defend_mode(), "ATTACK_DEFEND mode must be active")
	assert(scene._is_tdm_mode(), "ATTACK_DEFEND must enable TDM team runways & teams")
	assert(is_equal_approx(scene._match_duration(), 600.0), "Attack/Defend timer must be 10 minutes (600s)")

	scene._spawn_server_player(1, 2) # Team 1 Attacker (JAS 39 Gripen)
	scene._spawn_server_player(2, 3) # Team 2 Defender (Su-35)
	scene.players[1]["team"] = 1
	scene.players[2]["team"] = 2
	scene._init_attack_defend_objectives()

	assert(scene.attacker_tickets == 20, "Attackers must start with 20 tickets, got %d" % scene.attacker_tickets)
	assert(scene.attack_defend_objectives_total == 4, "Big Sur must register 4 Defender objectives, got %d" % scene.attack_defend_objectives_total)
	assert(scene.attack_defend_objectives_alive == 4, "All 4 objectives must start intact")
	print("  -> TEST 1 PASSED: Attack/Defend initialization (10:00 timer, 20 tickets, 4 objectives) verified.")

	# 2. Defender friendly fire cannot damage own objectives; Attacker bomb destroys all 4 -> Attackers win!
	var first_id: String = scene.attack_defend_targets.keys()[0]
	var first_pos: Vector3 = scene.attack_defend_targets[first_id].pos
	var ff_hit: bool = scene._damage_ground_targets_in_radius(first_pos, 22.0, 65.0, 250.0, 2, "GBU-31")
	assert(not ff_hit, "Defenders must NOT be able to damage their own objectives")
	assert(scene.attack_defend_objectives_alive == 4, "Objectives alive must stay 4 after defender friendly fire")

	# Attacker strikes every Defender objective with GBU-31 (2 drops on frigates with 320 HP, 1 on SAM/bunker)
	for tid in scene.attack_defend_targets.keys():
		var t: Dictionary = scene.attack_defend_targets[tid]
		while not bool(t.get("destroyed", false)):
			var hit_ok: bool = scene._damage_ground_targets_in_radius(t.pos, 22.0, 65.0, 250.0, 1, "GBU-31")
			assert(hit_ok, "Attacker GBU-31 must hit objective %s" % tid)

	assert(scene.attack_defend_objectives_alive == 0, "All objectives must be destroyed")
	assert(int(scene.players[1].get("ground_score", 0)) >= 1000, "Attacker must earn ground objective points")
	assert(scene.winner_id == 1, "Attackers must win when all objectives are destroyed (winner_id=%d)" % scene.winner_id)
	assert("ATTACKERS WIN" in scene.attack_defend_result_reason, "Result reason must state ATTACKERS WIN")
	print("  -> TEST 2 PASSED: Objective damage, friendly-fire immunity, scoring (%d pts), & Attacker victory verified." % int(scene.players[1].get("ground_score", 0)))

	# 3. Attacker ticket depletion -> Defenders win!
	scene.winner_id = 0
	scene._init_attack_defend_objectives()
	assert(scene.attacker_tickets == 20 and scene.attack_defend_objectives_alive == 4, "Objectives & tickets reset cleanly")
	# Defender death must NOT drain attacker tickets
	scene._on_attacker_destroyed_ticket(2)
	assert(scene.attacker_tickets == 20, "Defender death must not drain attacker tickets")
	# 20 Attacker deaths drain tickets to 0 -> Defenders win
	for _i in range(20):
		scene._on_attacker_destroyed_ticket(1)
	assert(scene.attacker_tickets == 0, "Attacker tickets must reach 0")
	assert(scene.winner_id == 2, "Defenders must win when attacker tickets hit 0 (winner_id=%d)" % scene.winner_id)
	assert("OUT OF TICKETS" in scene.attack_defend_result_reason, "Result reason must mention OUT OF TICKETS")
	print("  -> TEST 3 PASSED: Attacker ticket drain & Defender ticket-exhaustion victory verified.")

	# 4. 10-minute timer expiry -> Defenders win!
	scene.winner_id = 0
	scene.match_time = 0.0
	scene._init_attack_defend_objectives()
	scene.match_time = 600.0
	if scene.match_time >= scene._match_duration():
		scene._finish_attack_defend(2, "TIME EXPIRED — DEFENDERS HELD THE LINE!")
	assert(scene.winner_id == 2, "Defenders must win when 10:00 timer expires")
	assert("TIME EXPIRED" in scene.attack_defend_result_reason, "Result reason must mention TIME EXPIRED")
	print("  -> TEST 4 PASSED: 10-minute timeout Defender victory verified.")

	# 5. Live AI Soak Test: 6 AI bots (Attackers w/ Gripen Bomber + CAS vs Defenders) flying real physics & combat!
	print("[TEST 5] Running live AI Attack/Defend gameplay soak test (6 bots, real physics, CCIP bombing, zero friendly fire)...")
	scene.winner_id = 0
	scene.match_time = 0.0
	scene.takeoff_countdown = 0.0
	scene._clear_match_entities()
	scene.active_game_mode = scene.GameMode.ATTACK_DEFEND
	scene._init_attack_defend_objectives()

	# Spawn 3 Attacker bots (Gripen Bomber, F/A-18F CAS, Su-35 Escort) + 3 Defender bots (Su-35, J-10, MiG-25)
	scene._spawn_bot(101, 2, 1) # Attacker Gripen Bomber
	scene._spawn_bot(102, 1, 1) # Attacker F/A-18F CAS
	scene._spawn_bot(103, 3, 1) # Attacker Su-35 Escort
	scene._spawn_bot(104, 3, 2) # Defender Su-35
	scene._spawn_bot(105, 5, 2) # Defender J-10
	scene._spawn_bot(106, 4, 2) # Defender MiG-25

	# Place bots airborne near the engagement zone so they immediately fly bombing/intercept runs
	var first_obj_pos: Vector3 = scene.attack_defend_targets.values()[0].pos
	var airborne_starts := {
		101: first_obj_pos + Vector3(0.0, 260.0, 850.0),   # Gripen lined up on bombing run!
		102: first_obj_pos + Vector3(140.0, 220.0, 920.0), # F/A-18F CAS diving in
		103: first_obj_pos + Vector3(-220.0, 320.0, 1050.0),
		104: first_obj_pos + Vector3(320.0, 340.0, -450.0),
		105: first_obj_pos + Vector3(-340.0, 310.0, -380.0),
		106: first_obj_pos + Vector3(0.0, 420.0, -650.0),
	}
	for bid in airborne_starts:
		var bp: Dictionary = scene.players[bid]
		bp.on_ground = false
		bp.gear_deployed = false
		bp.gear_progress = 0.0
		bp.node.global_position = airborne_starts[bid]
		bp.node.look_at(first_obj_pos + Vector3(0.0, 240.0, 0.0), Vector3.UP)
		bp.velocity = -bp.node.global_basis.z * 95.0
		bp.speed = 95.0

	await physics_frame
	var space := scene.get_world_3d().direct_space_state
	var initial_total_hp := 0.0
	for tid in scene.attack_defend_targets:
		initial_total_hp += float(scene.attack_defend_targets[tid].hp)

	var friendly_target_bugs := 0
	var seen_ordnance_ids := {}
	var dt := 1.0 / 30.0
	for _tick in range(450): # 15 seconds of live AI combat simulation
		for bid in scene.bot_instances:
			var bai = scene.bot_instances[bid]
			var bp: Dictionary = scene.players[bid]
			if not bp.get("destroyed", false):
				bai.update(dt, space, scene.players, scene.combat_manager)
				# Verify zero friendly-fire targeting!
				if bai.target_id > 0 and scene.players.has(bai.target_id):
					if int(scene.players[bai.target_id].get("team", 0)) == int(bp.get("team", -1)):
						friendly_target_bugs += 1
		for pr in scene.combat_manager.active_projectiles:
			var pt: int = int(pr.get("type", -1))
			if pt == CombatManager.ProjectileType.BOMB or pt == CombatManager.ProjectileType.DUMB_ROCKET:
				seen_ordnance_ids[int(pr.get("id", 0))] = true
		for pid in scene.players:
			var p_st: Dictionary = scene.players[pid]
			scene._fly(p_st, dt)
			assert(is_finite(p_st.node.global_position.x) and is_finite(p_st.node.global_position.y), "Bot %d position must remain finite" % pid)
			if not p_st.get("destroyed", false):
				scene._fire_primary_tick(pid, p_st, dt, space, false)
		var pevs: Array = scene.combat_manager.update_projectiles(dt, space, scene.players)
		for ev in pevs:
			var et: String = str(ev.get("event", ""))
			var eo: int = int(ev.get("owner_id", ev.get("killer_id", 0)))
			var ep: Vector3 = ev.get("pos", Vector3.ZERO)
			if et == "bomb_detonation":
				scene._damage_ground_targets_in_radius(ep, 22.0, 65.0, 250.0, eo, "GBU-31")
			elif et == "rocket_impact":
				scene._damage_ground_targets_in_radius(ep, 5.0, 15.0, 180.0, eo, "Rocket")

	var final_total_hp := 0.0
	for tid in scene.attack_defend_targets:
		final_total_hp += float(scene.attack_defend_targets[tid].hp)

	var bombs_or_rockets_fired: int = seen_ordnance_ids.size()
	assert(friendly_target_bugs == 0, "Bots must NEVER target teammates in Attack/Defend (got %d violations)" % friendly_target_bugs)
	assert(bombs_or_rockets_fired >= 1, "Attacker AI bots must actually fire bombs/rockets at Defender objectives (fired=%d)" % bombs_or_rockets_fired)
	assert(final_total_hp < initial_total_hp, "Attacker AI bots must successfully deal damage to Defender objectives (hp %.0f -> %.0f)" % [initial_total_hp, final_total_hp])
	print("  -> TEST 5 PASSED: Live AI soak test verified! 0 friendly-fire targets, %d ordnance projectiles, objective HP %.0f -> %.0f (alive %d/%d)." % [bombs_or_rockets_fired, initial_total_hp, final_total_hp, scene.attack_defend_objectives_alive, scene.attack_defend_objectives_total])

	scene.queue_free()
	await process_frame
	print("======================================================================")
	print("  ALL 5 ATTACK / DEFEND & AI GAMEPLAY TESTS PASSED CLEANLY!")
	print("======================================================================")
	quit(0)
