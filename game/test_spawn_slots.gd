extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var game = load("res://main.tscn").instantiate()
    root.add_child(game)
    await process_frame
    for map_id in game.CityMaps.IDS:
        assert(game._select_map(map_id))
        game._ensure_terrain_collision()
        await physics_frame
        var positions: Array = []
        for id in range(10, 18):
            game._spawn_server_player(id, 0)
            var plane: Node3D = game.players[id].node
            var p := plane.position
            var bounds: Vector2 = game._map_bounds()
            assert(absf(p.x) <= bounds.x and absf(p.z) <= bounds.y)
            assert(maxf(absf(p.x) / bounds.x, absf(p.z) / bounds.y) > 0.6)
            assert(not positions.has(p))
            positions.append(p)
            assert((-plane.basis.z).dot(Vector3(-p.x, 0, -p.z).normalized()) > 0.99)
            var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 5000, p - Vector3.UP * 5000))
            assert(hit.is_empty() or p.y >= hit.position.y + 100.0)
            game._fly(game.players[id], 0.0)
            assert(game.players[id].gate == 0 and game.players[id].teleports == 0, "Spawn must not pass a gate or crash: %s slot %d" % [map_id, id - 10])
        var freed: Vector3 = positions[3]
        game._peer_disconnected(13)
        game._spawn_server_player(18, 0)
        assert(game.players[18].node.position == freed)
        game._spawn_server_player(19, 0)
        assert(not game.players.has(19))
        game._make_plane_visual(18, 0)
        var pose := {"p": freed, "r": game.players[18].node.rotation, "teleports": 0}
        game._set_visual_snapshot(18, pose)
        assert(game.visuals[18].node.position == freed)
        game.visuals[18].node.queue_free()
        game.visuals.erase(18)
        var state: Dictionary = game.players[18]
        state.gate = 1
        state.lap = 2
        state.node.position = Vector3(game._map_bounds().x + 10, 1000, 0)
        var before: int = game.get_child_count()
        assert(game._update_boundary(state, 5.1))
        assert(game.get_child_count() == before and state.gate == 1 and state.lap == 2)
        if map_id == "big_sur":
            state.node.position = Vector3(0, 0, 0)
            game._fly(state, 0.0)
            assert(game.get_child_count() == before + 1)
            assert(state.gate == 0 and state.lap == 2)
            assert(state.get("destroyed", false))
            game._fly(state, 2.01)
            assert(not state.get("destroyed", false) and state.teleports == 2)
            assert(state.node.position == freed)
        for player_state in game.players.values():
            player_state.node.queue_free()
        game.players.clear()
        await process_frame
    print("SPAWN_SLOTS_OK")
    quit()
