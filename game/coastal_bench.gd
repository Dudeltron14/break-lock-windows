extends SceneTree

# Fixed optical path, not a replay or gameplay bot; verify actual pilots separately.
# Each pair is [eye, aim]; night reuses the dusk landmark frame.
const ROUTES := {
    "big_sur": [
        [Vector3(1700, 1120, -900), Vector3(-4800, 560, -1480)],
        [Vector3(-1000, 145, 1200), Vector3(-6900, 365, 680)],
        [Vector3(-1350, 115, -2600), Vector3(1200, 270, -2100)],
        [Vector3(-300, 850, -2200), Vector3(4150, 520, -1010)],
    ],
    "seattle": [
        [Vector3(-650, 650, 1300), Vector3(-2460, 155, -150)],
        [Vector3(-2670, 145, 250), Vector3(-4250, 85, 90)],
        [Vector3(-3200, 390, 600), Vector3(-2100, 110, -100)],
        [Vector3(-3050, 220, 350), Vector3(-1260, 135, 620)],
    ],
    "archipelago": [
        [Vector3(2100, 790, 1600), Vector3(-1450, 160, 650)],
        [Vector3(-2450, 125, 950), Vector3(-4050, 65, 810)],
        [Vector3(-1700, 430, 2150), Vector3(500, 115, 360)],
        [Vector3(-2400, 250, 1050), Vector3(250, 120, 1320)],
    ],
    "alpine_canyon": [
        [Vector3(1050, 1100, 1100), Vector3(-1300, 480, 500)],
        [Vector3(210, 165, 0), Vector3(-70, 35, -900)],
        [Vector3(-160, 660, -1450), Vector3(110, 130, -50)],
        [Vector3(-290, 200, -950), Vector3(360, 55, 50)],
    ],
}
const PHASES := [450.0, 450.0, 0.0, 1350.0, 900.0]
const FRAME_NAMES := ["01-landmark-dusk", "02-water-dusk", "03-bank-day", "04-water-dawn", "05-landmark-night"]
var route: Array = []
var ticks := 0
var sends := 0
var receives := 0

func _initialize() -> void:
    call_deferred("_run")

func _value(prefix: String, fallback: String = "") -> String:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with(prefix):
            return arg.trim_prefix(prefix)
    return fallback

func _fail(message: String) -> void:
    push_error("COASTAL_BENCH_FAIL " + message)
    quit(1)

func _pose(optic: Camera3D, i: int, blend: float = 0.0) -> void:
    var j := (i + 1) % route.size()
    var from_eye: Vector3 = route[i][0]
    var from_aim: Vector3 = route[i][1]
    var eye: Vector3 = from_eye.lerp(route[j][0], blend)
    var aim: Vector3 = from_aim.lerp(route[j][1], blend)
    var z_roll := lerpf(-0.13 if i == 2 else 0.0, -0.13 if j == 2 else 0.0, blend)
    optic.look_at_from_position(eye, aim, Vector3.UP)
    optic.rotate_object_local(Vector3.BACK, z_roll)

func _percentile(samples: Array[float], fraction: float) -> float:
    return samples[clampi(ceili(samples.size() * fraction) - 1, 0, samples.size() - 1)]

