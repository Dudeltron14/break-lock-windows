extends SceneTree

func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    var viewport := root.get_viewport()
    var montage := Image.create(3840, 720, false, Image.FORMAT_RGBA8)
    scene.menu.get_node("Actions/PlayRace").pressed.emit()
    for step in 3:
        if step == 1:
            scene.menu.get_node("Flow/MapScreen/Continue").pressed.emit()
        elif step == 2:
            scene.plane_select.select(2)
            scene.menu.get_node("Flow/PlaneScreen/Continue").pressed.emit()
            scene.host_bind.text = "100.x.y.z" # Mask private tailnet IP in shareable preview.
        for frame in 8:
            await process_frame
        var frame_image := viewport.get_texture().get_image()
        frame_image.convert(Image.FORMAT_RGBA8)
        montage.blit_rect(frame_image, Rect2i(0, 0, 1280, 720), Vector2i(step * 1280, 0))
    var error := montage.save_png("res://menu-flow-preview.png")
    print("MENU_FLOW_CAPTURE %s three 1280x720 GPU panels" % error)
    quit(0 if error == OK else 1)
