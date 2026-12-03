extends SceneTree

# Run with a real display/Compatibility renderer; headless cannot render shadows.
func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var world := Node3D.new()
    root.add_child(world)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color(0.4, 0.5, 0.6)
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color.WHITE
    env.environment.ambient_light_energy = 0.25
    world.add_child(env)
    var sun := DirectionalLight3D.new()
    sun.directional_shadow_max_distance = 100.0
    world.add_child(sun)
    var mat := ShaderMaterial.new()
    mat.shader = load("res://shaders/city_stylized.gdshader")
    for kind in ["facade", "ground", "vegetation"]:
        mat.set_shader_parameter(kind + "_tex", load("res://textures/stylized_city/%s.png" % kind))
    var ground := MeshInstance3D.new()
    ground.mesh = PlaneMesh.new()
    ground.mesh.size = Vector2(50, 50)
    ground.material_override = mat
    world.add_child(ground)
    var building := MeshInstance3D.new()
    building.mesh = BoxMesh.new()
    building.mesh.size = Vector3(6, 10, 6)
    building.position = Vector3(0, 5, 0)
    building.material_override = mat
    world.add_child(building)
    var camera := Camera3D.new()
    camera.position = Vector3(22, 28, 30)
    world.add_child(camera)
    camera.look_at(Vector3.ZERO)
    camera.current = true
    var masks: Array = []
    for angle in 2:
        sun.rotation_degrees = Vector3(-45, -55 if angle == 0 else 55, 0)
        var images: Array[Image] = []
        for enabled in [false, true]:
            sun.shadow_enabled = enabled
            for frame in 20:
                await process_frame
            await RenderingServer.frame_post_draw
            images.append(root.get_texture().get_image())
        if images[0].get_width() < 820 or images[0].get_height() < 420:
            push_error("CITY_SHADOW_GPU_TEST requires at least 820x420 viewport")
            quit(1)
            return
        var mask := {}
        for y in range(300, 420):
            for x in range(500, 820):
                if x >= 585 and x <= 695 and y <= 392:
                    continue
                var a := images[0].get_pixel(x, y)
                var b := images[1].get_pixel(x, y)
                if (a.r + a.g + a.b) - (b.r + b.g + b.b) > 60.0 / 255.0:
                    mask[Vector2i(x, y)] = true
        masks.append(mask)
    var changed := 0
    for p in masks[0]:
        if not masks[1].has(p): changed += 1
    for p in masks[1]:
        if not masks[0].has(p): changed += 1
    if masks[0].size() <= 1000 or masks[1].size() <= 50 or changed <= 1000:
        push_error("CITY_SHADOW_GPU_TEST failed: %d %d %d" % [masks[0].size(), masks[1].size(), changed])
        quit(1)
        return
    print("CITY_SHADOW_GPU_TEST passed: shadow pixels %d/%d, moved %d" % [masks[0].size(), masks[1].size(), changed])
    quit(0)
