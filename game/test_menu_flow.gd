extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _check(ok: bool, message: String) -> bool:
    if not ok:
        push_error("MENU_FLOW_TEST " + message)
        quit(1)
    return ok

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    var actions := scene.menu.get_node_or_null("Actions/PlayRace") as Button
    if not _check(actions != null, "missing Play Race entry"):
        return
    actions.pressed.emit()
    var map := scene.menu.get_node("Flow/MapScreen") as VBoxContainer
    if not _check(map.visible and not scene.menu.get_node("Actions").visible, "map selection did not open"):
        return
    var course := map.get_node("Course") as OptionButton
    course.select(0)
    map.get_node("Continue").pressed.emit()
    var plane := scene.menu.get_node("Flow/PlaneScreen") as VBoxContainer
    if not _check(plane.visible and scene.gates.size() == scene.GATES.size(), "map did not select default course"):
        return
    scene.plane_select.select(2)
    plane.get_node("Continue").pressed.emit()
    await process_frame
    var network := scene.menu.get_node("Flow/NetworkScreen") as VBoxContainer
    if not _check(network.visible and scene.model_choice == 2, "plane choice did not reach network setup"):
        return
    var sample_adapters := [
        {"name": "ethernet", "friendly": "Ethernet", "addresses": ["100.80.1.2"]},
        {"name": "{adapter-guid}", "friendly": "Tailscale", "addresses": ["fd7a:115c:a1e0::1", "100.89.12.3"]},
    ]
    if not _check(scene._tailscale_ipv4(sample_adapters) == "100.89.12.3", "did not select Tailscale adapter IPv4"):
        return
    if not _check(scene._tailscale_ipv4([sample_adapters[0]]) == "", "mistook another 100.x interface for Tailscale"):
        return
    var detected: String = scene._tailscale_ipv4(IP.get_local_interfaces())
    if not _check(scene.host_bind.text == (detected if not detected.is_empty() else "127.0.0.1"), "GUI did not auto-fill a safe host bind IP"):
        return
    var port_row := network.get_node("PortRow") as HBoxContainer
    if not _check(port_row.size.y < 60 and port_row.get_child(0).size.x > 60, "UDP port label wrapped into a giant field"):
        return
    var bounds: Rect2 = scene.menu.get_node("Flow").get_global_rect()
    for field in ["PortRow/Port", "HostBind", "HostRace", "ServerAddress", "JoinRace", "Back"]:
        if not _check(bounds.encloses(network.get_node(field).get_global_rect()), "clipped network field: " + field):
            return
    var port := network.get_node("PortRow/Port") as SpinBox
    if not _check(int(port.value) == scene.PORT, "missing default UDP port"):
        return
    network.get_node("JoinRace").pressed.emit()
    if not _check(scene.menu.visible and scene.title_status.text == "Enter a server address", "empty join did not explain error"):
        return
    var bind := network.get_node("HostBind") as LineEdit
    bind.text = "not-an-ip"
    network.get_node("HostRace").pressed.emit()
    if not _check(scene.menu.visible and scene.title_status.text.begins_with("Invalid host address"), "invalid bind accepted"):
        return
    port.value = 7367
    scene.address.text = "127.0.0.1"
    network.get_node("JoinRace").pressed.emit()
    if not _check(scene.connecting, "GUI join did not begin connecting"):
        return
    network.get_node("Back").pressed.emit()
    if not _check(not scene.connecting and scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "Back did not cancel pending join"):
        return
    plane.get_node("Continue").pressed.emit()
    await process_frame
    bind.text = "127.0.0.1"
    port.value = 7366
    var button := network.get_node("HostRace") as Button
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.position = button.get_global_rect().get_center()
    click.pressed = true
    root.get_viewport().push_input(click, true)
    click.pressed = false
    root.get_viewport().push_input(click, true)
    await process_frame
    if not _check(scene.local_id == 1 and scene.model_choice == 2 and not scene.menu.visible and scene.players.has(1), "GUI host did not launch selected plane"):
        return
    print("MENU_FLOW_TEST map -> plane -> network, validation and GUI host passed")
    quit(0)
