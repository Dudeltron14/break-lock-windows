extends SceneTree

const Combat = preload("res://combat.gd")
const Damage = preload("res://airframe_damage.gd")
const CENTER := Vector3(0, 200, 0)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(10.0).timeout.connect(func() -> void: quit(1))
	assert(Damage.self_check())
	var cm := Combat.new()
	cm.realism_mode = true
	cm.register_player(1, 0)
	cm.register_player(2, 0)
	cm.register_player(3, 0)
	var pose := Basis(Vector3.UP, PI / 2.0)
	var players := {3: {"p": CENTER - Vector3.UP * 20.0, "basis": pose, "type": 0, "hp": cm.get_state(3).hp}, 2: {"p": CENTER, "basis": pose, "type": 0, "hp": cm.get_state(2).hp}}
	# Over the outboard wing skin, clear of wingtip rail and neighboring boxes.
	var pt := Vector3(-1.50, -0.22, 1.10)
	var origin := CENTER + pose * (pt + Vector3.UP * 70.0)
	var full: float = players[2].hp
	var shot := cm.fire_primary(1, origin, Vector3.DOWN, false, players, null)
	assert(shot.success and shot.hit_player_id == 0 and players[2].hp == full, "Realism bullets must not damage at launch")
	var events := cm.update_projectiles(0.12, null, players)
	assert(events.size() == 1 and events[0].event == "bullet_hit" and events[0].hit_player_id == 2)
	var expected_hit := CENTER + pose * (pt + Vector3.UP * 0.95)
	assert(events[0].component == 1 and Vector3(events[0].pos).distance_to(expected_hit) < 0.001, "Wrong contact: %s expected at %s" % [events[0], expected_hit])
	assert(players[2].hp == full - shot.damage * 0.5 and players[3].hp == full, "Only the first component is hit and wings take less hull damage")
	assert(cm.get_state(2).component_damage.size() == 1 and not cm.has_serious_component_damage(2))
	assert(cm.update_projectiles(0.12, null, players).is_empty())
	assert(cm.needs_rearm_or_repair(2))
	cm.rearm_and_repair(2)
	assert(cm.get_state(2).component_damage.is_empty() and not cm.needs_rearm_or_repair(2))

	# Cross between endpoint poses; only relative-motion sweep can see the hit.
	players.erase(3)
	players[2].basis = Basis.IDENTITY
	players[2].p = CENTER + Vector3.RIGHT * 10.0
	players[2].projectile_previous_position = CENTER - Vector3.RIGHT * 10.0
	cm.fire_primary(1, CENTER + Vector3.FORWARD * 60.0, Vector3.BACK, false, players, null)
	events = cm.update_projectiles(120.0 / float(cm.active_projectiles[0].speed), null, players)
	assert(events.size() == 1 and events[0].event == "bullet_hit", "Moving target crossed the swept bullet")
	for attacker in [1, 0]: # Rocket pod plus an unguided missile (no proximity fuse).
		cm.register_player(1, attacker)
		cm.rearm_and_repair(2)
		players[2].hp = full
		players[2].destroyed = false
		var launch := CENTER + Vector3(0, -0.25, -8)
		assert(cm.fire_secondary(1, launch, Vector3.BACK, Vector3.ZERO, players).success)
		cm.active_projectiles.resize(1) # Isolate one actual round from the rocket salvo.
		var round := cm.active_projectiles[0]
		round.position = launch # Remove randomized rocket spawn offset for a deterministic pass.
		round.velocity = Vector3.BACK * 240.0
		round["tracking_lost"] = true
		events = cm.update_projectiles(16.0 / 240.0, null, players)
		assert(events.size() == 1 and int(events[0].get("component", -1)) >= 0, "Moving target crossed secondary projectile from airframe %d: %s" % [attacker, events])

	players[2].p = CENTER
	players[2].erase("projectile_previous_position")
	players[2].hp = full
	players[2].destroyed = false
	cm.rearm_and_repair(2)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 20, 1)
	shape.shape = box
	wall.add_child(shape)
	wall.position = CENTER + Vector3.FORWARD * 25.0
	root.add_child(wall)
	await physics_frame
	await physics_frame
	cm.fire_primary(1, CENTER + Vector3.FORWARD * 60.0, Vector3.BACK, false, players, wall.get_world_3d().direct_space_state)
	events = cm.update_projectiles(0.12, wall.get_world_3d().direct_space_state, players)
	assert(events.any(func(e: Dictionary) -> bool: return e.event == "bullet_wall"))
	assert(players[2].hp == full and cm.get_state(2).component_damage.is_empty())

	cm.fire_primary(1, CENTER + Vector3(0, 4, -60), Vector3.BACK, false, players, null)
	events = cm.update_projectiles(0.12, null, players)
	assert(events.size() == 1 and events[0].event == "bullet_whiz" and players[2].hp == full)
	cm.active_projectiles.clear()

	for arche in 6:
		for proximity_only in [false, true]:
			cm.register_player(2, arche)
			players[2].type = arche
			players[2].hp = cm.get_state(2).max_hp
			cm.rearm_and_repair(1)
			cm.get_state(1).lock_state = Combat.LockState.LOCKED
			cm.get_state(1).lock_target_id = 2
			var launch := CENTER + Vector3(0, -0.5 if not proximity_only else 6, -5)
			assert(cm.fire_secondary(1, launch, Vector3.BACK, Vector3.BACK * 400, players).success)
			events = cm.update_projectiles(0.025, null, players)
			assert(events.size() == 1 and events[0].event == "missile_hit" and not events[0].killed, "Standard missile must not kill full hull")
			assert(cm.get_state(2).component_damage.is_empty() == proximity_only, "Misclassified missile hit (airframe %d, proximity only %s)" % [arche, proximity_only])
			assert(cm.has_serious_component_damage(2) != proximity_only)

	cm.realism_mode = false
	cm.register_player(2, 0)
	players[2].type = 0
	players[2].hp = cm.get_state(2).hp
	var legacy := cm.fire_primary(1, CENTER + Vector3.FORWARD * 60.0, Vector3.BACK, false, players, null)
	assert(legacy.hit_player_id == 2 and players[2].hp == 60.0 - legacy.damage and cm.get_state(2).component_damage.is_empty())
	if not await _check_runway_service():
		quit(1)
		return
	print("COMPONENT_DAMAGE_OK")
	quit()

