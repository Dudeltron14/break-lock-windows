extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    scene._host(7301, false)
    for choice in scene.TYPES.size():
        var id: int = 100 + choice
        scene._spawn_server_player(id, choice)
        var state: Dictionary = scene.players[id]
        state.node.position = Vector3(0, 5000, 0)
        state.node.basis = Basis.IDENTITY
        var cruise: float = scene.FLIGHT[choice].cruise
        state.velocity = Vector3(0, 0, -cruise)
        for step in 60:
            scene._set_controls(id, 0, 0, 0, 1.0, false, false, false)
            scene._fly(state, 1.0 / 60.0)
        assert(state.throttle > 0.99 and state.speed > cruise)
        for step in 120:
            scene._set_controls(id, 0, 0, 0, 0.0, false, false, false)
            scene._fly(state, 1.0 / 60.0)
        assert(state.throttle < 0.01 and state.speed < cruise)
        for step in 120:
            scene._set_controls(id, 0, 0, 0, 0.5, false, false, false)
            scene._fly(state, 1.0 / 60.0)
        assert(absf(state.throttle - 0.5) < 0.01)
        scene._set_controls(id, 0, 0, 0, 0.0, true, true, false)
        scene._fly(state, 1.0 / 60.0)
        assert(state.throttle == 0.0 and state.brake)
        scene._set_controls(id, 0, 0, 0, NAN, true, false, true)
        assert(state.throttle_target == 0.0 and state.brake and not state.boosting)
        scene._fly(state, 0.51)
        assert(not state.brake and not state.boosting and state.throttle_target == 0.5)
        state.node.position = Vector3(0, 5000, 0)
        state.node.basis = Basis.IDENTITY
        state.velocity = Vector3(0, 0, -cruise)
        for step in 60:
            scene._set_controls(id, 0, 0, 1, 0.5, false, false, false)
            scene._fly(state, 1.0 / 60.0)
        assert(absf((-state.node.basis.z).x) > 0.5)
        assert(absf(state.node.position.x) > 10.0)
    scene._return_to_title("Synthetic input test")
    scene._host(7301, true, "127.0.0.1")
    var local: Dictionary = scene.players[1]
    local.node.position = Vector3(0, 5000, 0)
    for key in [KEY_W, KEY_S]:
        var event := InputEventKey.new()
        event.keycode = key
        event.pressed = true
        Input.parse_input_event(event)
        for step in 45:
            await physics_frame
        await process_frame
        assert(local.throttle_target == (1.0 if key == KEY_W else 0.0))
        assert(local.input_age < 0.5)
        assert(local.throttle > 0.5 if key == KEY_W else local.throttle < 0.5)
        event = InputEventKey.new()
        event.keycode = key
        event.pressed = false
        Input.parse_input_event(event)
        for step in 3:
            await physics_frame
        await process_frame
        assert(local.throttle_target == 0.5)
    print("THROTTLE_HANDLING_TEST passed")
    quit(0)
