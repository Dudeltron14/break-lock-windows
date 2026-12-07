extends Node

# User-selected generated Jet A loop (cockpit) and lower bass-heavy exterior loop; see audio/PROVENANCE.md.
const ENGINE = preload("res://audio/jet_a.wav")
const EXTERIOR_ENGINE = preload("res://audio/jet_exterior.wav")
const WIND = preload("res://audio/flight_wind.wav")
const EXPLOSION = preload("res://audio/flight_explosion_soundbox.wav")
const FLARE = preload("res://audio/flight_flare_deploy.wav")
const MG = preload("res://audio/flight_mg.wav")
const MG_TAIL = preload("res://audio/flight_mg_tail.wav")
const BROWNING = preload("res://audio/flight_browning.wav")
const BROWNING_TAIL = preload("res://audio/flight_browning_tail.wav")
const CANNON = preload("res://audio/flight_cannon.wav")
const CANNON_TAIL = preload("res://audio/flight_cannon_tail.wav")
const MISSILE_LAUNCH = preload("res://audio/flight_missile_launch.wav")
const RWR_LOCK = preload("res://audio/flight_rwr_lock.wav")
const LOCK_ACQUIRING = preload("res://audio/flight_lock_acquiring.wav")
const LOCK_SOLID = preload("res://audio/flight_lock_solid.wav")
const HIT_METAL = preload("res://audio/flight_hit_metal.wav")
const BULLET_WHIZ = preload("res://audio/flight_bullet_whiz.wav")
const CANNON_WHIZ = preload("res://audio/flight_cannon_whiz.wav")

var engine: AudioStreamPlayer
var exterior_engine: AudioStreamPlayer
var wind: AudioStreamPlayer
var rwr: AudioStreamPlayer
var seeker_acquiring: AudioStreamPlayer
var seeker_solid: AudioStreamPlayer
var local_mg_loop: AudioStreamPlayer
var local_browning_loop: AudioStreamPlayer
var local_cannon_loop: AudioStreamPlayer
var local_gun_tail: AudioStreamPlayer
var _local_gun_mode: int = 0 # 0=off, 1=mg, 2=cannon, 3=browning
var _last_3d_gun_ms: int = 0
var _oneshot_pool: Array[AudioStreamPlayer3D] = []
var _oneshot_stop_ms: Array[int] = []
var _oneshot_cursor: int = 0
var _hit_pool: Array[AudioStreamPlayer] = []
var _hit_cursor: int = 0
var _last_hit_ms: int = 0
var _last_whiz_ms: int = 0
var aaa_warn_player: AudioStreamPlayer
var _last_aaa_warn_ms: int = 0
var empty_click_player: AudioStreamPlayer
var _last_empty_click_ms: int = 0
var pull_up_player: AudioStreamPlayer
var _last_pull_up_ms: int = 0
var stinger_player: AudioStreamPlayer
var _stinger_win_wav: AudioStreamWAV
var _stinger_loss_wav: AudioStreamWAV
var incoming_hit_player: AudioStreamPlayer
var _last_incoming_hit_ms: int = -10000
var _incoming_hit_wav: AudioStreamWAV
var _incoming_hit_heavy_wav: AudioStreamWAV
var _part_shear_wav: AudioStreamWAV
var _bomb_release_wav: AudioStreamWAV
var _rocket_salvo_wav: AudioStreamWAV
var stall_horn_player: AudioStreamPlayer
var g_strain_player: AudioStreamPlayer
var ab_ignite_player: AudioStreamPlayer
var ab_loop_player: AudioStreamPlayer
var overheat_player: AudioStreamPlayer
var _last_overheat_ms: int = -10000
var _was_boosting: bool = false
# Batch 2 P1 Weather, Mechanical & Envelope Immersion
var rain_cockpit_player: AudioStreamPlayer
var rain_ext_player: AudioStreamPlayer
var thunder_player: AudioStreamPlayer
var _last_thunder_ms: int = -10000
var gear_motor_player: AudioStreamPlayer
var gear_lock_player: AudioStreamPlayer
var gear_overspeed_player: AudioStreamPlayer
var _last_gear_overspeed_ms: int = -10000
var touchdown_player: AudioStreamPlayer
var ground_roll_player: AudioStreamPlayer
var airbrake_player: AudioStreamPlayer
var _airbrake_deploy_wav: AudioStreamWAV
var _airbrake_retract_wav: AudioStreamWAV
var sonic_boom_player: AudioStreamPlayer
var _last_sonic_boom_ms: int = -10000
var _water_splash_wav: AudioStreamWAV
var _airframe_scrape_wav: AudioStreamWAV
var _last_water_splash_ms: int = -10000
var _last_scrape_ms: int = -10000
var _flight_state_init: bool = false
var _was_on_ground: bool = false
var _was_braking: bool = false
var _was_gear_moving: bool = false
var _was_supersonic: bool = false
# Batch 3 P2 UI, Radio & Match Polish
var ui_switch_player: AudioStreamPlayer
var _ui_switch_wav: AudioStreamWAV
var kill_chime_player: AudioStreamPlayer
var streak_player: AudioStreamPlayer
var achievement_player: AudioStreamPlayer
var radio_player: AudioStreamPlayer
var _last_radio_ms: int = -10000
var gate_chime_player: AudioStreamPlayer
var _gate_chime_wav: AudioStreamWAV
var _lap_chime_wav: AudioStreamWAV
var countdown_player: AudioStreamPlayer
var _countdown_tick_wav: AudioStreamWAV
var _countdown_go_wav: AudioStreamWAV
var reload_player: AudioStreamPlayer
var _reload_start_wav: AudioStreamWAV
var _reload_done_wav: AudioStreamWAV
var _silenced: bool = false
var _damage_phase: float = 0.0
var filter: AudioEffectLowPassFilter
var bus_name: String

static func create(parent: Node3D) -> Node:
    var audio := new()
    parent.add_child(audio)
    audio._setup()
    return audio

func _ensure_bus(bname: String) -> String:
    if AudioServer.get_bus_index(bname) < 0:
        AudioServer.add_bus()
        var bidx := AudioServer.bus_count - 1
        AudioServer.set_bus_name(bidx, bname)
        AudioServer.set_bus_send(bidx, "Master")
    return bname