func _check_runway_service() -> bool:
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	await physics_frame
	await physics_frame
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	assert(peer.create_server(0) == OK)
	scene.multiplayer.multiplayer_peer = peer
	scene.active_game_mode = scene.GameMode.REALISM_TDM
	scene.session_phase = scene.SessionPhase.IN_MATCH
	var cm: CombatManager = scene.combat_manager
	var rw: Dictionary = scene.get_team_runways()[0]
	const STEP := 1.0 / 60.0
	var touchdown: Vector3 = rw.center + Vector3.BACK * float(rw.length) * 0.25
	var saw_go_around := false
	for trial in 18:
		var arche := trial % 6
		var scenario := floori(trial / 6.0)
		var approach: Vector3 = touchdown + [Vector3(0, 5.0, 75), Vector3(0, 110, 1500), Vector3(900, 140, 1000)][scenario]
		var velocity: Vector3 = [Vector3(0, -3, -55), Vector3(0, 0, -115), Vector3(-105, 0, -25)][scenario]
		scene._spawn_bot(101, arche, 1)
		var p: Dictionary = scene.players[101]
		var bot: Variant = scene.bot_instances[101]
		p.node.position = approach
		var basis := Basis.IDENTITY if scenario == 0 else Basis.looking_at(velocity)
		p.node.basis = basis
		p.on_ground = false
		p.velocity = velocity
		p.speed = p.velocity.length()
		p.throttle = 0.14 if scenario == 0 else 0.55
		p.gear_deployed = scenario == 0
		p.gear_progress = float(p.gear_deployed)
		cm.apply_damage(101, 5.0, scene.players, 0, Damage.Component.LEFT_WING)
		scene._physics_process(STEP)
		assert(not bot.rtb_active, "Minor damage must not force RTB")
		cm.rearm_and_repair(101)
		p.hp = p.max_hp
		p.node.position = approach
		p.node.basis = basis
		p.on_ground = false
		p.velocity = velocity
		p.speed = p.velocity.length()
		p.throttle = 0.14 if scenario == 0 else 0.55
		p.gear_deployed = scenario == 0
		p.gear_progress = float(p.gear_deployed)
		cm.apply_damage(101, 35.0, scene.players, 0, Damage.Component.LEFT_WING)
		cm.apply_damage(101, 30.0, scene.players, 0, Damage.Component.LEFT_ENGINE)
		cm.apply_damage(101, 26.0, scene.players, 0, Damage.Component.TAIL)
		var service_secs := 0.0
		for i in 9000:
			scene._physics_process(STEP)
			saw_go_around = saw_go_around or bot.rtb_go_around
			assert(not p.destroyed, "Damaged airframe %d crashed on approach %d" % [arche, scenario])
			if i == 0:
				assert(bot.rtb_active, "Serious damage must trigger RTB")
			if p.on_ground and p.speed < 1.5 and not scene._is_on_friendly_runway(p.node.position, 1).is_empty():
				service_secs += STEP
			if cm.get_state(101).component_damage.is_empty():
				break
		assert(service_secs >= 0.95 and cm.get_state(101).component_damage.is_empty(), "Airframe %d did not finish runway service on approach %d (secs=%.2f)" % [arche, scenario, service_secs])
		scene._remove_bot(101)
	assert(saw_go_around, "At least one missed final must go around and recover")
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer.close()
	return true
