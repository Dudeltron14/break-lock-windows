extends SceneTree

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var game = load("res://main.tscn").instantiate()
    root.add_child(game)
    game.set_physics_process(false)
    game.local_id = 1
    game.first_person = true
    game._spawn_server_player(1, 0)
    game._spawn_server_player(2, 0)
    var p: Dictionary = game.players[1]
    var other: Dictionary = game.players[2]
    p.gate = 2
    p.node.position = Vector3(0, 0, 0)
    game._fly(p, 0.0)
    assert(p.destroyed and p.respawn_in == 2.0 and p.gate == 0 and p.time == 5.0)
    var crash: Vector3 = p.node.position
    var effect_count: int = game.get_child_count()
    game._set_controls(1, 1, 1, 1, 1, true, true, true)
    assert(p.controls == Vector3.ZERO and not p.boosting)
    game._set_visual_snapshot(1, {"p": crash, "r": p.node.rotation, "destroyed": true})
    assert(not game.visuals[1].node.visible and not game.visuals[1].cockpit.visible)
    game._follow_camera(game.visuals[1].node, 0.016)
    assert(game.camera.position.distance_to(crash) < 40.0)
    # Verify crash camera is placed outside building geometry when crashing into a building wall.
    var building := StaticBody3D.new()
    var b_shape := CollisionShape3D.new()
    var b_box := BoxShape3D.new()
    b_box.size = Vector3(60, 120, 60)
    b_shape.shape = b_box
    building.add_child(b_shape)
    game.add_child(building)
    building.global_position = Vector3(500, 760, 500)
    await physics_frame
    await physics_frame
    var wall_crash := Vector3(500, 750, 470) # North face of building (normal -Z, interior is +Z from 470..530)
    game._set_visual_snapshot(1, {"p": wall_crash, "r": Vector3(0, PI, 0), "destroyed": true, "cn": Vector3(0, 0, -1)})
    game._follow_camera(game.visuals[1].node, 0.016)
    var cam_pos: Vector3 = game.camera.global_position
    var b_aabb := AABB(building.global_position - b_box.size * 0.5, b_box.size)
    assert(not b_aabb.has_point(cam_pos), "Crash camera must be outside building geometry")
    assert(cam_pos.distance_to(wall_crash) < 40.0)
    building.free()
    game._fly(p, 1.0)
    game._fly(other, 0.1)
    assert(p.destroyed and p.node.position == crash and p.time == 6.0 and other.time > 0)
    assert(game.get_child_count() == effect_count)
    game.winner_id = 2
    game._fly(p, 1.0)
    assert(not p.destroyed and p.teleports == 1 and p.node.position == game._spawn_slot_position(p.slot))
    game._set_visual_snapshot(1, {"p": p.node.position, "r": p.node.rotation, "teleports": 1})
    assert(not game.visuals[1].node.visible and game.visuals[1].cockpit.visible)
    game._return_to_title("test")
    assert(game.players.is_empty() and game.visuals.is_empty())
    game.free()
    # Let the audio mixer retire stopped playback before the process exits.
    await create_timer(0.25).timeout
    print("CRASH_WATCH_SOLO_OK")
    quit()
