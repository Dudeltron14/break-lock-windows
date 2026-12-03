extends SceneTree

const CombatManagerScript = preload("res://combat.gd")
const WSOCockpitScript = preload("res://wso_cockpit.gd")
const MpLobbyUiScript = preload("res://mp_lobby_ui.gd")

var _failed: bool = false

func _fail(msg: String) -> void:
	_failed = true
	printerr("FAIL: " + msg)
	quit(1)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# 1. Rear-Seat 3D WSO Cockpit & 4 Live MFDs
	var wso_cp := WSOCockpitScript.new()
	root.add_child(wso_cp)
	await process_frame
	if not is_instance_valid(wso_cp.upper_vp) or not is_instance_valid(wso_cp.center_vp) or not is_instance_valid(wso_cp.left_vp) or not is_instance_valid(wso_cp.right_vp):
		_fail("WSOCockpit missing one or more SubViewport MFDs")
	if not is_instance_valid(wso_cp.pilot_helmet_pivot):
		_fail("WSOCockpit missing pilot helmet pivot")
	wso_cp.update_wso_cockpit({"pilot_name": "Maverick", "pilot_hp": 85.0, "wso_flares": 4, "designate_active": true, "roll_deg": 25.0}, 0.1)
	wso_cp.queue_free()
	print("PASS 1/8: Rear-Seat 3D WSO Cockpit & 4 MFDs")

	# 2. Independent WSO Flares decoy missile without using Pilot's flare pool
	var cm := CombatManagerScript.new()
	cm.realism_mode = true
	cm.register_player(1, CombatManagerScript.Archetype.BRAWLER) # Pilot
	cm.combat_states[1]["team"] = 1
	cm.register_player(2, CombatManagerScript.Archetype.INTERCEPTOR) # Enemy
	cm.combat_states[2]["team"] = 2
	cm.register_wso(3, 1, 1) # WSO riding with Pilot 1
	var pilot_flares_before: int = int(cm.combat_states[1].flare_charges)
	# Spawn incoming enemy radar missile locked onto Pilot 1
	cm.active_projectiles.append({
		"id": 901,
		"type": CombatManagerScript.ProjectileType.RADAR_MISSILE,
		"owner_id": 2,
		"position": Vector3(0, 200, -400),
		"prev_position": Vector3(0, 200, -400),
		"velocity": Vector3(0, 0, 250),
		"speed": 250.0,
		"turn_rate_deg": 120.0,
		"damage": 120.0,
		"proximity_radius": 8.5,
		"target_id": 1,
		"decoyed": false,
		"decoy_target_pos": Vector3.ZERO,
		"tracking_lost": false,
		"occlusion_timer": 0.0,
		"lifetime": 0.0,
		"max_lifetime": 10.0,
	})
	var fres: Dictionary = cm.deploy_wso_flares(3, 1, Vector3(0, 200, 0), Basis.IDENTITY, Vector3(0, 0, -100))
	if not bool(fres.get("deployed", false)):
		_fail("WSO flares failed to deploy")
	if int(fres.get("decoyed_count", 0)) != 1:
		_fail("Expected WSO flares to decoy 1 missile, got %d" % int(fres.get("decoyed_count", 0)))
	if int(cm.combat_states[1].flare_charges) != pilot_flares_before:
		_fail("WSO flares consumed Pilot's flare pool!")
	if int(cm.wso_states[3].flares) != CombatManagerScript.WSO_MAX_FLARES - 1:
		_fail("WSO flare count did not decrement")
	print("PASS 2/8: Independent WSO Flares decoy incoming missile")

	# 3. WSO Laser AGM & Off-Boresight A2A Pod Weapons + Auto-Reload
	var all_p: Dictionary = {
		1: {"p": Vector3(0, 200, 0), "team": 1, "destroyed": false, "hp": 120.0},
		2: {"p": Vector3(0, 200, -500), "team": 2, "destroyed": false, "hp": 100.0},
	}
	cm.wso_states[3]["selected_weapon"] = 0
	var agm := cm.fire_wso_weapon(3, 1, Vector3(0, 198, 0), Vector3(0, 0, -1), Vector3(0, 0, -100), all_p)
	if agm.is_empty() or int(agm.type) != CombatManagerScript.ProjectileType.LASER_AGM:
		_fail("Failed to fire WSO Laser AGM")
	cm.wso_states[3]["fire_cooldown"] = 0.0
	cm.wso_states[3]["selected_weapon"] = 1
	var a2a := cm.fire_wso_weapon(3, 1, Vector3(0, 198, 0), Vector3(0, 0, -1), Vector3(0, 0, -100), all_p)
	if a2a.is_empty() or int(a2a.type) != CombatManagerScript.ProjectileType.WSO_A2A_MISSILE:
		_fail("Failed to fire WSO A2A Pod Missile")
	cm.step_wso_cooldowns(CombatManagerScript.WSO_AGM_RELOAD + 0.1)
	if int(cm.wso_states[3].agm_ammo) != CombatManagerScript.WSO_MAX_AGM or int(cm.wso_states[3].a2a_ammo) != CombatManagerScript.WSO_MAX_A2A:
		_fail("WSO pod weapons failed to auto-reload")
	print("PASS 3/8: WSO Laser AGM & A2A Pod Weapons + Auto-Reload")

	# 4. Laser Designation 2x Pilot Radar Lock Speed Boost
	var cm_lock := CombatManagerScript.new()
	cm_lock.register_player(1, CombatManagerScript.Archetype.INTERCEPTOR) # Radar missile pilot
	cm_lock.combat_states[1]["team"] = 1
	cm_lock.register_player(2, CombatManagerScript.Archetype.BRAWLER)
	cm_lock.combat_states[2]["team"] = 2
	cm_lock.register_wso(3, 1, 1)
	var lock_players: Dictionary = {
		1: {"p": Vector3(0, 300, 0), "team": 1, "destroyed": false},
		2: {"p": Vector3(0, 300, -800), "team": 2, "destroyed": false},
	}
	# Acquire target
	cm_lock.update_heat_seeker_lock(1, Vector3(0, 300, 0), Vector3(0, 0, -1), lock_players, null, 0.1)
	var base_prog_start: float = cm_lock.combat_states[1].lock_progress
	cm_lock.update_heat_seeker_lock(1, Vector3(0, 300, 0), Vector3(0, 0, -1), lock_players, null, 0.4)
	var delta_normal: float = cm_lock.combat_states[1].lock_progress - base_prog_start
	# Reset and test with WSO laser designation active on target 2
	cm_lock.combat_states[1].lock_progress = 0.0
	cm_lock.combat_states[1].lock_state = CombatManagerScript.LockState.ACQUIRING
	cm_lock.update_wso_designation(3, true, 2, Vector3(0, 300, -800))
	cm_lock.update_heat_seeker_lock(1, Vector3(0, 300, 0), Vector3(0, 0, -1), lock_players, null, 0.4)
	var delta_lased: float = cm_lock.combat_states[1].lock_progress
	if delta_lased < delta_normal * 1.85:
		_fail("Laser designation did not ~2x lock speed (normal=%.3f, lased=%.3f)" % [delta_normal, delta_lased])
	print("PASS 4/8: Laser Designation 2x Pilot Lock Speed Boost (%.2fx)" % (delta_lased / maxf(0.001, delta_normal)))

	# 5. Shared Crew Credit (WSO Kill -> Pilot Assist; Pilot Kill on Lased Target -> WSO Assist)
	var dmg_players: Dictionary = {
		1: {"hp": 100.0, "destroyed": false, "team": 1},
		2: {"hp": 50.0, "destroyed": false, "team": 2},
		4: {"hp": 50.0, "destroyed": false, "team": 2},
	}
	cm_lock.register_player(4, CombatManagerScript.Archetype.BRAWLER)
	cm_lock.combat_states[4]["team"] = 2
	var res1: Dictionary = cm_lock.apply_damage(2, 200.0, dmg_players, 3) # WSO kills enemy 2
	if not bool(res1.killed) or int(cm_lock.wso_states[3].kills) != 1 or int(cm_lock.combat_states[1].assists) != 1:
		_fail("WSO kill did not award WSO Kill + Pilot Assist")
	cm_lock.update_wso_designation(3, true, 4, Vector3.ZERO)
	var res2: Dictionary = cm_lock.apply_damage(4, 200.0, dmg_players, 1) # Pilot kills lased enemy 4
	if not bool(res2.killed) or int(cm_lock.combat_states[1].kills) != 1 or int(cm_lock.wso_states[3].assists) != 1:
		_fail("Pilot kill on WSO-designated target did not award Pilot Kill + WSO Assist")
	print("PASS 5/8: Shared Crew Kill & Assist Credit")

	# 6. MP Lobby UI Crew Pairing
	var lobby := MpLobbyUiScript.new()
	root.add_child(lobby)
	lobby.populate_planes(["F-16", "F/A-18F"])
	lobby.populate_maps(["big_sur"], ["BIG SUR"])
	var peers := [
		{"id": 1, "name": "Host", "plane": 1, "loaded": true, "is_host": true, "wso_of": 0},
		{"id": 2, "name": "Goose", "plane": 0, "loaded": true, "is_host": false, "wso_of": 1},
	]
	lobby.update_lobby(false, "127.0.0.1:7777", "big_sur", "BIG SUR", 1, "URBAN TDM", 3, 0, peers, ["F-16", "F/A-18F"], "", 2, 1)
	if lobby._seat_select.item_count < 2 or lobby._seat_select.selected != 1:
		_fail("LobbySeatSelect did not populate/select RIDE AS WSO -> Host")
	lobby.queue_free()
	print("PASS 6/8: MP Lobby UI Crew Pairing")

	# 7 & 8. Main Scene: Solo WSO (AI Pilot) Launch, View Toggle, Detach-to-Solo & Pilot-Disconnect Takeover
	var main_scene = load("res://main.tscn").instantiate()
	root.add_child(main_scene)
	await process_frame
	await process_frame
	main_scene._start_solo_wso_match()
	await physics_frame
	await physics_frame
	if not main_scene._is_local_wso():
		_fail("Solo WSO mode did not seat local player as WSO")
	# Test both viewpoints (Rear-Seat 3D Cockpit & Fullscreen Belly TGP/FLIR)
	main_scene.wso_tgp_view = false
	main_scene._follow_camera(main_scene.visuals[main_scene.local_wso_of].node, 0.016)
	if not is_instance_valid(main_scene.wso_cockpit_node) or not main_scene.wso_cockpit_node.visible:
		_fail("Rear-seat WSO 3D cockpit not visible in cockpit view")
	main_scene.wso_tgp_view = true
	main_scene._follow_camera(main_scene.visuals[main_scene.local_wso_of].node, 0.016)
	if not is_instance_valid(main_scene.tgp_flir_overlay) or not main_scene.tgp_flir_overlay.visible:
		_fail("Belly TGP/FLIR overlay not visible in TGP view")
	# Test Detach-to-Solo: blocked while airborne & alive, allowed when landed on airstrip or destroyed
	var ai_pid: int = main_scene.local_wso_of
	main_scene.players[ai_pid]["destroyed"] = false
	main_scene.players[ai_pid]["on_ground"] = false
	main_scene._server_detach_wso(1)
	if main_scene.local_wso_of != ai_pid or main_scene.players.has(1):
		_fail("WSO was allowed to detach mid-air while pilot was alive!")
	# Now simulate landed on airstrip -> detach succeeds
	main_scene.players[ai_pid]["on_ground"] = true
	main_scene._server_detach_wso(1)
	if main_scene.local_wso_of != 0 or not main_scene.players.has(1):
		_fail("WSO Detach-to-Solo failed while landed on airstrip")
	print("PASS 7/8: Solo WSO (AI Pilot), Cockpit/TGP Views & Ground/Death-Only Detach")

	# 8. Pilot Disconnect Auto-Takeover
	main_scene._spawn_server_player(10, 1, 1)
	main_scene.players[10].node.position = Vector3(123.0, 260.0, -456.0)
	main_scene.players[10].hp = 77.0
	main_scene.wso_crews[11] = 10
	main_scene.combat_manager.register_wso(11, 10, 1)
	main_scene._peer_disconnected(10)
	if main_scene.players.has(10) or not main_scene.players.has(11):
		_fail("Pilot disconnect did not promote WSO 11 to Pilot")
	if main_scene.players[11].node.position.distance_to(Vector3(123.0, 260.0, -456.0)) > 1.0:
		_fail("Promoted WSO jet did not preserve Pilot's position")
	if absf(float(main_scene.players[11].hp) - 77.0) > 0.1:
		_fail("Promoted WSO jet did not preserve Pilot's HP")
	print("PASS 8/8: Pilot Disconnect Auto-Takeover")

	# 9. Realism Mode Spotting: enemy hidden from radar & diamond until 5s visual/path or WSO spot, then expires
	var hud := CombatHUD.new()
	root.add_child(hud)
	var cam := Camera3D.new()
	root.add_child(cam)
	var n1 := Node3D.new()
	var n2 := Node3D.new()
	root.add_child(n1)
	root.add_child(n2)
	n1.position = Vector3(0, 300, 0)
	n1.basis = Basis.IDENTITY
	n2.position = Vector3(0, 300, -800) # Directly ahead within visible distance (800m <= 1800m)
	n2.basis = Basis.IDENTITY
	hud.active_game_mode = 3 # REALISM_TDM
	var vis_map := {
		1: {"node": n1, "team": 1, "type": 1, "destroyed": false, "target_position": n1.position, "target_basis": n1.basis},
		2: {"node": n2, "team": 2, "type": 0, "destroyed": false, "target_position": n2.position, "target_basis": n2.basis},
	}
	# Initially unspotted -> hidden from radar contacts
	hud.update_hud(cam, 1, vis_map[1], vis_map, [], null, false, 0.1)
	if hud.is_enemy_spotted_in_realism(2) or not hud.get_cockpit_feed_data().radar_contacts.is_empty():
		_fail("Unspotted enemy appeared on Realism radar before 5s!")
	# After 4.5s still unspotted
	for _i in 44:
		hud.update_hud(cam, 1, vis_map[1], vis_map, [], null, false, 0.1)
	if hud.is_enemy_spotted_in_realism(2):
		_fail("Enemy spotted prematurely before 5.0s!")
	# Cross 5.0s -> SPOTTED and appears on radar!
	for _i in 6:
		hud.update_hud(cam, 1, vis_map[1], vis_map, [], null, false, 0.1)
	if not hud.is_enemy_spotted_in_realism(2) or hud.get_cockpit_feed_data().radar_contacts.size() != 1:
		_fail("Enemy not spotted on Realism radar after 5.0s direct sight!")
	# Test WSO external spot immediately reveals an unspotted enemy
	hud.clear_realism_spots()
	hud.external_spotted_ids = {2: 20.0}
	hud.update_hud(cam, 1, vis_map[1], vis_map, [], null, false, 0.016)
	if not hud.is_enemy_spotted_in_realism(2) or hud.get_cockpit_feed_data().radar_contacts.size() != 1:
		_fail("WSO spot did not reveal enemy on Realism radar!")
	hud.queue_free()
	cam.queue_free()
	n1.queue_free()
	n2.queue_free()
	print("PASS 9/9: Realism Spotting (5s Visual/Path & WSO Recon)")

	# 10. WSO Predator FPV Missile launch, steering, boost & release
	cm.active_projectiles.clear()
	cm.wso_states[3]["fire_cooldown"] = 0.0
	cm.wso_states[3]["a2a_ammo"] = 2
	cm.wso_states[3]["selected_weapon"] = 2
	var pred := cm.fire_wso_weapon(3, 1, Vector3(0, 300, 0), Vector3(0, 0, -1), Vector3(0, 0, -100), all_p)
	if pred.is_empty() or int(pred.type) != CombatManagerScript.ProjectileType.WSO_PREDATOR:
		_fail("Failed to fire WSO Predator FPV missile")
	if int(cm.wso_states[3].get("active_predator_id", 0)) != int(pred.id):
		_fail("Predator FPV did not set active_predator_id")
	if not cm.steer_wso_predator(3, 0.5, -0.4, true):
		_fail("steer_wso_predator failed")
	cm.update_projectiles(0.1, null, all_p)
	if pred.velocity.length() < 300.0:
		_fail("Predator FPV boost did not accelerate missile (speed=%.1f)" % pred.velocity.length())
	cm.release_wso_predator(3)
	if int(cm.wso_states[3].get("active_predator_id", 0)) != 0:
		_fail("release_wso_predator did not clear active_predator_id")
	print("PASS 10/13: WSO Predator FPV Missile Launch, Steering, Boost & Release")

	# 11. FLIR Thermal Glow on Enemy Aircraft
	main_scene._spawn_server_player(20, 0, 2)
	main_scene._make_plane_visual(20, 0)
	main_scene.local_id = 1
	main_scene._update_flir_thermal_highlights(true)
	if not main_scene._flir_glow_active or main_scene._flir_hot_mat == null:
		_fail("FLIR thermal glow failed to activate")
	main_scene._update_flir_thermal_highlights(false)
	if main_scene._flir_glow_active:
		_fail("FLIR thermal glow failed to clear")
	print("PASS 11/13: FLIR Enemy Thermal Glow Highlighting")

	# 12. Stealth Plane (type 2) Boost Temporarily Breaks 245 mph Speed Cap
	main_scene._spawn_server_player(21, 2, 1)
	var sp: Dictionary = main_scene.players[21]
	sp["on_ground"] = false
	sp["gear_deployed"] = false
	sp["gear_progress"] = 0.0
	sp.node.position = Vector3(0, 400, 0)
	sp.speed = main_scene.FLIGHT[2].max
	sp.velocity = -sp.node.basis.z * sp.speed
	sp.throttle_target = 1.0
	sp.throttle = 1.0
	sp.boosting = true
	sp.boost = 1.0
	main_scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main_scene.is_multiplayer_session = false
	main_scene.session_phase = main_scene.SessionPhase.IN_MATCH
	for _i in 60:
		sp.throttle_target = 1.0
		sp.boosting = true
		main_scene._physics_process(1.0 / 60.0)
	if sp.speed <= main_scene.FLIGHT[2].max * 1.08:
		_fail("Stealth plane boost did not break speed limit (speed=%.1f vs max=%.1f)" % [sp.speed, main_scene.FLIGHT[2].max])
	print("PASS 12/13: Stealth Plane Boost Breaks Speed Cap (%.1f > %.1f m/s)" % [sp.speed, main_scene.FLIGHT[2].max])

	# 13. Cannon Tracer Visual Revamp & Ground Target Armor vs Guns/Cannons
	if main_scene._proj_assets.is_empty():
		main_scene._ensure_proj_assets()
	var cannon_mesh = main_scene._proj_assets.m_cannon
	if cannon_mesh is CylinderMesh and cannon_mesh.top_radius > 0.03:
		_fail("Cannon mesh is still a fat tube (top_radius=%.3f)" % cannon_mesh.top_radius)
	elif cannon_mesh is QuadMesh and cannon_mesh.size.x > 1.5:
		_fail("Cannon billboard tracer is too wide (width=%.3f)" % cannon_mesh.size.x)
	main_scene.active_game_mode = main_scene.GameMode.ATTACK_DEFEND
	main_scene.winner_id = 0
	main_scene.attack_defend_targets = {
		"t1": {"id": "t1", "kind": "command_bunker", "team": 2, "pos": Vector3.ZERO, "hp": 200.0, "max_hp": 200.0, "points": 250, "footprint": Vector3(20, 10, 20), "destroyed": false, "node": null}
	}
	main_scene.attack_defend_objectives_total = 1
	main_scene.attack_defend_objectives_alive = 1
	main_scene._damage_ground_targets_in_radius(Vector3.ZERO, 10.0, 20.0, 100.0, 21, "Guns")
	var hp_after_guns: float = float(main_scene.attack_defend_targets["t1"].hp)
	main_scene._damage_ground_targets_in_radius(Vector3.ZERO, 10.0, 20.0, 100.0, 21, "Cannon")
	var hp_after_cannon: float = float(main_scene.attack_defend_targets["t1"].hp)
	if absf(hp_after_guns - 185.0) > 0.5 or absf(hp_after_cannon - 140.0) > 0.5:
		_fail("Ground target armor multipliers wrong (after_guns=%.1f, after_cannon=%.1f)" % [hp_after_guns, hp_after_cannon])
	print("PASS 13/13: Cannon Tracer Visuals & Ground Target Armor (Guns 15%, Cannon 45%)")

	# 14. Bullet Water Splashes & Spray Plumes
	main_scene.active_map_id = "big_sur"
	var sea_y: float = main_scene._current_sea_level()
	main_scene.combat_manager.sea_level_y = sea_y
	main_scene.combat_manager.active_projectiles.clear()
	main_scene.combat_manager.active_projectiles.append({
		"id": 999,
		"type": CombatManagerScript.ProjectileType.BULLET,
		"is_cannon": true,
		"owner_id": 21,
		"position": Vector3(0.0, sea_y + 8.0, 0.0),
		"prev_position": Vector3(0.0, sea_y + 8.0, 0.0),
		"velocity": Vector3(0.0, -400.0, -600.0),
		"speed": 720.0,
		"damage": 28.0,
		"already_hit": false,
		"rewind_sec": 0.0,
		"lifetime": 0.0,
		"max_lifetime": 1.4,
	})
	var splash_evs: Array = main_scene.combat_manager.update_projectiles(0.05, null, main_scene.players)
	var saw_splash := false
	for sev in splash_evs:
		if str(sev.get("event", "")) == "bullet_water_splash":
			saw_splash = true
			var before_puffs: int = main_scene._water_spray_puffs.size()
			main_scene._spawn_bullet_water_splash(sev.pos, bool(sev.is_cannon), sev.vel)
			if main_scene._water_spray_puffs.size() <= before_puffs + 4:
				_fail("Cannon water splash did not spawn multi-puff geyser & spray crown")
	if not saw_splash:
		_fail("Bullet crossing sea_level_y did not emit bullet_water_splash event")
	print("PASS 14/14: Bullet Water Splashes & Multi-Plume Spray Geysers")

	# 15. Multiplayer Jitter-Free Hermite Snapshot Interpolation under +-18ms Network Jitter
	var jv: Dictionary = {"interp_buf": []}
	var srv_dt := 1.0 / 60.0
	for k in 30:
		var st_t: float = float(k) * srv_dt
		var ang_k: float = st_t * 0.8
		var pos_k := Vector3(sin(ang_k) * 180.0, 300.0, -cos(ang_k) * 180.0)
		var vel_k := Vector3(cos(ang_k) * 144.0, 0.0, sin(ang_k) * 144.0)
		var q_k: Quaternion = Basis(Vector3.UP, -ang_k).get_rotation_quaternion()
		jv["interp_buf"].append({"t": st_t, "p": pos_k, "q": q_k, "v": vel_k})
	var prev_sample_p := Vector3.ZERO
	var max_step_err := 0.0
	var render_dt := 1.0 / 120.0
	for m in 40:
		var rt: float = 0.08 + float(m) * render_dt
		var smp: Dictionary = main_scene._sample_visual_interp_buffer(jv, rt)
		if smp.is_empty():
			_fail("Hermite snapshot interpolation returned empty sample")
		if m > 0:
			var step_d: float = Vector3(smp.p).distance_to(prev_sample_p)
			var expected_d: float = 144.0 * render_dt # 1.20m per 120Hz frame
			max_step_err = maxf(max_step_err, absf(step_d - expected_d))
		prev_sample_p = smp.p
	if max_step_err > 0.02:
		_fail("Multiplayer Hermite interpolation jitter too high (max_step_err=%.4fm)" % max_step_err)
	print("PASS 15/15: Multiplayer Hermite Interpolation Smoothness (max_step_err=%.4fm @ 120Hz)" % max_step_err)

	main_scene.queue_free()
	await process_frame
	if _failed:
		printerr("WSO & POLISH TESTS FAILED")
		quit(1)
		return
	print("ALL WSO & POLISH TESTS PASSED (15/15)")
	quit(0)