func _setup() -> void:
    var eng_bus := _ensure_bus("Engines")
    var wpn_bus := _ensure_bus("Weapons")
    var warn_bus := _ensure_bus("Warnings")
    bus_name = "FlightAudio_%s" % get_instance_id()
    AudioServer.add_bus()
    var index := AudioServer.bus_count - 1
    AudioServer.set_bus_name(index, bus_name)
    AudioServer.set_bus_send(index, eng_bus)
    filter = AudioEffectLowPassFilter.new()
    filter.cutoff_hz = 900.0
    AudioServer.add_bus_effect(index, filter)
    engine = _loop(ENGINE)
    wind = _loop(WIND)
    exterior_engine = _loop(EXTERIOR_ENGINE)
    rwr = _create_looping_player(RWR_LOCK, -7.0, warn_bus)
    seeker_acquiring = _create_looping_player(LOCK_ACQUIRING, -8.0, warn_bus)
    seeker_solid = _create_looping_player(LOCK_SOLID, -9.0, warn_bus)
    local_mg_loop = _create_looping_player(MG, -3.5, wpn_bus)
    local_browning_loop = _create_looping_player(BROWNING, -2.5, wpn_bus)
    local_cannon_loop = _create_looping_player(CANNON, -1.5, wpn_bus)
    local_gun_tail = AudioStreamPlayer.new()
    local_gun_tail.bus = wpn_bus
    local_gun_tail.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(local_gun_tail)
    # Pre-allocated pool of 3D one-shot players (zero runtime add_child/queue_free audio mutex stalls)
    _oneshot_pool.clear()
    _oneshot_stop_ms.clear()
    for _i in 12:
        var p := AudioStreamPlayer3D.new()
        p.bus = wpn_bus
        p.top_level = true
        add_child(p)
        _oneshot_pool.append(p)
        _oneshot_stop_ms.append(0)
    # Pre-allocated 2D hit confirmation pool (metallic armor puncture feedback)
    _hit_pool.clear()
    for _i in 4:
        var hp := AudioStreamPlayer.new()
        hp.stream = HIT_METAL
        hp.bus = wpn_bus
        hp.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
        add_child(hp)
        _hit_pool.append(hp)
    # Dedicated 2D AAA/Flak targeting radar warning tone (3 rapid dual-tone pips)
    aaa_warn_player = AudioStreamPlayer.new()
    aaa_warn_player.stream = _build_aaa_warning_wav()
    aaa_warn_player.bus = warn_bus
    aaa_warn_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(aaa_warn_player)
    # Dry-fire empty-ammo mechanical click
    empty_click_player = AudioStreamPlayer.new()
    empty_click_player.stream = _build_empty_click_wav()
    empty_click_player.bus = wpn_bus
    empty_click_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(empty_click_player)
    # GPWS Terrain Pull-Up two-tone klaxon
    pull_up_player = AudioStreamPlayer.new()
    pull_up_player.stream = _build_pull_up_wav()
    pull_up_player.bus = warn_bus
    pull_up_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(pull_up_player)
    # Victory / Defeat post-match audio stinger
    _stinger_win_wav = _build_stinger_wav(true)
    _stinger_loss_wav = _build_stinger_wav(false)
    stinger_player = AudioStreamPlayer.new()
    stinger_player.bus = warn_bus
    stinger_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(stinger_player)
    # Batch 1 P0 Combat & Flight Envelope Audio
    _incoming_hit_wav = _build_incoming_hit_wav(false)
    _incoming_hit_heavy_wav = _build_incoming_hit_wav(true)
    incoming_hit_player = AudioStreamPlayer.new()
    incoming_hit_player.stream = _incoming_hit_wav
    incoming_hit_player.bus = wpn_bus
    incoming_hit_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(incoming_hit_player)
    _part_shear_wav = _build_part_shear_wav()
    _bomb_release_wav = _build_bomb_release_wav()
    _rocket_salvo_wav = _build_rocket_salvo_wav()
    stall_horn_player = _create_looping_player(_build_stall_horn_wav(), -80.0, warn_bus)
    g_strain_player = _create_looping_player(_build_g_strain_wav(), -80.0, bus_name)
    ab_ignite_player = AudioStreamPlayer.new()
    ab_ignite_player.stream = _build_ab_ignite_wav()
    ab_ignite_player.bus = bus_name
    ab_ignite_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(ab_ignite_player)
    ab_loop_player = _loop(_build_ab_loop_wav())
    overheat_player = AudioStreamPlayer.new()
    overheat_player.stream = _build_overheat_wav()
    overheat_player.bus = wpn_bus
    overheat_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(overheat_player)
    # Batch 2 P1 Weather, Mechanical & Envelope Immersion
    rain_cockpit_player = _create_looping_player(_build_rain_wav(true), -80.0, bus_name)
    rain_ext_player = _create_looping_player(_build_rain_wav(false), -80.0, bus_name)
    thunder_player = AudioStreamPlayer.new()
    thunder_player.stream = _build_thunder_wav()
    thunder_player.bus = eng_bus
    thunder_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(thunder_player)
    gear_motor_player = _create_looping_player(_build_gear_motor_wav(), -12.0, eng_bus)
    gear_lock_player = AudioStreamPlayer.new()
    gear_lock_player.stream = _build_gear_lock_wav()
    gear_lock_player.bus = eng_bus
    gear_lock_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(gear_lock_player)
    gear_overspeed_player = AudioStreamPlayer.new()
    gear_overspeed_player.stream = _build_gear_overspeed_wav()
    gear_overspeed_player.bus = warn_bus
    gear_overspeed_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(gear_overspeed_player)
    touchdown_player = AudioStreamPlayer.new()
    touchdown_player.stream = _build_touchdown_wav()
    touchdown_player.bus = eng_bus
    touchdown_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(touchdown_player)
    ground_roll_player = _create_looping_player(_build_ground_roll_wav(), -80.0, eng_bus)
    _airbrake_deploy_wav = _build_airbrake_wav(true)
    _airbrake_retract_wav = _build_airbrake_wav(false)
    airbrake_player = AudioStreamPlayer.new()
    airbrake_player.stream = _airbrake_deploy_wav
    airbrake_player.bus = eng_bus
    airbrake_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(airbrake_player)
    sonic_boom_player = AudioStreamPlayer.new()
    sonic_boom_player.stream = _build_sonic_boom_wav()
    sonic_boom_player.bus = eng_bus
    sonic_boom_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(sonic_boom_player)
    _water_splash_wav = _build_water_splash_wav()
    _airframe_scrape_wav = _build_airframe_scrape_wav()
    # Batch 3 P2 UI, Radio & Match Polish
    _ui_switch_wav = _build_ui_switch_wav()
    ui_switch_player = AudioStreamPlayer.new()
    ui_switch_player.stream = _ui_switch_wav
    ui_switch_player.bus = warn_bus
    ui_switch_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(ui_switch_player)
    kill_chime_player = AudioStreamPlayer.new()
    kill_chime_player.stream = _build_kill_chime_wav()
    kill_chime_player.bus = wpn_bus
    kill_chime_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(kill_chime_player)
    streak_player = AudioStreamPlayer.new()
    streak_player.stream = _build_streak_wav()
    streak_player.bus = warn_bus
    streak_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(streak_player)
    achievement_player = AudioStreamPlayer.new()
    achievement_player.stream = _build_achievement_wav()
    achievement_player.bus = warn_bus
    achievement_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(achievement_player)
    radio_player = AudioStreamPlayer.new()
    radio_player.stream = _build_radio_squelch_wav()
    radio_player.bus = warn_bus
    radio_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(radio_player)
    _gate_chime_wav = _build_gate_chime_wav(false)
    _lap_chime_wav = _build_gate_chime_wav(true)
    gate_chime_player = AudioStreamPlayer.new()
    gate_chime_player.stream = _gate_chime_wav
    gate_chime_player.bus = warn_bus
    gate_chime_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(gate_chime_player)
    _countdown_tick_wav = _build_countdown_wav(false)
    _countdown_go_wav = _build_countdown_wav(true)
    countdown_player = AudioStreamPlayer.new()
    countdown_player.stream = _countdown_tick_wav
    countdown_player.bus = warn_bus
    countdown_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(countdown_player)
    _reload_start_wav = _build_reload_wav(false)
    _reload_done_wav = _build_reload_wav(true)
    reload_player = AudioStreamPlayer.new()
    reload_player.stream = _reload_start_wav
    reload_player.bus = wpn_bus
    reload_player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(reload_player)

func _build_aaa_warning_wav() -> AudioStreamWAV:
    var sr := 22050
    var dur := 0.36
    var n := int(sr * dur)
    var buf := PackedByteArray()
    buf.resize(n * 2)
    for i in range(n):
        var t := float(i) / float(sr)
        # 3 crisp 55ms radar pips at 0.00s, 0.11s, 0.22s
        var in_pip := (t < 0.055) or (t >= 0.11 and t < 0.165) or (t >= 0.22 and t < 0.285)
        var s := 0.0
        if in_pip:
            var local_t := fmod(t, 0.11)
            var env := minf(1.0, local_t / 0.006) * minf(1.0, maxf(0.0, (0.055 - local_t) / 0.010))
            s = (sin(TAU * 1380.0 * t) * 0.58 + sin(TAU * 1940.0 * t) * 0.42) * env * 0.62
        var iv := clampi(int(roundf(s * 32767.0)), -32768, 32767)
        buf[i * 2] = iv & 0xFF
        buf[i * 2 + 1] = (iv >> 8) & 0xFF
    var wav := AudioStreamWAV.new()
    wav.format = AudioStreamWAV.FORMAT_16_BITS
    wav.mix_rate = sr
    wav.stereo = false
    wav.data = buf
    return wav

