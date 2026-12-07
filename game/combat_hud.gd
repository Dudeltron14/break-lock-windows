class_name CombatHUD
extends Control

# ==============================================================================
# COMBAT HUD & DIEGETIC DATA PROVIDER
# Unified 3rd-Person HUD & Per-Aircraft 1st-Person Cockpit HUD + Diegetic Feed
# ==============================================================================

const CombatManagerRef = preload("res://combat.gd")
const AirframeDamageRef = preload("res://airframe_damage.gd")

# --- Public State Feed ---
var camera_ref: Camera3D
var local_id: int = 1
var first_person: bool = false
var bomber_view: bool = false
var bomber_zoom: float = 1.0
var bomber_ccip: Dictionary = {}
var wso_mode: bool = false
var wso_tgp_view: bool = false
var wso_state_ref: Dictionary = {}
var pilot_wso_badge: Dictionary = {}

# Realism Mode Spotting (enemy hidden from radar & red diamond until spotted for 5s or by WSO)
const REALISM_SPOT_TIME := 5.0
const REALISM_SPOT_DURATION := 20.0
const REALISM_SPOT_MAX_DIST := 1800.0
const REALISM_SPOT_CONE_COS := 0.92718385 # cos(22 deg)
var realism_spot_progress: Dictionary = {} # pid -> accumulated visual/path seconds (0..5)
var realism_spotted_timers: Dictionary = {} # pid -> remaining spotted duration
var external_spotted_ids: Dictionary = {} # pid -> remaining duration from WSO / crew spots
var local_visual_ref: Dictionary = {}
var visuals_ref: Dictionary = {}
var projectiles_ref: Array = []
var mouse_aim_ref: RefCounted
var time_elapsed: float = 0.0
var missile_threats: Array[Dictionary] = []
var match_leader: Dictionary = {}
var use_cached_los: bool = false
var enemy_lock_warning: bool = false
var target_los_cache: Dictionary = {}

# --- Extended Match / Course / Aircraft Feed ---
var active_game_mode: int = 0
var course_gates: Array = []
var map_bounds: Vector2 = Vector2(6000.0, 6100.0)
var cruise_speed_kmh: float = 0.0
var max_speed_kmh: float = 0.0
var match_clock: float = 0.0
var match_mode_name := ""
var winner_id := 0
var flight_notice := ""

var _last_cockpit_hud_snapshot: Dictionary = {}
var _prev_pos_y: float = 0.0
var _has_prev_pos_y: bool = false
var _prev_target_positions: Dictionary = {}
var _target_velocities: Dictionary = {}
var _primary_muzzle := Vector3.INF
var _vsi_fallback: float = 0.0
var target_below_deck_cache: Dictionary = {}
var _streak_banner: Dictionary = {} # {title, subtitle, color, started_at, duration}
var _awacs_callout: Dictionary = {} # {text, bearing_deg, started_at, duration}
var _awacs_known_spotted: Dictionary = {} # pid -> last_spotted_time
var nemesis_id: int = 0
var _hitmarker_started_at: float = -10.0
var _hitmarker_is_kill: bool = false
var _hitmarker_is_crit: bool = false
var _score_popups: Array[Dictionary] = [] # [{text, color, started_at, duration}]
var tanker_hud_state: Dictionary = {} # {connected, progress, dist_m, pos}
var sam_warning_active: bool = false
var _aaa_warn_until: float = -10.0
var _aaa_hit_until: float = -10.0
var cutscene_hud_state: Dictionary = {} # {active, mode, title, beat_label, progress, ready_stamp, plane_label, can_cancel}
var death_overlay_state: Dictionary = {} # {active, killer, weapon, respawn_rem}
var _damage_arcs: Array[Dictionary] = [] # [{pos, started_at}]
var _dmg_flash_until: float = -10.0
var _radio_feed: Array[Dictionary] = [] # [{sender, text, is_radio, started_at}]
var show_fps_counter: bool = false
var local_ping_ms: int = -1
var show_controls_help: bool = false
var spectator_hud_state: Dictionary = {} # {active, target_name, target_plane}
var realism_tickets: Dictionary = {1: 16, 2: 16}
var radar_jammed_until: float = -10.0

func trigger_damage_indicator(attacker_world_pos: Vector3) -> void:
	_dmg_flash_until = maxf(_dmg_flash_until, time_elapsed + 0.28)
	if attacker_world_pos != Vector3.ZERO:
		_damage_arcs.append({"pos": attacker_world_pos, "started_at": time_elapsed})
		while _damage_arcs.size() > 6:
			_damage_arcs.pop_front()

func push_radio_message(sender: String, text: String, is_radio: bool = false) -> void:
	_radio_feed.append({
		"sender": sender,
		"text": text,
		"is_radio": is_radio,
		"started_at": time_elapsed,
	})
	while _radio_feed.size() > 5:
		_radio_feed.pop_front()

func trigger_aaa_warning(was_hit: bool = false) -> void:
	_aaa_warn_until = maxf(_aaa_warn_until, time_elapsed + 1.8)
	if was_hit:
		_aaa_hit_until = maxf(_aaa_hit_until, time_elapsed + 0.55)

func trigger_hitmarker(is_kill: bool = false, is_crit: bool = false) -> void:
	_hitmarker_started_at = time_elapsed
	_hitmarker_is_kill = is_kill
	_hitmarker_is_crit = is_crit

func push_score_popup(text: String, col: Color = Color("ffdf70"), duration: float = 1.9) -> void:
	_score_popups.append({
		"text": text,
		"color": col,
		"started_at": time_elapsed,
		"duration": duration,
	})
	while _score_popups.size() > 5:
		_score_popups.pop_front()

func reset_match_overlays() -> void:
	_streak_banner.clear()
	_awacs_callout.clear()
	_awacs_known_spotted.clear()
	_score_popups.clear()
	nemesis_id = 0
	_hitmarker_started_at = -10.0
	tanker_hud_state = {}
	sam_warning_active = false
	_aaa_warn_until = -10.0
	_aaa_hit_until = -10.0
	cutscene_hud_state = {}
	death_overlay_state = {}
	spectator_hud_state = {}
	_damage_arcs.clear()
	_dmg_flash_until = -10.0
	_radio_feed.clear()
	realism_tickets = {1: 16, 2: 16}
	radar_jammed_until = -10.0

func push_streak_banner(title: String, subtitle: String, col: Color = Color("ffcf40"), duration: float = 4.0) -> void:
	_streak_banner = {
		"title": title,
		"subtitle": subtitle,
		"color": col,
		"started_at": time_elapsed,
		"duration": duration,
	}

func push_awacs_callout(text: String, bearing_deg: float, duration: float = 4.2) -> void:
	_awacs_callout = {
		"text": text,
		"bearing_deg": bearing_deg,
		"started_at": time_elapsed,
		"duration": duration,
	}

# --- Colors & Themes ---
const COLOR_HUD_GREEN := Color(0.25, 1.0, 0.70, 0.95)
const COLOR_HUD_CYAN := Color(0.35, 0.85, 1.0, 0.95)
const COLOR_ALERT_RED := Color(1.0, 0.22, 0.22, 0.95)
const COLOR_WARN_AMBER := Color(1.0, 0.75, 0.15, 0.95)
const COLOR_OCCLUDED_AMBER := Color(1.0, 0.65, 0.30, 0.55)
const COLOR_SHADOW := Color(0.01, 0.03, 0.05, 0.75)
const COLOR_BACKING := Color(0.02, 0.06, 0.10, 0.85)

const DEFAULT_CRUISE_KMH := [378.0, 458.6, 264.6, 491.4, 558.0, 460.8]
const DEFAULT_MAX_KMH := [540.0, 655.2, 315.0, 718.2, 820.8, 662.4]

# --- Per-Aircraft Declarative Cockpit HUD Layouts (R1) ---
const COCKPIT_HUD_LAYOUTS := {
	0: {
		"id": "trainer_classic",
		"aircraft_code": "AIR-TRN-000",
		"aircraft_label": "TRAINER",
		"reticle_style": "t_pipper",
		"minimap_style": "compass_rose",
		"speed_style": "analog_box",
		"altitude_style": "analog_box",
		"weapon_style": "vertical_stack",
		"ammo_style": "gauge_bar",
		"leader_style": "compact_pill",
		"palette": {
			"primary": Color("ffd27d"),
			"secondary": Color("5ce1e6"),
			"accent": Color("fff3d6"),
			"alert": Color("ff4d4d"),
			"warn": Color("ffae33"),
			"friendly": Color("4dff9e"),
			"backing": Color(0.03, 0.05, 0.08, 0.74),
		},
		"regions": {
			"targeting": Rect2(0.32, 0.25, 0.36, 0.45),
			"leader": Rect2(0.020, 0.020, 0.290, 0.054),
			"speed": Rect2(0.020, 0.300, 0.135, 0.120),
			"altitude": Rect2(0.835, 0.375, 0.145, 0.125),
			"minimap": Rect2(0.815, 0.520, 0.165, 0.235),
			"ammo": Rect2(0.020, 0.435, 0.165, 0.092),
			"weapons": Rect2(0.020, 0.538, 0.165, 0.225),
		},
	},
	1: {
		"id": "brawler_gunship",
		"aircraft_code": "AIR-CAS-002",
		"aircraft_label": "BRAWLER / CAS",
		"reticle_style": "gunship_bracket",
		"minimap_style": "tactical_grid",
		"speed_style": "block_gauge",
		"altitude_style": "block_gauge",
		"weapon_style": "brawler_stack",
		"ammo_style": "salvo_counter",
		"leader_style": "armored_ticker",
		"palette": {
			"primary": Color("ffb833"),
			"secondary": Color("ff6b2b"),
			"accent": Color("ffe4a3"),
			"alert": Color("ff2e2e"),
			"warn": Color("ffe047"),
			"friendly": Color("66ff66"),
			"backing": Color(0.06, 0.04, 0.02, 0.82),
		},
		"regions": {
			"targeting": Rect2(0.32, 0.25, 0.36, 0.45),
			"minimap": Rect2(0.020, 0.025, 0.155, 0.245),
			"leader": Rect2(0.190, 0.025, 0.285, 0.056),
			"ammo": Rect2(0.020, 0.300, 0.195, 0.095),
			"weapons": Rect2(0.020, 0.405, 0.195, 0.235),
			"speed": Rect2(0.020, 0.770, 0.148, 0.200),
			"altitude": Rect2(0.832, 0.770, 0.148, 0.200),
		},
	},
	2: {
		"id": "stealth_strike",
		"aircraft_code": "AIR-STX-003",
		"aircraft_label": "STEALTH BOMBER",
		"reticle_style": "stealth_chevron",
		"minimap_style": "stealth_diamond",
		"speed_style": "edge_column",
		"altitude_style": "edge_column",
		"weapon_style": "stealth_strip",
		"ammo_style": "bay_status",
		"leader_style": "stealth_footer",
		"palette": {
			"primary": Color("40e8ff"),
			"secondary": Color("e060ff"),
			"accent": Color("d4f4ff"),
			"alert": Color("ff3366"),
			"warn": Color("ffaa22"),
			"friendly": Color("33ffbb"),
			"backing": Color(0.02, 0.02, 0.05, 0.76),
		},
		"regions": {
			"targeting": Rect2(0.32, 0.25, 0.36, 0.45),
			"speed": Rect2(0.020, 0.170, 0.115, 0.350),
			"altitude": Rect2(0.865, 0.355, 0.115, 0.350),
			"minimap": Rect2(0.020, 0.540, 0.145, 0.240),
			"leader": Rect2(0.335, 0.908, 0.330, 0.064),
			"ammo": Rect2(0.765, 0.730, 0.215, 0.090),
			"weapons": Rect2(0.765, 0.830, 0.215, 0.140),
		},
	},
	3: {
		"id": "interceptor_fighter",
		"aircraft_code": "AIR-JET-001",
		"aircraft_label": "INTERCEPTOR",
		"reticle_style": "fighter_boresight",
		"minimap_style": "tws_circle",
		"speed_style": "ladder_tape",
		"altitude_style": "ladder_tape",
		"weapon_style": "fighter_tabs",
		"ammo_style": "fighter_ordnance",
		"leader_style": "top_bar",
		"palette": {
			"primary": Color("55ff99"),
			"secondary": Color("40d8ff"),
			"accent": Color("c8ffe0"),
			"alert": Color("ff3b30"),
			"warn": Color("ffb833"),
			"friendly": Color("44ff77"),
			"backing": Color(0.01, 0.05, 0.04, 0.76),
		},
		"regions": {
			"targeting": Rect2(0.32, 0.25, 0.36, 0.45),
			"leader": Rect2(0.335, 0.014, 0.330, 0.048),
			"speed": Rect2(0.185, 0.290, 0.105, 0.380),
			"altitude": Rect2(0.710, 0.340, 0.105, 0.360),
			"ammo": Rect2(0.020, 0.720, 0.165, 0.096),
			"weapons": Rect2(0.020, 0.828, 0.165, 0.144),
			"minimap": Rect2(0.815, 0.715, 0.165, 0.255),
		},
	},
	4: {
		"id": "foxbat_interceptor",
		"aircraft_code": "MIG-25",
		"aircraft_label": "FOXBAT",
		"reticle_style": "fighter_boresight",
		"minimap_style": "tws_circle",
		"speed_style": "ladder_tape",
		"altitude_style": "ladder_tape",
		"weapon_style": "fighter_tabs",
		"ammo_style": "fighter_ordnance",
		"leader_style": "top_bar",
		"palette": {
			"primary": Color("68c8ff"),
			"secondary": Color("ffb84d"),
			"accent": Color("e0f4ff"),
			"alert": Color("ff3b30"),
			"warn": Color("ffb833"),
			"friendly": Color("55ff99"),
			"backing": Color(0.02, 0.04, 0.08, 0.78),
		},
		"regions": {
			"targeting": Rect2(0.32, 0.25, 0.36, 0.45),
			"leader": Rect2(0.335, 0.014, 0.330, 0.048),
			"speed": Rect2(0.185, 0.290, 0.105, 0.380),
			"altitude": Rect2(0.710, 0.340, 0.105, 0.360),
			"ammo": Rect2(0.020, 0.720, 0.165, 0.096),
			"weapons": Rect2(0.020, 0.828, 0.165, 0.144),
			"minimap": Rect2(0.815, 0.715, 0.165, 0.255),
		},
	},
	5: {
		"id": "dragon_hunter",
		"aircraft_code": "J-10",
		"aircraft_label": "DRAGON",
		"reticle_style": "fighter_boresight",
		"minimap_style": "tws_circle",
		"speed_style": "ladder_tape",
		"altitude_style": "ladder_tape",
		"weapon_style": "fighter_tabs",
		"ammo_style": "fighter_ordnance",
		"leader_style": "top_bar",
		"palette": {
			"primary": Color("ffbe44"),
			"secondary": Color("ff5c44"),
			"accent": Color("fff2cc"),
			"alert": Color("ff3333"),
			"warn": Color("ffaa22"),
			"friendly": Color("44e5a0"),
			"backing": Color(0.06, 0.03, 0.02, 0.78),
		},
		"regions": {
			"targeting": Rect2(0.32, 0.25, 0.36, 0.45),
			"leader": Rect2(0.335, 0.014, 0.330, 0.048),
			"speed": Rect2(0.185, 0.290, 0.105, 0.380),
			"altitude": Rect2(0.710, 0.340, 0.105, 0.360),
			"ammo": Rect2(0.020, 0.720, 0.165, 0.096),
			"weapons": Rect2(0.020, 0.828, 0.165, 0.144),
			"minimap": Rect2(0.815, 0.715, 0.165, 0.255),
		},
	},
}

func _init() -> void:
	name = "CombatHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE

static func get_cockpit_hud_layout(plane_type: int) -> Dictionary:
	var idx: int = clampi(plane_type, 0, 5)
	return COCKPIT_HUD_LAYOUTS[idx].duplicate(true)

func get_last_cockpit_hud_snapshot() -> Dictionary:
	if _last_cockpit_hud_snapshot.is_empty():
		return build_cockpit_hud_snapshot(get_cockpit_feed_data())
	return _last_cockpit_hud_snapshot.duplicate(true)

# ==============================================================================
# PURE / STATIC MATHEMATICAL HELPER METHODS (HEADLESS TESTABLE)
# ==============================================================================

static func project_world_to_screen(camera: Camera3D, world_pos: Vector3, vp_size: Vector2, margin: float = 35.0) -> Dictionary:
	var center := vp_size * 0.5
	if not camera:
		return {
			"screen_pos": center,
			"is_behind": false,
			"is_clamped": false,
			"screen_angle": 0.0,
			"edge_dir": Vector2.UP,
			"clamped_pos": center
		}
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return {
			"screen_pos": Vector2.ZERO,
			"is_behind": false,
			"is_clamped": false,
			"screen_angle": 0.0,
			"edge_dir": Vector2.UP,
			"clamped_pos": Vector2.ZERO
		}

	var is_behind: bool = camera.is_position_behind(world_pos)
	var cam_local: Vector3 = camera.global_transform.affine_inverse() * world_pos

	var dir_2d := Vector2(cam_local.x, -cam_local.y)
	if cam_local.z > 0.0:
		dir_2d = -dir_2d
	dir_2d = dir_2d.normalized() if not dir_2d.is_zero_approx() else Vector2.UP

	var half_box := center - Vector2(margin, margin)
	var sx: float = absf(half_box.x / dir_2d.x) if absf(dir_2d.x) > 1e-6 else 1e9
	var sy: float = absf(half_box.y / dir_2d.y) if absf(dir_2d.y) > 1e-6 else 1e9
	var t: float = minf(sx, sy)
	var clamped_pos: Vector2 = center + dir_2d * t
	var screen_angle: float = atan2(dir_2d.y, dir_2d.x)

	if vp_size.x <= margin * 2.0 or vp_size.y <= margin * 2.0:
		return {
			"screen_pos": center,
			"is_behind": is_behind,
			"is_clamped": true,
			"screen_angle": screen_angle,
			"edge_dir": dir_2d,
			"clamped_pos": center
		}

	if is_behind:
		return {
			"screen_pos": clamped_pos,
			"is_behind": true,
			"is_clamped": true,
			"screen_angle": screen_angle,
			"edge_dir": dir_2d,
			"clamped_pos": clamped_pos
		}

	var raw_screen_pos: Vector2 = camera.unproject_position(world_pos)
	if camera.is_inside_tree():
		var vp := camera.get_viewport()
		if vp:
			var cam_vp_size := vp.get_visible_rect().size
			if cam_vp_size.x > 0.0 and cam_vp_size.y > 0.0 and not cam_vp_size.is_equal_approx(vp_size):
				raw_screen_pos = Vector2(
					raw_screen_pos.x * (vp_size.x / cam_vp_size.x),
					raw_screen_pos.y * (vp_size.y / cam_vp_size.y)
				)
	var margin_rect := Rect2(Vector2(margin, margin), vp_size - Vector2(margin * 2.0, margin * 2.0))
	var is_clamped: bool = not margin_rect.has_point(raw_screen_pos)

	return {
		"screen_pos": clamped_pos if is_clamped else raw_screen_pos,
		"is_behind": false,
		"is_clamped": is_clamped,
		"screen_angle": screen_angle if is_clamped else 0.0,
		"edge_dir": dir_2d,
		"clamped_pos": clamped_pos
	}

func _is_team_mode() -> bool:
	return active_game_mode == 1 or active_game_mode == 3 or active_game_mode == 4

static func evaluate_target_diamond(has_los: bool, distance: float) -> Dictionary:
	var size_px: float = clampf(32.0 - (distance / 1000.0) * 18.0, 14.0, 32.0)
	var style: String = "solid" if has_los else "dashed"
	var dist_ft: float = distance * 3.28084
	var range_text: String = ("%.1f MI" % (dist_ft / 5280.0)) if dist_ft >= 5280.0 else ("%d FT" % roundi(dist_ft))
	return {
		"has_los": has_los,
		"style": style,
		"range_text": range_text,
		"size_px": size_px
	}

static func calculate_lead_point(shooter_pos: Vector3, target_pos: Vector3, target_vel: Vector3, projectile_speed: float) -> Vector3:
	var lead := CombatManagerRef.calculate_lead_intercept(shooter_pos, target_pos, target_vel, projectile_speed)
	return target_pos + target_vel * minf(2.5, lead.time_to_hit)

static func gunnery_pose(visual: Dictionary, node: Node3D) -> Transform3D:
	# Use the simulation snapshot, not the intentionally trailing visual mesh.
	return Transform3D(visual.get("target_basis", node.global_basis), visual.get("target_position", node.global_position))

static func calculate_lock_ring(lock_state: int, lock_progress: float) -> Dictionary:
	if lock_state <= 0:
		return {
			"visible": false,
			"is_locked": false,
			"start_angle": -PI * 0.5,
			"sweep_angle": 0.0,
			"color": Color(1.0, 0.85, 0.15)
		}
	var is_locked: bool = (lock_state == 2)
	var sweep_angle: float = TAU if is_locked else clampf(lock_progress, 0.0, 1.0) * TAU
	var color: Color = Color(1.0, 0.2, 0.2) if is_locked else Color(1.0, 0.85, 0.15)
	return {
		"visible": true,
		"is_locked": is_locked,
		"start_angle": -PI * 0.5,
		"sweep_angle": sweep_angle,
		"color": color
	}

static func calculate_missile_alert(plane_pos: Vector3, plane_basis: Basis, missile_data: Dictionary) -> Dictionary:
	var m_pos: Vector3 = missile_data.get("pos", missile_data.get("position", Vector3.ZERO))
	var rel_world: Vector3 = m_pos - plane_pos
	var dist: float = rel_world.length()
	var rel_local: Vector3 = plane_basis.inverse() * rel_world
	var bearing: float = atan2(rel_local.x, -rel_local.z)

	var urgency: int = 0
	if dist < 300.0:
		urgency = 2
	elif dist <= 600.0:
		urgency = 1
	else:
		urgency = 0

	var speed: float = float(missile_data.get("speed", 320.0))
	var closing_speed: float = speed
	var tti: float = dist / maxf(1.0, closing_speed)

	return {
		"id": int(missile_data.get("id", 0)),
		"pos": m_pos,
		"bearing": bearing,
		"dist": dist,
		"urgency": urgency,
		"speed": speed,
		"closing_speed": closing_speed,
		"tti": tti
	}

static func evaluate_missile_threats(plane_pos: Vector3, plane_basis: Basis, missiles: Array) -> Array[Dictionary]:
	var alerts: Array[Dictionary] = []
	for m in missiles:
		alerts.append(calculate_missile_alert(plane_pos, plane_basis, m))
	alerts.sort_custom(func(a, b): return a.dist < b.dist)
	return alerts

static func format_telemetry(hp: float, max_hp: float, heat: float, is_overheated: bool, sec_cd: float, sec_max_cd: float, fl_cd: float, fl_max_cd: float) -> Dictionary:
	var hp_percent: float = clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0
	var hp_text: String = "HP: %d/%d (%d%%)" % [roundi(hp), roundi(max_hp), roundi(hp_percent * 100.0)]
	var heat_percent: float = clampf(heat / 100.0, 0.0, 1.0)
	var heat_status_text: String = "OVERHEAT - LOCKOUT" if is_overheated else ("GUN HEAT %d%%" % roundi(heat_percent * 100.0))
	var secondary_ready: bool = sec_cd <= 0.0
	var secondary_progress: float = 1.0 if sec_cd <= 0.0 else clampf(1.0 - (sec_cd / maxf(0.001, sec_max_cd)), 0.0, 1.0)
	var flare_ready: bool = fl_cd <= 0.0
	var flare_progress: float = 1.0 if fl_cd <= 0.0 else clampf(1.0 - (fl_cd / maxf(0.001, fl_max_cd)), 0.0, 1.0)

	return {
		"hp": hp,
		"max_hp": max_hp,
		"hp_percent": hp_percent,
		"hp_text": hp_text,
		"gun_heat": heat,
		"heat_percent": heat_percent,
		"is_overheated": is_overheated,
		"heat_status_text": heat_status_text,
		"secondary_cooldown": sec_cd,
		"secondary_ready": secondary_ready,
		"secondary_progress": secondary_progress,
		"flare_cooldown": fl_cd,
		"flare_ready": flare_ready,
		"flare_progress": flare_progress
	}

static func format_diegetic_radar_contacts(player_pos: Vector3, player_basis: Basis, raw_contacts: Dictionary, radar_range: float = 2000.0, lock_target_id: int = 0) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	var inv_basis: Basis = player_basis.inverse()
	for id in raw_contacts:
		var data: Dictionary = raw_contacts[id]
		if bool(data.get("is_stealth", false)):
			continue
		var c_pos: Vector3 = data.get("pos", data.get("target_position", Vector3.ZERO))
		var rel_world: Vector3 = c_pos - player_pos
		var dist: float = rel_world.length()
		if dist > radar_range:
			continue
		var local_pos: Vector3 = inv_basis * rel_world
		var alt_delta: float = c_pos.y - player_pos.y
		var altitude_band: String = "LEVEL"
		if alt_delta > 30.0:
			altitude_band = "ABOVE"
		elif alt_delta < -30.0:
			altitude_band = "BELOW"

		var is_locked: bool = bool(data.get("is_locked", false)) or (lock_target_id > 0 and int(id) == lock_target_id)
		contacts.append({
			"id": int(id),
			"local_pos": local_pos,
			"distance": dist,
			"alt_delta": alt_delta,
			"altitude_band": altitude_band,
			"is_hostile": bool(data.get("is_hostile", true)),
			"is_locked": is_locked
		})
	return contacts

# ==============================================================================
# PER-FRAME UPDATE & DATA PACKAGING
# ==============================================================================

static func _valid_node3d(visual: Dictionary) -> Node3D:
	var raw: Variant = visual.get("node")
	return raw as Node3D if is_instance_valid(raw) else null

func mark_enemy_spotted(pid: int, duration: float = REALISM_SPOT_DURATION) -> void:
	realism_spotted_timers[pid] = maxf(float(realism_spotted_timers.get(pid, 0.0)), duration)
	realism_spot_progress[pid] = 0.0

func clear_realism_spots() -> void:
	realism_spot_progress.clear()
	realism_spotted_timers.clear()
	external_spotted_ids.clear()

func is_enemy_spotted_in_realism(pid: int) -> bool:
	if active_game_mode != 3:
		return true
	return float(realism_spotted_timers.get(pid, 0.0)) > 0.0 or float(external_spotted_ids.get(pid, 0.0)) > 0.0

func _update_realism_spotting(player_pos: Vector3, player_basis: Basis, delta: float) -> void:
	if active_game_mode != 3 or delta <= 0.0:
		return
	var local_team: int = int(local_visual_ref.get("team", 0))
	var plane_fwd: Vector3 = (-player_basis.z).normalized()
	var expired: Array = []
	for sid in realism_spotted_timers:
		var rem: float = float(realism_spotted_timers[sid]) - delta
		var dead_or_missing: bool = (not visuals_ref.has(sid)) or bool(visuals_ref[sid].get("destroyed", false))
		if rem <= 0.0 or dead_or_missing:
			expired.append(sid)
		else:
			realism_spotted_timers[sid] = rem
	for sid in expired:
		realism_spotted_timers.erase(sid)
		realism_spot_progress.erase(sid)

	for pid in visuals_ref:
		if pid == local_id:
			continue
		var v: Dictionary = visuals_ref[pid]
		if v.get("destroyed", false):
			realism_spot_progress.erase(pid)
			continue
		var is_ally: bool = (local_team > 0 and int(v.get("team", 0)) == local_team)
		if is_ally:
			continue
		var tn := _valid_node3d(v)
		var tp: Vector3 = tn.global_position if tn else v.get("target_position", Vector3.ZERO)
		var to_e: Vector3 = tp - player_pos
		var dist: float = to_e.length()
		var has_los: bool = bool(target_los_cache.get(pid, true)) if use_cached_los else true
		var in_sight := false
		if has_los and dist > 1.0 and dist <= REALISM_SPOT_MAX_DIST:
			var dir_to_e: Vector3 = to_e / dist
			var flying_at_enemy: bool = plane_fwd.dot(dir_to_e) >= REALISM_SPOT_CONE_COS
			var enemy_basis: Basis = tn.global_basis if tn else v.get("target_basis", Basis.IDENTITY)
			var enemy_fwd: Vector3 = (-enemy_basis.z).normalized()
			var in_enemy_path: bool = enemy_fwd.dot(-dir_to_e) >= REALISM_SPOT_CONE_COS
			in_sight = flying_at_enemy or in_enemy_path
		if in_sight:
			if is_enemy_spotted_in_realism(pid):
				realism_spotted_timers[pid] = maxf(float(realism_spotted_timers.get(pid, 0.0)), REALISM_SPOT_DURATION)
			else:
				var prog: float = float(realism_spot_progress.get(pid, 0.0)) + delta
				if prog >= REALISM_SPOT_TIME:
					mark_enemy_spotted(pid, REALISM_SPOT_DURATION)
				else:
					realism_spot_progress[pid] = prog
		else:
			var prog_d: float = float(realism_spot_progress.get(pid, 0.0)) - delta * 0.6
			if prog_d <= 0.0:
				realism_spot_progress.erase(pid)
			else:
				realism_spot_progress[pid] = prog_d

	if wso_mode and not wso_state_ref.is_empty():
		var des_tid: int = int(wso_state_ref.get("designate_target_id", 0))
		if des_tid > 0 and bool(wso_state_ref.get("designate_active", false)):
			mark_enemy_spotted(des_tid, REALISM_SPOT_DURATION)

