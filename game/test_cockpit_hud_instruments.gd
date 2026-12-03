extends SceneTree

# ==============================================================================
# AUTOMATED VERIFICATION SUITE: test_cockpit_hud_instruments.gd
# Verifies R1 (Unique Per-Aircraft Cockpit HUDs + 7 Elements) and
# R2 (Reactive 3D Cockpit Instruments) across all 4 aircraft (0..3).
# ==============================================================================

const CombatHUD = preload("res://combat_hud.gd")
const CombatManager = preload("res://combat.gd")
const Cockpit = preload("res://cockpit.gd")
const MainScene = preload("res://main.tscn")

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	call_deferred("_run_all")

func _check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("[FAIL] %s" % msg)

func _run_all() -> void:
	print("======================================================================")
	print("  STARTING R1/R2 TEST SUITE: test_cockpit_hud_instruments.gd")
	print("======================================================================")

	var scene: Node3D = MainScene.instantiate()
	root.add_child(scene)
	await process_frame

	_test_layouts_distinct_and_complete()
	_test_snapshot_propagation_and_stealth(scene)
	await _test_dynamic_hud_and_3d_instruments(scene)
	await _test_iter2_regressions(scene)

	scene.queue_free()
	await process_frame

	print("======================================================================")
	print("  RESULTS: %d passed, %d failed" % [passed, failed])
	print("======================================================================")
	quit(0 if failed == 0 else 1)

func _test_layouts_distinct_and_complete() -> void:
	print("[TEST 1] Verifying COCKPIT_HUD_LAYOUTS completeness, non-overlap & distinctness...")
	var required_elements := ["targeting", "minimap", "ammo", "weapons", "leader", "altitude", "speed"]
	var widget_elements := ["minimap", "ammo", "weapons", "leader", "altitude", "speed"]
	var layouts: Array[Dictionary] = []

	for kind in range(4):
		var layout := CombatHUD.get_cockpit_hud_layout(kind)
		layouts.append(layout)
		_check(not str(layout.get("id", "")).is_empty(), "Kind %d layout id must be non-empty" % kind)
		var regs: Dictionary = layout.get("regions", {})
		for elem in required_elements:
			_check(regs.has(elem), "Kind %d missing required region '%s'" % [kind, elem])
			var r: Rect2 = regs.get(elem, Rect2())
			_check(r.size.x > 0.05 and r.size.y > 0.03, "Kind %d region '%s' must have positive area" % [kind, elem])
			_check(r.position.x >= 0.0 and r.position.y >= 0.0 and r.end.x <= 1.0 and r.end.y <= 1.0,
				"Kind %d region '%s' (%s) must fit inside [0,1] viewport" % [kind, elem, str(r)])

		# Verify none of the 6 perimeter widgets overlap one another
		for i in range(widget_elements.size()):
			for j in range(i + 1, widget_elements.size()):
				var r1: Rect2 = regs[widget_elements[i]]
				var r2: Rect2 = regs[widget_elements[j]]
				_check(not r1.intersects(r2), "Kind %d widgets '%s' and '%s' overlap (%s vs %s)" % [
					kind, widget_elements[i], widget_elements[j], str(r1), str(r2)
				])

	# Pairwise distinctness across all 4 aircraft
	for a in range(4):
		for b in range(a + 1, 4):
			var la := layouts[a]
			var lb := layouts[b]
			_check(la.id != lb.id, "Layouts %d and %d must have distinct ids" % [a, b])
			_check(la.reticle_style != lb.reticle_style, "Layouts %d and %d must have distinct reticle_style" % [a, b])
			_check(la.minimap_style != lb.minimap_style, "Layouts %d and %d must have distinct minimap_style" % [a, b])
			_check(la.palette.primary != lb.palette.primary, "Layouts %d and %d must have distinct primary colors" % [a, b])
			var diff_regions := 0
			for elem in widget_elements:
				if not (la.regions[elem] as Rect2).is_equal_approx(lb.regions[elem] as Rect2):
					diff_regions += 1
			_check(diff_regions >= 4, "Layouts %d and %d must differ in at least 4 widget placements (got %d)" % [a, b, diff_regions])

