extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_process(false)
    scene.set_physics_process(false)
    scene._set_sky_time(0.0)
    var storm := "--weather=storm" in OS.get_cmdline_user_args()
    var env: Environment = scene.sky_environment
    var rain: MeshInstance3D = scene.storm_rain
    var ok: bool = (rain != null) == (storm and DisplayServer.get_name() != "headless")
    ok = ok and (scene.sun_light.light_energy < 0.8) == storm
    if storm:
        var day: float = scene.sun_light.light_energy
        var sky := env.sky.sky_material as ShaderMaterial
        ok = ok and env.fog_enabled and env.fog_depth_begin < 900.0 and sky != null
        ok = ok and sky.get_shader_parameter("storm") == true
        if rain != null:
            ok = ok and rain.get_parent() == scene.camera and rain.visible
        scene._set_sky_time(900.0)
        ok = ok and scene.sun_light.light_energy < day and sky.get_shader_parameter("star_gain") == 0.0
        scene._set_sky_time(1800.0)
        ok = ok and scene.sky_clock == 0.0 and is_equal_approx(scene.sun_light.light_energy, day)
    if not ok:
        push_error("STORM_TEST expected opt-in overcast, haze and rain without changing the sky clock")
    else:
        print("STORM_TEST passed (storm=%s)" % storm)
    quit(0 if ok else 1)