func update_hud(camera: Camera3D, local_player_id: int, local_visual: Dictionary, all_visuals: Dictionary, projectiles: Array, mouse_aim: RefCounted, in_first_person: bool, delta: float, primary_muzzle: Vector3 = Vector3.INF) -> void:
	_primary_muzzle = primary_muzzle
	camera_ref = camera
	local_id = local_player_id
	local_visual_ref = local_visual
	visuals_ref = all_visuals
	projectiles_ref = projectiles
	mouse_aim_ref = mouse_aim
	first_person = in_first_person
	time_elapsed += delta

	var local_node := _valid_node3d(local_visual)
	var player_pos: Vector3 = local_node.global_position if local_node else local_visual.get("target_position", Vector3.ZERO)
	if delta > 0.0001 and _has_prev_pos_y:
		var raw_vsi: float = (player_pos.y - _prev_pos_y) / delta
		_vsi_fallback = lerpf(_vsi_fallback, raw_vsi, clampf(delta * 8.0, 0.0, 1.0))
	_prev_pos_y = player_pos.y
	_has_prev_pos_y = true

	# Track exact target velocities (prefer physics/snapshot velocity over render-frame finite diff to avoid spikes)
	if delta > 0.0001:
		for pid in visuals_ref:
			if pid == local_id:
				continue
			var tv: Dictionary = visuals_ref[pid]
			var tn := _valid_node3d(tv)
			var tp: Vector3 = tn.global_position if tn else tv.get("target_position", Vector3.ZERO)
			var synced_vel: Vector3 = tv.get("target_velocity", tv.get("velocity", Vector3.ZERO))
			if tv.has("target_velocity") or tv.has("velocity"):
				_target_velocities[pid] = synced_vel
			elif tn and is_instance_valid(tn) and float(tv.get("speed", 0.0)) > 1.0:
				_target_velocities[pid] = -tn.global_basis.z * float(tv.get("speed", 0.0))
			elif _prev_target_positions.has(pid):
				var raw_vel: Vector3 = (tp - Vector3(_prev_target_positions[pid])) / delta
				if raw_vel.length() < 600.0:
					var prev_v: Vector3 = _target_velocities.get(pid, raw_vel)
					_target_velocities[pid] = prev_v.lerp(raw_vel, clampf(delta * 12.0, 0.0, 1.0))
			_prev_target_positions[pid] = tp

	var player_basis: Basis = local_node.global_basis if local_node else local_visual.get("target_basis", Basis.IDENTITY)
	_update_realism_spotting(player_pos, player_basis, delta)
	var feed := get_cockpit_feed_data()
	_last_cockpit_hud_snapshot = build_cockpit_hud_snapshot(feed)
	queue_redraw()

func _build_weapon_and_ammo_data(plane_type: int, sel_wpn: int, heat: float, is_ovr: bool, sec_cd: float, sec_max_cd: float, fl_cd: float, m_chg: int, m_rfl: float) -> Dictionary:
	var arche_idx: int = clampi(plane_type, 0, 5)
	var cfg: Dictionary = CombatManagerRef.ARCHETYPE_CONFIGS.get(arche_idx, CombatManagerRef.ARCHETYPE_CONFIGS[0])
	var guns_cfg: Dictionary = cfg.get("guns", {})
	var cannons_cfg: Dictionary = cfg.get("cannons", {})
	var missiles_cfg: Dictionary = cfg.get("missiles", {})

	var gun_name: String = str(guns_cfg.get("name", "20mm Light MG"))
	var cannon_name: String = str(cannons_cfg.get("name", "30mm Cannon"))
	var sec_name: String = str(missiles_cfg.get("name", "AAM-1"))

	var gun_hps: float = maxf(0.1, float(guns_cfg.get("heat_per_shot", 2.0)))
	var cannon_hps: float = maxf(0.1, float(cannons_cfg.get("heat_per_shot", 6.5)))
	var gun_max_shots: int = int(floor(100.0 / gun_hps))
	var cannon_max_shots: int = int(floor(100.0 / cannon_hps))
	var gun_shots_rem: int = 0 if is_ovr else int(floor(maxf(0.0, 100.0 - heat) / gun_hps))
	var cannon_shots_rem: int = 0 if is_ovr else int(floor(maxf(0.0, 100.0 - heat) / cannon_hps))

	var sec_ready: bool = sec_cd <= 0.0
	var sec_ammo_str := ""
	var sec_ready_flag := sec_ready
	var sec_max_charges: int = 2
	if arche_idx == 1:
		var salvo_max: int = int(missiles_cfg.get("salvo_count", 4))
		sec_max_charges = salvo_max
		sec_ammo_str = "%d/%d" % [salvo_max, salvo_max] if sec_ready else "0/%d %.1fs" % [salvo_max, sec_cd]
	elif arche_idx == 2:
		sec_max_charges = 1
		sec_ammo_str = "1/1" if sec_ready else "0/1 %.1fs" % sec_cd
	else:
		sec_max_charges = int(missiles_cfg.get("max_charges", 2))
		sec_ready_flag = sec_ready and m_chg > 0
		sec_ammo_str = "%d/%d" % [m_chg, sec_max_charges]
		if not sec_ready:
			sec_ammo_str += " %.1fs" % sec_cd
		elif m_chg < sec_max_charges:
			sec_ammo_str += " +1 in %.1fs" % m_rfl

	var fl_ready: bool = fl_cd <= 0.0
	var fl_count: int = int(cfg.get("utility", {}).get("count", 3))
	var fl_rem: int = fl_count if fl_ready else 0
	var fl_str: String = "%d/%d RDY" % [fl_rem, fl_count] if fl_ready else "0/%d %.1fs" % [fl_count, fl_cd]

	var pri_slot: int = CombatManagerRef.get_primary_slot(arche_idx)
	var is_realism: bool = bool(local_visual_ref.get("realism_mode", false))
	var pri_is_cannon: bool = (pri_slot == 1)
	var pri_label: String = "CANNONS" if pri_is_cannon else "GUNS"
	var pri_name: String = cannon_name if pri_is_cannon else gun_name
	var pri_max_shots: int = cannon_max_shots if pri_is_cannon else gun_max_shots
	var pri_shots_rem: int = cannon_shots_rem if pri_is_cannon else gun_shots_rem
	var pri_ammo_summary: String = "OVR" if is_ovr else "%d/%d" % [pri_shots_rem, pri_max_shots]
	var pri_ready: bool = not is_ovr
	if is_realism:
		var ma: int = int(local_visual_ref.get("mag_ammo", 100))
		var ra: int = int(local_visual_ref.get("reserve_ammo", 400))
		var rl: float = float(local_visual_ref.get("reload_timer", 0.0))
		pri_ammo_summary = "RLD %.1fs" % rl if rl > 0.0 else "%d+%d" % [ma, ra]
		pri_ready = (rl <= 0.0 and ma > 0)
		var fl_chg: int = int(local_visual_ref.get("flare_charges", 4))
		var fl_max: int = int(local_visual_ref.get("max_flare_charges", 4))
		fl_rem = fl_chg
		fl_count = fl_max
		fl_str = "%d/%d" % [fl_chg, fl_max]
		fl_ready = (fl_cd <= 0.0 and fl_chg > 0)
		if fl_chg > 0 and fl_cd > 0.0:
			fl_str += " %.1fs" % fl_cd
		sec_max_charges = maxi(1, int(local_visual_ref.get("max_missile_charges", sec_max_charges)))
		sec_ammo_str = "%d/%d" % [m_chg, sec_max_charges]
		if m_chg > 0 and sec_cd > 0.0:
			sec_ammo_str += " %.1fs" % sec_cd
		sec_ready_flag = (sec_cd <= 0.0 and m_chg > 0)

	var slots: Array[Dictionary] = [
		{
			"slot": pri_slot,
			"key": "1",
			"label": pri_label,
			"name": pri_name,
			"ammo_summary": pri_ammo_summary,
			"active": (sel_wpn != 2),
			"ready": pri_ready,
		},
		{
			"slot": 2,
			"key": "2",
			"label": "MISSILES",
			"name": sec_name,
			"ammo_summary": sec_ammo_str,
			"active": (sel_wpn == 2),
			"ready": sec_ready_flag,
		},
	]

	var active_max_shots: int = pri_max_shots
	var active_shots_rem: int = pri_shots_rem
	var active_name: String = sec_name if sel_wpn == 2 else pri_name
	var active_ammo_text := ""
	if sel_wpn == 2:
		active_ammo_text = "%s: %s" % [sec_name.to_upper(), sec_ammo_str]
	elif is_realism:
		var ma2: int = int(local_visual_ref.get("mag_ammo", 100))
		var ms2: int = int(local_visual_ref.get("mag_size", 100))
		var ra2: int = int(local_visual_ref.get("reserve_ammo", 400))
		var rl2: float = float(local_visual_ref.get("reload_timer", 0.0))
		active_ammo_text = "RELOADING %.1fs" % rl2 if rl2 > 0.0 else "%d/%d · RES %d" % [ma2, ms2, ra2]
		if ma2 <= 0 and ra2 <= 0 and rl2 <= 0.0:
			active_ammo_text = "EMPTY · LAND TO REARM"
	else:
		if is_ovr:
			active_ammo_text = "OVERHEAT 0/%d RDS" % active_max_shots
		else:
			active_ammo_text = "%d/%d RDS · HEAT %d%%" % [active_shots_rem, active_max_shots, roundi(heat)]

	return {
		"weapon_slots": slots,
		"ammo": {
			"active_slot": sel_wpn,
			"active_name": active_name,
			"active_ammo_text": active_ammo_text,
			"gun_heat": heat,
			"heat_percent": clampf(heat / 100.0, 0.0, 1.0),
			"is_overheated": is_ovr,
			"shots_remaining": active_shots_rem,
			"max_shots": active_max_shots,
			"missile_charges": m_chg,
			"missile_max_charges": sec_max_charges,
			"missile_refill_timer": m_rfl,
			"secondary_name": sec_name,
			"secondary_ammo_text": sec_ammo_str,
			"secondary_ready": sec_ready_flag,
			"secondary_cooldown": sec_cd,
			"secondary_max_cooldown": sec_max_cd,
			"flare_count": fl_rem,
			"flare_max": fl_count,
			"flare_ready": fl_ready,
			"flare_cooldown": fl_cd,
			"flare_text": fl_str,
		}
	}

func _build_leader_summary() -> Dictionary:
	var leader_name := ""
	var leader_id: int = -1
	var leader_kills: int = 0
	var leader_score: int = 0
	var leader_lap: int = 0
	var leader_gate: int = 0
	var leader_time: float = 0.0
	var is_local := false
	var mode: int = active_game_mode
	var total_gates: int = maxi(1, course_gates.size())
	var t1_score: int = 0
	var t2_score: int = 0
	var score_delta: int = 0
	var kills_delta: int = 0
	var gate_delta: int = 0
	var has_delta := false

	if not match_leader.is_empty():
		leader_name = str(match_leader.get("name", "Unknown"))
		leader_id = int(match_leader.get("id", -1))
		leader_kills = int(match_leader.get("kills", 0))
		leader_score = int(match_leader.get("score", leader_kills * 100))
		leader_lap = int(match_leader.get("lap", 0))
		leader_gate = int(match_leader.get("gate", 0))
		leader_time = float(match_leader.get("time", 0.0))
		is_local = bool(match_leader.get("is_local_leader", leader_id == local_id))
		mode = int(match_leader.get("mode", active_game_mode))
		total_gates = maxi(1, int(match_leader.get("total_gates", total_gates)))
		t1_score = int(match_leader.get("team_1_score", 0))
		t2_score = int(match_leader.get("team_2_score", 0))
		if match_leader.has("score_delta"):
			has_delta = true
			score_delta = int(match_leader.get("score_delta", 0))
			kills_delta = int(match_leader.get("kills_delta", 0))
			gate_delta = int(match_leader.get("gate_delta", 0))
	else:
		var entries: Array[Dictionary] = []
		var local_entry: Dictionary = {}
		for pid in visuals_ref:
			var v: Dictionary = visuals_ref[pid]
			var k: int = int(v.get("kills", v.get("kl", 0)))
			var a: int = int(v.get("assists", v.get("ast", 0)))
			var dt: int = int(v.get("deaths", v.get("dt", 0)))
			var s: int = k * 100 + a * 50
			var lp: int = int(v.get("lap", v.get("lp", 0)))
			var gt: int = int(v.get("gate", v.get("g", 0)))
			var tm: float = float(v.get("time", 0.0))
			var entry := {
				"id": pid,
				"kills": k,
				"assists": a,
				"deaths": dt,
				"score": s,
				"lap": lp,
				"gate": gt,
				"time": tm,
				"visual": v,
			}
			entries.append(entry)
			if pid == local_id:
				local_entry = entry
		if not entries.is_empty():
			if mode == 2:
				entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					if a.lap != b.lap:
						return a.lap > b.lap
					if a.gate != b.gate:
						return a.gate > b.gate
					return a.time < b.time
				)
			else:
				entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					if a.score != b.score:
						return a.score > b.score
					if a.kills != b.kills:
						return a.kills > b.kills
					return a.deaths < b.deaths
				)
			var best := entries[0]
			var best_id: int = int(best.id)
			if best_id > 0:
				leader_id = best_id
				leader_kills = int(best.kills)
				leader_score = int(best.score)
				leader_lap = int(best.lap)
				leader_gate = int(best.gate)
				leader_time = float(best.time)
				is_local = (best_id == local_id)
				var bv: Dictionary = best.visual
				leader_name = str(bv.get("pilot_name", "Bot %02d" % (best_id - 100) if bool(bv.get("is_bot", best_id >= 100)) else ("Player %d" % best_id)))
				if is_local:
					leader_name += " (You)"
				if entries.size() > 1:
					var cmp := entries[1] if is_local else (local_entry if not local_entry.is_empty() else entries[1])
					has_delta = true
					score_delta = leader_score - int(cmp.score)
					kills_delta = leader_kills - int(cmp.kills)
					var best_prog := leader_lap * total_gates + leader_gate
					var cmp_prog := int(cmp.lap) * total_gates + int(cmp.gate)
					gate_delta = best_prog - cmp_prog

	var delta_text := ""
	var display_text := ""
	if leader_name.is_empty():
		display_text = "STANDBY — NO LEADER"
	elif mode == 2:
		if has_delta and gate_delta != 0:
			delta_text = "+%dG" % gate_delta if is_local else "-%dG" % absi(gate_delta)
		if is_local:
			display_text = "★ YOU LEAD · L%d G%d/%d · %.1fs%s" % [leader_lap + 1, leader_gate + 1, total_gates, leader_time, (" (%s)" % delta_text) if not delta_text.is_empty() else ""]
		else:
			display_text = "★ LDR: %s · L%d G%d/%d · %.1fs%s" % [leader_name, leader_lap + 1, leader_gate + 1, total_gates, leader_time, (" (%s)" % delta_text) if not delta_text.is_empty() else ""]
	else:
		if has_delta and score_delta != 0:
			delta_text = "+%d" % score_delta if is_local else "-%d" % absi(score_delta)
		var tdm_str := " · B%d/R%d" % [t1_score, t2_score] if mode == 1 or mode == 3 else ""
		if is_local:
			display_text = "★ YOU LEAD · %dK · %d PTS%s%s" % [leader_kills, leader_score, (" (%s)" % delta_text) if not delta_text.is_empty() else "", tdm_str]
		else:
			display_text = "★ LDR: %s · %dK (%d)%s%s" % [leader_name, leader_kills, leader_score, (" [%s]" % delta_text) if not delta_text.is_empty() else "", tdm_str]

	return {
		"mode": mode,
		"id": leader_id,
		"name": leader_name,
		"kills": leader_kills,
		"score": leader_score,
		"lap": leader_lap,
		"gate": leader_gate,
		"time": leader_time,
		"total_gates": total_gates,
		"score_delta": score_delta,
		"kills_delta": kills_delta,
		"gate_delta": gate_delta,
		"delta_text": delta_text,
		"is_local_leader": is_local,
		"team_1_score": t1_score,
		"team_2_score": t2_score,
		"display_text": display_text,
	}

func get_cockpit_feed_data() -> Dictionary:
	var local_node := _valid_node3d(local_visual_ref)
	var player_pos: Vector3 = local_node.global_position if local_node else local_visual_ref.get("target_position", Vector3.ZERO)
	var player_basis: Basis = local_node.global_basis if local_node else local_visual_ref.get("target_basis", Basis.IDENTITY)
	var speed: float = float(local_visual_ref.get("speed", 0.0))
	var plane_type: int = clampi(int(local_visual_ref.get("type", 0)), 0, 5)
	var local_team: int = int(local_visual_ref.get("team", 0))

	# Target Locking
	var lock_state: int = int(local_visual_ref.get("lock_state", 0))
	var lock_target_id: int = int(local_visual_ref.get("lock_target_id", 0))
	var lock_progress: float = float(local_visual_ref.get("lock_progress", 0.0))
	var target_rel_dir := Vector3.FORWARD
	var target_dist := 0.0
	var has_los := false

	if lock_target_id > 0 and visuals_ref.has(lock_target_id):
		var tgt_v: Dictionary = visuals_ref[lock_target_id]
		var tgt_node := _valid_node3d(tgt_v)
		var tgt_pos: Vector3 = tgt_node.global_position if tgt_node else tgt_v.get("target_position", Vector3.ZERO)
		var to_tgt: Vector3 = tgt_pos - player_pos
		target_dist = to_tgt.length()
		if target_dist > 0.001:
			target_rel_dir = player_basis.inverse() * to_tgt.normalized()
		has_los = not bool(local_visual_ref.get("occluded", false))

	# Format Raw Contacts
	var raw_contacts: Dictionary = {}
	for pid in visuals_ref:
		if pid == local_id:
			continue
		var v: Dictionary = visuals_ref[pid]
		if v.get("destroyed", false):
			continue
		var node := _valid_node3d(v)
		var pos: Vector3 = node.global_position if node else v.get("target_position", Vector3.ZERO)
		var is_stealth: bool = int(v.get("type", 0)) == 2
		var is_ally: bool = (_is_team_mode() and local_team > 0 and int(v.get("team", 0)) == local_team)
		if not is_ally and not is_enemy_spotted_in_realism(pid):
			continue
		if not is_ally and time_elapsed < radar_jammed_until:
			continue
		raw_contacts[pid] = {
			"pos": pos,
			"is_stealth": is_stealth,
			"is_hostile": not is_ally,
			"is_locked": (lock_target_id > 0 and int(pid) == lock_target_id)
		}
	var radar_contacts: Array[Dictionary] = format_diegetic_radar_contacts(player_pos, player_basis, raw_contacts, 2000.0, lock_target_id)

	# Format Incoming Missiles
	var missile_candidates: Array = []
	for p in projectiles_ref:
		var p_t: int = int(p.get("type", 0))
		if (p_t == 1 or p_t == 5) and int(p.get("target_id", 0)) == local_id:
			if not bool(p.get("tracking_lost", false)) and not bool(p.get("decoyed", false)):
				missile_candidates.append({
					"id": int(p.get("id", 0)),
					"pos": p.get("position", Vector3.ZERO),
					"speed": float(p.get("speed", 320.0))
				})
	var warnings_list: Array[Dictionary] = evaluate_missile_threats(player_pos, player_basis, missile_candidates)
	missile_threats = warnings_list
	var top_threat: Dictionary = warnings_list[0] if not warnings_list.is_empty() else {}

	# Secondary weapon name & cooldown based on type
	var sec_name := "AAM-1 HEAT"
	var sec_max_cd := 6.0
	if plane_type == 1:
		sec_name = "ROCKET POD"
		sec_max_cd = 4.0
	elif plane_type == 2:
		sec_name = "HEAVY BOMB"
		sec_max_cd = 8.0

	var hp: float = float(local_visual_ref.get("hp", 100.0))
	var max_hp: float = float(local_visual_ref.get("max_hp", 100.0))
	var heat: float = float(local_visual_ref.get("heat", 0.0))
	var is_ovr: bool = bool(local_visual_ref.get("is_overheated", false))
	var sec_cd: float = float(local_visual_ref.get("sec_cooldown", 0.0))
	var fl_cd: float = float(local_visual_ref.get("flare_cooldown", 0.0))
	var m_chg: int = int(local_visual_ref.get("missile_charges", local_visual_ref.get("m_chg", 2)))
	var m_rfl: float = float(local_visual_ref.get("missile_refill_timer", local_visual_ref.get("m_rfl", 10.0)))
	var sel_wpn: int = clampi(int(local_visual_ref.get("wpn", local_visual_ref.get("selected_weapon", 0))), 0, 2)
	var fl_max_cd: float = float(CombatManagerRef.ARCHETYPE_CONFIGS.get(plane_type, CombatManagerRef.ARCHETYPE_CONFIGS[0]).get("utility", {}).get("cooldown", 20.0))
	var telemetry_data: Dictionary = format_telemetry(hp, max_hp, heat, is_ovr, sec_cd, sec_max_cd, fl_cd, fl_max_cd)

	telemetry_data["gun_heat"] = heat
	telemetry_data["secondary_cooldown"] = sec_cd
	telemetry_data["flare_cooldown"] = fl_cd
	telemetry_data["missile_charges"] = m_chg
	telemetry_data["missile_refill_timer"] = m_rfl
	telemetry_data["hp"] = hp
	telemetry_data["max_hp"] = max_hp

	var euler := player_basis.get_euler()
	var c_kmh: float = cruise_speed_kmh if cruise_speed_kmh > 1.0 else DEFAULT_CRUISE_KMH[plane_type]
	var m_kmh: float = max_speed_kmh if max_speed_kmh > 1.0 else DEFAULT_MAX_KMH[plane_type]
	var vsi: float = float(local_visual_ref.get("vertical_speed", _vsi_fallback))
	var g_val: float = float(local_visual_ref.get("g_load", 1.0))
	var boosting_val: bool = bool(local_visual_ref.get("boosting", false))
	var braking_val: bool = bool(local_visual_ref.get("braking", false))

	telemetry_data["selected_weapon"] = sel_wpn
	telemetry_data["plane_type"] = plane_type
	telemetry_data["armor_reduction"] = float(CombatManagerRef.ARCHETYPE_CONFIGS.get(plane_type, CombatManagerRef.ARCHETYPE_CONFIGS[0]).get("armor_reduction", 0.0))
	telemetry_data["secondary_name"] = sec_name
	telemetry_data["secondary_max_cooldown"] = sec_max_cd
	telemetry_data["flare_max_cooldown"] = fl_max_cd
	telemetry_data["speed_kmh"] = speed * 3.6
	telemetry_data["cruise_speed_kmh"] = c_kmh
	telemetry_data["max_speed_kmh"] = m_kmh
	telemetry_data["altitude_m"] = player_pos.y
	telemetry_data["vertical_speed_mps"] = vsi
	telemetry_data["g_load"] = g_val
	telemetry_data["aoa_deg"] = float(local_visual_ref.get("aoa_deg", 0.0))
	telemetry_data["g_stamina"] = float(local_visual_ref.get("g_stamina", 1.0))
	telemetry_data["stall_ratio"] = float(local_visual_ref.get("stall_ratio", 0.0))
	telemetry_data["heading_deg"] = fposmod(rad_to_deg(-euler.y), 360.0)
	telemetry_data["pitch_deg"] = rad_to_deg(euler.x)
	telemetry_data["roll_deg"] = rad_to_deg(euler.z)
	telemetry_data["throttle"] = float(local_visual_ref.get("throttle", 0.5))
	telemetry_data["boost"] = float(local_visual_ref.get("boost", 0.0))
	telemetry_data["boosting"] = boosting_val
	telemetry_data["braking"] = braking_val
	telemetry_data["component_damage"] = local_visual_ref.get("component_damage", {})
	telemetry_data["is_twin_engine"] = AirframeDamageRef.is_twin_engine(plane_type)

	var wpn_ammo := _build_weapon_and_ammo_data(plane_type, sel_wpn, heat, is_ovr, sec_cd, sec_max_cd, fl_cd, m_chg, m_rfl)
	telemetry_data.merge(wpn_ammo.ammo, true)
	var leader_summary := _build_leader_summary()
	var minimap_summary := {
		"bounds": map_bounds,
		"ownship_pos": player_pos,
		"ownship_heading_deg": telemetry_data["heading_deg"],
		"active_gate": int(local_visual_ref.get("gate", 0)),
		"gates_count": course_gates.size() if active_game_mode == 2 else 0,
		"contacts_count": radar_contacts.size(),
	}

	return {
		"telemetry": telemetry_data,
		"component_damage": local_visual_ref.get("component_damage", {}),
		"targeting": {
			"lock_state": lock_state,
			"lock_target_id": lock_target_id,
			"lock_progress": lock_progress,
			"target_relative_dir": target_rel_dir,
			"target_distance": target_dist,
			"target_closure_speed": 40.0,
			"has_los": has_los
		},
		"radar_contacts": radar_contacts,
		"warnings": {
			"incoming_missiles_count": warnings_list.size(),
			"incoming_missile_bearing": float(top_threat.get("bearing", 0.0)),
			"incoming_missile_dist": float(top_threat.get("dist", 0.0)),
			"threats": warnings_list
		},
		"ammo": wpn_ammo.ammo,
		"weapon_slots": wpn_ammo.weapon_slots,
		"leader": leader_summary,
		"minimap": minimap_summary,
		"game_mode": active_game_mode,
	}

func build_cockpit_hud_snapshot(feed_data: Dictionary) -> Dictionary:
	var tel: Dictionary = feed_data.get("telemetry", {})
	var tgt: Dictionary = feed_data.get("targeting", {})
	var ammo: Dictionary = feed_data.get("ammo", {})
	var wpn_slots: Array = feed_data.get("weapon_slots", [])
	var leader: Dictionary = feed_data.get("leader", {})
	var minimap: Dictionary = feed_data.get("minimap", {})
	var rdr: Array = feed_data.get("radar_contacts", [])
	var plane_type: int = clampi(int(tel.get("plane_type", 0)), 0, 5)
	var layout: Dictionary = get_cockpit_hud_layout(plane_type)

	var spd_kmh: float = float(tel.get("speed_kmh", 0.0))
	var alt_m: float = float(tel.get("altitude_m", 0.0))
	var vsi: float = float(tel.get("vertical_speed_mps", 0.0))
	var boost_val: float = float(tel.get("boost", 0.0))
	var damage: Dictionary = {}
	var raw_damage: Variant = feed_data.get("component_damage", {})
	if active_game_mode == 3 and raw_damage is Dictionary: # Realism TDM only
		for part in range(6):
			var severity: Variant = raw_damage.get(part, 0.0)
			if (severity is float or severity is int) and is_finite(float(severity)) and severity > 0.0:
				damage[part] = minf(float(severity), 1.0)

	return {
		"plane_type": plane_type,
		"layout_id": str(layout.get("id", "")),
		"first_person": first_person,
		"component_damage": damage,
		"targeting": {
			"reticle_style": str(layout.get("reticle_style", "")),
			"lock_state": int(tgt.get("lock_state", 0)),
			"lock_target_id": int(tgt.get("lock_target_id", 0)),
			"lock_progress": float(tgt.get("lock_progress", 0.0)),
			"has_los": bool(tgt.get("has_los", false)),
			"target_distance": float(tgt.get("target_distance", 0.0)),
			"contacts_count": rdr.size(),
		},
		"minimap": {
			"style": str(layout.get("minimap_style", "")),
			"bounds": minimap.get("bounds", map_bounds),
			"active_gate": int(minimap.get("active_gate", 0)),
			"gates_count": int(minimap.get("gates_count", course_gates.size())),
			"ownship_pos": minimap.get("ownship_pos", Vector3.ZERO),
			"ownship_heading_deg": float(minimap.get("ownship_heading_deg", 0.0)),
			"contacts_count": rdr.size(),
		},
		"ammo": ammo.duplicate(true),
		"weapons": {
			"style": str(layout.get("weapon_style", "")),
			"selected_slot": int(tel.get("selected_weapon", 0)),
			"slots": wpn_slots.duplicate(true),
		},
		"leader": leader.duplicate(true),
		"flight_readout": _flight_readout(tel),
		"warnings": feed_data.get("warnings", {}),
		"altitude": {
			"style": str(layout.get("altitude_style", "")),
			"altitude_m": alt_m,
			"altitude_ft": alt_m * 3.28084,
			"vertical_speed_mps": vsi,
			"vertical_speed_fps": vsi * 3.28084,
			"formatted": "%d FT" % roundi(alt_m * 3.28084),
		},
		"speed": {
			"style": str(layout.get("speed_style", "")),
			"speed_kmh": spd_kmh,
			"speed_mph": spd_kmh * 0.621371,
			"speed_kt": roundi(spd_kmh * 0.539957),
			"throttle": float(tel.get("throttle", 0.5)),
			"boost": boost_val,
			"boost_percent": roundi(boost_val * 100.0),
			"boosting": bool(tel.get("boosting", false)),
			"braking": bool(tel.get("braking", false)),
			"cruise_speed_kmh": float(tel.get("cruise_speed_kmh", DEFAULT_CRUISE_KMH[plane_type])),
			"max_speed_kmh": float(tel.get("max_speed_kmh", DEFAULT_MAX_KMH[plane_type])),
			"formatted": "%d MPH" % roundi(spd_kmh * 0.621371),
		},
	}

# ==============================================================================
# SCREEN-SPACE 2D DRAWING IN _draw()
# ==============================================================================

func _flight_readout(tel: Dictionary) -> Array[String]:
	var match_line: String
	if active_game_mode == 2:
		match_line = "LAP %d   ·   GATE %d/%d   ·   %.1f S" % [int(local_visual_ref.get("lap", 0)) + 1, mini(int(local_visual_ref.get("gate", 0)) + 1, course_gates.size()), course_gates.size(), float(local_visual_ref.get("time", 0.0))]
	else:
		var seconds := int(match_clock)
		match_line = "%02d:%02d   ·   K %d  A %d  D %d   ·   %s" % [int(seconds / 60.0), seconds % 60, int(local_visual_ref.get("kills", 0)), int(local_visual_ref.get("assists", 0)), int(local_visual_ref.get("deaths", 0)), match_mode_name]
	if winner_id > 0:
		match_line += "   ·   WINNER #%d" % winner_id
	var flight_line := "HDG %03d°  ·  PITCH %+.0f°  ·  BANK %+.0f°  ·  %.1f G  ·  AoA %+.0f°  ·  M %.2f" % [roundi(float(tel.get("heading_deg", 0.0))) % 360, float(tel.get("pitch_deg", 0.0)), float(tel.get("roll_deg", 0.0)), float(tel.get("g_load", 1.0)), float(tel.get("aoa_deg", 0.0)), float(tel.get("speed_kmh", 0.0)) / 1225.0]
	var systems_line := "POWER %d%%   ·   BOOST %d%%   ·   ARMOR %d%%%s" % [roundi(float(tel.get("throttle", 0.0)) * 100.0), roundi(float(tel.get("boost", 0.0)) * 100.0), roundi(float(tel.get("armor_reduction", 0.0)) * 100.0), "   ·   AIRBRAKE" if tel.get("braking", false) else ("   ·   AFTERBURNER" if tel.get("boosting", false) else "")]
	return [match_line, flight_line, systems_line]

