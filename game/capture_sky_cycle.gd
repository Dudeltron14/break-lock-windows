extends SceneTree

func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.menu.hide()
    scene.status.hide()
    scene.intro_plane.queue_free()
    scene.intro_plane = null
    scene.camera.position = scene.START + Vector3(-140, 240, 260)
    scene.camera.look_at(scene.START + Vector3(450, 0, -1400), Vector3.UP)
    var overlay := CanvasLayer.new()
    scene.add_child(overlay)
    var label := Label.new()
    label.position = Vector2(30, 25)
    label.add_theme_font_size_override("font_size", 34)
    label.add_theme_color_override("font_color", Color.WHITE)
    label.add_theme_color_override("font_shadow_color", Color.BLACK)
    label.add_theme_constant_override("shadow_offset_x", 2)
    label.add_theme_constant_override("shadow_offset_y", 2)
    overlay.add_child(label)
    var montage := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
    var titles := ["DAY   /   00:00", "DUSK   /   07:30", "NIGHT   /   15:00", "DAWN   /   22:30"]
    for index in 4:
        scene._set_sky_time(float(index) * 450.0)
        label.text = titles[index]
        for frame in 8:
            await process_frame
        var image := root.get_viewport().get_texture().get_image()
        image.convert(Image.FORMAT_RGBA8)
        image.resize(640, 360, Image.INTERPOLATE_LANCZOS)
        montage.blit_rect(image, Rect2i(0, 0, 640, 360), Vector2i((index % 2) * 640, (index / 2) * 360))
    var error := montage.save_png("res://sky-cycle-preview.png")
    print("SKY_CYCLE_CAPTURE %s 1280x720 four real GPU phases" % error)
    quit(0 if error == OK else 1)
