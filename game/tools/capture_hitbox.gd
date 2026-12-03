extends SceneTree

func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    scene.set_process(false)
    scene.set_physics_process(false)
    scene.menu.hide()
    if scene.intro_plane:
        scene.intro_plane.hide()
    var plane: Node3D = scene._make_plane_visual(-2, 0)
    plane.position = scene._spawn_position() + Vector3(0.0, 40.0, 0.0)
    plane.rotation_degrees = Vector3(8.0, -35.0, -6.0)
    var debug: Node3D = scene._make_hitbox_debug()
    plane.add_child(debug)
    scene.camera.fov = 45.0
    scene.camera.near = 0.1
    scene.camera.global_position = plane.global_position + Vector3(3.4, 2.0, 3.8)
    scene.camera.look_at(plane.global_position + Vector3(0.0, 0.2, -0.1), Vector3.UP)
    for i in 15:
        await process_frame
    var out_path := "C:/Users/Noah/AppData/Local/hermes/cache/scratch/hitbox-vs-model.png"
    DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
    var img := root.get_viewport().get_texture().get_image()
    var err := img.save_png(out_path)
    print("HITBOX_CAPTURE %d %dx%d %s" % [err, img.get_width(), img.get_height(), out_path])
    quit(0 if err == OK else 1)
