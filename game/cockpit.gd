extends Node3D

# ==============================================================================
# DIEGETIC COCKPIT PROJECTIONS, SECTION A-A & REACTIVE 3D INSTRUMENTS
# All dimensions are in aircraft space; the pilot eye is at (0, 1.5, 0).
# ==============================================================================

var cockpit_kind: int = 0
var hud_subviewport: SubViewport
var hud_canvas: HUDCanvas
var left_mfd_subviewport: SubViewport
var radar_canvas: RadarCanvas
var right_mfd_subviewport: SubViewport
var telemetry_canvas: TelemetryCanvas
var ufcp_scratchpad: Label3D
var mode_button_meshes: Dictionary = {}
var annunciator_meshes: Dictionary = {}
var annunciator_mats: Dictionary = {}

# Reactive 3D instrument rigs & smoothed state (R2)
var instruments: Dictionary = {}
var _inst_state: Dictionary = {
	"kind": 0,
	"airspeed_norm": 0.0,
	"airspeed_needle_rad": 0.0,
	"altitude_norm": 0.0,
	"altitude_needle_rad": 0.0,
	"attitude_pitch_rad": 0.0,
	"attitude_roll_rad": 0.0,
	"throttle_norm": 0.5,
	"throttle_lever_rad": 0.0,
	"rpm_norm": 0.5,
	"rpm_needle_rad": 0.0,
	"vsi_norm": 0.5,
	"boost_norm": 1.0,
	"heat_norm": 0.0,
	"heading_rad": 0.0,
}

var time_elapsed: float = 0.0
var cached_feed: Dictionary = {}

# ------------------------------------------------------------------------------
# INNER CLASSES FOR SUBVIEWPORT 2D VECTOR RENDERING
# ------------------------------------------------------------------------------

class HUDCanvas extends Control:
	var targeting: Dictionary = {}
	var telemetry: Dictionary = {}
	var time_elapsed: float = 0.0
	var prev_pitch: float = 0.0
	var prev_heading: float = 0.0
	var pitch_rate_filtered: float = 0.0
	var yaw_rate_filtered: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(512, 384)
		size = Vector2(512, 384)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func update_data(t_data: Dictionary, tel_data: Dictionary, t: float) -> void:
		var dt: float = maxf(0.001, t - time_elapsed)
		var cur_pitch: float = float(tel_data.get("pitch_deg", 0.0))
		var cur_hdg: float = float(tel_data.get("heading_deg", 0.0))
		if time_elapsed > 0.0:
			var pr: float = (cur_pitch - prev_pitch) / dt
			var yr: float = (cur_hdg - prev_heading) / dt
			if yr > 180.0 / dt:
				yr -= 360.0 / dt
			elif yr < -180.0 / dt:
				yr += 360.0 / dt
			var blend: float = clampf(dt * 8.0, 0.0, 1.0)
			pitch_rate_filtered = lerpf(pitch_rate_filtered, pr, blend)
			yaw_rate_filtered = lerpf(yaw_rate_filtered, yr, blend)
		prev_pitch = cur_pitch
		prev_heading = cur_hdg
		targeting = t_data
		telemetry = tel_data
		time_elapsed = t
		queue_redraw()

	func _draw() -> void:
		var green := Color("55ff99")
		var cyan := Color("40d8ff")
		var amber := Color("ffb833")

		# 1. Collimated Boresight Reference Crosshair
		var bore_center := Vector2(256.0, 128.0)
		draw_arc(bore_center, 6.0, 0.0, TAU, 16, green * Color(1, 1, 1, 0.55), 1.2, true)
		draw_line(bore_center + Vector2(-12, 0), bore_center + Vector2(-4, 0), green * Color(1, 1, 1, 0.55), 1.2)
		draw_line(bore_center + Vector2(4, 0), bore_center + Vector2(12, 0), green * Color(1, 1, 1, 0.55), 1.2)
		draw_line(bore_center + Vector2(0, -12), bore_center + Vector2(0, -4), green * Color(1, 1, 1, 0.55), 1.2)
		draw_line(bore_center + Vector2(0, 4), bore_center + Vector2(0, 12), green * Color(1, 1, 1, 0.55), 1.2)

		# 1B. Collimated Boresight Gunsight (bullets fire straight along boresight; predictive target lead is drawn by CombatHUD)
		var wpn_slot: int = int(telemetry.get("selected_weapon", 0))
		if wpn_slot != 2:
			var is_cannon: bool = (wpn_slot == 1)
			var tgt_dist: float = float(targeting.get("target_distance", 0.0))
			var engage_dist: float = clampf(tgt_dist, 100.0, 1200.0) if tgt_dist > 30.0 else 350.0
			var pipper := bore_center
			var sight_col: Color = amber if is_cannon else green
			var pipper_r: float = 12.0 if is_cannon else 8.0

			draw_arc(pipper, pipper_r, 0.0, TAU, 24, sight_col, 2.0, true)
			draw_circle(pipper, 2.0, sight_col)
			var tick_len := 6.0
			draw_line(pipper + Vector2(-pipper_r - tick_len, 0), pipper + Vector2(-pipper_r + 1.0, 0), sight_col, 1.8)
			draw_line(pipper + Vector2(pipper_r - 1.0, 0), pipper + Vector2(pipper_r + tick_len, 0), sight_col, 1.8)
			draw_line(pipper + Vector2(0, -pipper_r - tick_len), pipper + Vector2(0, -pipper_r + 1.0), sight_col, 1.8)
			draw_line(pipper + Vector2(0, pipper_r - 1.0), pipper + Vector2(0, pipper_r + tick_len), sight_col, 1.8)

			var tag := "%s %dFT" % ["CANNON" if is_cannon else "GUN", roundi(engage_dist * 3.28084)]
			draw_string(ThemeDB.fallback_font, pipper + Vector2(-28.0, pipper_r + 13.0), tag, HORIZONTAL_ALIGNMENT_CENTER, -1, 10, sight_col)

		# 2. Collimated Pitch Ladder Rungs
		var pitch_deg: float = float(telemetry.get("pitch_deg", 0.0))
		var roll_deg: float = float(telemetry.get("roll_deg", 0.0))
		var px_per_deg := 4.5
		for deg_step in [-20, -15, -10, -5, 0, 5, 10, 15, 20]:
			var rung_half_w := 38.0 if deg_step != 0 else 65.0
			var rung: Dictionary = HUDCanvas.compute_pitch_ladder_rung(bore_center, pitch_deg, roll_deg, float(deg_step), px_per_deg, rung_half_w)
			if not bool(rung.visible):
				continue

			var p_l: Vector2 = rung.left
			var p_r: Vector2 = rung.right
			draw_line(p_l, p_r, green, 1.8 if deg_step == 0 else 1.4)

			if deg_step != 0:
				var tag := "%d" % absi(deg_step)
				var tag_pos := p_r + Vector2(6.0, 4.0)
				draw_string(ThemeDB.fallback_font, tag_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, green)

		# 3. Collimated Heading, Mach & G-Load (coordinated with CombatHUD ladder tapes outside glass)
		var hdg_deg := roundi(float(telemetry.get("heading_deg", 0.0)))
		var spd_kmh := float(telemetry.get("speed_kmh", 0.0))
		var mach_est := spd_kmh / 1225.0
		var g_load := float(telemetry.get("g_load", 1.0))

		draw_rect(Rect2(Vector2(206.0, 16.0), Vector2(100.0, 22.0)), Color(0.01, 0.05, 0.04, 0.6))
		draw_string(ThemeDB.fallback_font, Vector2(256.0 - 18.0, 32.0), "%03d°" % hdg_deg, HORIZONTAL_ALIGNMENT_CENTER, -1, 13, cyan)

		draw_rect(Rect2(Vector2(20.0, 102.0), Vector2(68.0, 24.0)), Color(0.01, 0.05, 0.04, 0.55))
		draw_string(ThemeDB.fallback_font, Vector2(26.0, 118.0), "M %.2f" % mach_est, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, green)

		draw_rect(Rect2(Vector2(424.0, 102.0), Vector2(68.0, 24.0)), Color(0.01, 0.05, 0.04, 0.55))
		draw_string(ThemeDB.fallback_font, Vector2(432.0, 118.0), "%.1f G" % g_load, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, green)

	static func compute_pitch_ladder_rung(bore_center: Vector2, pitch_deg: float, roll_deg: float, deg_step: float, px_per_deg: float = 4.5, rung_half_w: float = 38.0) -> Dictionary:
		var roll_rad := deg_to_rad(roll_deg)
		var cos_r := cos(roll_rad)
		var sin_r := sin(roll_rad)
		var delta_deg := deg_step - pitch_deg
		var rung_y_offset := -delta_deg * px_per_deg
		var rung_center := bore_center + Vector2(-sin_r * rung_y_offset, cos_r * rung_y_offset)
		var p_l := rung_center + Vector2(cos_r * -rung_half_w, sin_r * -rung_half_w)
		var p_r := rung_center + Vector2(cos_r * rung_half_w, sin_r * rung_half_w)
		return {
			"center": rung_center,
			"left": p_l,
			"right": p_r,
			"visible": (rung_center.y >= 20.0 and rung_center.y <= 360.0),
		}

