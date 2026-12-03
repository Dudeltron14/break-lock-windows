extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_process(false)
    scene.set_physics_process(false)
    scene._ui_layer.hide()
    scene.intro_plane.hide()
    root.mode = Window.MODE_WINDOWED
    root.size = Vector2i(1280, 720)
    root.content_scale_size = root.size
    root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
    root.scaling_3d_scale = 1.0
    scene.local_id = 1
    scene._set_sky_time(0.0)
    var plane: Node3D = scene._make_plane_visual(1, 0)
    plane.global_position = Vector3(-875, 610, 1100)
    scene._toggle_camera()
    scene._follow_camera(plane, 1.0)
    var rain: MeshInstance3D = scene.storm_rain
    if rain == null:
        push_error("Run this GPU check with --weather=storm")
        quit(1)
        return
    (rain.material_override as ShaderMaterial).set_shader_parameter("replay_time", 5.0)
    scene.visuals[1].cockpit.get_node("WindshieldDrops").hide()
    var wet := await frame()
    rain.hide()
    var dry := await frame()
    var sky := differences(wet, dry, Rect2i(400, 100, 480, 160))
    var panel := differences(wet, dry, Rect2i(425, 520, 420, 75))
    print("RAIN_OCCLUSION sky=%d panel=%d" % [sky, panel])
    var out := OS.get_environment("RAIN_QA_PREVIEW")
    if not out.is_empty():
        wet.save_png(out)
    if sky < 50 or panel != 0:
        push_error("Airborne rain must be visible outside and occluded by the dashboard")
        quit(1)
        return
    print("RAIN_OCCLUSION_OK")
    quit(0)

func frame() -> Image:
    for i in 8:
        await process_frame
        await RenderingServer.frame_post_draw
    return root.get_texture().get_image()

func differences(a: Image, b: Image, rect: Rect2i) -> int:
    var changes := 0
    for y in range(rect.position.y, rect.end.y):
        for x in range(rect.position.x, rect.end.x):
            if absf(a.get_pixel(x, y).r - b.get_pixel(x, y).r) > 0.04:
                changes += 1
    return changes
