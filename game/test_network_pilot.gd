extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_physics_process(false) # This test sends controls instead of the idle keyboard sampler.
    while true:
        await physics_frame
        if scene.local_id > 1 and scene.course_received and scene.visuals.has(scene.local_id):
            var visual: Dictionary = scene.visuals[scene.local_id]
            var direction: Vector3 = visual.target_basis.inverse() * (scene.gates[0] - visual.target_position).normalized()
            scene.send_controls.rpc_id(1, clampf(direction.y * 3.0, -1.0, 1.0), 0.0, clampf(direction.x * 3.0, -1.0, 1.0), 0.5, false, false, false)
