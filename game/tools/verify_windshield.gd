extends SceneTree
## Graphical check/capture: --fixed-fps 24 --script res://tools/verify_windshield.gd -- --weather=storm [--control] [--out=...] [--airframe=0]

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var control := "--control" in args
    var storm := "--weather=storm" in args
    var out := ""
    var airframe := 0
    for arg in args:
        if arg.begins_with("--out="):
            out = arg.trim_prefix("--out=")
        elif arg.begins_with("--airframe="):
            airframe = arg.trim_prefix("--airframe=").to_int()
    if DisplayServer.get_name() == "headless" or (not out.is_empty() and DirAccess.make_dir_recursive_absolute(out) != OK):
        _fail("GPU and writable output path required")
        return
    seed(12)
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_physics_process(false)
    scene.set_process(false)
    scene._ui_layer.hide()
    if scene.intro_plane:
        scene.intro_plane.hide()
    scene._set_sky_time(0.0)
    root.mode = Window.MODE_WINDOWED
    root.size = Vector2i(1280, 720)
    root.content_scale_size = root.size
    root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
    root.scaling_3d_scale = 1.0
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    scene.local_id = 1
    scene.configured_fov = 78.0
    var plane: Node3D = scene._make_plane_visual(1, airframe)
    var cockpit: Node3D = scene.visuals[1].cockpit
    var drops := cockpit.get_node_or_null("WindshieldDrops") as MeshInstance3D
    if (drops != null) != storm:
        _fail("local pilot must get glass drops only in storm")
        return
    if drops != null:
        drops.visible = not control
    var start := Vector3(-875, 610, 1100)
    var attitude := Basis(Vector3.UP, -0.31) * Basis(Vector3.RIGHT, -0.06) * Basis(Vector3.BACK, -0.10)
    for view: String in ["chase", "cockpit"]:
        if view == "cockpit":
            scene._toggle_camera()
        plane.global_transform = Transform3D(attitude, start)
        scene.camera.global_position = start + attitude.z * 12.0 + Vector3.UP * 3.5
        scene._follow_camera(plane, 1.0)
        if drops != null and drops.is_visible_in_tree() != (not control and view == "cockpit"):
            _fail("glass must follow actual cockpit visibility")
            return
        for i in 24:
            await process_frame
        for frame in (72 if not out.is_empty() and view == "cockpit" else 1):
            var t := frame / 24.0
            var look := smoothstep(0.8, 1.4, t) - smoothstep(2.0, 2.8, t)
            plane.global_transform = Transform3D(attitude * Basis(Vector3.BACK, -0.22 * look), start - attitude.z * (96.0 * t))
            scene.look_yaw = -0.53 * look
            scene.look_pitch = -0.14 * look
            scene._follow_camera(plane, 1.0 / 24.0)
            if scene.storm_rain:
                scene.storm_rain.material_override.set_shader_parameter("replay_time", t + 4.0)
            if drops != null:
                drops.material_override.set_shader_parameter("replay_time", t + 4.0)
            await RenderingServer.frame_post_draw
            var image := root.get_texture().get_image()
            if image == null or image.get_size() != Vector2i(1280, 720):
                _fail("invalid capture buffer")
                return
            if not out.is_empty() and image.save_png("%s/%s-%03d.png" % [out, view, frame]) != OK:
                _fail("could not save frame")
                return
    print("WINDSHIELD_GPU passed on ", RenderingServer.get_video_adapter_name())
    quit()

func _fail(message: String) -> void:
    push_error("WINDSHIELD_GPU " + message)
    quit(1)
