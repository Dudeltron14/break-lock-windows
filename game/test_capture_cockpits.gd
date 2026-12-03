extends SceneTree

# ==============================================================================
# GPU COCKPIT VISUAL CAPTURE SCRIPT: test_capture_cockpits.gd
# Captures cruise, left/right free look, maneuver and chase for all six aircraft.
# ==============================================================================

const DEFAULT_OUT_DIR := "user://cockpit-captures"
var out_dir: String = DEFAULT_OUT_DIR

func _resolve_out_dir() -> String:
	for src_args in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for arg in src_args:
			var s: String = str(arg)
			if s.begins_with("--output-dir="):
				var val := s.substr("--output-dir=".length()).strip_edges()
				if (val.begins_with("\"") and val.ends_with("\"")) or (val.begins_with("'") and val.ends_with("'")):
					val = val.substr(1, val.length() - 2)
				val = val.replace("\\", "/")
				while val.ends_with("/") and val.length() > 1:
					val = val.substr(0, val.length() - 1)
				if not val.is_empty():
					return val
	return ProjectSettings.globalize_path(DEFAULT_OUT_DIR)

func _initialize() -> void:
	out_dir = _resolve_out_dir()
	call_deferred("_capture_all")

func _wait_frames(n: int = 3) -> void:
	for i in range(n):
		await process_frame
	await RenderingServer.frame_post_draw

