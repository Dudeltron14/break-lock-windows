extends SceneTree

const OUT = "C:/Users/Noah/AppData/Local/hermes/cache/scratch/skyline_"
var game
var record: AudioEffectRecord

func _initialize() -> void:
    call_deferred("run")

func fail(message: String) -> void:
    print("AUDIO_CAPTURE_FAIL: " + message)
    quit(1)

func step(power: float, fp: bool, seconds: float) -> void:
    game.first_person = fp
    for key in [KEY_W, KEY_S]:
        var event := InputEventKey.new()
        event.keycode = key
        event.pressed = (key == KEY_W and power > 0.5) or (key == KEY_S and power <= 0.5)
        Input.parse_input_event(event)
    await create_timer(seconds).timeout

func capture(label: String, power: float, fp: bool, explosion := false) -> Dictionary:
    await step(power, fp, 1.3)
    record.set_recording_active(true)
    if explosion:
        game._crash_explosion(game.camera.global_position + -game.camera.global_basis.z * 10.0)
    await step(power, fp, 1.5)
    record.set_recording_active(false)
    print("FLIGHT ", label, " throttle=", game.players[1].throttle, " speed=", game.players[1].speed, " position=", game.players[1].node.position, " destroyed=", game.players[1].get("destroyed", false))
    if game.players[1].get("destroyed", false) or (power > 0.5 and game.players[1].throttle < 0.9) or (power <= 0.5 and game.players[1].throttle > 0.1):
        return {}
    var wav := record.get_recording()
    print("DEBUG ", label, " bytes=", -1 if wav == null else wav.data.size(), " engine_playing=", game.flight_audio.engine.playing, " paused=", game.flight_audio.engine.stream_paused, " pos=", game.flight_audio.engine.get_playback_position(), " volume=", game.flight_audio.engine.volume_db, " bus=", game.flight_audio.engine.bus, " leaving=", game.leaving, " stream=", game.flight_audio.engine.stream.data.size(), " format=", game.flight_audio.engine.stream.format, " loop=", game.flight_audio.engine.stream.loop_end)
    if wav == null or wav.data.size() < 1000:
        return {}
    var path := OUT + label + ".wav"
    if wav.save_to_wav(path) != OK:
        return {}
    var data := wav.data
    var energy := 0.0
    var high := 0.0
    var prev := 0.0
    var count := 0
    # Difference energy measures high-frequency content relative to total power.
    # Analyze the left channel of the mix after its first 0.15 seconds.
    for i in range(int(wav.mix_rate * 0.15) * 4, data.size() - 3, 4):
        var x := float(data.decode_s16(i)) / 32768.0
        energy += x * x
        high += (x - prev) * (x - prev)
        prev = x
        count += 1
    if count == 0 or energy < 0.00001:
        return {}
    var result := {"rms": sqrt(energy / count), "high_ratio": high / energy, "bytes": data.size()}
    print("CAPTURE ", label, " ", result, " ", path)
    return result

func run() -> void:
    print("AUDIO_OUTPUT device=", AudioServer.get_output_device(), " display=", DisplayServer.get_name())
    if DisplayServer.get_name() == "headless":
        fail("requires native display and audio, not headless")
        return
    print("STAGE load")
    game = load("res://main.tscn").instantiate()
    print("STAGE add")
    root.add_child(game)
    print("STAGE added")
    game._host(34589, true, "127.0.0.1")
    if game.flight_audio == null:
        fail("integrated flight audio not created")
        return
    var p: Dictionary = game.players[1]
    p.node.position = Vector3(0, 1000, 0)
    record = AudioEffectRecord.new()
    record.format = AudioStreamWAV.FORMAT_16_BITS
    AudioServer.add_bus_effect(0, record)
    print("SPEAKER_MODE ", AudioServer.get_speaker_mode())
    var wind_only := await capture("wind", 0.0, false)
    var low := await capture("low", 0.0, false)
    var exterior := await capture("exterior", 0.9, false)
    var cockpit := await capture("cockpit", 0.9, true)
    # Mute flight through the real gameplay update before the spatial crash.
    game.set_physics_process(false)
    game.set_process(false)
    game.flight_audio.update_flight(0, 0, 0, 0, false, false, 1)
    game.camera.global_position = p.node.global_position
    record.set_recording_active(true)
    game._crash_explosion(game.camera.global_position + -game.camera.global_basis.z * 10.0)
    await create_timer(1.5).timeout
    record.set_recording_active(false)
    var blast := record.get_recording()
    if blast == null or blast.data.size() < 1000 or blast.save_to_wav(OUT + "explosion.wav") != OK:
        fail("no explosion recording")
        return
    var peak := 0
    for i in range(0, blast.data.size() - 1, 2):
        peak = maxi(peak, absi(blast.data.decode_s16(i)))
    print("CAPTURE explosion peak=", peak, " bytes=", blast.data.size(), " ", OUT + "explosion.wav")
    if wind_only.is_empty() or low.is_empty() or exterior.is_empty() or cockpit.is_empty() or peak < 10:
        fail("empty or silent audio")
        return
    print("MEASURE high_frequency_ratio exterior=", exterior.high_ratio, " cockpit=", cockpit.high_ratio, " throttle_rms_low=", low.rms, " high=", exterior.rms)
    if cockpit.high_ratio >= exterior.high_ratio * 0.8:
        fail("cockpit high-frequency reduction not detected")
        return
    if exterior.rms <= low.rms * 1.15:
        fail("throttle modulation not detected in recorded audio")
        return
    print("AUDIO_CAPTURE_OK")
    game.free()
    await create_timer(0.2).timeout
    quit(0)