class RadarCanvas extends Control:
	var contacts: Array = []
	var time_elapsed: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(256, 256)
		size = Vector2(256, 256)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func update_data(c_data: Array, t: float) -> void:
		contacts = c_data
		time_elapsed = t
		queue_redraw()

	func _draw() -> void:
		var center := Vector2(128.0, 136.0)
		var r_outer := 95.0
		var r_inner := 50.0
		var rdr_cyan := Color("40d8ff")
		var red := Color("ff3b30")
		var amber := Color("ffb833")

		draw_rect(Rect2(0, 0, 256, 256), Color("071418"))
		draw_string(ThemeDB.fallback_font, Vector2(24.0, 22.0), "TACTICAL RADAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, rdr_cyan)

		draw_arc(center, r_outer, 0.0, TAU, 32, rdr_cyan * 0.7, 1.5, true)
		draw_arc(center, r_inner, 0.0, TAU, 24, rdr_cyan * 0.4, 1.0, true)
		draw_line(center - Vector2(r_outer, 0), center + Vector2(r_outer, 0), rdr_cyan * 0.35, 1.0)
		draw_line(center - Vector2(0, r_outer), center + Vector2(0, r_outer), rdr_cyan * 0.35, 1.0)

		draw_circle(center, 3.5, Color("55ff99"))

		for c in contacts:
			var local_pos: Vector3 = c.get("local_pos", Vector3.ZERO)
			var horiz_dist: float = float(c.get("distance", 0.0))
			var ratio := clampf(horiz_dist / 2000.0, 0.0, 1.0)
			var angle := atan2(local_pos.x, -local_pos.z)
			var blip_base := center + Vector2(sin(angle), -cos(angle)) * (ratio * r_outer)

			var is_hostile: bool = bool(c.get("is_hostile", true))
			var is_locked: bool = bool(c.get("is_locked", false))
			var col := amber if is_locked else (red if is_hostile else Color("55ff99"))

			var alt_delta: float = float(c.get("alt_delta", 0.0))
			var stalk_len: float = clampf(alt_delta * 0.06, -24.0, 24.0)
			var blip_top := blip_base - Vector2(0, stalk_len)
			draw_line(blip_base, blip_top, col * 0.6, 1.2)

			var band: String = c.get("altitude_band", "LEVEL")
			if band == "ABOVE":
				draw_line(blip_top + Vector2(-3, 2), blip_top + Vector2(0, -3), col, 1.8)
				draw_line(blip_top + Vector2(0, -3), blip_top + Vector2(3, 2), col, 1.8)
			elif band == "BELOW":
				draw_line(blip_top + Vector2(-3, -2), blip_top + Vector2(0, 3), col, 1.8)
				draw_line(blip_top + Vector2(0, 3), blip_top + Vector2(3, -2), col, 1.8)
			else:
				draw_rect(Rect2(blip_top - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), col)

class TelemetryCanvas extends Control:
	var telemetry: Dictionary = {}
	var time_elapsed: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(256, 256)
		size = Vector2(256, 256)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func update_data(tel_data: Dictionary, t: float) -> void:
		telemetry = tel_data
		time_elapsed = t
		queue_redraw()

	func _draw() -> void:
		var green := Color("55ff99")
		var cyan := Color("40d8ff")
		var red := Color("ff3b30")
		var amber := Color("ffb833")

		draw_rect(Rect2(0, 0, 256, 256), Color("071418"))
		draw_string(ThemeDB.fallback_font, Vector2(20.0, 24.0), "AIRFRAME / SYSTEMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, cyan)

		var heat: float = float(telemetry.get("gun_heat", 0.0))
		var is_ovr: bool = bool(telemetry.get("is_overheated", false))
		var heat_pct: float = clampf(heat / 100.0, 0.0, 1.0)
		var heat_col := green if heat_pct < 0.6 else (amber if heat_pct < 0.9 else red)

		if is_ovr:
			var flash: bool = (int(time_elapsed * 8.0) % 2) == 0
			draw_rect(Rect2(Vector2(18.0, 40.0), Vector2(220.0, 32.0)), red if flash else Color(0.2, 0.02, 0.02))
			draw_string(ThemeDB.fallback_font, Vector2(36.0, 61.0), "** GUN OVERHEAT **", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		else:
			draw_string(ThemeDB.fallback_font, Vector2(20.0, 48.0), "PRIMARY HEAT: %d%%" % roundi(heat_pct * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, heat_col)
			draw_rect(Rect2(Vector2(20.0, 54.0), Vector2(216.0, 10.0)), Color(0.1, 0.15, 0.2))
			draw_rect(Rect2(Vector2(20.0, 54.0), Vector2(216.0 * heat_pct, 10.0)), heat_col)

		var sec_name: String = str(telemetry.get("secondary_name", "AAM-1 HEAT"))
		var sec_cd: float = float(telemetry.get("secondary_cooldown", 0.0))
		var sec_max: float = float(telemetry.get("secondary_max_cooldown", 6.0))
		var m_chg: int = int(telemetry.get("missile_charges", 2))
		var sec_ready := bool(telemetry.get("secondary_ready", sec_cd <= 0.0 and m_chg > 0))
		var sec_prog := 1.0 if sec_ready else clampf(1.0 - (sec_cd / maxf(0.001, sec_max)), 0.0, 1.0)
		var sec_str := "%s %s" % [sec_name, str(telemetry.get("secondary_ammo_text", ""))]
		var sec_col := green if sec_ready else amber
		draw_string(ThemeDB.fallback_font, Vector2(20.0, 92.0), sec_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sec_col)
		draw_rect(Rect2(Vector2(20.0, 98.0), Vector2(216.0, 8.0)), Color(0.1, 0.15, 0.2))
		draw_rect(Rect2(Vector2(20.0, 98.0), Vector2(216.0 * sec_prog, 8.0)), sec_col)

		var fl_cd: float = float(telemetry.get("flare_cooldown", 0.0))
		var fl_ready := bool(telemetry.get("flare_ready", fl_cd <= 0.0))
		var fl_str := "FLARES: %s" % str(telemetry.get("flare_text", "RDY" if fl_ready else "%.1fs" % fl_cd))
		var fl_col := cyan if fl_ready else amber
		draw_string(ThemeDB.fallback_font, Vector2(20.0, 134.0), fl_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, fl_col)

		var hp: float = float(telemetry.get("hp", 60.0))
		var max_hp: float = float(telemetry.get("max_hp", 60.0))
		var armor: float = float(telemetry.get("armor_reduction", 0.0))
		var hp_ratio := clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0
		var hp_col := green if hp_ratio > 0.6 else (amber if hp_ratio > 0.3 else red)
		draw_string(ThemeDB.fallback_font, Vector2(20.0, 168.0), "HULL: %d/%d  ARMOR: %d%%" % [roundi(hp), roundi(max_hp), roundi(armor * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, hp_col)
		draw_rect(Rect2(Vector2(20.0, 174.0), Vector2(216.0, 10.0)), Color(0.1, 0.15, 0.2))
		draw_rect(Rect2(Vector2(20.0, 174.0), Vector2(216.0 * hp_ratio, 10.0)), hp_col)

		var th: float = float(telemetry.get("throttle", 0.5))
		draw_string(ThemeDB.fallback_font, Vector2(20.0, 206.0), "ENG L/R: %d%%  %d%%" % [roundi(th * 100.0), roundi(th * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, cyan)

		var comp_dmg: Variant = telemetry.get("component_damage", {})
		if comp_dmg is Dictionary and not comp_dmg.is_empty():
			var twin: bool = bool(telemetry.get("is_twin_engine", false))
			var tags := ["FUS", "LW", "RW", "LE" if twin else "ENG", "RE", "TL"]
			var parts := [0, 1, 2, 3, 4, 5] if twin else [0, 1, 2, 3, 5]
			var x_pos := 16.0
			for part_id in parts:
				var sev: float = clampf(float(comp_dmg.get(part_id, 0.0)), 0.0, 1.0)
				var p_col := green if sev <= 0.01 else (amber if sev < 0.6 else red)
				var txt := "%s:%d" % [tags[part_id], roundi(sev * 100.0)]
				draw_string(ThemeDB.fallback_font, Vector2(x_pos, 232.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, p_col)
				x_pos += 38.0 if twin else 45.0

# ------------------------------------------------------------------------------
# INITIALIZATION & GEOMETRY ASSEMBLY
# ------------------------------------------------------------------------------

const Interior := preload("res://cockpit_shell.gd")

func _init(kind: int = 0) -> void:
	name = "Cockpit"
	cockpit_kind = clampi(kind, 0, Interior.PROFILES.size() - 1)
	_inst_state["kind"] = cockpit_kind

	var shell := Interior.material(Color(Interior.PROFILES[cockpit_kind].body))
	var trim := Interior.material(Color("48535a"), 0.58, 0.22)
	var dark := Interior.material(Color("20252a"))
	var light := _mat(Color("a1b5b0"), true)
	var accent := _mat(Color("dbb17a"), true)
	add_child(Interior.new(cockpit_kind))

	if cockpit_kind == 0:
		_build_trainer_cockpit(dark, trim, light, accent)
	elif cockpit_kind == 1:
		_build_brawler_cockpit(shell, dark, trim, light, accent)
	elif cockpit_kind == 2:
		_build_stealth_cockpit(dark, trim)
	elif cockpit_kind == 3:
		_build_interceptor_cockpit(shell, dark, trim)
	elif cockpit_kind == 4:
		_build_foxbat_cockpit(shell, dark, trim, light, accent)
	else:
		_build_dragon_cockpit(shell, dark, trim, light, accent)
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func add_windshield_drops() -> void:
	var profile: Dictionary = Interior.PROFILES[cockpit_kind]
	var arch: Array = profile.arch
	var width: float = profile.w + 0.10
	var sill: float = profile.sill
	var height: float = (2.20 if arch.is_empty() else float(arch[2]) + 0.12) - sill
	# ponytail: shared glass shape scaled to each interior; fit individual glass meshes if bows need an exact seal.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 13:
		for i in 25:
			var uv := Vector2(i / 24.0, j / 12.0)
			var a := uv.x * PI
			var taper := sqrt(1.0 - pow(maxf(0.0, 1.0 - uv.y * 3.4), 2.0) * 0.985)
			surface.set_uv(uv)
			surface.add_vertex(Vector3(-cos(a) * width * taper, sill + sin(a) * height * taper, lerpf(-2.75, 0.74, uv.y)))
			if j > 0 and i > 0:
				var n := j * 25 + i
				for idx: int in [n - 26, n - 25, n, n - 26, n, n - 1]:
					surface.add_index(idx)
	var glass := MeshInstance3D.new()
	glass.name = "WindshieldDrops"
	glass.mesh = surface.commit()
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wet := ShaderMaterial.new()
	wet.shader = preload("res://shaders/windshield_drops.gdshader")
	wet.render_priority = -1 # Keep translucent cockpit instruments above the drops.
	glass.material_override = wet
	add_child(glass)

func _build_trainer_cockpit(dark: Material, trim: Material, light: Material, accent: Material) -> void:
	var shell := Interior.material(Color("393e42"))
	var sky_mat := _mat(Color("3388bb"), true)
	var gnd_mat := _mat(Color("7a5330"), true)
	var hor_mat := _mat(Color("fff0cc"), true)
	var vsi_mat := _mat(Color("5ce1e6"), true)

	_box(Vector3(0, 0.88, -1.10), Vector3(1.75, 0.48, 0.20), shell)

	# Inset standby bank beneath the open bubble canopy.
	_box(Vector3(0, .949, -1.012), Vector3(1.49, .321, .057), dark)
	instruments["airspeed_dial"] = _create_3d_dial("ASI", Vector3(-0.542, 0.957, -0.961), 0.124, dark, trim, light, accent)
	instruments["attitude"] = _create_3d_attitude_indicator(Vector3(-0.183, 0.957, -0.961), 0.132, trim, sky_mat, gnd_mat, hor_mat, accent)
	instruments["altimeter_dial"] = _create_3d_dial("ALT", Vector3(0.183, 0.957, -0.961), 0.124, dark, trim, light, accent)
	instruments["rpm_dial"] = _create_3d_dial("RPM", Vector3(0.542, 0.957, -0.961), 0.124, dark, trim, light, accent)

	# Center 3D VSI Climb Bar
	instruments["vsi_bar"] = _create_3d_bar_gauge(Vector3(0.0, 0.95, -0.955), Vector3(0.023, 0.18, 0.015), dark, vsi_mat, true)
	_label("VSI", Vector3(0.0, 0.839, -0.942), 14, Color("c0ceca"))

	for x: float in [-.715, .715]:
		for y: float in [.818, 1.078]:
			_dial_bezel(Vector3(x,y,-.977),.011,.009,trim)

	# Left Console Physical 3D Throttle Lever
	instruments["throttle_lever"] = _create_3d_throttle_lever(Vector3(-0.81, 0.97, -0.58), dark, trim, accent)

	_combiner(Vector3(0,1.23,-1.48), Vector2(.42,.30), trim)

func _build_brawler_cockpit(shell: Material, dark: Material, trim: Material, light: Material, accent: Material) -> void:
	var screen := _mat(Color("10232b"), true)
	var sky_mat := _mat(Color("2e7da1"), true)
	var gnd_mat := _mat(Color("6b4c30"), true)
	var hor_mat := _mat(Color("ffe6b0"), true)
	var orange_glow := _mat(Color("ff6b2b"), true)
	var amber_glow := _mat(Color("ffb833"), true)
	var lime_glow := _mat(Color("66ff66"), true)

	_box(Vector3(0, 0.86, -1.12), Vector3(2.05, 0.48, 0.20), shell)


	# Rugged Armored MFD Bays
	for x in [-0.48, 0.48]:
		_box(Vector3(x, 0.91, -1.0), Vector3(0.84, 0.33, 0.035), dark)
		_box(Vector3(x, 0.91, -0.975), Vector3(0.75, 0.25, 0.015), screen)
		for i in 7:
			_box(Vector3(x + (i - 3) * .095, .770, -.973), Vector3(.046, .022, .020), trim)

	# Left MFD Bay: Live 3D Gimballed Attitude Sphere + 3D VSI Bar
	instruments["attitude"] = _create_3d_attitude_indicator(Vector3(-0.56, 0.91, -0.96), 0.112, trim, sky_mat, gnd_mat, hor_mat, accent)
	instruments["vsi_bar"] = _create_3d_bar_gauge(Vector3(-0.26, 0.91, -0.955), Vector3(0.035, 0.19, 0.014), dark, lime_glow, true)
	_label("ATT    VSI", Vector3(-0.42, 1.02, -0.94), 22, Color("ffe4a3"))

	# Right MFD Bay: Rotating 3D Nav Compass Needle + 3D Engine/Boost/Heat Bar Stack
	instruments["heading_dial"] = _create_3d_dial("NAV", Vector3(0.30, 0.90, -0.96), 0.095, dark, trim, light, accent, 0.0, 360.0)
	instruments["rpm_bar"] = _create_3d_bar_gauge(Vector3(0.50, 0.89, -0.955), Vector3(0.036, 0.17, 0.014), dark, amber_glow, true)
	instruments["boost_bar"] = _create_3d_bar_gauge(Vector3(0.60, 0.89, -0.955), Vector3(0.036, 0.17, 0.014), dark, lime_glow, true)
	instruments["heat_bar"] = _create_3d_bar_gauge(Vector3(0.70, 0.89, -0.955), Vector3(0.036, 0.17, 0.014), dark, orange_glow, true)
	_label("NAV HDG    THR BST HT", Vector3(0.50, 1.01, -0.94), 20, Color("ffb833"))

	# Upper Center Bridge: Standby 3D Airspeed & Altimeter Dials
	_box(Vector3(0, 1.07, -1.01), Vector3(0.38, 0.17, 0.05), dark)
	instruments["airspeed_dial"] = _create_3d_dial("IAS", Vector3(-0.10, 1.07, -0.98), 0.070, dark, trim, light, amber_glow, -135.0, 135.0)
	instruments["altimeter_dial"] = _create_3d_dial("ALT", Vector3(0.10, 1.07, -0.98), 0.070, dark, trim, light, orange_glow, -135.0, 135.0)
	_label("IAS      ALT", Vector3(0.0, 0.99, -0.95), 18, Color("ffe4a3"))

	# Left Console Rugged 3D Throttle Lever
	instruments["throttle_lever"] = _create_3d_throttle_lever(Vector3(-0.74, 0.93, -0.82), dark, trim, orange_glow)
	_label("THR", Vector3(-0.74, 0.87, -0.74), 20, Color("ffb833"))

	_combiner(Vector3(0,1.245,-1.61), Vector2(.54,.34), trim)

func _build_stealth_cockpit(dark: Material, trim: Material) -> void:
	var shell := _mat(Color("30383b"))
	var green := _mat(Color("8ed1ac"), true)
	var cyan := _mat(Color("73c5d7"), true)
	var magenta := _mat(Color("b993cf"), true)
	var sky_mat := _mat(Color("164860"), true)
	var gnd_mat := _mat(Color("2b1c3a"), true)

	_box(Vector3(0, 0.89, -1.18), Vector3(1.8, 0.40, 0.28), shell)


	# Upper-Center 3D Edge-Lit Attitude Indicator
	_box(Vector3(0.0, 1.06, -1.04), Vector3(0.24, 0.20, 0.04), dark)
	instruments["attitude"] = _create_3d_attitude_indicator(Vector3(0.0, 1.06, -1.01), 0.086, trim, sky_mat, gnd_mat, cyan, magenta)
	_label("ATT", Vector3(0.0, 0.96, -0.99), 18, Color("40e8ff"))

	# Left Bay: 3D Vertical Sliding Airspeed & Altitude Carriages
	var display := _mat(Color("0c1d24"), true)
	_box(Vector3(-0.58, 0.91, -1.027), Vector3(0.59, 0.30, 0.039), dark)
	_box(Vector3(-0.58, 0.91, -1.003), Vector3(0.51, 0.238, 0.007), display)
	instruments["airspeed_tape"] = _create_3d_sliding_tape(Vector3(-0.70, 0.89, -0.995), 0.19, 0.06, dark, cyan, magenta)
	instruments["altimeter_tape"] = _create_3d_sliding_tape(Vector3(-0.46, 0.89, -0.995), 0.19, 0.06, dark, green, cyan)
	_label("SPD      ALT", Vector3(-0.58, 0.99, -0.985), 20, Color("40e8ff"))

	# Right Bay: 3D Emissive Thrust / Stealth-Power / Heat / VSI Bar Array
	_box(Vector3(0.58, 0.91, -1.027), Vector3(0.59, 0.30, 0.039), dark)
	_box(Vector3(0.58, 0.91, -1.003), Vector3(0.51, 0.238, 0.007), display)
	instruments["rpm_bar"] = _create_3d_bar_gauge(Vector3(0.42, 0.89, -0.995), Vector3(0.035, 0.17, 0.012), dark, green, true)
	instruments["boost_bar"] = _create_3d_bar_gauge(Vector3(0.52, 0.89, -0.995), Vector3(0.035, 0.17, 0.012), dark, cyan, true)
	instruments["heat_bar"] = _create_3d_bar_gauge(Vector3(0.62, 0.89, -0.995), Vector3(0.035, 0.17, 0.012), dark, magenta, true)
	instruments["vsi_bar"] = _create_3d_bar_gauge(Vector3(0.72, 0.89, -0.995), Vector3(0.035, 0.17, 0.012), dark, green, true)
	_label("ENG  BST  HT  VSI", Vector3(0.58, 0.99, -0.985), 18, Color("80f9ae"))

	_combiner(Vector3(0,1.23,-1.58), Vector2(.56,.29), trim)

	# Left Console Sleek 3D Throttle Lever
	instruments["throttle_lever"] = _create_3d_throttle_lever(Vector3(-0.74, 0.93, -0.82), dark, trim, cyan)
	_label("THR", Vector3(-0.74, 0.87, -0.74), 20, Color("40e8ff"))



func _build_interceptor_cockpit(shell: Material, dark: Material, trim: Material) -> void:
	var hud_green := _mat(Color("55ff99"), true)
	var hud_cyan := _mat(Color("40d8ff"), true)
	var caution_amber := _mat(Color("ffb833"), true)
	var mfd_black := _mat(Color("03080c"))
	var light := _mat(Color("b8dfe1"), true)
	var sky_mat := _mat(Color("2277aa"), true)
	var gnd_mat := _mat(Color("553b26"), true)
	var hor_mat := _mat(Color("e8fff2"), true)

	# The panel bulkhead must sit behind the inset display faces.
	_box(Vector3(0, 0.93, -1.38), Vector3(1.61, 0.45, 0.18), shell)

	# 2. Dual HUD Uprights (W5 = 0.52m) & Smooth 28-Segment Combiner Bow & Tinted Fresnel Glass
	var w5 := 0.52
	var h4 := 0.38
	var hud_z := -1.36
	var hud_y_base := 1.25

	_box(Vector3(-w5 * 0.5, hud_y_base + h4 * 0.5, hud_z), Vector3(0.022, h4, 0.026), trim)
	_box(Vector3( w5 * 0.5, hud_y_base + h4 * 0.5, hud_z), Vector3(0.022, h4, 0.026), trim)
	# Machined combiner base mounting brackets
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * w5 * 0.5, hud_y_base + 0.015, hud_z), Vector3(0.044, 0.045, 0.056), dark)
		_dial_bezel(Vector3(sx * w5 * 0.5, hud_y_base + 0.015, hud_z + 0.029), 0.010, 0.008, trim)

	var arch_pts := PackedVector3Array()
	var arch_steps := 28
	var arch_r := w5 * 0.5
	for i in range(arch_steps + 1):
		var a := PI * float(i) / float(arch_steps)
		arch_pts.append(Vector3(cos(a) * arch_r, hud_y_base + h4 + sin(a) * 0.14, hud_z))
	_add_smooth_tube(arch_pts, 0.012, 0.014, 12, trim)

	# Subtle dichroic tinted Fresnel combiner glass pane behind HUD projection
	var fresnel_glass := StandardMaterial3D.new()
	fresnel_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fresnel_glass.albedo_color = Color(0.16, 0.58, 0.44, 0.11)
	fresnel_glass.roughness = 0.06
	fresnel_glass.metallic = 0.18
	fresnel_glass.rim_enabled = true
	fresnel_glass.rim = 0.75
	fresnel_glass.rim_tint = 0.65
	fresnel_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fresnel_mi := MeshInstance3D.new()
	var fresnel_quad := QuadMesh.new()
	fresnel_quad.size = Vector2(w5 - 0.024, h4 - 0.014)
	fresnel_mi.mesh = fresnel_quad
	fresnel_mi.position = Vector3(0, hud_y_base + h4 * 0.5, hud_z - 0.004)
	fresnel_mi.material_override = fresnel_glass
	fresnel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fresnel_mi)

	# Combiner Glass SubViewport & Emission Material
	hud_subviewport = SubViewport.new()
	hud_subviewport.name = "HUD_SubViewport"
	hud_subviewport.disable_3d = true
	hud_subviewport.size = Vector2i(512, 384)
	hud_subviewport.transparent_bg = true
	hud_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(hud_subviewport)

	hud_canvas = HUDCanvas.new()
	hud_canvas.name = "HUD_Canvas"
	hud_subviewport.add_child(hud_canvas)

	var glass_hud := StandardMaterial3D.new()
	glass_hud.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_hud.albedo_color = Color(0.9, 1.0, 0.95, 0.95)
	glass_hud.albedo_texture = hud_subviewport.get_texture()
	glass_hud.emission_enabled = true
	glass_hud.emission_texture = hud_subviewport.get_texture()
	glass_hud.emission = Color.WHITE
	glass_hud.emission_energy_multiplier = 1.25
	glass_hud.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var glass_mesh_inst := MeshInstance3D.new()
	var glass_quad := QuadMesh.new()
	glass_quad.size = Vector2(w5 - 0.03, h4 - 0.02)
	glass_mesh_inst.mesh = glass_quad
	glass_mesh_inst.position = Vector3(0, hud_y_base + h4 * 0.5, hud_z)
	glass_mesh_inst.material_override = glass_hud
	glass_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass_mesh_inst)

	# Diegetic heading tape backing label (retains Label3D compatibility with test_game.gd)
	var hud_hdg_label := _label_part("355°", Vector3(0, 1.62, hud_z + 0.005), 18, Color("55ff99"))
	hud_hdg_label.visible = false

	# 2B. Reactive 3D Standby Flight Instruments on Glare-Shield Cheeks (outside combiner glass)
	_box(Vector3(-0.39, 1.225, -1.22), Vector3(0.20, 0.14, 0.04), dark)
	instruments["attitude"] = _create_3d_attitude_indicator(Vector3(-0.35, 1.225, -1.19), 0.058, trim, sky_mat, gnd_mat, hor_mat, caution_amber)
	instruments["rpm_bar"] = _create_3d_bar_gauge(Vector3(-0.46, 1.225, -1.19), Vector3(0.024, 0.105, 0.012), dark, hud_cyan, true)
	_label("AB  STBY ATT", Vector3(-0.39, 1.305, -1.18), 14, Color("55ff99"))

	_box(Vector3(0.39, 1.225, -1.22), Vector3(0.28, 0.14, 0.04), dark)
	instruments["airspeed_dial"] = _create_3d_dial("IAS", Vector3(0.31, 1.225, -1.19), 0.052, dark, trim, light, hud_green, -135.0, 135.0)
	instruments["altimeter_dial"] = _create_3d_dial("ALT", Vector3(0.43, 1.225, -1.19), 0.052, dark, trim, light, hud_cyan, -135.0, 135.0)
	instruments["vsi_bar"] = _create_3d_bar_gauge(Vector3(0.515, 1.225, -1.19), Vector3(0.022, 0.105, 0.012), dark, hud_green, true)
	_label("IAS   ALT  VSI", Vector3(0.40, 1.305, -1.18), 14, Color("40d8ff"))

	# 3. Center Upfront Control Panel (UFCP) with crisp backlit keys & tactile bezel detail
	var ufcp_z := -1.26
	var ufcp_w := 0.44
	var ufcp_h := 0.32
	var ufcp_y := 1.05
	var key_cap_mat := Interior.material(Color("161c22"), 0.52, 0.25)
	var key_backlit := _mat(Color("224b3a"), true)
	var seam_mat := Interior.material(Color("101418"), 0.85, 0.15)
	_box(Vector3(0, ufcp_y, ufcp_z), Vector3(ufcp_w, ufcp_h, 0.10), dark)
	_box(Vector3(0, ufcp_y, ufcp_z + 0.048), Vector3(ufcp_w - 0.02, ufcp_h - 0.02, 0.008), shell)
	# Subtle bezel seam trim & 4 corner dzus fasteners
	_box(Vector3(0, ufcp_y + ufcp_h * 0.5 - 0.012, ufcp_z + 0.053), Vector3(ufcp_w - 0.024, 0.005, 0.004), seam_mat)
	_box(Vector3(0, ufcp_y - ufcp_h * 0.5 + 0.012, ufcp_z + 0.053), Vector3(ufcp_w - 0.024, 0.005, 0.004), seam_mat)
	for fx in [-ufcp_w * 0.44, ufcp_w * 0.44]:
		for fy in [ufcp_y - ufcp_h * 0.42, ufcp_y + ufcp_h * 0.42]:
			_dial_bezel(Vector3(fx, fy, ufcp_z + 0.054), 0.007, 0.006, trim)

	var mode_buttons := ["COM1", "COM2", "IFF", "LIST", "A-A", "A-G"]
	var btn_xs := [-0.16, -0.096, -0.032, 0.032, 0.096, 0.16]
	var btn_y := 1.16
	for i in range(6):
		var bx: float = btn_xs[i]
		var b_name: String = mode_buttons[i]
		var is_aa: bool = (b_name == "A-A")
		var btn_mat := _mat(Color("40d8ff") if is_aa else Color("2a363e"), true)
		_dial_bezel(Vector3(bx, btn_y, ufcp_z + 0.054), 0.021, 0.010, dark)
		var b_mesh := _box_part(Vector3(bx, btn_y, ufcp_z + 0.058), Vector3(0.025, 0.022, 0.008), btn_mat)
		mode_button_meshes[b_name] = b_mesh
		_label(b_name, Vector3(bx, btn_y - 0.025, ufcp_z + 0.062), 12, Color("b8f0d4"))

	# Recessed keypad well + 12 crisp backlit tactile keys
	_box(Vector3(-0.098, 1.052, ufcp_z + 0.052), Vector3(0.140, 0.136, 0.005), seam_mat)
	var key_labels := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "ENT"]
	for row in range(4):
		for col in range(3):
			var kx := -0.14 + col * 0.042
			var ky := 1.10 - row * 0.032
			_box(Vector3(kx, ky, ufcp_z + 0.054), Vector3(0.032, 0.024, 0.005), key_backlit)
			_box(Vector3(kx, ky, ufcp_z + 0.057), Vector3(0.028, 0.020, 0.006), key_cap_mat)
			_label(key_labels[row * 3 + col], Vector3(kx, ky, ufcp_z + 0.062), 11, Color("8effc2"))

	# Recessed OLED scratchpad bezel + rotary brightness/comm knobs with indicator ticks
	_box(Vector3(0.09, 1.08, ufcp_z + 0.053), Vector3(0.132, 0.054, 0.006), dark)
	_box(Vector3(0.09, 1.08, ufcp_z + 0.056), Vector3(0.122, 0.046, 0.004), mfd_black)
	ufcp_scratchpad = _label_part("A-A MASTER [GUN/AAM]\nLOCK: SEARCH\nUHF 305.00  FLR: RDY", Vector3(0.09, 1.08, ufcp_z + 0.062), 11, Color("55ff99"))
	for kx in [0.055, 0.125]:
		_dial_bezel(Vector3(kx, 0.98, ufcp_z + 0.053), 0.020, 0.008, dark)
		_dial_bezel(Vector3(kx, 0.98, ufcp_z + 0.059), 0.015, 0.014, trim)
		_box(Vector3(kx, 0.986, ufcp_z + 0.067), Vector3(0.003, 0.010, 0.003), hud_green)

	# 4. Left & Right Lower MFD Bays
	var mfd_xs := [-0.48, 0.48]
	var mfd_y := 0.956
	var mfd_z := -1.16
	var z1 := 0.34
	var screen_sz := 0.28

	left_mfd_subviewport = SubViewport.new()
	left_mfd_subviewport.name = "Left_MFD_SubViewport"
	left_mfd_subviewport.disable_3d = true
	left_mfd_subviewport.size = Vector2i(256, 256)
	left_mfd_subviewport.transparent_bg = false
	left_mfd_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(left_mfd_subviewport)

	radar_canvas = RadarCanvas.new()
	radar_canvas.name = "Radar_Canvas"
	left_mfd_subviewport.add_child(radar_canvas)

	right_mfd_subviewport = SubViewport.new()
	right_mfd_subviewport.name = "Right_MFD_SubViewport"
	right_mfd_subviewport.disable_3d = true
	right_mfd_subviewport.size = Vector2i(256, 256)
	right_mfd_subviewport.transparent_bg = false
	right_mfd_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(right_mfd_subviewport)

	telemetry_canvas = TelemetryCanvas.new()
	telemetry_canvas.name = "Telemetry_Canvas"
	right_mfd_subviewport.add_child(telemetry_canvas)


	for side_idx in range(2):
		var mx: float = mfd_xs[side_idx]
		_box(Vector3(mx, mfd_y, mfd_z), Vector3(z1, z1, 0.05), dark)
		_box(Vector3(mx, mfd_y, mfd_z + 0.022), Vector3(screen_sz, screen_sz, 0.008), mfd_black)

		var osb_span := screen_sz * 0.85
		for b in range(5):
			var frac := -0.5 + float(b) / 4.0
			_box(Vector3(mx + frac * osb_span, mfd_y + z1 * 0.44, mfd_z + 0.025), Vector3(0.022, 0.014, 0.008), trim)
			_box(Vector3(mx + frac * osb_span, mfd_y - z1 * 0.44, mfd_z + 0.025), Vector3(0.022, 0.014, 0.008), trim)
			_box(Vector3(mx - z1 * 0.44, mfd_y + frac * osb_span, mfd_z + 0.025), Vector3(0.014, 0.022, 0.008), trim)
			_box(Vector3(mx + z1 * 0.44, mfd_y + frac * osb_span, mfd_z + 0.025), Vector3(0.014, 0.022, 0.008), trim)

		var viewport := left_mfd_subviewport if side_idx == 0 else right_mfd_subviewport
		_live_screen(Vector3(mx, mfd_y, mfd_z + 0.029), Vector2.ONE * (screen_sz - 0.01), viewport)

		if side_idx == 0:
			var l_radar := _label_part("3D RADAR · TWS 20NM", Vector3(mx, mfd_y + 0.115, mfd_z + 0.020), 13, Color("40d8ff"))
			l_radar.visible = false
		else:
			var l_gun := _label_part("M-GUN 20MM [READY]", Vector3(mx - 0.02, mfd_y + 0.09, mfd_z + 0.020), 12, Color("55ff99"))
			l_gun.visible = false

	# 5. Annunciator Warning Strips
	_box(Vector3(-0.48, 1.10, -1.22), Vector3(0.24, 0.038, 0.02), dark)
	annunciator_mats["caution"] = _mat(Color("554010"), true)
	annunciator_meshes["caution"] = _box_part(Vector3(-0.54, 1.10, -1.21), Vector3(0.045, 0.022, 0.006), annunciator_mats["caution"])
	_label("CAUTION", Vector3(-0.54, 1.10, -1.205), 9, Color("111b22"))

	annunciator_mats["fire"] = _mat(Color("400808"), true)
	annunciator_meshes["fire"] = _box_part(Vector3(-0.48, 1.10, -1.21), Vector3(0.045, 0.022, 0.006), annunciator_mats["fire"])
	_label("FIRE", Vector3(-0.48, 1.10, -1.205), 9, Color("ffffff"))

	_box(Vector3(-0.42, 1.10, -1.21), Vector3(0.045, 0.022, 0.006), trim)
	_label("HYD", Vector3(-0.42, 1.10, -1.205), 9, Color("ffffff"))

	_box(Vector3(0.48, 1.10, -1.22), Vector3(0.24, 0.038, 0.02), dark)
	annunciator_mats["rwr"] = _mat(Color("400808"), true)
	annunciator_meshes["rwr"] = _box_part(Vector3(0.42, 1.10, -1.21), Vector3(0.045, 0.022, 0.006), annunciator_mats["rwr"])
	_label("RWR", Vector3(0.42, 1.10, -1.205), 9, Color("ffffff"))

	annunciator_mats["lock"] = _mat(Color("554010"), true)
	annunciator_meshes["lock"] = _box_part(Vector3(0.48, 1.10, -1.21), Vector3(0.045, 0.022, 0.006), annunciator_mats["lock"])
	_label("LOCK", Vector3(0.48, 1.10, -1.205), 9, Color("111b22"))

	_box(Vector3(0.54, 1.10, -1.21), Vector3(0.045, 0.022, 0.006), trim)
	_label("BINGO", Vector3(0.54, 1.10, -1.205), 9, Color("ffffff"))

	# Left Console HOTAS 3D Throttle Lever
	instruments["throttle_lever"] = _create_3d_throttle_lever(Vector3(-0.74, 0.93, -0.82), dark, trim, hud_cyan)
	_label("HOTAS THR", Vector3(-0.74, 0.87, -0.74), 16, Color("40d8ff"))



func _build_foxbat_cockpit(shell: Material, dark: Material, trim: Material, light: Material, accent: Material) -> void:
	_box(Vector3(0,.93,-1.43),Vector3(1.54,.45,.22),shell)
	var metal := Interior.material(Color("55635d"),.54,.12)
	var face := _mat(Color("1c2828"),true)
	var sky := _mat(Color("37677d"),true)
	var earth := _mat(Color("755e43"),true)
	instruments.airspeed_dial = _create_3d_dial("IAS",Vector3(-.49,1.032,-1.28),.112,face,metal,light,accent)
	instruments.altimeter_dial = _create_3d_dial("ALT",Vector3(-.49,.797,-1.265),.082,face,metal,light,accent)
	instruments.attitude = _create_3d_attitude_indicator(Vector3(0,.969,-1.245),.150,metal,sky,earth,light,accent)
	instruments.heading_dial = _create_3d_dial("HDG",Vector3(.496,1.037,-1.28),.108,face,metal,light,accent,0,360)
	instruments.rpm_dial = _create_3d_dial("ENG",Vector3(.496,.801,-1.265),.087,face,metal,light,accent)
	instruments.vsi_bar = _create_3d_bar_gauge(Vector3(-.26,.99,-1.29),Vector3(.036,.218,.022),dark,light,true)
	instruments.boost_bar = _create_3d_bar_gauge(Vector3(.27,.99,-1.29),Vector3(.039,.218,.022),dark,accent,true)
	instruments.throttle_lever = _create_3d_throttle_lever(Vector3(-.77,.94,-.64),dark,metal,accent)
	for x: float in [-.68,.68]:
		_box(Vector3(x,.95,-1.301),Vector3(.095,.325,.045),dark)
		for i in 5:
			var y := .833 + .056*i
			_dial_bezel(Vector3(x,y,-1.202),.017,.014,metal)
			_box(Vector3(x,y,-1.187),Vector3(.010,.030,.014),trim)
	_label("IAS",Vector3(-.49,.894,-1.26),16)
	_label("HDG",Vector3(.49,.901,-1.26),16)
	_label("FLIGHT INSTRUMENTS",Vector3(0,1.154,-1.284),17)
	_combiner(Vector3(0,1.265,-1.56),Vector2(.32,.236),metal)

func _build_dragon_cockpit(shell: Material, dark: Material, trim: Material, light: Material, accent: Material) -> void:
	_box(Vector3(0,.926,-1.45),Vector3(1.61,.42,.23),shell)
	var glass := _mat(Color("07191a"),true)
	var teal := _mat(Color("7bbdb4"),true)
	var glow := _mat(Color("91c2a1"),true)
	# Three stepped inset displays: wide center system page, separate flight tapes.
	_screen_bezel(Vector3(0,1.027,-1.279),Vector2(.52,.337),dark,trim)
	_screen_bezel(Vector3(-.552,.965,-1.232),Vector2(.39,.258),dark,trim)
	_screen_bezel(Vector3(.552,.965,-1.232),Vector2(.39,.258),dark,trim)
	_box(Vector3(-.552,.965,-1.196),Vector3(.307,.186,.008),glass)
	_box(Vector3(.552,.965,-1.196),Vector3(.307,.186,.008),glass)
	right_mfd_subviewport = SubViewport.new()
	right_mfd_subviewport.size = Vector2i(256,256)
	right_mfd_subviewport.disable_3d = true
	add_child(right_mfd_subviewport)
	telemetry_canvas = TelemetryCanvas.new()
	right_mfd_subviewport.add_child(telemetry_canvas)
	_live_screen(Vector3(0,1.027,-1.242),Vector2(.407,.260),right_mfd_subviewport)
	instruments.airspeed_tape = _create_3d_sliding_tape(Vector3(-.623,.966,-1.185),.145,.040,glass,teal,light)
	instruments.altimeter_tape = _create_3d_sliding_tape(Vector3(-.477,.966,-1.185),.145,.040,glass,teal,light)
	instruments.attitude = _create_3d_attitude_indicator(Vector3(.536,.964,-1.185),.068,trim,_mat(Color("28505c"),true),_mat(Color("624b39"),true),light,accent)
	instruments.vsi_bar = _create_3d_bar_gauge(Vector3(.646,.969,-1.185),Vector3(.020,.133,.012),glass,glow,true)
	_label("IAS          ALT",Vector3(-.552,1.079,-1.204),13,Color("c9dccc"))
	_label("SYSTEMS",Vector3(0,1.176,-1.250),13,Color("c9dccc"))
	_label("ATT       VSI",Vector3(.552,1.079,-1.204),13,Color("c9dccc"))
	instruments.throttle_lever = _create_3d_throttle_lever(Vector3(-.77,.93,-.68),dark,trim,teal)
	_combiner(Vector3(0,1.254,-1.58),Vector2(.59,.285),trim)

func _live_screen(center: Vector3, size: Vector2, viewport: SubViewport) -> void:
	var mat := _mat(Color.WHITE, true)
	mat.albedo_texture = viewport.get_texture()
	var face := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	face.mesh = quad
	face.position = center
	face.material_override = mat
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(face)

func _screen_bezel(center: Vector3,size: Vector2,dark: Material,trim: Material) -> void:
	_box(center,Vector3(size.x,size.y,.064),dark)
	for side: float in [-1.0,1.0]:
		for i in 5:
			_box(center+Vector3(side*(size.x*.5-.018),float(i-2)*size.y*.16,.036),Vector3(.019,.018,.009),trim)
		_box(center+Vector3(0,side*(size.y*.5-.013),.035),Vector3(size.x-.063,.010,.012),trim)

func _combiner(base: Vector3,size: Vector2,trim: Material) -> void:
	var pane := StandardMaterial3D.new()
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.albedo_color = Color(0.18, 0.56, 0.46, 0.11)
	pane.roughness = 0.06
	pane.metallic = 0.18
	pane.rim_enabled = true
	pane.rim = 0.72
	pane.rim_tint = 0.65
	pane.cull_mode = BaseMaterial3D.CULL_DISABLED
	var half := size.x*.5
	var lift := Vector3(0,size.y,-.051)
	var glass := _box_part(base+lift*.5,Vector3(size.x,size.y,.003),pane)
	glass.rotation.x = atan2(lift.z,lift.y)
	for side: float in [-1.0,1.0]:
		var corner := base+Vector3(side*half,0,0)
		_box(corner-Vector3(0,.037,0),Vector3(.050,.100,.068),trim)
		_beam(corner,corner+lift,.010,trim)
	# Smooth 24-segment curved combiner arch bow
	var bow_pts := PackedVector3Array()
	for i in range(25):
		var a := PI * float(i) / 24.0
		bow_pts.append(base + lift + Vector3(cos(a) * half, sin(a) * 0.055, 0.0))
	_add_smooth_tube(bow_pts, 0.008, 0.009, 10, trim)

# ------------------------------------------------------------------------------
# REUSABLE REACTIVE 3D INSTRUMENT BUILDERS (R2)
# ------------------------------------------------------------------------------

func _create_3d_dial(label_txt: String, pos: Vector3, radius: float, face: Material, rim: Material, tick: Material, needle: Material, min_deg: float = -135.0, max_deg: float = 135.0) -> Dictionary:
	var root_n := Node3D.new()
	root_n.position = pos
	add_child(root_n)

	var bezel := MeshInstance3D.new()
	var b_mesh := CylinderMesh.new()
	b_mesh.top_radius = radius
	b_mesh.bottom_radius = radius
	b_mesh.height = 0.032
	bezel.mesh = b_mesh
	bezel.rotation_degrees.x = 90
	bezel.material_override = rim
	bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(bezel)

	var disk := MeshInstance3D.new()
	var d_mesh := CylinderMesh.new()
	d_mesh.top_radius = radius * 0.84
	d_mesh.bottom_radius = radius * 0.84
	d_mesh.height = 0.012
	disk.mesh = d_mesh
	disk.position = Vector3(0, 0, 0.022)
	disk.rotation_degrees.x = 90
	disk.material_override = face
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(disk)

	for i in range(17 if max_deg - min_deg < 360.0 else 16):
		var frac := float(i) / 16.0
		var ang := deg_to_rad(lerpf(min_deg, max_deg, frac))
		var t_box := MeshInstance3D.new()
		var t_mesh := BoxMesh.new()
		t_mesh.size = Vector3(radius * .027, radius * (.12 if i % 4 == 0 else .056), .003)
		t_box.mesh = t_mesh
		t_box.position = Vector3(sin(ang) * radius * 0.68, cos(ang) * radius * 0.68, 0.032)
		t_box.rotation.z = -ang
		t_box.material_override = tick
		t_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(t_box)
	if not label_txt.is_empty():
		var legend := _label_part(label_txt, pos + Vector3(0, -radius * .42, .038), 14 if radius >= .10 else 10)
		legend.outline_size = 0

	var hub := MeshInstance3D.new()
	var h_mesh := CylinderMesh.new()
	h_mesh.top_radius = radius * 0.12
	h_mesh.bottom_radius = radius * 0.12
	h_mesh.height = 0.016
	hub.mesh = h_mesh
	hub.position = Vector3(0, 0, 0.036)
	hub.rotation_degrees.x = 90
	hub.material_override = rim
	hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(hub)

	var needle_pivot := Node3D.new()
	needle_pivot.position = Vector3(0, 0, 0.038)
	root_n.add_child(needle_pivot)

	var hand := MeshInstance3D.new()
	var n_mesh := BoxMesh.new()
	n_mesh.size = Vector3(maxf(0.006, radius * 0.06), radius * 0.66, 0.008)
	hand.mesh = n_mesh
	hand.position = Vector3(0, radius * 0.28, 0)
	hand.material_override = needle
	hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	needle_pivot.add_child(hand)

	return {
		"root": root_n,
		"needle_pivot": needle_pivot,
		"min_deg": min_deg,
		"max_deg": max_deg,
	}

func _create_3d_attitude_indicator(pos: Vector3, radius: float, rim_mat: Material, sky_mat: Material, gnd_mat: Material, hor_mat: Material, marker_mat: Material) -> Dictionary:
	var root_n := Node3D.new()
	root_n.position = pos
	add_child(root_n)

	var bezel := MeshInstance3D.new()
	var b_mesh := CylinderMesh.new()
	b_mesh.top_radius = radius
	b_mesh.bottom_radius = radius
	b_mesh.height = 0.016
	bezel.mesh = b_mesh
	bezel.rotation_degrees.x = 90
	bezel.material_override = rim_mat
	bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(bezel)

	var back := MeshInstance3D.new()
	var bk_mesh := CylinderMesh.new()
	bk_mesh.top_radius = radius * 0.86
	bk_mesh.bottom_radius = radius * 0.86
	bk_mesh.height = 0.008
	back.mesh = bk_mesh
	back.position = Vector3(0, 0, 0.010)
	bk_mesh.radial_segments = 24
	back.rotation_degrees.x = 90
	back.material_override = _mat(Color("081018"))
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(back)

	var roll_pivot := Node3D.new()
	roll_pivot.position = Vector3(0, 0, 0.018)
	root_n.add_child(roll_pivot)

	var pitch_pivot := Node3D.new()
	roll_pivot.add_child(pitch_pivot)

	var ball_r := radius * 0.56
	# Sky upper half + Ground lower half + Horizon equator band
	var sky_half := MeshInstance3D.new()
	var s_mesh := SphereMesh.new()
	s_mesh.radius = ball_r
	s_mesh.height = ball_r
	s_mesh.is_hemisphere = true
	sky_half.mesh = s_mesh
	sky_half.material_override = sky_mat
	sky_half.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pitch_pivot.add_child(sky_half)

	var gnd_half := MeshInstance3D.new()
	var g_mesh := SphereMesh.new()
	g_mesh.radius = ball_r
	g_mesh.height = ball_r
	g_mesh.is_hemisphere = true
	gnd_half.mesh = g_mesh
	gnd_half.rotation_degrees.x = 180.0
	gnd_half.material_override = gnd_mat
	gnd_half.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pitch_pivot.add_child(gnd_half)

	var hor_bar := MeshInstance3D.new()
	var hb_mesh := CylinderMesh.new()
	hb_mesh.top_radius = ball_r * 1.03
	hb_mesh.bottom_radius = ball_r * 1.03
	hb_mesh.height = maxf(0.006, radius * 0.08)
	hb_mesh.radial_segments = 24
	hor_bar.mesh = hb_mesh
	hor_bar.material_override = hor_mat
	hor_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pitch_pivot.add_child(hor_bar)

	# Fixed Aircraft Gull-Wing Reference in front of sphere
	var ref_z := 0.018 + ball_r + 0.010
	for x_off in [-radius * 0.34, radius * 0.34]:
		var wing := MeshInstance3D.new()
		var w_mesh := BoxMesh.new()
		w_mesh.size = Vector3(radius * 0.36, maxf(0.006, radius * 0.065), 0.008)
		wing.mesh = w_mesh
		wing.position = Vector3(x_off, 0, ref_z)
		wing.material_override = marker_mat
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(wing)
	var center_pip := MeshInstance3D.new()
	var cp_mesh := BoxMesh.new()
	cp_mesh.size = Vector3(radius * 0.14, radius * 0.14, 0.008)
	center_pip.mesh = cp_mesh
	center_pip.position = Vector3(0, 0, ref_z)
	center_pip.material_override = marker_mat
	center_pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(center_pip)

	return {
		"root": root_n,
		"roll_pivot": roll_pivot,
		"pitch_pivot": pitch_pivot,
	}

func _create_3d_bar_gauge(pos: Vector3, size: Vector3, bg_mat: Material, fill_mat: Material, vertical: bool = true) -> Dictionary:
	var root_n := Node3D.new()
	root_n.position = pos
	add_child(root_n)

	var bg := MeshInstance3D.new()
	var bg_mesh := BoxMesh.new()
	bg_mesh.size = size
	bg.mesh = bg_mesh
	bg.material_override = bg_mat
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(bg)

	var fill_pivot := Node3D.new()
	if vertical:
		fill_pivot.position = Vector3(0, -size.y * 0.46, size.z * 0.55)
	else:
		fill_pivot.position = Vector3(-size.x * 0.46, 0, size.z * 0.55)
	root_n.add_child(fill_pivot)

	var fill := MeshInstance3D.new()
	var f_mesh := BoxMesh.new()
	if vertical:
		f_mesh.size = Vector3(size.x * 0.78, size.y * 0.92, size.z * 0.6)
		fill.position = Vector3(0, size.y * 0.46, 0)
	else:
		f_mesh.size = Vector3(size.x * 0.92, size.y * 0.78, size.z * 0.6)
		fill.position = Vector3(size.x * 0.46, 0, 0)
	fill.mesh = f_mesh
	fill.material_override = fill_mat
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill_pivot.add_child(fill)

	return {
		"root": root_n,
		"fill_pivot": fill_pivot,
		"fill_mesh": fill,
		"vertical": vertical,
	}

func _create_3d_sliding_tape(pos: Vector3, height: float, width: float, bg_mat: Material, track_mat: Material, carriage_mat: Material) -> Dictionary:
	var root_n := Node3D.new()
	root_n.position = pos
	add_child(root_n)

	var bg := MeshInstance3D.new()
	var bg_mesh := BoxMesh.new()
	bg_mesh.size = Vector3(width, height, 0.014)
	bg.mesh = bg_mesh
	bg.material_override = bg_mat
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(bg)

	var rail := MeshInstance3D.new()
	var r_mesh := BoxMesh.new()
	r_mesh.size = Vector3(width * 0.16, height * 0.88, 0.008)
	rail.mesh = r_mesh
	rail.position = Vector3(0, 0, 0.010)
	rail.material_override = track_mat
	rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(rail)

	for i in range(5):
		var ty: float = lerpf(-height * 0.40, height * 0.40, float(i) / 4.0)
		var tick := MeshInstance3D.new()
		var t_mesh := BoxMesh.new()
		t_mesh.size = Vector3(width * 0.65, 0.005, 0.008)
		tick.mesh = t_mesh
		tick.position = Vector3(0, ty, 0.011)
		tick.material_override = track_mat
		tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(tick)

	var carriage := Node3D.new()
	carriage.position = Vector3(0, 0, 0.018)
	root_n.add_child(carriage)

	var ptr := MeshInstance3D.new()
	var p_mesh := BoxMesh.new()
	p_mesh.size = Vector3(width * 0.88, 0.018, 0.012)
	ptr.mesh = p_mesh
	ptr.material_override = carriage_mat
	ptr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	carriage.add_child(ptr)

	return {
		"root": root_n,
		"carriage": carriage,
		"half_span": height * 0.40,
	}

func _create_3d_throttle_lever(pos: Vector3, base_mat: Material, grip_mat: Material, accent_mat: Material) -> Dictionary:
	# Sculpted ergonomic military HOTAS throttle quadrant & split-grip handle (no blocky 4-box / neon bar)
	var root_n := Node3D.new()
	root_n.position = pos
	add_child(root_n)

	var rubber_mat := Interior.material(Color("181c20"), 0.82, 0.12)
	var track_mat := Interior.material(Color("0e1114"), 0.90, 0.10)
	var metal_mat := Interior.material(Color("525c64"), 0.36, 0.72)
	var hat_mat := Interior.material(Color("262c32"), 0.45, 0.35)
	var tick_mat := _mat(Color("b8c6c2"), true)

	# Quadrant base housing with angled top deck & dark recessed friction slot
	var housing := MeshInstance3D.new()
	var h_mesh := BoxMesh.new()
	h_mesh.size = Vector3(0.125, 0.052, 0.235)
	housing.mesh = h_mesh
	housing.material_override = base_mat
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(housing)

	var slot := MeshInstance3D.new()
	var s_mesh := BoxMesh.new()
	s_mesh.size = Vector3(0.022, 0.010, 0.185)
	slot.mesh = s_mesh
	slot.position = Vector3(0.0, 0.025, 0.0)
	slot.material_override = track_mat
	slot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(slot)

	# Detent scale tick marks along quadrant edge (IDLE / MIL / AB)
	for di in range(5):
		var tz := lerpf(-0.078, 0.078, float(di) / 4.0)
		var tick := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.014 if di == 0 or di == 4 else 0.009, 0.003, 0.003)
		tick.mesh = tm
		tick.position = Vector3(0.036, 0.028, tz)
		tick.material_override = tick_mat
		tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(tick)

	var lever_pivot := Node3D.new()
	lever_pivot.position = Vector3(0, 0.022, 0)
	root_n.add_child(lever_pivot)

	# Dual metallic throttle arms rising from the quadrant track
	for ax in [-0.016, 0.016]:
		var arm := MeshInstance3D.new()
		var arm_m := CylinderMesh.new()
		arm_m.top_radius = 0.0085
		arm_m.bottom_radius = 0.0105
		arm_m.height = 0.105
		arm_m.radial_segments = 10
		arm.mesh = arm_m
		arm.position = Vector3(ax, 0.052, 0.008)
		arm.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
		arm.material_override = metal_mat
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lever_pivot.add_child(arm)

	# Sculpted ergonomic split-grip throttle handle (rounded palm barrel + contoured front lip)
	var grip_holder := Node3D.new()
	grip_holder.position = Vector3(0.0, 0.106, -0.004)
	grip_holder.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	lever_pivot.add_child(grip_holder)

	for gx in [-0.024, 0.024]:
		var barrel := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.021
		bm.bottom_radius = 0.023
		bm.height = 0.044
		bm.radial_segments = 14
		barrel.mesh = bm
		barrel.rotation_degrees.z = 90.0
		barrel.position = Vector3(gx, 0.0, 0.0)
		barrel.material_override = rubber_mat
		barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grip_holder.add_child(barrel)

	# Center bridge & finger-groove front contour
	var bridge := MeshInstance3D.new()
	var br_m := BoxMesh.new()
	br_m.size = Vector3(0.046, 0.032, 0.038)
	bridge.mesh = br_m
	bridge.position = Vector3(0.0, -0.003, -0.006)
	bridge.material_override = grip_mat
	bridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grip_holder.add_child(bridge)

	# Tactile 4-way castle hat switch & speedbrake slide switch on thumb (right) face
	var hat_stem := MeshInstance3D.new()
	var hs_m := CylinderMesh.new()
	hs_m.top_radius = 0.005
	hs_m.bottom_radius = 0.006
	hs_m.height = 0.012
	hs_m.radial_segments = 8
	hat_stem.mesh = hs_m
	hat_stem.rotation_degrees.z = 90.0
	hat_stem.position = Vector3(0.050, 0.006, 0.004)
	hat_stem.material_override = metal_mat
	hat_stem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grip_holder.add_child(hat_stem)

	var hat_cap := MeshInstance3D.new()
	var hc_m := CylinderMesh.new()
	hc_m.top_radius = 0.011
	hc_m.bottom_radius = 0.009
	hc_m.height = 0.007
	hc_m.radial_segments = 8
	hat_cap.mesh = hc_m
	hat_cap.rotation_degrees.z = 90.0
	hat_cap.position = Vector3(0.056, 0.006, 0.004)
	hat_cap.material_override = hat_mat
	hat_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grip_holder.add_child(hat_cap)

	# Secondary thumb pinky switch & subtle recessed detent indicator pip (no neon bar!)
	var sw := MeshInstance3D.new()
	var sw_m := BoxMesh.new()
	sw_m.size = Vector3(0.010, 0.009, 0.014)
	sw.mesh = sw_m
	sw.position = Vector3(0.048, -0.008, -0.012)
	sw.material_override = hat_mat
	sw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grip_holder.add_child(sw)

	var pip := MeshInstance3D.new()
	var pip_m := BoxMesh.new()
	pip_m.size = Vector3(0.010, 0.004, 0.004)
	pip.mesh = pip_m
	pip.position = Vector3(0.0, 0.019, 0.012)
	pip.material_override = accent_mat
	pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grip_holder.add_child(pip)

	return {
		"root": root_n,
		"lever_pivot": lever_pivot,
	}

# ------------------------------------------------------------------------------
# PER-FRAME UPDATE, INSTRUMENT ANIMATION & VIEWPORT TOGGLE
# ------------------------------------------------------------------------------

func get_instrument_state() -> Dictionary:
	return _inst_state.duplicate(true)

func set_viewports_active(active: bool) -> void:
	var mode := SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_ONCE
	if hud_subviewport:
		hud_subviewport.render_target_update_mode = mode
	if left_mfd_subviewport:
		left_mfd_subviewport.render_target_update_mode = mode
	if right_mfd_subviewport:
		right_mfd_subviewport.render_target_update_mode = mode

func update_cockpit(feed_data: Dictionary, delta: float) -> void:
	cached_feed = feed_data
	time_elapsed += maxf(delta, 0.0)

	var tel: Dictionary = feed_data.get("telemetry", {})
	var tgt: Dictionary = feed_data.get("targeting", {})
	var rdr: Array = feed_data.get("radar_contacts", [])
	var warn: Dictionary = feed_data.get("warnings", {})

	# 1. Animate Reactive 3D Physical Instruments (All Kinds 0..3)
	_update_3d_instruments(tel, delta)

	# 2. Update Kind 3 SubViewports & UFCP/Annunciators (when present)
	if hud_canvas:
		hud_canvas.update_data(tgt, tel, time_elapsed)

	if radar_canvas:
		radar_canvas.update_data(rdr, time_elapsed)

	if telemetry_canvas:
		telemetry_canvas.update_data(tel, time_elapsed)

	if ufcp_scratchpad:
		var plane_type: int = int(tel.get("plane_type", cockpit_kind))
		var mode_txt := "A-A MASTER [GUN/AAM]" if plane_type == 3 else "A-G MASTER [RCKT/BMB]"

		var lock_state: int = int(tgt.get("lock_state", 0))
		var tgt_txt := "NO TARGET / SEARCH"
		if lock_state == 2:
			tgt_txt = "LOCK: TGT #%d [SHOOT]" % int(tgt.get("lock_target_id", 0))
		elif lock_state == 1:
			tgt_txt = "LOCK: ACQ %d%%" % roundi(float(tgt.get("lock_progress", 0.0)) * 100.0)

		var comm_txt := "UHF 305.00  FLR: %s" % str(tel.get("flare_text", "—"))
		ufcp_scratchpad.text = "%s\n%s\n%s" % [mode_txt, tgt_txt, comm_txt]

	if mode_button_meshes.has("A-A") and mode_button_meshes.has("A-G"):
		var plane_type: int = int(tel.get("plane_type", cockpit_kind))
		var is_aa: bool = (plane_type == 3)
		var aa_mesh: MeshInstance3D = mode_button_meshes["A-A"]
		var ag_mesh: MeshInstance3D = mode_button_meshes["A-G"]
		if aa_mesh and aa_mesh.material_override is StandardMaterial3D:
			(aa_mesh.material_override as StandardMaterial3D).albedo_color = Color("40d8ff") if is_aa else Color("334048")
		if ag_mesh and ag_mesh.material_override is StandardMaterial3D:
			(ag_mesh.material_override as StandardMaterial3D).albedo_color = Color("ffb833") if not is_aa else Color("334048")

	if annunciator_mats.has("caution"):
		var heat: float = float(tel.get("gun_heat", 0.0))
		var is_ovr: bool = bool(tel.get("is_overheated", false))
		var caution_active := (heat > 80.0 or is_ovr)
		var c_mat: StandardMaterial3D = annunciator_mats["caution"]
		c_mat.albedo_color = Color("ffb833") if caution_active else Color("554010")

	if annunciator_mats.has("fire"):
		var hp: float = float(tel.get("hp", 60.0))
		var max_hp: float = float(tel.get("max_hp", 60.0))
		var fire_active: bool = (hp < max_hp * 0.25)
		var f_flash: bool = fire_active and ((int(time_elapsed * 6.0) % 2) == 0)
		var f_mat: StandardMaterial3D = annunciator_mats["fire"]
		f_mat.albedo_color = Color("ff3b30") if f_flash else Color("400808")

	if annunciator_mats.has("lock"):
		var locked: bool = (int(tgt.get("lock_state", 0)) == 2)
		var l_mat: StandardMaterial3D = annunciator_mats["lock"]
		l_mat.albedo_color = Color("ffb833") if locked else Color("554010")

	if annunciator_mats.has("rwr"):
		var m_count: int = int(warn.get("incoming_missiles_count", 0))
		var rwr_flash: bool = (m_count > 0) and ((int(time_elapsed * 10.0) % 2) == 0)
		var r_mat: StandardMaterial3D = annunciator_mats["rwr"]
		r_mat.albedo_color = Color("ff3b30") if rwr_flash else Color("400808")

func _update_3d_instruments(tel: Dictionary, delta: float) -> void:
	var spd_kmh: float = float(tel.get("speed_kmh", 0.0))
	var max_spd: float = maxf(100.0, float(tel.get("max_speed_kmh", 520.0)))
	var airspeed_target: float = clampf(spd_kmh / max_spd, 0.0, 1.0)

	var alt_m: float = float(tel.get("altitude_m", 0.0))
	var altitude_target: float = clampf(alt_m / 2000.0, 0.0, 1.0)

	var pitch_target: float = clampf(deg_to_rad(float(tel.get("pitch_deg", 0.0))), -1.1, 1.1)
	var roll_target: float = deg_to_rad(float(tel.get("roll_deg", 0.0)))

	var th_raw: float = clampf(float(tel.get("throttle", 0.5)), 0.0, 1.0)
	var boost_target: float = clampf(float(tel.get("boost", 1.0)), 0.0, 1.0)
	var boosting: bool = bool(tel.get("boosting", false))
	var braking: bool = bool(tel.get("braking", false))
	var eff_th: float = th_raw
	if boosting:
		eff_th = maxf(eff_th, 0.92 + 0.08 * boost_target)
	elif braking:
		eff_th = minf(eff_th, 0.12)
	elif absf(th_raw - 0.5) < 0.01 and spd_kmh > 1.0:
		eff_th = clampf(0.25 + 0.55 * airspeed_target, 0.15, 0.85)

	var rpm_target: float = clampf(0.20 + eff_th * 0.65 + (0.15 if boosting else 0.0), 0.0, 1.0)
	var vsi_mps: float = float(tel.get("vertical_speed_mps", 0.0))
	var vsi_target: float = clampf(0.5 + vsi_mps / 120.0, 0.05, 1.0)
	var heat_target: float = clampf(float(tel.get("gun_heat", 0.0)) / 100.0, 0.04, 1.0)
	var hdg_target: float = deg_to_rad(float(tel.get("heading_deg", 0.0)))

	var blend: float = 1.0 if delta <= 0.0 else clampf(1.0 - exp(-12.0 * delta), 0.0, 1.0)
	var airspeed_norm: float = lerpf(float(_inst_state["airspeed_norm"]), airspeed_target, blend)
	var altitude_norm: float = lerpf(float(_inst_state["altitude_norm"]), altitude_target, blend)
	var pitch_rad: float = lerpf(float(_inst_state["attitude_pitch_rad"]), pitch_target, blend)
	var roll_rad: float = lerp_angle(float(_inst_state["attitude_roll_rad"]), roll_target, blend)
	var throttle_norm: float = lerpf(float(_inst_state["throttle_norm"]), eff_th, blend)
	var rpm_norm: float = lerpf(float(_inst_state["rpm_norm"]), rpm_target, blend)
	var vsi_norm: float = lerpf(float(_inst_state["vsi_norm"]), vsi_target, blend)
	var boost_norm: float = lerpf(float(_inst_state["boost_norm"]), boost_target, blend)
	var heat_norm: float = lerpf(float(_inst_state["heat_norm"]), heat_target, blend)
	var heading_rad: float = lerp_angle(float(_inst_state["heading_rad"]), hdg_target, blend)

	var spd_needle_rad: float = 0.0
	if instruments.has("airspeed_dial"):
		var d: Dictionary = instruments["airspeed_dial"]
		spd_needle_rad = -deg_to_rad(lerpf(float(d.min_deg), float(d.max_deg), airspeed_norm))
		(d.needle_pivot as Node3D).rotation.z = spd_needle_rad

	var alt_needle_rad: float = 0.0
	if instruments.has("altimeter_dial"):
		var d: Dictionary = instruments["altimeter_dial"]
		alt_needle_rad = -deg_to_rad(lerpf(float(d.min_deg), float(d.max_deg), altitude_norm))
		(d.needle_pivot as Node3D).rotation.z = alt_needle_rad

	var rpm_needle_rad: float = 0.0
	if instruments.has("rpm_dial"):
		var d: Dictionary = instruments["rpm_dial"]
		rpm_needle_rad = -deg_to_rad(lerpf(float(d.min_deg), float(d.max_deg), rpm_norm))
		(d.needle_pivot as Node3D).rotation.z = rpm_needle_rad

	if instruments.has("heading_dial"):
		var d: Dictionary = instruments["heading_dial"]
		(d.needle_pivot as Node3D).rotation.z = -heading_rad

	if instruments.has("attitude"):
		var att: Dictionary = instruments["attitude"]
		(att.roll_pivot as Node3D).rotation.z = -roll_rad
		(att.pitch_pivot as Node3D).rotation.x = pitch_rad

	var thr_lever_rad: float = lerpf(0.55, -0.65, throttle_norm)
	if instruments.has("throttle_lever"):
		var tl: Dictionary = instruments["throttle_lever"]
		(tl.lever_pivot as Node3D).rotation.x = thr_lever_rad

	if instruments.has("airspeed_tape"):
		var st: Dictionary = instruments["airspeed_tape"]
		(st.carriage as Node3D).position.y = lerpf(-float(st.half_span), float(st.half_span), airspeed_norm)

	if instruments.has("altimeter_tape"):
		var at: Dictionary = instruments["altimeter_tape"]
		(at.carriage as Node3D).position.y = lerpf(-float(at.half_span), float(at.half_span), altitude_norm)

	if instruments.has("vsi_bar"):
		var vb: Dictionary = instruments["vsi_bar"]
		(vb.fill_pivot as Node3D).scale.y = maxf(0.04, vsi_norm)

	if instruments.has("rpm_bar"):
		var rb: Dictionary = instruments["rpm_bar"]
		(rb.fill_pivot as Node3D).scale.y = maxf(0.04, rpm_norm)

	if instruments.has("boost_bar"):
		var bb: Dictionary = instruments["boost_bar"]
		(bb.fill_pivot as Node3D).scale.y = maxf(0.04, boost_norm)

	if instruments.has("heat_bar"):
		var hb: Dictionary = instruments["heat_bar"]
		(hb.fill_pivot as Node3D).scale.y = maxf(0.04, heat_norm)

	_inst_state["kind"] = cockpit_kind
	_inst_state["airspeed_norm"] = airspeed_norm
	_inst_state["airspeed_needle_rad"] = spd_needle_rad
	_inst_state["altitude_norm"] = altitude_norm
	_inst_state["altitude_needle_rad"] = alt_needle_rad
	_inst_state["attitude_pitch_rad"] = pitch_rad
	_inst_state["attitude_roll_rad"] = roll_rad
	_inst_state["throttle_norm"] = throttle_norm
	_inst_state["throttle_lever_rad"] = thr_lever_rad
	_inst_state["rpm_norm"] = rpm_norm
	_inst_state["rpm_needle_rad"] = rpm_needle_rad
	_inst_state["vsi_norm"] = vsi_norm
	_inst_state["boost_norm"] = boost_norm
	_inst_state["heat_norm"] = heat_norm
	_inst_state["heading_rad"] = heading_rad

# ------------------------------------------------------------------------------
# MESH & MATERIAL HELPER FUNCTIONS
# ------------------------------------------------------------------------------

func _mat(color: Color, glow: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.65
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material

func _box(pos: Vector3, size: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = pos
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)

func _box_part(pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = pos
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

func _dial_bezel(pos: Vector3, radius: float, height: float, material: Material) -> void:
	var bezel := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	bezel.mesh = mesh
	bezel.position = pos
	bezel.rotation_degrees.x = 90
	bezel.material_override = material
	bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bezel)

func _dial_ring(pos: Vector3, radius: float, width: float, material: Material) -> void:
	var steps := 16
	for i in range(steps):
		var a1 := TAU * float(i) / float(steps)
		var a2 := TAU * float(i + 1) / float(steps)
		var p1 := pos + Vector3(cos(a1) * radius, sin(a1) * radius, 0)
		var p2 := pos + Vector3(cos(a2) * radius, sin(a2) * radius, 0)
		_beam(p1, p2, width, material)

func _dial(pos: Vector3, face: Material, rim: Material, tick: Material, needle: Material) -> void:
	_create_3d_dial("", pos, 0.18, face, rim, tick, needle)

func _label(text: String, pos: Vector3, font_size: int = 32, color: Color = Color("c0ceca")) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.0006
	label.modulate = color
	label.position = pos
	label.shaded = false
	add_child(label)

func _label_part(text: String, pos: Vector3, font_size: int = 32, color: Color = Color("c0ceca")) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.0006
	label.modulate = color
	label.position = pos
	label.shaded = false
	add_child(label)
	return label

func _beam(a: Vector3, b: Vector3, width: float, material: Material) -> void:
	var part := _box_part((a + b) * 0.5, Vector3(width, a.distance_to(b), width), material)
	part.quaternion = Quaternion(Vector3.UP, (b - a).normalized())

func _add_smooth_tube(pts: PackedVector3Array, rx: float, ry: float, radial_segs: int, material: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	var prev_up := Vector3.FORWARD
	var n_pts := pts.size()
	for i in range(n_pts):
		var tang: Vector3
		if i == 0:
			tang = (pts[1] - pts[0]).normalized()
		elif i == n_pts - 1:
			tang = (pts[n_pts - 1] - pts[n_pts - 2]).normalized()
		else:
			tang = (pts[i + 1] - pts[i - 1]).normalized()
		var right: Vector3 = tang.cross(prev_up)
		if right.length_squared() < 0.0001:
			right = tang.cross(Vector3.UP)
		right = right.normalized()
		var up: Vector3 = right.cross(tang).normalized()
		prev_up = up
		var ring := PackedVector3Array()
		ring.resize(radial_segs)
		for r in range(radial_segs):
			var a: float = TAU * float(r) / float(radial_segs)
			ring[r] = pts[i] + right * (cos(a) * rx) + up * (sin(a) * ry)
		rings.append(ring)
	for i in range(n_pts - 1):
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		for r in range(radial_segs):
			var rn: int = (r + 1) % radial_segs
			st.add_vertex(r0[r]); st.add_vertex(r1[rn]); st.add_vertex(r0[rn])
			st.add_vertex(r0[r]); st.add_vertex(r1[r]); st.add_vertex(r1[rn])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
