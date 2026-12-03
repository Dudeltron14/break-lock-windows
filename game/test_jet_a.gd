extends SceneTree

func _initialize() -> void:
    call_deferred("run")

func _check_loop(stream: AudioStreamWAV, expected_path: String, label: String) -> bool:
    if stream.data != load(expected_path).data:
        print("JET_A_FAIL: selected ", label, " does not match ", expected_path)
        return false
    var data: PackedByteArray = stream.data
    var rate: int = stream.mix_rate
    var frames: int = data.size() / 2
    if stream.format != AudioStreamWAV.FORMAT_16_BITS or stream.loop_end != frames or frames < rate * 3:
        print("JET_A_FAIL: ", label, " imported loop must cover all PCM frames")
        return false
    var window := rate / 4
    var min_db := 99.0
    var max_db := -99.0
    for start in range(0, frames - window + 1, window):
        var sum := 0.0
        for i in range(start, start + window):
            var s := float(data.decode_s16(i * 2)) / 32768.0
            sum += s * s
        var db := 20.0 * log(maxf(sqrt(sum / window), 0.00001)) / log(10.0)
        min_db = minf(min_db, db)
        max_db = maxf(max_db, db)
    if max_db - min_db > 4.5 or absi(data.decode_s16((frames - 1) * 2) - data.decode_s16(0)) > 64:
        print("JET_A_FAIL: ", label, " loop has fade-out or seam jump (spread=", max_db - min_db, " dB)")
        return false
    return true

func run() -> void:
    var world := Node3D.new()
    root.add_child(world)
    var audio = load("res://flight_audio.gd").create(world)
    if not _check_loop(audio.engine.stream, "res://audio/jet_a.wav", "cockpit Jet A"):
        quit(1)
        return
    if audio.get("exterior_engine") == null or not _check_loop(audio.exterior_engine.stream, "res://audio/jet_exterior.wav", "exterior jet"):
        quit(1)
        return
    audio.update_flight(0.7, 200.0, 0.0, 0.0, false, true, 10.0)
    if audio.exterior_engine.volume_db <= -40.0 or audio.engine.volume_db > -70.0:
        print("JET_A_FAIL: third-person view must play exterior_engine and mute cockpit engine")
        quit(1)
        return
    var straight: float = audio.engine.pitch_scale
    var ext_straight: float = audio.exterior_engine.pitch_scale
    audio.update_flight(0.7, 200.0, 1.0, 0.0, false, true, 1.0)
    if audio.engine.pitch_scale <= straight or audio.exterior_engine.pitch_scale <= ext_straight:
        print("JET_A_FAIL: turn does not affect engine")
        quit(1)
        return
    audio.update_flight(0.7, 200.0, 0.0, 0.0, true, true, 10.0)
    if audio.engine.volume_db <= -40.0 or audio.exterior_engine.volume_db > -70.0:
        print("JET_A_FAIL: first-person view must play cockpit engine and mute exterior_engine")
        quit(1)
        return
    print("JET_A_OK")
    world.free()
    await create_timer(0.2).timeout
    quit(0)
