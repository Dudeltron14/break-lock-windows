# Run with a graphical backend: godot --path game --script res://test_realism_gunnery.gd
extends SceneTree

const Main = preload("res://main.gd")
const Combat = preload("res://combat.gd")
const DT := 1.0 / 60.0
const ORIGIN := Vector3(0, 450, 0)

class LeadHUD extends CombatHUD:
	var pip := Vector2.INF
	var diamond_drawn := false

	func _draw_lead_indicator(target: Vector2, lead: Vector2, los: bool, palette: Dictionary) -> void:
		pip = lead
		super._draw_lead_indicator(target, lead, los, palette)

	func _draw_target_diamond(proj: Dictionary, info: Dictionary, pid: int, lock_info: Dictionary, pilot_label: String = "", is_ally: bool = false, pal: Dictionary = {}) -> void:
		diamond_drawn = not proj.is_behind and not proj.is_clamped
		super._draw_target_diamond(proj, info, pid, lock_info, pilot_label, is_ally, pal)

var view := SubViewport.new()
var camera := Camera3D.new()
var shooter := Node3D.new()
var target := Node3D.new()
var hud := LeadHUD.new()
var main := Main.new()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_finish("Graphical backend required")
		return
	root.add_child(view)
	view.size = Vector2i(1280, 720)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for node in [camera, shooter, target, hud]:
		view.add_child(node)
	camera.fov = 78.0
	camera.current = true
	shooter.position = ORIGIN
	main.active_game_mode = Main.GameMode.REALISM_TDM
	main.camera = camera
	hud.active_game_mode = Main.GameMode.REALISM_TDM
	var hits := 0
	var hidden := 0
	for fp in [false, true]:
		main.first_person = fp
		main._follow_camera(shooter, 10.0)
		for arche in 6:
			var slot := Combat.get_primary_slot(arche)
			var me := {"node": shooter, "type": arche, "selected_weapon": slot, "team": 1}
			var muzzle: Vector3 = main._weapon_hardpoint_world(me, "guns")
			if muzzle != main._weapon_hardpoint_world(me, "guns"):
				_finish("Pip and the next shot must use the same muzzle")
				return
			var weapon := Combat.primary_config(arche, slot)
			for side in [-1, 1]:
				var velocity := Vector3(side * 150.0, 0, 0)
				target.basis = Basis.looking_at(velocity)
				var enemy := {"node": target, "type": arche, "team": 2, "velocity": velocity, "target_velocity": velocity}
				var players := {1: me, 2: enemy}
				var bot := preload("res://bot_ai.gd").new()
				bot.setup(1, arche, 1, main)
				for distance in [150.0, 400.0, 550.0, 900.0]:
					var start := ORIGIN + Vector3.FORWARD * float(distance)
					target.position = start
					# At expiry the projectile must already have reached the crossing aim point.
					var aim_at_expiry: Vector3 = target.global_transform * Combat.AirframeDamage.aim_center(arche) + velocity * float(weapon.lifetime)
					var reachable: bool = muzzle.distance_to(aim_at_expiry) <= float(weapon.speed) * float(weapon.lifetime)
					enemy.target_position = start
					enemy.target_basis = target.basis
					target.position -= velocity * 0.05 # Render smoothing must not move the aim solution.
					hud.pip = Vector2.INF
					hud.mark_enemy_spotted(2, 20.0)
					hud.update_hud(camera, 1, me, players, [], null, fp, DT, muzzle)
					await RenderingServer.frame_post_draw
					if hud.pip.is_finite() != reachable:
						_finish("Wrong pip visibility: airframe=%d range=%f cockpit=%s" % [arche, distance, fp])
						return
					if not reachable:
						hidden += 1
						continue
					# Invert the position actually drawn on the HUD's 1 km boresight sphere.
					var ray := camera.project_ray_normal(hud.pip)
					var rel := camera.project_ray_origin(hud.pip) - shooter.global_position
					var dot := ray.dot(rel)
					var dir := (rel + ray * (-dot + sqrt(dot * dot + 1000000.0 - rel.length_squared()))).normalized()
					for raw_stick in [false, true]:
						if not _shoot(arche, slot, muzzle, dir, players, start, velocity, raw_stick):
							_finish("Rendered pip missed: airframe=%d range=%f cockpit=%s stick=%s" % [arche, distance, fp, raw_stick])
							return
						hits += 1
				target.position = ORIGIN + Vector3.FORWARD * 150.0
				enemy.team = 1
				if bot.select_target(ORIGIN, Vector3.FORWARD, players, null, null, Main.GameMode.REALISM_TDM) != 0:
					_finish("Realism bot acquired a teammate")
					return
	print("REALISM_GUNNERY_OK hits=%d hidden=%d" % [hits, hidden])
	for mode in [Main.GameMode.URBAN_FFA, Main.GameMode.URBAN_TDM]:
		hud.active_game_mode = mode
		for fp in [false, true]:
			main.first_person = fp
			main._follow_camera(shooter, 10.0)
			for arche in [0, 2]: # Trainer guns and Gripen cannon have different ranges.
				var slot := Combat.get_primary_slot(arche)
				var weapon := Combat.primary_config(arche, slot)
				var reach: float = weapon.speed * weapon.lifetime
				var me := {"node": shooter, "type": arche, "selected_weapon": slot, "team": 1}
				for probe in [Vector2(-20, 0), Vector2(20, 0), Vector2(-20, 100), Vector2(-20, 0)]:
					target.position = ORIGIN + Vector3.FORWARD * (reach + probe.x)
					hud.pip = Vector2.INF
					hud.diamond_drawn = false
					hud.update_hud(camera, 1, me, {1: me, 2: {"node": target, "team": 2, "target_velocity": Vector3.FORWARD * probe.y}}, [], null, fp, DT)
					await RenderingServer.frame_post_draw
					if not hud.diamond_drawn or hud.pip.is_finite() != (probe.x < 0.0 and probe.y == 0.0):
						_finish("ARCADE_LEAD_RANGE_FAIL mode=%d cockpit=%s slot=%d range_offset=%f receding=%f" % [mode, fp, slot, probe.x, probe.y])
						return
	print("ARCADE_LEAD_RANGE_OK")
	_finish()

func _shoot(arche: int, slot: int, muzzle: Vector3, direction: Vector3, players: Dictionary, start: Vector3, velocity: Vector3, raw_stick: bool) -> bool:
	var combat := Combat.new()
	combat.realism_mode = true
	combat.register_player(1, arche)
	combat.register_player(2, arche)
	target.position = start
	players[2].hp = combat.get_state(2).hp
	players[2].destroyed = false
	var shot := combat.fire_primary(1, muzzle, direction, raw_stick, players, null, slot)
	if not shot.success or shot.hit_player_id != 0:
		return false
	for step in range(1, 181):
		if combat.active_projectiles.is_empty():
			return false
		players[2].projectile_previous_position = target.position
		target.position = start + velocity * (step * DT)
		for event in combat.update_projectiles(DT, null, players):
			if event.event == "bullet_hit" and event.hit_player_id == 2:
				return event.component >= 0 and event.damage > 0.0
	return false

func _finish(error: String = "") -> void:
	main.free()
	if not error.is_empty():
		push_error(error)
	quit(int(not error.is_empty()))
