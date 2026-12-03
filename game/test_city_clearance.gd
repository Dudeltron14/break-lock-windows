extends SceneTree

const CityMaps = preload("res://city_maps.gd")

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var world := Node3D.new()
    root.add_child(world)
    var radius := 0.0
    for type in ["trainer", "swept", "delta"]:
        var packed := load("res://planes/%s.glb" % type) as PackedScene
        if packed == null:
            push_error("CITY_CLEARANCE missing aircraft %s" % type)
            quit(1)
            return
        var model := packed.instantiate() as Node3D
        world.add_child(model)
        for mesh in model.find_children("*", "MeshInstance3D", true, false):
            if mesh.mesh == null:
                continue
            var bounds: AABB = mesh.get_aabb()
            for i in 8:
                var corner: Vector3 = model.global_transform.affine_inverse() * (mesh.global_transform * bounds.get_endpoint(i))
                radius = maxf(radius, corner.length())
        model.free()
    if radius <= 0.0:
        push_error("CITY_CLEARANCE aircraft geometry missing")
        quit(1)
        return
    print("CITY_CLEARANCE enclosing aircraft radius: %.2f m" % radius)
    var failed := false
    for id in ["new_york", "tokyo", "chicago"]:
        var data := CityMaps.metadata(id)
        if data.is_empty():
            push_error("CITY_CLEARANCE %s: missing or invalid city asset/metadata" % id)
            failed = true
            continue
        var city := CityMaps.instantiate(data)
        if city == null:
            push_error("CITY_CLEARANCE %s: captured mesh could not instantiate" % id)
            failed = true
            continue
        world.add_child(city)
        await physics_frame
        await physics_frame
        var space := world.get_world_3d().direct_space_state
        var probe: Dictionary = data.get("impact_probe", {})
        if not probe.has("from") or not probe.has("to"):
            push_error("CITY_CLEARANCE %s: missing collision impact probe" % id)
            failed = true
        else:
            var ray := PhysicsRayQueryParameters3D.create(CityMaps.vector(probe.from), CityMaps.vector(probe.to))
            if space.intersect_ray(ray).is_empty():
                push_error("CITY_CLEARANCE %s: captured collision probe missed" % id)
                failed = true
        var points: Array = [CityMaps.vector(data.spawn)]
        for gate in data.gates:
            points.append(CityMaps.vector(gate))
        var sphere := SphereShape3D.new()
        sphere.radius = radius
        var query := PhysicsShapeQueryParameters3D.new()
        query.shape = sphere
        for i in points.size():
            query.transform = Transform3D(Basis.IDENTITY, points[i])
            query.motion = Vector3.ZERO
            if not space.intersect_shape(query, 1).is_empty():
                push_error("CITY_CLEARANCE %s: %s at %s overlaps captured mesh (radius %.2f m)" % [id, "spawn" if i == 0 else "gate %d" % i, points[i], radius])
                failed = true
            if i + 1 < points.size():
                query.motion = points[i + 1] - points[i]
                var fractions := space.cast_motion(query)
                if fractions[0] < 1.0:
                    var near: Vector3 = points[i] + query.motion * fractions[0]
                    push_error("CITY_CLEARANCE %s: %s to gate %d blocked near %s (radius %.2f m, fraction %.3f)" % [id, "spawn" if i == 0 else "gate %d" % i, i + 1, near, radius, fractions[0]])
                    failed = true
        city.free()
    if failed:
        quit(1)
    else:
        print("CITY_CLEARANCE all default connecting paths clear")
        quit(0)
