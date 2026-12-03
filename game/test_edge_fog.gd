extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_process(false)
    scene.set_physics_process(false)
    if scene.coastal_look == "legacy" and scene.sky_environment.fog_enabled:
        push_error("EDGE_FOG global camera-relative fog must be disabled in legacy mode")
        quit(1)
        return
    if scene.coastal_look != "legacy" and (not scene.sky_environment.fog_enabled or scene.sky_environment.fog_depth_begin < 900.0):
        push_error("EDGE_FOG coastal atmospheric depth haze must start at >= 900m")
        quit(1)
        return
    if not scene.has_node("EdgeFog"):
        push_error("EDGE_FOG missing stationary perimeter curtains")
        quit(1)
        return
    var curtains: Node3D = scene.get_node("EdgeFog")
    if curtains.get_child_count() != 12:
        push_error("EDGE_FOG expected three layers per edge")
        quit(1)
        return
    for id in scene.CityMaps.IDS:
        if id != "big_sur" and scene.CityMaps.metadata(id).is_empty():
            print("EDGE_FOG_TEST skipped unavailable map ", id)
            continue
        scene.active_map_id = id
        scene._place_edge_fog()
        var bounds: Vector2 = scene._map_bounds()
        for i in 12:
            var wall: MeshInstance3D = curtains.get_child(i)
            var edge := i % 4
            var side := -1.0 if edge % 2 == 0 else 1.0
            var distance: float = wall.position.z if edge < 2 else wall.position.x
            var extent: float = bounds.y if edge < 2 else bounds.x
            var width: float = 2.0 * (bounds.x if edge < 2 else bounds.y)
            if not is_equal_approx(distance, side * (extent - float(i / 4) * 250.0)) or not is_equal_approx(wall.scale.x, width):
                push_error("EDGE_FOG incorrect perimeter for " + id)
                quit(1)
                return
    var before := curtains.global_transform
    scene.camera.position = Vector3(5900, 900, 0)
    scene._update_edge_fog()
    if curtains.global_transform != before or (scene.coastal_look == "legacy" and scene.sky_environment.fog_enabled):
        push_error("EDGE_FOG must not follow camera or enable depth fog in legacy mode")
        quit(1)
        return
    scene._set_sky_time(0)
    var day: Color = curtains.get_child(0).material_override.get_shader_parameter("tint")
    scene._set_sky_time(900)
    var night: Color = curtains.get_child(0).material_override.get_shader_parameter("tint")
    if night.get_luminance() >= day.get_luminance():
        push_error("EDGE_FOG tint must follow day/night")
        quit(1)
        return
    print("EDGE_FOG_TEST stationary, no global fog, day/night passed")
    quit(0)
