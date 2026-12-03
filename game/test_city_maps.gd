extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    create_timer(300.0).timeout.connect(func():
        push_error("CITY_MAP_TEST timed out")
        quit(1)
    )
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_physics_process(false)
    await process_frame
    scene._ensure_terrain_collision()
    var legacy_path := "user://course.json"
    var legacy_exists := FileAccess.file_exists(legacy_path)
    var legacy_bytes := FileAccess.get_file_as_bytes(legacy_path) if legacy_exists else PackedByteArray()
    if not scene.has_method("_select_map"):
        push_error("CITY_MAP_TEST missing playable city selection")
        quit(1)
        return
    # Cancel while the first frame is pending; the old world must remain active.
    scene._open_map()
    for index in scene.map_select.item_count:
        if scene.map_select.get_item_metadata(index) == ["new_york", false]:
            scene.map_select.select(index)
            break
    var before: Array = scene.gates.duplicate()
    scene._map_continue()
    if not (scene.map_loading and scene.map_select.disabled):
        push_error("CITY_MAP_TEST assertion at line 27")
        quit(1)
        return
    scene._map_continue() # Reentrant presses must not start a second load.
    # Cancel after the threaded request starts, then select the same city again below.
    for frame in 10:
        await process_frame
    scene._back_to_title()
    await process_frame
    await process_frame
    if not (not scene.map_loading and not scene.map_select.disabled):
        push_error("CITY_MAP_TEST assertion at line 35")
        quit(1)
        return
    if not (scene.active_map_id == "big_sur" and scene.gates == before and not scene.has_node("CityWorld")):
        push_error("CITY_MAP_TEST assertion at line 36")
        quit(1)
        return
    if not (not scene.menu.get_node("Flow").visible):
        push_error("CITY_MAP_TEST assertion at line 37")
        quit(1)
        return
    for id in ["new_york", "tokyo", "chicago"]:
        scene._open_map()
        var found := false
        for index in scene.map_select.item_count:
            if scene.map_select.get_item_metadata(index) == [id, false]:
                scene.map_select.select(index)
                found = true
                break
        if not (found):
            push_error("Each city needs a real default menu selection")
            quit(1)
            return
        scene._map_continue()
        if not (scene.map_loading and scene.active_map_id != id):
            push_error("CITY_MAP_TEST assertion at line 48")
            quit(1)
            return
        var ticks := 0
        while scene.map_loading:
            ticks += 1
            await process_frame
        if not (ticks > 0):
            push_error("Loading must yield to frames")
            quit(1)
            return
        if not (scene.active_map_id == id and scene.has_node("CityWorld")):
            push_error("CITY_MAP_TEST assertion at line 54")
            quit(1)
            return
        if not (not scene.get_node("AlephTerrain").visible):
            push_error("CITY_MAP_TEST assertion at line 55")
            quit(1)
            return
        for body in scene.get_node("AlephTerrain").find_children("*", "StaticBody3D", true, false):
            if not (body.collision_layer == 0):
                push_error("Hidden terrain must not collide")
                quit(1)
                return
        if not (scene.gates == scene._default_gates()):
            push_error("CITY_MAP_TEST assertion at line 58")
            quit(1)
            return
        if not (scene._valid_course(scene.gates)):
            push_error("CITY_MAP_TEST assertion at line 59")
            quit(1)
            return
        if not (scene._gate_radius() == 14.0):
            push_error("CITY_MAP_TEST assertion at line 60")
            quit(1)
            return
        var metadata: Dictionary = scene.CityMaps.metadata(id)
        if not (not metadata.is_empty()):
            push_error("CITY_MAP_TEST assertion at line 62")
            quit(1)
            return
        if not (not scene._valid_course([Vector3(99999, 200, 0), scene.gates[0]])):
            push_error("CITY_MAP_TEST assertion at line 63")
            quit(1)
            return
        if not (not scene._valid_course(scene.gates, 2, "unknown")):
            push_error("CITY_MAP_TEST assertion at line 64")
            quit(1)
            return
        scene.editor.open_editor()
        scene._update_edge_fog()
        if not (not scene.sky_environment.fog_enabled and not scene.get_node("EdgeFog").visible):
            push_error("Overview editor must hide perimeter fog and disable global fog")
            quit(1)
            return
        scene.editor._new_course()
        scene.editor._defaults()
        if not (scene.gates == scene._default_gates()):
            push_error("CITY_MAP_TEST assertion at line 70")
            quit(1)
            return
        scene.editor.hide()
        scene._update_edge_fog()
        if not (not scene.sky_environment.fog_enabled and scene.get_node("EdgeFog").visible):
            push_error("Leaving the editor must restore perimeter fog without global depth fog")
            quit(1)
            return
        # Restore only the files this test touches, including existing backups.
        var path: String = scene._course_path()
        if not (path != "user://course.json"):
            push_error("CITY_MAP_TEST assertion at line 76")
            quit(1)
            return
        var originals := {}
        for suffix in ["", ".bak", ".tmp"]:
            originals[suffix] = FileAccess.get_file_as_bytes(path + suffix) if FileAccess.file_exists(path + suffix) else null
        var edited: Array = scene.gates.duplicate()
        edited[0].y += 20
        if not (scene._set_course(edited) and scene._save_course()):
            push_error("CITY_MAP_TEST assertion at line 82")
            quit(1)
            return
        scene._set_course(scene._default_gates())
        if not (scene._load_course() and scene.gates == edited):
            push_error("CITY_MAP_TEST assertion at line 84")
            quit(1)
            return
        var corrupt := FileAccess.open(path, FileAccess.WRITE)
        corrupt.store_string("invalid json")
        corrupt.close()
        DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".bak"))
        if not (scene._select_map("big_sur")):
            push_error("CITY_MAP_TEST assertion at line 89")
            quit(1)
            return
        var unchanged: Array = scene.gates.duplicate()
        var rejected: bool = not scene._select_map(id, true)
        var preserved: bool = scene.active_map_id == "big_sur" and scene.gates == unchanged
        for suffix in originals:
            if originals[suffix] == null:
                DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
            else:
                var file := FileAccess.open(path + suffix, FileAccess.WRITE)
                file.store_buffer(originals[suffix])
                file.close()
        if not (rejected):
            push_error("Invalid saved selection must fail, not silently start defaults")
            quit(1)
            return
        if not (preserved):
            push_error("Rejected save must not switch the active world")
            quit(1)
            return
        if not (scene._select_map(id)):
            push_error("CITY_MAP_TEST assertion at line 102")
            quit(1)
            return
        scene._set_course(scene._default_gates())
        scene._spawn_server_player(99, 2)
        await physics_frame
        await physics_frame
        var state: Dictionary = scene.players[99]
        var probe: Dictionary = metadata.impact_probe
        var a := Vector3(probe.from[0], probe.from[1], probe.from[2])
        var b := Vector3(probe.to[0], probe.to[1], probe.to[2])
        var hit: Dictionary = scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))
        if not (not hit.is_empty()):
            push_error("Captured mesh collision missing")
            quit(1)
            return
        state.node.position = a
        state.node.look_at(b, Vector3.UP)
        state.velocity = (b - a).normalized() * 100.0
        state.gate = 2
        scene._fly(state, 0.3)
        if not (state.get("destroyed", false) and state.gate == 0 and state.respawn_in == scene.CRASH_WATCH_SECONDS):
            push_error("CITY_MAP_TEST collision must enter crash watch and reset gate: " + id)
            quit(1)
            return
        scene._fly(state, scene.CRASH_WATCH_SECONDS)
        if not (not state.destroyed and state.node.position == scene._spawn_slot_position(state.slot)):
            push_error("CITY_MAP_TEST crash must respawn at assigned slot: " + id)
            quit(1)
            return
        print("CITY_MAP_TEST city passed: ", id)
        state.node.free()
        scene.players.clear()
        if not (scene._select_map("big_sur")):
            push_error("CITY_MAP_TEST assertion at line 121")
            quit(1)
            return
        if not (not scene.has_node("CityWorld") and scene.get_node("AlephTerrain").visible):
            push_error("CITY_MAP_TEST assertion at line 122")
            quit(1)
            return
        for body in scene.get_node("AlephTerrain").find_children("*", "StaticBody3D", true, false):
            if not (body.collision_layer == 1):
                push_error("CITY_MAP_TEST assertion at line 124")
                quit(1)
                return
        if not (scene._select_map(id)):
            push_error("CITY_MAP_TEST assertion at line 125")
            quit(1)
            return
    if not (not scene._select_map("unknown")):
        push_error("CITY_MAP_TEST assertion at line 126")
        quit(1)
        return
    if not (FileAccess.file_exists(legacy_path) == legacy_exists):
        push_error("CITY_MAP_TEST assertion at line 127")
        quit(1)
        return
    if legacy_exists:
        if not (FileAccess.get_file_as_bytes(legacy_path) == legacy_bytes):
            push_error("City saves must not overwrite legacy Big Sur")
            quit(1)
            return
    print("CITY_MAP_TEST three deterministic playable maps passed")
    quit()
