extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var world := Node3D.new()
    root.add_child(world)
    world.position = Vector3(3, 0, 0)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color(0.25, 0.38, 0.52)
    world.add_child(env)
    var camera := Camera3D.new()
    world.add_child(camera)
    camera.global_position = Vector3(18, 13, 30)
    camera.look_at(Vector3.ZERO)
    camera.current = true
    var effect: Node3D = load("res://explosion_effect.gd").spawn(world, Vector3.ZERO)
    assert(effect.global_position.is_equal_approx(Vector3.ZERO))
    assert(effect.get_child_count() == 56)
    while is_instance_valid(effect) and effect.age < 0.38:
        await process_frame
    if DisplayServer.get_name() != "headless":
        await RenderingServer.frame_post_draw
        var image := root.get_texture().get_image()
        var path := OS.get_environment("TMPDIR").replace("\\", "/") + "/skyline_explosion.png"
        assert(image.save_png(path) == OK)
        print("EXPLOSION_CAPTURE ", path)
    await create_timer(2.0).timeout
    assert(not is_instance_valid(effect))
    print("EXPLOSION_TEST passed: world placement, 55 pieces, cleanup")
    quit()
