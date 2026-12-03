extends SceneTree

const FlightAudio = preload("res://flight_audio.gd")

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var world := Node3D.new()
    root.add_child(world)
    var count := AudioServer.bus_count
    var audio = FlightAudio.create(world)
    assert(AudioServer.bus_count == count + 1)
    assert(audio.engine.playing and audio.wind.playing)
    assert(audio.engine.stream.data.size() > 10000)
    assert(audio.engine.stream.loop_end > 0)
    audio.update_flight(0.0, 0.0, 0.0, 0.0, false, true, 10.0)
    assert(audio.engine.volume_db < -70.0) # Engine off; wind remains independent.
    var idle_pitch: float = audio.engine.pitch_scale
    var idle_wind: float = audio.wind.volume_db
    audio.update_flight(1.0, 330.0, 1.0, 1.0, true, true, 1.0)
    assert(audio.engine.pitch_scale > idle_pitch)
    assert(audio.wind.volume_db > idle_wind)
    assert(audio.filter.cutoff_hz < 2000.0)
    audio.play_explosion(Vector3(100, 200, 300))
    var blast := audio.get_child(2) as AudioStreamPlayer3D
    assert(blast != null and blast.playing and blast.global_position == Vector3(100, 200, 300))
    world.position = Vector3(50, 0, 0)
    assert(blast.global_position == Vector3(100, 200, 300))
    audio.update_flight(0.0, 0.0, 0.0, 0.0, false, false, 10.0)
    assert(audio.engine.volume_db < -70.0)
    audio.free()
    assert(AudioServer.bus_count == count)
    world.free()
    # Let the audio mixer retire stopped playback before the process exits.
    await create_timer(0.25).timeout
    print("flight audio PASS")
    quit()