func _draw() -> void:
	if not is_instance_valid(camera_ref) or local_id <= 0:
		return
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 10.0 or vp_size.y <= 10.0:
		return
	if bool(spectator_hud_state.get("active", false)):
		_draw_spectator_overlay(vp_size)
		_draw_radio_feed(vp_size)
		_draw_perf_badge(vp_size)
		return
	if wso_mode:
		_draw_wso_hud(vp_size)
		var wso_p_id: int = int(wso_state_ref.get("pilot_id", 0))
		var wso_p_node := _valid_node3d(visuals_ref.get(wso_p_id, {})) if wso_p_id > 0 else null
		var wso_p_pos: Vector3 = wso_p_node.global_position if wso_p_node else (camera_ref.global_position if is_instance_valid(camera_ref) else Vector3.ZERO)
		_draw_attack_defend_overlay(wso_p_pos, vp_size, 84.0)
		if active_game_mode == 3:
			_draw_realism_tickets_strip(vp_size, 84.0)
		_draw_radio_feed(vp_size)
		_draw_perf_badge(vp_size)
		return
	if bool(cutscene_hud_state.get("active", false)):
		_draw_service_cutscene_hud(vp_size)
		return
	if bool(death_overlay_state.get("active", false)):
		_draw_death_overlay(vp_size)
		_draw_radio_feed(vp_size)
		_draw_perf_badge(vp_size)
		return
	if not visuals_ref.has(local_id):
		return

	var local_node := _valid_node3d(local_visual_ref)
	if not local_node:
		return
	var plane_pos: Vector3 = local_node.global_position
	var plane_basis: Basis = local_node.global_basis
	var speed: float = float(local_visual_ref.get("speed", 0.0))
	var plane_vel: Vector3 = -plane_basis.z * speed
	var bore_screen := vp_size * 0.5
	var bore_basis: Basis = gunnery_pose(local_visual_ref, local_node).basis
	var bore_origin: Vector3 = gunnery_pose(local_visual_ref, local_node).origin
	var bore_proj := project_world_to_screen(camera_ref, bore_origin - bore_basis.z * 1000.0, vp_size, 20.0)
	if not bore_proj.is_behind and not bore_proj.is_clamped:
		bore_screen = bore_proj.screen_pos

	if bomber_view:
		_draw_bomber_sight(plane_pos, plane_basis, speed, vp_size)
		_draw_attack_defend_overlay(plane_pos, vp_size, 54.0)
		_draw_base_defense_diamonds(plane_pos, vp_size)
		var b_top_y: float = 88.0
		if _has_threat_warning(plane_pos):
			_draw_missile_warning_banner(Vector2(vp_size.x * 0.5, b_top_y), get_cockpit_feed_data().get("warnings", {}))
			b_top_y += 58.0
		_draw_aaa_warning_overlay(vp_size, b_top_y)
		var b_plane_type: int = clampi(int(local_visual_ref.get("type", 0)), 0, 5)
		var b_layout: Dictionary = COCKPIT_HUD_LAYOUTS[b_plane_type]
		var b_snap: Dictionary = _last_cockpit_hud_snapshot
		if b_snap.is_empty() or int(b_snap.get("plane_type", -1)) != b_plane_type:
			b_snap = build_cockpit_hud_snapshot(get_cockpit_feed_data())
			_last_cockpit_hud_snapshot = b_snap
		var b_hp: float = float(local_visual_ref.get("hp", 100.0))
		var b_max_hp: float = float(local_visual_ref.get("max_hp", 100.0))
		if (not b_snap.component_damage.is_empty() or (active_game_mode == 3 and b_max_hp > 0.0 and b_hp < b_max_hp - 0.5)) and not local_visual_ref.get("destroyed", false):
			_draw_damage_widget(vp_size, vp_size.x * 0.5 + 220.0, b_layout, b_snap)
			_draw_component_caution_strip(vp_size, 148.0 if _has_threat_warning(plane_pos) else 92.0, b_snap)
		_draw_gear_indicator(vp_size)
		_draw_damage_indicators(vp_size)
		_draw_radio_feed(vp_size)
		_draw_perf_badge(vp_size)
		if show_controls_help:
			_draw_controls_cheat_sheet(vp_size)
		return

	if not first_person:
		if not bore_proj.is_behind and not bore_proj.is_clamped:
			_draw_boresight(bore_screen)

		if mouse_aim_ref and "virtual_cursor" in mouse_aim_ref:
			var cursor_pos: Vector2 = mouse_aim_ref.virtual_cursor
			_draw_mouse_aim(cursor_pos, bore_screen)
	if not pilot_wso_badge.is_empty():
		_draw_pilot_wso_badge(vp_size)

	var direction: Vector3 = local_visual_ref.get("target_velocity", plane_vel)
	var fpm_proj := project_world_to_screen(camera_ref, plane_pos + (direction.normalized() if direction.length_squared() > 25.0 else -plane_basis.z) * 1000.0, vp_size)
	if not fpm_proj.is_behind and not fpm_proj.is_clamped:
		_draw_flight_path_marker(fpm_proj.screen_pos)

	# Both cameras use the same per-aircraft information panels.
	var plane_type: int = clampi(int(local_visual_ref.get("type", 0)), 0, 5)
	var layout: Dictionary = COCKPIT_HUD_LAYOUTS[plane_type]
	var pal: Dictionary = layout.palette
	var regs: Dictionary = layout.regions
	var snap: Dictionary = _last_cockpit_hud_snapshot
	if snap.is_empty() or int(snap.get("plane_type", -1)) != plane_type:
		snap = build_cockpit_hud_snapshot(get_cockpit_feed_data())
		_last_cockpit_hud_snapshot = snap

	# 0. 1st-Person Canopy Glass Cracks (drawn BEHIND HUD tapes & strictly clipped to upper bubble canopy glass above dashboard!)
	var l_hp_pre: float = float(local_visual_ref.get("hp", 100.0))
	var l_max_hp_pre: float = float(local_visual_ref.get("max_hp", 100.0))
	if first_person and not local_visual_ref.get("destroyed", false):
		var fuse_wear_pre: float = float(snap.component_damage.get(0, 0.0))
		var hp_ratio_pre: float = l_hp_pre / maxf(1.0, l_max_hp_pre)
		if fuse_wear_pre >= 0.45 or hp_ratio_pre <= 0.45:
			_draw_canopy_cracks(vp_size, fuse_wear_pre, hp_ratio_pre)

	# 1. Targeting Overlay (Aircraft-distinct reticle + Cockpit Aim/Stick Indicator + LOS target diamonds + TDM + lock)
	if first_person and not bore_proj.is_behind and not bore_proj.is_clamped:
		_draw_cockpit_reticle(bore_screen, layout, snap)
		_draw_cockpit_aim_indicator(bore_screen, pal)
	_draw_all_target_diamonds(plane_pos, plane_basis, vp_size, pal)

	var leader_rect := _norm_rect(regs.leader, vp_size)
	var readout_y := maxf(68.0, leader_rect.end.y + 6.0) if regs.leader.position.y < 0.1 else 68.0
	if _has_threat_warning(plane_pos):
		_draw_missile_warning_banner(Vector2(vp_size.x * 0.5, readout_y), snap.warnings)
		readout_y += 58.0

	# 2. Speed Widget
	_draw_cockpit_speed_widget(_norm_rect(regs.speed, vp_size), layout, snap)

	# 3. Altitude Widget
	_draw_cockpit_altitude_widget(_norm_rect(regs.altitude, vp_size), layout, snap)

	# 4. Mini-Map Widget
	_draw_cockpit_minimap_widget(_norm_rect(regs.minimap, vp_size), plane_pos, plane_basis, layout, snap)

	# 5. Ammo / Ordnance Widget
	_draw_cockpit_ammo_widget(_norm_rect(regs.ammo, vp_size), layout, snap)

	# 6. Weapon Selection Widget
	_draw_cockpit_weapons_widget(_norm_rect(regs.weapons, vp_size), layout, snap)

	# 7. Current Score Leader Widget
	_draw_cockpit_leader_widget(leader_rect, layout, snap)
	var lines: Array = snap.flight_readout
	var strip := Rect2((vp_size.x - 480.0) * 0.5, readout_y, 480.0, 68.0 if not flight_notice.is_empty() else 52.0)
	draw_rect(strip, COLOR_BACKING)
	var g_abs_hud: float = absf(float(local_visual_ref.get("g_load", 1.0)))
	var stl_hud: float = float(local_visual_ref.get("stall_ratio", 0.0))
	var gst_hud: float = float(local_visual_ref.get("g_stamina", 1.0))
	for i in lines.size():
		var line_col: Color = pal.accent
		if i == 1:
			if g_abs_hud >= 8.5 or gst_hud <= 0.15:
				line_col = Color(1.0, 0.30, 0.25, 0.98)
			elif g_abs_hud >= 6.0 or stl_hud >= 0.42:
				line_col = Color(1.0, 0.78, 0.24, 0.98)
		draw_string(ThemeDB.fallback_font, strip.position + Vector2(0.0, 15.0 + i * 16.0), lines[i], HORIZONTAL_ALIGNMENT_CENTER, strip.size.x, 13, line_col)
	if not flight_notice.is_empty():
		draw_string(ThemeDB.fallback_font, strip.position + Vector2(0.0, 63.0), flight_notice, HORIZONTAL_ALIGNMENT_CENTER, strip.size.x, 12, pal.warn)
	var l_hp: float = float(local_visual_ref.get("hp", 100.0))
	var l_max_hp: float = float(local_visual_ref.get("max_hp", 100.0))
	if (not snap.component_damage.is_empty() or (active_game_mode == 3 and l_max_hp > 0.0 and l_hp < l_max_hp - 0.5)) and not local_visual_ref.get("destroyed", false):
		_draw_damage_widget(vp_size, strip.end.x + 12.0, layout, snap)
	_draw_attack_defend_overlay(plane_pos, vp_size, strip.end.y + 6.0)
	if active_game_mode == 3:
		_draw_realism_tickets_strip(vp_size, strip.end.y + 6.0)
	if time_elapsed < radar_jammed_until:
		var j_rem: float = maxf(0.0, radar_jammed_until - time_elapsed)
		var jw := 280.0
		var jrect := Rect2((vp_size.x - jw) * 0.5, strip.end.y + 34.0, jw, 22.0)
		draw_rect(jrect, Color(0.18, 0.04, 0.02, 0.85))
		draw_rect(jrect, Color(1.0, 0.52, 0.22, 0.90), false, 1.4)
		draw_string(ThemeDB.fallback_font, jrect.position + Vector2(0.0, 15.0), "AWACS DOWN  ·  RADAR JAMMED (%.0fs)" % j_rem, HORIZONTAL_ALIGNMENT_CENTER, jw, 11, Color(1.0, 0.72, 0.36))
	_draw_base_defense_diamonds(plane_pos, vp_size)
	_draw_ils_approach_overlay(plane_pos, plane_basis, vp_size)
	var alert_y: float = strip.end.y + (36.0 if active_game_mode == 4 else 10.0)
	if not local_visual_ref.get("destroyed", false):
		alert_y = _draw_component_caution_strip(vp_size, alert_y, snap)
	_draw_arcade_status_widgets(vp_size)
	_draw_awacs_and_streak_overlays(plane_pos, plane_basis, vp_size, alert_y)
	_draw_gear_indicator(vp_size)

func _draw_realism_tickets_strip(vp_size: Vector2, top_y: float) -> void:
	var b_tk: int = int(realism_tickets.get(1, 16))
	var r_tk: int = int(realism_tickets.get(2, 16))
	var bw := 320.0
	var bh := 22.0
	var rect := Rect2((vp_size.x - bw) * 0.5, top_y, bw, bh)
	draw_rect(rect, Color(0.02, 0.05, 0.09, 0.82))
	draw_rect(rect, Color(0.35, 0.58, 0.78, 0.65), false, 1.2)
	var font := ThemeDB.fallback_font
	var b_col: Color = Color(1.0, 0.36, 0.28) if b_tk <= 3 else Color(0.45, 0.82, 1.0)
	var r_col: Color = Color(1.0, 0.36, 0.28) if r_tk <= 3 else Color(1.0, 0.55, 0.45)
	draw_string(font, rect.position + Vector2(10.0, 15.0), "BLUE TICKETS: %d" % b_tk, HORIZONTAL_ALIGNMENT_LEFT, bw * 0.5 - 10.0, 11, b_col)
	draw_string(font, rect.position + Vector2(bw * 0.5, 15.0), "RED TICKETS: %d" % r_tk, HORIZONTAL_ALIGNMENT_RIGHT, bw * 0.5 - 10.0, 11, r_col)

func _draw_damage_widget(vp_size: Vector2, min_x: float, layout: Dictionary, snap: Dictionary) -> void:
	var zones := AirframeDamageRef.zones(snap.plane_type)
	if zones.is_empty():
		return
	var twin := AirframeDamageRef.is_twin_engine(snap.plane_type)
	var pal: Dictionary = layout.palette
	var damage: Dictionary = snap.component_damage
	var panel := Rect2(0, 0, 320, 222)
	# Keep the card clear of the centered flight strip and the right-hand altitude widget.
	var right := vp_size.x * 0.98
	var scale := minf(1.0, minf(vp_size.y / 720.0, (right - min_x) / panel.size.x))
	if scale <= 0.0:
		return
	draw_set_transform(Vector2(right - panel.size.x * scale, vp_size.y * 0.02), 0.0, Vector2.ONE * scale)
	_draw_cockpit_frame(panel, pal, "fighter")
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(12, 21), "AIRFRAME DAMAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pal.accent)
	draw_string(font, Vector2(172, 21), layout.aircraft_label, HORIZONTAL_ALIGNMENT_RIGHT, 136, 12, pal.secondary)
	for side in [false, true]:
		var view := Rect2(164 if side else 12, 32, 144, 111)
		draw_rect(view, COLOR_SHADOW)
		draw_string(font, view.position + Vector2(6, 14), "SIDE" if side else "TOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pal.accent)
		_draw_damage_projection(Rect2(view.position + Vector2(8, 19), view.size - Vector2(16, 25)), zones, damage, side, twin)
	var labels := ["FUSELAGE", "L WING", "R WING", "L ENGINE" if twin else "C ENGINE", "R ENGINE", "TAIL"]
	var order := [0, 5, 1, 2, 3, 4]
	for i in range(6 if twin else 5):
		var part: int = order[i]
		var severity: float = damage.get(part, 0.0)
		var color := _damage_color(severity)
		var row := Vector2(12 + 152 * (i % 2), 164 + 23 * floori(i * 0.5))
		draw_string(font, row, labels[part], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pal.accent)
		var percent := maxi(roundi(severity * 100.0), int(severity > 0.0))
		draw_string(font, row, "%d%%" % percent, HORIZONTAL_ALIGNMENT_RIGHT, 144, 14, color)
	draw_set_transform(Vector2.ZERO)

func _canopy_glass_floor_y(x: float, vp_size: Vector2) -> float:
	# Exact curved silhouette of the 3D cockpit glare shield & side canopy sills:
	# Center glare-shield hood sits at ~54% viewport height, curving gently down to ~60% at the far left/right canopy sills.
	# Cracks are strictly clipped above this curve so they NEVER float over the black dashboard or MFDs!
	var nx: float = clampf((x / maxf(1.0, vp_size.x) - 0.5) * 2.0, -1.0, 1.0)
	return vp_size.y * (0.535 + 0.065 * nx * nx)

func _draw_clipped_glass_line(a: Vector2, b: Vector2, vp_size: Vector2, col: Color, width: float) -> void:
	var ya_max: float = _canopy_glass_floor_y(a.x, vp_size)
	var yb_max: float = _canopy_glass_floor_y(b.x, vp_size)
	var a_in: bool = a.y <= ya_max
	var b_in: bool = b.y <= yb_max
	if not a_in and not b_in:
		return
	var p0 := a
	var p1 := b
	if a_in and not b_in:
		var denom: float = (b.y - yb_max) - (a.y - ya_max)
		var t: float = clampf(-(a.y - ya_max) / denom, 0.0, 1.0) if absf(denom) > 0.001 else 0.0
		p1 = a.lerp(b, t)
	elif not a_in and b_in:
		var denom: float = (b.y - yb_max) - (a.y - ya_max)
		var t: float = clampf(-(a.y - ya_max) / denom, 0.0, 1.0) if absf(denom) > 0.001 else 1.0
		p0 = a.lerp(b, t)
	draw_line(p0, p1, col, width, true)

func _draw_crack_cluster(origin: Vector2, rays: Array, scale_len: float, severity: float, col_core: Color, col_edge: Color, ring_r: float, vp_size: Vector2) -> void:
	for idx in range(rays.size()):
		var dir: Vector2 = rays[idx][0].normalized()
		var seg_len: float = float(rays[idx][1]) * scale_len
		var bend: float = 1.0 if (idx % 2) == 0 else -1.0
		var p1 := origin + dir * (seg_len * 0.38) + Vector2(-dir.y, dir.x) * (seg_len * 0.06 * bend)
		var p2 := origin + dir * (seg_len * 0.72) + Vector2(-dir.y, dir.x) * (seg_len * -0.05 * bend)
		var tip := origin + dir * seg_len
		_draw_clipped_glass_line(origin + Vector2(1.2, 1.2), p1 + Vector2(1.2, 1.2), vp_size, col_edge, 2.2)
		_draw_clipped_glass_line(p1 + Vector2(1.2, 1.2), p2 + Vector2(1.2, 1.2), vp_size, col_edge, 1.6)
		_draw_clipped_glass_line(p2 + Vector2(1.2, 1.2), tip + Vector2(1.2, 1.2), vp_size, col_edge, 1.1)
		_draw_clipped_glass_line(origin, p1, vp_size, col_core, 1.7)
		_draw_clipped_glass_line(p1, p2, vp_size, col_core, 1.25)
		_draw_clipped_glass_line(p2, tip, vp_size, col_core, 0.9)
		if severity >= 0.35:
			var fork := p1 + (dir.rotated(0.45 * bend)) * (seg_len * 0.44)
			_draw_clipped_glass_line(p1, fork, vp_size, col_core, 0.95)
		if severity >= 0.72:
			var fork2 := p2 + (dir.rotated(-0.52 * bend)) * (seg_len * 0.36)
			_draw_clipped_glass_line(p2, fork2, vp_size, Color(col_core.r, col_core.g, col_core.b, col_core.a * 0.78), 0.8)
	if origin.y + ring_r < _canopy_glass_floor_y(origin.x, vp_size):
		draw_arc(origin, ring_r, 0.0, TAU * 0.72, 16, col_core, 1.25, true)
	if severity >= 0.72 and origin.y + ring_r * 2.15 < _canopy_glass_floor_y(origin.x, vp_size):
		draw_arc(origin, ring_r * 2.15, 0.4, TAU * 0.85, 20, Color(col_core.r, col_core.g, col_core.b, col_core.a * 0.65), 0.9, true)

func _draw_canopy_cracks(vp_size: Vector2, fuse_wear: float, hp_ratio: float = 1.0) -> void:
	# Procedural frosted acrylic spiderweb cracks strictly clipped to the upper bubble canopy glass
	# (terminating cleanly at the 3D glare-shield rim, NEVER drawn over the opaque black dashboard or MFDs).
	var hp_sev: float = clampf((0.45 - hp_ratio) / 0.35, 0.0, 1.0)
	var wear_sev: float = clampf((fuse_wear - 0.45) / 0.50, 0.0, 1.0)
	var severity: float = maxf(wear_sev, hp_sev)
	if severity <= 0.01:
		return
	var col_core := Color(0.90, 0.96, 1.0, 0.34 + 0.46 * severity)
	var col_edge := Color(0.08, 0.14, 0.20, 0.24 + 0.32 * severity)
	var scale_len: float = minf(vp_size.x, vp_size.y) * (0.92 + 0.48 * severity)

	# Stage 1: Upper-left canopy glass impact cluster
	var origin_ul := Vector2(vp_size.x * 0.24, vp_size.y * 0.16)
	var rays_ul: Array = [
		[Vector2(0.84, 0.54), 0.22],
		[Vector2(0.52, 0.85), 0.20],
		[Vector2(0.96, 0.12), 0.22],
		[Vector2(0.18, 0.98), 0.20],
		[Vector2(-0.48, 0.78), 0.16],
		[Vector2(-0.76, -0.42), 0.14],
	]
	_draw_crack_cluster(origin_ul, rays_ul, scale_len, severity, col_core, col_edge, 14.0 + 9.0 * severity, vp_size)

	# Stage 2: Upper-right canopy arch impact cluster
	var origin_ur := Vector2(vp_size.x * 0.65, vp_size.y * 0.22)
	if severity >= 0.42:
		var rays_ur: Array = [
			[Vector2(-0.84, 0.54), 0.20],
			[Vector2(-0.95, 0.10), 0.18],
			[Vector2(-0.35, 0.88), 0.18],
			[Vector2(0.54, 0.72), 0.18],
			[Vector2(0.68, -0.52), 0.14],
			[Vector2(0.95, 0.18), 0.18],
		]
		_draw_crack_cluster(origin_ur, rays_ur, scale_len, severity, col_core, col_edge, 12.0 + 7.0 * severity, vp_size)

	# Stage 3 (CRITICAL HEALTH <= 25% or FUSELAGE >= 85%): Full-canopy spiderweb strictly across the glass!
	if fuse_wear >= 0.85 or hp_ratio <= 0.25:
		var crit_k: float = clampf(maxf((fuse_wear - 0.82) / 0.18, (0.28 - hp_ratio) / 0.20), 0.35, 1.0)
		var web_col := Color(0.90, 0.96, 1.0, 0.42 * crit_k)
		var web_edge := Color(0.08, 0.14, 0.20, 0.30 * crit_k)
		# Far-left and far-right side-canopy glass impact clusters (strictly above the canopy sills!)
		var origin_sl := Vector2(vp_size.x * 0.08, vp_size.y * 0.43)
		var rays_sl: Array = [
			[Vector2(0.86, -0.50), 0.24],
			[Vector2(0.55, -0.84), 0.24],
			[Vector2(0.95, 0.12), 0.22],
			[Vector2(0.45, 0.88), 0.18],
			[Vector2(-0.62, -0.78), 0.15],
		]
		_draw_crack_cluster(origin_sl, rays_sl, scale_len, severity, col_core, col_edge, 12.0, vp_size)

		var origin_sr := Vector2(vp_size.x * 0.92, vp_size.y * 0.44)
		var rays_sr: Array = [
			[Vector2(-0.85, -0.52), 0.24],
			[Vector2(-0.54, -0.84), 0.24],
			[Vector2(-0.96, 0.10), 0.22],
			[Vector2(-0.42, 0.90), 0.18],
			[Vector2(0.60, -0.80), 0.15],
		]
		_draw_crack_cluster(origin_sr, rays_sr, scale_len, severity, col_core, col_edge, 12.0, vp_size)

		# Interconnecting spiderweb fractures spanning across the entire upper bubble glass & terminating at the glare shield!
		var bridges: Array = [
			[origin_ul, Vector2(vp_size.x * 0.45, vp_size.y * 0.11), origin_ur],
			[origin_ul, Vector2(vp_size.x * 0.14, vp_size.y * 0.30), origin_sl],
			[origin_ur, Vector2(vp_size.x * 0.80, vp_size.y * 0.33), origin_sr],
			[origin_ul, Vector2(vp_size.x * 0.35, vp_size.y * 0.34), Vector2(vp_size.x * 0.42, vp_size.y * 0.48)],
			[origin_ur, Vector2(vp_size.x * 0.58, vp_size.y * 0.36), Vector2(vp_size.x * 0.56, vp_size.y * 0.50)],
			[origin_sl, Vector2(vp_size.x * 0.24, vp_size.y * 0.49), Vector2(vp_size.x * 0.36, vp_size.y * 0.55)],
			[origin_sr, Vector2(vp_size.x * 0.76, vp_size.y * 0.50), Vector2(vp_size.x * 0.64, vp_size.y * 0.55)],
		]
		for br in bridges:
			var a: Vector2 = br[0]
			var b: Vector2 = br[1]
			var c: Vector2 = br[2]
			_draw_clipped_glass_line(a + Vector2(1.0, 1.0), b + Vector2(1.0, 1.0), vp_size, web_edge, 1.8)
			_draw_clipped_glass_line(b + Vector2(1.0, 1.0), c + Vector2(1.0, 1.0), vp_size, web_edge, 1.4)
			_draw_clipped_glass_line(a, b, vp_size, web_col, 1.3)
			_draw_clipped_glass_line(b, c, vp_size, web_col, 0.95)

func _draw_component_caution_strip(vp_size: Vector2, start_y: float, snap: Dictionary) -> float:
	var damage: Dictionary = snap.get("component_damage", {})
	if damage.is_empty():
		return start_y
	var twin := AirframeDamageRef.is_twin_engine(int(snap.get("plane_type", 0)))
	var alerts: Array = [] # Array of [severity, label]
	var w_fuse: float = float(damage.get(0, 0.0))
	var w_lw: float = float(damage.get(1, 0.0))
	var w_rw: float = float(damage.get(2, 0.0))
	var w_le: float = float(damage.get(3, 0.0))
	var w_re: float = float(damage.get(4, 0.0))
	var w_tail: float = float(damage.get(5, 0.0))
	if w_le >= 0.60:
		var lbl_le: String = ("L ENGINE OUT" if w_le >= 0.85 else "L ENGINE FIRE") if twin else ("ENGINE FAILURE" if w_le >= 0.85 else "ENGINE FIRE")
		alerts.append([w_le, lbl_le])
	if twin and w_re >= 0.60:
		alerts.append([w_re, "R ENGINE OUT" if w_re >= 0.85 else "R ENGINE FIRE"])
	if w_lw >= 0.65:
		alerts.append([w_lw, "L WING SHEARED" if w_lw >= 0.98 else "L WING CRITICAL"])
	if w_rw >= 0.65:
		alerts.append([w_rw, "R WING SHEARED" if w_rw >= 0.98 else "R WING CRITICAL"])
	if w_tail >= 0.65:
		alerts.append([w_tail, "TAIL SHEARED" if w_tail >= 0.98 else "TAIL DAMAGED"])
	if w_fuse >= 0.72:
		alerts.append([w_fuse, "CANOPY CRACKED"])
	if alerts.is_empty():
		return start_y
	alerts.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var max_sev: float = float(alerts[0][0])
	var parts: PackedStringArray = PackedStringArray()
	for i in range(mini(2, alerts.size())):
		parts.append(str(alerts[i][1]))
	var msg := "MASTER CAUTION  |  " + "  /  ".join(parts)
	var is_crit := max_sev >= 0.85
	var flash := (int(time_elapsed * 8.0) % 2) == 0
	var col: Color = (Color(1.0, 0.24, 0.18, 0.96) if flash else Color(1.0, 0.72, 0.22, 0.96)) if is_crit else Color(1.0, 0.76, 0.24, 0.94)
	var bg: Color = Color(0.20, 0.03, 0.02, 0.88) if is_crit else Color(0.14, 0.09, 0.02, 0.86)
	var sw := 356.0
	var sh := 24.0
	var rect := Rect2((vp_size.x - sw) * 0.5, start_y, sw, sh)
	draw_rect(rect, bg)
	draw_rect(rect, col, false, 1.5)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(0.0, 16.5), msg, HORIZONTAL_ALIGNMENT_CENTER, sw, 11, col)
	return start_y + sh + 6.0

func _draw_damage_projection(view: Rect2, zones: Array, damage: Dictionary, side: bool, twin: bool) -> void:
	# ponytail: project gameplay boxes; use authored outlines only if silhouette fidelity matters.
	var bounds := Rect2()
	var shapes: Array[Rect2] = []
	for zone in zones:
		var box: AABB = zone[1]
		var shape := Rect2(box.position.z, -box.end.y, box.size.z, box.size.y) if side else Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		bounds = shape if shapes.is_empty() else bounds.merge(shape)
		# Split twin engine traces into upper/lower bands where profile depth is lost.
		if side and twin and (zone[0] == 3 or zone[0] == 4):
			shape.size.y *= 0.5
			if zone[0] == 4:
				shape.position.y += shape.size.y
		shapes.append(shape)
	var scale := minf(view.size.x / bounds.size.x, view.size.y / bounds.size.y)
	var origin := view.get_center() - bounds.get_center() * scale
	for damaged in [false, true]:
		for i in range(shapes.size()):
			var severity: float = damage.get(zones[i][0], 0.0)
			if (severity > 0.0) != damaged:
				continue
			var area := Rect2(origin + shapes[i].position * scale, shapes[i].size * scale)
			var color := _damage_color(severity)
			draw_rect(area, Color(color, 0.35 if damaged else 0.10))
			draw_rect(area, color, false, 1.0)

func _damage_color(severity: float) -> Color:
	return COLOR_ALERT_RED if severity >= 0.65 else (COLOR_WARN_AMBER if severity > 0.0 else COLOR_HUD_GREEN)

func _norm_rect(nr: Rect2, vp_size: Vector2) -> Rect2:
	return Rect2(
		Vector2(nr.position.x * vp_size.x, nr.position.y * vp_size.y),
		Vector2(nr.size.x * vp_size.x, nr.size.y * vp_size.y)
	)