func _test_snapshot_propagation_and_stealth(scene: Node3D) -> void:
	print("[TEST 2] Verifying _set_visual_snapshot propagation & Stealth radar immunity...")
	scene.local_id = 1
	scene.menu.hide()
	var p1: Node3D = scene._make_plane_visual(1, 1) # Brawler
	var p2: Node3D = scene._make_plane_visual(2, 2) # Stealth Bomber

	scene._set_visual_snapshot(1, {
		"p": Vector3(100, 750, 200),
		"r": Vector3(0.1, 0.5, -0.2),
		"s": 135.0,
		"b": 0.65,
		"th": 0.80,
		"g": 3,
		"lp": 2,
		"t": 1,
		"time": 42.5,
		"vy": 18.5,
		"gl": 2.1,
		"bst": true,
		"brk": false,
		"wpn": 2,
		"hp": 180.0,
		"max_hp": 220.0,
	})
	scene._set_visual_snapshot(2, {
		"p": Vector3(100, 750, -300),
		"r": Vector3.ZERO,
		"s": 80.0,
		"b": 1.0,
		"th": 0.5,
		"g": 1,
		"lp": 0,
		"t": 2,
		"time": 12.0,
		"bot": true,
	})

	var v1: Dictionary = scene.visuals[1]
	_check(int(v1.get("type", -1)) == 1, "visual.type must be 1")
	_check(is_equal_approx(float(v1.get("boost", -1.0)), 0.65), "visual.boost must be 0.65")
	_check(int(v1.get("gate", -1)) == 3, "visual.gate must be 3")
	_check(int(v1.get("lap", -1)) == 2, "visual.lap must be 2")
	_check(is_equal_approx(float(v1.get("time", -1.0)), 42.5), "visual.time must be 42.5")
	_check(is_equal_approx(float(v1.get("vertical_speed", 0.0)), 18.5), "visual.vertical_speed must be 18.5")
	_check(is_equal_approx(float(v1.get("g_load", 0.0)), 2.1), "visual.g_load must be 2.1")

	var v2: Dictionary = scene.visuals[2]
	_check(int(v2.get("type", -1)) == 2, "remote visual.type must be 2 (Stealth Bomber)")

	scene.combat_hud.update_hud(scene.camera, 1, v1, scene.visuals, [], null, true, 0.016)
	var feed: Dictionary = scene.combat_hud.get_cockpit_feed_data()
	_check(feed.radar_contacts.size() == 0, "Stealth Bomber (type 2) must remain excluded from radar_contacts")
	_check(int(feed.telemetry.plane_type) == 1, "feed telemetry plane_type must be 1")
	_check(str(feed.ammo.secondary_name) == "Hydra 70 Rocket Pod", "Brawler secondary_name mismatch: %s" % str(feed.ammo.secondary_name))

	p1.queue_free()
	p2.queue_free()
	scene.visuals.erase(1)
	scene.visuals.erase(2)

