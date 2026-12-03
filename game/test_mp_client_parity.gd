extends SceneTree

const PORT := 7449
const Damage = preload("res://airframe_damage.gd")

func _initialize() -> void:
	call_deferred("_run")

func _fail(role: String, msg: String) -> void:
	push_error("MP_PARITY_FAIL [%s] %s" % [role, msg])
	quit(1)

func _run() -> void:
	var role := "host"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
	if role == "host":
		await _run_host()
	else:
		await _run_client()

func _run_host() -> void:
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.active_game_mode = scene.GameMode.REALISM_TDM
	scene.bot_count = 0
	scene.model_choice = 0 # F-16 (GUNS)
	scene._host_create_lobby(PORT)
	print("HOST_READY port=%d" % PORT)

	# Wait for 1 real ENet client to join lobby
	var client_id := 0
	for _w in 300:
		await physics_frame
		var peers := scene.multiplayer.get_peers()
		if not peers.is_empty():
			client_id = int(peers[0])
			break
	if client_id == 0:
		_fail("host", "timed out waiting for ENet client to connect")
		return
	# Give client a few frames to submit plane choice (F/A-18F = 1)
	for _f in 20:
		await physics_frame
	# Verify real ENet peer ID is NOT misnamed as a Bot
	var pname: String = scene._get_pilot_name(client_id)
	if pname.begins_with("Bot "):
		_fail("host", "real ENet client peer_id=%d misnamed as %s" % [client_id, pname])
		return
	scene._host_start_lobby_match()

	# Wait until both players are spawned in match
	for _w2 in 300:
		await physics_frame
		if scene.session_phase == scene.SessionPhase.IN_MATCH and scene.players.has(1) and scene.players.has(client_id):
			break
	if not scene.players.has(client_id):
		_fail("host", "client never spawned into match")
		return

	# Let initial runway spawn + takeoff countdown toast reach client
	for _f2 in 45:
		await physics_frame
	scene.takeoff_countdown = 0.0

	# Move both airborne at safe speed so both can fire primary weapons & test gear/reload
	var p_host: Dictionary = scene.players[1]
	var p_cli: Dictionary = scene.players[client_id]
	p_host.node.position = Vector3(0.0, 500.0, 200.0)
	p_host.node.basis = Basis.IDENTITY
	p_host.velocity = Vector3(0.0, 0.0, -90.0)
	p_host.speed = 90.0
	p_host["on_ground"] = false
	p_host["gear_deployed"] = false
	p_host["gear_progress"] = 0.0

	p_cli.node.position = Vector3(30.0, 500.0, 200.0)
	p_cli.node.basis = Basis.IDENTITY
	p_cli.velocity = Vector3(0.0, 0.0, -90.0)
	p_cli.speed = 90.0
	p_cli["on_ground"] = false
	p_cli["gear_deployed"] = false
	p_cli["gear_progress"] = 0.0
	# A real server projectile strikes the remote player's left wing. The HUD must
	# get the resulting damage from the authority snapshot, not from its tracer.
	var wing := AABB()
	for zone in Damage.zones(1):
		var box: AABB = zone[1]
		if zone[0] == 1 and box.get_center().x < wing.get_center().x:
			wing = box
	var muzzle: Vector3 = p_cli.node.position + wing.get_center() + Vector3(0, 6, -0.8)
	scene.combat_manager.fire_primary(1, muzzle, Vector3.DOWN, false, scene.players, null)

	# Host fires primary guns for 15 frames so client receives host bullet tracers
	for _fire in 15:
		p_host.fire_primary = true
		p_host.input_age = 0.0
		await physics_frame
	p_host.fire_primary = false

	# Keep server ticking while client runs its firing, reload, and gear checks
	for _hold in 240:
		if not scene.players.has(client_id):
			break
		# Keep client airborne & steady
		p_cli.node.position.y = maxf(450.0, p_cli.node.position.y)
		await physics_frame

	print("HOST_PASS peer_id=%d pilot_name=%s" % [client_id, pname])
	quit(0)