func play_aaa_warning(was_hit: bool = false) -> void:
    if _silenced or aaa_warn_player == null:
        return
    var now_ms := Time.get_ticks_msec()
    var cd_ms := 420 if was_hit else 950
    if now_ms - _last_aaa_warn_ms < cd_ms:
        return
    _last_aaa_warn_ms = now_ms
    aaa_warn_player.pitch_scale = 1.18 if was_hit else 1.0
    aaa_warn_player.volume_db = -4.5 if was_hit else -7.5
    aaa_warn_player.play()

func _build_empty_click_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.045)
    var buf := PackedByteArray()
    buf.resize(n * 2)
    for i in range(n):
        var t := float(i) / float(sr)
        var env := exp(-t * 95.0)
        var s := (sin(TAU * 1850.0 * t) * 0.55 + sin(TAU * 420.0 * t) * 0.45) * env * 0.72
        var iv := clampi(int(roundf(s * 32767.0)), -32768, 32767)
        buf[i * 2] = iv & 0xFF
        buf[i * 2 + 1] = (iv >> 8) & 0xFF
    var wav := AudioStreamWAV.new()
    wav.format = AudioStreamWAV.FORMAT_16_BITS
    wav.mix_rate = sr
    wav.stereo = false
    wav.data = buf
    return wav

func _build_pull_up_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.44)
    var buf := PackedByteArray()
    buf.resize(n * 2)
    for i in range(n):
        var t := float(i) / float(sr)
        var s := 0.0
        if t < 0.18 or (t >= 0.23 and t < 0.41):
            var lt := t if t < 0.18 else (t - 0.23)
            var freq := lerpf(680.0, 1240.0, lt / 0.18)
            var env := minf(1.0, lt / 0.01) * minf(1.0, maxf(0.0, (0.18 - lt) / 0.015))
            s = sin(TAU * freq * t) * env * 0.58
        var iv := clampi(int(roundf(s * 32767.0)), -32768, 32767)
        buf[i * 2] = iv & 0xFF
        buf[i * 2 + 1] = (iv >> 8) & 0xFF
    var wav := AudioStreamWAV.new()
    wav.format = AudioStreamWAV.FORMAT_16_BITS
    wav.mix_rate = sr
    wav.stereo = false
    wav.data = buf
    return wav

func _build_stinger_wav(won: bool) -> AudioStreamWAV:
    var sr := 22050
    var dur := 0.95
    var n := int(sr * dur)
    var buf := PackedByteArray()
    buf.resize(n * 2)
    var notes: Array = [523.25, 659.25, 783.99, 1046.50] if won else [392.00, 349.23, 311.13, 261.63]
    for i in range(n):
        var t := float(i) / float(sr)
        var step_i := clampi(int(t / 0.18), 0, 3)
        var f0: float = float(notes[step_i])
        var lt := t - float(step_i) * 0.18
        var env := minf(1.0, lt / 0.012) * exp(-lt * (2.4 if step_i == 3 else 5.5))
        var s := (sin(TAU * f0 * t) * 0.55 + sin(TAU * f0 * 0.5 * t) * 0.30 + sin(TAU * f0 * 1.5 * t) * 0.15) * env * 0.52
        var iv := clampi(int(roundf(s * 32767.0)), -32768, 32767)
        buf[i * 2] = iv & 0xFF
        buf[i * 2 + 1] = (iv >> 8) & 0xFF
    var wav := AudioStreamWAV.new()
    wav.format = AudioStreamWAV.FORMAT_16_BITS
    wav.mix_rate = sr
    wav.stereo = false
    wav.data = buf
    return wav

func play_empty_click() -> void:
    if _silenced or empty_click_player == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_empty_click_ms < 240:
        return
    _last_empty_click_ms = now_ms
    empty_click_player.volume_db = -5.0
    empty_click_player.play()

func play_pull_up_warning() -> void:
    if _silenced or pull_up_player == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_pull_up_ms < 950:
        return
    _last_pull_up_ms = now_ms
    pull_up_player.volume_db = -6.0
    pull_up_player.play()

func play_match_stinger(won: bool) -> void:
    if stinger_player == null:
        return
    stinger_player.stream = _stinger_win_wav if won else _stinger_loss_wav
    stinger_player.volume_db = -4.0
    stinger_player.play()

func _make_pcm16_wav(samples: PackedFloat32Array, sr: int = 22050) -> AudioStreamWAV:
    var n := samples.size()
    var peak := 0.0
    for i in range(n):
        peak = maxf(peak, absf(samples[i]))
    var norm_scale := (0.92 / peak) if peak > 0.92 else 1.0
    var buf := PackedByteArray()
    buf.resize(n * 2)
    for i in range(n):
        var iv := clampi(int(roundf(clampf(samples[i] * norm_scale, -1.0, 1.0) * 32767.0)), -32768, 32767)
        buf[i * 2] = iv & 0xFF
        buf[i * 2 + 1] = (iv >> 8) & 0xFF
    var wav := AudioStreamWAV.new()
    wav.format = AudioStreamWAV.FORMAT_16_BITS
    wav.mix_rate = sr
    wav.stereo = false
    wav.data = buf
    return wav

func _build_incoming_hit_wav(heavy: bool) -> AudioStreamWAV:
    var sr := 22050
    var dur := 0.24 if heavy else 0.15
    var n := int(sr * dur)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 4091 if heavy else 2047
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        var f_thump := lerpf(115.0 if heavy else 155.0, 34.0 if heavy else 48.0, minf(1.0, t / 0.11))
        var thump := sin(TAU * f_thump * t) * exp(-t * (14.0 if heavy else 22.0)) * 0.68
        var ping := sin(TAU * (980.0 if heavy else 1540.0) * t) * exp(-t * 34.0) * 0.30
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
        var crunch := lp * exp(-t * (18.0 if heavy else 30.0)) * 0.42
        out[i] = thump + ping + crunch
    return _make_pcm16_wav(out, sr)

func _build_part_shear_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.52)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 7711
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        var tear_env := minf(1.0, t / 0.015) * exp(-t * 4.8)
        var groan := sin(TAU * lerpf(280.0, 95.0, t / 0.52) * t) * 0.36
        var clang := sin(TAU * 1120.0 * t + sin(TAU * 42.0 * t) * 2.5) * exp(-t * 11.0) * 0.28
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.52)
        out[i] = (groan + clang + lp * 0.58) * tear_env
    return _make_pcm16_wav(out, sr)

func _build_bomb_release_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.65)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        var clunk := (sin(TAU * 190.0 * t) * 0.55 + sin(TAU * 640.0 * t) * 0.30) * exp(-t * 32.0)
        var wh_env := smoothstep(0.06, 0.16, t) * (1.0 - smoothstep(0.42, 0.65, t))
        var wh_f := lerpf(920.0, 420.0, t / 0.65)
        var whistle := sin(TAU * wh_f * t) * wh_env * 0.22
        out[i] = clunk + whistle
    return _make_pcm16_wav(out, sr)

func _build_rocket_salvo_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.48)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 5150
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.42)
        var acc := 0.0
        for r in 4:
            var rt := t - float(r) * 0.075
            if rt >= 0.0 and rt < 0.16:
                var env := minf(1.0, rt / 0.008) * exp(-rt * 19.0)
                var whoosh := (lp * 0.65 + sin(TAU * lerpf(460.0, 160.0, rt / 0.16) * rt) * 0.35) * env
                acc += whoosh * 0.62
        out[i] = acc
    return _make_pcm16_wav(out, sr)

func _build_stall_horn_wav() -> AudioStreamWAV:
    var sr := 22050
    var dur := 0.32
    var n := int(sr * dur)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        var lt := fmod(t, 0.16)
        var on := lt < 0.095
        var s := 0.0
        if on:
            var env := minf(1.0, lt / 0.005) * minf(1.0, maxf(0.0, (0.095 - lt) / 0.008))
            var f := 860.0 if t < 0.16 else 1080.0
            s = (sin(TAU * f * t) * 0.62 + sin(TAU * f * 2.0 * t) * 0.24) * env * 0.45
        out[i] = s
    return _make_pcm16_wav(out, sr)

