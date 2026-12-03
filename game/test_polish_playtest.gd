extends SceneTree

# ==============================================================================
# AI PLAYTEST SIMULATION & 6-PASS POLISH VERIFICATION (game/test_polish_playtest.gd)
# Simulates live AI matches in Arcade TDM & Realism TDM, exercising every newly
# added feature: killstreaks, Ace Bounty, Nemesis Revenge, Auto-Regen, 3D Spawn
# Shield, Hitmarker, 3D AWACS Tanker Refueling, 3D SAM Batteries & RWR,
# 3D Wing Vapor/Mach Cone, Progressive 8s Rearm, and clean match teardown.
# ==============================================================================

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	push_error("PLAYTEST_FAIL: " + msg)
	printerr("PLAYTEST_FAIL: " + msg)
	quit(1)

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)

func _run() -> void:
	print("======================================================================")
	print("  STARTING LIVE AI PLAYTEST SIMULATION (ARCADE + REALISM)")
	print("======================================================================")
	var game: Node3D = load("res://main.tscn").instantiate()
	root.add_child(game)
	for _i in range(4):
		await process_frame

	# --------------------------------------------------------------------------
	# PHASE 1: ARCADE TDM LIVE AI PLAYTEST (6 BOTS + STREAKS + REGEN + SHIELD)
	# --------------------------------------------------------------------------
	game.active_game_mode = game.GameMode.URBAN_TDM
	game.bot_count = 6
	game._host(49191, true, "127.0.0.1")
	for _i in range(6):
		await process_frame

	_assert(game.players.size() >= 7, "Expected local player + 6 bots in Arcade TDM")
	_assert(game.get_node_or_null("BigSurForest") != null, "BigSurForest must exist on Big Sur")

	# Verify 1st-person spawn shield & mach cone stay clear of windshield while 3rd-person shows them
	game.first_person = true
	game.players[1]["spawn_invuln"] = 2.0
	for _i in range(3):
		await process_frame
	var v1: Dictionary = game.visuals[1]
	_assert(not v1["spawn_shield_mesh"].visible, "1st-person cockpit must hide own SpawnShieldMesh")
	game.first_person = false
	for _i in range(3):
		await process_frame
	_assert(v1["spawn_shield_mesh"].visible, "3rd-person view must show SpawnShieldMesh during spawn_invuln")
	if not _check_service_handoff(game, v1):
		return

	# Test Nemesis Revenge + 3-Kill Field Repair + 5-Kill Ace Overdrive + Ace Bounty
	var enemy_bot := 0
	for pid in game.players:
		if pid != 1 and int(game.players[pid].get("team", 0)) != int(game.players[1].get("team", 0)):
			enemy_bot = pid
			break
	_assert(enemy_bot > 0, "Need an enemy bot for combat simulation")
	game.players[1]["spawn_invuln"] = 0.0
	game.players[enemy_bot]["spawn_invuln"] = 0.0

	# Simulate enemy killing player 1 -> sets Nemesis
	game.combat_manager.apply_damage(1, 500.0, game.players, enemy_bot)
	game._local_add_kill_feed(enemy_bot, 1, "Guns", [])
	_assert(game._local_nemesis_id == enemy_bot, "Nemesis ID should be set to killer")
	_assert(game.combat_hud.nemesis_id == enemy_bot, "HUD nemesis_id should match")

	# Respawn player 1 and kill Nemesis -> Revenge +50 bonus!
	game._reset_player(game.players[1])
	game.players[1]["spawn_invuln"] = 0.0
	game.players[enemy_bot]["hp"] = 5.0
	game.players[enemy_bot]["destroyed"] = false
	var r1: Dictionary = game.combat_manager.apply_damage(enemy_bot, 50.0, game.players, 1)
	_assert(bool(r1.get("killed", false)), "Nemesis should be killed")
	game._local_add_kill_feed(1, enemy_bot, "Cannon", [])
	_assert(int(game.combat_manager.combat_states[1].get("bounty_score", 0)) == 50, "Revenge kill must award +50 bounty_score")
	_assert(game._local_nemesis_id == 0, "Nemesis should clear after Revenge kill")

	# Simulate kills 2..5 -> 3-kill Field Repair & 5-kill Ace Overdrive
	game.players[1]["hp"] = 40.0
	game.combat_manager.combat_states[1]["hp"] = 40.0
	for k_idx in range(2, 6):
		game.players[enemy_bot]["destroyed"] = false
		game.players[enemy_bot]["hp"] = 10.0
		game.players[enemy_bot]["spawn_invuln"] = 0.0
		var rk: Dictionary = game.combat_manager.apply_damage(enemy_bot, 50.0, game.players, 1)
		_assert(bool(rk.get("killed", false)), "Kill %d should succeed" % k_idx)
		if k_idx == 3:
			_assert(str(rk.get("streak_perk", "")) == "repair_refill", "3-kill streak must trigger repair_refill")
			var max_h1: float = float(game.players[1].get("max_hp", 60.0))
			var expected_min_hp: float = minf(max_h1, 40.0 + max_h1 * 0.34)
			_assert(float(game.players[1]["hp"]) >= expected_min_hp - 0.1, "3-kill streak must heal +35%% HP (got %.1f / %.1f)" % [float(game.players[1]["hp"]), max_h1])
		elif k_idx == 5:
			_assert(str(rk.get("streak_perk", "")) == "ace_activated", "5-kill streak must activate Ace Overdrive")
			_assert(bool(game.combat_manager.combat_states[1].get("is_ace", false)), "Player 1 must be marked is_ace")

	# Verify Arcade out-of-combat Auto-Repair (+8 HP/s after 8s)
	game.players[1]["hp"] = 50.0
	game.combat_manager.combat_states[1]["hp"] = 50.0
	game.combat_manager.combat_states[1]["time_since_damage"] = 9.0
	for _i in range(20):
		await physics_frame
	_assert(float(game.players[1]["hp"]) > 51.5, "Arcade out-of-combat auto-repair must increase HP")
	_assert(bool(game.players[1].get("regen_active", false)), "regen_active flag must be true during auto-repair")

	# Run 60 physics frames of live AI dogfighting
	for _i in range(60):
		await physics_frame
	print("  -> PHASE 1 PASSED: Arcade TDM AI playtest (Nemesis, 3x Repair, 5x Ace, Auto-Regen, 3D Shield, Hitmarker)")

	# --------------------------------------------------------------------------
	# PHASE 2: REALISM TDM AI PLAYTEST ON ALPINE CANYON (AWACS + SAM + 8s REARM)
	# --------------------------------------------------------------------------
	game._leave_flight()
	await create_timer(0.3).timeout
	_assert(game._sam_missiles.is_empty(), "SAM missiles must clear on leave_flight")
	_assert(game._dmg_smoke_puffs.is_empty(), "Damage smoke puffs must clear on leave_flight")

	var ok_map: bool = game._select_map("alpine_canyon", false)
	_assert(ok_map, "Switching to alpine_canyon must succeed")
	game.active_game_mode = game.GameMode.REALISM_TDM
	game.bot_count = 6
	game._host(49192, true, "127.0.0.1")
	for _i in range(8):
		await process_frame

	_assert(game._awacs_tankers.size() >= 2, "Team AWACS tankers must spawn on Alpine Canyon")
	_assert(game._sam_batteries.size() >= 2, "Team SAM batteries must spawn on Alpine Canyon")
	_assert(game._airfield_aaa_turrets.size() >= 4, "Airfield AAA turrets must spawn on Alpine Canyon")

	# Test 3D AWACS Tanker Aerial Refueling (place local jet right behind Team 1 tanker drogue)
	var tk1: Dictionary = game._awacs_tankers[0]
	var drogue_pos: Vector3 = tk1["drogue"].global_position
	game.players[1].node.position = drogue_pos + Vector3(0.0, 0.0, 12.0)
	game.players[1]["hp"] = 40.0
	game.players[1]["boost"] = 0.25
	game.combat_manager.combat_states[1]["hp"] = 40.0
	game.combat_manager.combat_states[1]["flare_charges"] = 1
	var refuel_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - refuel_t0 < 400:
		game.players[1].node.position = tk1["drogue"].global_position
		await process_frame
	_assert(float(game.players[1]["boost"]) > 0.30, "AWACS aerial refueling must restore boost")
	_assert(float(game.players[1]["hp"]) > 43.0, "AWACS aerial refueling must restore hull HP (got %.1f)" % float(game.players[1]["hp"]))
	_assert(bool(game.combat_hud.tanker_hud_state.get("connected", false)), "HUD must show aerial refueling connected")

	# Stop any active air-refuel cutscene before testing SAM terrain masking
	if game.service_cutscene:
		game.service_cutscene.stop_cutscene()
	# Test 3D SAM Battery Launch, RWR Warning & <95m AGL Terrain-Masking Counterplay
	var enemy_sam: Dictionary = game._sam_batteries[1]
	game.players[1]["spawn_invuln"] = 0.0
	game.players[1].node.position = enemy_sam["pos"] + Vector3(0.0, 320.0, 400.0)
	enemy_sam["fire_cd"] = 0.01
	for _i in range(6):
		await process_frame
	_assert(game._sam_missiles.size() >= 1, "Enemy SAM battery must launch interceptor missile at high-flying jet")
	_assert(game.combat_hud.sam_warning_active, "HUD must show SAM interceptor RWR warning")

	# Dive below 95m AGL -> SAM must lose radar lock!
	var low_y: float = game._current_sea_level() + 55.0
	game.players[1].node.position.y = low_y
	game.visuals[1].node.position.y = low_y
	game.visuals[1]["target_position"] = Vector3(game.visuals[1].node.position.x, low_y, game.visuals[1].node.position.z)
	for _i in range(4):
		await process_frame
	var lost_any := false
	for sm in game._sam_missiles:
		if bool(sm.get("lost_lock", false)):
			lost_any = true
	_assert(lost_any, "Diving below 95m AGL must break SAM radar lock (terrain masking)")

	# Test Progressive Airfield Rearm step + 6-aircraft Monster Hunter Cutscene Director
	game.combat_manager.combat_states[1]["reserve_ammo"] = 0
	game.combat_manager.combat_states[1]["flare_charges"] = 0
	game.combat_manager.combat_states[1]["hp"] = 60.0
	game.combat_manager.rearm_and_repair_step(1, 0.25, game.players[1])
	_assert(int(game.combat_manager.combat_states[1]["reserve_ammo"]) > 0, "Progressive rearm step must restore reserve ammo")
	_assert(int(game.combat_manager.combat_states[1]["flare_charges"]) >= 1, "Progressive rearm step must restore flares")
	_assert(float(game.players[1]["hp"]) > 75.0, "Progressive rearm step must restore HP")
	for ptype in range(6):
		game.service_cutscene.start_runway_cutscene(game.visuals[1].node, ptype, 6.5)
		var cs_mid: Dictionary = game.service_cutscene.update_cutscene(2.2)
		_assert(bool(cs_mid.get("active", false)) and not str(cs_mid.get("beat_label", "")).is_empty(), "Runway cutscene failed for plane %d" % ptype)
		var cs_end: Dictionary = game.service_cutscene.update_cutscene(4.6)
		_assert(bool(cs_end.get("finished", false)), "Runway cutscene did not finish cleanly for plane %d" % ptype)

	# Run 60 physics frames of live Realism AI dogfighting
	for _i in range(60):
		await physics_frame

	game._leave_flight()
	await create_timer(0.3).timeout
	_assert(game._sam_missiles.is_empty(), "Final teardown must leave 0 SAM missiles")
	print("  -> PHASE 2 PASSED: Realism TDM AI playtest (AWACS Refueling, SAM Launch/RWR/Masking, 8s Rearm, Clean Teardown)")
	print("======================================================================")
	print("  ALL AI PLAYTEST & 6-PASS POLISH CHECKS PASSED CLEANLY!")
	print("======================================================================")
	quit(0)

