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
    scene.camera.look_at(scene.START + Vector3(450, 450, -1400), Vector3.UP)
    scene._set_sky_time(900.0)
    for frame in 12:
        await process_frame
    var image := root.get_viewport().get_texture().get_image()
    image.convert(Image.FORMAT_RGBA8)
    var visible := 0
    for y in range(30, 340):
        for x in range(220, 1220):
            if image.get_pixel(x, y).b > 0.35:
                visible += 1
    if visible < 40:
        push_error("STAR_CAPTURE expected visible night stars; only %d bright sky pixels" % visible)
        quit(1)
        return
    var error := image.save_png("res://star-night-preview.png")
    print("STAR_NIGHT_CAPTURE %s 1280x720 real GPU night, %d bright sky pixels" % [error, visible])
    quit(0 if error == OK else 1)
