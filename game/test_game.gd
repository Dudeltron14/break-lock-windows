extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    scene._set_course(scene.GATES.duplicate()) # The player may have a saved custom course.
    var tokyo_cruise := [95.55, 127.4, 73.5, 136.5]
    var tokyo_max := [141.05, 182.0, 87.5, 199.5]
    var scale: float = scene._map_speed_scale()
    for choice in scene.TYPES.size():
        if not is_equal_approx(scene.TOKYO_FLIGHT[choice].cruise, tokyo_cruise[choice]) or not is_equal_approx(scene.TOKYO_FLIGHT[choice].max, tokyo_max[choice]):
            push_error("RACE_TEST Tokyo baseline aircraft %d handling changed unexpectedly" % choice)
            quit(1)
            return
        if not is_equal_approx(scene.FLIGHT[choice].cruise, tokyo_cruise[choice] * scale) or not is_equal_approx(scene.FLIGHT[choice].max, tokyo_max[choice] * scale):
            push_error("RACE_TEST aircraft %d map-scaled handling mismatch" % choice)
            quit(1)
            return
    assert(scene.TOKYO_FLIGHT[1].max < 331.5 and scene.TOKYO_FLIGHT[1].cruise < 214.5)
    scene._host(7299, false)
    scene._spawn_server_player(1, 0)
    var state: Dictionary = scene.players[1]
    var passed := 0
    var cruise: float = scene.FLIGHT[0].cruise
    state.throttle = 1.0
    state.throttle_target = 1.0
    state.boosting = true
    scene._fly(state, 0.25)
    assert(state.speed > cruise)
    passed += 1
    var boosted: float = state.speed
    state.brake = true
    state.boosting = false
    scene._fly(state, 0.25)
    assert(state.speed < boosted)
    passed += 1
    state.brake = false
    state.throttle = 0.5
    state.throttle_target = 0.5
    scene._set_controls(1, 0, 0, 1, 0.5, false, false, false)
    state.node.basis = Basis.IDENTITY
    state.velocity = Vector3(0, 0, -state.speed)
    scene._fly(state, 0.2)
    assert((-state.node.global_basis.z).x > 0.0)
    passed += 1
    state.node.basis = Basis.IDENTITY
    state.velocity = Vector3(0, 0, -cruise)
    state.speed = cruise
    state.controls = Vector3.ZERO
    state.boost = 0.04
    state.input_age = 0.0
    state.boosting = true
    state.throttle = 1.0
    scene._fly(state, 0.5)
    assert(state.boost == 0.0)
    passed += 1
    state.boosting = false
    state.throttle = 0.5
    scene._fly(state, 0.5)
    assert(state.boost > 0.0)
    passed += 1
    state.node.basis = Basis.IDENTITY.rotated(Vector3.BACK, 0.6)
    state.velocity = Vector3(0, 0, -cruise)
    scene._fly(state, 0.3)
    assert(absf(state.velocity.x) > 0.4) # Banking redirects lift, not just the model.
    passed += 1
    state.node.basis = Basis.IDENTITY
    state.velocity = Vector3(0, 0, -cruise * 0.35)
    var height: float = state.node.position.y
    scene._fly(state, 0.2)
    assert(state.node.position.y < height) # Low airspeed cannot sustain lift.
    passed += 1
    state.throttle = 0.0
    state.controls = Vector3.ZERO
    for choice in scene.TYPES.size():
        scene._spawn_server_player(100 + choice, choice)
        var preset: Dictionary = scene.players[100 + choice]
        var altitude: float = preset.node.position.y
        for step in 60:
            scene._fly(preset, 1.0 / 60.0)
        assert(absf(preset.speed - scene.FLIGHT[choice].cruise) < 2.0)
        assert(absf(preset.node.position.y - altitude) < 2.0)
        passed += 1
    assert(scene.get_node("AlephTerrain").get_child(0).get_surface_override_material(0) is ShaderMaterial)
    var mapped := scene.get_node("MappedDetails").find_children("*", "MeshInstance3D", true, false)
    assert(mapped.size() > 0)
    var finishes := {}
    for item in mapped:
        var part := item as MeshInstance3D
        for surface in part.mesh.get_surface_count():
            var material := part.get_surface_override_material(surface) as ShaderMaterial
            if material:
                finishes[int(material.get_shader_parameter("kind"))] = material.get_shader_parameter("surface_tex")
            else:
                print("UNFINISHED_SURFACE ", part.get_active_material(surface).resource_name)
    assert(finishes.size() == 4)
    for kind in finishes:
        assert(finishes[kind] is Texture2D)
    passed += 1
    assert(scene.get_node("CoastalWater").material_override is ShaderMaterial)
    var ocean := scene.get_node("CoastalWater").mesh as PlaneMesh
    if ocean.size.x < scene.camera.far * 2.0 or ocean.size.y < scene.camera.far * 2.0:
        push_error("RACE_TEST ocean plane ends inside the camera's far view")
        quit(1)
        return
    for choice in scene.TYPES.size():
        scene._make_plane_visual(20 + choice, choice)
        var parts: Array[Node] = scene.visuals[20 + choice].node.find_children("*", "MeshInstance3D", true, false)
        assert(parts.size() > 0)
        for item in parts:
            var part := item as MeshInstance3D
            for surface in part.mesh.get_surface_count():
                assert(part.get_surface_override_material(surface) is ShaderMaterial)
    var mesh: MeshInstance3D = scene.get_node("AlephTerrain").get_child(0)
    var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var high := Vector3.ZERO
    for point in vertices:
        if point.y > high.y:
            high = point
    var expected_respawn: Vector3 = scene._spawn_slot_position(state.slot)
    var previous_teleports: int = state.teleports
    state.node.position = high + Vector3.UP * 3
    scene._fly(state, 0.0)
    assert(not state.get("destroyed", false))
    state.node.position = high + Vector3.UP * 0.25
    scene._fly(state, 0.0)
    assert(state.get("destroyed", false))
    scene._fly(state, 2.01)
    assert(not state.get("destroyed", false))
    if state.node.position != expected_respawn or state.teleports != previous_teleports + 1:
        push_error("mountain collision did not respawn")
        quit(1)
        return
    passed += 1
    scene.active_game_mode = scene.GameMode.GATE_RACE
    scene._update_race_gates_visibility()
    for i in scene.GATES.size():
        state.node.position = scene.GATES[i]
        scene._fly(state, 0.0)
        if state.gate != ((i + 1) % scene.GATES.size()):
            push_error("gate %d did not advance" % i)
            quit(1)
            return
        passed += 1
    if scene.winner_id != 1 or state.lap != 1:
        push_error("server did not declare first-lap winner")
        quit(1)
        return
    passed += 1
    var time: float = state.time
    scene._fly(state, 1.0)
    if state.time != time:
        push_error("simulation continued after finish")
        quit(1)
        return
    passed += 1
    var first_copy: Node3D = scene._make_plane_visual(9101, 1)
    var second_copy: Node3D = scene._make_plane_visual(9102, 1)
    var first_part := first_copy.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
    var second_part := second_copy.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
    assert(first_part.get_surface_override_material(0) == second_part.get_surface_override_material(0), "Identical aircraft must share their stable shader finish across intro/race transitions")
    passed += 1

    # Milestone 2: Interceptor GLB and Section A-A Cockpit verification
    var doc := GLTFDocument.new()
    var doc_state := GLTFState.new()
    var gltf_err := doc.append_from_file("res://planes/interceptor.glb", doc_state)
    assert(gltf_err == OK, "interceptor.glb must load cleanly via GLTFDocument")
    var interceptor_model: Node3D = doc.generate_scene(doc_state)
    assert(interceptor_model != null, "interceptor.glb scene generation must succeed")
    var interceptor_meshes := interceptor_model.find_children("*", "MeshInstance3D", true, false)
    assert(interceptor_meshes.size() > 0, "interceptor must contain mesh instances")
    var total_surfaces := 0
    for m in interceptor_meshes:
        total_surfaces += (m as MeshInstance3D).mesh.get_surface_count()
    assert(total_surfaces >= 5, "interceptor must have at least 5 material surfaces")
    passed += 1

    var interceptor_cockpit: Node3D = scene.Cockpit.new(3)
    root.add_child(interceptor_cockpit)
    var cockpit_meshes := interceptor_cockpit.find_children("*", "MeshInstance3D", true, false)
    var cockpit_labels := interceptor_cockpit.find_children("*", "Label3D", true, false)
    assert(cockpit_meshes.size() >= 50, "Interceptor cockpit must have rich procedural meshes")
    assert(cockpit_labels.size() >= 20, "Interceptor cockpit must have diegetic labels")
    var label_texts: Array[String] = []
    for l in cockpit_labels:
        label_texts.append((l as Label3D).text)
    for expected_label in ["COM1", "COM2", "IFF", "LIST", "A-A", "A-G", "3D RADAR · TWS 20NM", "M-GUN 20MM [READY]", "CAUTION", "RWR", "355°"]:
        assert(label_texts.has(expected_label), "Missing expected cockpit label: " + expected_label)
    interceptor_cockpit.queue_free()
    passed += 1

    print("RACE_TEST %d passed, 0 failed" % passed)
    quit(0)