func _run_client() -> void:
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.model_choice = 1 # F/A-18F (CANNONS primary, slot 1)
	scene._join("127.0.0.1", PORT)

	# Wait for the shared in-flight HUD to receive the client's spawn snapshot.
	var hud: Dictionary = {}
	for _w in 400:
		await physics_frame
		if scene.local_id > 1 and scene.visuals.has(scene.local_id) and scene.combat_hud.visible:
			hud = scene.combat_hud.get_last_cockpit_hud_snapshot()
			if not hud.is_empty():
				break
	if hud.is_empty():
		_fail("client", "never received shared in-flight HUD")
		return

	# Check runway spawn parity: kbm_throttle reset to 0.0, weapon synced to CANNONS (1), toast received
	var my_v: Dictionary = scene.visuals[scene.local_id]
	if scene.local_weapon_slot != 1:
		_fail("client", "expected local_weapon_slot=1 (CANNONS) for F/A-18F, got %d" % scene.local_weapon_slot)
		return
	if not ("POWER " in hud.flight_readout[2] and "BOOST " in hud.flight_readout[2] and float(hud.speed.speed_mph) >= 0.0 and "REALISM TDM" in hud.flight_readout[0]) or scene.status.visible:
		_fail("client", "shared HUD missing parity fields or legacy status bar still visible: %s" % [hud.flight_readout])
		return
	print("CLIENT_CHECK_1_PASS: shared HUD has power/boost/speed/REALISM TDM & CANNONS slot synced")

	# Pause local keyboard polling in headless test so our explicit send_controls RPCs aren't overwritten by unpressed mouse
	scene.set_physics_process(false)
	# Client fires its own cannons via real ENet send_controls -> server fires & replicates bullets back via _spawn_client_bullet_rpc
	var saw_bullets := false
	for _cf in 60:
		scene.send_controls.rpc_id(1, 0.0, 0.0, 0.0, 0.5, false, false, false, false, true)
		await process_frame
		if not scene.client_bullets.is_empty() or not scene.projectile_visuals.is_empty():
			saw_bullets = true
			break
	scene.send_controls.rpc_id(1, 0.0, 0.0, 0.0, 0.5, false, false, false, false, false)
	if not saw_bullets:
		_fail("client", "joining client NEVER saw bullets replicated from server!")
		return
	print("CLIENT_CHECK_2_PASS: joining client received & rendered live bullet tracers (count=%d)" % scene.client_bullets.size())

	# Request Realism TDM reload after firing rounds
	scene.request_reload.rpc_id(1)
	var saw_reload := false
	for _rw in 90:
		await physics_frame
		my_v = scene.visuals.get(scene.local_id, {})
		if float(my_v.get("reload_timer", 0.0)) > 0.0 or "RELOADING" in scene._hud_toast_text:
			saw_reload = true
			break
	if not saw_reload:
		_fail("client", "joining client never received reload state/toast in Realism TDM")
		return
	print("CLIENT_CHECK_3_PASS: joining client cannon fire + Realism TDM reload toast & timer verified")

	# Wait until client is airborne (moved by host) and keep speed safely below 300 mph for gear deploy check
	for _aw in 60:
		await physics_frame
		my_v = scene.visuals.get(scene.local_id, {})
		if not bool(my_v.get("on_ground", true)):
			break
	# Request gear deploy while airborne -> must receive either gear_deployed=true + LANDING GEAR toast OR GEAR OVERSPEED toast
	scene.request_toggle_gear.rpc_id(1)
	var saw_gear := false
	for _gw in 90:
		await physics_frame
		my_v = scene.visuals.get(scene.local_id, {})
		if (bool(my_v.get("gear_deployed", false)) and "LANDING GEAR" in scene._hud_toast_text) or ("GEAR OVERSPEED" in scene._hud_toast_text):
			saw_gear = true
			break
	if not saw_gear:
		_fail("client", "joining client never received gear state/toast (og=%s gd=%s spd=%.1f toast='%s')" % [str(my_v.get("on_ground")), str(my_v.get("gear_deployed")), float(my_v.get("speed", 0.0)), scene._hud_toast_text])
		return
	print("CLIENT_CHECK_4_PASS: joining client landing gear deploy & HUD toast parity verified")
	for _w in 90:
		hud = scene.combat_hud.get_last_cockpit_hud_snapshot()
		if hud.get("component_damage", {}).has(1):
			break
		await physics_frame
	var component_damage: Dictionary = hud.get("component_damage", {})
	if component_damage.size() != 1 or not component_damage.has(1) or not (float(my_v.hp) < float(my_v.max_hp) and float(my_v.max_hp) > 120.0):
		_fail("client", "real projectile's left-wing damage and Realism HP did not reach the shared HUD")
		return
	scene._toggle_camera()
	await process_frame
	await process_frame
	if scene.combat_hud.get_last_cockpit_hud_snapshot().get("component_damage", {}) != component_damage:
		_fail("client", "component diagram lost damage during camera toggle")
		return
	print("CLIENT_CHECK_5_PASS: authoritative left-wing hit and both camera views agree")
	print("MP_CLIENT_PARITY ALL 5 LOCAL ENET CHECKS PASSED")
	quit(0)
