extends SceneTree

const CombatHUD = preload("res://combat_hud.gd")
const CombatManager = preload("res://combat.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var cm := CombatManager.new()
	cm.register_player(1, CombatManager.Archetype.TRAINER)
	cm.register_player(2, CombatManager.Archetype.BRAWLER)

	var cases := [
		{"name": "crossing_guns_500m", "slot": CombatManager.WeaponSlot.GUNS, "pos": Vector3(0, 300, -500), "vel": Vector3(140, 0, 0)},
		{"name": "crossing_cannons_500m", "slot": CombatManager.WeaponSlot.CANNONS, "pos": Vector3(0, 300, -500), "vel": Vector3(140, 0, 0)},
		{"name": "oblique_guns_800m", "slot": CombatManager.WeaponSlot.GUNS, "pos": Vector3(-250, 420, -760), "vel": Vector3(110, -25, -80)},
		{"name": "receding_cannons_350m", "slot": CombatManager.WeaponSlot.CANNONS, "pos": Vector3(40, 280, -350), "vel": Vector3(60, 15, -130)},
		{"name": "approaching_guns_650m", "slot": CombatManager.WeaponSlot.GUNS, "pos": Vector3(120, 310, -650), "vel": Vector3(-90, 10, 120)},
	]

	var shooter_pos := Vector3(0, 300, 0)
	for c in cases:
		cm.active_projectiles.clear()
		cm.get_state(1).gun_heat = 0.0
		cm.get_state(1).is_overheated = false
		var cfg: Dictionary = CombatManager.ARCHETYPE_CONFIGS[CombatManager.Archetype.TRAINER]
		var w_cfg: Dictionary = cfg.cannons if c.slot == CombatManager.WeaponSlot.CANNONS else cfg.guns
		var speed: float = float(w_cfg.speed)
		var t_pos: Vector3 = c.pos
		var t_vel: Vector3 = c.vel

		var lead: Vector3 = CombatHUD.calculate_lead_point(shooter_pos, t_pos, t_vel, speed)
		var aim_dir: Vector3 = (lead - shooter_pos).normalized()

		# Verify analytical intercept equation: |lead - shooter_pos| / speed == t_hit and t_pos + t_vel * t_hit == lead
		var t_hit: float = (lead - shooter_pos).length() / speed
		var target_at_hit: Vector3 = t_pos + t_vel * t_hit
		var analytic_err: float = target_at_hit.distance_to(lead)
		if analytic_err > 0.05:
			push_error("LEAD_FAIL %s analytic error=%.4fm" % [c.name, analytic_err])
			quit(1)
			return

		# Verify physical bullet fired from CombatManager actually hits moving target!
		var all_players := {
			1: {"p": shooter_pos, "destroyed": false, "hp": 100.0, "armor_reduction": 0.0},
			2: {"p": t_pos, "destroyed": false, "hp": 220.0, "armor_reduction": 0.0},
		}
		var res: Dictionary = cm.fire_primary(1, shooter_pos, aim_dir, false, all_players, null, c.slot)
		if not res.success:
			push_error("LEAD_FAIL %s fire_primary failed" % c.name)
			quit(1)
			return
		var hit := (int(res.hit_player_id) == 2)
		var dt := 1.0 / 60.0
		for _step in 150:
			if hit:
				break
			all_players[2].p = Vector3(all_players[2].p) + t_vel * dt
			var events := cm.update_projectiles(dt, null, all_players)
			for ev in events:
				if ev.get("event") == "bullet_hit" and int(ev.get("hit_player_id", 0)) == 2:
					hit = true
					break
		if not hit:
			push_error("LEAD_FAIL %s simulated bullet missed moving target (t_hit=%.3fs)" % [c.name, t_hit])
			quit(1)
			return
		print("LEAD_CASE_PASS %s speed=%.0f t_hit=%.3fs err=%.4fm" % [c.name, speed, t_hit, analytic_err])

	print("LEAD_MATH_TEST ALL 5 BALLISTIC INTERCEPT CASES PASSED")
	quit(0)
