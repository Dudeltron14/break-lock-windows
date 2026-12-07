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
func update_flight(throttle: float, speed: float, turn: float, diving: float, first_person: bool, active: bool, delta: float, engine_wear: float = 0.0, airframe_wear: float = 0.0) -> void:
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
    var target_pitch := maxf(0.32, 0.72 + power * 0.55 + air * 0.10 + dive * 0.04 + load * 0.10 + sputter_pitch)
    # In-cockpit soundscape: deeper muffled canopy turbine + avionics/ECS cabin resonance + high-G airframe buffet
    var cockpit_pitch := maxf(0.30, 0.58 + power * 0.36 + air * 0.08 + load * 0.06 + sputter_pitch)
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
    # Canopy airflow + high-G buffet rumble + damaged airframe aerodynamic shudder
    var buffet_db := 6.5 * air_w * air if air_w >= 0.40 else 0.0
    var buffet_pitch := -0.08 * air_w if air_w >= 0.40 else 0.0
    var wind_pitch := maxf(0.35, ((0.64 + air * 0.28 + load * 0.18 + dive * 0.10) if first_person else (0.8 + air * 0.4 + dive * 0.12)) + buffet_pitch)
    var wind_vol := ((-34.0 + air * 10.0 + load * 9.0 + dive * 3.5) if first_person else (-38.0 + air * 15.0 + load * 5.0 + dive * 4.0)) + buffet_db
    wind.pitch_scale = lerpf(wind.pitch_scale, wind_pitch, blend)
    wind.volume_db = lerpf(wind.volume_db, wind_vol if active else -80.0, blend)
    # Canopy acoustic insulation: tighter low-pass inside cockpit (520..780 Hz) vs open air outside (1550 Hz)
    var target_cutoff := (520.0 + power * 180.0 + load * 90.0) if first_person else 1550.0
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
    p.max_distance = max_dist
    p.unit_size = unit_sz
    p.volume_db = vol_db
    p.global_position = world_position
    p.play()

func _exit_tree() -> void:
    var index := AudioServer.get_bus_index(bus_name)
    if index > 0:
        AudioServer.remove_bus(index)