func _test_dynamic_hud_and_3d_instruments(scene: Node3D) -> void:
	print("[TEST 3] Verifying live HUD & 3D instrument reactivity across all 4 aircraft (0..3)...")
	var hud := CombatHUD.new()
	scene.add_child(hud)
	hud.course_gates = [Vector3(0, 720, 1200), Vector3(-1650, 880, -650)]
	hud.map_bounds = Vector2(6000.0, 6100.0)

	for kind in range(4):
		var cockpit := Cockpit.new(kind)
		scene.add_child(cockpit)
		await process_frame

		# Empty feed safety check
		cockpit.update_cockpit({}, 0.016)
		_check(cockpit.get_instrument_state().kind == kind, "Kind %d empty feed must stay safe" % kind)

		# SubViewport lifecycle check for all kinds
		cockpit.set_viewports_active(false)
		cockpit.set_viewports_active(true)

		var plane_node := Node3D.new()
		var tgt_node := Node3D.new()
		scene.add_child(plane_node)
		scene.add_child(tgt_node)

		# State A: Level Cruise, Weapon 0, No Lock, Bot Leads
		plane_node.global_position = Vector3(0.0, 420.0, 0.0)
		plane_node.global_basis = Basis.IDENTITY
		tgt_node.global_position = Vector3(0.0, 420.0, -500.0)

		var local_v := {
			"node": plane_node,
			"target_position": plane_node.global_position,
			"target_basis": plane_node.global_basis,
			"type": kind,
			"speed": 45.0,
			"throttle": 0.5,
			"boost": 1.0,
			"boosting": false,
			"braking": false,
			"vertical_speed": 0.0,
			"g_load": 1.0,
			"hp": 100.0,
			"max_hp": 100.0,
			"heat": 0.0,
			"is_overheated": false,
			"sec_cooldown": 0.0,
			"flare_cooldown": 0.0,
			"missile_charges": 2,
			"missile_refill_timer": 10.0,
			"selected_weapon": 0,
			"lock_state": 0,
			"lock_target_id": 0,
			"lock_progress": 0.0,
			"gate": 0,
			"lap": 0,
			"team": 1,
		}
		var all_v := {
			1: local_v,
			101: {
				"node": tgt_node,
				"target_position": tgt_node.global_position,
				"type": 0, # Non-stealth target
				"destroyed": false,
				"team": 2,
				"pilot_name": "Bot 01",
			}
		}

		hud.active_game_mode = 0
		hud.match_leader = {
			"id": 101, "name": "Bot 01", "kills": 3, "score": 300,
			"is_local_leader": false, "mode": 0, "score_delta": 100,
		}
		hud.update_hud(scene.camera, 1, local_v, all_v, [], null, true, 0.016)
		var feed_a := hud.get_cockpit_feed_data()
		var snap_a := hud.get_last_cockpit_hud_snapshot()
		cockpit.update_cockpit(feed_a, 0.0) # delta=0 snaps immediately
		var inst_a := cockpit.get_instrument_state()

		_check(snap_a.plane_type == kind, "Kind %d snap_a plane_type mismatch" % kind)
		_check(snap_a.weapons.slots.size() == 2, "Kind %d must expose 2 weapon slots (Primary + Missiles)" % kind)
		var expected_pri: String = str(CombatManager.ARCHETYPE_CONFIGS[kind].cannons.name) if CombatManager.get_primary_slot(kind) == CombatManager.WeaponSlot.CANNONS else str(CombatManager.ARCHETYPE_CONFIGS[kind].guns.name)
		_check(str(snap_a.weapons.slots[0].name) == expected_pri,
			"Kind %d primary weapon name mismatch" % kind)
		_check(bool(snap_a.leader.is_local_leader) == false, "Kind %d leader should not be local in State A" % kind)
		_check(snap_a.minimap.contacts_count == 1, "Kind %d minimap must show 1 non-stealth contact" % kind)

		# State B: Climbing Banked Turn, Boost, Higher Speed/Alt, Switched Weapon 1 (Missiles), Heat 70%, Lock 2, Local Leads
		plane_node.global_position = Vector3(120.0, 1280.0, -300.0)
		plane_node.global_basis = Basis.from_euler(Vector3(deg_to_rad(18.0), deg_to_rad(-45.0), deg_to_rad(-28.0)))
		local_v["target_position"] = plane_node.global_position
		local_v["target_basis"] = plane_node.global_basis
		local_v["speed"] = 86.0 if kind == 2 else 148.0
		local_v["throttle"] = 0.95
		local_v["boost"] = 0.40
		local_v["boosting"] = true
		local_v["vertical_speed"] = 42.0
		local_v["g_load"] = 2.8
		local_v["heat"] = 70.0
		local_v["missile_charges"] = 1
		local_v["sec_cooldown"] = 2.5
		local_v["selected_weapon"] = 2
		local_v["lock_state"] = 2
		local_v["lock_target_id"] = 101
		local_v["lock_progress"] = 1.0
		local_v["gate"] = 1

		hud.active_game_mode = 2 # GATE_RACE mode check
		hud.match_leader = {
			"id": 1, "name": "Player 1 (You)", "kills": 4, "score": 400,
			"lap": 1, "gate": 1, "time": 55.2, "total_gates": 2,
			"is_local_leader": true, "mode": 2, "gate_delta": 1,
		}
		hud.update_hud(scene.camera, 1, local_v, all_v, [], null, true, 0.016)
		var feed_b := hud.get_cockpit_feed_data()
		var snap_b := hud.get_last_cockpit_hud_snapshot()
		cockpit.update_cockpit(feed_b, 0.0)
		var inst_b := cockpit.get_instrument_state()

		# Assert HUD snapshot updated dynamically across all 7 elements
		_check(snap_b.speed.speed_kmh > snap_a.speed.speed_kmh + 100.0, "Kind %d speed_kmh did not increase" % kind)
		_check(snap_b.altitude.altitude_m > snap_a.altitude.altitude_m + 500.0, "Kind %d altitude_m did not increase" % kind)
		_check(snap_b.targeting.lock_state == 2 and snap_b.targeting.lock_target_id == 101, "Kind %d targeting lock did not update" % kind)
		_check(snap_b.weapons.selected_slot == 2 and bool(snap_b.weapons.slots[1].active), "Kind %d weapon selection did not update" % kind)
		_check(is_equal_approx(float(snap_b.ammo.gun_heat), 70.0), "Kind %d ammo gun_heat mismatch" % kind)
		_check(bool(snap_b.leader.is_local_leader) == true and "YOU LEAD" in str(snap_b.leader.display_text),
			"Kind %d leader YOU LEAD indicator missing: %s" % [kind, str(snap_b.leader.display_text)])
		_check(snap_b.minimap.active_gate == 1, "Kind %d minimap active_gate did not update" % kind)

		# Assert 3D cockpit instrument state AND actual 3D node transforms reacted!
		_check(inst_b.airspeed_norm > inst_a.airspeed_norm + 0.15, "Kind %d airspeed_norm did not increase" % kind)
		_check(inst_b.altitude_norm > inst_a.altitude_norm + 0.15, "Kind %d altitude_norm did not increase" % kind)
		_check(absf(inst_b.attitude_pitch_rad - inst_a.attitude_pitch_rad) > 0.2, "Kind %d attitude pitch did not react" % kind)
		_check(absf(inst_b.attitude_roll_rad - inst_a.attitude_roll_rad) > 0.3, "Kind %d attitude roll did not react" % kind)
		_check(absf(inst_b.throttle_lever_rad - inst_a.throttle_lever_rad) > 0.2, "Kind %d throttle lever did not react" % kind)

		# Direct 3D Node transform verification
		var att_rig: Dictionary = cockpit.instruments.get("attitude", {})
		_check(not att_rig.is_empty(), "Kind %d must have 3D attitude rig" % kind)
		if not att_rig.is_empty():
			var rp: Node3D = att_rig.roll_pivot
			var pp: Node3D = att_rig.pitch_pivot
			_check(absf(rp.rotation.z) > 0.3, "Kind %d 3D roll_pivot.rotation.z must reflect roll (%f)" % [kind, rp.rotation.z])
			_check(absf(pp.rotation.x) > 0.2, "Kind %d 3D pitch_pivot.rotation.x must reflect pitch (%f)" % [kind, pp.rotation.x])

		var thr_rig: Dictionary = cockpit.instruments.get("throttle_lever", {})
		_check(not thr_rig.is_empty(), "Kind %d must have 3D throttle_lever rig" % kind)
		if not thr_rig.is_empty():
			var lp: Node3D = thr_rig.lever_pivot
			_check(lp.rotation.x < -0.3, "Kind %d 3D throttle lever must push forward under boost (%f)" % [kind, lp.rotation.x])

		if cockpit.instruments.has("airspeed_dial"):
			var np: Node3D = cockpit.instruments["airspeed_dial"].needle_pivot
			_check(absf(np.rotation.z - float(inst_b.airspeed_needle_rad)) < 0.01, "Kind %d airspeed needle_pivot mismatch" % kind)
		if cockpit.instruments.has("airspeed_tape"):
			var car: Node3D = cockpit.instruments["airspeed_tape"].carriage
			_check(car.position.y > 0.01, "Kind %d airspeed_tape carriage must rise at high speed (%f)" % [kind, car.position.y])
		if cockpit.instruments.has("vsi_bar"):
			var fp: Node3D = cockpit.instruments["vsi_bar"].fill_pivot
			_check(fp.scale.y > 0.65, "Kind %d vsi_bar scale.y must reflect climb (%f)" % [kind, fp.scale.y])

		plane_node.queue_free()
		tgt_node.queue_free()
		cockpit.queue_free()
		await process_frame

	hud.queue_free()
	await process_frame

