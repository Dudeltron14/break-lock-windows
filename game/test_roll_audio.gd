extends SceneTree

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var game = load("res://main.tscn").instantiate()
    root.add_child(game)
    game.set_process(false)
    game.set_physics_process(false)
    game.local_id = 1
    game._spawn_server_player(1, 0)
    var visual: Dictionary = game.visuals[1]
    var audio = game.flight_audio
    visual.throttle = 0.7
    visual.speed = 200.0
    visual.target_basis = Basis.IDENTITY
    for i in 40:
        game._process(0.1)
    var straight: float = audio.engine.pitch_scale
    visual.target_basis = Basis(Vector3.BACK, 0.6)
    game._process(0.1)
    var roll: float = audio.engine.pitch_scale
    if roll <= straight + 0.001:
        print("ROLL_AUDIO_FAIL: pure roll did not modulate pitch: ", straight, " -> ", roll)
        game.free()
        quit(1)
        return
    for i in 60:
        game._process(0.1)
    if absf(audio.engine.pitch_scale - straight) > 0.001:
        print("ROLL_AUDIO_FAIL: stationary bank still modulates")
        game.free()
        quit(1)
        return
    print("ROLL_AUDIO_OK straight=", straight, " rolling=", roll, " stationary_bank=", audio.engine.pitch_scale)
    audio.update_flight(0.3, 200.0, 0.0, 0.0, false, true, 10.0)
    var low: float = audio.engine.pitch_scale
    audio.update_flight(0.8, 200.0, 0.0, 0.0, false, true, 10.0)
    var high: float = audio.engine.pitch_scale
    audio.update_flight(0.8, 200.0, 0.0, 1.0, false, true, 10.0)
    var dive: float = audio.engine.pitch_scale
    audio.update_flight(0.8, 200.0, 0.0, 0.0, false, true, 0.01)
    var smoothed: float = audio.engine.pitch_scale
    if not (high > low and dive > high and smoothed > high and smoothed < dive):
        print("ROLL_AUDIO_FAIL: throttle/dive/smoothing ", [low, high, dive, smoothed])
        game.free()
        quit(1)
        return
    print("PARAMETERS_OK low=", low, " high=", high, " dive=", dive, " smoothed=", smoothed)
    game.free()
    await create_timer(0.25).timeout
    quit(0)
