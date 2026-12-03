extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    assert(scene.has_method("_set_sky_time"), "Sky must expose a testable phase setter")
    assert(scene.SKY_CYCLE_SECONDS == 1800.0)
    scene._set_sky_time(0.0)
    var day: Color = scene.sky_material.sky_top_color
    var day_energy: float = scene.sun_light.light_energy
    scene._set_sky_time(450.0)
    var dusk: Color = scene.sky_material.sky_horizon_color
    scene._set_sky_time(900.0)
    var night: Color = scene.sky_material.sky_top_color
    assert(night.get_luminance() < day.get_luminance() * 0.3)
    assert(scene.sun_light.light_energy < day_energy * 0.3)
    scene._set_sky_time(1350.0)
    assert(scene.sky_material.sky_horizon_color != dusk, "Dawn should be distinct from dusk")
    scene._set_sky_time(1800.0)
    assert(scene.sky_clock == 0.0 and scene.sky_material.sky_top_color == day, "30-minute loop must return to day")
    scene._set_sky_time(600.0)
    var halfway: Color = scene.sky_material.sky_top_color
    assert(halfway != day and halfway != night, "Phase transitions must interpolate")
    scene._set_sky_time(0.0)
    scene._process(1.1)
    assert(scene.sky_clock > 1.0, "Cycle should advance in real elapsed seconds")
    print("SKY_CYCLE_TEST day, dusk, night, dawn, interpolated transition, 1800-second wrap passed")
    quit(0)