func _build_g_strain_wav() -> AudioStreamWAV:
    var sr := 22050
    var dur := 0.85
    var n := int(sr * dur)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 3301
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
        # Anti-G suit air-bladder hiss + rhythmic low heartbeat pulse
        var hb_t := fmod(t, 0.425)
        var hb := sin(TAU * 52.0 * hb_t) * exp(-hb_t * 22.0) * 0.55
        var hiss := lp * (0.28 + 0.10 * sin(TAU * t / dur))
        out[i] = hb + hiss
    return _make_pcm16_wav(out, sr)

func _build_ab_ignite_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.38)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 9001
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.24)
        var f := lerpf(105.0, 40.0, minf(1.0, t / 0.22))
        var boom := sin(TAU * f * t) * minf(1.0, t / 0.012) * exp(-t * 7.5) * 0.72
        var rush := lp * minf(1.0, t / 0.025) * exp(-t * 4.5) * 0.45
        out[i] = boom + rush
    return _make_pcm16_wav(out, sr)

func _build_ab_loop_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 1.0)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 9002
    var lp := 0.0
    var lp2 := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        var raw := rng.randf_range(-1.0, 1.0)
        lp = lerpf(lp, raw, 0.28)
        lp2 = lerpf(lp2, lp, 0.14)
        var rumble := sin(TAU * 68.0 * t) * 0.22 + sin(TAU * 102.0 * t) * 0.14
        out[i] = (lp * 0.42 + lp2 * 0.48 + rumble) * 0.65
    return _make_pcm16_wav(out, sr)

func _build_overheat_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.56)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 6161
    var hp_prev := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        var beep := 0.0
        if t < 0.14:
            var bf := lerpf(1340.0, 860.0, t / 0.14)
            beep = sin(TAU * bf * t) * minf(1.0, t / 0.006) * minf(1.0, (0.14 - t) / 0.015) * 0.44
        var raw := rng.randf_range(-1.0, 1.0)
        var hiss_raw := raw - hp_prev * 0.72
        hp_prev = raw
        var hiss_env := smoothstep(0.05, 0.12, t) * exp(-maxf(0.0, t - 0.10) * 4.5)
        out[i] = beep + hiss_raw * hiss_env * 0.34
    return _make_pcm16_wav(out, sr)

func play_incoming_hit(heavy: bool = false) -> void:
    if _silenced or incoming_hit_player == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_incoming_hit_ms < 75:
        return
    _last_incoming_hit_ms = now_ms
    incoming_hit_player.stream = _incoming_hit_heavy_wav if heavy else _incoming_hit_wav
    incoming_hit_player.pitch_scale = randf_range(0.92, 1.08)
    incoming_hit_player.volume_db = -1.5 if heavy else -3.5
    incoming_hit_player.play()

func play_part_shear(world_position: Vector3) -> void:
    if _silenced or _part_shear_wav == null:
        return
    _play_oneshot_3d(_part_shear_wav, world_position, 1800.0, 110.0, 2.0)

func play_bomb_release(world_position: Vector3) -> void:
    if _silenced or _bomb_release_wav == null:
        return
    _play_oneshot_3d(_bomb_release_wav, world_position, 1400.0, 95.0, -1.0)

func play_rocket_salvo(world_position: Vector3) -> void:
    if _silenced or _rocket_salvo_wav == null:
        return
    _play_oneshot_3d(_rocket_salvo_wav, world_position, 2200.0, 130.0, 0.5)

func play_gun_overheat() -> void:
    if _silenced or overheat_player == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_overheat_ms < 1200:
        return
    _last_overheat_ms = now_ms
    overheat_player.volume_db = -4.5
    overheat_player.play()

func _build_rain_wav(cockpit: bool) -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 1.2)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 4101 if cockpit else 4102
    var lp := 0.0
    var hp_prev := 0.0
    for i in range(n):
        var raw := rng.randf_range(-1.0, 1.0)
        lp = lerpf(lp, raw, 0.22 if cockpit else 0.34)
        var hi := raw - hp_prev * 0.78
        hp_prev = raw
        var drop := 0.0
        if cockpit and rng.randf() < 0.008:
            drop = rng.randf_range(0.35, 0.85) * (1.0 if rng.randf() > 0.5 else -1.0)
        out[i] = (lp * 0.42 + hi * (0.28 if cockpit else 0.40) + drop * 0.45) * 0.65
    return _make_pcm16_wav(out, sr)

func _build_thunder_wav() -> AudioStreamWAV:
    var sr := 22050
    var dur := 2.2
    var n := int(sr * dur)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 8844
    var lp := 0.0
    var lp2 := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        var raw := rng.randf_range(-1.0, 1.0)
        lp = lerpf(lp, raw, 0.09)
        lp2 = lerpf(lp2, lp, 0.06)
        var crack := raw * exp(-t * 14.0) * 0.38
        var rumble_env := minf(1.0, t / 0.09) * exp(-t * 1.35) * (0.72 + 0.28 * sin(TAU * 2.1 * t))
        var sub := sin(TAU * lerpf(58.0, 32.0, t / dur) * t) * rumble_env * 0.45
        out[i] = crack + (lp2 * 2.4 + sub) * rumble_env
    return _make_pcm16_wav(out, sr)

func _build_gear_motor_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.6)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        var whine := sin(TAU * 240.0 * t) * 0.38 + sin(TAU * 480.0 * t) * 0.22 + sin(TAU * 120.0 * t) * 0.25
        var pulse := 0.85 + 0.15 * sin(TAU * 12.0 * t)
        out[i] = whine * pulse * 0.65
    return _make_pcm16_wav(out, sr)

func _build_gear_lock_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.18)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        var thud := sin(TAU * lerpf(150.0, 52.0, minf(1.0, t / 0.08)) * t) * exp(-t * 24.0) * 0.65
        var latch := sin(TAU * 620.0 * t) * exp(-t * 40.0) * 0.35
        out[i] = thud + latch
    return _make_pcm16_wav(out, sr)

func _build_gear_overspeed_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.28)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        var on := (t < 0.09) or (t >= 0.14 and t < 0.23)
        var s := 0.0
        if on:
            var lt := t if t < 0.09 else (t - 0.14)
            var env := minf(1.0, lt / 0.006) * minf(1.0, maxf(0.0, (0.09 - lt) / 0.01))
            s = sin(TAU * 1560.0 * t) * env * 0.55
        out[i] = s
    return _make_pcm16_wav(out, sr)

func _build_touchdown_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.32)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 2323
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.30)
        var chirp := sin(TAU * lerpf(1680.0, 920.0, minf(1.0, t / 0.12)) * t) * exp(-t * 22.0) * 0.34
        var thump := sin(TAU * lerpf(92.0, 36.0, minf(1.0, t / 0.14)) * t) * exp(-t * 11.0) * 0.68
        out[i] = chirp + thump + lp * exp(-t * 16.0) * 0.26
    return _make_pcm16_wav(out, sr)

func _build_ground_roll_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.9)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 2424
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.14)
        var seam := 0.80 + 0.20 * sin(TAU * 5.5 * t)
        var hum := sin(TAU * 54.0 * t) * 0.28 + sin(TAU * 82.0 * t) * 0.16
        out[i] = (lp * 1.4 + hum) * seam * 0.60
    return _make_pcm16_wav(out, sr)

func _build_airbrake_wav(deploying: bool) -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.26)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 7101 if deploying else 7102
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.32)
        var f := lerpf(180.0, 340.0, t / 0.26) if deploying else lerpf(320.0, 140.0, t / 0.26)
        var env := minf(1.0, t / 0.015) * exp(-t * 10.5)
        out[i] = (lp * 0.55 + sin(TAU * f * t) * 0.35) * env
    return _make_pcm16_wav(out, sr)

