extends SceneTree

const CombatScript = preload("res://combat.gd")

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("\n======================================================================")
	print("  STARTING HEADLESS TEST SUITE: test_match_leaderboard.gd")
	print("======================================================================")
	
	test_assists_and_combat_kills()
	test_crash_destruction_assists()
	test_suicide_crash()
	
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	
	test_leaderboard_data_and_sorting(main)
	test_15_minute_timer_and_win_condition(main)
	test_kill_feed_ui(main)
	
	main.queue_free()
	await process_frame
	
	print("======================================================================")
	print("  ALL MATCH LEADERBOARD & KILL FEED TESTS PASSED SUCCESSFULLY!")
	print("======================================================================\n")
	quit(0)

func test_assists_and_combat_kills() -> void:
	print("[TEST 1] Verifying combat damage, kills, and assists tracking...")
	var combat = CombatScript.new()
	combat.register_player(1, 0)
	combat.register_player(2, 0)
	combat.register_player(3, 0)
	
	var players = {
		1: {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0, "destroyed": false},
		2: {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0, "destroyed": false},
		3: {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0, "destroyed": false},
	}
	
	# Player 2 deals 30 damage to Player 3
	var res1 = combat.apply_damage(3, 30.0, players, 2)
	assert(not res1.killed, "Target should not be killed yet.")
	assert(combat.combat_states[3].recent_damagers.has(2), "Player 2 should be in recent_damagers.")
	
	# Player 1 deals 80 damage to Player 3 (killing them: 100 - 30 - 80 <= 0)
	var res2 = combat.apply_damage(3, 80.0, players, 1)
	assert(res2.killed, "Target 3 should be killed.")
	assert(res2.killer_id == 1, "Player 1 should be credited with the kill.")
	assert(res2.assist_ids.has(2), "Player 2 should be awarded an assist.")
	
	assert(combat.combat_states[1].kills == 1, "Player 1 kills must be 1.")
	assert(combat.combat_states[1].assists == 0, "Player 1 assists must be 0.")
	assert(combat.combat_states[2].kills == 0, "Player 2 kills must be 0.")
	assert(combat.combat_states[2].assists == 1, "Player 2 assists must be 1.")
	assert(combat.combat_states[3].deaths == 1, "Player 3 deaths must be 1.")
	assert(combat.combat_states[3].recent_damagers.is_empty(), "Recent damagers must be cleared after explosion.")
	print("  -> TEST 1 PASSED: Combat kills and assists accurately attributed.")

func test_crash_destruction_assists() -> void:
	print("[TEST 2] Verifying mesh/terrain crash with prior damage awards kill & assists...")
	var combat = CombatScript.new()
	combat.register_player(10, 0)
	combat.register_player(20, 0)
	combat.register_player(30, 0)
	
	var players = {
		10: {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0, "destroyed": false},
		20: {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0, "destroyed": false},
		30: {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0, "destroyed": false},
	}
	
	# Player 10 deals 20 damage, Player 20 deals 50 damage to Player 30
	combat.apply_damage(30, 20.0, players, 10)
	combat.apply_damage(30, 50.0, players, 20)
	assert(players[30].hp == 30.0, "Player 30 should have 30 HP remaining.")
	
	# Player 30 now crashes into a building or terrain
	var crash_res = combat.handle_crash_destruction(30)
	# Player 20 dealt highest damage (50), so Player 20 gets the kill; Player 10 gets assist
	assert(crash_res.killer_id == 20, "Primary damager (Player 20) must get the kill on forced crash.")
	assert(crash_res.assist_ids.has(10), "Secondary damager (Player 10) must get an assist on forced crash.")
	assert(combat.combat_states[20].kills == 1, "Player 20 kills must be 1.")
	assert(combat.combat_states[10].assists == 1, "Player 10 assists must be 1.")
	assert(combat.combat_states[30].deaths == 1, "Player 30 deaths must be 1.")
	print("  -> TEST 2 PASSED: Forced mesh/terrain crashes award kill to top damager and assists to contributors.")

func test_suicide_crash() -> void:
	print("[TEST 3] Verifying unassisted crash results in 0 killer and increments deaths...")
	var combat = CombatScript.new()
	combat.register_player(40, 0)
	
	var crash_res = combat.handle_crash_destruction(40)
	assert(crash_res.killer_id == 0, "Unassisted crash must have killer_id 0.")
	assert(crash_res.assist_ids.is_empty(), "Unassisted crash must have no assists.")
	assert(combat.combat_states[40].deaths == 1, "Player 40 deaths must be 1.")
	print("  -> TEST 3 PASSED: Unassisted crashes cleanly recorded as suicide.")

