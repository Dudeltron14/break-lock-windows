extends "res://test_lifecycle_peer.gd"

func check(ok: bool, message: String) -> void:
    if not ok:
        push_error(role + ": " + message)
        quit(1)

func wait_for(condition: Callable, description: String, seconds := 30.0) -> bool:
    var deadline := Time.get_ticks_msec() + int(seconds * 1000)
    while not condition.call():
        if Time.get_ticks_msec() > deadline:
            check(false, "timeout: " + description)
            return false
        await create_timer(0.03).timeout
    return true

func put_out(id: int) -> void:
    var p: Dictionary = scene.players[id]
    var bounds: Vector2 = scene._map_bounds()
    p.node.position = Vector3(bounds.x + 2000.0, 1500.0, 0)
    p.node.look_at(p.node.position + Vector3.RIGHT, Vector3.UP)
    p.velocity = Vector3.RIGHT * p.speed

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    role = args[0]
    directory = args[1]
    port = int(args[2])
    scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    start_race(role == "host")
    if role == "host":
        check(scene.local_id == 1 and not scene.is_dedicated, "not a GUI host")
        mark("ready")
        if not await wait_state("both"): return
        if not await wait_command("ids"): return
        var a := int(FileAccess.get_file_as_string(directory.path_join("a_id")))
        var b := int(FileAccess.get_file_as_string(directory.path_join("b_id")))
        check(a != b and scene.players.has(a) and scene.players.has(b), "missing real clients")
        var p: Dictionary = scene.players[a]
        p.gate = 1
        p.lap = 1
        put_out(a)
        if not await wait_for(func(): return p.out_time > 0.5, "initial countdown"): return
        mark("outside")
        if not await wait_command("return"): return
        p.node.position = scene._spawn_position()
        p.node.look_at(p.node.position + Vector3.FORWARD, Vector3.UP)
        p.velocity = Vector3.FORWARD * p.speed
        if not await wait_for(func(): return p.out_time == 0.0, "cancel countdown"): return
        check(p.teleports == 0, "early return teleported")
        mark("returned")
        if not await wait_command("expire"): return
        put_out(a)
        var began := Time.get_ticks_msec()
        if not await wait_for(func(): return p.teleports == 1, "expiry", 12.0): return
        var elapsed := (Time.get_ticks_msec() - began) / 1000.0
        var bounds: Vector2 = scene._map_bounds()
        var pos: Vector3 = p.node.position
        var inward := Vector3(-pos.x, 0, -pos.z).normalized()
        var forward: Vector3 = -p.node.basis.z
        check(elapsed >= 4.5, "teleport before five seconds: " + str(elapsed))
        check(absf(pos.x) <= bounds.x and absf(pos.z) <= bounds.y and pos.y > 0, "unsafe teleport position")
        check(inward.length_squared() < 0.1 or forward.dot(inward) > 0.9, "not facing inward")
        check(p.gate == 1 and p.lap == 1, "race progress reset")
        check(scene.players[b].teleports == 0 and scene.players[b].out_time == 0.0, "other player affected")
        mark("expired")
        if not await wait_command("host_warning"): return
        var host_player: Dictionary = scene.players[1]
        put_out(1)
        if not await wait_for(func(): return scene.boundary_warning.visible and host_player.out_time > 0.0, "host warning"): return
        check(scene.boundary_warning.text.contains("RETURN IN"), "host warning text missing")
        host_player.node.position = scene._spawn_position()
        host_player.velocity = Vector3.FORWARD * host_player.speed
        if not await wait_for(func(): return host_player.out_time == 0.0 and not scene.boundary_warning.visible, "host warning cancellation"): return
        check(host_player.teleports == 0, "host early return teleported")
        mark("warning_checked")
    else:
        if not await wait_state("connected"): return
        var file := FileAccess.open(directory.path_join(role + "_id"), FileAccess.WRITE)
        file.store_string(str(scene.local_id))
        file.close()
        if not await wait_command("observe_warning"): return
        if role == "a":
            if not await wait_for(func(): return scene.boundary_warning.visible and scene.boundary_warning.text.contains("RETURN IN"), "client warning"): return
        else:
            check(not scene.boundary_warning.visible, "other client received warning")
        mark("warning_checked")
        if not await wait_command("observe_cancel"): return
        if role == "a":
            if not await wait_for(func(): return not scene.boundary_warning.visible, "warning cancellation"): return
        mark("cancel_checked")
        if not await wait_command("observe_expiry"): return
        var a := int(FileAccess.get_file_as_string(directory.path_join("a_id")))
        if not await wait_for(func(): return scene.visuals.has(a) and scene.visuals[a].get("teleports", 0) == 1, "remote teleport", 15.0): return
        var visual: Dictionary = scene.visuals[a]
        check(visual.node.position.distance_to(visual.target_position) < 200.0, "teleport visual did not snap")
        if role == "b":
            check(not scene.boundary_warning.visible and scene.visuals[scene.local_id].get("teleports", 0) == 0, "other client affected")
        mark("snap_checked")
    if not await wait_command("finish"): return
    if role == "host":
        await scene._leave_flight()
    elif not await wait_for(func(): return scene.local_id == 0, "host shutdown"): return
    scene.free()
    # Allow the audio mixer to retire playback after the scene is freed.
    await create_timer(0.25).timeout
    quit(0)