func _build_sonic_boom_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.55)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 1947
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
        # Characteristic double N-wave shock thump (~85ms apart)
        var n1 := sin(TAU * lerpf(98.0, 32.0, minf(1.0, t / 0.12)) * t) * exp(-t * 12.0)
        var t2 := t - 0.085
        var n2 := (sin(TAU * lerpf(86.0, 28.0, minf(1.0, t2 / 0.14)) * t2) * exp(-t2 * 9.0)) if t2 > 0.0 else 0.0
        var wash := lp * exp(-t * 5.2) * 0.42
        out[i] = (n1 * 0.72 + n2 * 0.58 + wash)
    return _make_pcm16_wav(out, sr)

func _build_water_splash_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.42)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 5505
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), lerpf(0.55, 0.18, t / 0.42))
        var plop := sin(TAU * lerpf(320.0, 110.0, minf(1.0, t / 0.09)) * t) * exp(-t * 22.0) * 0.35
        var spray := lp * minf(1.0, t / 0.015) * exp(-t * 5.8) * 0.78
        out[i] = plop + spray
    return _make_pcm16_wav(out, sr)

func _build_airframe_scrape_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.46)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 6616
    var lp := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.48)
        var env := minf(1.0, t / 0.012) * exp(-t * 4.6)
        var screech := sin(TAU * (820.0 + 180.0 * sin(TAU * 19.0 * t)) * t) * 0.36
        var grind := sin(TAU * 210.0 * t) * 0.28 + lp * 0.52
        out[i] = (screech + grind) * env
    return _make_pcm16_wav(out, sr)

func play_thunder() -> void:
    if _silenced or thunder_player == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_thunder_ms < 5000:
        return
    _last_thunder_ms = now_ms
    thunder_player.pitch_scale = randf_range(0.84, 1.12)
    thunder_player.volume_db = randf_range(-7.0, -3.0)
    thunder_player.play()

func play_gear_overspeed() -> void:
    if _silenced or gear_overspeed_player == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_gear_overspeed_ms < 1200:
        return
    _last_gear_overspeed_ms = now_ms
    gear_overspeed_player.volume_db = -5.5
    gear_overspeed_player.play()

func play_water_splash(world_position: Vector3, is_cannon: bool = false) -> void:
    if _silenced or _water_splash_wav == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_water_splash_ms < 90:
        return
    _last_water_splash_ms = now_ms
    _play_oneshot_3d(_water_splash_wav, world_position, 1400.0, 85.0, -1.5 if is_cannon else -5.5)

func play_airframe_scrape(world_position: Vector3) -> void:
    if _silenced or _airframe_scrape_wav == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_scrape_ms < 260:
        return
    _last_scrape_ms = now_ms
    _play_oneshot_3d(_airframe_scrape_wav, world_position, 1600.0, 100.0, 1.0)

func _build_ui_switch_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.055)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        var click := sin(TAU * 1650.0 * t) * exp(-t * 95.0) * 0.55 + sin(TAU * 720.0 * t) * exp(-t * 70.0) * 0.35
        out[i] = click
    return _make_pcm16_wav(out, sr)

func _build_kill_chime_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.30)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        var n1 := (sin(TAU * 880.0 * t) * 0.55 + sin(TAU * 1320.0 * t) * 0.30) * exp(-t * 16.0)
        var t2 := t - 0.075
        var n2 := ((sin(TAU * 1318.5 * t2) * 0.58 + sin(TAU * 1760.0 * t2) * 0.28) * exp(-t2 * 11.0)) if t2 > 0.0 else 0.0
        out[i] = n1 + n2
    return _make_pcm16_wav(out, sr)

func _build_streak_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.56)
    var out := PackedFloat32Array()
    out.resize(n)
    var freqs: Array = [587.33, 739.99, 880.00, 1174.66]
    for i in range(n):
        var t := float(i) / float(sr)
        var si := clampi(int(t / 0.095), 0, 3)
        var lt := t - float(si) * 0.095
        var f: float = float(freqs[si])
        var env := minf(1.0, lt / 0.008) * exp(-lt * (5.0 if si == 3 else 11.0))
        out[i] = (sin(TAU * f * t) * 0.58 + sin(TAU * f * 1.5 * t) * 0.24) * env
    return _make_pcm16_wav(out, sr)

func _build_achievement_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.52)
    var out := PackedFloat32Array()
    out.resize(n)
    var freqs: Array = [659.25, 987.77, 1318.51]
    for i in range(n):
        var t := float(i) / float(sr)
        var si := clampi(int(t / 0.11), 0, 2)
        var lt := t - float(si) * 0.11
        var f: float = float(freqs[si])
        var env := minf(1.0, lt / 0.01) * exp(-lt * (4.2 if si == 2 else 10.0))
        out[i] = (sin(TAU * f * t) * 0.60 + sin(TAU * f * 2.0 * t) * 0.20) * env
    return _make_pcm16_wav(out, sr)

func _build_radio_squelch_wav() -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.11)
    var out := PackedFloat32Array()
    out.resize(n)
    var rng := RandomNumberGenerator.new()
    rng.seed = 1215
    var hp_prev := 0.0
    for i in range(n):
        var t := float(i) / float(sr)
        var raw := rng.randf_range(-1.0, 1.0)
        var sq := (raw - hp_prev * 0.65) * exp(-t * 36.0) * 0.42
        hp_prev = raw
        var roger := sin(TAU * 2120.0 * t) * smoothstep(0.02, 0.035, t) * exp(-maxf(0.0, t - 0.035) * 42.0) * 0.45
        out[i] = sq + roger
    return _make_pcm16_wav(out, sr)

func _build_gate_chime_wav(is_lap: bool) -> AudioStreamWAV:
    var sr := 22050
    var dur := 0.45 if is_lap else 0.24
    var n := int(sr * dur)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        if not is_lap:
            out[i] = (sin(TAU * 784.0 * t) * 0.55 + sin(TAU * 1174.66 * t) * 0.35) * minf(1.0, t / 0.008) * exp(-t * 11.0)
        else:
            var f := 784.0 if t < 0.12 else (987.77 if t < 0.24 else 1567.98)
            var lt := fmod(t, 0.12) if t < 0.24 else (t - 0.24)
            out[i] = (sin(TAU * f * t) * 0.60 + sin(TAU * f * 1.5 * t) * 0.22) * minf(1.0, lt / 0.008) * exp(-lt * 8.0)
    return _make_pcm16_wav(out, sr)

func _build_countdown_wav(is_go: bool) -> AudioStreamWAV:
    var sr := 22050
    var dur := 0.34 if is_go else 0.15
    var n := int(sr * dur)
    var out := PackedFloat32Array()
    out.resize(n)
    var f := 1046.5 if is_go else 660.0
    for i in range(n):
        var t := float(i) / float(sr)
        var env := minf(1.0, t / 0.008) * minf(1.0, maxf(0.0, (dur - t) / 0.025))
        out[i] = (sin(TAU * f * t) * 0.62 + sin(TAU * f * 2.0 * t) * 0.18) * env
    return _make_pcm16_wav(out, sr)

func _build_reload_wav(finished: bool) -> AudioStreamWAV:
    var sr := 22050
    var n := int(sr * 0.20)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in range(n):
        var t := float(i) / float(sr)
        if not finished:
            var clack := sin(TAU * 280.0 * t) * exp(-t * 28.0) * 0.55
            var t2 := t - 0.07
            var rack := (sin(TAU * 460.0 * t2) * exp(-t2 * 32.0) * 0.45) if t2 > 0.0 else 0.0
            out[i] = clack + rack
        else:
            var bolt := sin(TAU * 820.0 * t) * exp(-t * 34.0) * 0.50
            var t2 := t - 0.065
            var lock := (sin(TAU * 1380.0 * t2) * exp(-t2 * 28.0) * 0.52) if t2 > 0.0 else 0.0
            out[i] = bolt + lock
    return _make_pcm16_wav(out, sr)

