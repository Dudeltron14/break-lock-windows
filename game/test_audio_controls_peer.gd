extends "res://test_boundary_network_peer.gd"

func key(code: Key, pressed: bool) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = pressed
    Input.parse_input_event(event)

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
        mark("ready")
        if not await wait_state("one"): return
        if not await wait_for(func(): return FileAccess.file_exists(directory.path_join("a_id")), "client id"): return
        var id := int(FileAccess.get_file_as_string(directory.path_join("a_id")))
        var p: Dictionary = scene.players[id]
        if not await wait_for(func(): return p.throttle > 0.9 and p.throttle_target == 1.0, "server high throttle"): return
        print("SERVER_HIGH ", p.throttle)
        mark("high")
        if not await wait_for(func(): return p.throttle < 0.1 and p.throttle_target == 0.0, "server low throttle"): return
        print("SERVER_LOW ", p.throttle)
        mark("low")
        if not await wait_for(func(): return absf(p.controls.y) > 0.9 and absf(p.controls.x) < 0.01 and absf(p.controls.z) < 0.01, "server pure roll"): return
        var start: Basis = p.node.global_basis
        await create_timer(0.5).timeout
        var angle := start.get_rotation_quaternion().angle_to(p.node.global_basis.get_rotation_quaternion())
        check(angle > 0.1, "server orientation did not roll")
        print("SERVER_ROLL angle=", angle, " controls=", p.controls)
        mark("roll")
    else:
        if not await wait_state("connected"): return
        var f := FileAccess.open(directory.path_join("a_id"), FileAccess.WRITE)
        f.store_string(str(scene.local_id))
        f.close()
        key(KEY_W, true)
        if not await wait_for(func(): return scene.visuals[scene.local_id].get("throttle", 0.0) > 0.9, "client high snapshot"): return
        await create_timer(0.8).timeout
        var high: float = scene.flight_audio.engine.pitch_scale
        print("CLIENT_HIGH snapshot=", scene.visuals[scene.local_id].throttle, " pitch=", high)
        key(KEY_W, false)
        key(KEY_S, true)
        if not await wait_for(func(): return scene.visuals[scene.local_id].get("throttle", 1.0) < 0.1, "client low snapshot"): return
        await create_timer(0.8).timeout
        var low: float = scene.flight_audio.engine.pitch_scale
        print("CLIENT_LOW snapshot=", scene.visuals[scene.local_id].throttle, " pitch=", low)
        check(high > low + 0.25, "audio pitch did not follow throttle")
        key(KEY_S, false)
        if not await wait_command("host_low"): return
        # Let pitch settle at neutral throttle before comparing predicted no-turn pitch.
        await create_timer(2.0).timeout
        key(KEY_D, true)
        var max_extra := -1.0
        var start_forward: Vector3 = -scene.visuals[scene.local_id].node.global_basis.z
        var start_rotation: Quaternion = scene.visuals[scene.local_id].node.global_basis.get_rotation_quaternion()
        var deadline := Time.get_ticks_msec() + 2000
        while Time.get_ticks_msec() < deadline:
            await process_frame
            var v: Dictionary = scene.visuals[scene.local_id]
            var forward: Vector3 = -v.node.global_basis.z.normalized()
            var baseline: float = 0.72 + float(v.throttle) * 0.55 + clampf(float(v.speed) / 330.0, 0, 1) * 0.10 + maxf(0.0, -forward.y) * 0.04
            max_extra = maxf(max_extra, scene.flight_audio.engine.pitch_scale - baseline)
        key(KEY_D, false)
        var v: Dictionary = scene.visuals[scene.local_id]
        var angle := start_rotation.angle_to(v.node.global_basis.get_rotation_quaternion())
        var forward_change := start_forward.angle_to(-v.node.global_basis.z)
        print("CLIENT_ROLL rendered_angle=", angle, " forward_angle=", forward_change, " pitch_above_no_turn=", max_extra, " pitch=", scene.flight_audio.engine.pitch_scale)
        check(angle > 0.1 and angle > forward_change * 2.0, "rendered orientation did not predominantly roll")
        check(max_extra > 0.02, "turn cue absent during roll")
        mark("audio_checked")
    if not await wait_command("finish"): return
    scene.multiplayer.multiplayer_peer.close()
    scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    scene.free()
    await create_timer(0.25).timeout
    quit(0)
