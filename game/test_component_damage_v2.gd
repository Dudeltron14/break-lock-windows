extends SceneTree

const Damage = preload("res://airframe_damage.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(45.0).timeout.connect(func() -> void:
		printerr("TIMEOUT in test_component_damage_v2")
		quit(1)
	)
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
	const STEP := 1.0 / 60.0

	# 1. Verify Upgrade 2: Aerodynamic Drag, Lift Loss & Engine Thrust Loss + Boost Lockout
	scene._spawn_bot(201, 0, 1) # Single-engine F-16
	var p_clean: Dictionary = scene.players[201]
	p_clean.node.position = Vector3(0, 600, 0)
	p_clean.node.basis = Basis.IDENTITY
	p_clean.on_ground = false
	p_clean.velocity = Vector3(0, 0, -140.0)
	p_clean.speed = 140.0
	p_clean.throttle = 1.0
	p_clean.throttle_target = 1.0
	p_clean.boosting = true
	p_clean.boost = 1.0
	p_clean.controls = Vector3.ZERO
	for _i in 30:
		scene._fly(p_clean, STEP)
	var clean_speed: float = p_clean.velocity.length()
	var clean_y: float = p_clean.node.position.y

	# Reset and apply heavy wing + engine + fuselage wear (< 0.98 so not sheared)
	p_clean.node.position = Vector3(0, 600, 0)
	p_clean.node.basis = Basis.IDENTITY
	p_clean.velocity = Vector3(0, 0, -140.0)
	p_clean.speed = 140.0
	p_clean.throttle = 1.0
	p_clean.throttle_target = 1.0
	p_clean.boosting = true
	p_clean.boost = 1.0
	var cs201: Dictionary = cm.get_state(201)
	cs201["component_damage"] = {
		Damage.Component.LEFT_WING: 0.75,
		Damage.Component.RIGHT_WING: 0.75,
		Damage.Component.LEFT_ENGINE: 0.92, # Dead single engine -> boost locked out & harsh thrust drop
		Damage.Component.FUSELAGE: 0.70,
	}
	for _i in 30:
		scene._fly(p_clean, STEP)
	var dmg_speed: float = p_clean.velocity.length()
	var dmg_y: float = p_clean.node.position.y
	print("UPGRADE_2_PHYSICS clean_spd=%.2f dmg_spd=%.2f clean_y=%.2f dmg_y=%.2f" % [clean_speed, dmg_speed, clean_y, dmg_y])
	assert(dmg_speed < clean_speed - 8.0, "Damaged engine + wing/fuselage drag must sharply reduce airspeed")
	assert(dmg_y < clean_y - 0.08, "Damaged wings must lose lift and sink faster")

	# 2. Verify Upgrade 4: Catastrophic Wing Shear-Off Spin-Out (>= 0.98) & 3D Debris Spawn
	p_clean.node.position = Vector3(0, 800, 0)
	p_clean.node.basis = Basis.IDENTITY
	p_clean.velocity = Vector3(0, 0, -150.0)
	p_clean.controls = Vector3.ZERO
	cs201["component_damage"] = {
		Damage.Component.LEFT_WING: 0.99,
	}
	for _i in 20:
		scene._fly(p_clean, STEP)
	var roll_after_shear: float = absf(p_clean.node.global_basis.get_euler().z)
	print("UPGRADE_4_SPINOUT roll_rad=%.3f" % roll_after_shear)
	assert(roll_after_shear > 0.45, "Sheared wing (>=0.98) must induce severe asymmetric spin-out")

	# Verify 3D sheared debris spawn + localized smoke/fire + per-engine afterburner flameout
	scene._spawn_sheared_part_debris(Vector3(0, 500, 0), Basis.IDENTITY, Vector3(1.8, 0.14, 1.2), Vector3(0, 0, -100))
	assert(scene._sheared_debris.size() == 1, "Sheared debris chunk should be spawned")
	scene._update_damage_and_flak_puffs(0.2)
	assert(scene._sheared_debris.size() == 1 and scene._dmg_smoke_puffs.size() >= 1, "Sheared debris should tumble and trail smoke")

	# 3. Verify Upgrade 1 & 4: Twin-engine per-engine flameout + Tail shear-off + clean teardown
	scene._spawn_bot(202, 1, 1) # Twin-engine F/A-18F
	var vis_node: Node3D = scene._make_plane_visual(202, 1)
	var v202: Dictionary = scene.visuals[202]
	v202["destroyed"] = false
	v202["throttle"] = 1.0
	v202["boosting"] = true
	v202["component_damage"] = {
		Damage.Component.LEFT_ENGINE: 0.90,
		Damage.Component.RIGHT_ENGINE: 0.0,
		Damage.Component.TAIL: 0.99,
	}
	scene._process(0.15)
	var ab202: Array = v202.get("afterburners", [])
	assert(ab202.size() == 2, "Twin-engine jet should have 2 afterburner plumes")
	assert(not ab202[0].visible and ab202[1].visible, "Dead left engine must flame out while healthy right engine stays lit")
	assert(scene._sheared_debris.size() >= 2, "Tail hitting >=0.98 wear must spawn 3D sheared debris automatically")
	scene._clear_tactical_fx()
	assert(scene._sheared_debris.is_empty() and scene._dmg_smoke_puffs.is_empty(), "_clear_tactical_fx must clean up debris and smoke puffs")
	scene.visuals.erase(202)
	vis_node.queue_free()
	scene._remove_bot(202)

	# 4. Verify Upgrade 3: Flight Audio Sputter & Airframe Buffet Shudder
	if scene.flight_audio:
		scene.flight_audio.update_flight(0.9, 180.0, 0.2, 0.0, true, true, 0.1, 0.0, 0.0)
		var healthy_pitch: float = scene.flight_audio.engine.pitch_scale
		var healthy_wind: float = scene.flight_audio.wind.volume_db
		for _j in 12:
			scene.flight_audio.update_flight(0.9, 180.0, 0.2, 0.0, true, true, 0.05, 0.95, 0.85)
		var dmg_pitch: float = scene.flight_audio.engine.pitch_scale
		var dmg_wind: float = scene.flight_audio.wind.volume_db
		print("UPGRADE_3_AUDIO healthy_pitch=%.3f dmg_pitch=%.3f healthy_wind=%.2f dmg_wind=%.2f" % [healthy_pitch, dmg_pitch, healthy_wind, dmg_wind])
		assert(dmg_pitch < healthy_pitch, "Heavy engine wear must drop/sputter engine pitch")
		assert(dmg_wind > healthy_wind, "Heavy airframe wear must increase cockpit buffet wind rumble")

	scene._remove_bot(201)

	# 4. Verify Moderate/Heavy Damage RTB Landing still works cleanly across all 6 airframes
	var rw: Dictionary = scene.get_team_runways()[0]
	var touchdown: Vector3 = rw.center + Vector3.BACK * float(rw.length) * 0.25
	var approach: Vector3 = touchdown + Vector3(0, 5.0, 75.0)
	var vel0: Vector3 = Vector3(0, -3.0, -55.0)
	for arche in 6:
		scene._spawn_bot(101, arche, 1)
		var p: Dictionary = scene.players[101]
		p.node.position = approach
		p.node.basis = Basis.IDENTITY
		p.on_ground = false
		p.velocity = vel0
		p.speed = p.velocity.length()
		p.throttle = 0.14
		p.gear_deployed = true
		p.gear_progress = 1.0
		cm.apply_damage(101, 35.0, scene.players, 0, Damage.Component.LEFT_WING)
		cm.apply_damage(101, 30.0, scene.players, 0, Damage.Component.LEFT_ENGINE)
		cm.apply_damage(101, 26.0, scene.players, 0, Damage.Component.TAIL)
		var repaired := false
		for _step in 3600:
			scene._physics_process(STEP)
			assert(not p.destroyed, "Damaged airframe %d crashed during RTB landing!" % arche)
			if cm.get_state(101).component_damage.is_empty():
				repaired = true
				break
		assert(repaired, "Airframe %d did not complete runway repair!" % arche)
		scene._remove_bot(101)
	print("RTB_LANDING_6_AIRFRAMES_OK")
	# Verify swept OBB hitboxes across all 6 airframes:
	# 1. Every airframe has >= 5 OBB zones (mirrored wings + fin/canards) and passes self_check()
	assert(Damage.self_check(), "AirframeDamage.self_check() must pass with swept OBBs")
	# 2. Empty-air probes forward of each jet's swept leading edge must cleanly MISS (no stair-step corner hits),
	#    while symmetric left/right wing and vertical fin probes must hit the matching component with equal t.
	var empty_le_probes := [
		Vector3(1.50, -0.30, 0.25), # F-16 forward of 32° swept outer wing
		Vector3(1.90, -0.27, 0.20), # F/A-18F forward of 27° swept outer wing
		Vector3(1.25, -0.18, 0.30), # Gripen forward of 46° swept delta wing
		Vector3(2.05, -0.22, 0.25), # Su-35 forward of 35° swept outer wing
		Vector3(1.95, -0.36, 0.45), # MiG-25 forward of 38° swept outer wing
		Vector3(1.45, -0.48, 0.55), # J-10 forward of 45° swept delta wing
	]
	var fin_probes := [
		Vector3(0.0, 0.85, 2.52),  # F-16 upper-aft swept vertical fin tip
		Vector3(0.70, 0.62, 2.34), # F/A-18F upper-aft canted twin fin tip
		Vector3(0.0, 0.82, 2.26),  # Gripen upper-aft swept vertical fin tip
		Vector3(0.68, 0.68, 2.30), # Su-35 upper-aft swept twin fin tip
		Vector3(0.56, 0.72, 2.75), # MiG-25 upper-aft canted twin fin tip
		Vector3(0.0, 0.86, 2.58),  # J-10 upper-aft swept vertical fin tip
	]
	var fin_empty_fore_probes := [
		Vector3(0.0, 0.85, 1.50),  # F-16 empty air forward of upper fin leading edge
		Vector3(0.60, 0.62, 1.45), # F/A-18F empty air forward of upper fin
		Vector3(0.0, 0.82, 1.25),  # Gripen empty air forward of upper fin
		Vector3(0.65, 0.68, 1.35), # Su-35 empty air forward of upper fin
		Vector3(0.50, 0.72, 1.65), # MiG-25 empty air forward of upper fin
		Vector3(0.0, 0.86, 1.50),  # J-10 empty air forward of upper fin
	]
	var wing_sym_probes := [
		Vector3(1.20, -0.30, 1.00),
		Vector3(1.50, -0.27, 0.90),
		Vector3(1.00, -0.18, 1.10),
		Vector3(1.50, -0.22, 1.00),
		Vector3(1.40, -0.36, 1.25),
		Vector3(1.15, -0.48, 1.20),
	]
	for k in range(6):
		assert(Damage.obb_count(k) >= 5, "Airframe %d must have >= 5 OBB zones" % k)
		var miss_pt: Vector3 = empty_le_probes[k]
		for side: float in [-1.0, 1.0]:
			var mp := Vector3(miss_pt.x * side, miss_pt.y, miss_pt.z)
			var mres := Damage.hit(k, mp + Vector3.UP * 1.5, mp - Vector3.UP * 1.5)
			assert(mres.is_empty(), "Airframe %d false hit in empty air forward of swept leading edge at %s: %s" % [k, mp, mres])
		# Mirrored left/right swept-wing hit symmetry (equal parametric t)
		var wp: Vector3 = wing_sym_probes[k]
		var wres_r := Damage.hit(k, wp + Vector3.UP * 1.5, wp - Vector3.UP * 1.5)
		var wp_l := Vector3(-wp.x, wp.y, wp.z)
		var wres_l := Damage.hit(k, wp_l + Vector3.UP * 1.5, wp_l - Vector3.UP * 1.5)
		assert(wres_r.get("component") == Damage.Component.RIGHT_WING and wres_l.get("component") == Damage.Component.LEFT_WING \
			and is_equal_approx(float(wres_r.get("t", -1.0)), float(wres_l.get("t", -2.0))),
			"Airframe %d mirrored swept wing OBB asymmetry: L=%s R=%s" % [k, wres_l, wres_r])
		# Aft-swept vertical fin: upper-aft tip hits TAIL, upper-forward empty air misses
		var fp: Vector3 = fin_probes[k]
		var fres_r := Damage.hit(k, fp + Vector3.RIGHT * 1.5, fp - Vector3.RIGHT * 1.5)
		assert(fres_r.get("component") == Damage.Component.TAIL, "Airframe %d upper-aft vertical fin tip missed TAIL: %s" % [k, fres_r])
		if fp.x > 0.0:
			var fp_l := Vector3(-fp.x, fp.y, fp.z)
			var fres_l := Damage.hit(k, fp_l - Vector3.RIGHT * 1.5, fp_l + Vector3.RIGHT * 1.5)
			assert(fres_l.get("component") == Damage.Component.TAIL and is_equal_approx(float(fres_l.get("t", -1.0)), float(fres_r.get("t", -2.0))),
				"Airframe %d mirrored twin fin OBB asymmetry: L=%s R=%s" % [k, fres_l, fres_r])
		var fe: Vector3 = fin_empty_fore_probes[k]
		var feres := Damage.hit(k, fe + Vector3.RIGHT * 1.5, fe - Vector3.RIGHT * 1.5)
		assert(feres.is_empty(), "Airframe %d false hit in empty air forward of upper fin at %s: %s" % [k, fe, feres])
		# Exterior nearest_component (d2 > 0) near upper-aft vertical fin and outboard right wing
		assert(Damage.nearest_component(k, fp + Vector3.UP * 0.40) == Damage.Component.TAIL, "Airframe %d exterior nearest_component above fin must be TAIL" % k)
		assert(Damage.nearest_component(k, wp + Vector3.RIGHT * 1.2) == Damage.Component.RIGHT_WING, "Airframe %d exterior nearest_component outboard of wing must be RIGHT_WING" % k)
	# Rotated OBB broad-phase safety with WAN pad > 0: J-10 45° delta wing padded corner extends past enclosing_aabb.grow(pad)
	var j10_pad_pt := Vector3(3.10, -0.48, 1.49)
	var j10_pad_hit := Damage.hit(5, j10_pad_pt + Vector3.UP * 1.5, j10_pad_pt - Vector3.UP * 1.5, 0.95)
	assert(j10_pad_hit.get("component") == Damage.Component.RIGHT_WING,
		"J-10 padded rotated OBB corner (pad=0.95) was falsely culled by broad-phase: %s" % j10_pad_hit)
	# Negative pad must be clamped to 0.0 (never shrink/invert OBB)
	assert(Damage.hit(0, Vector3(1.20, 1.0, 1.00), Vector3(1.20, -1.0, 1.00), -5.0).get("component") == Damage.Component.RIGHT_WING,
		"Negative pad must clamp to 0.0")
	print("OBB_SWEPT_HITBOXES_6_AIRFRAMES_OK")
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer.close()
	print("COMPONENT_DAMAGE_V2_OK")
	quit()
