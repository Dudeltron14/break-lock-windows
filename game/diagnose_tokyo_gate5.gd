extends SceneTree

const CityMaps = preload("res://city_maps.gd")

func _initialize() -> void:
    call_deferred("_search")

func _search() -> void:
    var data := CityMaps.metadata("tokyo")
    if data.is_empty() or data.gates.size() < 5:
        push_error("TOKYO_GATE5 missing capture or gates")
        quit(1)
        return
    var world := Node3D.new()
    root.add_child(world)
    var city := CityMaps.instantiate(data)
    if city == null:
        push_error("TOKYO_GATE5 could not instantiate captured collision")
        quit(1)
        return
    world.add_child(city)
    await physics_frame
    await physics_frame
    var space := world.get_world_3d().direct_space_state
    var probe: Dictionary = data.impact_probe
    if space.intersect_ray(PhysicsRayQueryParameters3D.create(CityMaps.vector(probe.from), CityMaps.vector(probe.to))).is_empty():
        push_error("TOKYO_GATE5 captured collision probe missed")
        quit(1)
        return
    var start := CityMaps.vector(data.gates[3])
    var original := CityMaps.vector(data.gates[4])
    var sphere := SphereShape3D.new()
    sphere.radius = 3.88
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = sphere
    query.transform = Transform3D(Basis.IDENTITY, start)
    if not space.intersect_shape(query, 1).is_empty():
        push_error("TOKYO_GATE5 gate 4 overlaps captured collision")
        quit(1)
        return
    var candidates: Array = []
    # ponytail: 10 m grid within 100 m horizontal/60 m vertical; refine around winners if needed.
    for dx in range(-10, 11):
        for dz in range(-10, 11):
            for dy in range(-6, 7):
                var offset := Vector3(dx * 10.0, dy * 10.0, dz * 10.0)
                var point := original + offset
                if absf(point.x) > float(data.bounds[0]) or absf(point.z) > float(data.bounds[1]):
                    continue
                if point.y < float(data.mesh_bounds.min[1]) + sphere.radius or point.y > float(data.mesh_bounds.max[1]) - sphere.radius:
                    continue
                query.transform = Transform3D(Basis.IDENTITY, point)
                query.motion = Vector3.ZERO
                if not space.intersect_shape(query, 1).is_empty():
                    continue
                query.transform = Transform3D(Basis.IDENTITY, start)
                query.motion = point - start
                if space.cast_motion(query)[0] < 1.0:
                    continue
                var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(point, Vector3(point.x, float(data.mesh_bounds.min[1]) - 1.0, point.z)))
                if ground.is_empty():
                    continue
                candidates.append({"point": point, "offset": offset, "distance_sq": offset.length_squared(), "ground": ground.position.y})
    candidates.sort_custom(func(a, b):
        if a.distance_sq != b.distance_sq: return a.distance_sq < b.distance_sq
        if a.offset.x != b.offset.x: return a.offset.x < b.offset.x
        if a.offset.z != b.offset.z: return a.offset.z < b.offset.z
        return a.offset.y < b.offset.y
    )
    print("TOKYO_GATE5 %d clear candidates; sorted by displacement (m), ties x/z/y; ground is captured mesh, not necessarily road" % candidates.size())
    for i in mini(20, candidates.size()):
        var c: Dictionary = candidates[i]
        print("%02d point=%s offset=%s displacement=%.2f ground_y=%.2f height=%.2f" % [i + 1, c.point, c.offset, sqrt(c.distance_sq), c.ground, c.point.y - c.ground])
    quit(0 if not candidates.is_empty() else 1)
