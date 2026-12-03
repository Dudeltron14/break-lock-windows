extends SceneTree

func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.menu.hide()
    var point := Vector3(1261.5, 196.7, -1552.6)
    scene.camera.global_position = point + Vector3(-72, 55, 30)
    scene.camera.look_at(point + Vector3.UP * 4, Vector3.UP)
    for i in 60:
        await process_frame
    var image := root.get_viewport().get_texture().get_image()
    var error := image.save_png("res://details-preview.png")
    print("DETAILS_CAPTURE %d %dx%d" % [error, image.get_width(), image.get_height()])
    quit(0 if error == OK else 1)