func test_leaderboard_data_and_sorting(main: Node3D) -> void:
	print("[TEST 4] Verifying leaderboard data generation, score formula, and sorting...")
	main.active_game_mode = 0 # URBAN_FFA
	
	# Inject mock players
	main.players = {
		1: {"id": 1, "type": 0, "team": 0, "time": 100.0, "is_bot": false},
		2: {"id": 2, "type": 1, "team": 0, "time": 100.0, "is_bot": false},
		3: {"id": 3, "type": 2, "team": 0, "time": 100.0, "is_bot": false},
	}
	main.combat_manager.register_player(1, 0)
	main.combat_manager.register_player(2, 1)
	main.combat_manager.register_player(3, 2)
	
	# Player 1: 3 kills, 0 assists, 1 death -> Score: 300
	main.combat_manager.combat_states[1].kills = 3
	main.combat_manager.combat_states[1].assists = 0
	main.combat_manager.combat_states[1].deaths = 1
	
	# Player 2: 3 kills, 2 assists, 2 deaths -> Score: 400 (should rank above Player 1 due to assists)
	main.combat_manager.combat_states[2].kills = 3
	main.combat_manager.combat_states[2].assists = 2
	main.combat_manager.combat_states[2].deaths = 2
	
	# Player 3: 5 kills, 1 assist, 0 deaths -> Score: 550 (should rank #1)
	main.combat_manager.combat_states[3].kills = 5
	main.combat_manager.combat_states[3].assists = 1
	main.combat_manager.combat_states[3].deaths = 0
	
	var data = main.get_scoreboard_data()
	assert(data.entries.size() == 3, "Must have 3 scoreboard entries.")
	assert(data.entries[0].id == 3, "Player 3 must be rank 1 (5 kills).")
	assert(data.entries[0].score == 550, "Player 3 score must be 5*100 + 1*50 = 550.")
	assert(data.entries[1].id == 2, "Player 2 must be rank 2 (3 kills, 2 assists).")
	assert(data.entries[1].score == 400, "Player 2 score must be 3*100 + 2*50 = 400.")
	assert(data.entries[2].id == 1, "Player 1 must be rank 3 (3 kills, 0 assists).")
	assert(data.entries[2].score == 300, "Player 1 score must be 3*100 + 0*50 = 300.")
	
	main.scoreboard_panel.visible = true
	main._update_scoreboard_display()
	assert(main.scoreboard_label.text.contains("RANK"), "Scoreboard label must contain header.")
	assert(main.scoreboard_label.text.contains("SCORE"), "Scoreboard label must contain SCORE column.")
	print("  -> TEST 4 PASSED: Leaderboard scoring (kills*100 + assists*50) and ranking verified.")

func test_15_minute_timer_and_win_condition(main: Node3D) -> void:
	print("[TEST 5] Verifying 15-minute match timer (900.0s) and kill-based winner selection...")
	main.active_game_mode = 0 # URBAN_FFA
	assert(main.MATCH_DURATION == 900.0, "MATCH_DURATION constant must equal 900.0 seconds (15 minutes).")
	
	main.players = {
		1: {"id": 1, "type": 0, "team": 0, "time": 0.0, "is_bot": false},
		2: {"id": 2, "type": 1, "team": 0, "time": 0.0, "is_bot": false},
	}
	main.combat_manager.register_player(1, 0)
	main.combat_manager.register_player(2, 1)
	main.combat_manager.combat_states[1].kills = 7
	main.combat_manager.combat_states[2].kills = 4
	
	main.winner_id = 0
	assert(main.winner_id == 0, "Initial winner_id must be 0.")
	
	# Simulate 15 minutes elapsed
	main.match_time = 900.0
	main._finish_match_by_kills()
	
	assert(main.winner_id == 1, "Player 1 (7 kills) must be declared the match winner.")
	assert(main.scoreboard_visible == true, "Scoreboard must be automatically made visible when match concludes.")
	assert(main.scoreboard_panel.visible == true, "Scoreboard panel must be shown.")
	
	var data = main.get_scoreboard_data()
	assert(data.winner_id == 1, "Scoreboard data must reflect winner_id = 1.")
	main._update_scoreboard_display()
	assert(main.scoreboard_label.text.contains("MATCH FINISHED — WINNER: PLAYER 1"), "Scoreboard must display victory banner.")
	print("  -> TEST 5 PASSED: 15-minute timer triggers win condition and crowns top fragger.")

func test_kill_feed_ui(main: Node3D) -> void:
	print("[TEST 6] Verifying kill feed container, formatting, and max row capacity...")
	assert(main.kill_feed_container != null, "Kill feed container must be instantiated.")
	
	# Add 8 kill feed rows
	for i in range(8):
		main._local_add_kill_feed(1, 2, "Guns", [3] if i % 2 == 0 else [])
	
	# Check capacity capped at 6
	assert(main.kill_feed_container.get_child_count() == 6, "Kill feed rows must be capped at 6.")
	
	# Test suicide formatting
	main._local_add_kill_feed(0, 2, "Crash", [])
	var latest_row = main.kill_feed_container.get_child(main.kill_feed_container.get_child_count() - 1)
	var hbox = latest_row.get_child(0)
	var labels: Array[String] = []
	for child in hbox.get_children():
		if child is Label:
			labels.append(child.text)
	assert(labels.has("[ CRASHED ]"), "Crash kill feed entry must display [ CRASHED ] badge.")
	print("  -> TEST 6 PASSED: Kill feed UI properly formats rows and caps at max rows.")
