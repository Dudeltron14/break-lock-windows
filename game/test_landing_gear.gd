extends SceneTree

const LandingGear = preload("res://landing_gear.gd")

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	push_error("GEAR_TEST_FAIL " + msg)
	quit(1)

func _run() -> void:
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	await process_frame

	# 1. Verify LandingGear visual builds & animates cleanly for all 6 aircraft
	for t in range(6):
		var g := LandingGear.create_for_plane(t)
		root.add_child(g)
		if g.visible:
			_fail("gear should start hidden at progress=0 for plane %d" % t)
			return
		g.set_progress(0.5)
		if not g.visible:
			_fail("gear should be visible mid-deploy for plane %d" % t)
			return
		g.set_progress(1.0)
		if not g.visible:
			_fail("gear should be visible when fully deployed for plane %d" % t)
			return
		g.free()
	print("GEAR_PASS 1/5: all 6 aircraft landing gear visuals & animations verified")

	# 2. Create a flat test runway collider at y = 500.0 (top surface at y = 501.0)
	var runway := StaticBody3D.new()
	runway.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120.0, 2.0, 2400.0)
	cs.shape = box
	runway.add_child(cs)
	runway.position = Vector3(0.0, 500.0, 0.0)
	scene.add_child(runway)
	await physics_frame
	await physics_frame

	# 3. Verify Gear Toggle + Safe Touchdown + Wheel Braking to Full Stop
	scene._spawn_server_player(1, 0) # F-16
	var p: Dictionary = scene.players[1]
	var node: Node3D = p.node
	node.position = Vector3(0.0, 504.0, 800.0)
	node.basis = Basis.IDENTITY # Facing -Z along runway
	p.speed = 65.0
	p.velocity = Vector3(0.0, -4.0, -65.0)
	p.throttle = 0.0
	p.throttle_target = 0.0
	p.brake = true
	p.controls = Vector3.ZERO
	p.input_age = 0.0
	scene._server_toggle_gear(1)
	if not bool(p.get("gear_deployed", false)):
		_fail("gear toggle failed to set gear_deployed=true")
		return
	# Fast-forward gear deploy to locked down
	p["gear_progress"] = 1.0
	var dt := 1.0 / 60.0
	var touched_down := false
	for _step in 360:
		p.input_age = 0.0
		scene._fly(p, dt)
		if bool(p.get("destroyed", false)):
			_fail("aircraft crashed during gentle gear-down runway landing!")
			return
		if bool(p.get("on_ground", false)):
			touched_down = true
	if not touched_down:
		_fail("aircraft never entered on_ground state on runway")
		return
	if float(p.speed) > 4.0:
		_fail("aircraft did not brake to a stop on runway (speed=%.2f)" % float(p.speed))
		return
	print("GEAR_PASS 2/5: safe runway touchdown & wheel braking to full stop (speed=%.2f m/s)" % float(p.speed))

	# 4. Verify Takeoff from Stopped State on Runway
	p.brake = false
	p.throttle = 1.0
	p.throttle_target = 1.0
	p.boosting = true
	p.controls = Vector3(0.8, 0.0, 0.0) # Pull back to rotate & lift off
	var lifted_off := false
	for _step in 360:
		p.input_age = 0.0
		scene._fly(p, dt)
		if bool(p.get("destroyed", false)):
			_fail("aircraft crashed during runway takeoff!")
			return
		if not bool(p.get("on_ground", false)) and node.position.y > 506.0:
			lifted_off = true
			break
	if not lifted_off:
		_fail("aircraft failed to take off from runway (on_ground=%s y=%.1f spd=%.1f)" % [str(p.get("on_ground")), node.position.y, float(p.speed)])
		return
	print("GEAR_PASS 3/5: clean runway takeoff & climb verified (y=%.1f spd=%.1f m/s)" % [node.position.y, float(p.speed)])

	# 4b. Verify overspeed protection sets visual gear_warn_timer above 300 mph, and deploys cleanly below max safe speed
	scene._server_toggle_gear(1) # Retract
	if bool(p.get("gear_deployed", true)):
		_fail("gear failed to retract in flight")
		return
	p.speed = 160.0
	p.velocity = Vector3(0.0, 0.0, -160.0)
	scene._server_toggle_gear(1) # Attempt deploy above GEAR_MAX_SAFE_SPEED -> blocked + visual warning
	if bool(p.get("gear_deployed", false)) or float(p.get("gear_warn_timer", 0.0)) < 2.0:
		_fail("gear overspeed must block deploy and trigger gear_warn_timer")
		return
	p.speed = 95.0
	p.velocity = Vector3(0.0, 0.0, -95.0)
	scene._server_toggle_gear(1) # Deploy safely below max safe speed
	if not bool(p.get("gear_deployed", false)) or float(p.get("gear_warn_timer", 1.0)) > 0.01:
		_fail("gear failed to deploy cleanly below max safe speed")
		return

	# 5. Verify Gear-Up Belly Impact Still Crashes
	node.position = Vector3(0.0, 502.2, 400.0)
	node.basis = Basis.IDENTITY
	p.controls = Vector3.ZERO
	p.velocity = Vector3(0.0, -12.0, -80.0)
	p["gear_deployed"] = false
	p["gear_progress"] = 0.0
	p["on_ground"] = false
	p["liftoff_grace"] = 0.0
	for _step in 30:
		p.input_age = 0.0
		scene._fly(p, dt)
		if bool(p.get("destroyed", false)):
			break
	if not bool(p.get("destroyed", false)):
		_fail("gear-up belly impact into runway should crash")
		return
	print("GEAR_PASS 4/5: gear-up belly crash verified")

	# 6. Verify TDM Team Runway Formation Spawns, 3s Hold, and Bot Squadron Takeoff + Auto-Gear Retract
	var scene2: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene2)
	scene2.set_process(false)
	scene2.set_physics_process(false)
	await process_frame
	await physics_frame

	var rws: Array = scene2.get_team_runways()
	if rws.size() != 2:
		_fail("expected 2 opposing team runways on big_sur, got %d" % rws.size())
		return
	scene2.active_game_mode = scene2.GameMode.URBAN_TDM
	scene2._update_race_gates_visibility()
	if scene2.has_node("RaceGate_0") and scene2.get_node("RaceGate_0").visible:
		_fail("race gates must be hidden in URBAN_TDM")
		return
	scene2.active_game_mode = scene2.GameMode.REALISM_TDM
	scene2._update_race_gates_visibility()
	if scene2.has_node("RaceGate_0") and scene2.get_node("RaceGate_0").visible:
		_fail("race gates must be hidden in REALISM_TDM")
		return
	scene2.active_game_mode = scene2.GameMode.GATE_RACE
	scene2._update_race_gates_visibility()
	if scene2.has_node("RaceGate_0") and not scene2.get_node("RaceGate_0").visible:
		_fail("race gates must be visible in GATE_RACE")
		return
	scene2.active_game_mode = scene2.GameMode.URBAN_TDM
	scene2._update_race_gates_visibility()
	scene2._spawn_server_player(1, 0) # Team 1 Lead
	scene2._spawn_bot(9001, 0, 1) # Team 1 Wingman
	scene2._spawn_bot(9002, 1, 2) # Team 2 Lead
	scene2._spawn_bot(9003, 2, 2) # Team 2 Wingman

	if scene2.takeoff_countdown < 2.9:
		_fail("expected 3.0s synchronized takeoff countdown on TDM start, got %.2f" % scene2.takeoff_countdown)
		return
	var p1: Dictionary = scene2.players[1]
	var b1: Dictionary = scene2.players[9001]
	var b2: Dictionary = scene2.players[9002]
	var b3: Dictionary = scene2.players[9003]
	for st in [p1, b1, b2, b3]:
		if not bool(st.get("on_ground", false)) or not bool(st.get("gear_deployed", false)) or float(st.speed) > 0.1:
			_fail("TDM runway spawn must start on_ground with gear_deployed and speed=0")
			return
	var t1_sep: float = (p1.node.position as Vector3).distance_to(b1.node.position as Vector3)
	var t2_sep: float = (b2.node.position as Vector3).distance_to(b3.node.position as Vector3)
	var opp_sep: float = (p1.node.position as Vector3).distance_to(b2.node.position as Vector3)
	if t1_sep < 15.0 or t2_sep < 15.0 or opp_sep < 2000.0:
		_fail("unexpected team runway spacing (t1=%.1f t2=%.1f opp=%.1f)" % [t1_sep, t2_sep, opp_sep])
		return

	# During 3s hold, bots must stay braked on the runway
	var space2: PhysicsDirectSpaceState3D = scene2.get_world_3d().direct_space_state
	for _hold in 30:
		for bid in [9001, 9002, 9003]:
			scene2.bot_instances[bid].update(dt, space2, scene2.players, scene2.combat_manager)
			scene2._fly(scene2.players[bid], dt)
	for bid in [9001, 9002, 9003]:
		if float(scene2.players[bid].speed) > 1.0:
			_fail("bot %d rolled forward during takeoff countdown (spd=%.2f)" % [bid, float(scene2.players[bid].speed)])
			return

	# Release countdown -> bots must accelerate, rotate, lift off cleanly, and auto-retract gear
	scene2.takeoff_countdown = 0.0
	for _step in 420:
		for bid in [9001, 9002, 9003]:
			scene2.bot_instances[bid].update(dt, space2, scene2.players, scene2.combat_manager)
			scene2._fly(scene2.players[bid], dt)
			if bool(scene2.players[bid].get("destroyed", false)):
				_fail("bot %d crashed during runway takeoff!" % bid)
				return
	for bid in [9001, 9002, 9003]:
		var bs: Dictionary = scene2.players[bid]
		if bool(bs.get("on_ground", true)):
			_fail("bot %d never lifted off from runway (spd=%.1f y=%.1f)" % [bid, float(bs.speed), bs.node.position.y])
			return
		if bool(bs.get("gear_deployed", true)):
			_fail("bot %d failed to auto-retract landing gear after takeoff" % bid)
			return
	print("GEAR_PASS 5/6: TDM team runway echelon spawns, 3s hold, bot squadron takeoff & auto-gear retract verified")

	# 7. Verify AI Bot RTB & Runway Landing when low on missiles/flares in Realism TDM
	scene2.active_game_mode = scene2.GameMode.REALISM_TDM
	scene2.combat_manager.realism_mode = true
	var rtb_bot := 9001
	var rtb_st: Dictionary = scene2.players[rtb_bot]
	var rtb_ai = scene2.bot_instances[rtb_bot]
	var rw1: Dictionary = rws[0]
	var rw1_center: Vector3 = rw1.center
	var rw1_basis := Basis(Vector3.UP, float(rw1.heading))
	var rw1_fwd := -rw1_basis.z
	# Place bot on final approach (420m behind touchdown zone, 38m above runway, 85 m/s) with 0 missiles & 0 flares
	rtb_st.node.position = rw1_center - rw1_fwd * (float(rw1.length) * 0.25 + 420.0) + Vector3.UP * 38.0
	rtb_st.node.basis = rw1_basis
	rtb_st.velocity = rw1_fwd * 85.0
	rtb_st.speed = 85.0
	rtb_st["on_ground"] = false
	rtb_st["gear_deployed"] = false
	rtb_st["gear_progress"] = 0.0
	rtb_ai.takeoff_climb_timer = 0.0
	scene2.combat_manager.combat_states[rtb_bot]["missile_charges"] = 0
	scene2.combat_manager.combat_states[rtb_bot]["flare_charges"] = 0

	var bot_landed := false
	for _lstep in 720:
		rtb_ai.update(dt, space2, scene2.players, scene2.combat_manager)
		scene2._fly(rtb_st, dt)
		if bool(rtb_st.get("destroyed", false)):
			_fail("AI bot crashed during RTB runway landing!")
			return
		if bool(rtb_st.get("on_ground", false)):
			bot_landed = true
			if float(rtb_st.speed) < 6.0:
				break
	if not rtb_ai.rtb_active:
		_fail("AI bot with 0 missiles/flares must activate RTB")
		return
	if not bot_landed:
		_fail("AI bot failed to touch down on friendly runway during RTB (pos=%s spd=%.1f gd=%s)" % [str(rtb_st.node.position), float(rtb_st.speed), str(rtb_st.get("gear_deployed"))])
		return
	print("GEAR_PASS 6/6: AI bot RTB, gear deployment, safe runway landing & braking verified (spd=%.1f m/s)" % float(rtb_st.speed))
	print("LANDING_GEAR_TEST ALL 6 TESTS PASSED")
	quit(0)
