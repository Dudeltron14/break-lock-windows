extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    print("[TEST FFA GATES] Verifying race gate removal in Urban FFA mode...")
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    
    # 1. Mode URBAN_FFA: verify gates are hidden
    scene.active_game_mode = scene.GameMode.URBAN_FFA
    scene._update_race_gates_visibility()
    assert(scene.gates.size() > 0, "Gates must exist in course definition")
    for i in scene.gates.size():
        var gate_node := scene.get_node_or_null("RaceGate_%d" % i) as MeshInstance3D
        assert(gate_node != null, "RaceGate_%d node should exist in scene tree" % i)
        assert(gate_node.visible == false, "RaceGate_%d MUST be hidden in URBAN_FFA mode" % i)
    print("  -> Part 1 Passed: All race gate torus meshes are invisible in URBAN_FFA.")
    
    # 2. Gate passing bypass in URBAN_FFA
    scene._spawn_server_player(10, 0)
    var p: Dictionary = scene.players[10]
    p.node.position = scene.gates[0]
    p.gate = 0
    scene._fly(p, 0.0)
    assert(p.gate == 0, "Gate index must NOT advance in URBAN_FFA mode")
    print("  -> Part 2 Passed: Gate index does not advance in URBAN_FFA mode.")
    
    # 3. Mode GATE_RACE: verify gates become visible and functional
    scene.active_game_mode = scene.GameMode.GATE_RACE
    scene._update_race_gates_visibility()
    scene._highlight_gate(0)
    var gate0 := scene.get_node("RaceGate_0") as MeshInstance3D
    assert(gate0.visible == true, "RaceGate_0 must be visible in GATE_RACE mode")
    p.node.position = scene.gates[0]
    scene._fly(p, 0.0)
    assert(p.gate == 1, "Gate index must advance in GATE_RACE mode")
    print("  -> Part 3 Passed: Gates restore visibility and advance normally in GATE_RACE mode.")
    
    # 4. Missile Visual Heat-Seeker Skin Verification
    print("[TEST MISSILE SKIN] Verifying heat-seeker missile procedural 3D model...")
    var vis: Dictionary = scene._create_projectile_visual(999, 1) # 1 = HEAT_SEEKER_MISSILE
    assert(vis.has("node") and vis.has("trail"), "Projectile visual must have node and trail")
    var m_node: Node3D = vis.node
    assert(m_node.get_child_count() >= 7, "Heat seeker model must have detailed components (fuselage, radome, optic, band, canards, fins, nozzle, plume)")
    print("  -> Missile visual has %d child components." % m_node.get_child_count())
    m_node.queue_free()
    vis.trail.queue_free()
    print("  -> Part 4 Passed: Heat-seeker missile procedural skin constructed successfully.")
    
    print("ALL FFA GATE & MISSILE SKIN TESTS PASSED!")
    quit(0)