func play_ui_switch(tone: int = 0) -> void:
    if _silenced or ui_switch_player == null:
        return
    ui_switch_player.pitch_scale = 1.0 + clampf(float(tone) * 0.12, -0.24, 0.36)
    ui_switch_player.volume_db = -7.0
    ui_switch_player.play()

func play_streak_fanfare() -> void:
    if _silenced or streak_player == null:
        return
    streak_player.volume_db = -5.5
    streak_player.play()

func play_achievement_chime() -> void:
    if achievement_player == null:
        return
    achievement_player.volume_db = -6.0
    achievement_player.play()

func play_radio_squelch() -> void:
    if _silenced or radio_player == null:
        return
    var now_ms := Time.get_ticks_msec()
    if now_ms - _last_radio_ms < 220:
        return
    _last_radio_ms = now_ms
    radio_player.pitch_scale = randf_range(0.95, 1.06)
    radio_player.volume_db = -7.5
    radio_player.play()

func play_gate_chime(is_lap: bool = false) -> void:
    if _silenced or gate_chime_player == null:
        return
    gate_chime_player.stream = _lap_chime_wav if is_lap else _gate_chime_wav
    gate_chime_player.volume_db = -5.0 if is_lap else -7.0
    gate_chime_player.play()

func play_countdown_beep(is_go: bool = false) -> void:
    if countdown_player == null:
        return
    countdown_player.stream = _countdown_go_wav if is_go else _countdown_tick_wav
    countdown_player.volume_db = -4.5 if is_go else -6.5
    countdown_player.play()

func play_reload_sfx(finished: bool = false) -> void:
    if _silenced or reload_player == null:
        return
    reload_player.stream = _reload_done_wav if finished else _reload_start_wav
    reload_player.volume_db = -5.5
    reload_player.play()

func _loop(source: AudioStreamWAV) -> AudioStreamPlayer:
    var player := AudioStreamPlayer.new()
    var stream := source.duplicate() as AudioStreamWAV
    stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
    stream.loop_begin = 0
    var sample_count := int(roundf(stream.get_length() * float(stream.mix_rate)))
    stream.loop_end = sample_count if sample_count > 0 else stream.data.size() / 2
    player.stream = stream
    player.bus = bus_name
    player.volume_db = -80.0
    player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(player)
    player.play()
    return player

func _create_looping_player(source: AudioStreamWAV, volume_db: float = -6.0, target_bus: String = "Master") -> AudioStreamPlayer:
    var player := AudioStreamPlayer.new()
    var stream := source.duplicate() as AudioStreamWAV
    stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
    stream.loop_begin = 0
    var sample_count := int(roundf(stream.get_length() * float(stream.mix_rate)))
    stream.loop_end = sample_count if sample_count > 0 else stream.data.size() / 2
    player.stream = stream
    player.bus = target_bus
    player.volume_db = volume_db
    player.mix_target = AudioStreamPlayer.MIX_TARGET_SURROUND
    add_child(player)
    # Note: Do not call player.play() here. Only play when activated.
    return player

func silence_all() -> void:
    _silenced = true
    if engine:
        engine.volume_db = -80.0
    if exterior_engine:
        exterior_engine.volume_db = -80.0
    if wind:
        wind.volume_db = -80.0
    if ab_loop_player:
        ab_loop_player.volume_db = -80.0
    if ab_ignite_player and ab_ignite_player.playing:
        ab_ignite_player.stop()
    if incoming_hit_player and incoming_hit_player.playing:
        incoming_hit_player.stop()
    if overheat_player and overheat_player.playing:
        overheat_player.stop()
    if aaa_warn_player and aaa_warn_player.playing:
        aaa_warn_player.stop()
    if empty_click_player and empty_click_player.playing:
        empty_click_player.stop()
    if pull_up_player and pull_up_player.playing:
        pull_up_player.stop()
    if stall_horn_player and stall_horn_player.playing:
        stall_horn_player.stop()
    if g_strain_player and g_strain_player.playing:
        g_strain_player.stop()
    if rain_cockpit_player:
        rain_cockpit_player.volume_db = -80.0
        if rain_cockpit_player.playing:
            rain_cockpit_player.stop()
    if rain_ext_player:
        rain_ext_player.volume_db = -80.0
        if rain_ext_player.playing:
            rain_ext_player.stop()
    if thunder_player and thunder_player.playing:
        thunder_player.stop()
    if gear_motor_player and gear_motor_player.playing:
        gear_motor_player.stop()
    if gear_lock_player and gear_lock_player.playing:
        gear_lock_player.stop()
    if gear_overspeed_player and gear_overspeed_player.playing:
        gear_overspeed_player.stop()
    if touchdown_player and touchdown_player.playing:
        touchdown_player.stop()
    if ground_roll_player and ground_roll_player.playing:
        ground_roll_player.stop()
    if airbrake_player and airbrake_player.playing:
        airbrake_player.stop()
    if sonic_boom_player and sonic_boom_player.playing:
        sonic_boom_player.stop()
    if ui_switch_player and ui_switch_player.playing:
        ui_switch_player.stop()
    if kill_chime_player and kill_chime_player.playing:
        kill_chime_player.stop()
    if streak_player and streak_player.playing:
        streak_player.stop()
    if radio_player and radio_player.playing:
        radio_player.stop()
    if gate_chime_player and gate_chime_player.playing:
        gate_chime_player.stop()
    if countdown_player and countdown_player.playing:
        countdown_player.stop()
    if reload_player and reload_player.playing:
        reload_player.stop()
    if filter:
        filter.cutoff_hz = 900.0
    _was_boosting = false
    _flight_state_init = false
    _was_on_ground = false
    _was_braking = false
    _was_gear_moving = false
    _was_supersonic = false
    if rwr and rwr.playing:
        rwr.stop()
    if seeker_acquiring and seeker_acquiring.playing:
        seeker_acquiring.stop()
    if seeker_solid and seeker_solid.playing:
        seeker_solid.stop()
    set_local_gun_firing(false, false, false)
    if local_gun_tail and local_gun_tail.playing:
        local_gun_tail.stop()
    for idx in _oneshot_pool.size():
        _oneshot_stop_ms[idx] = 0
        var p: AudioStreamPlayer3D = _oneshot_pool[idx]
        if is_instance_valid(p) and p.playing:
            p.stop()
    for hp in _hit_pool:
        if is_instance_valid(hp) and hp.playing:
            hp.stop()

