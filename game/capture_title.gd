extends SceneTree

func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    assert(scene.menu.visible and scene.intro_plane)
    scene.intro_clock = 2.0
    scene._update_intro()
    for i in 5:
        await process_frame
    var image := root.get_viewport().get_texture().get_image()
    var error := image.save_png("res://title-preview.png")
    print("TITLE_CAPTURE %s %dx%d" % [error, image.get_width(), image.get_height()])
    quit(0 if error == OK else 1)
