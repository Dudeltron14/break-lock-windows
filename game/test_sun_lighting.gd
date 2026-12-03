extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    scene._set_sky_time(0.0)
    var day_direction: Vector3 = scene.sun_light.basis.z
    var day_energy: float = scene.sun_light.light_energy
    assert(scene.sun_light.shadow_enabled)
    scene._set_sky_time(30.0)
    assert(not scene.sun_light.basis.z.is_equal_approx(day_direction), "Sun must move even near a phase stop")
    scene._set_sky_time(450.0)
    var dusk_direction: Vector3 = scene.sun_light.basis.z
    assert(not dusk_direction.is_equal_approx(day_direction))
    scene._set_sky_time(900.0)
    assert(scene.sun_light.light_energy < day_energy * 0.3)
    assert(scene.sky_environment.ambient_light_sky_contribution < 1.0)
    assert(scene.sky_environment.ambient_light_color.get_luminance() > 0.1)
    scene._set_sky_time(1350.0)
    assert(not scene.sun_light.basis.z.is_equal_approx(dusk_direction))
    scene._set_sky_time(1800.0)
    assert(scene.sun_light.basis.z.is_equal_approx(day_direction), "Sun must wrap without a direction jump")
    scene._set_sky_time(731.0)
    var host_direction: Vector3 = scene.sun_light.basis.z
    var host_energy: float = scene.sun_light.light_energy
    scene._set_sky_time(100.0)
    scene._set_sky_time(731.0) # Same setter used when receiving the host's clock.
    assert(scene.sun_light.basis.z.is_equal_approx(host_direction))
    assert(is_equal_approx(scene.sun_light.light_energy, host_energy))
    print("SUN_LIGHTING_TEST passed")
    quit(0)