func _run() -> void:
    if DisplayServer.get_name() == "headless":
        _fail("native display required")
        return
    var renderer := RenderingServer.get_current_rendering_method()
    var expected := _value("--expect-renderer=", renderer)
    var driver := RenderingServer.get_current_rendering_driver_name()
    var expected_driver := _value("--expect-driver=")
    print("COASTAL_BENCH renderer=", renderer, " driver=", driver, " adapter=", RenderingServer.get_video_adapter_name())
    if renderer != expected:
        _fail("renderer fallback: expected " + expected)
        return
    if not expected_driver.is_empty() and driver != expected_driver:
        _fail("driver fallback: expected " + expected_driver)
        return
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    # Override VideoSettings._ready() defaults so CLI resolution and uncapped timing hold.
    var target_res := Vector2i(1920, 1080)
    if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED and DisplayServer.window_get_size() != target_res:
        DisplayServer.window_set_size(target_res)
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    Engine.max_fps = 0
    await process_frame
    await process_frame
    var map_id := _value("--map=", "big_sur")
    var join_ip := _value("--join-ip=")
    var measured_map := _value("--expect-map=", map_id)
    if not ROUTES.has(map_id) or not ROUTES.has(measured_map) or scene.active_map_id != map_id:
        _fail("requested map was not selected")
        return
    route = ROUTES[measured_map].duplicate()
    route.append(route[0])
    var host_ip := _value("--host-ip=")
    var peer_count := clampi(_value("--peers=", "2").to_int(), 1, 7)
    if not host_ip.is_empty():
        if not host_ip.is_valid_ip_address() or ":" in host_ip or host_ip == "0.0.0.0" or host_ip not in IP.get_local_addresses():
            _fail("supply this PC's specific private IPv4, not a wildcard")
            return
        scene._set_sky_time(430.0)
        scene.bot_count = 0
        scene._host(7123, true, host_ip)
        if scene.local_id != 1:
            _fail("player-host did not start")
            return
        print("COASTAL_HOST_READY")
    elif not join_ip.is_empty():
        scene._join(join_ip, 7123)
    var deadline := Time.get_ticks_msec() + 90000
    while (not host_ip.is_empty() and scene.players.size() < peer_count + 1) or (not join_ip.is_empty() and (scene.local_id <= 1 or not scene.course_received or not scene.visuals.has(scene.local_id))):
        if Time.get_ticks_msec() > deadline:
            _fail("peer readiness timeout")
            return
        await process_frame
    var water_path := "CoastalWater" if measured_map == "big_sur" else "CityWorld/WaterPlane"
    var water := scene.get_node_or_null(water_path) as MeshInstance3D
    var terrain_path := "AlephTerrain" if measured_map == "big_sur" else "CityWorld/Terrain"
    if scene.active_map_id != measured_map or not scene.has_node(terrain_path) or water == null or not water.is_visible_in_tree() or (measured_map == "big_sur" and not scene.has_node("MappedDetails")):
        _fail("committed map assets unavailable: " + measured_map)
        return
    if not join_ip.is_empty() and (float(scene.sky_clock) < 425.0 or float(scene.sky_clock) > 530.0):
        _fail("host dusk clock not applied after map receipt")
        return
    if measured_map == "seattle":
        var json = JSON.parse_string(FileAccess.get_file_as_string("res://maps/seattle/seattle_data.json"))
        if not (json is Dictionary) or json.get("heights", []).size() != 257 or json.get("buildings", []).is_empty() or not scene.has_node("CityWorld/SeattleSkylines"):
            _fail("Seattle DEM/OSM missing or empty; do not benchmark its fallback")
            return
    print("COASTAL_MAP_READY map=", measured_map)
    scene.snapshot_sent.connect(func(): sends += 1)
    scene.snapshot_received.connect(func(): receives += 1)
    physics_frame.connect(func(): ticks += 1)
    # Remote client uses normal flight camera and real inputs; all other cases use a review camera.
    var optic := Camera3D.new()
    if join_ip.is_empty():
        optic.near = scene.camera.near
        optic.far = scene.camera.far
        optic.fov = 78.0
        root.add_child(optic)
        optic.make_current()
        scene.menu.hide()
        if host_ip.is_empty():
            scene.set_physics_process(false)
            scene._set_sky_time(430.0)
        _pose(optic, 0)
    else:
        optic.free()
    var args := OS.get_cmdline_user_args()
    if "--perf" not in args:
        if not host_ip.is_empty() or not join_ip.is_empty():
            _fail("peer mode requires --perf")
            return
        var out := _value("--out=")
        if not out.is_absolute_path() or not DirAccess.dir_exists_absolute(out):
            _fail("--out must be an existing absolute directory")
            return
        for i in route.size():
            scene.set_process(false)
            _pose(optic, i)
            scene._set_sky_time(PHASES[i])
            if "--no-reflection" in args:
                # A/B with the same wave normals, lights and sky; suppress ocean specular only.
                var mat := water.material_override as ShaderMaterial
                if mat.get_shader_parameter("coastal_reflection") == true:
                    mat.set_shader_parameter("coastal_specular", 0.0)
            for _frame in 20:
                await process_frame
            await RenderingServer.frame_post_draw
            var image := root.get_texture().get_image()
            if image == null or image.is_empty() or image.get_size() != target_res or image.save_png(out.path_join(FRAME_NAMES[i] + ".png")) != OK:
                _fail("capture failed or resolution not 1920x1080 (got %s)" % [str(image.get_size()) if image else "null"])
                return
        print("COASTAL_CAPTURE_OK map=", measured_map, " frames=5")
        quit(0)
        return
    # No readbacks or fixed frame rate in this branch. 10s warmup, 60s measured.
    var frame_ms: Array[float] = []
    var gpu_ms: Array[float] = []
    RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
    var started := Time.get_ticks_usec()
    var prev := started
    var measured_start := 0
    while true:
        await process_frame
        var now := Time.get_ticks_usec()
        var elapsed := float(now - started) * 0.000001
        if join_ip.is_empty():
            var slot := fposmod(elapsed / 12.0, float(route.size()))
            _pose(optic, int(slot), smoothstep(0.0, 1.0, fposmod(slot, 1.0)))
        if (not host_ip.is_empty() and scene.players.size() < peer_count + 1) or (not join_ip.is_empty() and scene.local_id <= 1):
            _fail("peer disconnected while sampling")
            return
        if elapsed >= 10.0 and measured_start == 0:
            measured_start = now
            ticks = 0
            sends = 0
            receives = 0
        elif measured_start > 0:
            frame_ms.append(float(now - prev) * 0.001)
            var sample := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
            if sample > 0.0:
                gpu_ms.append(sample)
            if now - measured_start >= 60000000:
                var seconds := float(now - measured_start) * 0.000001
                frame_ms.sort()
                gpu_ms.sort()
                var size := root.size
                if size != target_res or frame_ms.is_empty():
                    _fail("timing requires actual 1920x1080 output")
                    return
                print("COASTAL_TIMING map=%s samples=%d p95=%.2f p99=%.2f max=%.2f above_50ms=%d gpu_p95=%.2f ticks_hz=%.2f sends_hz=%.2f receives_hz=%.2f" % [measured_map, frame_ms.size(), _percentile(frame_ms, 0.95), _percentile(frame_ms, 0.99), frame_ms[-1], frame_ms.filter(func(ms: float) -> bool: return ms > 50.0).size(), _percentile(gpu_ms, 0.95) if not gpu_ms.is_empty() else -1.0, ticks / seconds, sends / seconds, receives / seconds])
                # Clients may finish a little earlier. Keep each in the session until host shutdown.
                if not host_ip.is_empty():
                    await create_timer(4.0).timeout
                elif not join_ip.is_empty():
                    var close_deadline := Time.get_ticks_msec() + 20000
                    while scene.local_id > 1 and Time.get_ticks_msec() < close_deadline:
                        await process_frame
                    if scene.local_id > 1:
                        _fail("host did not finish within 20 seconds of client sample")
                        return
                quit(0)
                return
        prev = now
