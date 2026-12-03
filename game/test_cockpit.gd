extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.local_id = 1
    scene.menu.hide()
    var remote: Node3D = scene._make_plane_visual(2, 0)
    assert(not scene.visuals[2].has("cockpit"))
    for kind in scene.TYPES.size():
        var plane: Node3D = scene._make_plane_visual(1, kind)
        var cockpit: Node3D = scene.visuals[1].cockpit
        assert(not cockpit.visible and cockpit.get_child_count() > 10)
        assert(cockpit.get_parent() != scene.camera)
        var toggle := InputEventKey.new()
        toggle.keycode = KEY_V
        toggle.pressed = true
        scene._input(toggle)
        assert(cockpit.visible and not plane.visible and remote.visible)
        plane.global_transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(300, 800, -500))
        scene.look_yaw = 0.5
        scene._follow_camera(plane, 1.0)
        assert(cockpit.global_transform.is_equal_approx(plane.global_transform))
        assert(not scene.camera.global_basis.is_equal_approx(cockpit.global_basis))
        assert(is_equal_approx(scene.camera.near, 0.2))
        scene._input(toggle)
        assert(not cockpit.visible and plane.visible and remote.visible)
        plane.queue_free()
        scene.visuals.erase(1)
        await process_frame
        await process_frame
        assert(not is_instance_valid(cockpit))
    print("COCKPIT_TEST passed")
    quit(0)