func _has_threat_warning(plane_pos: Vector3) -> bool:
	for p in projectiles_ref:
		var p_t: int = int(p.get("type", 0))
		if (p_t == 1 or p_t == 5) and int(p.get("target_id", 0)) == local_id:
			if not bool(p.get("tracking_lost", false)) and not bool(p.get("decoyed", false)):
				return true
	if use_cached_los:
		return enemy_lock_warning
	var space_state := camera_ref.get_world_3d().direct_space_state if (camera_ref and camera_ref.get_world_3d()) else null
	for pid in visuals_ref:
		if pid != local_id:
			var ov: Dictionary = visuals_ref[pid]
			var ov_wpn: int = int(ov.get("selected_weapon", ov.get("wpn", 0)))
			var ov_type: int = int(ov.get("type", 0))
			var lk_tgt: int = int(ov.get("lock_target_id", ov.get("lk_tg", 0)))
			var lk_st: int = int(ov.get("lock_state", ov.get("lk_st", 0)))
			# Radar lock notifies target on solid LOCKED (lk_st == 2); heat-seekers only notify once missile is in the air
			if ov_wpn == 2 and (ov_type == 3 or ov_type == 4) and lk_tgt == local_id and lk_st == 2:
				var ov_node := _valid_node3d(ov)
				var ov_pos: Vector3 = ov_node.global_position if ov_node else ov.get("target_position", Vector3.ZERO)
				if space_state:
					var rq := PhysicsRayQueryParameters3D.create(ov_pos, plane_pos)
					rq.collision_mask = 1
					if space_state.intersect_ray(rq).is_empty():
						return true
				else:
					return true
	return false

func _draw_all_target_diamonds(plane_pos: Vector3, plane_basis: Basis, vp_size: Vector2, pal: Dictionary) -> void:
	var space := null if use_cached_los else (camera_ref.get_world_3d().direct_space_state if camera_ref.get_world_3d() else null)
	var local_team: int = int(local_visual_ref.get("team", 0))
	var muzzle_pos: Vector3 = plane_pos - plane_basis.z * 2.1
	for pid in visuals_ref:
		if pid == local_id:
			continue
		var v: Dictionary = visuals_ref[pid]
		if v.get("destroyed", false):
			continue
		var t_node := _valid_node3d(v)
		if not t_node:
			continue
		var t_pos: Vector3 = t_node.global_position
		var dist: float = plane_pos.distance_to(t_pos)

		var has_los := true
		if use_cached_los:
			has_los = bool(target_los_cache.get(pid, true))
		elif space:
			var query := PhysicsRayQueryParameters3D.create(plane_pos, t_pos)
			query.collision_mask = 1
			var hit := space.intersect_ray(query)
			has_los = hit.is_empty()

		var diamond_info: Dictionary = evaluate_target_diamond(has_los, dist)
		var proj: Dictionary = project_world_to_screen(camera_ref, t_pos, vp_size, 45.0)
		var is_ally: bool = (_is_team_mode() and local_team > 0 and int(v.get("team", 0)) == local_team)
		if not is_ally and not is_enemy_spotted_in_realism(pid):
			continue
		if not is_ally and time_elapsed < radar_jammed_until:
			continue
		var is_locked_target: bool = (not is_ally) and (int(local_visual_ref.get("lock_target_id", 0)) == pid)
		var lock_state: int = int(local_visual_ref.get("lock_state", 0)) if is_locked_target else 0
		var lock_prog: float = float(local_visual_ref.get("lock_progress", 0.0)) if is_locked_target else 0.0
		var lock_info: Dictionary = calculate_lock_ring(lock_state, lock_prog)
		var active_wpn: int = int(local_visual_ref.get("selected_weapon", local_visual_ref.get("wpn", 0)))
		var local_a_type: int = clampi(int(local_visual_ref.get("type", 0)), 0, 5)
		var local_sec_cfg: Dictionary = CombatManagerRef.ARCHETYPE_CONFIGS.get(local_a_type, CombatManagerRef.ARCHETYPE_CONFIGS[0]).get("secondary", {})
		var local_sec_type: int = int(local_sec_cfg.get("type", -1))
		var is_local_heat_seeker: bool = (local_sec_type == int(CombatManagerRef.WeaponType.HEAT_SEEKER))
		# Heat-seekers are fire-and-forget without a lock-on ring; show [IN RANGE] instead
		if is_local_heat_seeker:
			lock_info = calculate_lock_ring(0, 0.0)
		var is_stealth_tgt: bool = (int(v.get("type", 0)) == 2) or bool(v.get("is_stealth", false))
		var pilot_lbl: String = str(v.get("pilot_name", "Bot %02d" % (pid - 100) if bool(v.get("is_bot", pid >= 100)) else ("P%d" % pid)))
		if not is_ally and active_wpn == 2:
			if is_stealth_tgt:
				pilot_lbl += " [STEALTH]"
			elif is_local_heat_seeker:
				var ir_range: float = float(local_sec_cfg.get("lock_range", 2000.0))
				if has_los and dist <= ir_range:
					pilot_lbl += " [IN RANGE]"
			elif local_sec_type == int(CombatManagerRef.WeaponType.RADAR_MISSILE):
				var below_deck: bool = bool(target_below_deck_cache.get(pid, false)) if use_cached_los else CombatManagerRef.is_below_hard_deck(t_pos, space, float(local_sec_cfg.get("hard_deck_agl", CombatManagerRef.RADAR_HARD_DECK_AGL)))
				if below_deck:
					pilot_lbl += " [LOW]"

		_draw_target_diamond(proj, diamond_info, pid, lock_info, pilot_lbl, is_ally, pal)

		# Ballistic lead indicator when Guns (slot 0) or Cannons (slot 1) are selected
		if not is_ally and (active_wpn == 0 or active_wpn == 1) and not bool(proj.get("is_behind", false)) and not bool(proj.get("is_clamped", false)):
			var w_cfg := CombatManagerRef.primary_config(local_a_type, active_wpn)
			var t_vel: Vector3 = _target_velocities.get(pid, -t_node.global_basis.z * float(v.get("speed", 0.0)))
			var local_pose := gunnery_pose(local_visual_ref, _valid_node3d(local_visual_ref))
			var target_pose := gunnery_pose(v, t_node)
			var aim: Vector3 = target_pose.origin
			var muzzle: Vector3 = local_pose.origin - local_pose.basis.z * 2.1
			if active_game_mode == 3:
				if not _primary_muzzle.is_finite() or not has_los:
					continue
				muzzle = _primary_muzzle
				aim = target_pose * AirframeDamageRef.aim_center(int(v.get("type", 0)))
			elif muzzle.distance_to(aim) > float(w_cfg.speed) * float(w_cfg.lifetime) or dist <= 10.0:
				continue
			var lead := CombatManagerRef.primary_intercept(muzzle, aim, t_vel, w_cfg)
			if lead.is_empty():
				continue
			# Same projection depth and origin as the boresight, even in chase view.
			var lead_proj := project_world_to_screen(camera_ref, local_pose.origin + Vector3(lead.aim_dir) * 1000.0, vp_size, 30.0)
			if not bool(lead_proj.get("is_behind", false)) and not bool(lead_proj.get("is_clamped", false)):
				_draw_lead_indicator(proj.screen_pos, lead_proj.screen_pos, has_los, pal)

func _draw_lead_indicator(target_screen: Vector2, lead_screen: Vector2, has_los: bool, pal: Dictionary) -> void:
	var base_col: Color = pal.get("accent", Color("ffea66"))
	var col: Color = base_col if has_los else Color(base_col.r, base_col.g, base_col.b, 0.45)
	var shadow := Color(0.0, 0.0, 0.0, 0.65 if has_los else 0.30)
	var line_col := Color(col.r, col.g, col.b, 0.52 if has_los else 0.24)
	draw_line(target_screen, lead_screen, shadow, 3.0)
	draw_line(target_screen, lead_screen, line_col, 1.5)
	var r := 13.0
	draw_arc(lead_screen, r, 0.0, TAU, 28, shadow, 4.0)
	draw_arc(lead_screen, r, 0.0, TAU, 28, col, 2.2)
	draw_line(lead_screen + Vector2(-r - 5.0, 0.0), lead_screen + Vector2(-r + 3.0, 0.0), col, 1.8)
	draw_line(lead_screen + Vector2(r - 3.0, 0.0), lead_screen + Vector2(r + 5.0, 0.0), col, 1.8)
	draw_line(lead_screen + Vector2(0.0, -r - 5.0), lead_screen + Vector2(0.0, -r + 3.0), col, 1.8)
	draw_line(lead_screen + Vector2(0.0, r - 3.0), lead_screen + Vector2(0.0, r + 5.0), col, 1.8)
	draw_circle(lead_screen, 3.6, shadow)
	draw_circle(lead_screen, 2.6, col)

# ------------------------------------------------------------------------------
# PER-AIRCRAFT COCKPIT HUD DRAWING HELPERS (R1)
# ------------------------------------------------------------------------------

func _draw_cockpit_frame(rect: Rect2, pal: Dictionary, style: String) -> void:
	var bg: Color = pal.backing
	var pri: Color = pal.primary
	var sec: Color = pal.secondary
	draw_rect(rect, bg)
	if style == "brawler":
		draw_rect(rect, pri * 0.85, false, 2.0)
		var b := 8.0
		for corner in [
			[rect.position, Vector2(1, 0), Vector2(0, 1)],
			[Vector2(rect.end.x, rect.position.y), Vector2(-1, 0), Vector2(0, 1)],
			[Vector2(rect.position.x, rect.end.y), Vector2(1, 0), Vector2(0, -1)],
			[rect.end, Vector2(-1, 0), Vector2(0, -1)]
		]:
			draw_line(corner[0], corner[0] + corner[1] * b, sec, 2.5)
			draw_line(corner[0], corner[0] + corner[2] * b, sec, 2.5)
	elif style == "stealth":
		var cut := 10.0
		var pts := PackedVector2Array([
			rect.position + Vector2(cut, 0),
			Vector2(rect.end.x, rect.position.y),
			rect.end - Vector2(cut, 0),
			Vector2(rect.position.x, rect.end.y),
		])
		draw_colored_polygon(pts, bg)
		for i in range(4):
			draw_line(pts[i], pts[(i + 1) % 4], sec * 0.85 if i % 2 == 0 else pri * 0.85, 1.6)
	elif style == "trainer":
		draw_rect(rect, pri * 0.7, false, 1.5)
		draw_line(rect.position + Vector2(0, 18), Vector2(rect.end.x, rect.position.y + 18), sec * 0.45, 1.0)
	else:
		draw_rect(rect, pri * 0.75, false, 1.5)
		draw_line(rect.position, rect.position + Vector2(12, 0), sec, 2.0)
		draw_line(rect.end - Vector2(12, 0), rect.end, sec, 2.0)

func _draw_cockpit_reticle(pos: Vector2, layout: Dictionary, snap: Dictionary) -> void:
	var pal: Dictionary = layout.palette
	var pri: Color = pal.primary
	var sec: Color = pal.secondary
	var style: String = str(layout.reticle_style)
	var sel_wpn: int = int(snap.weapons.get("selected_slot", 0))

	if style == "t_pipper":
		# Trainer: Classic Aerobatic Open T-Crosshair + Gentle Bank Wings
		draw_circle(pos, 2.5, pri)
		draw_line(pos + Vector2(-24, 0), pos + Vector2(-8, 0), pri, 2.0)
		draw_line(pos + Vector2(8, 0), pos + Vector2(24, 0), pri, 2.0)
		draw_line(pos + Vector2(0, 7), pos + Vector2(0, 20), sec, 2.0)
		draw_line(pos + Vector2(-24, 0), pos + Vector2(-24, 5), pri, 1.6)
		draw_line(pos + Vector2(24, 0), pos + Vector2(24, 5), pri, 1.6)
	elif style == "gunship_bracket":
		# Brawler: Heavy Chamfered Gunship Brackets + Cannon Stadiametric Ladder
		var bw := 26.0
		var bh := 20.0
		for sx in [-1.0, 1.0]:
			draw_line(pos + Vector2(sx * bw, -bh), pos + Vector2(sx * (bw - 9.0), -bh), pri, 2.2)
			draw_line(pos + Vector2(sx * bw, -bh), pos + Vector2(sx * bw, bh), pri, 2.2)
			draw_line(pos + Vector2(sx * bw, bh), pos + Vector2(sx * (bw - 9.0), bh), pri, 2.2)
		draw_line(pos + Vector2(-8, 0), pos + Vector2(8, 0), sec, 2.0)
		draw_line(pos + Vector2(0, -8), pos + Vector2(0, 16), sec, 2.0)
		if sel_wpn == 2:
			draw_circle(pos + Vector2(0, 14), 5.0, sec)
	elif style == "stealth_chevron":
		# Stealth Bomber: Angular Split Chevron + Bomb Fall Line
		draw_line(pos + Vector2(-18, 12), pos, pri, 2.2)
		draw_line(pos, pos + Vector2(18, 12), pri, 2.2)
		draw_line(pos + Vector2(-26, -8), pos + Vector2(-18, -8), sec, 1.6)
		draw_line(pos + Vector2(18, -8), pos + Vector2(26, -8), sec, 1.6)
		draw_line(pos + Vector2(0, 4), pos + Vector2(0, 32), sec * 0.75, 1.4)
		if sel_wpn == 2:
			draw_arc(pos + Vector2(0, 22), 7.0, 0.0, TAU, 16, sec, 1.6, true)
	else:
		# Interceptor: Precision Supersonic Ring
		draw_arc(pos, 11.0, 0.0, TAU, 24, pri * 0.85, 1.5, true)
		draw_circle(pos, 2.0, pri)
		for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(pos + dir * 11.0, pos + dir * 18.0, sec, 1.6)


