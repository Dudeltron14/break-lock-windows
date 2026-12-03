extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _fail(message: String) -> void:
    push_error("GUI_NETWORK_TEST " + message)
    quit(1)

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var hosting := "--gui-host" in args
    var choice := 2 if "--delta" in args else 0
    var host_ip := "127.0.0.1"
    for arg in args:
        if arg.begins_with("--gui-ip="):
            host_ip = arg.trim_prefix("--gui-ip=")
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    scene.menu.get_node("Actions/PlayRace").pressed.emit()
    scene.map_select.select(0)
    scene.menu.get_node("Flow/MapScreen/Continue").pressed.emit()
    if hosting:
        for arg in args:
            if arg.begins_with("--city="):
                assert(scene._select_map(arg.trim_prefix("--city=")))
    scene.plane_select.select(choice)
    scene.menu.get_node("Flow/PlaneScreen/Continue").pressed.emit()
    var network: VBoxContainer = scene.menu.get_node("Flow/NetworkScreen")
    scene.network_port.value = 7387
    if hosting:
        if host_ip == scene._tailscale_ipv4(IP.get_local_interfaces()):
            if scene.host_bind.text != host_ip:
                _fail("Tailscale host address was not auto-filled")
                return
        else:
            scene.host_bind.text = host_ip
        network.get_node("HostRace").pressed.emit()
        if scene.local_id != 1 or scene.model_choice != choice:
            _fail("host button did not start the selected plane")
            return
        print("GUI_HOST_READY port=7387 model=", choice)
    else:
        network.get_node("JoinRace").pressed.emit()
        if scene.title_status.text != "Enter a server address":
            _fail("empty join did not show validation")
            return
        scene.address.text = host_ip
        network.get_node("JoinRace").pressed.emit()
    # Captured city meshes require substantially longer to load than Big Sur.
    var deadline := Time.get_ticks_msec() + 240000
    while Time.get_ticks_msec() < deadline:
        if hosting and scene.players.size() < 3:
            # Keep the host at the starting line while slow-loading clients join.
            scene.players[1].node.position = scene._spawn_position()
            scene.players[1].velocity = Vector3.ZERO
        if hosting and scene.players.size() == 3:
            # Exercise authoritative checkpoint updates after both clients loaded.
            for id in scene.players:
                if id != 1:
                    scene.players[id].node.position = scene.gates[0]
                    scene.players[id].velocity = Vector3.ZERO
            print("GUI_HOST_BOTH clients=2")
            return
        if not hosting and scene.local_id > 1 and scene.visuals.has(scene.local_id) and not scene.menu.visible and scene.active_gate > 0:
            for index in scene.gates.size():
                var material: StandardMaterial3D = scene.get_node("RaceGate_%d" % index).material_override
                if material.emission_enabled != (index == scene.active_gate):
                    _fail("a received checkpoint update lit the wrong gates")
                    return
            print("GUI_CLIENT_READY id=", scene.local_id, " model=", scene.model_choice, " gates=", scene.gates.size(), " active_gate=", scene.active_gate)
            return
        await create_timer(0.1).timeout
    _fail("timed out waiting for GUI host/join")