# throttle, turn and diving are normalized 0..1; turn may be signed.
func update_flight(throttle: float, speed: float, turn: float, diving: float, first_person: bool, active: bool, delta: float, engine_wear: float = 0.0, airframe_wear: float = 0.0, boosting: bool = false, stall_ratio: float = 0.0, g_load: float = 1.0, g_stamina: float = 1.0, on_ground: bool = false, braking: bool = false, gear_progress: float = 0.0, rain_amount: float = 0.0) -> void:
    if not active:
        silence_all()
        return
    _silenced = false
    var blend := 1.0 - exp(-maxf(delta, 0.0) * 4.0)
    var power := clampf(throttle, 0.0, 1.0)
    var air := clampf(speed / 330.0, 0.0, 1.0)
    var load := clampf(absf(turn), 0.0, 1.0)
    var dive := clampf(diving, 0.0, 1.0)
    var eng_w := clampf(engine_wear, 0.0, 1.0)
    var air_w := clampf(airframe_wear, 0.0, 1.0)
    var stl := clampf(stall_ratio, 0.0, 1.0)
    var gst := clampf(g_stamina, 0.0, 1.0)
    var sputter_pitch := 0.0
    var sputter_db := 0.0
    if eng_w >= 0.40:
        _damage_phase += maxf(delta, 0.0) * (9.0 + eng_w * 11.0)
        var cough := sin(_damage_phase) * cos(_damage_phase * 0.43)
        if cough > 0.32:
            var c_amt := (cough - 0.32) / 0.68
            sputter_pitch = -0.18 * eng_w * c_amt
            sputter_db = -8.5 * eng_w * c_amt
        if eng_w >= 0.90:
            sputter_pitch -= 0.16
            sputter_db -= 10.0
    var target_pitch := maxf(0.32, 0.72 + power * 0.55 + air * 0.10 + dive * 0.04 + load * 0.10 + (0.08 if boosting else 0.0) + sputter_pitch)
    # In-cockpit soundscape: deeper muffled canopy turbine + avionics/ECS cabin resonance + high-G airframe buffet
    var cockpit_pitch := maxf(0.30, 0.58 + power * 0.36 + air * 0.08 + load * 0.06 + (0.05 if boosting else 0.0) + sputter_pitch)
    engine.pitch_scale = lerpf(engine.pitch_scale, cockpit_pitch if first_person else target_pitch, blend)
    exterior_engine.pitch_scale = lerpf(exterior_engine.pitch_scale, target_pitch, blend)
    var engine_level := -80.0 if power <= 0.001 else (-16.0 + 10.0 * power + sputter_db)
    var cockpit_engine_level := -80.0 if power <= 0.001 else (-21.0 + 7.5 * power + load * 2.5 + sputter_db)
    # Exterior uses the tonal sub-bass rumble loop (jet_exterior.wav) 12 dB under cockpit level;
    # in cockpit we also layer subtle sub-bass fuselage rumble (-19 dB) for tactile canopy resonance.
    var exterior_level := engine_level - 12.0
    var cockpit_sub_level := -80.0 if power <= 0.001 else (-25.0 + 6.0 * power + load * 3.0 + sputter_db * 0.6)
    engine.volume_db = lerpf(engine.volume_db, cockpit_engine_level if first_person else -80.0, blend)
    exterior_engine.volume_db = lerpf(exterior_engine.volume_db, cockpit_sub_level if first_person else exterior_level, blend)
    # Afterburner ignition thump + continuous combustor roar layer
    if boosting and not _was_boosting and ab_ignite_player:
        ab_ignite_player.volume_db = -9.0 if first_person else -4.5
        ab_ignite_player.play()
    _was_boosting = boosting
    if ab_loop_player:
        var ab_target_db: float = (-16.5 if first_person else -10.5) if boosting else -80.0
        ab_loop_player.volume_db = lerpf(ab_loop_player.volume_db, ab_target_db, 1.0 - exp(-maxf(delta, 0.0) * 7.0))
        ab_loop_player.pitch_scale = lerpf(ab_loop_player.pitch_scale, 0.92 + air * 0.22, blend)
    # Canopy airflow + high-G buffet rumble + damaged airframe / stall / airbrake aerodynamic shudder
    var brake_air_db := 5.0 * air if (braking and not on_ground) else 0.0
    var buffet_db := (6.5 * air_w * air if air_w >= 0.40 else 0.0) + (5.5 * stl if (not on_ground and stl > 0.30) else 0.0) + brake_air_db
    var buffet_pitch := (-0.08 * air_w if air_w >= 0.40 else 0.0) - (0.10 * stl if (not on_ground and stl > 0.30) else 0.0) - (0.09 if (braking and not on_ground) else 0.0)
    var wind_pitch := maxf(0.35, ((0.64 + air * 0.28 + load * 0.18 + dive * 0.10) if first_person else (0.8 + air * 0.4 + dive * 0.12)) + buffet_pitch)
    var wind_vol := ((-34.0 + air * 10.0 + load * 9.0 + dive * 3.5) if first_person else (-38.0 + air * 15.0 + load * 5.0 + dive * 4.0)) + buffet_db
    wind.pitch_scale = lerpf(wind.pitch_scale, wind_pitch, blend)
    wind.volume_db = lerpf(wind.volume_db, wind_vol if active else -80.0, blend)
    # Batch 2 P1: Dynamic Rain (canopy patter vs exterior wash), Gear hydraulics/lock, Touchdown & Ground Roll, Airbrake toggle, Sonic Boom
    var rain_k := clampf(rain_amount, 0.0, 1.0)
    if rain_cockpit_player and rain_ext_player:
        if rain_k > 0.02:
            if not rain_cockpit_player.playing:
                rain_cockpit_player.play()
            if not rain_ext_player.playing:
                rain_ext_player.play()
            var rc_db: float = lerpf(-26.0, -9.0, rain_k) if first_person else -80.0
            var re_db: float = -80.0 if first_person else lerpf(-28.0, -11.5, rain_k)
            rain_cockpit_player.volume_db = lerpf(rain_cockpit_player.volume_db, rc_db, blend)
            rain_ext_player.volume_db = lerpf(rain_ext_player.volume_db, re_db, blend)
        else:
            rain_cockpit_player.volume_db = -80.0
            rain_ext_player.volume_db = -80.0
            if rain_cockpit_player.playing:
                rain_cockpit_player.stop()
            if rain_ext_player.playing:
                rain_ext_player.stop()
    var gear_moving := gear_progress > 0.01 and gear_progress < 0.99
    if gear_motor_player:
        if gear_moving:
            if not gear_motor_player.playing:
                gear_motor_player.play()
        elif gear_motor_player.playing:
            gear_motor_player.stop()
    if _flight_state_init and _was_gear_moving and not gear_moving and gear_lock_player:
        gear_lock_player.volume_db = -7.0 if first_person else -9.5
        gear_lock_player.play()
    if _flight_state_init and on_ground and not _was_on_ground and touchdown_player:
        touchdown_player.volume_db = -3.5 if first_person else -5.5
        touchdown_player.play()
    if ground_roll_player:
        if on_ground and speed > 2.5:
            var roll_k := clampf(speed / 65.0, 0.0, 1.0)
            ground_roll_player.volume_db = lerpf(-24.0, -8.5, roll_k) + (2.5 if braking else 0.0)
            ground_roll_player.pitch_scale = lerpf(0.70, 1.35, roll_k)
            if not ground_roll_player.playing:
                ground_roll_player.play()
        elif ground_roll_player.playing:
            ground_roll_player.stop()
    if _flight_state_init and braking != _was_braking and not on_ground and airbrake_player:
        airbrake_player.stream = _airbrake_deploy_wav if braking else _airbrake_retract_wav
        airbrake_player.volume_db = -8.0 if first_person else -10.5
        airbrake_player.play()
    var is_supersonic := (not on_ground) and speed >= 138.0
    if _flight_state_init and is_supersonic and not _was_supersonic and sonic_boom_player:
        var now_sb := Time.get_ticks_msec()
        if now_sb - _last_sonic_boom_ms >= 8000:
            _last_sonic_boom_ms = now_sb
            sonic_boom_player.volume_db = -6.0 if first_person else -2.5
            sonic_boom_player.play()
    _flight_state_init = true
    _was_gear_moving = gear_moving
    _was_on_ground = on_ground
    _was_braking = braking
    _was_supersonic = is_supersonic
    # Stall / High-AoA warning horn (activates above stall_ratio 0.42 while airborne)
    if stall_horn_player:
        if not on_ground and stl >= 0.42:
            var stl_k := clampf((stl - 0.42) / 0.58, 0.0, 1.0)
            stall_horn_player.volume_db = lerpf(-14.0, -5.5, stl_k)
            stall_horn_player.pitch_scale = lerpf(0.95, 1.15, stl_k)
            if not stall_horn_player.playing:
                stall_horn_player.play()
        elif stall_horn_player.playing:
            stall_horn_player.stop()
    # Anti-G suit hiss + heartbeat strain during sustained high-G / blackout
    var g_stress := maxf(clampf((0.76 - gst) / 0.76, 0.0, 1.0), clampf((absf(g_load) - 5.2) / 4.2, 0.0, 1.0))
    if g_strain_player:
        if g_stress > 0.05:
            g_strain_player.volume_db = lerpf(-22.0, -6.5, g_stress)
            g_strain_player.pitch_scale = lerpf(0.90, 1.18, g_stress)
            if not g_strain_player.playing:
                g_strain_player.play()
        elif g_strain_player.playing:
            g_strain_player.stop()
    # Canopy acoustic insulation + progressive G-LOC tunnel-hearing low-pass muffle
    var base_cutoff := (520.0 + power * 180.0 + load * 90.0) if first_person else 1550.0
    var gloc_muffle := clampf((0.72 - gst) / 0.72, 0.0, 1.0)
    var target_cutoff := lerpf(base_cutoff, 185.0, gloc_muffle * 0.88)
    filter.cutoff_hz = lerpf(filter.cutoff_hz, target_cutoff, blend)

