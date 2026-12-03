extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    scene._host(17367, true, "127.0.0.1")
    assert(scene.local_id == 1)
    var escape := InputEventKey.new()
    escape.keycode = KEY_ESCAPE
    escape.pressed = true
    root.push_input(escape, true)
    await process_frame
    assert(scene.pause_menu.visible and not paused)
    assert(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
    var race_before: float = scene.players[1].time
    # Wait for simulation ticks, not a wall-clock timer that may expire during a slow frame.
    for tick in 3:
        await physics_frame
    await process_frame
    assert(scene.players[1].time > race_before)
    scene.pause_menu.get_node("Resume").pressed.emit()
    assert(not scene.pause_menu.visible)
    root.push_input(escape, true)
    scene.pause_menu.get_node("Leave").pressed.emit()
    await create_timer(0.3).timeout
    assert(scene.local_id == 0 and scene.players.is_empty() and scene.visuals.is_empty())
    assert(scene.menu.visible and scene.intro_plane != null)
    assert(scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
    var probe := ENetMultiplayerPeer.new()
    assert(probe.create_server(17367, 2) == OK)
    probe.close()
    scene._host(17367, true, "127.0.0.1")
    assert(scene.local_id == 1 and scene.players.has(1))
    print("PAUSE_MENU_TEST passed")
    quit(0)
