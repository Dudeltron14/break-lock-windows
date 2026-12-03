extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var host := "--host" in args
    var pilot := "--pilot" in args
    var map := "big_sur"
    var sync := ""
    for arg in args:
        if arg.begins_with("--map="): map = arg.trim_prefix("--map=")
        if arg.begins_with("--sync="): sync = arg.trim_prefix("--sync=")
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    print("GUI_RENDERER ", RenderingServer.get_video_adapter_name(), " driver=", DisplayServer.get_name())
    if DisplayServer.get_name() == "headless":
        push_error("Graphical display required")
        quit(1)
        return
    scene.menu.get_node("Actions/PlayRace").pressed.emit()
    scene.map_select.select(0)
    scene.menu.get_node("Flow/MapScreen/Continue").pressed.emit()
    if host and not scene._select_map(map):
        push_error("Host map selection failed")
        quit(1)
        return
    scene.plane_select.select(0 if host or pilot else 2)
    scene.menu.get_node("Flow/PlaneScreen/Continue").pressed.emit()
    scene.network_port.value = 7387
    var network: VBoxContainer = scene.menu.get_node("Flow/NetworkScreen")
    if host:
        scene.host_bind.text = "127.0.0.1"
        network.get_node("HostRace").pressed.emit()
        if scene.local_id != 1:
            push_error("Host failed")
            quit(1)
            return
        print("GUI_HOST_READY map=", scene.active_map_id, " course=", var_to_bytes(scene.gates).hex_encode())
    else:
        scene.address.text = "127.0.0.1"
        network.get_node("JoinRace").pressed.emit()
        if pilot: scene.set_physics_process(false)
    var reported := false
    var both := false
    var passed := false
    var deadline := Time.get_ticks_msec() + 300000
    while Time.get_ticks_msec() < deadline:
        await physics_frame
        if host:
            if scene.players.size() == 3 and not both:
                both = true
                print("GUI_HOST_BOTH clients=2")
            if not passed:
                for id in scene.players:
                    if id != 1 and scene.players[id].type == 0 and scene.players[id].gate > 0:
                        passed = true
                        print("GUI_PILOT_GATE id=", id, " gate=", scene.players[id].gate, " teleports=", scene.players[id].teleports)
            if FileAccess.file_exists(sync + "/exit"):
                await scene._leave_flight()
                if scene.local_id != 0 or not scene.menu.visible:
                    push_error("Host did not return to title")
                    quit(1)
                    return
                print("GUI_EXIT host")
                quit(0)
                return
        else:
            if scene.course_received and scene.visuals.has(scene.local_id):
                if not reported:
                    reported = true
                    print("GUI_CLIENT_READY id=", scene.local_id, " map=", scene.active_map_id, " course=", var_to_bytes(scene.gates).hex_encode())
                if pilot:
                    var visual: Dictionary = scene.visuals[scene.local_id]
                    var direction: Vector3 = visual.target_basis.inverse() * (scene.gates[0] - visual.target_position).normalized()
                    scene.send_controls.rpc_id(1, clampf(direction.y * 3.0, -1.0, 1.0), 0.0, clampf(direction.x * 3.0, -1.0, 1.0), 0.5, false, false, false)
            if reported and scene.local_id == 0 and scene.menu.visible:
                print("GUI_EXIT client")
                quit(0)
                return
    push_error("GUI timed out")
    quit(1)