func set_rwr_lock(active: bool) -> void:
    if not rwr:
        return
    if active:
        if not rwr.playing:
            rwr.play()
    else:
        if rwr.playing:
            rwr.stop()

func set_seeker_tone(state: int) -> void:
    if state == 1: # ACQUIRING
        if seeker_solid and seeker_solid.playing:
            seeker_solid.stop()
        if seeker_acquiring and not seeker_acquiring.playing:
            seeker_acquiring.play()
    elif state == 2: # LOCKED
        if seeker_acquiring and seeker_acquiring.playing:
            seeker_acquiring.stop()
        if seeker_solid and not seeker_solid.playing:
            seeker_solid.play()
    else: # NONE
        if seeker_acquiring and seeker_acquiring.playing:
            seeker_acquiring.stop()
        if seeker_solid and seeker_solid.playing:
            seeker_solid.stop()

func play_explosion(world_position: Vector3) -> void:
    if _silenced:
        return
    _play_oneshot_3d(EXPLOSION, world_position, 4500.0, 180.0, 4.0)

func play_flare(world_position: Vector3) -> void:
    if _silenced:
        return
    _play_oneshot_3d(FLARE, world_position, 1200.0, 90.0, -7.5)

func set_local_gun_firing(active: bool, is_cannon: bool, play_tail: bool = true, is_browning: bool = false) -> void:
    var new_mode: int = 0
    if active:
        new_mode = 2 if is_cannon else (3 if is_browning else 1)
    if new_mode == _local_gun_mode:
        return
    if _local_gun_mode == 1 and local_mg_loop and local_mg_loop.playing:
        local_mg_loop.stop()
    elif _local_gun_mode == 2 and local_cannon_loop and local_cannon_loop.playing:
        local_cannon_loop.stop()
    elif _local_gun_mode == 3 and local_browning_loop and local_browning_loop.playing:
        local_browning_loop.stop()
    if play_tail and _local_gun_mode != 0 and new_mode == 0 and local_gun_tail:
        if _local_gun_mode == 2:
            local_gun_tail.stream = CANNON_TAIL
            local_gun_tail.volume_db = -2.5
        elif _local_gun_mode == 3:
            local_gun_tail.stream = BROWNING_TAIL
            local_gun_tail.volume_db = -3.5
        else:
            local_gun_tail.stream = MG_TAIL
            local_gun_tail.volume_db = -4.5
        local_gun_tail.play()
    if new_mode == 1 and local_mg_loop:
        local_mg_loop.play()
    elif new_mode == 2 and local_cannon_loop:
        local_cannon_loop.play()
    elif new_mode == 3 and local_browning_loop:
        local_browning_loop.play()
    _local_gun_mode = new_mode

func _process(_delta: float) -> void:
    if _oneshot_pool.is_empty():
        return
    var now_ms: int = Time.get_ticks_msec()
    for idx in _oneshot_pool.size():
        var stop_at: int = _oneshot_stop_ms[idx]
        if stop_at > 0 and now_ms >= stop_at:
            _oneshot_stop_ms[idx] = 0
            var p: AudioStreamPlayer3D = _oneshot_pool[idx]
            if is_instance_valid(p) and p.playing:
                p.stop()

func _acquire_pool_slot() -> int:
    var count := _oneshot_pool.size()
    if count == 0:
        return -1
    for offset in count:
        var idx: int = (_oneshot_cursor + offset) % count
        if not _oneshot_pool[idx].playing:
            _oneshot_cursor = (idx + 1) % count
            return idx
    var fallback: int = _oneshot_cursor
    _oneshot_cursor = (fallback + 1) % count
    return fallback

func play_gun(world_position: Vector3, is_cannon: bool, is_browning: bool = false) -> void:
    if _silenced:
        return
    # Throttled 3D rotary burst for remote/bot aircraft using pre-allocated pool (zero allocations).
    var now_ms: int = Time.get_ticks_msec()
    if now_ms - _last_3d_gun_ms < 280:
        return
    _last_3d_gun_ms = now_ms
    var idx := _acquire_pool_slot()
    if idx < 0:
        return
    var p: AudioStreamPlayer3D = _oneshot_pool[idx]
    p.stop()
    p.stream = BROWNING if is_browning else (CANNON if is_cannon else MG)
    p.pitch_scale = 1.0
    p.max_distance = 1500.0
    p.unit_size = 95.0
    p.volume_db = -3.0
    p.global_position = world_position
    p.play()
    _oneshot_stop_ms[idx] = now_ms + 320

func play_missile_launch(world_position: Vector3) -> void:
    if _silenced:
        return
    _play_oneshot_3d(MISSILE_LAUNCH, world_position, 2000.0, 120.0)

func play_bullet_whiz(world_position: Vector3, is_cannon: bool = false, proximity: float = 0.7) -> void:
    if _silenced:
        return
    # Spatialized supersonic ballistic crack + Doppler zip when enemy rounds pass close to the player's aircraft.
    var now_ms: int = Time.get_ticks_msec()
    if now_ms - _last_whiz_ms < 68:
        return
    _last_whiz_ms = now_ms
    var idx := _acquire_pool_slot()
    if idx < 0:
        return
    var p: AudioStreamPlayer3D = _oneshot_pool[idx]
    _oneshot_stop_ms[idx] = 0
    p.stop()
    p.stream = CANNON_WHIZ if is_cannon else BULLET_WHIZ
    p.max_distance = 160.0
    p.unit_size = 28.0
    p.pitch_scale = randf_range(0.90, 1.12)
    p.volume_db = lerpf(-8.0, 2.5 if is_cannon else 1.0, clampf(proximity, 0.0, 1.0))
    p.global_position = world_position
    p.play()

func play_hit_confirm(is_cannon: bool = false, is_kill: bool = false) -> void:
    if _silenced or _hit_pool.is_empty():
        return
    var now_ms: int = Time.get_ticks_msec()
    if not is_kill and (now_ms - _last_hit_ms) < 45:
        return
    _last_hit_ms = now_ms
    var hp: AudioStreamPlayer = _hit_pool[_hit_cursor]
    _hit_cursor = (_hit_cursor + 1) % _hit_pool.size()
    hp.stop()
    if is_kill:
        hp.pitch_scale = 0.88 if is_cannon else 1.12
        hp.volume_db = 2.0
        if kill_chime_player:
            kill_chime_player.volume_db = -4.5
            kill_chime_player.play()
    elif is_cannon:
        hp.pitch_scale = randf_range(0.80, 0.90)
        hp.volume_db = 0.5
    else:
        hp.pitch_scale = randf_range(0.95, 1.08)
        hp.volume_db = -1.0
    hp.play()

func _play_oneshot_3d(source: AudioStreamWAV, world_position: Vector3, max_dist: float, unit_sz: float, vol_db: float = 0.0) -> void:
    var idx := _acquire_pool_slot()
    if idx < 0:
        return
    var p: AudioStreamPlayer3D = _oneshot_pool[idx]
    _oneshot_stop_ms[idx] = 0
    p.stop()
    p.stream = source
    p.pitch_scale = 1.0
    p.max_distance = max_dist
    p.unit_size = unit_sz
    p.volume_db = vol_db
    p.global_position = world_position
    p.play()

func _exit_tree() -> void:
    var index := AudioServer.get_bus_index(bus_name)
    if index > 0:
        AudioServer.remove_bus(index)
