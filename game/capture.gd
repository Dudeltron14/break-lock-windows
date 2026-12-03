extends SceneTree

func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene._host(7399, true)
    for i in 75:
        await process_frame
    var img := root.get_viewport().get_texture().get_image()
    var error := img.save_png("res://preview-%s.png" % scene.TYPES[scene.model_choice])
    print("CAPTURE %s %dx%d" % [error, img.get_width(), img.get_height()])
    quit(0 if error == OK else 1)
