class_name WSOCockpit
extends Node3D

# ==============================================================================
# REAR-SEAT 3D WSO COCKPIT (game/wso_cockpit.gd)
# Inspired by F/A-18F Super Hornet tandem rear cockpit:
# - Pilot helmet & ejection seat hoop visible ahead
# - Canopy bow with rivets & side grab handles
# - 4 live SubViewport tactical MFDs (Upper Status, Center TGP, Left RWR/FLR, Right WPN/TEL)
# ==============================================================================

const EYE_LOCAL_OFFSET := Vector3(0.0, 1.62, 1.38)

var upper_vp: SubViewport
var upper_canvas: WSOUpperCanvas
var center_vp: SubViewport
var center_canvas: WSOCenterCanvas
var left_vp: SubViewport
var left_canvas: WSOLeftCanvas
var right_vp: SubViewport
var right_canvas: WSORightCanvas

var pilot_helmet_pivot: Node3D
var _time_elapsed: float = 0.0
var _mfd_accum: float = 0.0
var _mfd_rr_idx: int = 0

# ------------------------------------------------------------------------------
# SUBVIEWPORT 2D MFD CANVASES
# ------------------------------------------------------------------------------

class WSOUpperCanvas extends Control:
	var data: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(256, 256)
		size = Vector2(256, 256)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bg := Color(0.03, 0.055, 0.04, 1.0)
		var g := Color("78ff9e")
		var amb := Color("ffd25a")
		var red := Color("ff5c5c")
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		draw_rect(Rect2(Vector2(6, 6), size - Vector2(12, 12)), g * Color(1, 1, 1, 0.45), false, 1.5)

		draw_string(ThemeDB.fallback_font, Vector2(16, 28), "WSO TACTICAL SYS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, g)
		draw_line(Vector2(14, 36), Vector2(242, 36), g * Color(1, 1, 1, 0.5), 1.0)

		var pilot_name: String = str(data.get("pilot_name", "PILOT"))
		var pilot_hp: float = float(data.get("pilot_hp", 100.0))
		var pilot_max_hp: float = maxf(1.0, float(data.get("pilot_max_hp", 100.0)))
		var hp_pct: int = roundi(clampf(pilot_hp / pilot_max_hp, 0.0, 1.0) * 100.0)
		draw_string(ThemeDB.fallback_font, Vector2(16, 60), "PILOT: %s" % pilot_name.left(14).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("d8ffe2"))
		draw_string(ThemeDB.fallback_font, Vector2(16, 80), "HULL : %3d%%" % hp_pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, g if hp_pct > 45 else red)

		var lsr_on: bool = bool(data.get("designate_active", false))
		var tgt_name: String = str(data.get("designate_target_name", ""))
		draw_string(ThemeDB.fallback_font, Vector2(16, 108), "LASER: %s" % ("ARMED / LASE" if lsr_on else "STBY"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, amb if lsr_on else g)
		if not tgt_name.is_empty():
			draw_string(ThemeDB.fallback_font, Vector2(16, 126), "TRK  : %s" % tgt_name.left(15).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, amb)
		else:
			draw_string(ThemeDB.fallback_font, Vector2(16, 126), "TRK  : FREE SLEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, g * Color(1, 1, 1, 0.7))

		var flir_idx: int = int(data.get("flir_mode", 1))
		var flir_lbl: String = ["EO-TV", "FLIR WHOT", "FLIR NVG"][clampi(flir_idx, 0, 2)]
		var zoom_x: float = float(data.get("tgp_zoom", 1.0))
		draw_string(ThemeDB.fallback_font, Vector2(16, 154), "POD  : %s  %.0fX" % [flir_lbl, zoom_x], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("8be9ff"))

		draw_line(Vector2(14, 172), Vector2(242, 172), g * Color(1, 1, 1, 0.35), 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(16, 194), "[V] BELLY TGP CAM", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, g)
		draw_string(ThemeDB.fallback_font, Vector2(16, 212), "[X] WSO FLARES  [T] FLIR", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, g)
		draw_string(ThemeDB.fallback_font, Vector2(16, 230), "[RMB] LASER  [LMB] FIRE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, g)
		var can_det: bool = bool(data.get("can_detach", false))
		draw_string(ThemeDB.fallback_font, Vector2(16, 246), "[B] DETACH TO SOLO" if can_det else "[B] DETACH: DEATH / STRIP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, amb if can_det else g * Color(1, 1, 1, 0.55))


class WSOCenterCanvas extends Control:
	var data: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(320, 320)
		size = Vector2(320, 320)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bg := Color(0.025, 0.048, 0.036, 1.0)
		var g := Color("6eff9a")
		var c := Color("5be2ff")
		var amb := Color("ffd25a")
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		draw_rect(Rect2(Vector2(8, 8), size - Vector2(16, 16)), g * Color(1, 1, 1, 0.45), false, 1.5)

		draw_string(ThemeDB.fallback_font, Vector2(16, 28), "TGP BELLY POD  ·  GIMBAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, g)
		var yaw_deg: float = rad_to_deg(float(data.get("gimbal_yaw", 0.0)))
		var pitch_deg: float = rad_to_deg(float(data.get("gimbal_pitch", -0.35)))
		draw_string(ThemeDB.fallback_font, Vector2(16, 48), "AZ %+04.0f°   EL %+03.0f°" % [yaw_deg, pitch_deg], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)

		# Gimbal hemisphere compass
		var ctr := Vector2(160.0, 174.0)
		var rad := 92.0
		draw_arc(ctr, rad, 0.0, TAU, 48, g * Color(1, 1, 1, 0.5), 1.4, true)
		draw_arc(ctr, rad * 0.55, 0.0, TAU, 36, g * Color(1, 1, 1, 0.28), 1.0, true)
		draw_line(ctr + Vector2(-rad, 0), ctr + Vector2(rad, 0), g * Color(1, 1, 1, 0.25), 1.0)
		draw_line(ctr + Vector2(0, -rad), ctr + Vector2(0, rad), g * Color(1, 1, 1, 0.25), 1.0)

		# Nose indicator at top
		draw_colored_polygon(PackedVector2Array([
			ctr + Vector2(0, -rad - 10),
			ctr + Vector2(-6, -rad - 1),
			ctr + Vector2(6, -rad - 1),
		]), g)

		# Gimbal look vector dot
		var el_norm: float = clampf((pitch_deg + 85.0) / 100.0, 0.0, 1.0) # 0 = straight down (center), 1 = horizon (rim)
		var r_pt: float = lerpf(10.0, rad - 8.0, el_norm)
		var az_rad: float = deg_to_rad(yaw_deg)
		var g_pt := ctr + Vector2(sin(az_rad) * r_pt, -cos(az_rad) * r_pt)
		draw_line(ctr, g_pt, amb if bool(data.get("designate_active", false)) else c, 2.0)
		draw_arc(g_pt, 8.0, 0.0, TAU, 16, amb if bool(data.get("designate_active", false)) else c, 2.0, true)

		# Target contacts
		var contacts: Array = data.get("contacts", [])
		for ct in contacts:
			var rel: Vector2 = ct.get("pos", Vector2.ZERO)
			var is_des: bool = bool(ct.get("designated", false))
			var pt := ctr + rel * (rad - 10.0)
			var col := amb if is_des else Color("ff5c5c")
			draw_rect(Rect2(pt - Vector2(4, 4), Vector2(8, 8)), col, is_des, -1.0 if is_des else 1.5)

		var lsr_on: bool = bool(data.get("designate_active", false))
		var status_txt := "LASER DESIGNATING  [2X PILOT LOCK]" if lsr_on else "PRESS [V] FOR FULLSCREEN TGP / FLIR"
		draw_string(ThemeDB.fallback_font, Vector2(18, 300), status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, amb if lsr_on else g)


class WSOLeftCanvas extends Control:
	var data: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(256, 256)
		size = Vector2(256, 256)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bg := Color(0.028, 0.052, 0.04, 1.0)
		var g := Color("6eff9a")
		var amb := Color("ffd25a")
		var red := Color("ff5555")
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		draw_rect(Rect2(Vector2(6, 6), size - Vector2(12, 12)), g * Color(1, 1, 1, 0.45), false, 1.5)

		draw_string(ThemeDB.fallback_font, Vector2(16, 28), "CMDS / RWR DEFENSE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, g)
		draw_line(Vector2(14, 36), Vector2(242, 36), g * Color(1, 1, 1, 0.45), 1.0)

		var missile_warn: bool = bool(data.get("missile_incoming", false))
		var locked_warn: bool = bool(data.get("locked_by_enemy", false))
		if missile_warn:
			draw_rect(Rect2(Vector2(18, 46), Vector2(220, 32)), Color(0.55, 0.06, 0.06, 0.9))
			draw_string(ThemeDB.fallback_font, Vector2(36, 68), "!! MISSILE INBOUND !!", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		elif locked_warn:
			draw_rect(Rect2(Vector2(18, 46), Vector2(220, 32)), Color(0.45, 0.28, 0.04, 0.85))
			draw_string(ThemeDB.fallback_font, Vector2(56, 68), "ENEMY LOCK WARN", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, amb)
		else:
			draw_string(ThemeDB.fallback_font, Vector2(18, 68), "RWR: NO IMMEDIATE THREAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, g)

		var wso_flares: int = int(data.get("wso_flares", 4))
		var wso_max_flares: int = maxi(1, int(data.get("wso_max_flares", 4)))
		var wso_cd: float = float(data.get("wso_flare_cd", 0.0))
		draw_string(ThemeDB.fallback_font, Vector2(18, 110), "WSO FLARES: %d / %d" % [wso_flares, wso_max_flares], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, amb if wso_flares <= 1 else g)
		for i in wso_max_flares:
			var filled := i < wso_flares
			var bx := 18.0 + float(i) * 54.0
			draw_rect(Rect2(Vector2(bx, 120), Vector2(46, 18)), g if filled else Color(0.12, 0.2, 0.14, 0.8), filled, -1.0 if filled else 1.5)

		var cd_txt := "READY [X / F]" if wso_cd <= 0.05 else "CYCLE %.1fs" % wso_cd
		draw_string(ThemeDB.fallback_font, Vector2(18, 160), "DISPENSER: %s" % cd_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, g if wso_cd <= 0.05 else amb)

		var pilot_flares: int = int(data.get("pilot_flares", 4))
		draw_string(ThemeDB.fallback_font, Vector2(18, 194), "PILOT FLARES: %d" % pilot_flares, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("8be9ff"))
		var decoys: int = int(data.get("flares_decoyed", 0))
		draw_string(ThemeDB.fallback_font, Vector2(18, 218), "MISSILES DECOYED: %d" % decoys, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, g)


class WSORightCanvas extends Control:
	var data: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(256, 256)
		size = Vector2(256, 256)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bg := Color(0.028, 0.052, 0.04, 1.0)
		var g := Color("6eff9a")
		var c := Color("5be2ff")
		var amb := Color("ffd25a")
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		draw_rect(Rect2(Vector2(6, 6), size - Vector2(12, 12)), g * Color(1, 1, 1, 0.45), false, 1.5)

		draw_string(ThemeDB.fallback_font, Vector2(16, 28), "WSO STORES / FLIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, g)
		draw_line(Vector2(14, 36), Vector2(242, 36), g * Color(1, 1, 1, 0.45), 1.0)

		var sel: int = int(data.get("selected_weapon", 0))
		var agm: int = int(data.get("agm_ammo", 2))
		var a2a: int = int(data.get("a2a_ammo", 2))
		var agm_col := amb if sel == 0 else g
		var a2a_col := amb if sel == 1 else g
		var pred_col := amb if sel == 2 else g
		draw_string(ThemeDB.fallback_font, Vector2(16, 58), "%s[1] L-AGM/SDB : %d / 2" % ["> " if sel == 0 else "  ", agm], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, agm_col)
		draw_string(ThemeDB.fallback_font, Vector2(16, 78), "%s[2] POD A2A   : %d / 2" % ["> " if sel == 1 else "  ", a2a], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, a2a_col)
		draw_string(ThemeDB.fallback_font, Vector2(16, 98), "%s[3] PRED FPV  : %d / 2" % ["> " if sel == 2 else "  ", a2a], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pred_col)

		draw_line(Vector2(14, 112), Vector2(242, 112), g * Color(1, 1, 1, 0.35), 1.0)
		var spd: float = float(data.get("speed_kmh", 0.0))
		var alt: float = float(data.get("altitude_m", 0.0))
		var hdg: int = roundi(float(data.get("heading_deg", 0.0)))
		var kills: int = int(data.get("kills", 0))
		var assists: int = int(data.get("assists", 0))
		draw_string(ThemeDB.fallback_font, Vector2(16, 136), "SPD: %4.0f KM/H" % spd, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
		draw_string(ThemeDB.fallback_font, Vector2(16, 158), "ALT: %4.0f M" % alt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
		draw_string(ThemeDB.fallback_font, Vector2(16, 180), "HDG: %03d°" % hdg, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
		draw_line(Vector2(14, 198), Vector2(242, 198), g * Color(1, 1, 1, 0.35), 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(16, 224), "CREW K:%d  A:%d" % [kills, assists], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, amb)


# ------------------------------------------------------------------------------
# 3D COCKPIT CONSTRUCTION
# ------------------------------------------------------------------------------

func _ready() -> void:
	_build_rear_cockpit()

func _mat(col: Color, rough: float = 0.6, metal: float = 0.25, emission: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emit_e
	return m

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, r: float, h: float, pos: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _make_mfd_viewport(canvas: Control, vp_size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = vp_size
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.transparent_bg = false
	vp.add_child(canvas)
	add_child(vp)
	return vp

func _add_mfd_screen(parent: Node3D, w: float, h: float, pos: Vector3, rot_deg: Vector3, vp: SubViewport, bezel_mat: Material, btn_mat: Material) -> void:
	# Group bezel, screen, and OSB buttons under one rotated holder so angled side MFDs never Z-fight or clip!
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees = rot_deg
	parent.add_child(holder)

	# Outer dark bezel cleanly behind display plane in local -Z
	_add_box(holder, Vector3(w + 0.055, h + 0.055, 0.026), Vector3(0.0, 0.0, -0.017), Vector3.ZERO, bezel_mat)

	# Emissive display plane cleanly in front of bezel in local +Z
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = vp.get_texture()
	smat.emission_enabled = true
	smat.emission_texture = vp.get_texture()
	smat.emission_energy_multiplier = 1.25
	smat.roughness = 0.2
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var screen := MeshInstance3D.new()
	screen.mesh = quad
	screen.material_override = smat
	screen.position = Vector3(0.0, 0.0, 0.004)
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(screen)

	# Tactical OSB bezel buttons (4 per edge)
	for i in 4:
		var t: float = -0.36 + float(i) * 0.24
		_add_box(holder, Vector3(0.016, 0.012, 0.012), Vector3(t * w, h * 0.5 + 0.016, 0.004), Vector3.ZERO, btn_mat)
		_add_box(holder, Vector3(0.016, 0.012, 0.012), Vector3(t * w, -h * 0.5 - 0.016, 0.004), Vector3.ZERO, btn_mat)
		_add_box(holder, Vector3(0.012, 0.016, 0.012), Vector3(-w * 0.5 - 0.016, t * h, 0.004), Vector3.ZERO, btn_mat)
		_add_box(holder, Vector3(0.012, 0.016, 0.012), Vector3(w * 0.5 + 0.016, t * h, 0.004), Vector3.ZERO, btn_mat)

func _add_curved_tube(parent: Node3D, pts: PackedVector3Array, rx: float, ry: float, radial_segs: int, mat: Material) -> MeshInstance3D:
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
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _build_pilot_helmet(parent: Node3D) -> void:
	# Sculpted multi-part HGU-55/P fighter pilot helmet (shell, visor housing, tinted visor, O2 mask & hose)
	var shell_mat := _mat(Color(0.24, 0.27, 0.25), 0.34, 0.22)
	var stripe_mat := _mat(Color(0.86, 0.68, 0.14), 0.28, 0.20)
	var trim_mat := _mat(Color(0.08, 0.09, 0.10), 0.72, 0.20)
	var visor_mat := _mat(Color(0.03, 0.045, 0.06), 0.08, 0.88)
	var mask_mat := _mat(Color(0.10, 0.11, 0.12), 0.78, 0.12)
	var metal_mat := _mat(Color(0.45, 0.48, 0.52), 0.32, 0.80)
	var suit_mat := _mat(Color(0.18, 0.22, 0.17), 0.85, 0.05)

	# Flight-suit shoulders & neck collar beneath helmet (anchor below pivot)
	_add_box(parent, Vector3(0.42, 0.14, 0.22), Vector3(0.0, -0.19, 0.02), Vector3(6, 0, 0), suit_mat)
	_add_cyl(parent, 0.078, 0.10, Vector3(0.0, -0.12, 0.01), Vector3.ZERO, mask_mat)

	# Main contoured HGU-55/P composite shell (slightly elongated front-to-back)
	var dome := MeshInstance3D.new()
	var dome_m := SphereMesh.new()
	dome_m.radius = 0.128
	dome_m.height = 0.256
	dome_m.radial_segments = 24
	dome_m.rings = 14
	dome.mesh = dome_m
	dome.scale = Vector3(0.96, 1.02, 1.08)
	dome.material_override = shell_mat
	parent.add_child(dome)

	# Squadron gold-yellow center crest band along crown (smooth curved ribbon)
	var crest_pts := PackedVector3Array()
	for i in range(13):
		var a: float = lerpf(-0.95, 1.15, float(i) / 12.0)
		crest_pts.append(Vector3(0.0, cos(a) * 0.131, sin(a) * 0.138))
	_add_curved_tube(parent, crest_pts, 0.008, 0.022, 8, stripe_mat)

	# Molded ear-cup bulges & rear nape edge-roll trim
	for sx in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var ear_m := SphereMesh.new()
		ear_m.radius = 0.052
		ear_m.height = 0.104
		ear.mesh = ear_m
		ear.scale = Vector3(0.48, 1.05, 1.15)
		ear.position = Vector3(sx * 0.112, -0.025, 0.005)
		ear.material_override = shell_mat
		parent.add_child(ear)
		# Bayonet O2 mask receiver clip
		_add_box(parent, Vector3(0.018, 0.032, 0.036), Vector3(sx * 0.115, -0.055, -0.055), Vector3(0, sx * 18.0, 0), metal_mat)

	# Rear nape rubber edge roll
	var nape_pts := PackedVector3Array()
	for i in range(13):
		var a: float = lerpf(-1.2, 1.2, float(i) / 12.0)
		nape_pts.append(Vector3(sin(a) * 0.118, -0.088 + absf(a) * 0.012, cos(a) * 0.132))
	_add_curved_tube(parent, nape_pts, 0.014, 0.014, 8, trim_mat)

	# Sculpted brow visor housing + center slide lock rail (facing forward -Z)
	var brow := MeshInstance3D.new()
	var brow_m := SphereMesh.new()
	brow_m.radius = 0.125
	brow_m.height = 0.25
	brow.mesh = brow_m
	brow.scale = Vector3(0.95, 0.54, 0.72)
	brow.position = Vector3(0.0, 0.058, -0.058)
	brow.rotation_degrees = Vector3(16, 0, 0)
	brow.material_override = trim_mat
	parent.add_child(brow)
	_add_box(parent, Vector3(0.022, 0.045, 0.018), Vector3(0.0, 0.072, -0.145), Vector3(22, 0, 0), metal_mat)

	# Tinted curved polycarbonate visor wrapping the front face
	var visor := MeshInstance3D.new()
	var vis_m := CylinderMesh.new()
	vis_m.top_radius = 0.118
	vis_m.bottom_radius = 0.112
	vis_m.height = 0.078
	vis_m.radial_segments = 20
	visor.mesh = vis_m
	visor.position = Vector3(0.0, 0.008, -0.028)
	visor.scale = Vector3(0.96, 1.0, 1.06)
	visor.material_override = visor_mat
	parent.add_child(visor)

	# MBU-20/P Oxygen Mask (tapered snout under visor) + corrugated breathing hose
	var mask_cone := MeshInstance3D.new()
	var mc := CylinderMesh.new()
	mc.top_radius = 0.036
	mc.bottom_radius = 0.068
	mc.height = 0.095
	mc.radial_segments = 14
	mask_cone.mesh = mc
	mask_cone.position = Vector3(0.0, -0.062, -0.115)
	mask_cone.rotation_degrees = Vector3(-72, 0, 0)
	mask_cone.material_override = mask_mat
	parent.add_child(mask_cone)
	# Valve cap on mask tip
	_add_cyl(parent, 0.027, 0.022, Vector3(0.0, -0.076, -0.160), Vector3(-72, 0, 0), metal_mat)
	# Corrugated O2 breathing hose curving down from mask to chest harness
	var hose_pts := PackedVector3Array([
		Vector3(0.0, -0.088, -0.155),
		Vector3(0.035, -0.135, -0.145),
		Vector3(0.072, -0.175, -0.110),
		Vector3(0.095, -0.215, -0.060),
	])
	_add_curved_tube(parent, hose_pts, 0.016, 0.016, 10, mask_mat)

func _build_rear_cockpit() -> void:
	var dark_metal := _mat(Color(0.075, 0.085, 0.095), 0.55, 0.35)
	var console_mat := _mat(Color(0.055, 0.062, 0.07), 0.72, 0.2)
	var bezel_mat := _mat(Color(0.11, 0.125, 0.14), 0.45, 0.45)
	var btn_mat := _mat(Color(0.22, 0.25, 0.27), 0.4, 0.3, Color("44ff88"), 0.25)
	var grab_mat := _mat(Color(0.04, 0.045, 0.05), 0.38, 0.55)
	var canopy_frame := _mat(Color(0.09, 0.10, 0.115), 0.38, 0.55)
	var rivet_mat := _mat(Color(0.32, 0.35, 0.38), 0.3, 0.8)

	# Cockpit tub & side sills around WSO eye (0, 1.62, 1.38)
	_add_box(self, Vector3(1.18, 0.06, 1.85), Vector3(0.0, 0.82, 0.75), Vector3.ZERO, console_mat)
	_add_box(self, Vector3(0.12, 0.58, 1.85), Vector3(-0.56, 1.12, 0.75), Vector3(0, 0, -6), dark_metal)
	_add_box(self, Vector3(0.12, 0.58, 1.85), Vector3(0.56, 1.12, 0.75), Vector3(0, 0, 6), dark_metal)

	# Forward glare shield & angled WSO instrument bulkhead (cleanly behind all 4 MFD bezels!)
	_add_box(self, Vector3(0.96, 0.54, 0.26), Vector3(0.0, 1.14, 0.56), Vector3(-12, 0, 0), console_mat)
	# Sloped outer glare-shield cheeks & top sun-hood strictly outside Upper & Center MFD bezels
	_add_box(self, Vector3(0.28, 0.042, 0.24), Vector3(-0.32, 1.41, 0.56), Vector3(-10, 0, 26), dark_metal)
	_add_box(self, Vector3(0.28, 0.042, 0.24), Vector3(0.32, 1.41, 0.56), Vector3(-10, 0, -26), dark_metal)
	_add_box(self, Vector3(0.30, 0.028, 0.18), Vector3(0.0, 1.608, 0.65), Vector3(-8, 0, 0), dark_metal)

	# Dual smooth curved matte-black canopy grab handles positioned cleanly OUTSIDE the MFD bezels
	for sx in [-1.0, 1.0]:
		var g_pts := PackedVector3Array()
		for i in range(11):
			var t: float = float(i) / 10.0
			var hx: float = sx * lerpf(0.37, 0.51, t)
			var hy: float = lerpf(1.44, 1.32, t) + sin(t * PI) * 0.032
			var hz: float = lerpf(0.70, 0.84, t) + sin(t * PI) * 0.028
			g_pts.append(Vector3(hx, hy, hz))
		_add_curved_tube(self, g_pts, 0.014, 0.014, 10, grab_mat)
		_add_cyl(self, 0.022, 0.018, g_pts[0], Vector3(90, 0, 0), rivet_mat)
		_add_cyl(self, 0.022, 0.018, g_pts[g_pts.size() - 1], Vector3(90, 0, 0), rivet_mat)

	# Create 4 live SubViewport MFDs
	upper_canvas = WSOUpperCanvas.new()
	upper_vp = _make_mfd_viewport(upper_canvas, Vector2i(256, 256))
	center_canvas = WSOCenterCanvas.new()
	center_vp = _make_mfd_viewport(center_canvas, Vector2i(320, 320))
	left_canvas = WSOLeftCanvas.new()
	left_vp = _make_mfd_viewport(left_canvas, Vector2i(256, 256))
	right_canvas = WSORightCanvas.new()
	right_vp = _make_mfd_viewport(right_canvas, Vector2i(256, 256))

	# Upper tactical MFD (just below pilot's helmet, completely unobstructed!)
	_add_mfd_screen(self, 0.21, 0.21, Vector3(0.0, 1.46, 0.72), Vector3(-10, 0, 0), upper_vp, bezel_mat, btn_mat)
	# Large center TGP MFD (completely unobstructed!)
	_add_mfd_screen(self, 0.26, 0.24, Vector3(0.0, 1.19, 0.74), Vector3(-14, 0, 0), center_vp, bezel_mat, btn_mat)
	# Left RWR / Countermeasures MFD
	_add_mfd_screen(self, 0.20, 0.20, Vector3(-0.29, 1.18, 0.77), Vector3(-14, 18, 0), left_vp, bezel_mat, btn_mat)
	# Right Stores / Telemetry MFD
	_add_mfd_screen(self, 0.20, 0.20, Vector3(0.29, 1.18, 0.77), Vector3(-14, -18, 0), right_vp, bezel_mat, btn_mat)

	# Pilot ejection seat headrest + continuous smooth extruded metallic hoop ahead of WSO
	var seat_mat := _mat(Color(0.08, 0.09, 0.10), 0.75, 0.2)
	var hoop_mat := _mat(Color(0.20, 0.22, 0.25), 0.32, 0.74)
	var eject_y := _mat(Color(0.92, 0.76, 0.10), 0.40, 0.15)
	_add_box(self, Vector3(0.36, 0.42, 0.14), Vector3(0.0, 1.38, 0.30), Vector3(8, 0, 0), seat_mat)
	# Continuous 24-segment extruded ejection seat arch tube (replaces 9 disconnected boxes!)
	var hoop_pts := PackedVector3Array()
	for i in range(25):
		var ang: float = lerpf(-1.38, 1.38, float(i) / 24.0)
		hoop_pts.append(Vector3(sin(ang) * 0.23, 1.56 + cos(ang) * 0.23, 0.28))
	_add_curved_tube(self, hoop_pts, 0.016, 0.022, 12, hoop_mat)
	# Overhead face-curtain ejection pull-handle loop at top of seat hoop
	var pull_pts := PackedVector3Array()
	for i in range(13):
		var a: float = lerpf(-1.1, 1.1, float(i) / 12.0)
		pull_pts.append(Vector3(sin(a) * 0.055, 1.795 + cos(a) * 0.030, 0.29))
	_add_curved_tube(self, pull_pts, 0.008, 0.008, 8, eject_y)

	# Sculpted multi-part HGU-55/P pilot helmet visible above upper MFD!
	pilot_helmet_pivot = Node3D.new()
	pilot_helmet_pivot.position = Vector3(0.0, 1.62, 0.14)
	add_child(pilot_helmet_pivot)
	_build_pilot_helmet(pilot_helmet_pivot)

	# Continuous smooth extruded canopy bow arch (replaces 14 disconnected boxes!)
	var arch_pts := PackedVector3Array()
	var inner_pts := PackedVector3Array()
	var arch_segs := 32
	for i in range(arch_segs + 1):
		var t: float = float(i) / float(arch_segs)
		var ang: float = lerpf(-1.46, 1.46, t)
		var ax: float = sin(ang) * 0.62
		var ay: float = 1.42 + cos(ang) * 0.64
		arch_pts.append(Vector3(ax, ay, 0.88))
		inner_pts.append(Vector3(sin(ang) * 0.59, 1.42 + cos(ang) * 0.61, 0.905))
		if i % 4 == 0 and i > 0 and i < arch_segs:
			_add_cyl(self, 0.007, 0.012, Vector3(sin(ang) * 0.595, 1.42 + cos(ang) * 0.615, 0.916), Vector3(90, 0, 0), rivet_mat)
	_add_curved_tube(self, arch_pts, 0.028, 0.036, 14, canopy_frame)
	_add_curved_tube(self, inner_pts, 0.010, 0.014, 10, dark_metal)

	# Side canopy rails sweeping forward
	_add_box(self, Vector3(0.055, 0.055, 1.90), Vector3(-0.60, 1.38, 0.65), Vector3(0, 2, 0), canopy_frame)
	_add_box(self, Vector3(0.055, 0.055, 1.90), Vector3(0.60, 1.38, 0.65), Vector3(0, -2, 0), canopy_frame)

	# Subtle warm green cockpit instrument fill light
	var light := OmniLight3D.new()
	light.light_color = Color("88ffaa")
	light.light_energy = 0.45
	light.omni_range = 1.8
	light.position = Vector3(0.0, 1.52, 1.05)
	add_child(light)
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func update_wso_cockpit(data: Dictionary, delta: float) -> void:
	_time_elapsed += delta
	# Subtle pilot helmet head movement synced to roll/pitch
	if pilot_helmet_pivot:
		var roll_deg: float = clampf(float(data.get("roll_deg", 0.0)), -45.0, 45.0)
		var pitch_deg: float = clampf(float(data.get("pitch_deg", 0.0)), -30.0, 30.0)
		pilot_helmet_pivot.rotation_degrees = Vector3(
			clampf(pitch_deg * 0.18, -10.0, 10.0),
			sin(_time_elapsed * 0.9) * 8.0 - roll_deg * 0.25,
			-roll_deg * 0.12
		)
	_mfd_accum += delta
	var mfd_interval := 0.05 if OS.has_feature("web") else 0.033
	if _mfd_accum < mfd_interval:
		return
	_mfd_accum = 0.0
	# Stagger-render 1 lightweight 2D SubViewport per tick instead of 4 full viewports every frame (huge WebGL 2 FPS boost!)
	var pairs := [
		[upper_canvas, upper_vp],
		[center_canvas, center_vp],
		[left_canvas, left_vp],
		[right_canvas, right_vp],
	]
	var p: Array = pairs[_mfd_rr_idx % 4]
	_mfd_rr_idx = (_mfd_rr_idx + 1) % 4
	if p[0] and p[1]:
		p[0].data = data
		p[0].queue_redraw()
		(p[1] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
