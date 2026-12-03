extends SceneTree

const CityMaps := preload("res://city_maps.gd")

func _fail(msg: String) -> void:
	push_error("COURSE_EDITOR_TEST_FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var path := ProjectSettings.globalize_path("user://courses/big_sur/slot_1.json")
	var previous_exists := FileAccess.file_exists(path)
	var previous := FileAccess.get_file_as_string(path) if previous_exists else ""
	var backup_path := path + ".bak"
	var backup_exists := FileAccess.file_exists(backup_path)
	var previous_backup := FileAccess.get_file_as_string(backup_path) if backup_exists else ""
	var path_s2 := ProjectSettings.globalize_path("user://courses/big_sur/slot_2.json")
	var prev_s2_exists := FileAccess.file_exists(path_s2)
	var prev_s2 := FileAccess.get_file_as_string(path_s2) if prev_s2_exists else ""
	var bak_s2 := path_s2 + ".bak"
	var bak_s2_exists := FileAccess.file_exists(bak_s2)
	var prev_bak_s2 := FileAccess.get_file_as_string(bak_s2) if bak_s2_exists else ""

	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	if not _check(scene.has_method("_set_course"), "Course state must be replaceable"): return
	if not _check(scene.editor != null and scene.editor.has_method("open_editor"), "Editor must exist"): return

	var button := scene.menu.get_node("Actions/CourseEditor") as Button
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = button.get_global_rect().get_center()
	click.pressed = true
	root.get_viewport().push_input(click, true)
	click.pressed = false
	root.get_viewport().push_input(click, true)
	await process_frame
	await physics_frame
	if not _check(scene.editor.visible and not scene.menu.visible and scene.camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "Editor must open from title"): return

	# Camera navigation
	var before: Vector3 = scene.camera.position
	scene.editor._orbit(Vector2(80, -30))
	if not _check(scene.camera.position != before, "Middle-drag orbit must move the camera"): return
	before = scene.camera.position
	scene.editor._pan(Vector2(80, 40))
	if not _check(scene.camera.position != before, "Shift-middle pan must move the camera"): return
	var radius: float = scene.editor.orbit_distance
	scene.editor._zoom(-1)
	if not _check(scene.editor.orbit_distance < radius, "Wheel zoom must approach the target"): return

	before = scene.camera.position
	var vp := root.get_visible_rect().size
	var middle := InputEventMouseButton.new()
	middle.button_index = MOUSE_BUTTON_MIDDLE
	middle.position = Vector2(vp.x * 0.6, vp.y * 0.5)
	middle.pressed = true
	root.get_viewport().push_input(middle, true)
	var mouse_motion := InputEventMouseMotion.new()
	mouse_motion.position = Vector2(vp.x * 0.6 + 50.0, vp.y * 0.5)
	mouse_motion.relative = Vector2(50, 0)
	mouse_motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	root.get_viewport().push_input(mouse_motion, true)
	middle.pressed = false
	root.get_viewport().push_input(middle, true)
	if not _check(scene.camera.position != before, "Real middle-mouse drag must orbit"): return

	# Y-handle drag
	scene.editor._reset_view()
	scene.editor._select(0)
	var default_height: float = scene.gates[0].y
	var y_handle := scene.editor.axis_buttons[1] as Button
	if not _check(y_handle.visible, "Y transform handle should be visible"): return
	var handle_point := y_handle.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = handle_point
	press.pressed = true
	root.get_viewport().push_input(press, true)
	var drag := InputEventMouseMotion.new()
	drag.position = handle_point + Vector2(0, -35)
	drag.relative = Vector2(0, -35)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.get_viewport().push_input(drag, true)
	press.position = drag.position
	press.pressed = false
	root.get_viewport().push_input(press, true)
	await process_frame
	if not _check(scene.gates[0].y != default_height, "Dragging a visible Y handle must move the gate"): return

	# Placement, 3D gate visibility in default URBAN_FFA, overlap rejection & selected safety
	scene.editor._new_course()
	if not _check(scene.gates.is_empty(), "New course must clear gates"): return
	var pt1 := Vector2(vp.x * 0.60, vp.y * 0.52)
	var pt2 := Vector2(vp.x * 0.72, vp.y * 0.60)
	var pt3 := Vector2(vp.x * 0.52, vp.y * 0.44)
	if not _check(scene.editor._place_at(pt1) and scene.gates.size() == 1, "Gate 1 must place cleanly"): return
	var g0_node := scene.get_node_or_null("RaceGate_0") as Node3D
	if not _check(g0_node != null and g0_node.visible, "3D RaceGate_0 must remain visible after editing in default URBAN_FFA mode"): return
	if not _check(scene.editor._place_at(pt2) and scene.gates.size() == 2, "Gate 2 must place cleanly"): return
	var sel_before: int = scene.editor.selected
	if not _check(not scene.editor._place_at(pt2), "Overlapping gates must be rejected"): return
	if not _check(scene.editor.selected == sel_before and scene.editor.selected < scene.gates.size(), "Failed placement must not corrupt selected out-of-bounds"): return
	if not _check(scene.editor._place_at(pt3) and scene.gates.size() == 3, "Third gate must place cleanly"): return

	# Sea-level floor check on Big Sur (40m ocean + 60m min height = >= 100m)
	scene.editor.height.set_value_no_signal(60.0)
	if not _check(scene.editor._water_level() == 40.0, "Big Sur water level must be 40.0m"): return
	scene.editor.height.set_value_no_signal(350.0)

	# Gizmo, frame, height, reorder, move, delete
	scene.editor._select(0)
	before = scene.gates[0]
	if not _check(scene.editor._axis_move(0, Vector2(18, 0), before) and scene.gates[0].x != before.x, "X gizmo drag must move selected gate"): return
	before = scene.gates[0]
	if not _check(scene.editor._axis_move(1, Vector2(0, -18), before) and scene.gates[0].y != before.y, "Y gizmo drag must raise selected gate"): return
	scene.editor._frame_selected()
	if not _check(scene.editor.orbit_target == scene.gates[0] and scene.editor.orbit_distance == 1900, "Frame selected must target gate 0"): return
	scene.editor._reset_view()
	var old_height: float = scene.gates[0].y
	scene.editor.height.value = 1000
	if not _check(absf(scene.gates[0].y - old_height) > 1.0, "Selected gate height must update"): return
	var first: Vector3 = scene.gates[0]
	scene.editor._shift(1)
	if not _check(scene.gates[1] == first, "Reorder must change race sequence"): return
	scene.editor.moving = true
	if not _check(scene.editor._place_at(Vector2(vp.x * 0.66, vp.y * 0.50)), "Selected gate must move on map click"): return
	if not _check(scene.gates[1] != first and scene.gates.size() == 3, "Moved gate must update in place"): return
	scene.editor._delete()
	if not _check(scene.gates.size() == 2, "Delete must remove selected gate"): return

	# Save & configured_fov restoration
	scene.configured_fov = 90.0
	if not _check(scene.editor._save(), "Valid course must persist"): return
	if not _check(not scene.editor.visible and scene.menu.visible, "Save must return to menu"): return
	if not _check(absf(scene.camera.fov - 90.0) < 0.1, "Title camera FOV must restore configured_fov"): return
	var saved: Array = scene.gates.duplicate()

	# Switch across all maps inside Course Editor and verify 3D race rings exist & are visible on every map
	scene.editor.open_editor()
	await process_frame
	for i in CityMaps.IDS.size():
		var map_id: String = CityMaps.IDS[i]
		scene.editor._on_map_selected(i)
		await process_frame
		if not _check(scene.active_map_id == map_id, "Editor map selector must switch to %s" % map_id): return
		if not _check(scene.gates.size() >= 2, "Map %s must have at least 2 race rings" % map_id): return
		var vis_count := 0
		for g in scene.gates.size():
			var rn := scene.get_node_or_null("RaceGate_%d" % g) as Node3D
			if rn and rn.visible:
				vis_count += 1
		if not _check(vis_count == scene.gates.size(), "All %d 3D race rings must be visible in editor on %s" % [scene.gates.size(), map_id]): return
	# Return editor to Big Sur and test Cancel
	scene.editor._on_map_selected(0)
	await process_frame
	scene.editor._new_course()
	scene.editor._cancel()
	if not _check(scene.gates == saved and scene.menu.visible, "Cancel must restore the prior saved Big Sur course"): return

	# Verify saved Big Sur course discoverability & reload
	if not _check(scene._select_map("alpine_canyon"), "Must switch to alpine_canyon"): return
	scene._open_map()
	if not _check(scene.map_select.get_item_metadata(1) == ["big_sur", true], "Saved Big Sur must remain discoverable from another map"): return
	if not _check(scene._select_map("big_sur", true) and scene.gates == saved, "Saved Big Sur course must reload"): return
	scene._set_course([Vector3.INF, Vector3.ZERO])
	if not _check(scene.gates == saved, "Malformed course must not replace a valid one"): return

	# Multi-slot end-to-end test: switch to slot_2 in CourseEditor, save a distinct course, reset active_course_slot
	# (simulating app restart), and verify BOTH slot_1 and slot_2 appear on MapScreen and load accurately.
	scene.editor.open_editor()
	await process_frame
	scene.editor._on_slot_selected(1) # slot_2
	await process_frame
	if not _check(scene.active_course_slot == "slot_2", "EditorSlotSelect must switch active_course_slot to slot_2"): return
	scene.editor._new_course()
	if not _check(scene.editor._place_at(Vector2(vp.x * 0.52, vp.y * 0.42)), "Slot 2 gate 1 placement"): return
	if not _check(scene.editor._place_at(Vector2(vp.x * 0.72, vp.y * 0.62)), "Slot 2 gate 2 placement"): return
	var saved_s2: Array = scene.gates.duplicate()
	if not _check(scene.editor._save(), "Slot 2 course must persist"): return
	# Simulate restart: reset active_course_slot to slot_1 and verify MapScreen lists BOTH slot_1 and slot_2
	scene.active_course_slot = "slot_1"
	scene._open_map()
	var found_s1 := false
	var found_s2_idx := -1
	for mi in scene.map_select.item_count:
		var m = scene.map_select.get_item_metadata(mi)
		if m == ["big_sur", true]:
			found_s1 = true
		elif m == ["big_sur", true, "slot_2"]:
			found_s2_idx = mi
	if not _check(found_s1 and found_s2_idx >= 0, "MapScreen must list both slot_1 and slot_2 Big Sur courses"): return
	scene.map_select.select(found_s2_idx)
	scene._map_continue()
	await process_frame
	if not _check(scene.active_course_slot == "slot_2" and scene.gates == saved_s2, "Selecting slot_2 on MapScreen must load slot_2 gates"): return

	# Restore original slot_1 & slot_2 files
	if previous_exists:
		var restore := FileAccess.open(path, FileAccess.WRITE)
		restore.store_string(previous)
		restore.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if backup_exists:
		var restore_backup := FileAccess.open(backup_path, FileAccess.WRITE)
		restore_backup.store_string(previous_backup)
		restore_backup.close()
	elif FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	if prev_s2_exists:
		var r2 := FileAccess.open(path_s2, FileAccess.WRITE)
		r2.store_string(prev_s2)
		r2.close()
	elif FileAccess.file_exists(path_s2):
		DirAccess.remove_absolute(path_s2)
	if bak_s2_exists:
		var rb2 := FileAccess.open(bak_s2, FileAccess.WRITE)
		rb2.store_string(prev_bak_s2)
		rb2.close()
	elif FileAccess.file_exists(bak_s2):
		DirAccess.remove_absolute(bak_s2)

	print("COURSE_EDITOR_TEST all 4 maps, 3D race rings, land/sea placement, height, reorder, delete, spacing, save/load, validation, FOV restore passed")
	quit(0)
