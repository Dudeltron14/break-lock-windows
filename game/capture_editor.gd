extends SceneTree

func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene._set_course(scene.GATES.duplicate())
    scene.editor.open_editor()
    scene.editor._select(3)
    scene.editor._frame_selected()
    for i in 10:
        await process_frame
    var image := root.get_viewport().get_texture().get_image()
    var error := image.save_png("res://editor-preview.png")
    print("EDITOR_CAPTURE %s %dx%d gates=%d" % [error, image.get_width(), image.get_height(), scene.gates.size()])
    quit(0 if error == OK else 1)
