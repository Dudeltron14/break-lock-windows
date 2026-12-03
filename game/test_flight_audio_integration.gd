extends SceneTree

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var buses := AudioServer.bus_count
    var game = load("res://main.tscn").instantiate()
    root.add_child(game)
    game.set_physics_process(false)
    game.set_process(false)
    game.local_id = 1
    game._spawn_server_player(1, 0)
    var p: Dictionary = game.players[1]
    assert(game.flight_audio != null)
    var audio = game.flight_audio
    p.node.position = Vector3(0, 1000, 0)
    p.velocity = Vector3(0, 0, -150)
    game._set_controls(1, 0, 0, 0, 0, true, false, false)
    game._fly(p, 0.1)
    game._set_visual_snapshot(1, {"p": p.node.position, "r": p.node.rotation, "s": p.speed, "th": p.throttle})
    game._process(1.0)
    var low: float = audio.engine.pitch_scale
    game._set_controls(1, 0.8, 1, 0, 1, true, false, false)
    game._fly(p, 0.1)
    game._set_visual_snapshot(1, {"p": p.node.position, "r": p.node.rotation, "s": p.speed, "th": p.throttle})
    game.first_person = true
    game._process(1.0)
    assert(audio.engine.pitch_scale > low and audio.filter.cutoff_hz < 2000.0)
    var base_children: int = audio.get_child_count()
    game._crash_explosion(p.node.position)
    assert(audio.get_child_count() == base_children + 1) # explosion blast added.
    game._set_visual_snapshot(1, {"p": p.node.position, "r": p.node.rotation, "destroyed": true})
    game._process(10.0)
    assert(audio.engine.volume_db < -70.0)
    game._return_to_title("audio test")
    assert(game.flight_audio == null and AudioServer.bus_count == buses)
    game.free()
    # Let the audio mixer retire stopped playback before the process exits.
    await create_timer(0.25).timeout
    print("FLIGHT_AUDIO_INTEGRATION_OK")
    quit()
