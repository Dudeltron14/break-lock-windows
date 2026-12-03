extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _lit_gate(scene: Node3D, expected: int) -> bool:
    for i in scene.gates.size():
        var material := scene.get_node("RaceGate_%d" % i).material_override as StandardMaterial3D
        if material == null or material.emission_enabled != (i == expected):
            push_error("GATE_SEQUENCE_TEST expected only gate %d lit, mismatch at %d" % [expected, i])
            quit(1)
            return false
    return true

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_physics_process(false)
    scene._set_course(scene.GATES.duplicate())
    scene.local_id = 1
    scene._spawn_server_player(1, 0)
    if not _lit_gate(scene, 0):
        return
    var state: Dictionary = scene.players[1]
    state.node.position = scene.gates[0]
    scene._fly(state, 0.0)
    if not _lit_gate(scene, 1):
        return
    state.node.position.y = 0
    scene._fly(state, 0.0)
    assert(state.get("destroyed", false))
    scene._fly(state, 2.01)
    assert(not state.get("destroyed", false))
    assert(state.gate == 0 and state.node.position == scene._spawn_slot_position(state.slot) and state.teleports == 1)
    if not _lit_gate(scene, 0):
        return
    for index in scene.gates.size():
        state.node.position = scene.gates[index]
        scene._fly(state, 0.0)
        if not _lit_gate(scene, index + 1 if index + 1 < scene.gates.size() else -1):
            return
    # The same snapshot path used by the host must choose this player's target,
    # never a rival's gate, and clear the light when anyone wins.
    scene.local_id = 7
    scene._apply_local_snapshot({7: {"p": scene.START, "r": Vector3.ZERO, "t": 0, "g": 2, "w": 0}})
    if not _lit_gate(scene, 2):
        return
    scene._apply_local_snapshot({7: {"p": scene.START, "r": Vector3.ZERO, "t": 0, "g": 2, "w": 9}})
    if not _lit_gate(scene, -1):
        return
    scene._set_course(scene.GATES.duplicate(), true)
    if not _lit_gate(scene, -1):
        return
    print("GATE_SEQUENCE_TEST start, pass, respawn, finish, per-player snapshot and editor colors passed")
    quit(0)