func _save_shot(filename: String) -> bool:
	var img := root.get_viewport().get_texture().get_image()
	if img == null:
		printerr("CAPTURE_ERROR: null viewport image for %s" % filename)
		return false
	var path := "%s/%s" % [out_dir, filename]
	var err := img.save_png(path)
	if err != OK:
		printerr("CAPTURE_ERROR: failed to save %s (err=%d)" % [path, err])
		return false
	print("SAVED: %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	return true

func _same_readout(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is float:
		return is_equal_approx(a, b)
	if a is Vector3:
		return a.is_equal_approx(b)
	if a is Dictionary or a is Array:
		if a.size() != b.size():
			return false
		for key in (a.keys() if a is Dictionary else range(a.size())):
			if (b is Dictionary and not b.has(key)) or not _same_readout(a[key], b[key]):
				return false
		return true
	return a == b

func _capture_all() -> void:
	var mk_err := DirAccess.make_dir_recursive_absolute(out_dir)
	if mk_err != OK:
		printerr("CAPTURE_ERROR: mkdir failed %s (%d)" % [out_dir, mk_err])
		quit(1)
		return

	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false) # Compare a fixed snapshot, not two simulation ticks.
	await _wait_frames(4)

	# Hide title menu and set up active world environment
	scene.menu.hide()
	scene.pause_menu.hide()
	scene.local_id = 1
	scene.active_game_mode = scene.GameMode.URBAN_FFA
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hud-mode="):
			scene.active_game_mode = clampi(arg.get_slice("=", 1).to_int(), 0, 3)
		elif arg == "--cockpit-night":
			scene._set_sky_time(scene.SKY_CYCLE_SECONDS * 0.5)
	scene.match_time = 125.0
	scene.course_received = true

	var ok := true

	for kind in range(scene.TYPES.size()):
		var type_name: String = scene.TYPES[kind]
		scene.model_choice = kind
		scene.first_person = false
		scene.look_yaw = 0.0
		scene.look_pitch = 0.0

		# Clean previous visuals
		for id in scene.visuals.keys():
			if is_instance_valid(scene.visuals[id].get("node")):
				scene.visuals[id].node.queue_free()
		scene.visuals.clear()
		scene.players.clear()
		if scene.combat_manager:
			scene.combat_manager.combat_states.clear()
			scene.combat_manager.active_projectiles.clear()

		await _wait_frames(2)

		# Spawn local plane + 2 targets ahead
		var p1: Node3D = scene._make_plane_visual(1, kind)
		var p2: Node3D = scene._make_plane_visual(101, 3) # Hostile Interceptor ahead left
		var p3: Node3D = scene._make_plane_visual(102, 1) # Hostile Brawler ahead right
		var p4: Node3D = scene._make_plane_visual(103, 2) # Stealth Bomber (should NOT appear on radar!)
		var cockpit: Node3D = scene.visuals[1].cockpit
		if cockpit.get_instrument_state().kind != kind or scene.visuals[101].has("cockpit"):
			push_error("COCKPIT_IDENTITY wrong interior for %s or unexpected remote interior" % type_name)
			ok = false

		# 1. BASELINE LEVEL CRUISE (Cockpit View)
		scene._toggle_camera()

		var cruise_pos := Vector3(0.0, 720.0, 1750.0)
		var cruise_basis := Basis.IDENTITY
		scene._set_visual_snapshot(1, {
			"p": cruise_pos, "r": cruise_basis.get_euler(),
			"s": 55.0 if kind == 2 else 96.0, "b": 0.92, "th": 0.55,
			"g": 0, "lp": 0, "t": kind, "time": 18.4,
			"vy": 0.0, "gl": 1.0, "bst": false, "brk": false,
			"hp": float(scene.PLANE_STATS[kind].hp), "max_hp": float(scene.PLANE_STATS[kind].max_hp),
			"heat": 18.0, "ovr": false, "sc_cd": 0.0, "fl_cd": 0.0,
			"m_chg": 2, "m_rfl": 10.0,
			"lk_st": 2, "lk_tg": 101, "lk_pr": 1.0,
			"kl": 2, "ast": 1, "dt": 0, "tm": 0, "bot": false, "wpn": 0,
			"teleports": 1,
		})
		scene._set_visual_snapshot(101, {
			"p": Vector3(-135.0, 745.0, 1280.0), "r": Vector3(0, 0.2, 0.1),
			"s": 110.0, "b": 1.0, "th": 0.5, "g": 0, "lp": 0, "t": 3, "time": 18.4,
			"kl": 4, "ast": 0, "dt": 1, "tm": 0, "bot": true, "teleports": 1,
		})
		scene._set_visual_snapshot(102, {
			"p": Vector3(240.0, 690.0, 1120.0), "r": Vector3(0, -0.3, -0.15),
			"s": 105.0, "b": 0.8, "th": 0.5, "g": 0, "lp": 0, "t": 1, "time": 18.4,
			"kl": 1, "ast": 2, "dt": 2, "tm": 0, "bot": true, "teleports": 1,
		})
		scene._set_visual_snapshot(103, {
			"p": Vector3(60.0, 810.0, 1400.0), "r": Vector3.ZERO,
			"s": 75.0, "b": 1.0, "th": 0.5, "g": 0, "lp": 0, "t": 2, "time": 18.4,
			"kl": 0, "ast": 0, "dt": 1, "tm": 0, "bot": true, "teleports": 1,
		})
		scene._highlight_gate(0)
		# Populate scoreboard fallback data into players for match_leader
		scene.players = {
			1: {"node": p1, "type": kind, "kills": 2, "assists": 1, "deaths": 0, "team": 0, "is_bot": false, "gate": 0, "lap": 0, "time": 18.4, "velocity": Vector3(0, 0, -96), "g_load": 1.0},
			101: {"node": p2, "type": 3, "kills": 4, "assists": 0, "deaths": 1, "team": 0, "is_bot": true, "gate": 0, "lap": 0, "time": 18.4, "velocity": Vector3(0, 0, -110), "g_load": 1.0},
			102: {"node": p3, "type": 1, "kills": 1, "assists": 2, "deaths": 2, "team": 0, "is_bot": true, "gate": 0, "lap": 0, "time": 18.4, "velocity": Vector3(0, 0, -105), "g_load": 1.0},
		}
		await _wait_frames(5)
		if not cockpit.visible or p1.visible or not cockpit.global_transform.is_equal_approx(p1.global_transform):
			push_error("COCKPIT_ALIGNMENT local interior did not follow %s" % type_name)
			ok = false
		ok = _save_shot("aircraft_%d_%s_cruise.png" % [kind, type_name]) and ok
		for view in [["left", 0.58], ["right", -0.58]]:
			scene.look_yaw = view[1]
			scene.look_pitch = -0.24
			await _wait_frames(2)
			ok = _save_shot("aircraft_%d_%s_%s.png" % [kind, type_name, view[0]]) and ok
		scene.look_yaw = 0.0
		scene.look_pitch = 0.0

		# 2. DYNAMIC MANEUVER (Climb + Bank + Boost + Switched Weapon + High Heat + Local Leader)
		var man_basis := Basis.from_euler(Vector3(deg_to_rad(15.0), deg_to_rad(-8.0), deg_to_rad(-28.0)))
		var man_pos := Vector3(110.0, 1180.0, 1520.0)
		scene.players[1]["kills"] = 6
		scene.players[1]["velocity"] = Vector3(0, 38.0, -142.0)
		scene.players[1]["g_load"] = 2.6
		scene._set_visual_snapshot(102, {
			"p": Vector3(175.0, 1345.0, 1020.0), "r": Vector3(0, -0.3, -0.15),
			"s": 105.0, "b": 0.8, "th": 0.5, "g": 1, "lp": 0, "t": 1, "time": 62.7,
			"kl": 1, "ast": 2, "dt": 2, "tm": 0, "bot": true, "teleports": 2,
		})
		scene._set_visual_snapshot(1, {
			"p": man_pos, "r": man_basis.get_euler(),
			"s": 146.0 if kind != 2 else 85.0, "b": 0.48, "th": 0.96,
			"g": 1, "lp": 1, "t": kind, "time": 62.7,
			"vy": 38.0, "gl": 2.6, "bst": true, "brk": false,
			"hp": float(scene.PLANE_STATS[kind].hp) * 0.72, "max_hp": float(scene.PLANE_STATS[kind].max_hp),
			"heat": 76.0, "ovr": false, "sc_cd": 1.8 if kind == 1 else 0.0, "fl_cd": 4.2,
			"rm": scene.active_game_mode == scene.GameMode.REALISM_TDM, "ma": 0, "ra": 0, "fc": 2,
			"m_chg": 1, "m_rfl": 6.4,
			"lk_st": 1, "lk_tg": 102, "lk_pr": 0.68,
			"kl": 6, "ast": 1, "dt": 0, "tm": 0, "bot": false, "wpn": 2,
			"teleports": 2,
		})
		scene._highlight_gate(1)
		for visual in scene.visuals.values():
			visual.node.transform = Transform3D(visual.target_basis, visual.target_position)
		scene.combat_manager.active_projectiles.append({"type": 1, "target_id": 1, "position": man_pos + Vector3(125, 0, 280)})
		# Step multiple frames so smoothed instruments converge cleanly
		for _s in range(12):
			await process_frame
		await _wait_frames(3)
		ok = _save_shot("aircraft_%d_%s_maneuver.png" % [kind, type_name]) and ok

		# 3. Match the chase frame to the same pose and inspect the shared readout.
		var cockpit_hud: Dictionary = scene.combat_hud.get_last_cockpit_hud_snapshot()
		scene._toggle_camera()
		await _wait_frames(5)
		var chase_hud: Dictionary = scene.combat_hud.get_last_cockpit_hud_snapshot()
		if not cockpit_hud.first_person or chase_hud.first_person or not p1.visible or cockpit.visible or not p2.visible:
			push_error("HUD_PARITY camera did not change for %s" % type_name)
			quit(1)
			return
		for field in ["flight_readout", "speed", "altitude", "ammo", "weapons", "minimap", "leader", "targeting", "warnings"]:
			if not cockpit_hud.has(field) or not _same_readout(cockpit_hud[field], chase_hud.get(field)):
				push_error("HUD_PARITY mismatched or missing %s for %s" % [field, type_name])
				ok = false
		if chase_hud.get("warnings", {}).get("incoming_missiles_count", 0) != 1 or scene.status.visible:
			push_error("HUD_PARITY missing missile warning or duplicate status bar for %s" % type_name)
			ok = false
		ok = _save_shot("aircraft_%d_%s_thirdperson.png" % [kind, type_name]) and ok

		scene.visuals.clear()
		scene.players.clear()
		p1.queue_free()
		p2.queue_free()
		p3.queue_free()
		p4.queue_free()
		await _wait_frames(2)

	scene.local_id = 0
	scene.queue_free()
	await process_frame
	print("CAPTURE_ALL_DONE ok=%s" % str(ok))
	quit(0 if ok else 1)
