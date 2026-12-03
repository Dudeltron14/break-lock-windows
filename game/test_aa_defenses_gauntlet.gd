extends SceneTree

# ==============================================================================
# GAUNTLET TEST: Base AAA & SAM Kill-Feed, LOS, Audio/HUD Warnings, Evadability,
# and Destructible Base AAA Turrets & SAM Batteries
# ==============================================================================

var _failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  [PASS] " + msg)
	else:
		_failures += 1
		printerr("  [FAIL] " + msg)

func _collect_label_texts(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + " "
	for ch in node.get_children():
		out += _collect_label_texts(ch)
	return out.strip_edges()

func _run() -> void:
	print("======================================================================")
	print("  STARTING GAUNTLET SUITE: test_aa_defenses_gauntlet.gd")
	print("======================================================================")

	var main_sc: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main_sc)
	await process_frame
	await physics_frame

	# Start Attack & Defend on Alpine Canyon
	main_sc.active_game_mode = 4 # ATTACK_DEFEND
	main_sc._select_map("alpine_canyon")
	await process_frame
	await physics_frame
	await physics_frame

	main_sc.session_phase = main_sc.SessionPhase.IN_MATCH
	main_sc.winner_id = 0
	main_sc.local_id = 1
	main_sc.combat_manager.realism_mode = true
	main_sc.combat_manager.register_player(1, 0)

	var p_node := Node3D.new()
	p_node.name = "Racer_1"
	main_sc.add_child(p_node)
	main_sc.players[1] = {
		"id": 1,
		"team": 1,
		"type": 0,
		"node": p_node,
		"velocity": Vector3(0.0, 0.0, -50.0),
		"speed": 50.0,
		"hp": 100.0,
		"max_hp": 100.0,
		"destroyed": false,
	}
	main_sc.visuals[1] = {
		"id": 1,
		"team": 1,
		"type": 0,
		"node": p_node,
		"target_position": Vector3.ZERO,
		"target_basis": Basis.IDENTITY,
		"target_velocity": Vector3(0.0, 0.0, -50.0),
		"speed": 50.0,
		"hp": 100.0,
		"max_hp": 100.0,
		"destroyed": false,
	}
	main_sc.set_process(false)
	main_sc.set_physics_process(false)

	# ------------------------------------------------------------------
	# 1. KILL-FEED ATTRIBUTION (No more "[ CRASHED ]" for AAA/SAM!)
	# ------------------------------------------------------------------
	main_sc._local_add_kill_feed(0, 1, "Base AAA", [])
	var kf_aaa := _collect_label_texts(main_sc.kill_feed_container.get_child(main_sc.kill_feed_container.get_child_count() - 1))
	_check(kf_aaa.contains("BASE AAA") and kf_aaa.contains("[ FLAK ]") and not kf_aaa.contains("CRASHED"),
		"Kill feed attributes Base AAA kill properly: '%s'" % kf_aaa)

	main_sc._local_add_kill_feed(0, 1, "SAM Battery", [])
	var kf_sam := _collect_label_texts(main_sc.kill_feed_container.get_child(main_sc.kill_feed_container.get_child_count() - 1))
	_check(kf_sam.contains("SAM BATTERY") and kf_sam.contains("[ SAM ]") and not kf_sam.contains("CRASHED"),
		"Kill feed attributes SAM Battery kill properly: '%s'" % kf_sam)

	main_sc._local_add_kill_feed(0, 1, "Crash", [])
	var kf_crash := _collect_label_texts(main_sc.kill_feed_container.get_child(main_sc.kill_feed_container.get_child_count() - 1))
	_check(kf_crash.contains("[ CRASHED ]"),
		"Kill feed still renders [ CRASHED ] for actual terrain crashes: '%s'" % kf_crash)

	main_sc._local_add_kill_feed(1, -1, "Cannon", [])
	var kf_kill_aaa := _collect_label_texts(main_sc.kill_feed_container.get_child(main_sc.kill_feed_container.get_child_count() - 1))
	_check(kf_kill_aaa.contains("Base AAA") and kf_kill_aaa.contains("[ CANNON ]"),
		"Kill feed displays player destroying Base AAA: '%s'" % kf_kill_aaa)

	main_sc._local_add_kill_feed(1, -2, "GBU-31", [])
	var kf_kill_sam := _collect_label_texts(main_sc.kill_feed_container.get_child(main_sc.kill_feed_container.get_child_count() - 1))
	_check(kf_kill_sam.contains("SAM Battery") and kf_kill_sam.contains("[ GBU-31 ]"),
		"Kill feed displays player destroying SAM Battery: '%s'" % kf_kill_sam)

	# ------------------------------------------------------------------
	# 2. EVADABLE FLAK ACCURACY (Not guaranteed hitscan!)
	# ------------------------------------------------------------------
	var slow_p: float = main_sc._compute_aaa_hit_chance(Vector3.ZERO, Vector3(0, 120, 300), Vector3(0, 0, -40))
	var fast_evade_p: float = main_sc._compute_aaa_hit_chance(Vector3.ZERO, Vector3(0, 120, 300), Vector3(195, 25, 0))
	_check(slow_p < 0.70 and fast_evade_p < slow_p * 0.55 and fast_evade_p <= 0.22,
		"Flak hit chance scales down for fast evading jets (slow=%.2f, fast_evade=%.2f)" % [slow_p, fast_evade_p])

	# Locate enemy (team 2) and friendly (team 1) AAA & SAM defenses
	var enemy_aaa: Dictionary = {}
	var friendly_aaa: Dictionary = {}
	for tur in main_sc._airfield_aaa_turrets:
		if int(tur.team) == 2 and enemy_aaa.is_empty():
			enemy_aaa = tur
		elif int(tur.team) == 1 and friendly_aaa.is_empty():
			friendly_aaa = tur

	var enemy_sam: Dictionary = {}
	var friendly_sam: Dictionary = {}
	for bat in main_sc._sam_batteries:
		if int(bat.team) == 2 and enemy_sam.is_empty():
			enemy_sam = bat
		elif int(bat.team) == 1 and friendly_sam.is_empty():
			friendly_sam = bat

	_check(not enemy_aaa.is_empty() and not friendly_aaa.is_empty(), "Found both Team 1 and Team 2 Base AAA turrets")
	_check(not enemy_sam.is_empty() and not friendly_sam.is_empty(), "Found both Team 1 and Team 2 Base SAM batteries")

	# ------------------------------------------------------------------
	# 3. BASE AAA TERRAIN LOS CHECK & HUD WARNING
	# ------------------------------------------------------------------
	var t_pos: Vector3 = enemy_aaa.pos
	p_node.global_position = t_pos + Vector3(0.0, 140.0, 45.0)
	# Place a thick mountain wall between turret and player
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcs := CollisionShape3D.new()
	var wbs := BoxShape3D.new()
	wbs.size = Vector3(160.0, 20.0, 160.0)
	wcs.shape = wbs
	wall.add_child(wcs)
	wall.position = t_pos.lerp(p_node.global_position, 0.5)
	main_sc.add_child(wall)
	await physics_frame
	await physics_frame

	enemy_aaa["fire_cd"] = 0.0
	main_sc._aaa_tracers.clear()
	main_sc._aaa_flak_puffs.clear()
	main_sc.combat_hud.reset_match_overlays()
	main_sc._update_airfield_aaa_turrets(0.05)
	_check(main_sc._aaa_tracers.is_empty() and main_sc._aaa_flak_puffs.is_empty(),
		"Base AAA respects terrain LOS (0 shots when occluded by terrain wall)")

	# Remove wall -> clear LOS -> AAA must fire and trigger HUD warning
	wall.queue_free()
	await physics_frame
	await physics_frame
	enemy_aaa["fire_cd"] = 0.0
	main_sc._update_airfield_aaa_turrets(0.05)
	_check(not main_sc._aaa_tracers.is_empty() and not main_sc._aaa_flak_puffs.is_empty(),
		"Base AAA fires visibly when LOS is clear")
	_check(main_sc.combat_hud._aaa_warn_until > main_sc.combat_hud.time_elapsed,
		"Base AAA fire triggers HUD AAA FLAK warning")

	# ------------------------------------------------------------------
	# 4. FRIENDLY FIRE IMMUNITY
	# ------------------------------------------------------------------
	var f_aaa_hp0: float = float(friendly_aaa.hp)
	var f_sam_hp0: float = float(friendly_sam.hp)
	var ff_aaa: bool = main_sc._damage_base_defenses_in_radius(friendly_aaa.pos, 10.0, 25.0, 200.0, 1, "GBU-31")
	var ff_sam: bool = main_sc._damage_base_defenses_in_radius(friendly_sam.pos, 10.0, 25.0, 200.0, 1, "GBU-31")
	_check(not ff_aaa and float(friendly_aaa.hp) == f_aaa_hp0 and not bool(friendly_aaa.destroyed),
		"Friendly Base AAA is immune to friendly fire")
	_check(not ff_sam and float(friendly_sam.hp) == f_sam_hp0 and not bool(friendly_sam.destroyed),
		"Friendly Base SAM Battery is immune to friendly fire")

	# ------------------------------------------------------------------
	# 5. DESTRUCTIBLE BASE AAA TURRET (Direct Hitbox + Ballistic Bullet + Kill)
	# ------------------------------------------------------------------
	var space := main_sc.get_world_3d().direct_space_state
	var aaa_ray_from: Vector3 = enemy_aaa.pos + Vector3(0.0, 25.0, 40.0)
	var aaa_ray_to: Vector3 = enemy_aaa.pos - Vector3(0.0, 2.5, 0.0)
	var aaa_ray_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(aaa_ray_from, aaa_ray_to))
	_check(not aaa_ray_hit.is_empty(), "Base AAA turret has a solid StaticBody3D hitbox for direct gun/rocket strikes")

	# Realism ballistic bullet directly at AAA hitbox emits bullet_wall with pos/owner_id/damage
	var b_dir: Vector3 = (aaa_ray_to - aaa_ray_from).normalized()
	var fire_res: Dictionary = main_sc.combat_manager.fire_primary(1, aaa_ray_from, b_dir, false, main_sc.players, space, 1, 0.0)
	_check(bool(fire_res.get("success", false)), "Realism fire_primary() spawned ballistic cannon round")
	var b_evs: Array = main_sc.combat_manager.update_projectiles(0.12, space, main_sc.players)
	var got_wall_ev := false
	for ev in b_evs:
		if str(ev.get("event", "")) == "bullet_wall" and ev.has("pos") and int(ev.get("owner_id", 0)) == 1:
			got_wall_ev = true
			main_sc._damage_base_defenses_in_radius(ev.pos, 3.0, 9.0, float(ev.get("damage", 20.0)), int(ev.owner_id), "Cannon")
	_check(got_wall_ev and float(enemy_aaa.hp) < float(enemy_aaa.max_hp),
		"Realism ballistic bullet hits Base AAA hitbox and reduces HP (%.1f / %.1f)" % [float(enemy_aaa.hp), float(enemy_aaa.max_hp)])

	# Finish destroying the Base AAA turret
	var defs_before: int = main_sc.get_enemy_base_defenses(1).size()
	main_sc._damage_base_defenses_in_radius(enemy_aaa.pos, 5.0, 15.0, 120.0, 1, "Rocket")
	var defs_after_aaa: int = main_sc.get_enemy_base_defenses(1).size()
	_check(bool(enemy_aaa.destroyed) and float(enemy_aaa.hp) == 0.0 and defs_after_aaa == defs_before - 1,
		"Base AAA turret destroyed cleanly and removed from enemy defense markers")

	# Verify destroyed AAA stops firing completely
	main_sc._aaa_tracers.clear()
	enemy_aaa["fire_cd"] = 0.0
	main_sc._update_airfield_aaa_turrets(0.05)
	var fired_from_dead := false
	for tr in main_sc._aaa_tracers:
		if Vector3(tr.get("from", Vector3.ZERO)).distance_to(enemy_aaa.pos) < 5.0:
			fired_from_dead = true
	_check(not fired_from_dead, "Destroyed Base AAA turret never fires again")

	# ------------------------------------------------------------------
	# 6. DESTRUCTIBLE BASE SAM BATTERY (Direct Hitbox + Destruction + Silence)
	# ------------------------------------------------------------------
	var sam_ray_from: Vector3 = enemy_sam.pos + Vector3(0.0, 25.0, 45.0)
	var sam_ray_to: Vector3 = enemy_sam.pos - Vector3(0.0, 2.5, 0.0)
	var sam_ray_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(sam_ray_from, sam_ray_to))
	_check(not sam_ray_hit.is_empty(), "Base SAM battery has a solid StaticBody3D hitbox for direct strikes")

	var hit_sam: bool = main_sc._damage_base_defenses_in_radius(enemy_sam.pos, 10.0, 30.0, 165.0, 1, "WSO Laser AGM")
	var defs_after_sam: int = main_sc.get_enemy_base_defenses(1).size()
	_check(hit_sam and bool(enemy_sam.destroyed) and float(enemy_sam.hp) == 0.0 and defs_after_sam == defs_after_aaa - 1,
		"Base SAM battery destroyed cleanly by ordnance and removed from enemy defense markers")

	# Verify destroyed SAM battery does not launch missiles even when target is high in clear LOS
	p_node.global_position = enemy_sam.pos + Vector3(0.0, 320.0, 300.0)
	enemy_sam["fire_cd"] = 0.0
	main_sc._sam_missiles.clear()
	main_sc._update_sam_batteries(0.05)
	_check(main_sc._sam_missiles.is_empty(), "Destroyed Base SAM battery never launches missiles")

	# ------------------------------------------------------------------
	# 7. BLIND REVIEWER REGRESSION CHECKS (Defects 1–5)
	# ------------------------------------------------------------------
	# Defect 2: WSO friendly-fire immunity via combat_manager.wso_states (pilot_id/team)
	main_sc.combat_manager.register_wso(99, 1, 1)
	var wso_ff_aaa: bool = main_sc._damage_base_defenses_in_radius(friendly_aaa.pos, 10.0, 25.0, 200.0, 99, "WSO Laser AGM")
	var wso_ff_sam: bool = main_sc._damage_base_defenses_in_radius(friendly_sam.pos, 10.0, 25.0, 200.0, 99, "WSO Laser AGM")
	_check(not wso_ff_aaa and not wso_ff_sam and not bool(friendly_aaa.destroyed) and not bool(friendly_sam.destroyed),
		"WSO (team 1) cannot friendly-fire team 1 Base AAA or SAM Battery")

	# Defect 1: missile_impact event carries owner_id & weapon_name
	main_sc.combat_manager.realism_mode = false
	var m_start: Vector3 = friendly_aaa.pos + Vector3(0.0, 25.0, 30.0)
	var m_dir: Vector3 = (friendly_aaa.pos - Vector3(0.0, 2.5, 0.0) - m_start).normalized()
	main_sc.combat_manager.active_projectiles.append({
		"id": 9100,
		"type": main_sc.combat_manager.ProjectileType.HEAT_SEEKER_MISSILE,
		"owner_id": 1,
		"target_id": 0,
		"position": m_start,
		"prev_position": m_start,
		"velocity": m_dir * 400.0,
		"speed": 400.0,
		"lifetime": 0.0,
		"max_lifetime": 5.0,
		"is_radar": true,
		"decoyed": false,
		"tracking_lost": true,
		"arming_time": 0.0,
	})
	var m_evs: Array = main_sc.combat_manager.update_projectiles(0.15, space, main_sc.players)
	var m_imp_ok := false
	for ev in m_evs:
		if str(ev.get("event", "")) == "missile_impact":
			m_imp_ok = int(ev.get("owner_id", 0)) == 1 and str(ev.get("weapon_name", "")) == "Missile"
			var m_ff: bool = main_sc._damage_base_defenses_in_radius(ev.pos, 5.0, 14.0, 85.0, int(ev.owner_id), str(ev.weapon_name))
			_check(not m_ff and not bool(friendly_aaa.destroyed), "Friendly missile_impact does not damage friendly Base AAA")
	_check(m_imp_ok, "missile_impact event includes owner_id and weapon_name")

	# Defect 3: Riding local WSO receives AAA flak HUD warning when host pilot is fired upon
	main_sc.combat_hud.reset_match_overlays()
	main_sc.local_id = 99
	main_sc.local_wso_of = 1
	main_sc._notify_aaa_fire(1, p_node.global_position, true)
	_check(main_sc.combat_hud._aaa_warn_until > main_sc.combat_hud.time_elapsed and main_sc.combat_hud._aaa_hit_until > main_sc.combat_hud.time_elapsed,
		"Riding WSO receives AAA FLAK warning & hit flash when host pilot takes flak")
	main_sc.local_id = 1
	main_sc.local_wso_of = 0

	# Defect 5: _clear_match_entities resets/rebuilds destroyed defenses for rematches
	main_sc._clear_match_entities()
	await physics_frame
	var all_reset := true
	for tur in main_sc._airfield_aaa_turrets:
		if bool(tur.get("destroyed", true)) or float(tur.get("hp", 0.0)) < 45.0:
			all_reset = false
	for bat in main_sc._sam_batteries:
		if bool(bat.get("destroyed", true)) or float(bat.get("hp", 0.0)) < 65.0:
			all_reset = false
	_check(all_reset and not main_sc._airfield_aaa_turrets.is_empty() and not main_sc._sam_batteries.is_empty(),
		"_clear_match_entities() rebuilds all Base AAA & SAM defenses at full HP for rematches")

	# Defect 4: Dedicated server still creates StaticBody3D hitboxes for AAA & SAM
	main_sc.is_dedicated = true
	main_sc._rebuild_airfield_aaa_turrets()
	main_sc._rebuild_sam_batteries()
	await physics_frame
	var ded_aaa_sb := 0
	for tur in main_sc._airfield_aaa_turrets:
		var rn: Node3D = tur.get("root_node")
		if is_instance_valid(rn) and not rn.find_children("*", "StaticBody3D", true, false).is_empty():
			ded_aaa_sb += 1
	var ded_sam_sb := 0
	for bat in main_sc._sam_batteries:
		var rn2: Node3D = bat.get("root_node")
		if is_instance_valid(rn2) and not rn2.find_children("*", "StaticBody3D", true, false).is_empty():
			ded_sam_sb += 1
	_check(ded_aaa_sb == main_sc._airfield_aaa_turrets.size() and ded_sam_sb == main_sc._sam_batteries.size(),
		"Dedicated server creates StaticBody3D hitboxes for all AAA (%d) & SAM (%d) defenses" % [ded_aaa_sb, ded_sam_sb])
	main_sc.is_dedicated = false

	main_sc.queue_free()
	await process_frame

	if _failures > 0:
		printerr("GAUNTLET FAILED: %d checks failed" % _failures)
		quit(1)
	else:
		print("======================================================================")
		print("  ALL AA DEFENSES GAUNTLET CHECKS PASSED CLEANLY!")
		print("======================================================================")
		quit(0)