func _draw_cockpit_speed_widget(rect: Rect2, layout: Dictionary, snap: Dictionary) -> void:
	var pal: Dictionary = layout.palette
	var pri: Color = pal.primary
	var sec: Color = pal.secondary
	var acc: Color = pal.accent
	var style: String = str(layout.speed_style)
	var spd: Dictionary = snap.speed
	var spd_kmh: float = float(spd.get("speed_kmh", 0.0))
	var spd_mph: float = spd_kmh * 0.621371
	var spd_kt: int = int(spd.get("speed_kt", 0))
	var boost_val: float = float(spd.get("boost", 0.0))
	var max_spd: float = maxf(100.0, float(spd.get("max_speed_kmh", 500.0)))
	var spd_ratio: float = clampf(spd_kmh / max_spd, 0.0, 1.0)
	var boosting: bool = bool(spd.get("boosting", false))
	var braking: bool = bool(spd.get("braking", false))
	var font := ThemeDB.fallback_font

	var h: float = rect.size.y
	if style == "analog_box":
		_draw_cockpit_frame(rect, pal, "trainer")
		draw_string(font, rect.position + Vector2(10, clampf(h * 0.17, 11.0, 16.0)), "AIRSPEED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		draw_string(font, rect.position + Vector2(10, clampf(h * 0.49, 29.0, 44.0)), "%d MPH" % roundi(spd_mph), HORIZONTAL_ALIGNMENT_LEFT, -1, clampi(roundi(h * 0.24), 14, 20), acc)
		draw_string(font, rect.position + Vector2(10, clampf(h * 0.72, 43.0, 64.0)), "%d KT  |  BST %d%%" % [spd_kt, roundi(boost_val * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri)
		var bar_h: float = clampf(h * 0.08, 5.0, 7.0)
		var bar := Rect2(rect.position + Vector2(10, h - bar_h - 6.0), Vector2(rect.size.x - 20, bar_h))
		draw_rect(bar, Color(0.1, 0.14, 0.18, 0.85))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * spd_ratio, bar.size.y)), sec if boosting else pri)
	elif style == "block_gauge":
		_draw_cockpit_frame(rect, pal, "brawler")
		draw_string(font, rect.position + Vector2(12, clampf(h * 0.14, 14.0, 20.0)), "IAS / THRUST", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sec)
		var spd_val_y: float = clampf(h * 0.36, 36.0, 54.0)
		draw_string(font, rect.position + Vector2(12, spd_val_y), "%d" % roundi(spd_mph), HORIZONTAL_ALIGNMENT_LEFT, -1, clampi(roundi(h * 0.22), 18, 28), acc)
		draw_string(font, rect.position + Vector2(minf(88.0, rect.size.x - 42.0), spd_val_y), "MPH", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pri)
		var state_lbl := "AFTERBURNER" if boosting else ("AIRBRAKE" if braking else "CRUISE")
		draw_string(font, rect.position + Vector2(12, clampf(h * 0.52, 52.0, 76.0)), "%s · BST %d%%" % [state_lbl, roundi(boost_val * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec if boosting else pri)
		# Segmented thrust blocks
		var blocks := 10
		var bw: float = (rect.size.x - 24.0 - float(blocks - 1) * 3.0) / float(blocks)
		var lit: int = int(ceil(spd_ratio * float(blocks)))
		var blk_y: float = rect.position.y + clampf(h * 0.62, 62.0, 92.0)
		var blk_h: float = clampf(h * 0.09, 9.0, 14.0)
		for b in range(blocks):
			var br := Rect2(Vector2(rect.position.x + 12.0 + float(b) * (bw + 3.0), blk_y), Vector2(bw, blk_h))
			draw_rect(br, (sec if b >= 7 else pri) if b < lit else Color(0.15, 0.12, 0.08, 0.7))
		# Boost bar
		var bst_h: float = clampf(h * 0.06, 7.0, 10.0)
		var bst_rect := Rect2(rect.position + Vector2(12, h - bst_h - 8.0), Vector2(rect.size.x - 24, bst_h))
		draw_rect(bst_rect, Color(0.12, 0.10, 0.08, 0.8))
		draw_rect(Rect2(bst_rect.position, Vector2(bst_rect.size.x * boost_val, bst_h)), sec)
	elif style == "edge_column":
		_draw_cockpit_frame(rect, pal, "stealth")
		draw_string(font, rect.position + Vector2(12, 18), "SPD", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sec)
		draw_string(font, rect.position + Vector2(12, 46), "%d" % roundi(spd_mph), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, acc)
		draw_string(font, rect.position + Vector2(12, 62), "MPH", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri)
		var track := Rect2(rect.position + Vector2(16, 76), Vector2(14, rect.size.y - 110))
		draw_rect(track, Color(0.08, 0.12, 0.18, 0.8))
		var fill_h: float = track.size.y * spd_ratio
		draw_rect(Rect2(Vector2(track.position.x, track.end.y - fill_h), Vector2(track.size.x, fill_h)), sec if boosting else pri)
		draw_string(font, rect.position + Vector2(38, rect.size.y - 44), "BST %d%%" % roundi(boost_val * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		draw_string(font, rect.position + Vector2(12, rect.size.y - 14), "AB ON" if boosting else ("BRK" if braking else "LOW-OBS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri)
	else:
		_draw_flight_tape(rect, pal, "AIRSPEED", "%d MPH" % roundi(spd_mph), "BST %d%%" % roundi(boost_val * 100.0), spd_mph, 20, true, sec if boosting else pri, acc)

func _draw_cockpit_altitude_widget(rect: Rect2, layout: Dictionary, snap: Dictionary) -> void:
	var pal: Dictionary = layout.palette
	var pri: Color = pal.primary
	var sec: Color = pal.secondary
	var acc: Color = pal.accent
	var warn: Color = pal.warn
	var style: String = str(layout.altitude_style)
	var alt: Dictionary = snap.altitude
	var alt_m: float = float(alt.get("altitude_m", 0.0))
	var alt_ft: float = alt_m * 3.28084
	var vsi: float = float(alt.get("vertical_speed_mps", 0.0))
	var vsi_fps: float = vsi * 3.28084
	var vsi_arrow := "▲" if vsi > 2.0 else ("▼" if vsi < -2.0 else "▬")
	var font := ThemeDB.fallback_font
	var low_alt := alt_ft < 400.0

	var h: float = rect.size.y
	if style == "analog_box":
		_draw_cockpit_frame(rect, pal, "trainer")
		draw_string(font, rect.position + Vector2(10, clampf(h * 0.17, 11.0, 16.0)), "ALTITUDE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		draw_string(font, rect.position + Vector2(10, clampf(h * 0.49, 29.0, 44.0)), "%d FT" % roundi(alt_ft), HORIZONTAL_ALIGNMENT_LEFT, -1, clampi(roundi(h * 0.24), 14, 20), warn if low_alt else acc)
		draw_string(font, rect.position + Vector2(10, clampf(h * 0.72, 43.0, 64.0)), "VSI %s %+.0f FT/S" % [vsi_arrow, vsi_fps], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri)
		var bar_h: float = clampf(h * 0.08, 5.0, 7.0)
		var bar := Rect2(rect.position + Vector2(10, h - bar_h - 6.0), Vector2(rect.size.x - 20, bar_h))
		draw_rect(bar, Color(0.1, 0.14, 0.18, 0.85))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(alt_ft / 6500.0, 0.0, 1.0), bar.size.y)), warn if low_alt else sec)
	elif style == "block_gauge":
		_draw_cockpit_frame(rect, pal, "brawler")
		draw_string(font, rect.position + Vector2(12, clampf(h * 0.14, 14.0, 20.0)), "RADAR ALT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sec)
		var alt_val_y: float = clampf(h * 0.36, 36.0, 54.0)
		draw_string(font, rect.position + Vector2(12, alt_val_y), "%d" % roundi(alt_ft), HORIZONTAL_ALIGNMENT_LEFT, -1, clampi(roundi(h * 0.22), 18, 28), warn if low_alt else acc)
		draw_string(font, rect.position + Vector2(minf(106.0, rect.size.x - 32.0), alt_val_y), "FT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pri)
		draw_string(font, rect.position + Vector2(12, clampf(h * 0.52, 52.0, 76.0)), "CLIMB %s %+.0f FT/S" % [vsi_arrow, vsi_fps], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri)
		var blocks := 10
		var bw: float = (rect.size.x - 24.0 - float(blocks - 1) * 3.0) / float(blocks)
		var lit: int = int(ceil(clampf(alt_ft / 6000.0, 0.0, 1.0) * float(blocks)))
		var blk_y: float = rect.position.y + clampf(h * 0.62, 62.0, 92.0)
		var blk_h: float = clampf(h * 0.09, 9.0, 14.0)
		for b in range(blocks):
			var br := Rect2(Vector2(rect.position.x + 12.0 + float(b) * (bw + 3.0), blk_y), Vector2(bw, blk_h))
			draw_rect(br, (warn if low_alt else pri) if b < lit else Color(0.15, 0.12, 0.08, 0.7))
		var vsi_mid := rect.position.x + rect.size.x * 0.5
		var vsi_y := rect.position.y + h - clampf(h * 0.12, 12.0, 20.0)
		draw_line(Vector2(rect.position.x + 12, vsi_y), Vector2(rect.end.x - 12, vsi_y), pri * 0.4, 2.0)
		var vsi_off := clampf(vsi / 60.0, -1.0, 1.0) * (rect.size.x * 0.5 - 14.0)
		draw_rect(Rect2(Vector2(minf(vsi_mid, vsi_mid + vsi_off), vsi_y - 4.0), Vector2(absf(vsi_off), 8.0)), sec)
	elif style == "edge_column":
		_draw_cockpit_frame(rect, pal, "stealth")
		draw_string(font, rect.position + Vector2(12, 18), "ALT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sec)
		draw_string(font, rect.position + Vector2(12, 46), "%d" % roundi(alt_ft), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, warn if low_alt else acc)
		draw_string(font, rect.position + Vector2(12, 62), "FEET", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri)
		var track := Rect2(rect.position + Vector2(rect.size.x - 30, 76), Vector2(14, rect.size.y - 110))
		draw_rect(track, Color(0.08, 0.12, 0.18, 0.8))
		var fill_h: float = track.size.y * clampf(alt_ft / 6500.0, 0.0, 1.0)
		draw_rect(Rect2(Vector2(track.position.x, track.end.y - fill_h), Vector2(track.size.x, fill_h)), warn if low_alt else pri)
		draw_string(font, rect.position + Vector2(12, rect.size.y - 14), "%s %+.0f FT/S" % [vsi_arrow, vsi_fps], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
	else:
		_draw_flight_tape(rect, pal, "ALTITUDE", "%d FT" % roundi(alt_ft), "VSI %s %+.0f FT/S" % [vsi_arrow, vsi_fps], alt_ft, 200, false, warn if low_alt else pri, acc)

func _flight_tape_ticks(top: float, height: float, value: float, interval: int) -> PackedVector2Array:
	# Twelve intervals across the usable height; travel remains linear as readings scroll.
	var ticks := PackedVector2Array()
	var first := maxi(0, ceili(value / interval - 6.0))
	var last := floori(value / interval + 6.0)
	for index in range(first, last + 1):
		ticks.append(Vector2(index * interval, top + height * (0.5 + (value / interval - index) / 12.0)))
	return ticks

func _draw_flight_tape(rect: Rect2, pal: Dictionary, title: String, reading: String, footer: String, value: float, interval: int, ticks_on_right: bool, border: Color, text_color: Color) -> void:
	_draw_cockpit_frame(rect, pal, "fighter")
	var font := ThemeDB.fallback_font
	var width := rect.size.x - 20.0
	var mid_y := rect.get_center().y
	var inset := clampf(rect.size.y * 0.11, 28.0, 52.0)
	var box_h := clampf(rect.size.y * 0.18, 34.0, 68.0)
	var box := Rect2(rect.position.x + 8.0, mid_y - box_h * 0.5, rect.size.x - 16.0, box_h)
	var guide_x := rect.end.x - 9.0 if ticks_on_right else rect.position.x + 9.0
	var direction := -1.0 if ticks_on_right else 1.0
	var label_size := clampi(roundi(rect.size.y * 0.046), 12, 18)
	for tick in _flight_tape_ticks(rect.position.y + inset, rect.size.y - 2.0 * inset, value, interval):
		if absf(tick.y - mid_y) < box_h * 0.5 + label_size * 0.55:
			continue
		var major := int(tick.x) % (interval * 2) == 0
		draw_line(Vector2(guide_x, tick.y), Vector2(guide_x + direction * (22.0 if major else 11.0), tick.y), pal.primary, 2.0 if major else 1.3, true)
		if major:
			var label_x := rect.position.x + (10.0 if ticks_on_right else 38.0)
			var alignment := HORIZONTAL_ALIGNMENT_RIGHT if ticks_on_right else HORIZONTAL_ALIGNMENT_LEFT
			draw_string(font, Vector2(label_x, tick.y + label_size * 0.33), str(int(tick.x)), alignment, rect.size.x - 48.0, label_size, pal.primary)

	draw_rect(box, Color(0.01, 0.08, 0.06, 0.94))
	draw_rect(box, border, false, 1.8)
	var reading_size := roundi(box_h * 0.63)
	var reading_width := font.get_string_size(reading, HORIZONTAL_ALIGNMENT_LEFT, -1, reading_size).x
	reading_size = maxi(1, floori(reading_size * minf(1.0, (box.size.x - 16.0) / maxf(1.0, reading_width))))
	var baseline := mid_y + (font.get_ascent(reading_size) - font.get_descent(reading_size)) * 0.5
	draw_string(font, Vector2(box.position.x + 8.0, baseline), reading, HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 16.0, reading_size, text_color)
	var caption_size := mini(16, label_size)
	draw_string(font, rect.position + Vector2(10.0, caption_size + 7.0), title, HORIZONTAL_ALIGNMENT_CENTER, width, caption_size, pal.secondary)
	draw_string(font, Vector2(rect.position.x + 10.0, rect.end.y - 10.0), footer, HORIZONTAL_ALIGNMENT_CENTER, width, caption_size, pal.secondary)

func _draw_cockpit_minimap_widget(rect: Rect2, plane_pos: Vector3, plane_basis: Basis, layout: Dictionary, snap: Dictionary) -> void:
	var pal: Dictionary = layout.palette
	var pri: Color = pal.primary
	var sec: Color = pal.secondary
	var alt_col: Color = pal.alert
	var warn: Color = pal.warn
	var fri: Color = pal.friendly
	var style: String = str(layout.minimap_style)
	var font := ThemeDB.fallback_font
	var active_gate_idx: int = int(snap.minimap.get("active_gate", 0))
	var is_race_mode: bool = (active_game_mode == 2)
	var local_team: int = int(local_visual_ref.get("team", 0))
	var inv_basis: Basis = plane_basis.inverse()
	var center: Vector2 = rect.get_center() + Vector2(0, 6.0)
	var radius: float = minf(rect.size.x, rect.size.y) * 0.41

	if style == "tactical_grid":
		# Brawler: North-Up Square Tactical Grid covering map_bounds
		_draw_cockpit_frame(rect, pal, "brawler")
		draw_string(font, rect.position + Vector2(10, 15), "TAC MAP · NORTH-UP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		var map_rect := Rect2(rect.position + Vector2(10, 22), rect.size - Vector2(20, 30))
		draw_rect(map_rect, Color(0.02, 0.03, 0.04, 0.85))
		draw_rect(map_rect, pri * 0.5, false, 1.0)
		for g in range(1, 4):
			var gx: float = map_rect.position.x + map_rect.size.x * (float(g) / 4.0)
			var gy: float = map_rect.position.y + map_rect.size.y * (float(g) / 4.0)
			draw_line(Vector2(gx, map_rect.position.y), Vector2(gx, map_rect.end.y), pri * 0.16, 1.0)
			draw_line(Vector2(map_rect.position.x, gy), Vector2(map_rect.end.x, gy), pri * 0.16, 1.0)
		var bx: float = maxf(200.0, map_bounds.x)
		var bz: float = maxf(200.0, map_bounds.y)
		var map_to_px := func(wp: Vector3) -> Vector2:
			var nx: float = clampf((wp.x / bx) * 0.5 + 0.5, 0.03, 0.97)
			var nz: float = clampf((wp.z / bz) * 0.5 + 0.5, 0.03, 0.97)
			return map_rect.position + Vector2(nx * map_rect.size.x, nz * map_rect.size.y)
		# Course gates (only in Gate Race mode)
		if is_race_mode:
			for gi in range(course_gates.size()):
				var gp: Vector2 = map_to_px.call(course_gates[gi])
				if gi > 0:
					draw_line(map_to_px.call(course_gates[gi - 1]), gp, pri * 0.35, 1.2)
				var is_next: bool = (gi == active_gate_idx)
				draw_circle(gp, 4.5 if is_next else 2.5, sec if is_next else pri * 0.65)
		# Contacts
		for pid in visuals_ref:
			if pid == local_id:
				continue
			var v: Dictionary = visuals_ref[pid]
			if v.get("destroyed", false) or int(v.get("type", 0)) == 2:
				continue
			var n := _valid_node3d(v)
			var tp: Vector3 = n.global_position if n else v.get("target_position", Vector3.ZERO)
			var bp: Vector2 = map_to_px.call(tp)
			var is_ally: bool = (_is_team_mode() and local_team > 0 and int(v.get("team", 0)) == local_team)
			if not is_ally and not is_enemy_spotted_in_realism(pid):
				continue
			if not is_ally and time_elapsed < radar_jammed_until:
				continue
			var is_locked: bool = (int(local_visual_ref.get("lock_target_id", 0)) == pid)
			var bcol: Color = fri if is_ally else (warn if is_locked else alt_col)
			draw_rect(Rect2(bp - Vector2(2.5, 2.5), Vector2(5, 5)), bcol)
		var runway := _get_friendly_runway()
		if not runway.is_empty():
			_draw_runway_map_icon(map_to_px.call(runway.get("center", Vector3.ZERO)).clamp(map_rect.position + Vector2.ONE * 7.0, map_rect.end - Vector2.ONE * 7.0))
		# Ownship arrow rotated by heading
		var op: Vector2 = map_to_px.call(plane_pos)
		var hdg_rad: float = deg_to_rad(float(snap.minimap.get("ownship_heading_deg", 0.0)))
		var fwd := Vector2(sin(hdg_rad), -cos(hdg_rad))
		var rgt := Vector2(-fwd.y, fwd.x)
		draw_colored_polygon(PackedVector2Array([op + fwd * 7.0, op - fwd * 4.0 + rgt * 4.5, op - fwd * 4.0 - rgt * 4.5]), Color.WHITE)
		return

	# Heading-Up Mini-Maps (Trainer compass_rose, Stealth stealth_diamond, Interceptor tws_circle)
	if style == "stealth_diamond":
		_draw_cockpit_frame(rect, pal, "stealth")
		draw_string(font, rect.position + Vector2(12, 16), "STEALTH NAV", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		var d_pts := PackedVector2Array([
			center + Vector2(0, -radius),
			center + Vector2(radius, 0),
			center + Vector2(0, radius),
			center + Vector2(-radius, 0),
		])
		draw_colored_polygon(d_pts, Color(0.01, 0.02, 0.05, 0.85))
		for i in range(4):
			draw_line(d_pts[i], d_pts[(i + 1) % 4], sec * 0.8, 1.5)
		draw_line(center - Vector2(radius * 0.5, 0), center + Vector2(radius * 0.5, 0), pri * 0.3, 1.0)
		draw_line(center - Vector2(0, radius * 0.5), center + Vector2(0, radius * 0.5), pri * 0.3, 1.0)
	elif style == "compass_rose":
		_draw_cockpit_frame(rect, pal, "trainer")
		draw_string(font, rect.position + Vector2(10, 14), "COURSE COMPASS" if is_race_mode else "COMBAT COMPASS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		draw_circle(center, radius, Color(0.02, 0.04, 0.07, 0.85))
		draw_arc(center, radius, 0.0, TAU, 32, pri * 0.8, 1.6, true)
		draw_arc(center, radius * 0.5, 0.0, TAU, 24, sec * 0.4, 1.0, true)
		var hdg_r: float = deg_to_rad(float(snap.minimap.get("ownship_heading_deg", 0.0)))
		var n_dir := Vector2(sin(-hdg_r), -cos(-hdg_r))
		draw_string(font, center + n_dir * (radius - 10.0) - Vector2(4, -4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, sec)
	else:
		_draw_cockpit_frame(rect, pal, "fighter")
		draw_string(font, rect.position + Vector2(10, 15), "TWS NAV RADAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		draw_circle(center, radius, Color(0.01, 0.04, 0.04, 0.88))
		draw_arc(center, radius, 0.0, TAU, 32, sec * 0.8, 1.6, true)
		draw_arc(center, radius * 0.5, 0.0, TAU, 24, pri * 0.4, 1.0, true)
		draw_line(center - Vector2(radius, 0), center + Vector2(radius, 0), pri * 0.25, 1.0)
		draw_line(center - Vector2(0, radius), center + Vector2(0, radius), pri * 0.25, 1.0)

	var max_range: float = clampf(maxf(map_bounds.x, map_bounds.y) * 0.65, 1200.0, 2400.0)
	var world_to_radar := func(wp: Vector3) -> Vector2:
		var rl: Vector3 = inv_basis * (wp - plane_pos)
		var hd: float = Vector2(rl.x, rl.z).length()
		var rr: float = clampf(hd / max_range, 0.0, 0.96)
		var ang: float = atan2(rl.x, -rl.z)
		return center + Vector2(sin(ang), -cos(ang)) * (rr * radius)

	# Course gates & route lines (only in Gate Race mode)
	if is_race_mode:
		for gi in range(course_gates.size()):
			var gp: Vector2 = world_to_radar.call(course_gates[gi])
			if gi > 0:
				draw_line(world_to_radar.call(course_gates[gi - 1]), gp, pri * 0.3, 1.0)
			var is_next: bool = (gi == active_gate_idx)
			if is_next:
				draw_arc(gp, 4.5, 0.0, TAU, 12, sec, 1.6, true)
			else:
				draw_circle(gp, 2.0, pri * 0.6)

	# Map boundary indicator corners
	var b_pts: Array[Vector2] = []
	for corner_w in [
		Vector3(-map_bounds.x, plane_pos.y, -map_bounds.y),
		Vector3(map_bounds.x, plane_pos.y, -map_bounds.y),
		Vector3(map_bounds.x, plane_pos.y, map_bounds.y),
		Vector3(-map_bounds.x, plane_pos.y, map_bounds.y)
	]:
		b_pts.append(world_to_radar.call(corner_w))
	for bi in range(4):
		draw_line(b_pts[bi], b_pts[(bi + 1) % 4], warn * 0.28, 1.0)

	# Friendly landing strip marker on cockpit mini-map (TDM / Realism TDM)
	_draw_runway_radar_marker(center, radius, max_range, plane_pos, inv_basis)

	# Ownship center chevron
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -5), center + Vector2(4, 4), center + Vector2(-4, 4)]), fri)

	# Contacts (Stealth Bomber type == 2 remains excluded)
	for pid in visuals_ref:
		if pid == local_id:
			continue
		var v: Dictionary = visuals_ref[pid]
		if v.get("destroyed", false) or int(v.get("type", 0)) == 2:
			continue
		var node := _valid_node3d(v)
		var t_pos: Vector3 = node.global_position if node else v.get("target_position", Vector3.ZERO)
		var rel_local: Vector3 = inv_basis * (t_pos - plane_pos)
		var horiz_dist := Vector2(rel_local.x, rel_local.z).length()
		if horiz_dist > max_range:
			continue
		var r_ratio := horiz_dist / max_range
		var angle := atan2(rel_local.x, -rel_local.z)
		var blip_pos := center + Vector2(sin(angle), -cos(angle)) * (r_ratio * radius)
		var is_ally: bool = (_is_team_mode() and local_team > 0 and int(v.get("team", 0)) == local_team)
		if not is_ally and not is_enemy_spotted_in_realism(pid):
			continue
		if not is_ally and time_elapsed < radar_jammed_until:
			continue
		var is_locked: bool = (not is_ally) and (int(local_visual_ref.get("lock_target_id", 0)) == pid)
		var bcol := fri if is_ally else (warn if is_locked else alt_col)
		var alt_delta: float = t_pos.y - plane_pos.y
		if alt_delta > 30.0:
			draw_line(blip_pos + Vector2(-3, 2), blip_pos + Vector2(0, -3), bcol, 1.8)
			draw_line(blip_pos + Vector2(0, -3), blip_pos + Vector2(3, 2), bcol, 1.8)
		elif alt_delta < -30.0:
			draw_line(blip_pos + Vector2(-3, -2), blip_pos + Vector2(0, 3), bcol, 1.8)
			draw_line(blip_pos + Vector2(0, 3), blip_pos + Vector2(3, -2), bcol, 1.8)
		else:
			draw_rect(Rect2(blip_pos - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), bcol)

func _draw_cockpit_ammo_widget(rect: Rect2, layout: Dictionary, snap: Dictionary) -> void:
	var pal: Dictionary = layout.palette
	var pri: Color = pal.primary
	var sec: Color = pal.secondary
	var acc: Color = pal.accent
	var warn: Color = pal.warn
	var alt_col: Color = pal.alert
	var ammo: Dictionary = snap.ammo
	var font := ThemeDB.fallback_font
	var frame_style := "brawler" if layout.ammo_style == "salvo_counter" else ("stealth" if layout.ammo_style == "bay_status" else ("trainer" if layout.ammo_style == "gauge_bar" else "fighter"))
	_draw_cockpit_frame(rect, pal, frame_style)

	var heat_pct: float = float(ammo.get("heat_percent", 0.0))
	var is_ovr: bool = bool(ammo.get("is_overheated", false))
	var heat_col: Color = alt_col if is_ovr else (warn if heat_pct > 0.75 else pri)
	var active_txt: String = str(ammo.get("active_ammo_text", ""))
	var sec_ammo: String = str(ammo.get("secondary_ammo_text", ""))
	var fl_txt: String = str(ammo.get("flare_text", "3/3 RDY"))

	var h: float = rect.size.y
	var y_hdr: float = clampf(h * 0.23, 11.0, 18.0)
	var y_act: float = clampf(h * 0.49, 23.0, 37.0)
	var y_sec: float = clampf(h * 0.74, 34.0, 55.0)
	var bar_h: float = clampf(h * 0.08, 4.0, 6.0)
	var bar_y: float = h - bar_h - clampf(h * 0.08, 4.0, 8.0)
	if layout.ammo_style == "salvo_counter":
		draw_string(font, rect.position + Vector2(10, y_hdr), "ORDNANCE & AMMO", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		draw_string(font, rect.position + Vector2(10, y_act), active_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, acc)
		draw_string(font, rect.position + Vector2(10, y_sec), "RCKT: %s  |  FLR: %s" % [sec_ammo, fl_txt], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri if bool(ammo.get("secondary_ready", true)) else warn)
		var bar := Rect2(rect.position + Vector2(10, bar_y), Vector2(rect.size.x - 20, bar_h))
		draw_rect(bar, Color(0.12, 0.10, 0.08, 0.85))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * heat_pct, bar_h)), heat_col)
	elif layout.ammo_style == "bay_status":
		draw_string(font, rect.position + Vector2(12, y_hdr), "BAY / AMMO", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		draw_string(font, rect.position + Vector2(12, y_act), active_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, acc)
		draw_string(font, rect.position + Vector2(12, y_sec), "GBU-31: %s  |  FLR: %s" % [sec_ammo, fl_txt], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri)
		var bar := Rect2(rect.position + Vector2(12, bar_y), Vector2(rect.size.x - 24, bar_h))
		draw_rect(bar, Color(0.08, 0.10, 0.16, 0.8))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * heat_pct, bar_h)), heat_col)
	else:
		draw_string(font, rect.position + Vector2(10, y_hdr), "AMMO / ORDNANCE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		draw_string(font, rect.position + Vector2(10, y_act), active_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, acc)
		draw_string(font, rect.position + Vector2(10, y_sec), "MSL: %s  |  FLR: %s" % [sec_ammo, fl_txt], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri)
		var bar := Rect2(rect.position + Vector2(10, bar_y), Vector2(rect.size.x - 20, bar_h))
		draw_rect(bar, Color(0.08, 0.12, 0.16, 0.8))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * heat_pct, bar_h)), heat_col)

func _draw_cockpit_weapons_widget(rect: Rect2, layout: Dictionary, snap: Dictionary) -> void:
	var pal: Dictionary = layout.palette
	var pri: Color = pal.primary
	var sec: Color = pal.secondary
	var acc: Color = pal.accent
	var warn: Color = pal.warn
	var alt_col: Color = pal.alert
	var fri: Color = pal.friendly
	var style: String = str(layout.weapon_style)
	var slots: Array = snap.weapons.get("slots", [])
	var font := ThemeDB.fallback_font
	var frame_style := "brawler" if (style == "ordnance_rack" or style == "brawler_stack") else ("stealth" if style == "stealth_strip" else ("trainer" if style == "vertical_stack" else "fighter"))
	_draw_cockpit_frame(rect, pal, frame_style)

	var hp: float = float(local_visual_ref.get("hp", 100.0))
	var max_hp: float = float(local_visual_ref.get("max_hp", 100.0))
	var hp_ratio: float = clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0
	var hp_col: Color = fri if hp_ratio > 0.6 else (warn if hp_ratio > 0.3 else alt_col)

	var dim_pri := Color(pri.r * 0.78, pri.g * 0.78, pri.b * 0.78, 0.94)
	var dim_sec := Color(sec.r * 0.78, sec.g * 0.78, sec.b * 0.78, 0.94)
	var slot_cnt: int = maxi(1, slots.size())
	if style == "ordnance_rack":
		var bay_w: float = (rect.size.x - 20.0 - float(slot_cnt - 1) * 6.0) / float(slot_cnt)
		for i in range(slot_cnt):
			var sl: Dictionary = slots[i]
			var active: bool = bool(sl.active)
			var br := Rect2(Vector2(rect.position.x + 10.0 + float(i) * (bay_w + 6.0), rect.position.y + 10.0), Vector2(bay_w, rect.size.y - 36.0))
			draw_rect(br, Color(0.14, 0.09, 0.04, 0.9) if active else Color(0.04, 0.04, 0.05, 0.65))
			draw_rect(br, sec if active else pri * 0.45, false, 2.0 if active else 1.0)
			draw_string(font, br.position + Vector2(8, 16), "[%s] %s" % [sl.key, sl.label], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, acc if active else dim_pri)
			draw_string(font, br.position + Vector2(8, 33), str(sl.name).left(20), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pri if active else dim_pri)
			draw_string(font, br.position + Vector2(8, 50), str(sl.ammo_summary), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec if active else dim_sec)
		draw_string(font, rect.position + Vector2(12, rect.size.y - 9), "HULL: %d/%d (%d%%)" % [roundi(hp), roundi(max_hp), roundi(hp_ratio * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, hp_col)
	elif style == "vertical_stack" or style == "brawler_stack":
		var hdr := "GUNSHIP ORDNANCE" if style == "brawler_stack" else ("%s · WEAPONS" % layout.aircraft_label)
		draw_string(font, rect.position + Vector2(10, 14), hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)
		var row_h: float = (rect.size.y - 52.0) / float(slot_cnt)
		for i in range(slot_cnt):
			var sl: Dictionary = slots[i]
			var active: bool = bool(sl.active)
			var rr := Rect2(Vector2(rect.position.x + 10.0, rect.position.y + 22.0 + float(i) * row_h), Vector2(rect.size.x - 20.0, row_h - 4.0))
			draw_rect(rr, Color(0.08, 0.12, 0.14, 0.92) if active else Color(0.03, 0.04, 0.06, 0.65))
			draw_rect(rr, pri if active else pri * 0.45, false, 1.6 if active else 1.0)
			draw_string(font, rr.position + Vector2(8, 15), "[%s] %s" % [sl.key, str(sl.name).left(22)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, acc if active else dim_pri)
			draw_string(font, rr.position + Vector2(8, 31), "%s · %s" % [sl.label, sl.ammo_summary], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, sec if active else dim_sec)
		draw_string(font, rect.position + Vector2(10, rect.size.y - 10), "HULL %d/%d" % [roundi(hp), roundi(max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, hp_col)
	else:
		var title := "STEALTH ARMS" if style == "stealth_strip" else "WEAPONS [1/2]"
		draw_string(font, rect.position + Vector2(10, 16), "%s  ·  HULL %d/%d" % [title, roundi(hp), roundi(max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, hp_col)
		var tab_w: float = (rect.size.x - 20.0 - float(slot_cnt - 1) * 4.0) / float(slot_cnt)
		for i in range(slot_cnt):
			var sl: Dictionary = slots[i]
			var active: bool = bool(sl.active)
			var tr := Rect2(Vector2(rect.position.x + 10.0 + float(i) * (tab_w + 4.0), rect.position.y + 24.0), Vector2(tab_w, rect.size.y - 54.0))
			draw_rect(tr, Color(0.04, 0.12, 0.14, 0.92) if active else Color(0.02, 0.04, 0.06, 0.65))
			draw_rect(tr, sec if active else pri * 0.45, false, 1.8 if active else 1.0)
			var short_lbl := str(sl.label).left(7)
			draw_string(font, tr.position + Vector2(5, 16), "[%s] %s" % [sl.key, short_lbl], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, acc if active else dim_pri)
			draw_string(font, tr.position + Vector2(5, 32), str(sl.ammo_summary), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, pri if active else dim_sec)
		var active_sl: Dictionary = slots[1] if (int(snap.weapons.get("selected_slot", 0)) == 2 and slots.size() > 1) else (slots[0] if not slots.is_empty() else {})
		draw_string(font, rect.position + Vector2(10, rect.size.y - 10), "SEL: %s" % str(active_sl.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sec)

func _draw_cockpit_leader_widget(rect: Rect2, layout: Dictionary, snap: Dictionary) -> void:
	var pal: Dictionary = layout.palette
	var pri: Color = pal.primary
	var sec: Color = pal.secondary
	var acc: Color = pal.accent
	var warn: Color = pal.warn
	var leader: Dictionary = snap.leader
	var is_local: bool = bool(leader.get("is_local_leader", false))
	var display_text: String = str(leader.get("display_text", "STANDBY"))
	var style: String = str(layout.leader_style)
	var frame_style := "brawler" if style == "armored_ticker" else ("stealth" if style == "stealth_footer" else ("trainer" if style == "compact_pill" else "fighter"))
	_draw_cockpit_frame(rect, pal, frame_style)
	var col: Color = warn if is_local else acc
	draw_rect(rect, (warn if is_local else sec) * 0.9, false, 1.6)
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(10, rect.size.y * 0.64), display_text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 20.0, 11, col)

# ------------------------------------------------------------------------------
# SHARED & 3RD-PERSON RETICLE / PANEL HELPERS
# ------------------------------------------------------------------------------

func _draw_boresight(pos: Vector2) -> void:
	draw_arc(pos, 6.0, 0.0, TAU, 16, COLOR_SHADOW, 3.0, true)
	draw_arc(pos, 6.0, 0.0, TAU, 16, COLOR_HUD_GREEN, 1.8, true)
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(pos + dir * 6.0, pos + dir * 14.0, COLOR_SHADOW, 3.0)
		draw_line(pos + dir * 6.0, pos + dir * 14.0, COLOR_HUD_GREEN, 1.8)

func _get_main_scene() -> Node:
	var n: Node = get_parent()
	while n != null:
		if n.has_method("get_team_runways"):
			return n
		n = n.get_parent()
	return null

func _get_friendly_runway() -> Dictionary:
	var main_sc := _get_main_scene()
	if main_sc == null or not main_sc.has_method("_is_tdm_mode") or not main_sc._is_tdm_mode():
		return {}
	var my_team: int = int(local_visual_ref.get("team", 1))
	var rws: Array = main_sc.get_team_runways()
	for rw in rws:
		if int(rw.get("team", 1)) == my_team:
			return rw
	return rws[0] if not rws.is_empty() else {}

func _draw_runway_radar_marker(center: Vector2, radius: float, max_range: float, player_pos: Vector3, inv_basis: Basis) -> void:
	var rw := _get_friendly_runway()
	if rw.is_empty():
		return
	var rw_pos: Vector3 = rw.get("center", Vector3.ZERO)
	var rel_local: Vector3 = inv_basis * (rw_pos - player_pos)
	var horiz_dist := Vector2(rel_local.x, rel_local.z).length()
	var clamped_ratio := clampf(horiz_dist / maxf(1.0, max_range), 0.0, 0.94)
	var angle := atan2(rel_local.x, -rel_local.z)
	_draw_runway_map_icon(center + Vector2(sin(angle), -cos(angle)) * (clamped_ratio * radius))

func _draw_runway_map_icon(icon_pos: Vector2) -> void:
	var bcol := Color(0.28, 0.98, 0.62, 0.96)
	var box := Rect2(icon_pos - Vector2(6.5, 6.5), Vector2(13.0, 13.0))
	draw_rect(box, Color(0.02, 0.14, 0.08, 0.92))
	draw_rect(box, bcol, false, 1.5)
	draw_string(ThemeDB.fallback_font, box.position + Vector2(0.0, 10.5), "H", HORIZONTAL_ALIGNMENT_CENTER, 13.0, 10, bcol)

func _draw_gear_indicator(vp_size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	# 1. Home Base friendly landing strip 3D world + screen-edge directional marker (TDM / Realism TDM)
	var rw := _get_friendly_runway()
	if not bomber_view and not rw.is_empty():
		var rw_pos: Vector3 = rw.get("center", Vector3.ZERO) + Vector3.UP * 14.0
		var cam_proj := project_world_to_screen(camera_ref, rw_pos, vp_size, 46.0)
		var local_n := _valid_node3d(local_visual_ref)
		var dist_m: float = local_n.global_position.distance_to(rw_pos) if local_n else 0.0
		var dist_str: String = ("%.1f MI" % (dist_m / 1609.344)) if dist_m >= 480.0 else ("%d FT" % roundi(dist_m * 3.28084))
		var sp: Vector2 = cam_proj.screen_pos
		if bool(cam_proj.is_behind) or bool(cam_proj.is_clamped):
			sp.y = maxf(sp.y, 118.0)
		var bcol := Color(0.28, 0.98, 0.64, 0.95)
		var is_offscreen: bool = bool(cam_proj.is_behind) or bool(cam_proj.is_clamped)
		var box := Rect2(sp - Vector2(9.0, 9.0), Vector2(18.0, 18.0))
		draw_rect(box, Color(0.02, 0.12, 0.08, 0.88))
		draw_rect(box, bcol, false, 1.8)
		draw_string(font, box.position + Vector2(0.0, 13.5), "H", HORIZONTAL_ALIGNMENT_CENTER, 18.0, 12, bcol)
		var lbl := ("◄ HOME BASE · %s ►" % dist_str) if is_offscreen else ("HOME BASE · %s" % dist_str)
		draw_string(font, sp + Vector2(-80.0, -13.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 11, bcol)
		if not is_offscreen and dist_m < 3200.0:
			var rw_name := str(rw.get("name", "AIRFIELD"))
			draw_string(font, sp + Vector2(-95.0, 22.0), rw_name, HORIZONTAL_ALIGNMENT_CENTER, 190.0, 10, Color(0.75, 1.0, 0.88, 0.88))

	# 2. Prominent Airfield Touchdown & 15s Service Countdown Banner (upper-center screen)
	var rearm_p: float = float(local_visual_ref.get("rearm_progress", 0.0))
	var on_fr_rw: bool = bool(local_visual_ref.get("on_friendly_runway", false))
	var is_realism_hud: bool = bool(local_visual_ref.get("realism_mode", false))
	if rearm_p > 0.001:
		var card_w := 340.0
		var card_h := 56.0
		var crect := Rect2((vp_size.x - card_w) * 0.5, vp_size.y * 0.17, card_w, card_h)
		var sec_rem: float = maxf(0.0, (1.0 - clampf(rearm_p, 0.0, 1.0)) * 7.0)
		var pulse_a: float = 0.85 + 0.15 * sin(time_elapsed * 5.0)
		draw_rect(crect, Color(0.015, 0.055, 0.08, 0.90))
		draw_rect(crect, Color(0.24, 0.96, 0.58, pulse_a), false, 1.8)
		var svc_title := "REARM & REPAIR  ·  %.1fs" % sec_rem if is_realism_hud else "AIRFIELD REPAIR  ·  %.1fs" % sec_rem
		draw_string(font, crect.position + Vector2(0.0, 22.0), svc_title, HORIZONTAL_ALIGNMENT_CENTER, card_w, 13, Color(0.42, 1.0, 0.72))
		var pbar := Rect2(crect.position + Vector2(18.0, 34.0), Vector2(card_w - 36.0, 8.0))
		draw_rect(pbar, Color(0.06, 0.14, 0.18, 0.95))
		draw_rect(Rect2(pbar.position, Vector2(pbar.size.x * clampf(rearm_p, 0.0, 1.0), pbar.size.y)), Color(0.24, 0.96, 0.58, 0.95))
	elif on_fr_rw:
		var card_w := 320.0
		var card_h := 42.0
		var crect := Rect2((vp_size.x - card_w) * 0.5, vp_size.y * 0.17, card_w, card_h)
		draw_rect(crect, Color(0.02, 0.055, 0.09, 0.88))
		draw_rect(crect, COLOR_HUD_CYAN, false, 1.6)
		draw_string(font, crect.position + Vector2(0.0, 18.0), "FRIENDLY AIRFIELD", HORIZONTAL_ALIGNMENT_CENTER, card_w, 12, COLOR_HUD_GREEN)
		draw_string(font, crect.position + Vector2(0.0, 34.0), "HOLD [CTRL] TO STOP FOR SERVICE", HORIZONTAL_ALIGNMENT_CENTER, card_w, 10, COLOR_WARN_AMBER)

	# 2b. Gear overspeed warning indicator when player tries to lower gear above max safe speed
	var gear_warn: float = float(local_visual_ref.get("gear_warn_timer", 0.0))
	if gear_warn > 0.01:
		var spd_mph_now := roundi(float(local_visual_ref.get("speed", 0.0)) * 2.23694)
		var flash_on: bool = (int(time_elapsed * 8.0) % 2 == 0)
		var w_col: Color = COLOR_ALERT_RED if flash_on else COLOR_WARN_AMBER
		var w_w := 280.0
		var w_h := 26.0
		var w_rect := Rect2((vp_size.x - w_w) * 0.5, vp_size.y - 156.0, w_w, w_h)
		draw_rect(w_rect, Color(0.14, 0.02, 0.02, 0.90))
		draw_rect(w_rect, w_col, false, 1.8)
		draw_string(font, w_rect.position + Vector2(0.0, 17.5), "GEAR OVERSPEED (%d MPH) · <300 MPH" % spd_mph_now, HORIZONTAL_ALIGNMENT_CENTER, w_w, 11, w_col)

	var gp: float = float(local_visual_ref.get("gear_progress", 0.0))
	var deployed: bool = bool(local_visual_ref.get("gear_deployed", false))
	var on_ground: bool = bool(local_visual_ref.get("on_ground", false))
	var spd_mph_cur := roundi(float(local_visual_ref.get("speed", 0.0)) * 2.23694)
	var th_cur: float = float(local_visual_ref.get("throttle", 0.0))
	var cs_active: bool = bool(cutscene_hud_state.get("active", false))

	# 2c. Contextual On-Screen Takeoff & Landing Hints (skipped during cutscenes, bomber view, or active service)
	if not bomber_view and not cs_active and rearm_p <= 0.001 and not bool(local_visual_ref.get("destroyed", false)):
		if on_ground and not on_fr_rw:
			var hint_w := 430.0
			var hint_h := 54.0
			var hrect := Rect2((vp_size.x - hint_w) * 0.5, vp_size.y - 186.0, hint_w, hint_h)
			var hcol := COLOR_HUD_CYAN if spd_mph_cur < 35 else COLOR_HUD_GREEN
			draw_rect(hrect, Color(0.015, 0.05, 0.085, 0.86))
			draw_rect(hrect, hcol * Color(1, 1, 1, 0.85), false, 1.5)
			if spd_mph_cur < 35:
				var th_pulse: float = 0.72 + 0.28 * absf(sin(time_elapsed * 5.0))
				var line1_col := Color(1.0, 0.84, 0.30, th_pulse) if th_cur < 0.25 else COLOR_HUD_GREEN
				draw_string(font, hrect.position + Vector2(0.0, 17.0), "TAKEOFF  ·  HOLD [R] THROTTLE UP  ·  [SHIFT] AFTERBURNER", HORIZONTAL_ALIGNMENT_CENTER, hint_w, 11, line1_col)
				draw_string(font, hrect.position + Vector2(0.0, 35.0), "STEER [Q / E]  ·  PULL BACK [S] AT SPEED TO LIFT OFF", HORIZONTAL_ALIGNMENT_CENTER, hint_w, 10, Color(0.78, 0.92, 0.98, 0.90))
			else:
				draw_string(font, hrect.position + Vector2(0.0, 17.0), "ROTATE FOR TAKEOFF  ·  PULL BACK [S] OR AIM UP", HORIZONTAL_ALIGNMENT_CENTER, hint_w, 11, COLOR_HUD_GREEN)
				draw_string(font, hrect.position + Vector2(0.0, 35.0), "ONCE AIRBORNE: PRESS [G] TO RETRACT LANDING GEAR", HORIZONTAL_ALIGNMENT_CENTER, hint_w, 10, Color(0.78, 0.92, 0.98, 0.90))
		elif not on_ground and not rw.is_empty():
			var local_n2 := _valid_node3d(local_visual_ref)
			if local_n2 != null:
				var rw_c: Vector3 = rw.get("center", Vector3.ZERO)
				var to_rw: Vector3 = rw_c - local_n2.global_position
				var rw_dist: float = to_rw.length()
				var fwd_l: Vector3 = -local_n2.global_basis.z
				var heading_toward: bool = rw_dist > 10.0 and fwd_l.dot(to_rw / rw_dist) > 0.35
				var hp_now: float = float(local_visual_ref.get("hp", 100.0))
				var hp_max_l: float = maxf(1.0, float(local_visual_ref.get("max_hp", 100.0)))
				var wants_land: bool = deployed or (hp_now / hp_max_l < 0.70) or (is_realism_hud and int(local_visual_ref.get("reserve_ammo", 400)) < 140)
				if rw_dist <= 1650.0 and (heading_toward or deployed) and wants_land:
					var lh_w := 440.0
					var lh_h := 54.0
					var lrect := Rect2((vp_size.x - lh_w) * 0.5, vp_size.y - 186.0, lh_w, lh_h)
					var lcol := COLOR_WARN_AMBER if spd_mph_cur > 290 else (COLOR_HUD_GREEN if deployed else COLOR_HUD_CYAN)
					draw_rect(lrect, Color(0.015, 0.05, 0.085, 0.86))
					draw_rect(lrect, lcol * Color(1, 1, 1, 0.85), false, 1.5)
					var l_step1 := ""
					if spd_mph_cur > 290:
						l_step1 = "LANDING  ·  SLOW <300 MPH: [C] CUT THROTTLE  ·  [CTRL] AIRBRAKE"
					elif not deployed:
						l_step1 = "LANDING  ·  PRESS [G] TO LOWER LANDING GEAR"
					else:
						l_step1 = "LANDING  ·  GEAR DOWN  ·  LEVEL WINGS & TOUCH DOWN SMOOTHLY"
					draw_string(font, lrect.position + Vector2(0.0, 17.0), l_step1, HORIZONTAL_ALIGNMENT_CENTER, lh_w, 11, lcol)
					draw_string(font, lrect.position + Vector2(0.0, 35.0), "ON TOUCHDOWN: HOLD [CTRL] BRAKE TO STOP & REARM", HORIZONTAL_ALIGNMENT_CENTER, lh_w, 10, Color(0.78, 0.92, 0.98, 0.90))

	if gp <= 0.01 and not deployed and not on_ground:
		return
	var txt := ""
	var col := COLOR_HUD_GREEN
	if on_ground:
		txt = "ON GROUND · [R] THROTTLE UP" if spd_mph_cur <= 2 else "ON GROUND · [CTRL] WHEEL BRAKE"
		col = COLOR_HUD_CYAN
	elif gp >= 0.99:
		txt = "GEAR DOWN  ·  PRESS [G] TO RETRACT" if spd_mph_cur > 165 else "GEAR DOWN  [G]"
		col = COLOR_WARN_AMBER if spd_mph_cur > 240 else COLOR_HUD_GREEN
	else:
		txt = ("GEAR EXTENDING %d%%" if deployed else "GEAR RETRACTING %d%%") % roundi(gp * 100.0)
		col = COLOR_OCCLUDED_AMBER
	var pill_w := 260.0
	var pill_h := 24.0
	var rect := Rect2((vp_size.x - pill_w) * 0.5, vp_size.y - 122.0, pill_w, pill_h)
	draw_rect(rect, Color(0.02, 0.05, 0.08, 0.78))
	draw_rect(rect, col * 0.85, false, 1.5)
	draw_string(font, rect.position + Vector2(0.0, 17.0), txt, HORIZONTAL_ALIGNMENT_CENTER, pill_w, 12, col)

func _draw_mouse_aim(cursor: Vector2, bore: Vector2) -> void:
	if cursor.distance_to(bore) > 12.0:
		draw_line(bore, cursor, Color(0.35, 0.85, 1.0, 0.45), 1.5)
	draw_circle(cursor, 2.5, COLOR_HUD_CYAN)
	draw_arc(cursor, 16.0, 0.0, TAU, 24, COLOR_SHADOW, 3.0, true)
	draw_arc(cursor, 16.0, 0.0, TAU, 24, COLOR_HUD_CYAN, 2.0, true)

func _draw_cockpit_aim_indicator(center: Vector2, pal: Dictionary) -> void:
	var pri: Color = pal.get("primary", COLOR_HUD_CYAN)
	var acc: Color = pal.get("accent", COLOR_HUD_CYAN)
	var is_raw_stick: bool = bool(local_visual_ref.get("is_raw_stick", false))
	if is_raw_stick:
		# Raw joystick / controller deflection indicator relative to center boresight
		var stick: Vector2 = local_visual_ref.get("stick_input", Vector2.ZERO)
		var ring_r := 72.0
		var ring_col := Color(pri.r, pri.g, pri.b, 0.28)
		draw_arc(center, ring_r, 0.0, TAU, 36, ring_col, 1.2, true)
		for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(center + dir * (ring_r - 5.0), center + dir * (ring_r + 3.0), ring_col * 1.4, 1.4)
		var defl := Vector2(clampf(stick.x, -1.0, 1.0), clampf(-stick.y, -1.0, 1.0))
		if defl.length() > 1.0:
			defl = defl.normalized()
		var pip: Vector2 = center + defl * ring_r
		if defl.length() > 0.04:
			draw_line(center, pip, Color(acc.r, acc.g, acc.b, 0.50), 1.6)
		var d_sz := 6.5
		var pts := PackedVector2Array([
			pip + Vector2(0.0, -d_sz),
			pip + Vector2(d_sz, 0.0),
			pip + Vector2(0.0, d_sz),
			pip + Vector2(-d_sz, 0.0),
			pip + Vector2(0.0, -d_sz),
		])
		draw_polyline(pts, COLOR_SHADOW, 3.2, true)
		draw_polyline(pts, acc, 1.8, true)
		draw_circle(pip, 2.0, acc)
	elif mouse_aim_ref and "virtual_cursor" in mouse_aim_ref:
		# Mouse-aim virtual cursor + tether line relative to center boresight
		var cursor: Vector2 = mouse_aim_ref.virtual_cursor
		var dist := cursor.distance_to(center)
		if dist > 8.0:
			draw_line(center, cursor, Color(acc.r, acc.g, acc.b, 0.42), 1.5)
		draw_arc(cursor, 13.0, 0.0, TAU, 24, COLOR_SHADOW, 3.0, true)
		draw_arc(cursor, 13.0, 0.0, TAU, 24, acc, 1.8, true)
		draw_circle(cursor, 2.2, acc)

func _draw_flight_path_marker(pos: Vector2) -> void:
	var col := Color(0.65, 1.0, 0.35, 0.9)
	draw_circle(pos, 5.0, Color(0, 0, 0, 0.4))
	draw_arc(pos, 5.0, 0.0, TAU, 16, col, 1.8, true)
	draw_line(pos + Vector2(-5, 0), pos + Vector2(-14, 0), col, 2.0)
	draw_line(pos + Vector2(5, 0), pos + Vector2(14, 0), col, 2.0)
	draw_line(pos + Vector2(0, -5), pos + Vector2(0, -12), col, 2.0)

func _draw_target_diamond(proj: Dictionary, diamond: Dictionary, pid: int, lock: Dictionary, pilot_lbl: String = "", is_ally: bool = false, pal: Dictionary = {}) -> void:
	var pos: Vector2 = proj.screen_pos
	var half_s: float = diamond.size_px * 0.5
	var is_solid: bool = diamond.style == "solid"
	var friendly_col: Color = Color("3dff6e")
	var hostile_col: Color = pal.get("alert", COLOR_ALERT_RED)
	var occ_col: Color = pal.get("warn", COLOR_OCCLUDED_AMBER) * Color(1, 1, 1, 0.65)
	var target_vis: Dictionary = visuals_ref.get(pid, {})
	var target_shield: float = float(target_vis.get("spawn_invuln", 0.0))
	var target_ace: bool = (not is_ally) and (active_game_mode != 3) and bool(target_vis.get("is_ace", false))
	var target_nemesis: bool = (not is_ally) and (active_game_mode != 3) and (nemesis_id > 0 and pid == nemesis_id)
	var ace_gold := Color(1.0, 0.84, 0.22, 0.96)
	var nem_magenta := Color(1.0, 0.32, 0.94, 0.96)
	var shield_cyan := Color(0.22, 0.94, 1.0, 0.95)
	var col: Color = friendly_col if is_ally else (shield_cyan if target_shield > 0.05 else (ace_gold if target_ace else (nem_magenta if target_nemesis else (hostile_col if is_solid else occ_col))))

	if proj.is_clamped:
		var angle: float = proj.screen_angle
		var fwd := Vector2(cos(angle), sin(angle))
		var right := Vector2(-fwd.y, fwd.x)
		var tip := pos
		var b1 := tip - fwd * 12.0 + right * 7.0
		var b2 := tip - fwd * 12.0 - right * 7.0
		draw_line(b1, tip, col, 2.0)
		draw_line(tip, b2, col, 2.0)
		return

	var p_top := pos + Vector2(0, -half_s)
	var p_right := pos + Vector2(half_s, 0)
	var p_bottom := pos + Vector2(0, half_s)
	var p_left := pos + Vector2(-half_s, 0)

	if is_solid:
		draw_line(p_top, p_right, col, 2.0)
		draw_line(p_right, p_bottom, col, 2.0)
		draw_line(p_bottom, p_left, col, 2.0)
		draw_line(p_left, p_top, col, 2.0)
	else:
		_draw_dashed_line(p_top, p_right, col, 1.6)
		_draw_dashed_line(p_right, p_bottom, col, 1.6)
		_draw_dashed_line(p_bottom, p_left, col, 1.6)
		_draw_dashed_line(p_left, p_top, col, 1.6)

	# Animated Spawn Shield Ring on protected targets
	if target_shield > 0.05:
		var sr: float = half_s + 5.5 + 1.5 * sin(time_elapsed * 12.0)
		var a0: float = fmod(time_elapsed * 3.5, TAU)
		draw_arc(pos, sr, a0, a0 + PI * 0.75, 16, shield_cyan, 2.0, true)
		draw_arc(pos, sr, a0 + PI, a0 + PI * 1.75, 16, shield_cyan, 2.0, true)
	# Animated Golden Double-Diamond on 5-Killstreak Ace Bounty targets
	elif target_ace:
		var hs2: float = half_s + 5.0 + 2.0 * sin(time_elapsed * 7.0)
		draw_polyline(PackedVector2Array([
			pos + Vector2(0, -hs2), pos + Vector2(hs2, 0),
			pos + Vector2(0, hs2), pos + Vector2(-hs2, 0), pos + Vector2(0, -hs2),
		]), ace_gold * Color(1, 1, 1, 0.85), 1.8, true)
	# Animated Magenta Corner Brackets on Nemesis Revenge target
	elif target_nemesis:
		var br: float = half_s + 6.0 + 2.0 * sin(time_elapsed * 9.0)
		var bl: float = 6.0
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var cp := pos + Vector2(sx * br, sy * br)
				draw_line(cp, cp + Vector2(-sx * bl, 0.0), nem_magenta, 2.0)
				draw_line(cp, cp + Vector2(0.0, -sy * bl), nem_magenta, 2.0)

	var base_name := pilot_lbl if not pilot_lbl.is_empty() else ("P%d" % pid)
	var tag := ""
	if is_ally:
		tag = "%s  %s" % [base_name, diamond.range_text]
	elif target_shield > 0.05:
		tag = "SHIELD  %s  %s" % [base_name, diamond.range_text]
	elif target_ace:
		tag = "ACE +150  %s  %s" % [base_name, diamond.range_text]
	elif target_nemesis:
		tag = "NEMESIS  %s  %s" % [base_name, diamond.range_text]
	else:
		tag = "%s  %s" % [base_name, diamond.range_text]
	draw_string(ThemeDB.fallback_font, pos + Vector2(half_s + 6.0, 4.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)

	if lock.visible and not is_ally:
		var r: float = half_s + 10.0
		draw_arc(pos, r, 0.0, TAU, 24, Color(1.0, 0.85, 0.2, 0.25), 1.5, true)
		if lock.is_locked:
			var flash: bool = (int(time_elapsed * 10.0) % 2) == 0
			var lock_col: Color = Color(1.0, 0.2, 0.2) if flash else Color(1.0, 0.95, 0.3)
			draw_arc(pos, r, 0.0, TAU, 32, lock_col, 2.5, true)
			for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(pos + dir * (r + 8.0), pos + dir * (r + 2.0), lock_col, 2.5)
			draw_string(ThemeDB.fallback_font, pos + Vector2(-45.0, -half_s - 8.0), "► MISSILE LOCK ◄", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, lock_col)
		else:
			draw_arc(pos, r, lock.start_angle, lock.start_angle + lock.sweep_angle, 28, lock.color, 2.5, true)
			draw_string(ThemeDB.fallback_font, pos + Vector2(-35.0, -half_s - 8.0), "ACQUIRING", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, lock.color)

func _draw_dashed_line(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var delta := b - a
	var len_val := delta.length()
	var dir := delta.normalized()
	var step := 5.0
	var d := 0.0
	while d < len_val:
		var seg_end: float = minf(d + step * 0.5, len_val)
		draw_line(a + dir * d, a + dir * seg_end, color, width)
		d += step

func _draw_missile_warning_banner(top_center: Vector2, warnings: Dictionary) -> void:
	var pulse: float = 0.6 + 0.4 * sin(time_elapsed * 12.0)
	var banner_w := 340.0
	var banner_h := 52.0
	var rect := Rect2(top_center - Vector2(banner_w * 0.5, 0.0), Vector2(banner_w, banner_h))
	draw_rect(rect, Color(0.12, 0.01, 0.01, 0.85 * pulse))
	draw_rect(rect, Color(1.0, 0.15, 0.15, pulse), false, 2.0)

	var title := "⚠ ENEMY LOCK DETECTED ⚠"
	var count: int = warnings.get("incoming_missiles_count", 0)
	var detail := "COUNTERMEASURES"
	if count > 0:
		title = "⚠ INCOMING MISSILES: %d ⚠" % count
		detail = "REL BRG %+.0f°   ·   %d FT" % [rad_to_deg(float(warnings.incoming_missile_bearing)), roundi(float(warnings.incoming_missile_dist) * 3.28084)]
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(0.0, 20.0), title, HORIZONTAL_ALIGNMENT_CENTER, banner_w, 13, Color(1.0, 0.3, 0.3))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(0.0, 38.0), detail, HORIZONTAL_ALIGNMENT_CENTER, banner_w, 12, Color(0.4, 0.9, 1.0))

func _draw_bomber_sight(plane_pos: Vector3, plane_basis: Basis, speed: float, vp_size: Vector2) -> void:
	var font: Font = ThemeDB.fallback_font
	var center: Vector2 = vp_size * 0.5
	var scope_r: float = minf(vp_size.x, vp_size.y) * 0.44
	var cyan: Color = Color(0.28, 0.92, 1.0, 0.92)
	var green: Color = Color(0.28, 1.0, 0.65, 0.95)
	var amber: Color = Color(1.0, 0.72, 0.18, 0.92)
	var dark_bg: Color = Color(0.01, 0.03, 0.05, 0.80)

	# Crisp circular optical bombsight aperture ring
	draw_arc(center, scope_r, 0.0, TAU, 72, cyan * Color(1, 1, 1, 0.55), 2.0, true)
	draw_arc(center, scope_r + 6.0, 0.0, TAU, 72, cyan * Color(1, 1, 1, 0.22), 1.0, true)

	# Project live CCIP impact point & 3D blast-radius footprint onto ground
	var ccip_hit: bool = bool(bomber_ccip.get("hit", false))
	var ccip_pos: Vector3 = bomber_ccip.get("pos", plane_pos + Vector3(0.0, -200.0, 0.0))
	var ccip_norm: Vector3 = bomber_ccip.get("normal", Vector3.UP)
	var ccip_tti: float = float(bomber_ccip.get("tti", 0.0))
	var blast_r: float = float(bomber_ccip.get("radius", 65.0))
	var sight_pt: Vector2 = center

	if ccip_hit and is_instance_valid(camera_ref):
		var proj_c: Dictionary = project_world_to_screen(camera_ref, ccip_pos, vp_size, 10.0)
		if not proj_c.is_behind:
			sight_pt = proj_c.screen_pos

		# Build tangent basis on ground surface for 3D blast ring projection
		var n: Vector3 = ccip_norm.normalized() if ccip_norm.length_squared() > 0.001 else Vector3.UP
		var ref_axis: Vector3 = Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		var t1: Vector3 = n.cross(ref_axis).normalized()
		var t2: Vector3 = n.cross(t1).normalized()

		# Outer lethal blast ring (65m) + inner core ring (22m)
		var ring_specs := [
			{"r": blast_r, "col": amber * Color(1, 1, 1, 0.78), "w": 2.0, "segs": 32},
			{"r": 22.0, "col": COLOR_ALERT_RED * Color(1, 1, 1, 0.72), "w": 1.6, "segs": 24},
		]
		for spec in ring_specs:
			var r_m: float = float(spec.r)
			var segs: int = int(spec.segs)
			var pts := PackedVector2Array()
			var ok := true
			for i in range(segs + 1):
				var ang: float = TAU * float(i) / float(segs)
				var wp: Vector3 = ccip_pos + (t1 * cos(ang) + t2 * sin(ang)) * r_m
				var pr: Dictionary = project_world_to_screen(camera_ref, wp, vp_size, 0.0)
				if pr.is_behind:
					ok = false
					break
				pts.append(pr.screen_pos)
			if ok and pts.size() >= 4:
				draw_polyline(pts, spec.col, float(spec.w), true)

	# Crosshair & mil-scale ticks centered on sight_pt
	var tick_span: float = scope_r * 0.82
	draw_line(sight_pt - Vector2(tick_span, 0.0), sight_pt - Vector2(18.0, 0.0), cyan * Color(1, 1, 1, 0.65), 1.4)
	draw_line(sight_pt + Vector2(18.0, 0.0), sight_pt + Vector2(tick_span, 0.0), cyan * Color(1, 1, 1, 0.65), 1.4)
	draw_line(sight_pt - Vector2(0.0, tick_span), sight_pt - Vector2(0.0, 18.0), cyan * Color(1, 1, 1, 0.65), 1.4)
	draw_line(sight_pt + Vector2(0.0, 18.0), sight_pt + Vector2(0.0, tick_span), cyan * Color(1, 1, 1, 0.65), 1.4)
	for step in [42.0, 84.0, 126.0, 168.0]:
		if step < tick_span:
			draw_line(sight_pt + Vector2(-step, -5.0), sight_pt + Vector2(-step, 5.0), cyan * Color(1, 1, 1, 0.55), 1.2)
			draw_line(sight_pt + Vector2(step, -5.0), sight_pt + Vector2(step, 5.0), cyan * Color(1, 1, 1, 0.55), 1.2)
			draw_line(sight_pt + Vector2(-5.0, -step), sight_pt + Vector2(5.0, -step), cyan * Color(1, 1, 1, 0.55), 1.2)
			draw_line(sight_pt + Vector2(-5.0, step), sight_pt + Vector2(5.0, step), cyan * Color(1, 1, 1, 0.55), 1.2)
	draw_arc(sight_pt, 14.0, 0.0, TAU, 24, green, 1.8, true)
	draw_circle(sight_pt, 2.5, green)

	# Top Horizon-Hold Banner
	var top_w: float = 380.0
	var top_rect := Rect2(center.x - top_w * 0.5, 18.0, top_w, 30.0)
	draw_rect(top_rect, dark_bg)
	draw_rect(top_rect, green * Color(1, 1, 1, 0.85), false, 1.5)
	draw_string(font, Vector2(top_rect.position.x, top_rect.position.y + 20.0), "BOMBER VIEW  ·  HORIZON HOLD ACTIVE", HORIZONTAL_ALIGNMENT_CENTER, top_w, 13, green)

	# Left Flight Telemetry Panel
	var alt_ft: int = roundi(plane_pos.y * 3.28084)
	var spd_mph: int = roundi(speed * 2.23694)
	var euler := plane_basis.get_euler()
	var hdg_deg: int = roundi(fposmod(rad_to_deg(-euler.y), 360.0)) % 360
	var roll_deg: float = rad_to_deg(euler.z)
	var left_rect := Rect2(22.0, center.y - 68.0, 178.0, 136.0)
	draw_rect(left_rect, dark_bg)
	draw_rect(left_rect, cyan * Color(1, 1, 1, 0.65), false, 1.2)
	draw_string(font, left_rect.position + Vector2(12.0, 22.0), "FLIGHT HOLD", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, cyan)
	draw_string(font, left_rect.position + Vector2(12.0, 48.0), "ALT: %d FT" % alt_ft, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(font, left_rect.position + Vector2(12.0, 74.0), "SPD: %d MPH" % spd_mph, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(font, left_rect.position + Vector2(12.0, 100.0), "HDG: %03d DEG" % hdg_deg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, cyan)
	draw_string(font, left_rect.position + Vector2(12.0, 122.0), "BANK: %+.1f DEG" % roll_deg, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, green if absf(roll_deg) < 4.0 else amber)

	# Right Ordnance & CCIP Panel
	var sec_cd: float = float(local_visual_ref.get("sec_cooldown", 0.0))
	var is_realism: bool = bool(local_visual_ref.get("realism_mode", false))
	var chg: int = int(local_visual_ref.get("missile_charges", local_visual_ref.get("m_chg", 2)))
	var max_chg: int = maxi(1, int(local_visual_ref.get("max_missile_charges", 2)))
	var bomb_ready: bool = sec_cd <= 0.0 and (not is_realism or chg > 0)
	var bomb_txt: String = "GBU-31: READY" if bomb_ready else ("GBU-31: EMPTY (RTB)" if (is_realism and chg <= 0) else "GBU-31: %.1fs" % sec_cd)
	if is_realism and chg > 0:
		bomb_txt = "GBU-31: %d/%d READY" % [chg, max_chg] if sec_cd <= 0.0 else "GBU-31: %d/%d (%.1fs)" % [chg, max_chg, sec_cd]
	var bomb_col: Color = green if bomb_ready else (COLOR_ALERT_RED if (is_realism and chg <= 0) else amber)

	var right_rect := Rect2(vp_size.x - 216.0, center.y - 68.0, 194.0, 136.0)
	draw_rect(right_rect, dark_bg)
	draw_rect(right_rect, cyan * Color(1, 1, 1, 0.65), false, 1.2)
	draw_string(font, right_rect.position + Vector2(12.0, 22.0), "CCIP BOMBSIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, amber)
	draw_string(font, right_rect.position + Vector2(12.0, 48.0), "TTI: %.1f s" % ccip_tti if ccip_hit else "TTI: --.- s", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(font, right_rect.position + Vector2(12.0, 74.0), "BLAST: %d M" % roundi(blast_r), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, amber)
	draw_string(font, right_rect.position + Vector2(12.0, 100.0), "OPTICS: %.1fx" % bomber_zoom, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, cyan)
	draw_string(font, right_rect.position + Vector2(12.0, 122.0), bomb_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, bomb_col)

	# Bottom Controls Bar
	var hint_w: float = 610.0
	var hint_rect := Rect2(center.x - hint_w * 0.5, vp_size.y - 42.0, hint_w, 26.0)
	draw_rect(hint_rect, dark_bg)
	draw_rect(hint_rect, cyan * Color(1, 1, 1, 0.45), false, 1.0)
	draw_string(font, Vector2(hint_rect.position.x, hint_rect.position.y + 18.0), "[LMB / RMB] DROP GBU-31  ·  [WHEEL] ZOOM  ·  [Q/E, A/D] ALIGN  ·  [B / V / W / S] EXIT", HORIZONTAL_ALIGNMENT_CENTER, hint_w, 11, Color(0.82, 0.94, 1.0, 0.95))

func _draw_attack_defend_overlay(plane_pos: Vector3, vp_size: Vector2, bar_y: float = 76.0) -> void:
	var main_sc := _get_main_scene()
	if main_sc == null or not main_sc.has_method("_is_attack_defend_mode") or not main_sc._is_attack_defend_mode():
		return
	var font: Font = ThemeDB.fallback_font
	var my_team: int = int(wso_state_ref.get("team", 1)) if wso_mode else int(local_visual_ref.get("team", 1))
	var is_attacker: bool = (my_team == 1)
	var tickets: int = int(main_sc.attacker_tickets)
	var max_tickets: int = int(main_sc.ATTACK_DEFEND_TICKETS)
	var obj_alive: int = int(main_sc.attack_defend_objectives_alive)
	var obj_total: int = int(main_sc.attack_defend_objectives_total)
	var time_left: float = maxf(0.0, float(main_sc._match_duration()) - float(main_sc.match_time))
	var mins: int = int(time_left) / 60
	var secs: int = int(time_left) % 60

	# Top Objective Status Pill (positioned cleanly below Bomber View banner or top flight readout strip)
	var bar_w: float = 470.0
	var bar_rect := Rect2(vp_size.x * 0.5 - bar_w * 0.5, bar_y, bar_w, 28.0)
	var role_col: Color = COLOR_WARN_AMBER if is_attacker else COLOR_HUD_CYAN
	draw_rect(bar_rect, Color(0.01, 0.03, 0.06, 0.84))
	draw_rect(bar_rect, role_col * Color(1, 1, 1, 0.85), false, 1.5)
	var role_str: String = "ATTACK" if is_attacker else "DEFEND"
	var hdr: String = "%s  ·  TICKETS: %d/%d  ·  OBJECTIVES: %d/%d  ·  %02d:%02d" % [role_str, tickets, max_tickets, obj_alive, obj_total, mins, secs]
	draw_string(font, Vector2(bar_rect.position.x, bar_rect.position.y + 19.0), hdr, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 12, role_col)

	# 3D World & Bombsight Objective Diamonds for all surviving Defender ground/naval targets
	if not is_instance_valid(camera_ref):
		return
	var targets: Dictionary = main_sc.attack_defend_targets
	var obj_col: Color = COLOR_ALERT_RED if is_attacker else COLOR_HUD_GREEN
	for tid in targets:
		var t: Dictionary = targets[tid]
		if bool(t.get("destroyed", false)):
			continue
		var wpos: Vector3 = Vector3(t.get("pos", Vector3.ZERO)) + Vector3(0.0, 14.0, 0.0)
		var pr: Dictionary = project_world_to_screen(camera_ref, wpos, vp_size, 36.0)
		if pr.is_behind:
			continue
		var sp: Vector2 = pr.screen_pos
		var sz: float = 8.0
		var dpts := PackedVector2Array([
			sp + Vector2(0.0, -sz),
			sp + Vector2(sz, 0.0),
			sp + Vector2(0.0, sz),
			sp + Vector2(-sz, 0.0),
			sp + Vector2(0.0, -sz),
		])
		draw_polyline(dpts, obj_col, 1.8, true)
		var dist_m: float = plane_pos.distance_to(wpos)
		var dist_str: String = "%.1f MI" % (dist_m * 0.000621371) if dist_m >= 500.0 else "%d FT" % roundi(dist_m * 3.28084)
		var short_lbl: String = str(t.get("kind", "OBJ")).replace("_", " ").to_upper()
		draw_string(font, sp + Vector2(-70.0, -13.0), "%s · %s" % [short_lbl, dist_str], HORIZONTAL_ALIGNMENT_CENTER, 140.0, 10, obj_col)
		# Compact HP bar under diamond
		var hp_ratio: float = clampf(float(t.get("hp", 1.0)) / maxf(1.0, float(t.get("max_hp", 1.0))), 0.0, 1.0)
		var hbw: float = 34.0
		draw_rect(Rect2(sp + Vector2(-hbw * 0.5, 11.0), Vector2(hbw, 4.0)), Color(0.02, 0.04, 0.06, 0.85))
		draw_rect(Rect2(sp + Vector2(-hbw * 0.5, 11.0), Vector2(hbw * hp_ratio, 4.0)), obj_col)

func _draw_base_defense_diamonds(plane_pos: Vector3, vp_size: Vector2, team_override: int = 0) -> void:
	if not is_instance_valid(camera_ref) or active_game_mode < 2:
		return
	var main_sc := _get_main_scene()
	if main_sc == null or not main_sc.has_method("get_enemy_base_defenses"):
		return
	var my_team: int = team_override if team_override > 0 else int(local_visual_ref.get("team", 0))
	if my_team <= 0:
		return
	var defs: Array = main_sc.get_enemy_base_defenses(my_team, plane_pos)
	if defs.is_empty():
		return
	var font := ThemeDB.fallback_font
	for d in defs:
		if bool(d.get("destroyed", false)):
			continue
		var wpos: Vector3 = Vector3(d.get("pos", Vector3.ZERO)) + Vector3(0.0, 6.0, 0.0)
		var dist_m: float = plane_pos.distance_to(wpos)
		if dist_m > 2600.0:
			continue
		var pr: Dictionary = project_world_to_screen(camera_ref, wpos, vp_size, 36.0)
		if pr.is_behind:
			continue
		var sp: Vector2 = pr.screen_pos
		var is_sam: bool = str(d.get("kind", "aaa")) == "sam"
		var has_los: bool = bool(d.get("los", true))
		var base_col: Color = Color(1.0, 0.45, 0.16, 0.94) if is_sam else Color(1.0, 0.76, 0.22, 0.94)
		var dcol: Color = base_col if has_los else Color(base_col.r * 0.72, base_col.g * 0.72, base_col.b * 0.75, 0.40)
		var sz: float = 6.5 if has_los else 5.8
		if has_los:
			var dpts := PackedVector2Array([
				sp + Vector2(0.0, -sz),
				sp + Vector2(sz, 0.0),
				sp + Vector2(0.0, sz),
				sp + Vector2(-sz, 0.0),
				sp + Vector2(0.0, -sz),
			])
			draw_polyline(dpts, dcol, 1.6, true)
			# Pulsing hot center dot when exposed AAA/SAM is within lethal range
			var threat_range: float = 1600.0 if is_sam else 820.0
			if dist_m <= threat_range:
				var pulse_r: float = 2.0 + 0.9 * absf(sin(time_elapsed * 9.0))
				draw_circle(sp, pulse_r, Color(1.0, 0.25, 0.16, 0.95))
		else:
			# Behind terrain: broken/dashed diamond + diagonal occlusion slash so terrain cover is unmistakable
			var top_p := sp + Vector2(0.0, -sz)
			var right_p := sp + Vector2(sz, 0.0)
			var bot_p := sp + Vector2(0.0, sz)
			var left_p := sp + Vector2(-sz, 0.0)
			draw_line(top_p, top_p.lerp(right_p, 0.48), dcol, 1.3, true)
			draw_line(right_p, right_p.lerp(bot_p, 0.48), dcol, 1.3, true)
			draw_line(bot_p, bot_p.lerp(left_p, 0.48), dcol, 1.3, true)
			draw_line(left_p, left_p.lerp(top_p, 0.48), dcol, 1.3, true)
			draw_line(sp + Vector2(-sz * 0.75, sz * 0.75), sp + Vector2(sz * 0.75, -sz * 0.75), dcol, 1.1, true)
		var dist_str: String = "%.1f MI" % (dist_m * 0.000621371) if dist_m >= 500.0 else "%d FT" % roundi(dist_m * 3.28084)
		var tag: String = ("SAM" if is_sam else "AAA") + ("" if has_los else " [MASKED]")
		var lbl: String = tag + " · " + dist_str
		draw_string(font, sp + Vector2(-68.0, -10.5), lbl, HORIZONTAL_ALIGNMENT_CENTER, 136.0, 9, dcol)
		var hp_ratio: float = clampf(float(d.get("hp", 1.0)) / maxf(1.0, float(d.get("max_hp", 1.0))), 0.0, 1.0)
		var hbw: float = 26.0
		draw_rect(Rect2(sp + Vector2(-hbw * 0.5, 9.0), Vector2(hbw, 3.0)), Color(0.02, 0.04, 0.06, 0.85 if has_los else 0.42))
		draw_rect(Rect2(sp + Vector2(-hbw * 0.5, 9.0), Vector2(hbw * hp_ratio, 3.0)), dcol)

func _draw_aaa_warning_overlay(vp_size: Vector2, top_y: float) -> float:
	var font := ThemeDB.fallback_font
	var cx: float = vp_size.x * 0.5
	if time_elapsed < _aaa_warn_until:
		var aw := 340.0
		var ah := 24.0
		var arect_aaa := Rect2(cx - aw * 0.5, top_y, aw, ah)
		var hit_now: bool = time_elapsed < _aaa_hit_until
		var flash_a: bool = (int(time_elapsed * 10.0) % 2) == 0
		var acol: Color = Color(1.0, 0.28, 0.16, 0.96) if (hit_now or flash_a) else Color(1.0, 0.72, 0.20, 0.92)
		draw_rect(arect_aaa, Color(0.26, 0.05, 0.02, 0.90) if hit_now else Color(0.18, 0.09, 0.02, 0.86))
		draw_rect(arect_aaa, acol, false, 1.6)
		var msg_aaa: String = "AAA FLAK HIT!  |  EVADE OR DESTROY TURRET" if hit_now else "AAA FLAK FIRE  |  EVADE OR DESTROY TURRET"
		draw_string(font, arect_aaa.position + Vector2(0.0, 16.5), msg_aaa, HORIZONTAL_ALIGNMENT_CENTER, aw, 11, acol)
		top_y += ah + 6.0
	if time_elapsed < _aaa_hit_until:
		var hf_alpha: float = clampf((_aaa_hit_until - time_elapsed) / 0.55, 0.0, 1.0) * 0.36
		var edge_col := Color(1.0, 0.14, 0.08, hf_alpha)
		var bw_e := 22.0
		draw_rect(Rect2(0.0, 0.0, vp_size.x, bw_e), edge_col)
		draw_rect(Rect2(0.0, vp_size.y - bw_e, vp_size.x, bw_e), edge_col)
		draw_rect(Rect2(0.0, bw_e, bw_e, vp_size.y - bw_e * 2.0), edge_col)
		draw_rect(Rect2(vp_size.x - bw_e, bw_e, bw_e, vp_size.y - bw_e * 2.0), edge_col)
	return top_y

func _draw_pilot_wso_badge(vp_size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var wname: String = str(pilot_wso_badge.get("wso_name", "WSO")).left(12).to_upper()
	var wflr: int = int(pilot_wso_badge.get("wso_flares", 4))
	var lsr: bool = bool(pilot_wso_badge.get("designate_active", false))
	var bw := 230.0
	var bh := 46.0
	var rect := Rect2(Vector2(vp_size.x - bw - 20.0, 74.0), Vector2(bw, bh))
	draw_rect(rect, Color(0.015, 0.045, 0.04, 0.82))
	draw_rect(rect, COLOR_WARN_AMBER if lsr else COLOR_HUD_GREEN, false, 1.5)
	draw_string(font, rect.position + Vector2(10.0, 18.0), "WSO ABOARD: %s" % wname, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_HUD_GREEN)
	var sub := "FLARES: %d  ·  %s" % [wflr, "LASER LOCK 2X" if lsr else "POD STBY"]
	draw_string(font, rect.position + Vector2(10.0, 36.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_WARN_AMBER if lsr else COLOR_HUD_CYAN)

func _draw_wso_hud(vp_size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var ws: Dictionary = wso_state_ref
	var cx := vp_size.x * 0.5
	var cy := vp_size.y * 0.5
	var col := COLOR_HUD_GREEN
	var amb := COLOR_WARN_AMBER
	var red := COLOR_ALERT_RED
	var cyan := COLOR_HUD_CYAN

	var lsr_on: bool = bool(ws.get("designate_active", false))
	var des_tid: int = int(ws.get("designate_target_id", 0))
	var des_name: String = str(ws.get("designate_target_name", ""))
	var flir_idx: int = int(ws.get("flir_mode", 1))
	var flir_lbl: String = ["EO-TV", "FLIR WHOT", "FLIR NVG"][clampi(flir_idx, 0, 2)]
	var zoom_x: float = float(ws.get("tgp_zoom", 1.0))
	var yaw_deg: float = rad_to_deg(float(ws.get("gimbal_yaw", 0.0)))
	var pitch_deg: float = rad_to_deg(float(ws.get("gimbal_pitch", -0.35)))
	var sel_wpn: int = int(ws.get("selected_weapon", 0))
	var agm_n: int = int(ws.get("agm_ammo", 2))
	var a2a_n: int = int(ws.get("a2a_ammo", 2))
	var wso_flr: int = int(ws.get("wso_flares", 4))
	var wso_max_flr: int = maxi(1, int(ws.get("wso_max_flares", 4)))
	var wso_flr_cd: float = float(ws.get("wso_flare_cd", 0.0))
	var pilot_name: String = str(ws.get("pilot_name", "PILOT")).left(14).to_upper()
	var pilot_hp: float = float(ws.get("pilot_hp", 100.0))
	var pilot_max_hp: float = maxf(1.0, float(ws.get("pilot_max_hp", 100.0)))

	# Flight notice toast at top center
	if not flight_notice.is_empty():
		var nr := Rect2(Vector2(cx - 280.0, 18.0), Vector2(560.0, 28.0))
		draw_rect(nr, Color(0.015, 0.04, 0.06, 0.85))
		draw_rect(nr, amb, false, 1.4)
		draw_string(font, nr.position + Vector2(0.0, 19.0), flight_notice, HORIZONTAL_ALIGNMENT_CENTER, nr.size.x, 12, amb)

	var pred_active: bool = bool(ws.get("predator_active", false))
	if pred_active:
		# Predator FPV Missile Nose Camera HUD
		var p_info: Dictionary = ws.get("predator_info", {})
		var p_vel: Vector3 = p_info.get("velocity", p_info.get("v", Vector3.ZERO))
		var p_pos: Vector3 = p_info.get("position", p_info.get("p", Vector3.ZERO))
		var p_fuel: float = float(p_info.get("fuel", maxf(0.0, float(p_info.get("max_lifetime", 18.0)) - float(p_info.get("lifetime", 0.0)))))
		var p_fuel_max: float = maxf(0.1, float(p_info.get("fuel_max", 18.0)))
		var fuel_pct: int = clampi(roundi((p_fuel / p_fuel_max) * 100.0), 0, 100)
		var fuel_empty: bool = p_fuel <= 0.01
		var p_col := red if fuel_empty else amb
		draw_arc(Vector2(cx, cy), 42.0, 0.0, TAU, 32, p_col * Color(1, 1, 1, 0.75), 1.8, true)
		draw_line(Vector2(cx - 64.0, cy), Vector2(cx - 14.0, cy), p_col, 2.0)
		draw_line(Vector2(cx + 14.0, cy), Vector2(cx + 64.0, cy), p_col, 2.0)
		draw_line(Vector2(cx, cy - 64.0), Vector2(cx, cy - 14.0), p_col, 2.0)
		draw_line(Vector2(cx, cy + 14.0), Vector2(cx, cy + 64.0), p_col, 2.0)
		draw_circle(Vector2(cx, cy), 3.0, red)
		var hdr_r := Rect2(Vector2(cx - 230.0, 48.0), Vector2(460.0, 28.0))
		draw_rect(hdr_r, Color(0.28, 0.04, 0.02, 0.88) if fuel_empty else Color(0.18, 0.06, 0.02, 0.85))
		draw_rect(hdr_r, p_col, false, 1.5)
		var fuel_str := "FUEL EMPTY · FLAMEOUT!" if fuel_empty else ("FUEL %d%%" % fuel_pct)
		draw_string(font, hdr_r.position + Vector2(0.0, 19.0), "PREDATOR FPV  ·  SPD %d KM/H  ·  ALT %d M  ·  %s" % [roundi(p_vel.length() * 3.6), roundi(p_pos.y), fuel_str], HORIZONTAL_ALIGNMENT_CENTER, hdr_r.size.x, 12, p_col)
		draw_string(font, Vector2(cx - 210.0, vp_size.y - 36.0), "[MOUSE / WASD] STEER  ·  [SHIFT / LMB] BOOST  ·  [T] FLIR  ·  [E / V] EXIT FPV", HORIZONTAL_ALIGNMENT_CENTER, 420.0, 12, cyan)
		var fpv_team: int = int(ws.get("team", local_visual_ref.get("team", 0)))
		var fpv_pilot_id: int = int(ws.get("pilot_id", 0))
		if fpv_team <= 0 and fpv_pilot_id > 0 and visuals_ref.has(fpv_pilot_id):
			fpv_team = int(visuals_ref[fpv_pilot_id].get("team", 0))
		# Draw aircraft targeting squares in Predator FPV camera view
		if is_instance_valid(camera_ref):
			for vid in visuals_ref:
				if vid == fpv_pilot_id or vid == local_id:
					continue
				var v: Dictionary = visuals_ref[vid]
				if v.get("destroyed", false):
					continue
				var vnode := _valid_node3d(v)
				if not vnode:
					continue
				var is_fpv_ally: bool = (_is_team_mode() and fpv_team > 0 and int(v.get("team", 0)) == fpv_team)
				var dist_m: float = p_pos.distance_to(vnode.global_position)
				if dist_m > 5000.0:
					continue
				var pr: Dictionary = project_world_to_screen(camera_ref, vnode.global_position, vp_size, 28.0)
				if pr.is_behind:
					continue
				var sp: Vector2 = pr.screen_pos
				var sq_col: Color = Color("3dff6e") if is_fpv_ally else red
				var sq_half: float = clampf(16.0 - dist_m * 0.002, 10.0, 16.0)
				var sq_rect := Rect2(sp - Vector2(sq_half, sq_half), Vector2(sq_half * 2.0, sq_half * 2.0))
				draw_rect(sq_rect, sq_col, false, 2.0)
				var dist_lbl := ("%.1f KM" % (dist_m / 1000.0)) if dist_m >= 1000.0 else ("%d M" % roundi(dist_m))
				var p_lbl: String = str(v.get("pilot_name", "BOGEY"))
				draw_string(font, sp + Vector2(-60.0, -sq_half - 6.0), p_lbl, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 10, sq_col)
				draw_string(font, sp + Vector2(-60.0, sq_half + 12.0), dist_lbl, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 10, sq_col)
		_draw_base_defense_diamonds(p_pos, vp_size, fpv_team)
		_draw_aaa_warning_overlay(vp_size, 82.0)
		return

	if wso_tgp_view:
		# Fullscreen Belly TGP / FLIR Optical Reticle
		var r_col: Color = amb if lsr_on else col
		var gap := 14.0
		var arm := 48.0
		draw_line(Vector2(cx - gap - arm, cy), Vector2(cx - gap, cy), r_col, 2.0)
		draw_line(Vector2(cx + gap, cy), Vector2(cx + gap + arm, cy), r_col, 2.0)
		draw_line(Vector2(cx, cy - gap - arm), Vector2(cx, cy - gap), r_col, 2.0)
		draw_line(Vector2(cx, cy + gap), Vector2(cx, cy + gap + arm), r_col, 2.0)
		# Tracking gate corner brackets
		var bw := 32.0 if zoom_x < 4.0 else 44.0
		var bl := 12.0
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var c_pt := Vector2(cx + sx * bw, cy + sy * bw)
				draw_line(c_pt, c_pt + Vector2(-sx * bl, 0.0), r_col, 2.0)
				draw_line(c_pt, c_pt + Vector2(0.0, -sy * bl), r_col, 2.0)
		# Azimuth / Elevation readout box above reticle
		draw_string(font, Vector2(cx - 120.0, 62.0), "%s  ·  %.0fX  ·  AZ %+04.0f°  EL %+03.0f°" % [flir_lbl, zoom_x, yaw_deg, pitch_deg], HORIZONTAL_ALIGNMENT_CENTER, 240.0, 13, cyan)
		if lsr_on:
			var l_box := Rect2(Vector2(cx - 110.0, cy + bw + 18.0), Vector2(220.0, 24.0))
			draw_rect(l_box, Color(0.28, 0.14, 0.02, 0.85))
			draw_rect(l_box, amb, false, 1.5)
			var l_txt := "LASER LASE · %s" % (des_name if not des_name.is_empty() else "GROUND PT")
			draw_string(font, l_box.position + Vector2(0.0, 17.0), l_txt, HORIZONTAL_ALIGNMENT_CENTER, l_box.size.x, 12, amb)

		# Project aircraft diamonds in TGP camera view (teammates green, hostiles red, lased amber)
		var pilot_id_v: int = int(ws.get("pilot_id", 0))
		var tgp_local_team: int = int(local_visual_ref.get("team", 0))
		for vid in visuals_ref:
			if vid == pilot_id_v or vid == local_id:
				continue
			var v: Dictionary = visuals_ref[vid]
			if v.get("destroyed", false):
				continue
			var is_tgp_ally: bool = (_is_team_mode() and tgp_local_team > 0 and int(v.get("team", 0)) == tgp_local_team)
			if not is_tgp_ally and active_game_mode == 3 and not is_enemy_spotted_in_realism(vid):
				continue
			var vnode := _valid_node3d(v)
			if not vnode:
				continue
			var pr: Dictionary = project_world_to_screen(camera_ref, vnode.global_position, vp_size, 32.0)
			if pr.is_behind:
				continue
			var sp: Vector2 = pr.screen_pos
			var is_d: bool = (not is_tgp_ally) and (int(vid) == des_tid and lsr_on)
			var d_col: Color = Color("3dff6e") if is_tgp_ally else (amb if is_d else red)
			var dsz: float = 11.0 if is_d else 8.0
			draw_polyline(PackedVector2Array([
				sp + Vector2(0, -dsz), sp + Vector2(dsz, 0), sp + Vector2(0, dsz), sp + Vector2(-dsz, 0), sp + Vector2(0, -dsz)
			]), d_col, 2.0 if is_d else 1.5, true)
			if is_tgp_ally:
				var ally_lbl: String = str(v.get("pilot_name", "P%d" % int(vid)))
				draw_string(font, sp + Vector2(dsz + 5.0, 4.0), "[FRIENDLY %s]" % ally_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, d_col)
			elif is_d:
				draw_string(font, sp + Vector2(-50.0, -16.0), "LASED", HORIZONTAL_ALIGNMENT_CENTER, 100.0, 11, amb)

	# Bottom-Left: WSO Ordnance & Independent Flares Panel
	var bl_rect := Rect2(Vector2(20.0, vp_size.y - 150.0), Vector2(284.0, 130.0))
	draw_rect(bl_rect, Color(0.015, 0.04, 0.04, 0.84))
	draw_rect(bl_rect, col * Color(1, 1, 1, 0.75), false, 1.5)
	draw_string(font, bl_rect.position + Vector2(12.0, 22.0), "WSO STORES  ·  PILOT: %s" % pilot_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, cyan)
	draw_string(font, bl_rect.position + Vector2(12.0, 44.0), "%s[1] LASER AGM/SDB: %d / 2" % ["> " if sel_wpn == 0 else "  ", agm_n], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, amb if sel_wpn == 0 else col)
	draw_string(font, bl_rect.position + Vector2(12.0, 64.0), "%s[2] A2A POD MSL : %d / 2" % ["> " if sel_wpn == 1 else "  ", a2a_n], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, amb if sel_wpn == 1 else col)
	draw_string(font, bl_rect.position + Vector2(12.0, 84.0), "%s[3] PREDATOR FPV: %d / 2" % ["> " if sel_wpn == 2 else "  ", a2a_n], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, amb if sel_wpn == 2 else col)
	var flr_str := "WSO FLARES: %d / %d  %s" % [wso_flr, wso_max_flr, ("READY [X]" if wso_flr_cd <= 0.05 else "(%.1fs)" % wso_flr_cd)]
	draw_string(font, bl_rect.position + Vector2(12.0, 110.0), flr_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, red if wso_flr == 0 else (amb if wso_flr_cd > 0.05 else col))

	# Bottom-Right: Jet Hull + Controls Legend
	var br_rect := Rect2(Vector2(vp_size.x - 320.0, vp_size.y - 96.0), Vector2(300.0, 76.0))
	draw_rect(br_rect, Color(0.015, 0.04, 0.04, 0.82))
	draw_rect(br_rect, col * Color(1, 1, 1, 0.6), false, 1.4)
	var hp_pct: int = roundi(clampf(pilot_hp / pilot_max_hp, 0.0, 1.0) * 100.0)
	draw_string(font, br_rect.position + Vector2(12.0, 22.0), "AIRCRAFT HULL: %3d%%  ·  %s" % [hp_pct, "BELLY TGP" if wso_tgp_view else "REAR COCKPIT"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col if hp_pct > 45 else red)
	draw_string(font, br_rect.position + Vector2(12.0, 44.0), "[V] TGP/COCKPIT  [T] FLIR  [WHEEL] ZOOM", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, cyan)
	var can_det: bool = bool(ws.get("can_detach", false))
	var det_str := "[B] FLY SOLO (READY)" if can_det else "[B] SOLO (DEATH/STRIP)"
	draw_string(font, br_rect.position + Vector2(12.0, 62.0), "[RMB] LASER  [LMB] FIRE  [X] FLARES  %s" % det_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, amb if can_det else Color(0.55, 0.72, 0.65, 0.85))

	# Enemy Base AAA & SAM target diamonds + HP bars for WSO (TGP & Rear Cockpit)
	var wso_team: int = int(ws.get("team", local_visual_ref.get("team", 0)))
	var wso_ref_pos: Vector3 = camera_ref.global_position if is_instance_valid(camera_ref) else Vector3.ZERO
	var wso_pid: int = int(ws.get("pilot_id", 0))
	if wso_pid > 0 and visuals_ref.has(wso_pid):
		if wso_team <= 0:
			wso_team = int(visuals_ref[wso_pid].get("team", 0))
		var p_node_w := _valid_node3d(visuals_ref[wso_pid])
		if p_node_w:
			wso_ref_pos = p_node_w.global_position
	_draw_base_defense_diamonds(wso_ref_pos, vp_size, wso_team)

	# Threat warning banner if missile inbound
	var wso_warn_y: float = 92.0
	if bool(ws.get("missile_incoming", false)):
		var wb := Rect2(Vector2(cx - 150.0, wso_warn_y), Vector2(300.0, 30.0))
		draw_rect(wb, Color(0.55, 0.05, 0.05, 0.9))
		draw_rect(wb, red, false, 2.0)
		draw_string(font, wb.position + Vector2(0.0, 21.0), "!! MISSILE INBOUND — DEPLOY FLARES [X] !!", HORIZONTAL_ALIGNMENT_CENTER, wb.size.x, 12, Color.WHITE)
		wso_warn_y += 36.0
	_draw_aaa_warning_overlay(vp_size, wso_warn_y)

func _draw_arcade_status_widgets(vp_size: Vector2) -> void:
	if local_visual_ref.is_empty() or bool(local_visual_ref.get("destroyed", false)):
		return
	var font := ThemeDB.fallback_font
	var cx: float = vp_size.x * 0.5
	var stack_y: float = vp_size.y - 122.0

	# 1. Animated Spawn Shield Progress Bar (clean compact pill)
	var si_rem: float = float(local_visual_ref.get("spawn_invuln", 0.0))
	if si_rem > 0.05:
		var bw := 180.0
		var bh := 22.0
		var rect := Rect2(cx - bw * 0.5, stack_y, bw, bh)
		var frac: float = clampf(si_rem / 2.5, 0.0, 1.0)
		var cyan := Color(0.28, 0.94, 1.0, 0.92)
		draw_rect(rect, Color(0.015, 0.06, 0.09, 0.85))
		draw_rect(Rect2(rect.position + Vector2(2, 2), Vector2((bw - 4.0) * frac, bh - 4.0)), Color(0.18, 0.78, 0.95, 0.36))
		draw_rect(rect, cyan, false, 1.4)
		draw_string(font, rect.position + Vector2(0.0, 15.0), "SHIELD  %.1fs" % si_rem, HORIZONTAL_ALIGNMENT_CENTER, bw, 11, cyan)
		stack_y -= 28.0

	# 2. Animated Out-of-Combat Auto-Repair Indicator (clean bar, no ASCII spam)
	if bool(local_visual_ref.get("regen_active", false)):
		var rw := 180.0
		var rh := 22.0
		var rrect := Rect2(cx - rw * 0.5, stack_y, rw, rh)
		var pulse_g: float = 0.78 + 0.22 * sin(time_elapsed * 7.0)
		var grn := Color(0.28, 1.0, 0.56, pulse_g)
		var edge_a: float = 0.12 + 0.06 * sin(time_elapsed * 6.0)
		draw_rect(Rect2(0.0, 0.0, vp_size.x, 3.0), Color(0.24, 1.0, 0.52, edge_a))
		draw_rect(Rect2(0.0, vp_size.y - 3.0, vp_size.x, 3.0), Color(0.24, 1.0, 0.52, edge_a))
		draw_rect(rrect, Color(0.015, 0.07, 0.04, 0.85))
		draw_rect(rrect, grn, false, 1.4)
		draw_string(font, rrect.position + Vector2(0.0, 15.0), "+ REPAIRING HULL", HORIZONTAL_ALIGNMENT_CENTER, rw, 11, grn)
		stack_y -= 28.0

	# 3. Persistent Ace Overdrive Badge (clean, compact)
	if active_game_mode != 3 and bool(local_visual_ref.get("is_ace", false)):
		var aw := 196.0
		var ah := 22.0
		var arect := Rect2(cx - aw * 0.5, stack_y, aw, ah)
		var pulse_a: float = 0.82 + 0.18 * sin(time_elapsed * 6.0)
		var gold := Color(1.0, 0.84, 0.24, pulse_a)
		draw_rect(arect, Color(0.10, 0.075, 0.015, 0.86))
		draw_rect(arect, gold, false, 1.5)
		var ks_n: int = int(local_visual_ref.get("kill_streak", 5))
		draw_string(font, arect.position + Vector2(0.0, 15.0), "ACE %dx  ·  FAST RELOAD" % ks_n, HORIZONTAL_ALIGNMENT_CENTER, aw, 11, gold)

func _ils_sample_terrain_y(wx: float, wz: float, fallback_y: float) -> float:
	var main_sc := _get_main_scene()
	if main_sc != null:
		var cw := main_sc.get_node_or_null("CityWorld/Terrain")
		if cw != null and cw.has_meta("heightmap_info"):
			var hm: Dictionary = cw.get_meta("heightmap_info")
			var tp := preload("res://tree_prototypes.gd")
			return tp._sample_hm(hm["heights"], int(hm["grid"]), float(hm["world_w"]), float(hm["world_h"]), wx, wz)
	return fallback_y

func _ils_corridor_blocked_score(rw_center: Vector3, rw_len: float, dir_v: Vector3) -> float:
	var thresh: Vector3 = rw_center + dir_v * (rw_len * 0.48)
	var penalty := 0.0
	for gd in [320.0, 720.0, 1180.0]:
		var p: Vector3 = thresh + dir_v * gd
		var ideal_y: float = thresh.y + gd * 0.115 + 10.0
		var ty: float = _ils_sample_terrain_y(p.x, p.z, rw_center.y - 50.0)
		if ty > ideal_y - 18.0:
			penalty += (ty - (ideal_y - 18.0))
	return penalty

func _draw_ils_approach_overlay(plane_pos: Vector3, plane_basis: Basis, vp_size: Vector2) -> void:
	if camera_ref == null or local_visual_ref.is_empty() or bool(local_visual_ref.get("destroyed", false)):
		return
	if bool(local_visual_ref.get("on_ground", false)):
		return
	var rw := _get_friendly_runway()
	if rw.is_empty():
		return
	var rw_center: Vector3 = rw.get("center", Vector3.ZERO)
	var dist_rw: float = plane_pos.distance_to(rw_center)
	if dist_rw > 3000.0 or dist_rw < 110.0:
		return
	# Never show ILS landing hoops while taking off / flying AWAY from the friendly runway!
	var plane_fwd := (-plane_basis.z).normalized()
	var to_rw_dir := (rw_center - plane_pos).normalized()
	if plane_fwd.dot(to_rw_dir) < 0.20:
		return
	# Activate ILS corridor when gear is down, or HP < 65%, or low ammo/missiles in Realism
	var hp_r: float = float(local_visual_ref.get("hp", 100.0)) / maxf(1.0, float(local_visual_ref.get("max_hp", 100.0)))
	var gear_dn: bool = bool(local_visual_ref.get("gear_deployed", false))
	var res_r: float = float(local_visual_ref.get("reserve_ammo", 400)) / maxf(1.0, float(local_visual_ref.get("max_reserve_ammo", 400)))
	var low_msl: bool = int(local_visual_ref.get("missile_charges", 2)) <= 0
	if not (gear_dn or hp_r < 0.65 or (active_game_mode == 3 and (res_r < 0.35 or low_msl))):
		return

	var heading: float = float(rw.get("heading", 0.0))
	var rw_len: float = float(rw.get("length", 620.0))
	var rw_fwd := Vector3(-sin(heading), 0.0, -cos(heading)).normalized()
	# Pick the player's side unless a canyon wall heavily blocks it while the opposite valley end is clear
	var to_plane := (plane_pos - rw_center)
	to_plane.y = 0.0
	var app_dir := -rw_fwd if to_plane.dot(rw_fwd) < 0.0 else rw_fwd
	var pen_cur: float = _ils_corridor_blocked_score(rw_center, rw_len, app_dir)
	var pen_opp: float = _ils_corridor_blocked_score(rw_center, rw_len, -app_dir)
	if pen_cur > 140.0 and pen_opp + 60.0 < pen_cur:
		app_dir = -app_dir
	var thresh_pos := rw_center + app_dir * (rw_len * 0.48)
	var side_dir := Vector3(-app_dir.z, 0.0, app_dir.x).normalized()

	# Project up to 4 animated 3D ILS approach hoops along a terrain-safe 6.5-degree glideslope
	var gate_dists := [240.0, 620.0, 1080.0, 1620.0]
	var pulse_idx: float = fmod(time_elapsed * 2.2, 4.0)
	for gi in range(gate_dists.size()):
		var gd: float = gate_dists[gi]
		var gh: float = gd * 0.115 + 10.0 # ~6.5 deg glideslope
		var g_center: Vector3 = thresh_pos + app_dir * gd + Vector3(0.0, gh, 0.0)
		var terr_y: float = _ils_sample_terrain_y(g_center.x, g_center.z, rw_center.y - 50.0)
		if terr_y > g_center.y + 55.0:
			continue # Sheer canyon wall blocks this outer hoop — never guide player into rock!
		if terr_y > g_center.y - 22.0:
			g_center.y = terr_y + 38.0 # Smoothly lift hoop safely above rolling terrain clearance
		var gw: float = 28.0 + float(gi) * 6.0
		var ght: float = 16.0 + float(gi) * 3.5
		var c_tl := project_world_to_screen(camera_ref, g_center - side_dir * gw + Vector3(0.0, ght, 0.0), vp_size, 12.0)
		var c_tr := project_world_to_screen(camera_ref, g_center + side_dir * gw + Vector3(0.0, ght, 0.0), vp_size, 12.0)
		var c_br := project_world_to_screen(camera_ref, g_center + side_dir * gw - Vector3(0.0, ght, 0.0), vp_size, 12.0)
		var c_bl := project_world_to_screen(camera_ref, g_center - side_dir * gw - Vector3(0.0, ght, 0.0), vp_size, 12.0)
		if c_tl.is_behind or c_tr.is_behind or c_br.is_behind or c_bl.is_behind:
			continue
		var wave_boost: float = clampf(1.0 - absf(pulse_idx - float(3 - gi)), 0.0, 1.0)
		var gcol := Color(0.24, 1.0, 0.62, 0.42 + 0.48 * wave_boost)
		var w_px: float = 1.6 + 1.4 * wave_boost
		draw_polyline(PackedVector2Array([c_tl.screen_pos, c_tr.screen_pos, c_br.screen_pos, c_bl.screen_pos, c_tl.screen_pos]), gcol, w_px, true)

	# Compact ILS Localizer & Glideslope deviation indicator
	var rel := plane_pos - thresh_pos
	var along: float = maxf(60.0, rel.dot(app_dir))
	var lat_err: float = clampf(rel.dot(side_dir) / (along * 0.18), -1.0, 1.0)
	var ideal_y: float = along * 0.115 + 10.0
	var gs_err: float = clampf((rel.y - ideal_y) / maxf(25.0, along * 0.08), -1.0, 1.0)
	var box_s := 76.0
	var bpos := Vector2(vp_size.x * 0.5 - box_s * 0.5, vp_size.y * 0.72)
	var brect := Rect2(bpos, Vector2(box_s, box_s))
	draw_rect(brect, Color(0.015, 0.05, 0.06, 0.74))
	draw_rect(brect, Color(0.24, 1.0, 0.62, 0.75), false, 1.4)
	var bc := bpos + Vector2(box_s * 0.5, box_s * 0.5)
	draw_circle(bc, 3.0, Color(0.24, 1.0, 0.62, 0.85))
	# Localizer (vertical line moving left/right) & Glideslope (horizontal line moving up/down)
	var loc_x: float = bc.x - lat_err * (box_s * 0.42)
	var gs_y: float = bc.y + gs_err * (box_s * 0.42)
	var aligned: bool = absf(lat_err) < 0.25 and absf(gs_err) < 0.25
	var n_col := Color(0.32, 1.0, 0.56, 0.95) if aligned else Color(1.0, 0.80, 0.22, 0.92)
	draw_line(Vector2(loc_x, bpos.y + 6.0), Vector2(loc_x, bpos.y + box_s - 6.0), n_col, 2.0)
	draw_line(Vector2(bpos.x + 6.0, gs_y), Vector2(bpos.x + box_s - 6.0, gs_y), n_col, 2.0)
	var ils_lbl := "ILS ON GLIDESLOPE" if aligned else "ILS APPROACH · %.1fKM" % (dist_rw / 1000.0)
	draw_string(ThemeDB.fallback_font, Vector2(bpos.x - 52.0, bpos.y - 6.0), ils_lbl, HORIZONTAL_ALIGNMENT_CENTER, box_s + 104.0, 10, n_col)

func _draw_awacs_and_streak_overlays(plane_pos: Vector3, _plane_basis: Basis, vp_size: Vector2, start_y: float = 114.0) -> void:
	var font := ThemeDB.fallback_font
	var cx: float = vp_size.x * 0.5
	var top_y: float = start_y

	# Detect newly spotted hostiles in Realism TDM and emit AWACS radio bearing callout
	if active_game_mode == 3 and not local_visual_ref.is_empty():
		var local_team: int = int(local_visual_ref.get("team", 0))
		for pid in visuals_ref:
			if pid == local_id:
				continue
			var v: Dictionary = visuals_ref[pid]
			if bool(v.get("destroyed", false)):
				_awacs_known_spotted.erase(pid)
				continue
			var is_ally: bool = (local_team > 0 and int(v.get("team", 0)) == local_team)
			if is_ally:
				continue
			if is_enemy_spotted_in_realism(pid):
				var last_t: float = float(_awacs_known_spotted.get(pid, -99.0))
				if time_elapsed - last_t > 12.0:
					_awacs_known_spotted[pid] = time_elapsed
					var vn := _valid_node3d(v)
					if vn:
						var diff := vn.global_position - plane_pos
						var dist_km: float = diff.length() / 1000.0
						var brg_deg: float = fposmod(rad_to_deg(atan2(diff.x, -diff.z)), 360.0)
						var alt_tag := "HIGH" if diff.y > 120.0 else ("LOW" if diff.y < -120.0 else "LEVEL")
						var src := "WSO RECON" if external_spotted_ids.has(pid) else "AWACS"
						push_awacs_callout("%s: BANDIT BRG %03d° · %s · %.1f KM" % [src, roundi(brg_deg), alt_tag, dist_km], brg_deg)
			else:
				_awacs_known_spotted.erase(pid)

	# 0. Priority Unified Top-Stack: SAM Inbound Warning (zero overlap with streak/AWACS banners)
	if sam_warning_active:
		var sw := 320.0
		var sh := 26.0
		var srect := Rect2(cx - sw * 0.5, top_y, sw, sh)
		var flash_s: bool = (int(time_elapsed * 10.0) % 2) == 0
		var scol: Color = Color(1.0, 0.24, 0.20, 0.96) if flash_s else Color(1.0, 0.78, 0.22, 0.96)
		draw_rect(srect, Color(0.22, 0.025, 0.02, 0.90))
		draw_rect(srect, scol, false, 1.8)
		draw_string(font, srect.position + Vector2(0.0, 17.5), "SAM INBOUND  |  DIVE <95m OR FLARE [X]", HORIZONTAL_ALIGNMENT_CENTER, sw, 11, scol)
		top_y += sh + 6.0

	# 0b. Base AAA Flak Warning + Red Edge Hit Flash
	top_y = _draw_aaa_warning_overlay(vp_size, top_y)

	# 0c. Directional Incoming-Damage Arcs + Red Hit Edge Vignette + High-G/Stall Envelope Feedback
	_draw_g_and_stall_effects(vp_size)
	_draw_damage_indicators(vp_size)
	_draw_radio_feed(vp_size)
	_draw_perf_badge(vp_size)
	if show_controls_help:
		_draw_controls_cheat_sheet(vp_size)

	# 1. Animated Killstreak / Ace Bounty Banner
	if not _streak_banner.is_empty():
		var age: float = time_elapsed - float(_streak_banner.get("started_at", 0.0))
		var dur: float = float(_streak_banner.get("duration", 4.0))
		if age < 0.0 or age >= dur:
			_streak_banner.clear()
		else:
			var enter_t: float = clampf(age / 0.26, 0.0, 1.0)
			var exit_t: float = clampf((dur - age) / 0.42, 0.0, 1.0)
			var alpha: float = minf(enter_t, exit_t)
			var slide_y: float = lerpf(-18.0, 0.0, 1.0 - pow(1.0 - enter_t, 3.0))
			var col: Color = _streak_banner.get("color", Color("ffcf40"))
			col.a *= alpha
			var bw := 360.0
			var bh := 46.0
			var brect := Rect2(cx - bw * 0.5, top_y + slide_y, bw, bh)
			draw_rect(brect, Color(0.02, 0.05, 0.09, 0.88 * alpha))
			draw_rect(brect, col, false, 1.8)
			draw_string(font, brect.position + Vector2(0.0, 19.0), str(_streak_banner.get("title", "")), HORIZONTAL_ALIGNMENT_CENTER, bw, 13, col)
			draw_string(font, brect.position + Vector2(0.0, 36.0), str(_streak_banner.get("subtitle", "")), HORIZONTAL_ALIGNMENT_CENTER, bw, 10, Color(0.88, 0.95, 1.0, alpha))
			top_y += bh + 6.0

	# 2. Animated Realism AWACS Radio Bearing Callout with live waveform bars
	if not _awacs_callout.is_empty():
		var age_a: float = time_elapsed - float(_awacs_callout.get("started_at", 0.0))
		var dur_a: float = float(_awacs_callout.get("duration", 4.2))
		if age_a < 0.0 or age_a >= dur_a:
			_awacs_callout.clear()
		else:
			var alpha_a: float = minf(clampf(age_a / 0.22, 0.0, 1.0), clampf((dur_a - age_a) / 0.45, 0.0, 1.0))
			var aw := 340.0
			var ah := 26.0
			var arect := Rect2(cx - aw * 0.5, top_y, aw, ah)
			var rcol := Color(0.28, 1.0, 0.68, alpha_a)
			draw_rect(arect, Color(0.015, 0.06, 0.05, 0.86 * alpha_a))
			draw_rect(arect, rcol, false, 1.4)
			for bi in range(4):
				var bar_h: float = 4.0 + 9.0 * absf(sin(time_elapsed * (11.0 + float(bi) * 2.7) + float(bi)))
				var bx: float = arect.position.x + 11.0 + float(bi) * 5.0
				draw_rect(Rect2(bx, arect.position.y + ah * 0.5 - bar_h * 0.5, 3.0, bar_h), rcol)
			draw_string(font, arect.position + Vector2(34.0, 17.0), str(_awacs_callout.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, aw - 42.0, 11, rcol)
			top_y += ah + 6.0

	# 3. Animated Center-Reticle X-Hitmarker (white on hit, gold on cannon/crit, crimson double-X on kill)
	var hm_age: float = time_elapsed - _hitmarker_started_at
	var hm_dur: float = 0.36 if _hitmarker_is_kill else 0.19
	if hm_age >= 0.0 and hm_age < hm_dur:
		var t_hm: float = hm_age / hm_dur
		var alpha_hm: float = 1.0 - pow(t_hm, 1.5)
		var center := vp_size * 0.5
		var gap: float = lerpf(5.0, 11.0 if _hitmarker_is_kill else 8.0, t_hm)
		var arm: float = 11.0 if _hitmarker_is_kill else 8.0
		var hm_col: Color = Color(1.0, 0.22, 0.22, alpha_hm) if _hitmarker_is_kill else (Color(1.0, 0.85, 0.25, alpha_hm) if _hitmarker_is_crit else Color(1.0, 1.0, 1.0, alpha_hm))
		var lw: float = 2.6 if _hitmarker_is_kill else 2.0
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var d := Vector2(sx, sy).normalized()
				draw_line(center + d * gap, center + d * (gap + arm), hm_col, lw)
		if _hitmarker_is_kill:
			draw_arc(center, gap + arm + 3.0, 0.0, TAU, 24, hm_col * Color(1, 1, 1, 0.7), 1.6, true)

	# 4. Floating Animated Score Popups (+100 KILL, +50 ASSIST, +150 REVENGE!)
	var pop_idx := _score_popups.size() - 1
	var slot_i := 0
	while pop_idx >= 0:
		var pop: Dictionary = _score_popups[pop_idx]
		var p_age: float = time_elapsed - float(pop.get("started_at", 0.0))
		var p_dur: float = float(pop.get("duration", 1.9))
		if p_age < 0.0 or p_age >= p_dur:
			_score_popups.remove_at(pop_idx)
		else:
			var pt: float = p_age / p_dur
			var pa: float = clampf((1.0 - pt) * 1.4, 0.0, 1.0)
			var py: float = vp_size.y * 0.44 - pt * 46.0 - float(slot_i) * 20.0
			var pc: Color = pop.get("color", Color("ffdf70"))
			pc.a *= pa
			draw_string(font, Vector2(cx + 38.0, py), str(pop.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pc)
			slot_i += 1
		pop_idx -= 1

	# 5. Friendly AWACS Tanker 3D Beacon, HP Bar & Enemy Tanker Target Diamond
	if not tanker_hud_state.is_empty():
		var t_pos_w: Vector3 = tanker_hud_state.get("pos", Vector3.ZERO)
		var t_dist: float = float(tanker_hud_state.get("dist_m", 9999.0))
		var t_conn: bool = bool(tanker_hud_state.get("connected", false))
		if camera_ref and t_pos_w != Vector3.ZERO and t_dist < 4500.0:
			var tpr := project_world_to_screen(camera_ref, t_pos_w, vp_size, 36.0)
			if not tpr.is_behind:
				var tp: Vector2 = tpr.screen_pos
				var tcol := Color(0.26, 1.0, 0.72, 0.92)
				draw_arc(tp, 9.0, 0.0, TAU, 16, tcol, 1.6, true)
				draw_string(font, tp + Vector2(13.0, 4.0), "TANKER  %.1fKM" % (t_dist / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tcol)
				var tk_hp: float = float(tanker_hud_state.get("hp", 260.0))
				var tk_max: float = maxf(1.0, float(tanker_hud_state.get("max_hp", 260.0)))
				if tk_hp < tk_max - 1.0:
					var hbw_t: float = 36.0
					draw_rect(Rect2(tp + Vector2(-hbw_t * 0.5, 13.0), Vector2(hbw_t, 3.5)), Color(0.02, 0.05, 0.06, 0.85))
					draw_rect(Rect2(tp + Vector2(-hbw_t * 0.5, 13.0), Vector2(hbw_t * clampf(tk_hp / tk_max, 0.0, 1.0), 3.5)), tcol)
		if camera_ref and tanker_hud_state.has("enemies"):
			for etk in tanker_hud_state["enemies"]:
				var edist: float = float(etk.get("dist_m", 9999.0))
				if edist > 3800.0:
					continue
				var epos: Vector3 = etk.get("pos", Vector3.ZERO)
				var epr := project_world_to_screen(camera_ref, epos, vp_size, 36.0)
				if not epr.is_behind:
					var ep: Vector2 = epr.screen_pos
					var ecol := Color(1.0, 0.30, 0.24, 0.94)
					var esz := 9.0
					draw_polyline(PackedVector2Array([ep + Vector2(0, -esz), ep + Vector2(esz, 0), ep + Vector2(0, esz), ep + Vector2(-esz, 0), ep + Vector2(0, -esz)]), ecol, 1.8, true)
					draw_string(font, ep + Vector2(-60.0, -13.0), "ENEMY TANKER · %.1fKM" % (edist / 1000.0), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 10, ecol)
					var e_hp: float = float(etk.get("hp", 260.0))
					var e_max: float = maxf(1.0, float(etk.get("max_hp", 260.0)))
					var hbw_e: float = 40.0
					draw_rect(Rect2(ep + Vector2(-hbw_e * 0.5, 12.0), Vector2(hbw_e, 3.5)), Color(0.05, 0.02, 0.02, 0.88))
					draw_rect(Rect2(ep + Vector2(-hbw_e * 0.5, 12.0), Vector2(hbw_e * clampf(e_hp / e_max, 0.0, 1.0), 3.5)), ecol)
		if t_conn:
			var rw := 220.0
			var rh := 26.0
			var rrect := Rect2(cx - rw * 0.5, top_y, rw, rh)
			var pulse_t: float = 0.82 + 0.18 * sin(time_elapsed * 8.0)
			var tcol2 := Color(0.28, 1.0, 0.74, pulse_t)
			draw_rect(rrect, Color(0.015, 0.07, 0.06, 0.88))
			draw_rect(rrect, tcol2, false, 1.6)
			draw_string(font, rrect.position + Vector2(0.0, 17.5), "REFUELING CONNECTED", HORIZONTAL_ALIGNMENT_CENTER, rw, 11, tcol2)

func _draw_service_cutscene_hud(vp_size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var cx: float = vp_size.x * 0.5
	var prog: float = clampf(float(cutscene_hud_state.get("progress", 0.0)), 0.0, 1.0)
	var ready_t: float = float(cutscene_hud_state.get("ready_stamp", 0.0))
	var bar_h: float = lerpf(0.0, clampf(vp_size.y * 0.105, 58.0, 88.0), clampf(prog * 14.0, 0.0, 1.0))

	# Cinematic letterbox bars
	draw_rect(Rect2(0.0, 0.0, vp_size.x, bar_h), Color(0.015, 0.025, 0.04, 0.94))
	draw_rect(Rect2(0.0, vp_size.y - bar_h, vp_size.x, bar_h), Color(0.015, 0.025, 0.04, 0.94))
	draw_line(Vector2(0.0, bar_h), Vector2(vp_size.x, bar_h), Color(0.94, 0.78, 0.48, 0.55), 1.5)
	draw_line(Vector2(0.0, vp_size.y - bar_h), Vector2(vp_size.x, vp_size.y - bar_h), Color(0.94, 0.78, 0.48, 0.55), 1.5)

	# Top letterbox: Aircraft + Service Type
	var title_txt: String = str(cutscene_hud_state.get("title", "AIRFIELD SERVICE"))
	var plane_lbl: String = str(cutscene_hud_state.get("plane_label", "AIRCRAFT"))
	draw_string(font, Vector2(28.0, bar_h * 0.62), "%s  |  %s" % [plane_lbl, title_txt], HORIZONTAL_ALIGNMENT_LEFT, vp_size.x - 56.0, 15, Color("f2d49b"))
	if bool(cutscene_hud_state.get("can_cancel", false)):
		draw_string(font, Vector2(28.0, bar_h * 0.62), "PULL STICK OR [ESC] TO BREAK AWAY", HORIZONTAL_ALIGNMENT_RIGHT, vp_size.x - 56.0, 11, Color(0.72, 0.86, 0.95, 0.85))

	# Bottom letterbox: Rhythmic beat label + sleek animated fuel/ordnance fill meter
	var beat_txt: String = str(cutscene_hud_state.get("beat_label", "SERVICING..."))
	var bot_y: float = vp_size.y - bar_h
	draw_string(font, Vector2(28.0, bot_y + 24.0), beat_txt, HORIZONTAL_ALIGNMENT_LEFT, 460.0, 14, Color("5cffae"))
	draw_string(font, Vector2(vp_size.x - 160.0, bot_y + 24.0), "%d%%" % roundi(prog * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, 132.0, 14, Color("ffe28a"))
	var meter := Rect2(28.0, bot_y + 34.0, vp_size.x - 56.0, 10.0)
	draw_rect(meter, Color(0.08, 0.14, 0.19, 0.95))
	var fill_col := Color("3dff8f").lerp(Color("ffd95a"), clampf((prog - 0.7) * 3.3, 0.0, 1.0))
	draw_rect(Rect2(meter.position, Vector2(meter.size.x * prog, meter.size.y)), fill_col)
	# Rhythmic beat notches along the bar (25%, 50%, 75%)
	for q in [0.25, 0.50, 0.75]:
		var nx: float = meter.position.x + meter.size.x * q
		draw_line(Vector2(nx, meter.position.y), Vector2(nx, meter.end.y), Color(0.015, 0.025, 0.04, 0.9), 2.0)

	# Monster Hunter-style snappy "ARMED & READY!" triumphant stamp on final beat
	if ready_t > 0.01:
		var pop_s: float = clampf(ready_t * 5.0, 0.0, 1.0)
		var sw := 360.0
		var sh := 64.0
		var srect := Rect2(cx - sw * 0.5, vp_size.y * 0.42 - sh * 0.5, sw, sh)
		var gold := Color(1.0, 0.86, 0.30, pop_s)
		draw_rect(srect, Color(0.04, 0.07, 0.11, 0.92 * pop_s))
		draw_rect(srect, gold, false, 2.5)
		draw_string(font, srect.position + Vector2(0.0, 30.0), "ARMED & READY!", HORIZONTAL_ALIGNMENT_CENTER, sw, 22, gold)
		draw_string(font, srect.position + Vector2(0.0, 52.0), "HULL, FUEL & ORDNANCE 100%", HORIZONTAL_ALIGNMENT_CENTER, sw, 11, Color(0.45, 1.0, 0.72, pop_s))

func _draw_death_overlay(vp_size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var cx: float = vp_size.x * 0.5
	var killer: String = str(death_overlay_state.get("killer", ""))
	var weapon: String = str(death_overlay_state.get("weapon", ""))
	var rem: float = maxf(0.0, float(death_overlay_state.get("respawn_rem", 0.0)))
	var w := 420.0
	var h := 74.0
	var rect := Rect2(cx - w * 0.5, vp_size.y * 0.16, w, h)
	draw_rect(rect, Color(0.14, 0.02, 0.025, 0.90))
	draw_rect(rect, Color(1.0, 0.30, 0.24, 0.95), false, 2.0)
	var title := "AIRCRAFT DESTROYED"
	var sub := "CRASHED"
	if not killer.is_empty():
		title = "SHOT DOWN BY %s" % killer.to_upper()
		sub = "WEAPON: %s" % (weapon.to_upper() if not weapon.is_empty() else "COMBAT")
	elif not weapon.is_empty() and weapon.to_lower() != "crash":
		title = "SHOT DOWN BY %s" % weapon.to_upper()
		sub = "AIR DEFENSE FIRE"
	draw_string(font, rect.position + Vector2(0.0, 24.0), title, HORIZONTAL_ALIGNMENT_CENTER, w, 16, Color(1.0, 0.38, 0.30))
	draw_string(font, rect.position + Vector2(0.0, 44.0), sub, HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color(0.96, 0.88, 0.78))
	draw_string(font, rect.position + Vector2(0.0, 64.0), "RESPAWNING IN %.1fs..." % rem, HORIZONTAL_ALIGNMENT_CENTER, w, 11, Color(0.65, 0.88, 1.0))

func _draw_g_and_stall_effects(vp_size: Vector2) -> void:
	if local_visual_ref.is_empty() or bool(local_visual_ref.get("destroyed", false)):
		return
	var g_stamina: float = clampf(float(local_visual_ref.get("g_stamina", 1.0)), 0.0, 1.0)
	var g_load: float = float(local_visual_ref.get("g_load", 1.0))
	var stall_ratio: float = clampf(float(local_visual_ref.get("stall_ratio", 0.0)), 0.0, 1.0)
	var on_ground: bool = bool(local_visual_ref.get("on_ground", false))
	var font := ThemeDB.fallback_font
	var cx: float = vp_size.x * 0.5

	# Progressive blackout / redout tunnel-vision vignette
	if g_stamina < 0.72:
		var sev: float = clampf((0.72 - g_stamina) / 0.72, 0.0, 1.0)
		var is_redout: bool = g_load < -0.5
		var base_rgb: Color = Color(0.55, 0.04, 0.04) if is_redout else Color(0.01, 0.015, 0.025)
		var max_band: float = minf(vp_size.x, vp_size.y) * lerpf(0.06, 0.28, sev)
		for band_i in 4:
			var frac: float = float(band_i + 1) / 4.0
			var bw: float = max_band * frac
			var ba: float = sev * (0.26 - float(band_i) * 0.045)
			var bcol := Color(base_rgb.r, base_rgb.g, base_rgb.b, clampf(ba, 0.0, 0.72))
			draw_rect(Rect2(0.0, 0.0, vp_size.x, bw), bcol)
			draw_rect(Rect2(0.0, vp_size.y - bw, vp_size.x, bw), bcol)
			draw_rect(Rect2(0.0, bw, bw, maxf(0.0, vp_size.y - bw * 2.0)), bcol)
			draw_rect(Rect2(vp_size.x - bw, bw, bw, maxf(0.0, vp_size.y - bw * 2.0)), bcol)
		if g_stamina < 0.28:
			var veil_a: float = clampf((0.28 - g_stamina) / 0.28, 0.0, 1.0) * 0.58
			draw_rect(Rect2(Vector2.ZERO, vp_size), Color(base_rgb.r, base_rgb.g, base_rgb.b, veil_a))
		if g_stamina <= 0.14:
			var flash_g: bool = (int(time_elapsed * 9.0) % 2) == 0
			var g_col: Color = Color(1.0, 0.28, 0.22, 0.98) if flash_g else Color(1.0, 0.78, 0.26, 0.96)
			var gw: float = 250.0
			var gh: float = 28.0
			var grect := Rect2(cx - gw * 0.5, vp_size.y * 0.62, gw, gh)
			draw_rect(grect, Color(0.18, 0.02, 0.02, 0.88))
			draw_rect(grect, g_col, false, 1.8)
			var g_label: String = "REDOUT  ·  EASE STICK" if is_redout else "G-LOC  ·  EASE STICK"
			draw_string(font, grect.position + Vector2(0.0, 19.0), g_label, HORIZONTAL_ALIGNMENT_CENTER, gw, 12, g_col)

	# Soft Stall / High-AoA Caution Pill
	if not on_ground and stall_ratio >= 0.42:
		var pulse: float = 0.65 + 0.35 * sin(time_elapsed * 14.0)
		var scol := Color(1.0, 0.72, 0.18, pulse)
		var sw: float = 220.0
		var sh: float = 24.0
		var srect := Rect2(cx - sw * 0.5, vp_size.y * 0.62 + 34.0, sw, sh)
		draw_rect(srect, Color(0.12, 0.08, 0.01, 0.80 * pulse))
		draw_rect(srect, scol, false, 1.5)
		draw_string(font, srect.position + Vector2(0.0, 16.5), "STALL  ·  HIGH AoA", HORIZONTAL_ALIGNMENT_CENTER, sw, 11, scol)

func _draw_damage_indicators(vp_size: Vector2) -> void:
	# Subtle red edge vignette on aircraft-vs-aircraft hit
	if time_elapsed < _dmg_flash_until:
		var fa: float = clampf((_dmg_flash_until - time_elapsed) / 0.28, 0.0, 1.0) * 0.32
		var e_col := Color(1.0, 0.14, 0.12, fa)
		var bw := 22.0
		draw_rect(Rect2(0, 0, vp_size.x, bw), e_col)
		draw_rect(Rect2(0, vp_size.y - bw, vp_size.x, bw), e_col)
		draw_rect(Rect2(0, bw, bw, vp_size.y - bw * 2.0), e_col)
		draw_rect(Rect2(vp_size.x - bw, bw, bw, vp_size.y - bw * 2.0), e_col)
	if _damage_arcs.is_empty() or not is_instance_valid(camera_ref):
		return
	var center := vp_size * 0.5
	var rad := minf(vp_size.x, vp_size.y) * 0.14
	var i := _damage_arcs.size() - 1
	while i >= 0:
		var d: Dictionary = _damage_arcs[i]
		var age: float = time_elapsed - float(d.get("started_at", 0.0))
		if age < 0.0 or age > 0.85:
			_damage_arcs.remove_at(i)
		else:
			var alpha: float = clampf(1.0 - age / 0.85, 0.0, 1.0)
			var to_att_w: Vector3 = Vector3(d.get("pos", Vector3.ZERO)) - camera_ref.global_position
			var local_dir: Vector3 = camera_ref.global_basis.inverse() * to_att_w
			# Screen angle: +X right, -Z forward (up on screen = -PI/2)
			var ang: float = atan2(local_dir.x, -local_dir.z) - PI * 0.5
			var col := Color(1.0, 0.22, 0.16, alpha * 0.92)
			draw_arc(center, rad, ang - 0.26, ang + 0.26, 10, col, 4.0, true)
			var tip := center + Vector2(cos(ang), sin(ang)) * (rad + 10.0)
			var lpt := center + Vector2(cos(ang - 0.14), sin(ang - 0.14)) * (rad + 1.0)
			var rpt := center + Vector2(cos(ang + 0.14), sin(ang + 0.14)) * (rad + 1.0)
			draw_colored_polygon(PackedVector2Array([tip, lpt, rpt]), col)
		i -= 1

func _draw_radio_feed(vp_size: Vector2) -> void:
	if _radio_feed.is_empty():
		return
	var font := ThemeDB.fallback_font
	var base_y: float = vp_size.y - 210.0
	var idx := 0
	var i := _radio_feed.size() - 1
	while i >= 0:
		var item: Dictionary = _radio_feed[i]
		var age: float = time_elapsed - float(item.get("started_at", 0.0))
		if age < 0.0 or age > 7.5:
			_radio_feed.remove_at(i)
		else:
			var a: float = clampf((7.5 - age) / 1.2, 0.0, 1.0)
			var is_rad: bool = bool(item.get("is_radio", false))
			var sender: String = str(item.get("sender", ""))
			var txt: String = str(item.get("text", ""))
			var line := "[RADIO] %s: %s" % [sender, txt] if is_rad else "%s: %s" % [sender, txt]
			var y: float = base_y - float(idx) * 20.0
			draw_rect(Rect2(16.0, y - 13.0, minf(420.0, float(line.length()) * 7.2 + 16.0), 18.0), Color(0.015, 0.04, 0.065, 0.65 * a))
			var col := Color(0.42, 1.0, 0.72, a) if is_rad else Color(0.88, 0.95, 1.0, a)
			draw_string(font, Vector2(22.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, 410.0, 11, col)
			idx += 1
		i -= 1

func _draw_perf_badge(vp_size: Vector2) -> void:
	if not show_fps_counter:
		return
	var font := ThemeDB.fallback_font
	var fps_val := Engine.get_frames_per_second()
	var txt := "FPS %d" % fps_val
	if local_ping_ms >= 0:
		txt += "  ·  %dms" % local_ping_ms
	var w := 132.0 if local_ping_ms >= 0 else 76.0
	var rect := Rect2(vp_size.x - w - 16.0, 12.0, w, 22.0)
	draw_rect(rect, Color(0.015, 0.04, 0.07, 0.78))
	draw_rect(rect, Color(0.28, 0.72, 0.90, 0.65), false, 1.2)
	var col := Color("55e8a0") if fps_val >= 55 else (Color("ffcf40") if fps_val >= 30 else Color("ff5555"))
	draw_string(font, rect.position + Vector2(0.0, 15.0), txt, HORIZONTAL_ALIGNMENT_CENTER, w, 11, col)

func _draw_controls_cheat_sheet(vp_size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var w := 460.0
	var h := 164.0
	var rect := Rect2((vp_size.x - w) * 0.5, vp_size.y * 0.14, w, h)
	draw_rect(rect, Color(0.015, 0.04, 0.072, 0.90))
	draw_rect(rect, Color("efc87f"), false, 1.6)
	draw_string(font, rect.position + Vector2(0.0, 20.0), "FLIGHT CONTROLS CHEAT-SHEET  ·  PRESS [H] TO HIDE", HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color("ffdf80"))
	var lines := [
		["[MOUSE] / [W S A D]", "Pitch, Yaw & Roll"],
		["[R] / [C]  ·  [SHIFT] / [CTRL]", "Throttle · Boost · Airbrake/Brakes"],
		["[LMB] / [RMB]  ·  [1 2 F]", "Guns · Missiles · Cycle Weapon"],
		["[X]  ·  [G]  ·  [T]", "Flares · Landing Gear · Reload"],
		["[V]  ·  [ALT]  ·  [TAB]", "Cockpit/Chase · Free-Look · Scoreboard"],
		["[ENTER]  ·  [F1–F4]  ·  [ESC]", "Squadron Chat · Radio · Pause / Swap Jet"],
	]
	for i in range(lines.size()):
		var y: float = rect.position.y + 44.0 + float(i) * 19.0
		draw_string(font, Vector2(rect.position.x + 16.0, y), lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, 210.0, 11, Color("8bd9ff"))
		draw_string(font, Vector2(rect.position.x + 230.0, y), lines[i][1], HORIZONTAL_ALIGNMENT_LEFT, 218.0, 11, Color("f4f1e7"))

func _draw_spectator_overlay(vp_size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var cx: float = vp_size.x * 0.5
	var t_name: String = str(spectator_hud_state.get("target_name", "LIVE CAM"))
	var t_plane: String = str(spectator_hud_state.get("target_plane", ""))
	var w := 420.0
	var h := 52.0
	var rect := Rect2(cx - w * 0.5, 22.0, w, h)
	draw_rect(rect, Color(0.015, 0.045, 0.075, 0.88))
	draw_rect(rect, Color("8bd9ff"), false, 1.8)
	var title := "SPECTATING: %s" % t_name.to_upper()
	if not t_plane.is_empty():
		title += "  (%s)" % t_plane.to_upper()
	draw_string(font, rect.position + Vector2(0.0, 21.0), title, HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color("ffdf80"))
	draw_string(font, rect.position + Vector2(0.0, 41.0), "[LMB / RMB] OR [A / D] CYCLE PILOT  ·  [ESC] MENU", HORIZONTAL_ALIGNMENT_CENTER, w, 10, Color("9cd6ff"))
