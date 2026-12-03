extends SceneTree
## GPU replay: --fixed-fps 60 --script res://tools/verify_jet_tracers.gd -- [--baseline] [--out=...]

const STEP := 1.0 / 60.0
const SIZE := Vector2i(1280, 720)

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var baseline := "--baseline" in args
    var out := ""
    for arg in args:
        if arg.begins_with("--out="):
            out = arg.trim_prefix("--out=")
    if DisplayServer.get_name() == "headless" or (out != "" and DirAccess.make_dir_recursive_absolute(out) != OK):
        _fail("GPU and writable output required")
        return
    seed(12)
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_physics_process(false)
    scene.set_process(false)
    scene._ui_layer.hide()
    scene.intro_plane.hide()
    scene.menu.hide()
    scene._set_sky_time(0.0)
    scene.camera.get_world_3d().environment.glow_enabled = false
    root.mode = Window.MODE_WINDOWED
    root.size = SIZE
    root.content_scale_size = SIZE
    root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
    root.scaling_3d_scale = 1.0
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    scene.local_id = 1
    scene.configured_fov = 78.0
    var plane: Node3D = scene._make_plane_visual(1, 0)
    var visual: Dictionary = scene.visuals[1]
    visual.speed = 96.0
    scene.combat_manager.register_player(1, 0)
    var start := Vector3(-875, 610, 1100)
    var attitude := Basis(Vector3.UP, -0.31) * Basis(Vector3.RIGHT, -0.14) * Basis(Vector3.BACK, -0.10)
    for i in 72:
        await process_frame
    for view: String in ["chase", "cockpit"]:
        if view == "cockpit":
            scene._toggle_camera()
        for profile: String in ["gun", "cannon"]:
            var slot := 0 if profile == "gun" else 1
            plane.global_transform = Transform3D(attitude, start)
            scene.camera.global_position = start + attitude.z * 12.0 + Vector3.UP * 3.5
            scene._follow_camera(plane, 1.0)
            for frame in (66 if out != "" else 14):
                var pose := Transform3D(attitude * Basis(Vector3.BACK, 0.10 * sin(frame * 0.055)), start - attitude.z * (96.0 * frame * STEP))
                plane.global_transform = pose
                visual.target_position = pose.origin
                visual.target_basis = pose.basis
                scene.sky_update_clock = 0.0
                if frame < 24 and frame % (5 if slot == 0 else 8) == 0:
                    var direction := pose.basis * Vector3(0.065, -0.045, -1.0)
                    var fired: Dictionary = scene.combat_manager.fire_primary(1, scene.primary_muzzle(pose, 0), direction, false, {}, null, slot)
                    if not fired.get("success", false):
                        _fail("fixture could not spawn " + profile)
                        return
                scene.combat_manager.update_projectiles(STEP, null, {})
                scene._process(STEP)
                if not baseline and frame == 1:
                    var projectiles: Dictionary = scene.projectile_visuals
                    if projectiles.size() != 1:
                        _fail("expected one " + profile + " visual")
                        return
                    var tracer: MeshInstance3D = projectiles.values()[0].node.get_child(0)
                    if not (tracer.material_override is ShaderMaterial and tracer.mesh is QuadMesh and projectiles.values()[0].trail == null):
                        _fail(profile + " is missing its single tapered tracer")
                        return
                await RenderingServer.frame_post_draw
                if not baseline and out == "" and frame == 2 and view == "chase":
                    if not await _check_depth(scene.camera, scene.projectile_visuals.values()[0].node, 30 if slot == 0 else 50):
                        _fail(profile + " must be visible in chase and disappear behind opaque geometry")
                        return
                if out != "":
                    var image := root.get_texture().get_image()
                    if image == null or image.get_size() != SIZE or image.save_png("%s/%s-%s-%03d.png" % [out, view, profile, frame]) != OK:
                        _fail("invalid frame output")
                        return
            scene.combat_manager.active_projectiles.clear()
            scene._process(0.0)
            if not scene.projectile_visuals.is_empty():
                _fail("expired tracers were not removed")
                return
    print("JET_TRACERS_GPU passed on ", RenderingServer.get_video_adapter_name())
    quit()

func _check_depth(camera: Camera3D, tracer: Node3D, minimum_bright_pixels: int) -> bool:
    var rect := Rect2i(Vector2i(520, 220), Vector2i(240, 320))
    var visible := root.get_texture().get_image().get_region(rect)
    tracer.hide()
    await RenderingServer.frame_post_draw
    var hidden := root.get_texture().get_image().get_region(rect)
    var pixels := 0
    for y in rect.size.y:
        for x in rect.size.x:
            if visible.get_pixel(x, y).r - hidden.get_pixel(x, y).r > 0.12:
                pixels += 1
    var cover := MeshInstance3D.new()
    cover.mesh = BoxMesh.new()
    var matte := StandardMaterial3D.new()
    matte.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    cover.material_override = matte
    cover.scale = Vector3(100, 100, 1)
    cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    camera.add_child(cover)
    cover.position.z = -9.0
    await process_frame
    await RenderingServer.frame_post_draw
    var occluded := root.get_texture().get_image().get_region(rect)
    tracer.show()
    await process_frame
    await RenderingServer.frame_post_draw
    var covered := root.get_texture().get_image().get_region(rect)
    cover.queue_free()
    var leaks := 0
    for y in rect.size.y:
        for x in rect.size.x:
            if absf(covered.get_pixel(x, y).r - occluded.get_pixel(x, y).r) > 0.04:
                leaks += 1
    print("JET_TRACERS_GPU chase bright pixels: ", pixels, "; pixels changed behind cover: ", leaks)
    return pixels >= minimum_bright_pixels and leaks == 0

func _fail(message: String) -> void:
    push_error("JET_TRACERS_GPU " + message)
    quit(1)