func _test_iter2_regressions(scene: Node3D) -> void:
	print("[TEST 4] Verifying Iteration 2 regressions (HUDCanvas roll sign, clearances, GATE_RACE fallback, max charges, Kind 1 label)...")

	# 4A: Kind 3 HUDCanvas pitch-ladder tilt vs 3D attitude roll_pivot sign coherence
	var c3 := Cockpit.new(3)
	scene.add_child(c3)
	await process_frame
	var bore := Vector2(256.0, 128.0)
	for bank_deg in [-28.0, 28.0]:
		c3.update_cockpit({"telemetry": {"pitch_deg": 15.0, "roll_deg": bank_deg, "speed_kmh": 420.0}}, 0.0)
		var rp: Node3D = c3.instruments["attitude"].roll_pivot
		var right_3d: Vector3 = rp.transform.basis * Vector3.RIGHT
		var left_3d: Vector3 = rp.transform.basis * Vector3.LEFT
		var dy_3d: float = right_3d.y - left_3d.y

		var rung: Dictionary = Cockpit.HUDCanvas.compute_pitch_ladder_rung(bore, 15.0, bank_deg, 0.0, 4.5, 65.0)
		var p_l: Vector2 = rung.left
		var p_r: Vector2 = rung.right
		var dy_2d: float = p_r.y - p_l.y

		# 3D (+Y up) and 2D (+Y down) must have opposite numerical dy signs so both visually tilt the same direction:
		# right bank (bank_deg < 0) -> '/' (dy_3d > 0, dy_2d < 0); left bank (bank_deg > 0) -> '\' (dy_3d < 0, dy_2d > 0)
		_check(dy_3d * dy_2d < 0.0, "Kind 3 HUDCanvas rung & 3D attitude must tilt same visual direction at roll=%.1f (dy_3d=%.4f, dy_2d=%.4f)" % [bank_deg, dy_3d, dy_2d])
		if bank_deg < 0.0:
			_check(dy_3d > 0.1 and dy_2d < -1.0, "Right bank must tilt '/' (right higher)")
		else:
			_check(dy_3d < -0.1 and dy_2d > 1.0, "Left bank must tilt '\\' (right lower)")

	# Also verify level flight produces horizontal rung & horizontal 3D bar
	var level_rung: Dictionary = Cockpit.HUDCanvas.compute_pitch_ladder_rung(bore, 0.0, 0.0, 0.0, 4.5, 65.0)
	_check(absf(float(level_rung.right.y) - float(level_rung.left.y)) < 0.001, "Level flight rung must be horizontal")
	c3.queue_free()

	# 4B: Layout 3 altitude vs max-height kill_feed_container (1920x1080) & Kind 0 weapons bottom clearance
	var kf_rect_1080 := Rect2(1520.0 / 1920.0, 56.0 / 1080.0, 380.0 / 1920.0, 304.0 / 1080.0)
	var l3 := CombatHUD.get_cockpit_hud_layout(3)
	var l3_alt: Rect2 = l3.regions.altitude
	_check(not l3_alt.intersects(kf_rect_1080), "Layout 3 altitude %s must not intersect kill_feed_container %s at 1920x1080" % [str(l3_alt), str(kf_rect_1080)])
	var l0 := CombatHUD.get_cockpit_hud_layout(0)
	var l0_wpn: Rect2 = l0.regions.weapons
	_check(l0_wpn.end.y < 0.78, "Layout 0 weapons panel (%s) must clear bottom-left 3D THR lever" % str(l0_wpn))

	# 4C: Kind 1 cockpit Label3D must not contain stale static 'NAV  042'
	var c1 := Cockpit.new(1)
	scene.add_child(c1)
	await process_frame
	var found_stale_nav := false
	var found_clean_nav := false
	for ch in c1.get_children():
		if ch is Label3D:
			var txt := (ch as Label3D).text
			if "042" in txt:
				found_stale_nav = true
			if txt == "NAV HDG    THR BST HT":
				found_clean_nav = true
	_check(not found_stale_nav, "Kind 1 cockpit must not contain stale 'NAV  042' label")
	_check(found_clean_nav, "Kind 1 cockpit must contain 'NAV HDG    THR BST HT' label")
	c1.queue_free()

	# 4D: Standalone GATE_RACE empty-match_leader fallback + per-archetype missile_max_charges
	var hud := CombatHUD.new()
	scene.add_child(hud)
	hud.active_game_mode = 2 # GATE_RACE
	hud.match_leader = {}
	hud.course_gates = [Vector3.ZERO, Vector3(0, 0, -500), Vector3(500, 0, -500), Vector3(500, 0, 0)]
	var p1_node := Node3D.new()
	var p2_node := Node3D.new()
	scene.add_child(p1_node)
	scene.add_child(p2_node)

	var expected_max_chg := {0: 2, 1: 4, 2: 1, 3: 2}
	for kind in range(4):
		var v_local := {
			"node": p1_node, "type": kind, "speed": 90.0,
			"kills": 0, "assists": 0, "deaths": 0, "lap": 2, "gate": 1, "time": 72.4, "pilot_name": "RacerLocal",
		}
		var v_bot := {
			"node": p2_node, "type": 3, "speed": 100.0,
			"kills": 5, "assists": 2, "deaths": 0, "lap": 0, "gate": 3, "time": 20.0, "pilot_name": "KillerBot",
		}
		hud.update_hud(scene.camera, 1, v_local, {1: v_local, 101: v_bot}, [], null, true, 0.016)
		var feed := hud.get_cockpit_feed_data()
		_check(int(feed.leader.id) == 1 and bool(feed.leader.is_local_leader),
			"Kind %d GATE_RACE fallback must rank lap=2 ahead of kills=5 lap=0 (got id=%s)" % [kind, str(feed.leader.id)])
		_check(int(feed.ammo.missile_max_charges) == expected_max_chg[kind],
			"Kind %d missile_max_charges expected %d, got %d" % [kind, expected_max_chg[kind], int(feed.ammo.missile_max_charges)])

	p1_node.queue_free()
	p2_node.queue_free()
	hud.queue_free()
	await process_frame
