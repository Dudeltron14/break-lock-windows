extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var game = load("res://main.tscn").instantiate()
    root.add_child(game)
    await process_frame
    assert(game.FLIGHT[2].max == 125.0 and game.FLIGHT[2].roll > game.FLIGHT[1].roll)
    game.local_id = 1
    game._make_plane_visual(1, 2)
    var pose := {"p": Vector3(10, 1200, 20), "r": Vector3(0, 1, 0), "teleports": 1}
    game.first_person = true
    game._set_visual_snapshot(1, pose)
    assert(game.visuals[1].node.position == pose.p)
    assert(game.visuals[1].cockpit.global_position == pose.p)
    assert(game.camera.global_position.distance_to(pose.p) < 2.0)
    game.visuals[1].node.queue_free()
    game.visuals.clear()
    game.local_id = 0
    for id in game.CityMaps.IDS:
        assert(game._select_map(id))
        await physics_frame
        game._spawn_server_player(11, 2)
        game._spawn_server_player(12, 0)
        var a: Dictionary = game.players[11]
        var b: Dictionary = game.players[12]
        var bounds: Vector2 = game._map_bounds()
        a.node.position = Vector3(bounds.x - 1, 1000, 0)
        assert(not game._update_boundary(a, 1.0) and a.out_time == 0.0)
        a.node.position.x = bounds.x + 1
        assert(not game._update_boundary(a, 2.0) and a.out_time == 2.0)
        assert(game._boundary_warning({"out": a.out_time}).contains("3"))
        assert(b.out_time == 0.0)
        a.node.position.x = bounds.x - 1
        assert(not game._update_boundary(a, 1.0) and a.out_time == 0.0)
        a.gate = 1
        a.lap = 2
        a.node.position = Vector3(0, 1000, -bounds.y - 1)
        assert(not game._update_boundary(a, 4.9))
        assert(game._update_boundary(a, 0.2))
        assert(a.gate == 1 and a.lap == 2 and a.out_time == 0.0)
        assert(absf(a.node.position.x) < bounds.x and absf(a.node.position.z) < bounds.y)
        assert(a.velocity.is_equal_approx(-a.node.global_basis.z * a.speed))
        assert(a.teleports == 1 and b.teleports == 0)
        var center := Vector3(-a.node.position.x, 0, -a.node.position.z)
        if center.length_squared() > 1:
            assert((-a.node.global_basis.z).dot(center.normalized()) > 0.99)
        for player in game.players.values():
            player.node.queue_free()
        game.players.clear()
        await process_frame
    game.queue_free()
    await process_frame
    print("BOUNDARY_TEST_OK")
    quit()
