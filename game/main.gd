extends Node3D

const PORT := 7123
const MAX_PLAYERS := 8
const CRASH_WATCH_SECONDS := 2.0
const TYPES := ["trainer", "swept", "delta", "interceptor", "foxbat", "dragon"]
const GATES := [Vector3(0, 720, 1200), Vector3(-1650, 880, -650), Vector3(-1050, 1060, -2350), Vector3(1450, 1200, -2550), Vector3(1900, 850, 250)]
const GATE_RADIUS := 115.0
const START := Vector3(0, 720, 2100)
const HITBOX_BELLY := Vector3(0.0, -0.35, 0.0)
const HITBOX_TAIL := Vector3(0.0, 0.035, 1.365)
const HITBOX_NOSE := Vector3(0.0, 0.035, -1.435)
const HITBOX_RADIUS := 0.336
const CityMaps = preload("res://city_maps.gd")
const Cockpit = preload("res://cockpit.gd")
const FlightAudio = preload("res://flight_audio.gd")
const TreePrototypes = preload("res://tree_prototypes.gd")
const ServiceCutscene = preload("res://service_cutscene.gd")
const ServiceAssets = preload("res://service_assets.gd")
const CombatPropsBuilder = preload("res://combat_props_builder.gd")
const CombatHUD = preload("res://combat_hud.gd")
const BotAIScript = preload("res://bot_ai.gd")
const AirframePose = preload("res://airframe_pose.gd")
const AirframeDamage = preload("res://airframe_damage.gd")
const AirframeFracture = preload("res://airframe_fracture.gd")
const ProgressionScript = preload("res://progression.gd")
const PaintFinish = preload("res://planes/skins/finishes/paint_finish.gd")
const VoidBloom = preload("res://planes/skins/finishes/void_bloom.gd")
const LandingGearScript = preload("res://landing_gear.gd")
const CourseStorage = preload("res://course_storage.gd")
const NetworkUtils = preload("res://network_utils.gd")

const GEAR_DEPLOY_SECONDS := 1.4
const GEAR_GROUND_CLEARANCE := 1.15
const GEAR_MAX_SAFE_SPEED := 135.0 # ~302 mph
const GEAR_MAX_SINK_RATE := 20.0   # m/s downward sink tolerance on touchdown
const AIRFIELD_REARM_SECONDS := 7.0
const RUNWAY_CUTSCENE_SECONDS := 6.5
const ARCADE_REGEN_DELAY := 8.0
const ARCADE_REGEN_HP_PER_SEC := 8.0

const PLANE_MODELS := {
    0: {"path": "res://planes/f16.glb", "label": "F-16 FIGHTING FALCON  ·  TRAINER", "scale": 0.36, "rot_y_deg": 90.0, "wing_x": 1.75, "wing_z": 0.65, "exhaust_z": 2.65},
    1: {"path": "res://planes/fa18f.glb", "label": "F/A-18F SUPER HORNET  ·  BRAWLER", "scale": 0.33, "rot_y_deg": 90.0, "wing_x": 2.16, "wing_z": 0.75, "exhaust_z": 3.00},
    2: {"path": "res://planes/gripen.glb", "label": "JAS 39 GRIPEN  ·  STEALTH", "scale": 0.37, "rot_y_deg": -90.0, "wing_x": 1.43, "wing_z": 0.85, "exhaust_z": 2.60},
    3: {"path": "res://planes/su35.glb", "label": "SU-35 FLANKER-E  ·  INTERCEPTOR", "scale": 0.30, "rot_y_deg": 90.0, "wing_x": 2.26, "wing_z": 0.90, "exhaust_z": 3.25},
    4: {"path": "res://planes/mig25.glb", "label": "MIG-25 FOXBAT  ·  BOOM & ZOOM", "scale": 0.28, "rot_y_deg": 90.0, "wing_x": 2.16, "wing_z": 1.05, "exhaust_z": 3.30},
    5: {"path": "res://planes/j10.glb", "label": "J-10 VIGOROUS DRAGON  ·  KNIFE-FIGHTER", "scale": 0.34, "rot_y_deg": 90.0, "wing_x": 1.68, "wing_z": 0.90, "exhaust_z": 2.85},
}
# Per-aircraft local weapon hardpoints (nose = -Z, tail = +Z, right wing = +X, up = +Y)
const PLANE_HARDPOINTS := {
    0: { # F-16: M61 left wing-root strake, wingtip AIM-9X rails
        "guns": [Vector3(-0.34, 0.08, -1.10)],
        "missiles": [Vector3(-1.72, -0.02, 0.55), Vector3(1.72, -0.02, 0.55)],
    },
    1: { # F/A-18F: upper nose M61A2, inboard underwing rocket pods
        "guns": [Vector3(0.0, 0.16, -2.05)],
        "missiles": [Vector3(-1.05, -0.26, 0.25), Vector3(1.05, -0.26, 0.25)],
    },
    2: { # JAS 39 Gripen: lower-left BK-27, centerline ventral bomb pylon
        "guns": [Vector3(-0.28, -0.24, -0.95)],
        "missiles": [Vector3(0.0, -0.44, 0.10)],
    },
    3: { # Su-35: right wing-root GSh-30-1, midboard underwing missile pylons
        "guns": [Vector3(0.46, 0.08, -1.25)],
        "missiles": [Vector3(-1.35, -0.24, 0.45), Vector3(1.35, -0.24, 0.45)],
    },
    4: { # MiG-25: twin lower intake gun pods, midboard underwing radar missile pylons
        "guns": [Vector3(-0.46, -0.24, -1.35), Vector3(0.46, -0.24, -1.35)],
        "missiles": [Vector3(-1.28, -0.26, 0.50), Vector3(1.28, -0.26, 0.50)],
    },
    5: { # J-10: lower-left ventral GSh-23, outboard underwing missile pylons
        "guns": [Vector3(-0.26, -0.30, -1.05)],
        "missiles": [Vector3(-1.15, -0.20, 0.60), Vector3(1.15, -0.20, 0.60)],
    },
}

enum GameMode {
    URBAN_FFA = 0,
    URBAN_TDM = 1,
    GATE_RACE = 2,
    REALISM_TDM = 3,
    ATTACK_DEFEND = 4,
}
const GAME_MODE_NAMES := ["URBAN FFA", "URBAN TDM", "GATE RACE", "REALISM TDM", "ATTACK / DEFEND"]

func _is_tdm_mode(mode: int = -1) -> bool:
    var m := active_game_mode if mode < 0 else mode
    return m == GameMode.URBAN_TDM or m == GameMode.REALISM_TDM or m == GameMode.ATTACK_DEFEND

func _is_realism_mode(mode: int = -1) -> bool:
    var m := active_game_mode if mode < 0 else mode
    return m == GameMode.REALISM_TDM

func _is_attack_defend_mode(mode: int = -1) -> bool:
    var m := active_game_mode if mode < 0 else mode
    return m == GameMode.ATTACK_DEFEND

func _match_duration() -> float:
    return ATTACK_DEFEND_DURATION if _is_attack_defend_mode() else MATCH_DURATION
const BOT_ID_BASE := 100
const MAX_BOTS := 7
const BOT_ARCHETYPES := [3, 1, 2, 4, 5] # Su-35, F/A-18F, Gripen, MiG-25, J-10

class RibbonTrail3D extends MeshInstance3D:
    var max_points: int = 44
    var trail_width: float = 0.16
    var trail_color: Color = Color(0.9, 0.96, 1.0, 0.58)
    var points: Array[Dictionary] = []
    var imm_mesh: ImmediateMesh

    func _init(color: Color = Color(0.9, 0.96, 1.0, 0.58), width: float = 0.16, max_pts: int = 44, shared_mat: Material = null) -> void:
        trail_color = color
        trail_width = width
        max_points = max_pts
        imm_mesh = ImmediateMesh.new()
        mesh = imm_mesh
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if shared_mat != null:
            material_override = shared_mat
        elif ResourceLoader.exists("res://shaders/plane_trail.gdshader"):
            var sm := ShaderMaterial.new()
            sm.shader = load("res://shaders/plane_trail.gdshader")
            material_override = sm
        else:
            var mat := StandardMaterial3D.new()
            mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            mat.vertex_color_use_as_albedo = true
            mat.cull_mode = BaseMaterial3D.CULL_DISABLED
            material_override = mat
        top_level = true

    func update_trail(new_pos: Vector3, w_scale: float = 1.0, a_scale: float = 1.0) -> void:
        if not points.is_empty():
            var prev_p: Vector3 = points[0].p
            if prev_p.distance_squared_to(new_pos) > 2500.0: # > 50m jump (respawn/teleport)
                points.clear()
        points.push_front({"p": new_pos, "w": w_scale, "a": a_scale})
        if points.size() > max_points:
            points.pop_back()
        _rebuild()

    func clear_trail() -> void:
        points.clear()
        if imm_mesh:
            imm_mesh.clear_surfaces()

    func _rebuild() -> void:
        imm_mesh.clear_surfaces()
        var count := points.size()
        if count < 2:
            return
        var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
        var cam_pos: Vector3 = cam.global_position if is_instance_valid(cam) else Vector3(0.0, 500.0, 500.0)
        imm_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
        for i in range(count):
            var pt: Dictionary = points[i]
            var p: Vector3 = pt.p
            var frac := float(i) / float(count - 1)
            var p_next: Vector3 = points[mini(i + 1, count - 1)].p
            var p_prev: Vector3 = points[maxi(i - 1, 0)].p
            var tangent: Vector3 = p_prev - p_next
            if tangent.length_squared() < 0.0001:
                tangent = Vector3.FORWARD
            else:
                tangent = tangent.normalized()
            var to_cam: Vector3 = cam_pos - p
            var side: Vector3 = tangent.cross(to_cam)
            if side.length_squared() < 0.0001:
                side = Vector3.UP
            else:
                side = side.normalized()
            var w := trail_width * float(pt.w) * (1.0 + frac * 2.4)
            var c := Color(trail_color.r, trail_color.g, trail_color.b, clampf(trail_color.a * float(pt.a), 0.0, 1.0))
            imm_mesh.surface_set_color(c)
            imm_mesh.surface_set_uv(Vector2(0.0, frac))
            imm_mesh.surface_add_vertex(p + side * (w * 0.5))
            imm_mesh.surface_set_color(c)
            imm_mesh.surface_set_uv(Vector2(1.0, frac))
            imm_mesh.surface_add_vertex(p - side * (w * 0.5))
        imm_mesh.surface_end()

class WaterWakeRibbon3D extends MeshInstance3D:
    var max_points: int = 56
    var samples: Array[Dictionary] = []
    var imm_mesh: ImmediateMesh
    var total_dist_m: float = 0.0
    var live_head: Dictionary = {}

    func _init(shared_mat: Material = null) -> void:
        imm_mesh = ImmediateMesh.new()
        mesh = imm_mesh
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if shared_mat != null:
            material_override = shared_mat
        elif ResourceLoader.exists("res://shaders/water_wake.gdshader"):
            var sm := ShaderMaterial.new()
            sm.shader = load("res://shaders/water_wake.gdshader")
            material_override = sm
        top_level = true

    func set_live_head(pos: Vector3, right: Vector3, intensity: float) -> void:
        var d_step: float = 0.0
        if not samples.is_empty():
            var last_p: Vector3 = samples[0].p
            var d_sq: float = last_p.distance_squared_to(pos)
            if d_sq > 3600.0: # > 60m teleport jump
                samples.clear()
                total_dist_m = 0.0
            else:
                d_step = sqrt(d_sq)
        live_head = {"p": pos, "r": right, "age": 0.0, "max_age": 1.10, "i": intensity, "d": total_dist_m + d_step}

    func clear_live_head() -> void:
        live_head = {}

    func push_sample(pos: Vector3, right: Vector3, intensity: float, max_age: float = 1.05) -> void:
        if not samples.is_empty():
            var last_p: Vector3 = samples[0].p
            var d_sq: float = last_p.distance_squared_to(pos)
            if d_sq > 3600.0: # > 60m jump
                samples.clear()
                total_dist_m = 0.0
            elif d_sq < 0.25:
                return
            else:
                total_dist_m += sqrt(d_sq)
        samples.push_front({"p": pos, "r": right, "age": 0.0, "max_age": max_age, "i": intensity, "d": total_dist_m})
        if samples.size() > max_points:
            samples.pop_back()

    func step_and_rebuild(delta: float) -> void:
        if samples.is_empty() and live_head.is_empty():
            if imm_mesh:
                imm_mesh.clear_surfaces()
            return
        var keep: Array[Dictionary] = []
        for s in samples:
            s.age = float(s.age) + delta
            if float(s.age) < float(s.max_age):
                keep.append(s)
        samples = keep
        imm_mesh.clear_surfaces()
        var pts: Array[Dictionary] = []
        if not live_head.is_empty():
            pts.append(live_head)
        for s in samples:
            pts.append(s)
        var count := pts.size()
        if count < 2:
            return
        imm_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
        for idx in range(count):
            var s: Dictionary = pts[idx]
            var p: Vector3 = s.p
            var right: Vector3 = s.r
            var age_t: float = clampf(float(s.age) / float(s.max_age), 0.0, 1.0)
            var world_v: float = float(s.get("d", 0.0)) * 0.06
            var inten: float = float(s.i)
            # Sculpted V-wake expands outward from a pointed tip directly beneath the jet
            var half_w: float = lerpf(0.40, 8.5 + 5.5 * inten, pow(age_t, 0.72))
            var alpha: float = clampf(inten * (1.0 - age_t * 0.85), 0.0, 1.0)
            # Encode age_t in COLOR.g so shader fades by true age while UV.y stays world-locked!
            var c := Color(1.0, age_t, 1.0, alpha)
            imm_mesh.surface_set_color(c)
            imm_mesh.surface_set_uv(Vector2(0.0, world_v))
            imm_mesh.surface_add_vertex(p - right * half_w)
            imm_mesh.surface_set_color(c)
            imm_mesh.surface_set_uv(Vector2(1.0, world_v))
            imm_mesh.surface_add_vertex(p + right * half_w)
        imm_mesh.surface_end()

    func clear_wake() -> void:
        samples.clear()
        live_head = {}
        total_dist_m = 0.0
        if imm_mesh:
            imm_mesh.clear_surfaces()
var active_map_id := "big_sur"
var course_received := false
var pending_planes: Dictionary = {}
var map_loading := false
var map_load_generation := 0
var connection_generation := 0
var city_cache: Dictionary = {}
var city_requests: Dictionary = {}
var building_city: Node3D
var city_prefetch_index := 1
var city_prefetch_delay := 0.5
var _ui_layer: CanvasLayer = null
var _ui_hover_player: AudioStreamPlayer = null
var _ui_hover_last_ms: int = 0

enum SessionPhase {
    TITLE = 0,
    LOBBY = 1,
    LOADING = 2,
    IN_MATCH = 3,
    POST_MATCH = 4,
}
const CLIENT_LOAD_TIMEOUT := 25.0
var session_phase: int = SessionPhase.TITLE
var is_multiplayer_session: bool = false
var lobby_peers: Dictionary = {}
var loading_elapsed: float = 0.0
var _loading_sync_clock: float = 0.0
var _host_bind_display: String = ""
var _host_port_display: int = PORT
var _loaded_map_id: String = ""
var _big_sur_loaded: bool = false
var _lobby_preload_gen: int = 0
var _lobby_preloading_map_id: String = ""
var client_projectiles: Array = []
var client_bullets: Array = []
var _snapshot_seq := 0
var _last_snapshot_seq := 0
var _snapshot_clock: float = 0.0
var _server_sim_clock: float = 0.0
var _client_render_clock: float = -1.0
var _client_latest_srv_t: float = 0.0
const MP_INTERP_DELAY := 0.048 # 48ms (~3 snapshots at 60Hz) absorbs LAN/Tailscale jitter cleanly
var mp_lobby_ui: Control = null
var post_match_screen: Control = null
var video_overlay: PanelContainer = null
var video_panel: Control = null
var _video_return_to_pause: bool = false
var configured_fov: float = 78.0
var _procedural_threads: Array[Dictionary] = []
var _chat_rate_log: Dictionary = {}
var _pending_kick_reason: String = ""
var _team_runway_slots: Dictionary = {1: 0, 2: 0}
const PROFILE_CFG_PATH := "user://pilot_profile.cfg"
var local_username: String = "Pilot"
var peer_usernames: Dictionary = {} # peer_id -> sanitized display username
var username_edit: LineEdit = null

var mp_join_ip: LineEdit = null
var mp_join_port: SpinBox = null
var mp_room_code_edit: LineEdit = null
var mp_host_mode_select: OptionButton = null
var mp_host_port_spin: SpinBox = null
var mp_host_bind_edit: LineEdit = null
const DEFAULT_LOBBY_ORIGIN := "https://play.dudeltron14.win"
const LOBBY_URL_CFG_PATH := "user://lobby_server_url.cfg"
var active_room_code: String = ""
var _lobby_origin: String = ""
var _room_http: HTTPRequest = null
var lobby_host_peer_id: int = 1

var _match_plane_type: int = 0
var _match_pre_stats: Dictionary = {}
var _match_pre_unlocked: Dictionary = {}
var _match_kills: int = 0
var _match_gun_kills: int = 0
var _match_assists: int = 0
var _match_deaths: int = 0
var _match_best_streak: int = 0
var _match_evasions: int = 0
var _match_ended_handled: bool = false

func _exit_tree() -> void:
    for entry in _procedural_threads:
        var th: Thread = entry.get("thread")
        if th and th.is_started():
            th.wait_to_finish()
        var box: Array = entry.get("result_box", [])
        if not box.is_empty() and is_instance_valid(box[0]):
            var built: Node = box[0] as Node
            if built and not built.is_inside_tree():
                built.free()
            box[0] = null
    _procedural_threads.clear()
    if is_instance_valid(building_city):
        building_city.free()
        building_city = null
    _drain_city_requests(get_tree(), city_requests.values())
    city_requests.clear()

static func _drain_city_requests(tree: SceneTree, paths: Array) -> void:
    for path in paths:
        var state := ResourceLoader.load_threaded_get_status(path)
        while state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
            await tree.process_frame
            state = ResourceLoader.load_threaded_get_status(path)
        if state == ResourceLoader.THREAD_LOAD_LOADED:
            ResourceLoader.load_threaded_get(path)

func _city_cache_ready(id: String) -> bool:
    return city_cache.has(id)

func _request_city(id: String, path: String) -> bool:
    if city_cache.has(id) or city_requests.has(id):
        return true
    if ResourceLoader.load_threaded_request(path, "PackedScene") != OK:
        return false
    city_requests[id] = path
    return true

func _poll_city_requests() -> void:
    for id in city_requests.keys():
        var path: String = city_requests[id]
        var state := ResourceLoader.load_threaded_get_status(path)
        if state == ResourceLoader.THREAD_LOAD_LOADED:
            var packed := ResourceLoader.load_threaded_get(path) as PackedScene
            if packed != null:
                city_cache[id] = packed
            city_requests.erase(id)
        elif state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
            city_requests.erase(id)

func _prefetch_cities(_delta: float) -> void:
    _poll_city_requests()

func _spawn_position() -> Vector3:
    return START if active_map_id == "big_sur" else CityMaps.spawn(active_map_id)

func _default_gates() -> Array:
    return GATES.duplicate() if active_map_id == "big_sur" else CityMaps.course(active_map_id)

func _map_bounds() -> Vector2:
    return FOG_BOUNDARY if active_map_id == "big_sur" else Vector2(CityMaps.metadata(active_map_id).bounds[0], CityMaps.metadata(active_map_id).bounds[1])

func _gate_radius() -> float:
    if active_map_id == "big_sur":
        return GATE_RADIUS
    return float(CityMaps.metadata(active_map_id).get("gate_radius", 14.0))

var active_course_slot: String = CourseStorage.DEFAULT_SLOT

func _course_path(map_id: String = "", slot: String = "") -> String:
    var id := active_map_id if map_id.is_empty() else map_id
    var s := active_course_slot if slot.is_empty() else slot
    return CourseStorage.slot_path(id, s)

func _select_map(id: String, saved := false, slot: String = "") -> bool:
    if map_loading:
        _cancel_map_load()
    if id not in CityMaps.IDS or not players.is_empty():
        return false
    var city: Node3D = null
    if id != "big_sur":
        var metadata := CityMaps.metadata(id)
        if metadata.is_empty() or not _valid_course(CityMaps.course(id), 2, id):
            return false
        if city_requests.has(id):
            return false
        city = CityMaps.instantiate(metadata, true, city_cache.get(id))
        if city == null:
            return false
    return _commit_map(id, saved, city, slot)

func _is_map_ready(id: String) -> bool:
    if id == "big_sur":
        return _loaded_map_id == "big_sur" and _big_sur_loaded
    return _loaded_map_id == id and has_node("CityWorld")

func _unload_big_sur() -> void:
    for child_name in ["AlephTerrain", "MappedDetails", "CoastalWater", "BigSurRunways", "BigSurForest"]:
        if has_node(child_name):
            var n := get_node(child_name)
            remove_child(n)
            n.free()
    _big_sur_loaded = false

func _commit_map(id: String, saved: bool, city: Node3D, slot: String = "") -> bool:
    if id not in CityMaps.IDS or not players.is_empty():
        if city != null:
            city.free()
        return false
    var eff_slot := CourseStorage.sanitize_slot(slot if not slot.is_empty() else active_course_slot) if saved else CourseStorage.DEFAULT_SLOT
    var saved_points := _read_course(id, eff_slot) if saved else []
    if saved and saved_points.is_empty():
        if city != null:
            city.free()
        return false
    if has_node("CityWorld"):
        var old := get_node("CityWorld")
        remove_child(old)
        old.free()
    active_map_id = id
    active_course_slot = eff_slot
    if id == "big_sur":
        _ensure_big_sur_loaded()
    elif _big_sur_loaded:
        _unload_big_sur()
    _place_edge_fog()
    for child_name in ["AlephTerrain", "MappedDetails", "CoastalWater", "BigSurRunways", "BigSurForest"]:
        if has_node(child_name):
            get_node(child_name).visible = id == "big_sur"
    for col_parent in ["AlephTerrain", "BigSurRunways"]:
        if has_node(col_parent):
            for body in get_node(col_parent).find_children("*", "StaticBody3D", true, false):
                body.collision_layer = 1 if id == "big_sur" else 0
    if city != null:
        add_child(city)
    _apply_coastal_look()
    _set_sky_time(sky_clock)
    _loaded_map_id = id
    _rebuild_airfield_aaa_turrets()
    _rebuild_cliff_waterfalls()
    _rebuild_awacs_tankers()
    _rebuild_sam_batteries()
    _set_course(saved_points if saved else _default_gates())
    if camera:
        camera.position = _spawn_position() + Vector3(0, 80, 250)
        camera.look_at(gates[0], Vector3.UP)
    return true
const SKY_CYCLE_SECONDS := 1800.0
const FOG_BOUNDARY := Vector2(6000.0, 6100.0) # Inside the DEM perimeter, before the generated skirt.
const SKY_STOPS := [
    {"top": "3a88d8", "horizon": "a8d8f2", "ground": "7ea6b8", "fog": "cde4f0", "sun_color": "fff9ea", "ambient": 0.86, "sun": 1.55, "pitch": -44.0, "yaw": -32.0, "stars": 0.0},
    {"top": "243c72", "horizon": "f49464", "ground": "8e666e", "fog": "c48a84", "sun_color": "ffba7e", "ambient": 0.44, "sun": 0.68, "pitch": -7.0, "yaw": -95.0, "stars": 0.24},
    {"top": "050e28", "horizon": "1b2e56", "ground": "15223c", "fog": "1d2c4e", "sun_color": "a8c2ec", "ambient": 0.52, "sun": 0.10, "pitch": 24.0, "yaw": -190.0, "stars": 1.0},
    {"top": "305086", "horizon": "f6ba84", "ground": "947e8a", "fog": "b8a2aa", "sun_color": "ffdcac", "ambient": 0.42, "sun": 0.58, "pitch": -7.0, "yaw": -285.0, "stars": 0.24},
]
# Tokyo (Nishi-Shinjuku) baseline dimensions: bounds (925.39, 1034.55) m, default 5-gate course 1010.41 m -> 1.0x speed.
const TOKYO_BOUNDS := Vector2(925.3927612304688, 1034.5491943359375)
const TOKYO_COURSE_LENGTH := 1010.4116
# War Thunder-inspired aerodynamic profiles per silhouette on the Tokyo baseline.
const TOKYO_FLIGHT := [
    {"cruise": 105.0, "max": 150.0, "pitch": 1.95, "roll": 3.85, "yaw": 0.58, "accel": 26.0, "boost": 18.0, "v_stall": 42.0, "v_compress": 128.0, "k_induced": 0.24, "alpha_crit_deg": 22.0, "pitch_resp": 8.5, "yaw_resp": 5.5, "roll_resp": 12.0},
    {"cruise": 127.4, "max": 182.0, "pitch": 1.65, "roll": 2.65, "yaw": 0.48, "accel": 26.6, "boost": 19.6, "v_stall": 46.0, "v_compress": 145.0, "k_induced": 0.30, "alpha_crit_deg": 28.0, "pitch_resp": 7.8, "yaw_resp": 5.0, "roll_resp": 9.5},
    {"cruise": 73.5, "max": 87.5, "pitch": 1.82, "roll": 3.55, "yaw": 0.52, "accel": 22.4, "boost": 15.4, "v_stall": 34.0, "v_compress": 82.0, "k_induced": 0.22, "alpha_crit_deg": 24.0, "pitch_resp": 9.0, "yaw_resp": 6.0, "roll_resp": 11.5},
    {"cruise": 136.5, "max": 199.5, "pitch": 1.96, "roll": 3.90, "yaw": 0.58, "accel": 29.4, "boost": 22.4, "v_stall": 48.0, "v_compress": 162.0, "k_induced": 0.27, "alpha_crit_deg": 30.0, "pitch_resp": 8.0, "yaw_resp": 6.0, "roll_resp": 10.5},
    {"cruise": 155.0, "max": 228.0, "pitch": 1.50, "roll": 2.50, "yaw": 0.44, "accel": 34.0, "boost": 28.0, "v_stall": 64.0, "v_compress": 150.0, "k_induced": 0.42, "alpha_crit_deg": 16.0, "pitch_resp": 5.5, "yaw_resp": 4.0, "roll_resp": 7.5},
    {"cruise": 128.0, "max": 184.0, "pitch": 2.10, "roll": 4.25, "yaw": 0.62, "accel": 29.0, "boost": 21.5, "v_stall": 44.0, "v_compress": 152.0, "k_induced": 0.29, "alpha_crit_deg": 26.0, "pitch_resp": 9.2, "yaw_resp": 5.5, "roll_resp": 12.5},
]
var FLIGHT := [
    {"cruise": 105.0, "max": 150.0, "pitch": 1.95, "roll": 3.85, "yaw": 0.58, "accel": 26.0, "boost": 18.0, "v_stall": 42.0, "v_compress": 128.0, "k_induced": 0.24, "alpha_crit_deg": 22.0, "pitch_resp": 8.5, "yaw_resp": 5.5, "roll_resp": 12.0},
    {"cruise": 127.4, "max": 182.0, "pitch": 1.65, "roll": 2.65, "yaw": 0.48, "accel": 26.6, "boost": 19.6, "v_stall": 46.0, "v_compress": 145.0, "k_induced": 0.30, "alpha_crit_deg": 28.0, "pitch_resp": 7.8, "yaw_resp": 5.0, "roll_resp": 9.5},
    {"cruise": 73.5, "max": 87.5, "pitch": 1.82, "roll": 3.55, "yaw": 0.52, "accel": 22.4, "boost": 15.4, "v_stall": 34.0, "v_compress": 82.0, "k_induced": 0.22, "alpha_crit_deg": 24.0, "pitch_resp": 9.0, "yaw_resp": 6.0, "roll_resp": 11.5},
    {"cruise": 136.5, "max": 199.5, "pitch": 1.96, "roll": 3.90, "yaw": 0.58, "accel": 29.4, "boost": 22.4, "v_stall": 48.0, "v_compress": 162.0, "k_induced": 0.27, "alpha_crit_deg": 30.0, "pitch_resp": 8.0, "yaw_resp": 6.0, "roll_resp": 10.5},
    {"cruise": 155.0, "max": 228.0, "pitch": 1.50, "roll": 2.50, "yaw": 0.44, "accel": 34.0, "boost": 28.0, "v_stall": 64.0, "v_compress": 150.0, "k_induced": 0.42, "alpha_crit_deg": 16.0, "pitch_resp": 5.5, "yaw_resp": 4.0, "roll_resp": 7.5},
    {"cruise": 128.0, "max": 184.0, "pitch": 2.10, "roll": 4.25, "yaw": 0.62, "accel": 29.0, "boost": 21.5, "v_stall": 44.0, "v_compress": 152.0, "k_induced": 0.29, "alpha_crit_deg": 26.0, "pitch_resp": 9.2, "yaw_resp": 5.5, "roll_resp": 12.5},
]

const PLANE_STATS := {
    0: {"hp": 60.0, "max_hp": 60.0, "armor_reduction": 0.0},   # F-16 Falcon (agile trainer)
    1: {"hp": 120.0, "max_hp": 120.0, "armor_reduction": 0.30}, # F/A-18F Super Hornet (2-missile brawler)
    2: {"hp": 95.0, "max_hp": 95.0, "armor_reduction": 0.15},   # JAS 39 Gripen (stealth striker)
    3: {"hp": 60.0, "max_hp": 60.0, "armor_reduction": 0.0},    # Su-35 Flanker-E (air superiority)
    4: {"hp": 80.0, "max_hp": 80.0, "armor_reduction": 0.10},   # MiG-25 Foxbat (supersonic boom-and-zoom)
    5: {"hp": 60.0, "max_hp": 60.0, "armor_reduction": 0.0},    # J-10 Dragon (high-speed knife-fighter)
}

func _course_length(points: Array = gates) -> float:
    var total := 0.0
    for i in range(1, points.size()):
        total += (points[i] as Vector3).distance_to(points[i - 1])
    return maxf(total, 1.0)

func _map_speed_scale() -> float:
    if active_map_id == "big_sur":
        return 1.0
    var course_ratio := _course_length() / TOKYO_COURSE_LENGTH
    var extent_ratio := _map_bounds().length() / TOKYO_BOUNDS.length()
    return clampf(pow(course_ratio * extent_ratio, 0.25), 0.72, 1.25)

func _update_map_speed() -> void:
    var scale := _map_speed_scale()
    for i in TOKYO_FLIGHT.size():
        FLIGHT[i].cruise = TOKYO_FLIGHT[i].cruise * scale
        FLIGHT[i].max = TOKYO_FLIGHT[i].max * scale
        FLIGHT[i].v_stall = TOKYO_FLIGHT[i].v_stall * scale
        FLIGHT[i].v_compress = TOKYO_FLIGHT[i].v_compress * scale

signal snapshot_sent
signal snapshot_received

var players: Dictionary = {} # Server: peer ID -> {node, type, speed, gate, lap, controls, time}
var visuals: Dictionary = {} # Client: peer ID -> {node, target_position, target_basis}
var active_game_mode: int = GameMode.URBAN_FFA
var bot_count: int = 0
var bot_personality_choice: int = 0 # 0=MIXED, 1=ROOKIE, 2=AGGRESSIVE, 3=BOOM & ZOOM, 4=ACE
var bot_instances: Dictionary = {}
var mode_select: OptionButton
var bot_count_spin: SpinBox
var bot_personality_select: OptionButton
var scoreboard_panel: PanelContainer
var scoreboard_label: Label
var scoreboard_visible: bool = false
const MATCH_DURATION: float = 900.0 # 15 minutes match duration
const REALISM_TEAM_TICKETS: int = 16
const FFA_SCORE_CAP: int = 2500
const TDM_POINT_CAP: int = 35
const ATTACK_DEFEND_DURATION: float = 600.0 # 10 minutes for Attack / Defend
const ATTACK_DEFEND_TICKETS: int = 20 # Attacker respawn ticket pool
var match_time: float = 0.0
var realism_tickets: Dictionary = {1: REALISM_TEAM_TICKETS, 2: REALISM_TEAM_TICKETS}
var tdm_bonus_points: Dictionary = {1: 0, 2: 0}
var _match_point_announced: bool = false
var attacker_tickets: int = ATTACK_DEFEND_TICKETS
var attack_defend_targets: Dictionary = {} # id -> {id, kind, team, pos, hp, max_hp, points, destroyed, footprint, node}
var attack_defend_objectives_alive: int = 0
var attack_defend_objectives_total: int = 0
var attack_defend_result_reason: String = ""
var kill_feed_container: VBoxContainer
var local_id := 0
var model_choice := 0
var race_time := 0.0
var takeoff_countdown := 0.0
var _takeoff_last_sec := -1
var input_clock := 0.0
var winner_id := 0
var sky_clock := 0.0
var sky_update_clock := 0.0
const COASTAL_PROFILES := {
    "big_sur": {"begin": 1400.0, "end": 8500.0, "density": 0.31, "haze": "b8c9d4", "warmth": 1.00, "waves": 1.00},
    "seattle": {"begin": 1150.0, "end": 7500.0, "density": 0.24, "haze": "a7b1c2", "warmth": 0.68, "waves": 0.60},
    "archipelago": {"begin": 1050.0, "end": 6200.0, "density": 0.28, "haze": "b1ced1", "warmth": 1.05, "waves": 1.15},
    "alpine_canyon": {"begin": 950.0, "end": 5000.0, "density": 0.16, "haze": "b4c7dd", "warmth": 0.80, "waves": 0.33},
}
# World-anchored layered crossed-quad low cloud banks per map: [center, spread_xz, height_span, puff_scale, puff_count]
const LOW_CLOUD_BANKS := {
    "big_sur": [
        # Marine layer banks nestled along coastal headlands, well below Y=720..1200 gates.
        {"center": Vector3(-180.0, 220.0, -2150.0), "spread": Vector2(460.0, 320.0), "h_span": 42.0, "scale": 260.0, "count": 14},
        {"center": Vector3(1150.0, 265.0, -1950.0), "spread": Vector2(580.0, 400.0), "h_span": 48.0, "scale": 300.0, "count": 14},
        {"center": Vector3(-1850.0, 275.0, -950.0), "spread": Vector2(720.0, 520.0), "h_span": 52.0, "scale": 330.0, "count": 12},
    ],
    "seattle": [
        # Over Elliott Bay / inlet west of downtown, and behind/between skyline layers, keeping gate corridor clear.
        {"center": Vector3(-2250.0, 165.0, 140.0), "spread": Vector2(560.0, 440.0), "h_span": 38.0, "scale": 240.0, "count": 14},
        {"center": Vector3(-280.0, 225.0, -320.0), "spread": Vector2(620.0, 460.0), "h_span": 42.0, "scale": 255.0, "count": 14},
        {"center": Vector3(1480.0, 245.0, 620.0), "spread": Vector2(640.0, 520.0), "h_span": 44.0, "scale": 270.0, "count": 12},
    ],
    "archipelago": [
        # Separate banks floating above the channels between islands, clear of gates and carrier approach.
        {"center": Vector3(-520.0, 255.0, 520.0), "spread": Vector2(420.0, 320.0), "h_span": 34.0, "scale": 230.0, "count": 12},
        {"center": Vector3(980.0, 270.0, 240.0), "spread": Vector2(480.0, 380.0), "h_span": 38.0, "scale": 245.0, "count": 12},
        {"center": Vector3(-1180.0, 260.0, -680.0), "spread": Vector2(520.0, 420.0), "h_span": 38.0, "scale": 250.0, "count": 12},
    ],
    "alpine_canyon": [
        # Broken valley banks below the snowy crests and above the Y=185..260 canyon gates/river.
        {"center": Vector3(-210.0, 360.0, -620.0), "spread": Vector2(210.0, 260.0), "h_span": 34.0, "scale": 185.0, "count": 12},
        {"center": Vector3(230.0, 355.0, 180.0), "spread": Vector2(220.0, 280.0), "h_span": 36.0, "scale": 195.0, "count": 12},
        {"center": Vector3(-110.0, 395.0, 1020.0), "spread": Vector2(260.0, 300.0), "h_span": 38.0, "scale": 215.0, "count": 10},
    ],
}
const WEATHER_CYCLE_SECONDS := 300.0
const WEATHER_PRESET_NAMES := ["DYNAMIC", "CLEAR", "OVERCAST", "RAINSTORM"]
const TIME_OF_DAY_NAMES := ["DYNAMIC", "DAY", "SUNSET", "NIGHT", "DAWN"]
const TIME_OF_DAY_CLOCKS := [0.0, 0.0, 450.0, 900.0, 1350.0]
var coastal_look := "cinematic"
var storm_weather := false
var dynamic_weather_enabled := true
var weather_preset: int = 0
var time_of_day_preset: int = 0
var weather_clock: float = 0.0
var _fixed_weather_intensity: float = -1.0
var weather_intensity: float = 0.0
var rain_intensity: float = 0.0
var _weather_was_raining := false
var _lightning_cooldown: float = 16.0
var _lightning_flash: float = 0.0
var _pending_thunder_timer: float = -1.0
var storm_rain: MeshInstance3D
var map_weather_select: OptionButton
var map_time_select: OptionButton
var sky_material: ProceduralSkyMaterial
var coastal_sky: ShaderMaterial
var low_cloud_material: ShaderMaterial
var sky_environment: Environment
var sun_light: DirectionalLight3D
var cloud_material: ShaderMaterial
var gates: Array[Vector3] = []
var active_gate := -2
var regular_gate_material: StandardMaterial3D
var active_gate_material: StandardMaterial3D
var aircraft_materials: Dictionary = {}
var editor: Control
var status: Label
var boundary_warning: Label
var menu: Control
var pause_menu: VBoxContainer
var pause_input_button: Button
var pause_plane_row: HBoxContainer
var pause_plane_select: OptionButton
var pause_return_lobby_btn: Button
var pause_spectate_btn: Button
var _manual_return_to_pause: bool = false
var local_spectating: bool = false
var _spectate_target_id: int = 0
var inmatch_chat_input: LineEdit
var _inmatch_chat_rate_log: Dictionary = {}
var _death_killer_name: String = ""
var _death_weapon_name: String = ""
var _death_until_sec: float = 0.0
var _prev_local_alive: bool = true
var leaving := false
var title_status: Label
var intro_plane: Node3D
var menu_reel_player: VideoStreamPlayer = null
var _menu_theme: Theme = null
var _menu_focus_sb: StyleBoxFlat = null
var _kb_nav_active: bool = false
var intro_clock := 0.0
var address: LineEdit
var plane_select: OptionButton
var plane_dossier_label: Label
var controller_panel: VBoxContainer
var kbm_panel: VBoxContainer
var kbm_overlay: PanelContainer
var _kbm_return_to_pause := false
var kbm_throttle: float = 0.5
var manual_panel: VBoxContainer
var progression: ProgressionManager
var collection_screen: Control
var achievements_screen: Control
var _ach_toast: PanelContainer
var _ach_toast_label: Label
var _ach_toast_timer: float = 0.0
var _local_kill_streak: int = 0
var _local_nemesis_id: int = 0
var _launch_mode := "singleplayer" # "singleplayer" or "multiplayer"
var map_select: OptionButton
var host_bind: LineEdit
var network_port: SpinBox
var connecting := false
var camera: Camera3D
var is_dedicated := false
@export var mouse_look_sensitivity := 0.0025
@export var stick_look_speed := 1.8
@export var look_yaw_limit := 2.1
@export var look_pitch_limit := 1.2
var flight_audio: Node
var audio_forward := Vector3.ZERO
var audio_rotation := Quaternion.IDENTITY
var first_person := false
const WSOCockpitScript = preload("res://wso_cockpit.gd")

var bomber_view := false
var bomber_zoom := 1.0
var bomber_hold_alt := 0.0
var bomber_ccip: Dictionary = {}

# WSO / Co-Pilot state
var wso_crews: Dictionary = {} # wso_id -> pilot_id
var client_wso_states: Dictionary = {} # wso_id -> packed combat_manager.wso_states entry
var local_wso_of: int = 0
var wso_tgp_view: bool = false
var wso_gimbal_yaw: float = 0.0
var wso_gimbal_pitch: float = -0.35
var wso_tgp_zoom_idx: int = 0 # 0=1x, 1=3x, 2=8x
var wso_flir_mode: int = 1 # 0=EO-TV, 1=WHOT FLIR, 2=NV-GREEN FLIR
var wso_selected_weapon: int = 0 # 0=Laser AGM/SDB, 1=Off-Boresight A2A Pod
var wso_designate_active: bool = false
var wso_designate_target_id: int = 0
var wso_designate_point: Vector3 = Vector3.ZERO
var wso_cockpit_node: Node3D = null
var tgp_flir_overlay: ColorRect = null
var _tgp_flir_mat: ShaderMaterial = null
var _wso_laser_beam: MeshInstance3D = null
var _wso_laser_spot: MeshInstance3D = null
var _wso_laser_mat: StandardMaterial3D = null
var _flir_hot_mat: StandardMaterial3D = null
var _flir_glow_active: bool = false
var _wso_pred_pitch: float = 0.0
var _wso_pred_yaw: float = 0.0
var _wso_sync_clock: float = 0.0
var _wso_btn_prev: Dictionary = {"fire": false, "flare": false, "des": false}
var _solo_wso_mode: bool = false
var free_look := false
var key_free_look := false
var _pad_button_prev := {"Pause": false, "Camera": false, "FreeLook": false}
var look_yaw := 0.0
var look_pitch := 0.0
var previous_mouse_mode := Input.MOUSE_MODE_VISIBLE
var mouse_aim: RefCounted = preload("res://mouse_aim.gd").new()
var _manual_roll_grace: float = 0.0
var combat_manager: RefCounted = preload("res://combat.gd").new()
var combat_hud: CombatHUD
var projectile_visuals: Dictionary = {}
var _proj_assets: Dictionary = {}
var _smoke_puffs: Array[Dictionary] = []
var _water_spray_puffs: Array[Dictionary] = []
var _airfield_aaa_turrets: Array[Dictionary] = []
var _airfield_aaa_root: Node3D = null
var _aaa_flak_puffs: Array[Dictionary] = []
var _awacs_tankers: Array[Dictionary] = []
var _awacs_root: Node3D = null
var service_cutscene: Node3D = null
var _runway_cutscene_done: bool = false
var _air_refuel_tanker_idx: int = -1
var _air_refuel_cooldown: float = 0.0
var _sam_batteries: Array[Dictionary] = []
var _sam_root: Node3D = null
var _sam_missiles: Array[Dictionary] = []
var _next_sam_id: int = 1
var _dmg_smoke_puffs: Array[Dictionary] = []
var _sheared_debris: Array[Dictionary] = []
var _aaa_tracers: Array[Dictionary] = []
var _waterfalls_root: Node3D = null
var _smoke_puff_mesh: SphereMesh = null
var _smoke_puff_mat_dark: StandardMaterial3D = null
var _smoke_puff_mat_flak: StandardMaterial3D = null
const WATER_SPRAY_MAX_ALT := 32.0
var _camera_shake_phase: float = 0.0
var _speed_blur_rect: ColorRect = null
var _speed_blur_mat: ShaderMaterial = null
var _combat_btn_prev := {"sec": false, "flare": false, "cycle": false}
var _local_gun_trigger_held := false
var _rwr_los_clock := 0.0
var _cached_rwr_locked := false
var _target_los_cache: Dictionary = {}
var _hitch_last_log_ms := 0
var _last_phys_ms := 0.0
var _last_bots_ms := 0.0
var _last_combat_ms := 0.0
var _star_cover_tex: ImageTexture = null
var active_control_mode := 0 # 0 = MOUSE_KEYBOARD, 1 = RAW_STICK
var local_weapon_slot := 0 # 0 = GUNS, 1 = CANNONS, 2 = MISSILES
var _hud_toast_text := ""
var _hud_toast_timer := 0.0

func _show_hud_toast(msg: String) -> void:
    _hud_toast_text = msg
    _hud_toast_timer = 2.5
    if flight_audio and not leaving:
        if msg.begins_with("SQUADRON TAKEOFF IN "):
            flight_audio.play_countdown_beep(false)
        elif msg.begins_with("CLEARED FOR TAKEOFF"):
            flight_audio.play_countdown_beep(true)

@rpc("authority", "call_remote", "reliable")
func _show_hud_toast_rpc(msg: String) -> void:
    _show_hud_toast(msg)

func _is_net_peer() -> bool:
    return multiplayer.multiplayer_peer is ENetMultiplayerPeer or multiplayer.multiplayer_peer is WebSocketMultiplayerPeer

func _get_open_net_peers(exclude_id: int = 0) -> Array[int]:
    var out: Array[int] = []
    if not _is_net_peer():
        return out
    var ws_mp := multiplayer.multiplayer_peer as WebSocketMultiplayerPeer
    for pid in multiplayer.get_peers():
        if pid == exclude_id:
            continue
        if ws_mp != null:
            var wsp: WebSocketPeer = ws_mp.get_peer(pid)
            if wsp == null or wsp.get_ready_state() != WebSocketPeer.STATE_OPEN:
                continue
        out.append(pid)
    return out

func _broadcast_rpc(fn: Callable, args: Array = [], exclude_id: int = 0) -> void:
    if not _is_net_peer() or not multiplayer.is_server():
        return
    var open_peers := _get_open_net_peers(exclude_id)
    if open_peers.is_empty():
        return
    var rpc_name := fn.get_method()
    for pid in open_peers:
        callv("rpc_id", [pid, rpc_name] + args)

func _detect_lobby_origin() -> String:
    if not _lobby_origin.is_empty():
        return _lobby_origin
    if FileAccess.file_exists(LOBBY_URL_CFG_PATH):
        var saved := FileAccess.get_file_as_string(LOBBY_URL_CFG_PATH).strip_edges().trim_suffix("/")
        if not saved.is_empty():
            _lobby_origin = saved
            return _lobby_origin
    _lobby_origin = DEFAULT_LOBBY_ORIGIN
    return _lobby_origin

func _normalize_lobby_origin(raw: String) -> String:
    var s := raw.strip_edges().trim_suffix("/")
    if s.is_empty():
        return _detect_lobby_origin()
    if not s.begins_with("http://") and not s.begins_with("https://"):
        if s.begins_with("127.0.0.1") or s.begins_with("localhost"):
            s = "http://" + s
        else:
            s = "https://" + s
    return s

func _ws_url_for_room(origin: String, code: String) -> String:
    var norm := _normalize_lobby_origin(origin)
    var ws_base := norm.replace("https://", "wss://").replace("http://", "ws://")
    return "%s/ws/%s" % [ws_base, code.strip_edges().to_upper()]

func _upload_client_log(reason: String = "auto") -> void:
    if is_dedicated or DisplayServer.get_name() == "headless":
        return
    var log_path := "user://logs/godot.log"
    var log_text := ""
    if FileAccess.file_exists(log_path):
        var f := FileAccess.open(log_path, FileAccess.READ)
        if f:
            var sz := f.get_length()
            var max_read := 262144 # Last 256 KB
            if sz > max_read:
                f.seek(sz - max_read)
            log_text = f.get_buffer(mini(sz, max_read)).get_string_from_utf8()
            f.close()
    if log_text.is_empty():
        log_text = "(godot.log empty or unavailable)\n"
    var build_ver := "dev"
    if FileAccess.file_exists("res://build_version.txt"):
        build_ver = FileAccess.get_file_as_string("res://build_version.txt").strip_edges()
    var payload := JSON.stringify({
        "callsign": _effective_local_username(),
        "version": build_ver,
        "room_code": active_room_code,
        "reason": reason,
        "gpu": RenderingServer.get_video_adapter_name(),
        "log": log_text,
    })
    var http := HTTPRequest.new()
    http.timeout = 8.0
    add_child(http)
    http.request_completed.connect(func(res: int, code: int, _hdrs: PackedStringArray, _body: PackedByteArray):
        if is_instance_valid(http):
            http.queue_free()
        if reason == "manual" and video_panel and video_panel.get("_status_label") != null:
            var ok := (res == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300)
            video_panel._status_label.text = "✓ Debug log uploaded to server!" if ok else ("Log upload failed (HTTP %d)" % code)
    )
    var url := _detect_lobby_origin() + "/api/client-logs"
    var err := http.request(url, ["Content-Type: application/json", "User-Agent: BreakLock-Windows/0.4"], HTTPClient.METHOD_POST, payload)
    if err != OK:
        http.queue_free()

func _build_room_invite_url() -> String:
    return active_room_code.strip_edges().to_upper()

func _is_remote_human(pid: int) -> bool:
    if pid <= 1 or bot_instances.has(pid):
        return false
    if players.has(pid) and bool(players[pid].get("is_bot", false)):
        return false
    return _is_net_peer() and multiplayer.is_server() and pid in multiplayer.get_peers()

func _send_hud_toast(target_id: int, msg: String) -> void:
    if target_id == 0:
        _show_hud_toast(msg)
        if _is_net_peer() and multiplayer.is_server():
            _show_hud_toast_rpc.rpc(msg)
    elif target_id == local_id:
        _show_hud_toast(msg)
    elif _is_remote_human(target_id):
        _show_hud_toast_rpc.rpc_id(target_id, msg)
    if status and active_game_mode != GameMode.GATE_RACE:
        status.text = msg

func _local_primary_slot() -> int:
    var ptype: int = model_choice
    if players.has(local_id):
        ptype = int(players[local_id].get("type", model_choice))
    elif visuals.has(local_id):
        ptype = int(visuals[local_id].get("type", model_choice))
    return CombatManager.get_primary_slot(ptype)

func _cycle_weapon(_dir: int = 1) -> void:
    var pri: int = _local_primary_slot()
    var next_slot: int = 2 if local_weapon_slot != 2 else pri
    _cycle_weapon_to(next_slot)

func _cycle_weapon_to(slot: int) -> void:
    var pri: int = _local_primary_slot()
    local_weapon_slot = 2 if slot == 2 else pri
    var w_names := ["GUNS (LIGHT MG)", "CANNONS (HEAVY AUTOCANNON)", "MISSILES (HEAT / ORDNANCE)"]
    _show_hud_toast("ACTIVE WEAPON: %s" % w_names[local_weapon_slot])
    if flight_audio and not leaving:
        flight_audio.play_ui_switch(local_weapon_slot)
    if visuals.has(local_id):
        visuals[local_id]["selected_weapon"] = local_weapon_slot
    if multiplayer.is_server():
        if combat_manager and combat_manager.combat_states.has(local_id):
            combat_manager.select_weapon(local_id, local_weapon_slot)
        if players.has(local_id):
            players[local_id]["selected_weapon"] = local_weapon_slot
    elif local_id > 0:
        request_select_weapon.rpc_id(1, local_weapon_slot)

func _request_local_reload() -> void:
    if not _is_realism_mode():
        return
    if multiplayer.is_server():
        if combat_manager and combat_manager.start_reload(local_id):
            _show_hud_toast("RELOADING PRIMARY WEAPON...")
    elif local_id > 0:
        request_reload.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func request_reload() -> void:
    if not multiplayer.is_server():
        return
    var sid := multiplayer.get_remote_sender_id()
    if combat_manager and _is_realism_mode():
        if combat_manager.start_reload(sid):
            _send_hud_toast(sid, "RELOADING PRIMARY WEAPON...")

func _is_in_active_flight() -> bool:
    if local_id <= 0 or leaving or session_phase != SessionPhase.IN_MATCH:
        return false
    if menu and menu.visible:
        return false
    if pause_menu and pause_menu.visible:
        return false
    if mp_lobby_ui and mp_lobby_ui.visible:
        return false
    if post_match_screen and post_match_screen.visible:
        return false
    if kbm_overlay and kbm_overlay.visible:
        return false
    if video_overlay and video_overlay.visible:
        return false
    return true

func _set_free_look(enabled: bool) -> void:
    if not enabled:
        key_free_look = false
    if enabled == free_look:
        return
    free_look = enabled
    if enabled:
        previous_mouse_mode = Input.mouse_mode
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    else:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _is_in_active_flight() else Input.MOUSE_MODE_VISIBLE

func _toggle_pause() -> void:
    if pause_menu.visible:
        _resume_flight()
    else:
        _set_free_look(false)
        scoreboard_visible = false
        if scoreboard_panel:
            scoreboard_panel.hide()
        if inmatch_chat_input:
            inmatch_chat_input.hide()
            inmatch_chat_input.release_focus()
        if pause_plane_row and pause_plane_select:
            var can_swap: bool = (session_phase == SessionPhase.IN_MATCH) and not _is_local_wso() and not local_spectating
            pause_plane_row.visible = can_swap
            if can_swap:
                var cur_pt: int = int(visuals.get(local_id, {}).get("type", model_choice))
                pause_plane_select.selected = clampi(cur_pt, 0, TYPES.size() - 1)
        if pause_return_lobby_btn:
            var is_rm_host: bool = is_multiplayer_session and ((multiplayer.is_server() and local_id == 1) or bool(lobby_peers.get(local_id, {}).get("is_host", false)))
            pause_return_lobby_btn.visible = is_rm_host and session_phase == SessionPhase.IN_MATCH
        if pause_spectate_btn:
            pause_spectate_btn.visible = (session_phase == SessionPhase.IN_MATCH)
            pause_spectate_btn.text = "EXIT SPECTATOR CAM" if local_spectating else "SPECTATE LIVE PILOTS"
        pause_menu.show()
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _can_use_bomber_view() -> bool:
    if local_id <= 0 or not visuals.has(local_id):
        return false
    var v: Dictionary = visuals[local_id]
    if bool(v.get("destroyed", false)) or bool(v.get("on_ground", false)):
        return false
    var ptype: int = clampi(int(v.get("type", model_choice)), 0, 5)
    var sec_cfg: Dictionary = CombatManager.ARCHETYPE_CONFIGS[ptype].get("secondary", {})
    return int(sec_cfg.get("type", -1)) == int(CombatManager.WeaponType.HEAVY_BOMB)

func _set_bomber_view(enabled: bool) -> void:
    if enabled and not _can_use_bomber_view():
        if local_id > 0 and visuals.has(local_id) and not bool(visuals[local_id].get("destroyed", false)):
            _show_hud_toast("BOMBER VIEW REQUIRES BOMB-EQUIPPED AIRCRAFT (JAS 39 GRIPEN)")
        bomber_view = false
        return
    if bomber_view == enabled:
        return
    bomber_view = enabled
    if bomber_view:
        first_person = false
        bomber_zoom = 1.0
        var v: Dictionary = visuals[local_id]
        var pnode: Node3D = v.get("node")
        bomber_hold_alt = pnode.global_position.y if (pnode and is_instance_valid(pnode)) else float(v.get("target_position", Vector3.ZERO).y)
        _show_hud_toast("BOMBER VIEW · HORIZON HOLD ENGAGED ([LMB/RMB] DROP · [WHEEL] ZOOM)")
    else:
        if camera:
            camera.fov = configured_fov
        if mouse_aim and visuals.has(local_id) and is_instance_valid(visuals[local_id].get("node")):
            mouse_aim.sync_to_plane_heading(visuals[local_id].node.global_transform)
    _apply_camera_visibility()
    if flight_audio and not leaving:
        flight_audio.play_ui_switch(2 if bomber_view else 1)

func _toggle_bomber_view() -> void:
    _set_bomber_view(not bomber_view)

func _apply_camera_visibility() -> void:
    if visuals.has(local_id):
        var alive: bool = not visuals[local_id].get("destroyed", false)
        visuals[local_id].node.visible = alive and not first_person and not bomber_view
        if visuals[local_id].has("cockpit"):
            var show_cp: bool = alive and first_person and not bomber_view
            visuals[local_id].cockpit.visible = show_cp
            visuals[local_id].cockpit.set_viewports_active(show_cp)

func _toggle_camera() -> void:
    if bomber_view:
        _set_bomber_view(false)
        first_person = false
    elif not first_person:
        first_person = true
    elif _can_use_bomber_view():
        _set_bomber_view(true)
        return
    else:
        first_person = false
    _apply_camera_visibility()
    if flight_audio and not leaving:
        flight_audio.play_ui_switch(1 if first_person else 0)

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        _set_free_look(false)
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
        if _is_in_active_flight():
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _kbm_pressed(action: String, fallback: bool = false) -> bool:
    if kbm_panel and kbm_panel.has_method("is_action_pressed"):
        return kbm_panel.is_action_pressed(action)
    return fallback

func _kbm_event(action: String, event: InputEvent) -> bool:
    if kbm_panel and kbm_panel.has_method("matches_event"):
        return kbm_panel.matches_event(action, event)
    return false

func _open_video_settings(from_pause: bool) -> void:
    if not video_overlay or not video_panel:
        return
    _video_return_to_pause = from_pause
    if from_pause and pause_menu:
        pause_menu.hide()
    video_overlay.show()
    video_panel.find_child("DisplayMode", true, false).grab_focus()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _close_video_settings() -> void:
    if video_overlay:
        video_overlay.hide()
    if _video_return_to_pause and pause_menu and local_id > 0 and not leaving:
        pause_menu.show()
    elif controller_panel and controller_panel.is_visible_in_tree():
        _restore_controller_focus("TabVideo")
    elif menu and menu.visible:
        var vbtn := menu.get_node_or_null("Actions/VideoAudioSettings") as Control
        if vbtn:
            vbtn.grab_focus()

func _settings_overlay_open() -> bool:
    return kbm_overlay.is_visible_in_tree() or video_overlay.is_visible_in_tree()

func _restore_controller_focus(button: String) -> void:
    if controller_panel and controller_panel.is_visible_in_tree() and not _settings_overlay_open():
        if not controller_panel.focus_wizard_skip():
            controller_panel.find_child(button, true, false).grab_focus()

func _on_video_settings_applied(s: Dictionary) -> void:
    configured_fov = clampf(float(s.get("fov", 78.0)), 65.0, 105.0)
    if camera and not bomber_view:
        camera.fov = configured_fov
    if sun_light:
        sun_light.shadow_enabled = bool(s.get("shadows", true))
    if sky_environment and RenderingServer.get_current_rendering_method() == "forward_plus":
        sky_environment.ssr_enabled = bool(s.get("ssr", true))
        sky_environment.volumetric_fog_enabled = bool(s.get("volumetric_fog", true))
        sky_environment.glow_enabled = bool(s.get("bloom", true))
        sky_environment.ssao_enabled = bool(s.get("shadows", true))
    if combat_hud:
        combat_hud.show_fps_counter = bool(s.get("show_fps", false))

func _close_all_settings_overlays() -> void:
    if kbm_panel and kbm_panel.has_method("cancel_rebind"):
        kbm_panel.cancel_rebind()
    if kbm_overlay:
        kbm_overlay.hide()
    if video_overlay:
        video_overlay.hide()
    if pause_menu:
        pause_menu.hide()
    if inmatch_chat_input:
        inmatch_chat_input.hide()
        inmatch_chat_input.release_focus()
    _kbm_return_to_pause = false
    _video_return_to_pause = false

func _open_kbm_keybinds(from_pause: bool) -> void:
    if not kbm_overlay or not kbm_panel:
        return
    _kbm_return_to_pause = from_pause
    if from_pause and pause_menu:
        pause_menu.hide()
    kbm_overlay.show()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    var back_btn := kbm_panel.find_child("Back", true, false)
    if back_btn:
        back_btn.grab_focus()

func _close_kbm_keybinds() -> void:
    if kbm_panel and kbm_panel.has_method("cancel_rebind"):
        kbm_panel.cancel_rebind()
    if kbm_overlay:
        kbm_overlay.hide()
    if video_overlay:
        video_overlay.hide()
    if _kbm_return_to_pause and pause_menu and local_id > 0 and not leaving:
        pause_menu.show()
    else:
        _restore_controller_focus("CustomizeKbmKeybinds")

func _set_kb_nav_focus_ring(active: bool) -> void:
    if _kb_nav_active == active:
        return
    _kb_nav_active = active
    if _menu_focus_sb:
        _menu_focus_sb.border_color = Color(0.949, 0.788, 0.506, 1.0 if active else 0.0)
    if _menu_theme:
        var fc := Color("fff4df") if active else Color("ecf2fa")
        for widget in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
            _menu_theme.set_color("font_focus_color", widget, fc)

func _input(event: InputEvent) -> void:
    if not _is_in_active_flight():
        if event is InputEventMouseMotion or event is InputEventMouseButton:
            _set_kb_nav_focus_ring(false)
        elif (event is InputEventKey and event.pressed) or (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
            _set_kb_nav_focus_ring(true)
    if collection_screen and collection_screen.visible:
        if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo:
            _close_progression_screens()
            get_viewport().set_input_as_handled()
        return
    if achievements_screen and achievements_screen.visible:
        if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo:
            _close_progression_screens()
            get_viewport().set_input_as_handled()
        return
    if kbm_overlay and kbm_overlay.visible:
        if kbm_panel and kbm_panel.has_method("is_waiting_for_bind") and kbm_panel.is_waiting_for_bind():
            return
        if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo:
            _close_kbm_keybinds()
            get_viewport().set_input_as_handled()
        return
    if video_overlay and video_overlay.visible:
        if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo:
            _close_video_settings()
            get_viewport().set_input_as_handled()
        return
    if manual_panel and manual_panel.is_visible_in_tree():
        if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo:
            manual_panel.back_requested.emit()
            get_viewport().set_input_as_handled()
        return
    if mp_lobby_ui and mp_lobby_ui.visible:
        return
    if post_match_screen and post_match_screen.visible:
        return
    if inmatch_chat_input and inmatch_chat_input.visible:
        if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
            inmatch_chat_input.hide()
            inmatch_chat_input.release_focus()
            if _is_in_active_flight():
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
            get_viewport().set_input_as_handled()
        return
    if event is InputEventKey and event.pressed and not event.echo and _is_in_active_flight() and not _settings_overlay_open() and not pause_menu.visible:
        if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
            _open_inmatch_chat()
            get_viewport().set_input_as_handled()
            return
        elif event.keycode == KEY_F1:
            if _solo_wso_mode and local_wso_of > 0 and players.has(local_wso_of):
                players[local_wso_of]["wso_directive"] = "orbit"
                _show_hud_toast("AI PILOT DIRECTIVE: ORBIT TARGET ZONE (TGP STABLE)")
                if flight_audio: flight_audio.play_radio_squelch()
            else:
                _send_inmatch_chat("NEED COVER!", true)
            get_viewport().set_input_as_handled()
            return
        elif event.keycode == KEY_F2:
            if _solo_wso_mode and local_wso_of > 0 and players.has(local_wso_of):
                players[local_wso_of]["wso_directive"] = "attack_ground"
                _show_hud_toast("AI PILOT DIRECTIVE: ATTACK GROUND OBJECTIVES")
                if flight_audio: flight_audio.play_radio_squelch()
            else:
                _send_inmatch_chat("ATTACKING TARGET!", true)
            get_viewport().set_input_as_handled()
            return
        elif event.keycode == KEY_F3:
            if _solo_wso_mode and local_wso_of > 0 and players.has(local_wso_of):
                players[local_wso_of]["wso_directive"] = "engage_air"
                _show_hud_toast("AI PILOT DIRECTIVE: ENGAGE AIR THREATS")
                if flight_audio: flight_audio.play_radio_squelch()
            else:
                _send_inmatch_chat("RTB / REARMING!", true)
            get_viewport().set_input_as_handled()
            return
        elif event.keycode == KEY_F4:
            if _solo_wso_mode and local_wso_of > 0 and players.has(local_wso_of):
                players[local_wso_of]["wso_directive"] = "rtb"
                _show_hud_toast("AI PILOT DIRECTIVE: RTB FOR REARM & REPAIR")
                if flight_audio: flight_audio.play_radio_squelch()
            else:
                _send_inmatch_chat("ROGER / COPY!", true)
            get_viewport().set_input_as_handled()
            return
        elif event.keycode == KEY_H and combat_hud:
            combat_hud.show_controls_help = not combat_hud.show_controls_help
            get_viewport().set_input_as_handled()
            return
        elif local_spectating and (event.keycode == KEY_A or event.keycode == KEY_LEFT):
            _cycle_spectate_target(-1)
            get_viewport().set_input_as_handled()
            return
        elif local_spectating and (event.keycode == KEY_D or event.keycode == KEY_RIGHT):
            _cycle_spectate_target(1)
            get_viewport().set_input_as_handled()
            return
    if local_spectating and event is InputEventMouseButton and event.pressed and _is_in_active_flight() and not pause_menu.visible:
        if event.button_index == MOUSE_BUTTON_LEFT:
            _cycle_spectate_target(1)
            get_viewport().set_input_as_handled()
            return
        elif event.button_index == MOUSE_BUTTON_RIGHT:
            _cycle_spectate_target(-1)
            get_viewport().set_input_as_handled()
            return
    if local_spectating and session_phase == SessionPhase.IN_MATCH and not pause_menu.visible:
        if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo and local_id > 0 and not leaving:
            _toggle_pause()
            get_viewport().set_input_as_handled()
            return
        if _kbm_event("Scoreboard", event) and local_id > 0 and not leaving:
            if event.pressed and not event.is_echo():
                scoreboard_visible = not scoreboard_visible
                if scoreboard_panel:
                    scoreboard_panel.visible = scoreboard_visible
                    if scoreboard_visible:
                        _update_scoreboard_display()
                get_viewport().set_input_as_handled()
            return
        return
    if event is InputEventMouseButton and event.pressed and _is_in_active_flight():
        if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
            get_viewport().set_input_as_handled()
            return
    if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo and local_id > 0 and session_phase == SessionPhase.IN_MATCH and not leaving:
        _toggle_pause()
        get_viewport().set_input_as_handled()
        return
    if _kbm_event("Scoreboard", event) and local_id > 0 and session_phase == SessionPhase.IN_MATCH and not leaving:
        if event.pressed and not event.is_echo():
            scoreboard_visible = not scoreboard_visible
            if scoreboard_panel:
                scoreboard_panel.visible = scoreboard_visible
                if scoreboard_visible:
                    _update_scoreboard_display()
            get_viewport().set_input_as_handled()
            return
    if _kbm_event("FreeLook", event):
        if not event.pressed:
            key_free_look = false
            _set_free_look(false)
        elif not event.is_echo() and _is_in_active_flight():
            key_free_look = true
            _set_free_look(true)
    elif (event is InputEventKey or event is InputEventMouseButton) and event.pressed and not event.is_echo() and _is_in_active_flight():
        if _is_local_wso():
            if _kbm_event("WsoTgpView", event) or (event is InputEventKey and event.keycode == KEY_V):
                if _local_active_predator_id() > 0:
                    _request_wso_predator_release()
                else:
                    wso_tgp_view = not wso_tgp_view
                    if wso_tgp_view:
                        var h_id := _local_host_id()
                        if visuals.has(h_id) and is_instance_valid(visuals[h_id].get("node")):
                            var pfwd: Vector3 = -visuals[h_id].node.global_basis.z
                            wso_gimbal_yaw = atan2(-pfwd.x, -pfwd.z)
                        wso_gimbal_pitch = deg_to_rad(-18.0)
                    _show_hud_toast("STABILIZED BELLY TGP / FLIR GIMBAL" if wso_tgp_view else "REAR-SEAT WSO COCKPIT")
                get_viewport().set_input_as_handled()
                return
            elif (_kbm_event("WsoExitFpv", event) or (event is InputEventKey and event.keycode == KEY_E)) and _local_active_predator_id() > 0:
                _request_wso_predator_release()
                get_viewport().set_input_as_handled()
                return
            elif _kbm_event("WsoFlir", event) or (event is InputEventKey and event.keycode == KEY_T):
                wso_flir_mode = (wso_flir_mode + 1) % 3
                var flbl: String = ["EO-TV", "FLIR WHOT", "FLIR NV-GREEN"][wso_flir_mode]
                _show_hud_toast("TGP SENSOR: %s" % flbl)
                get_viewport().set_input_as_handled()
                return
            elif _kbm_event("WeaponGuns", event) or (event is InputEventKey and event.keycode == KEY_1):
                wso_selected_weapon = 0
                get_viewport().set_input_as_handled()
                return
            elif _kbm_event("WeaponMissiles", event) or (event is InputEventKey and event.keycode == KEY_2):
                wso_selected_weapon = 1
                get_viewport().set_input_as_handled()
                return
            elif _kbm_event("WsoPredator", event) or (event is InputEventKey and event.keycode == KEY_3):
                wso_selected_weapon = 2
                _show_hud_toast("WSO STORE: PREDATOR FPV MISSILE")
                get_viewport().set_input_as_handled()
                return
            elif event is InputEventKey and event.keycode == KEY_Q:
                wso_selected_weapon = (wso_selected_weapon + 1) % 3
                get_viewport().set_input_as_handled()
                return
            elif _kbm_event("WsoLaser", event) or (event is InputEventKey and event.keycode == KEY_L):
                wso_designate_active = not wso_designate_active
                get_viewport().set_input_as_handled()
                return
            elif _kbm_event("WsoDetach", event) or (event is InputEventKey and event.keycode == KEY_B):
                _request_wso_detach()
                get_viewport().set_input_as_handled()
                return
            elif event is InputEventMouseButton:
                if event.button_index == MOUSE_BUTTON_WHEEL_UP:
                    wso_tgp_zoom_idx = clampi(wso_tgp_zoom_idx + 1, 0, 2)
                    get_viewport().set_input_as_handled()
                    return
                elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
                    wso_tgp_zoom_idx = clampi(wso_tgp_zoom_idx - 1, 0, 2)
                    get_viewport().set_input_as_handled()
                    return
        elif _kbm_event("WeaponGuns", event) or _kbm_event("WeaponCannons", event):
            _cycle_weapon_to(_local_primary_slot())
        elif _kbm_event("WeaponMissiles", event):
            _cycle_weapon_to(2)
        elif _kbm_event("CycleWeapon", event):
            _cycle_weapon(1)
        elif _kbm_event("Reload", event):
            _request_local_reload()
        elif _kbm_event("Camera", event):
            _toggle_camera()
        elif _kbm_event("BomberView", event):
            _toggle_bomber_view()
        elif event is InputEventMouseButton:
            if event.button_index == MOUSE_BUTTON_WHEEL_UP:
                if bomber_view:
                    bomber_zoom = clampf(bomber_zoom + 0.35, 1.0, 3.0)
                else:
                    _cycle_weapon(-1)
            elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
                if bomber_view:
                    bomber_zoom = clampf(bomber_zoom - 0.35, 1.0, 3.0)
                else:
                    _cycle_weapon(1)
    elif event is InputEventMouseMotion and _is_local_wso() and _is_in_active_flight():
        var y_sign_w: float = -1.0 if (mouse_aim and mouse_aim.invert_y) else 1.0
        var look_mult_w: float = kbm_panel.mouse_look_sensitivity if kbm_panel else 1.0
        if _local_active_predator_id() > 0:
            _wso_pred_yaw = clampf(_wso_pred_yaw - event.relative.x * 0.012 * look_mult_w, -1.0, 1.0)
            _wso_pred_pitch = clampf(_wso_pred_pitch - event.relative.y * 0.012 * look_mult_w * y_sign_w, -1.0, 1.0)
        elif wso_tgp_view:
            var zoom_scale: float = [1.0, 0.42, 0.16][clampi(wso_tgp_zoom_idx, 0, 2)]
            wso_gimbal_yaw = wrapf(wso_gimbal_yaw - event.relative.x * 0.0032 * zoom_scale * look_mult_w, -PI, PI)
            wso_gimbal_pitch = clampf(wso_gimbal_pitch - event.relative.y * 0.0032 * zoom_scale * look_mult_w * y_sign_w, deg_to_rad(-85.0), deg_to_rad(25.0))
        else:
            look_yaw = clampf(look_yaw - event.relative.x * mouse_look_sensitivity, deg_to_rad(-165.0), deg_to_rad(165.0))
            look_pitch = clampf(look_pitch - event.relative.y * mouse_look_sensitivity * y_sign_w, deg_to_rad(-45.0), deg_to_rad(75.0))
    elif event is InputEventMouseMotion and free_look:
        var y_sign_fl: float = -1.0 if (mouse_aim and mouse_aim.invert_y) else 1.0
        look_yaw = clampf(look_yaw - event.relative.x * mouse_look_sensitivity, -look_yaw_limit, look_yaw_limit)
        look_pitch = clampf(look_pitch - event.relative.y * mouse_look_sensitivity * y_sign_fl, -look_pitch_limit, look_pitch_limit)
    elif event is InputEventMouseMotion and not free_look and _is_in_active_flight():
        if not _is_controller_primary():
            if active_control_mode != 0:
                active_control_mode = 0
            if mouse_aim:
                var vp_size := get_viewport().get_visible_rect().size
                mouse_aim.handle_mouse_motion(event.relative, vp_size)
    elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.15:
        if _is_controller_primary() and controller_panel and event.device == controller_panel.active_device:
            active_control_mode = 1
    elif event is InputEventJoypadButton and event.pressed:
        if _is_controller_primary() and controller_panel and event.device == controller_panel.active_device:
            active_control_mode = 1

func _sync_mouse_settings() -> void:
    if kbm_panel == null:
        return
    if mouse_aim:
        mouse_aim.sensitivity = clampf(float(kbm_panel.mouse_aim_sensitivity), 0.25, 2.50)
        mouse_aim.invert_y = bool(kbm_panel.mouse_invert_y)
    mouse_look_sensitivity = 0.0025 * clampf(float(kbm_panel.mouse_look_sensitivity), 0.25, 2.50)

func _get_peer_ping_ms(pid: int) -> int:
    if pid <= 0 or bot_instances.has(pid):
        return -1
    if pid == 1:
        return 0
    var mp_peer = multiplayer.multiplayer_peer
    if mp_peer is ENetMultiplayerPeer and pid in multiplayer.get_peers():
        var ep = mp_peer.get_peer(pid)
        if ep != null:
            return maxi(0, int(roundf(ep.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))))
    return -1

func _on_pause_plane_selected(idx: int) -> void:
    var new_type := clampi(idx, 0, TYPES.size() - 1)
    model_choice = new_type
    if multiplayer.is_server():
        if players.has(local_id):
            var p: Dictionary = players[local_id]
            if bool(p.get("on_ground", false)) and float(p.get("speed", 0.0)) < 3.5:
                _apply_server_plane_swap(local_id, p, new_type)
                _show_hud_toast("AIRCRAFT SWAPPED TO %s!" % TYPES[new_type])
            else:
                p["pending_plane_type"] = new_type
                _show_hud_toast("AIRCRAFT QUEUED: %s (ON NEXT RESPAWN)" % TYPES[new_type])
    elif _is_net_peer():
        rpc_request_plane_swap.rpc_id(1, new_type)
        _show_hud_toast("AIRCRAFT SWAP REQUESTED: %s" % TYPES[new_type])

@rpc("any_peer", "call_remote", "reliable")
func rpc_request_plane_swap(new_type: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.IN_MATCH:
        return
    var sid := multiplayer.get_remote_sender_id()
    if not players.has(sid):
        return
    var nt := clampi(new_type, 0, TYPES.size() - 1)
    var p: Dictionary = players[sid]
    if bool(p.get("on_ground", false)) and float(p.get("speed", 0.0)) < 3.5:
        _apply_server_plane_swap(sid, p, nt)
        _send_hud_toast(sid, "AIRCRAFT SWAPPED TO %s!" % TYPES[nt])
    else:
        p["pending_plane_type"] = nt
        _send_hud_toast(sid, "AIRCRAFT QUEUED: %s (ON NEXT RESPAWN)" % TYPES[nt])

func _apply_server_plane_swap(pid: int, state: Dictionary, new_type: int) -> void:
    var nt := clampi(new_type, 0, TYPES.size() - 1)
    state.type = nt
    var stats: Dictionary = PLANE_STATS.get(nt, PLANE_STATS[0])
    state["max_hp"] = float(stats.max_hp)
    state["hp"] = float(stats.max_hp)
    state["armor_reduction"] = float(stats.armor_reduction)
    state["selected_weapon"] = CombatManager.get_primary_slot(nt)
    if combat_manager:
        var prev_cs: Dictionary = combat_manager.combat_states.get(pid, {}).duplicate()
        combat_manager.realism_mode = _is_realism_mode()
        combat_manager.register_player(pid, nt)
        if combat_manager.combat_states.has(pid):
            var new_cs: Dictionary = combat_manager.combat_states[pid]
            new_cs["team"] = int(state.get("team", prev_cs.get("team", 0)))
            state["max_hp"] = float(new_cs.get("max_hp", state["max_hp"]))
            state["hp"] = float(new_cs.get("hp", state["hp"]))
            if not prev_cs.is_empty():
                new_cs["kills"] = int(prev_cs.get("kills", 0))
                new_cs["assists"] = int(prev_cs.get("assists", 0))
                new_cs["deaths"] = int(prev_cs.get("deaths", 0))
                new_cs["bounty_score"] = int(prev_cs.get("bounty_score", 0))
    if lobby_peers.has(pid):
        lobby_peers[pid]["plane"] = nt
    if pid == local_id:
        _match_plane_type = nt
    if visuals.has(pid):
        var old_v: Dictionary = visuals[pid]
        if is_instance_valid(old_v.get("node")):
            old_v.node.queue_free()
        visuals.erase(pid)
        _make_plane_visual(pid, nt)

func _notify_damage_dir(victim_id: int, attacker_id: int, heavy: bool = false) -> void:
    if victim_id <= 0 or attacker_id <= 0 or attacker_id == victim_id:
        return
    var att_pos := Vector3.ZERO
    var src_pid: int = attacker_id
    if not players.has(src_pid) and combat_manager and combat_manager.wso_states.has(src_pid):
        src_pid = int(combat_manager.wso_states[src_pid].get("pilot_id", 0))
    if players.has(src_pid) and is_instance_valid(players[src_pid].get("node")):
        att_pos = players[src_pid].node.global_position
    if att_pos == Vector3.ZERO:
        return
    if victim_id == local_id or (_is_local_wso() and victim_id == local_wso_of):
        if combat_hud:
            combat_hud.trigger_damage_indicator(att_pos)
        if flight_audio and not leaving:
            flight_audio.play_incoming_hit(heavy)
    elif _is_remote_human(victim_id):
        _rpc_notify_damage_dir.rpc_id(victim_id, att_pos, heavy)
    if combat_manager:
        for wid in combat_manager.wso_states:
            var ws: Dictionary = combat_manager.wso_states[wid]
            if int(ws.get("pilot_id", 0)) == victim_id and int(wid) != local_id and _is_remote_human(int(wid)):
                _rpc_notify_damage_dir.rpc_id(int(wid), att_pos, heavy)

@rpc("authority", "call_remote", "unreliable")
func _rpc_notify_damage_dir(attacker_pos: Vector3, heavy: bool = false) -> void:
    if combat_hud and not leaving:
        combat_hud.trigger_damage_indicator(attacker_pos)
    if flight_audio and not leaving:
        flight_audio.play_incoming_hit(heavy)

func _open_inmatch_chat() -> void:
    if not inmatch_chat_input:
        return
    inmatch_chat_input.text = ""
    inmatch_chat_input.show()
    inmatch_chat_input.grab_focus()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_inmatch_chat_submitted(raw_text: String) -> void:
    if inmatch_chat_input:
        inmatch_chat_input.hide()
        inmatch_chat_input.release_focus()
    if _is_in_active_flight():
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    var clean := raw_text.strip_edges()
    if not clean.is_empty():
        _send_inmatch_chat(clean, false)

func _send_inmatch_chat(text: String, is_radio: bool = false) -> void:
    var clean := text.strip_edges().substr(0, 120)
    if clean.is_empty():
        return
    var sender_name: String = _effective_local_username()
    if multiplayer.is_server():
        if combat_hud:
            combat_hud.push_radio_message(sender_name, clean, is_radio)
        if flight_audio and not leaving:
            flight_audio.play_radio_squelch()
        if _is_net_peer():
            rpc_inmatch_chat_broadcast.rpc(sender_name, clean, is_radio)
    elif _is_net_peer():
        rpc_inmatch_chat_send.rpc_id(1, clean, is_radio)
    else:
        if combat_hud:
            combat_hud.push_radio_message(sender_name, clean, is_radio)
        if flight_audio and not leaving:
            flight_audio.play_radio_squelch()

@rpc("any_peer", "call_remote", "reliable")
func rpc_inmatch_chat_send(text: String, is_radio: bool = false) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.IN_MATCH:
        return
    var sid := multiplayer.get_remote_sender_id()
    var clean := text.strip_edges().substr(0, 120)
    if clean.is_empty():
        return
    var now_ms := Time.get_ticks_msec()
    var last_ms: int = int(_inmatch_chat_rate_log.get(sid, 0))
    if now_ms - last_ms < 450:
        return
    _inmatch_chat_rate_log[sid] = now_ms
    var sender_name: String = _get_pilot_name(sid)
    if combat_hud and not is_dedicated:
        combat_hud.push_radio_message(sender_name, clean, is_radio)
    if flight_audio and not is_dedicated and not leaving:
        flight_audio.play_radio_squelch()
    if _is_net_peer():
        rpc_inmatch_chat_broadcast.rpc(sender_name, clean, is_radio)

@rpc("authority", "call_remote", "reliable")
func rpc_inmatch_chat_broadcast(sender_name: String, text: String, is_radio: bool = false) -> void:
    if combat_hud and not leaving:
        combat_hud.push_radio_message(sender_name, text, is_radio)
    if flight_audio and not leaving:
        flight_audio.play_radio_squelch()

func _open_manual_from_pause() -> void:
    if not manual_panel or not menu:
        return
    _manual_return_to_pause = true
    if pause_menu:
        pause_menu.hide()
    menu.show()
    manual_panel.select_chapter(0)
    _show_step("ManualScreen", manual_panel.find_child("Chapter_0", true, false) as Control)
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _toggle_local_spectate() -> void:
    local_spectating = not local_spectating
    if local_spectating:
        first_person = false
        _set_bomber_view(false)
        _local_gun_trigger_held = false
        _cycle_spectate_target(1)
    if pause_menu:
        pause_menu.hide()
    if _is_in_active_flight():
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _cycle_spectate_target(step_dir: int = 1) -> void:
    var candidates: Array[int] = []
    for vid in visuals:
        var v: Dictionary = visuals[vid]
        if not bool(v.get("destroyed", false)) and is_instance_valid(v.get("node")):
            if int(vid) != local_id or visuals.size() == 1:
                candidates.append(int(vid))
    candidates.sort()
    if candidates.is_empty():
        _spectate_target_id = 0
        return
    var cur_i := candidates.find(_spectate_target_id)
    if cur_i < 0:
        _spectate_target_id = candidates[0]
    else:
        _spectate_target_id = candidates[posmod(cur_i + step_dir, candidates.size())]

func _format_lobby_dossier(plane_idx: int) -> String:
    var idx := clampi(plane_idx, 0, TYPES.size() - 1)
    var st: Dictionary = PLANE_STATS.get(idx, PLANE_STATS[0])
    var mcfg: Dictionary = PLANE_MODELS.get(idx, {})
    var lbl: String = str(mcfg.get("label", TYPES[idx]))
    var arm_pct := roundi(float(st.get("armor_reduction", 0.0)) * 100.0)
    var wpn_desc: String = str([
        "20mm MG + AIM-9X Heat-Seekers",
        "30mm GAU-8 Cannon + Hydra 70 Rockets",
        "Stealth · 30mm Cannon + GBU-31 Bombs",
        "20mm Vulcan + AIM-120 AMRAAM Radar",
        "30mm GSh-30-1 + 3x R-40 Radar Missiles",
        "23mm Twin Guns + PL-10 Off-Boresight IR",
    ][idx])
    return "%s  |  %d HP%s  |  %s" % [lbl, roundi(float(st.get("max_hp", 100.0))), (" (%d%% Armor)" % arm_pct if arm_pct > 0 else ""), wpn_desc]

func _is_controller_primary() -> bool:
    return controller_panel != null and controller_panel.has_method("is_controller_primary") and controller_panel.is_controller_primary()

func _on_input_method_changed(method: String) -> void:
    active_control_mode = 1 if method == "controller" else 0
    if pause_input_button:
        pause_input_button.text = "INPUT: CONTROLLER" if active_control_mode == 1 else "INPUT: MOUSE & KEYBOARD"

func _toggle_primary_input_method() -> void:
    if not controller_panel or not controller_panel.has_method("set_primary_input_method"):
        return
    var next_method := "mouse_keyboard" if _is_controller_primary() else "controller"
    controller_panel.set_primary_input_method(next_method, true)

func _refresh_local_los_cache() -> void:
    _cached_rwr_locked = false
    if local_id <= 0 or not visuals.has(local_id) or leaving:
        _target_los_cache.clear()
        return
    var local_v: Dictionary = visuals[local_id]
    if local_v.get("destroyed", false):
        _target_los_cache.clear()
        return
    var local_node: Node3D = local_v.get("node")
    if not local_node or not is_instance_valid(local_node):
        return
    var my_pos: Vector3 = local_node.global_position
    var space_state := get_world_3d().direct_space_state if get_world_3d() else null
    var new_los: Dictionary = {}
    var new_below_deck: Dictionary = {}
    for pid in visuals:
        if pid == local_id:
            continue
        var ov: Dictionary = visuals[pid]
        if ov.get("destroyed", false):
            continue
        var ov_node: Node3D = ov.get("node")
        var ov_pos: Vector3 = ov_node.global_position if (ov_node and is_instance_valid(ov_node)) else ov.get("target_position", Vector3.ZERO)
        var has_los := true
        if space_state:
            var ray_query := PhysicsRayQueryParameters3D.create(my_pos, ov_pos)
            ray_query.collision_mask = 1
            has_los = space_state.intersect_ray(ray_query).is_empty()
        new_los[pid] = has_los
        var deck_floor: float = CityMaps.sea_level(active_map_id)
        new_below_deck[pid] = CombatManager.is_below_hard_deck(ov_pos, space_state, CombatManager.RADAR_HARD_DECK_AGL, deck_floor)
        if not _cached_rwr_locked and has_los:
            var ov_wpn: int = int(ov.get("selected_weapon", ov.get("wpn", 0)))
            var ov_type: int = int(ov.get("type", 0))
            var lk_tgt: int = int(ov.get("lock_target_id", ov.get("lk_tg", 0)))
            var lk_st: int = int(ov.get("lock_state", ov.get("lk_st", 0)))
            # Radar lock notifies target as soon as LOCKED (lk_st == 2), even while missiles cool down (enables flare-baiting).
            # Heat-seekers are silent during lock and only notify once a missile is in the air.
            if ov_wpn == 2 and (ov_type == 3 or ov_type == 4) and lk_tgt == local_id and lk_st == 2:
                _cached_rwr_locked = true
    _target_los_cache = new_los
    if combat_hud:
        combat_hud.target_below_deck_cache = new_below_deck

func _resume_flight() -> void:
    pause_menu.hide()
    var focus := get_viewport().gui_get_focus_owner()
    if focus:
        focus.release_focus()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    previous_mouse_mode = Input.MOUSE_MODE_CAPTURED

func _update_look(analog: Vector4, delta: float) -> void:
    if free_look and (local_id <= 0 or not menu or menu.visible):
        _set_free_look(false)
    if _is_local_wso() and not wso_tgp_view:
        # WSO can freely look around the rear cockpit without forcefully snapping forward
        look_yaw = clampf(look_yaw - analog.y * stick_look_speed * delta, deg_to_rad(-165.0), deg_to_rad(165.0))
        look_pitch = clampf(look_pitch - analog.x * stick_look_speed * delta, deg_to_rad(-45.0), deg_to_rad(75.0))
        return
    if free_look:
        look_yaw = clampf(look_yaw - analog.y * stick_look_speed * delta, -look_yaw_limit, look_yaw_limit)
        look_pitch = clampf(look_pitch - analog.x * stick_look_speed * delta, -look_pitch_limit, look_pitch_limit)
    else:
        var weight := 1.0 - exp(-7.0 * delta)
        look_yaw = lerpf(look_yaw, 0.0, weight)
        look_pitch = lerpf(look_pitch, 0.0, weight)

func _flight_controls(analog: Vector4, keyboard: Vector4) -> Vector4:
    if free_look:
        analog.x = 0.0
        analog.y = 0.0
    return _merge_controls(analog, keyboard)

func _sanitize_username(raw: String, fallback: String = "Pilot") -> String:
    var cleaned := raw.replace("\r", "").replace("\n", "").replace("\t", " ").strip_edges()
    if cleaned.length() > 18:
        cleaned = cleaned.substr(0, 18).strip_edges()
    return cleaned if not cleaned.is_empty() else fallback

func _effective_local_username() -> String:
    return _sanitize_username(local_username, "Pilot")

func _load_local_username() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(PROFILE_CFG_PATH) == OK:
        local_username = _sanitize_username(str(cfg.get_value("profile", "username", "Pilot")), "Pilot")
    else:
        local_username = "Pilot"

func _save_local_username(new_name: String) -> void:
    local_username = _sanitize_username(new_name, "Pilot")
    var cfg := ConfigFile.new()
    cfg.set_value("profile", "username", local_username)
    cfg.save(PROFILE_CFG_PATH)
    if local_id > 0:
        peer_usernames[local_id] = local_username

func _ready() -> void:
    _load_local_username()
    gates.assign(GATES)
    _load_course()
    _make_world()
    var args := OS.get_cmdline_user_args()
    var requested_map := _arg_value(args, "--map=", "big_sur")
    if requested_map not in CityMaps.IDS:
        push_error("Unknown map: " + requested_map)
        get_tree().quit(1)
        return
    if requested_map != "big_sur":
        if not _select_map(requested_map):
            push_error("City assets missing or invalid: " + requested_map)
            get_tree().quit(1)
            return
        _load_course()
    is_dedicated = "--server" in args
    if is_dedicated:
        var port := _arg_value(args, "--port=", str(PORT)).to_int()
        var room_code := _arg_value(args, "--room-code=", "").strip_edges().to_upper()
        if not room_code.is_empty():
            _host_dedicated_room(port, room_code, _arg_value(args, "--bind=", "127.0.0.1"))
        else:
            if not _is_map_ready(requested_map):
                if not _select_map(requested_map):
                    push_error("Failed to load map for dedicated server: " + requested_map)
                    get_tree().quit(1)
                    return
            _host(port, false, _arg_value(args, "--bind=", "127.0.0.1"))
    else:
        if storm_weather and DisplayServer.get_name() != "headless":
            _ensure_storm_rain()
        service_cutscene = ServiceCutscene.new()
        service_cutscene.name = "ServiceCutsceneDirector"
        add_child(service_cutscene)
        _make_ui()
        multiplayer.connected_to_server.connect(_connected)
        multiplayer.connection_failed.connect(_connection_failed)
        multiplayer.server_disconnected.connect(_server_disconnected)
        for arg in args:
            if arg.begins_with("--model="):
                model_choice = clampi(arg.substr(8).to_int(), 0, TYPES.size() - 1)
        plane_select.select(model_choice)
        for arg in args:
            if arg.begins_with("--join="):
                _join(arg.substr(7), PORT)

func _arg_value(args: PackedStringArray, prefix: String, fallback: String) -> String:
    for arg in args:
        if arg.begins_with(prefix):
            return arg.substr(prefix.length())
    return fallback

func _make_world() -> void:
    var requested_look := _arg_value(OS.get_cmdline_user_args(), "--coastal-look=", "cinematic")
    coastal_look = requested_look if requested_look in ["legacy", "lite", "cinematic"] else "cinematic"
    var requested_weather := _arg_value(OS.get_cmdline_user_args(), "--weather=", "dynamic")
    storm_weather = (requested_weather == "storm")
    dynamic_weather_enabled = (requested_weather != "storm" and requested_weather != "clear")
    weather_preset = 3 if storm_weather else (1 if requested_weather == "clear" else 0)
    _fixed_weather_intensity = 1.0 if storm_weather else (0.0 if requested_weather == "clear" else -1.0)
    weather_intensity = 1.0 if storm_weather else 0.0
    rain_intensity = 1.0 if storm_weather else 0.0
    var env := WorldEnvironment.new()
    var world_env := Environment.new()
    world_env.background_mode = Environment.BG_SKY
    world_env.sky = Sky.new()
    sky_material = ProceduralSkyMaterial.new()
    sky_material.sky_cover = ImageTexture.create_from_image(_make_stars(0.0))
    world_env.sky.sky_material = sky_material
    world_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    world_env.ambient_light_energy = 0.86
    world_env.tonemap_mode = Environment.TONE_MAPPER_ACES
    world_env.tonemap_exposure = 1.16
    world_env.adjustment_enabled = true
    world_env.adjustment_contrast = 1.05
    world_env.adjustment_saturation = 1.15
    world_env.fog_enabled = true
    world_env.fog_mode = Environment.FOG_MODE_DEPTH
    world_env.fog_light_color = Color("cde4f0")
    world_env.fog_density = 0.72
    world_env.fog_depth_begin = 950.0
    world_env.fog_depth_end = 7600.0
    world_env.fog_aerial_perspective = 0.75
    env.environment = world_env
    sky_environment = world_env
    add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-44, -32, 0)
    sun.light_energy = 1.55 if RenderingServer.get_current_rendering_method() == "forward_plus" else 1.25
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 750.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 500.0
    sun.directional_shadow_blend_splits = true
    add_child(sun)
    sun_light = sun
    _make_clouds()
    _make_edge_fog()
    _apply_coastal_look()
    _set_sky_time(0.0)
    _set_course(gates)
    camera = Camera3D.new()
    camera.current = true
    camera.fov = 78
    camera.near = 5.0 # Meter-scale water shelf needs depth precision over a 25 km view.
    camera.far = 25000
    camera.position = START + Vector3(0, 80, 250)
    var audio_listener := AudioListener3D.new()
    camera.add_child(audio_listener)
    audio_listener.make_current()
    add_child(camera)
    camera.look_at(START, Vector3.UP)
    _update_edge_fog()
    _ensure_proj_assets()
    _prewarm_projectile_shaders()

func _ensure_big_sur_loaded() -> void:
    if _big_sur_loaded:
        return
    _big_sur_loaded = true
    var terrain_path := "res://terrain/terrain.glb"
    if ResourceLoader.exists(terrain_path):
        var packed: PackedScene = load(terrain_path)
        if packed:
            var land := packed.instantiate()
            land.name = "AlephTerrain"
            add_child(land)
            var terrain_mesh := land.get_child(0) as MeshInstance3D
            var terrain_mat := ShaderMaterial.new()
            terrain_mat.shader = load("res://shaders/terrain.gdshader")
            terrain_mesh.set_surface_override_material(0, terrain_mat)
            var bs_keepouts: Array = []
            for g_pt in GATES:
                bs_keepouts.append(Vector3(g_pt.x, g_pt.z, 55.0))
            TreePrototypes.populate_mesh_forest(
                self, terrain_mesh, 16.0, 440.0, 1850, 104729,
                [
                    {"arch": "coastal_redwood", "weight": 0.68, "min_h": 22.0, "max_h": 440.0},
                    {"arch": "broadleaf_oak", "weight": 0.27, "min_h": 16.0, "max_h": 260.0},
                    {"arch": "tropical_palm", "weight": 0.15, "min_h": 16.0, "max_h": 45.0},
                ],
                bs_keepouts, 0.72, 5400.0
            )
            var detail_path := "res://terrain/details.glb"
            if ResourceLoader.exists(detail_path):
                var mapped: PackedScene = load(detail_path)
                var details := mapped.instantiate()
                details.name = "MappedDetails"
                add_child(details)
                var finish: Shader = load("res://shaders/mapped_details.gdshader")
                var surfaces := ["road", "trail", "wall", "roof"]
                for item in details.find_children("*", "MeshInstance3D", true, false):
                    var part := item as MeshInstance3D
                    for surface in part.mesh.get_surface_count():
                        var original := part.get_active_material(surface) as StandardMaterial3D
                        if original:
                            var kind := surfaces.find(original.resource_name.trim_prefix("OSM ").get_slice(" ", 0))
                            if kind >= 0:
                                var coat := ShaderMaterial.new()
                                coat.shader = finish
                                coat.set_shader_parameter("kind", kind)
                                var shade: float = [0.42, 0.68, 0.9, 0.55][kind]
                                coat.set_shader_parameter("base_color", original.albedo_color * shade)
                                coat.set_shader_parameter("surface_tex", load("res://textures/%s.png" % surfaces[kind]))
                                part.set_surface_override_material(surface, coat)
    else:
        var ground := MeshInstance3D.new()
        var plane := PlaneMesh.new()
        plane.size = Vector2(11000, 11000)
        ground.mesh = plane
        ground.material_override = _material(Color("426b65"), 0.9)
        ground.position.y = 20
        add_child(ground)
    var water := MeshInstance3D.new()
    water.name = "CoastalWater"
    var sea := PlaneMesh.new()
    sea.size = Vector2(60000, 60000)
    water.mesh = sea
    var sea_mat := ShaderMaterial.new()
    sea_mat.shader = load("res://shaders/water.gdshader")
    water.material_override = sea_mat
    water.position.y = 2 # Above the Aleph DEM's sea-level shelf, below the visible coast.
    add_child(water)
    _make_big_sur_runways()
    if has_node("AlephTerrain"):
        var t_mesh := get_node("AlephTerrain").get_child(0) as MeshInstance3D
        if t_mesh and t_mesh.find_children("*", "StaticBody3D", false, false).is_empty():
            t_mesh.create_trimesh_collision()

func _make_big_sur_runways() -> void:
    # Two opposing offshore naval aircraft carriers on opposite sides of Big Sur for team play
    var group := Node3D.new()
    group.name = "BigSurRunways"
    add_child(group)
    var specs := [
        {"name": "Team1Runway", "team": 1, "pos": Vector3(-1600.0, 14.75, 2500.0), "rot_y": 0.0},
        {"name": "Team2Runway", "team": 2, "pos": Vector3(-1600.0, 14.75, -2500.0), "rot_y": PI},
    ]
    for sp in specs:
        var rroot := Node3D.new()
        rroot.name = sp.name
        rroot.position = sp.pos
        rroot.rotation.y = float(sp.rot_y)
        group.add_child(rroot)
        CombatPropsBuilder.build_big_sur_carrier(rroot, int(sp.team))
    group.set_meta("team_runways", [
        {"team": 1, "name": "SOUTH COASTAL AIRFIELD", "center": Vector3(-1600.0, 16.0, 2500.0), "heading": 0.0, "width": 56.0, "length": 680.0},
        {"team": 2, "name": "NORTH COASTAL AIRFIELD", "center": Vector3(-1600.0, 16.0, -2500.0), "heading": PI, "width": 56.0, "length": 680.0},
    ])

    # Static 3D Ground & Offshore Naval Targets for Big Sur (grounded cleanly at y=2.0 ocean / sea platforms!)
    var pm := preload("res://procedural_maps.gd")
    var bs_targets: Array = []
    var bs_specs := [
        {"id": "t1_sam_bigsur", "kind": "sam_site", "team": 1, "pos": Vector3(-1730.0, 5.5, 2560.0), "rot": 0.15, "plinth": true},
        {"id": "t1_fuel_bigsur", "kind": "fuel_depot", "team": 1, "pos": Vector3(-1745.0, 5.5, 2320.0), "rot": 0.0, "plinth": true},
        {"id": "t1_frigate_bigsur_1", "kind": "naval_frigate", "team": 1, "pos": Vector3(-2150.0, 2.0, 2100.0), "rot": 0.25, "plinth": false},
        {"id": "t1_frigate_bigsur_2", "kind": "naval_frigate", "team": 1, "pos": Vector3(-1980.0, 2.0, 1450.0), "rot": -0.15, "plinth": false},
        {"id": "t2_sam_bigsur", "kind": "sam_site", "team": 2, "pos": Vector3(-1730.0, 5.5, -2560.0), "rot": PI + 0.15, "plinth": true},
        {"id": "t2_bunker_bigsur", "kind": "command_bunker", "team": 2, "pos": Vector3(-1745.0, 5.5, -2320.0), "rot": PI, "plinth": true},
        {"id": "t2_frigate_bigsur_1", "kind": "naval_frigate", "team": 2, "pos": Vector3(-2150.0, 2.0, -2100.0), "rot": PI + 0.25, "plinth": false},
        {"id": "t2_frigate_bigsur_2", "kind": "naval_frigate", "team": 2, "pos": Vector3(-1980.0, 2.0, -1450.0), "rot": PI - 0.15, "plinth": false},
    ]
    for sp in bs_specs:
        bs_targets.append(pm._add_ground_target(group, str(sp.kind), sp.pos, float(sp.rot), int(sp.team), str(sp.id), bool(sp.plinth)))
    group.set_meta("ground_targets", bs_targets)

func _ensure_smoke_puff_assets() -> void:
    if _smoke_puff_mesh == null:
        _smoke_puff_mesh = SphereMesh.new()
        _smoke_puff_mesh.radius = 1.0
        _smoke_puff_mesh.height = 2.0
        _smoke_puff_mesh.radial_segments = 8
        _smoke_puff_mesh.rings = 5
    if _smoke_puff_mat_dark == null:
        _smoke_puff_mat_dark = StandardMaterial3D.new()
        _smoke_puff_mat_dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _smoke_puff_mat_dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        _smoke_puff_mat_dark.albedo_color = Color(0.10, 0.10, 0.11, 0.72)
    if _smoke_puff_mat_flak == null:
        _smoke_puff_mat_flak = StandardMaterial3D.new()
        _smoke_puff_mat_flak.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _smoke_puff_mat_flak.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        _smoke_puff_mat_flak.albedo_color = Color(1.0, 0.56, 0.16, 0.92)
        _smoke_puff_mat_flak.emission_enabled = true
        _smoke_puff_mat_flak.emission = Color(1.0, 0.50, 0.12)
        _smoke_puff_mat_flak.emission_energy_multiplier = 2.4

func _spawn_damage_smoke_puff(world_pos: Vector3, critical_fire: bool = false) -> void:
    if is_dedicated or _dmg_smoke_puffs.size() >= 72:
        return
    _ensure_smoke_puff_assets()
    var mi := MeshInstance3D.new()
    mi.mesh = _smoke_puff_mesh
    var mat: StandardMaterial3D = _smoke_puff_mat_dark.duplicate()
    var is_fire: bool = critical_fire and randf() < 0.50
    var start_sc: float = 0.42
    var end_sc: float = 1.95
    var puff_life: float = 1.15
    if is_fire:
        mat.albedo_color = Color(1.0, 0.52, 0.10, 0.74)
        mat.emission_enabled = true
        mat.emission = Color(1.0, 0.44, 0.06)
        mat.emission_energy_multiplier = 2.4
        start_sc = 0.34
        end_sc = 0.92
        puff_life = 0.38
    else:
        mat.albedo_color = Color(0.11, 0.11, 0.13, 0.56)
    mi.material_override = mat
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mi.position = world_pos + Vector3(randf_range(-0.22, 0.22), randf_range(-0.22, 0.22), randf_range(-0.22, 0.22))
    mi.scale = Vector3(start_sc, start_sc, start_sc)
    add_child(mi)
    _dmg_smoke_puffs.append({
        "node": mi, "mat": mat, "age": 0.0, "life": puff_life,
        "start_sc": start_sc, "end_sc": end_sc,
        "vel": Vector3(randf_range(-1.2, 1.2), randf_range(0.8, 2.2), randf_range(-1.2, 1.2)),
        "base_col": mat.albedo_color,
    })

func _spawn_sheared_part_debris(world_pos: Vector3, basis: Basis, size: Vector3, base_vel: Vector3, custom_node: Node3D = null) -> void:
    if is_dedicated or _sheared_debris.size() >= 18:
        if is_instance_valid(custom_node):
            custom_node.queue_free()
        return
    var deb_node: Node3D = custom_node
    if deb_node == null:
        var mi := MeshInstance3D.new()
        var bm := BoxMesh.new()
        bm.size = size
        mi.mesh = bm
        var mat := StandardMaterial3D.new()
        mat.albedo_color = Color(0.24, 0.26, 0.29)
        mat.metallic = 0.55
        mat.roughness = 0.62
        mat.emission_enabled = true
        mat.emission = Color(0.95, 0.34, 0.06)
        mat.emission_energy_multiplier = 0.75
        mi.material_override = mat
        deb_node = mi
    deb_node.global_transform = Transform3D(basis, world_pos)
    add_child(deb_node)
    # Initial burst of sparks/fire smoke where the part tore off
    for _k in 3:
        _spawn_damage_smoke_puff(world_pos, true)
    var kick := Vector3(randf_range(-10.0, 10.0), randf_range(3.0, 9.0), randf_range(-10.0, 10.0))
    _sheared_debris.append({
        "node": deb_node,
        "vel": base_vel * 0.78 + kick,
        "ang_vel": Vector3(randf_range(-7.5, 7.5), randf_range(-6.0, 6.0), randf_range(-8.5, 8.5)),
        "age": 0.0,
        "life": 4.5,
        "smoke_acc": 0.0,
    })

func _spawn_white_mist_puff(world_pos: Vector3, start_sc: float = 0.45, end_sc: float = 1.85, puff_life: float = 0.65, base_vel: Vector3 = Vector3.ZERO) -> void:
    if is_dedicated or _dmg_smoke_puffs.size() >= 84:
        return
    _ensure_smoke_puff_assets()
    var mi := MeshInstance3D.new()
    mi.mesh = _smoke_puff_mesh
    var mat := StandardMaterial3D.new()
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color = Color(0.95, 0.98, 1.0, 0.32)
    mi.material_override = mat
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mi.position = world_pos + Vector3(randf_range(-0.55, 0.55), randf_range(-0.08, 0.20), randf_range(-0.55, 0.55))
    mi.scale = Vector3(start_sc, start_sc * 0.65, start_sc)
    add_child(mi)
    _dmg_smoke_puffs.append({
        "node": mi, "mat": mat, "age": 0.0, "life": puff_life,
        "start_sc": start_sc, "end_sc": end_sc,
        "vel": base_vel + Vector3(randf_range(-2.6, 2.6), randf_range(0.6, 1.8), randf_range(-2.6, 2.6)),
        "base_col": mat.albedo_color,
    })

func _spawn_aaa_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
    if is_dedicated or _aaa_tracers.size() >= 36:
        return
    var diff: Vector3 = to_pos - from_pos
    var dist: float = diff.length()
    if dist < 8.0:
        return
    var dir: Vector3 = diff / dist
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(0.28, 0.28, 22.0)
    mi.mesh = bm
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color = Color(1.0, 0.72, 0.22)
    mat.emission_enabled = true
    mat.emission = Color(1.0, 0.56, 0.12)
    mat.emission_energy_multiplier = 4.5
    mi.material_override = mat
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mi.position = from_pos + dir * 12.0
    add_child(mi)
    var up_r := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
    mi.look_at(from_pos + dir * 60.0, up_r)
    var spd: float = 540.0
    _aaa_tracers.append({
        "node": mi, "vel": dir * spd, "age": 0.0, "life": minf(dist / spd, 1.25),
    })

func _rebuild_cliff_waterfalls() -> void:
    if is_instance_valid(_waterfalls_root):
        _waterfalls_root.queue_free()
        _waterfalls_root = null
    # Only spawn waterfalls when anchored directly onto real steep cliff rock faces (never floating in air!)
    if is_dedicated or active_map_id != "alpine_canyon":
        return
    var wf_shader: Shader = load("res://shaders/waterfall.gdshader") if ResourceLoader.exists("res://shaders/waterfall.gdshader") else null
    if wf_shader == null:
        return
    var space := get_world_3d().direct_space_state
    if space == null:
        return
    _waterfalls_root = Node3D.new()
    _waterfalls_root.name = "CliffWaterfalls"
    add_child(_waterfalls_root)
    var wf_mat := ShaderMaterial.new()
    wf_mat.shader = wf_shader
    var sea_y: float = _current_sea_level()
    # Raycast horizontally from actual meandering canyon river centerline outward to find steep cliff walls
    var spawned := 0
    for z_probe in [-1150.0, -750.0, -320.0, 180.0, 620.0, 1050.0]:
        var river_x: float = sin(z_probe * 0.00125) * 440.0 + cos(z_probe * 0.00065) * 210.0
        for side_x in [-1.0, 1.0]:
            var hit_top: Dictionary = {}
            for probe_h in [145.0, 105.0]:
                var p_from := Vector3(river_x, sea_y + probe_h, z_probe)
                var p_to := Vector3(river_x + side_x * 950.0, sea_y + probe_h, z_probe)
                var q := PhysicsRayQueryParameters3D.create(p_from, p_to)
                q.collision_mask = 1
                var cand := space.intersect_ray(q)
                if not cand.is_empty() and float(cand.normal.y) <= 0.86:
                    hit_top = cand
                    break
            if hit_top.is_empty():
                continue
            var n: Vector3 = hit_top.normal
            var hp: Vector3 = hit_top.position
            var horiz_n := Vector3(n.x, 0.0, n.z)
            if horiz_n.length_squared() < 0.01:
                continue
            horiz_n = horiz_n.normalized()
            # Find the foot of the same canyon wall near river level so the waterfall hugs the sloped cliff!
            var q_foot := PhysicsRayQueryParameters3D.create(Vector3(river_x, sea_y + 4.0, z_probe), Vector3(river_x + side_x * 950.0, sea_y + 4.0, z_probe))
            q_foot.collision_mask = 1
            var hit_foot := space.intersect_ray(q_foot)
            var bot_p: Vector3 = (hit_foot.position as Vector3) + horiz_n * 3.5 if not hit_foot.is_empty() else Vector3(hp.x, sea_y + 2.0, hp.z) + horiz_n * 3.5
            var top_p: Vector3 = hp + n * 4.5
            var span_v: Vector3 = top_p - bot_p
            var wf_len: float = span_v.length()
            if wf_len < 38.0 or wf_len > 360.0 or (top_p.y - bot_p.y) < 35.0:
                continue
            var center_p: Vector3 = (top_p + bot_p) * 0.5
            # Guarantee grounding audit passes (solid rock/ground directly below center_p)
            var q_gnd := PhysicsRayQueryParameters3D.create(center_p + Vector3(0.0, 120.0, 0.0), center_p + Vector3(0.0, -180.0, 0.0))
            q_gnd.collision_mask = 1
            if space.intersect_ray(q_gnd).is_empty():
                continue
            var mi := MeshInstance3D.new()
            var qm := QuadMesh.new()
            qm.size = Vector2(28.0, wf_len)
            mi.mesh = qm
            mi.material_override = wf_mat
            mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            mi.position = center_p
            var up_dir: Vector3 = span_v.normalized()
            var right_dir: Vector3 = up_dir.cross(horiz_n)
            if right_dir.length_squared() < 0.001:
                continue
            right_dir = right_dir.normalized()
            var face_n: Vector3 = right_dir.cross(up_dir).normalized()
            mi.basis = Basis(right_dir, up_dir, face_n)
            _waterfalls_root.add_child(mi)
            spawned += 1
    if spawned == 0 and get_tree() != null and not get_tree().physics_frame.is_connected(_rebuild_cliff_waterfalls):
        get_tree().physics_frame.connect(_rebuild_cliff_waterfalls, CONNECT_ONE_SHOT)

func _spawn_aaa_flak_puff(world_pos: Vector3) -> void:
    if is_dedicated or _aaa_flak_puffs.size() >= 40:
        return
    _ensure_smoke_puff_assets()
    var mi := MeshInstance3D.new()
    mi.mesh = _smoke_puff_mesh
    var mat: StandardMaterial3D = _smoke_puff_mat_flak.duplicate()
    mi.material_override = mat
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mi.position = world_pos
    mi.scale = Vector3(3.2, 3.2, 3.2)
    add_child(mi)
    _aaa_flak_puffs.append({"node": mi, "mat": mat, "age": 0.0, "life": 1.4})

func _update_damage_and_flak_puffs(delta: float) -> void:
    var i := _dmg_smoke_puffs.size() - 1
    while i >= 0:
        var p: Dictionary = _dmg_smoke_puffs[i]
        p.age += delta
        var n: MeshInstance3D = p.node
        if p.age >= p.life or not is_instance_valid(n):
            if is_instance_valid(n):
                n.queue_free()
            _dmg_smoke_puffs.remove_at(i)
        else:
            var t: float = p.age / p.life
            n.position += p.vel * delta
            var sc: float = lerpf(float(p.get("start_sc", 0.42)), float(p.get("end_sc", 1.95)), t)
            n.scale = Vector3(sc, sc, sc)
            var mat: StandardMaterial3D = p.mat
            var bc: Color = p.base_col
            mat.albedo_color = Color(bc.r, bc.g, bc.b, bc.a * pow(1.0 - t, 1.25))
        i -= 1
    var j := _aaa_flak_puffs.size() - 1
    while j >= 0:
        var f: Dictionary = _aaa_flak_puffs[j]
        f.age += delta
        var fn: MeshInstance3D = f.node
        if f.age >= f.life or not is_instance_valid(fn):
            if is_instance_valid(fn):
                fn.queue_free()
            _aaa_flak_puffs.remove_at(j)
        else:
            var t: float = f.age / f.life
            var sc: float = lerpf(3.2, 11.5, pow(t, 0.5))
            fn.scale = Vector3(sc, sc, sc)
            var mat: StandardMaterial3D = f.mat
            # Flash bright amber then turn into dark black flak cloud
            var col: Color = Color(1.0, 0.56, 0.16, 0.92).lerp(Color(0.08, 0.08, 0.09, 0.72), clampf(t * 3.5, 0.0, 1.0))
            col.a *= (1.0 - t)
            mat.albedo_color = col
            mat.emission_energy_multiplier = maxf(0.0, 2.4 * (1.0 - t * 4.0))
        j -= 1
    var k := _sheared_debris.size() - 1
    while k >= 0:
        var d: Dictionary = _sheared_debris[k]
        d.age += delta
        var dn: Node3D = d.node
        if d.age >= d.life or not is_instance_valid(dn):
            if is_instance_valid(dn):
                dn.queue_free()
            _sheared_debris.remove_at(k)
        else:
            var vel: Vector3 = d.vel
            vel += Vector3.DOWN * (14.5 * delta)
            vel *= maxf(0.0, 1.0 - 0.35 * delta)
            d.vel = vel
            dn.global_position += vel * delta
            var av: Vector3 = d.ang_vel
            dn.rotate_x(av.x * delta)
            dn.rotate_y(av.y * delta)
            dn.rotate_z(av.z * delta)
            d.smoke_acc = float(d.smoke_acc) + delta
            if float(d.smoke_acc) >= 0.14:
                d.smoke_acc = 0.0
                _spawn_damage_smoke_puff(dn.global_position, d.age < 1.4)
        k -= 1
    var m := _aaa_tracers.size() - 1
    while m >= 0:
        var tr: Dictionary = _aaa_tracers[m]
        tr.age += delta
        var tn: MeshInstance3D = tr.node
        if tr.age >= tr.life or not is_instance_valid(tn):
            if is_instance_valid(tn):
                tn.queue_free()
            _aaa_tracers.remove_at(m)
        else:
            tn.position += Vector3(tr.vel) * delta
        m -= 1

func _ground_structure_y(world_pos: Vector3) -> float:
    var sea_y: float = _current_sea_level()
    # Direct exact heightmap lookup on procedural maps (works immediately on frame 0 before physics step!)
    var cw := get_node_or_null("CityWorld/Terrain")
    if cw != null and cw.has_meta("heightmap_info"):
        var hm: Dictionary = cw.get_meta("heightmap_info")
        var h: float = TreePrototypes._sample_hm(hm["heights"], int(hm["grid"]), float(hm["world_w"]), float(hm["world_h"]), world_pos.x, world_pos.z)
        if h > sea_y + 0.5:
            return h
        return sea_y + 1.8
    var space := get_world_3d().direct_space_state if get_world_3d() else null
    if space != null:
        var q := PhysicsRayQueryParameters3D.create(
            Vector3(world_pos.x, maxf(world_pos.y + 120.0, sea_y + 250.0), world_pos.z),
            Vector3(world_pos.x, sea_y - 20.0, world_pos.z)
        )
        q.collision_mask = 1
        var hit := space.intersect_ray(q)
        if not hit.is_empty() and float(hit.position.y) > sea_y + 0.5:
            return float(hit.position.y)
    # Over open water (Big Sur / Archipelago offshore): seat cleanly on a grounded floating sea platform!
    return sea_y + 1.8

func _add_defense_hitbox(parent: Node3D, box_size: Vector3, center_y: float) -> void:
    var sb := StaticBody3D.new()
    sb.collision_layer = 1
    sb.collision_mask = 0
    sb.position = Vector3(0.0, center_y, 0.0)
    var cs := CollisionShape3D.new()
    var bs := BoxShape3D.new()
    bs.size = box_size
    cs.shape = bs
    sb.add_child(cs)
    parent.add_child(sb)

func _rebuild_airfield_aaa_turrets() -> void:
    _airfield_aaa_turrets.clear()
    if is_instance_valid(_airfield_aaa_root):
        _airfield_aaa_root.queue_free()
        _airfield_aaa_root = null
    var rws := get_team_runways()
    if rws.is_empty():
        return
    _airfield_aaa_root = Node3D.new()
    _airfield_aaa_root.name = "AirfieldAAATurrets"
    add_child(_airfield_aaa_root)

    var is_sea := (active_map_id == "big_sur")
    var idx := 0
    for rw in rws:
        var team_id: int = int(rw.get("team", 1))
        var center: Vector3 = rw.get("center", Vector3.ZERO)
        var heading: float = float(rw.get("heading", 0.0))
        var half_w: float = float(rw.get("width", 44.0)) * 0.5 + 34.0
        var rw_b := Basis(Vector3.UP, heading)
        var offsets := [
            rw_b * Vector3(-half_w, 0.0, -140.0),
            rw_b * Vector3(half_w, 0.0, 140.0),
        ]
        for off in offsets:
            var raw_pos: Vector3 = center + off
            raw_pos.y = _ground_structure_y(raw_pos)
            var t_root := Node3D.new()
            t_root.position = raw_pos
            _airfield_aaa_root.add_child(t_root)
            # Hitbox always exists (including on dedicated servers); top (y=6.4) stays below AAA LOS probe (y=8.3)
            _add_defense_hitbox(t_root, Vector3(9.5, 6.4, 9.5), 3.2)
            var yaw_node: Node3D = null
            var pitch_node: Node3D = null
            var radar_node: Node3D = null
            if not is_dedicated:
                var parts: Dictionary = CombatPropsBuilder.build_aaa_turret(t_root, is_sea)
                yaw_node = parts.yaw_node
                pitch_node = parts.pitch_node
                radar_node = parts.radar_node
            _airfield_aaa_turrets.append({
                "idx": idx,
                "team": team_id,
                "pos": raw_pos + Vector3(0.0, 5.8, 0.0),
                "root_node": t_root,
                "yaw_node": yaw_node,
                "pitch_node": pitch_node,
                "radar_node": radar_node,
                "fire_cd": randf_range(0.35, 1.05),
                "hp": 45.0,
                "max_hp": 45.0,
                "destroyed": false,
                "name": "Base AAA",
            })
            idx += 1

func _notify_aaa_fire(target_id: int, flak_pt: Vector3, was_hit: bool) -> void:
    if target_id <= 0:
        return
    var prox: float = 1.0 if was_hit else 0.78
    if (target_id == local_id or (_is_local_wso() and target_id == local_wso_of)) and local_id > 0:
        if flight_audio and not leaving:
            flight_audio.play_bullet_whiz(flak_pt, true, prox)
            flight_audio.play_aaa_warning(was_hit)
            if was_hit:
                flight_audio.play_incoming_hit(true)
        if combat_hud:
            combat_hud.trigger_aaa_warning(was_hit)
    elif _is_remote_human(target_id):
        _rpc_notify_aaa_fire.rpc_id(target_id, flak_pt, was_hit)
    # Also notify any remote WSO riding in target_id's aircraft
    if combat_manager:
        for wid in combat_manager.wso_states:
            var ws: Dictionary = combat_manager.wso_states[wid]
            if int(ws.get("pilot_id", 0)) == target_id and int(wid) != local_id and _is_remote_human(int(wid)):
                _rpc_notify_aaa_fire.rpc_id(int(wid), flak_pt, was_hit)

@rpc("authority", "call_remote", "unreliable")
func _rpc_notify_aaa_fire(flak_pt: Vector3, was_hit: bool) -> void:
    if leaving or local_id <= 0:
        return
    if flight_audio:
        flight_audio.play_bullet_whiz(flak_pt, true, 1.0 if was_hit else 0.78)
        flight_audio.play_aaa_warning(was_hit)
        if was_hit:
            flight_audio.play_incoming_hit(true)
    if combat_hud:
        combat_hud.trigger_aaa_warning(was_hit)

func _compute_aaa_hit_chance(t_pos: Vector3, target_pos: Vector3, target_vel: Vector3) -> float:
    var speed: float = target_vel.length()
    var rel: Vector3 = target_pos - t_pos
    var dist: float = maxf(40.0, rel.length())
    var rel_dir: Vector3 = rel / dist
    # Lateral crossing velocity makes flak much harder to lead accurately
    var radial_speed: float = target_vel.dot(rel_dir)
    var tang_speed: float = (target_vel - rel_dir * radial_speed).length()
    var ang_rate: float = tang_speed / dist
    var speed_factor: float = clampf((speed - 65.0) / 140.0, 0.0, 1.0)
    var evade_factor: float = clampf(ang_rate / 0.35, 0.0, 1.0)
    var dist_factor: float = clampf(dist / 820.0, 0.0, 1.0)
    return clampf(0.56 - speed_factor * 0.24 - evade_factor * 0.22 - dist_factor * 0.08, 0.10, 0.56)

func _update_airfield_aaa_turrets(delta: float) -> void:
    if _airfield_aaa_turrets.is_empty():
        return
    var active_match: bool = (session_phase == SessionPhase.IN_MATCH and _is_tdm_mode())
    var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if get_world_3d() else null
    var is_srv: bool = multiplayer.is_server()
    var target_pool: Dictionary = players if (is_srv and not players.is_empty()) else visuals
    for tur in _airfield_aaa_turrets:
        if bool(tur.get("destroyed", false)):
            continue
        var rnode: Node3D = tur.get("radar_node")
        if is_instance_valid(rnode):
            rnode.rotation.y += delta * 2.8
        if not active_match:
            continue
        var t_team: int = int(tur.team)
        var t_pos: Vector3 = tur.pos
        var best_id: int = 0
        var best_pos := Vector3.ZERO
        var best_vel := Vector3.ZERO
        var best_d: float = 820.0
        for vid in target_pool:
            var v: Dictionary = target_pool[vid]
            if bool(v.get("destroyed", false)):
                continue
            var v_team: int = int(v.get("team", 0))
            if v_team == 0 or v_team == t_team:
                continue
            var vn: Node3D = v.get("node")
            if not is_instance_valid(vn):
                continue
            var vp: Vector3 = vn.global_position
            var d: float = t_pos.distance_to(vp)
            if d >= best_d:
                continue
            # Terrain line-of-sight check: AAA cannot shoot through mountains/cliffs
            if not _has_terrain_los(t_pos + Vector3.UP * 2.5, vp, space):
                continue
            best_d = d
            best_id = int(vid)
            best_pos = vp
            best_vel = Vector3(v.get("velocity", v.get("target_velocity", Vector3.ZERO)))
        if best_id > 0:
            # Immediate targeting warning the moment an enemy AAA turret locks onto a player
            if is_srv and int(tur.get("_last_target_id", 0)) != best_id:
                tur["_last_target_id"] = best_id
                _notify_aaa_fire(best_id, best_pos, false)
            var dir: Vector3 = (best_pos - t_pos).normalized()
            var want_yaw: float = atan2(-dir.x, -dir.z)
            var want_pitch: float = clampf(asin(clampf(dir.y, -0.2, 0.95)), 0.05, 1.35)
            var ynode: Node3D = tur.get("yaw_node")
            var pnode: Node3D = tur.get("pitch_node")
            if is_instance_valid(ynode):
                ynode.rotation.y = lerp_angle(ynode.rotation.y, want_yaw, clampf(delta * 5.0, 0.0, 1.0))
            if is_instance_valid(pnode):
                pnode.rotation.x = lerpf(pnode.rotation.x, want_pitch, clampf(delta * 5.0, 0.0, 1.0))
            tur.fire_cd = float(tur.fire_cd) - delta
            if tur.fire_cd <= 0.0:
                tur.fire_cd = randf_range(0.70, 1.15)
                var hit_chance: float = _compute_aaa_hit_chance(t_pos, best_pos, best_vel)
                var flak_hit: bool = randf() < hit_chance
                var spread: float = 5.5 if flak_hit else 24.0
                var flak_pt: Vector3 = best_pos + Vector3(randf_range(-spread, spread), randf_range(-spread * 0.65, spread * 0.75), randf_range(-spread, spread))
                _spawn_aaa_tracer(t_pos, flak_pt)
                _spawn_aaa_flak_puff(flak_pt)
                if is_srv:
                    _notify_aaa_fire(best_id, flak_pt, flak_hit)
                    if flak_hit and combat_manager and players.has(best_id):
                        var flak_comp: int = combat_manager._nearest_component_world(best_id, players[best_id], flak_pt) if _is_realism_mode() else -1
                        var dmg_res: Dictionary = combat_manager.apply_damage(best_id, 4.0, players, 0, flak_comp)
                        if bool(dmg_res.get("killed", false)):
                            _crash_explosion(best_pos, 1.0)
                            if _is_net_peer():
                                _crash_explosion.rpc(best_pos, 1.0)
                            _record_kill_feed(0, best_id, "Base AAA", [])
        else:
            tur["_last_target_id"] = 0

func get_enemy_base_defenses(my_team: int, viewer_pos: Vector3 = Vector3.INF) -> Array:
    var out: Array = []
    if my_team <= 0:
        return out
    var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if (viewer_pos.is_finite() and get_world_3d() != null) else null
    for tur in _airfield_aaa_turrets:
        if not str(tur.get("ad_obj_id", "")).is_empty():
            continue
        if int(tur.get("team", 0)) != my_team and not bool(tur.get("destroyed", false)):
            var los_ok: bool = _has_terrain_los(viewer_pos, Vector3(tur.pos) + Vector3.UP * 3.0, space) if space != null else true
            out.append({
                "kind": "aaa",
                "pos": tur.pos,
                "hp": float(tur.get("hp", 45.0)),
                "max_hp": float(tur.get("max_hp", 45.0)),
                "destroyed": false,
                "los": los_ok,
            })
    for bat in _sam_batteries:
        if not str(bat.get("ad_obj_id", "")).is_empty():
            continue
        if int(bat.get("team", 0)) != my_team and not bool(bat.get("destroyed", false)):
            var los_sam: bool = _has_terrain_los(viewer_pos, Vector3(bat.pos) + Vector3.UP * 3.5, space) if space != null else true
            out.append({
                "kind": "sam",
                "pos": bat.pos,
                "hp": float(bat.get("hp", 65.0)),
                "max_hp": float(bat.get("max_hp", 65.0)),
                "destroyed": false,
                "los": los_sam,
            })
    return out

func _apply_base_defense_destroyed_visual(kind: String, idx: int) -> void:
    var arr: Array = _airfield_aaa_turrets if kind == "aaa" else _sam_batteries
    if idx < 0 or idx >= arr.size():
        return
    var d: Dictionary = arr[idx]
    var root: Node3D = d.get("root_node")
    if is_instance_valid(root):
        var char_mat := StandardMaterial3D.new()
        char_mat.albedo_color = Color(0.11, 0.10, 0.10)
        char_mat.roughness = 0.96
        char_mat.metallic = 0.12
        for ch in root.find_children("*", "MeshInstance3D", true, false):
            (ch as MeshInstance3D).material_override = char_mat
    if kind == "aaa":
        var rnode: Node3D = d.get("radar_node")
        if is_instance_valid(rnode):
            rnode.visible = false
        var pnode: Node3D = d.get("pitch_node")
        if is_instance_valid(pnode):
            pnode.rotation_degrees.x = -28.0
            pnode.rotation_degrees.z = 16.0
    else:
        var rnode2: Node3D = d.get("rack_node")
        if is_instance_valid(rnode2):
            rnode2.rotation_degrees.x = -18.0
            rnode2.rotation_degrees.z = 22.0
        for rail in d.get("rails", []):
            if is_instance_valid(rail):
                rail.visible = false

@rpc("authority", "call_remote", "reliable")
func _rpc_base_defense_state(kind: String, idx: int, new_hp: float, is_destroyed: bool) -> void:
    var arr: Array = _airfield_aaa_turrets if kind == "aaa" else _sam_batteries
    if idx < 0 or idx >= arr.size():
        return
    var d: Dictionary = arr[idx]
    var was_destroyed: bool = bool(d.get("destroyed", false))
    d["hp"] = maxf(0.0, new_hp)
    d["destroyed"] = is_destroyed
    if is_destroyed and not was_destroyed:
        _apply_base_defense_destroyed_visual(kind, idx)
        _crash_explosion(d.pos, 1.35)

func _damage_base_defenses_in_radius(impact_pos: Vector3, inner_r: float, outer_r: float, raw_damage: float, attacker_id: int, weapon_name: String) -> bool:
    if not _is_tdm_mode() or winner_id > 0:
        return false
    var attacker_team: int = 0
    if attacker_id > 0:
        if players.has(attacker_id):
            attacker_team = int(players[attacker_id].get("team", 0))
        elif combat_manager and combat_manager.wso_states.has(attacker_id):
            var ws_att: Dictionary = combat_manager.wso_states[attacker_id]
            attacker_team = int(ws_att.get("team", 0))
            if attacker_team <= 0:
                var hp_id: int = int(ws_att.get("pilot_id", 0))
                if players.has(hp_id):
                    attacker_team = int(players[hp_id].get("team", 0))
    var any_hit := false
    var is_enet_srv: bool = multiplayer.is_server() and (_is_net_peer())
    var groups := [
        {"kind": "aaa", "arr": _airfield_aaa_turrets, "pad": 5.5, "victim_id": -1, "label": "AAA DESTROYED", "pts": 75},
        {"kind": "sam", "arr": _sam_batteries, "pad": 7.5, "victim_id": -2, "label": "SAM DESTROYED", "pts": 125},
    ]
    for grp in groups:
        var kind: String = grp.kind
        var arr: Array = grp.arr
        var pad: float = float(grp.pad)
        for idx in range(arr.size()):
            var d: Dictionary = arr[idx]
            if bool(d.get("destroyed", false)) or not str(d.get("ad_obj_id", "")).is_empty():
                continue
            if attacker_team > 0 and int(d.get("team", 0)) == attacker_team:
                continue
            var dist: float = impact_pos.distance_to(d.pos)
            var eff_outer: float = outer_r + pad
            if dist > eff_outer:
                continue
            var eff_inner: float = inner_r + pad
            var falloff: float = 1.0 if dist <= eff_inner else clampf(1.0 - (dist - eff_inner) / maxf(1.0, eff_outer - eff_inner), 0.15, 1.0)
            var dmg: float = raw_damage * falloff
            var new_hp: float = maxf(0.0, float(d.get("hp", 45.0)) - dmg)
            var killed: bool = new_hp <= 0.0
            d["hp"] = new_hp
            any_hit = true
            if attacker_id > 0:
                _notify_hit_confirm(attacker_id, weapon_name != "Guns", killed)
            if killed:
                d["destroyed"] = true
                _apply_base_defense_destroyed_visual(kind, idx)
                _crash_explosion(d.pos, 1.35)
                if is_enet_srv:
                    _rpc_base_defense_state.rpc(kind, idx, 0.0, true)
                _record_kill_feed(attacker_id, int(grp.victim_id), weapon_name, [])
                if attacker_id > 0 and players.has(attacker_id):
                    players[attacker_id]["ground_score"] = int(players[attacker_id].get("ground_score", 0)) + int(grp.pts)
                elif attacker_id > 0 and combat_manager and combat_manager.wso_states.has(attacker_id):
                    combat_manager.wso_states[attacker_id]["score"] = int(combat_manager.wso_states[attacker_id].get("score", 0)) + int(grp.pts)
                if _is_realism_mode() and kind == "sam" and int(d.get("team", 0)) > 0:
                    _bleed_realism_tickets(int(d.get("team", 0)), 1, "SAM BATTERY DESTROYED (-1 TICKET)")
                if attacker_id == local_id and combat_hud:
                    combat_hud.push_score_popup("+%d %s" % [int(grp.pts), grp.label], Color("ffae42"), 2.2)
            elif is_enet_srv:
                _rpc_base_defense_state.rpc(kind, idx, new_hp, false)
    return any_hit

const TANKER_MAX_HP := 260.0
const TANKER_RESPAWN_SECONDS := 45.0

func _rebuild_awacs_tankers() -> void:
    _awacs_tankers.clear()
    if is_instance_valid(_awacs_root):
        _awacs_root.queue_free()
        _awacs_root = null
    var rws := get_team_runways()
    var tanker_specs: Array = []
    for rw in rws:
        tanker_specs.append({"team": int(rw.get("team", 1)), "center": rw.get("center", Vector3.ZERO), "radius": 820.0})
    if tanker_specs.is_empty():
        tanker_specs.append({"team": 0, "center": Vector3(0.0, _current_sea_level() + 60.0, 0.0), "radius": 920.0})
    _awacs_root = Node3D.new()
    _awacs_root.name = "AWACSTankers"
    add_child(_awacs_root)

    for rw in tanker_specs:
        var team_id: int = int(rw.get("team", 0))
        var c: Vector3 = rw.get("center", Vector3.ZERO)
        var orb_rad: float = float(rw.get("radius", 820.0))
        var orbit_center := Vector3(c.x, maxf(c.y + 390.0, _current_sea_level() + 420.0), c.z)
        var plane_root := Node3D.new()
        plane_root.name = "AWACS_Team%d" % team_id
        _awacs_root.add_child(plane_root)

        var dome_node: Node3D = null
        var drogue: Node3D = null
        if not is_dedicated:
            dome_node = CombatPropsBuilder.build_awacs_tanker_airframe(plane_root)
            # Properly anchored curved refueling hose from tail pod -> realistic slatted drogue basket
            ServiceAssets.build_curved_hose(plane_root, Vector3(0.0, -1.4, 17.5), Vector3(0.0, -4.8, 33.5), 1.35)
            drogue = ServiceAssets.build_realistic_drogue(plane_root)
            drogue.position = Vector3(0.0, -4.8, 33.5)
        else:
            drogue = Node3D.new()
            drogue.name = "DrogueAnchor"
            drogue.position = Vector3(0.0, -4.8, 33.5)
            plane_root.add_child(drogue)

        _awacs_tankers.append({
            "team": team_id,
            "node": plane_root,
            "dome": dome_node,
            "drogue": drogue,
            "center": orbit_center,
            "radius": orb_rad,
            "base_angle": 0.0 if team_id == 1 else PI,
            "angle": 0.0 if team_id == 1 else PI,
            "speed": 68.0,
            "hp": TANKER_MAX_HP,
            "max_hp": TANKER_MAX_HP,
            "destroyed": false,
            "respawn_timer": 0.0,
            "flare_accum": 0.0,
        })

@rpc("authority", "call_remote", "reliable")
func _rpc_tanker_state(idx: int, new_hp: float, is_destroyed: bool) -> void:
    if idx < 0 or idx >= _awacs_tankers.size():
        return
    var tk: Dictionary = _awacs_tankers[idx]
    var was_dead: bool = bool(tk.get("destroyed", false))
    tk["hp"] = new_hp
    tk["destroyed"] = is_destroyed
    var pnode: Node3D = tk.get("node")
    if is_instance_valid(pnode):
        pnode.visible = not is_destroyed
    if is_destroyed and not was_dead and service_cutscene and service_cutscene.active and service_cutscene.mode == "air_refuel" and _air_refuel_tanker_idx == idx:
        service_cutscene.stop_cutscene()
        _air_refuel_tanker_idx = -1

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_air_refuel(tanker_idx: int, active_rf: bool) -> void:
    if not multiplayer.is_server():
        return
    var sender_id: int = multiplayer.get_remote_sender_id()
    if sender_id <= 0 or not players.has(sender_id):
        return
    var p: Dictionary = players[sender_id]
    if active_rf and tanker_idx >= 0 and tanker_idx < _awacs_tankers.size():
        var tk: Dictionary = _awacs_tankers[tanker_idx]
        if bool(tk.get("destroyed", false)):
            return
        var p_team: int = int(p.get("team", 0))
        var tk_team: int = int(tk.get("team", 0))
        if _is_tdm_mode() and tk_team > 0 and p_team != tk_team:
            return
        p["air_refuel_tanker"] = tanker_idx
        p["air_refuel_timer"] = 4.6
    else:
        p["air_refuel_tanker"] = -1
        p["air_refuel_timer"] = 0.0

func _damage_tanker(idx: int, dmg: float, attacker_id: int, weapon_name: String) -> bool:
    if idx < 0 or idx >= _awacs_tankers.size() or dmg <= 0.0:
        return false
    var tk: Dictionary = _awacs_tankers[idx]
    if bool(tk.get("destroyed", false)):
        return false
    var tk_team: int = int(tk.get("team", 0))
    var att_team: int = 0
    if attacker_id > 0:
        if players.has(attacker_id):
            att_team = int(players[attacker_id].get("team", 0))
        elif combat_manager and combat_manager.wso_states.has(attacker_id):
            att_team = int(combat_manager.wso_states[attacker_id].get("team", 0))
    if _is_tdm_mode() and tk_team > 0 and att_team == tk_team:
        return false
    var new_hp: float = maxf(0.0, float(tk.get("hp", TANKER_MAX_HP)) - dmg)
    tk["hp"] = new_hp
    var killed: bool = new_hp <= 0.0
    var pnode: Node3D = tk.get("node")
    var tpos: Vector3 = pnode.global_position if is_instance_valid(pnode) else Vector3(tk.center)
    if attacker_id > 0:
        _notify_hit_confirm(attacker_id, dmg >= 20.0, killed)
    if killed:
        tk["destroyed"] = true
        tk["respawn_timer"] = TANKER_RESPAWN_SECONDS
        if is_instance_valid(pnode):
            pnode.visible = false
        _crash_explosion(tpos, 3.2)
        if _is_net_peer() and multiplayer.is_server():
            _crash_explosion.rpc(tpos, 3.2)
        # Abort any players currently formation-locked to this tanker
        for pid in players:
            if int(players[pid].get("air_refuel_tanker", -1)) == idx:
                players[pid]["air_refuel_tanker"] = -1
                players[pid]["air_refuel_timer"] = 0.0
        if service_cutscene and service_cutscene.active and service_cutscene.mode == "air_refuel" and _air_refuel_tanker_idx == idx:
            service_cutscene.stop_cutscene()
            _air_refuel_tanker_idx = -1
        var killer_name: String = _get_pilot_name(attacker_id) if attacker_id > 0 else "Combat"
        var kf_msg: String = "%s shot down %s AWACS TANKER (%s)!" % [killer_name, ("BLUE" if tk_team == 1 else "RED") if tk_team > 0 else "", weapon_name]
        _send_hud_toast(0, kf_msg)
        if attacker_id > 0 and players.has(attacker_id):
            players[attacker_id]["ground_score"] = int(players[attacker_id].get("ground_score", 0)) + 200
        elif attacker_id > 0 and combat_manager and combat_manager.wso_states.has(attacker_id):
            combat_manager.wso_states[attacker_id]["score"] = int(combat_manager.wso_states[attacker_id].get("score", 0)) + 200
        if _is_realism_mode() and tk_team > 0:
            _bleed_realism_tickets(tk_team, 2, "AWACS TANKER DOWN (-2 TICKETS)")
        elif active_game_mode == GameMode.URBAN_TDM and tk_team > 0:
            var win_att_t: int = 2 if tk_team == 1 else 1
            tdm_bonus_points[win_att_t] = int(tdm_bonus_points.get(win_att_t, 0)) + 3
            if _is_net_peer() and multiplayer.is_server():
                _rpc_sync_tdm_bonus_points.rpc(int(tdm_bonus_points.get(1, 0)), int(tdm_bonus_points.get(2, 0)))
            _trigger_team_radar_jam(tk_team, 30.0)
            _check_match_point_and_caps()
        if attacker_id == local_id and combat_hud:
            combat_hud.push_score_popup("+200 TANKER DESTROYED", Color("ffcf40"))
    if _is_net_peer() and multiplayer.is_server():
        _rpc_tanker_state.rpc(idx, new_hp, killed)
    return true

func _damage_tankers_in_radius(impact_pos: Vector3, inner_r: float, outer_r: float, raw_damage: float, attacker_id: int, weapon_name: String) -> bool:
    var hit_any := false
    for i in range(_awacs_tankers.size()):
        var tk: Dictionary = _awacs_tankers[i]
        if bool(tk.get("destroyed", false)):
            continue
        var pnode: Node3D = tk.get("node")
        if not is_instance_valid(pnode):
            continue
        var d: float = pnode.global_position.distance_to(impact_pos)
        var eff_outer: float = outer_r + 18.0
        if d <= eff_outer:
            var frac: float = 1.0 if d <= (inner_r + 12.0) else clampf(1.0 - (d - (inner_r + 12.0)) / maxf(1.0, eff_outer - (inner_r + 12.0)), 0.15, 1.0)
            if _damage_tanker(i, raw_damage * frac, attacker_id, weapon_name):
                hit_any = true
    return hit_any

func _check_projectiles_hit_tankers() -> void:
    if not combat_manager or _awacs_tankers.is_empty():
        return
    var projs: Array = combat_manager.active_projectiles
    var pi := projs.size() - 1
    while pi >= 0:
        var pr: Dictionary = projs[pi]
        var ppos: Vector3 = pr.get("pos", Vector3.ZERO)
        var powner: int = int(pr.get("owner_id", 0))
        var pdmg: float = float(pr.get("damage", 12.0))
        var pkind: String = str(pr.get("type", pr.get("kind", "gun")))
        var hit_tk := false
        for ti in range(_awacs_tankers.size()):
            var tk: Dictionary = _awacs_tankers[ti]
            if bool(tk.get("destroyed", false)):
                continue
            var pnode: Node3D = tk.get("node")
            if not is_instance_valid(pnode):
                continue
            if ppos.distance_squared_to(pnode.global_position) <= 324.0: # 18m fuselage/wing hit sphere
                var wname: String = "Missile" if pkind.contains("missile") else ("Rocket" if pkind.contains("rocket") else ("Cannon" if bool(pr.get("is_cannon", false)) else "Guns"))
                if _damage_tanker(ti, pdmg, powner, wname):
                    hit_tk = true
                    if pkind.contains("missile") or pkind.contains("rocket"):
                        _crash_explosion(ppos, 1.0)
                        if _is_net_peer() and multiplayer.is_server():
                            _crash_explosion.rpc(ppos, 1.0)
                    break
        if hit_tk:
            if _is_net_peer() and multiplayer.is_server() and pr.has("id"):
                _stop_client_bullet_rpc.rpc(int(pr.get("id", 0)))
            projs.remove_at(pi)
        pi -= 1

func _update_awacs_tankers(delta: float) -> void:
    if _awacs_tankers.is_empty():
        if combat_hud:
            combat_hud.tanker_hud_state = {}
        return
    var local_host_id: int = _local_host_id()
    var local_team: int = int(visuals.get(local_host_id, {}).get("team", 0))
    var local_pos: Vector3 = visuals[local_host_id].node.global_position if (local_host_id > 0 and visuals.has(local_host_id) and is_instance_valid(visuals[local_host_id].get("node"))) else Vector3.ZERO
    var best_hud_state: Dictionary = {}
    var best_hud_dist: float = 99999.0
    var enemy_tanker_hud: Array = []

    for tk_idx in range(_awacs_tankers.size()):
        var tk: Dictionary = _awacs_tankers[tk_idx]
        var pnode: Node3D = tk.get("node")
        if not is_instance_valid(pnode):
            continue
        if bool(tk.get("destroyed", false)):
            pnode.visible = false
            if multiplayer.is_server() and session_phase == SessionPhase.IN_MATCH:
                tk["respawn_timer"] = maxf(0.0, float(tk.get("respawn_timer", 0.0)) - delta)
                if float(tk["respawn_timer"]) <= 0.0:
                    tk["destroyed"] = false
                    tk["hp"] = TANKER_MAX_HP
                    pnode.visible = true
                    if _is_net_peer():
                        _rpc_tanker_state.rpc(tk_idx, TANKER_MAX_HP, false)
                    var tk_t_r: int = int(tk.get("team", 0))
                    _send_hud_toast(0, "%s AWACS TANKER BACK ON STATION!" % (("BLUE" if tk_t_r == 1 else "RED") if tk_t_r > 0 else ""))
            continue
        pnode.visible = true
        var rad: float = float(tk.radius)
        var omega: float = float(tk.speed) / rad
        # Deterministic orbit phase synced to match_time so server & all clients see the exact same tanker position!
        var base_a: float = float(tk.get("base_angle", 0.0))
        var ang: float = fposmod(base_a + omega * match_time, TAU) if session_phase == SessionPhase.IN_MATCH else fposmod(float(tk.angle) + omega * delta, TAU)
        tk.angle = ang
        var c: Vector3 = tk.center
        var pos := Vector3(c.x + cos(ang) * rad, c.y, c.z + sin(ang) * rad)
        var tangent := Vector3(-sin(ang), 0.0, cos(ang)).normalized()
        pnode.position = pos
        pnode.look_at(pos + tangent * 40.0, Vector3.UP)
        pnode.rotate_object_local(Vector3.FORWARD, -0.22) # Smooth 12.5-degree orbit bank
        var dnode: Node3D = tk.get("dome")
        if is_instance_valid(dnode):
            dnode.rotation.y += delta * 1.4

        var drogue_node: Node3D = tk.get("drogue")
        var drogue_pos: Vector3 = drogue_node.global_position if is_instance_valid(drogue_node) else (pos - tangent * 33.5 + Vector3(0.0, -4.8, 0.0))
        var tk_team: int = int(tk.team)
        var any_connected := false
        var right_t := tangent.cross(Vector3.UP).normalized()
        var lock_pos: Vector3 = drogue_pos - tangent * 3.15 - right_t * 0.42 + Vector3(0.0, -0.35, 0.0)

        # Server-side Aerial Refueling, Formation Lock & Enemy Collision Detection
        if multiplayer.is_server() and session_phase == SessionPhase.IN_MATCH and combat_manager:
            for pid in players:
                var p: Dictionary = players[pid]
                if bool(p.get("destroyed", false)) or not is_instance_valid(p.get("node")):
                    continue
                var p_team: int = int(p.get("team", 0))
                var is_enemy_plane: bool = _is_tdm_mode() and tk_team > 0 and p_team > 0 and p_team != tk_team
                if is_enemy_plane:
                    # Enemy aircraft colliding with the tanker fuselage/wings takes a catastrophic crash and heavily damages the tanker!
                    if p.node.global_position.distance_to(pos) <= 20.0:
                        var push_n: Vector3 = (p.node.global_position - pos).normalized()
                        if push_n.length_squared() < 0.01:
                            push_n = Vector3.UP
                        _damage_tanker(tk_idx, 140.0, int(pid), "Collision")
                        _trigger_catastrophic_crash(p, pos, push_n)
                        continue
                    continue
                # Server-authoritative formation lock for remote/local pilots in air_refuel cutscene
                if int(p.get("air_refuel_tanker", -1)) == tk_idx and float(p.get("air_refuel_timer", 0.0)) > 0.0:
                    p["air_refuel_timer"] = maxf(0.0, float(p.get("air_refuel_timer", 0.0)) - delta)
                    p.node.position = p.node.position.lerp(lock_pos, clampf(delta * 8.0, 0.0, 1.0))
                    p.node.look_at(p.node.position + tangent * 40.0, Vector3.UP)
                    p.speed = float(tk.speed)
                    p.velocity = tangent * float(tk.speed)
                    p["boost"] = minf(1.0, float(p.get("boost", 0.5)) + delta * 0.35)
                    if float(p["air_refuel_timer"]) <= 0.0:
                        p["air_refuel_tanker"] = -1
                if p.node.global_position.distance_to(drogue_pos) <= 78.0:
                    any_connected = true
                    p["boost"] = minf(1.0, float(p.get("boost", 0.5)) + delta * 0.25)
                    var cs_tk: Dictionary = combat_manager.combat_states.get(pid, {})
                    var max_h: float = maxf(float(p.get("max_hp", 100.0)), float(cs_tk.get("max_hp", 100.0)))
                    var cur_h: float = float(p.get("hp", max_h))
                    var new_h: float = minf(max_h, cur_h + 12.0 * delta)
                    p["hp"] = new_h
                    p["max_hp"] = max_h
                    if combat_manager.combat_states.has(pid):
                        var cs: Dictionary = combat_manager.combat_states[pid]
                        cs["hp"] = new_h
                        var fa: float = float(p.get("_tanker_flare_acc", 0.0)) + delta
                        if fa >= 2.5:
                            fa -= 2.5
                            var max_fl: int = int(cs.get("max_flare_charges", 4))
                            if int(cs.get("flare_charges", max_fl)) < max_fl:
                                cs["flare_charges"] = mini(max_fl, int(cs.get("flare_charges", 0)) + 1)
                        p["_tanker_flare_acc"] = fa
                        if cs.has("component_damage") and cs.component_damage is Dictionary:
                            for ck in cs.component_damage.keys():
                                var nv: float = maxf(0.0, float(cs.component_damage[ck]) - delta * 0.18)
                                if nv <= 0.01:
                                    cs.component_damage.erase(ck)
                                else:
                                    cs.component_damage[ck] = nv

        # Pulse the 3D refueling guide ring brighter & cyan-white when a jet is connected
        var gr_node: MeshInstance3D = tk.get("guide_ring")
        var gr_mat: StandardMaterial3D = tk.get("guide_mat")
        if is_instance_valid(gr_node) and gr_mat != null:
            var t_p: float = float(Time.get_ticks_msec()) * 0.005
            var r_sc: float = 1.0 + 0.08 * sin(t_p * 2.0)
            gr_node.scale = Vector3(r_sc, r_sc, r_sc)
            gr_mat.albedo_color = Color(0.55, 1.0, 1.0, 0.85) if any_connected else Color(0.24, 1.0, 0.65, 0.45 + 0.15 * sin(t_p))

        # Local pilot HUD beacon & connected indicator + In-Air Refueling Cutscene trigger & autopilot lock
        var is_friendly_tk: bool = (not _is_tdm_mode() or tk_team == 0 or local_team == tk_team)
        if local_host_id > 0 and is_friendly_tk:
            var ld: float = local_pos.distance_to(drogue_pos)
            if ld < best_hud_dist:
                best_hud_dist = ld
                best_hud_state = {
                    "pos": drogue_pos,
                    "dist_m": ld,
                    "connected": ld <= 78.0 and session_phase == SessionPhase.IN_MATCH,
                    "hp": float(tk.get("hp", TANKER_MAX_HP)),
                    "max_hp": float(tk.get("max_hp", TANKER_MAX_HP)),
                }
            var is_local_pilot: bool = (not _is_local_wso()) and local_id > 0 and local_host_id == local_id
            if is_local_pilot and service_cutscene and not service_cutscene.active and _air_refuel_cooldown <= 0.0 and session_phase == SessionPhase.IN_MATCH and ld <= 64.0 and visuals.has(local_host_id):
                var lv_rf: Dictionary = visuals[local_host_id]
                var needs_rf: bool = float(lv_rf.get("boost", 1.0)) < 0.92 or float(lv_rf.get("hp", 100.0)) < float(lv_rf.get("max_hp", 100.0)) - 1.0 or int(lv_rf.get("flare_charges", 4)) < int(lv_rf.get("max_flare_charges", 4))
                if needs_rf and not bool(lv_rf.get("destroyed", false)) and is_instance_valid(lv_rf.get("node")):
                    _air_refuel_tanker_idx = tk_idx
                    service_cutscene.start_air_refuel_cutscene(lv_rf.node, drogue_node, int(lv_rf.get("type", 0)), 4.5)
                    if not multiplayer.is_server() and _is_net_peer():
                        _rpc_request_air_refuel.rpc_id(1, tk_idx, true)
                    elif players.has(local_host_id):
                        players[local_host_id]["air_refuel_tanker"] = tk_idx
                        players[local_host_id]["air_refuel_timer"] = 4.6
            # Smooth local formation lock behind the AWACS drogue during the in-air refueling cutscene
            if is_local_pilot and service_cutscene and service_cutscene.active and service_cutscene.mode == "air_refuel" and _air_refuel_tanker_idx == tk_idx:
                if players.has(local_host_id) and is_instance_valid(players[local_host_id].get("node")):
                    var lp_s: Dictionary = players[local_host_id]
                    lp_s.node.position = lp_s.node.position.lerp(lock_pos, clampf(delta * 8.0, 0.0, 1.0))
                    lp_s.node.look_at(lp_s.node.position + tangent * 40.0, Vector3.UP)
                    lp_s.speed = float(tk.speed)
                    lp_s.velocity = tangent * float(tk.speed)
                    lp_s["boost"] = minf(1.0, float(lp_s.get("boost", 0.5)) + delta * 0.35)
                elif visuals.has(local_host_id) and is_instance_valid(visuals[local_host_id].get("node")):
                    var lv_lock: Dictionary = visuals[local_host_id]
                    var lv_n: Node3D = lv_lock.node
                    lv_n.position = lv_n.position.lerp(lock_pos, clampf(delta * 10.0, 0.0, 1.0))
                    lv_n.look_at(lv_n.position + tangent * 40.0, Vector3.UP)
                    lv_lock["target_position"] = lv_n.position
                    lv_lock["target_basis"] = lv_n.basis
                    lv_lock["speed"] = float(tk.speed)
        elif local_host_id > 0 and not is_friendly_tk:
            enemy_tanker_hud.append({
                "pos": pos,
                "dist_m": local_pos.distance_to(pos),
                "hp": float(tk.get("hp", TANKER_MAX_HP)),
                "max_hp": float(tk.get("max_hp", TANKER_MAX_HP)),
            })
    if combat_hud:
        if not enemy_tanker_hud.is_empty():
            best_hud_state["enemies"] = enemy_tanker_hud
        combat_hud.tanker_hud_state = best_hud_state

func _rebuild_sam_batteries() -> void:
    _sam_batteries.clear()
    for sm in _sam_missiles:
        if is_instance_valid(sm.get("node")):
            sm.node.queue_free()
    _sam_missiles.clear()
    if is_instance_valid(_sam_root):
        _sam_root.queue_free()
        _sam_root = null
    var rws := get_team_runways()
    if rws.is_empty():
        return
    _sam_root = Node3D.new()
    _sam_root.name = "SAMBatteries"
    add_child(_sam_root)

    var is_sea := (active_map_id == "big_sur")
    var sam_idx := 0
    for rw in rws:
        var team_id: int = int(rw.get("team", 1))
        var c: Vector3 = rw.get("center", Vector3.ZERO)
        var heading: float = float(rw.get("heading", 0.0))
        var rw_b := Basis(Vector3.UP, heading)
        var sam_pos: Vector3 = c + rw_b * Vector3(92.0 if team_id == 1 else -92.0, 0.0, -210.0)
        sam_pos.y = _ground_structure_y(sam_pos)

        var b_root := Node3D.new()
        b_root.position = sam_pos
        _sam_root.add_child(b_root)
        # Hitbox always exists (including on dedicated servers); top (y=7.0) stays below SAM LOS probe (y=12.2)
        _add_defense_hitbox(b_root, Vector3(12.0, 7.0, 12.0), 3.5)
        var yaw_node: Node3D = null
        var rack_node: Node3D = null
        var rail_nodes: Array = []
        if not is_dedicated:
            var parts: Dictionary = CombatPropsBuilder.build_sam_battery(b_root, is_sea)
            yaw_node = parts.yaw_node
            rack_node = parts.rack_node
            rail_nodes = parts.rails

        _sam_batteries.append({
            "idx": sam_idx,
            "team": team_id,
            "pos": sam_pos + Vector3(0.0, 6.2, 0.0),
            "root_node": b_root,
            "yaw_node": yaw_node,
            "rack_node": rack_node,
            "rails": rail_nodes,
            "ammo": 4,
            "reload_cd": 0.0,
            "fire_cd": 2.5,
            "hp": 65.0,
            "max_hp": 65.0,
            "destroyed": false,
            "name": "SAM Battery",
        })
        sam_idx += 1

func _spawn_sam_missile(origin: Vector3, target_id: int, team_id: int, initial_dir: Vector3, sam_id: int = 0) -> int:
    if _sam_missiles.size() >= 10:
        return 0
    var sid: int = sam_id
    if sid <= 0:
        sid = _next_sam_id
        _next_sam_id += 1
    var m_root: Node3D = null
    var trail: RibbonTrail3D = null
    if not is_dedicated:
        m_root = Node3D.new()
        m_root.position = origin
        add_child(m_root)
        var body := MeshInstance3D.new()
        var bm := CylinderMesh.new()
        bm.top_radius = 0.14
        bm.bottom_radius = 0.26
        bm.height = 4.6
        body.mesh = bm
        body.rotation_degrees.x = 90.0
        var bmat := StandardMaterial3D.new()
        bmat.albedo_color = Color(0.95, 0.96, 0.98)
        bmat.emission_enabled = true
        bmat.emission = Color(1.0, 0.65, 0.25)
        bmat.emission_energy_multiplier = 2.2
        body.material_override = bmat
        m_root.add_child(body)
        # Bright rocket motor exhaust flare on SAM tail
        var motor := MeshInstance3D.new()
        var mm := SphereMesh.new()
        mm.radius = 0.55
        mm.height = 1.1
        motor.mesh = mm
        motor.position = Vector3(0.0, 0.0, 2.5)
        var mmat := StandardMaterial3D.new()
        mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mmat.albedo_color = Color(1.0, 0.82, 0.32)
        mmat.emission_enabled = true
        mmat.emission = Color(1.0, 0.68, 0.18)
        mmat.emission_energy_multiplier = 4.5
        motor.material_override = mmat
        motor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        m_root.add_child(motor)
        trail = RibbonTrail3D.new(Color(0.95, 0.95, 0.96, 0.88), 0.72, 48)
        add_child(trail)
        m_root.tree_exiting.connect(trail.queue_free)
        if flight_audio:
            flight_audio.play_missile_launch(origin)
    _sam_missiles.append({
        "id": sid,
        "node": m_root,
        "trail": trail,
        "pos": origin,
        "vel": initial_dir.normalized() * 185.0,
        "target_id": target_id,
        "team": team_id,
        "age": 0.0,
        "life": 6.5,
        "lost_lock": false,
    })
    return sid

@rpc("authority", "call_remote", "reliable")
func _rpc_sam_launch(sam_id: int, bat_idx: int, origin: Vector3, target_id: int, team_id: int, initial_dir: Vector3, rem_ammo: int) -> void:
    if bat_idx >= 0 and bat_idx < _sam_batteries.size():
        var bat: Dictionary = _sam_batteries[bat_idx]
        bat["ammo"] = rem_ammo
        var rails: Array = bat.get("rails", [])
        if rem_ammo >= 0 and rem_ammo < rails.size() and is_instance_valid(rails[rem_ammo]):
            rails[rem_ammo].visible = false
    _spawn_sam_missile(origin, target_id, team_id, initial_dir, sam_id)

@rpc("authority", "call_remote", "reliable")
func _rpc_sam_impact(sam_id: int, pos: Vector3, exp_scale: float) -> void:
    for j in range(_sam_missiles.size() - 1, -1, -1):
        if int(_sam_missiles[j].get("id", 0)) == sam_id:
            var mn: Node3D = _sam_missiles[j].get("node")
            if is_instance_valid(mn):
                mn.queue_free()
            _sam_missiles.remove_at(j)
            break
    if exp_scale > 0.0:
        _crash_explosion(pos, exp_scale)

func _true_agl(world_pos: Vector3, space: PhysicsDirectSpaceState3D) -> float:
    var sea_y: float = _current_sea_level()
    var ground_y: float = sea_y
    # O(1) exact heightmap lookup on procedural maps (zero physics cost)
    var cw := get_node_or_null("CityWorld/Terrain")
    if cw != null and cw.has_meta("heightmap_info"):
        var hm: Dictionary = cw.get_meta("heightmap_info")
        var h: float = TreePrototypes._sample_hm(hm["heights"], int(hm["grid"]), float(hm["world_w"]), float(hm["world_h"]), world_pos.x, world_pos.z)
        ground_y = maxf(ground_y, h)
    elif space != null:
        # Big Sur DEM trimesh downward probe
        var q := PhysicsRayQueryParameters3D.create(world_pos, Vector3(world_pos.x, sea_y - 5.0, world_pos.z))
        q.collision_mask = 1
        var hit := space.intersect_ray(q)
        if not hit.is_empty():
            ground_y = maxf(ground_y, float(hit.position.y))
    return maxf(0.0, world_pos.y - ground_y)

func _has_terrain_los(from_pos: Vector3, to_pos: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
    if space == null:
        return true
    var diff: Vector3 = to_pos - from_pos
    var dist: float = diff.length()
    if dist <= 16.0:
        return true
    var q := PhysicsRayQueryParameters3D.create(from_pos, from_pos + diff * ((dist - 12.0) / dist))
    q.collision_mask = 1
    return space.intersect_ray(q).is_empty()

func _update_sam_batteries(delta: float) -> void:
    var active_match: bool = (session_phase == SessionPhase.IN_MATCH and _is_tdm_mode())
    var sea_y: float = _current_sea_level()
    var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if get_world_3d() else null
    var is_srv: bool = multiplayer.is_server()
    var is_enet_srv: bool = is_srv and (_is_net_peer())
    var target_pool: Dictionary = players if (is_srv and not players.is_empty()) else visuals
    # 1. Track high-flying hostiles (>115m TRUE AGL with clear terrain LOS within 1650m) and launch SAM interceptors (server-authoritative)
    if active_match:
        for bat_idx in range(_sam_batteries.size()):
            var bat: Dictionary = _sam_batteries[bat_idx]
            if bool(bat.get("destroyed", false)):
                continue
            var b_team: int = int(bat.team)
            var b_pos: Vector3 = bat.pos
            var best_id: int = 0
            var best_pos := Vector3.ZERO
            var best_d: float = 1650.0
            for vid in target_pool:
                var v: Dictionary = target_pool[vid]
                if bool(v.get("destroyed", false)):
                    continue
                var vt: int = int(v.get("team", 0))
                if vt == 0 or vt == b_team:
                    continue
                var vn: Node3D = v.get("node")
                if not is_instance_valid(vn):
                    continue
                var vp: Vector3 = vn.global_position
                var d: float = b_pos.distance_to(vp)
                if d >= best_d:
                    continue
                # True terrain-masking counterplay: hugging ANY terrain/water <115m AGL OR ducking behind a ridge defeats SAM radar!
                if _true_agl(vp, space) < 115.0:
                    continue
                if not _has_terrain_los(b_pos + Vector3.UP * 6.0, vp, space):
                    continue
                best_d = d
                best_id = int(vid)
                best_pos = vp
            if best_id > 0:
                var dir: Vector3 = (best_pos - b_pos).normalized()
                var want_yaw: float = atan2(-dir.x, -dir.z)
                var want_pitch: float = clampf(asin(clampf(dir.y, 0.15, 0.92)), 0.22, 1.25)
                var ynode: Node3D = bat.get("yaw_node")
                var rnode: Node3D = bat.get("rack_node")
                if is_instance_valid(ynode):
                    ynode.rotation.y = lerp_angle(ynode.rotation.y, want_yaw, clampf(delta * 3.5, 0.0, 1.0))
                if is_instance_valid(rnode):
                    rnode.rotation.x = lerpf(rnode.rotation.x, want_pitch, clampf(delta * 3.5, 0.0, 1.0))
                if is_srv:
                    bat.fire_cd = float(bat.fire_cd) - delta
                    if bat.fire_cd <= 0.0 and int(bat.get("ammo", 4)) > 0:
                        var rem_ammo: int = int(bat.get("ammo", 4)) - 1
                        bat["ammo"] = rem_ammo
                        var rails: Array = bat.get("rails", [])
                        if rem_ammo >= 0 and rem_ammo < rails.size() and is_instance_valid(rails[rem_ammo]):
                            rails[rem_ammo].visible = false
                        bat.fire_cd = 6.5 if rem_ammo > 0 else 12.0
                        var launch_origin: Vector3 = b_pos + Vector3.UP * 8.0 + dir * 6.0
                        var sid: int = _spawn_sam_missile(launch_origin, best_id, b_team, dir)
                        if sid > 0 and is_enet_srv:
                            _rpc_sam_launch.rpc(sid, bat_idx, launch_origin, best_id, b_team, dir, rem_ammo)
            # Visibly reload empty SAM rails over time
            if int(bat.get("ammo", 4)) < 4:
                var rc: float = float(bat.get("reload_cd", 0.0)) + delta
                if rc >= 8.0:
                    rc = 0.0
                    var na: int = int(bat.get("ammo", 0)) + 1
                    bat["ammo"] = na
                    var rails2: Array = bat.get("rails", [])
                    if na - 1 >= 0 and na - 1 < rails2.size() and is_instance_valid(rails2[na - 1]):
                        rails2[na - 1].visible = true
                bat["reload_cd"] = rc

    # 2. Update active SAM smoke-trail interceptor missiles & feed local RWR SAM warning
    var local_host_sam: int = _local_host_id()
    var local_sam_inbound := false
    var i := _sam_missiles.size() - 1
    while i >= 0:
        var sm: Dictionary = _sam_missiles[i]
        sm.age = float(sm.age) + delta
        var mnode: Node3D = sm.get("node")
        if sm.age >= float(sm.life) or (not is_dedicated and not is_instance_valid(mnode)):
            if is_instance_valid(mnode):
                mnode.queue_free()
            _sam_missiles.remove_at(i)
            i -= 1
            continue
        var tid: int = int(sm.target_id)
        var vel: Vector3 = sm.vel
        var pos: Vector3 = sm.pos
        if not bool(sm.lost_lock) and target_pool.has(tid) and not bool(target_pool[tid].get("destroyed", false)):
            var tn: Node3D = target_pool[tid].get("node")
            if is_instance_valid(tn):
                var tpos: Vector3 = tn.global_position
                # True terrain masking (<95m AGL over ANY ground/water), mountain/canyon LOS occlusion, or flares break SAM guidance!
                var flared: bool = combat_manager != null and combat_manager.combat_states.has(tid) and float(combat_manager.combat_states[tid].get("flare_active_timer", 0.0)) > 0.0
                var low_agl: bool = _true_agl(tpos, space) < 95.0
                var occluded: bool = sm.age > 0.25 and not _has_terrain_los(pos, tpos, space)
                if low_agl or occluded or flared:
                    sm.lost_lock = true
                else:
                    var want_dir: Vector3 = (tpos - pos).normalized()
                    var cur_dir: Vector3 = vel.normalized()
                    var max_turn: float = 1.45 * delta
                    var ang_diff: float = cur_dir.angle_to(want_dir)
                    var new_dir: Vector3 = want_dir if ang_diff <= max_turn else cur_dir.slerp(want_dir, max_turn / maxf(0.001, ang_diff))
                    vel = new_dir * 190.0
                    if tid == local_host_sam:
                        local_sam_inbound = true
        var prev_pos: Vector3 = pos
        pos += vel * delta
        sm.pos = pos
        sm.vel = vel
        if is_instance_valid(mnode):
            mnode.position = pos
            if vel.length_squared() > 0.01:
                mnode.look_at(pos + vel, Vector3.UP)
        var tr: RibbonTrail3D = sm.get("trail")
        if is_instance_valid(tr):
            tr.update_trail(pos, 1.35, 0.92)
        # Impact check (server-authoritative; clients receive _rpc_sam_impact)
        var hit := false
        var hit_terrain := false
        var exp_scale := 0.0
        if is_srv:
            if sm.age > 0.25 and space != null:
                var qt := PhysicsRayQueryParameters3D.create(prev_pos, pos)
                qt.collision_mask = 1
                if not space.intersect_ray(qt).is_empty():
                    hit_terrain = true
                    exp_scale = 0.65
            if not hit_terrain and target_pool.has(tid) and not bool(target_pool[tid].get("destroyed", false)):
                var tn2: Node3D = target_pool[tid].get("node")
                if is_instance_valid(tn2) and pos.distance_to(tn2.global_position) < 16.0:
                    hit = true
                    exp_scale = 0.9
                    if combat_manager and players.has(tid):
                        var sam_comp: int = combat_manager._nearest_component_world(tid, players[tid], pos) if _is_realism_mode() else -1
                        var d_res: Dictionary = combat_manager.apply_damage(tid, 32.0, players, 0, sam_comp)
                        if bool(d_res.get("killed", false)):
                            _record_kill_feed(0, tid, "SAM Battery", [])
            if hit or hit_terrain or pos.y <= sea_y:
                if exp_scale > 0.0 and not is_dedicated:
                    _crash_explosion(pos, exp_scale)
                if is_enet_srv:
                    _rpc_sam_impact.rpc(int(sm.get("id", 0)), pos, exp_scale)
                if is_instance_valid(mnode):
                    mnode.queue_free()
                _sam_missiles.remove_at(i)
        elif pos.y <= sea_y:
            if is_instance_valid(mnode):
                mnode.queue_free()
            _sam_missiles.remove_at(i)
        i -= 1
    if combat_hud:
        combat_hud.sam_warning_active = local_sam_inbound

func get_map_ground_targets() -> Array:
    if active_map_id == "big_sur":
        if not _big_sur_loaded:
            _ensure_big_sur_loaded()
        var g := get_node_or_null("BigSurRunways")
        if g and g.has_meta("ground_targets"):
            return g.get_meta("ground_targets")
    else:
        var cw := get_node_or_null("CityWorld")
        if cw and cw.has_meta("ground_targets"):
            return cw.get_meta("ground_targets")
    return []

func _apply_ground_target_visual(target_node: Node3D, kind: String, destroyed: bool) -> void:
    if target_node == null or not is_instance_valid(target_node):
        return
    var gt_lib := preload("res://ground_targets.gd")
    var body_mi := target_node.get_node_or_null("BodyMesh") as MeshInstance3D
    if body_mi:
        body_mi.mesh = gt_lib.get_mesh(kind, destroyed)
        body_mi.material_override = gt_lib.get_material(destroyed)

func _reset_ground_target_visuals() -> void:
    attack_defend_targets.clear()
    attack_defend_objectives_alive = 0
    attack_defend_objectives_total = 0
    attacker_tickets = ATTACK_DEFEND_TICKETS
    attack_defend_result_reason = ""
    for gt in get_map_ground_targets():
        _apply_ground_target_visual(gt.get("node"), str(gt.get("kind", "command_bunker")), false)

func _init_attack_defend_objectives() -> void:
    _reset_ground_target_visuals()
    if not _is_attack_defend_mode():
        return
    attacker_tickets = ATTACK_DEFEND_TICKETS
    for gt in get_map_ground_targets():
        if int(gt.get("team", 0)) != 2:
            continue # Only Team 2 (Defender) targets are strike objectives
        var tid: String = str(gt.get("id", ""))
        var max_hp: float = float(gt.get("max_hp", 180.0))
        attack_defend_targets[tid] = {
            "id": tid,
            "kind": str(gt.get("kind", "command_bunker")),
            "team": 2,
            "pos": gt.get("pos", Vector3.ZERO),
            "hp": max_hp,
            "max_hp": max_hp,
            "points": int(gt.get("points", 250)),
            "footprint": gt.get("footprint", Vector3(24.0, 10.0, 24.0)),
            "destroyed": false,
            "node": gt.get("node"),
        }
        # Wire active SEAD defenses directly onto SAM Site & Naval Frigate objectives!
        var obj_kind: String = str(gt.get("kind", ""))
        var obj_pos: Vector3 = gt.get("pos", Vector3.ZERO)
        if obj_kind == "sam_site":
            _sam_batteries.append({
                "team": 2,
                "pos": obj_pos + Vector3(0.0, 5.0, 0.0),
                "fire_cd": randf_range(3.0, 6.0),
                "ammo": 4,
                "reload_cd": 0.0,
                "hp": max_hp,
                "max_hp": max_hp,
                "destroyed": false,
                "node": null,
                "ad_obj_id": tid,
            })
        elif obj_kind == "naval_frigate":
            _airfield_aaa_turrets.append({
                "team": 2,
                "pos": obj_pos + Vector3(0.0, 8.0, 0.0),
                "fire_cd": randf_range(1.2, 2.4),
                "hp": max_hp,
                "max_hp": max_hp,
                "destroyed": false,
                "node": null,
                "ad_obj_id": tid,
            })
    attack_defend_objectives_total = attack_defend_targets.size()
    attack_defend_objectives_alive = attack_defend_objectives_total
    _broadcast_attack_defend_state()

func _pack_attack_defend_state() -> Array:
    var out: Array = []
    for tid in attack_defend_targets:
        var t: Dictionary = attack_defend_targets[tid]
        out.append({
            "id": tid,
            "kind": str(t.kind),
            "pos": t.pos,
            "hp": float(t.hp),
            "max_hp": float(t.max_hp),
            "points": int(t.points),
            "destroyed": bool(t.destroyed),
        })
    return out

func _broadcast_attack_defend_state() -> void:
    if _is_net_peer() and multiplayer.is_server():
        rpc_sync_attack_defend.rpc(attacker_tickets, _pack_attack_defend_state())

@rpc("authority", "call_remote", "reliable")
func rpc_sync_attack_defend(tickets: int, obj_states: Array) -> void:
    attacker_tickets = tickets
    attack_defend_objectives_total = obj_states.size()
    var alive := 0
    var node_by_id := {}
    for gt in get_map_ground_targets():
        node_by_id[str(gt.get("id", ""))] = gt.get("node")
    attack_defend_targets.clear()
    for s in obj_states:
        var tid: String = str(s.get("id", ""))
        var kind: String = str(s.get("kind", "command_bunker"))
        var is_dead: bool = bool(s.get("destroyed", false))
        if not is_dead:
            alive += 1
        var n: Node3D = node_by_id.get(tid, null)
        _apply_ground_target_visual(n, kind, is_dead)
        attack_defend_targets[tid] = {
            "id": tid,
            "kind": kind,
            "team": 2,
            "pos": s.get("pos", Vector3.ZERO),
            "hp": float(s.get("hp", 0.0)),
            "max_hp": float(s.get("max_hp", 180.0)),
            "points": int(s.get("points", 250)),
            "destroyed": is_dead,
            "node": n,
        }
    attack_defend_objectives_alive = alive

func _damage_ground_targets_in_radius(impact_pos: Vector3, inner_r: float, outer_r: float, raw_damage: float, attacker_id: int, weapon_name: String) -> bool:
    if not _is_attack_defend_mode() or winner_id > 0 or attack_defend_targets.is_empty():
        return false
    if attacker_id > 0:
        if players.has(attacker_id) and int(players[attacker_id].get("team", 1)) != 1:
            return false # Defenders cannot damage their own objectives
        if combat_manager and combat_manager.wso_states.has(attacker_id) and int(combat_manager.wso_states[attacker_id].get("team", 1)) != 1:
            return false # Defender WSOs cannot damage their own objectives
    var hit_any := false
    var state_changed := false
    var gt_lib := preload("res://ground_targets.gd")
    var catalog: Dictionary = gt_lib.get_catalog()
    for tid in attack_defend_targets:
        var t: Dictionary = attack_defend_targets[tid]
        if bool(t.get("destroyed", false)):
            continue
        var t_pos: Vector3 = t.pos
        var fp: Vector3 = t.get("footprint", Vector3(24.0, 10.0, 24.0))
        var target_rad: float = maxf(fp.x, fp.z) * 0.45
        var center_pos: Vector3 = t_pos + Vector3(0.0, fp.y * 0.4, 0.0)
        var dist: float = maxf(0.0, impact_pos.distance_to(center_pos) - target_rad)
        if dist > outer_r:
            continue
        var factor: float = 1.0 if dist <= inner_r else clampf(1.0 - (dist - inner_r) / maxf(0.01, outer_r - inner_r), 0.0, 1.0)
        # Hardened ground objectives resist light machine guns heavily and cannons moderately;
        # Hydra rocket pods, GBU-31 bombs, Laser AGMs, and Predator FPV missiles deal full ordnance damage.
        var wpn_upper := weapon_name.to_upper()
        var armor_mult := 1.0
        if wpn_upper == "GUNS":
            armor_mult = 0.15
        elif wpn_upper == "CANNON":
            armor_mult = 0.45
        var dmg: float = raw_damage * factor * armor_mult
        if dmg <= 0.05:
            continue
        hit_any = true
        state_changed = true
        t.hp = maxf(0.0, float(t.hp) - dmg)
        var destroyed_now: bool = float(t.hp) <= 0.0
        if attacker_id > 0:
            _notify_hit_confirm(attacker_id, true, destroyed_now)
        if destroyed_now:
            t.destroyed = true
            # Silence any active SAM / CIWS defense linked to this objective!
            for sb in _sam_batteries:
                if str(sb.get("ad_obj_id", "")) == tid:
                    sb["destroyed"] = true
            for at in _airfield_aaa_turrets:
                if str(at.get("ad_obj_id", "")) == tid:
                    at["destroyed"] = true
            attack_defend_objectives_alive = maxi(0, attack_defend_objectives_alive - 1)
            _apply_ground_target_visual(t.get("node"), str(t.kind), true)
            _crash_explosion(t_pos + Vector3(0.0, 4.0, 0.0), 5.5)
            if _is_net_peer() and multiplayer.is_server():
                _crash_explosion.rpc(t_pos + Vector3(0.0, 4.0, 0.0), 5.5)
            var pts: int = int(t.get("points", 250))
            if attacker_id > 0 and players.has(attacker_id):
                players[attacker_id]["ground_score"] = int(players[attacker_id].get("ground_score", 0)) + pts
                players[attacker_id]["objectives_destroyed"] = int(players[attacker_id].get("objectives_destroyed", 0)) + 1
            elif attacker_id > 0 and combat_manager and combat_manager.wso_states.has(attacker_id):
                combat_manager.wso_states[attacker_id]["score"] = int(combat_manager.wso_states[attacker_id].get("score", 0)) + pts
            var lbl: String = str(catalog.get(str(t.kind), {}).get("label", str(t.kind).to_upper()))
            var msg := "OBJECTIVE DESTROYED: %s (+%d PTS · %s) — %d REMAINING" % [lbl, pts, weapon_name.to_upper(), attack_defend_objectives_alive]
            for pid in players:
                if not bool(players[pid].get("is_bot", false)):
                    _send_hud_toast(pid, msg)
    if state_changed:
        _broadcast_attack_defend_state()
        if attack_defend_objectives_alive <= 0 and attack_defend_objectives_total > 0:
            _finish_attack_defend(1, "ALL OBJECTIVES DESTROYED — ATTACKERS WIN!")
    return hit_any

func _on_attacker_destroyed_ticket(victim_id: int, killer_id: int = 0) -> void:
    if not _is_attack_defend_mode() or winner_id > 0:
        return
    if not players.has(victim_id) or int(players[victim_id].get("team", 0)) != 1:
        return
    # Do not penalize the human Attacker's ticket pool when an AI bot self-crashes into terrain/water
    if bool(players[victim_id].get("is_bot", false)) and killer_id <= 0:
        return
    attacker_tickets = maxi(0, attacker_tickets - 1)
    _broadcast_attack_defend_state()
    if attacker_tickets <= 0:
        _finish_attack_defend(2, "ATTACKERS OUT OF TICKETS — DEFENDERS WIN!")

func _finish_attack_defend(win_team: int, reason: String) -> void:
    if winner_id > 0:
        return
    attack_defend_result_reason = reason
    var data := get_scoreboard_data()
    winner_id = 1
    for e in data.entries:
        if int(e.get("team", 0)) == win_team:
            winner_id = int(e.id)
            break
    for pid in players:
        if not bool(players[pid].get("is_bot", false)):
            _send_hud_toast(pid, reason)
    _broadcast_match_ended(winner_id, data.entries, win_team)

func get_team_runways() -> Array:
    if active_map_id == "big_sur":
        if not _big_sur_loaded:
            _ensure_big_sur_loaded()
        var g := get_node_or_null("BigSurRunways")
        if g and g.has_meta("team_runways"):
            return g.get_meta("team_runways")
    else:
        var cw := get_node_or_null("CityWorld")
        if cw and cw.has_meta("team_runways"):
            return cw.get_meta("team_runways")
    return []

func _team_runway_spawn(team: int, team_slot_idx: int) -> Dictionary:
    var runways := get_team_runways()
    if runways.is_empty():
        return {}
    var rw: Dictionary = runways[0]
    for r in runways:
        if int(r.get("team", 1)) == team:
            rw = r
            break
    var heading: float = float(rw.get("heading", 0.0))
    var rw_basis := Basis(Vector3.UP, heading)
    var fwd := -rw_basis.z # Facing down the runway
    var right := rw_basis.x
    var length: float = float(rw.get("length", 620.0))
    var width: float = float(rw.get("width", 44.0))
    # Staggered 2-column echelon near the rear of the runway so the whole team rolls out together
    var lat_mag: float = minf(9.5, width * 0.24)
    var lat_off: float = -lat_mag if (team_slot_idx % 2 == 0) else lat_mag
    var along_back: float = length * 0.42 - float(team_slot_idx) * 28.0
    var base_center: Vector3 = rw.get("center", Vector3.ZERO)
    var pos: Vector3 = base_center - fwd * along_back + right * lat_off + Vector3.UP * GEAR_GROUND_CLEARANCE
    return {"pos": pos, "basis": rw_basis, "name": str(rw.get("name", "AIRFIELD"))}

func _place_on_team_runway(state: Dictionary, pid: int, team: int) -> bool:
    if not _is_tdm_mode():
        return false
    var t := team if (team == 1 or team == 2) else (1 if (pid == 1 or posmod(pid, 2) == 1) else 2)
    state["team"] = t
    if combat_manager and combat_manager.combat_states.has(pid):
        combat_manager.combat_states[pid]["team"] = t
    var slot_idx: int = int(state.get("runway_slot", -1))
    if slot_idx < 0:
        slot_idx = int(_team_runway_slots.get(t, 0))
        _team_runway_slots[t] = slot_idx + 1
        state["runway_slot"] = slot_idx
    var sp := _team_runway_spawn(t, slot_idx)
    if sp.is_empty():
        return false
    var node: Node3D = state.node
    node.position = sp.pos
    node.basis = sp.basis
    state.speed = 0.0
    state.velocity = Vector3.ZERO
    state.throttle = 0.0
    state.throttle_target = 0.0
    state.controls = Vector3.ZERO
    state["gear_deployed"] = true
    state["gear_progress"] = 1.0
    state["on_ground"] = true
    if pid == local_id:
        kbm_throttle = 0.0
        if visuals.has(pid):
            visuals[pid].node.global_position = node.position
            visuals[pid].node.global_basis = node.basis
            visuals[pid].target_position = node.position
            visuals[pid].target_basis = node.basis
            visuals[pid]["gear_deployed"] = true
            visuals[pid]["gear_progress"] = 1.0
            visuals[pid]["on_ground"] = true
            var gn: Node3D = visuals[pid].get("gear")
            if gn and is_instance_valid(gn):
                gn.set_progress(1.0)
        _show_hud_toast("SQUADRON ON RUNWAY · %s" % str(sp.name))
    elif _is_remote_human(pid):
        _send_hud_toast(pid, "SQUADRON ON RUNWAY · %s" % str(sp.name))
    return true

func _is_on_friendly_runway(pos: Vector3, team: int) -> Dictionary:
    var runways := get_team_runways()
    for rw in runways:
        if team > 0 and int(rw.get("team", 1)) != team:
            continue
        var heading: float = float(rw.get("heading", 0.0))
        var rw_basis := Basis(Vector3.UP, heading)
        var half_w: float = float(rw.get("width", 44.0)) * 1.15
        var half_l: float = float(rw.get("length", 620.0)) * 0.62
        var centers: Array = [rw.get("center", Vector3.ZERO)]
        for ec in rw.get("extra_centers", []):
            centers.append(ec)
        for c_var in centers:
            var center: Vector3 = c_var
            if absf(pos.y - center.y) > 12.0:
                continue
            var local_off: Vector3 = rw_basis.inverse() * (pos - center)
            if absf(local_off.x) <= half_w and absf(local_off.z) <= half_l:
                return rw
    return {}

func _coastal_enabled() -> bool:
    return COASTAL_PROFILES.has(active_map_id) and coastal_look != "legacy"

func _coastal_cinematic() -> bool:
    return _coastal_enabled() and coastal_look == "cinematic" and RenderingServer.get_current_rendering_method() == "forward_plus"

func _ensure_storm_rain() -> void:
    if storm_rain != null or camera == null or DisplayServer.get_name() == "headless":
        return
    storm_rain = MeshInstance3D.new()
    storm_rain.name = "Rain"
    storm_rain.mesh = QuadMesh.new()
    storm_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    storm_rain.position.z = -5.0
    var rain_material := ShaderMaterial.new()
    rain_material.shader = preload("res://shaders/storm_rain.gdshader")
    rain_material.render_priority = -2 # Outside the windshield and its wet-glass pass.
    rain_material.set_shader_parameter("rain_intensity", rain_intensity)
    storm_rain.material_override = rain_material
    camera.add_child(storm_rain)

func _compute_weather_intensity(seconds: float) -> float:
    if storm_weather:
        return 1.0
    if _fixed_weather_intensity >= 0.0:
        return clampf(_fixed_weather_intensity, 0.0, 1.0)
    if not dynamic_weather_enabled:
        return 0.0
    var t: float = fposmod(seconds, WEATHER_CYCLE_SECONDS)
    if t < 70.0:
        return 0.0
    elif t < 125.0:
        return smoothstep(70.0, 125.0, t)
    elif t < 205.0:
        return clampf(0.86 + 0.14 * sin((t - 125.0) * 0.19), 0.0, 1.0)
    elif t < 255.0:
        return 1.0 - smoothstep(205.0, 255.0, t)
    return 0.0

func _apply_weather_and_time_presets(wx_idx: int, tod_idx: int) -> void:
    weather_preset = clampi(wx_idx, 0, WEATHER_PRESET_NAMES.size() - 1)
    time_of_day_preset = clampi(tod_idx, 0, TIME_OF_DAY_NAMES.size() - 1)
    match weather_preset:
        0: # DYNAMIC
            dynamic_weather_enabled = true
            storm_weather = false
            _fixed_weather_intensity = -1.0
        1: # CLEAR
            dynamic_weather_enabled = false
            storm_weather = false
            _fixed_weather_intensity = 0.0
        2: # OVERCAST
            dynamic_weather_enabled = false
            storm_weather = false
            _fixed_weather_intensity = 0.48
        3: # RAINSTORM
            dynamic_weather_enabled = false
            storm_weather = true
            _fixed_weather_intensity = 1.0
    if time_of_day_preset > 0:
        sky_clock = float(TIME_OF_DAY_CLOCKS[time_of_day_preset])
    if map_weather_select and map_weather_select.selected != weather_preset:
        map_weather_select.selected = weather_preset
    if map_time_select and map_time_select.selected != time_of_day_preset:
        map_time_select.selected = time_of_day_preset
    _weather_was_raining = false
    if sky_material != null and sky_environment != null and sun_light != null:
        _set_sky_time(sky_clock)

func _apply_dynamic_weather_visuals() -> void:
    var wx: float = 1.0 if storm_weather else clampf(weather_intensity, 0.0, 1.0)
    rain_intensity = 1.0 if storm_weather else smoothstep(0.35, 0.78, wx)
    var editor_hidden: bool = (editor == null or not editor.visible)
    if rain_intensity > 0.01:
        _ensure_storm_rain()
        if storm_rain != null:
            storm_rain.visible = editor_hidden
            var rmat := storm_rain.material_override as ShaderMaterial
            if rmat != null:
                rmat.set_shader_parameter("rain_intensity", rain_intensity)
    elif storm_rain != null:
        storm_rain.visible = false
    if visuals.has(local_id):
        var ck = visuals[local_id].get("cockpit")
        if ck != null and is_instance_valid(ck) and ck.has_method("set_rain_intensity"):
            ck.set_rain_intensity(rain_intensity)
    # Smoothly blend fog density & depth between clear coastal profile and storm haze
    if sky_environment != null:
        var enhanced := _coastal_enabled()
        var profile: Dictionary = COASTAL_PROFILES.get(active_map_id, {})
        var base_begin: float = float(profile.get("begin", 1400.0))
        var base_end: float = float(profile.get("end", 8500.0))
        var base_density: float = float(profile.get("density", 0.0)) if enhanced else 1.0
        sky_environment.fog_depth_begin = lerpf(base_begin, 450.0, wx)
        sky_environment.fog_depth_end = lerpf(base_end, base_end * 0.62, wx)
        sky_environment.fog_density = lerpf(base_density, 0.64, wx)
        sky_environment.fog_enabled = (enhanced or wx > 0.05) and editor_hidden
    # Subtle weather-front HUD toasts during active matches
    if dynamic_weather_enabled and session_phase == SessionPhase.IN_MATCH and not is_dedicated:
        if not _weather_was_raining and rain_intensity >= 0.25:
            _weather_was_raining = true
            _send_hud_toast(local_id, "WEATHER FRONT APPROACHING — RAIN SQUALL")
        elif _weather_was_raining and rain_intensity <= 0.04:
            _weather_was_raining = false
            _send_hud_toast(local_id, "WEATHER CLEARING — VISIBILITY IMPROVING")

func _update_coastal_haze() -> void:
    var wx: float = 1.0 if storm_weather else clampf(weather_intensity, 0.0, 1.0)
    var enabled := (_coastal_enabled() or wx > 0.05) and (editor == null or not editor.visible)
    if sky_environment.fog_enabled != enabled:
        sky_environment.fog_enabled = enabled
    var low_clouds := get_node_or_null("LowClouds") as Node3D
    if low_clouds != null:
        low_clouds.visible = enabled
    if storm_rain != null:
        storm_rain.visible = enabled and rain_intensity > 0.01

func _rebuild_low_clouds() -> void:
    var existing := get_node_or_null("LowClouds")
    if existing != null:
        remove_child(existing)
        existing.free()
    if not _coastal_enabled():
        return
    var banks: Array = LOW_CLOUD_BANKS.get(active_map_id, [])
    if banks.is_empty():
        return
    if low_cloud_material == null:
        low_cloud_material = ShaderMaterial.new()
        low_cloud_material.shader = load("res://shaders/low_clouds.gdshader")
    # Each puff uses 3 crossed quads (1 horizontal + 2 tilted crossed) at two vertical heights for crisp 3D volume.
    var total_quads := 0
    for bank in banks:
        total_quads += int(bank["count"]) * 3
    var clouds := MultiMeshInstance3D.new()
    clouds.name = "LowClouds"
    clouds.material_override = low_cloud_material
    clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var quad := QuadMesh.new()
    quad.size = Vector2.ONE
    var instances := MultiMesh.new()
    instances.transform_format = MultiMesh.TRANSFORM_3D
    instances.use_custom_data = true
    instances.mesh = quad
    instances.instance_count = total_quads
    var rng := RandomNumberGenerator.new()
    rng.seed = active_map_id.hash() ^ 0x51C0A57
    var idx := 0
    for bank in banks:
        var center: Vector3 = bank["center"]
        var spread: Vector2 = bank["spread"]
        var h_span: float = float(bank["h_span"])
        var base_scale: float = float(bank["scale"])
        var puff_count: int = int(bank["count"])
        for p in puff_count:
            # Distribute puffs organically around bank center with denser core and feathered perimeter.
            var angle := rng.randf_range(0.0, TAU)
            var radius := sqrt(rng.randf())
            var off_x := cos(angle) * spread.x * radius
            var off_z := sin(angle) * spread.y * radius
            var upper_tier := p >= (puff_count / 2)
            var off_y := rng.randf_range(0.15 * h_span, h_span) if upper_tier else rng.randf_range(-0.45 * h_span, 0.25 * h_span)
            var puff_pos := center + Vector3(off_x, off_y, off_z)
            var s := base_scale * rng.randf_range(0.72, 1.28) * (1.0 - 0.22 * radius)
            var yaw := rng.randf_range(0.0, TAU)
            var seed_val := rng.randf_range(0.0, 100.0)
            var layer_lit := 0.85 if upper_tier else 0.30
            var alpha_scale := lerpf(1.0, 0.68, radius)
            # 1) Horizontal cap quad
            var horiz := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI / 2.0) * Basis.from_scale(Vector3(s, s * 0.78, 1.0))
            instances.set_instance_transform(idx, Transform3D(horiz, puff_pos))
            instances.set_instance_custom_data(idx, Color(seed_val, layer_lit, alpha_scale, 1.0))
            idx += 1
            # 2) First crossed vertical-tilted quad (gives silhouette thickness from oblique/downward flight angles)
            var tilt_a := Basis(Vector3.UP, yaw + 0.35) * Basis(Vector3.RIGHT, rng.randf_range(-0.42, 0.42)) * Basis.from_scale(Vector3(s * 0.88, s * 0.36, 1.0))
            instances.set_instance_transform(idx, Transform3D(tilt_a, puff_pos + Vector3(0.0, -s * 0.04, 0.0)))
            instances.set_instance_custom_data(idx, Color(seed_val + 17.3, clampf(layer_lit - 0.12, 0.0, 1.0), alpha_scale * 0.82, 1.0))
            idx += 1
            # 3) Second crossed vertical-tilted quad (~90 deg from first)
            var tilt_b := Basis(Vector3.UP, yaw + 1.92) * Basis(Vector3.RIGHT, rng.randf_range(-0.42, 0.42)) * Basis.from_scale(Vector3(s * 0.84, s * 0.34, 1.0))
            instances.set_instance_transform(idx, Transform3D(tilt_b, puff_pos + Vector3(0.0, -s * 0.06, 0.0)))
            instances.set_instance_custom_data(idx, Color(seed_val + 31.7, clampf(layer_lit - 0.18, 0.0, 1.0), alpha_scale * 0.78, 1.0))
            idx += 1
    clouds.multimesh = instances
    clouds.set_meta("map_id", active_map_id)
    clouds.set_meta("bank_count", banks.size())
    clouds.visible = editor == null or not editor.visible
    add_child(clouds)

func _apply_coastal_look() -> void:
    var enhanced := _coastal_enabled()
    var use_coastal_sky := enhanced or storm_weather
    var cinematic := _coastal_cinematic()
    var profile: Dictionary = COASTAL_PROFILES.get(active_map_id, {})
    _update_coastal_haze()
    sky_environment.fog_mode = Environment.FOG_MODE_DEPTH
    sky_environment.fog_depth_end = float(profile.get("end", 8500.0))
    sky_environment.fog_depth_begin = float(profile.get("begin", 1400.0))
    sky_environment.fog_depth_curve = 1.35
    sky_environment.fog_density = float(profile.get("density", 0.0)) if enhanced else 1.0
    sky_environment.fog_sky_affect = 0.0 if use_coastal_sky else 1.0
    if storm_weather:
        sky_environment.fog_depth_begin = 450.0
        sky_environment.fog_depth_end = sky_environment.fog_depth_end * 0.62
        sky_environment.fog_density = 0.64
    sky_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if enhanced else Environment.REFLECTION_SOURCE_BG
    # Forward+ Vulkan AAA visual stack: full HDR AgX gamut, multi-tap bloom, real SSR water reflections, volumetric fog & SSAO.
    var is_fp := RenderingServer.get_current_rendering_method() == "forward_plus"
    var vid_s: Dictionary = video_panel.settings if (video_panel and "settings" in video_panel) else {}
    sky_environment.tonemap_mode = Environment.TONE_MAPPER_AGX if (cinematic or is_fp) else Environment.TONE_MAPPER_FILMIC
    sky_environment.tonemap_exposure = 1.06 if is_fp else 1.0
    sky_environment.tonemap_white = 8.0 if is_fp else 1.0
    sky_environment.adjustment_enabled = is_fp
    sky_environment.adjustment_saturation = 1.12
    sky_environment.adjustment_contrast = 1.04
    sky_environment.glow_enabled = (cinematic or is_fp) and bool(vid_s.get("bloom", true))
    sky_environment.glow_bloom = 0.16 if is_fp else 0.0
    sky_environment.glow_intensity = 0.32 if is_fp else 0.14
    sky_environment.glow_hdr_threshold = 1.00 if is_fp else 1.15
    sky_environment.glow_hdr_scale = 2.0
    sky_environment.glow_hdr_luminance_cap = 12.0
    sky_environment.set_glow_level(0, 0.35)
    sky_environment.set_glow_level(1, 0.55)
    sky_environment.set_glow_level(2, 0.45)
    sky_environment.set_glow_level(3, 0.25)
    sky_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
    sky_environment.ssr_enabled = is_fp and bool(vid_s.get("ssr", true))
    sky_environment.ssr_max_steps = 48
    sky_environment.ssr_fade_in = 0.15
    sky_environment.ssr_fade_out = 2.2
    sky_environment.ssr_depth_tolerance = 0.45
    sky_environment.ssao_enabled = is_fp and bool(vid_s.get("shadows", true))
    sky_environment.ssao_radius = 1.5
    sky_environment.ssao_intensity = 1.35
    sky_environment.volumetric_fog_enabled = is_fp and bool(vid_s.get("volumetric_fog", true))
    sky_environment.volumetric_fog_density = 0.0014
    sky_environment.volumetric_fog_albedo = Color("c8deea")
    sky_environment.volumetric_fog_anisotropy = 0.65
    sky_environment.volumetric_fog_length = 420.0
    sky_environment.volumetric_fog_sky_affect = 0.0
    # Crisp 4-split cascaded shadows for cockpit, wings, and nearby buildings/canyons.
    sun_light.directional_shadow_max_distance = 750.0 if is_fp else 500.0
    if use_coastal_sky and coastal_sky == null:
        coastal_sky = ShaderMaterial.new()
        coastal_sky.shader = load("res://shaders/coastal_sky.gdshader")
    sky_environment.sky.sky_material = coastal_sky if use_coastal_sky else sky_material
    sky_environment.sky.radiance_size = Sky.RADIANCE_SIZE_128 if use_coastal_sky else Sky.RADIANCE_SIZE_256
    sky_environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if use_coastal_sky else Sky.PROCESS_MODE_AUTOMATIC
    get_node("CloudField").visible = not enhanced
    _rebuild_low_clouds()
    for path in ["CoastalWater", "CityWorld/WaterPlane"]:
        var water := get_node_or_null(path) as MeshInstance3D
        if water == null or not (water.material_override is ShaderMaterial):
            continue
        var mat := water.material_override as ShaderMaterial
        if mat.shader == null or mat.shader.resource_path not in ["res://shaders/water.gdshader", "res://shaders/water_realistic.gdshader"]:
            continue
        var active := enhanced and water.visible
        mat.set_shader_parameter("coastal_reflection", active)
        mat.set_shader_parameter("coastal_waves", float(profile.get("waves", 1.0)) if active else 1.0)

func _update_edge_fog() -> void:
    get_node("EdgeFog").visible = editor == null or not editor.visible
    _update_coastal_haze()

func _make_edge_fog() -> void:
    var walls := Node3D.new()
    walls.name = "EdgeFog"
    add_child(walls)
    var material := ShaderMaterial.new()
    material.shader = load("res://shaders/edge_fog.gdshader")
    for i in 12:
        var wall := MeshInstance3D.new()
        wall.mesh = QuadMesh.new()
        wall.material_override = material
        wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        walls.add_child(wall)
    _place_edge_fog()

func _place_edge_fog() -> void:
    var walls := get_node_or_null("EdgeFog")
    if walls == null:
        return
    var bounds := _map_bounds()
    # Three light layers extend inward from each edge; none follows the camera.
    for i in 12:
        var wall: MeshInstance3D = walls.get_child(i)
        var edge := i % 4
        var along_x := edge < 2
        var side := -1.0 if edge % 2 == 0 else 1.0
        var inset := float(i / 4) * 250.0
        wall.position = Vector3(0.0, 100.0, side * (bounds.y - inset)) if along_x else Vector3(side * (bounds.x - inset), 100.0, 0.0)
        wall.rotation.y = 0.0 if along_x else PI / 2.0
        wall.scale = Vector3(2.0 * (bounds.x if along_x else bounds.y), 4200.0, 1.0)

func _material(color: Color, roughness: float, glow := false) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = roughness
    if glow:
        mat.emission_enabled = true
        mat.emission = color * 0.6
    return mat

func _make_clouds() -> void:
    var clouds := MultiMeshInstance3D.new()
    clouds.name = "CloudField"
    cloud_material = ShaderMaterial.new()
    cloud_material.shader = load("res://shaders/clouds.gdshader")
    clouds.material_override = cloud_material
    var quad := QuadMesh.new()
    quad.size = Vector2.ONE
    var instances := MultiMesh.new()
    instances.transform_format = MultiMesh.TRANSFORM_3D
    instances.mesh = quad
    instances.instance_count = 96
    var rng := RandomNumberGenerator.new()
    rng.seed = 49282
    for i in instances.instance_count:
        var size := rng.randf_range(520.0, 1050.0)
        var basis := Basis(Vector3.RIGHT, -PI / 2.0) * Basis.from_scale(Vector3(size, size * 0.72, 1.0))
        var position := Vector3(rng.randf_range(-9000.0, 9000.0), rng.randf_range(1250.0, 1750.0), rng.randf_range(-9000.0, 9000.0))
        instances.set_instance_transform(i, Transform3D(basis, position))
    clouds.multimesh = instances
    add_child(clouds)

func _make_stars(seconds: float) -> Image:
    var image := Image.create(2048, 1024, false, Image.FORMAT_RGBA8)
    image.fill(Color.BLACK)
    var rng := RandomNumberGenerator.new()
    rng.seed = 42719
    for star in 2600:
        var x := rng.randi_range(2, 2045)
        var y := rng.randi_range(16, 480)
        var brightness := pow(rng.randf(), 2.2) * smoothstep(490.0, 370.0, float(y))
        var temperature := rng.randf()
        brightness *= 0.86 + 0.14 * sin(seconds * rng.randf_range(0.4, 1.2) + rng.randf_range(0.0, TAU))
        var tint := Color(1.0, lerpf(0.73, 0.96, temperature), lerpf(0.62, 1.0, temperature)) if temperature < 0.55 else Color(lerpf(0.80, 1.0, temperature), 0.90, 1.0)
        image.set_pixel(x, y, Color(tint.r * brightness, tint.g * brightness, tint.b * brightness))
        if brightness > 0.6:
            for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
                image.set_pixelv(Vector2i(x, y) + offset, Color(tint.r * brightness * 0.16, tint.g * brightness * 0.16, tint.b * brightness * 0.16))
    return image

func _set_sky_time(seconds: float) -> void:
    sky_clock = fposmod(seconds, SKY_CYCLE_SECONDS)
    if time_of_day_preset == 0:
        weather_clock = fposmod(sky_clock, WEATHER_CYCLE_SECONDS)
    weather_intensity = _compute_weather_intensity(weather_clock)
    var wx: float = 1.0 if storm_weather else weather_intensity
    var segment := sky_clock / (SKY_CYCLE_SECONDS / 4.0)
    var index := int(segment)
    var blend := smoothstep(0.25, 0.75, segment - float(index))
    var current: Dictionary = SKY_STOPS[index]
    var next: Dictionary = SKY_STOPS[(index + 1) % 4]
    var star_energy := lerpf(current.stars, next.stars, blend)
    var star_vis := smoothstep(0.22, 0.55, star_energy)
    sky_material.sky_cover_modulate = Color(star_vis, star_vis, star_vis)
    var cloud_colors := [Color("f2f1e9"), Color("e8a498"), Color("35415a"), Color("efb9a5")]
    var cloud_tint: Color = cloud_colors[index].lerp(cloud_colors[(index + 1) % 4], blend)
    cloud_material.set_shader_parameter("tint", cloud_tint.lerp(Color("505e70"), 0.72 * wx))
    if star_energy > 0.0:
        if _star_cover_tex == null:
            _star_cover_tex = ImageTexture.create_from_image(_make_stars(0.0))
        if sky_material.sky_cover != _star_cover_tex:
            sky_material.sky_cover = _star_cover_tex
    sky_material.sky_top_color = Color(current.top).lerp(Color(next.top), blend)
    sky_environment.fog_light_color = Color(current.fog).lerp(Color(next.fog), blend)
    if _coastal_enabled():
        var profile: Dictionary = COASTAL_PROFILES[active_map_id]
        sky_environment.fog_light_color = sky_environment.fog_light_color.lerp(Color(profile["haze"]), (1.0 - star_energy) * 0.24)
    if wx > 0.001:
        sky_material.sky_top_color = sky_material.sky_top_color.lerp(Color("465568"), (1.0 - star_energy) * 0.86 * wx)
        sky_environment.fog_light_color = sky_environment.fog_light_color.lerp(Color("788899"), (1.0 - star_energy) * 0.78 * wx)
    get_node("EdgeFog").get_child(0).material_override.set_shader_parameter("tint", sky_environment.fog_light_color)
    # The sky below the finite ocean must continue the haze, not expose a black strip.
    sky_material.sky_horizon_color = Color(current.horizon).lerp(Color(next.horizon), blend) if _coastal_enabled() else sky_environment.fog_light_color
    sky_material.ground_horizon_color = sky_environment.fog_light_color
    sky_material.ground_bottom_color = sky_environment.fog_light_color
    sky_environment.ambient_light_energy = lerpf(current.ambient, next.ambient, blend) + _lightning_flash * 0.95
    # Crisp sky-blue alpine ambient fill (eliminates muddy dark shadows)
    sky_environment.ambient_light_color = Color("b6d4f0").lerp(Color("6880a8"), star_energy)
    sky_environment.ambient_light_sky_contribution = 1.0 - 0.55 * star_energy
    sun_light.light_color = Color(current.sun_color).lerp(Color(next.sun_color), blend)
    sun_light.light_energy = lerpf(current.sun, next.sun, blend) * lerpf(1.0, 0.33, wx)
    # -390° is the same azimuth as day -30°; no jump at the loop seam.
    var next_yaw: float = -390.0 if index == 3 else next.yaw
    # Color stops may pause; the shadow-casting sun must keep moving throughout.
    var orbit_blend := segment - float(index)
    sun_light.rotation_degrees = Vector3(lerpf(current.pitch, next.pitch, orbit_blend), lerpf(current.yaw, next_yaw, orbit_blend), 0)
    # Update shared coastal sky and low cloud banks using the sun's +Z (toward the light).
    if (_coastal_enabled() or wx > 0.01) and coastal_sky != null:
        var profile: Dictionary = COASTAL_PROFILES.get(active_map_id, {})
        var toward := sun_light.global_basis.z.normalized()
        var warm := (1.0 - smoothstep(0.13, 0.42, absf(toward.y))) * float(profile.get("warmth", 1.0))
        coastal_sky.set_shader_parameter("storm", storm_weather)
        coastal_sky.set_shader_parameter("storm_blend", wx)
        coastal_sky.set_shader_parameter("zenith", sky_material.sky_top_color)
        coastal_sky.set_shader_parameter("haze_tint", sky_environment.fog_light_color)
        coastal_sky.set_shader_parameter("sun_dir", toward)
        coastal_sky.set_shader_parameter("sun_tint", sun_light.light_color)
        coastal_sky.set_shader_parameter("sun_gain", smoothstep(-0.04, 0.06, toward.y) * minf(sun_light.light_energy * 2.3, 1.2))
        coastal_sky.set_shader_parameter("twilight", warm)
        coastal_sky.set_shader_parameter("cloud_fill", lerpf(1.0, 0.10, star_energy))
        coastal_sky.set_shader_parameter("star_map", sky_material.sky_cover)
        coastal_sky.set_shader_parameter("star_gain", star_energy * (1.0 - wx))
    if _coastal_enabled() and low_cloud_material != null:
        var lit_day := Color("fffaf0").lerp(sun_light.light_color, 0.35).lerp(Color("667487"), wx)
        var lit_night := Color("2b3852")
        var shade_day := Color("7d8ca8").lerp(sky_environment.fog_light_color, 0.35)
        var shade_night := Color("162036")
        low_cloud_material.set_shader_parameter("lit_tint", lit_day.lerp(lit_night, star_energy))
        low_cloud_material.set_shader_parameter("shade_tint", shade_day.lerp(shade_night, star_energy))
        low_cloud_material.set_shader_parameter("haze_tint", sky_environment.fog_light_color)
        low_cloud_material.set_shader_parameter("cloud_opacity", lerpf(lerpf(0.42, 0.55, wx), 0.24, star_energy))
    _apply_dynamic_weather_visuals()

func _valid_course(points: Array, minimum := 2, map_id: String = "") -> bool:
    var id := active_map_id if map_id.is_empty() else map_id
    if id not in CityMaps.IDS:
        return false
    var bounds := Vector2(6800, 6800)
    var radius := GATE_RADIUS
    if id != "big_sur":
        var metadata := CityMaps.metadata(id)
        if metadata.is_empty():
            return false
        bounds = Vector2(metadata.bounds[0], metadata.bounds[1])
        radius = float(metadata.gate_radius)
    if points.size() < minimum or points.size() > 32:
        return false
    for i in points.size():
        if not (points[i] is Vector3):
            return false
        var point: Vector3 = points[i]
        if not point.is_finite() or absf(point.x) > bounds.x or absf(point.z) > bounds.y or point.y < (60.0 if id == "big_sur" else 0.0) or point.y > 1900:
            return false
        for j in i:
            if point.distance_to(points[j]) < radius * 2.0:
                return false
    return true

func _set_course(points: Array, editing := false) -> bool:
    if not _valid_course(points, 0 if editing else 2):
        return false
    if regular_gate_material == null:
        regular_gate_material = _material(Color("3f7f89"), 0.65)
        active_gate_material = _material(Color("ffc063"), 0.28, true)
        active_gate_material.emission_energy_multiplier = 1.2
        active_gate_material.disable_fog = true # Keep the next checkpoint readable through the mist.
    gates.assign(points)
    var i := 0
    while has_node("RaceGate_%d" % i):
        var old := get_node("RaceGate_%d" % i) as MeshInstance3D
        if i >= gates.size():
            remove_child(old)
            old.queue_free()
        else:
            old.position = gates[i]
            var existing_torus := old.mesh as TorusMesh
            existing_torus.inner_radius = _gate_radius() * 0.8
            existing_torus.outer_radius = _gate_radius() * 0.92

        i += 1
    for index in range(i, gates.size()):
        var ring := MeshInstance3D.new()
        ring.name = "RaceGate_%d" % index
        var torus := TorusMesh.new()
        torus.inner_radius = _gate_radius() * 0.8
        torus.outer_radius = _gate_radius() * 0.92
        ring.mesh = torus
        ring.material_override = regular_gate_material

        ring.position = gates[index]
        ring.rotation_degrees.x = 90
        ring.visible = (active_game_mode == GameMode.GATE_RACE) or (editor != null and editor.visible)
        add_child(ring)
    # Orient each race ring along its horizontal course tangent so pilots fly cleanly through it.
    for g_idx in gates.size():
        var rnode := get_node_or_null("RaceGate_%d" % g_idx) as MeshInstance3D
        if rnode == null:
            continue
        var tangent := Vector3.FORWARD
        if gates.size() >= 2:
            var prev_pt: Vector3 = gates[(g_idx - 1 + gates.size()) % gates.size()]
            var next_pt: Vector3 = gates[(g_idx + 1) % gates.size()]
            var delta_v := Vector3(next_pt.x - prev_pt.x, 0.0, next_pt.z - prev_pt.z)
            if delta_v.length_squared() < 1.0:
                delta_v = Vector3(next_pt.x - gates[g_idx].x, 0.0, next_pt.z - gates[g_idx].z)
            if delta_v.length_squared() >= 1.0:
                tangent = delta_v.normalized()
        var yaw := atan2(-tangent.x, -tangent.z)
        rnode.rotation = Vector3(PI * 0.5, yaw, 0.0)
    active_gate = -2
    _highlight_gate(-1 if editing else 0)
    if not editing:
        _update_map_speed()
    _update_race_gates_visibility()
    return true

func _highlight_gate(index: int) -> void:
    var editor_open: bool = (editor != null and editor.visible)
    if active_game_mode != GameMode.GATE_RACE and not editor_open:
        for i in gates.size():
            if has_node("RaceGate_%d" % i):
                get_node("RaceGate_%d" % i).visible = false
        return
    if editor_open:
        var sel_idx: int = int(editor.selected)
        for i in gates.size():
            if has_node("RaceGate_%d" % i):
                var gnode := get_node("RaceGate_%d" % i) as MeshInstance3D
                gnode.visible = true
                gnode.material_override = active_gate_material if i == sel_idx else regular_gate_material
        return
    if index == active_gate:
        return
    active_gate = index
    for i in gates.size():
        if has_node("RaceGate_%d" % i):
            get_node("RaceGate_%d" % i).visible = true
            get_node("RaceGate_%d" % i).material_override = active_gate_material if i == index else regular_gate_material

func _update_race_gates_visibility() -> void:
    var editor_open: bool = (editor != null and editor.visible)
    var show_gates: bool = (active_game_mode == GameMode.GATE_RACE) or editor_open
    for i in gates.size():
        if has_node("RaceGate_%d" % i):
            var gnode := get_node("RaceGate_%d" % i) as MeshInstance3D
            gnode.visible = show_gates
            if editor_open:
                gnode.material_override = active_gate_material if i == int(editor.selected) else regular_gate_material

func _highlight_snapshot_gate(states: Dictionary) -> void:
    if active_game_mode != GameMode.GATE_RACE:
        _highlight_gate(-1)
        return
    if states.has(local_id):
        var state: Dictionary = states[local_id]
        _highlight_gate(int(state.get("g", 0)) if int(state.get("w", 0)) == 0 else -1)

func _load_course() -> bool:
    var points := _read_course(active_map_id)
    return _set_course(points) if not points.is_empty() else false

func _read_course(map_id: String, slot: String = "") -> Array:
    if map_id not in CityMaps.IDS:
        return []
    var s := active_course_slot if slot.is_empty() else slot
    return CourseStorage.read_course(map_id, Callable(self, "_valid_course"), s)

func _save_course(slot: String = "") -> bool:
    var s := active_course_slot if slot.is_empty() else slot
    return CourseStorage.save_course(active_map_id, gates, Callable(self, "_valid_course"), s)

func _ensure_terrain_collision() -> void:
    if active_map_id == "big_sur":
        if not _is_map_ready("big_sur"):
            _select_map("big_sur", false)
        if has_node("AlephTerrain"):
            var mesh := get_node("AlephTerrain").get_child(0) as MeshInstance3D
            if mesh.find_children("*", "StaticBody3D", false, false).is_empty():
                mesh.create_trimesh_collision()

func _init_ui_hover_feedback(layer: CanvasLayer) -> void:
    if is_dedicated or DisplayServer.get_name() == "headless":
        return
    if _ui_hover_player == null:
        _ui_hover_player = AudioStreamPlayer.new()
        _ui_hover_player.name = "UIHoverClickPlayer"
        var stream := load("res://audio/ui_hover_click.wav") as AudioStream
        if stream:
            _ui_hover_player.stream = stream
        _ui_hover_player.volume_db = -9.5
        _ui_hover_player.max_polyphony = 3
        add_child(_ui_hover_player)
    if not get_tree().node_added.is_connected(_on_tree_node_added_for_ui_hover):
        get_tree().node_added.connect(_on_tree_node_added_for_ui_hover)
    if layer:
        for child in layer.find_children("*", "BaseButton", true, false):
            _wire_ui_button_hover(child)

func _on_tree_node_added_for_ui_hover(node: Node) -> void:
    if _ui_layer != null and node is BaseButton and _ui_layer.is_ancestor_of(node):
        _wire_ui_button_hover(node)

func _wire_ui_button_hover(node: Node) -> void:
    var btn := node as BaseButton
    if btn == null or btn.get_meta("_ui_hover_wired", false):
        return
    btn.set_meta("_ui_hover_wired", true)
    if btn.mouse_default_cursor_shape == Control.CURSOR_ARROW:
        btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    btn.mouse_entered.connect(func():
        if is_instance_valid(btn) and btn.is_visible_in_tree() and not btn.disabled:
            _play_ui_hover_click(false)
    )
    btn.focus_entered.connect(func():
        if is_instance_valid(btn) and btn.is_visible_in_tree() and not btn.disabled:
            _play_ui_hover_click(true)
    )
    btn.pressed.connect(func():
        if is_instance_valid(btn) and btn.is_visible_in_tree() and not btn.disabled:
            _play_ui_confirm_click()
    )

func _play_ui_confirm_click() -> void:
    if _ui_hover_player != null and _ui_hover_player.stream != null:
        _ui_hover_player.pitch_scale = 1.24
        _ui_hover_player.play()

func _play_ui_hover_click(from_focus: bool = false) -> void:
    var now_ms := Time.get_ticks_msec()
    if now_ms - _ui_hover_last_ms < 42:
        return
    _ui_hover_last_ms = now_ms
    if _ui_hover_player != null and _ui_hover_player.stream != null:
        _ui_hover_player.pitch_scale = randf_range(0.97, 1.03)
        _ui_hover_player.play()
    if from_focus and controller_panel and controller_panel.active_device >= 0 and Input.get_connected_joypads().has(controller_panel.active_device):
        Input.start_joy_vibration(controller_panel.active_device, 0.08, 0.0, 0.018)

func _make_ui() -> void:
    var layer := CanvasLayer.new()
    _ui_layer = layer
    add_child(layer)
    _init_ui_hover_feedback(layer)
    menu = Control.new()
    menu.name = "TitleScreen"
    menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(menu)
    var reel_bg := ColorRect.new()
    reel_bg.name = "MenuBackdrop"
    reel_bg.color = Color("08111c")
    reel_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    reel_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    menu.add_child(reel_bg)
    if DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://textures/menu_reel.ogv"):
        var reel_stream := load("res://textures/menu_reel.ogv") as VideoStream
        if reel_stream:
            menu_reel_player = VideoStreamPlayer.new()
            menu_reel_player.name = "MenuReelPlayer"
            menu_reel_player.stream = reel_stream
            menu_reel_player.expand = true
            menu_reel_player.loop = true
            menu_reel_player.volume_db = -80.0
            menu_reel_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
            menu_reel_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
            menu.add_child(menu_reel_player)
    var gradient := Gradient.new()
    gradient.offsets = PackedFloat32Array([0.0, 0.48, 0.79, 1.0])
    gradient.colors = PackedColorArray([Color("0a142100"), Color("0a14211c"), Color("0a1421db"), Color("0a1421fa")])
    var shade := GradientTexture2D.new()
    shade.gradient = gradient
    shade.width = 256
    shade.height = 1
    var veil := TextureRect.new()
    veil.texture = shade
    veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
    menu.add_child(veil)
    var theme := Theme.new()
    theme.default_font_size = 19
    var idle := StyleBoxFlat.new()
    idle.bg_color = Color("17273a")
    idle.border_color = Color("394b60")
    idle.set_border_width_all(1)
    idle.set_corner_radius_all(6)
    idle.set_content_margin_all(6)
    idle.content_margin_left = 15
    idle.content_margin_right = 15
    var hover := idle.duplicate() as StyleBoxFlat
    hover.bg_color = Color("263e55")
    hover.border_color = Color("8ba9c2")
    var pressed_sb := hover.duplicate() as StyleBoxFlat
    pressed_sb.bg_color = Color("314c63")
    pressed_sb.border_color = Color("8ba9c2")
    var focus_sb := idle.duplicate() as StyleBoxFlat
    focus_sb.draw_center = false
    focus_sb.border_color = Color(0.949, 0.788, 0.506, 0.0)
    focus_sb.set_border_width_all(2)
    _menu_focus_sb = focus_sb
    _menu_theme = theme
    var line_edit_focus_sb := focus_sb.duplicate() as StyleBoxFlat
    line_edit_focus_sb.border_color = Color("f2c981")
    var disabled := idle.duplicate() as StyleBoxFlat
    disabled.bg_color = Color("111d2c")
    disabled.border_color = Color("28394b")
    for widget in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
        theme.set_stylebox("focus", widget, focus_sb)
        theme.set_color("font_color", widget, Color("ecf2fa"))
        theme.set_color("font_hover_color", widget, Color.WHITE)
        theme.set_color("font_pressed_color", widget, Color.WHITE)
        theme.set_color("font_hover_pressed_color", widget, Color.WHITE)
        theme.set_color("font_focus_color", widget, Color("ecf2fa"))
        theme.set_color("font_disabled_color", widget, Color("a2aebd"))
    for widget in ["Button", "OptionButton"]:
        theme.set_stylebox("normal", widget, idle)
        theme.set_stylebox("hover", widget, hover)
        theme.set_stylebox("pressed", widget, pressed_sb)
        theme.set_stylebox("disabled", widget, disabled)
    var field := idle.duplicate() as StyleBoxFlat
    field.bg_color = Color("0f1a29")
    theme.set_stylebox("normal", "LineEdit", field)
    theme.set_stylebox("read_only", "LineEdit", disabled)
    theme.set_stylebox("focus", "LineEdit", line_edit_focus_sb)
    theme.set_color("font_placeholder_color", "LineEdit", Color("aab8c9"))
    theme.set_stylebox("panel", "PopupMenu", field)
    theme.set_stylebox("hover", "PopupMenu", hover)
    theme.set_constant("v_separation", "PopupMenu", 9)
    theme.set_constant("arrow_margin", "OptionButton", 12)
    theme.set_stylebox("panel", "ItemList", field)
    theme.set_stylebox("focus", "ItemList", focus_sb)
    theme.set_stylebox("selected", "ItemList", pressed_sb)
    theme.set_stylebox("selected_focus", "ItemList", pressed_sb)
    theme.set_type_variation("PrimaryMenuButton", "Button")
    for state in ["normal", "hover", "pressed"]:
        var primary := idle.duplicate() as StyleBoxFlat
        primary.bg_color = Color("36495c" if state == "normal" else "445970")
        primary.border_color = Color("cfa768" if state == "normal" else "ffe3af")
        theme.set_stylebox(state, "PrimaryMenuButton", primary)
    menu.theme = theme
    var hud := PanelContainer.new()
    hud.position = Vector2(18, 10)
    layer.add_child(hud)
    status = Label.new()
    status.add_theme_font_size_override("font_size", 19)
    hud.add_child(status)
    status.text = "Select a plane and host or join."
    status.visible = false
    boundary_warning = Label.new()
    boundary_warning.set_anchors_preset(Control.PRESET_CENTER_TOP)
    boundary_warning.offset_left = -300
    boundary_warning.offset_right = 300
    boundary_warning.offset_top = 52
    boundary_warning.offset_bottom = 90
    boundary_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    boundary_warning.add_theme_font_size_override("font_size", 26)
    boundary_warning.add_theme_color_override("font_color", Color("ffdc85"))
    boundary_warning.add_theme_color_override("font_outline_color", Color.BLACK)
    boundary_warning.add_theme_constant_override("outline_size", 5)
    layer.add_child(boundary_warning)
    boundary_warning.hide()
    _speed_blur_rect = ColorRect.new()
    _speed_blur_rect.name = "SpeedBlurOverlay"
    _speed_blur_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _speed_blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    if ResourceLoader.exists("res://shaders/speed_blur.gdshader"):
        _speed_blur_mat = ShaderMaterial.new()
        _speed_blur_mat.shader = load("res://shaders/speed_blur.gdshader")
        _speed_blur_mat.set_shader_parameter("intensity", 0.0)
        _speed_blur_rect.material = _speed_blur_mat
    _speed_blur_rect.visible = false
    layer.add_child(_speed_blur_rect)
    combat_hud = CombatHUD.new()
    combat_hud.name = "CombatHUD"
    combat_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    combat_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(combat_hud)
    combat_hud.hide()
    scoreboard_panel = PanelContainer.new()
    scoreboard_panel.name = "Scoreboard"
    scoreboard_panel.set_anchors_preset(Control.PRESET_CENTER)
    scoreboard_panel.offset_left = -490
    scoreboard_panel.offset_right = 490
    scoreboard_panel.offset_top = -220
    scoreboard_panel.offset_bottom = 220
    var sb_box := StyleBoxFlat.new()
    sb_box.bg_color = Color(0.02, 0.05, 0.09, 0.94)
    sb_box.border_width_left = 2
    sb_box.border_width_top = 2
    sb_box.border_width_right = 2
    sb_box.border_width_bottom = 2
    sb_box.border_color = Color("efc87f")
    sb_box.corner_radius_top_left = 6
    sb_box.corner_radius_top_right = 6
    sb_box.corner_radius_bottom_left = 6
    sb_box.corner_radius_bottom_right = 6
    sb_box.content_margin_left = 24
    sb_box.content_margin_right = 24
    sb_box.content_margin_top = 18
    sb_box.content_margin_bottom = 18
    scoreboard_panel.add_theme_stylebox_override("panel", sb_box)
    scoreboard_label = Label.new()
    scoreboard_label.name = "ScoreboardText"
    var mono_font := SystemFont.new()
    mono_font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "DejaVu Sans Mono", "Liberation Mono"])
    scoreboard_label.add_theme_font_override("font", mono_font)
    scoreboard_label.add_theme_font_size_override("font_size", 13)
    scoreboard_label.add_theme_color_override("font_color", Color("f4f1e7"))
    scoreboard_panel.add_child(scoreboard_label)
    scoreboard_panel.hide()
    layer.add_child(scoreboard_panel)
    kill_feed_container = VBoxContainer.new()
    kill_feed_container.name = "KillFeedContainer"
    kill_feed_container.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    kill_feed_container.anchor_left = 1.0
    kill_feed_container.anchor_right = 1.0
    kill_feed_container.anchor_top = 0.0
    kill_feed_container.anchor_bottom = 0.0
    kill_feed_container.offset_left = -400
    kill_feed_container.offset_right = -20
    kill_feed_container.offset_top = 264
    kill_feed_container.offset_bottom = 520
    kill_feed_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
    kill_feed_container.add_theme_constant_override("separation", 6)
    layer.add_child(kill_feed_container)
    var flight_backdrop := ColorRect.new()
    flight_backdrop.name = "FlightBackdrop"
    flight_backdrop.color = Color(0.012, 0.024, 0.045, 0.66)
    flight_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
    flight_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    flight_backdrop.hide()
    layer.add_child(flight_backdrop)

    var pause_center := CenterContainer.new()
    pause_center.name = "FlightMenuCenter"
    pause_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    pause_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    pause_center.hide()
    layer.add_child(pause_center)

    var pause_panel := PanelContainer.new()
    pause_panel.name = "FlightMenuPanel"
    pause_panel.theme = theme
    pause_panel.custom_minimum_size = Vector2(430, 0)
    var pause_style := StyleBoxFlat.new()
    pause_style.bg_color = Color(0.032, 0.058, 0.098, 0.96)
    pause_style.border_color = Color("efc87f")
    pause_style.set_border_width_all(2)
    pause_style.set_corner_radius_all(10)
    pause_style.content_margin_left = 28
    pause_style.content_margin_right = 28
    pause_style.content_margin_top = 24
    pause_style.content_margin_bottom = 24
    pause_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
    pause_style.shadow_size = 18
    pause_style.shadow_offset = Vector2(0, 6)
    pause_panel.add_theme_stylebox_override("panel", pause_style)
    pause_center.add_child(pause_panel)

    pause_menu = VBoxContainer.new()
    pause_menu.name = "FlightMenu"
    pause_menu.theme = theme
    pause_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    pause_menu.add_theme_constant_override("separation", 10)
    pause_panel.add_child(pause_menu)
    pause_menu.visibility_changed.connect(func():
        pause_center.visible = pause_menu.visible
        flight_backdrop.visible = pause_menu.visible or (kbm_overlay != null and kbm_overlay.visible) or (video_overlay != null and video_overlay.visible)
        if pause_menu.visible:
            pause_menu.get_node("Resume").grab_focus()
    )
    var pause_eyebrow := Label.new()
    pause_eyebrow.text = "TACTICAL PAUSE"
    pause_eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    pause_eyebrow.add_theme_font_size_override("font_size", 11)
    pause_eyebrow.add_theme_color_override("font_color", Color("efc87f"))
    pause_menu.add_child(pause_eyebrow)
    var pause_title := Label.new()
    pause_title.text = "FLIGHT MENU"
    pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    pause_title.add_theme_font_size_override("font_size", 28)
    pause_title.add_theme_color_override("font_color", Color("fff9ed"))
    pause_menu.add_child(pause_title)
    var pause_rule := ColorRect.new()
    pause_rule.custom_minimum_size = Vector2(0, 2)
    pause_rule.color = Color(0.937, 0.784, 0.498, 0.45)
    pause_menu.add_child(pause_rule)
    var pause_spacer := Control.new()
    pause_spacer.custom_minimum_size = Vector2(0, 4)
    pause_menu.add_child(pause_spacer)
    _flow_button(pause_menu, "Resume", "RESUME FLIGHT", _resume_flight)
    var resume_btn := pause_menu.get_node("Resume") as Button
    resume_btn.custom_minimum_size = Vector2(0, 44)
    var resume_normal := StyleBoxFlat.new()
    resume_normal.bg_color = Color(0.14, 0.25, 0.36, 0.95)
    resume_normal.border_color = Color("efc87f")
    resume_normal.set_border_width_all(2)
    resume_normal.set_corner_radius_all(5)
    resume_normal.content_margin_left = 14
    resume_normal.content_margin_right = 14
    resume_normal.content_margin_top = 8
    resume_normal.content_margin_bottom = 8
    var resume_hover := resume_normal.duplicate()
    resume_hover.bg_color = Color(0.20, 0.36, 0.50, 0.98)
    resume_hover.border_color = Color("fff2cc")
    resume_btn.add_theme_stylebox_override("normal", resume_normal)
    resume_btn.add_theme_stylebox_override("hover", resume_hover)
    resume_btn.add_theme_stylebox_override("pressed", resume_hover)
    _flow_button(pause_menu, "InputMethodToggle", "INPUT: MOUSE & KEYBOARD", _toggle_primary_input_method)
    pause_input_button = pause_menu.get_node("InputMethodToggle") as Button
    pause_input_button.custom_minimum_size = Vector2(0, 42)
    _flow_button(pause_menu, "KbmKeybinds", "KEYBOARD & MOUSE KEYBINDS", func(): _open_kbm_keybinds(true))
    (pause_menu.get_node("KbmKeybinds") as Button).custom_minimum_size = Vector2(0, 42)
    _flow_button(pause_menu, "VideoSettings", "VIDEO & AUDIO SETTINGS", func(): _open_video_settings(true))
    (pause_menu.get_node("VideoSettings") as Button).custom_minimum_size = Vector2(0, 42)
    pause_plane_row = HBoxContainer.new()
    pause_plane_row.name = "PausePlaneSwapRow"
    pause_plane_row.add_theme_constant_override("separation", 8)
    pause_menu.add_child(pause_plane_row)
    var swap_lbl := Label.new()
    swap_lbl.text = "SWAP JET:"
    swap_lbl.add_theme_font_size_override("font_size", 12)
    swap_lbl.add_theme_color_override("font_color", Color("efc87f"))
    pause_plane_row.add_child(swap_lbl)
    pause_plane_select = OptionButton.new()
    pause_plane_select.name = "PausePlaneSelect"
    pause_plane_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    pause_plane_select.custom_minimum_size.y = 34
    for t_name in TYPES:
        pause_plane_select.add_item(t_name)
    pause_plane_select.item_selected.connect(_on_pause_plane_selected)
    pause_plane_row.add_child(pause_plane_select)
    _flow_button(pause_menu, "PauseManual", "FLIGHT & COMBAT MANUAL", func(): _open_manual_from_pause())
    (pause_menu.get_node("PauseManual") as Button).custom_minimum_size = Vector2(0, 38)
    _flow_button(pause_menu, "PauseSpectate", "SPECTATE LIVE PILOTS", _toggle_local_spectate)
    pause_spectate_btn = pause_menu.get_node("PauseSpectate") as Button
    pause_spectate_btn.custom_minimum_size = Vector2(0, 38)
    _flow_button(pause_menu, "PauseReturnLobby", "RETURN ROOM TO LOBBY", func():
        pause_menu.hide()
        _on_post_match_return_to_lobby()
    )
    pause_return_lobby_btn = pause_menu.get_node("PauseReturnLobby") as Button
    pause_return_lobby_btn.custom_minimum_size = Vector2(0, 38)
    pause_return_lobby_btn.hide()

    # Bottom-left In-Match Squadron Chat Input (toggled via [ENTER] during flight)
    inmatch_chat_input = LineEdit.new()
    inmatch_chat_input.name = "InMatchChatInput"
    inmatch_chat_input.placeholder_text = "Squadron chat... (Enter to send, Esc to cancel)"
    inmatch_chat_input.anchor_left = 0.0
    inmatch_chat_input.anchor_right = 0.0
    inmatch_chat_input.anchor_top = 1.0
    inmatch_chat_input.anchor_bottom = 1.0
    inmatch_chat_input.offset_left = 18
    inmatch_chat_input.offset_right = 440
    inmatch_chat_input.offset_top = -182
    inmatch_chat_input.offset_bottom = -148
    inmatch_chat_input.max_length = 120
    inmatch_chat_input.hide()
    inmatch_chat_input.text_submitted.connect(_on_inmatch_chat_submitted)
    layer.add_child(inmatch_chat_input)
    var leave_rule := ColorRect.new()
    leave_rule.custom_minimum_size = Vector2(0, 1)
    leave_rule.color = Color(0.937, 0.784, 0.498, 0.20)
    pause_menu.add_child(leave_rule)
    _flow_button(pause_menu, "Leave", "LEAVE TO MAIN MENU", _leave_flight)
    var leave_btn := pause_menu.get_node("Leave") as Button
    leave_btn.custom_minimum_size = Vector2(0, 42)
    var leave_normal := StyleBoxFlat.new()
    leave_normal.bg_color = Color(0.22, 0.08, 0.09, 0.90)
    leave_normal.border_color = Color(0.75, 0.30, 0.30, 0.85)
    leave_normal.set_border_width_all(1)
    leave_normal.set_corner_radius_all(5)
    leave_normal.content_margin_left = 14
    leave_normal.content_margin_right = 14
    leave_normal.content_margin_top = 8
    leave_normal.content_margin_bottom = 8
    var leave_hover := leave_normal.duplicate()
    leave_hover.bg_color = Color(0.36, 0.11, 0.13, 0.98)
    leave_hover.border_color = Color(1.0, 0.48, 0.45, 1.0)
    leave_btn.add_theme_stylebox_override("normal", leave_normal)
    leave_btn.add_theme_stylebox_override("hover", leave_hover)
    leave_btn.add_theme_stylebox_override("pressed", leave_hover)
    _flow_button(pause_menu, "QuitDesktop", "QUIT TO DESKTOP", func():
        if leaving:
            return
        await _leave_flight()
        get_tree().quit()
    )
    var pause_quit_btn := pause_menu.get_node("QuitDesktop") as Button
    pause_quit_btn.custom_minimum_size = Vector2(0, 40)
    pause_quit_btn.add_theme_stylebox_override("normal", leave_normal.duplicate())
    pause_quit_btn.add_theme_stylebox_override("hover", leave_hover.duplicate())
    pause_quit_btn.add_theme_stylebox_override("pressed", leave_hover.duplicate())
    pause_menu.hide()

    kbm_overlay = PanelContainer.new()
    kbm_overlay.name = "KbmKeybindsOverlay"
    kbm_overlay.theme = theme
    kbm_overlay.set_anchors_preset(Control.PRESET_CENTER)
    kbm_overlay.offset_left = -330
    kbm_overlay.offset_right = 330
    kbm_overlay.offset_top = -290
    kbm_overlay.offset_bottom = 290
    var kbm_style := StyleBoxFlat.new()
    kbm_style.bg_color = Color(0.03, 0.06, 0.10, 0.96)
    kbm_style.border_color = Color("efc87f")
    kbm_style.set_border_width_all(2)
    kbm_style.set_corner_radius_all(8)
    kbm_style.set_content_margin_all(18)
    kbm_overlay.add_theme_stylebox_override("panel", kbm_style)
    layer.add_child(kbm_overlay)
    kbm_overlay.visibility_changed.connect(func(): flight_backdrop.visible = pause_menu.visible or kbm_overlay.visible or (video_overlay != null and video_overlay.visible))
    kbm_panel = load("res://kbm_controls.gd").new()
    kbm_panel.name = "KbmControls"
    kbm_panel.back_requested.connect(_close_kbm_keybinds)
    kbm_panel.bindings_changed.connect(_sync_mouse_settings)
    kbm_overlay.add_child(kbm_panel)
    _sync_mouse_settings()
    kbm_overlay.hide()

    video_overlay = PanelContainer.new()
    video_overlay.name = "VideoSettingsOverlay"
    video_overlay.theme = theme
    video_overlay.set_anchors_preset(Control.PRESET_CENTER)
    video_overlay.offset_left = -350
    video_overlay.offset_right = 350
    video_overlay.offset_top = -315
    video_overlay.offset_bottom = 315
    video_overlay.add_theme_stylebox_override("panel", kbm_style.duplicate())
    layer.add_child(video_overlay)
    video_overlay.visibility_changed.connect(func(): flight_backdrop.visible = pause_menu.visible or (kbm_overlay != null and kbm_overlay.visible) or video_overlay.visible)
    video_panel = load("res://video_settings.gd").new()
    video_panel.name = "VideoSettings"
    video_panel.back_requested.connect(_close_video_settings)
    video_panel.settings_applied.connect(_on_video_settings_applied)
    video_panel.upload_log_requested.connect(func(): _upload_client_log("manual"))
    video_overlay.add_child(video_panel)
    video_overlay.hide()
    var mast := VBoxContainer.new()
    mast.name = "Mast"
    mast.anchor_left = 1.0
    mast.anchor_right = 1.0
    mast.anchor_top = 0.0
    mast.anchor_bottom = 0.0
    mast.offset_left = -540
    mast.offset_right = -56
    mast.offset_top = 18
    mast.offset_bottom = 176
    mast.mouse_filter = Control.MOUSE_FILTER_IGNORE
    menu.add_child(mast)
    var logo_path := "res://textures/break_lock_logo.png"
    if ResourceLoader.exists(logo_path):
        var logo_rect := TextureRect.new()
        logo_rect.name = "GameLogo"
        logo_rect.texture = load(logo_path)
        logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        logo_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        logo_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
        logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
        mast.add_child(logo_rect)
    var actions := VBoxContainer.new()
    actions.name = "Actions"
    actions.anchor_left = 1.0
    actions.anchor_right = 1.0
    actions.anchor_top = 0.0
    actions.anchor_bottom = 0.0
    actions.offset_left = -540
    actions.offset_right = -56
    actions.offset_top = 184
    actions.add_theme_constant_override("separation", 5)
    menu.add_child(actions)
    var play_button := Button.new()
    play_button.name = "PlayRace"
    play_button.text = "SINGLEPLAYER"
    play_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    play_button.custom_minimum_size.y = 44
    play_button.pressed.connect(func():
        _launch_mode = "singleplayer"
        _open_map()
    )
    actions.add_child(play_button)
    var mp_button := Button.new()
    mp_button.name = "Multiplayer"
    mp_button.text = "MULTIPLAYER"
    mp_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    mp_button.custom_minimum_size.y = 44
    mp_button.pressed.connect(func():
        _launch_mode = "multiplayer"
        _open_mp_choice()
    )
    actions.add_child(mp_button)
    var solo_wso_btn := Button.new()
    solo_wso_btn.name = "SoloWso"
    solo_wso_btn.text = "SOLO WSO (AI PILOT)"
    solo_wso_btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    solo_wso_btn.custom_minimum_size.y = 38
    solo_wso_btn.pressed.connect(func():
        _launch_mode = "solo_wso"
        _open_map()
    )
    actions.add_child(solo_wso_btn)
    _flow_label(actions, "HANGAR & TOOLS", 12)

    # Bottom-left Pilot Callsign / Username card on launch screen (click-focused so PlayRace keeps initial focus)
    var profile_card := PanelContainer.new()
    profile_card.name = "PilotProfileCard"
    profile_card.anchor_left = 0.0
    profile_card.anchor_right = 0.0
    profile_card.anchor_top = 1.0
    profile_card.anchor_bottom = 1.0
    profile_card.offset_left = 48
    profile_card.offset_right = 348
    profile_card.offset_top = -134
    profile_card.offset_bottom = -46
    var prof_style := idle.duplicate() as StyleBoxFlat
    prof_style.bg_color = Color(0.04, 0.08, 0.13, 0.90)
    prof_style.border_color = Color("efc87f")
    prof_style.set_border_width_all(1)
    prof_style.set_corner_radius_all(6)
    prof_style.set_content_margin_all(10)
    profile_card.add_theme_stylebox_override("panel", prof_style)
    menu.add_child(profile_card)
    var prof_box := VBoxContainer.new()
    prof_box.add_theme_constant_override("separation", 4)
    profile_card.add_child(prof_box)
    var prof_lbl := Label.new()
    prof_lbl.text = "PILOT CALLSIGN / USERNAME"
    prof_lbl.add_theme_font_size_override("font_size", 11)
    prof_lbl.add_theme_color_override("font_color", Color("efd19a"))
    prof_box.add_child(prof_lbl)
    username_edit = LineEdit.new()
    username_edit.name = "UsernameEdit"
    username_edit.text = local_username
    username_edit.placeholder_text = "Enter callsign..."
    username_edit.max_length = 18
    username_edit.focus_mode = Control.FOCUS_CLICK
    username_edit.custom_minimum_size.y = 32
    username_edit.text_changed.connect(func(new_text: String):
        var trimmed := new_text.replace("\r", "").replace("\n", "").strip_edges()
        if not trimmed.is_empty():
            _save_local_username(trimmed)
    )
    username_edit.text_submitted.connect(func(new_text: String):
        _save_local_username(new_text)
        username_edit.text = local_username
        username_edit.release_focus()
    )
    username_edit.focus_exited.connect(func():
        _save_local_username(username_edit.text)
        username_edit.text = local_username
    )
    prof_box.add_child(username_edit)
    var prof_hint := Label.new()
    prof_hint.text = "Saved automatically · shown in lobby, HUD & scoreboard"
    prof_hint.add_theme_font_size_override("font_size", 10)
    prof_hint.add_theme_color_override("font_color", Color(0.68, 0.80, 0.90, 0.85))
    prof_box.add_child(prof_hint)
    var flow := Control.new()
    flow.name = "Flow"
    flow.anchor_left = 0.55
    flow.anchor_right = 0.98
    flow.anchor_top = 0.05
    flow.anchor_bottom = 0.95
    flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
    flow.hide()
    menu.add_child(flow)
    var backdrop := Panel.new()
    var flow_shell := idle.duplicate() as StyleBoxFlat
    flow_shell.bg_color = Color("101c2af5")
    flow_shell.shadow_color = Color("00000060")
    flow_shell.shadow_size = 12
    backdrop.add_theme_stylebox_override("panel", flow_shell)
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
    flow.add_child(backdrop)
    var flow_status := Label.new()
    flow_status.name = "FlowStatus"
    flow_status.anchor_top = 1.0
    flow_status.anchor_right = 1.0
    flow_status.anchor_bottom = 1.0
    flow_status.offset_left = 16
    flow_status.offset_right = -16
    flow_status.offset_top = -46
    flow_status.offset_bottom = -8
    flow_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    flow_status.add_theme_font_size_override("font_size", 14)
    flow_status.add_theme_color_override("font_color", Color("efd19a"))
    flow.add_child(flow_status)
    var mp_choice := _flow_screen(flow, "MpChoiceScreen")
    _flow_label(mp_choice, "MULTIPLAYER", 25)
    _flow_label(mp_choice, "ONLINE ROOM (ROOM CODE)", 15)
    _flow_label(mp_choice, "Create a private online room to get a 5-character Room Code for friends, or enter a friend's code to join.", 13)
    _flow_button(mp_choice, "CreateRoom", "CREATE ONLINE ROOM", func():
        _launch_mode = "mp_room"
        _room_create_via_api()
    )
    _flow_button(mp_choice, "JoinRoomCode", "JOIN BY ROOM CODE", func():
        _launch_mode = "mp_room_join"
        _show_step("MpRoomJoinScreen", mp_room_code_edit)
    )
    _flow_label(mp_choice, "LAN / TAILSCALE DIRECT (UDP)", 15)
    _flow_button(mp_choice, "HostGame", "HOST LAN / TAILSCALE (UDP)", func():
        _launch_mode = "mp_host"
        _host_create_lobby()
    )
    _flow_button(mp_choice, "JoinGame", "JOIN BY IP ADDRESS (UDP)", func():
        _launch_mode = "mp_join"
        _show_step("MpJoinScreen", mp_join_ip)
    )
    _flow_button(mp_choice, "Back", "BACK TO TITLE", _back_to_title)

    var mp_room_join := _flow_screen(flow, "MpRoomJoinScreen")
    _flow_label(mp_room_join, "JOIN ONLINE ROOM", 23)
    _flow_label(mp_room_join, "Enter the 5-character Room Code shared by your host.", 14)
    _flow_label(mp_room_join, "ROOM CODE", 14)
    mp_room_code_edit = LineEdit.new()
    mp_room_code_edit.name = "RoomCodeEdit"
    mp_room_code_edit.placeholder_text = "e.g. F7K9M"
    mp_room_code_edit.max_length = 8
    mp_room_code_edit.text_submitted.connect(func(txt: String):
        is_multiplayer_session = true
        _join_room_code(txt)
    )
    mp_room_join.add_child(mp_room_code_edit)
    _flow_button(mp_room_join, "JoinRoomSubmit", "CONNECT & JOIN ROOM", func():
        is_multiplayer_session = true
        _join_room_code(mp_room_code_edit.text)
    )
    _flow_button(mp_room_join, "Back", "BACK", _open_mp_choice)

    var mp_join := _flow_screen(flow, "MpJoinScreen")
    _flow_label(mp_join, "JOIN MULTIPLAYER", 23)
    _flow_label(mp_join, "Enter the host's IPv4 (Tailscale or LAN) and UDP port to enter their lobby or active match.", 14)
    _flow_label(mp_join, "HOST IP ADDRESS", 14)
    mp_join_ip = LineEdit.new()
    mp_join_ip.name = "JoinIp"
    mp_join_ip.text = "127.0.0.1"
    mp_join_ip.placeholder_text = "e.g. 100.x.y.z or 127.0.0.1"
    mp_join.add_child(mp_join_ip)
    var jp_row := HBoxContainer.new()
    mp_join.add_child(jp_row)
    _flow_label(jp_row, "UDP PORT    ", 15)
    mp_join_port = SpinBox.new()
    mp_join_port.name = "JoinPort"
    mp_join_port.min_value = 1
    mp_join_port.max_value = 65535
    mp_join_port.value = PORT
    mp_join_port.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    jp_row.add_child(mp_join_port)
    _flow_button(mp_join, "JoinLobby", "CONNECT & JOIN LOBBY", func():
        is_multiplayer_session = true
        _join(mp_join_ip.text.strip_edges(), int(mp_join_port.value))
    )
    _flow_button(mp_join, "Back", "BACK", _open_mp_choice)

    var map := _flow_screen(flow, "MapScreen")
    _flow_label(map, "1 / 3    SELECT COMBAT ZONE", 23)
    _flow_label(map, "COAST & CAPTURED CITIES", 18)
    _flow_label(map, "Select operational airspace; choose standard or custom course.", 14)
    map_select = OptionButton.new()
    map_select.fit_to_longest_item = false
    map_select.name = "Course"
    map_select.custom_minimum_size.y = 40
    map.add_child(map_select)
    var del_course_btn := Button.new()
    del_course_btn.name = "DeleteSavedCourse"
    del_course_btn.text = "DELETE SAVED COURSE"
    del_course_btn.custom_minimum_size.y = 34
    del_course_btn.add_theme_stylebox_override("normal", leave_normal.duplicate())
    del_course_btn.add_theme_stylebox_override("hover", leave_hover.duplicate())
    del_course_btn.add_theme_stylebox_override("pressed", leave_hover.duplicate())
    del_course_btn.hide()
    del_course_btn.pressed.connect(_delete_selected_saved_course)
    map.add_child(del_course_btn)
    map_select.item_selected.connect(func(_idx: int): _sync_delete_saved_course_btn())
    var env_row := HBoxContainer.new()
    env_row.name = "WeatherTimeRow"
    env_row.add_theme_constant_override("separation", 8)
    map.add_child(env_row)
    _flow_label(env_row, "WEATHER", 13)
    map_weather_select = OptionButton.new()
    map_weather_select.name = "MapWeatherSelect"
    map_weather_select.custom_minimum_size.y = 34
    map_weather_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    for wl in WEATHER_PRESET_NAMES:
        map_weather_select.add_item(wl)
    map_weather_select.selected = weather_preset
    map_weather_select.item_selected.connect(func(idx: int):
        _apply_weather_and_time_presets(idx, time_of_day_preset)
    )
    env_row.add_child(map_weather_select)
    _flow_label(env_row, "TIME", 13)
    map_time_select = OptionButton.new()
    map_time_select.name = "MapTimeSelect"
    map_time_select.custom_minimum_size.y = 34
    map_time_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    for tl in TIME_OF_DAY_NAMES:
        map_time_select.add_item(tl)
    map_time_select.selected = time_of_day_preset
    map_time_select.item_selected.connect(func(idx: int):
        _apply_weather_and_time_presets(weather_preset, idx)
    )
    env_row.add_child(map_time_select)
    var host_mode_row := HBoxContainer.new()
    host_mode_row.name = "HostModeRow"
    host_mode_row.hide()
    map.add_child(host_mode_row)
    _flow_label(host_mode_row, "GAME MODE    ", 15)
    mp_host_mode_select = OptionButton.new()
    mp_host_mode_select.name = "HostGameMode"
    mp_host_mode_select.add_item("URBAN FFA (Free For All)", GameMode.URBAN_FFA)
    mp_host_mode_select.add_item("URBAN TDM (Team Deathmatch)", GameMode.URBAN_TDM)
    mp_host_mode_select.add_item("GATE RACE (3-Lap Aerial Course)", GameMode.GATE_RACE)
    mp_host_mode_select.add_item("REALISM TDM (Ammo, Reload & Airfield Rearm)", GameMode.REALISM_TDM)
    mp_host_mode_select.add_item("ATTACK / DEFEND (Destroy Objectives)", GameMode.ATTACK_DEFEND)
    mp_host_mode_select.selected = 0
    mp_host_mode_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    mp_host_mode_select.item_selected.connect(func(idx: int):
        var mid_v: int = mp_host_mode_select.get_item_id(idx)
        active_game_mode = mid_v
        if mode_select:
            var si: int = mode_select.get_item_index(mid_v)
            if si >= 0:
                mode_select.selected = si
        _update_race_gates_visibility()
    )
    host_mode_row.add_child(mp_host_mode_select)
    var host_net_row := HBoxContainer.new()
    host_net_row.name = "HostNetRow"
    host_net_row.hide()
    map.add_child(host_net_row)
    _flow_label(host_net_row, "BIND IP ", 13)
    mp_host_bind_edit = LineEdit.new()
    mp_host_bind_edit.name = "HostBindEdit"
    var ts_auto := _tailscale_ipv4(IP.get_local_interfaces())
    mp_host_bind_edit.text = ts_auto if not ts_auto.is_empty() else "127.0.0.1"
    mp_host_bind_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    host_net_row.add_child(mp_host_bind_edit)
    _flow_label(host_net_row, " PORT ", 13)
    mp_host_port_spin = SpinBox.new()
    mp_host_port_spin.name = "HostPortSpin"
    mp_host_port_spin.min_value = 1
    mp_host_port_spin.max_value = 65535
    mp_host_port_spin.value = PORT
    mp_host_port_spin.custom_minimum_size.x = 100
    host_net_row.add_child(mp_host_port_spin)
    _flow_button(map, "Continue", "CONTINUE TO AIRCRAFT", _map_continue)
    _flow_button(map, "Back", "BACK TO TITLE", func():
        if _launch_mode == "mp_host":
            _open_mp_choice()
        else:
            _back_to_title()
    )
    var plane := _flow_screen(flow, "PlaneScreen")
    _flow_label(plane, "2 / 3    SELECT AIRFRAME", 23)
    _flow_label(plane, "TACTICAL AIRCRAFT DOSSIER", 18)
    plane_select = OptionButton.new()
    plane_select.name = "Aircraft"
    plane_select.custom_minimum_size.y = 40
    for idx in range(TYPES.size()):
        var mcfg: Dictionary = PLANE_MODELS.get(idx, {})
        plane_select.add_item(str(mcfg.get("label", TYPES[idx].to_upper())))
    plane.add_child(plane_select)
    var dossier_panel := PanelContainer.new()
    dossier_panel.name = "DossierPanel"
    var dos_box := StyleBoxFlat.new()
    dos_box.bg_color = Color(0.02, 0.06, 0.10, 0.85)
    dos_box.border_width_left = 2
    dos_box.border_color = Color("efc87f")
    dos_box.content_margin_left = 10
    dos_box.content_margin_right = 10
    dos_box.content_margin_top = 8
    dos_box.content_margin_bottom = 8
    dossier_panel.add_theme_stylebox_override("panel", dos_box)
    plane.add_child(dossier_panel)
    plane_dossier_label = Label.new()
    plane_dossier_label.name = "DossierLabel"
    plane_dossier_label.add_theme_font_size_override("font_size", 12)
    plane_dossier_label.add_theme_color_override("font_color", Color("efd19a"))
    plane_dossier_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    dossier_panel.add_child(plane_dossier_label)
    _update_plane_dossier(0)
    plane_select.item_selected.connect(func(idx: int): _update_plane_dossier(idx))
    _flow_button(plane, "Continue", "CONTINUE TO MISSION SETUP", func():
        model_choice = plane_select.selected
        if _launch_mode == "mp_host":
            _host_create_lobby()
            return
        _configure_network_screen_for_mode()
        var focus_target: Control = mode_select if _launch_mode == "singleplayer" else network_port.get_line_edit()
        _show_step("NetworkScreen", focus_target)
    )
    _flow_button(plane, "Back", "BACK TO MAP", _open_map)
    var network := _flow_screen(flow, "NetworkScreen")
    var net_title := Label.new()
    net_title.name = "NetworkTitle"
    net_title.text = "3 / 3    HOST OR JOIN"
    net_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    net_title.add_theme_font_size_override("font_size", 23)
    net_title.add_theme_color_override("font_color", Color("fff9ed"))
    network.add_child(net_title)
    var net_sub := Label.new()
    net_sub.name = "NetworkSubtitle"
    net_sub.text = "The host's airspace & settings are shared with all pilots."
    net_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    net_sub.add_theme_font_size_override("font_size", 14)
    net_sub.add_theme_color_override("font_color", Color("efd19a"))
    network.add_child(net_sub)
    var port_row := HBoxContainer.new()
    port_row.name = "PortRow"
    network.add_child(port_row)
    _flow_label(port_row, "UDP PORT    ", 15)
    network_port = SpinBox.new()
    network_port.name = "Port"
    network_port.min_value = 1
    network_port.max_value = 65535
    network_port.value = PORT
    network_port.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    port_row.add_child(network_port)
    _flow_label(network, "MATCH SETTINGS", 17)
    var mode_row := HBoxContainer.new()
    mode_row.name = "ModeRow"
    network.add_child(mode_row)
    _flow_label(mode_row, "GAME MODE    ", 15)
    mode_select = OptionButton.new()
    mode_select.name = "GameMode"
    mode_select.add_item("URBAN FFA (Free For All)", GameMode.URBAN_FFA)
    mode_select.add_item("URBAN TDM (Team Deathmatch)", GameMode.URBAN_TDM)
    mode_select.add_item("GATE RACE (3-Lap Aerial Course)", GameMode.GATE_RACE)
    mode_select.add_item("REALISM TDM (Ammo, Reload & Airfield Rearm)", GameMode.REALISM_TDM)
    mode_select.add_item("ATTACK / DEFEND (Destroy Objectives)", GameMode.ATTACK_DEFEND)
    mode_select.selected = 0
    mode_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    mode_select.item_selected.connect(func(idx: int):
        active_game_mode = mode_select.get_item_id(idx)
        _update_race_gates_visibility()
    )
    mode_row.add_child(mode_select)
    var bot_row := HBoxContainer.new()
    bot_row.name = "BotRow"
    network.add_child(bot_row)
    _flow_label(bot_row, "AI BOT FILL  ", 15)
    bot_count_spin = SpinBox.new()
    bot_count_spin.name = "BotCount"
    bot_count_spin.min_value = 0
    bot_count_spin.max_value = 7
    bot_count_spin.value = 3
    bot_count_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    bot_count_spin.value_changed.connect(func(val: float): bot_count = int(val))
    bot_row.add_child(bot_count_spin)
    var bot_pers_row := HBoxContainer.new()
    bot_pers_row.name = "BotPersonalityRow"
    network.add_child(bot_pers_row)
    _flow_label(bot_pers_row, "AI PERSONALITY  ", 15)
    bot_personality_select = OptionButton.new()
    bot_personality_select.name = "BotPersonality"
    for p_lbl in ["MIXED (ALL)", "ROOKIE", "AGGRESSIVE", "BOOM & ZOOM", "ACE"]:
        bot_personality_select.add_item(p_lbl)
    bot_personality_select.selected = bot_personality_choice
    bot_personality_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    bot_personality_select.item_selected.connect(func(idx: int): bot_personality_choice = idx)
    bot_pers_row.add_child(bot_personality_select)
    var host_bind_lbl := Label.new()
    host_bind_lbl.name = "HostBindLabel"
    host_bind_lbl.text = "HOST BIND IP  ·  auto Tailscale / 127.0.0.1 solo"
    host_bind_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    host_bind_lbl.add_theme_font_size_override("font_size", 14)
    host_bind_lbl.add_theme_color_override("font_color", Color("efd19a"))
    network.add_child(host_bind_lbl)
    host_bind = LineEdit.new()
    host_bind.name = "HostBind"
    var tailscale_ip := _tailscale_ipv4(IP.get_local_interfaces())
    host_bind.text = tailscale_ip if not tailscale_ip.is_empty() else "127.0.0.1"
    host_bind.tooltip_text = "Auto-detected Tailscale IPv4 if available. Edit for another local bind; never use your public IP."
    network.add_child(host_bind)
    _flow_button(network, "HostRace", "HOST & FLY", _gui_host)
    var join_lbl := Label.new()
    join_lbl.name = "JoinLabel"
    join_lbl.text = "JOIN HOST  ·  enter the host's Tailscale IPv4"
    join_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    join_lbl.add_theme_font_size_override("font_size", 14)
    join_lbl.add_theme_color_override("font_color", Color("efd19a"))
    network.add_child(join_lbl)
    address = LineEdit.new()
    address.name = "ServerAddress"
    address.placeholder_text = "100.x.y.z"
    address.tooltip_text = "Host's Tailscale IPv4; use 127.0.0.1 to join on this PC."
    address.text_submitted.connect(func(_text: String): _gui_join())
    network.add_child(address)
    _flow_button(network, "JoinRace", "JOIN COMBAT", _gui_join)
    _flow_button(network, "Back", "BACK TO AIRCRAFT", func(): _show_step("PlaneScreen", plane_select))
    manual_panel = load("res://flight_manual.gd").new()
    manual_panel.name = "ManualScreen"
    manual_panel.hide()
    flow.add_child(manual_panel)
    manual_panel.back_requested.connect(func():
        if _manual_return_to_pause:
            _manual_return_to_pause = false
            if menu:
                menu.hide()
            if pause_menu and session_phase == SessionPhase.IN_MATCH and not leaving:
                pause_menu.show()
                Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        else:
            _back_to_title()
    )
    var help_button := Button.new()
    help_button.name = "FlightManual"
    help_button.text = "FLIGHT & COMBAT MANUAL"
    help_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    help_button.custom_minimum_size.y = 36
    help_button.pressed.connect(func():
        manual_panel.select_chapter(0)
        _show_step("ManualScreen", manual_panel.find_child("Chapter_0", true, false) as Control)
    )
    actions.add_child(help_button)
    controller_panel = load("res://fpv_controls.gd").new()
    controller_panel.name = "ControllerScreen"
    controller_panel.hide()
    flow.add_child(controller_panel)
    var sync_controller_focus := func():
        var focus_mode_val := Control.FOCUS_BEHAVIOR_DISABLED if _settings_overlay_open() else Control.FOCUS_BEHAVIOR_INHERITED
        menu.focus_behavior_recursive = focus_mode_val
        controller_panel.focus_behavior_recursive = focus_mode_val
    kbm_overlay.visibility_changed.connect(sync_controller_focus)
    video_overlay.visibility_changed.connect(sync_controller_focus)
    controller_panel.back_requested.connect(_back_to_title)
    controller_panel.input_method_changed.connect(_on_input_method_changed)
    controller_panel.kbm_keybinds_requested.connect(func(): _open_kbm_keybinds(false))
    controller_panel.video_settings_requested.connect(func(): _open_video_settings(false))
    _on_input_method_changed(controller_panel.get_primary_input_method())
    controller_panel.wizard_requested.connect(func():
        if menu and menu.visible and local_id <= 0 and not connecting and not map_loading and not _settings_overlay_open():
            _show_step("ControllerScreen", controller_panel.get_node("Device"))
    )
    var video_audio_btn := Button.new()
    video_audio_btn.name = "VideoAudioSettings"
    video_audio_btn.text = "VIDEO & AUDIO SETTINGS"
    video_audio_btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    video_audio_btn.custom_minimum_size.y = 36
    video_audio_btn.pressed.connect(func(): _open_video_settings(false))
    var controller_button := Button.new()
    controller_button.name = "ControllerSetup"
    controller_button.text = "CONTROLS & KEYBINDS"
    controller_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    controller_button.custom_minimum_size.y = 36
    controller_button.pressed.connect(func(): _show_step("ControllerScreen", controller_panel.get_node("Device")))

    progression = ProgressionScript.new()
    collection_screen = load("res://collection_screen.gd").new()
    collection_screen.name = "CollectionScreen"
    collection_screen.theme = theme
    collection_screen.hide()
    layer.add_child(collection_screen)
    collection_screen.setup(progression)
    collection_screen.back_requested.connect(_close_progression_screens)
    collection_screen.achievements_requested.connect(_open_achievements_screen)

    achievements_screen = load("res://achievements_screen.gd").new()
    achievements_screen.name = "AchievementsScreen"
    achievements_screen.theme = theme
    achievements_screen.hide()
    layer.add_child(achievements_screen)
    achievements_screen.setup(progression)
    achievements_screen.back_requested.connect(_close_progression_screens)
    achievements_screen.collection_requested.connect(_open_collection_screen)

    mp_lobby_ui = load("res://mp_lobby_ui.gd").new()
    mp_lobby_ui.name = "MpLobbyUI"
    mp_lobby_ui.theme = theme
    mp_lobby_ui.hide()
    layer.add_child(mp_lobby_ui)
    var lobby_plane_labels: Array[String] = []
    for idx in range(TYPES.size()):
        var mcfg: Dictionary = PLANE_MODELS.get(idx, {})
        lobby_plane_labels.append(str(mcfg.get("label", TYPES[idx].to_upper())))
    mp_lobby_ui.populate_planes(lobby_plane_labels)
    var lobby_map_ids: Array[String] = ["big_sur"]
    var lobby_map_labels: Array[String] = ["BIG SUR"]
    for i in range(1, CityMaps.IDS.size()):
        lobby_map_ids.append(CityMaps.IDS[i])
        lobby_map_labels.append(CityMaps.LABELS[i])
    mp_lobby_ui.populate_maps(lobby_map_ids, lobby_map_labels)
    mp_lobby_ui.plane_selected.connect(_on_lobby_plane_selected)
    mp_lobby_ui.wso_pilot_selected.connect(_on_lobby_wso_selected)
    mp_lobby_ui.team_selected.connect(_on_lobby_team_selected)
    mp_lobby_ui.ready_toggled.connect(_on_lobby_ready_toggled)
    mp_lobby_ui.kick_peer_requested.connect(_on_lobby_kick_requested)
    mp_lobby_ui.bot_count_changed.connect(_on_lobby_bot_count_changed)
    mp_lobby_ui.bot_personality_changed.connect(func(idx: int):
        bot_personality_choice = clampi(idx, 0, 4)
        if bot_personality_select:
            bot_personality_select.selected = bot_personality_choice
    )
    mp_lobby_ui.mode_changed.connect(_on_lobby_mode_changed)
    mp_lobby_ui.map_changed.connect(_on_lobby_map_changed)
    mp_lobby_ui.weather_changed.connect(_on_lobby_weather_changed)
    mp_lobby_ui.time_of_day_changed.connect(_on_lobby_time_of_day_changed)
    mp_lobby_ui.chat_submitted.connect(_on_lobby_chat_submitted)
    mp_lobby_ui.start_match_requested.connect(_host_start_lobby_match)
    mp_lobby_ui.leave_lobby_requested.connect(_leave_flight)

    post_match_screen = load("res://post_match_screen.gd").new()
    post_match_screen.name = "PostMatchScreen"
    post_match_screen.theme = theme
    post_match_screen.hide()
    layer.add_child(post_match_screen)
    post_match_screen.return_to_lobby_requested.connect(_on_post_match_return_to_lobby)
    post_match_screen.play_again_requested.connect(_on_post_match_play_again)
    post_match_screen.open_collection_requested.connect(func():
        _leave_flight()
        _open_collection_screen()
    )
    post_match_screen.main_menu_requested.connect(_leave_flight)

    var col_btn := Button.new()
    col_btn.name = "Collection"
    col_btn.text = "COLLECTION & SKINS"
    col_btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    col_btn.custom_minimum_size.y = 36
    col_btn.pressed.connect(_open_collection_screen)
    actions.add_child(col_btn)

    var ach_btn := Button.new()
    ach_btn.name = "Achievements"
    ach_btn.text = "ACHIEVEMENTS"
    ach_btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    ach_btn.custom_minimum_size.y = 36
    ach_btn.pressed.connect(_open_achievements_screen)
    actions.add_child(ach_btn)

    _ach_toast = PanelContainer.new()
    _ach_toast.name = "AchievementToast"
    _ach_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
    _ach_toast.offset_left = -280
    _ach_toast.offset_right = 280
    _ach_toast.offset_top = 48
    _ach_toast.offset_bottom = 104
    _ach_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var tstyle := StyleBoxFlat.new()
    tstyle.bg_color = Color(0.04, 0.08, 0.13, 0.95)
    tstyle.border_color = Color("ffcf55")
    tstyle.set_border_width_all(2)
    tstyle.set_corner_radius_all(6)
    tstyle.set_content_margin_all(10)
    _ach_toast.add_theme_stylebox_override("panel", tstyle)
    _ach_toast_label = Label.new()
    _ach_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _ach_toast_label.add_theme_font_size_override("font_size", 14)
    _ach_toast_label.add_theme_color_override("font_color", Color("ffdf80"))
    _ach_toast.add_child(_ach_toast_label)
    _ach_toast.hide()
    layer.add_child(_ach_toast)
    var edit_button := Button.new()
    edit_button.name = "CourseEditor"
    edit_button.text = "COURSE EDITOR"
    edit_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    edit_button.custom_minimum_size.y = 36
    edit_button.pressed.connect(func(): editor.open_editor())
    actions.add_child(edit_button)
    _flow_label(actions, "SYSTEM", 12)
    actions.add_child(video_audio_btn)
    actions.add_child(controller_button)
    var quit_button := Button.new()
    quit_button.name = "QuitDesktop"
    quit_button.text = "QUIT TO DESKTOP"
    quit_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    quit_button.custom_minimum_size.y = 38
    var quit_normal := leave_normal.duplicate() as StyleBoxFlat
    quit_normal.bg_color = Color(0.20, 0.07, 0.08, 0.88)
    var quit_hover := leave_hover.duplicate() as StyleBoxFlat
    quit_button.add_theme_stylebox_override("normal", quit_normal)
    quit_button.add_theme_stylebox_override("hover", quit_hover)
    quit_button.add_theme_stylebox_override("pressed", quit_hover)
    quit_button.pressed.connect(func(): get_tree().quit())
    actions.add_child(quit_button)
    var version_lbl := Label.new()
    version_lbl.name = "VersionLabel"
    var build_ver := "v0.4 (dev)"
    if FileAccess.file_exists("res://build_version.txt"):
        var fv := FileAccess.get_file_as_string("res://build_version.txt").strip_edges()
        if not fv.is_empty():
            build_ver = fv
    version_lbl.text = "BREAK LOCK  ·  %s  ·  Windows Forward+" % build_ver
    print("[BOOT] Break Lock %s | OS=%s | GPU=%s | Renderer=%s" % [
        build_ver, OS.get_name(), RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method()
    ])
    version_lbl.anchor_left = 0.0
    version_lbl.anchor_right = 0.0
    version_lbl.anchor_top = 1.0
    version_lbl.anchor_bottom = 1.0
    version_lbl.offset_left = 48
    version_lbl.offset_right = 380
    version_lbl.offset_top = -34
    version_lbl.offset_bottom = -12
    version_lbl.add_theme_font_size_override("font_size", 11)
    version_lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.88, 0.78))
    menu.add_child(version_lbl)
    editor = load("res://course_editor.gd").new()
    editor.name = "CourseEditor"
    layer.add_child(editor)
    editor.setup(self, theme)
    play_button.grab_focus()
    _start_intro()

func _flow_screen(parent: Control, screen_name: String) -> VBoxContainer:
    var screen := VBoxContainer.new()
    screen.name = screen_name
    screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    screen.offset_left = 28
    screen.offset_right = -28
    screen.offset_top = 24
    screen.offset_bottom = -62
    screen.add_theme_constant_override("separation", 8)
    screen.hide()
    parent.add_child(screen)
    screen.minimum_size_changed.connect(_fit_setup_card.bind(screen).call_deferred)
    return screen

func _fit_setup_card(screen: VBoxContainer) -> void:
    if not screen.is_visible_in_tree():
        return
    var flow := screen.get_parent() as Control
    var height := (flow.get_parent() as Control).size.y
    flow.anchor_bottom = flow.anchor_top
    flow.offset_bottom = minf(screen.get_combined_minimum_size().y + 94.0, height * (0.95 - flow.anchor_top))

func _flow_label(parent: Control, text: String, font_size: int) -> void:
    var label := Label.new()
    label.text = text
    if parent is VBoxContainer:
        label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", Color("b8ccdf") if font_size < 20 else Color("fff9ed"))
    parent.add_child(label)

func _flow_button(parent: Control, key: String, text: String, action: Callable) -> void:
    var button := Button.new()
    button.name = key
    button.text = text
    button.custom_minimum_size.y = 38
    button.alignment = HORIZONTAL_ALIGNMENT_LEFT
    if key in ["Continue", "HostGame", "JoinLobby", "HostRace", "StartSingleplayer"]:
        button.theme_type_variation = &"PrimaryMenuButton"
    button.pressed.connect(action)
    parent.add_child(button)

func _update_plane_dossier(idx: int) -> void:
    if not plane_dossier_label:
        return
    var dossiers := [
        {
            "name": "F-16 FIGHTING FALCON  ·  TRAINER",
            "role": "Light Air-Combat Dogfighter",
            "hull": "60 HP  ·  0% Armor  ·  20s Flares",
            "flight": "Cruise 235 mph  ·  Max 336 mph  ·  Ultra-Agile Turn Rate",
            "loadout": "20mm Light MG  ·  25mm Equalizer  ·  AIM-9X Lockless IR Missiles",
            "trait": "Sharpest turn rate in the sky with instant fire-without-lock heat-seekers."
        },
        {
            "name": "F/A-18F SUPER HORNET  ·  BRAWLER",
            "role": "Armored Multi-Role CAS Bruiser",
            "hull": "120 HP  ·  30% Armor  ·  30s Flares",
            "flight": "Cruise 285 mph  ·  Max 407 mph  ·  Heavy Stabilized Handling",
            "loadout": "Twin .50 Cal  ·  30mm Avenger  ·  Hydra 70 One-Hit Rocket Salvo",
            "trait": "Survives a direct missile hit and fires lethal unguided Hydra rocket salvos."
        },
        {
            "name": "JAS 39 GRIPEN  ·  STEALTH",
            "role": "Low-Observable Delta Striker",
            "hull": "95 HP  ·  15% Armor  ·  20s Flares",
            "flight": "Cruise 165 mph  ·  Max 196 mph  ·  Nimble Delta Wing",
            "loadout": "20mm Vulcan  ·  30mm Autocannon  ·  GBU-31 One-Hit Heavy Bomb",
            "trait": "Radar stealth airframe completely immune to radar and heat-seeker locks."
        },
        {
            "name": "SU-35 FLANKER-E  ·  INTERCEPTOR",
            "role": "Air Superiority Radar Fighter",
            "hull": "60 HP  ·  0% Armor  ·  20s Flares",
            "flight": "Cruise 305 mph  ·  Max 446 mph  ·  High Speed & Roll Rate",
            "loadout": "20mm Vulcan  ·  27mm Mauser  ·  AIM-120 Flare-Immune Radar Missiles",
            "trait": "Long-range 4 km flare-immune radar missiles defeated only by terrain or 60m hard deck."
        },
        {
            "name": "MIG-25 FOXBAT  ·  BOOM & ZOOM",
            "role": "Supersonic Corridor Interceptor",
            "hull": "80 HP  ·  10% Armor  ·  24s Flares",
            "flight": "Cruise 347 mph  ·  Max 510 mph  ·  Fastest Top Speed",
            "loadout": "23mm Rotary  ·  30mm Heavy  ·  3x R-40 Fast Snap-Lock Radar Missiles",
            "trait": "Screams through canyons at top speed, snap-locks in 1.1s, and outruns pursuit."
        },
        {
            "name": "J-10 VIGOROUS DRAGON  ·  KNIFE-FIGHTER",
            "role": "High-Speed Close-Range Canard Hunter",
            "hull": "60 HP  ·  0% Armor  ·  15s Flares",
            "flight": "Cruise 286 mph  ·  Max 411 mph  ·  Razor-Sharp Canard Pitch & Roll",
            "loadout": "23mm Twin Cannon  ·  23mm AP Burst  ·  PL-10 Wide-Cone IR Missiles",
            "trait": "Fastest flare recharge and widest 35-degree off-boresight IR seeker in close combat."
        }
    ]
    var d: Dictionary = dossiers[clampi(idx, 0, dossiers.size() - 1)]
    var dossier_txt := "%s\nROLE: %s\nHULL: %s\nPERF: %s\nWEAPONS: %s\nTRAIT: %s" % [
        d.name, d.role, d.hull, d.flight, d.loadout, d.trait
    ]
    plane_dossier_label.text = dossier_txt

func _configure_network_screen_for_mode() -> void:
    var network := menu.get_node_or_null("Flow/NetworkScreen")
    if network == null:
        return
    var is_mp: bool = (_launch_mode == "multiplayer")
    var is_wso_solo: bool = (_launch_mode == "solo_wso")
    if is_mp:
        network.get_node("NetworkTitle").text = "3 / 3    MULTIPLAYER HOST OR JOIN"
        network.get_node("NetworkSubtitle").text = "Host on your Tailscale / LAN IPv4 or join an active host."
        network.get_node("HostRace").text = "HOST & FLY"
    elif is_wso_solo:
        network.get_node("NetworkTitle").text = "3 / 3    SOLO WSO MISSION SETUP"
        network.get_node("NetworkSubtitle").text = "Configure game mode and AI wingmen/opponents, then launch in the WSO back seat."
        network.get_node("HostRace").text = "LAUNCH SOLO WSO"
    else:
        network.get_node("NetworkTitle").text = "3 / 3    SINGLEPLAYER MISSION SETUP"
        network.get_node("NetworkSubtitle").text = "Configure game mode and AI wingmen/opponents, then launch solo."
        network.get_node("HostRace").text = "LAUNCH SOLO MISSION"
    network.get_node("PortRow").visible = is_mp
    network.get_node("HostBindLabel").visible = is_mp
    network.get_node("HostBind").visible = is_mp
    network.get_node("JoinLabel").visible = is_mp
    network.get_node("ServerAddress").visible = is_mp
    network.get_node("JoinRace").visible = is_mp
    if not is_mp and host_bind:
        host_bind.text = "127.0.0.1"
    elif is_mp and host_bind and host_bind.text == "127.0.0.1":
        var ts := _tailscale_ipv4(IP.get_local_interfaces())
        if not ts.is_empty():
            host_bind.text = ts

func _open_mp_choice() -> void:
    if map_loading:
        _cancel_map_load()
    _show_step("MpChoiceScreen", menu.get_node("Flow/MpChoiceScreen/CreateRoom"))

func _show_step(step: String, focus: Control) -> void:
    if step != "NetworkScreen" and step != "MpJoinScreen" and step != "MpRoomJoinScreen" and connecting:
        connecting = false
        multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    menu.get_node("Actions").hide()
    menu.get_node("Mast").hide()
    var flow := menu.get_node("Flow")
    flow.offset_bottom = 0.0
    if step == "ControllerScreen" or step == "ManualScreen":
        flow.anchor_left = 0.08 if step == "ManualScreen" else 0.14
        flow.anchor_right = 0.92 if step == "ManualScreen" else 0.86
        flow.anchor_top = 0.04
        flow.anchor_bottom = 0.96
    else:
        flow.anchor_left = 0.55
        flow.anchor_right = 0.98
        flow.anchor_top = 0.05
        flow.anchor_bottom = 0.95
    flow.show()
    for screen_name in ["MpChoiceScreen", "MpRoomJoinScreen", "MpJoinScreen", "MapScreen", "PlaneScreen", "NetworkScreen", "ControllerScreen", "ManualScreen"]:
        if flow.has_node(screen_name):
            flow.get_node(screen_name).visible = screen_name == step
    if step == "MapScreen":
        var is_mp_host: bool = (_launch_mode == "mp_host")
        var hmr := flow.get_node_or_null("MapScreen/HostModeRow")
        if hmr:
            hmr.visible = is_mp_host
        var hnr := flow.get_node_or_null("MapScreen/HostNetRow")
        if hnr:
            hnr.visible = is_mp_host
        if mp_host_mode_select:
            var hmi: int = mp_host_mode_select.get_item_index(active_game_mode)
            mp_host_mode_select.selected = hmi if hmi >= 0 else 0
    elif step == "PlaneScreen":
        if plane_select:
            _update_plane_dossier(plane_select.selected)
        var cont_btn := flow.get_node_or_null("PlaneScreen/Continue") as Button
        if cont_btn:
            if _launch_mode == "mp_host":
                cont_btn.text = "CREATE MULTIPLAYER LOBBY"
            else:
                cont_btn.text = "CONTINUE TO MISSION SETUP"
    if step != "ControllerScreen" and step != "ManualScreen":
        _fit_setup_card.call_deferred(flow.get_node(step))
    focus.grab_focus()

func _open_map() -> void:
    if map_loading:
        _cancel_map_load()
    var hp := menu.get_node_or_null("HelpPanel")
    if hp:
        hp.hide()
    map_select.clear()
    map_select.add_item("BIG SUR  /  DEFAULT 5 GATES")
    map_select.set_item_metadata(0, ["big_sur", false])
    for s_idx in CourseStorage.SLOTS.size():
        var slot_id := CourseStorage.SLOTS[s_idx]
        var saved_big_sur := _read_course("big_sur", slot_id)
        if not saved_big_sur.is_empty():
            var lbl := ("BIG SUR  /  MY SAVED %d GATES" % saved_big_sur.size()) if s_idx == 0 else ("BIG SUR  /  SLOT %d (%d GATES)" % [s_idx + 1, saved_big_sur.size()])
            map_select.add_item(lbl)
            var meta: Array = ["big_sur", true] if s_idx == 0 else ["big_sur", true, slot_id]
            map_select.set_item_metadata(map_select.item_count - 1, meta)
            if active_map_id == "big_sur" and active_course_slot == slot_id:
                map_select.select(map_select.item_count - 1)
    for i in range(1, CityMaps.IDS.size()):
        var cid: String = CityMaps.IDS[i]
        map_select.add_item(CityMaps.LABELS[i] + " / DEFAULT")
        map_select.set_item_metadata(map_select.item_count - 1, [cid, false])
        if active_map_id == cid:
            map_select.select(map_select.item_count - 1)
        for s_idx in CourseStorage.SLOTS.size():
            var slot_id := CourseStorage.SLOTS[s_idx]
            var saved_city := _read_course(cid, slot_id)
            if not saved_city.is_empty():
                var clbl: String = (str(CityMaps.LABELS[i]) + " / SAVED") if s_idx == 0 else ("%s / SAVED SLOT %d" % [CityMaps.LABELS[i], s_idx + 1])
                map_select.add_item(clbl)
                var cmeta: Array = [cid, true] if s_idx == 0 else [cid, true, slot_id]
                map_select.set_item_metadata(map_select.item_count - 1, cmeta)
                if active_map_id == cid and active_course_slot == slot_id:
                    map_select.select(map_select.item_count - 1)
    _sync_delete_saved_course_btn()
    _show_step("MapScreen", map_select)

func _sync_delete_saved_course_btn() -> void:
    var btn := menu.get_node_or_null("Flow/MapScreen/DeleteSavedCourse") as Button
    if btn == null or map_select == null or map_select.selected < 0:
        if btn:
            btn.hide()
        return
    var meta = map_select.get_item_metadata(map_select.selected)
    btn.visible = (meta is Array and meta.size() >= 2 and bool(meta[1]))

func _delete_selected_saved_course() -> void:
    if map_loading or map_select == null or map_select.selected < 0:
        return
    var meta = map_select.get_item_metadata(map_select.selected)
    if not (meta is Array) or meta.size() < 2 or not bool(meta[1]):
        return
    var cid: String = str(meta[0])
    var slot: String = str(meta[2]) if meta.size() >= 3 else CourseStorage.DEFAULT_SLOT
    if CourseStorage.delete_course(cid, slot):
        if active_map_id == cid and active_course_slot == slot:
            active_course_slot = CourseStorage.DEFAULT_SLOT
        _open_map()
        _set_status("Deleted saved course for %s." % _map_display_name(cid))
    else:
        _set_status("Could not delete saved course.")

func _build_procedural_map_async(id: String) -> Node3D:
    var result_box := [null]
    var done_box := [false]
    var th := Thread.new()
    var entry := {"thread": th, "result_box": result_box}
    _procedural_threads.append(entry)
    th.start(func():
        var meta := CityMaps.metadata(id)
        result_box[0] = CityMaps.instantiate(meta, true, null)
        done_box[0] = true
    )
    while not done_box[0]:
        if not is_inside_tree():
            break
        await get_tree().process_frame
    if th.is_started():
        th.wait_to_finish()
    _procedural_threads.erase(entry)
    return result_box[0] as Node3D

func _map_continue() -> void:
    if map_loading or map_select.selected < 0:
        return
    var selection: Array = map_select.get_item_metadata(map_select.selected)
    var id: String = selection[0]
    var saved: bool = selection[1]
    var slot: String = str(selection[2]) if selection.size() >= 3 else CourseStorage.DEFAULT_SLOT
    if id == "big_sur":
        if _select_map(id, saved, slot):
            _show_step("PlaneScreen", plane_select)
        else:
            _set_status("Saved course unavailable; choose a default course.")
        return
    if CityMaps.is_procedural_map(id):
        if id == active_map_id and has_node("CityWorld"):
            var saved_pts := _read_course(id, slot) if saved else []
            if not saved or not saved_pts.is_empty():
                active_course_slot = CourseStorage.sanitize_slot(slot) if saved else CourseStorage.DEFAULT_SLOT
                _set_course(saved_pts if saved else _default_gates())
                _show_step("PlaneScreen", plane_select)
                return
        map_loading = true
        map_load_generation += 1
        var pgen := map_load_generation
        map_select.disabled = true
        menu.get_node("Flow/MapScreen/Continue").disabled = true
        _set_status("Generating %s terrain..." % _map_display_name(id))
        await get_tree().process_frame
        if pgen != map_load_generation:
            return
        var proc_city: Node3D = await _build_procedural_map_async(id)
        if pgen != map_load_generation:
            if proc_city != null:
                proc_city.free()
            return
        if proc_city == null or not _commit_map(id, saved, proc_city, slot):
            _finish_map_load(pgen, "Map or saved course unavailable; choose another course.")
            return
        _finish_map_load(pgen, "Map ready: 100%")
        _show_step("PlaneScreen", plane_select)
        return
    var data := CityMaps.metadata(id)
    if data.is_empty() or not players.is_empty() or not _valid_course(CityMaps.course(id), 2, id) or (saved and _read_course(id, slot).is_empty()):
        _set_status("Map or saved course unavailable; choose another course.")
        return
    map_loading = true
    map_load_generation += 1
    var generation := map_load_generation
    map_select.disabled = true
    menu.get_node("Flow/MapScreen/Continue").disabled = true
    _set_status("Loading map: 0%")
    await get_tree().process_frame
    if generation != map_load_generation:
        return
    var path: String = data.mesh_file
    if not _request_city(id, path):
        _finish_map_load(generation, "Map could not be loaded.")
        return
    var last_percent := -1
    while city_requests.has(id):
        var progress := []
        ResourceLoader.load_threaded_get_status(path, progress)
        if not progress.is_empty():
            var percent := int(progress[0] * 50.0)
            if percent != last_percent:
                _set_status("Loading map: %d%%" % percent)
                last_percent = percent
        await get_tree().process_frame
        if generation != map_load_generation:
            return
    var packed := city_cache.get(id) as PackedScene
    if packed == null:
        _finish_map_load(generation, "Map could not be loaded.")
        return
    var city := CityMaps.instantiate(data, true, packed, false)
    if city == null:
        _finish_map_load(generation, "Map could not be built.")
        return
    building_city = city
    var meshes := city.find_children("*", "MeshInstance3D", true, false)
    if city is MeshInstance3D:
        meshes.push_front(city)
    # ponytail: one mesh can still stall a frame; split meshes if captures grow larger.
    for i in meshes.size():
        _set_status("Building collisions: %d%%" % (50 + int(50.0 * i / meshes.size())))
        await get_tree().process_frame
        if generation != map_load_generation:
            if building_city == city:
                building_city = null
            city.free()
            return
        CityMaps.add_collision(meshes[i])
    building_city = null
    if not _commit_map(id, saved, city, slot):
        _finish_map_load(generation, "Map or saved course unavailable; choose another course.")
        return
    _finish_map_load(generation, "Map ready: 100%")
    _show_step("PlaneScreen", plane_select)

func _finish_map_load(generation: int, message: String) -> void:
    if generation != map_load_generation:
        return
    map_loading = false
    map_select.disabled = false
    menu.get_node("Flow/MapScreen/Continue").disabled = false
    _set_status(message)

func _cancel_map_load() -> void:
    map_load_generation += 1
    map_loading = false
    map_select.disabled = false
    menu.get_node("Flow/MapScreen/Continue").disabled = false
    _set_status("")

func _open_collection_screen() -> void:
    if achievements_screen:
        achievements_screen.hide()
    if collection_screen:
        collection_screen.refresh()
        collection_screen.show()
        collection_screen.find_child("Back", true, false).grab_focus()
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _open_achievements_screen() -> void:
    if collection_screen:
        collection_screen.hide()
    if achievements_screen:
        achievements_screen.refresh()
        achievements_screen.show()
        achievements_screen.find_child("Back", true, false).grab_focus()
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _close_progression_screens() -> void:
    if collection_screen:
        collection_screen.hide()
    if achievements_screen:
        achievements_screen.hide()
    if menu and menu.visible:
        menu.get_node("Actions/PlayRace").grab_focus()

func _show_unlock_toasts(unlocks: Array[Dictionary]) -> void:
    if unlocks.is_empty() or not _ach_toast or not _ach_toast_label:
        return
    var u: Dictionary = unlocks[0]
    _ach_toast_label.text = "★ ACHIEVEMENT UNLOCKED [%s]: %s  →  %s SKIN!" % [u.plane_name, u.title, u.skin_name]
    _ach_toast.show()
    _ach_toast_timer = 5.0
    if flight_audio:
        flight_audio.play_achievement_chime()

func _back_to_title() -> void:
    if map_loading:
        _cancel_map_load()
    var flow := menu.get_node("Flow")
    flow.anchor_left = 0.55
    flow.anchor_right = 0.98
    flow.anchor_top = 0.05
    flow.anchor_bottom = 0.95
    flow.offset_bottom = 0.0
    flow.hide()
    menu.get_node("Mast").show()
    menu.get_node("Actions").show()
    menu.get_node("Actions/PlayRace").grab_focus()

func _tailscale_ipv4(interfaces: Array) -> String:
    for adapter in interfaces:
        if "tailscale" not in (str(adapter.get("name", "")) + " " + str(adapter.get("friendly", ""))).to_lower():
            continue
        for ip in adapter.get("addresses", []):
            var candidate := str(ip)
            if candidate.is_valid_ip_address() and ":" not in candidate:
                return candidate
    return ""

func _gui_host() -> void:
    if connecting:
        _set_status("Still connecting; press Back to cancel")
        return
    var bind := host_bind.text.strip_edges()
    if not bind.is_valid_ip_address() or ":" in bind:
        _set_status("Invalid host address; enter this PC's IPv4")
        return
    if mode_select:
        active_game_mode = mode_select.get_selected_id()
        _update_race_gates_visibility()
    if bot_count_spin:
        bot_count = clampi(int(bot_count_spin.value), 0, MAX_BOTS)
    if _launch_mode == "solo_wso":
        _start_solo_wso_match()
        return
    _host(int(network_port.value), true, bind)

func _gui_join() -> void:
    if mode_select:
        active_game_mode = mode_select.get_selected_id()
        _update_race_gates_visibility()
    _join(address.text.strip_edges(), int(network_port.value))

# ponytail: temporary pre-baked flythrough transform track + time-sliced stepping keeps the title plane moving smoothly during background map/collision loads; ceiling is main-thread trimesh/GLB upload stalls, upgrade path is a pre-rendered VideoStreamPlayer clip or async frame atlas.
const INTRO_DURATION := 7.5
const INTRO_SLICE_COUNT := 240
var intro_frames: Array[Transform3D] = []

func _bake_intro_frames() -> void:
    if not intro_frames.is_empty():
        return
    intro_frames.resize(INTRO_SLICE_COUNT)
    for i in INTRO_SLICE_COUNT:
        var t := float(i) / float(INTRO_SLICE_COUNT)
        var pos := Vector3(-95.0 + 190.0 * t, -8.0 + 5.0 * sin(t * PI), -55.0)
        var target := pos + Vector3(80.0, 3.0, -18.0)
        var xform := Transform3D(Basis.IDENTITY, pos).looking_at(target, Vector3.UP)
        xform.basis = xform.basis * Basis(Vector3.BACK, 0.14 * sin(t * TAU))
        intro_frames[i] = xform

func _start_intro() -> void:
    camera.projection = Camera3D.PROJECTION_PERSPECTIVE
    camera.fov = configured_fov
    camera.position = _spawn_position() + Vector3(-180, 105, 180)
    camera.look_at(_spawn_position() + Vector3(650, 0, -950), Vector3.UP)
    for i in gates.size():
        get_node("RaceGate_%d" % i).hide()
    if menu_reel_player:
        menu_reel_player.show()
        if not menu_reel_player.is_playing():
            menu_reel_player.play()
        return
    _bake_intro_frames()
    intro_plane = _make_plane_visual(-1, 1)
    _update_intro()

func _process(delta: float) -> void:
    _hud_toast_timer = maxf(0.0, _hud_toast_timer - delta)
    if _ach_toast_timer > 0.0:
        _ach_toast_timer = maxf(0.0, _ach_toast_timer - delta)
        if _ach_toast_timer <= 0.0 and _ach_toast:
            _ach_toast.hide()
    _prefetch_cities(delta)
    _update_edge_fog()
    var busy := map_loading or not city_requests.is_empty()
    if time_of_day_preset == 0:
        sky_clock = fposmod(sky_clock + delta, SKY_CYCLE_SECONDS)
        weather_clock = fposmod(sky_clock, WEATHER_CYCLE_SECONDS)
    else:
        weather_clock = fposmod(weather_clock + delta, WEATHER_CYCLE_SECONDS)
    sky_update_clock += delta
    # Subtle distant lightning flash + delayed thunder during active heavy rain squalls
    if not is_dedicated and not busy and weather_intensity > 0.78:
        _lightning_cooldown -= delta
        if _lightning_cooldown <= 0.0:
            _lightning_cooldown = randf_range(14.0, 24.0)
            _lightning_flash = 1.0
            _pending_thunder_timer = randf_range(0.55, 1.45)
    if _pending_thunder_timer >= 0.0:
        _pending_thunder_timer -= delta
        if _pending_thunder_timer < 0.0 and flight_audio and _is_in_active_flight() and not leaving:
            flight_audio.play_thunder()
    if _lightning_flash > 0.001:
        _lightning_flash = maxf(0.0, _lightning_flash - delta * 6.8)
        if sky_environment != null:
            sky_environment.ambient_light_energy = 0.86 + _lightning_flash * 0.95
    if sky_update_clock >= 0.5 and not busy:
        sky_update_clock = fposmod(sky_update_clock, 0.5)
        _set_sky_time(sky_clock) # Rebuilding the procedural sky every frame is unnecessary.
    if intro_plane and menu.visible:
        intro_clock += minf(delta, 1.0 / 30.0) if busy else delta
        _update_intro()
    # Advance smoothly-drifting client render clock (PLL) for jitter-free multiplayer interpolation
    var is_remote_client: bool = not multiplayer.is_server()
    if is_remote_client and _client_render_clock >= 0.0 and _client_latest_srv_t > 0.0:
        var target_rt: float = _client_latest_srv_t - MP_INTERP_DELAY
        var clk_err: float = target_rt - _client_render_clock
        if absf(clk_err) > 0.25:
            _client_render_clock = target_rt
        else:
            # Gentle phase-locked drift (±6% max speed adjustment) absorbs network jitter with zero visible speed-up/slow-down
            var rate: float = clampf(1.0 + clk_err * 2.2, 0.94, 1.06)
            _client_render_clock += delta * rate

    var phys_frac: float = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
    for id in visuals:
        var v: Dictionary = visuals[id]
        var plane: Node3D = v.node
        var air_refuel_locked: bool = (id == local_id and service_cutscene != null and service_cutscene.active and service_cutscene.mode == "air_refuel")
        if is_remote_client and not v.get("destroyed", false) and not air_refuel_locked:
            var sampled: Dictionary = _sample_visual_interp_buffer(v, _client_render_clock)
            if not sampled.is_empty():
                plane.position = sampled.p
                plane.basis = Basis(sampled.q)
            else:
                var t_vel: Vector3 = v.get("target_velocity", Vector3.ZERO)
                v.target_position = Vector3(v.target_position) + t_vel * delta
                plane.position = plane.position.lerp(v.target_position, 1.0 - exp(-16.0 * delta))
                plane.basis = plane.basis.slerp(v.target_basis, 1.0 - exp(-16.0 * delta))
        elif not v.get("destroyed", false) and v.has("prev_phys_pos") and v.has("prev_phys_q"):
            # Exact physics-tick interpolation on Host / Singleplayer eliminates 60Hz-vs-144Hz micro-stutter
            var prev_p: Vector3 = v["prev_phys_pos"]
            var cur_p: Vector3 = v.target_position
            if prev_p.distance_squared_to(cur_p) > 2025.0:
                plane.position = cur_p
                plane.basis = v.target_basis
            else:
                plane.position = prev_p.lerp(cur_p, phys_frac)
                var prev_q: Quaternion = v["prev_phys_q"]
                var cur_q: Quaternion = v.target_basis.get_rotation_quaternion()
                plane.basis = Basis(prev_q.slerp(cur_q, phys_frac))
        else:
            var blend := 1.0 - exp(-16.0 * delta)
            plane.position = plane.position.lerp(v.target_position, blend)
            plane.basis = plane.basis.slerp(v.target_basis, blend)
        if v.has("trails"):
            if not v.get("destroyed", false):
                var offs: Array = v.get("trail_offsets", [Vector3(-2.03, -0.028, 0.7), Vector3(2.03, -0.028, 0.7), Vector3(0.0, -0.035, 2.59)])
                var left_tip: Vector3 = plane.global_transform * Vector3(offs[0])
                var right_tip: Vector3 = plane.global_transform * Vector3(offs[1])
                var exhaust: Vector3 = plane.global_transform * Vector3(offs[2])
                var prev_b: Basis = v.get("prev_trail_basis", plane.global_basis)
                var turn_rate: float = prev_b.get_rotation_quaternion().angle_to(plane.global_basis.get_rotation_quaternion()) / maxf(0.008, delta)
                v["prev_trail_basis"] = plane.global_basis
                var spd_t: float = float(v.get("speed", 0.0))
                var g_vortex: float = clampf((absf(float(v.get("g_load", 1.0))) - 3.6) / 3.2, 0.0, 1.0)
                var aoa_vortex: float = clampf((absf(float(v.get("aoa_deg", 0.0))) - 8.5) / 10.0, 0.0, 1.0)
                var g_factor: float = maxf(maxf(g_vortex, aoa_vortex), clampf((turn_rate - 0.45) / 1.45, 0.0, 1.0)) * clampf(spd_t / 60.0, 0.0, 1.0)
                var boost_f: float = 1.0 if bool(v.get("boosting", false)) else 0.0
                # Realism High-Altitude Condensation Contrails (helps spot bogeys visually above 220m AGL)
                var alt_agl_c: float = plane.global_position.y - _current_sea_level()
                var contrail_k: float = clampf((alt_agl_c - (210.0 if _is_realism_mode() else 330.0)) / 140.0, 0.0, 1.0) * clampf(spd_t / 60.0, 0.0, 1.0)
                var wing_w: float = lerpf(0.28, 2.45, maxf(maxf(g_factor, boost_f * 0.40), contrail_k * 0.85))
                var wing_a: float = lerpf(0.06, 1.0, maxf(maxf(g_factor, boost_f * 0.35), contrail_k * 0.92))
                v.trails[0].update_trail(left_tip, wing_w, wing_a)
                v.trails[1].update_trail(right_tip, wing_w, wing_a)
                v.trails[2].update_trail(exhaust, 1.0 + boost_f * 0.9 + contrail_k * 0.7, 0.7 + boost_f * 0.3)
                # Animate subtle, airy 3D Wing-Root Vapor Sheets (only during hard high-G pulls) & Transonic Shockwave Collar
                var vap_node: Node3D = v.get("wing_vapor_node")
                if is_instance_valid(vap_node):
                    var hide_vap_fp: bool = (id == local_id and (first_person or _is_local_wso()))
                    var vap_k: float = clampf((g_factor - 0.48) / 0.52, 0.0, 1.0)
                    vap_node.visible = (not hide_vap_fp) and vap_k > 0.05
                    if vap_node.visible:
                        var v_jit: float = 0.94 + 0.10 * sin(float(Time.get_ticks_msec()) * 0.045 + float(id))
                        vap_node.scale = Vector3(1.0 + vap_k * 0.18, 1.0, (0.78 + vap_k * 0.42) * v_jit)
                        var vmat = v.get("wing_vapor_mat")
                        if vmat is ShaderMaterial:
                            vmat.set_shader_parameter("intensity", vap_k * 0.36)
                        elif vmat is StandardMaterial3D:
                            vmat.albedo_color = Color(0.94, 0.97, 1.0, vap_k * 0.08)
                var mach_node: MeshInstance3D = v.get("mach_cone_mesh")
                if is_instance_valid(mach_node):
                    var m_spd: float = float(v.get("speed", 0.0))
                    # Authentic transonic Prandtl-Glauert vapor band (peaks ~138-156 m/s, fades cleanly above/below)
                    var band_in: float = clampf((m_spd - 126.0) / 14.0, 0.0, 1.0)
                    var band_out: float = clampf((174.0 - m_spd) / 18.0, 0.0, 1.0)
                    var mach_k: float = band_in * band_out
                    if boost_f > 0.5 and m_spd > 118.0 and m_spd < 155.0:
                        mach_k = maxf(mach_k, clampf((m_spd - 118.0) / 14.0, 0.0, 0.65) * band_out)
                    # Keep 1st-person cockpit windshield crystal clear
                    var hide_fp: bool = (id == local_id and (first_person or _is_local_wso()))
                    mach_node.visible = (not hide_fp) and mach_k > 0.05
                    if mach_node.visible:
                        var m_jit: float = 0.96 + 0.06 * sin(float(Time.get_ticks_msec()) * 0.055 + float(id) * 2.1)
                        mach_node.scale = Vector3(m_jit, 0.90 + mach_k * 0.25, m_jit)
                        var mmat = v.get("mach_cone_mat")
                        if mmat is ShaderMaterial:
                            mmat.set_shader_parameter("intensity", mach_k)
                        elif mmat is StandardMaterial3D:
                            mmat.albedo_color = Color(0.92, 0.96, 1.0, mach_k * 0.14)
            else:
                v.trails[0].clear_trail()
                v.trails[1].clear_trail()
                v.trails[2].clear_trail()
                var wk: WaterWakeRibbon3D = v.get("water_wake")
                if is_instance_valid(wk):
                    wk.clear_wake()
                var vap_off: Node3D = v.get("wing_vapor_node")
                if is_instance_valid(vap_off):
                    vap_off.visible = false
                var mach_off: MeshInstance3D = v.get("mach_cone_mesh")
                if is_instance_valid(mach_off):
                    mach_off.visible = false
        # Animate 3D Spawn Shield Bubble, Rotating Golden Ace Crown, Realism Canopy Sun Glint, and Damage Oil Smoke
        var alive_v: bool = not bool(v.get("destroyed", false))
        var t_sec_v: float = float(Time.get_ticks_msec()) * 0.001
        var sh_mi: MeshInstance3D = v.get("spawn_shield_mesh")
        if is_instance_valid(sh_mi):
            var si_rem: float = float(v.get("spawn_invuln", 0.0))
            var hide_sh_fp: bool = (id == local_id and (first_person or _is_local_wso()))
            if alive_v and si_rem > 0.04 and not hide_sh_fp:
                sh_mi.visible = true
                var pulse: float = 1.0 + 0.045 * sin(t_sec_v * 14.0)
                sh_mi.scale = Vector3(1.15 * pulse, 0.62 * pulse, 1.45 * pulse)
                sh_mi.rotation.y += delta * 1.4
                var sh_mat: Material = v.get("spawn_shield_mat")
                if sh_mat is ShaderMaterial:
                    var alpha_s: float = clampf(si_rem / 2.5, 0.0, 1.0) * (0.78 + 0.22 * sin(t_sec_v * 18.0))
                    (sh_mat as ShaderMaterial).set_shader_parameter("shield_alpha", alpha_s)
                elif sh_mat is StandardMaterial3D:
                    var alpha_s: float = clampf(si_rem / 2.5, 0.0, 1.0) * (0.20 + 0.10 * sin(t_sec_v * 18.0))
                    (sh_mat as StandardMaterial3D).albedo_color = Color(0.18, 0.92, 1.0, alpha_s)
            else:
                sh_mi.visible = false
        var ace_node: Node3D = v.get("ace_crown_node")
        if is_instance_valid(ace_node):
            var is_ace_v: bool = alive_v and bool(v.get("is_ace", false)) and not _is_realism_mode()
            ace_node.visible = is_ace_v
            if is_ace_v:
                ace_node.rotation.y = t_sec_v * 2.2 + float(id)
                ace_node.position.y = 3.2 + 0.35 * sin(t_sec_v * 3.8)
        var glint_mi: MeshInstance3D = v.get("sun_glint_mesh")
        if is_instance_valid(glint_mi):
            var show_glint := false
            if alive_v and _is_realism_mode() and id != local_id and camera and is_instance_valid(camera):
                var g_dist: float = camera.global_position.distance_to(plane.global_position)
                if g_dist >= 650.0 and g_dist <= 2500.0:
                    var glint_wave: float = sin(t_sec_v * 2.4 + float(id) * 2.7) * sin(t_sec_v * 0.9 + float(id) * 1.3)
                    if glint_wave > 0.58:
                        show_glint = true
                        var intensity: float = clampf((glint_wave - 0.58) / 0.42, 0.0, 1.0)
                        var sc_g: float = lerpf(0.7, 2.2, clampf((g_dist - 650.0) / 1600.0, 0.0, 1.0)) * (0.6 + 0.6 * intensity)
                        glint_mi.scale = Vector3(sc_g, sc_g, sc_g)
                        var gmat: StandardMaterial3D = v.get("sun_glint_mat")
                        if gmat:
                            gmat.albedo_color = Color(1.0, 0.96, 0.78, intensity * 0.85)
            glint_mi.visible = show_glint
        # Localized 3D Component Damage Smoke, Engine Fire & Catastrophic Part Shear-Off
        var cd_map: Dictionary = v.get("component_damage", {}) if v.get("component_damage") is Dictionary else {}
        var w_fuse: float = float(cd_map.get(AirframeDamage.Component.FUSELAGE, 0.0))
        var w_lw: float = float(cd_map.get(AirframeDamage.Component.LEFT_WING, 0.0))
        var w_rw: float = float(cd_map.get(AirframeDamage.Component.RIGHT_WING, 0.0))
        var w_le: float = float(cd_map.get(AirframeDamage.Component.LEFT_ENGINE, 0.0))
        var w_re: float = float(cd_map.get(AirframeDamage.Component.RIGHT_ENGINE, 0.0))
        var w_tail: float = float(cd_map.get(AirframeDamage.Component.TAIL, 0.0))
        var is_twin_v: bool = AirframeDamage.is_twin_engine(int(v.get("type", 0)))
        if alive_v:
            var v_hp: float = float(v.get("hp", 100.0))
            var v_max: float = maxf(1.0, float(v.get("max_hp", 100.0)))
            var hp_ratio: float = v_hp / v_max
            var max_eng_w: float = maxf(w_le, w_re if is_twin_v else 0.0)
            var max_comp_w: float = maxf(maxf(maxf(w_lw, w_rw), maxf(w_tail, w_fuse)), max_eng_w)
            if hp_ratio < 0.52 or max_comp_w >= 0.30:
                var acc: float = float(v.get("_smoke_accum", 0.0)) + delta
                var interval: float = 0.055 if (hp_ratio < 0.28 or max_eng_w >= 0.68) else 0.11
                if acc >= interval:
                    v["_smoke_accum"] = 0.0
                    var offs_s: Array = v.get("trail_offsets", [Vector3(-2.0, -0.02, 0.7), Vector3(2.0, -0.02, 0.7), Vector3(0.0, -0.02, 2.6)])
                    var ex_base: Vector3 = Vector3(offs_s[2])
                    var emitted := false
                    if w_le >= 0.30:
                        var l_ex: Vector3 = ex_base + (Vector3(-0.42, 0.0, 0.0) if is_twin_v else Vector3.ZERO)
                        _spawn_damage_smoke_puff(plane.global_transform * l_ex, w_le >= 0.65)
                        emitted = true
                    if is_twin_v and w_re >= 0.30:
                        var r_ex: Vector3 = ex_base + Vector3(0.42, 0.0, 0.0)
                        _spawn_damage_smoke_puff(plane.global_transform * r_ex, w_re >= 0.65)
                        emitted = true
                    if w_lw >= 0.38:
                        _spawn_damage_smoke_puff(plane.global_transform * (Vector3(offs_s[0]) * 0.65), w_lw >= 0.80)
                        emitted = true
                    if w_rw >= 0.38:
                        _spawn_damage_smoke_puff(plane.global_transform * (Vector3(offs_s[1]) * 0.65), w_rw >= 0.80)
                        emitted = true
                    if w_tail >= 0.42:
                        _spawn_damage_smoke_puff(plane.global_transform * (ex_base + Vector3(0.0, 0.55, 0.1)), false)
                        emitted = true
                    if not emitted:
                        _spawn_damage_smoke_puff(plane.global_transform * ex_base, hp_ratio < 0.26 or w_fuse >= 0.75)
                else:
                    v["_smoke_accum"] = acc
            # Runway Takeoff Launch Steam / Tire-Touchdown Smoke & Low-Altitude Water-Skim Spray
            var on_g_v: bool = bool(v.get("on_ground", false))
            var was_g_v: bool = bool(v.get("_prev_on_ground", on_g_v))
            v["_prev_on_ground"] = on_g_v
            var spd_v_fx: float = float(v.get("speed", 0.0))
            if on_g_v and not was_g_v and spd_v_fx > 14.0:
                # Crisp twin tire-touchdown smoke burst!
                for wx_t in [-1.1, 1.1]:
                    _spawn_white_mist_puff(plane.global_transform * Vector3(wx_t, -1.15, 0.4), 0.7, 2.8, 0.95, Vector3(0.0, 0.5, 0.0))
            var mist_acc: float = float(v.get("_mist_accum", 0.0)) + delta
            if on_g_v and spd_v_fx > 18.0 and float(v.get("throttle", 0.0)) > 0.45:
                # Wispy carrier/runway launch steam trail!
                if mist_acc >= 0.07:
                    v["_mist_accum"] = 0.0
                    _spawn_white_mist_puff(plane.global_transform * Vector3(0.0, -1.18, 2.8), 0.42, 1.85, 0.72, Vector3(0.0, 0.35, 0.0))
                else:
                    v["_mist_accum"] = mist_acc
            elif not on_g_v and spd_v_fx > 42.0:
                var sea_fx_y: float = _current_sea_level()
                var agl_water: float = plane.global_position.y - sea_fx_y
                if agl_water > 0.5 and agl_water < 24.0:
                    # Bright frothy white water-skim jet-wash spray!
                    if mist_acc >= 0.055:
                        v["_mist_accum"] = 0.0
                        var w_pt := Vector3(plane.global_position.x, sea_fx_y + 0.3, plane.global_position.z) + plane.global_basis.z * 5.0
                        _spawn_white_mist_puff(w_pt, 0.55, 2.2, 0.58, Vector3(0.0, 1.4, 0.0))
                    else:
                        v["_mist_accum"] = mist_acc
            # Catastrophic 3D sheared-off wing/tail: physically sever real 3D model geometry when component hits >= 0.98 wear!
            var sheared: Dictionary = v.get("_sheared_parts", {})
            var had_sheared: bool = not sheared.is_empty()
            var offs_d: Array = v.get("trail_offsets", [Vector3(-2.0, -0.02, 0.7), Vector3(2.0, -0.02, 0.7), Vector3(0.0, -0.02, 2.6)])
            for part_check in [[AirframeDamage.Component.LEFT_WING, w_lw, Vector3(offs_d[0]) * 0.65, Vector3(1.8, 0.14, 1.2)], [AirframeDamage.Component.RIGHT_WING, w_rw, Vector3(offs_d[1]) * 0.65, Vector3(1.8, 0.14, 1.2)], [AirframeDamage.Component.TAIL, w_tail, Vector3(offs_d[2]) + Vector3(0.0, 0.55, 0.0), Vector3(0.16, 1.2, 1.1)]]:
                var cid: int = int(part_check[0])
                var cw_val: float = float(part_check[1])
                if cw_val >= 0.98 and not bool(sheared.get(cid, false)):
                    sheared[cid] = true
                    v["_sheared_parts"] = sheared
                    var sev_res: Dictionary = AirframeFracture.sever_part(plane, v.get("model_root"), cid)
                    if flight_audio and not leaving:
                        flight_audio.play_part_shear(plane.global_position)
                    if not sev_res.is_empty() and is_instance_valid(sev_res.get("node")):
                        _spawn_sheared_part_debris(Vector3(sev_res["world_pos"]), Basis(sev_res["basis"]), Vector3(part_check[3]), -plane.global_basis.z * float(v.get("speed", 60.0)), sev_res["node"])
                    else:
                        _spawn_sheared_part_debris(plane.global_transform * Vector3(part_check[2]), plane.global_basis, Vector3(part_check[3]), -plane.global_basis.z * float(v.get("speed", 60.0)))
                elif cw_val < 0.1 and sheared.has(cid):
                    sheared.erase(cid)
                    v["_sheared_parts"] = sheared
            if had_sheared and sheared.is_empty():
                AirframeFracture.restore_all(v.get("model_root"))
        if v.has("afterburners"):
            var ab_nodes: Array = v["afterburners"]
            var ab_mat: ShaderMaterial = v.get("afterburner_mat")
            var in_runway_service: bool = float(v.get("rearm_progress", 0.0)) > 0.005 or (id == local_id and service_cutscene != null and service_cutscene.active and service_cutscene.mode == "runway")
            var alive_ab: bool = not v.get("destroyed", false) and not in_runway_service
            var th_ab: float = clampf(float(v.get("throttle", 0.5)), 0.0, 1.0)
            var bst_ab: bool = bool(v.get("boosting", false))
            var ab_pwr: float = clampf(th_ab * 0.78 + (0.75 if bst_ab else 0.0), 0.0, 1.55)
            var flicker: float = 0.90 + 0.14 * sin(Time.get_ticks_msec() * 0.048 + float(id) * 1.7)
            if ab_mat != null:
                ab_mat.set_shader_parameter("power", ab_pwr)
            for ab_i in range(ab_nodes.size()):
                var ab_node = ab_nodes[ab_i]
                if is_instance_valid(ab_node):
                    # Dead/damaged engine sputters or extinguishes its specific afterburner plume!
                    var this_eng_w: float = w_re if (is_twin_v and ab_i == 1) else w_le
                    var eng_flameout: bool = this_eng_w >= 0.82 or (this_eng_w >= 0.58 and sin(t_sec_v * 23.0 + float(ab_i) * 3.1) > 0.35)
                    ab_node.visible = alive_ab and ab_pwr > 0.16 and not eng_flameout
                    if ab_node.visible:
                        var eng_scale: float = clampf(1.0 - this_eng_w * 0.6, 0.35, 1.0)
                        var len_s: float = (0.55 + ab_pwr * 1.45) * flicker * eng_scale
                        var rad_s: float = (0.78 + ab_pwr * 0.36) * (0.95 + 0.06 * flicker) * eng_scale
                        ab_node.scale = Vector3(rad_s, rad_s, len_s)
        if v.has("airframe_pose") and not v.get("destroyed", false):
            var pose = v["airframe_pose"]
            var th_v: float = clampf(float(v.get("throttle", 0.5)) + (0.35 if bool(v.get("boosting", false)) else 0.0), 0.0, 1.0)
            var brk_v: float = 0.85 if bool(v.get("braking", false)) else 0.0
            var yaw_v := 0.0
            var pitch_v := 0.0
            if players.has(id):
                var ctl: Vector3 = players[id].get("controls", Vector3.ZERO)
                pitch_v = clampf(absf(ctl.x), 0.0, 1.0)
                yaw_v = clampf(ctl.z, -1.0, 1.0)
            # Smooth control-surface deflection & damp F-16 (type 0) morph amplitude so the airframe stays crisp and rigid
            var pose_blend: float = 1.0 - exp(-10.0 * delta)
            var surf_scale: float = 0.30 if int(v.get("type", 0)) == 0 else 1.0
            var sm_dep: float = lerpf(float(v.get("_pose_dep", 0.0)), maxf(pitch_v * 0.65, brk_v) * surf_scale, pose_blend)
            var sm_yaw: float = lerpf(float(v.get("_pose_yaw", 0.0)), yaw_v * surf_scale, pose_blend)
            var sm_flp: float = lerpf(float(v.get("_pose_flp", 0.0)), maxf(brk_v, pitch_v * 0.5) * surf_scale, pose_blend)
            v["_pose_dep"] = sm_dep
            v["_pose_yaw"] = sm_yaw
            v["_pose_flp"] = sm_flp
            pose.set_pose(th_v, sm_dep, sm_yaw, sm_flp)
    _update_airfield_aaa_turrets(delta)
    _update_awacs_tankers(delta)
    _update_sam_batteries(delta)
    _update_damage_and_flak_puffs(delta)
    var cam_host_id: int = _local_host_id()
    if local_spectating and session_phase == SessionPhase.IN_MATCH:
        if _spectate_target_id <= 0 or not visuals.has(_spectate_target_id) or bool(visuals[_spectate_target_id].get("destroyed", false)):
            _cycle_spectate_target(1)
        if _spectate_target_id > 0 and visuals.has(_spectate_target_id):
            cam_host_id = _spectate_target_id
        if combat_hud:
            var sp_t: int = int(visuals.get(_spectate_target_id, {}).get("type", 0))
            combat_hud.spectator_hud_state = {
                "active": true,
                "target_name": _get_pilot_name(_spectate_target_id) if _spectate_target_id > 0 else "SEARCHING...",
                "target_plane": TYPES[clampi(sp_t, 0, TYPES.size() - 1)] if _spectate_target_id > 0 else "",
            }
            combat_hud.visible = _is_in_active_flight()
    elif combat_hud and not combat_hud.spectator_hud_state.is_empty():
        combat_hud.spectator_hud_state = {}
    if _air_refuel_cooldown > 0.0:
        _air_refuel_cooldown = maxf(0.0, _air_refuel_cooldown - delta)
    var cutscene_driving_cam := false
    var cutscene_handoff := false
    if service_cutscene and cam_host_id > 0 and visuals.has(cam_host_id):
        var lv_cs: Dictionary = visuals[cam_host_id]
        var lv_node: Node3D = lv_cs.get("node")
        var lv_rearm_p: float = float(lv_cs.get("rearm_progress", 0.0))
        if lv_rearm_p <= 0.005:
            _runway_cutscene_done = false
        # Auto-trigger Runway Rearm/Repair Monster Hunter Cutscene when local plane begins servicing
        if not service_cutscene.active and not _runway_cutscene_done and session_phase == SessionPhase.IN_MATCH and not bool(lv_cs.get("destroyed", false)):
            if lv_rearm_p > 0.005 and is_instance_valid(lv_node):
                service_cutscene.start_runway_cutscene(lv_node, int(lv_cs.get("type", 0)), RUNWAY_CUTSCENE_SECONDS)
                service_cutscene.elapsed = clampf(lv_rearm_p * AIRFIELD_REARM_SECONDS, 0.0, RUNWAY_CUTSCENE_SECONDS * 0.5)
        if service_cutscene.active:
            var runway_ended: bool = service_cutscene.mode == "runway" and lv_rearm_p <= 0.005
            if bool(lv_cs.get("destroyed", false)) or session_phase != SessionPhase.IN_MATCH or runway_ended:
                service_cutscene.stop_cutscene()
                if camera and is_instance_valid(camera):
                    camera.near = 5.0
                    camera.fov = configured_fov
                if combat_hud:
                    combat_hud.cutscene_hud_state = {}
            else:
                # Allow instant break-away cancel during in-air refueling cutscene (0.65s grace for held approach keys)
                if service_cutscene.mode == "air_refuel":
                    var wants_break: bool = Input.is_key_pressed(KEY_ESCAPE)
                    if not wants_break and service_cutscene.elapsed > 0.65:
                        wants_break = Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_D)
                    if wants_break:
                        service_cutscene.stop_cutscene()
                        _air_refuel_tanker_idx = -1
                        _air_refuel_cooldown = 10.0
                        if not multiplayer.is_server() and _is_net_peer():
                            _rpc_request_air_refuel.rpc_id(1, -1, false)
                        elif players.has(local_id):
                            players[local_id]["air_refuel_tanker"] = -1
                            players[local_id]["air_refuel_timer"] = 0.0
                        if camera and is_instance_valid(camera):
                            camera.near = 5.0
                            camera.fov = configured_fov
                        if combat_hud:
                            combat_hud.cutscene_hud_state = {}
                if service_cutscene.active:
                    var cstate: Dictionary = service_cutscene.update_cutscene(delta)
                    cutscene_driving_cam = bool(cstate.get("active", false))
                    if cutscene_driving_cam:
                        if is_instance_valid(lv_node):
                            lv_node.visible = true
                        var c_node: Node3D = lv_cs.get("cockpit")
                        if is_instance_valid(c_node):
                            c_node.visible = false
                        if camera and is_instance_valid(camera):
                            camera.near = 0.25
                            camera.global_position = service_cutscene.cam_world_pos
                            camera.look_at(service_cutscene.cam_look_pos, Vector3.UP)
                            camera.fov = service_cutscene.cam_fov
                        if combat_hud:
                            combat_hud.cutscene_hud_state = cstate
                    else:
                        # The director already restored the receiver; don't render the old shot.
                        cutscene_handoff = true
                        _apply_camera_visibility()
                        if _is_local_wso() and is_instance_valid(lv_node):
                            lv_node.hide()
                        if bool(cstate.get("finished", false)):
                            if service_cutscene.mode == "runway":
                                _runway_cutscene_done = true
                            elif service_cutscene.mode == "air_refuel":
                                _air_refuel_tanker_idx = -1
                                _air_refuel_cooldown = 10.0
                                if not multiplayer.is_server() and _is_net_peer():
                                    _rpc_request_air_refuel.rpc_id(1, -1, false)
                                elif players.has(local_id):
                                    players[local_id]["air_refuel_tanker"] = -1
                                    players[local_id]["air_refuel_timer"] = 0.0
                        if camera and is_instance_valid(camera):
                            camera.near = 5.0
                            camera.fov = configured_fov
                        if combat_hud:
                            combat_hud.cutscene_hud_state = {}
        elif combat_hud and not combat_hud.cutscene_hud_state.is_empty():
            combat_hud.cutscene_hud_state = {}
            if camera and is_instance_valid(camera):
                camera.near = 5.0
                camera.fov = configured_fov

    if cam_host_id > 0 and visuals.has(cam_host_id):
        if not cutscene_driving_cam:
            _follow_camera(visuals[cam_host_id].node, delta, cutscene_handoff)
        if not is_dedicated and not flight_audio:
            flight_audio = FlightAudio.create(self)
        if flight_audio:
            var visual: Dictionary = visuals[cam_host_id]
            var audio_active: bool = _is_in_active_flight() and not visual.get("destroyed", false) and not leaving
            if not audio_active:
                _local_gun_trigger_held = false
                _cached_rwr_locked = false
                visual["_was_reloading"] = false
                visual["_was_overheated"] = false
                flight_audio.silence_all()
            else:
                var forward: Vector3 = -visual.node.global_basis.z.normalized()
                var rotation: Quaternion = visual.node.global_basis.get_rotation_quaternion()
                var turn := 0.0 if audio_forward == Vector3.ZERO or delta <= 0.0 else clampf(audio_rotation.angle_to(rotation) / delta, 0.0, 1.0)
                audio_forward = forward
                audio_rotation = rotation
                var cd_aud: Dictionary = visual.get("component_damage", {}) if visual.get("component_damage") is Dictionary else {}
                var aud_twin: bool = AirframeDamage.is_twin_engine(int(visual.get("type", 0)))
                var aud_le: float = float(cd_aud.get(AirframeDamage.Component.LEFT_ENGINE, 0.0))
                var aud_re: float = float(cd_aud.get(AirframeDamage.Component.RIGHT_ENGINE, 0.0))
                var aud_eng_w: float = ((aud_le + aud_re) * 0.5) if aud_twin else aud_le
                var aud_air_w: float = maxf(
                    maxf(float(cd_aud.get(AirframeDamage.Component.LEFT_WING, 0.0)), float(cd_aud.get(AirframeDamage.Component.RIGHT_WING, 0.0))),
                    maxf(float(cd_aud.get(AirframeDamage.Component.TAIL, 0.0)), float(cd_aud.get(AirframeDamage.Component.FUSELAGE, 0.0)))
                )
                var ab_aud_active: bool = bool(visual.get("boosting", false)) and float(visual.get("boost", 1.0)) > 0.02 and aud_eng_w < 0.90
                flight_audio.update_flight(
                    float(visual.get("throttle", 0.5)),
                    float(visual.get("speed", 0.0)),
                    turn,
                    maxf(0.0, -forward.y),
                    first_person or _is_local_wso(),
                    true,
                    delta,
                    aud_eng_w,
                    aud_air_w,
                    ab_aud_active,
                    float(visual.get("stall_ratio", 0.0)),
                    float(visual.get("g_load", 1.0)),
                    float(visual.get("g_stamina", 1.0)),
                    bool(visual.get("on_ground", false)),
                    bool(visual.get("braking", false)),
                    float(visual.get("gear_progress", 0.0)),
                    rain_intensity
                )
                var cur_gw: float = float(visual.get("gear_warn_timer", 0.0))
                if cur_gw > 2.2 and float(visual.get("_prev_gw", 0.0)) <= 2.2 and not local_spectating:
                    flight_audio.play_gear_overspeed()
                visual["_prev_gw"] = cur_gw
                var cur_ovr: bool = bool(visual.get("is_overheated", false))
                if cur_ovr and not bool(visual.get("_was_overheated", false)) and not local_spectating and not _is_local_wso():
                    flight_audio.play_gun_overheat()
                visual["_was_overheated"] = cur_ovr
                var cur_rl: bool = float(visual.get("reload_timer", 0.0)) > 0.01
                var prev_rl: bool = bool(visual.get("_was_reloading", false))
                if cur_rl != prev_rl and not local_spectating and not _is_local_wso():
                    flight_audio.play_reload_sfx(not cur_rl)
                visual["_was_reloading"] = cur_rl
                # Offensive seeker tone (when local player has missiles selected and is acquiring or locked)
                var my_wpn: int = int(visual.get("selected_weapon", visual.get("wpn", 0)))
                var my_lk_st: int = int(visual.get("lock_state", visual.get("lk_st", 0)))
                if my_wpn == 2:
                    flight_audio.set_seeker_tone(my_lk_st)
                else:
                    flight_audio.set_seeker_tone(0)

                var local_gun_active: bool = (
                    not _is_local_wso()
                    and not local_spectating
                    and _local_gun_trigger_held
                    and not bool(visual.get("is_overheated", false))
                    and local_weapon_slot != 2
                    and (not bool(visual.get("realism_mode", false)) or (int(visual.get("mag_ammo", 1)) > 0 and float(visual.get("reload_timer", 0.0)) <= 0.0))
                )
                var is_browning: bool = (int(visual.get("type", 0)) == 0)
                flight_audio.set_local_gun_firing(local_gun_active, local_weapon_slot == 1, true, is_browning)
                # Empty-ammo mechanical click in Realism mode when pulling trigger with 0 rounds in mag
                if not local_spectating and _is_realism_mode() and _local_gun_trigger_held and not local_gun_active and int(visual.get("mag_ammo", 1)) <= 0:
                    flight_audio.play_empty_click()
                # GPWS Terrain Pull-Up warning using true terrain AGL (raycast down) + sea-level fallback
                if not local_spectating and not bool(visual.get("on_ground", false)) and not bool(visual.get("gear_deployed", false)) and float(visual.get("vertical_speed", 0.0)) < -18.0:
                    var g_pos: Vector3 = visual.node.global_position
                    var ground_y: float = _current_sea_level()
                    var sp_gpws := get_world_3d().direct_space_state if get_world_3d() else null
                    if sp_gpws != null:
                        var q_gpws := PhysicsRayQueryParameters3D.create(g_pos, g_pos + Vector3.DOWN * 75.0)
                        q_gpws.collision_mask = 1
                        var hit_gpws := sp_gpws.intersect_ray(q_gpws)
                        if not hit_gpws.is_empty():
                            ground_y = maxf(ground_y, float(hit_gpws.position.y))
                    if (g_pos.y - ground_y) < 65.0:
                        flight_audio.play_pull_up_warning()

                # Defensive RWR missile lock warning audio alert (uses physics-thread cached LOS; zero raycasts in _process)
                var is_rwr_locked: bool = _cached_rwr_locked
                if not is_rwr_locked and combat_hud and (not combat_hud.missile_threats.is_empty() or combat_hud.sam_warning_active):
                    is_rwr_locked = true
                if combat_hud:
                    combat_hud.use_cached_los = true
                    combat_hud.enemy_lock_warning = is_rwr_locked
                    combat_hud.target_los_cache = _target_los_cache
                flight_audio.set_rwr_lock(is_rwr_locked)
    elif flight_audio:
        audio_forward = Vector3.ZERO
        _cached_rwr_locked = false
        flight_audio.silence_all()

    var hud_host_id: int = _local_host_id()
    if combat_hud and hud_host_id > 0 and visuals.has(hud_host_id):
        var alive: bool = not visuals[hud_host_id].get("destroyed", false)
        var in_flight_now: bool = _is_in_active_flight()
        if not alive and _prev_local_alive and in_flight_now:
            _death_until_sec = Time.get_ticks_msec() * 0.001 + CRASH_WATCH_SECONDS
        elif alive:
            _death_killer_name = ""
            _death_weapon_name = ""
        _prev_local_alive = alive
        var show_death_hud: bool = (not alive) and in_flight_now and not _is_local_wso()
        combat_hud.death_overlay_state = {
            "active": show_death_hud,
            "killer": _death_killer_name,
            "weapon": _death_weapon_name,
            "respawn_rem": maxf(0.0, _death_until_sec - Time.get_ticks_msec() * 0.001),
        } if show_death_hud else {}
        combat_hud.local_ping_ms = int(visuals[hud_host_id].get("ping_ms", -1))
        var hud_active: bool = alive and in_flight_now
        combat_hud.visible = hud_active or show_death_hud
        combat_hud.wso_mode = _is_local_wso()
        combat_hud.wso_tgp_view = _is_local_wso() and wso_tgp_view
        combat_hud.wso_state_ref = _get_local_wso_hud_data()
        combat_hud.pilot_wso_badge = _get_pilot_wso_badge()
        combat_hud.external_spotted_ids = _get_wso_spotted_ids_for_local()
        if status and not map_loading and not menu.visible and not leaving:
            var show_status_bar: bool = not hud_active and not pause_menu.visible and not _settings_overlay_open() and session_phase == SessionPhase.IN_MATCH
            status.visible = show_status_bar
            if show_status_bar and _is_local_wso() and not alive:
                status.text = "JET DESTROYED  ·  RESPAWNING WITH PILOT  ·  PRESS [B] TO DETACH & FLY SOLO"
            if status.get_parent() is Control:
                (status.get_parent() as Control).visible = show_status_bar
        if hud_active:
            var projs: Array = combat_manager.active_projectiles if (combat_manager and multiplayer.is_server()) else client_projectiles
            var sb_data := get_scoreboard_data()
            combat_hud.active_game_mode = active_game_mode
            combat_hud.match_clock = float(sb_data.time_remaining)
            combat_hud.match_mode_name = str(sb_data.mode_name)
            combat_hud.winner_id = int(sb_data.winner_id)
            combat_hud.flight_notice = _hud_toast_text if _hud_toast_timer > 0.0 else ""
            combat_hud.course_gates = gates
            combat_hud.bomber_view = bomber_view
            combat_hud.bomber_zoom = bomber_zoom
            combat_hud.bomber_ccip = bomber_ccip
            combat_hud.map_bounds = _map_bounds()
            var local_type: int = clampi(int(visuals[hud_host_id].get("type", model_choice)), 0, FLIGHT.size() - 1)
            combat_hud.cruise_speed_kmh = float(FLIGHT[local_type].cruise) * 3.6
            combat_hud.max_speed_kmh = float(FLIGHT[local_type].max) * 3.6
            if not sb_data.entries.is_empty():
                var leader_entry: Dictionary = sb_data.entries[0].duplicate(true)
                var leader_id: int = int(leader_entry.get("id", -1))
                var is_local_ldr: bool = (leader_id == local_id)
                var local_entry: Dictionary = {}
                for e in sb_data.entries:
                    if int(e.get("id", -1)) == local_id:
                        local_entry = e
                        break
                var compare_entry: Dictionary = (sb_data.entries[1] if sb_data.entries.size() > 1 else {}) if is_local_ldr else local_entry
                var score_delta: int = 0
                var kills_delta: int = 0
                var gate_delta: int = 0
                var time_delta: float = 0.0
                if not compare_entry.is_empty():
                    score_delta = int(leader_entry.get("score", 0)) - int(compare_entry.get("score", 0))
                    kills_delta = int(leader_entry.get("kills", 0)) - int(compare_entry.get("kills", 0))
                    var total_g: int = maxi(1, gates.size())
                    var l_prog: int = int(leader_entry.get("lap", 0)) * total_g + int(leader_entry.get("gate", 0))
                    var c_prog: int = int(compare_entry.get("lap", 0)) * total_g + int(compare_entry.get("gate", 0))
                    gate_delta = l_prog - c_prog
                    time_delta = float(leader_entry.get("time", 0.0)) - float(compare_entry.get("time", 0.0))
                leader_entry["is_local_leader"] = is_local_ldr
                leader_entry["mode"] = active_game_mode
                leader_entry["total_gates"] = gates.size()
                leader_entry["team_1_score"] = int(sb_data.get("team_1_score", 0))
                leader_entry["team_2_score"] = int(sb_data.get("team_2_score", 0))
                leader_entry["score_delta"] = score_delta
                leader_entry["kills_delta"] = kills_delta
                leader_entry["gate_delta"] = gate_delta
                leader_entry["time_delta"] = time_delta
                combat_hud.match_leader = leader_entry
            else:
                combat_hud.match_leader = {}
            var gunnery_visual: Dictionary = visuals[hud_host_id]
            var muzzle := primary_muzzle(CombatHUD.gunnery_pose(gunnery_visual, gunnery_visual.node), int(gunnery_visual.type)) if _is_realism_mode() else Vector3.INF
            combat_hud.update_hud(camera, local_id, gunnery_visual, visuals, projs, mouse_aim, first_person, delta, muzzle)
            if first_person and not _is_local_wso() and gunnery_visual.has("cockpit"):
                gunnery_visual.cockpit.update_cockpit(combat_hud.get_cockpit_feed_data(), delta)
        elif show_death_hud:
            combat_hud.time_elapsed += delta
            combat_hud.camera_ref = camera
            combat_hud.queue_redraw()
    elif combat_hud and local_spectating and session_phase == SessionPhase.IN_MATCH and _is_in_active_flight():
        combat_hud.visible = true
        combat_hud.time_elapsed += delta
        combat_hud.camera_ref = camera
        combat_hud.queue_redraw()

    var active_proj_ids := {}
    var render_projs: Array = []
    if combat_manager and multiplayer.is_server():
        render_projs = combat_manager.active_projectiles
    else:
        var sea_y_cb: float = _current_sea_level()
        var bi := client_bullets.size() - 1
        while bi >= 0:
            var cb: Dictionary = client_bullets[bi]
            var prev_cb_p: Vector3 = cb.get("position", Vector3.ZERO)
            var cb_vel: Vector3 = cb.get("velocity", Vector3.ZERO)
            var next_cb_p: Vector3 = prev_cb_p + cb_vel * delta
            cb["lifetime"] = float(cb.get("lifetime", 0.0)) + delta
            if prev_cb_p.y > sea_y_cb and next_cb_p.y <= sea_y_cb:
                var wf: float = clampf((prev_cb_p.y - sea_y_cb) / maxf(0.001, prev_cb_p.y - next_cb_p.y), 0.0, 1.0)
                var w_pt: Vector3 = prev_cb_p.lerp(next_cb_p, wf)
                _spawn_bullet_water_splash(w_pt, bool(cb.get("is_cannon", false)), cb_vel)
                client_bullets.remove_at(bi)
                bi -= 1
                continue
            cb["position"] = next_cb_p
            if float(cb["lifetime"]) >= float(cb.get("max_lifetime", 1.2)):
                client_bullets.remove_at(bi)
            bi -= 1
        render_projs = client_projectiles + client_bullets
    for p in render_projs:
        var pid: int = int(p.get("id", 0))
        active_proj_ids[pid] = true
        var p_pos: Vector3 = p.get("position", Vector3.ZERO)
        var p_vel: Vector3 = p.get("velocity", Vector3.ZERO)
        if not multiplayer.is_server():
            p_pos += p_vel * delta
            p["position"] = p_pos
        var p_type: int = int(p.get("type", 1))
        if not projectile_visuals.has(pid):
            projectile_visuals[pid] = _create_projectile_visual(pid, p_type, bool(p.get("is_cannon", false)))
        var vis: Dictionary = projectile_visuals[pid]
        vis.node.global_position = p_pos
        if p_vel.length_squared() > 1.0:
            var p_dir: Vector3 = p_vel.normalized()
            var p_up: Vector3 = Vector3.FORWARD if absf(p_dir.y) > 0.98 else Vector3.UP
            vis.node.basis = Basis.looking_at(p_dir, p_up)
        if p_type == 0:
            var tracer: MeshInstance3D = vis.tracer
            var flight_distance := float(p.get("lifetime", 0.0)) * p_vel.length()
            tracer.scale.y = clampf(flight_distance / tracer.mesh.size.y, 0.001, 1.0)
        else:
            vis.trail.update_trail(p_pos)
        if vis.has("core_trail") and is_instance_valid(vis.core_trail):
            vis.core_trail.update_trail(p_pos)
        if p_type == 1 or p_type == 2 or p_type == 4 or p_type == 5:
            var puff_interval: float = 0.030 if p_type == 4 else 0.045
            vis["smoke_clock"] = float(vis.get("smoke_clock", 0.0)) + delta
            if vis["smoke_clock"] >= puff_interval:
                vis["smoke_clock"] = 0.0
                var tail_off: Vector3 = -p_vel.normalized() * (0.45 if p_type == 4 else 1.1) if p_vel.length_squared() > 1.0 else Vector3.ZERO
                _spawn_missile_smoke_puff(p_pos + tail_off)
    for pid in projectile_visuals.keys():
        if not active_proj_ids.has(pid):
            if is_instance_valid(projectile_visuals[pid].node):
                projectile_visuals[pid].node.queue_free()
            if is_instance_valid(projectile_visuals[pid].trail):
                projectile_visuals[pid].trail.queue_free()
            if projectile_visuals[pid].has("core_trail") and is_instance_valid(projectile_visuals[pid].core_trail):
                projectile_visuals[pid].core_trail.queue_free()
            projectile_visuals.erase(pid)
    _update_missile_smoke_puffs(delta)
    _update_water_spray_vfx(delta)
    if local_id > 0 and menu and not menu.visible and not leaving and delta > 0.040:
        var now_ms: int = Time.get_ticks_msec()
        if now_ms - _hitch_last_log_ms >= 500:
            _hitch_last_log_ms = now_ms
            var projs_cnt: int = combat_manager.active_projectiles.size() if combat_manager else 0
            print("[HITCH] frame=%.1fms | phys=%.1fms (bots=%.1fms combat=%.1fms) | projs=%d puffs=%d wpn=%d" % [
                delta * 1000.0, _last_phys_ms, _last_bots_ms, _last_combat_ms, projs_cnt, _smoke_puffs.size(), local_weapon_slot
            ])

func _ensure_proj_assets() -> void:
    if not _proj_assets.is_empty():
        return
    var trail_mat := StandardMaterial3D.new()
    trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    trail_mat.vertex_color_use_as_albedo = true
    trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

    var m_body := CylinderMesh.new()
    m_body.top_radius = 0.075; m_body.bottom_radius = 0.075; m_body.height = 1.45; m_body.radial_segments = 10
    var mat_body := StandardMaterial3D.new()
    mat_body.albedo_color = Color(0.85, 0.87, 0.90); mat_body.metallic = 0.35; mat_body.roughness = 0.4

    var m_nose := CylinderMesh.new()
    m_nose.top_radius = 0.002; m_nose.bottom_radius = 0.075; m_nose.height = 0.38; m_nose.radial_segments = 10
    var mat_nose := StandardMaterial3D.new()
    mat_nose.albedo_color = Color(0.70, 0.73, 0.78); mat_nose.metallic = 0.4; mat_nose.roughness = 0.35

    var m_dome := SphereMesh.new()
    m_dome.radius = 0.028; m_dome.height = 0.056; m_dome.radial_segments = 8; m_dome.rings = 4
    var mat_dome := StandardMaterial3D.new()
    mat_dome.albedo_color = Color(0.05, 0.08, 0.12); mat_dome.metallic = 0.95; mat_dome.roughness = 0.05
    mat_dome.emission_enabled = true; mat_dome.emission = Color(0.15, 0.45, 0.8) * 1.5

    var m_band := CylinderMesh.new()
    m_band.top_radius = 0.077; m_band.bottom_radius = 0.077; m_band.height = 0.14; m_band.radial_segments = 10
    var mat_band := StandardMaterial3D.new()
    mat_band.albedo_color = Color(0.96, 0.76, 0.12); mat_band.roughness = 0.45

    var mat_fins := StandardMaterial3D.new()
    mat_fins.albedo_color = Color(0.18, 0.20, 0.23); mat_fins.metallic = 0.8; mat_fins.roughness = 0.3
    var m_canard_h := BoxMesh.new(); m_canard_h.size = Vector3(0.36, 0.012, 0.15)
    var m_canard_v := BoxMesh.new(); m_canard_v.size = Vector3(0.012, 0.36, 0.15)
    var m_tail_h := BoxMesh.new(); m_tail_h.size = Vector3(0.50, 0.015, 0.24)
    var m_tail_v := BoxMesh.new(); m_tail_v.size = Vector3(0.015, 0.50, 0.24)

    var m_nozzle := CylinderMesh.new()
    m_nozzle.top_radius = 0.072; m_nozzle.bottom_radius = 0.052; m_nozzle.height = 0.15; m_nozzle.radial_segments = 10
    var mat_nozzle := StandardMaterial3D.new()
    mat_nozzle.albedo_color = Color(0.14, 0.13, 0.12); mat_nozzle.metallic = 0.92; mat_nozzle.roughness = 0.35

    var m_plume := CylinderMesh.new()
    m_plume.top_radius = 0.055; m_plume.bottom_radius = 0.010; m_plume.height = 0.55; m_plume.radial_segments = 8
    var mat_plume := StandardMaterial3D.new()
    mat_plume.albedo_color = Color(1.0, 0.78, 0.28); mat_plume.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat_plume.emission_enabled = true; mat_plume.emission = Color(1.0, 0.58, 0.12) * 7.0

    var upg: Dictionary = CombatPropsBuilder.build_projectile_upgrades()
    var m_flare: Mesh = upg.m_flare
    var mat_flare: Material = upg.mat_flare

    var m_cannon := QuadMesh.new(); m_cannon.size = Vector2(1.35, 26.0); m_cannon.center_offset.y = m_cannon.size.y * 0.5
    var mat_cannon := ShaderMaterial.new()
    mat_cannon.shader = preload("res://shaders/jet_tracer.gdshader")
    mat_cannon.set_shader_parameter("halo_color", Color(1.0, 0.46, 0.12))
    var m_gun := QuadMesh.new(); m_gun.size = Vector2(0.90, 18.0); m_gun.center_offset.y = m_gun.size.y * 0.5
    var mat_gun: ShaderMaterial = mat_cannon.duplicate()
    mat_gun.set_shader_parameter("halo_color", Color(1.0, 0.69, 0.29))

    var m_rocket: Mesh = upg.m_rocket
    var mat_rocket: Material = upg.mat_rocket
    var m_bomb: Mesh = upg.m_bomb
    var mat_bomb: Material = upg.mat_bomb

    var m_smoke: Mesh = upg.m_smoke
    var mat_smoke: Material = upg.mat_smoke

    var m_spray := QuadMesh.new(); m_spray.size = Vector2(2.2, 2.2)
    var mat_spray: Material
    if ResourceLoader.exists("res://shaders/water_spray.gdshader"):
        var sm := ShaderMaterial.new()
        sm.shader = load("res://shaders/water_spray.gdshader")
        mat_spray = sm
    else:
        var fb := StandardMaterial3D.new()
        fb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        fb.albedo_color = Color(0.92, 0.97, 1.0, 0.35)
        mat_spray = fb

    _proj_assets = {
        "trail_mat": trail_mat,
        "m_body": m_body, "mat_body": mat_body,
        "m_nose": m_nose, "mat_nose": mat_nose,
        "m_dome": m_dome, "mat_dome": mat_dome,
        "m_band": m_band, "mat_band": mat_band,
        "mat_fins": mat_fins, "m_canard_h": m_canard_h, "m_canard_v": m_canard_v, "m_tail_h": m_tail_h, "m_tail_v": m_tail_v,
        "m_nozzle": m_nozzle, "mat_nozzle": mat_nozzle,
        "m_plume": m_plume, "mat_plume": mat_plume,
        "m_flare": m_flare, "mat_flare": mat_flare,
        "m_cannon": m_cannon, "mat_cannon": mat_cannon,
        "m_gun": m_gun, "mat_gun": mat_gun,
        "m_rocket": m_rocket, "mat_rocket": mat_rocket,
        "m_bomb": m_bomb, "mat_bomb": mat_bomb,
        "m_smoke": m_smoke, "mat_smoke": mat_smoke,
        "m_spray": m_spray, "mat_spray": mat_spray,
    }

func _spawn_missile_smoke_puff(world_pos: Vector3) -> void:
    _ensure_proj_assets()
    if _smoke_puffs.size() >= 64:
        var oldest: Dictionary = _smoke_puffs.pop_front()
        if is_instance_valid(oldest.node):
            oldest.node.queue_free()
    var puff := MeshInstance3D.new()
    puff.mesh = _proj_assets.m_smoke
    puff.material_override = _proj_assets.mat_smoke
    puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    puff.top_level = true
    add_child(puff)
    puff.global_position = world_pos + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.2, 0.2))
    puff.scale = Vector3.ONE * 0.65
    _smoke_puffs.append({"node": puff, "age": 0.0, "max_age": 1.35})

func _update_missile_smoke_puffs(delta: float) -> void:
    if _smoke_puffs.is_empty():
        return
    var keep: Array[Dictionary] = []
    for pf in _smoke_puffs:
        var node: MeshInstance3D = pf.node
        if not is_instance_valid(node):
            continue
        pf.age = float(pf.age) + delta
        var t: float = pf.age / float(pf.max_age)
        if t >= 1.0:
            node.queue_free()
            continue
        # Expand as the smoke plume dissipates, then shrink cleanly to zero (avoids shader transparency permutation stalls)
        var sc: float = lerpf(0.65, 3.2, clampf(t * 1.25, 0.0, 1.0)) * (1.0 - maxf(0.0, (t - 0.65) / 0.35))
        node.scale = Vector3.ONE * maxf(0.01, sc)
        keep.append(pf)
    _smoke_puffs = keep

func _current_sea_level() -> float:
    return 2.0 if active_map_id == "big_sur" else CityMaps.sea_level(active_map_id)

func _spawn_water_spray_puff(pos: Vector3, vel: Vector3, yaw: float, scale_mul: Vector3, max_age: float, sea_y: float) -> void:
    _ensure_proj_assets()
    if _water_spray_puffs.size() >= 260:
        var oldest: Dictionary = _water_spray_puffs.pop_front()
        if is_instance_valid(oldest.get("node")):
            oldest.node.queue_free()
    var puff := MeshInstance3D.new()
    puff.mesh = _proj_assets.m_spray
    puff.material_override = _proj_assets.mat_spray
    puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(puff)
    puff.global_position = pos
    puff.rotation = Vector3(0.0, yaw, 0.0)
    puff.scale = scale_mul * 0.55
    _water_spray_puffs.append({
        "node": puff,
        "vel": vel,
        "scale_mul": scale_mul,
        "age": 0.0,
        "max_age": max_age,
        "sea_y": sea_y,
    })

func _spawn_bullet_water_splash(pos: Vector3, is_cannon: bool, in_vel: Vector3 = Vector3.ZERO) -> void:
    var sea_y: float = _current_sea_level()
    var surf := Vector3(pos.x, sea_y + 0.18, pos.z)
    if flight_audio and local_id > 0 and not leaving:
        flight_audio.play_water_splash(surf, is_cannon)
    var horiz_kick := Vector3(in_vel.x, 0.0, in_vel.z)
    if horiz_kick.length_squared() > 1.0:
        horiz_kick = horiz_kick.normalized() * (5.5 if is_cannon else 3.2)
    else:
        horiz_kick = Vector3.ZERO

    # 1. Tall central water geyser column shooting skyward
    var geyser_h: float = randf_range(24.0, 36.0) if is_cannon else randf_range(14.0, 22.0)
    var geyser_scale: Vector3 = Vector3(1.45, 2.35, 1.45) if is_cannon else Vector3(0.85, 1.55, 0.85)
    _spawn_water_spray_puff(
        surf + Vector3(0.0, 0.5, 0.0),
        horiz_kick * 0.55 + Vector3(randf_range(-1.8, 1.8), geyser_h, randf_range(-1.8, 1.8)),
        randf_range(0.0, TAU),
        geyser_scale,
        randf_range(0.75, 1.15) if is_cannon else randf_range(0.55, 0.85),
        sea_y
    )

    # 2. Crown of radial water spray bursts flying outward & arcing down
    var crown_n: int = 5 if is_cannon else 3
    for i in crown_n:
        var ang: float = (float(i) / float(crown_n)) * TAU + randf_range(-0.35, 0.35)
        var out_spd: float = randf_range(8.0, 17.0) if is_cannon else randf_range(4.5, 10.5)
        var up_spd: float = randf_range(11.0, 21.0) if is_cannon else randf_range(6.5, 13.5)
        var dir_xz := Vector3(cos(ang), 0.0, sin(ang))
        var sc: Vector3 = Vector3.ONE * (randf_range(1.05, 1.65) if is_cannon else randf_range(0.60, 1.05))
        _spawn_water_spray_puff(
            surf + dir_xz * randf_range(0.3, 1.1),
            dir_xz * out_spd + horiz_kick * 0.4 + Vector3(0.0, up_spd, 0.0),
            ang,
            sc,
            randf_range(0.65, 1.05) if is_cannon else randf_range(0.45, 0.78),
            sea_y
        )

    # 3. Foaming base boil hugging the water impact spot
    _spawn_water_spray_puff(
        surf,
        horiz_kick * 0.25 + Vector3(0.0, 2.2, 0.0),
        randf_range(0.0, TAU),
        Vector3(2.2, 0.75, 2.2) if is_cannon else Vector3(1.3, 0.55, 1.3),
        randf_range(0.70, 1.05) if is_cannon else randf_range(0.50, 0.80),
        sea_y
    )

func _update_water_spray_vfx(delta: float) -> void:
    if delta <= 0.0:
        return
    var sea_y: float = _current_sea_level()
    var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if get_world_3d() else null
    if not visuals.is_empty():
        for id in visuals:
            var v: Dictionary = visuals[id]
            if v.get("destroyed", false) or not is_instance_valid(v.get("node")):
                continue
            var plane: Node3D = v.node
            var alt_above_sea: float = plane.global_position.y - sea_y
            var spd: float = float(v.get("speed", 0.0))
            var wake: WaterWakeRibbon3D = v.get("water_wake")
            if alt_above_sea <= 0.4 or alt_above_sea > WATER_SPRAY_MAX_ALT or spd < 24.0:
                v["over_water_spray"] = false
                if is_instance_valid(wake):
                    wake.clear_live_head()
                    wake.step_and_rebuild(delta)
                continue
            var ray_clk: float = float(v.get("spray_ray_clock", 1.0)) + delta
            if ray_clk >= 0.08:
                ray_clk = 0.0
                var over_water := true
                if space != null:
                    var q := PhysicsRayQueryParameters3D.create(
                        plane.global_position,
                        Vector3(plane.global_position.x, sea_y - 2.0, plane.global_position.z)
                    )
                    q.collision_mask = 1
                    var hit := space.intersect_ray(q)
                    if not hit.is_empty() and float(hit.position.y) > sea_y + 0.65:
                        over_water = false
                v["over_water_spray"] = over_water
            v["spray_ray_clock"] = ray_clk
            if not bool(v.get("over_water_spray", false)):
                if is_instance_valid(wake):
                    wake.clear_live_head()
                    wake.step_and_rebuild(delta)
                continue
            var proximity: float = clampf(1.0 - alt_above_sea / WATER_SPRAY_MAX_ALT, 0.0, 1.0)
            var intensity: float = proximity * clampf(spd / 85.0, 0.35, 1.45)
            var fwd := -plane.global_basis.z
            var fwd_flat := Vector3(fwd.x, 0.0, fwd.z)
            if fwd_flat.length_squared() < 0.001:
                fwd_flat = Vector3.FORWARD
            else:
                fwd_flat = fwd_flat.normalized()
            var right_flat := Vector3(-fwd_flat.z, 0.0, fwd_flat.x)
            var yaw := atan2(-fwd_flat.x, -fwd_flat.z)
            var base_pt := Vector3(plane.global_position.x, sea_y + 0.22, plane.global_position.z) - fwd_flat * 0.6
            # Continuous sculpted V-shaped water wake ribbon pinned directly beneath the jet
            if is_instance_valid(wake):
                var wake_inten: float = clampf(intensity * 0.95, 0.25, 1.0)
                wake.set_live_head(base_pt, right_flat, wake_inten)
                var wake_clk: float = float(v.get("wake_sample_clock", 1.0)) + delta
                if wake_clk >= 0.020:
                    wake_clk = 0.0
                    wake.push_sample(base_pt, right_flat, wake_inten, 1.10)
                v["wake_sample_clock"] = wake_clk
                wake.step_and_rebuild(delta)
            # Fine rising sea-spray mist lifting off the sculpted wake crests
            var interval: float = lerpf(0.065, 0.026, proximity)
            var sp_clk: float = float(v.get("spray_clock", 0.0)) + delta
            if sp_clk >= interval:
                sp_clk = 0.0
                var side_pick: float = 1.0 if (randi() % 2 == 0) else -1.0
                var mist_vel := right_flat * (side_pick * (3.5 + 5.5 * intensity)) - fwd_flat * (4.0 + 5.5 * intensity) + Vector3(0.0, 3.2 + 5.8 * intensity, 0.0)
                _spawn_water_spray_puff(
                    base_pt + right_flat * (side_pick * (1.2 + 1.8 * proximity)) + Vector3(0.0, 0.25, 0.0),
                    mist_vel,
                    yaw,
                    Vector3(0.90, 0.75, 0.90) * (0.70 + 0.55 * intensity),
                    randf_range(0.45, 0.72),
                    sea_y
                )
            v["spray_clock"] = sp_clk

    if _water_spray_puffs.is_empty():
        return
    var keep_spray: Array[Dictionary] = []
    var drag := exp(-2.3 * delta)
    for pf in _water_spray_puffs:
        var node: MeshInstance3D = pf.node
        if not is_instance_valid(node):
            continue
        pf.age = float(pf.age) + delta
        var t: float = pf.age / float(pf.max_age)
        if t >= 1.0:
            node.queue_free()
            continue
        var vel: Vector3 = pf.vel
        vel.x *= drag
        vel.z *= drag
        vel.y = vel.y * drag - 12.0 * delta
        pf.vel = vel
        var np := node.global_position + vel * delta
        if np.y < float(pf.sea_y) + 0.35:
            np.y = float(pf.sea_y) + 0.35
            if pf.vel.y < 0.0:
                pf.vel.y = 0.0
        node.global_position = np
        var growth: float = lerpf(0.55, 2.25, clampf(t * 1.35, 0.0, 1.0))
        var fade: float = 1.0 - maxf(0.0, (t - 0.50) / 0.50)
        node.scale = Vector3(pf.scale_mul) * maxf(0.02, growth * fade)
        keep_spray.append(pf)
    _water_spray_puffs = keep_spray

func _prewarm_projectile_shaders() -> void:
    # Stagger OpenGL 3.3 projectile shader compilation (1 material per 2 frames) so startup never freezes Windows.
    if _proj_assets.is_empty() or not camera or DisplayServer.get_name() == "headless":
        return
    call_deferred("_run_staggered_shader_prewarm")

func _run_staggered_shader_prewarm() -> void:
    if _proj_assets.is_empty() or not is_instance_valid(camera):
        return
    var warm := Node3D.new()
    warm.name = "ShaderWarmup"
    camera.add_child(warm)
    warm.position = Vector3(0.0, 0.0, -10.0)
    warm.scale = Vector3.ONE * 0.001
    var keys := ["mat_body", "mat_nose", "mat_dome", "mat_band", "mat_fins", "mat_nozzle", "mat_plume", "mat_flare", "mat_cannon", "mat_gun", "mat_rocket", "mat_smoke", "mat_spray"]
    var tree := get_tree()
    if tree == null:
        warm.queue_free()
        return
    await tree.process_frame
    for mat_key in keys:
        if not is_instance_valid(warm) or not is_instance_valid(camera):
            return
        if _proj_assets.has(mat_key):
            var mi := MeshInstance3D.new()
            mi.mesh = _proj_assets.m_smoke
            mi.material_override = _proj_assets[mat_key]
            warm.add_child(mi)
            await tree.process_frame
            await tree.process_frame
            if is_instance_valid(mi):
                mi.queue_free()
    preload("res://explosion_effect.gd").prewarm_pool(self)
    for exp_mat in preload("res://explosion_effect.gd").get_prewarm_materials():
        if not is_instance_valid(warm) or not is_instance_valid(camera):
            return
        var mi_e := MeshInstance3D.new()
        mi_e.mesh = _proj_assets.m_smoke
        mi_e.material_override = exp_mat
        warm.add_child(mi_e)
        await tree.process_frame
        await tree.process_frame
        if is_instance_valid(mi_e):
            mi_e.queue_free()
    if is_instance_valid(warm) and is_instance_valid(camera) and _proj_assets.has("trail_mat"):
        var trail := RibbonTrail3D.new(Color(1, 1, 1, 0.5), 0.1, 4, _proj_assets.trail_mat)
        warm.add_child(trail)
        trail.update_trail(camera.global_position - camera.global_basis.z * 10.0)
        trail.update_trail(camera.global_position - camera.global_basis.z * 10.01)
        await tree.process_frame
        await tree.process_frame
    if is_instance_valid(warm):
        warm.queue_free()

func _create_projectile_visual(pid: int, p_type: int, is_cannon: bool = false) -> Dictionary:
    _ensure_proj_assets()
    var m_node := Node3D.new()
    if p_type == 0:
        var tracer := MeshInstance3D.new()
        tracer.mesh = _proj_assets.m_cannon if is_cannon else _proj_assets.m_gun
        tracer.material_override = _proj_assets.mat_cannon if is_cannon else _proj_assets.mat_gun
        tracer.rotation_degrees.x = 90.0 # The quad extends aft of the projectile position.
        tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        tracer.extra_cull_margin = tracer.mesh.size.x
        m_node.add_child(tracer)
        add_child(m_node)
        return {"node": m_node, "trail": null, "tracer": tracer}
    m_node.name = "MissileVisual_%d" % pid
    var trail_color := Color(1.0, 0.75, 0.3, 0.8)
    var trail_width := 0.22
    var trail_pts := 36
    var core_trail: RibbonTrail3D = null

    if p_type == 1 or p_type == 5 or p_type == 6 or p_type == 7 or p_type == 8: # HEAT_SEEKER / RADAR / WSO LASER AGM / WSO A2A POD / WSO PREDATOR FPV
        var body := MeshInstance3D.new()
        body.mesh = _proj_assets.m_body
        body.rotation_degrees.x = 90
        body.material_override = _proj_assets.mat_body
        m_node.add_child(body)

        var nose := MeshInstance3D.new()
        nose.mesh = _proj_assets.m_nose
        nose.position = Vector3(0, 0, -0.915)
        nose.rotation_degrees.x = -90
        nose.material_override = _proj_assets.mat_nose
        m_node.add_child(nose)

        var dome := MeshInstance3D.new()
        dome.mesh = _proj_assets.m_dome
        dome.position = Vector3(0, 0, -1.11)
        dome.material_override = _proj_assets.mat_dome
        m_node.add_child(dome)

        var band := MeshInstance3D.new()
        band.mesh = _proj_assets.m_band
        band.position = Vector3(0, 0, -0.52)
        band.rotation_degrees.x = 90
        band.material_override = _proj_assets.mat_band
        m_node.add_child(band)

        var canard_h := MeshInstance3D.new()
        canard_h.mesh = _proj_assets.m_canard_h
        canard_h.position = Vector3(0, 0, -0.62)
        canard_h.material_override = _proj_assets.mat_fins
        m_node.add_child(canard_h)

        var canard_v := MeshInstance3D.new()
        canard_v.mesh = _proj_assets.m_canard_v
        canard_v.position = Vector3(0, 0, -0.62)
        canard_v.material_override = _proj_assets.mat_fins
        m_node.add_child(canard_v)

        var tail_h := MeshInstance3D.new()
        tail_h.mesh = _proj_assets.m_tail_h
        tail_h.position = Vector3(0, 0, 0.58)
        tail_h.material_override = _proj_assets.mat_fins
        m_node.add_child(tail_h)

        var tail_v := MeshInstance3D.new()
        tail_v.mesh = _proj_assets.m_tail_v
        tail_v.position = Vector3(0, 0, 0.58)
        tail_v.material_override = _proj_assets.mat_fins
        m_node.add_child(tail_v)

        var nozzle := MeshInstance3D.new()
        nozzle.mesh = _proj_assets.m_nozzle
        nozzle.position = Vector3(0, 0, 0.80)
        nozzle.rotation_degrees.x = 90
        nozzle.material_override = _proj_assets.mat_nozzle
        m_node.add_child(nozzle)

        var plume := MeshInstance3D.new()
        plume.mesh = _proj_assets.m_plume
        plume.position = Vector3(0, 0, 1.08)
        plume.rotation_degrees.x = 90
        plume.material_override = _proj_assets.mat_plume
        m_node.add_child(plume)

        # Thick white-grey smoke contrail + bright inner exhaust core ribbon
        trail_color = Color(0.86, 0.94, 1.0, 0.82) if p_type == 5 else Color(0.92, 0.94, 0.96, 0.80)
        trail_width = 0.68
        trail_pts = 96
        var core_col: Color = Color(0.35, 0.88, 1.0, 0.94) if p_type == 5 else Color(1.0, 0.78, 0.30, 0.92)
        core_trail = RibbonTrail3D.new(core_col, 0.24, 16, _proj_assets.trail_mat)
        add_child(core_trail)
    elif p_type == 4: # FLARE (Grand angel-wing blazing flare + thick billowing smoke ribbon)
        var flare_mesh := MeshInstance3D.new()
        flare_mesh.mesh = _proj_assets.m_flare
        flare_mesh.scale = Vector3.ONE * 1.65
        flare_mesh.material_override = _proj_assets.mat_flare
        m_node.add_child(flare_mesh)
        trail_color = Color(0.98, 0.98, 1.0, 0.90)
        trail_width = 0.95
        trail_pts = 110
        core_trail = RibbonTrail3D.new(Color(1.0, 0.90, 0.55, 0.95), 0.34, 22, _proj_assets.trail_mat)
        add_child(core_trail)
    elif p_type == 3: # MK-82 / JDAM HEAVY BOMB
        var bmb_mesh := MeshInstance3D.new()
        bmb_mesh.mesh = _proj_assets.m_bomb
        bmb_mesh.rotation_degrees.x = 90
        m_node.add_child(bmb_mesh)
        trail_color = Color(0.82, 0.84, 0.88, 0.28)
        trail_width = 0.22
        trail_pts = 28
    else: # FINNED ROCKET
        var m_mesh := MeshInstance3D.new()
        m_mesh.mesh = _proj_assets.m_rocket
        m_mesh.rotation_degrees.x = 90
        m_node.add_child(m_mesh)
        trail_color = Color(0.92, 0.90, 0.86, 0.78)
        trail_width = 0.48
        trail_pts = 64
        core_trail = RibbonTrail3D.new(Color(1.0, 0.68, 0.22, 0.90), 0.18, 16, _proj_assets.trail_mat)
        add_child(core_trail)

    var trail := RibbonTrail3D.new(trail_color, trail_width, trail_pts, _proj_assets.trail_mat)
    add_child(trail)
    add_child(m_node)
    var out := {"node": m_node, "trail": trail, "smoke_clock": 0.0}
    if core_trail != null:
        out["core_trail"] = core_trail
    return out

func _update_intro() -> void:
    _bake_intro_frames()
    var phase := (fposmod(intro_clock, INTRO_DURATION) / INTRO_DURATION) * float(INTRO_SLICE_COUNT)
    var idx := int(phase) % INTRO_SLICE_COUNT
    var next_idx := (idx + 1) % INTRO_SLICE_COUNT
    var frac := phase - floorf(phase)
    var local_xform := intro_frames[idx].interpolate_with(intro_frames[next_idx], frac)
    intro_plane.global_transform = camera.global_transform * local_xform

func _dismiss_title() -> void:
    if intro_plane:
        intro_plane.queue_free()
        intro_plane = null
    if menu_reel_player:
        menu_reel_player.stop()
        menu_reel_player.hide()
    for i in gates.size():
        get_node("RaceGate_%d" % i).show()
    if menu:
        menu.hide()
    var focus := get_viewport().gui_get_focus_owner()
    if focus:
        focus.release_focus()
    if status:
        status.show()
    if combat_hud:
        combat_hud.show()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    previous_mouse_mode = Input.MOUSE_MODE_CAPTURED

func _set_status(text: String) -> void:
    if status:
        status.text = text
    if menu and menu.visible:
        if title_status:
            title_status.text = text
        var flow_status := menu.get_node_or_null("Flow/FlowStatus") as Label
        if flow_status:
            flow_status.text = text
    print(text)

func _map_display_name(map_id: String) -> String:
    if map_id == "big_sur":
        return "Big Sur"
    var idx := CityMaps.IDS.find(map_id)
    if idx >= 0 and idx < CityMaps.LABELS.size():
        return CityMaps.LABELS[idx]
    return map_id.replace("_", " ").capitalize()

func _plane_short_names() -> Array:
    var arr: Array = []
    for i in range(TYPES.size()):
        var meta: Dictionary = ProgressionScript.AIRCRAFT_META.get(i, {})
        arr.append(str(meta.get("short", TYPES[i].to_upper())))
    return arr

func _lobby_peers_array() -> Array:
    var out: Array = []
    var keys := lobby_peers.keys()
    keys.sort()
    for pid in keys:
        var entry: Dictionary = lobby_peers[pid].duplicate()
        if multiplayer.is_server():
            entry["ping_ms"] = _get_peer_ping_ms(int(pid))
        out.append(entry)
    return out

func _refresh_local_lobby_ui(status_text: String = "") -> void:
    if not mp_lobby_ui:
        return
    var is_h: bool = multiplayer.is_server() and local_id == 1
    var share: String = _host_bind_display if is_h else "CONNECTED TO HOST"
    mp_lobby_ui.set_dossier(_format_lobby_dossier(model_choice))
    mp_lobby_ui.update_lobby(
        is_h,
        share,
        active_map_id,
        _map_display_name(active_map_id),
        active_game_mode,
        GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)],
        bot_count,
        model_choice,
        _lobby_peers_array(),
        _plane_short_names(),
        status_text,
        local_id,
        int(lobby_peers.get(local_id, {}).get("wso_of", 0)),
        weather_preset,
        time_of_day_preset
    )

func _broadcast_lobby_state() -> void:
    if not multiplayer.is_server():
        return
    var share: String = _host_bind_display
    var plist := _lobby_peers_array()
    if not is_dedicated:
        _refresh_local_lobby_ui()
    if _is_net_peer():
        for pid in _get_open_net_peers():
            rpc_sync_lobby.rpc_id(pid, active_map_id, active_game_mode, bot_count, plist, share, weather_preset, time_of_day_preset)

func _host_dedicated_room(port: int, room_code: String, bind_ip: String = "127.0.0.1") -> void:
    if port < 1 or port > 65535:
        _set_status("Invalid WebSocket port: %d" % port)
        return
    var peer := WebSocketMultiplayerPeer.new()
    var error := peer.create_server(port, bind_ip)
    if error != OK:
        _set_status("Cannot host WS %s:%d: %s" % [bind_ip, port, error])
        return
    multiplayer.multiplayer_peer = peer
    if not multiplayer.peer_connected.is_connected(_peer_connected):
        multiplayer.peer_connected.connect(_peer_connected)
        multiplayer.peer_disconnected.connect(_peer_disconnected)
    active_room_code = room_code.strip_edges().to_upper()
    lobby_host_peer_id = 0
    local_id = 0
    is_multiplayer_session = true
    session_phase = SessionPhase.LOBBY
    _host_port_display = port
    _host_bind_display = "ROOM CODE: %s" % active_room_code
    lobby_peers.clear()
    peer_usernames.clear()
    _set_status("Dedicated room %s listening on WS %s:%d" % [active_room_code, bind_ip, port])

func _room_create_via_api() -> void:
    if connecting:
        _set_status("Still connecting; press Back to cancel")
        return
    var origin := _detect_lobby_origin()
    if is_instance_valid(_room_http):
        _room_http.queue_free()
    _room_http = HTTPRequest.new()
    add_child(_room_http)
    _room_http.timeout = 30.0
    _room_http.request_completed.connect(func(res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
        if is_instance_valid(_room_http):
            _room_http.queue_free()
            _room_http = null
        if res != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
            var err_txt := body.get_string_from_utf8().strip_edges()
            _set_status("Could not create room on %s (HTTP %d)%s" % [origin, code, (": " + err_txt) if not err_txt.is_empty() else ""])
            return
        var parsed = JSON.parse_string(body.get_string_from_utf8())
        if not (parsed is Dictionary) or not parsed.has("code"):
            _set_status("Invalid room response from lobby server.")
            return
        var room_code: String = str(parsed.get("code", "")).strip_edges().to_upper()
        var ws_url: String = str(parsed.get("ws_url", "")).strip_edges()
        if ws_url.is_empty():
            ws_url = _ws_url_for_room(origin, room_code)
        active_room_code = room_code
        is_multiplayer_session = true
        _join_ws_url(ws_url, room_code)
    )
    var url := origin + "/api/rooms"
    _set_status("Creating cross-play room on %s..." % origin)
    var err := _room_http.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, "{}")
    if err != OK:
        _set_status("Failed to contact lobby server (%s)" % str(err))

func _join_room_code(code_raw: String) -> void:
    var code := code_raw.strip_edges().to_upper()
    if code.is_empty():
        _set_status("Enter a 5-character Room Code.")
        return
    if connecting:
        _set_status("Still connecting; press Back to cancel")
        return
    var origin := _detect_lobby_origin()
    active_room_code = code
    is_multiplayer_session = true
    if is_instance_valid(_room_http):
        _room_http.queue_free()
    _room_http = HTTPRequest.new()
    add_child(_room_http)
    _room_http.timeout = 10.0
    _room_http.request_completed.connect(func(res: int, http_code: int, _hdrs: PackedStringArray, body: PackedByteArray):
        if is_instance_valid(_room_http):
            _room_http.queue_free()
            _room_http = null
        if res != HTTPRequest.RESULT_SUCCESS or http_code == 404:
            _set_status("Room %s not found or expired. Check the 5-character code or create a new room." % code)
            return
        if http_code < 200 or http_code >= 300:
            var err_txt := body.get_string_from_utf8().strip_edges()
            _set_status("Could not verify room %s (HTTP %d)%s" % [code, http_code, (": " + err_txt) if not err_txt.is_empty() else ""])
            return
        _join_ws_url(_ws_url_for_room(origin, code), code)
    )
    _set_status("Checking room %s..." % code)
    var err := _room_http.request(origin + "/api/rooms/" + code)
    if err != OK:
        _join_ws_url(_ws_url_for_room(origin, code), code)

func _join_ws_url(ws_url: String, room_label: String = "") -> void:
    if connecting:
        _set_status("Still connecting; press Back to cancel")
        return
    var peer := WebSocketMultiplayerPeer.new()
    var error := peer.create_client(ws_url)
    if error != OK:
        _set_status("WebSocket connection error: %s" % error)
        return
    connecting = true
    course_received = false
    multiplayer.multiplayer_peer = peer
    _set_status("Connecting to room %s..." % (room_label if not room_label.is_empty() else ws_url))
    var attempt_peer := peer
    get_tree().create_timer(10.0).timeout.connect(func():
        if connecting and multiplayer.multiplayer_peer == attempt_peer:
            connecting = false
            multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
            _set_status("Connection timed out for room %s. Please try again." % (room_label if not room_label.is_empty() else ws_url))
    )

func _host_create_lobby(custom_port: int = -1) -> void:
    if connecting:
        _set_status("Still connecting; press Back to cancel")
        return
    active_room_code = ""
    var port := custom_port if custom_port > 0 else (int(mp_host_port_spin.value) if mp_host_port_spin else PORT)
    if port < 1 or port > 65535:
        _set_status("Invalid UDP port: %d" % port)
        return
    var peer := ENetMultiplayerPeer.new()
    # Bind to IPv4 all-interfaces wildcard ("0.0.0.0") so localhost (127.0.0.1), LAN, and Tailscale IPv4 peers can all join.
    peer.set_bind_ip("0.0.0.0")
    var error := peer.create_server(port, MAX_PLAYERS - 1)
    if error != OK:
        _set_status("Cannot host UDP %d: %s" % [port, error])
        return
    multiplayer.multiplayer_peer = peer
    _ensure_terrain_collision()
    if not multiplayer.peer_connected.is_connected(_peer_connected):
        multiplayer.peer_connected.connect(_peer_connected)
        multiplayer.peer_disconnected.connect(_peer_disconnected)
    local_id = 1
    is_multiplayer_session = true
    session_phase = SessionPhase.LOBBY
    var ts_ip := _tailscale_ipv4(IP.get_local_interfaces())
    _host_port_display = port
    _host_bind_display = ("TAILSCALE %s:%d  ·  LOCAL 127.0.0.1:%d" % [ts_ip, port, port]) if not ts_ip.is_empty() else ("HOST 127.0.0.1:%d" % port)
    lobby_peers.clear()
    peer_usernames.clear()
    var host_name := _effective_local_username()
    peer_usernames[1] = host_name
    lobby_peers[1] = {"id": 1, "name": host_name, "plane": model_choice, "loaded": true, "is_host": true, "wso_of": 0, "team_pref": 0, "ready": true}
    if menu_reel_player:
        menu_reel_player.stop()
        menu_reel_player.hide()
    menu.hide()
    if post_match_screen:
        post_match_screen.hide()
    if mp_lobby_ui:
        mp_lobby_ui.clear_chat()
        mp_lobby_ui.hide_loading()
        mp_lobby_ui.show()
        mp_lobby_ui.set_invite_url("")
        mp_lobby_ui.append_chat("", "Lobby opened on UDP %d. Share your Tailscale IP or connect via 127.0.0.1:%d." % [port, port], true)
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    previous_mouse_mode = Input.MOUSE_MODE_VISIBLE
    _broadcast_lobby_state()
    _set_status("Lobby open on *:%d" % port)
    _preload_lobby_map_async(active_map_id)

func _on_lobby_plane_selected(plane_idx: int) -> void:
    model_choice = clampi(plane_idx, 0, TYPES.size() - 1)
    if plane_select:
        plane_select.selected = model_choice
    if mp_lobby_ui:
        mp_lobby_ui.set_dossier(_format_lobby_dossier(model_choice))
    if multiplayer.is_server():
        if lobby_peers.has(1):
            lobby_peers[1]["plane"] = model_choice
        _broadcast_lobby_state()
    elif _is_net_peer():
        rpc_lobby_select_plane.rpc_id(1, model_choice)

func _on_lobby_wso_selected(pilot_id: int) -> void:
    if multiplayer.is_server():
        _server_set_lobby_wso(1, pilot_id)
    elif _is_net_peer():
        rpc_lobby_select_wso.rpc_id(1, pilot_id)

func _server_set_lobby_wso(wso_id: int, pilot_id: int) -> void:
    if not multiplayer.is_server() or not lobby_peers.has(wso_id):
        return
    if pilot_id <= 0:
        if pilot_id == -1:
            for pid in lobby_peers:
                if int(lobby_peers[pid].get("wso_of", 0)) == wso_id:
                    lobby_peers[pid]["wso_of"] = 0
        lobby_peers[wso_id]["wso_of"] = -1 if pilot_id == -1 else 0
        _broadcast_lobby_state()
        return
    if pilot_id == wso_id or not lobby_peers.has(pilot_id):
        return
    # Cannot ride with someone who is already a WSO or already has a WSO
    if int(lobby_peers[pilot_id].get("wso_of", 0)) > 0:
        return
    for pid in lobby_peers:
        if pid != wso_id and int(lobby_peers[pid].get("wso_of", 0)) == pilot_id:
            return
    # If wso_id previously had a WSO riding with them, detach that WSO back to Pilot
    for pid in lobby_peers:
        if int(lobby_peers[pid].get("wso_of", 0)) == wso_id:
            lobby_peers[pid]["wso_of"] = 0
    lobby_peers[wso_id]["wso_of"] = pilot_id
    _broadcast_lobby_state()
    _broadcast_lobby_chat("", "%s boarded %s's jet as WSO." % [str(lobby_peers[wso_id].get("name", "Player")), str(lobby_peers[pilot_id].get("name", "Pilot"))], true)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_select_wso(pilot_id: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    _server_set_lobby_wso(multiplayer.get_remote_sender_id(), pilot_id)

func _on_lobby_team_selected(team_pref: int) -> void:
    var tp := clampi(team_pref, 0, 2)
    if multiplayer.is_server():
        if lobby_peers.has(1):
            lobby_peers[1]["team_pref"] = tp
            _broadcast_lobby_state()
    elif _is_net_peer():
        rpc_lobby_select_team.rpc_id(1, tp)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_select_team(team_pref: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    var sid := multiplayer.get_remote_sender_id()
    if lobby_peers.has(sid):
        lobby_peers[sid]["team_pref"] = clampi(team_pref, 0, 2)
        _broadcast_lobby_state()

func _on_lobby_ready_toggled(is_ready: bool) -> void:
    if multiplayer.is_server():
        if lobby_peers.has(1):
            lobby_peers[1]["ready"] = is_ready
            _broadcast_lobby_state()
    elif _is_net_peer():
        rpc_lobby_set_ready.rpc_id(1, is_ready)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_set_ready(is_ready: bool) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    var sid := multiplayer.get_remote_sender_id()
    if lobby_peers.has(sid):
        lobby_peers[sid]["ready"] = is_ready
        _broadcast_lobby_state()

func _on_lobby_kick_requested(target_id: int) -> void:
    if target_id <= 0 or target_id == local_id:
        return
    if multiplayer.is_server():
        _server_kick_lobby_peer(target_id)
    elif _is_net_peer() and bool(lobby_peers.get(local_id, {}).get("is_host", false)):
        rpc_lobby_kick_peer.rpc_id(1, target_id)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_kick_peer(target_id: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    if multiplayer.get_remote_sender_id() != lobby_host_peer_id:
        return
    _server_kick_lobby_peer(target_id)

func _server_kick_lobby_peer(target_id: int) -> void:
    if not multiplayer.is_server() or target_id <= 1 or target_id == lobby_host_peer_id or not lobby_peers.has(target_id):
        return
    var kicked_name: String = str(lobby_peers[target_id].get("name", "Player %d" % target_id))
    if _is_net_peer():
        rpc_kicked.rpc_id(target_id, "Removed from lobby by host.")
    lobby_peers.erase(target_id)
    pending_planes.erase(target_id)
    peer_usernames.erase(target_id)
    _chat_rate_log.erase(target_id)
    _inmatch_chat_rate_log.erase(target_id)
    for pid in lobby_peers:
        if int(lobby_peers[pid].get("wso_of", 0)) == target_id:
            lobby_peers[pid]["wso_of"] = 0
    _broadcast_lobby_state()
    _broadcast_lobby_chat("", "%s was removed from the lobby by the host." % kicked_name, true)
    var mp_peer = multiplayer.multiplayer_peer
    if mp_peer is ENetMultiplayerPeer and mp_peer.host != null:
        mp_peer.host.flush()
    if mp_peer and mp_peer.has_method("disconnect_peer"):
        get_tree().create_timer(0.2).timeout.connect(func():
            if multiplayer.multiplayer_peer and multiplayer.multiplayer_peer.has_method("disconnect_peer"):
                if multiplayer.get_peers().has(target_id):
                    multiplayer.multiplayer_peer.disconnect_peer(target_id)
        )

func _on_lobby_bot_count_changed(count: int) -> void:
    if multiplayer.is_server():
        bot_count = clampi(count, 0, MAX_BOTS)
        if bot_count_spin:
            bot_count_spin.value = bot_count
        _broadcast_lobby_state()
    elif _is_net_peer() and bool(lobby_peers.get(local_id, {}).get("is_host", false)):
        rpc_lobby_host_set_bots.rpc_id(1, clampi(count, 0, MAX_BOTS))

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_host_set_bots(count: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    if multiplayer.get_remote_sender_id() != lobby_host_peer_id:
        return
    _on_lobby_bot_count_changed(count)

func _on_lobby_mode_changed(mode_idx: int) -> void:
    if multiplayer.is_server():
        active_game_mode = clampi(mode_idx, 0, GAME_MODE_NAMES.size() - 1)
        if mode_select:
            var mi: int = mode_select.get_item_index(active_game_mode)
            mode_select.selected = mi if mi >= 0 else 0
        _update_race_gates_visibility()
        _broadcast_lobby_state()
    elif _is_net_peer() and bool(lobby_peers.get(local_id, {}).get("is_host", false)):
        rpc_lobby_host_set_mode.rpc_id(1, clampi(mode_idx, 0, GAME_MODE_NAMES.size() - 1))

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_host_set_mode(mode_idx: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    if multiplayer.get_remote_sender_id() != lobby_host_peer_id:
        return
    _on_lobby_mode_changed(mode_idx)

func _on_lobby_map_changed(map_id: String) -> void:
    if map_id not in CityMaps.IDS:
        return
    if multiplayer.is_server():
        active_map_id = map_id
        _broadcast_lobby_state()
        _broadcast_lobby_chat("", "Host selected map: %s" % _map_display_name(map_id), true)
        _preload_lobby_map_async(map_id)
    elif _is_net_peer() and bool(lobby_peers.get(local_id, {}).get("is_host", false)):
        rpc_lobby_host_set_map.rpc_id(1, map_id)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_host_set_map(map_id: String) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    if multiplayer.get_remote_sender_id() != lobby_host_peer_id:
        return
    _on_lobby_map_changed(map_id)

func _on_lobby_weather_changed(wx_idx: int) -> void:
    var clamped: int = clampi(wx_idx, 0, WEATHER_PRESET_NAMES.size() - 1)
    if multiplayer.is_server():
        _apply_weather_and_time_presets(clamped, time_of_day_preset)
        _broadcast_lobby_state()
        _broadcast_lobby_chat("", "Host set weather: %s" % WEATHER_PRESET_NAMES[clamped], true)
    elif _is_net_peer() and bool(lobby_peers.get(local_id, {}).get("is_host", false)):
        rpc_lobby_host_set_weather.rpc_id(1, clamped)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_host_set_weather(wx_idx: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    if multiplayer.get_remote_sender_id() != lobby_host_peer_id:
        return
    _on_lobby_weather_changed(wx_idx)

func _on_lobby_time_of_day_changed(tod_idx: int) -> void:
    var clamped: int = clampi(tod_idx, 0, TIME_OF_DAY_NAMES.size() - 1)
    if multiplayer.is_server():
        _apply_weather_and_time_presets(weather_preset, clamped)
        _broadcast_lobby_state()
        _broadcast_lobby_chat("", "Host set time of day: %s" % TIME_OF_DAY_NAMES[clamped], true)
    elif _is_net_peer() and bool(lobby_peers.get(local_id, {}).get("is_host", false)):
        rpc_lobby_host_set_time_of_day.rpc_id(1, clamped)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_host_set_time_of_day(tod_idx: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    if multiplayer.get_remote_sender_id() != lobby_host_peer_id:
        return
    _on_lobby_time_of_day_changed(tod_idx)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_host_start() -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    if multiplayer.get_remote_sender_id() != lobby_host_peer_id:
        return
    _host_start_lobby_match()

func _on_lobby_chat_submitted(text: String) -> void:
    var clean := text.replace("\r", " ").replace("\n", " ").strip_edges().substr(0, 180)
    if clean.is_empty():
        return
    if multiplayer.is_server():
        _broadcast_lobby_chat(_effective_local_username(), clean, false)
    elif _is_net_peer():
        rpc_lobby_chat_send.rpc_id(1, clean)

func _broadcast_lobby_chat(sender: String, text: String, is_system: bool = false) -> void:
    if not multiplayer.is_server():
        return
    if mp_lobby_ui:
        mp_lobby_ui.append_chat(sender, text, is_system)
    if _is_net_peer():
        for pid in multiplayer.get_peers():
            rpc_lobby_chat_receive.rpc_id(pid, sender, text, is_system)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_chat_send(text: String) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    var id := multiplayer.get_remote_sender_id()
    var clean := text.replace("\r", " ").replace("\n", " ").strip_edges().substr(0, 180)
    if clean.is_empty() or not lobby_peers.has(id):
        return
    var now_ms := Time.get_ticks_msec()
    var stamps: Array = _chat_rate_log.get(id, [])
    var recent: Array = []
    for ts in stamps:
        if now_ms - int(ts) < 3000:
            recent.append(ts)
    if recent.size() >= 5:
        _chat_rate_log[id] = recent
        return
    recent.append(now_ms)
    _chat_rate_log[id] = recent
    var sender_name: String = str(lobby_peers[id].get("name", "Player %d" % id))
    _broadcast_lobby_chat(sender_name, clean, false)

@rpc("authority", "call_remote", "reliable")
func rpc_lobby_chat_receive(sender: String, text: String, is_system: bool) -> void:
    if multiplayer.get_remote_sender_id() != 1:
        return
    if mp_lobby_ui:
        mp_lobby_ui.append_chat(sender, text, is_system)

func _preload_lobby_map_async(map_id: String) -> void:
    if map_id.is_empty() or _is_map_ready(map_id) or _lobby_preloading_map_id == map_id:
        return
    _lobby_preload_gen += 1
    var gen := _lobby_preload_gen
    _lobby_preloading_map_id = map_id
    await get_tree().process_frame
    await get_tree().process_frame
    if gen != _lobby_preload_gen or session_phase != SessionPhase.LOBBY or active_map_id != map_id:
        if _lobby_preloading_map_id == map_id:
            _lobby_preloading_map_id = ""
        return
    if map_id == "big_sur":
        _select_map("big_sur", false)
        if _lobby_preloading_map_id == map_id:
            _lobby_preloading_map_id = ""
        return
    if CityMaps.is_procedural_map(map_id):
        var proc_city: Node3D = await _build_procedural_map_async(map_id)
        if _lobby_preloading_map_id == map_id:
            _lobby_preloading_map_id = ""
        if proc_city == null:
            return
        if gen != _lobby_preload_gen or session_phase != SessionPhase.LOBBY or active_map_id != map_id:
            proc_city.free()
            return
        _commit_map(map_id, false, proc_city)
        return
    var data := CityMaps.metadata(map_id)
    if data.is_empty() or not _request_city(map_id, data.mesh_file):
        if _lobby_preloading_map_id == map_id:
            _lobby_preloading_map_id = ""
        return
    while city_requests.has(map_id):
        await get_tree().process_frame
        if gen != _lobby_preload_gen or session_phase != SessionPhase.LOBBY or active_map_id != map_id:
            if _lobby_preloading_map_id == map_id:
                _lobby_preloading_map_id = ""
            return
    var packed := city_cache.get(map_id) as PackedScene
    if packed == null:
        if _lobby_preloading_map_id == map_id:
            _lobby_preloading_map_id = ""
        return
    var city := CityMaps.instantiate(data, true, packed, false)
    if city == null:
        if _lobby_preloading_map_id == map_id:
            _lobby_preloading_map_id = ""
        return
    var meshes := city.find_children("*", "MeshInstance3D", true, false)
    if city is MeshInstance3D:
        meshes.push_front(city)
    for m in meshes:
        await get_tree().process_frame
        if gen != _lobby_preload_gen or session_phase != SessionPhase.LOBBY or active_map_id != map_id:
            city.free()
            if _lobby_preloading_map_id == map_id:
                _lobby_preloading_map_id = ""
            return
        CityMaps.add_collision(m)
    if _lobby_preloading_map_id == map_id:
        _lobby_preloading_map_id = ""
    _commit_map(map_id, false, city)

func _ensure_host_lobby_map_loaded() -> bool:
    while _lobby_preloading_map_id == active_map_id:
        await get_tree().process_frame
    if _is_map_ready(active_map_id):
        return true
    if active_map_id == "big_sur":
        return _select_map("big_sur", false)
    if CityMaps.is_procedural_map(active_map_id):
        var proc_city: Node3D = await _build_procedural_map_async(active_map_id)
        if proc_city == null:
            return false
        return _commit_map(active_map_id, false, proc_city)
    var data := CityMaps.metadata(active_map_id)
    if data.is_empty() or not _request_city(active_map_id, data.mesh_file):
        return false
    while city_requests.has(active_map_id):
        await get_tree().process_frame
    var packed := city_cache.get(active_map_id) as PackedScene
    if packed == null:
        return false
    var city := CityMaps.instantiate(data, true, packed, false)
    if city == null:
        return false
    var meshes := city.find_children("*", "MeshInstance3D", true, false)
    if city is MeshInstance3D:
        meshes.push_front(city)
    for m in meshes:
        await get_tree().process_frame
        CityMaps.add_collision(m)
    return _commit_map(active_map_id, false, city)

func _host_start_lobby_match() -> void:
    if session_phase != SessionPhase.LOBBY:
        return
    if not multiplayer.is_server():
        if _is_net_peer() and bool(lobby_peers.get(local_id, {}).get("is_host", false)):
            rpc_lobby_host_start.rpc_id(1)
        return
    session_phase = SessionPhase.LOADING
    loading_elapsed = 0.0
    _loading_sync_clock = 0.0
    pending_planes.clear()
    for pid in lobby_peers:
        lobby_peers[pid]["loaded"] = false
        if pid != 1:
            pending_planes[pid] = int(lobby_peers[pid].get("plane", 0))
    if mp_lobby_ui:
        mp_lobby_ui.show()
        mp_lobby_ui.show_loading(
            _map_display_name(active_map_id),
            GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)],
            _lobby_peers_array(),
            CLIENT_LOAD_TIMEOUT,
            "Host loading %s..." % _map_display_name(active_map_id)
        )
    if not await _ensure_host_lobby_map_loaded():
        session_phase = SessionPhase.LOBBY
        if mp_lobby_ui:
            mp_lobby_ui.hide_loading()
        _broadcast_lobby_state()
        return
    if session_phase != SessionPhase.LOADING:
        return
    loading_elapsed = 0.0
    _loading_sync_clock = 0.0
    if lobby_peers.has(1):
        lobby_peers[1]["loaded"] = true
    if _is_net_peer():
        var live_peers := multiplayer.get_peers()
        for pid in pending_planes.keys():
            if pid in live_peers:
                rpc_begin_match_load.rpc_id(pid, active_map_id, active_game_mode, gates, sky_clock, false, weather_preset, time_of_day_preset)
    _check_all_lobby_loaded()

func _check_all_lobby_loaded() -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOADING:
        return
    for pid in lobby_peers:
        if not bool(lobby_peers[pid].get("loaded", false)):
            return
    _server_begin_loaded_match()

func _server_kick_slow_clients() -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOADING:
        return
    var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
    var slow_ids: Array[int] = []
    for pid in lobby_peers:
        if pid != 1 and not bool(lobby_peers[pid].get("loaded", false)):
            slow_ids.append(int(pid))
    for pid in slow_ids:
        print("Kicking slow-loading client #%d (>%.0fs)" % [pid, CLIENT_LOAD_TIMEOUT])
        if enet and pid in multiplayer.get_peers():
            var remote := enet.get_peer(pid)
            if remote and remote.get_state() == ENetPacketPeer.STATE_CONNECTED and remote.get_channels() > 0:
                rpc_kicked.rpc_id(pid, "Kicked: map loading timed out (>%ds)." % int(CLIENT_LOAD_TIMEOUT))
                enet.get_host().flush()
                var kick_pid := pid
                get_tree().create_timer(0.2).timeout.connect(func():
                    if multiplayer.multiplayer_peer == enet and kick_pid in multiplayer.get_peers():
                        enet.disconnect_peer(kick_pid)
                )
        pending_planes.erase(pid)
        lobby_peers.erase(pid)
    _check_all_lobby_loaded()

func _server_begin_loaded_match() -> void:
    if not multiplayer.is_server():
        return
    _clear_match_entities()
    winner_id = 0
    match_time = 0.0
    race_time = 0.0
    _match_ended_handled = false
    session_phase = SessionPhase.IN_MATCH
    _dismiss_title()
    if mp_lobby_ui:
        mp_lobby_ui.hide_loading()
        mp_lobby_ui.hide()
    if post_match_screen:
        post_match_screen.hide()
    var peer_ids := lobby_peers.keys()
    peer_ids.sort()
    local_spectating = false
    _spectate_target_id = 0
    var wso_pairs: Array[Array] = []
    var explicit_pilots: Array[int] = []
    var auto_pilots: Array[int] = []
    for pid in peer_ids:
        var wof: int = int(lobby_peers[pid].get("wso_of", 0))
        if wof == -1:
            pending_planes.erase(int(pid))
            if int(pid) == local_id:
                local_spectating = true
            continue
        if wof > 0 and lobby_peers.has(wof) and int(lobby_peers[wof].get("wso_of", 0)) == 0:
            wso_pairs.append([int(pid), wof])
            pending_planes.erase(int(pid))
            continue
        var t_pref: int = clampi(int(lobby_peers[pid].get("team_pref", 0)), 0, 2)
        if t_pref == 1 or t_pref == 2:
            explicit_pilots.append(int(pid))
        else:
            auto_pilots.append(int(pid))
    var t1_count := 0
    var t2_count := 0
    for pid in explicit_pilots:
        var p_choice: int = clampi(int(lobby_peers[pid].get("plane", 0)), 0, TYPES.size() - 1)
        var assigned_t: int = clampi(int(lobby_peers[pid].get("team_pref", 1)), 1, 2) if _is_tdm_mode() else -1
        if assigned_t == 1:
            t1_count += 1
        elif assigned_t == 2:
            t2_count += 1
        _spawn_server_player(pid, p_choice, assigned_t)
        pending_planes.erase(pid)
    for pid in auto_pilots:
        var p_choice: int = clampi(int(lobby_peers[pid].get("plane", 0)), 0, TYPES.size() - 1)
        var assigned_t := -1
        if _is_tdm_mode():
            assigned_t = 1 if t1_count <= t2_count else 2
            if assigned_t == 1:
                t1_count += 1
            else:
                t2_count += 1
        _spawn_server_player(pid, p_choice, assigned_t)
        pending_planes.erase(pid)
    for pair in wso_pairs:
        var wid: int = int(pair[0])
        var pilot_id: int = int(pair[1])
        if players.has(pilot_id):
            wso_crews[wid] = pilot_id
            var p_team: int = int(players[pilot_id].get("team", 0))
            if combat_manager:
                combat_manager.register_wso(wid, pilot_id, p_team)
            if wid == local_id:
                local_wso_of = pilot_id
    if bot_count > 0:
        _setup_bots(bot_count, active_game_mode)
    _init_attack_defend_objectives()
    if local_id == 1:
        _begin_local_match_tracking(model_choice)
    _sync_wso_state_to_clients()
    if _is_net_peer():
        for pid in multiplayer.get_peers():
            if lobby_peers.has(pid):
                rpc_match_started.rpc_id(pid, active_game_mode, active_map_id)

func _begin_local_match_tracking(plane_type: int) -> void:
    _match_plane_type = clampi(plane_type, 0, TYPES.size() - 1)
    _match_kills = 0
    _match_gun_kills = 0
    _match_assists = 0
    _match_deaths = 0
    _match_best_streak = 0
    _match_evasions = 0
    _local_kill_streak = 0
    _match_ended_handled = false
    if progression:
        var snap := progression.get_plane_stats_snapshot(_match_plane_type)
        _match_pre_stats = snap.stats
        _match_pre_unlocked = snap.unlocked
    else:
        _match_pre_stats = {}
        _match_pre_unlocked = {}

func _clear_tactical_fx() -> void:
    _local_nemesis_id = 0
    _air_refuel_tanker_idx = -1
    _air_refuel_cooldown = 0.0
    if service_cutscene:
        service_cutscene.stop_cutscene()
    for sm in _sam_missiles:
        if is_instance_valid(sm.get("node")):
            sm.node.queue_free()
    _sam_missiles.clear()
    for p in _dmg_smoke_puffs:
        if is_instance_valid(p.get("node")):
            p.node.queue_free()
    _dmg_smoke_puffs.clear()
    for f in _aaa_flak_puffs:
        if is_instance_valid(f.get("node")):
            f.node.queue_free()
    _aaa_flak_puffs.clear()
    for d in _sheared_debris:
        if is_instance_valid(d.get("node")):
            d.node.queue_free()
    _sheared_debris.clear()
    for tr in _aaa_tracers:
        if is_instance_valid(tr.get("node")):
            tr.node.queue_free()
    _aaa_tracers.clear()
    if combat_hud:
        combat_hud.reset_match_overlays()

func _clear_match_entities() -> void:
    for player in players.values():
        if is_instance_valid(player.get("node")):
            player.node.queue_free()
    players.clear()
    for bid in bot_instances.keys().duplicate():
        _remove_bot(bid)
    bot_instances.clear()
    for visual in visuals.values():
        if is_instance_valid(visual.get("node")):
            visual.node.queue_free()
    visuals.clear()
    _team_runway_slots = {1: 0, 2: 0}
    realism_tickets = {1: REALISM_TEAM_TICKETS, 2: REALISM_TEAM_TICKETS}
    tdm_bonus_points = {1: 0, 2: 0}
    _match_point_announced = false
    if combat_hud:
        combat_hud.realism_tickets = realism_tickets.duplicate()
        combat_hud.radar_jammed_until = -10.0
    _rebuild_airfield_aaa_turrets()
    _rebuild_sam_batteries()
    if combat_hud:
        combat_hud.local_visual_ref = {}
        combat_hud.visuals_ref = {}
        combat_hud.clear_realism_spots()
    if combat_manager:
        combat_manager.combat_states.clear()
        combat_manager.wso_states.clear()
        combat_manager.active_projectiles.clear()
    wso_crews.clear()
    client_wso_states.clear()
    local_wso_of = 0
    wso_tgp_view = false
    wso_designate_active = false
    wso_designate_target_id = 0
    _solo_wso_mode = false
    _update_wso_laser_beam_visual(false)
    _update_flir_thermal_highlights(false)
    if is_instance_valid(wso_cockpit_node):
        wso_cockpit_node.visible = false
    if is_instance_valid(tgp_flir_overlay):
        tgp_flir_overlay.visible = false
    for pv in projectile_visuals.values():
        if is_instance_valid(pv.get("node")):
            pv.node.queue_free()
        if is_instance_valid(pv.get("trail")):
            pv.trail.queue_free()
        if is_instance_valid(pv.get("core_trail")):
            pv.core_trail.queue_free()
    projectile_visuals.clear()
    client_projectiles.clear()
    client_bullets.clear()
    _last_snapshot_seq = 0
    _server_sim_clock = 0.0
    _client_render_clock = -1.0
    _client_latest_srv_t = 0.0
    for pf in _smoke_puffs:
        if is_instance_valid(pf.get("node")):
            pf.node.queue_free()
    _smoke_puffs.clear()
    for spf in _water_spray_puffs:
        if is_instance_valid(spf.get("node")):
            spf.node.queue_free()
    _water_spray_puffs.clear()
    _clear_tactical_fx()
    if kill_feed_container:
        for child in kill_feed_container.get_children():
            child.queue_free()
    _reset_ground_target_visuals()

func _enter_lobby_from_match() -> void:
    _close_all_settings_overlays()
    bomber_view = false
    local_spectating = false
    _spectate_target_id = 0
    course_received = false
    if flight_audio:
        flight_audio.free()
        flight_audio = null
    audio_forward = Vector3.ZERO
    _set_free_look(false)
    _clear_match_entities()
    scoreboard_visible = false
    if scoreboard_panel:
        scoreboard_panel.hide()
    if combat_hud:
        combat_hud.hide()
    if status:
        status.hide()
    if boundary_warning:
        boundary_warning.hide()
    if pause_menu:
        pause_menu.hide()
    if post_match_screen:
        post_match_screen.hide()
    winner_id = 0
    match_time = 0.0
    race_time = 0.0
    _match_ended_handled = false
    session_phase = SessionPhase.LOBBY
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    previous_mouse_mode = Input.MOUSE_MODE_VISIBLE
    if mp_lobby_ui:
        mp_lobby_ui.hide_loading()
        mp_lobby_ui.show()
    if multiplayer.is_server():
        for pid in lobby_peers:
            lobby_peers[pid]["loaded"] = (pid == 1)
        _broadcast_lobby_state()
    else:
        _refresh_local_lobby_ui()

func _on_post_match_return_to_lobby() -> void:
    if multiplayer.is_server():
        if _is_net_peer():
            rpc_return_to_lobby.rpc()
        _enter_lobby_from_match()
    elif is_multiplayer_session and _is_net_peer():
        if bool(lobby_peers.get(local_id, {}).get("is_host", false)):
            rpc_request_return_to_lobby.rpc_id(1)
        else:
            # Non-host returning early from post-match debrief enters lobby UI cleanly while staying connected
            _enter_lobby_from_match()
    else:
        _enter_lobby_from_match()

@rpc("any_peer", "call_remote", "reliable")
func rpc_request_return_to_lobby() -> void:
    if not multiplayer.is_server():
        return
    if multiplayer.get_remote_sender_id() != lobby_host_peer_id:
        return
    if _is_net_peer():
        rpc_return_to_lobby.rpc()
    _enter_lobby_from_match()

func _on_post_match_play_again() -> void:
    if _solo_wso_mode or _launch_mode == "solo_wso":
        _start_solo_wso_match()
        return
    if post_match_screen:
        post_match_screen.hide()
    _clear_match_entities()
    winner_id = 0
    match_time = 0.0
    race_time = 0.0
    _match_ended_handled = false
    session_phase = SessionPhase.IN_MATCH
    _dismiss_title()
    _spawn_server_player(1, model_choice)
    if _is_tdm_mode() and players.has(1):
        players[1]["team"] = 1
    if bot_count > 0:
        _setup_bots(bot_count, active_game_mode)
    _init_attack_defend_objectives()
    _begin_local_match_tracking(model_choice)

@rpc("any_peer", "call_remote", "reliable")
func lobby_hello(plane_choice: int, player_name: String = "") -> void:
    if not multiplayer.is_server():
        return
    var id := multiplayer.get_remote_sender_id()
    if id <= 1 or lobby_peers.has(id) or players.has(id):
        return
    var choice := clampi(plane_choice, 0, TYPES.size() - 1)
    var clean_name := _sanitize_username(player_name, "Player %d" % id)
    peer_usernames[id] = clean_name
    var promote_host: bool = is_dedicated and (lobby_host_peer_id <= 0 or not lobby_peers.has(lobby_host_peer_id))
    if promote_host:
        lobby_host_peer_id = id
    lobby_peers[id] = {
        "id": id,
        "name": clean_name,
        "plane": choice,
        "loaded": false,
        "is_host": promote_host,
        "wso_of": 0,
        "team_pref": 0,
        "ready": promote_host,
    }
    if session_phase == SessionPhase.IN_MATCH:
        # Join-in-progress: load map immediately and spawn into active match
        pending_planes[id] = choice
        rpc_begin_match_load.rpc_id(id, active_map_id, active_game_mode, gates, sky_clock, true, weather_preset, time_of_day_preset)
    elif session_phase == SessionPhase.LOADING:
        pending_planes[id] = choice
        rpc_begin_match_load.rpc_id(id, active_map_id, active_game_mode, gates, sky_clock, false, weather_preset, time_of_day_preset)
        var rem := maxf(0.0, CLIENT_LOAD_TIMEOUT - loading_elapsed)
        rpc_sync_loading_status.rpc(_lobby_peers_array(), rem)
    elif session_phase == SessionPhase.POST_MATCH:
        if _is_net_peer():
            rpc_sync_lobby.rpc_id(id, active_map_id, active_game_mode, bot_count, _lobby_peers_array(), _host_bind_display, weather_preset, time_of_day_preset)
    else:
        _broadcast_lobby_state()
        _broadcast_lobby_chat("", "%s joined the lobby." % clean_name, true)

@rpc("any_peer", "call_remote", "reliable")
func rpc_lobby_select_plane(plane_choice: int) -> void:
    if not multiplayer.is_server() or session_phase != SessionPhase.LOBBY:
        return
    var id := multiplayer.get_remote_sender_id()
    if lobby_peers.has(id):
        lobby_peers[id]["plane"] = clampi(plane_choice, 0, TYPES.size() - 1)
        _broadcast_lobby_state()

@rpc("authority", "call_remote", "reliable")
func rpc_sync_lobby(map_id: String, mode_idx: int, bots: int, peers_list: Array, share_info: String, wx_preset: int = 0, tod_preset: int = 0) -> void:
    if multiplayer.get_remote_sender_id() != 1:
        return
    active_map_id = map_id
    active_game_mode = clampi(mode_idx, 0, GAME_MODE_NAMES.size() - 1)
    bot_count = bots
    _apply_weather_and_time_presets(wx_preset, tod_preset)
    lobby_peers.clear()
    for p in peers_list:
        var pid_i: int = int(p.get("id", 0))
        lobby_peers[pid_i] = p
        var p_nm := str(p.get("name", "")).strip_edges()
        if pid_i > 0 and not p_nm.is_empty():
            peer_usernames[pid_i] = p_nm
    session_phase = SessionPhase.LOBBY
    if menu_reel_player:
        menu_reel_player.stop()
        menu_reel_player.hide()
    menu.hide()
    if post_match_screen:
        post_match_screen.hide()
    if mp_lobby_ui:
        mp_lobby_ui.hide_loading()
        mp_lobby_ui.show()
        mp_lobby_ui.set_invite_url(active_room_code.strip_edges().to_upper())
        var is_room_host: bool = bool(lobby_peers.get(local_id, {}).get("is_host", false))
        mp_lobby_ui.set_dossier(_format_lobby_dossier(model_choice))
        mp_lobby_ui.update_lobby(
            is_room_host,
            share_info,
            active_map_id,
            _map_display_name(active_map_id),
            active_game_mode,
            GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)],
            bot_count,
            model_choice,
            peers_list,
            _plane_short_names(),
            "",
            local_id,
            int(lobby_peers.get(local_id, {}).get("wso_of", 0)),
            weather_preset,
            time_of_day_preset
        )
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    previous_mouse_mode = Input.MOUSE_MODE_VISIBLE
    _preload_lobby_map_async(active_map_id)

@rpc("authority", "call_remote", "reliable")
func rpc_begin_match_load(map_id: String, mode_idx: int, course_pts: Array, server_sky_clock: float, join_in_progress: bool, wx_preset: int = 0, tod_preset: int = 0) -> void:
    if multiplayer.get_remote_sender_id() != 1:
        return
    active_map_id = map_id
    active_game_mode = clampi(mode_idx, 0, GAME_MODE_NAMES.size() - 1)
    _apply_weather_and_time_presets(wx_preset, tod_preset)
    session_phase = SessionPhase.LOADING
    menu.hide()
    if post_match_screen:
        post_match_screen.hide()
    if mp_lobby_ui:
        mp_lobby_ui.show()
        mp_lobby_ui.show_loading(
            _map_display_name(map_id),
            GAME_MODE_NAMES[active_game_mode],
            _lobby_peers_array(),
            -1.0 if join_in_progress else CLIENT_LOAD_TIMEOUT,
            "Joining match in progress — loading %s..." % _map_display_name(map_id) if join_in_progress else "Loading %s..." % _map_display_name(map_id)
        )
    _client_apply_course(course_pts, server_sky_clock, map_id)

@rpc("authority", "call_remote", "reliable")
func rpc_sync_loading_status(peers_list: Array, seconds_left: float) -> void:
    if multiplayer.get_remote_sender_id() != 1 or session_phase != SessionPhase.LOADING:
        return
    lobby_peers.clear()
    for p in peers_list:
        var pid_i: int = int(p.get("id", 0))
        lobby_peers[pid_i] = p
        var p_nm := str(p.get("name", "")).strip_edges()
        if pid_i > 0 and not p_nm.is_empty():
            peer_usernames[pid_i] = p_nm
    if mp_lobby_ui:
        mp_lobby_ui.show_loading(
            _map_display_name(active_map_id),
            GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)],
            peers_list,
            seconds_left
        )

@rpc("authority", "call_remote", "reliable")
func rpc_kicked(reason: String) -> void:
    if multiplayer.get_remote_sender_id() == 1:
        _pending_kick_reason = reason
        call_deferred("_return_to_title", reason)

@rpc("authority", "call_remote", "reliable")
func rpc_match_started(mode_idx: int, map_id: String) -> void:
    if multiplayer.get_remote_sender_id() != 1:
        return
    active_game_mode = clampi(mode_idx, 0, GAME_MODE_NAMES.size() - 1)
    active_map_id = map_id
    winner_id = 0
    match_time = 0.0
    realism_tickets = {1: REALISM_TEAM_TICKETS, 2: REALISM_TEAM_TICKETS}
    tdm_bonus_points = {1: 0, 2: 0}
    if combat_hud:
        combat_hud.reset_match_overlays()
    session_phase = SessionPhase.IN_MATCH
    local_spectating = (int(lobby_peers.get(local_id, {}).get("wso_of", 0)) == -1)
    _spectate_target_id = 0
    if mp_lobby_ui:
        mp_lobby_ui.hide_loading()
        mp_lobby_ui.hide()
    if post_match_screen:
        post_match_screen.hide()
    _dismiss_title()
    _begin_local_match_tracking(model_choice)

@rpc("authority", "call_remote", "reliable")
func rpc_notify_missile_evasion() -> void:
    if multiplayer.get_remote_sender_id() != 1:
        return
    _record_local_evasion()

func _record_local_evasion() -> void:
    _match_evasions += 1
    if progression and local_id > 0:
        var p_type: int = int(visuals[local_id].get("type", _match_plane_type)) if visuals.has(local_id) else _match_plane_type
        _show_unlock_toasts(progression.record_missile_evasion(p_type))

@rpc("authority", "call_remote", "reliable")
func rpc_match_ended(win_id: int, scoreboard_entries: Array, win_team: int) -> void:
    if multiplayer.get_remote_sender_id() != 1:
        return
    _handle_local_match_ended(win_id, scoreboard_entries, win_team)

@rpc("authority", "call_remote", "reliable")
func rpc_return_to_lobby() -> void:
    if multiplayer.get_remote_sender_id() != 1:
        return
    _enter_lobby_from_match()

func _handle_local_match_ended(win_id: int, entries: Array, win_team: int) -> void:
    if _match_ended_handled:
        return
    _match_ended_handled = true
    winner_id = win_id
    session_phase = SessionPhase.POST_MATCH
    _local_gun_trigger_held = false
    _cached_rwr_locked = false
    if flight_audio:
        flight_audio.silence_all()
    _close_all_settings_overlays()
    scoreboard_visible = false
    if scoreboard_panel:
        scoreboard_panel.hide()
    if combat_hud:
        combat_hud.hide()
    if mp_lobby_ui:
        mp_lobby_ui.hide()

    var local_placement := entries.size()
    var local_team := 0
    var kills := _match_kills
    var assists := _match_assists
    var deaths := _match_deaths
    for i in range(entries.size()):
        var e: Dictionary = entries[i]
        if int(e.get("id", 0)) == local_id:
            local_placement = i + 1
            local_team = int(e.get("team", 0))
            kills = maxi(kills, int(e.get("kills", 0)))
            assists = maxi(assists, int(e.get("assists", 0)))
            deaths = maxi(deaths, int(e.get("deaths", 0)))
            break

    var won: bool = (win_id == local_id)
    if _is_tdm_mode() and win_team > 0 and local_team > 0:
        won = (local_team == win_team)

    if progression and won:
        _show_unlock_toasts(progression.record_match_win(_match_plane_type, maxi(1, kills)))
    if flight_audio:
        flight_audio.play_match_stinger(won)

    var team_scores_out: Dictionary = {}
    var score_banner_out := ""
    if _is_attack_defend_mode():
        var total_obj := attack_defend_objectives_total if attack_defend_objectives_total > 0 else attack_defend_targets.size()
        var dead_obj := maxi(0, total_obj - attack_defend_objectives_alive)
        var ad_w := "ATTACKERS WIN" if win_team == 1 else ("DEFENDERS WIN" if win_team == 2 else "")
        score_banner_out = "OBJECTIVES %d/%d DESTROYED  ·  %d TICKETS LEFT%s" % [dead_obj, total_obj, attacker_tickets, ("  ·  " + ad_w) if not ad_w.is_empty() else ""]
    elif _is_realism_mode():
        var r_w := "  ·  BLUE WINS" if win_team == 1 else ("  ·  RED WINS" if win_team == 2 else "")
        score_banner_out = "BLUE %d TICKETS  —  %d TICKETS RED%s" % [int(realism_tickets.get(1, 0)), int(realism_tickets.get(2, 0)), r_w]
    elif _is_tdm_mode():
        var t1_k := int(tdm_bonus_points.get(1, 0))
        var t2_k := int(tdm_bonus_points.get(2, 0))
        for e_sc in entries:
            var et: int = int(e_sc.get("team", 0))
            if et == 1:
                t1_k += int(e_sc.get("kills", 0))
            elif et == 2:
                t2_k += int(e_sc.get("kills", 0))
        team_scores_out = {1: t1_k, 2: t2_k}

    var summary := {
        "plane_type": _match_plane_type,
        "map_id": active_map_id,
        "map_label": _map_display_name(active_map_id),
        "mode_label": GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)],
        "game_mode": active_game_mode,
        "won": won,
        "win_team": win_team,
        "local_id": local_id,
        "entries": entries,
        "team_scores": team_scores_out,
        "score_banner": score_banner_out,
        "placement": maxi(1, local_placement),
        "total_pilots": maxi(1, entries.size()),
        "kills": kills,
        "gun_kills": _match_gun_kills,
        "assists": assists,
        "deaths": deaths,
        "best_streak": _match_best_streak,
        "evasions": _match_evasions,
        "timestamp": Time.get_datetime_string_from_system(),
    }
    if progression:
        progression.record_last_match(summary)

    if post_match_screen:
        var is_post_match_host: bool = (multiplayer.is_server() and local_id == 1) or bool(lobby_peers.get(local_id, {}).get("is_host", false))
        post_match_screen.show_summary(
            progression,
            summary,
            _match_pre_stats,
            _match_pre_unlocked,
            is_multiplayer_session,
            is_post_match_host
        )

func _host(port: int, flying: bool, bind_ip: String = "*") -> void:
    if port < 1 or port > 65535:
        _set_status("Invalid UDP port: %d" % port)
        return
    var peer := ENetMultiplayerPeer.new()
    peer.set_bind_ip(bind_ip)
    var error := peer.create_server(port, MAX_PLAYERS - int(flying))
    if error != OK:
        _set_status("Cannot host UDP %d: %s" % [port, error])
        return
    multiplayer.multiplayer_peer = peer
    _ensure_terrain_collision()
    if not multiplayer.peer_connected.is_connected(_peer_connected):
        multiplayer.peer_connected.connect(_peer_connected)
        multiplayer.peer_disconnected.connect(_peer_disconnected)
    is_multiplayer_session = false
    session_phase = SessionPhase.IN_MATCH
    _team_runway_slots = {1: 0, 2: 0}
    realism_tickets = {1: REALISM_TEAM_TICKETS, 2: REALISM_TEAM_TICKETS}
    tdm_bonus_points = {1: 0, 2: 0}
    _match_point_announced = false
    if combat_hud:
        combat_hud.realism_tickets = realism_tickets.duplicate()
        combat_hud.radar_jammed_until = -10.0
    if flying:
        _dismiss_title()
        local_id = 1
        peer_usernames[1] = _effective_local_username()
        _spawn_server_player(1, model_choice)
        if _is_tdm_mode() and players.has(1):
            players[1]["team"] = 1
        if bot_count > 0:
            _setup_bots(bot_count, active_game_mode)
        _init_attack_defend_objectives()
        _begin_local_match_tracking(model_choice)
    _set_status("Dedicated race server UDP %d" % port if is_dedicated else "Hosting on UDP %d" % port)

func _join(host: String, port: int) -> void:
    if host.is_empty():
        _set_status("Enter a server address")
        return
    if port < 1 or port > 65535:
        _set_status("Invalid UDP port: %d" % port)
        return
    if connecting:
        _set_status("Still connecting; press Back to cancel")
        return
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_client(host, port)
    if error != OK:
        _set_status("Connection error: %s" % error)
        return
    connecting = true
    course_received = false
    multiplayer.multiplayer_peer = peer
    _set_status("Connecting to %s:%d..." % [host, port])

func _connection_failed() -> void:
    if not connecting:
        return
    connecting = false
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    _set_status("Could not connect. Check Tailscale IP and UDP port.")

func _server_disconnected() -> void:
    if not _pending_kick_reason.is_empty():
        return
    if local_id > 0 or connecting:
        _return_to_title("Server disconnected.")

@rpc("authority", "call_remote", "reliable")
func host_leaving() -> void:
    if multiplayer.get_remote_sender_id() == 1:
        call_deferred("_return_to_title", "Host ended the race.")

@rpc("any_peer", "call_remote", "reliable")
func client_leaving() -> void:
    if multiplayer.is_server():
        var id := multiplayer.get_remote_sender_id()
        if id > 1:
            _peer_disconnected(id)

func _leave_flight() -> void:
    if leaving:
        return
    leaving = true
    if not is_dedicated and (session_phase == SessionPhase.IN_MATCH or session_phase == SessionPhase.POST_MATCH):
        _upload_client_log("match_end")
    kbm_throttle = 0.5
    if kbm_overlay:
        kbm_overlay.hide()
    if video_overlay:
        video_overlay.hide()
    if _is_net_peer():
        if multiplayer.is_server():
            # Clients close together; don't relay disconnects to peers already closing.
            (multiplayer as SceneMultiplayer).server_relay = false
            if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
                var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
                for id in multiplayer.get_peers():
                    var remote := enet.get_peer(id)
                    if remote and remote.get_state() == ENetPacketPeer.STATE_CONNECTED and remote.get_channels() > 0:
                        host_leaving.rpc_id(id)
            else:
                for id in multiplayer.get_peers():
                    host_leaving.rpc_id(id)
        else:
            client_leaving.rpc_id(1)
        if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
            (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_host().flush()
        await get_tree().create_timer(0.2).timeout
    _return_to_title("Returned to main menu.")

func _return_to_title(message: String) -> void:
    _pending_kick_reason = ""
    _chat_rate_log.clear()
    _inmatch_chat_rate_log.clear()
    local_spectating = false
    _spectate_target_id = 0
    _close_all_settings_overlays()
    bomber_view = false
    connection_generation += 1
    if map_loading:
        _cancel_map_load()
    if flight_audio:
        flight_audio.free()
        flight_audio = null
    audio_forward = Vector3.ZERO
    _set_free_look(false)
    connecting = false
    local_id = 0
    is_multiplayer_session = false
    active_room_code = ""
    session_phase = SessionPhase.TITLE
    lobby_peers.clear()
    loading_elapsed = 0.0
    _match_ended_handled = false
    if mp_lobby_ui:
        mp_lobby_ui.set_invite_url("")
        mp_lobby_ui.hide_loading()
        mp_lobby_ui.hide()
    if post_match_screen:
        post_match_screen.hide()
    var peer := multiplayer.multiplayer_peer
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    (multiplayer as SceneMultiplayer).server_relay = true
    if peer is ENetMultiplayerPeer or peer is WebSocketMultiplayerPeer:
        peer.close()
    for player in players.values():
        player.node.queue_free()
    players.clear()
    for bid in bot_instances.keys().duplicate():
        _remove_bot(bid)
    bot_instances.clear()
    scoreboard_visible = false
    if scoreboard_panel:
        scoreboard_panel.hide()
    if kill_feed_container:
        for child in kill_feed_container.get_children():
            child.queue_free()
    _reset_ground_target_visuals()
    if combat_manager:
        combat_manager.combat_states.clear()
        combat_manager.wso_states.clear()
        combat_manager.active_projectiles.clear()
    wso_crews.clear()
    client_wso_states.clear()
    local_wso_of = 0
    wso_tgp_view = false
    wso_designate_active = false
    wso_designate_target_id = 0
    _solo_wso_mode = false
    _update_wso_laser_beam_visual(false)
    _update_flir_thermal_highlights(false)
    if is_instance_valid(wso_cockpit_node):
        wso_cockpit_node.visible = false
    if is_instance_valid(tgp_flir_overlay):
        tgp_flir_overlay.visible = false
    for visual in visuals.values():
        visual.node.queue_free()
    visuals.clear()
    _team_runway_slots = {1: 0, 2: 0}
    realism_tickets = {1: REALISM_TEAM_TICKETS, 2: REALISM_TEAM_TICKETS}
    tdm_bonus_points = {1: 0, 2: 0}
    _match_point_announced = false
    if combat_hud:
        combat_hud.realism_tickets = realism_tickets.duplicate()
        combat_hud.radar_jammed_until = -10.0
    _rebuild_airfield_aaa_turrets()
    _rebuild_sam_batteries()
    if combat_hud:
        combat_hud.local_visual_ref = {}
        combat_hud.visuals_ref = {}
        combat_hud.clear_realism_spots()
    pending_planes.clear()
    course_received = false
    race_time = 0.0
    match_time = 0.0
    input_clock = 0.0
    winner_id = 0
    active_gate = -2
    look_yaw = 0.0
    look_pitch = 0.0
    camera.near = 5.0
    pause_menu.hide()
    menu.show()
    status.hide()
    if status.get_parent() is Control:
        (status.get_parent() as Control).show()
    boundary_warning.hide()
    if combat_hud:
        combat_hud.hide()
    for pv in projectile_visuals.values():
        if is_instance_valid(pv.get("node")):
            pv.node.queue_free()
        if is_instance_valid(pv.get("trail")):
            pv.trail.queue_free()
        if is_instance_valid(pv.get("core_trail")):
            pv.core_trail.queue_free()
    projectile_visuals.clear()
    client_projectiles.clear()
    client_bullets.clear()
    _last_snapshot_seq = 0
    _server_sim_clock = 0.0
    _client_render_clock = -1.0
    _client_latest_srv_t = 0.0
    for pf in _smoke_puffs:
        if is_instance_valid(pf.get("node")):
            pf.node.queue_free()
    _smoke_puffs.clear()
    for spf in _water_spray_puffs:
        if is_instance_valid(spf.get("node")):
            spf.node.queue_free()
    _water_spray_puffs.clear()
    _clear_tactical_fx()
    if intro_plane == null:
        _start_intro()
    _back_to_title()
    _set_status(message)
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    previous_mouse_mode = Input.MOUSE_MODE_VISIBLE
    leaving = false

func _connected() -> void:
    connecting = false
    if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
        (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1).set_timeout(32, 240000, 300000)
    local_id = multiplayer.get_unique_id()
    is_multiplayer_session = true
    var my_nm := _effective_local_username()
    peer_usernames[local_id] = my_nm
    lobby_hello.rpc_id(1, model_choice, my_nm)
    _set_status("Connected as %s — entering lobby..." % my_nm)

func _peer_connected(id: int) -> void:
    if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
        (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id).set_timeout(32, 240000, 300000)
    print("Peer joined: %d" % id)

func _peer_disconnected(id: int) -> void:
    if not lobby_peers.has(id) and not pending_planes.has(id) and not players.has(id) and not wso_crews.has(id):
        return
    var was_in_lobby := lobby_peers.has(id)
    var left_name: String = str(peer_usernames.get(id, lobby_peers.get(id, {}).get("name", "Player %d" % id)))
    _chat_rate_log.erase(id)
    pending_planes.erase(id)
    lobby_peers.erase(id)
    peer_usernames.erase(id)
    if is_dedicated and id == lobby_host_peer_id:
        lobby_host_peer_id = 0
        for rem_id in lobby_peers:
            lobby_host_peer_id = int(rem_id)
            lobby_peers[rem_id]["is_host"] = true
            lobby_peers[rem_id]["ready"] = true
            break
    # Clear any lobby WSO pairing pointing at disconnected pilot
    for pid in lobby_peers:
        if int(lobby_peers[pid].get("wso_of", 0)) == id:
            lobby_peers[pid]["wso_of"] = 0
    # If disconnecting peer was a WSO, unregister them cleanly
    if wso_crews.has(id):
        wso_crews.erase(id)
        if combat_manager:
            combat_manager.unregister_wso(id)
        _sync_wso_state_to_clients()
    # If disconnecting peer was a Pilot carrying a WSO, promote the WSO to Pilot of that jet!
    var promoted_wso_id: int = 0
    for wid in wso_crews.keys():
        if int(wso_crews[wid]) == id:
            promoted_wso_id = int(wid)
            break
    if promoted_wso_id > 0 and players.has(id):
        _server_promote_wso_to_pilot(promoted_wso_id, id)
    elif players.has(id):
        if combat_manager:
            combat_manager.unregister_player(id)
        players[id].node.queue_free()
        players.erase(id)
    if multiplayer.is_server():
        if session_phase == SessionPhase.LOBBY:
            _broadcast_lobby_state()
            if was_in_lobby:
                _broadcast_lobby_chat("", "%s left the lobby." % left_name, true)
        elif session_phase == SessionPhase.LOADING:
            var rem := maxf(0.0, CLIENT_LOAD_TIMEOUT - loading_elapsed)
            if _is_net_peer():
                rpc_sync_loading_status.rpc(_lobby_peers_array(), rem)
            _check_all_lobby_loaded()
    print("Peer left: %d" % id)

@rpc("any_peer", "call_remote", "reliable")
func choose_plane(choice: int) -> void:
    if not multiplayer.is_server():
        return
    if is_multiplayer_session and session_phase != SessionPhase.IN_MATCH:
        return
    var id := multiplayer.get_remote_sender_id()
    if id <= 1 or players.has(id) or pending_planes.has(id):
        return
    pending_planes[id] = clampi(choice, 0, TYPES.size() - 1)
    receive_course.rpc_id(id, gates, sky_clock, active_map_id)

@rpc("any_peer", "call_remote", "reliable")
func course_loaded() -> void:
    if not multiplayer.is_server():
        return
    var id := multiplayer.get_remote_sender_id()
    if not pending_planes.has(id):
        return
    var choice: int = pending_planes[id]
    if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
        (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id).set_timeout(32, 5000, 30000)
    if lobby_peers.has(id):
        lobby_peers[id]["loaded"] = true
    if session_phase == SessionPhase.LOADING:
        var rem := maxf(0.0, CLIENT_LOAD_TIMEOUT - loading_elapsed)
        if _is_net_peer():
            rpc_sync_loading_status.rpc(_lobby_peers_array(), rem)
        if mp_lobby_ui:
            mp_lobby_ui.show_loading(
                _map_display_name(active_map_id),
                GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)],
                _lobby_peers_array(),
                rem
            )
        _check_all_lobby_loaded()
        return
    if session_phase != SessionPhase.IN_MATCH:
        return
    # Join-in-progress or direct non-lobby join: spawn immediately into active match
    pending_planes.erase(id)
    _spawn_server_player(id, choice)
    if is_multiplayer_session and _is_net_peer():
        rpc_match_started.rpc_id(id, active_game_mode, active_map_id)
    if _is_attack_defend_mode() and _is_net_peer():
        rpc_sync_attack_defend.rpc_id(id, attacker_tickets, _pack_attack_defend_state())
    if _is_realism_mode() and _is_net_peer():
        _rpc_sync_realism_tickets.rpc_id(id, int(realism_tickets.get(1, REALISM_TEAM_TICKETS)), int(realism_tickets.get(2, REALISM_TEAM_TICKETS)))
    if active_game_mode == GameMode.URBAN_TDM and _is_net_peer():
        _rpc_sync_tdm_bonus_points.rpc_id(id, int(tdm_bonus_points.get(1, 0)), int(tdm_bonus_points.get(2, 0)))
    print("RACER_READY %d %s" % [id, TYPES[choice]])

func _spawn_slot_position(slot: int, exclude_id: int = -1) -> Vector3:
    var bounds := _map_bounds() * 0.82
    var candidate_count := 16
    var live_positions: Array[Vector3] = []
    for pid in players:
        if pid == exclude_id:
            continue
        var p: Dictionary = players[pid]
        if p.get("destroyed", false):
            continue
        var n: Node3D = p.get("node")
        if n and is_instance_valid(n):
            live_positions.append(n.global_position)

    var combat_hotspots: Array[Vector3] = []
    if combat_manager:
        for proj in combat_manager.active_projectiles:
            var pt: int = int(proj.get("type", 0))
            if pt == 1 or pt == 5 or pt == 2: # active missiles / rockets indicate an ongoing dogfight
                combat_hotspots.append(Vector3(proj.get("position", Vector3.ZERO)))

    var best_pos := Vector3.ZERO
    var best_score := -INF
    var space := get_world_3d().direct_space_state if get_world_3d() else null
    # Spread initial index by slot so simultaneous initial spawns distribute around the perimeter
    var start_idx := posmod(slot * 2, candidate_count)
    for step in range(candidate_count):
        var idx := (start_idx + step) % candidate_count
        var ang: float = (float(idx) / float(candidate_count)) * TAU
        var px: float = sin(ang) * bounds.x
        var pz: float = cos(ang) * bounds.y
        var safe := Vector3(px, _spawn_position().y, pz)
        if space:
            var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(safe.x, 10000, safe.z), Vector3(safe.x, -1000, safe.z)))
            if not hit.is_empty():
                safe.y = maxf(safe.y, hit.position.y + 260.0)
        if live_positions.is_empty():
            return safe
        var min_player_dist := INF
        for lp in live_positions:
            var d := Vector2(safe.x - lp.x, safe.z - lp.z).length()
            if d < min_player_dist:
                min_player_dist = d
        var hotspot_penalty := 0.0
        for hs in combat_hotspots:
            var hd := Vector2(safe.x - hs.x, safe.z - hs.z).length()
            if hd < 1400.0:
                hotspot_penalty += (1400.0 - hd) * 0.85
        var score := min_player_dist - hotspot_penalty
        if score > best_score:
            best_score = score
            best_pos = safe
    return best_pos

func _reset_player(state: Dictionary) -> void:
    var pid_self: int = int(state.get("id", 0))
    var pending_t: int = int(state.get("pending_plane_type", -1))
    if pending_t >= 0 and pending_t < TYPES.size() and pending_t != int(state.type):
        state["pending_plane_type"] = -1
        _apply_server_plane_swap(pid_self, state, pending_t)
    var node: Node3D = state.node
    var placed_on_runway := false
    if _is_realism_mode() or _is_attack_defend_mode():
        placed_on_runway = _place_on_team_runway(state, pid_self, int(state.get("team", 1)))
    if not placed_on_runway:
        if active_game_mode == GameMode.GATE_RACE and not gates.is_empty() and (int(state.get("gate", 0)) > 0 or int(state.get("lap", 0)) > 0):
            var next_g_idx: int = clampi(int(state.get("gate", 0)), 0, gates.size() - 1)
            var prev_g_idx: int = posmod(next_g_idx - 1, gates.size())
            var g_prev: Vector3 = gates[prev_g_idx]
            var g_next: Vector3 = gates[next_g_idx]
            var g_dir: Vector3 = (g_next - g_prev).normalized() if g_prev.distance_squared_to(g_next) > 1.0 else Vector3.FORWARD
            node.position = g_prev - g_dir * 45.0
            node.look_at(g_next, Vector3.UP)
        else:
            node.position = _spawn_slot_position(state.slot, int(state.get("id", -1)))
            node.look_at(Vector3(0, node.position.y, 0), Vector3.UP)
        state.speed = FLIGHT[state.type].cruise
        state.velocity = -node.basis.z * state.speed
        if pid_self == local_id:
            kbm_throttle = 0.5
        state["gear_deployed"] = false
        state["gear_progress"] = 0.0
        state["on_ground"] = false
    state.out_time = 0.0
    state.teleports = int(state.get("teleports", 0)) + 1
    state.hp = state.get("max_hp", 100.0)
    state.destroyed = false
    state["spawn_invuln"] = 2.5
    state["ang_vel"] = Vector3.ZERO
    state["g_stamina"] = 1.0
    state["aoa_deg"] = 0.0
    state["stall_ratio"] = 0.0
    if combat_manager and pid_self > 0:
        combat_manager.destroy_wso_predator_for_pilot(pid_self)
        _sync_wso_state_to_clients()
    for pid in players:
        if players[pid] == state:
            if combat_manager and combat_manager.combat_states.has(pid):
                combat_manager.rearm_and_repair(pid)
                combat_manager.combat_states[pid].hp = state.hp
                combat_manager.reset_player_damage(pid)
            if visuals.has(pid):
                visuals[pid]["lock_state"] = 0
                visuals[pid]["lock_target_id"] = 0
                visuals[pid]["lock_progress"] = 0.0
            if pid == local_id and flight_audio:
                flight_audio.set_seeker_tone(0)
            break

func _spawn_server_player(id: int, choice: int, team_override: int = -1) -> void:
    if players.has(id):
        return
    var used := []
    for player in players.values():
        used.append(player.slot)
    var slot := 0
    while slot < MAX_PLAYERS and slot in used:
        slot += 1
    if slot == MAX_PLAYERS:
        return
    var node := Node3D.new()
    node.name = "Racer_%d" % id
    add_child(node)
    node.position = _spawn_slot_position(slot)
    node.look_at(Vector3(0, node.position.y, 0), Vector3.UP)
    var plane_type: int = clampi(choice, 0, TYPES.size() - 1)
    var stats: Dictionary = PLANE_STATS.get(plane_type, {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0})
    players[id] = {"id": id, "slot": slot, "node": node, "type": choice, "speed": FLIGHT[choice].cruise, "velocity": -node.basis.z * FLIGHT[choice].cruise, "boost": 1.0, "gate": 0, "lap": 0, "controls": Vector3.ZERO, "throttle": 0.5, "throttle_target": 0.5, "analog_throttle": false, "brake": false, "boosting": false, "input_age": 0.0, "time": 0.0, "out_time": 0.0, "teleports": 0, "destroyed": false, "respawn_in": 0.0, "spawn_invuln": 2.5, "hp": stats.hp, "max_hp": stats.max_hp, "armor_reduction": stats.armor_reduction, "is_raw_stick": false, "fire_primary": false}
    if combat_manager:
        _register_combat_plane(id, plane_type)
    if id == local_id and local_id == 1:
        _make_plane_visual(id, choice)
    if _is_tdm_mode():
        var assign_t := team_override
        if assign_t != 1 and assign_t != 2:
            var t1 := 0
            var t2 := 0
            for op in players.values():
                if int(op.get("team", 0)) == 1:
                    t1 += 1
                elif int(op.get("team", 0)) == 2:
                    t2 += 1
            assign_t = 1 if (id == 1 or t1 <= t2) else 2
        _place_on_team_runway(players[id], id, assign_t)
        if players.size() == 1:
            takeoff_countdown = 3.0
            _takeoff_last_sec = -1

func _setup_bots(count: int, mode: int = 0, first_bot_archetype: int = -1) -> void:
    for bid in bot_instances.keys().duplicate():
        _remove_bot(bid)
    
    var spawn_count := clampi(count, 0, MAX_PLAYERS - players.size())
    for i in range(spawn_count):
        var bot_id: int = BOT_ID_BASE + i + 1
        var arche_type: int = first_bot_archetype if (i == 0 and first_bot_archetype >= 0) else BOT_ARCHETYPES[i % BOT_ARCHETYPES.size()]
        var team: int = 0
        if _is_tdm_mode(mode):
            if players.has(1) and int(players[1].get("team", 0)) == 1:
                team = 2 if (i % 2 == 0) else 1
            else:
                team = 1 if (i % 2 == 0) else 2
        _spawn_bot(bot_id, arche_type, team)

func _spawn_bot(bot_id: int, archetype: int, team: int = 0) -> void:
    if players.has(bot_id):
        return
    var used := []
    for player in players.values():
        used.append(player.slot)
    var slot := 0
    while slot < MAX_PLAYERS and slot in used:
        slot += 1
    if slot == MAX_PLAYERS:
        return
    
    var node := Node3D.new()
    node.name = "Racer_%d" % bot_id
    add_child(node)
    node.position = _spawn_slot_position(slot)
    node.look_at(Vector3(0, node.position.y, 0), Vector3.UP)
    
    var plane_type: int = clampi(archetype, 0, TYPES.size() - 1)
    var stats: Dictionary = PLANE_STATS.get(plane_type, {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0})
    
    players[bot_id] = {
        "id": bot_id,
        "slot": slot, "node": node, "type": plane_type,
        "speed": FLIGHT[plane_type].cruise,
        "velocity": -node.basis.z * FLIGHT[plane_type].cruise,
        "boost": 1.0, "gate": 0, "lap": 0, "controls": Vector3.ZERO,
        "throttle": 0.7, "throttle_target": 0.7, "analog_throttle": false,
        "brake": false, "boosting": false, "input_age": 0.0, "time": 0.0,
        "out_time": 0.0, "teleports": 0, "destroyed": false, "respawn_in": 0.0,
        "hp": stats.hp, "max_hp": stats.max_hp, "armor_reduction": stats.armor_reduction,
        "is_raw_stick": false, "fire_primary": false,
        "is_bot": true, "team": team,
    }
    
    if combat_manager:
        _register_combat_plane(bot_id, plane_type)
        if combat_manager.combat_states.has(bot_id):
            combat_manager.combat_states[bot_id]["team"] = team
            
    var bot_ai = BotAIScript.new()
    var pers_arg: int = (bot_personality_choice - 1) if bot_personality_choice > 0 else -1
    bot_ai.setup(bot_id, archetype, team, self, pers_arg)
    bot_instances[bot_id] = bot_ai
    if _is_tdm_mode() and team > 0:
        _place_on_team_runway(players[bot_id], bot_id, team)

func _remove_bot(bot_id: int) -> void:
    if bot_instances.has(bot_id):
        bot_instances.erase(bot_id)
    if players.has(bot_id):
        if combat_manager:
            combat_manager.unregister_player(bot_id)
        if is_instance_valid(players[bot_id].get("node")):
            players[bot_id].node.queue_free()
        players.erase(bot_id)

func _get_pilot_name(id: int) -> String:
    if id == -1:
        return "Base AAA"
    if id == -2:
        return "SAM Battery"
    if id == 0:
        return "Terrain"
    if id == local_id:
        return _effective_local_username()
    var is_bot_id: bool = bot_instances.has(id) or (players.has(id) and bool(players[id].get("is_bot", false))) or (visuals.has(id) and bool(visuals[id].get("is_bot", false)))
    if is_bot_id:
        return "Bot %02d" % (id - BOT_ID_BASE)
    var known := str(peer_usernames.get(id, "")).strip_edges()
    if not known.is_empty():
        return known
    if visuals.has(id):
        var vnm := str(visuals[id].get("pilot_name", "")).strip_edges()
        if not vnm.is_empty():
            return vnm
    return "Player %d" % id

func _record_kill_feed(killer_id: int, victim_id: int, weapon_name: String, assist_ids: Array = []) -> void:
    _local_add_kill_feed(killer_id, victim_id, weapon_name, assist_ids)
    if _is_net_peer() and multiplayer.is_server():
        rpc_add_kill_feed.rpc(killer_id, victim_id, weapon_name, assist_ids)
    if multiplayer.is_server() and _is_attack_defend_mode() and victim_id > 0:
        _on_attacker_destroyed_ticket(victim_id, killer_id)
    if multiplayer.is_server() and victim_id > 0:
        if _is_realism_mode() and players.has(victim_id):
            var v_team: int = int(players[victim_id].get("team", 0))
            if v_team in [1, 2]:
                _bleed_realism_tickets(v_team, 1)
        _check_match_point_and_caps()

@rpc("authority", "call_remote", "reliable")
func rpc_add_kill_feed(killer_id: int, victim_id: int, weapon_name: String, assist_ids: Array = []) -> void:
    _local_add_kill_feed(killer_id, victim_id, weapon_name, assist_ids)

func _local_add_kill_feed(killer_id: int, victim_id: int, weapon_name: String, assist_ids: Array = []) -> void:
    if local_id > 0:
        if victim_id == local_id:
            _local_kill_streak = 0
            _match_deaths += 1
            _death_killer_name = _get_pilot_name(killer_id) if (killer_id > 0 and killer_id != local_id) else ""
            _death_weapon_name = weapon_name
            _death_until_sec = Time.get_ticks_msec() * 0.001 + CRASH_WATCH_SECONDS
            if killer_id > 0 and killer_id != local_id and not _is_realism_mode():
                _local_nemesis_id = killer_id
                if combat_hud:
                    combat_hud.nemesis_id = _local_nemesis_id
        elif killer_id == local_id and victim_id > 0 and victim_id != local_id:
            _local_kill_streak += 1
            _match_kills += 1
            var w_low := weapon_name.to_lower()
            if "gun" in w_low or "cannon" in w_low:
                _match_gun_kills += 1
            if _local_kill_streak > _match_best_streak:
                _match_best_streak = _local_kill_streak
            if progression:
                var local_plane: int = int(visuals[local_id].get("type", _match_plane_type)) if visuals.has(local_id) else _match_plane_type
                _show_unlock_toasts(progression.record_kill(local_plane, weapon_name, _local_kill_streak))
            # Animated Hitmarker Kill Flash, Floating Score Popups, Nemesis Revenge & Killstreak Banners
            if combat_hud:
                var is_revenge: bool = (not _is_realism_mode()) and (_local_nemesis_id > 0) and (victim_id == _local_nemesis_id)
                var victim_ace: bool = (not _is_realism_mode()) and visuals.has(victim_id) and bool(visuals[victim_id].get("is_ace", false))
                combat_hud.trigger_hitmarker(true, victim_ace or is_revenge)
                if is_revenge:
                    _local_nemesis_id = 0
                    combat_hud.nemesis_id = 0
                    combat_hud.push_score_popup("+150 REVENGE", Color("ff55ee"))
                    combat_hud.push_streak_banner("REVENGE KILL  +50", "ELIMINATED %s" % _get_pilot_name(victim_id).to_upper(), Color("ff55ee"))
                    if flight_audio and not leaving:
                        flight_audio.play_streak_fanfare()
                elif victim_ace:
                    combat_hud.push_score_popup("+250 ACE BOUNTY", Color("ffcf40"))
                    combat_hud.push_streak_banner("ACE BOUNTY  +150", "DOWNED %s" % _get_pilot_name(victim_id).to_upper(), Color("ffcf40"))
                    if flight_audio and not leaving:
                        flight_audio.play_streak_fanfare()
                else:
                    combat_hud.push_score_popup("+100 KILL", Color("ffdf70"))
                if not _is_realism_mode() and not victim_ace and not is_revenge:
                    if _local_kill_streak == 3:
                        combat_hud.push_streak_banner("3-KILL STREAK", "HULL +35%  ·  FLARES & BOOST FULL", Color("44ff88"))
                        if flight_audio and not leaving:
                            flight_audio.play_streak_fanfare()
                    elif _local_kill_streak == 5:
                        combat_hud.push_streak_banner("ACE OVERDRIVE", "FAST RELOAD  ·  +150 BOUNTY ON YOU", Color("ffcf40"))
                        if flight_audio and not leaving:
                            flight_audio.play_streak_fanfare()
                    elif _local_kill_streak >= 6:
                        combat_hud.push_streak_banner("%d-KILL STREAK" % _local_kill_streak, "AIR SUPERIORITY", Color("ffcf40"))
                        if flight_audio and not leaving:
                            flight_audio.play_streak_fanfare()
        elif assist_ids.has(local_id) and combat_hud:
            combat_hud.push_score_popup("+50 ASSIST", Color("55ddff"))
        elif killer_id > 0 and killer_id != local_id and combat_hud and not _is_realism_mode():
            var k_ks: int = int(visuals.get(killer_id, {}).get("kill_streak", 0))
            if k_ks == 4:
                combat_hud.push_streak_banner("ENEMY ACE ALERT", "%s (5-STREAK)  ·  +150 BOUNTY" % _get_pilot_name(killer_id).to_upper(), Color("ff6644"))
    if not kill_feed_container:
        return
    while kill_feed_container.get_child_count() >= 6:
        var oldest: Node = kill_feed_container.get_child(0)
        kill_feed_container.remove_child(oldest)
        oldest.queue_free()

    var row := PanelContainer.new()
    var sbox := StyleBoxFlat.new()
    sbox.bg_color = Color(0.02, 0.05, 0.09, 0.88)
    var is_local_event: bool = (killer_id == local_id or victim_id == local_id)
    sbox.border_width_left = 3
    sbox.border_color = Color("ffbb33") if is_local_event else Color(0.25, 0.45, 0.65, 0.6)
    sbox.corner_radius_top_left = 4
    sbox.corner_radius_top_right = 4
    sbox.corner_radius_bottom_left = 4
    sbox.corner_radius_bottom_right = 4
    sbox.content_margin_left = 10
    sbox.content_margin_right = 10
    sbox.content_margin_top = 4
    sbox.content_margin_bottom = 4
    row.add_theme_stylebox_override("panel", sbox)

    var hbox := HBoxContainer.new()
    hbox.add_theme_constant_override("separation", 8)
    row.add_child(hbox)

    if killer_id > 0:
        var killer_label := Label.new()
        killer_label.text = _get_pilot_name(killer_id)
        killer_label.add_theme_font_size_override("font_size", 13)
        killer_label.add_theme_color_override("font_color", Color("4ef081") if killer_id == local_id else Color("f0cc80"))
        hbox.add_child(killer_label)

        if not assist_ids.is_empty():
            var ast_names: Array[String] = []
            for aid in assist_ids:
                ast_names.append(_get_pilot_name(int(aid)))
            var ast_label := Label.new()
            ast_label.text = "+ " + ", ".join(ast_names)
            ast_label.add_theme_font_size_override("font_size", 11)
            ast_label.add_theme_color_override("font_color", Color("9ecae1"))
            hbox.add_child(ast_label)

        var wpn_badge := Label.new()
        wpn_badge.text = "[ %s ]" % weapon_name.to_upper()
        wpn_badge.add_theme_font_size_override("font_size", 11)
        wpn_badge.add_theme_color_override("font_color", Color("ff9843"))
        hbox.add_child(wpn_badge)

        var victim_label := Label.new()
        victim_label.text = _get_pilot_name(victim_id)
        victim_label.add_theme_font_size_override("font_size", 13)
        victim_label.add_theme_color_override("font_color", Color("ff5555") if victim_id == local_id else Color("e8e8e8"))
        hbox.add_child(victim_label)
    else:
        var clean_wpn: String = weapon_name.strip_edges()
        if not clean_wpn.is_empty() and clean_wpn.to_lower() != "crash":
            var src_label := Label.new()
            src_label.text = clean_wpn.to_upper()
            src_label.add_theme_font_size_override("font_size", 13)
            src_label.add_theme_color_override("font_color", Color("ff9843"))
            hbox.add_child(src_label)

            var badge_txt := "[ AA ]"
            if clean_wpn.to_lower().contains("aaa") or clean_wpn.to_lower().contains("flak"):
                badge_txt = "[ FLAK ]"
            elif clean_wpn.to_lower().contains("sam"):
                badge_txt = "[ SAM ]"
            var wpn_badge := Label.new()
            wpn_badge.text = badge_txt
            wpn_badge.add_theme_font_size_override("font_size", 11)
            wpn_badge.add_theme_color_override("font_color", Color("ff6644"))
            hbox.add_child(wpn_badge)

            var victim_label := Label.new()
            victim_label.text = _get_pilot_name(victim_id)
            victim_label.add_theme_font_size_override("font_size", 13)
            victim_label.add_theme_color_override("font_color", Color("ff5555") if victim_id == local_id else Color("e8e8e8"))
            hbox.add_child(victim_label)
        else:
            var victim_label := Label.new()
            victim_label.text = _get_pilot_name(victim_id)
            victim_label.add_theme_font_size_override("font_size", 13)
            victim_label.add_theme_color_override("font_color", Color("ff5555") if victim_id == local_id else Color("e8e8e8"))
            hbox.add_child(victim_label)

            var wpn_badge := Label.new()
            wpn_badge.text = "[ CRASHED ]"
            wpn_badge.add_theme_font_size_override("font_size", 11)
            wpn_badge.add_theme_color_override("font_color", Color("ff9843"))
            hbox.add_child(wpn_badge)

    kill_feed_container.add_child(row)

    var tween: Tween = create_tween()
    tween.tween_interval(4.5)
    tween.tween_property(row, "modulate:a", 0.0, 1.0)
    tween.tween_callback(row.queue_free)

func _bleed_realism_tickets(victim_team: int, amount: int, reason: String = "") -> void:
    if not multiplayer.is_server() or not _is_realism_mode() or winner_id > 0:
        return
    if victim_team != 1 and victim_team != 2:
        return
    var prev_t: int = int(realism_tickets.get(victim_team, REALISM_TEAM_TICKETS))
    var next_t: int = maxi(0, prev_t - amount)
    realism_tickets[victim_team] = next_t
    if combat_hud:
        combat_hud.realism_tickets = realism_tickets.duplicate()
    if _is_net_peer():
        _rpc_sync_realism_tickets.rpc(int(realism_tickets.get(1, 0)), int(realism_tickets.get(2, 0)))
    if not reason.is_empty():
        _send_hud_toast(0, "%s TEAM: %s" % ["BLUE" if victim_team == 1 else "RED", reason])
    if next_t > 0 and next_t <= 3 and prev_t > 3:
        _send_hud_toast(0, "MATCH POINT — %s TEAM DOWN TO %d TICKETS!" % ["BLUE" if victim_team == 1 else "RED", next_t])
    if next_t <= 0:
        var win_t: int = 2 if victim_team == 1 else 1
        var data := get_scoreboard_data()
        winner_id = int(data.entries[0].id) if not data.entries.is_empty() else 1
        _send_hud_toast(0, "%s TEAM WINS — ENEMY OUT OF REINFORCEMENTS!" % ("BLUE" if win_t == 1 else "RED"))
        _broadcast_match_ended(winner_id, data.entries, win_t)

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_realism_tickets(t1: int, t2: int) -> void:
    realism_tickets = {1: t1, 2: t2}
    if combat_hud:
        combat_hud.realism_tickets = realism_tickets.duplicate()

@rpc("authority", "call_remote", "reliable")
func _rpc_sync_tdm_bonus_points(b1: int, b2: int) -> void:
    tdm_bonus_points = {1: b1, 2: b2}

func _trigger_team_radar_jam(victim_team: int, dur: float = 30.0) -> void:
    if not multiplayer.is_server():
        return
    var host_pid: int = _local_host_id()
    var loc_team: int = int(players.get(host_pid, visuals.get(host_pid, {})).get("team", 0))
    if local_id > 0 and loc_team == victim_team and combat_hud:
        combat_hud.radar_jammed_until = combat_hud.time_elapsed + dur
    if _is_net_peer():
        _rpc_team_radar_jam.rpc(victim_team, dur)

@rpc("authority", "call_remote", "reliable")
func _rpc_team_radar_jam(victim_team: int, dur: float) -> void:
    var host_pid: int = _local_host_id()
    var loc_team: int = int(visuals.get(host_pid, {}).get("team", 0))
    if local_id > 0 and loc_team == victim_team and combat_hud:
        combat_hud.radar_jammed_until = combat_hud.time_elapsed + dur

func _check_match_point_and_caps() -> void:
    if not multiplayer.is_server() or winner_id > 0 or session_phase != SessionPhase.IN_MATCH:
        return
    if active_game_mode == GameMode.URBAN_FFA:
        var data := get_scoreboard_data()
        if data.entries.is_empty():
            return
        var top: Dictionary = data.entries[0]
        var top_score: int = int(top.get("score", 0))
        if top_score >= FFA_SCORE_CAP:
            winner_id = int(top.id)
            _broadcast_match_ended(winner_id, data.entries, 0)
        elif not _match_point_announced and top_score >= FFA_SCORE_CAP - 300:
            _match_point_announced = true
            _send_hud_toast(0, "MATCH POINT — %s AT %d / %d PTS!" % [str(top.name).to_upper(), top_score, FFA_SCORE_CAP])
    elif active_game_mode == GameMode.URBAN_TDM:
        var data := get_scoreboard_data()
        var s1: int = int(data.get("team_1_score", 0))
        var s2: int = int(data.get("team_2_score", 0))
        if s1 >= TDM_POINT_CAP or s2 >= TDM_POINT_CAP:
            var wt: int = 1 if s1 >= s2 else 2
            winner_id = int(data.entries[0].id) if not data.entries.is_empty() else 1
            _broadcast_match_ended(winner_id, data.entries, wt)
        elif not _match_point_announced and maxi(s1, s2) >= TDM_POINT_CAP - 3:
            _match_point_announced = true
            var lead_t: String = "BLUE" if s1 >= s2 else "RED"
            _send_hud_toast(0, "MATCH POINT — %s SQUADRON AT %d / %d!" % [lead_t, maxi(s1, s2), TDM_POINT_CAP])

func _finish_match_by_kills() -> void:
    if winner_id > 0:
        return
    var data := get_scoreboard_data()
    if not data.entries.is_empty():
        winner_id = int(data.entries[0].id)
    else:
        winner_id = 1
    var win_team := 0
    if _is_realism_mode():
        win_team = 1 if int(realism_tickets.get(1, 0)) >= int(realism_tickets.get(2, 0)) else 2
    elif _is_tdm_mode():
        win_team = 1 if int(data.get("team_1_score", 0)) >= int(data.get("team_2_score", 0)) else 2
    _broadcast_match_ended(winner_id, data.entries, win_team)

func _broadcast_match_ended(win_id: int, entries: Array, win_team: int = 0) -> void:
    if _is_net_peer() and multiplayer.is_server():
        rpc_match_ended.rpc(win_id, entries, win_team)
    if not is_dedicated and local_id > 0:
        _handle_local_match_ended(win_id, entries, win_team)
    else:
        scoreboard_visible = true
        if scoreboard_panel:
            scoreboard_panel.show()
            _update_scoreboard_display()

func get_scoreboard_data() -> Dictionary:
    var entries: Array[Dictionary] = []
    var t1_score := 0
    var t2_score := 0
    
    var source_dict: Dictionary = players if not players.is_empty() else visuals
    for id in source_dict:
        var p: Dictionary = source_dict[id]
        var cs: Dictionary = combat_manager.get_state(id) if combat_manager else {}
        var kills: int = int(cs.get("kills", p.get("kills", p.get("kl", 0))))
        var assists: int = int(cs.get("assists", p.get("assists", p.get("ast", 0))))
        var deaths: int = int(cs.get("deaths", p.get("deaths", p.get("dt", 0))))
        var team: int = int(p.get("team", p.get("tm", 0)))
        var is_bot: bool = bool(p.get("is_bot", p.get("bot", false)))
        var ping_ms_sb: int = -1 if is_bot else (_get_peer_ping_ms(id) if multiplayer.is_server() else int(p.get("ping_ms", -1)))
        var name_str: String = "Bot %02d" % (id - BOT_ID_BASE) if is_bot else _get_pilot_name(id)
        if id == local_id:
            name_str += " (You)"
            
        if team == 1:
            t1_score += kills
        elif team == 2:
            t2_score += kills

        var score: int = kills * 100 + assists * 50 + int(p.get("ground_score", 0)) + int(cs.get("bounty_score", p.get("bounty_score", 0)))
        var kd: float = float(kills) if deaths == 0 else (float(kills) / float(deaths))
            
        var p_idx: int = clampi(int(p.get("type", p.get("t", 0))), 0, TYPES.size() - 1)
        var p_meta: Dictionary = ProgressionScript.AIRCRAFT_META.get(p_idx, {})
        entries.append({
            "id": id,
            "name": name_str,
            "type": str(p_meta.get("short", TYPES[p_idx].to_upper())),
            "team": team,
            "kills": kills,
            "assists": assists,
            "deaths": deaths,
            "kd": kd,
            "score": score,
            "lap": int(p.get("lap", p.get("lp", 0))),
            "gate": int(p.get("gate", p.get("g", 0))),
            "time": float(p.get("time", 0.0)),
            "is_bot": is_bot,
            "ping_ms": ping_ms_sb,
        })

    # Include WSO crew members in the live & post-match scoreboard
    var wso_src: Dictionary = combat_manager.wso_states if (combat_manager and not combat_manager.wso_states.is_empty()) else client_wso_states
    for wid_raw in wso_src:
        var wid: int = int(wid_raw)
        if wid <= 0 or source_dict.has(wid):
            continue
        var ws: Dictionary = wso_src[wid_raw]
        var wk: int = int(ws.get("kills", 0))
        var wa: int = int(ws.get("assists", 0))
        var wd: int = int(ws.get("deaths", 0))
        var wt: int = int(ws.get("team", 0))
        var wsc: int = wk * 100 + wa * 50 + int(ws.get("score", 0))
        var wnm: String = _get_pilot_name(wid)
        if wid == local_id:
            wnm += " (You)"
        if wt == 1:
            t1_score += wk
        elif wt == 2:
            t2_score += wk
        entries.append({
            "id": wid,
            "name": wnm,
            "type": "WSO",
            "team": wt,
            "kills": wk,
            "assists": wa,
            "deaths": wd,
            "kd": float(wk) if wd == 0 else (float(wk) / float(wd)),
            "score": wsc,
            "lap": 0,
            "gate": 0,
            "time": 0.0,
            "is_bot": false,
            "ping_ms": _get_peer_ping_ms(wid) if multiplayer.is_server() else -1,
        })

    if active_game_mode == GameMode.URBAN_TDM:
        t1_score += int(tdm_bonus_points.get(1, 0))
        t2_score += int(tdm_bonus_points.get(2, 0))
    elif active_game_mode == GameMode.REALISM_TDM:
        t1_score = int(realism_tickets.get(1, REALISM_TEAM_TICKETS))
        t2_score = int(realism_tickets.get(2, REALISM_TEAM_TICKETS))

    if active_game_mode == GameMode.GATE_RACE:
        entries.sort_custom(func(a, b):
            if a.lap != b.lap: return a.lap > b.lap
            if a.gate != b.gate: return a.gate > b.gate
            return a.time < b.time
        )
    elif active_game_mode == GameMode.URBAN_FFA or active_game_mode == GameMode.ATTACK_DEFEND:
        entries.sort_custom(func(a, b):
            if a.score != b.score: return a.score > b.score
            if a.kills != b.kills: return a.kills > b.kills
            return a.deaths < b.deaths
        )
    else:
        entries.sort_custom(func(a, b):
            if a.kills != b.kills: return a.kills > b.kills
            if a.score != b.score: return a.score > b.score
            return a.deaths < b.deaths
        )
        
    return {
        "mode": active_game_mode,
        "mode_name": GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)],
        "team_1_score": t1_score,
        "team_2_score": t2_score,
        "entries": entries,
        "time_remaining": maxf(0.0, _match_duration() - match_time),
        "winner_id": winner_id,
    }

func _update_scoreboard_display() -> void:
    if not scoreboard_label or not scoreboard_panel.visible:
        return
    var data := get_scoreboard_data()
    var time_left: float = float(data.get("time_remaining", 0.0))
    var mins: int = int(time_left) / 60
    var secs: int = int(time_left) % 60
    
    var header_status := ""
    if winner_id > 0:
        if _is_attack_defend_mode() and not attack_defend_result_reason.is_empty():
            header_status = "★ %s ★" % attack_defend_result_reason
        else:
            var win_name: String = _get_pilot_name(winner_id)
            header_status = "★ MATCH FINISHED — WINNER: %s ★" % win_name.to_upper()
    elif data.mode == GameMode.GATE_RACE:
        header_status = "GATE RACE TIME TRIAL"
    else:
        header_status = "TIME REMAINING: %02d:%02d" % [mins, secs]
        
    var text := "=============================== LEADERBOARD [%s] ===============================\n" % data.mode_name
    text += "                                    %s\n" % header_status
    if _is_attack_defend_mode(int(data.mode)):
        text += "-------------------------------------------------------------------------------------------------\n"
        text += "           ATTACKERS (TICKETS: %d/%d)       |       DEFENDERS (OBJECTIVES: %d/%d)\n" % [attacker_tickets, ATTACK_DEFEND_TICKETS, attack_defend_objectives_alive, attack_defend_objectives_total]
    elif _is_tdm_mode(int(data.mode)):
        text += "-------------------------------------------------------------------------------------------------\n"
        text += "                      BLUE TEAM: %d              |              RED TEAM: %d\n" % [data.team_1_score, data.team_2_score]
    text += "-------------------------------------------------------------------------------------------------\n"
    if data.mode == GameMode.GATE_RACE:
        text += "%-5s %-20s %-14s %-8s %-8s %-10s\n" % ["RANK", "PILOT", "AIRCRAFT", "LAP", "GATE", "TIME"]
        text += "-------------------------------------------------------------------------------------------------\n"
        var rank := 1
        for e in data.entries:
            text += "#%-4d %-20s %-14s %-8d %-8d %-10.1fs\n" % [rank, e.name, e.type, e.lap, e.gate, e.time]
            rank += 1
    else:
        text += "%-5s %-18s %-14s %-8s %-6s %-6s %-6s %-6s %-7s %-6s\n" % ["RANK", "PILOT", "AIRCRAFT", "TEAM", "KILLS", "ASST", "DEATH", "K/D", "SCORE", "PING"]
        text += "-------------------------------------------------------------------------------------------------\n"
        var rank := 1
        for e in data.entries:
            var team_str := "TEAM %d" % e.team if e.team > 0 else "SOLO"
            var kd_str := "%.1f" % float(e.kd)
            var pg_val: int = int(e.get("ping_ms", -1))
            var pg_str := "%dms" % pg_val if pg_val >= 0 else "--"
            text += "#%-4d %-18s %-14s %-8s %-6d %-6d %-6d %-6s %-7d %-6s\n" % [rank, e.name, e.type, team_str, e.kills, e.assists, e.deaths, kd_str, e.score, pg_str]
            rank += 1
    scoreboard_label.text = text

func _make_plane_visual(id: int, choice: int) -> Node3D:
    var arche_idx: int = clampi(choice, 0, TYPES.size() - 1)
    var mcfg: Dictionary = PLANE_MODELS.get(arche_idx, PLANE_MODELS[0])
    var root := Node3D.new()
    root.name = "Plane_%d" % id
    add_child(root)
    root.position = _spawn_position()
    if id == local_id:
        camera.position = _spawn_position() + Vector3(0, 12.6, 22.4)
        camera.look_at(_spawn_position() + Vector3(0, 1.4, -15.4), Vector3.UP)
    var skin_slug: String = progression.get_equipped_skin(arche_idx) if (progression != null and (id == local_id or id == -1)) else "default"
    var path: String = ProgressionScript.get_skin_glb_path(arche_idx, skin_slug)
    if not ResourceLoader.exists(path):
        path = str(mcfg.get("path", "res://planes/f16.glb"))
        skin_slug = "default"
    var pose_driver: RefCounted = null
    var model_root: Node3D = null
    if ResourceLoader.exists(path):
        var packed: PackedScene = load(path)
        if packed:
            var model := packed.instantiate() as Node3D
            model_root = model
            var sc: float = float(mcfg.get("scale", 0.35))
            model.scale = Vector3(sc, sc, sc)
            model.rotation_degrees.y = float(mcfg.get("rot_y_deg", 90.0))
            root.add_child(model)
            if skin_slug == "void-bloom":
                VoidBloom.apply_to(model, float(id) * 1.37)
            elif skin_slug != "default":
                var detail_path := ProgressionScript.get_skin_detail_path(skin_slug)
                if ResourceLoader.exists(detail_path):
                    PaintFinish.apply_to(model, skin_slug, load(detail_path) as Texture2D)
            CombatPropsBuilder.polish_aircraft_model(model, arche_idx, skin_slug)
            var p := AirframePose.new()
            if p.bind(model):
                pose_driver = p
    else:
        var shape := MeshInstance3D.new()
        var body := CylinderMesh.new()
        body.top_radius = 0.175
        body.bottom_radius = 0.595
        body.height = 4.9
        shape.mesh = body
        shape.rotation_degrees.x = 90
        shape.material_override = _material(Color("df782e"), 0.4)
        root.add_child(shape)
    if id >= 0:
        var wx: float = float(mcfg.get("wing_x", 2.0))
        var wz: float = float(mcfg.get("wing_z", 0.7))
        var ez: float = float(mcfg.get("exhaust_z", 2.6))
        visuals[id] = {
            "node": root,
            "model_root": model_root,
            "target_position": _spawn_position(),
            "target_basis": Basis.IDENTITY,
            "type": arche_idx,
            "trail_offsets": [Vector3(-wx, -0.02, wz), Vector3(wx, -0.02, wz), Vector3(0.0, -0.02, ez)],
        }
        if pose_driver != null:
            visuals[id]["airframe_pose"] = pose_driver
        var gear_node := LandingGearScript.create_for_plane(arche_idx)
        root.add_child(gear_node)
        visuals[id]["gear"] = gear_node
        var wing_col := Color(0.88, 0.95, 1.0, 0.62)
        var trail_l := RibbonTrail3D.new(wing_col, 0.16, 44)
        var trail_r := RibbonTrail3D.new(wing_col, 0.16, 44)
        var trail_ex := RibbonTrail3D.new(Color(0.96, 0.90, 0.82, 0.40), 0.22, 34)
        var wake_ribbon := WaterWakeRibbon3D.new()
        add_child(trail_l)
        add_child(trail_r)
        add_child(trail_ex)
        add_child(wake_ribbon)
        root.tree_exiting.connect(trail_l.queue_free)
        root.tree_exiting.connect(trail_r.queue_free)
        root.tree_exiting.connect(trail_ex.queue_free)
        # 3D Animated Spawn Shield Bubble (Fresnel + scrolling hex-grid rim shader)
        var shield_pack: Dictionary = CombatPropsBuilder.build_spawn_shield(root)
        visuals[id]["spawn_shield_mesh"] = shield_pack.mesh
        visuals[id]["spawn_shield_mat"] = shield_pack.mat

        # 3D Rotating Sculpted Metallic Gold Ace Halo Crown
        visuals[id]["ace_crown_node"] = CombatPropsBuilder.build_ace_crown(root)

        # 3D Realism Canopy Sun Glint (periodic solar reflection flash at 700-2400m)
        var glint_mi := MeshInstance3D.new()
        glint_mi.name = "SunGlintMesh"
        var gq := QuadMesh.new()
        gq.size = Vector2(5.2, 5.2)
        glint_mi.mesh = gq
        glint_mi.position = Vector3(0.0, 1.35, -0.4)
        var glint_mat := StandardMaterial3D.new()
        glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        glint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
        glint_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
        glint_mat.no_depth_test = false
        glint_mat.albedo_color = Color(1.0, 0.96, 0.78, 0.0)
        glint_mat.emission_enabled = true
        glint_mat.emission = Color(1.0, 0.95, 0.72)
        glint_mat.emission_energy_multiplier = 3.2
        glint_mi.material_override = glint_mat
        glint_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        glint_mi.visible = false
        root.add_child(glint_mi)
        visuals[id]["sun_glint_mesh"] = glint_mi
        visuals[id]["sun_glint_mat"] = glint_mat
        visuals[id]["_smoke_accum"] = 0.0

        # 3D Transonic Prandtl-Glauert Shockwave Collar (soft wispy Fresnel shader, never a flat white disc!)
        var mach_mi := MeshInstance3D.new()
        mach_mi.name = "MachConeMesh"
        var mc := CylinderMesh.new()
        mc.top_radius = 0.52
        mc.bottom_radius = 2.65
        mc.height = 1.95
        mc.radial_segments = 28
        mc.rings = 4
        mc.cap_top = false
        mc.cap_bottom = false
        mach_mi.mesh = mc
        mach_mi.rotation_degrees.x = -90.0
        mach_mi.position = Vector3(0.0, 0.04, 0.30)
        var mach_mat: Material
        if ResourceLoader.exists("res://shaders/mach_vapor_cone.gdshader"):
            var msm := ShaderMaterial.new()
            msm.shader = load("res://shaders/mach_vapor_cone.gdshader")
            msm.set_shader_parameter("intensity", 0.0)
            mach_mat = msm
        else:
            var fb_m := StandardMaterial3D.new()
            fb_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            fb_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            fb_m.cull_mode = BaseMaterial3D.CULL_DISABLED
            fb_m.albedo_color = Color(0.92, 0.96, 1.0, 0.0)
            mach_mat = fb_m
        mach_mi.material_override = mach_mat
        mach_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        mach_mi.visible = false
        root.add_child(mach_mi)
        visuals[id]["mach_cone_mesh"] = mach_mi
        visuals[id]["mach_cone_mat"] = mach_mat

        # Subtle, airy 3D Wing-Root High-G Vapor Sheets (wispy soft-faded condensation shader, never opaque cylinders!)
        var vap_root := Node3D.new()
        vap_root.name = "WingVaporRoot"
        vap_root.visible = false
        var vap_mat: Material
        if ResourceLoader.exists("res://shaders/mach_vapor_cone.gdshader"):
            var vsm := ShaderMaterial.new()
            vsm.shader = load("res://shaders/mach_vapor_cone.gdshader")
            vsm.set_shader_parameter("intensity", 0.0)
            vap_mat = vsm
        else:
            var fb_v := StandardMaterial3D.new()
            fb_v.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            fb_v.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            fb_v.cull_mode = BaseMaterial3D.CULL_DISABLED
            fb_v.albedo_color = Color(0.94, 0.97, 1.0, 0.0)
            vap_mat = fb_v
        for side_s in [-1.0, 1.0]:
            var vm := MeshInstance3D.new()
            var vc := CylinderMesh.new()
            vc.top_radius = 0.10
            vc.bottom_radius = 1.05
            vc.height = 3.1
            vc.radial_segments = 18
            vc.rings = 4
            vc.cap_top = false
            vc.cap_bottom = false
            vm.mesh = vc
            vm.rotation_degrees = Vector3(-90.0, side_s * 16.0, 0.0)
            vm.scale = Vector3(1.10, 1.0, 0.32)
            vm.position = Vector3(side_s * (wx * 0.55), 0.24, wz * 0.45)
            vm.material_override = vap_mat
            vm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            vap_root.add_child(vm)
        root.add_child(vap_root)
        visuals[id]["wing_vapor_node"] = vap_root
        visuals[id]["wing_vapor_mat"] = vap_mat
        root.tree_exiting.connect(wake_ribbon.queue_free)
        visuals[id]["trails"] = [trail_l, trail_r, trail_ex]
        visuals[id]["water_wake"] = wake_ribbon
        # AAA Mach-diamond glowing afterburner plumes (visible to all players on host & clients)
        var ab_list: Array = []
        var is_twin_ab: bool = arche_idx in [1, 3, 4]
        var ab_offsets: Array = [Vector3(-0.30, -0.26, ez - 0.05), Vector3(0.30, -0.26, ez - 0.05)] if is_twin_ab else [Vector3(0.0, -0.24, ez - 0.05)]
        var ab_outer_col := Color(0.62, 0.32, 1.0) if arche_idx in [2, 3] else Color(1.0, 0.45, 0.12)
        var ab_core_col := Color(0.88, 0.96, 1.0) if arche_idx in [2, 3] else Color(1.0, 0.96, 0.82)
        var ab_mat: Material
        if ResourceLoader.exists("res://shaders/afterburner_plume.gdshader"):
            var ab_sm := ShaderMaterial.new()
            ab_sm.shader = load("res://shaders/afterburner_plume.gdshader")
            ab_sm.set_shader_parameter("core_color", ab_core_col)
            ab_sm.set_shader_parameter("outer_color", ab_outer_col)
            ab_sm.set_shader_parameter("power", 0.9)
            ab_mat = ab_sm
            visuals[id]["afterburner_mat"] = ab_sm
        else:
            var fb_ab := StandardMaterial3D.new()
            fb_ab.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            fb_ab.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            fb_ab.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
            fb_ab.cull_mode = BaseMaterial3D.CULL_DISABLED
            fb_ab.albedo_color = Color(ab_outer_col.r, ab_outer_col.g, ab_outer_col.b, 0.78)
            ab_mat = fb_ab
        for ab_off in ab_offsets:
            var ab_pivot := Node3D.new()
            ab_pivot.position = ab_off
            root.add_child(ab_pivot)
            var outer_cone := MeshInstance3D.new()
            var oc_mesh := CylinderMesh.new()
            oc_mesh.top_radius = 0.28; oc_mesh.bottom_radius = 0.02; oc_mesh.height = 2.35; oc_mesh.radial_segments = 14
            oc_mesh.cap_top = false; oc_mesh.cap_bottom = false
            outer_cone.mesh = oc_mesh
            outer_cone.material_override = ab_mat
            outer_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            outer_cone.rotation_degrees.x = -90.0
            outer_cone.position = Vector3(0.0, 0.0, 1.15)
            ab_pivot.add_child(outer_cone)
            var inner_cone := MeshInstance3D.new()
            var ic_mesh := CylinderMesh.new()
            ic_mesh.top_radius = 0.14; ic_mesh.bottom_radius = 0.01; ic_mesh.height = 1.40; ic_mesh.radial_segments = 10
            ic_mesh.cap_top = false; ic_mesh.cap_bottom = false
            inner_cone.mesh = ic_mesh
            inner_cone.material_override = ab_mat
            inner_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            inner_cone.rotation_degrees.x = -90.0
            inner_cone.position = Vector3(0.0, 0.0, 0.68)
            ab_pivot.add_child(inner_cone)
            ab_list.append(ab_pivot)
        visuals[id]["afterburners"] = ab_list
        if id == local_id:
            if not is_dedicated and not flight_audio:
                flight_audio = FlightAudio.create(self)
            root.visible = not first_person
            var cockpit := Cockpit.new(arche_idx)
            if storm_weather and DisplayServer.get_name() != "headless":
                cockpit.add_windshield_drops()
            add_child(cockpit)
            cockpit.global_transform = root.global_transform
            cockpit.visible = first_person
            cockpit.set_viewports_active(first_person)
            root.tree_exiting.connect(cockpit.queue_free)
            visuals[id]["cockpit"] = cockpit
    return root

func _make_hitbox_debug() -> Node3D:
    var debug := Node3D.new()
    debug.name = "HitboxDebug"
    var span := HITBOX_TAIL.distance_to(HITBOX_NOSE)
    var mid := (HITBOX_TAIL + HITBOX_NOSE) * 0.5
    var shell := MeshInstance3D.new()
    var cap := CapsuleMesh.new()
    cap.radius = HITBOX_RADIUS
    cap.height = span
    shell.mesh = cap
    shell.position = mid
    shell.rotation_degrees.x = 90.0
    var shell_mat := StandardMaterial3D.new()
    shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    shell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    shell_mat.albedo_color = Color(0.1, 0.95, 0.65, 0.26)
    shell_mat.emission_enabled = true
    shell_mat.emission = Color(0.1, 0.95, 0.65)
    shell_mat.emission_energy_multiplier = 0.45
    shell.material_override = shell_mat
    debug.add_child(shell)
    var wire := ImmediateMesh.new()
    var wire_mat := StandardMaterial3D.new()
    wire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    wire_mat.albedo_color = Color(0.2, 1.0, 0.72)
    wire.surface_begin(Mesh.PRIMITIVE_LINES, wire_mat)
    for z in [HITBOX_NOSE.z, -1.0, 0.0, 1.0, HITBOX_TAIL.z]:
        for i in 24:
            var a0 := float(i) * TAU / 24.0
            var a1 := float(i + 1) * TAU / 24.0
            wire.surface_add_vertex(Vector3(cos(a0) * HITBOX_RADIUS, mid.y + sin(a0) * HITBOX_RADIUS, z))
            wire.surface_add_vertex(Vector3(cos(a1) * HITBOX_RADIUS, mid.y + sin(a1) * HITBOX_RADIUS, z))
    for i in 8:
        var a := float(i) * TAU / 8.0
        var offset := Vector3(cos(a) * HITBOX_RADIUS, mid.y + sin(a) * HITBOX_RADIUS, 0.0)
        wire.surface_add_vertex(Vector3(offset.x, offset.y, HITBOX_NOSE.z))
        wire.surface_add_vertex(Vector3(offset.x, offset.y, HITBOX_TAIL.z))
    wire.surface_add_vertex(HITBOX_TAIL)
    wire.surface_add_vertex(HITBOX_NOSE)
    wire.surface_add_vertex(Vector3(0.0, 1.5, 0.0))
    wire.surface_add_vertex(HITBOX_BELLY)
    wire.surface_end()
    var wire_inst := MeshInstance3D.new()
    wire_inst.mesh = wire
    debug.add_child(wire_inst)
    return debug

func _set_controls(id: int, pitch: float, bank: float, yaw: float, throttle: float, analog: bool, brake: bool, boosting: bool, is_raw_stick: bool = false, fire_primary: bool = false, aim_dir: Vector3 = Vector3.ZERO) -> void:
    if not players.has(id) or not is_finite(pitch) or not is_finite(bank) or not is_finite(yaw) or not is_finite(throttle):
        return
    var state: Dictionary = players[id]
    if state.get("destroyed", false):
        return
    state.controls = Vector3(clampf(pitch, -1, 1), clampf(bank, -1, 1), clampf(yaw, -1, 1))
    state.throttle_target = clampf(throttle, 0.0, 1.0)
    state.analog_throttle = analog
    state.brake = brake
    state.boosting = boosting
    state.is_raw_stick = is_raw_stick
    state.fire_primary = fire_primary
    if aim_dir.is_finite() and aim_dir.length_squared() > 0.25:
        state["client_aim_dir"] = aim_dir.normalized()
    state.input_age = 0.0

@rpc("any_peer", "call_remote", "unreliable")
func send_controls(pitch: float, bank: float, yaw: float, throttle: float, analog: bool, brake: bool, boosting: bool, is_raw_stick: bool = false, fire_primary: bool = false, aim_dir: Vector3 = Vector3.ZERO) -> void:
    if multiplayer.is_server():
        _set_controls(multiplayer.get_remote_sender_id(), pitch, bank, yaw, throttle, analog, brake, boosting, is_raw_stick, fire_primary, aim_dir)

@rpc("any_peer", "call_remote", "reliable")
func request_fire_secondary() -> void:
    if multiplayer.is_server():
        _server_fire_secondary(multiplayer.get_remote_sender_id())

@rpc("any_peer", "call_remote", "reliable")
func request_deploy_flares() -> void:
    if multiplayer.is_server():
        _server_deploy_flares(multiplayer.get_remote_sender_id())

# ==============================================================================
# WSO / CO-PILOT RUNTIME, GIMBAL, FLARES, DETACH & PILOT-DISCONNECT TAKEOVER
# ==============================================================================

func _is_local_wso() -> bool:
    return local_wso_of > 0 and visuals.has(local_wso_of)

func _local_host_id() -> int:
    return local_wso_of if local_wso_of > 0 else local_id

func _ensure_wso_visuals() -> void:
    if not is_instance_valid(_wso_laser_beam):
        _wso_laser_mat = StandardMaterial3D.new()
        _wso_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        _wso_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _wso_laser_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
        _wso_laser_mat.no_depth_test = false
        _wso_laser_mat.albedo_color = Color(0.85, 1.0, 0.90, 0.85)
        _wso_laser_mat.emission_enabled = true
        _wso_laser_mat.emission = Color(0.75, 1.0, 0.85)
        _wso_laser_mat.emission_energy_multiplier = 3.2
        var cyl := CylinderMesh.new()
        cyl.top_radius = 0.08
        cyl.bottom_radius = 0.14
        cyl.height = 1.0
        cyl.radial_segments = 6
        _wso_laser_beam = MeshInstance3D.new()
        _wso_laser_beam.name = "WsoLaserBeam"
        _wso_laser_beam.mesh = cyl
        _wso_laser_beam.material_override = _wso_laser_mat
        _wso_laser_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        _wso_laser_beam.visible = false
        add_child(_wso_laser_beam)
        var sph := SphereMesh.new()
        sph.radius = 1.8
        sph.height = 3.6
        sph.radial_segments = 10
        sph.rings = 6
        _wso_laser_spot = MeshInstance3D.new()
        _wso_laser_spot.name = "WsoLaserSpot"
        _wso_laser_spot.mesh = sph
        _wso_laser_spot.material_override = _wso_laser_mat
        _wso_laser_spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        _wso_laser_spot.visible = false
        add_child(_wso_laser_spot)
    if not is_instance_valid(wso_cockpit_node):
        wso_cockpit_node = WSOCockpitScript.new()
        wso_cockpit_node.name = "LocalWSOCockpit"
        wso_cockpit_node.visible = false
        add_child(wso_cockpit_node)
    if not is_instance_valid(tgp_flir_overlay):
        var flir_layer := CanvasLayer.new()
        flir_layer.name = "TgpFlirLayer"
        flir_layer.layer = 5
        add_child(flir_layer)
        tgp_flir_overlay = ColorRect.new()
        tgp_flir_overlay.name = "TgpFlirOverlay"
        tgp_flir_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
        tgp_flir_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
        tgp_flir_overlay.visible = false
        var sh := load("res://shaders/tgp_flir.gdshader")
        if sh:
            _tgp_flir_mat = ShaderMaterial.new()
            _tgp_flir_mat.shader = sh
            tgp_flir_overlay.material = _tgp_flir_mat
        flir_layer.add_child(tgp_flir_overlay)

func _wso_belly_world_aim(plane: Node3D) -> Dictionary:
    var origin: Vector3 = plane.global_position + plane.global_basis * Vector3(0.0, -1.65, 0.45)
    # Horizon-stabilized world-space gimbal (ATFLIR / Sniper pod): stays level regardless of pilot roll/pitch
    var g_basis: Basis = Basis(Vector3.UP, wso_gimbal_yaw) * Basis(Vector3.RIGHT, clampf(wso_gimbal_pitch, deg_to_rad(-85.0), deg_to_rad(25.0)))
    var aim_dir: Vector3 = (-g_basis.z).normalized()
    # Find nearest hostile aircraft within 6.5 deg of gimbal boresight
    var best_tid: int = 0
    var best_ang: float = deg_to_rad(6.5)
    var best_pos: Vector3 = origin + aim_dir * 850.0
    var host_id: int = _local_host_id()
    var my_team: int = int(visuals.get(host_id, {}).get("team", 0))
    for vid in visuals:
        if vid == host_id or vid == local_id:
            continue
        var v: Dictionary = visuals[vid]
        if v.get("destroyed", false):
            continue
        var v_team: int = int(v.get("team", 0))
        if my_team > 0 and v_team == my_team:
            continue
        if not is_instance_valid(v.get("node")):
            continue
        var vpos: Vector3 = v.node.global_position
        var to_v: Vector3 = vpos - origin
        var d: float = to_v.length()
        if d < 12.0 or d > 2800.0:
            continue
        var ang: float = acos(clampf(aim_dir.dot(to_v / d), -1.0, 1.0))
        if ang < best_ang:
            best_ang = ang
            best_tid = int(vid)
            best_pos = vpos
    if best_tid == 0:
        var space := get_world_3d().direct_space_state
        if space:
            var q := PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * 3200.0)
            q.collision_mask = 1
            var hit := space.intersect_ray(q)
            if not hit.is_empty():
                best_pos = hit.position
    return {
        "origin": origin,
        "basis": g_basis,
        "dir": aim_dir,
        "target_id": best_tid,
        "point": best_pos,
    }

func _get_local_wso_hud_data() -> Dictionary:
    if not _is_local_wso():
        return {}
    var ws: Dictionary = combat_manager.wso_states.get(local_id, {}) if (multiplayer.is_server() and combat_manager) else client_wso_states.get(local_id, {})
    var pv: Dictionary = visuals.get(local_wso_of, {})
    var p_node: Node3D = pv.get("node")
    var des_tid: int = int(ws.get("designate_target_id", wso_designate_target_id))
    var des_name: String = ""
    if des_tid > 0 and visuals.has(des_tid):
        des_name = str(visuals[des_tid].get("pilot_name", "TARGET %d" % des_tid))
    var contacts: Array = []
    if is_instance_valid(p_node):
        var inv_b: Basis = p_node.global_basis.inverse()
        for vid in visuals:
            if vid == local_wso_of or visuals[vid].get("destroyed", false) or not is_instance_valid(visuals[vid].get("node")):
                continue
            var rel_w: Vector3 = visuals[vid].node.global_position - p_node.global_position
            var rel_l: Vector3 = inv_b * rel_w
            var p2 := Vector2(clampf(rel_l.x / 1800.0, -1.0, 1.0), clampf(rel_l.z / 1800.0, -1.0, 1.0))
            if p2.length() > 1.0:
                p2 = p2.normalized()
            contacts.append({"pos": p2, "designated": int(vid) == des_tid})
    var fwd: Vector3 = -p_node.global_basis.z if is_instance_valid(p_node) else Vector3.FORWARD
    var hdg: float = fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
    var euler: Vector3 = p_node.global_basis.get_euler() if is_instance_valid(p_node) else Vector3.ZERO
    return {
        "pilot_id": local_wso_of,
        "pilot_name": str(pv.get("pilot_name", "PILOT")),
        "pilot_hp": float(pv.get("hp", 100.0)),
        "pilot_max_hp": float(pv.get("max_hp", 100.0)),
        "pilot_flares": int(pv.get("fl_ch", 4)),
        "speed_kmh": float(pv.get("speed", 0.0)) * 3.6,
        "altitude_m": p_node.global_position.y if is_instance_valid(p_node) else 0.0,
        "heading_deg": hdg,
        "pitch_deg": rad_to_deg(euler.x),
        "roll_deg": rad_to_deg(euler.z),
        "gimbal_yaw": wso_gimbal_yaw,
        "gimbal_pitch": wso_gimbal_pitch,
        "tgp_zoom": [1.0, 3.0, 8.0][clampi(wso_tgp_zoom_idx, 0, 2)],
        "flir_mode": wso_flir_mode,
        "selected_weapon": wso_selected_weapon,
        "agm_ammo": int(ws.get("agm_ammo", 2)),
        "a2a_ammo": int(ws.get("a2a_ammo", 2)),
        "wso_flares": int(ws.get("flares", 4)),
        "wso_max_flares": int(ws.get("max_flares", 4)),
        "wso_flare_cd": float(ws.get("flare_cooldown", 0.0)),
        "flares_decoyed": int(ws.get("flares_decoyed", 0)),
        "designate_active": wso_designate_active,
        "designate_target_id": des_tid,
        "designate_target_name": des_name,
        "designate_point": wso_designate_point,
        "kills": int(ws.get("kills", 0)),
        "assists": int(ws.get("assists", 0)),
        "missile_incoming": combat_hud != null and not combat_hud.missile_threats.is_empty(),
        "locked_by_enemy": _cached_rwr_locked,
        "can_detach": _can_local_wso_detach(),
        "predator_active": _local_active_predator_id() > 0,
        "predator_info": _find_active_predator_proj(),
        "contacts": contacts,
    }

func _get_wso_spotted_ids_for_local() -> Dictionary:
    # Share WSO-spotted/designated targets with the Pilot and teammates in Realism mode
    var out: Dictionary = {}
    var host_id: int = _local_host_id()
    var my_team: int = int(visuals.get(host_id, {}).get("team", 0))
    var src: Dictionary = combat_manager.wso_states if (multiplayer.is_server() and combat_manager) else client_wso_states
    for wid in src:
        var ws: Dictionary = src[wid]
        var w_pilot: int = int(ws.get("pilot_id", 0))
        var w_team: int = int(visuals.get(w_pilot, {}).get("team", ws.get("team", 0)))
        var is_crew_or_ally: bool = (w_pilot == host_id) or (my_team > 0 and w_team == my_team)
        if not is_crew_or_ally:
            continue
        var des_tid: int = int(ws.get("designate_target_id", 0))
        if des_tid > 0 and bool(ws.get("designate_active", false)):
            out[des_tid] = CombatHUD.REALISM_SPOT_DURATION
        var rec: Dictionary = ws.get("recent_designated", {})
        for rtid in rec:
            if float(rec[rtid]) > 0.0:
                out[int(rtid)] = maxf(float(out.get(int(rtid), 0.0)), float(rec[rtid]))
    return out

func _get_pilot_wso_badge() -> Dictionary:
    if _is_local_wso() or local_id <= 0:
        return {}
    var my_wso_id: int = 0
    for wid in wso_crews:
        if int(wso_crews[wid]) == local_id:
            my_wso_id = int(wid)
            break
    if my_wso_id <= 0:
        return {}
    var ws: Dictionary = combat_manager.wso_states.get(my_wso_id, {}) if (multiplayer.is_server() and combat_manager) else client_wso_states.get(my_wso_id, {})
    var wname: String = str(lobby_peers.get(my_wso_id, {}).get("name", "Player %d" % my_wso_id))
    return {
        "wso_id": my_wso_id,
        "wso_name": wname,
        "wso_flares": int(ws.get("flares", 4)),
        "designate_active": bool(ws.get("designate_active", false)),
        "designate_target_id": int(ws.get("designate_target_id", 0)),
    }

func _start_solo_wso_match() -> void:
    # Launch Solo WSO mode using the player's chosen map, aircraft, game mode, and AI bot settings
    _launch_mode = "solo_wso"
    is_multiplayer_session = false
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    _ensure_terrain_collision()
    _clear_match_entities()
    winner_id = 0
    match_time = 0.0
    race_time = 0.0
    _match_ended_handled = false
    if mode_select:
        active_game_mode = mode_select.get_selected_id()
    _update_race_gates_visibility()
    session_phase = SessionPhase.IN_MATCH
    course_received = true
    local_id = 1
    peer_usernames[1] = _effective_local_username()
    _solo_wso_mode = true
    _dismiss_title()
    if mp_lobby_ui:
        mp_lobby_ui.hide()
    if post_match_screen:
        post_match_screen.hide()
    var ai_pilot_count: int = maxi(1, bot_count + 1)
    var chosen_plane: int = clampi(model_choice, 0, TYPES.size() - 1)
    _setup_bots(ai_pilot_count, active_game_mode, chosen_plane)
    _init_attack_defend_objectives()
    # Seat local player as WSO in the first AI Bot's jet (flying the player's chosen aircraft)
    var ai_pilot_id: int = BOT_ID_BASE + 1
    if players.has(ai_pilot_id):
        var wso_team: int = 1 if _is_tdm_mode() else 0
        players[ai_pilot_id]["team"] = wso_team
        if combat_manager and combat_manager.combat_states.has(ai_pilot_id):
            combat_manager.combat_states[ai_pilot_id]["team"] = wso_team
        wso_crews[local_id] = ai_pilot_id
        local_wso_of = ai_pilot_id
        wso_tgp_view = false
        if combat_manager:
            combat_manager.register_wso(local_id, ai_pilot_id, wso_team)
    for pid in players:
        if not visuals.has(pid):
            _make_plane_visual(pid, int(players[pid].get("type", chosen_plane)))
    _begin_local_match_tracking(chosen_plane)
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    previous_mouse_mode = Input.MOUSE_MODE_CAPTURED
    _show_hud_toast("SOLO WSO ACTIVE (%s)  ·  [V] BELLY TGP  [T] FLIR  [X] WSO FLARES  [B] FLY SOLO" % TYPES[chosen_plane])

func _server_apply_wso_input(wso_id: int, g_yaw: float, g_pitch: float, wpn_slot: int, fire_edge: bool, flare_edge: bool, des_active: bool, des_tid: int, des_pt: Vector3) -> void:
    if not multiplayer.is_server() or not wso_crews.has(wso_id) or not combat_manager:
        return
    var pilot_id: int = int(wso_crews[wso_id])
    if not players.has(pilot_id):
        return
    var p_state: Dictionary = players[pilot_id]
    if p_state.get("destroyed", false) or not is_instance_valid(p_state.get("node")):
        return
    var p_node: Node3D = p_state.node
    if combat_manager.wso_states.has(wso_id):
        combat_manager.wso_states[wso_id]["selected_weapon"] = clampi(wpn_slot, 0, 2)
    combat_manager.update_wso_designation(wso_id, des_active, des_tid, des_pt)
    if flare_edge:
        var fres: Dictionary = combat_manager.deploy_wso_flares(wso_id, pilot_id, p_node.global_position, p_node.global_basis, p_state.velocity)
        if bool(fres.get("deployed", false)):
            _play_combat_sfx(p_node.global_position, "flare")
            _broadcast_rpc(_play_combat_sfx_rpc, [p_node.global_position, "flare"])
            var dec_n: int = int(fres.get("decoyed_count", 0))
            if dec_n > 0 and wso_id == local_id:
                _show_hud_toast("WSO FLARES DECOYED %d MISSILE%s (+%d)" % [dec_n, "" if dec_n == 1 else "S", dec_n * 50])
    if fire_edge:
        var origin: Vector3 = p_node.global_position + p_node.global_basis * Vector3(0.0, -1.65, 0.45)
        var g_basis: Basis = Basis(Vector3.UP, g_yaw) * Basis(Vector3.RIGHT, clampf(g_pitch, deg_to_rad(-85.0), deg_to_rad(25.0)))
        var aim_dir: Vector3 = (-g_basis.z).normalized()
        var launched: Dictionary = combat_manager.fire_wso_weapon(wso_id, pilot_id, origin, aim_dir, p_state.velocity, players)
        if not launched.is_empty():
            _play_combat_sfx(origin, "missile")
            _broadcast_rpc(_play_combat_sfx_rpc, [origin, "missile"])

@rpc("any_peer", "call_remote", "reliable")
func rpc_wso_controls(g_yaw: float, g_pitch: float, wpn_slot: int, fire_edge: bool, flare_edge: bool, des_active: bool, des_tid: int, des_pt: Vector3) -> void:
    if not multiplayer.is_server():
        return
    if not is_finite(g_yaw) or not is_finite(g_pitch):
        return
    _server_apply_wso_input(multiplayer.get_remote_sender_id(), g_yaw, g_pitch, wpn_slot, fire_edge, flare_edge, des_active, des_tid, des_pt)

func _local_active_predator_id() -> int:
    if not _is_local_wso():
        return 0
    var ws: Dictionary = combat_manager.wso_states.get(local_id, {}) if (multiplayer.is_server() and combat_manager) else client_wso_states.get(local_id, {})
    return int(ws.get("active_predator_id", 0))

func _find_active_predator_proj() -> Dictionary:
    var pid_m: int = _local_active_predator_id()
    if pid_m <= 0:
        return {}
    var src: Array = combat_manager.active_projectiles if (multiplayer.is_server() and combat_manager) else client_projectiles
    for pr in src:
        if int(pr.get("id", 0)) == pid_m:
            return pr
    return {}

func _request_wso_predator_release() -> void:
    if multiplayer.is_server() and combat_manager:
        combat_manager.release_wso_predator(local_id)
        _sync_wso_state_to_clients()
    elif _is_net_peer():
        rpc_wso_predator_release.rpc_id(1)

@rpc("any_peer", "call_remote", "unreliable")
func rpc_wso_predator_steer(pitch_in: float, yaw_in: float, boost_in: bool) -> void:
    if multiplayer.is_server() and combat_manager and is_finite(pitch_in) and is_finite(yaw_in):
        combat_manager.steer_wso_predator(multiplayer.get_remote_sender_id(), pitch_in, yaw_in, boost_in)

@rpc("any_peer", "call_remote", "reliable")
func rpc_wso_predator_release() -> void:
    if multiplayer.is_server() and combat_manager:
        combat_manager.release_wso_predator(multiplayer.get_remote_sender_id())
        _sync_wso_state_to_clients()

func _set_subtree_material_overlay(node: Node, mat: Material) -> void:
    if node is MeshInstance3D:
        (node as MeshInstance3D).material_overlay = mat
    for ch in node.get_children():
        _set_subtree_material_overlay(ch, mat)

var _flir_last_refresh_ms: int = 0

func _update_flir_thermal_highlights(active: bool) -> void:
    if active and _flir_hot_mat == null:
        _flir_hot_mat = StandardMaterial3D.new()
        _flir_hot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        _flir_hot_mat.albedo_color = Color(2.5, 2.5, 2.5, 1.0)
        _flir_hot_mat.emission_enabled = true
        _flir_hot_mat.emission = Color(2.5, 2.5, 2.5)
        _flir_hot_mat.emission_energy_multiplier = 2.0
    if not active and not _flir_glow_active:
        return
    var now_ms := Time.get_ticks_msec()
    if active == _flir_glow_active and (now_ms - _flir_last_refresh_ms) < 250:
        return
    _flir_last_refresh_ms = now_ms
    _flir_glow_active = active
    var host_id: int = _local_host_id()
    var my_team: int = int(visuals.get(host_id, {}).get("team", 0))
    for vid in visuals:
        var v: Dictionary = visuals[vid]
        var n: Node3D = v.get("node")
        if not is_instance_valid(n):
            continue
        var is_ally: bool = (vid == host_id or vid == local_id) or (my_team > 0 and int(v.get("team", 0)) == my_team)
        var want_hot: bool = active and not is_ally and not bool(v.get("destroyed", false))
        _set_subtree_material_overlay(n, _flir_hot_mat if want_hot else null)
    # Also make defendable ground objectives glow hot in FLIR!
    for tid in attack_defend_targets:
        var gt: Dictionary = attack_defend_targets[tid]
        var gn = gt.get("node")
        if is_instance_valid(gn):
            var want_gt_hot: bool = active and not bool(gt.get("destroyed", false))
            _set_subtree_material_overlay(gn, _flir_hot_mat if want_gt_hot else null)

func _can_local_wso_detach() -> bool:
    if not _is_local_wso():
        return false
    var pv: Dictionary = visuals.get(local_wso_of, {})
    return bool(pv.get("destroyed", false)) or bool(pv.get("on_ground", false))

func _can_server_wso_detach(wso_id: int) -> bool:
    if not wso_crews.has(wso_id):
        return false
    var pilot_id: int = int(wso_crews[wso_id])
    if not players.has(pilot_id):
        return true
    var p: Dictionary = players[pilot_id]
    return bool(p.get("destroyed", false)) or bool(p.get("on_ground", false))

func _request_wso_detach() -> void:
    if not _is_local_wso():
        return
    if not _can_local_wso_detach():
        _show_hud_toast("DETACH AVAILABLE ON DEATH OR WHILE LANDED ON AIRSTRIP")
        return
    if multiplayer.is_server():
        _server_detach_wso(local_id)
    elif _is_net_peer():
        rpc_wso_detach.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func rpc_wso_detach() -> void:
    if multiplayer.is_server():
        _server_detach_wso(multiplayer.get_remote_sender_id())

func _server_detach_wso(wso_id: int) -> void:
    if not multiplayer.is_server() or not wso_crews.has(wso_id):
        return
    if not _can_server_wso_detach(wso_id):
        return
    var pilot_id: int = int(wso_crews[wso_id])
    var p_team: int = int(players.get(pilot_id, {}).get("team", 0))
    wso_crews.erase(wso_id)
    if combat_manager:
        combat_manager.unregister_wso(wso_id)
    var p_choice: int = clampi(int(lobby_peers.get(wso_id, {}).get("plane", model_choice)), 0, TYPES.size() - 1)
    _spawn_server_player(wso_id, p_choice, p_team if p_team > 0 else -1)
    if wso_id == local_id:
        local_wso_of = 0
        wso_tgp_view = false
        _show_hud_toast("DETACHED FROM CREW — FLYING SOLO!")
    _sync_wso_state_to_clients()

func _server_promote_wso_to_pilot(wso_id: int, old_pilot_id: int) -> void:
    if not multiplayer.is_server() or not players.has(old_pilot_id):
        return
    var old_p: Dictionary = players[old_pilot_id]
    var p_type: int = int(old_p.get("type", 1))
    var p_team: int = int(old_p.get("team", 0))
    var p_pos: Vector3 = old_p.node.position if is_instance_valid(old_p.get("node")) else Vector3.ZERO
    var p_basis: Basis = old_p.node.basis if is_instance_valid(old_p.get("node")) else Basis.IDENTITY
    var p_spd: float = float(old_p.get("speed", FLIGHT[p_type].cruise))
    var p_hp: float = float(old_p.get("hp", 100.0))
    if combat_manager:
        combat_manager.unregister_player(old_pilot_id)
        combat_manager.unregister_wso(wso_id)
    if is_instance_valid(old_p.get("node")):
        old_p.node.queue_free()
    players.erase(old_pilot_id)
    wso_crews.erase(wso_id)
    _spawn_server_player(wso_id, p_type, p_team if p_team > 0 else -1)
    if players.has(wso_id) and is_instance_valid(players[wso_id].get("node")):
        players[wso_id].node.position = p_pos
        players[wso_id].node.basis = p_basis
        players[wso_id].speed = p_spd
        players[wso_id].velocity = -p_basis.z * p_spd
        players[wso_id].hp = p_hp
        players[wso_id].teleports = int(players[wso_id].get("teleports", 0)) + 1
        if combat_manager and combat_manager.combat_states.has(wso_id):
            combat_manager.combat_states[wso_id]["hp"] = p_hp
    if wso_id == local_id:
        local_wso_of = 0
        wso_tgp_view = false
        _show_hud_toast("PILOT DISCONNECTED — YOU NOW HAVE FLIGHT CONTROLS!")
    _sync_wso_state_to_clients()

func _sync_wso_state_to_clients() -> void:
    if not multiplayer.is_server():
        return
    var packed_ws: Dictionary = {}
    if combat_manager:
        for wid in combat_manager.wso_states:
            var ws: Dictionary = combat_manager.wso_states[wid]
            packed_ws[wid] = {
                "pilot_id": int(ws.get("pilot_id", 0)),
                "selected_weapon": int(ws.get("selected_weapon", 0)),
                "agm_ammo": int(ws.get("agm_ammo", 2)),
                "a2a_ammo": int(ws.get("a2a_ammo", 2)),
                "flares": int(ws.get("flares", 4)),
                "max_flares": int(ws.get("max_flares", 4)),
                "flare_cooldown": float(ws.get("flare_cooldown", 0.0)),
                "flares_decoyed": int(ws.get("flares_decoyed", 0)),
                "designate_active": bool(ws.get("designate_active", false)),
                "designate_target_id": int(ws.get("designate_target_id", 0)),
                "recent_designated": ws.get("recent_designated", {}).duplicate(),
                "kills": int(ws.get("kills", 0)),
                "assists": int(ws.get("assists", 0)),
                "score": int(ws.get("score", 0)),
                "active_predator_id": int(ws.get("active_predator_id", 0)),
            }
    client_wso_states = packed_ws
    if _is_net_peer():
        for pid in multiplayer.get_peers():
            rpc_sync_wso_state.rpc_id(pid, wso_crews, packed_ws)

@rpc("authority", "call_remote", "reliable")
func rpc_sync_wso_state(crews: Dictionary, states: Dictionary) -> void:
    if multiplayer.get_remote_sender_id() != 1:
        return
    var prev_wso_of: int = local_wso_of
    wso_crews = crews.duplicate(true)
    client_wso_states = states.duplicate(true)
    local_wso_of = int(wso_crews.get(local_id, 0))
    if prev_wso_of > 0 and local_wso_of == 0:
        wso_tgp_view = false
        _show_hud_toast("NOW FLYING AS PILOT!")

@rpc("any_peer", "call_remote", "reliable")
func request_toggle_gear() -> void:
    if multiplayer.is_server():
        _server_toggle_gear(multiplayer.get_remote_sender_id())

func _server_toggle_gear(id: int) -> void:
    if not players.has(id):
        return
    var p: Dictionary = players[id]
    if p.get("destroyed", false):
        return
    var currently_on_ground: bool = bool(p.get("on_ground", false))
    if currently_on_ground and bool(p.get("gear_deployed", false)):
        return # Cannot retract gear while weight is on wheels
    var want_deploy: bool = not bool(p.get("gear_deployed", false))
    if want_deploy and float(p.get("speed", 0.0)) > GEAR_MAX_SAFE_SPEED:
        p["gear_warn_timer"] = 2.6
        _send_hud_toast(id, "GEAR OVERSPEED — SLOW BELOW 300 MPH")
        return
    p["gear_deployed"] = want_deploy
    p["gear_warn_timer"] = 0.0
    _send_hud_toast(id, "LANDING GEAR EXTENDING" if want_deploy else "LANDING GEAR RETRACTING")

@rpc("any_peer", "call_remote", "reliable")
func request_select_weapon(slot: int) -> void:
    if multiplayer.is_server():
        var sender_id := multiplayer.get_remote_sender_id()
        var clamped_slot: int = clampi(slot, 0, 2)
        if combat_manager and combat_manager.combat_states.has(sender_id):
            clamped_slot = combat_manager.select_weapon(sender_id, clamped_slot)
        if players.has(sender_id):
            players[sender_id]["selected_weapon"] = clamped_slot

static func primary_muzzle(pose: Transform3D, plane_type: int) -> Vector3:
    return pose * Vector3(PLANE_HARDPOINTS.get(plane_type, PLANE_HARDPOINTS[0]).guns[0])

func _weapon_hardpoint_world(p: Dictionary, category: String) -> Vector3:
    var node: Node3D = p.node
    var plane_type: int = clampi(int(p.get("type", 0)), 0, TYPES.size() - 1)
    if category == "guns" and _is_realism_mode():
        # One fixed muzzle keeps the pip exact, including between multiplayer snapshots.
        return primary_muzzle(node.global_transform, plane_type)
    var cfg: Dictionary = PLANE_HARDPOINTS.get(plane_type, PLANE_HARDPOINTS[0])
    var pts: Array = cfg.get(category, [Vector3(0.0, 0.0, -1.5)])
    var idx_key := "_hp_idx_" + category
    var idx: int = int(p.get(idx_key, 0))
    var local_pt: Vector3 = pts[idx % pts.size()]
    p[idx_key] = idx + 1
    return node.global_position + node.global_basis * local_pt

func _peer_rewind_sec(id: int) -> float:
    if id <= 1 or bot_instances.has(id):
        return 0.0
    if multiplayer.multiplayer_peer is ENetMultiplayerPeer and multiplayer.is_server() and id in multiplayer.get_peers():
        var ep: ENetPacketPeer = (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
        if ep != null:
            var rtt_ms: float = float(ep.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
            if rtt_ms > 0.0:
                return clampf(rtt_ms * 0.0005, 0.0, 0.15)
    return 0.0

func _fire_primary_tick(id: int, p: Dictionary, delta: float, space: PhysicsDirectSpaceState3D, is_rlm: bool) -> void:
    if active_game_mode == GameMode.GATE_RACE or winner_id > 0 or session_phase == SessionPhase.LOBBY or session_phase == SessionPhase.LOADING or session_phase == SessionPhase.POST_MATCH:
        return
    var fire_pri: bool = p.get("fire_primary", false)
    var pri_slot: int = CombatManager.get_primary_slot(int(p.type))
    var p_wpn: int = int(p.get("selected_weapon", pri_slot))
    if p_wpn != 2:
        p_wpn = pri_slot
        p["selected_weapon"] = pri_slot
    var fire_dir: Vector3 = -p.node.global_basis.z
    if id > 1 and not bot_instances.has(id):
        var c_aim: Vector3 = p.get("client_aim_dir", Vector3.ZERO)
        if c_aim.is_finite() and c_aim.length_squared() > 0.25:
            var c_norm := c_aim.normalized()
            if c_norm.dot(fire_dir) >= 0.9781476: # within 12 deg cone of server nose
                fire_dir = c_norm
    if is_rlm and fire_pri and bot_instances.has(id):
        fire_dir = bot_instances[id].realism_shot_direction(p, players, space, primary_muzzle(p.node.global_transform, int(p.type)), p_wpn)
        fire_pri = not fire_dir.is_zero_approx()
    var heat_res: Dictionary = combat_manager.update_gun_heat_and_cooldowns(id, delta, fire_pri, p_wpn)
    if p_wpn != CombatManager.WeaponSlot.MISSILES and fire_pri and heat_res.get("can_fire", false):
        p["spawn_invuln"] = 0.0
        var muzzle_pos: Vector3 = _weapon_hardpoint_world(p, "guns")
        var rewind_s: float = _peer_rewind_sec(id)
        var fire_res: Dictionary = combat_manager.fire_primary(id, muzzle_pos, fire_dir, p.get("is_raw_stick", false), players, space, p_wpn, rewind_s)
        if is_rlm and fire_res.get("success", false):
            # This muzzle is already at the end of the aircraft's physics step.
            combat_manager.active_projectiles[-1]["defer_first_sweep"] = true
        elif not is_rlm and fire_res.get("success", false) and not bool(fire_res.get("hit", false)) and not _awacs_tankers.is_empty():
            # Arcade hitscan: check ray against live enemy AWACS tankers
            var ray_dir_tk: Vector3 = fire_dir.normalized()
            var dmg_tk: float = 22.0 if p_wpn == 1 else 10.0
            for ti_h in range(_awacs_tankers.size()):
                var tk_h: Dictionary = _awacs_tankers[ti_h]
                if bool(tk_h.get("destroyed", false)):
                    continue
                var tn_h: Node3D = tk_h.get("node")
                if not is_instance_valid(tn_h):
                    continue
                var to_tk: Vector3 = tn_h.global_position - muzzle_pos
                var proj_t: float = to_tk.dot(ray_dir_tk)
                if proj_t > 10.0 and proj_t < 1500.0:
                    var perp_sq: float = (to_tk - ray_dir_tk * proj_t).length_squared()
                    if perp_sq <= 324.0: # 18m fuselage/wing hit envelope
                        if _damage_tanker(ti_h, dmg_tk, id, "Cannon" if p_wpn == 1 else "Guns"):
                            break
        var is_cannon: bool = (p_wpn == 1)
        _play_combat_sfx(muzzle_pos, "cannon" if is_cannon else "gun")
        if _is_net_peer() and multiplayer.is_server():
            _play_combat_sfx_rpc.rpc(muzzle_pos, "cannon" if is_cannon else "gun")
            var b_pid: int = int(fire_res.get("proj_id", 0))
            if b_pid > 0 and not combat_manager.active_projectiles.is_empty():
                var last_p: Dictionary = combat_manager.active_projectiles[-1]
                if int(last_p.get("id", 0)) == b_pid:
                    _spawn_client_bullet_rpc.rpc(b_pid, last_p.get("position", muzzle_pos), last_p.get("velocity", -p.node.global_basis.z * 850.0), is_cannon, float(last_p.get("max_lifetime", 1.2)))
        var hit_pid_arc: int = int(fire_res.get("hit_player_id", 0))
        if hit_pid_arc > 0:
            _notify_hit_confirm(id, is_cannon, bool(fire_res.get("killed", false)))
            _notify_damage_dir(hit_pid_arc, id, is_cannon)
        elif fire_res.has("hit_pos"):
            var p_dmg: float = float(fire_res.get("damage", 10.0))
            var p_wpn_lbl: String = "Cannon" if is_cannon else "Guns"
            if _is_attack_defend_mode():
                _damage_ground_targets_in_radius(fire_res.hit_pos, 3.0, 9.0, p_dmg, id, p_wpn_lbl)
            _damage_base_defenses_in_radius(fire_res.hit_pos, 3.0, 9.0, p_dmg, id, p_wpn_lbl)
        if fire_res.get("killed", false):
            var hit_pos: Vector3 = fire_res.get("hit_pos", muzzle_pos)
            _crash_explosion(hit_pos)
            if _is_net_peer() and multiplayer.is_server():
                _crash_explosion.rpc(hit_pos)
            var hit_id: int = int(fire_res.get("hit_player_id", 0))
            var ast_ids: Array = fire_res.get("assist_ids", [])
            _record_kill_feed(id, hit_id, "Cannon" if is_cannon else "Guns", ast_ids)

func _server_fire_secondary(id: int) -> void:
    if active_game_mode == GameMode.GATE_RACE or winner_id > 0 or takeoff_countdown > 0.0 or session_phase == SessionPhase.LOBBY or session_phase == SessionPhase.LOADING or session_phase == SessionPhase.POST_MATCH:
        return
    if not players.has(id) or not combat_manager:
        return
    var p: Dictionary = players[id]
    if p.get("destroyed", false):
        return
    p["spawn_invuln"] = 0.0
    var node: Node3D = p.node
    var launch_pos: Vector3 = _weapon_hardpoint_world(p, "missiles")
    var res: Dictionary = combat_manager.fire_secondary(id, launch_pos, -node.global_basis.z, p.velocity, players)
    if res.get("success", false):
        var p_type_sec: int = int(p.get("type", 0))
        var sec_sfx: String = "bomb" if p_type_sec == 2 else ("rocket" if p_type_sec == 1 else "missile")
        _play_combat_sfx(node.global_position, sec_sfx)
        if _is_net_peer() and multiplayer.is_server():
            _play_combat_sfx_rpc.rpc(node.global_position, sec_sfx)

func _server_deploy_flares(id: int) -> void:
    if winner_id > 0 or takeoff_countdown > 0.0 or session_phase == SessionPhase.LOBBY or session_phase == SessionPhase.LOADING or session_phase == SessionPhase.POST_MATCH:
        return
    if not players.has(id) or not combat_manager:
        return
    var p: Dictionary = players[id]
    if p.get("destroyed", false):
        return
    var node: Node3D = p.node
    var res: bool = combat_manager.deploy_flares(id, node.global_position, node.global_basis, p.velocity)
    if res:
        _play_combat_sfx(node.global_position, "flare")
        if _is_net_peer() and multiplayer.is_server():
            _play_combat_sfx_rpc.rpc(node.global_position, "flare")

func _pack_active_projectiles() -> Array:
    var out: Array = []
    if not combat_manager:
        return out
    for p in combat_manager.active_projectiles:
        var pt: int = int(p.get("type", 0))
        if pt == 0:
            # Bullets are short-lived; skip syncing hundreds of bullets per second to keep Tailscale lean
            continue
        out.append({
            "id": int(p.get("id", 0)),
            "type": pt,
            "position": p.get("position", Vector3.ZERO),
            "velocity": p.get("velocity", Vector3.ZERO),
            "target_id": int(p.get("target_id", 0)),
            "owner_id": int(p.get("owner_id", 0)),
            "decoyed": bool(p.get("decoyed", false)),
            "tracking_lost": bool(p.get("tracking_lost", false)),
            "is_cannon": bool(p.get("is_cannon", false)),
            "fuel": float(p.get("fuel", -1.0)),
            "fuel_max": float(p.get("fuel_max", 18.0)),
        })
    return out

@rpc("authority", "call_remote", "unreliable")
func _spawn_client_bullet_rpc(proj_id: int, pos: Vector3, vel: Vector3, is_cannon: bool, max_life: float) -> void:
    if not course_received or leaving:
        return
    if client_bullets.size() >= 140:
        client_bullets.remove_at(0)
    client_bullets.append({
        "id": proj_id,
        "type": 0,
        "position": pos,
        "velocity": vel,
        "is_cannon": is_cannon,
        "lifetime": 0.0,
        "max_lifetime": clampf(max_life, 0.2, 2.5),
    })

@rpc("authority", "call_remote", "unreliable")
func _stop_client_bullet_rpc(proj_id: int) -> void:
    for i in range(client_bullets.size() - 1, -1, -1):
        if int(client_bullets[i].id) == proj_id:
            client_bullets.remove_at(i)
            return

@rpc("authority", "call_remote", "unreliable_ordered")
func receive_snapshot(states: Dictionary, packed_projs: Array = [], seq: int = 0) -> void:
    if multiplayer.get_remote_sender_id() != 1 or not course_received or session_phase != SessionPhase.IN_MATCH:
        return
    if seq > 0 and seq <= _last_snapshot_seq:
        return
    if seq > 0:
        _last_snapshot_seq = seq
    client_projectiles = packed_projs
    snapshot_received.emit()
    _highlight_snapshot_gate(states)
    var snap_srv_t: float = _client_latest_srv_t
    for id in states:
        var st_chk: Dictionary = states[id]
        if st_chk.has("st"):
            snap_srv_t = float(st_chk["st"])
            break
    if snap_srv_t <= 0.0:
        snap_srv_t = float(Time.get_ticks_usec()) * 0.000001
    if snap_srv_t > _client_latest_srv_t:
        _client_latest_srv_t = snap_srv_t
    if _client_render_clock < 0.0:
        _client_render_clock = maxf(0.0, snap_srv_t - MP_INTERP_DELAY)
    for id in states:
        var state: Dictionary = states[id]
        if not visuals.has(id):
            _make_plane_visual(id, int(state.t))
        _set_visual_snapshot(id, state, snap_srv_t)
        if state.has("w"):
            var w := int(state.w)
            if w > 0 and winner_id == 0:
                winner_id = w
                scoreboard_visible = true
                if scoreboard_panel:
                    scoreboard_panel.show()
                    _update_scoreboard_display()
        if state.has("m_time"):
            match_time = float(state.m_time)
        if id == local_id and status:
            if active_game_mode == GameMode.GATE_RACE:
                var win_s: int = int(state.get("w", 0))
                status.text = "Racer #%d  |  %s  |  %d mph  |  power %d%%  |  boost %d%%  |  gate %d/%d  |  %.1f s%s" % [id, TYPES[int(state.t)], int(round(float(state.s) * 2.23694)), int(float(state.th) * 100), int(float(state.b) * 100), int(state.get("g", 0)) + 1, gates.size(), float(state.get("time", 0.0)), "  |  WINNER #%d" % win_s if win_s > 0 else ""]
            else:
                var hp_curr := int(roundf(float(state.get("hp", 100.0))))
                var hp_m := int(roundf(float(state.get("max_hp", 100.0))))
                var w_names := ["GUNS", "CANNONS", "MISSILES"]
                var cur_w: String = w_names[clampi(int(state.get("wpn", 0)), 0, 2)]
                var time_left: float = maxf(0.0, _match_duration() - match_time)
                var mins: int = int(time_left) / 60
                var secs: int = int(time_left) % 60
                var k: int = int(state.get("kl", 0))
                var a: int = int(state.get("ast", 0))
                var d: int = int(state.get("dt", 0))
                var win_str: String = "  |  WINNER #%d" % winner_id if winner_id > 0 else ""
                status.text = "⏱️ %02d:%02d  |  K: %d  A: %d  D: %d  |  [%s]  |  %d mph  |  power %d%%  |  boost %d%%  |  HP %d/%d  |  %s%s" % [mins, secs, k, a, d, cur_w, int(round(float(state.s) * 2.23694)), int(float(state.get("th", 0.5)) * 100), int(float(state.get("b", 1.0)) * 100), hp_curr, hp_m, GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)], win_str]
            _show_boundary_warning(state)
    for id in visuals.keys():
        if not states.has(id):
            visuals[id].node.queue_free()
            visuals.erase(id)

func _physics_process(delta: float) -> void:
    if leaving:
        return
    if local_id > 0 and session_phase == SessionPhase.IN_MATCH:
        var paused: bool = pause_menu.visible or (kbm_overlay != null and kbm_overlay.visible) or (video_overlay != null and video_overlay.visible) or (inmatch_chat_input != null and inmatch_chat_input.visible) or local_spectating or leaving
        # Customizable KBM Manual Overrides (default: S/W Pitch, A/D Roll, Q/E Yaw; arrow keys supported as secondary)
        var key_pitch := float(_kbm_pressed("PitchUp", Input.is_key_pressed(KEY_S)) or Input.is_key_pressed(KEY_DOWN)) - float(_kbm_pressed("PitchDown", Input.is_key_pressed(KEY_W)) or Input.is_key_pressed(KEY_UP))
        var key_roll := float(_kbm_pressed("RollRight", Input.is_key_pressed(KEY_D)) or Input.is_key_pressed(KEY_RIGHT)) - float(_kbm_pressed("RollLeft", Input.is_key_pressed(KEY_A)) or Input.is_key_pressed(KEY_LEFT))
        var key_yaw := float(_kbm_pressed("YawRight", Input.is_key_pressed(KEY_E))) - float(_kbm_pressed("YawLeft", Input.is_key_pressed(KEY_Q)))
        var keys := Vector4(key_pitch, key_roll, key_yaw, 0.0)
        var analog: Vector4 = controller_panel.read_controls() if controller_panel else Vector4.ZERO
        # Bindable pad buttons: Boost (hold), Pause (edge), Camera (edge), FreeLook (hold).
        var pad_pause: bool = controller_panel.is_action_active("Pause") if controller_panel else false
        var pad_camera: bool = controller_panel.is_action_active("Camera") if controller_panel else false
        var pad_look: bool = controller_panel.is_action_active("FreeLook") if controller_panel else false
        if pad_pause and not bool(_pad_button_prev["Pause"]) and not leaving:
            _toggle_pause()
        if pad_camera and not bool(_pad_button_prev["Camera"]) and not paused and menu and not menu.visible:
            _toggle_camera()
        _pad_button_prev["Pause"] = pad_pause
        _pad_button_prev["Camera"] = pad_camera
        if pad_look:
            _set_free_look(true)
        elif not key_free_look and free_look:
            _set_free_look(false)
        _pad_button_prev["FreeLook"] = pad_look
        _update_look(analog, delta)

        var controller_primary: bool = _is_controller_primary()
        active_control_mode = 1 if controller_primary else 0

        # Third-person targeting circle joystick support (only when controller is the primary input method):
        if controller_primary:
            var joy_stick := Vector2.ZERO
            if not free_look:
                var joy_primary := Vector2(analog.y, -analog.x)
                var joy_sec := Vector2.ZERO
                if controller_panel and controller_panel.active_device >= 0:
                    var dev: int = controller_panel.active_device
                    joy_sec = Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
                if joy_sec.length() > 0.15:
                    joy_stick = joy_sec
                elif joy_primary.length() > 0.06:
                    joy_stick = joy_primary

            if mouse_aim:
                var vp_size := get_viewport().get_visible_rect().size
                mouse_aim.handle_stick_input(joy_stick, vp_size, delta)

        var flight := Vector4.ZERO
        var is_raw_stick := false
        if not paused:
            if bomber_view and visuals.has(local_id):
                # Manual pitch (W/S) exits Bomber View and hands back full flight control
                if absf(keys.x) > 0.15:
                    _set_bomber_view(false)
                else:
                    var b_node: Node3D = visuals[local_id].node
                    var right_y: float = b_node.global_basis.x.y
                    var up_y: float = b_node.global_basis.y.y
                    var fwd_y: float = (-b_node.global_basis.z).y
                    var cur_vy: float = float(visuals[local_id].get("vertical_speed", 0.0))
                    var alt_err: float = bomber_hold_alt - b_node.global_position.y
                    var desired_fwd_y: float = clampf(alt_err * 0.012 - cur_vy * 0.008, -0.18, 0.18)
                    var hold_pitch: float = clampf((desired_fwd_y - fwd_y) * 3.2, -0.85, 0.85)
                    var hold_roll: float = clampf(right_y * 2.8, -1.0, 1.0)
                    if up_y < 0.25:
                        hold_roll = 1.0 if right_y >= 0.0 else -1.0
                    var pad_yaw_b: float = analog.z if (controller_primary and absf(analog.z) > 0.08) else 0.0
                    var trim_yaw: float = clampf((keys.z if keys.z != 0.0 else pad_yaw_b) + keys.y * 0.45, -1.0, 1.0)
                    flight = Vector4(hold_pitch, hold_roll, trim_yaw, 0.0)
            if not bomber_view:
                if first_person and controller_primary and controller_panel and controller_panel.is_raw_stick_active():
                    is_raw_stick = true
                    flight = _flight_controls(analog, keys)
                else:
                    is_raw_stick = false
                    if absf(keys.y) > 0.01:
                        _manual_roll_grace = 0.45
                    else:
                        _manual_roll_grace = maxf(0.0, _manual_roll_grace - delta)
                    var instructor_cmd := Vector3.ZERO
                    if mouse_aim and visuals.has(local_id):
                        var lv_in: Dictionary = visuals[local_id]
                        var plane_node: Node3D = lv_in.node
                        # War Thunder Bank-to-Turn Instructor in 3rd-person; yaw-only in 1st-person cockpit
                        var mouse_yaw_only: bool = first_person
                        var in_ang_vel: Vector3 = lv_in.get("ang_vel", Vector3.ZERO)
                        var in_alpha_rad: float = deg_to_rad(float(lv_in.get("aoa_deg", 0.0)))
                        var in_ptype: int = clampi(int(lv_in.get("type", 0)), 0, FLIGHT.size() - 1)
                        var in_alpha_crit: float = deg_to_rad(float(FLIGHT[in_ptype].get("alpha_crit_deg", 22.0)))
                        var aim_res: Dictionary = mouse_aim.update_mouse_aim(camera, plane_node.global_transform, delta, free_look, mouse_yaw_only, in_ang_vel, in_alpha_rad, in_alpha_crit, _manual_roll_grace > 0.0, true)
                        instructor_cmd = Vector3(float(aim_res.get("pitch", 0.0)), float(aim_res.get("roll", 0.0)), float(aim_res.get("yaw", 0.0)))

                    var final_pitch: float = keys.x if keys.x != 0.0 else instructor_cmd.x
                    var final_roll: float = keys.y if keys.y != 0.0 else instructor_cmd.y
                    var pad_yaw: float = analog.z if (controller_primary and absf(analog.z) > 0.08) else instructor_cmd.z
                    var final_yaw: float = keys.z if keys.z != 0.0 else pad_yaw

                    # Only recenter mouse aim on manual pitch/yaw keyboard overrides so rolling with A/D works smoothly alongside mouse aim.
                    if (keys.x != 0.0 or keys.z != 0.0) and mouse_aim and visuals.has(local_id):
                        mouse_aim.sync_to_plane_heading(visuals[local_id].node.global_transform, camera)

                    flight = Vector4(final_pitch, final_roll, final_yaw, 0.0)

        var pad_cycle: bool = controller_panel.is_action_active("CycleWeapon") if controller_panel else false
        if pad_cycle and not bool(_combat_btn_prev.get("cycle", false)):
            _cycle_weapon(1)
        _combat_btn_prev["cycle"] = pad_cycle

        var has_radio: bool = not paused and controller_primary and controller_panel and controller_panel.active_device >= 0 and Input.get_connected_joypads().has(controller_panel.active_device) and controller_panel.profile.axes.Throttle.axis >= 0
        if not paused and not has_radio:
            var th_delta: float = float(_kbm_pressed("ThrottleUp", Input.is_key_pressed(KEY_R))) - float(_kbm_pressed("ThrottleDown", Input.is_key_pressed(KEY_C)))
            if th_delta != 0.0:
                kbm_throttle = clampf(kbm_throttle + th_delta * 0.55 * delta, 0.0, 1.0)
        var power: float = analog.w if has_radio else kbm_throttle
        var brake: bool = not paused and (_kbm_pressed("Airbrake", Input.is_key_pressed(KEY_CTRL)) or (controller_panel and controller_panel.brake_active))
        var boosting: bool = not paused and (_kbm_pressed("Boost", Input.is_key_pressed(KEY_SHIFT)) or (controller_panel and controller_panel.is_action_active("Boost")))
        var fire_primary: bool = not paused and (_kbm_pressed("FirePrimary", Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or Input.is_key_pressed(KEY_SPACE) or (controller_panel and controller_panel.is_action_active("FirePrimary")))
        var fire_sec: bool = not paused and (_kbm_pressed("FireSecondary", Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)) or (controller_panel and controller_panel.is_action_active("FireSecondary")))
        var fire_flare: bool = not paused and (_kbm_pressed("Flares", Input.is_key_pressed(KEY_X)) or (controller_panel and controller_panel.is_action_active("Flares")))
        var is_wso_seat: bool = _is_local_wso()
        var toggle_gear: bool = not is_wso_seat and not paused and _kbm_pressed("Gear", Input.is_key_pressed(KEY_G))
        if toggle_gear and not bool(_combat_btn_prev.get("gear", false)):
            if multiplayer.is_server():
                _server_toggle_gear(local_id)
            elif local_id > 0:
                request_toggle_gear.rpc_id(1)
        _combat_btn_prev["gear"] = toggle_gear

        var missile_trigger: bool = not is_wso_seat and (fire_sec or ((local_weapon_slot == 2 or bomber_view) and fire_primary))
        var is_rocket_pod_jet: bool = visuals.has(local_id) and int(visuals[local_id].get("type", 0)) == 1
        var sec_fire_now: bool = missile_trigger and not bool(_combat_btn_prev["sec"])
        if is_rocket_pod_jet and missile_trigger:
            var r_cd: float = float(_combat_btn_prev.get("rocket_cd", 0.0)) - delta
            if sec_fire_now or r_cd <= 0.0:
                sec_fire_now = true
                r_cd = 0.22
            _combat_btn_prev["rocket_cd"] = r_cd
        else:
            _combat_btn_prev["rocket_cd"] = 0.0
        if sec_fire_now:
            if multiplayer.is_server():
                _server_fire_secondary(local_id)
            elif local_id > 0:
                request_fire_secondary.rpc_id(1)
        _combat_btn_prev["sec"] = missile_trigger

        if not is_wso_seat and fire_flare and not bool(_combat_btn_prev["flare"]):
            if multiplayer.is_server():
                _server_deploy_flares(local_id)
            elif local_id > 0:
                request_deploy_flares.rpc_id(1)
        _combat_btn_prev["flare"] = (not is_wso_seat) and fire_flare

        var gun_firing: bool = not is_wso_seat and fire_primary and local_weapon_slot != 2 and not bomber_view
        _local_gun_trigger_held = gun_firing and not paused

        # Refresh RWR & target-diamond LOS cache in _physics_process at ~8 Hz (avoids main-thread raycast stalls)
        _rwr_los_clock += delta
        if _rwr_los_clock >= 0.12:
            _rwr_los_clock = 0.0
            _refresh_local_los_cache()
        if visuals.has(local_id):
            visuals[local_id]["is_raw_stick"] = is_raw_stick
            visuals[local_id]["stick_input"] = Vector2(flight.y, flight.x)
        if _is_local_wso():
            var pred_active_id: int = _local_active_predator_id()
            if pred_active_id > 0:
                var p_key_pitch: float = 0.0 if paused else (float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
                var p_key_yaw: float = 0.0 if paused else (float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)) - float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)))
                var p_pitch: float = clampf(_wso_pred_pitch + p_key_pitch, -1.0, 1.0)
                var p_yaw: float = clampf(_wso_pred_yaw + p_key_yaw, -1.0, 1.0)
                var p_boost: bool = not paused and (Input.is_key_pressed(KEY_SHIFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
                _wso_pred_pitch = lerpf(_wso_pred_pitch, 0.0, clampf(delta * 12.0, 0.0, 1.0))
                _wso_pred_yaw = lerpf(_wso_pred_yaw, 0.0, clampf(delta * 12.0, 0.0, 1.0))
                if multiplayer.is_server() and combat_manager:
                    combat_manager.steer_wso_predator(local_id, p_pitch, p_yaw, p_boost)
                elif local_id > 0:
                    rpc_wso_predator_steer.rpc_id(1, p_pitch, p_yaw, p_boost)
            else:
                var wso_fire: bool = not paused and (_kbm_pressed("FirePrimary", Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or Input.is_key_pressed(KEY_SPACE))
                var wso_flare: bool = not paused and (_kbm_pressed("Flares", Input.is_key_pressed(KEY_X)) or Input.is_key_pressed(KEY_F))
                var fire_edge: bool = wso_fire and not bool(_wso_btn_prev.get("fire", false))
                var flare_edge: bool = wso_flare and not bool(_wso_btn_prev.get("flare", false))
                _wso_btn_prev["fire"] = wso_fire
                _wso_btn_prev["flare"] = wso_flare
                var aim_w: Dictionary = _wso_belly_world_aim(visuals[local_wso_of].node)
                var tgp_seen_tid: int = int(aim_w.get("target_id", 0))
                if wso_tgp_view and tgp_seen_tid > 0 and combat_hud:
                    combat_hud.mark_enemy_spotted(tgp_seen_tid, CombatHUD.REALISM_SPOT_DURATION)
                wso_designate_target_id = tgp_seen_tid if (wso_designate_active or (wso_tgp_view and tgp_seen_tid > 0)) else 0
                wso_designate_point = aim_w.get("point", Vector3.ZERO) if wso_designate_active else Vector3.ZERO
                var eff_des_active: bool = wso_designate_active or (wso_tgp_view and tgp_seen_tid > 0 and _is_realism_mode())
                if multiplayer.is_server():
                    _server_apply_wso_input(local_id, wso_gimbal_yaw, wso_gimbal_pitch, wso_selected_weapon, fire_edge, flare_edge, eff_des_active, wso_designate_target_id, wso_designate_point)
                elif local_id > 0:
                    input_clock += delta
                    if fire_edge or flare_edge or input_clock >= 0.05:
                        input_clock = 0.0
                        rpc_wso_controls.rpc_id(1, wso_gimbal_yaw, wso_gimbal_pitch, wso_selected_weapon, fire_edge, flare_edge, eff_des_active, wso_designate_target_id, wso_designate_point)
        elif multiplayer.is_server() and players.has(local_id):
            _set_controls(local_id, flight.x, flight.y, flight.z, power, has_radio, brake, boosting, is_raw_stick, gun_firing)
        elif not multiplayer.is_server():
            input_clock += delta
            var send_interval := 0.033 if multiplayer.multiplayer_peer is WebSocketMultiplayerPeer else 0.016
            if input_clock >= send_interval:
                input_clock = 0.0
                var client_aim := Vector3.ZERO
                if visuals.has(local_id) and is_instance_valid(visuals[local_id].get("node")):
                    client_aim = -visuals[local_id].node.global_basis.z
                send_controls.rpc_id(1, flight.x, flight.y, flight.z, power, has_radio, brake, boosting, is_raw_stick, gun_firing, client_aim)
    if multiplayer.is_server() and combat_manager:
        combat_manager.step_wso_cooldowns(delta)
        if not wso_crews.is_empty():
            _wso_sync_clock += delta
            if _wso_sync_clock >= 0.10:
                _wso_sync_clock = 0.0
                _sync_wso_state_to_clients()
    if (_is_net_peer() or (session_phase == SessionPhase.IN_MATCH and not is_multiplayer_session)) and multiplayer.is_server():
        if session_phase == SessionPhase.LOADING:
            loading_elapsed += delta
            _loading_sync_clock += delta
            var rem := maxf(0.0, CLIENT_LOAD_TIMEOUT - loading_elapsed)
            if _loading_sync_clock >= 0.5:
                _loading_sync_clock = 0.0
                var plist := _lobby_peers_array()
                rpc_sync_loading_status.rpc(plist, rem)
                if mp_lobby_ui:
                    mp_lobby_ui.show_loading(
                        _map_display_name(active_map_id),
                        GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)],
                        plist,
                        rem
                    )
            if loading_elapsed >= CLIENT_LOAD_TIMEOUT:
                _server_kick_slow_clients()
            return
        if session_phase != SessionPhase.IN_MATCH:
            return
        if takeoff_countdown > 0.0:
            takeoff_countdown = maxf(0.0, takeoff_countdown - delta)
            var sec_left := ceili(takeoff_countdown)
            if sec_left != _takeoff_last_sec:
                _takeoff_last_sec = sec_left
                if sec_left > 0:
                    _send_hud_toast(0, "SQUADRON TAKEOFF IN %d..." % sec_left)
                else:
                    _send_hud_toast(0, "CLEARED FOR TAKEOFF — FULL THROTTLE!")
        var _t_phys0 := Time.get_ticks_usec()
        if active_game_mode != GameMode.GATE_RACE and winner_id == 0 and not leaving:
            match_time += delta
            if match_time >= _match_duration():
                match_time = _match_duration()
                if _is_attack_defend_mode():
                    _finish_attack_defend(2, "TIME EXPIRED — DEFENDERS HELD THE LINE!")
                else:
                    _finish_match_by_kills()
        var space := get_world_3d().direct_space_state
        var is_rlm := _is_realism_mode()
        if combat_manager:
            combat_manager.sea_level_y = _current_sea_level()
            combat_manager.realism_mode = is_rlm
        var _t_bots0 := Time.get_ticks_usec()
        for bot_id in bot_instances:
            if players.has(bot_id):
                var bot_state: Dictionary = players[bot_id]
                var bot_ai = bot_instances[bot_id]
                if not bot_state.get("destroyed", false):
                    bot_ai.update(delta, space, players, combat_manager)
        _last_bots_ms = (Time.get_ticks_usec() - _t_bots0) / 1000.0
        var _t_combat0 := Time.get_ticks_usec()
        for id in players:
            var p: Dictionary = players[id]
            var prev_pos: Vector3 = p.node.global_position
            var prev_velocity: Vector3 = p.velocity
            var prev_teleports: int = p.teleports
            _fly(p, delta)
            if not p.get("destroyed", false) and combat_manager:
                # Arcade FFA & TDM Out-of-Combat Auto-Repair (+8 HP/s after 8s without taking damage)
                var is_arcade_combat: bool = (active_game_mode == GameMode.URBAN_FFA or active_game_mode == GameMode.URBAN_TDM)
                if is_arcade_combat and combat_manager.combat_states.has(id):
                    var acs: Dictionary = combat_manager.combat_states[id]
                    var max_h_a: float = float(p.get("max_hp", acs.get("max_hp", 100.0)))
                    var cur_h_a: float = float(p.get("hp", max_h_a))
                    var tsd: float = float(acs.get("time_since_damage", 99.0))
                    if cur_h_a < max_h_a - 0.1 and tsd >= ARCADE_REGEN_DELAY:
                        var new_h_a: float = minf(max_h_a, cur_h_a + ARCADE_REGEN_HP_PER_SEC * delta)
                        p["hp"] = new_h_a
                        acs["hp"] = new_h_a
                        p["regen_active"] = true
                    else:
                        p["regen_active"] = false
                else:
                    p["regen_active"] = false

                # Progressive Airfield Rearm & Repair when slowed/stopped (< 3.5 m/s) on friendly runway in either direction (7s total, ticks every 1s so pilots can scramble early!)
                var rw_any: Dictionary = _is_on_friendly_runway(p.node.position, int(p.get("team", 0))) if (bool(p.get("on_ground", false)) and takeoff_countdown <= 0.0) else {}
                var p_boost_lvl: float = float(p.get("boost", 1.0))
                var needs_service: bool = combat_manager.needs_rearm_or_repair(id, p_boost_lvl)
                p["on_friendly_runway"] = not rw_any.is_empty() and needs_service
                var rw_hit: Dictionary = rw_any if float(p.speed) < 3.5 else {}
                var prev_rp: float = float(p.get("rearm_progress", 0.0))
                if not rw_hit.is_empty() and (needs_service or prev_rp > 0.001):
                    var rp: float = prev_rp + delta / AIRFIELD_REARM_SECONDS
                    # Brief service invulnerability during runway rearm/repair cutscene
                    p["spawn_invuln"] = maxf(float(p.get("spawn_invuln", 0.0)), 0.35)
                    if prev_rp <= 0.001:
                        p["_rearm_tick_sec"] = 0.0
                        _send_hud_toast(id, "AIRFIELD SERVICE STARTED" if _is_realism_mode() else "AIRFIELD REPAIR STARTED")
                    var tick_s: float = float(p.get("_rearm_tick_sec", 0.0)) + delta
                    if tick_s >= 1.0:
                        tick_s -= 1.0
                        combat_manager.rearm_and_repair_step(id, 1.0 / AIRFIELD_REARM_SECONDS, p)
                    p["_rearm_tick_sec"] = tick_s
                    if rp >= 1.0:
                        combat_manager.rearm_and_repair(id)
                        p.hp = p.get("max_hp", 100.0)
                        p["boost"] = 1.0
                        p["rearm_progress"] = 0.0
                        p["_rearm_tick_sec"] = 0.0
                        p["on_friendly_runway"] = false
                        p["wso_directive"] = ""
                        _place_on_team_runway(p, id, int(p.get("team", 1)))
                        p.teleports = int(p.get("teleports", 0)) + 1
                        _send_hud_toast(id, ("REARMED & REPAIRED AT %s — POSITIONED FOR TAKEOFF!" if _is_realism_mode() else "REPAIRED AT %s — POSITIONED FOR TAKEOFF!") % str(rw_hit.get("name", "AIRFIELD")))
                    else:
                        p["rearm_progress"] = rp
                else:
                    p["rearm_progress"] = 0.0
                    p["_rearm_tick_sec"] = 0.0
                if is_rlm:
                    p["projectile_previous_position"] = prev_pos if p.teleports == prev_teleports else p.node.global_position
                    p["shot_acceleration"] = ((p.velocity - prev_velocity) / delta).limit_length(135.0) if delta > 0.0 and p.teleports == prev_teleports else Vector3.ZERO
                var hist: Array = p.get("pose_history", [])
                if p.teleports != prev_teleports:
                    hist.clear()
                hist.append([Time.get_ticks_msec() * 0.001, p.node.global_transform])
                if hist.size() > 20:
                    hist.pop_front()
                p["pose_history"] = hist
                if not is_rlm:
                    _fire_primary_tick(id, p, delta, space, false)
                combat_manager.update_heat_seeker_lock(id, p.node.global_position, -p.node.global_basis.z, players, space, delta)
                if combat_manager.update_active_flares(id, p.node.global_position, p.node.global_basis, p.velocity, delta):
                    _play_combat_sfx(p.node.global_position, "flare")
                    if _is_net_peer() and multiplayer.is_server():
                        _play_combat_sfx_rpc.rpc(p.node.global_position, "flare")
        if combat_manager:
            if is_rlm:
                for id in players:
                    if not players[id].get("destroyed", false):
                        _fire_primary_tick(id, players[id], delta, space, true)
            var proj_events: Array = combat_manager.update_projectiles(delta, space, players)
            _check_projectiles_hit_tankers()
            for ev in proj_events:
                var ev_type: String = str(ev.get("event", ""))
                if is_rlm and (ev_type == "bullet_hit" or ev_type == "bullet_wall") and _is_net_peer() and multiplayer.is_server():
                    _stop_client_bullet_rpc.rpc(int(ev.get("proj_id", 0)))
                if ev_type == "bullet_wall":
                    var bw_owner: int = int(ev.get("owner_id", 0))
                    var bw_pos: Vector3 = ev.get("pos", Vector3.ZERO)
                    var bw_dmg: float = float(ev.get("damage", 10.0))
                    var bw_wpn: String = "Cannon" if bool(ev.get("is_cannon", false)) else "Guns"
                    if _is_attack_defend_mode():
                        _damage_ground_targets_in_radius(bw_pos, 3.0, 9.0, bw_dmg, bw_owner, bw_wpn)
                    _damage_base_defenses_in_radius(bw_pos, 3.0, 9.0, bw_dmg, bw_owner, bw_wpn)
                if ev_type == "bullet_hit":
                    var b_owner: int = int(ev.get("owner_id", ev.get("killer_id", 0)))
                    var b_victim: int = int(ev.get("hit_player_id", ev.get("target_id", 0)))
                    if b_owner > 0:
                        var b_is_can: bool = bool(ev.get("is_cannon", false))
                        _notify_hit_confirm(b_owner, b_is_can, bool(ev.get("killed", false)))
                        _notify_damage_dir(b_victim, b_owner, b_is_can)
                elif ev_type == "missile_hit":
                    var m_owner: int = int(ev.get("owner_id", ev.get("killer_id", 0)))
                    var m_victim: int = int(ev.get("hit_player_id", ev.get("target_id", 0)))
                    if m_owner > 0:
                        _notify_hit_confirm(m_owner, true, bool(ev.get("killed", false)))
                        _notify_damage_dir(m_victim, m_owner, true)
                elif ev_type == "bullet_water_splash":
                    var sp_pos: Vector3 = ev.get("pos", Vector3.ZERO)
                    var sp_cannon: bool = bool(ev.get("is_cannon", false))
                    var sp_vel: Vector3 = ev.get("vel", Vector3.ZERO)
                    _spawn_bullet_water_splash(sp_pos, sp_cannon, sp_vel)
                elif ev_type == "bullet_whiz":
                    var w_tgt: int = int(ev.get("target_id", 0))
                    var w_pos: Vector3 = ev.get("pos", Vector3.ZERO)
                    var w_can: bool = bool(ev.get("is_cannon", false))
                    var w_prox: float = float(ev.get("proximity", 0.5))
                    if w_tgt == local_id and local_id > 0 and flight_audio:
                        flight_audio.play_bullet_whiz(w_pos, w_can, w_prox)
                    elif _is_remote_human(w_tgt):
                        _play_bullet_whiz_rpc.rpc_id(w_tgt, w_pos, w_can, w_prox)
                    continue
                elif ev_type == "missile_decoyed_detonation":
                    var ev_tgt: int = int(ev.get("target_id", 0))
                    if ev_tgt == local_id and local_id > 0:
                        _record_local_evasion()
                    elif _is_remote_human(ev_tgt):
                        rpc_notify_missile_evasion.rpc_id(ev_tgt)
                var is_bomb_blast: bool = ev_type == "bomb_detonation" or ev_type == "bomb_impact"
                if _is_tdm_mode():
                    var ev_owner: int = int(ev.get("owner_id", ev.get("killer_id", 0)))
                    var ev_pos: Vector3 = ev.get("pos", Vector3.ZERO)
                    if ev_type == "bomb_detonation":
                        if _is_attack_defend_mode():
                            _damage_ground_targets_in_radius(ev_pos, 22.0, 65.0, 250.0, ev_owner, "GBU-31")
                        _damage_base_defenses_in_radius(ev_pos, 22.0, 65.0, 250.0, ev_owner, "GBU-31")
                        _damage_tankers_in_radius(ev_pos, 22.0, 65.0, 250.0, ev_owner, "GBU-31")
                    elif ev_type == "bomb_impact":
                        var b_outer: float = float(ev.get("radius", 38.0))
                        var b_inner: float = b_outer * 0.42
                        var b_dmg: float = float(ev.get("damage", 165.0))
                        var b_wpn: String = str(ev.get("weapon_name", "WSO Laser AGM"))
                        if _is_attack_defend_mode():
                            _damage_ground_targets_in_radius(ev_pos, b_inner, b_outer, b_dmg, ev_owner, b_wpn)
                        _damage_base_defenses_in_radius(ev_pos, b_inner, b_outer, b_dmg, ev_owner, b_wpn)
                        _damage_tankers_in_radius(ev_pos, b_inner, b_outer, b_dmg, ev_owner, b_wpn)
                    elif ev_type == "rocket_impact":
                        if _is_attack_defend_mode():
                            _damage_ground_targets_in_radius(ev_pos, 5.0, 15.0, 180.0, ev_owner, "Rocket")
                        _damage_base_defenses_in_radius(ev_pos, 5.0, 15.0, 180.0, ev_owner, "Rocket")
                        _damage_tankers_in_radius(ev_pos, 5.0, 15.0, 180.0, ev_owner, "Rocket")
                    elif ev_type == "missile_impact":
                        _damage_base_defenses_in_radius(ev_pos, 5.0, 14.0, 85.0, ev_owner, str(ev.get("weapon_name", "Missile")))
                        _damage_tankers_in_radius(ev_pos, 5.0, 14.0, 85.0, ev_owner, str(ev.get("weapon_name", "Missile")))
                var should_explode: bool = bool(ev.get("killed", false)) or is_bomb_blast or ev_type == "missile_hit" or ev_type == "missile_impact" or ev_type == "missile_decoyed_detonation" or ev_type == "rocket_impact"
                if should_explode:
                    var k_pos: Vector3 = ev.get("pos", Vector3.ZERO)
                    var exp_scale: float = 5.5 if is_bomb_blast else (0.72 if ev_type == "rocket_impact" else 1.0)
                    _crash_explosion(k_pos, exp_scale)
                    if _is_net_peer() and multiplayer.is_server():
                        _crash_explosion.rpc(k_pos, exp_scale)
                if ev.get("killed", false):
                    var k_id: int = int(ev.get("killer_id", 0))
                    var v_id: int = int(ev.get("hit_player_id", ev.get("target_id", 0)))
                    var wpn_name: String = str(ev.get("weapon_name", "Missile"))
                    var ast_ids: Array = ev.get("assist_ids", [])
                    _record_kill_feed(k_id, v_id, wpn_name, ast_ids)
                var splash_list: Array = []
                if ev.has("splash") and ev.splash is Array:
                    splash_list = ev.splash
                elif ev.has("hits") and ev.hits is Array:
                    splash_list = ev.hits
                if not splash_list.is_empty():
                    var direct_vid: int = int(ev.get("hit_player_id", ev.get("target_id", 0))) if ev.get("killed", false) else 0
                    var s_wpn: String = str(ev.get("weapon_name", "Rocket" if ev_type == "rocket_impact" else "Missile"))
                    for s_res in splash_list:
                        if s_res is Dictionary and bool(s_res.get("killed", false)):
                            var sv_id: int = int(s_res.get("hit_player_id", s_res.get("target_id", 0)))
                            if sv_id > 0 and sv_id != direct_vid:
                                var sk_id: int = int(s_res.get("killer_id", ev.get("owner_id", ev.get("killer_id", 0))))
                                var s_ast: Array = s_res.get("assist_ids", [])
                                _record_kill_feed(sk_id, sv_id, s_wpn, s_ast)
        _last_combat_ms = (Time.get_ticks_usec() - _t_combat0) / 1000.0
        _last_phys_ms = (Time.get_ticks_usec() - _t_phys0) / 1000.0
        _server_sim_clock += delta
        var states := {}
        var first_state := true
        for id in players:
            var p: Dictionary = players[id]
            var cs: Dictionary = combat_manager.get_state(id) if combat_manager else {}
            var p_type: int = int(p.type)
            var st := {
                "p": p.node.position, "r": p.node.rotation, "v": p.velocity, "s": p.speed, "b": p.boost, "th": p.throttle,
                "t": p_type,
                "hp": p.get("hp", 100.0),
                "wpn": cs.get("selected_weapon", p.get("selected_weapon", 0)),
            }
            if first_state:
                st["m_time"] = match_time
                st["st"] = _server_sim_clock
                first_state = false
            var def_max_hp: float = float(PLANE_STATS.get(p_type, {}).get("max_hp", 100.0))
            if absf(float(p.get("max_hp", def_max_hp)) - def_max_hp) > 0.1:
                st["max_hp"] = p.get("max_hp", def_max_hp)
            if int(p.get("teleports", 0)) != 0:
                st["teleports"] = p.teleports
            if float(cs.get("gun_heat", 0.0)) > 0.001:
                st["heat"] = cs.get("gun_heat", 0.0)
            if bool(cs.get("is_overheated", false)):
                st["ovr"] = true
            if float(cs.get("secondary_cooldown", 0.0)) > 0.001:
                st["sc_cd"] = cs.get("secondary_cooldown", 0.0)
            if float(cs.get("flare_cooldown", 0.0)) > 0.001:
                st["fl_cd"] = cs.get("flare_cooldown", 0.0)
            if int(cs.get("missile_charges", 2)) != 2:
                st["m_chg"] = cs.get("missile_charges", 2)
            if float(cs.get("missile_refill_timer", 10.0)) < 9.99:
                st["m_rfl"] = cs.get("missile_refill_timer", 10.0)
            if int(cs.get("lock_state", 0)) != 0:
                st["lk_st"] = cs.get("lock_state", 0)
                st["lk_tg"] = cs.get("lock_target_id", 0)
                st["lk_pr"] = cs.get("lock_progress", 0.0)
            if int(cs.get("kills", 0)) != 0:
                st["kl"] = cs.get("kills", 0)
            if int(cs.get("assists", 0)) != 0:
                st["ast"] = cs.get("assists", 0)
            if int(cs.get("deaths", 0)) != 0:
                st["dt"] = cs.get("deaths", 0)
            if int(p.get("team", 0)) != 0:
                st["tm"] = p.get("team", 0)
            if bool(p.get("is_bot", false)):
                st["bot"] = true
            elif peer_usernames.has(id):
                st["nm"] = str(peer_usernames[id])
            if int(p.get("ground_score", 0)) > 0:
                st["gs"] = int(p.get("ground_score", 0))
            if active_game_mode == GameMode.GATE_RACE:
                st["g"] = p.gate
                st["lp"] = p.lap
                st["time"] = p.time
            if winner_id > 0:
                st["w"] = winner_id
            if float(p.get("out_time", 0.0)) > 0.0:
                st["out"] = p.out_time
            if bool(p.get("boosting", false)):
                st["bst"] = true
            if bool(p.get("brake", false)):
                st["brk"] = true
            if bool(p.get("destroyed", false)):
                st["destroyed"] = true
                st["respawn_in"] = p.get("respawn_in", 0.0)
                st["cn"] = p.get("crash_normal", Vector3.ZERO)
            if bool(p.get("gear_deployed", false)) or float(p.get("gear_progress", 0.0)) > 0.001 or bool(p.get("on_ground", false)):
                st["gd"] = bool(p.get("gear_deployed", false))
                st["gp"] = float(p.get("gear_progress", 0.0))
                st["og"] = bool(p.get("on_ground", false))
            if float(p.get("gear_warn_timer", 0.0)) > 0.001:
                st["gw"] = float(p.get("gear_warn_timer", 0.0))
            if float(p.get("rearm_progress", 0.0)) > 0.001:
                st["rp"] = float(p.get("rearm_progress", 0.0))
            if float(p.get("spawn_invuln", 0.0)) > 0.05:
                st["si"] = float(p.get("spawn_invuln", 0.0))
            if bool(p.get("regen_active", false)):
                st["rg"] = true
            if int(cs.get("kill_streak", 0)) > 0:
                st["ks"] = int(cs.get("kill_streak", 0))
            if bool(cs.get("is_ace", false)):
                st["ace"] = true
            if int(cs.get("bounty_score", 0)) > 0:
                st["bs"] = int(cs.get("bounty_score", 0))
            if bool(p.get("on_friendly_runway", false)):
                st["orw"] = true
            var pg_i: int = _get_peer_ping_ms(id)
            if pg_i >= 0:
                st["pg"] = pg_i
            var p_gst: float = float(p.get("g_stamina", 1.0))
            if p_gst < 0.995:
                st["gst"] = p_gst
            var p_aoa: float = float(p.get("aoa_deg", 0.0))
            if absf(p_aoa) > 0.2:
                st["aoa"] = p_aoa
            var p_stl: float = float(p.get("stall_ratio", 0.0))
            if p_stl > 0.01:
                st["stl"] = p_stl
            var p_av: Vector3 = p.get("ang_vel", Vector3.ZERO)
            if p_av.length_squared() > 0.0001:
                st["av"] = p_av
            if is_rlm:
                st["rm"] = true
                if not cs.get("component_damage", {}).is_empty():
                    st["cd"] = cs.component_damage.duplicate()
                st["ma"] = int(cs.get("mag_ammo", 100))
                st["ms"] = int(cs.get("mag_size", 100))
                st["ra"] = int(cs.get("reserve_ammo", 400))
                st["mr"] = int(cs.get("max_reserve_ammo", 400))
                st["rl"] = float(cs.get("reload_timer", 0.0))
                st["rld"] = float(cs.get("reload_duration", 2.2))
                st["fc"] = int(cs.get("flare_charges", 4))
                st["fm"] = int(cs.get("max_flare_charges", 4))
                st["m_max"] = int(cs.get("max_missile_charges", 2))
            states[id] = st
        if not is_dedicated and local_id == 1:
            _apply_local_snapshot(states)
        _snapshot_clock += delta
        if _snapshot_clock >= (1.0 / 60.0):
            _snapshot_clock = 0.0
            _snapshot_seq += 1
            if _is_net_peer():
                receive_snapshot.rpc(states, _pack_active_projectiles(), _snapshot_seq)
            snapshot_sent.emit()
        if scoreboard_visible:
            _update_scoreboard_display()

func _merge_controls(analog: Vector4, keyboard: Vector4) -> Vector4:
    return Vector4(keyboard.x if keyboard.x != 0 else analog.x,
        keyboard.y if keyboard.y != 0 else analog.y,
        keyboard.z if keyboard.z != 0 else analog.z,
        keyboard.w if keyboard.w != 0 else analog.w)

func _crash_camera_position(visual: Dictionary) -> Vector3:
    var target: Vector3 = visual.target_position
    var space := get_world_3d().direct_space_state
    var back: Vector3 = visual.target_basis.z.normalized()
    if not back.is_finite() or back.length_squared() < 0.01:
        back = Vector3.BACK
    var normal: Vector3 = visual.get("crash_normal", Vector3.ZERO)
    if normal == Vector3.ZERO:
        var probe := space.intersect_ray(PhysicsRayQueryParameters3D.create(target + back * 6.0, target - back * 4.0))
        if not probe.is_empty():
            normal = probe.normal
    var wall_normal := Vector3(normal.x, 0.0, normal.z).normalized() if Vector3(normal.x, 0.0, normal.z).length_squared() > 0.04 else Vector3.ZERO
    var flat_back := Vector3(back.x, 0.0, back.z).normalized() if Vector3(back.x, 0.0, back.z).length_squared() > 0.04 else Vector3.BACK
    var primary := (wall_normal + flat_back * 0.5).normalized() if wall_normal != Vector3.ZERO else flat_back
    var focus := target + (normal * 1.5 if normal != Vector3.ZERO else back * 1.5) + Vector3.UP * 2.0
    var side := primary.cross(Vector3.UP).normalized()
    for dir in [primary, wall_normal if wall_normal != Vector3.ZERO else flat_back, flat_back, side, -side, -primary]:
        if dir == Vector3.ZERO:
            continue
        var candidate: Vector3 = target + dir * 24.0 + Vector3.UP * 14.0
        var hit_out := space.intersect_ray(PhysicsRayQueryParameters3D.create(focus, candidate))
        if not hit_out.is_empty():
            candidate = hit_out.position + hit_out.normal * 2.0
        if candidate.distance_to(target) < 5.0:
            continue
        var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(candidate + Vector3.UP * 400.0, candidate))
        var sight := space.intersect_ray(PhysicsRayQueryParameters3D.create(candidate, focus))
        if roof.is_empty() and sight.is_empty():
            return candidate
    var elevated := target + primary * 8.0 + Vector3.UP * 32.0
    var roof_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(elevated + Vector3.UP * 400.0, elevated))
    if not roof_hit.is_empty() and roof_hit.position.y + 3.0 - target.y < 38.0:
        elevated.y = roof_hit.position.y + 3.0
    return elevated

func _update_wso_laser_beam_visual(active: bool, origin: Vector3 = Vector3.ZERO, aim_dir: Vector3 = Vector3.FORWARD, target_id: int = 0) -> void:
    if not is_instance_valid(_wso_laser_beam) or not is_instance_valid(_wso_laser_spot):
        return
    if not active or wso_flir_mode <= 0:
        _wso_laser_beam.visible = false
        _wso_laser_spot.visible = false
        return
    var dir_n: Vector3 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector3.DOWN
    var end_pt: Vector3 = origin + dir_n * 2400.0
    if target_id > 0 and visuals.has(target_id) and is_instance_valid(visuals[target_id].get("node")):
        end_pt = visuals[target_id].node.global_position
    else:
        var space := get_world_3d().direct_space_state
        if space:
            var q := PhysicsRayQueryParameters3D.create(origin + dir_n * 2.5, origin + dir_n * 3200.0)
            q.collision_mask = 1
            var hit := space.intersect_ray(q)
            if not hit.is_empty():
                end_pt = hit.position
    var start_pt: Vector3 = origin + dir_n * 2.0
    var diff: Vector3 = end_pt - start_pt
    var dist: float = diff.length()
    if dist < 2.0:
        _wso_laser_beam.visible = false
        _wso_laser_spot.visible = false
        return
    var is_nvg: bool = (wso_flir_mode == 2)
    var pulse: float = 0.85 + 0.15 * sin(float(Time.get_ticks_msec()) * 0.025)
    if _wso_laser_mat:
        var col: Color = Color(0.28, 1.0, 0.45, 0.88) if is_nvg else Color(1.0, 0.96, 0.82, 0.90)
        _wso_laser_mat.albedo_color = col
        _wso_laser_mat.emission = col
        _wso_laser_mat.emission_energy_multiplier = 3.5 * pulse
    var mid: Vector3 = (start_pt + end_pt) * 0.5
    var up_ref: Vector3 = Vector3.RIGHT if absf(dir_n.y) > 0.96 else Vector3.UP
    var look_b: Basis = Basis.looking_at(dir_n, up_ref)
    # CylinderMesh height is along local Y; rotate +90 deg around X so Y aligns along -Z (aim_dir)
    _wso_laser_beam.global_position = mid
    _wso_laser_beam.global_basis = look_b * Basis(Vector3.RIGHT, PI * 0.5)
    _wso_laser_beam.scale = Vector3(1.0, dist, 1.0)
    _wso_laser_beam.visible = true
    var spot_sc: float = clampf(dist * 0.0022, 0.7, 3.8) * pulse
    _wso_laser_spot.global_position = end_pt
    _wso_laser_spot.scale = Vector3(spot_sc, spot_sc, spot_sc)
    _wso_laser_spot.visible = true

func _follow_camera(plane: Node3D, delta: float, snap: bool = false) -> void:
    var host_id: int = _local_host_id()
    if visuals.has(host_id) and visuals[host_id].get("destroyed", false):
        if is_instance_valid(wso_cockpit_node):
            wso_cockpit_node.visible = false
        if is_instance_valid(tgp_flir_overlay):
            tgp_flir_overlay.visible = false
        camera.near = 0.2
        var target: Vector3 = visuals[host_id].target_position
        camera.global_position = _crash_camera_position(visuals[host_id])
        camera.look_at(target + Vector3.UP * 2.0, Vector3.UP)
        return
    if _is_local_wso():
        _ensure_wso_visuals()
        var pred_proj: Dictionary = _find_active_predator_proj()
        if not pred_proj.is_empty():
            # Predator FPV Nose Camera!
            if is_instance_valid(wso_cockpit_node):
                wso_cockpit_node.visible = false
            _update_wso_laser_beam_visual(false)
            if is_instance_valid(tgp_flir_overlay):
                tgp_flir_overlay.visible = true
                if _tgp_flir_mat:
                    _tgp_flir_mat.set_shader_parameter("flir_mode", wso_flir_mode)
                    _tgp_flir_mat.set_shader_parameter("zoom_norm", 0.35)
                    _tgp_flir_mat.set_shader_parameter("laser_active", 0.0)
            _update_flir_thermal_highlights(wso_flir_mode > 0)
            var p_pos: Vector3 = pred_proj.get("position", pred_proj.get("p", plane.global_position))
            var p_vel: Vector3 = pred_proj.get("velocity", pred_proj.get("v", -plane.global_basis.z * 235.0))
            var p_fwd: Vector3 = p_vel.normalized() if p_vel.length_squared() > 1.0 else -plane.global_basis.z
            var p_up: Vector3 = Vector3.UP if absf(p_fwd.y) < 0.96 else Vector3.RIGHT
            camera.near = 0.25
            camera.fov = lerpf(camera.fov, 64.0, 1.0 - exp(-12.0 * maxf(delta, 0.001)))
            camera.global_position = p_pos + p_fwd * 1.4
            camera.global_basis = Basis.looking_at(p_fwd, p_up)
            return
        if wso_tgp_view:
            var aim_info: Dictionary = _wso_belly_world_aim(plane)
            if is_instance_valid(wso_cockpit_node):
                wso_cockpit_node.visible = false
            _update_wso_laser_beam_visual(false)
            if is_instance_valid(tgp_flir_overlay):
                tgp_flir_overlay.visible = true
                if _tgp_flir_mat:
                    _tgp_flir_mat.set_shader_parameter("flir_mode", wso_flir_mode)
                    _tgp_flir_mat.set_shader_parameter("zoom_norm", float(wso_tgp_zoom_idx) * 0.5)
                    _tgp_flir_mat.set_shader_parameter("laser_active", 1.0 if wso_designate_active else 0.0)
            _update_flir_thermal_highlights(wso_flir_mode > 0)
            camera.near = 0.35
            var target_tgp_fov: float = [58.0, 22.0, 8.5][clampi(wso_tgp_zoom_idx, 0, 2)]
            camera.fov = lerpf(camera.fov, target_tgp_fov, 1.0 - exp(-14.0 * maxf(delta, 0.001)))
            camera.global_position = aim_info.origin
            camera.global_basis = aim_info.basis
            _update_wso_laser_beam_visual(wso_designate_active, aim_info.origin, aim_info.dir, wso_designate_target_id)
            return
        else:
            _update_wso_laser_beam_visual(false)
            _update_flir_thermal_highlights(false)
            if is_instance_valid(tgp_flir_overlay):
                tgp_flir_overlay.visible = false
            var target_basis: Basis = plane.global_basis * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
            var cam_basis: Basis = target_basis if snap else camera.global_basis.slerp(target_basis, 1.0 - exp(-22.0 * maxf(delta, 0.001)))
            if is_instance_valid(wso_cockpit_node):
                wso_cockpit_node.visible = true
                wso_cockpit_node.global_position = plane.global_position
                wso_cockpit_node.global_basis = plane.global_basis if snap else wso_cockpit_node.global_basis.slerp(plane.global_basis, 1.0 - exp(-22.0 * maxf(delta, 0.001)))
                if wso_cockpit_node.has_method("update_wso_cockpit"):
                    wso_cockpit_node.update_wso_cockpit(_get_local_wso_hud_data(), delta)
            if absf(camera.fov - configured_fov) > 0.1:
                camera.fov = configured_fov
            camera.near = 0.12
            camera.global_position = plane.global_position + (wso_cockpit_node.global_basis if is_instance_valid(wso_cockpit_node) else plane.global_basis) * WSOCockpitScript.EYE_LOCAL_OFFSET
            camera.global_basis = cam_basis
            return
    _update_wso_laser_beam_visual(false)
    _update_flir_thermal_highlights(false)
    if is_instance_valid(wso_cockpit_node):
        wso_cockpit_node.visible = false
    if is_instance_valid(tgp_flir_overlay):
        tgp_flir_overlay.visible = false
    var forward := -plane.global_basis.z
    if bomber_view and _can_use_bomber_view():
        camera.near = 0.5
        camera.fov = lerpf(56.0, 18.0, clampf((bomber_zoom - 1.0) / 2.0, 0.0, 1.0))
        var belly_pos: Vector3 = plane.global_position + plane.global_basis * Vector3(0.0, -1.6, 0.2)
        var p_vel: Vector3 = Vector3.ZERO
        if players.has(local_id):
            p_vel = players[local_id].velocity
        elif visuals.has(local_id):
            p_vel = visuals[local_id].get("target_velocity", forward * float(visuals[local_id].get("speed", 60.0)))
        var space := get_world_3d().direct_space_state
        var floor_y: float = CityMaps.sea_level(active_map_id) if active_map_id != "big_sur" else 2.0
        var ptype: int = int(visuals[local_id].get("type", 2)) if visuals.has(local_id) else 2
        bomber_ccip = CombatManager.predict_bomb_impact(belly_pos, p_vel, space, floor_y, ptype)
        var look_target: Vector3 = bomber_ccip.get("pos", belly_pos + forward * 120.0 + Vector3.DOWN * 200.0)
        var to_tgt: Vector3 = look_target - belly_pos
        var aim_dir: Vector3 = to_tgt.normalized() if to_tgt.length_squared() > 1.0 else Vector3.DOWN
        var fwd_flat := Vector3(forward.x, 0.0, forward.z)
        var up_ref: Vector3 = fwd_flat.normalized() if fwd_flat.length_squared() > 0.01 else Vector3.FORWARD
        if absf(aim_dir.dot(up_ref)) > 0.96:
            up_ref = Vector3.UP
        camera.global_position = belly_pos
        camera.global_basis = Basis.looking_at(aim_dir, up_ref)
        return
    if first_person:
        if absf(camera.fov - configured_fov) > 0.1:
            camera.fov = configured_fov
        camera.near = 0.2
        if visuals.has(local_id) and visuals[local_id].node == plane:
            visuals[local_id].cockpit.global_transform = plane.global_transform
        camera.global_position = plane.global_position + plane.global_basis * Vector3(0, 1.5, 0)
        camera.global_basis = plane.global_basis * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
        return
    camera.near = 5.0
    var lv: Dictionary = visuals.get(local_id, {})
    var is_boosting: bool = bool(lv.get("boosting", false))
    var spd_cam: float = float(lv.get("speed", 60.0))
    var spd_fov_bonus: float = clampf((spd_cam - 85.0) / 75.0, 0.0, 1.0) * 3.5
    var target_fov: float = clampf(configured_fov + spd_fov_bonus + (5.5 if is_boosting else 0.0), 55.0, 115.0)
    camera.fov = target_fov if snap else lerpf(camera.fov, target_fov, 1.0 - exp(-10.0 * delta))

    # War Thunder horizon-stabilized, velocity-lag chase camera (aircraft visibly banks & pulls AoA against the horizon)
    var plane_up := plane.global_basis.y.normalized()
    var raw_vel: Vector3 = lv.get("target_velocity", forward * spd_cam)
    var vel_dir: Vector3 = raw_vel.normalized() if raw_vel.length_squared() > 25.0 else forward
    var chase_dir: Vector3 = (vel_dir * 0.58 + forward * 0.42)
    chase_dir = chase_dir.normalized() if chase_dir.length_squared() > 0.001 else forward
    var g_cam: float = float(lv.get("g_load", 1.0))
    var stall_cam: float = float(lv.get("stall_ratio", 0.0))

    # Keep horizon ~82% upright in normal/banked/inverted flight; smoothly slerp to continuity-guarded loop_up through vertical loops
    var horizon_up: Vector3 = Vector3.UP * 0.82 + plane_up * 0.18
    horizon_up = horizon_up.normalized() if horizon_up.length_squared() > 0.01 else Vector3.UP
    var vert_release: float = smoothstep(0.76, 0.94, absf(forward.y))
    var loop_up: Vector3 = plane_up if (snap or plane_up.dot(camera.global_basis.y) >= 0.0) else -plane_up
    var desired_up: Vector3 = horizon_up
    if vert_release > 0.001:
        var d_up: float = clampf(horizon_up.dot(loop_up), -1.0, 1.0)
        if d_up < -0.95:
            desired_up = (horizon_up + plane.global_basis.x * 0.12).normalized().slerp(loop_up, vert_release).normalized()
        else:
            desired_up = horizon_up.slerp(loop_up, vert_release).normalized()

    var chase_dist: float = 12.6 + (1.6 if is_boosting else 0.0) + clampf((absf(g_cam) - 2.8) * 0.24, 0.0, 1.5)
    var target := plane.global_position - chase_dir * chase_dist + desired_up * 3.15 + plane_up * 0.40
    var buffet: float = maxf(clampf((stall_cam - 0.35) / 0.65, 0.0, 1.0) * 0.14, clampf((absf(g_cam) - 6.5) / 4.0, 0.0, 1.0) * 0.09)
    if buffet > 0.002 and not snap:
        var bt: float = float(Time.get_ticks_msec()) * 0.035
        target += plane.global_basis.x * (sin(bt * 1.7) * buffet) + plane_up * (cos(bt * 2.3) * buffet * 0.85)

    if _speed_blur_rect:
        var blur_amt: float = 0.42 if is_boosting else 0.0
        if not menu or menu.visible or pause_menu.visible or _settings_overlay_open() or (mp_lobby_ui and mp_lobby_ui.visible) or (post_match_screen and post_match_screen.visible):
            blur_amt = 0.0
        _speed_blur_rect.visible = blur_amt > 0.03
        if _speed_blur_mat:
            _speed_blur_mat.set_shader_parameter("intensity", blur_amt)

    camera.global_position = target if snap else camera.global_position.lerp(target, 1.0 - exp(-11.5 * delta))
    var look_pt := plane.global_position + chase_dir * 34.0 + desired_up * 1.4
    var heading := (look_pt - camera.global_position).normalized()
    var cam_up: Vector3 = desired_up - heading * desired_up.dot(heading)
    if cam_up.length_squared() < 0.001:
        cam_up = plane_up - heading * plane_up.dot(heading)
    if cam_up.length_squared() < 0.001:
        cam_up = camera.global_basis.y
    cam_up = cam_up.normalized()
    var base := Basis.looking_at(heading, cam_up)
    if absf(look_yaw) > 0.00001 or absf(look_pitch) > 0.00001:
        camera.global_basis = base * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
    else:
        camera.global_basis = base if snap else camera.global_basis.slerp(base, 1.0 - exp(-13.5 * delta))

func _apply_local_snapshot(states: Dictionary) -> void:
    _highlight_snapshot_gate(states)
    for id in states:
        var state: Dictionary = states[id]
        if not visuals.has(id):
            _make_plane_visual(id, int(state.t))
        _set_visual_snapshot(id, state, -1.0)
    if status and states.has(1):
        var s: Dictionary = states[1]
        if active_game_mode == GameMode.GATE_RACE:
            status.text = "Host  |  %s  |  %d mph  |  power %d%%  |  boost %d%%  |  gate %d/%d  |  %.1f s%s" % [TYPES[int(s.t)], int(round(float(s.s) * 2.23694)), int(float(s.th) * 100), int(float(s.b) * 100), int(s.g) + 1, gates.size(), float(s.time), "  |  WINNER #%d" % winner_id if winner_id > 0 else ""]
        else:
            var hp_curr := int(roundf(float(s.get("hp", 100.0))))
            var hp_m := int(roundf(float(s.get("max_hp", 100.0))))
            var w_names := ["GUNS", "CANNONS", "MISSILES"]
            var cur_w: String = w_names[clampi(int(s.get("wpn", 0)), 0, 2)]
            var time_left: float = maxf(0.0, _match_duration() - match_time)
            var mins: int = int(time_left) / 60
            var secs: int = int(time_left) % 60
            var k: int = int(s.get("kl", 0))
            var a: int = int(s.get("ast", 0))
            var d: int = int(s.get("dt", 0))
            var win_str: String = "  |  WINNER #%d" % winner_id if winner_id > 0 else ""
            status.text = "⏱️ %02d:%02d  |  K: %d  A: %d  D: %d  |  [%s]  |  %d mph  |  power %d%%  |  boost %d%%  |  HP %d/%d  |  %s%s" % [mins, secs, k, a, d, cur_w, int(round(float(s.s) * 2.23694)), int(float(s.th) * 100), int(float(s.b) * 100), hp_curr, hp_m, GAME_MODE_NAMES[clampi(active_game_mode, 0, GAME_MODE_NAMES.size() - 1)], win_str]

        _show_boundary_warning(s)

func _show_boundary_warning(state: Dictionary) -> void:
    boundary_warning.text = _boundary_warning(state)
    boundary_warning.visible = not boundary_warning.text.is_empty()

func _boundary_warning(state: Dictionary) -> String:
    var elapsed := float(state.get("out", 0.0))
    return "OUT OF BOUNDS — RETURN IN %d" % ceili(5.0 - elapsed) if elapsed > 0.0 else ""

func _sample_visual_interp_buffer(v: Dictionary, render_t: float) -> Dictionary:
    var buf: Array = v.get("interp_buf", [])
    var n: int = buf.size()
    if n == 0:
        return {}
    if n == 1:
        var s0: Dictionary = buf[0]
        var ext0: float = clampf(render_t - float(s0.t), 0.0, 0.12)
        return {"p": Vector3(s0.p) + Vector3(s0.v) * ext0, "q": s0.q}
    if render_t <= float(buf[0].t):
        return {"p": buf[0].p, "q": buf[0].q}
    var last: Dictionary = buf[n - 1]
    if render_t >= float(last.t):
        # Smooth short extrapolation if a packet is temporarily delayed, using velocity + angular velocity
        var prev: Dictionary = buf[n - 2]
        var seg_dt: float = maxf(0.001, float(last.t) - float(prev.t))
        var ext: float = clampf(render_t - float(last.t), 0.0, 0.12)
        var p_ext: Vector3 = Vector3(last.p) + Vector3(last.v) * ext
        var q_prev: Quaternion = prev.q
        var q_last: Quaternion = last.q
        var dq: Quaternion = q_prev.inverse() * q_last
        if dq.w < 0.0:
            dq = -dq
        var ang: float = dq.get_angle()
        var q_ext: Quaternion = q_last
        if ang > 0.0001 and ang < 1.2:
            var axis: Vector3 = dq.get_axis()
            var axis_len: float = axis.length()
            if axis_len > 0.001:
                var ext_ang: float = minf(ang * (ext / seg_dt), 0.35)
                q_ext = (q_last * Quaternion(axis / axis_len, ext_ang)).normalized()
        return {"p": p_ext, "q": q_ext}
    # Find bracketing snapshots A (t_a <= render_t) and B (t_b >= render_t)
    for i in range(n - 1):
        var a: Dictionary = buf[i]
        var b: Dictionary = buf[i + 1]
        var ta: float = float(a.t)
        var tb: float = float(b.t)
        if render_t >= ta and render_t <= tb:
            var dt: float = maxf(0.0001, tb - ta)
            var u: float = clampf((render_t - ta) / dt, 0.0, 1.0)
            # Cubic Hermite spline for C1-continuous, zero-jitter position interpolation
            var u2: float = u * u
            var u3: float = u2 * u
            var h00: float = 2.0 * u3 - 3.0 * u2 + 1.0
            var h10: float = u3 - 2.0 * u2 + u
            var h01: float = -2.0 * u3 + 3.0 * u2
            var h11: float = u3 - u2
            var p_herm: Vector3 = Vector3(a.p) * h00 + Vector3(a.v) * (dt * h10) + Vector3(b.p) * h01 + Vector3(b.v) * (dt * h11)
            var qa: Quaternion = a.q
            var qb: Quaternion = b.q
            return {"p": p_herm, "q": qa.slerp(qb, u)}
    return {"p": last.p, "q": last.q}

func _set_visual_snapshot(id: int, state: Dictionary, snap_srv_t: float = -1.0) -> void:
    var visual: Dictionary = visuals[id]
    var vis_type: int = int(state.get("t", visual.get("type", 0)))
    if vis_type != int(visual.get("type", vis_type)) and is_instance_valid(visual.get("node")):
        visual.node.queue_free()
        visuals.erase(id)
        _make_plane_visual(id, vis_type)
        visual = visuals[id]
    var was_destroyed: bool = bool(visual.get("destroyed", false))
    var is_destroyed: bool = bool(state.get("destroyed", false))
    if not was_destroyed and is_destroyed and not multiplayer.is_server():
        _crash_explosion(visual.node.global_position)
    visual["destroyed"] = is_destroyed
    visual["crash_normal"] = state.get("cn", Vector3.ZERO)
    visual["ping_ms"] = int(state.get("pg", -1))
    var def_mhp: float = float(PLANE_STATS.get(vis_type, {}).get("max_hp", 100.0))
    visual.hp = float(state.get("hp", def_mhp))
    visual.max_hp = float(state.get("max_hp", def_mhp))
    visual["ground_score"] = int(state.get("gs", 0))
    visual.heat = float(state.get("heat", 0.0))
    visual.is_overheated = bool(state.get("ovr", false))
    visual.sec_cooldown = float(state.get("sc_cd", 0.0))
    visual.flare_cooldown = float(state.get("fl_cd", 0.0))
    visual.missile_charges = int(state.get("m_chg", 2))
    visual.missile_refill_timer = float(state.get("m_rfl", 10.0))
    visual.lock_state = int(state.get("lk_st", 0))
    visual.lock_target_id = int(state.get("lk_tg", 0))
    visual.lock_progress = float(state.get("lk_pr", 0.0))
    visual.kills = int(state.get("kl", 0))
    visual.assists = int(state.get("ast", 0))
    visual.deaths = int(state.get("dt", 0))
    visual.team = int(state.get("tm", 0))
    visual.is_bot = bool(state.get("bot", false))
    visual.selected_weapon = int(state.get("wpn", 0))
    visual.type = int(state.get("t", visual.get("type", 0)))
    visual.boost = float(state.get("b", 1.0))
    var prev_gate_v: int = int(visual.get("gate", -1))
    var prev_lap_v: int = int(visual.get("lap", -1))
    var new_gate_v: int = int(state.get("g", 0))
    var new_lap_v: int = int(state.get("lp", 0))
    visual.gate = new_gate_v
    visual.time = float(state.get("time", 0.0))
    visual.lap = new_lap_v
    if id == local_id and active_game_mode == GameMode.GATE_RACE and flight_audio and not leaving and prev_gate_v >= 0:
        if new_lap_v > prev_lap_v:
            flight_audio.play_gate_chime(true)
        elif new_gate_v > prev_gate_v:
            flight_audio.play_gate_chime(false)
    visual.boosting = bool(state.get("bst", false))
    visual.braking = bool(state.get("brk", false))
    visual["gear_deployed"] = bool(state.get("gd", false))
    visual["gear_progress"] = float(state.get("gp", 0.0))
    visual["on_ground"] = bool(state.get("og", false))
    visual["gear_warn_timer"] = float(state.get("gw", 0.0))
    visual["realism_mode"] = bool(state.get("rm", false))
    visual["component_damage"] = state.get("cd", {}) if visual.realism_mode else {}
    visual["mag_ammo"] = int(state.get("ma", 100))
    visual["mag_size"] = int(state.get("ms", 100))
    visual["reserve_ammo"] = int(state.get("ra", 400))
    visual["max_reserve_ammo"] = int(state.get("mr", 400))
    visual["reload_timer"] = float(state.get("rl", 0.0))
    visual["reload_duration"] = float(state.get("rld", 2.2))
    visual["flare_charges"] = int(state.get("fc", 4))
    visual["max_flare_charges"] = int(state.get("fm", 4))
    visual["max_missile_charges"] = int(state.get("m_max", 2))
    visual["rearm_progress"] = float(state.get("rp", 0.0))
    visual["spawn_invuln"] = float(state.get("si", 0.0))
    visual["regen_active"] = bool(state.get("rg", false))
    visual["kill_streak"] = int(state.get("ks", 0))
    visual["is_ace"] = bool(state.get("ace", false))
    visual["bounty_score"] = int(state.get("bs", 0))
    visual["on_friendly_runway"] = bool(state.get("orw", false))
    visual["g_stamina"] = float(state.get("gst", 1.0))
    visual["aoa_deg"] = float(state.get("aoa", 0.0))
    visual["stall_ratio"] = float(state.get("stl", 0.0))
    visual["ang_vel"] = state.get("av", Vector3.ZERO)
    var gear_node: Node3D = visual.get("gear")
    if gear_node and is_instance_valid(gear_node):
        gear_node.set_progress(float(visual["gear_progress"]))
    if visual.is_bot:
        visual.pilot_name = "Bot %02d" % (id - BOT_ID_BASE)
    else:
        var snap_nm := str(state.get("nm", "")).strip_edges()
        if not snap_nm.is_empty():
            peer_usernames[id] = snap_nm
            visual.pilot_name = snap_nm
        elif peer_usernames.has(id) and not str(peer_usernames[id]).strip_edges().is_empty():
            visual.pilot_name = str(peer_usernames[id])
        elif id == local_id:
            visual.pilot_name = _effective_local_username()
        else:
            visual.pilot_name = "Player %d" % id
    if players.has(id):
        var p_state: Dictionary = players[id]
        visual.vertical_speed = float(p_state.velocity.y)
        visual.g_load = float(p_state.get("g_load", 1.0))
    elif state.has("vy"):
        visual.vertical_speed = float(state.get("vy", 0.0))
        visual.g_load = float(state.get("gl", 1.0))
    else:
        var now_s: float = float(Time.get_ticks_msec()) * 0.001
        var prev_y: float = float(visual.get("_prev_snap_y", state.p.y))
        var prev_t: float = float(visual.get("_prev_snap_t", now_s))
        var dt_s: float = now_s - prev_t
        if dt_s > 0.001 and dt_s < 1.0:
            var raw_vy: float = (float(state.p.y) - prev_y) / dt_s
            visual.vertical_speed = lerpf(float(visual.get("vertical_speed", raw_vy)), raw_vy, 0.35)
        elif not visual.has("vertical_speed"):
            visual.vertical_speed = 0.0
        visual["_prev_snap_y"] = float(state.p.y)
        visual["_prev_snap_t"] = now_s
        if not visual.has("g_load"):
            visual.g_load = 1.0
    if id == local_id:
        visual.throttle = float(state.get("th", 0.5))
        visual.speed = float(state.get("s", 0.0))
        local_weapon_slot = int(state.get("wpn", local_weapon_slot))
        if bomber_view and (visual.destroyed or bool(visual.get("on_ground", false)) or int(visual.get("type", 0)) != 2):
            _set_bomber_view(false)
    visual.node.visible = not visual.destroyed and (id != local_id or (not first_person and not bomber_view)) and (id != local_wso_of)
    if visual.has("cockpit"):
        var want_cockpit: bool = not visual.destroyed and first_person and not bomber_view
        if visual.cockpit.visible != want_cockpit:
            visual.cockpit.visible = want_cockpit
            visual.cockpit.set_viewports_active(want_cockpit)
    if visual.has("target_position"):
        visual["prev_phys_pos"] = visual.target_position
        visual["prev_phys_q"] = visual.target_basis.get_rotation_quaternion()
    else:
        visual["prev_phys_pos"] = state.p
        visual["prev_phys_q"] = Basis.from_euler(state.r).get_rotation_quaternion()
    visual.target_position = state.p
    visual.target_velocity = state.get("v", Vector3.ZERO)
    visual.target_basis = Basis.from_euler(state.r)
    if snap_srv_t >= 0.0:
        var buf: Array = visual.get("interp_buf", [])
        var new_q: Quaternion = visual.target_basis.get_rotation_quaternion()
        if buf.is_empty() or snap_srv_t > float(buf[-1].t):
            buf.append({"t": snap_srv_t, "p": state.p, "q": new_q, "v": visual.target_velocity})
            while buf.size() > 16:
                buf.pop_front()
            visual["interp_buf"] = buf
    var serial := int(state.get("teleports", 0))
    if not visual.has("teleports") or serial != int(visual.teleports):
        visual.node.position = state.p
        visual.node.basis = visual.target_basis
        visual["prev_phys_pos"] = state.p
        visual["prev_phys_q"] = visual.target_basis.get_rotation_quaternion()
        visual["smooth_velocity"] = visual.target_velocity
        if snap_srv_t >= 0.0:
            visual["interp_buf"] = [{"t": snap_srv_t, "p": state.p, "q": visual.target_basis.get_rotation_quaternion(), "v": visual.target_velocity}]
        else:
            visual.erase("interp_buf")
        if id == local_id:
            audio_forward = Vector3.ZERO
            kbm_throttle = 0.0 if bool(state.get("og", false)) else 0.5
            if visual.has("cockpit"):
                visual.cockpit.global_transform = visual.node.global_transform
            camera.global_position = visual.node.global_position + visual.node.global_basis * Vector3(0, 1.5 if first_person else 9.0, 0 if first_person else 16.0)
            camera.global_basis = visual.node.global_basis
        visual.teleports = serial

func _update_boundary(state: Dictionary, delta: float) -> bool:
    var node: Node3D = state.node
    var bounds := _map_bounds()
    if absf(node.position.x) <= bounds.x and absf(node.position.z) <= bounds.y:
        state.out_time = 0.0
        return false
    state.out_time = float(state.get("out_time", 0.0)) + delta
    if state.out_time < 5.0:
        return false
    # Relocate inside bounds without healing, rearming, or clearing recent_damagers (prevents OOB heal/kill-denial exploit).
    node.position = _spawn_slot_position(state.slot, int(state.get("id", -1)))
    node.look_at(Vector3(0, node.position.y, 0), Vector3.UP)
    state.speed = FLIGHT[state.type].cruise
    state.velocity = -node.basis.z * state.speed
    state.out_time = 0.0
    state.teleports = int(state.get("teleports", 0)) + 1
    return true

@rpc("authority", "call_remote", "reliable")
func receive_course(points: Array, server_sky_clock: float, map_id: String = "big_sur") -> void:
    if multiplayer.get_remote_sender_id() == 1:
        _client_apply_course(points, server_sky_clock, map_id)

func _client_apply_course(points: Array, server_sky_clock: float, map_id: String = "big_sur") -> void:
    var connection_id := local_id
    var generation := connection_generation
    while _lobby_preloading_map_id == map_id:
        await get_tree().process_frame
        if local_id != connection_id or local_id <= 0 or generation != connection_generation:
            return
    if _is_map_ready(map_id):
        if _valid_course(points, 2, map_id) and _set_course(points):
            course_received = true
            print("MAP_RECEIVED %s" % active_map_id)
            print("COURSE_RECEIVED %d" % gates.size())
            if not is_nan(server_sky_clock) and not is_inf(server_sky_clock) and server_sky_clock >= 0:
                _set_sky_time(server_sky_clock)
                print("SKY_SYNC %.1f" % sky_clock)
            if _is_net_peer() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
                course_loaded.rpc_id(1)
                if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
                    (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1).set_timeout(32, 5000, 30000)
        return
    if map_id != "big_sur" and not CityMaps.is_procedural_map(map_id):
        var data := CityMaps.metadata(map_id)
        if data.is_empty() or not _request_city(map_id, data.mesh_file):
            return
        while city_requests.has(map_id):
            await get_tree().process_frame
            if local_id != connection_id or local_id <= 0 or generation != connection_generation:
                return
        if not city_cache.has(map_id):
            return
    if local_id != connection_id or local_id <= 0 or generation != connection_generation:
        return
    if CityMaps.is_procedural_map(map_id):
        var proc_city: Node3D = await _build_procedural_map_async(map_id)
        if local_id != connection_id or local_id <= 0 or generation != connection_generation:
            if proc_city != null:
                proc_city.free()
            return
        if proc_city != null and _valid_course(points, 2, map_id) and _commit_map(map_id, false, proc_city) and _set_course(points):
            course_received = true
            print("MAP_RECEIVED %s" % active_map_id)
            print("COURSE_RECEIVED %d" % gates.size())
            if not is_nan(server_sky_clock) and not is_inf(server_sky_clock) and server_sky_clock >= 0:
                _set_sky_time(server_sky_clock)
                print("SKY_SYNC %.1f" % sky_clock)
            if _is_net_peer() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
                course_loaded.rpc_id(1)
                if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
                    (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1).set_timeout(32, 5000, 30000)
        return
    if _valid_course(points, 2, map_id) and _select_map(map_id) and _set_course(points):
        course_received = true
        print("MAP_RECEIVED %s" % active_map_id)
        print("COURSE_RECEIVED %d" % gates.size())
        if not is_nan(server_sky_clock) and not is_inf(server_sky_clock) and server_sky_clock >= 0:
            _set_sky_time(server_sky_clock)
            print("SKY_SYNC %.1f" % sky_clock)
        if _is_net_peer() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
            course_loaded.rpc_id(1)
            if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
                (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1).set_timeout(32, 5000, 30000)

var _last_explosion_pos := Vector3(99999, 99999, 99999)
var _last_explosion_time := -100.0

@rpc("authority", "call_remote", "reliable")
func _crash_explosion(world_position: Vector3, scale_mult: float = 1.0) -> void:
    var now: float = Time.get_ticks_msec() / 1000.0
    if world_position.distance_to(_last_explosion_pos) < 15.0 and (now - _last_explosion_time) < 0.35:
        return
    _last_explosion_pos = world_position
    _last_explosion_time = now
    if flight_audio and local_id > 0 and not leaving:
        flight_audio.play_explosion(world_position)
    preload("res://explosion_effect.gd").spawn(self, world_position, scale_mult)

@rpc("authority", "call_remote", "unreliable")
func _play_bullet_whiz_rpc(world_pos: Vector3, is_cannon: bool, proximity: float) -> void:
    if flight_audio and local_id > 0 and not leaving:
        flight_audio.play_bullet_whiz(world_pos, is_cannon, proximity)

func _play_combat_sfx(world_pos: Vector3, sfx_type: String) -> void:
    if not flight_audio or local_id <= 0 or leaving:
        return
    if (sfx_type == "gun" or sfx_type == "cannon") and visuals.has(local_id):
        var local_node: Node3D = visuals[local_id].get("node")
        if local_node and is_instance_valid(local_node) and world_pos.distance_to(local_node.global_position) < 8.0:
            return
    match sfx_type:
        "gun":
            flight_audio.play_gun(world_pos, false)
        "cannon":
            flight_audio.play_gun(world_pos, true)
        "missile":
            flight_audio.play_missile_launch(world_pos)
        "bomb":
            flight_audio.play_bomb_release(world_pos)
        "rocket":
            flight_audio.play_rocket_salvo(world_pos)
        "flare":
            flight_audio.play_flare(world_pos)

@rpc("authority", "call_remote", "unreliable")
func _play_combat_sfx_rpc(world_pos: Vector3, sfx_type: String) -> void:
    _play_combat_sfx(world_pos, sfx_type)

func _notify_hit_confirm(attacker_id: int, is_cannon: bool, is_kill: bool) -> void:
    if attacker_id <= 0:
        return
    if attacker_id == local_id:
        _play_local_hit_confirm(is_cannon, is_kill)
    elif _is_remote_human(attacker_id):
        _hit_confirm_rpc.rpc_id(attacker_id, is_cannon, is_kill)

@rpc("authority", "call_remote", "unreliable")
func _hit_confirm_rpc(is_cannon: bool, is_kill: bool) -> void:
    _play_local_hit_confirm(is_cannon, is_kill)

func _play_local_hit_confirm(is_cannon: bool, is_kill: bool) -> void:
    if leaving or local_id <= 0:
        return
    if flight_audio:
        flight_audio.play_hit_confirm(is_cannon, is_kill)
    if combat_hud:
        combat_hud.trigger_hitmarker(is_kill, is_cannon)

func _scrape_feedback(world_position: Vector3, _normal: Vector3) -> void:
    preload("res://explosion_effect.gd").spawn(self, world_position)
    if flight_audio and local_id > 0 and not leaving:
        flight_audio.play_airframe_scrape(world_position)

@rpc("authority", "call_remote", "unreliable")
func _scrape_feedback_rpc(world_position: Vector3, normal: Vector3) -> void:
    _scrape_feedback(world_position, normal)

func _trigger_catastrophic_crash(state: Dictionary, crash_position: Vector3, normal: Vector3) -> void:
    if state.get("destroyed", false):
        return
    var node: Node3D = state.node
    state.crash_normal = normal
    _crash_explosion(crash_position)
    if _is_net_peer() and multiplayer.is_server():
        _crash_explosion.rpc(crash_position)
    node.global_position = crash_position
    state.destroyed = true
    state.hp = 0.0
    state.respawn_in = CRASH_WATCH_SECONDS
    state.velocity = Vector3.ZERO
    state.speed = 0.0
    state.ang_vel = Vector3.ZERO
    state.g_stamina = 1.0
    state.aoa_deg = 0.0
    state.stall_ratio = 0.0
    state.out_time = 0.0
    state.controls = Vector3.ZERO
    state.throttle_target = 0.5
    state.analog_throttle = false
    state.brake = false
    state.boosting = false
    state.input_age = 0.0
    state.boost = 1.0
    if active_game_mode != GameMode.GATE_RACE:
        state.gate = 0
    state.time += 5
    if local_id == int(node.name.trim_prefix("Racer_")):
        _highlight_gate(int(state.gate))

    var crashed_id: int = int(state.get("id", 0))
    if crashed_id == 0 and is_instance_valid(node):
        crashed_id = int(node.name.trim_prefix("Racer_"))
    if crashed_id == 0:
        for pid in players:
            if players[pid] == state:
                crashed_id = pid
                break
    if combat_manager and crashed_id > 0:
        combat_manager.destroy_wso_predator_for_pilot(crashed_id)
        _sync_wso_state_to_clients()
        var crash_res: Dictionary = combat_manager.handle_crash_destruction(crashed_id)
        var killer_id: int = int(crash_res.get("killer_id", 0))
        var assist_ids: Array = crash_res.get("assist_ids", [])
        if killer_id > 0:
            _record_kill_feed(killer_id, crashed_id, "Crash", assist_ids)
        else:
            _record_kill_feed(0, crashed_id, "Crash", [])

func _register_combat_plane(id: int, plane_type: int) -> void:
    combat_manager.realism_mode = _is_realism_mode()
    combat_manager.register_player(id, plane_type)
    if combat_manager.realism_mode:
        var cs: Dictionary = combat_manager.get_state(id)
        players[id].hp = cs.hp
        players[id].max_hp = cs.max_hp

func _fly(state: Dictionary, delta: float) -> void:
    if not state.has("hp"):
        var plane_type: int = clampi(int(state.get("type", 0)), 0, TYPES.size() - 1)
        var init_stats: Dictionary = PLANE_STATS.get(plane_type, {"hp": 100.0, "max_hp": 100.0, "armor_reduction": 0.0})
        state.hp = init_stats.hp
        state.max_hp = init_stats.max_hp
        state.armor_reduction = init_stats.armor_reduction
    if state.get("destroyed", false):
        if winner_id == 0:
            state.time += delta
        state.respawn_in = maxf(0.0, float(state.respawn_in) - delta)
        if state.respawn_in <= 0.0:
            state.destroyed = false
            _reset_player(state)
        return
    if winner_id > 0:
        return
    if float(state.get("spawn_invuln", 0.0)) > 0.0:
        state["spawn_invuln"] = maxf(0.0, float(state.get("spawn_invuln", 0.0)) - delta)
    state.input_age += delta
    if state.input_age > 0.5:
        state.controls = Vector3.ZERO
        state.throttle_target = 0.5
        state.analog_throttle = false
        state.brake = false
        state.boosting = false
    state.throttle = state.throttle_target if state.analog_throttle else move_toward(state.throttle, state.throttle_target, delta * (0.7 if state.throttle_target != 0.5 else 0.25))
    var node: Node3D = state.node
    var control: Vector3 = state.controls
    var handling: Dictionary = FLIGHT[state.type]
    var air_speed: float = state.velocity.length()

    # Animate hydraulic landing gear & enforce overspeed protection in flight
    var gear_deployed: bool = bool(state.get("gear_deployed", false))
    var gear_progress: float = float(state.get("gear_progress", 0.0))
    var was_on_ground: bool = bool(state.get("on_ground", false))
    state["gear_warn_timer"] = maxf(0.0, float(state.get("gear_warn_timer", 0.0)) - delta)
    if gear_deployed and not was_on_ground and air_speed > GEAR_MAX_SAFE_SPEED:
        gear_deployed = false
        state["gear_deployed"] = false
        state["gear_warn_timer"] = 2.6
    var target_gp: float = 1.0 if gear_deployed else 0.0
    gear_progress = move_toward(gear_progress, target_gp, delta / GEAR_DEPLOY_SECONDS)
    state["gear_progress"] = gear_progress

    var space := get_world_3d().direct_space_state
    var liftoff_grace: float = maxf(0.0, float(state.get("liftoff_grace", 0.0)) - delta)
    state["liftoff_grace"] = liftoff_grace
    var on_ground := false
    var ground_hit: Dictionary = {}
    if liftoff_grace <= 0.0 and gear_progress >= 0.75 and space != null:
        var probe_dist: float = GEAR_GROUND_CLEARANCE + (0.95 if was_on_ground else 0.70)
        var gp_q := PhysicsRayQueryParameters3D.create(node.global_position, node.global_position + Vector3.DOWN * probe_dist)
        gp_q.collision_mask = 1
        ground_hit = space.intersect_ray(gp_q)
        if not ground_hit.is_empty():
            var g_norm: Vector3 = ground_hit.normal
            var upright_ok: bool = node.global_basis.y.y > 0.70
            var flat_ok: bool = g_norm.y > 0.80
            var sink_ok: bool = was_on_ground or (-state.velocity.y <= GEAR_MAX_SINK_RATE)
            if upright_ok and flat_ok and sink_ok:
                on_ground = true

    var authority: float = clampf(air_speed / handling.cruise, 0.25, 1.0)
    authority *= 1.0 - 0.18 * smoothstep(handling.cruise * 1.2, handling.max, air_speed)
    var turn_mult: float = 1.15 if state.get("is_raw_stick", false) else 1.0

    var burn := 0.0
    if state.boosting and delta > 0.0:
        burn = minf(1.0, state.boost / (0.22 * delta))
        state.boost = maxf(0.0, state.boost - 0.22 * delta)
    else:
        state.boost = minf(1.0, state.boost + 0.12 * delta)

    var thrust_accel: float = handling.get("accel", 30.0)
    var boost_accel: float = handling.get("boost", 20.0)
    if int(state.type) == 2 and burn > 0.0:
        boost_accel *= 2.35 # Stealth Gripen afterburner overdrive temporarily breaks its 245 mph speed limit
    var drag_scale: float = thrust_accel * 0.5
    var gear_drag: float = 0.12 * gear_progress
    var damage: Dictionary = combat_manager.get_state(int(state.get("id", 0))).get("component_damage", {}) if _is_realism_mode() and combat_manager else {}
    var left_wing: float = damage.get(AirframeDamage.Component.LEFT_WING, 0.0)
    var right_wing: float = damage.get(AirframeDamage.Component.RIGHT_WING, 0.0)
    var engine_a: float = damage.get(AirframeDamage.Component.LEFT_ENGINE, 0.0)
    var engine_b: float = damage.get(AirframeDamage.Component.RIGHT_ENGINE, 0.0)
    var twin_engine := AirframeDamage.is_twin_engine(int(state.type))
    var eng_wear_avg: float = (engine_a + engine_b) * 0.5 if twin_engine else engine_a
    var thrust_fraction := 1.0 - (0.50 if twin_engine else 0.55) * eng_wear_avg
    var all_engines_dead: bool = (engine_a >= 0.90 and engine_b >= 0.90) if twin_engine else (engine_a >= 0.90)
    if all_engines_dead:
        burn = 0.0
    var tail: float = damage.get(AirframeDamage.Component.TAIL, 0.0)
    var fuselage: float = damage.get(AirframeDamage.Component.FUSELAGE, 0.0)
    var pitch_authority := 1.0 - 0.35 * tail - 0.10 * fuselage
    if tail >= 0.98:
        pitch_authority = minf(pitch_authority, 0.20)
    thrust_accel *= thrust_fraction
    boost_accel *= thrust_fraction

    if on_ground:
        # Ground rollout, taxi, wheel braking & takeoff rotation physics (War Thunder style)
        var euler := node.global_basis.get_euler()
        # Smoothly level wings on runway and keep nose pitch in [0..+15 deg]
        var target_roll := 0.0
        var new_roll := lerpf(euler.z, target_roll, minf(1.0, delta * 9.0))
        var max_rot_pitch := deg_to_rad(15.0)
        var takeoff_speed: float = handling.cruise * 0.44
        var pitch_auth := clampf(air_speed / takeoff_speed, 0.0, 1.0)
        var desired_pitch := clampf(euler.x + control.x * handling.pitch * pitch_authority * 0.65 * pitch_auth * delta, 0.0, max_rot_pitch)
        if air_speed < takeoff_speed * 0.6:
            desired_pitch = lerpf(desired_pitch, 0.0, minf(1.0, delta * 6.0))
        # Nosewheel steering via yaw (Q/E or mouse) + gentle roll assist (A/D)
        var steer_cmd: float = clampf(control.z + control.y * 0.35, -1.0, 1.0)
        var steer_rate: float = clampf(air_speed / 25.0, 0.15, 1.0) * 1.15
        var new_yaw := euler.y - steer_cmd * steer_rate * delta
        node.global_basis = Basis.from_euler(Vector3(desired_pitch, new_yaw, new_roll))

        var fwd_g := -node.global_basis.z
        var fwd_flat := Vector3(fwd_g.x, 0.0, fwd_g.z)
        fwd_flat = fwd_flat.normalized() if fwd_flat.length_squared() > 0.001 else Vector3.FORWARD
        var horiz_spd: float = maxf(0.0, Vector3(state.velocity.x, 0.0, state.velocity.z).dot(fwd_flat))

        var wheel_braking: bool = state.brake or state.throttle < 0.08 or takeoff_countdown > 0.0
        var accel_fwd: float = 0.0 if (takeoff_countdown > 0.0 or state.brake) else (thrust_accel * state.throttle + boost_accel * burn)
        var roll_drag: float = (0.025 + 0.05 * gear_progress) * horiz_spd
        var brake_decel: float = (1.65 * horiz_spd + 16.0) if wheel_braking else 0.0
        var new_spd: float = maxf(0.0, horiz_spd + (accel_fwd - roll_drag - brake_decel) * delta)
        if new_spd < 1.2 and (state.brake or (state.throttle < 0.12 and not state.boosting)):
            new_spd = 0.0

        # Smooth gradual liftoff: once speed >= takeoff_speed and nose rotates up (or wing lift exceeds weight),
        # smoothly unweight off the runway along the rotated nose vector with ZERO sudden pop or teleport.
        var auto_lift: bool = (new_spd >= takeoff_speed * 1.18 and desired_pitch >= deg_to_rad(1.5))
        if new_spd >= takeoff_speed and (desired_pitch >= deg_to_rad(3.5) or auto_lift):
            on_ground = false
            state["liftoff_grace"] = 0.45
            state.velocity = (-node.global_basis.z).normalized() * new_spd
            node.position += state.velocity * delta
        else:
            state.velocity = fwd_flat * new_spd
            node.position += state.velocity * delta
            node.position.y = float(ground_hit.position.y) + GEAR_GROUND_CLEARANCE
        state["on_ground"] = on_ground
        state.speed = state.velocity.length()
        state.g_load = 1.0
        state.time += delta
        # Still check forward wall/hangar collision while taxiing at speed
        if state.speed > 12.0:
            var nose_start := node.global_position + Vector3.UP * 0.8
            var nose_end := nose_start + (-node.global_basis.z) * 3.0
            var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(nose_start, nose_end))
            if not wall_hit.is_empty() and wall_hit.normal.y < 0.5:
                _trigger_catastrophic_crash(state, wall_hit.position, wall_hit.normal)
        return

    state["on_ground"] = false
    var prev_v_local: Vector3 = node.global_basis.inverse() * state.velocity
    var v_fwd_aero: float = maxf(1.0, -prev_v_local.z)
    var alpha: float = atan2(-prev_v_local.y, v_fwd_aero) # +alpha = nose above velocity vector
    var beta: float = atan2(prev_v_local.x, v_fwd_aero)   # +beta = sideslip from right
    var alpha_crit: float = deg_to_rad(float(handling.get("alpha_crit_deg", 22.0)))
    var alpha_warn: float = alpha_crit * 0.72
    var v_stall: float = float(handling.get("v_stall", 44.0))
    var v_compress: float = float(handling.get("v_compress", 130.0))
    var k_induced: float = float(handling.get("k_induced", 0.26))
    var stall_aoa: float = clampf((absf(alpha) - alpha_warn) / maxf(0.05, alpha_crit - alpha_warn), 0.0, 1.0)
    var stall_spd: float = clampf((v_stall * 1.12 - air_speed) / maxf(8.0, v_stall * 0.35), 0.0, 1.0)
    var stall_ratio: float = maxf(stall_aoa, stall_spd)

    # Corner-speed bell curve & distinct high-speed pitch/roll compression
    var v_ratio: float = air_speed / maxf(1.0, float(handling.cruise))
    var low_spd_auth: float = clampf(v_ratio * v_ratio, 0.24, 1.0)
    var pitch_compress: float = 1.0 / (1.0 + pow(maxf(0.0, (air_speed - v_compress) / maxf(20.0, float(handling.max) * 0.48)), 2.2))
    var roll_compress: float = 1.0 / (1.0 + 0.45 * pow(maxf(0.0, (air_speed - v_compress) / maxf(20.0, float(handling.max) * 0.55)), 2.0))
    var g_stamina: float = float(state.get("g_stamina", 1.0))
    var gloc_mult: float = 0.25 if g_stamina <= 0.05 else 1.0

    var roll_cmd := control.y * (1.0 - 0.25 * maxf(left_wing, right_wing)) + 0.18 * (right_wing - left_wing)
    if left_wing >= 0.98:
        roll_cmd -= 1.35
    if right_wing >= 0.98:
        roll_cmd += 1.35
    var yaw_cmd := control.z * (1.0 - 0.35 * tail) + (0.20 * (engine_b - engine_a) if twin_engine else 0.0)
    var pitch_input: float = control.x * pitch_authority
    # FBW / aerodynamic AoA envelope: smoothly taper pitch authority when pulling past alpha_crit (unloading always has 100% authority)
    if (pitch_input > 0.0 and alpha > 0.0) or (pitch_input < 0.0 and alpha < 0.0):
        var aoa_auth: float = clampf(1.0 - smoothstep(alpha_crit * 0.65, alpha_crit * 1.08, absf(alpha)), 0.08, 1.0)
        pitch_input *= aoa_auth
    if tail >= 0.98:
        pitch_input += sin(state.time * 7.5) * 0.85

    # Per-axis rotational inertia (ang_vel = local pitch, yaw, roll in rad/s)
    var q_stab: float = clampf(v_ratio * v_ratio, 0.30, 1.65)
    var ang_vel: Vector3 = state.get("ang_vel", Vector3.ZERO)
    var target_omega := Vector3(
        pitch_input * (handling.pitch * turn_mult) * low_spd_auth * pitch_compress * gloc_mult,
        -yaw_cmd * (handling.yaw * turn_mult) * low_spd_auth * pitch_compress * gloc_mult,
        -roll_cmd * (handling.roll * turn_mult) * low_spd_auth * roll_compress * gloc_mult
    )
    var p_resp: float = float(handling.get("pitch_resp", 8.0))
    var y_resp: float = float(handling.get("yaw_resp", 5.2))
    var r_resp: float = float(handling.get("roll_resp", 10.8))
    ang_vel.x = lerpf(ang_vel.x, target_omega.x, 1.0 - exp(-p_resp * delta))
    ang_vel.y = lerpf(ang_vel.y, target_omega.y, 1.0 - exp(-y_resp * delta))
    ang_vel.z = lerpf(ang_vel.z, target_omega.z, 1.0 - exp(-r_resp * delta))
    # Weathervane stability (scales with dynamic pressure) + soft War Thunder stall nose-drop & roll buffet
    ang_vel.x -= alpha * 2.8 * q_stab * delta
    ang_vel.y -= beta * 2.6 * q_stab * delta
    if stall_ratio > 0.15:
        ang_vel.x -= 1.25 * stall_ratio * delta
        ang_vel.z += sin(state.time * 13.5) * 0.42 * stall_ratio * delta
    state["ang_vel"] = ang_vel

    node.rotate_object_local(Vector3.RIGHT, ang_vel.x * delta)
    node.rotate_object_local(Vector3.UP, ang_vel.y * delta)
    node.rotate_object_local(Vector3.BACK, ang_vel.z * delta)

    var forward := -node.global_basis.z
    var plane_up := node.global_basis.y
    var plane_right := node.global_basis.x
    var v_local: Vector3 = node.global_basis.inverse() * state.velocity
    var forward_speed: float = maxf(0.0, -v_local.z)
    alpha = atan2(-v_local.y, maxf(1.0, forward_speed))
    beta = atan2(v_local.x, maxf(1.0, forward_speed))

    # Anisotropic wing lift (3.5x stronger than fuselage sideforce) + FBW 1G wings-level trim + soft post-stall plateau
    var wing_lift_mult: float = 1.0 - 0.24 * (left_wing + right_wing) * 0.5
    if left_wing >= 0.98 or right_wing >= 0.98:
        wing_lift_mult = maxf(0.22, wing_lift_mult - 0.45)
    var q_norm: float = clampf(pow(forward_speed / maxf(1.0, float(handling.cruise)), 2.0), 0.05, 3.2)
    var level_trim_factor: float = minf(1.0, pow(forward_speed / maxf(1.0, float(handling.cruise) * 0.62), 2.0)) * wing_lift_mult
    var gravity := Vector3.DOWN * 9.8
    var upright_dot: float = clampf(plane_up.y, 0.0, 1.0)
    var trim_lift: Vector3 = plane_up * (9.8 * upright_dot * level_trim_factor)
    # Wing lift from AoA (applied perpendicular to relative wind vel_dir so induced drag is never double-counted)
    var abs_a: float = absf(alpha)
    var eff_a: float = alpha if abs_a <= alpha_crit else signf(alpha) * (alpha_crit - (abs_a - alpha_crit) * 0.35)
    var wing_lift_accel: float = sin(eff_a) * 2.25 * forward_speed * clampf(q_norm, 0.30, 1.20) * wing_lift_mult
    var side_force_accel: float = -v_local.x * 0.85 * wing_lift_mult
    var vel_dir_aero: Vector3 = state.velocity / air_speed if air_speed > 1.0 else forward
    var lift_axis: Vector3 = plane_up - vel_dir_aero * plane_up.dot(vel_dir_aero)
    lift_axis = lift_axis.normalized() if lift_axis.length_squared() > 0.001 else plane_up
    var aero_lateral: Vector3 = lift_axis * wing_lift_accel + plane_right * side_force_accel

    # Quadratic Induced Drag (realistic War Thunder energy bleed in sustained turns) + Transonic Wave Drag (dive overspeed!)
    var cl_norm: float = clampf(abs_a / maxf(0.15, alpha_crit * 0.82), 0.0, 1.45)
    var induced_drag: float = k_induced * 0.58 * cl_norm * cl_norm * (1.0 + 0.55 * stall_ratio) * clampf(float(handling.cruise) / maxf(air_speed, 35.0), 0.75, 1.50)
    var comp_drag: float = 0.14 * (left_wing + right_wing) * 0.5 + 0.08 * fuselage
    var parasitic_drag: float = drag_scale / (handling.cruise * handling.cruise) * air_speed
    var eff_max: float = float(handling.max)
    if int(state.type) == 2:
        if burn > 0.0:
            eff_max = float(handling.max) * 1.38
        elif state.speed > float(handling.max):
            eff_max = maxf(float(handling.max), state.speed - 18.0 * delta)
    var mach_onset: float = eff_max * 0.94
    var wave_drag: float = 0.0
    if air_speed > mach_onset:
        wave_drag = 1.65 * pow((air_speed - mach_onset) / maxf(15.0, eff_max * 0.18), 2.0) / maxf(1.0, air_speed) * 40.0
    var brake: float = 0.32 if state.brake else 0.0
    var total_drag: float = parasitic_drag + induced_drag + wave_drag + gear_drag + comp_drag + brake

    var acceleration: Vector3 = forward * (thrust_accel * state.throttle + boost_accel * burn) + trim_lift + aero_lateral + gravity
    acceleration -= state.velocity * total_drag
    var g_vec: Vector3 = acceleration + Vector3.UP * 9.8
    state.g_load = clampf(g_vec.dot(plane_up) / 9.8, -4.5, 12.0)
    # Pilot G-stamina (blackout above 5.5G, redout below -2.2G, steady recovery in normal G)
    if state.g_load > 5.5:
        g_stamina = maxf(0.0, g_stamina - ((state.g_load - 5.5) / 3.8) * 0.38 * delta)
    elif state.g_load < -2.2:
        g_stamina = maxf(0.0, g_stamina - ((-2.2 - state.g_load) / 2.2) * 0.40 * delta)
    elif state.g_load >= -1.5 and state.g_load <= 4.5:
        g_stamina = minf(1.0, g_stamina + 0.24 * delta)
    state["g_stamina"] = g_stamina
    state["aoa_deg"] = rad_to_deg(alpha)
    state["stall_ratio"] = stall_ratio

    # Safety structural ceiling (1.24x eff_max) — wave drag handles natural overspeed bleed in dives
    state.velocity = (state.velocity + acceleration * delta).limit_length(eff_max * 1.24)
    state.speed = state.velocity.length()
    var previous := node.global_position
    node.position += state.velocity * delta
    # Collision is judged at the cockpit eye (0, 1.5, 0 in aircraft space, see cockpit.gd): the origin sits 1.5 m below the eye, so origin-based probes kill players whose cockpit view has already cleared the obstacle. (ponytail: previous eye reuses the current basis; inter-frame rotation error is negligible.)
    var eye := node.global_transform * Vector3(0.0, 1.5, 0.0)
    var prev_eye := previous + node.global_basis * Vector3(0.0, 1.5, 0.0)
    var sweep := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(prev_eye, eye))
    state.time += delta
    var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, node.global_transform * HITBOX_BELLY))
    if hit.is_empty():
        hit = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(node.global_transform * HITBOX_TAIL, node.global_transform * HITBOX_NOSE))
    if not hit.is_empty():
        _trigger_catastrophic_crash(state, hit.position, hit.normal)
        return
    elif not sweep.is_empty():
        var crash_position: Vector3 = sweep.position
        var hit_normal: Vector3 = sweep.normal
        var current_speed: float = state.velocity.length()
        var vel_norm: Vector3 = state.velocity.normalized() if current_speed > 0.001 else -node.global_basis.z
        if state.velocity.dot(hit_normal) > 0.0:
            hit_normal = -hit_normal
        var dot_normal: float = absf(vel_norm.dot(hit_normal))
        var v_perp: float = absf(state.velocity.dot(hit_normal))
        if dot_normal > 0.5 or v_perp > 50.0:
            _trigger_catastrophic_crash(state, crash_position, hit_normal)
            return
        else:
            state.velocity = state.velocity - 1.25 * (state.velocity.dot(hit_normal)) * hit_normal
            state.velocity *= 0.88
            node.global_position += sweep.normal * 0.5
            state.speed = state.velocity.length()
            var base_dmg: float = 3.5 * current_speed * dot_normal
            var actual_dmg: float = base_dmg * (1.0 - float(state.get("armor_reduction", 0.0)))
            state.hp = maxf(0.0, float(state.hp) - actual_dmg)
            var scrape_id: int = int(state.get("id", 0))
            if combat_manager and scrape_id > 0 and combat_manager.combat_states.has(scrape_id):
                var scs: Dictionary = combat_manager.combat_states[scrape_id]
                scs.hp = state.hp
                if _is_realism_mode() and scs.has("component_damage"):
                    var local_hit: Vector3 = node.global_transform.affine_inverse() * crash_position
                    var comp_id: int = AirframeDamage.nearest_component(int(state.get("type", 0)), local_hit)
                    if comp_id >= 0 and comp_id < CombatManager.COMPONENT_HP.size():
                        var wear: Dictionary = scs.component_damage
                        wear[comp_id] = minf(1.0, float(wear.get(comp_id, 0.0)) + base_dmg / CombatManager.COMPONENT_HP[comp_id])
            _scrape_feedback(crash_position, hit_normal)
            if _is_net_peer() and multiplayer.is_server():
                _scrape_feedback_rpc.rpc(crash_position, hit_normal)
            if state.get("is_bot", false):
                for bid in bot_instances:
                    if players.get(bid) == state:
                        bot_instances[bid].notify_scrape(hit_normal)
                        break
            if state.hp <= 0.0:
                _trigger_catastrophic_crash(state, crash_position, hit_normal)
                return
    elif active_map_id == "big_sur" and node.position.y < 2.0:
        _trigger_catastrophic_crash(state, node.global_position, Vector3.UP)
        return
    elif CityMaps.is_procedural_map(active_map_id) and node.position.y < CityMaps.sea_level(active_map_id) - 0.5:
        _trigger_catastrophic_crash(state, node.global_position, Vector3.UP)
        return
    if _update_boundary(state, delta):
        return # A recovery must never pass a gate.
    if active_game_mode == GameMode.GATE_RACE and not gates.is_empty():
        if state.gate >= 0 and state.gate < gates.size() and node.position.distance_to(gates[state.gate]) < _gate_radius():
            print("GATE_PASSED %s %d" % [node.name, state.gate])
            state.boost = minf(1.0, float(state.get("boost", 0.0)) + 0.30)
            state.gate += 1
            if state.gate == gates.size():
                state.gate = 0
                state.lap += 1
                if state.lap >= 3 and winner_id == 0:
                    winner_id = int(node.name.trim_prefix("Racer_"))
                    print("LAP_FINISHED %d lap=%d time=%.1f" % [winner_id, state.lap, state.time])
                    var gdata := get_scoreboard_data()
                    _broadcast_match_ended(winner_id, gdata.entries, 0)
        if local_id == int(node.name.trim_prefix("Racer_")):
            _highlight_gate(state.gate if winner_id == 0 else -1)
