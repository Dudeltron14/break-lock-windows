extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    Engine.max_fps = 240
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.local_id = 1
    scene.first_person = true
    scene.menu.hide()
    var plane: Node3D = scene._make_plane_visual(1, 0)
    # A far target keeps the real snapshot smoothing path moving for the test.
    scene.visuals[1].target_position = plane.position + Vector3(10000, 0, 0)
    var previous := Vector3.ZERO
    var last_tick := 0
    var same_tick_frames := 0
    var moving_same_tick := 0
    var max_step := 0.0
    for i in 180:
        await process_frame
        var current: Vector3 = scene.camera.global_position
        var tick := Engine.get_physics_frames()
        if i > 30:
            var step := current.distance_to(previous)
            max_step = maxf(max_step, step)
            if tick == last_tick:
                same_tick_frames += 1
                if step > 0.0001:
                    moving_same_tick += 1
        previous = current
        last_tick = tick
        OS.delay_msec(4)
    print("RENDER_STUTTER same_tick_frames=%d moving_same_tick=%d max_step=%.3f" % [same_tick_frames, moving_same_tick, max_step])
    if same_tick_frames < 10:
        push_error("RENDER_STUTTER inconclusive: rendering did not exceed physics tick rate")
        quit(2)
    elif moving_same_tick < 5:
        push_error("RENDER_STUTTER camera stays frozen between physics ticks")
        quit(1)
    else:
        quit(0)