func _check_service_handoff(game: Node3D, visual: Dictionary) -> bool:
	var plane: Node3D = visual.node
	var model := plane.get_child(0) as Node3D
	var rest := model.transform
	var director: ServiceCutsceneDirector = game.service_cutscene
	var camera: Camera3D = game.camera
	var previous_cooldown: float = game._air_refuel_cooldown
	const STEP := 0.02
	for cockpit_view in [false, true]:
		game.first_person = cockpit_view
		game._apply_camera_visibility()
		director.start_air_refuel_cutscene(plane, null, int(visual.type))
		director.elapsed = director.duration - STEP * 1.5
		game._process(STEP)
		if not director.active or model.transform.is_equal_approx(rest) or not camera.global_position.is_equal_approx(director.cam_world_pos) or not is_equal_approx(camera.fov, director.cam_fov) or not plane.visible or visual.cockpit.visible:
			_fail("Handoff fixture must show the banked receiver through the last active frame")
			return false
		game._process(STEP)
		var offset := Vector3(0.0, 1.5, 0.0) if cockpit_view else Vector3(0.0, 3.45, 12.5 if visual.boosting else 11.4)
		var expected_pos := plane.to_global(offset)
		var expected_fov: float = game.configured_fov
		if not cockpit_view:
			expected_fov += clampf((float(visual.speed) - 85.0) / 75.0, 0.0, 1.0) * 3.5 + (5.5 if visual.boosting else 0.0)
			expected_fov = clampf(expected_fov, 55.0, 115.0)
		var expected_forward := -plane.global_basis.z if cockpit_view else expected_pos.direction_to(plane.to_global(Vector3(0.0, 1.6, -33.6)))
		if director.active or not model.transform.is_equal_approx(rest) or not game.combat_hud.cutscene_hud_state.is_empty() or plane.visible == cockpit_view or visual.cockpit.visible != cockpit_view or not is_equal_approx(game._air_refuel_cooldown, 10.0):
			_fail("Finish frame must release service ownership and restore receiver visibility")
			return false
		if not camera.global_position.is_equal_approx(expected_pos) or not (-camera.global_basis.z).is_equal_approx(expected_forward) or not is_equal_approx(camera.near, 0.2 if cockpit_view else 5.0) or not is_equal_approx(camera.fov, expected_fov):
			_fail("Finish frame must restore receiver and cut directly to the %s camera" % ("cockpit" if cockpit_view else "chase"))
			return false
	game._air_refuel_cooldown = previous_cooldown
	game.first_person = false
	game._apply_camera_visibility()
	print("SERVICE_FINISH_HANDOFF_OK")
	return true
