extends SceneTree
## Godot --path game --script res://tools/verify_animated_livery.gd -- <capture-dir>

const Paint = preload("res://planes/skins/finishes/paint_finish.gd")
const FINISH_DIR = "res://planes/skins/finishes/"
var view: SubViewport
var camera: Camera3D

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() not in [1, 2] or (args.size() == 2 and args[1] != "--clip") or DisplayServer.get_name() == "headless":
        fail("Pass a capture directory, optionally --clip, and use a graphical renderer")
        return
    var output := args[0]
    if DirAccess.make_dir_recursive_absolute(output) != OK:
        fail("Could not create capture directory")
        return
    view = SubViewport.new()
    view.size = Vector2i(960, 540)
    view.own_world_3d = true
    view.transparent_bg = true
    view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color(0.72, 0.80, 1.0)
    env.environment.ambient_light_energy = 0.65
    view.add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-45, -35, 0)
    sun.light_energy = 0.95
    view.add_child(sun)
    camera = Camera3D.new()
    view.add_child(camera)
    camera.current = true

    var jet := Node3D.new()
    view.add_child(jet)
    var model := load("res://planes/skins/f16/f16-midnight-circuit.glb").instantiate() as Node3D
    model.scale = Vector3.ONE * 0.36
    model.rotation_degrees.y = 90.0
    jet.add_child(model)
    var detail := load(FINISH_DIR + "midnight-circuit-detail.png") as Texture2D
    var applied := Paint.apply_to(model, "midnight-circuit", detail)
    if applied == 0:
        fail("No imported livery paint matched")
        return
    var material_set: Array[ShaderMaterial] = []
    for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        for i in part.mesh.get_surface_count():
            var material := part.get_surface_override_material(i) as ShaderMaterial
            if material != null and not material_set.has(material):
                material_set.append(material)

    if material_set.is_empty():
        fail("No production paint shader bound")
        return
    for material: ShaderMaterial in material_set:
        if material.shader != Paint.FINISH_SHADER:
            fail("Production Midnight Circuit shader is not bound")
            return

    for close_view in [true, false]:
        jet.rotation_degrees.z = -15.0 if close_view else -9.0
        camera.position = Vector3(4.5, 5.4, 5.2) if close_view else Vector3(0, 3.45, 14.0)
        camera.fov = 46.0 if close_view else 65.0
        camera.look_at(Vector3(0, 0, -0.35))
        var start := await frame()
        await create_timer(0.85).timeout
        var later := await frame()
        for material: ShaderMaterial in material_set:
            material.set_shader_parameter("animate_livery", false)
        var baseline := await frame()
        for material: ShaderMaterial in material_set:
            material.set_shader_parameter("animate_livery", null)
        var changes := changed_pixels(start, later)
        var start_delta := changed_pixels(baseline, start)
        var later_delta := changed_pixels(baseline, later)
        var minimum := 550 if close_view else 60
        print("%s changed=%s baseline_delta=%s/%s paint_surfaces=%d" % ["close" if close_view else "chase", changes, start_delta, later_delta, applied])
        if changes.x < minimum or maxi(start_delta.x, later_delta.x) < minimum or changes.y + start_delta.y + later_delta.y != 0:
            fail("Expected animated paint with unchanged silhouette")
            return
        var row := 0
        for image: Image in [baseline, start, later]:
            var capture := Image.create(view.size.x, view.size.y, false, Image.FORMAT_RGBA8)
            capture.fill(Color("212c42"))
            capture.blend_rect(image, Rect2i(Vector2i.ZERO, view.size), Vector2i.ZERO)
            if capture.save_png(output.path_join("%s-%d.png" % ["close" if close_view else "chase", row])) != OK:
                fail("Could not save frame")
                return
            row += 1

    if args.size() == 2:
        for animated in [false, true]:
            for material in material_set:
                material.set_shader_parameter("animate_livery", animated)
            for i in 96:
                var phase := TAU * float(i) / 96.0
                jet.rotation_degrees.z = -10.0 + 8.0 * sin(phase)
                camera.position = Vector3(1.8 * sin(phase), 3.7, 12.5)
                camera.look_at(Vector3(0, 0, -0.35))
                await RenderingServer.frame_post_draw
                var image := view.get_texture().get_image()
                var canvas := Image.create(view.size.x, view.size.y, false, Image.FORMAT_RGBA8)
                canvas.fill(Color("212c42"))
                image.convert(Image.FORMAT_RGBA8)
                canvas.blend_rect(image, Rect2i(Vector2i.ZERO, view.size), Vector2i.ZERO)
                if canvas.save_png(output.path_join("%d-%03d.png" % [int(animated), i])) != OK:
                    fail("Could not save moving-camera frame")
                    return
    print("ANIMATED_LIVERY_GPU_OK device=%s renderer=%s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method()])
    quit()

func frame() -> Image:
    for i in 3:
        await process_frame
        await RenderingServer.frame_post_draw
    var result := view.get_texture().get_image()
    result.convert(Image.FORMAT_RGBA8)
    return result

func changed_pixels(a: Image, b: Image) -> Vector2i:
    var result := Vector2i.ZERO
    var aa := a.get_data()
    var bb := b.get_data()
    for i in range(0, aa.size(), 4):
        if aa[i + 3] != bb[i + 3]:
            result.y += 1
        elif aa[i + 3] > 0 and maxi(absi(aa[i] - bb[i]), maxi(absi(aa[i + 1] - bb[i + 1]), absi(aa[i + 2] - bb[i + 2]))) >= 4:
            result.x += 1
    return result

func fail(message: String) -> void:
    push_error(message)
    quit(1)
