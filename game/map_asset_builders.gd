class_name MapAssetBuilders
extends RefCounted

# ==============================================================================
# HIGH-DETAIL PROCEDURAL PBR MAP & ENVIRONMENT ASSET BUILDERS
# (game/map_asset_builders.gd)
# Carriers, Suspension Bridges, Floating Bridges, Alpine Dam & Powerhouse,
# Textured Runways/Hangars/ATC Towers, Offshore Oil Rigs, Port of Seattle,
# Seattle Hero Skyscrapers & Highways, Alpine Observatories, Retaining Plinths.
# ==============================================================================

const WATERFALL_SHADER = preload("res://shaders/waterfall.gdshader")
const SMOKE_PUFF_SHADER = preload("res://shaders/smoke_puff.gdshader")
const TOWER_SHADER = preload("res://shaders/tower_glass.gdshader")
const TreeProtos = preload("res://tree_prototypes.gd")
const FA18_SCENE_PATH := "res://planes/fa18f.glb"

static var _runway_mat_cache: StandardMaterial3D = null
static var _highway_mat_cache: StandardMaterial3D = null
static var _fa18_scene_cache: PackedScene = null
static var _fa18_loaded: bool = false

# ------------------------------------------------------------------------------
# LOW-LEVEL GEOMETRY & MATERIAL HELPERS
# ------------------------------------------------------------------------------
static func _mat(col: Color, rough: float = 0.72, metal: float = 0.10, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m

static func _vcol_mat(rough: float = 0.68, metal: float = 0.18) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_BACK
	return m

static func _add_box_col(parent: Node3D, pos: Vector3, size: Vector3, rot_y: float = 0.0) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos
	sb.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)

static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	st.set_normal(n.normalized())
	st.set_color(col)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_add_tri(st, a, b, c, col)
	_add_tri(st, a, c, d, col)

static func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))), pos)

static func _add_box(st: SurfaceTool, xform: Transform3D, size: Vector3, col: Color, top_col: Color = Color(-1, 0, 0)) -> void:
	var h := size * 0.5
	var p := [
		xform * Vector3(-h.x, -h.y, -h.z), xform * Vector3( h.x, -h.y, -h.z),
		xform * Vector3( h.x, -h.y,  h.z), xform * Vector3(-h.x, -h.y,  h.z),
		xform * Vector3(-h.x,  h.y, -h.z), xform * Vector3( h.x,  h.y, -h.z),
		xform * Vector3( h.x,  h.y,  h.z), xform * Vector3(-h.x,  h.y,  h.z),
	]
	var tc := top_col if top_col.r >= 0.0 else col.lightened(0.06)
	var sc := col.darkened(0.05)
	_add_quad(st, p[4], p[5], p[6], p[7], tc)
	_add_quad(st, p[3], p[2], p[1], p[0], col.darkened(0.18))
	_add_quad(st, p[3], p[7], p[6], p[2], col)
	_add_quad(st, p[1], p[5], p[4], p[0], col)
	_add_quad(st, p[2], p[6], p[5], p[1], sc)
	_add_quad(st, p[0], p[4], p[7], p[3], sc)

static func _add_frustum(st: SurfaceTool, xform: Transform3D, bot_sz: Vector2, top_sz: Vector2, h: float, col: Color, top_col: Color = Color(-1, 0, 0)) -> void:
	var bx := bot_sz.x * 0.5; var bz := bot_sz.y * 0.5
	var tx := top_sz.x * 0.5; var tz := top_sz.y * 0.5
	var p := [
		xform * Vector3(-bx, 0.0, -bz), xform * Vector3( bx, 0.0, -bz),
		xform * Vector3( bx, 0.0,  bz), xform * Vector3(-bx, 0.0,  bz),
		xform * Vector3(-tx, h,   -tz), xform * Vector3( tx, h,   -tz),
		xform * Vector3( tx, h,    tz), xform * Vector3(-tx, h,    tz),
	]
	var tc := top_col if top_col.r >= 0.0 else col.lightened(0.06)
	var sc := col.darkened(0.06)
	_add_quad(st, p[4], p[5], p[6], p[7], tc)
	_add_quad(st, p[3], p[2], p[1], p[0], col.darkened(0.2))
	_add_quad(st, p[3], p[7], p[6], p[2], col)
	_add_quad(st, p[1], p[5], p[4], p[0], col)
	_add_quad(st, p[2], p[6], p[5], p[1], sc)
	_add_quad(st, p[0], p[4], p[7], p[3], sc)

static func _add_cyl(st: SurfaceTool, xform: Transform3D, r_bot: float, r_top: float, h: float, segs: int, col: Color, cap_t: bool = true, cap_b: bool = false) -> void:
	var hh := h * 0.5
	var tc := xform * Vector3(0.0, hh, 0.0)
	var bc := xform * Vector3(0.0, -hh, 0.0)
	var tcol := col.lightened(0.08)
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := xform * Vector3(cos(a0) * r_bot, -hh, sin(a0) * r_bot)
		var b1 := xform * Vector3(cos(a1) * r_bot, -hh, sin(a1) * r_bot)
		var t0 := xform * Vector3(cos(a0) * r_top,  hh, sin(a0) * r_top)
		var t1 := xform * Vector3(cos(a1) * r_top,  hh, sin(a1) * r_top)
		_add_quad(st, b0, b1, t1, t0, col)
		if cap_t and r_top > 0.001:
			_add_tri(st, tc, t0, t1, tcol)
		if cap_b and r_bot > 0.001:
			_add_tri(st, bc, b1, b0, col.darkened(0.18))

static func _add_beam(st: SurfaceTool, p0: Vector3, p1: Vector3, thickness: float, col: Color) -> void:
	var d := p1 - p0
	var length := d.length()
	if length < 0.005:
		return
	var up := d / length
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var right := up.cross(ref).normalized()
	var fwd := right.cross(up).normalized()
	_add_box(st, Transform3D(Basis(right, up, fwd), (p0 + p1) * 0.5), Vector3(thickness, length, thickness), col)

static func _add_dome(st: SurfaceTool, xform: Transform3D, r: float, h: float, lat: int, lon: int, col: Color) -> void:
	for la in range(lat):
		var p0 := (PI * 0.5) * float(la) / float(lat)
		var p1 := (PI * 0.5) * float(la + 1) / float(lat)
		var r0 := cos(p0) * r; var y0 := sin(p0) * h
		var r1 := cos(p1) * r; var y1 := sin(p1) * h
		var cb := col.lightened(0.05 * float(la) / float(lat))
		for lo in range(lon):
			var a0 := TAU * float(lo) / float(lon)
			var a1 := TAU * float(lo + 1) / float(lon)
			var v00 := xform * Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var v10 := xform * Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var v01 := xform * Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var v11 := xform * Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			if la == lat - 1:
				_add_tri(st, v00, v10, v01, cb)
			else:
				_add_quad(st, v00, v10, v11, v01, cb)

static func _commit_mesh(parent: Node3D, st: SurfaceTool, mat: Material, node_name: String = "Mesh") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi

# ------------------------------------------------------------------------------
# PROCEDURAL UV-MAPPED PAVEMENT TEXTURES (RUNWAY & MULTI-LANE HIGHWAY)
# ------------------------------------------------------------------------------
static func get_runway_material() -> StandardMaterial3D:
	if _runway_mat_cache != null:
		return _runway_mat_cache
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4041
	for y in range(h):
		var v := float(y) / float(h - 1)
		var end_d := minf(v, 1.0 - v) # 0 at both runway thresholds, 0.5 at middle
		for x in range(w):
			var u := float(x) / float(w - 1)
			var grain := rng.randf_range(-0.022, 0.022)
			var base := Color(0.165 + grain, 0.172 + grain, 0.185 + grain)
			# Subtle wheel-track wear & dark rubber touchdown skid marks near both ends
			var center_dist := absf(u - 0.5)
			if end_d > 0.075 and end_d < 0.25 and center_dist < 0.24:
				var skid_z := sin(clampf((end_d - 0.075) / 0.175, 0.0, 1.0) * PI)
				var skid_x := clampf(1.0 - center_dist / 0.24, 0.0, 1.0)
				var streak := 0.55 + 0.45 * sin(u * 160.0)
				base = base.darkened(0.46 * skid_z * skid_x * streak)
			# Solid white edge stripes
			if (u > 0.035 and u < 0.062) or (u > 0.938 and u < 0.965):
				if end_d > 0.025:
					base = Color(0.88, 0.88, 0.85)
			# Yellow blast-pad chevrons at very ends
			if end_d <= 0.024:
				var ch_v := absf(fmod(u * 6.0 + end_d * 24.0, 1.0) - 0.5)
				if ch_v < 0.12 and u > 0.08 and u < 0.92:
					base = Color(0.88, 0.72, 0.16)
			# Threshold piano keys (both ends)
			if end_d > 0.032 and end_d < 0.072:
				var stripe_slot := fmod(u * 14.0, 1.0)
				if stripe_slot > 0.28 and stripe_slot < 0.72 and u > 0.08 and u < 0.92 and absf(u - 0.5) > 0.04:
					base = Color(0.92, 0.92, 0.89)
			# Aiming point heavy white blocks
			if end_d > 0.125 and end_d < 0.165:
				if (u > 0.17 and u < 0.30) or (u > 0.70 and u < 0.83):
					base = Color(0.90, 0.90, 0.88)
			# Touchdown zone bars
			if (end_d > 0.092 and end_d < 0.112) or (end_d > 0.185 and end_d < 0.205):
				if (u > 0.21 and u < 0.28) or (u > 0.72 and u < 0.79):
					base = Color(0.88, 0.88, 0.86)
			# Dashed centerline
			if absf(u - 0.5) < 0.014 and end_d > 0.085:
				if fmod(v * 22.0, 1.0) < 0.54:
					base = Color(0.92, 0.92, 0.88)
			img.set_pixel(x, y, base)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.84
	m.metallic = 0.04
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_runway_mat_cache = m
	return m

static func get_highway_material() -> StandardMaterial3D:
	if _highway_mat_cache != null:
		return _highway_mat_cache
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8082
	for y in range(h):
		var v := float(y) / float(h - 1)
		for x in range(w):
			var u := float(x) / float(w - 1)
			var g := rng.randf_range(-0.018, 0.018)
			var base := Color(0.18 + g, 0.19 + g, 0.21 + g)
			# Concrete outer shoulders
			if u < 0.075 or u > 0.925:
				base = Color(0.50 + g, 0.51 + g, 0.50 + g)
			# Solid white edge lines
			elif (u >= 0.075 and u < 0.10) or (u > 0.90 and u <= 0.925):
				base = Color(0.90, 0.90, 0.88)
			# Double yellow center divider
			elif (u > 0.470 and u < 0.490) or (u > 0.510 and u < 0.530):
				base = Color(0.92, 0.74, 0.16)
			# White dashed lane dividers (2 lanes per direction)
			elif (absf(u - 0.285) < 0.012 or absf(u - 0.715) < 0.012):
				if fmod(v * 4.0, 1.0) < 0.45:
					base = Color(0.90, 0.90, 0.88)
			img.set_pixel(x, y, base)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.84
	m.metallic = 0.04
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_highway_mat_cache = m
	return m

static func _get_fa18_scene() -> PackedScene:
	if not _fa18_loaded:
		_fa18_loaded = true
		if ResourceLoader.exists(FA18_SCENE_PATH):
			_fa18_scene_cache = load(FA18_SCENE_PATH) as PackedScene
	return _fa18_scene_cache

# ==============================================================================
# #2 ARCHIPELAGO AIRCRAFT CARRIER (FLARED HULL + ANGLED DECK + REAL F/A-18Fs)
# ==============================================================================
static func build_aircraft_carrier(parent: Node3D, pos: Vector3, rot_y: float, hull_num: int = 76) -> Node3D:
	var root := Node3D.new()
	root.name = "AircraftCarrier_%d" % hull_num
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hull_grey := Color(0.42, 0.46, 0.51)
	var hull_dark := Color(0.30, 0.34, 0.39)
	var hull_red := Color(0.56, 0.16, 0.13)
	var boot_blk := Color(0.14, 0.15, 0.17)
	var deck_col := Color(0.17, 0.18, 0.21)
	var stripe_w := Color(0.93, 0.94, 0.95)
	var stripe_y := Color(0.95, 0.78, 0.16)
	var stripe_r := Color(0.84, 0.20, 0.16)
	var super_lt := Color(0.54, 0.58, 0.63)
	var glass := Color(0.09, 0.17, 0.24)
	var radar_w := Color(0.90, 0.92, 0.94)
	var foam := Color(0.85, 0.94, 0.98)

	# --- FLARED MULTI-STATION CARRIER HULL (bow = -Z at -162, stern = +Z at +158) ---
	# [z, half_keel, half_wl, half_upper_port, half_upper_stbd]
	var stations := [
		[-162.0,  0.5,  1.2, 16.0, 16.0],
		[-136.0,  9.5, 13.5, 22.0, 22.0],
		[ -90.0, 18.0, 21.5, 28.0, 27.0],
		[ -35.0, 20.5, 23.0, 38.0, 29.0],
		[  35.0, 20.5, 23.0, 39.0, 29.0],
		[ 105.0, 18.0, 21.0, 34.0, 27.0],
		[ 158.0, 14.0, 17.5, 25.0, 25.0],
	]
	var y_keel := -4.5
	var y_wl := 2.2
	var y_boot := 3.4
	var y_deck := 22.0

	for si in range(stations.size() - 1):
		var s0: Array = stations[si]
		var s1: Array = stations[si + 1]
		var z0: float = s0[0]; var z1: float = s1[0]
		# Red waterline lower hull
		_add_quad(st, Vector3(-s1[1], y_keel, z1), Vector3(-s0[1], y_keel, z0), Vector3(-s0[2], y_wl, z0), Vector3(-s1[2], y_wl, z1), hull_red)
		_add_quad(st, Vector3( s0[1], y_keel, z0), Vector3( s1[1], y_keel, z1), Vector3( s1[2], y_wl, z1), Vector3( s0[2], y_wl, z0), hull_red)
		# Dark boot stripe
		_add_quad(st, Vector3(-s1[2], y_wl, z1), Vector3(-s0[2], y_wl, z0), Vector3(-s0[2], y_boot, z0), Vector3(-s1[2], y_boot, z1), boot_blk)
		_add_quad(st, Vector3( s0[2], y_wl, z0), Vector3( s1[2], y_wl, z1), Vector3( s1[2], y_boot, z1), Vector3( s0[2], y_boot, z0), boot_blk)
		# Flared grey hull up to flight deck overhang
		_add_quad(st, Vector3(-s1[2], y_boot, z1), Vector3(-s0[2], y_boot, z0), Vector3(-s0[3], y_deck, z0), Vector3(-s1[3], y_deck, z1), hull_grey.darkened(0.05))
		_add_quad(st, Vector3( s0[2], y_boot, z0), Vector3( s1[2], y_boot, z1), Vector3( s1[4], y_deck, z1), Vector3( s0[4], y_deck, z0), hull_grey)
		# Flight deck slab (2m thick, top at y = 24.0)
		_add_quad(st, Vector3(-s1[3], y_deck, z1), Vector3(-s0[3], y_deck, z0), Vector3(-s0[3], y_deck + 2.0, z0), Vector3(-s1[3], y_deck + 2.0, z1), hull_dark)
		_add_quad(st, Vector3( s0[4], y_deck, z0), Vector3( s1[4], y_deck, z1), Vector3( s1[4], y_deck + 2.0, z1), Vector3( s0[4], y_deck + 2.0, z0), hull_dark)
		_add_quad(st, Vector3(-s0[3], y_deck + 2.0, z0), Vector3(s0[4], y_deck + 2.0, z0), Vector3(s1[4], y_deck + 2.0, z1), Vector3(-s1[3], y_deck + 2.0, z1), deck_col)
		# Waterline foam collar
		for sgn in [-1.0, 1.0]:
			var in0 := Vector3(sgn * float(s0[2]), 0.25, z0); var in1 := Vector3(sgn * float(s1[2]), 0.25, z1)
			var out0 := Vector3(sgn * (float(s0[2]) + 3.5), 0.25, z0); var out1 := Vector3(sgn * (float(s1[2]) + 3.5), 0.25, z1)
			if sgn > 0.0:
				_add_quad(st, in0, out0, out1, in1, foam)
			else:
				_add_quad(st, out0, in0, in1, out1, foam)

	# Bow & Stern vertical closures
	var sf: Array = stations[0]; var sl: Array = stations[stations.size() - 1]
	_add_quad(st, Vector3(-sf[3], y_deck, sf[0]), Vector3(sf[4], y_deck, sf[0]), Vector3(sf[4], y_deck + 2.0, sf[0]), Vector3(-sf[3], y_deck + 2.0, sf[0]), hull_dark)
	_add_quad(st, Vector3(-sl[2], y_wl, sl[0]), Vector3(sl[2], y_wl, sl[0]), Vector3(sl[4], y_deck + 2.0, sl[0]), Vector3(-sl[3], y_deck + 2.0, sl[0]), hull_dark)

	# --- FLIGHT DECK DETAILS (y = 24.05..24.25) ---
	var dy := 24.08
	# 3 Deck-edge aircraft elevators (2 starboard, 1 port) with hazard striping
	for elev in [Vector3(31.0, 23.2, -52.0), Vector3(31.0, 23.2, 86.0), Vector3(-37.0, 23.2, 95.0)]:
		_add_box(st, _xf(elev), Vector3(13.0, 1.8, 22.0), hull_dark, deck_col.lightened(0.05))
		_add_box(st, _xf(elev + Vector3(0.0, 0.96, -10.8)), Vector3(12.6, 0.12, 0.55), stripe_y)
		_add_box(st, _xf(elev + Vector3(0.0, 0.96,  10.8)), Vector3(12.6, 0.12, 0.55), stripe_y)

	# Angled landing runway markings (9 deg port angle)
	var ang_xf := _xf(Vector3(-11.0, dy, 26.0), Vector3(0.0, 9.0, 0.0))
	for zi in range(-95, 100, 16):
		_add_box(st, ang_xf * _xf(Vector3(0.0, 0.04, float(zi))), Vector3(1.1, 0.08, 9.5), stripe_w)
	for sx in [-12.5, 12.5]:
		_add_box(st, ang_xf * _xf(Vector3(sx, 0.04, 0.0)), Vector3(0.75, 0.08, 206.0), stripe_w)
		_add_box(st, ang_xf * _xf(Vector3(sx * 1.07, 0.04, 0.0)), Vector3(0.45, 0.08, 206.0), stripe_r)
	# 4 Arresting wires across aft landing zone
	for awz in [38.0, 50.0, 62.0, 74.0]:
		_add_box(st, ang_xf * _xf(Vector3(0.0, 0.10, awz)), Vector3(24.0, 0.14, 0.35), Color(0.48, 0.50, 0.52))

	# 4 Catapult tracks + raised Jet Blast Deflectors (JBDs)
	for cat_x in [-7.5, 9.5]:
		_add_box(st, _xf(Vector3(cat_x, dy + 0.03, -98.0)), Vector3(0.85, 0.10, 98.0), Color(0.42, 0.44, 0.47))
		_add_box(st, _xf(Vector3(cat_x, dy + 0.05, -98.0)), Vector3(0.28, 0.12, 98.0), stripe_y)
		# Raised angled JBD behind bow catapult
		_add_box(st, _xf(Vector3(cat_x, dy + 1.05, -45.0), Vector3(-28.0, 0.0, 0.0)), Vector3(8.5, 0.45, 3.6), hull_grey, stripe_y)
	# Waist catapult track + JBD
	_add_box(st, ang_xf * _xf(Vector3(-5.5, 0.05, -52.0)), Vector3(0.8, 0.10, 82.0), Color(0.42, 0.44, 0.47))
	_add_box(st, ang_xf * _xf(Vector3(-5.5, 1.0, -8.0), Vector3(-28.0, 0.0, 0.0)), Vector3(7.5, 0.4, 3.2), hull_grey, stripe_y)

	# Bow hull number block ("76" / "68" crisp white deck marking)
	_add_box(st, _xf(Vector3(1.5, dy + 0.06, -148.0)), Vector3(11.0, 0.10, 1.4), stripe_w)
	_add_box(st, _xf(Vector3(-4.0, dy + 0.06, -142.0)), Vector3(1.6, 0.10, 12.0), stripe_w)
	_add_box(st, _xf(Vector3( 7.0, dy + 0.06, -142.0)), Vector3(1.6, 0.10, 12.0), stripe_w)

	# --- DETAILED BRIDGE ISLAND SUPERSTRUCTURE + LATTICE RADAR MAST ---
	var ix := 22.5
	var iz := 24.0
	_add_frustum(st, _xf(Vector3(ix, 24.0, iz)), Vector2(12.5, 44.0), Vector2(11.0, 40.0), 12.0, super_lt)
	_add_frustum(st, _xf(Vector3(ix, 36.0, iz - 4.0)), Vector2(10.5, 24.0), Vector2(9.2, 20.0), 10.5, super_lt)
	# Navigation Bridge & Pri-Fly recessed wrap-around glass windows
	_add_box(st, _xf(Vector3(ix, 41.0, iz - 15.6)), Vector3(7.6, 1.8, 0.55), glass)
	_add_box(st, _xf(Vector3(ix - 5.1, 41.0, iz - 9.0)), Vector3(0.55, 1.8, 12.0), glass)
	_add_box(st, _xf(Vector3(ix - 5.2, 44.8, iz + 2.0)), Vector3(0.65, 2.2, 8.5), glass) # Pri-Fly overlooking deck
	# Slanted exhaust funnel stack
	_add_frustum(st, _xf(Vector3(ix + 0.5, 36.0, iz + 11.0)), Vector2(6.5, 9.0), Vector2(5.2, 7.2), 11.5, hull_grey, boot_blk)
	# 4-Leg Lattice Radar Mast + Yardarms + Radar Bars + White SATCOM Radomes
	var m_base := Vector3(ix, 46.5, iz - 5.0)
	var mh := 24.0
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in corners:
		_add_beam(st, m_base + Vector3(c.x * 2.4, 0.0, c.y * 2.4), m_base + Vector3(c.x * 0.75, mh, c.y * 0.75), 0.36, hull_grey)
	for lvl in [6.0, 12.0, 18.0, 23.0]:
		var w := lerpf(2.4, 0.75, lvl / mh)
		for ci in range(4):
			var c0: Vector2 = corners[ci]; var c1: Vector2 = corners[(ci + 1) % 4]
			_add_beam(st, m_base + Vector3(c0.x * w, lvl, c0.y * w), m_base + Vector3(c1.x * w, lvl, c1.y * w), 0.24, hull_dark)
	_add_box(st, _xf(m_base + Vector3(0.0, 15.0, 0.0)), Vector3(13.5, 0.45, 0.45), hull_dark)
	_add_box(st, _xf(m_base + Vector3(0.0, mh + 1.2, 0.0), Vector3(0.0, 20.0, 0.0)), Vector3(11.5, 1.8, 0.9), radar_w)
	_add_box(st, _xf(m_base + Vector3(0.0, 18.5, -2.5)), Vector3(5.8, 0.9, 0.7), radar_w)
	# Twin white SATCOM radomes on island roof
	_add_dome(st, _xf(Vector3(ix, 46.6, iz + 4.5)), 2.2, 2.2, 4, 12, radar_w)
	_add_dome(st, _xf(Vector3(ix + 1.2, 46.6, iz - 12.0)), 1.6, 1.6, 4, 10, radar_w)

	_commit_mesh(root, st, _vcol_mat(0.64, 0.24), "CarrierHullMesh")

	# Glowing deck-edge lights + Optical Landing System ("meatball")
	var st_l := SurfaceTool.new()
	st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lz in range(-140, 145, 22):
		_add_box(st_l, _xf(Vector3(-26.0 if absf(lz) > 90 else -35.0, dy + 0.35, float(lz))), Vector3(0.7, 0.5, 0.7), Color(1.0, 0.92, 0.65))
		_add_box(st_l, _xf(Vector3(26.0, dy + 0.35, float(lz))), Vector3(0.7, 0.5, 0.7), Color(1.0, 0.92, 0.65))
	_add_box(st_l, _xf(Vector3(-36.5, dy + 1.8, 52.0)), Vector3(3.2, 1.2, 0.9), Color(1.0, 0.75, 0.20))
	_commit_mesh(root, st_l, _mat(Color(1.0, 0.92, 0.65), 0.3, 0.0, Color(1.0, 0.85, 0.45), 2.4), "CarrierDeckLights")

	# Colliders for hull, deck, and island
	_add_box_col(root, Vector3(0.0, 11.0, 0.0), Vector3(44.0, 22.0, 290.0))
	_add_box_col(root, Vector3(-3.0, 22.8, 0.0), Vector3(68.0, 2.5, 318.0))
	_add_box_col(root, Vector3(ix, 38.0, iz), Vector3(13.0, 32.0, 44.0))

	# --- INSTANCE REAL F/A-18F SUPER HORNET .GLB FIGHTERS PARKED ON DECK ---
	var fa18_scene := _get_fa18_scene()
	if fa18_scene != null:
		# fa18f.glb AABB: size=(18.5, 3.96, 13.11), bottom y=-1.98 -> place at y = 24.0 + 1.98
		var jet_spots := [
			[Vector3(18.0, 25.98, -118.0), -0.45],
			[Vector3(18.5, 25.98,  -92.0), -0.45],
			[Vector3(19.0, 25.98,  -66.0), -0.40],
			[Vector3(18.5, 25.98,   66.0),  0.42],
			[Vector3(18.0, 25.98,   94.0),  0.42],
			[Vector3(16.0, 25.98,  126.0),  0.55],
		]
		for js in jet_spots:
			var jet := fa18_scene.instantiate() as Node3D
			if jet:
				jet.position = js[0]
				jet.rotation.y = float(js[1])
				jet.scale = Vector3.ONE * 0.92
				root.add_child(jet)

	return root

# ==============================================================================
# #3 HIGH-DETAIL SUSPENSION BRIDGE (CATENARY + BACK-STAYS + ABUTMENTS + TRUSS)
# ==============================================================================
static func build_suspension_bridge(
	parent: Node3D,
	p_start: Vector3,
	p_end: Vector3,
	deck_y: float,
	tower_h: float,
	width: float,
	steel_col: Color,
	pier_bottom_y: float,
	bridge_name: String = "SuspensionBridge"
) -> Node3D:
	var mid := (p_start + p_end) * 0.5
	var span_vec := p_end - p_start
	span_vec.y = 0.0
	var length := span_vec.length()
	var yaw := atan2(span_vec.x, span_vec.z)
	var half_l := length * 0.5

	var root := Node3D.new()
	root.name = bridge_name
	root.position = Vector3(mid.x, deck_y, mid.z)
	root.rotation.y = yaw
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var steel_dark := steel_col.darkened(0.18)
	var concrete := Color(0.56, 0.56, 0.54)
	var concrete_dk := Color(0.42, 0.43, 0.42)
	var cable_col := steel_col.lightened(0.12)
	var local_bot := pier_bottom_y - deck_y # negative value reaching deep into canyon/seabed!

	# --- OPEN UNDER-DECK STEEL WARREN TRUSS (fly-under highlight!) ---
	var truss_h := 6.5
	var truss_hw := width * 0.46
	var bays := maxi(16, int(length / 26.0))
	var bay_l := length / float(bays)
	for sx in [-truss_hw, truss_hw]:
		# Bottom & top longitudinal truss chords
		_add_box(st, _xf(Vector3(sx, -truss_h, 0.0)), Vector3(1.1, 1.1, length), steel_dark)
		_add_box(st, _xf(Vector3(sx, -1.2, 0.0)), Vector3(1.1, 1.1, length), steel_col)
		# Diagonal Warren web members
		for bi in range(bays):
			var z0 := -half_l + float(bi) * bay_l
			var z1 := z0 + bay_l
			if bi % 2 == 0:
				_add_beam(st, Vector3(sx, -truss_h, z0), Vector3(sx, -1.2, z1), 0.72, steel_col)
			else:
				_add_beam(st, Vector3(sx, -1.2, z0), Vector3(sx, -truss_h, z1), 0.72, steel_col)
			# Vertical truss post & cross-beam under deck
			_add_beam(st, Vector3(sx, -truss_h, z0), Vector3(sx, -1.2, z0), 0.55, steel_dark)
	for bi in range(0, bays + 1, 2):
		var zb := -half_l + float(bi) * bay_l
		_add_box(st, _xf(Vector3(0.0, -truss_h, zb)), Vector3(truss_hw * 2.0, 0.85, 0.85), steel_dark)

	# Guardrails & raised curbs along both sides
	for sx in [-width * 0.49, width * 0.49]:
		_add_box(st, _xf(Vector3(sx, 1.4, 0.0)), Vector3(0.95, 1.6, length), concrete)
		_add_box(st, _xf(Vector3(sx, 2.75, 0.0)), Vector3(0.55, 0.45, length), steel_col)

	# --- BRACED H-TOWERS + DEEP CONCRETE PIERS (EXTENDING TO pier_bottom_y!) ---
	var tz_pos := length * 0.27
	var pier_top := -truss_h - 1.5
	var pier_h := maxf(18.0, pier_top - local_bot)
	var pier_cy := pier_top - pier_h * 0.5
	var tower_top := tower_h * 0.86

	for tz in [-tz_pos, tz_pos]:
		# Massive stepped concrete foundation pier extending all the way into canyon/water floor
		_add_frustum(st, _xf(Vector3(0.0, local_bot, tz)), Vector2(width * 1.48, 16.0), Vector2(width * 1.24, 11.5), pier_h, concrete_dk, concrete)
		# Twin steel H-tower legs from pier top to tower peak
		var leg_h := tower_top - pier_top
		var leg_cy := pier_top + leg_h * 0.5
		for tx in [-width * 0.54, width * 0.54]:
			_add_box(st, _xf(Vector3(tx, leg_cy, tz)), Vector3(4.6, leg_h, 5.4), steel_col)
			# Decorative art-deco tower cap & saddle
			_add_box(st, _xf(Vector3(tx, tower_top + 1.8, tz)), Vector3(5.6, 3.6, 6.4), steel_dark)
		# Horizontal struts & diagonal X-bracing above deck
		var strut_ys := [tower_top * 0.38, tower_top * 0.66, tower_top * 0.92]
		for sy in strut_ys:
			_add_box(st, _xf(Vector3(0.0, sy, tz)), Vector3(width * 1.12, 3.4, 3.8), steel_col)
		# X-bracing between struts
		for si in range(strut_ys.size() - 1):
			var y_lo: float = strut_ys[si]
			var y_hi: float = strut_ys[si + 1]
			_add_beam(st, Vector3(-width * 0.50, y_lo, tz), Vector3( width * 0.50, y_hi, tz), 1.0, steel_dark)
			_add_beam(st, Vector3( width * 0.50, y_lo, tz), Vector3(-width * 0.50, y_hi, tz), 1.0, steel_dark)
		# Tower colliders
		for tx in [-width * 0.54, width * 0.54]:
			_add_box_col(root, Vector3(tx, leg_cy, tz), Vector3(5.0, leg_h, 6.0))
		_add_box_col(root, Vector3(0.0, tower_top * 0.92, tz), Vector3(width * 1.14, 4.0, 4.4))

	# --- CONCRETE SHORE APPROACH ABUTMENTS & CABLE ANCHORAGES ---
	var abut_h := maxf(24.0, -local_bot + 4.0)
	for end_s in [-1.0, 1.0]:
		var end_f: float = float(end_s)
		var az: float = end_f * (half_l + 10.0)
		_add_frustum(st, _xf(Vector3(0.0, local_bot, az)), Vector2(width * 1.55, 28.0), Vector2(width * 1.25, 22.0), abut_h, concrete_dk, concrete)
		# Twin cable anchorage blocks on either side of roadway
		for sx in [-width * 0.54, width * 0.54]:
			_add_box(st, _xf(Vector3(float(sx), 4.5, end_f * (half_l + 6.0))), Vector3(5.5, 9.5, 14.0), concrete)

	# --- SMOOTH MULTI-SEGMENT CURVED CATENARY MAIN CABLES + BACK-STAY CABLES ---
	var main_steps := 24
	var back_steps := 10
	for side in [-width * 0.54, width * 0.54]:
		var side_f: float = float(side)
		# Center span catenary (-tz_pos .. +tz_pos)
		for si in range(main_steps):
			var f0 := float(si) / float(main_steps)
			var f1 := float(si + 1) / float(main_steps)
			var z0 := lerpf(-tz_pos, tz_pos, f0)
			var z1 := lerpf(-tz_pos, tz_pos, f1)
			var y0 := lerpf(7.5, tower_top + 1.5, pow((f0 - 0.5) * 2.0, 2.0))
			var y1 := lerpf(7.5, tower_top + 1.5, pow((f1 - 0.5) * 2.0, 2.0))
			_add_beam(st, Vector3(side_f, y0, z0), Vector3(side_f, y1, z1), 1.35, cable_col)
			if si > 0 and si % 2 == 0:
				_add_beam(st, Vector3(side_f, 1.2, z0), Vector3(side_f, y0, z0), 0.50, steel_dark)
		# Anchored back-stay cables from both tower tops to shore anchorages
		for end_s in [-1.0, 1.0]:
			var end_f: float = float(end_s)
			var z_t: float = end_f * tz_pos
			var z_a: float = end_f * (half_l + 6.0)
			for bi in range(back_steps):
				var f0 := float(bi) / float(back_steps)
				var f1 := float(bi + 1) / float(back_steps)
				var z0 := lerpf(z_t, z_a, f0)
				var z1 := lerpf(z_t, z_a, f1)
				var y0 := lerpf(tower_top + 1.5, 6.5, pow(f0, 0.78))
				var y1 := lerpf(tower_top + 1.5, 6.5, pow(f1, 0.78))
				_add_beam(st, Vector3(side_f, y0, z0), Vector3(side_f, y1, z1), 1.35, cable_col)
				if bi > 0 and bi < back_steps - 1 and bi % 2 == 0:
					_add_beam(st, Vector3(side_f, 1.2, z0), Vector3(side_f, y0, z0), 0.45, steel_dark)

	# Street light poles along both guardrails
	var st_lamp := SurfaceTool.new()
	st_lamp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole_step := 48.0
	var pole_n := int(length / pole_step)
	for pi in range(1, pole_n):
		var pz := -half_l + float(pi) * pole_step
		for sgn in [-1.0, 1.0]:
			var sgn_f: float = float(sgn)
			var px: float = sgn_f * (width * 0.48)
			_add_beam(st, Vector3(px, 2.0, pz), Vector3(px, 10.5, pz), 0.35, steel_dark)
			_add_beam(st, Vector3(px, 10.3, pz), Vector3(px - sgn_f * 2.4, 10.7, pz), 0.28, steel_dark)
			_add_box(st_lamp, _xf(Vector3(px - sgn_f * 2.5, 10.55, pz)), Vector3(1.1, 0.45, 0.7), Color(1.0, 0.92, 0.72))

	_commit_mesh(root, st, _vcol_mat(0.52, 0.44), "BridgeSteelAndConcrete")
	_commit_mesh(root, st_lamp, _mat(Color(1.0, 0.94, 0.78), 0.3, 0.0, Color(1.0, 0.88, 0.58), 2.2), "BridgeLamps")

	# UV-mapped multi-lane asphalt road deck + collider
	var st_rd := SurfaceTool.new()
	st_rd.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.47
	var v_rep := length / 48.0
	st_rd.set_normal(Vector3.UP)
	st_rd.set_uv(Vector2(0.0, 0.0));   st_rd.add_vertex(Vector3(-hw, 1.05, -half_l))
	st_rd.set_uv(Vector2(1.0, 0.0));   st_rd.add_vertex(Vector3( hw, 1.05, -half_l))
	st_rd.set_uv(Vector2(1.0, v_rep)); st_rd.add_vertex(Vector3( hw, 1.05,  half_l))
	st_rd.set_uv(Vector2(0.0, 0.0));   st_rd.add_vertex(Vector3(-hw, 1.05, -half_l))
	st_rd.set_uv(Vector2(1.0, v_rep)); st_rd.add_vertex(Vector3( hw, 1.05,  half_l))
	st_rd.set_uv(Vector2(0.0, v_rep)); st_rd.add_vertex(Vector3(-hw, 1.05,  half_l))
	_commit_mesh(root, st_rd, get_highway_material(), "BridgeRoadDeck")
	_add_box_col(root, Vector3(0.0, -1.5, 0.0), Vector3(width, 5.2, length))

	return root

# ==============================================================================
# #4 SR-520 & I-90 FLOATING BRIDGES (CONCRETE PONTOONS + BARRIERS + LIGHTS)
# ==============================================================================
static func build_floating_bridge(
	parent: Node3D,
	center: Vector3,
	length_x: float,
	width_z: float,
	deck_y: float,
	bridge_name: String = "FloatingBridge"
) -> Node3D:
	var root := Node3D.new()
	root.name = bridge_name
	root.position = Vector3(center.x, 0.0, center.z)
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l := SurfaceTool.new()
	st_l.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.60, 0.61, 0.59)
	var conc_dk := Color(0.44, 0.45, 0.44)
	var pole_col := Color(0.35, 0.37, 0.40)
	var half_x := length_x * 0.5
	var hw := width_z * 0.5

	# Concrete pontoons at waterline (segmented floating cells with expansion gaps)
	var pontoon_l := 78.0
	var p_count := maxi(4, int((length_x - 110.0) / pontoon_l))
	var span_p := length_x - 110.0
	var p_step := span_p / float(p_count)
	for pi in range(p_count):
		var px := -span_p * 0.5 + (float(pi) + 0.5) * p_step
		# Submerged + freeboard pontoon hull
		_add_frustum(st, _xf(Vector3(px, -3.5, 0.0)), Vector2(p_step - 2.5, width_z + 6.5), Vector2(p_step - 1.5, width_z + 4.0), 6.2, conc_dk, conc)
		# Concrete pier columns rising from pontoon to elevated roadway deck
		var riser_h := maxf(2.0, deck_y - 2.7 - 1.2)
		for rz in [-hw * 0.62, hw * 0.62]:
			_add_box(st, _xf(Vector3(px, 2.7 + riser_h * 0.5, rz)), Vector3(p_step * 0.55, riser_h, 3.2), conc)

	# Shore transition concrete piers & arched abutments at both ends
	for end_s in [-1.0, 1.0]:
		var ex: float = float(end_s) * (half_x - 28.0)
		_add_frustum(st, _xf(Vector3(ex, -10.0, 0.0)), Vector2(62.0, width_z + 8.0), Vector2(54.0, width_z + 3.0), deck_y + 9.0, conc_dk, conc)

	# Concrete deck girder box + jersey barriers + center median
	_add_box(st, _xf(Vector3(0.0, deck_y - 1.1, 0.0)), Vector3(length_x, 2.2, width_z + 1.4), conc_dk)
	for bz in [-hw - 0.3, hw + 0.3]:
		_add_frustum(st, _xf(Vector3(0.0, deck_y, bz)), Vector2(length_x, 1.3), Vector2(length_x, 0.65), 1.45, conc)
	_add_frustum(st, _xf(Vector3(0.0, deck_y, 0.0)), Vector2(length_x, 1.1), Vector2(length_x, 0.55), 1.15, conc)

	# Spaced median light standards
	var l_step := 68.0
	var l_n := int(length_x / l_step)
	for li in range(1, l_n):
		var lx := -half_x + float(li) * l_step
		_add_beam(st, Vector3(lx, deck_y + 0.9, 0.0), Vector3(lx, deck_y + 10.5, 0.0), 0.35, pole_col)
		_add_beam(st, Vector3(lx, deck_y + 10.3, -2.6), Vector3(lx, deck_y + 10.3, 2.6), 0.28, pole_col)
		_add_box(st_l, _xf(Vector3(lx, deck_y + 10.1, -2.5)), Vector3(0.7, 0.4, 1.0), Color(1.0, 0.92, 0.72))
		_add_box(st_l, _xf(Vector3(lx, deck_y + 10.1,  2.5)), Vector3(0.7, 0.4, 1.0), Color(1.0, 0.92, 0.72))

	_commit_mesh(root, st, _vcol_mat(0.84, 0.08), "FloatingBridgeStructure")
	_commit_mesh(root, st_l, _mat(Color(1.0, 0.94, 0.78), 0.3, 0.0, Color(1.0, 0.88, 0.58), 2.0), "FloatingBridgeLights")

	# UV-mapped multi-lane asphalt deck (running along X)
	var st_rd := SurfaceTool.new()
	st_rd.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_rep := length_x / 48.0
	st_rd.set_normal(Vector3.UP)
	st_rd.set_uv(Vector2(0.0, 0.0));   st_rd.add_vertex(Vector3(-half_x, deck_y + 0.06, -hw))
	st_rd.set_uv(Vector2(0.0, v_rep)); st_rd.add_vertex(Vector3( half_x, deck_y + 0.06, -hw))
	st_rd.set_uv(Vector2(1.0, v_rep)); st_rd.add_vertex(Vector3( half_x, deck_y + 0.06,  hw))
	st_rd.set_uv(Vector2(0.0, 0.0));   st_rd.add_vertex(Vector3(-half_x, deck_y + 0.06, -hw))
	st_rd.set_uv(Vector2(1.0, v_rep)); st_rd.add_vertex(Vector3( half_x, deck_y + 0.06,  hw))
	st_rd.set_uv(Vector2(1.0, 0.0));   st_rd.add_vertex(Vector3(-half_x, deck_y + 0.06,  hw))
	_commit_mesh(root, st_rd, get_highway_material(), "FloatingBridgeDeck")
	_add_box_col(root, Vector3(0.0, deck_y - 1.5, 0.0), Vector3(length_x, 4.5, width_z + 2.0))
	return root

# ==============================================================================
# #6 ALPINE CANYON HYDROELECTRIC DAM, SPILLWAY & POWERHOUSE + SUBSTATION
# ==============================================================================
static func build_alpine_dam_and_powerhouse(parent: Node3D, dam_cx: float, dam_z: float, water_y: float = 14.0) -> Node3D:
	var root := Node3D.new()
	root.name = "AlpineHydroDam"
	root.position = Vector3(dam_cx, 0.0, dam_z)
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.66, 0.65, 0.62)
	var conc_dk := Color(0.48, 0.48, 0.46)
	var conc_wet := Color(0.36, 0.39, 0.40)
	var steel := Color(0.28, 0.31, 0.35)
	var crane_y := Color(0.88, 0.68, 0.16)
	var glass := Color(0.12, 0.22, 0.30)
	var foam_col := Color(0.86, 0.95, 0.99)

	# Massive tapered concrete gravity dam wall (base y=0 -> crest y=174)
	_add_frustum(st, _xf(Vector3(0.0, 0.0, 0.0)), Vector2(540.0, 74.0), Vector2(526.0, 26.0), 174.0, conc, conc_dk)
	# Crest roadway slab + parapets + overhang
	_add_box(st, _xf(Vector3(0.0, 175.0, 0.0)), Vector3(540.0, 3.2, 32.0), conc_dk, Color(0.20, 0.21, 0.23))
	for pz in [-15.2, 15.2]:
		_add_box(st, _xf(Vector3(0.0, 178.0, pz)), Vector3(540.0, 2.8, 1.6), conc)
	# 7 Tapered downstream structural buttress piers & spillway training walls
	for bx in [-210.0, -140.0, -70.0, 0.0, 70.0, 140.0, 210.0]:
		_add_frustum(st, _xf(Vector3(bx, 0.0, 30.0)), Vector2(18.0, 36.0), Vector2(11.0, 14.0), 170.0, conc_dk, conc)
	# 4 Radial steel Tainter spillway gates near crest
	for gx in [-105.0, -35.0, 35.0, 105.0]:
		_add_box(st, _xf(Vector3(gx, 160.0, 17.5)), Vector3(48.0, 16.0, 5.5), steel)
		_add_box(st, _xf(Vector3(gx, 171.0, 19.0)), Vector3(50.0, 2.5, 6.5), conc_dk)
		# Sloped concrete spillway chute apron
		_add_box(st, _xf(Vector3(gx, 82.0, 31.0), Vector3(-13.5, 0.0, 0.0)), Vector3(48.0, 145.0, 5.0), conc_wet)

	# 2 Cylindrical upstream reservoir intake towers with walkway bridges
	for ix in [-115.0, 115.0]:
		_add_cyl(st, _xf(Vector3(ix, 92.0, -34.0)), 14.0, 12.5, 184.0, 14, conc, true)
		_add_cyl(st, _xf(Vector3(ix, 188.0, -34.0)), 13.5, 10.0, 8.0, 14, conc_dk, true)
		_add_box(st, _xf(Vector3(ix, 176.0, -21.0)), Vector3(8.5, 2.4, 24.0), conc_dk)

	# Tailrace churning white foam apron at river level
	_add_box(st, _xf(Vector3(0.0, water_y + 0.35, 44.0)), Vector3(260.0, 0.5, 24.0), foam_col)

	# --- INDUSTRIAL CONCRETE POWERHOUSE (downstream toe, z = +68) ---
	var ph_z := 68.0
	_add_frustum(st, _xf(Vector3(0.0, water_y - 10.0, ph_z)), Vector2(226.0, 48.0), Vector2(218.0, 44.0), 12.0, conc_wet, conc_dk)
	_add_box(st, _xf(Vector3(0.0, water_y + 19.0, ph_z)), Vector3(212.0, 34.0, 40.0), conc, conc_dk)
	# Recessed tall turbine-hall industrial windows + concrete pilasters
	for wx in range(-88, 92, 22):
		_add_box(st, _xf(Vector3(float(wx), water_y + 22.0, ph_z + 20.2)), Vector3(11.0, 16.0, 0.8), glass)
		_add_box(st, _xf(Vector3(float(wx) + 11.0, water_y + 19.0, ph_z + 20.4)), Vector3(3.2, 34.0, 2.2), conc_dk)
		# Tailrace draft-tube water outlet arches at river level
		_add_box(st, _xf(Vector3(float(wx), water_y + 3.5, ph_z + 20.5)), Vector3(13.0, 8.0, 2.0), Color(0.08, 0.16, 0.22))
		_add_box(st, _xf(Vector3(float(wx), water_y + 0.35, ph_z + 28.0)), Vector3(15.0, 0.4, 14.0), foam_col)
	# Yellow rooftop overhead turbine gantry crane
	_add_box(st, _xf(Vector3(-32.0, water_y + 42.5, ph_z)), Vector3(26.0, 3.8, 34.0), crane_y)
	for cx in [-43.0, -21.0]:
		for cz in [ph_z - 15.0, ph_z + 15.0]:
			_add_box(st, _xf(Vector3(cx, water_y + 39.0, cz)), Vector3(2.4, 7.2, 2.4), crane_y.darkened(0.1))

	# Electrical Substation Yard (transformers + steel busbar gantry frames on east deck)
	var sub_x := 142.0
	_add_frustum(st, _xf(Vector3(sub_x, water_y - 8.0, ph_z)), Vector2(64.0, 46.0), Vector2(60.0, 42.0), 12.0, conc_dk)
	for ti in range(3):
		var tx := sub_x - 16.0 + float(ti) * 16.0
		_add_box(st, _xf(Vector3(tx, water_y + 9.0, ph_z - 5.0)), Vector3(9.5, 9.5, 11.0), steel)
		for ins_x in [-2.8, 0.0, 2.8]:
			_add_cyl(st, _xf(Vector3(tx + ins_x, water_y + 15.8, ph_z - 5.0)), 0.45, 0.32, 4.2, 6, Color(0.76, 0.78, 0.80), true)
	# Steel substation gantry frame
	for gx in [sub_x - 24.0, sub_x + 24.0]:
		_add_beam(st, Vector3(gx, water_y + 4.0, ph_z + 12.0), Vector3(gx, water_y + 24.0, ph_z + 12.0), 1.2, steel)
	_add_beam(st, Vector3(sub_x - 24.0, water_y + 23.0, ph_z + 12.0), Vector3(sub_x + 24.0, water_y + 23.0, ph_z + 12.0), 1.0, steel)

	_commit_mesh(root, st, _vcol_mat(0.82, 0.14), "AlpineDamAndPowerhouseMesh")

	# Animated cascading spillway waterfalls using waterfall.gdshader!
	var wf_mat := ShaderMaterial.new()
	wf_mat.shader = WATERFALL_SHADER
	wf_mat.set_shader_parameter("speed", 2.1)
	for gx in [-105.0, -35.0, 35.0, 105.0]:
		var wf_mi := MeshInstance3D.new()
		wf_mi.name = "SpillwayFlow_%d" % int(gx)
		var qm := QuadMesh.new()
		qm.size = Vector2(46.0, 150.0)
		wf_mi.mesh = qm
		wf_mi.material_override = wf_mat
		wf_mi.position = Vector3(gx, 86.0, 34.5)
		wf_mi.rotation.x = deg_to_rad(-13.5)
		wf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wf_mi)

	# Colliders
	_add_box_col(root, Vector3(0.0, 88.0, 0.0), Vector3(530.0, 174.0, 48.0))
	_add_box_col(root, Vector3(0.0, water_y + 19.0, ph_z), Vector3(212.0, 36.0, 42.0))
	return root

# ==============================================================================
# #7 TEXTURED RUNWAY WITH SLOPED TERRACED EMBANKMENT & PAPI / EDGE LIGHTS
# ==============================================================================
static func build_runway(
	parent: Node3D,
	pos: Vector3,
	width: float,
	length: float,
	rot_y: float,
	embankment_depth: float = 54.0,
	runway_name: String = ""
) -> Node3D:
	var rroot := Node3D.new()
	if not runway_name.is_empty():
		rroot.name = runway_name
	rroot.position = pos
	rroot.rotation.y = rot_y
	parent.add_child(rroot)

	# Sloped, terraced concrete & riprap rock retaining embankment (replaces stark 62m black box!)
	var st_emb := SurfaceTool.new()
	st_emb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var conc_shoulder := Color(0.46, 0.47, 0.45)
	var conc_wall := Color(0.38, 0.39, 0.38)
	var rock_berm := Color(0.32, 0.31, 0.29)
	# Upper concrete runway shoulder terrace (y = -4.5 .. +1.15)
	_add_frustum(st_emb, _xf(Vector3(0.0, -4.5, 0.0)), Vector2(width + 24.0, length + 28.0), Vector2(width + 12.0, length + 14.0), 5.65, conc_wall, conc_shoulder)
	# Lower sloped rock/earth retaining embankment descending cleanly into terrain/seabed
	_add_frustum(st_emb, _xf(Vector3(0.0, -4.5 - embankment_depth, 0.0)), Vector2(width + 64.0, length + 68.0), Vector2(width + 24.0, length + 28.0), embankment_depth, rock_berm, conc_wall)
	_commit_mesh(rroot, st_emb, _vcol_mat(0.90, 0.04), "SlopedEmbankment")

	# Textured UV-mapped asphalt runway deck (top at local y = +1.25 to match team_runways metadata!)
	var st_rw := SurfaceTool.new()
	st_rw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var hl := length * 0.5
	st_rw.set_normal(Vector3.UP)
	st_rw.set_uv(Vector2(0.0, 0.0)); st_rw.add_vertex(Vector3(-hw, 1.25, -hl))
	st_rw.set_uv(Vector2(1.0, 0.0)); st_rw.add_vertex(Vector3( hw, 1.25, -hl))
	st_rw.set_uv(Vector2(1.0, 1.0)); st_rw.add_vertex(Vector3( hw, 1.25,  hl))
	st_rw.set_uv(Vector2(0.0, 0.0)); st_rw.add_vertex(Vector3(-hw, 1.25, -hl))
	st_rw.set_uv(Vector2(1.0, 1.0)); st_rw.add_vertex(Vector3( hw, 1.25,  hl))
	st_rw.set_uv(Vector2(0.0, 1.0)); st_rw.add_vertex(Vector3(-hw, 1.25,  hl))
	_commit_mesh(rroot, st_rw, get_runway_material(), "RunwayDeck")

	# Runway edge lights & PAPI approach light bars
	var st_el := SurfaceTool.new()
	st_el.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge_n := maxi(8, int(length / 55.0))
	for i in range(edge_n + 1):
		var ez := lerpf(-hl * 0.94, hl * 0.94, float(i) / float(edge_n))
		var col := Color(0.25, 1.0, 0.35) if (i == 0 or i == edge_n) else Color(1.0, 0.94, 0.76)
		for sx in [-hw - 1.6, hw + 1.6]:
			_add_box(st_el, _xf(Vector3(sx, 1.48, ez)), Vector3(0.9, 0.65, 0.9), col)
	# PAPI 4-light box bars at both ends
	for end_s in [-1.0, 1.0]:
		var pz: float = float(end_s) * (hl * 0.80)
		for pi in range(4):
			var pcol := Color(1.0, 0.22, 0.16) if pi < 2 else Color(1.0, 0.96, 0.90)
			_add_box(st_el, _xf(Vector3(-hw - 5.5 - float(pi) * 2.2, 1.55, pz)), Vector3(1.1, 0.75, 1.1), pcol)
	var el_mat := _vcol_mat(0.3, 0.0)
	el_mat.emission_enabled = true
	el_mat.emission = Color(1.0, 0.92, 0.75)
	el_mat.emission_energy_multiplier = 2.0
	_commit_mesh(rroot, st_el, el_mat, "RunwayEdgeLights")

	# Solid runway deck collider (matches old BoxShape size (width, 2.5, length) centered at 0 -> top at +1.25)
	_add_box_col(rroot, Vector3.ZERO, Vector3(width, 2.5, length))
	return rroot

# ==============================================================================
# #7 DETAILED HANGAR, ATC CONTROL TOWER & FUEL STORAGE TANK (WITH FOUNDATIONS!)
# ==============================================================================
static func build_hangar(parent: Node3D, pos: Vector3, rot_y: float = 0.0, skirt_depth: float = 24.0) -> Node3D:
	var root := Node3D.new()
	root.name = "AirbaseHangar"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var wall := Color(0.56, 0.58, 0.60)
	var roof := Color(0.34, 0.38, 0.42)
	var trim := Color(0.24, 0.26, 0.29)
	var door := Color(0.14, 0.16, 0.19)
	var conc := Color(0.45, 0.46, 0.44)
	var accent := Color(0.88, 0.70, 0.18)

	# Deep sloped concrete foundation apron skirt (prevents any slope cantilever!)
	_add_frustum(st, _xf(Vector3(0.0, -skirt_depth, 0.0)), Vector2(54.0, 72.0), Vector2(48.0, 66.0), skirt_depth + 0.4, conc.darkened(0.10), conc)
	# Main steel hangar walls + external structural rib columns
	_add_box(st, _xf(Vector3(0.0, 8.2, 0.0)), Vector3(44.0, 15.6, 60.0), wall)
	for rz in range(-26, 28, 13):
		for sx in [-22.3, 22.3]:
			_add_box(st, _xf(Vector3(sx, 8.2, float(rz))), Vector3(1.2, 15.8, 1.4), trim)
	# Arched / trussed corrugated roof profile
	_add_frustum(st, _xf(Vector3(0.0, 16.0, 0.0)), Vector2(46.0, 61.5), Vector2(28.0, 60.5), 4.6, roof)
	_add_frustum(st, _xf(Vector3(0.0, 20.6, 0.0)), Vector2(28.0, 60.5), Vector2(10.0, 60.0), 2.4, roof.lightened(0.06))
	# Recessed hangar bay sliding doors on front & back with yellow safety header
	for end_z in [-30.15, 30.15]:
		_add_box(st, _xf(Vector3(0.0, 6.4, end_z)), Vector3(32.0, 12.2, 0.55), door)
		for dx in [-10.0, 0.0, 10.0]:
			_add_box(st, _xf(Vector3(dx, 6.4, end_z + (0.25 if end_z > 0 else -0.25))), Vector3(0.5, 12.0, 0.3), trim)
		_add_box(st, _xf(Vector3(0.0, 13.0, end_z + (0.2 if end_z > 0 else -0.2))), Vector3(34.0, 0.9, 0.5), accent)
	# Side ops annex + roof vents
	_add_box(st, _xf(Vector3(24.5, 4.2, -8.0)), Vector3(6.5, 7.6, 26.0), conc, trim)
	for vz in [-16.0, 0.0, 16.0]:
		_add_cyl(st, _xf(Vector3(0.0, 23.6, vz)), 1.3, 1.1, 1.6, 8, trim, true)

	_commit_mesh(root, st, _vcol_mat(0.72, 0.26), "HangarMesh")
	_add_box_col(root, Vector3(0.0, 11.0, 0.0), Vector3(44.0, 22.0, 60.0))
	return root

static func build_control_tower(parent: Node3D, pos: Vector3, rot_y: float = 0.0, height: float = 46.0, skirt_depth: float = 24.0) -> Node3D:
	var root := Node3D.new()
	root.name = "ControlTower"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.78, 0.79, 0.77)
	var conc_dk := Color(0.52, 0.54, 0.55)
	var glass := Color(0.10, 0.28, 0.30)
	var steel := Color(0.32, 0.35, 0.38)
	var radar_w := Color(0.92, 0.94, 0.96)
	var red_b := Color(0.90, 0.18, 0.14)

	# Deep concrete foundation plinth skirt + base ops building
	_add_frustum(st, _xf(Vector3(0.0, -skirt_depth, 0.0)), Vector2(24.0, 24.0), Vector2(19.0, 19.0), skirt_depth + 0.4, conc_dk)
	_add_box(st, _xf(Vector3(0.0, 4.5, 0.0)), Vector3(17.0, 8.5, 17.0), conc)
	# Tapered concrete tower shaft
	var shaft_h := height - 15.0
	_add_frustum(st, _xf(Vector3(0.0, 8.5, 0.0)), Vector2(10.5, 10.5), Vector2(7.6, 7.6), shaft_h, conc)
	# Sub-cab equipment gallery
	var cab_y := 8.5 + shaft_h
	_add_frustum(st, _xf(Vector3(0.0, cab_y, 0.0)), Vector2(9.0, 9.0), Vector2(13.8, 13.8), 3.6, conc_dk)
	# Outward-angled green-tinted wrap-around glass cab (8-sided)
	_add_cyl(st, _xf(Vector3(0.0, cab_y + 5.8, 0.0)), 6.6, 8.0, 4.8, 8, glass, false)
	# Overhanging roof canopy + white airport surface radar dome + antennas
	_add_cyl(st, _xf(Vector3(0.0, cab_y + 8.8, 0.0)), 8.6, 7.6, 1.4, 8, conc, true)
	_add_dome(st, _xf(Vector3(0.0, cab_y + 9.5, 0.0)), 2.8, 2.8, 4, 12, radar_w)
	_add_cyl(st, _xf(Vector3(3.8, cab_y + 13.0, 2.0)), 0.25, 0.10, 7.5, 6, steel, true)
	_add_box(st, _xf(Vector3(3.8, cab_y + 17.0, 2.0)), Vector3(0.7, 0.7, 0.7), red_b)

	_commit_mesh(root, st, _vcol_mat(0.55, 0.22), "ControlTowerMesh")
	_add_box_col(root, Vector3(0.0, height * 0.5, 0.0), Vector3(16.0, height, 16.0))
	return root

static func build_storage_tank(parent: Node3D, pos: Vector3, skirt_depth: float = 16.0) -> Node3D:
	var root := Node3D.new()
	root.name = "AviationFuelTank"
	root.position = pos
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var conc := Color(0.46, 0.47, 0.45)
	var tank_w := Color(0.88, 0.89, 0.86)
	var stripe_r := Color(0.82, 0.20, 0.15)
	var steel := Color(0.32, 0.35, 0.38)

	_add_cyl(st, _xf(Vector3(0.0, -skirt_depth * 0.5 + 0.3, 0.0)), 16.0, 14.8, skirt_depth + 0.6, 16, conc, true)
	_add_cyl(st, _xf(Vector3(0.0, 7.8, 0.0)), 13.0, 13.0, 14.5, 18, tank_w, true)
	_add_cyl(st, _xf(Vector3(0.0, 12.6, 0.0)), 13.12, 13.12, 1.8, 18, stripe_r, false)
	_add_dome(st, _xf(Vector3(0.0, 15.0, 0.0)), 12.8, 3.2, 4, 18, tank_w.darkened(0.04))
	_add_beam(st, Vector3(0.0, 0.6, 13.3), Vector3(0.0, 15.2, 13.3), 0.35, steel)
	_commit_mesh(root, st, _vcol_mat(0.58, 0.24), "StorageTankMesh")
	return root

# ==============================================================================
# #13 SLOPED CONCRETE RETAINING PLINTH FOR LAND GROUND TARGETS
# ==============================================================================
static func build_target_plinth(parent: Node3D, footprint: Vector3, depth: float = 16.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var conc_top := Color(0.45, 0.46, 0.44)
	var conc_side := Color(0.38, 0.39, 0.37)
	var bot_sz := Vector2(footprint.x + 9.0, footprint.z + 9.0)
	var top_sz := Vector2(footprint.x + 2.6, footprint.z + 2.6)
	_add_frustum(st, _xf(Vector3(0.0, -depth, 0.0)), bot_sz, top_sz, depth + 0.15, conc_side, conc_top)
	var mi := _commit_mesh(parent, st, _vcol_mat(0.90, 0.04), "FoundationPlinth")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

# ==============================================================================
# #14 OFFSHORE OIL RIG (LATTICE JACKET + FLARE BOOM + CRANE + HELIPAD)
# ==============================================================================
static func build_offshore_oil_rig(parent: Node3D, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "OffshoreOilRig"
	root.position = pos
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var steel_dk := Color(0.28, 0.32, 0.36)
	var steel_lt := Color(0.54, 0.58, 0.62)
	var rig_org := Color(0.84, 0.34, 0.14)
	var rig_yel := Color(0.92, 0.74, 0.16)
	var deck_col := Color(0.24, 0.26, 0.29)
	var glass := Color(0.10, 0.20, 0.28)
	var white := Color(0.90, 0.92, 0.94)

	# 4-Leg Seabed-Extending Steel Lattice Jacket (y = -36 .. +28)
	var leg_y0 := -36.0
	var leg_y1 := 28.0
	var b_off := 27.0
	var t_off := 22.0
	var leg_c := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in leg_c:
		var p0 := Vector3(c.x * b_off, leg_y0, c.y * b_off)
		var p1 := Vector3(c.x * t_off, leg_y1, c.y * t_off)
		_add_beam(st, p0, p1, 4.2, steel_dk)
		_add_box_col(root, (p0 + p1) * 0.5, Vector3(5.5, leg_y1 - leg_y0, 5.5))
	# Horizontal & diagonal X-bracing bays on jacket
	var br_ys := [-16.0, 2.0, 15.0, 26.5]
	for bi in range(br_ys.size()):
		var y_cur: float = br_ys[bi]
		var w_cur := lerpf(b_off, t_off, (y_cur - leg_y0) / (leg_y1 - leg_y0))
		for ci in range(4):
			var c0: Vector2 = leg_c[ci]; var c1: Vector2 = leg_c[(ci + 1) % 4]
			_add_beam(st, Vector3(c0.x * w_cur, y_cur, c0.y * w_cur), Vector3(c1.x * w_cur, y_cur, c1.y * w_cur), 1.5, steel_lt)
		if bi < br_ys.size() - 1:
			var y_nxt: float = br_ys[bi + 1]
			var w_nxt := lerpf(b_off, t_off, (y_nxt - leg_y0) / (leg_y1 - leg_y0))
			for ci in range(4):
				var c0: Vector2 = leg_c[ci]; var c1: Vector2 = leg_c[(ci + 1) % 4]
				_add_beam(st, Vector3(c0.x * w_cur, y_cur, c0.y * w_cur), Vector3(c1.x * w_nxt, y_nxt, c1.y * w_nxt), 1.1, steel_lt)
				_add_beam(st, Vector3(c1.x * w_cur, y_cur, c1.y * w_cur), Vector3(c0.x * w_nxt, y_nxt, c0.y * w_nxt), 1.1, steel_lt)

	# Multi-level Cellar Deck & Main Production Deck
	_add_box(st, _xf(Vector3(0.0, 29.0, 0.0)), Vector3(62.0, 3.2, 62.0), steel_dk, deck_col)
	_add_box(st, _xf(Vector3(0.0, 35.5, 0.0)), Vector3(68.0, 3.5, 68.0), rig_org, deck_col)
	# Process piping, separator tanks & manifolds on main deck
	for pz in [-18.0, -8.0]:
		_add_cyl(st, _xf(Vector3(-18.0, 40.5, pz), Vector3(0.0, 0.0, 90.0)), 3.2, 3.2, 18.0, 10, white, true, true)
	_add_box(st, _xf(Vector3(-18.0, 38.2, 8.0)), Vector3(14.0, 4.5, 16.0), steel_lt)
	# Living Quarters block (bright yellow/white with windows)
	_add_box(st, _xf(Vector3(18.0, 43.0, -16.0)), Vector3(22.0, 12.0, 24.0), white, rig_yel)
	_add_box(st, _xf(Vector3(18.0, 44.5, -28.2)), Vector3(16.0, 3.2, 0.6), glass)

	# Tall 4-Leg Lattice Drilling Derrick (y = 37 .. 92)
	var d_y0 := 37.2; var d_y1 := 92.0
	for c in leg_c:
		_add_beam(st, Vector3(c.x * 6.5, d_y0, c.y * 6.5), Vector3(c.x * 2.2, d_y1, c.y * 2.2), 0.95, rig_yel)
	for lvl in [48.0, 60.0, 72.0, 84.0, 91.0]:
		var w := lerpf(6.5, 2.2, (lvl - d_y0) / (d_y1 - d_y0))
		for ci in range(4):
			var c0: Vector2 = leg_c[ci]; var c1: Vector2 = leg_c[(ci + 1) % 4]
			_add_beam(st, Vector3(c0.x * w, lvl, c0.y * w), Vector3(c1.x * w, lvl, c1.y * w), 0.65, steel_lt)
	_add_box(st, _xf(Vector3(0.0, d_y1 + 1.5, 0.0)), Vector3(6.5, 3.0, 6.5), rig_org)

	# Angled Lattice Flare Boom extending out over ocean (-X, -Z)
	var fb0 := Vector3(-28.0, 38.0, -24.0)
	var fb1 := Vector3(-68.0, 64.0, -48.0)
	_add_beam(st, fb0 + Vector3(0.0, -1.6, 0.0), fb1, 0.85, steel_lt)
	_add_beam(st, fb0 + Vector3(0.0,  1.6, 0.0), fb1, 0.85, steel_lt)
	_add_beam(st, fb0 + Vector3(0.0,  0.0, 2.0), fb1, 0.70, rig_org)

	# Pedestal Deck Crane (+X, +Z)
	_add_cyl(st, _xf(Vector3(-22.0, 42.5, 22.0)), 2.2, 2.0, 10.5, 8, rig_yel, true)
	_add_box(st, _xf(Vector3(-22.0, 48.0, 22.0)), Vector3(5.5, 4.0, 6.5), rig_org)
	_add_beam(st, Vector3(-22.0, 48.5, 22.0), Vector3(-42.0, 68.0, 38.0), 1.1, rig_yel)

	# Cantilevered Octagonal Helipad with Yellow "H" & Safety Netting
	var hp := Vector3(34.0, 43.0, 24.0)
	_add_beam(st, Vector3(22.0, 35.5, 16.0), hp + Vector3(0.0, -1.2, 0.0), 1.6, steel_dk)
	_add_cyl(st, _xf(hp), 14.5, 14.5, 1.6, 8, deck_col, true, true)
	_add_cyl(st, _xf(hp + Vector3(0.0, 0.2, 0.0)), 16.2, 16.8, 0.45, 8, steel_lt, false, false) # Perimeter netting rim
	_add_box(st, _xf(hp + Vector3(-3.5, 0.9, 0.0)), Vector3(1.2, 0.14, 9.5), rig_yel)
	_add_box(st, _xf(hp + Vector3( 3.5, 0.9, 0.0)), Vector3(1.2, 0.14, 9.5), rig_yel)
	_add_box(st, _xf(hp + Vector3( 0.0, 0.9, 0.0)), Vector3(7.0, 0.14, 1.2), rig_yel)

	_commit_mesh(root, st, _vcol_mat(0.58, 0.36), "OffshoreOilRigMesh")

	# Glowing flare flame tip at end of flare boom
	var st_fl := SurfaceTool.new()
	st_fl.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_fl, _xf(fb1 + Vector3(-1.2, 3.8, -0.8)), 2.2, 0.2, 7.5, 8, Color(1.0, 0.62, 0.12), true)
	_commit_mesh(root, st_fl, _mat(Color(1.0, 0.68, 0.18), 0.2, 0.0, Color(1.0, 0.48, 0.08), 3.2), "FlareFlame")

	_add_box_col(root, Vector3(0.0, 33.0, 0.0), Vector3(68.0, 12.0, 68.0))
	_add_box_col(root, Vector3(0.0, 64.0, 0.0), Vector3(13.0, 56.0, 13.0))
	return root

# ==============================================================================
# #14 PORT OF SEATTLE (QUAY WALL + GANTRY CRANES + CORRUGATED CONTAINER STACKS)
# ==============================================================================
static func build_port_terminal(parent: Node3D, base_x: float, z_start: float, crane_count: int = 5) -> Node3D:
	var root := Node3D.new()
	root.name = "PortOfSeattle"
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var quay_conc := Color(0.50, 0.51, 0.49)
	var quay_dk := Color(0.36, 0.37, 0.36)
	var crane_red := Color(0.86, 0.26, 0.14)
	var crane_w := Color(0.90, 0.91, 0.92)
	var steel := Color(0.28, 0.30, 0.33)
	var cont_cols := [
		Color(0.76, 0.20, 0.16), # Maersk/Cargo Red
		Color(0.15, 0.42, 0.68), # Ocean Blue
		Color(0.86, 0.64, 0.16), # Ochre Gold
		Color(0.18, 0.50, 0.30), # Evergreen Green
		Color(0.82, 0.84, 0.85), # White Reefer
	]

	var span_z := float(crane_count) * 76.0 + 40.0
	var mid_z := z_start + span_z * 0.5 - 20.0
	# Concrete quay wall & wharf apron extending deep into Elliott Bay (y = -12 .. +4.2)
	_add_frustum(st, _xf(Vector3(base_x + 70.0, -12.0, mid_z)), Vector2(230.0, span_z + 24.0), Vector2(220.0, span_z + 12.0), 16.2, quay_dk, quay_conc)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20655

	for ci in range(crane_count):
		var cz := z_start + float(ci) * 76.0
		var cx := base_x - 24.0
		# Ship-to-Shore Gantry Crane (A-frame legs, portal beam, machinery house, boom + stay cables)
		for lz in [-10.0, 10.0]:
			_add_beam(st, Vector3(cx - 10.0, 4.2, cz + lz), Vector3(cx - 6.0, 56.0, cz + lz), 2.4, crane_red)
			_add_beam(st, Vector3(cx + 12.0, 4.2, cz + lz), Vector3(cx + 8.0, 56.0, cz + lz), 2.4, crane_red)
			_add_beam(st, Vector3(cx - 10.0, 18.0, cz + lz), Vector3(cx + 12.0, 18.0, cz + lz), 2.0, crane_red)
			_add_beam(st, Vector3(cx - 7.0, 40.0, cz + lz), Vector3(cx + 9.0, 40.0, cz + lz), 1.8, crane_red)
		_add_box(st, _xf(Vector3(cx + 1.0, 56.0, cz)), Vector3(18.0, 3.2, 22.0), crane_red)
		# Machinery house & horizontal waterside/landside boom
		_add_box(st, _xf(Vector3(cx + 4.0, 44.5, cz)), Vector3(14.0, 6.5, 10.0), crane_w)
		_add_box(st, _xf(Vector3(cx - 18.0, 41.0, cz)), Vector3(82.0, 3.2, 5.2), crane_red)
		# Boom apex tower + diagonal tension stay cables
		_add_beam(st, Vector3(cx + 1.0, 56.0, cz - 4.0), Vector3(cx + 1.0, 72.0, cz), 1.6, crane_red)
		_add_beam(st, Vector3(cx + 1.0, 56.0, cz + 4.0), Vector3(cx + 1.0, 72.0, cz), 1.6, crane_red)
		_add_beam(st, Vector3(cx + 1.0, 71.5, cz), Vector3(cx - 54.0, 42.2, cz), 0.75, steel)
		_add_beam(st, Vector3(cx + 1.0, 71.5, cz), Vector3(cx + 22.0, 42.2, cz), 0.75, steel)
		_add_box_col(root, Vector3(cx, 36.0, cz), Vector3(24.0, 66.0, 22.0))

		# Multi-color corrugated stacked ISO shipping container blocks behind each crane
		for block_i in range(2):
			var bx := base_x + 36.0 + float(block_i) * 58.0
			for row_i in range(4):
				var rz := cz - 22.0 + float(row_i) * 14.5
				var stack_h := rng.randi_range(2, 4)
				for lvl in range(stack_h):
					var col: Color = cont_cols[(ci * 7 + block_i * 3 + row_i * 5 + lvl) % cont_cols.size()]
					var cy := 4.2 + 1.6 + float(lvl) * 3.25
					_add_box(st, _xf(Vector3(bx, cy, rz)), Vector3(24.0, 3.1, 6.2), col)
					# Corrugated vertical rib accents along container side
					for rib_x in [-8.0, 0.0, 8.0]:
						_add_box(st, _xf(Vector3(bx + rib_x, cy, rz)), Vector3(0.5, 3.0, 6.45), col.darkened(0.16))

	_commit_mesh(root, st, _vcol_mat(0.68, 0.28), "PortTerminalMesh")
	return root

# ==============================================================================
# #15 SEATTLE ICONIC HERO SKYSCRAPERS (COLUMBIA CENTER, SMITH TOWER, RAINIER SQ)
# ==============================================================================
static func build_seattle_hero_skyscrapers(
	parent: Node3D,
	heights: PackedFloat32Array,
	grid: int,
	world_w: float,
	world_h: float,
	sample_fn: Callable
) -> Node3D:
	var root := Node3D.new()
	root.name = "SeattleHeroSkyscrapers"
	parent.add_child(root)

	var tower_mat := ShaderMaterial.new()
	tower_mat.shader = TOWER_SHADER
	var conc_mat := _mat(Color(0.28, 0.29, 0.30), 0.90, 0.04)

	# 1. Columbia Center (76-story obsidian stepped monolith, ~285m tall)
	var cc_x := -2295.0; var cc_z := -115.0
	var cc_y: float = sample_fn.call(heights, grid, world_w, world_h, cc_x, cc_z)
	if cc_y > 1.5:
		var cc := Node3D.new(); cc.name = "ColumbiaCenter"; cc.position = Vector3(cc_x, cc_y, cc_z); root.add_child(cc)
		var st_cc := SurfaceTool.new(); st_cc.begin(Mesh.PRIMITIVE_TRIANGLES)
		var obs := Color(0.11, 0.13, 0.17)
		_add_box(st_cc, _xf(Vector3(0.0, -10.0, 0.0)), Vector3(60.0, 20.0, 56.0), Color(0.24, 0.25, 0.26))
		_add_box(st_cc, _xf(Vector3(0.0, 72.0, 0.0)), Vector3(56.0, 144.0, 52.0), obs)
		_add_box(st_cc, _xf(Vector3(-4.0, 178.0, -3.0)), Vector3(44.0, 72.0, 42.0), obs.lightened(0.03))
		_add_box(st_cc, _xf(Vector3(-8.0, 244.0, -6.0)), Vector3(32.0, 62.0, 32.0), obs.lightened(0.06))
		_add_box(st_cc, _xf(Vector3(-8.0, 279.0, -6.0)), Vector3(18.0, 10.0, 18.0), Color(0.28, 0.30, 0.34))
		_commit_mesh(cc, st_cc, tower_mat, "ColumbiaCenterMesh")
		_add_box_col(cc, Vector3(0.0, 138.0, 0.0), Vector3(54.0, 276.0, 50.0))

	# 2. Smith Tower (classic white terra-cotta shaft + pyramidal crown & lantern)
	var sm_x := -2215.0; var sm_z := 55.0
	var sm_y: float = sample_fn.call(heights, grid, world_w, world_h, sm_x, sm_z)
	if sm_y > 1.5:
		var sm := Node3D.new(); sm.name = "SmithTower"; sm.position = Vector3(sm_x, sm_y, sm_z); root.add_child(sm)
		var st_sm := SurfaceTool.new(); st_sm.begin(Mesh.PRIMITIVE_TRIANGLES)
		var terra := Color(0.88, 0.87, 0.83)
		_add_box(st_sm, _xf(Vector3(0.0, -10.0, 0.0)), Vector3(40.0, 20.0, 40.0), Color(0.32, 0.32, 0.31))
		_add_box(st_sm, _xf(Vector3(0.0, 42.0, 0.0)), Vector3(36.0, 84.0, 36.0), terra)
		_add_box(st_sm, _xf(Vector3(0.0, 110.0, 0.0)), Vector3(24.0, 56.0, 24.0), terra.lightened(0.03))
		_add_frustum(st_sm, _xf(Vector3(0.0, 138.0, 0.0)), Vector2(23.0, 23.0), Vector2(3.5, 3.5), 28.0, terra.lightened(0.05))
		_add_cyl(st_sm, _xf(Vector3(0.0, 173.0, 0.0)), 1.6, 0.2, 16.0, 8, Color(0.80, 0.82, 0.84), true)
		_commit_mesh(sm, st_sm, _vcol_mat(0.55, 0.14), "SmithTowerMesh")
		_add_box_col(sm, Vector3(0.0, 80.0, 0.0), Vector3(34.0, 160.0, 34.0))

	# 3. Rainier Square Tower (iconic sloping curved blue-glass taper, ~258m tall)
	var rs_x := -2395.0; var rs_z := -235.0
	var rs_y: float = sample_fn.call(heights, grid, world_w, world_h, rs_x, rs_z)
	if rs_y > 1.5:
		var rs := Node3D.new(); rs.name = "RainierSquare"; rs.position = Vector3(rs_x, rs_y, rs_z); root.add_child(rs)
		var st_rs := SurfaceTool.new(); st_rs.begin(Mesh.PRIMITIVE_TRIANGLES)
		var glass_b := Color(0.22, 0.38, 0.52)
		_add_box(st_rs, _xf(Vector3(0.0, -10.0, 0.0)), Vector3(52.0, 20.0, 52.0), Color(0.24, 0.25, 0.26))
		# 6 tapering glass tiers simulating Rainier Square's iconic swooping silhouette
		var tiers := [
			[0.0, 48.0, 48.0, 46.0],
			[48.0, 44.0, 44.0, 42.0],
			[92.0, 42.0, 39.0, 38.0],
			[134.0, 42.0, 34.0, 34.0],
			[176.0, 40.0, 29.0, 30.0],
			[216.0, 38.0, 24.0, 26.0],
		]
		for t in tiers:
			_add_frustum(st_rs, _xf(Vector3(0.0, float(t[0]), 0.0)), Vector2(float(t[2]), float(t[3])), Vector2(float(t[2]) * 0.88, float(t[3]) * 0.90), float(t[1]), glass_b)
		_commit_mesh(rs, st_rs, tower_mat, "RainierSquareMesh")
		_add_box_col(rs, Vector3(0.0, 125.0, 0.0), Vector3(44.0, 250.0, 44.0))

	# Unused material guard
	if conc_mat == null:
		pass
	return root

# ==============================================================================
# #15 UV-MAPPED MULTI-LANE TERRAIN HIGHWAY WITH BARRIERS & VIADUCT PIERS
# ==============================================================================
static func build_terrain_highway(
	parent: Node3D,
	heights: PackedFloat32Array,
	grid: int,
	world_w: float,
	world_h: float,
	pts: Array[Vector2],
	width: float,
	sample_fn: Callable,
	highway_name: String = "Highway"
) -> Node3D:
	var root := Node3D.new()
	root.name = highway_name
	parent.add_child(root)
	if pts.size() < 2:
		return root

	var st_rd := SurfaceTool.new()
	st_rd.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_st := SurfaceTool.new()
	st_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.56, 0.57, 0.55)
	var conc_dk := Color(0.38, 0.39, 0.38)
	var half_w := width * 0.5
	var skirt_drop := 18.0
	var top_l: Array[Vector3] = []
	var top_r: Array[Vector3] = []
	var cum_dist: Array[float] = []
	var dist_acc := 0.0

	for i in range(pts.size()):
		var p: Vector2 = pts[i]
		if i > 0:
			dist_acc += p.distance_to(pts[i - 1])
		cum_dist.append(dist_acc)
		var prev_p: Vector2 = pts[maxi(0, i - 1)]
		var next_p: Vector2 = pts[mini(pts.size() - 1, i + 1)]
		var tang := (next_p - prev_p).normalized()
		var right := Vector2(-tang.y, tang.x)
		var pl := p - right * half_w
		var pr := p + right * half_w
		var hc: float = sample_fn.call(heights, grid, world_w, world_h, p.x, p.y)
		var hl: float = sample_fn.call(heights, grid, world_w, world_h, pl.x, pl.y)
		var hr: float = sample_fn.call(heights, grid, world_w, world_h, pr.x, pr.y)
		var deck_y: float = maxf(8.0, maxf(hc, maxf(hl, hr)) + 1.6)
		top_l.append(Vector3(pl.x, deck_y, pl.y))
		top_r.append(Vector3(pr.x, deck_y, pr.y))

		# Periodic concrete viaduct support piers where highway crosses valleys/slopes
		if i % 3 == 0:
			var mid_p := Vector3(p.x, deck_y - 11.0, p.y)
			_add_box(st_st, _xf(mid_p), Vector3(width * 0.72, 20.0, 5.5), conc_dk)

	for i in range(pts.size() - 1):
		var v0 := cum_dist[i] / 46.0
		var v1 := cum_dist[i + 1] / 46.0
		# UV-mapped multi-lane asphalt road surface
		st_rd.set_normal(Vector3.UP)
		st_rd.set_uv(Vector2(0.0, v0)); st_rd.add_vertex(top_l[i])
		st_rd.set_uv(Vector2(1.0, v0)); st_rd.add_vertex(top_r[i])
		st_rd.set_uv(Vector2(1.0, v1)); st_rd.add_vertex(top_r[i + 1])
		st_rd.set_uv(Vector2(0.0, v0)); st_rd.add_vertex(top_l[i])
		st_rd.set_uv(Vector2(1.0, v1)); st_rd.add_vertex(top_r[i + 1])
		st_rd.set_uv(Vector2(0.0, v1)); st_rd.add_vertex(top_l[i + 1])

		# Concrete jersey barriers & deep embankment skirts on both sides
		var bl0 := top_l[i] - Vector3(0.0, skirt_drop, 0.0)
		var bl1 := top_l[i + 1] - Vector3(0.0, skirt_drop, 0.0)
		var br0 := top_r[i] - Vector3(0.0, skirt_drop, 0.0)
		var br1 := top_r[i + 1] - Vector3(0.0, skirt_drop, 0.0)
		_add_quad(st_st, bl0, top_l[i], top_l[i + 1], bl1, conc_dk)
		_add_quad(st_st, top_r[i], br0, br1, top_r[i + 1], conc_dk)
		# Raised jersey barrier walls
		var jl0 := top_l[i] + Vector3(0.0, 1.35, 0.0); var jl1 := top_l[i + 1] + Vector3(0.0, 1.35, 0.0)
		var jr0 := top_r[i] + Vector3(0.0, 1.35, 0.0); var jr1 := top_r[i + 1] + Vector3(0.0, 1.35, 0.0)
		_add_quad(st_st, top_l[i], jl0, jl1, top_l[i + 1], conc)
		_add_quad(st_st, jr0, top_r[i], top_r[i + 1], jr1, conc)

	var rd_mi := _commit_mesh(root, st_rd, get_highway_material(), "HighwayAsphalt")
	rd_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var st_mi := _commit_mesh(root, st_st, _vcol_mat(0.86, 0.06), "HighwayBarriersAndPiers")
	st_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root

# ==============================================================================
# #18 ALPINE PEAK OBSERVATORY (GEODESIC DOME + SHUTTER SLIT + RETAINING PLINTH)
# ==============================================================================
static func build_alpine_observatory(parent: Node3D, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "AlpineObservatory"
	root.position = pos
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.58, 0.59, 0.57)
	var conc_dk := Color(0.40, 0.41, 0.40)
	var dome_w := Color(0.92, 0.94, 0.97)
	var dome_rib := Color(0.74, 0.78, 0.82)
	var slit_blk := Color(0.07, 0.09, 0.12)
	var steel := Color(0.76, 0.22, 0.18)
	var glass := Color(0.10, 0.20, 0.28)

	# Deep sloped concrete retaining foundation plinth (extends 28m down into snow peak!)
	_add_frustum(st, _xf(Vector3(0.0, -28.0, 0.0)), Vector2(88.0, 74.0), Vector2(74.0, 60.0), 30.5, conc_dk, conc)
	# Reinforced concrete main operations base & equipment annex
	_add_box(st, _xf(Vector3(0.0, 8.5, 0.0)), Vector3(68.0, 12.0, 52.0), conc, conc_dk)
	_add_box(st, _xf(Vector3(16.0, 9.5, 26.2)), Vector3(22.0, 4.2, 0.6), glass)
	_add_box(st, _xf(Vector3(16.0, 9.5, -26.2)), Vector3(22.0, 4.2, 0.6), glass)

	# Cylindrical observatory drum + smooth high-res geodesic hemisphere dome
	var dx := -12.0
	_add_cyl(st, _xf(Vector3(dx, 20.5, 0.0)), 21.5, 21.5, 12.5, 20, conc, true)
	_add_dome(st, _xf(Vector3(dx, 26.5, 0.0)), 21.0, 21.5, 8, 20, dome_w)
	# Geodesic meridian ribs & dark telescope shutter arch slit
	for r_deg in [-20.0, 20.0]:
		_add_box(st, _xf(Vector3(dx, 36.5, 0.0), Vector3(0.0, r_deg, 0.0)), Vector3(42.6, 1.2, 1.1), dome_rib)
	# Raised shutter housing + recessed black telescope aperture slit
	_add_box(st, _xf(Vector3(dx, 37.8, 16.2), Vector3(-34.0, 0.0, 0.0)), Vector3(6.8, 20.0, 3.8), dome_rib)
	_add_box(st, _xf(Vector3(dx, 38.0, 17.4), Vector3(-34.0, 0.0, 0.0)), Vector3(4.2, 18.0, 2.2), slit_blk)

	# Braced steel telemetry/radar mast mounted cleanly on east deck (never clips peak!)
	var mx := 22.0
	var my0 := 14.5
	var mh := 44.0
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in corners:
		_add_beam(st, Vector3(mx + c.x * 3.0, my0, c.y * 3.0), Vector3(mx + c.x * 0.85, my0 + mh, c.y * 0.85), 0.55, steel)
	for lvl in [12.0, 24.0, 36.0, 43.0]:
		var w := lerpf(3.0, 0.85, lvl / mh)
		for ci in range(4):
			var c0: Vector2 = corners[ci]; var c1: Vector2 = corners[(ci + 1) % 4]
			_add_beam(st, Vector3(mx + c0.x * w, my0 + lvl, c0.y * w), Vector3(mx + c1.x * w, my0 + lvl, c1.y * w), 0.35, dome_rib)
	# Microwave drum dishes & red beacon
	_add_cyl(st, _xf(Vector3(mx, my0 + 34.0, 2.8), Vector3(90.0, 0.0, 0.0)), 2.8, 2.8, 1.4, 10, dome_w, true, true)
	_add_cyl(st, _xf(Vector3(mx, my0 + mh + 1.8, 0.0)), 0.75, 0.75, 1.6, 8, Color(0.95, 0.18, 0.14), true)

	_commit_mesh(root, st, _vcol_mat(0.56, 0.22), "AlpineObservatoryMesh")
	_add_box_col(root, Vector3(0.0, 12.0, 0.0), Vector3(72.0, 24.0, 56.0))
	return root

static func _emissive_mat(col: Color, energy: float = 3.5) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat

# ==============================================================================
# #19 ARCHIPELAGO VOLCANIC TWIN-DOME OBSERVATORY COMPLEX (HERO LANDMARK — AAA)
# ==============================================================================
static func build_archipelago_observatory(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "ArchipelagoObservatory"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	# 1. Asymmetric Overlapping Craggy Dark Volcanic Basalt Rock Skirt + Peripheral Scree Boulders (NO symmetrical mossy molehills!)
	var st_rock := SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rc in [
		# Dense overlapping downhill SW & South rock skirt anchoring terrace into volcanic shoulder
		{"p": Vector3(-58.0, -24.0,  34.0), "rx": 18.0, "rz": 16.0, "h": 28.0, "s": 1.4, "fc": 0.14},
		{"p": Vector3(-44.0, -24.0,  42.0), "rx": 16.0, "rz": 14.0, "h": 27.2, "s": 2.8, "fc": 0.12},
		{"p": Vector3(-26.0, -24.0,  44.0), "rx": 15.0, "rz": 13.0, "h": 26.8, "s": 4.1, "fc": 0.10},
		{"p": Vector3( -6.0, -24.0,  45.0), "rx": 19.0, "rz": 14.0, "h": 27.5, "s": 5.5, "fc": 0.15},
		{"p": Vector3( 16.0, -24.0,  44.0), "rx": 16.0, "rz": 13.0, "h": 26.4, "s": 6.9, "fc": 0.12},
		{"p": Vector3( 38.0, -24.0,  43.0), "rx": 18.0, "rz": 15.0, "h": 27.8, "s": 8.2, "fc": 0.14},
		{"p": Vector3( 56.0, -24.0,  36.0), "rx": 17.0, "rz": 16.0, "h": 28.2, "s": 9.6, "fc": 0.16},
		# Overlapping West & East flank rock buttresses
		{"p": Vector3(-60.0, -24.0,  14.0), "rx": 15.0, "rz": 18.0, "h": 27.4, "s": 11.1, "fc": 0.12},
		{"p": Vector3(-61.0, -24.0,  -8.0), "rx": 16.0, "rz": 17.0, "h": 27.8, "s": 12.5, "fc": 0.14},
		{"p": Vector3(-56.0, -24.0, -32.0), "rx": 18.0, "rz": 16.0, "h": 28.5, "s": 13.9, "fc": 0.15},
		{"p": Vector3( 59.0, -24.0,  14.0), "rx": 16.0, "rz": 17.0, "h": 27.0, "s": 15.3, "fc": 0.12},
		{"p": Vector3( 60.0, -24.0, -10.0), "rx": 15.0, "rz": 18.0, "h": 27.6, "s": 16.7, "fc": 0.10},
		{"p": Vector3( 54.0, -24.0, -34.0), "rx": 18.0, "rz": 16.0, "h": 28.0, "s": 18.1, "fc": 0.14},
		# Rear uphill basalt shoulder outcrops
		{"p": Vector3(-24.0, -24.0, -45.0), "rx": 22.0, "rz": 15.0, "h": 27.4, "s": 19.5, "fc": 0.12},
		{"p": Vector3( 14.0, -24.0, -46.0), "rx": 20.0, "rz": 16.0, "h": 27.8, "s": 21.0, "fc": 0.14},
		# Peripheral scattered dark volcanic scree boulders on the graded slope apron (breaking up sterile green ring!)
		{"p": Vector3(-76.0, -16.0,  52.0), "rx": 11.0, "rz": 9.0,  "h": 17.5, "s": 22.4, "fc": 0.08},
		{"p": Vector3( 22.0, -16.0,  66.0), "rx": 12.0, "rz": 9.5,  "h": 16.8, "s": 24.1, "fc": 0.09},
		{"p": Vector3( 74.0, -16.0,  46.0), "rx": 10.5, "rz": 11.5, "h": 17.2, "s": 25.8, "fc": 0.08},
		{"p": Vector3(-78.0, -16.0, -18.0), "rx": 11.5, "rz": 10.0, "h": 18.0, "s": 27.3, "fc": 0.10},
	]:
		_add_sculpted_basalt(st_rock, rc.p, float(rc.rx), float(rc.rz), float(rc.h), float(rc.s), 12, 8, float(rc.fc))
	st_rock.generate_normals()
	var rock_mi := MeshInstance3D.new()
	rock_mi.name = "ObservatoryBedrockCollar"
	rock_mi.mesh = st_rock.commit()
	# Low moss (0.12) & wet_level = -10.0 so they read as authentic dark volcanic basalt, NOT grassy green molehills!
	rock_mi.material_override = _make_volcanic_rock_mat(0.12, -10.0, -9999.0)
	root.add_child(rock_mi)

	# 4 Clean Material Passes:
	# - st_smooth: silky-smooth 36-segment satin-white titanium astronomical domes, drums & optical telescope tube
	# - st_arch: weathered brutalist architectural concrete terrace, retaining buttresses, operations hall & helipad
	# - st_steel: weathered industrial steel (X-braced telemetry tower, dome catwalks, shutter tracks, HVAC, solar frames, safety rails)
	# - st_glass: glossy dark reflective architectural glass (panoramic observation gallery windows & solar PV cells)
	var st_smooth := SurfaceTool.new()
	st_smooth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_arch := SurfaceTool.new()
	st_arch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.62, 0.63, 0.60)
	var conc_lt := Color(0.74, 0.75, 0.72)
	var conc_dk := Color(0.36, 0.37, 0.36)
	var dome_w := Color(0.93, 0.95, 0.97)
	var dome_rib := Color(0.68, 0.72, 0.77)
	var slit_blk := Color(0.05, 0.06, 0.08)
	var tube_met := Color(0.32, 0.36, 0.42)
	var steel_dk := Color(0.20, 0.22, 0.25)
	var steel_red := Color(0.74, 0.20, 0.14)
	var glass_dk := Color(0.08, 0.22, 0.34)
	var solar_blu := Color(0.07, 0.14, 0.28)
	var pad_dk := Color(0.20, 0.22, 0.24)
	var pad_yel := Color(0.88, 0.72, 0.16)

	# 2. Darkened Stepped Brutalist Concrete Retaining Plinth & Angled Foundation Buttresses (grounded solidly into basalt skirt!)
	var plinth_dk := Color(0.24, 0.25, 0.26)
	_add_frustum(st_arch, _xf(Vector3(0.0, -24.0, 0.0)), Vector2(124.0, 96.0), Vector2(110.0, 82.0), 27.5, plinth_dk, conc_dk)
	# Sloped dark-concrete structural buttress piers bracing the retaining wall on all 4 sides
	for bx in [-42.0, -14.0, 14.0, 42.0]:
		_add_frustum(st_arch, _xf(Vector3(float(bx), -16.0,  42.0)), Vector2(5.2, 6.0), Vector2(3.6, 2.2), 20.0, plinth_dk, conc_dk)
		_add_frustum(st_arch, _xf(Vector3(float(bx), -16.0, -42.0)), Vector2(5.2, 6.0), Vector2(3.6, 2.2), 20.0, plinth_dk, conc_dk)
	for bz in [-24.0, 0.0, 24.0]:
		_add_frustum(st_arch, _xf(Vector3(-56.0, -16.0, float(bz))), Vector2(6.0, 5.2), Vector2(2.2, 3.6), 20.0, plinth_dk, conc_dk)
		_add_frustum(st_arch, _xf(Vector3( 56.0, -16.0, float(bz))), Vector2(6.0, 5.2), Vector2(2.2, 3.6), 20.0, plinth_dk, conc_dk)
	# Upper science compound terrace deck + perimeter concrete parapet curb + steel safety railing!
	_add_box(st_arch, _xf(Vector3(0.0, 5.2, 0.0)), Vector3(106.0, 3.6, 76.0), conc, conc_lt)
	var rail_pts := [
		Vector3(-52.2, 7.2,  37.2), Vector3( 52.2, 7.2,  37.2),
		Vector3( 52.2, 7.2, -37.2), Vector3(-52.2, 7.2, -37.2),
		Vector3(-52.2, 7.2,  37.2),
	]
	for ri in range(4):
		var rp0: Vector3 = rail_pts[ri]; var rp1: Vector3 = rail_pts[ri + 1]
		_add_beam(st_arch, rp0, rp1, 0.55, conc_dk)
		_add_beam(st_steel, rp0 + Vector3(0.0, 1.15, 0.0), rp1 + Vector3(0.0, 1.15, 0.0), 0.14, steel_dk)
		var segs_r := 8
		for si in range(segs_r):
			var sp_r := rp0.lerp(rp1, float(si) / float(segs_r))
			_add_beam(st_steel, sp_r, sp_r + Vector3(0.0, 1.2, 0.0), 0.12, steel_dk)

	# 3. Central Operations Hall & Panoramic Observation Gallery (Recessed Windows, Mullions, Cornice, HVAC & Solar Array!)
	_add_box(st_arch, _xf(Vector3(4.0, 13.0, -6.0)), Vector3(64.0, 12.0, 36.0), conc, conc_dk)
	# Overhanging architectural concrete sun-shade cornice & roof parapet
	_add_box(st_arch, _xf(Vector3(4.0, 19.3, -6.0)), Vector3(66.5, 1.1, 38.5), conc_lt, conc_dk)
	# Recessed panoramic dark-glass observation gallery windows on South (+Z) and North (-Z) facades with concrete mullions!
	for fz_s in [-1.0, 1.0]:
		var fz := -6.0 + float(fz_s) * 18.1
		_add_box(st_glass, _xf(Vector3(4.0, 14.5, fz)), Vector3(44.0, 4.4, 0.45), glass_dk)
		_add_box(st_arch, _xf(Vector3(4.0, 16.9, fz + float(fz_s) * 0.45)), Vector3(45.6, 0.65, 1.3), conc_lt)
		for mx_o in range(-20, 22, 6):
			_add_box(st_arch, _xf(Vector3(4.0 + float(mx_o), 14.5, fz + float(fz_s) * 0.15)), Vector3(0.55, 4.6, 0.65), conc_dk)
	# Cantilevered front entrance canopy & access stairs on South facade (+Z)
	_add_box(st_arch, _xf(Vector3(-4.0, 10.6, 14.2)), Vector3(10.0, 0.55, 4.8), conc_lt)
	_add_beam(st_steel, Vector3(-8.4, 7.0, 16.0), Vector3(-8.4, 10.5, 16.0), 0.22, steel_dk)
	_add_beam(st_steel, Vector3( 0.4, 7.0, 16.0), Vector3( 0.4, 10.5, 16.0), 0.22, steel_dk)
	_add_box(st_glass, _xf(Vector3(-4.0, 8.8, 12.1)), Vector3(6.8, 3.4, 0.35), glass_dk)
	# Rooftop HVAC chiller units & utility ductwork on Operations Hall roof
	for hx_o in [-6.0, 3.0, 12.0]:
		_add_box(st_steel, _xf(Vector3(float(hx_o), 20.9, -10.0)), Vector3(5.6, 2.2, 4.2), steel_dk, conc_lt)
	# Tilted Photovoltaic Solar Array bank on SW science terrace (-40.. -14, +26)
	for sx_p in [-38.0, -28.0, -18.0]:
		_add_beam(st_steel, Vector3(float(sx_p), 7.0, 26.0), Vector3(float(sx_p), 9.4, 26.0), 0.28, steel_dk)
		_add_box(st_steel, _xf(Vector3(float(sx_p), 9.8, 26.0), Vector3(24.0, 0.0, 0.0)), Vector3(8.2, 0.32, 6.2), steel_dk)
		_add_box(st_glass, _xf(Vector3(float(sx_p), 10.0, 26.0), Vector3(24.0, 0.0, 0.0)), Vector3(7.6, 0.16, 5.6), solar_blu)

	# 4. PRIMARY GIANT OBSERVATORY DOME (36m diameter, west side — SILKY-SMOOTH 36-SEG TITANIUM HEMISPHERE!)
	var dx1 := -24.0
	var dz1 := -4.0
	_add_cyl(st_smooth, _xf(Vector3(dx1, 19.5, dz1)), 22.8, 21.6, 23.0, 36, conc, true, true)
	# 12 Brutalist concrete structural pilasters around primary drum
	for bi in range(12):
		var ba := float(bi) * TAU / 12.0
		_add_box(st_arch, _xf(Vector3(dx1 + cos(ba) * 22.1, 18.8, dz1 + sin(ba) * 22.1), Vector3(0.0, -rad_to_deg(ba), 0.0)), Vector3(2.4, 21.0, 1.8), conc_dk)
	# Exterior steel maintenance catwalk ring & perimeter handrail wrapping around the dome base (y = 30.8)!
	_add_cyl(st_steel, _xf(Vector3(dx1, 30.6, dz1)), 24.4, 24.4, 0.75, 36, steel_dk, true, true)
	for ci in range(24):
		var a0 := float(ci) * TAU / 24.0
		var a1 := float(ci + 1) * TAU / 24.0
		var p0 := Vector3(dx1 + cos(a0) * 24.1, 31.0, dz1 + sin(a0) * 24.1)
		var p1 := Vector3(dx1 + cos(a1) * 24.1, 31.0, dz1 + sin(a1) * 24.1)
		_add_beam(st_steel, p0, p0 + Vector3(0.0, 1.5, 0.0), 0.12, steel_dk)
		_add_beam(st_steel, p0 + Vector3(0.0, 1.5, 0.0), p1 + Vector3(0.0, 1.5, 0.0), 0.12, dome_rib)
	# Silky-smooth 36-segment satin-white titanium hemisphere dome + curved meridian rib seams
	_add_dome(st_smooth, _xf(Vector3(dx1, 31.0, dz1)), 21.4, 22.8, 14, 36, dome_w)
	for az_deg in [-55.0, 55.0, 125.0, -125.0]:
		var az := deg_to_rad(az_deg)
		var ca := cos(az); var sa := sin(az)
		for seg_i in range(6):
			var th0 := deg_to_rad(6.0 + float(seg_i) * 13.0)
			var th1 := deg_to_rad(6.0 + float(seg_i + 1) * 13.0)
			var p0 := Vector3(dx1 + ca * 21.52 * cos(th0), 31.0 + 22.92 * sin(th0), dz1 + sa * 21.52 * cos(th0))
			var p1 := Vector3(dx1 + ca * 21.52 * cos(th1), 31.0 + 22.92 * sin(th1), dz1 + sa * 21.52 * cos(th1))
			_add_beam(st_steel, p0, p1, 0.42, dome_rib)
	# Curved Segmented Arch Shutter Rails + Curved Recessed Black Aperture hugging hemisphere curvature (ZERO flat protruding slabs!)
	var add_curved_shutter := func(cx_d: float, cy_d: float, cz_d: float, rx_d: float, ry_d: float, slit_hw: float, rail_w: float) -> void:
		var arch_segs := 9
		for ai in range(arch_segs):
			var th0 := deg_to_rad(lerpf(6.0, 82.0, float(ai) / float(arch_segs)))
			var th1 := deg_to_rad(lerpf(6.0, 82.0, float(ai + 1) / float(arch_segs)))
			var y0 := cy_d + sin(th0) * (ry_d + 0.48)
			var z0 := cz_d + cos(th0) * (rx_d + 0.48)
			var y1 := cy_d + sin(th1) * (ry_d + 0.48)
			var z1 := cz_d + cos(th1) * (rx_d + 0.48)
			# Outward-wound curved dark aperture recess strip hugging the dome surface cleanly outside chord sag!
			var yb0 := cy_d + sin(th0) * (ry_d + 0.34); var zb0 := cz_d + cos(th0) * (rx_d + 0.34)
			var yb1 := cy_d + sin(th1) * (ry_d + 0.34); var zb1 := cz_d + cos(th1) * (rx_d + 0.34)
			_add_quad(st_arch, Vector3(cx_d - slit_hw, yb0, zb0), Vector3(cx_d - slit_hw, yb1, zb1), Vector3(cx_d + slit_hw, yb1, zb1), Vector3(cx_d + slit_hw, yb0, zb0), slit_blk)
			# Twin parted curved shutter guide rails flanking the black slit
			for side_s in [-1.0, 1.0]:
				var sx_r := cx_d + float(side_s) * (slit_hw + rail_w * 0.5)
				_add_beam(st_steel, Vector3(sx_r, y0, z0), Vector3(sx_r, y1, z1), rail_w * 0.65, dome_rib)
		# Curved top shutter header cap
		var th_top := deg_to_rad(82.0)
		var yt := cy_d + sin(th_top) * (ry_d + 0.50)
		var zt := cz_d + cos(th_top) * (rx_d + 0.50)
		_add_beam(st_steel, Vector3(cx_d - slit_hw - rail_w, yt, zt), Vector3(cx_d + slit_hw + rail_w, yt, zt), rail_w * 0.65, dome_rib)

	add_curved_shutter.call(dx1, 31.0, dz1, 21.4, 22.8, 2.8, 1.65)
	_add_cyl(st_smooth, _xf(Vector3(dx1, 45.2, dz1 + 18.8), Vector3(54.0, 0.0, 0.0)), 2.1, 2.35, 11.4, 20, tube_met, true, true)
	_add_cyl(st_smooth, _xf(Vector3(dx1, 48.5, dz1 + 23.4), Vector3(54.0, 0.0, 0.0)), 2.45, 2.45, 1.2, 20, steel_dk, true, true)
	_add_cyl(st_smooth, _xf(Vector3(dx1, 48.9, dz1 + 23.9), Vector3(54.0, 0.0, 0.0)), 1.80, 1.80, 0.35, 20, slit_blk, true, true)

	# 5. SECONDARY AUXILIARY DOME (22m diameter, east side — Matching Concrete Pilasters, Catwalk Handrail & Curved Arch Shutter!)
	var dx2 := 30.0
	var dz2 := -10.0
	_add_cyl(st_smooth, _xf(Vector3(dx2, 18.0, dz2)), 13.8, 13.2, 16.5, 28, conc, true, true)
	for bi2 in range(8):
		var ba2 := float(bi2) * TAU / 8.0
		_add_box(st_arch, _xf(Vector3(dx2 + cos(ba2) * 13.4, 17.6, dz2 + sin(ba2) * 13.4), Vector3(0.0, -rad_to_deg(ba2), 0.0)), Vector3(1.8, 15.6, 1.4), conc_dk)
	_add_cyl(st_steel, _xf(Vector3(dx2, 26.0, dz2)), 15.0, 15.0, 0.65, 28, steel_dk, true, true)
	for ci2 in range(18):
		var a0 := float(ci2) * TAU / 18.0
		var a1 := float(ci2 + 1) * TAU / 18.0
		var p0 := Vector3(dx2 + cos(a0) * 14.8, 26.3, dz2 + sin(a0) * 14.8)
		var p1 := Vector3(dx2 + cos(a1) * 14.8, 26.3, dz2 + sin(a1) * 14.8)
		_add_beam(st_steel, p0, p0 + Vector3(0.0, 1.35, 0.0), 0.11, steel_dk)
		_add_beam(st_steel, p0 + Vector3(0.0, 1.35, 0.0), p1 + Vector3(0.0, 1.35, 0.0), 0.11, dome_rib)
	_add_dome(st_smooth, _xf(Vector3(dx2, 26.2, dz2)), 13.0, 13.8, 12, 28, dome_w)
	add_curved_shutter.call(dx2, 26.2, dz2, 13.0, 13.8, 1.65, 1.05)

	# 6. AAA Summit Helipad (SE Terrace) with Connected Outer/Mid Perimeter Safety Netting Frame, Windsock & Touchdown Lights!
	var hx := 26.0
	var hz := 22.0
	_add_cyl(st_arch, _xf(Vector3(hx, 7.6, hz)), 13.8, 13.8, 1.2, 24, pad_dk, true, true)
	_add_cyl(st_arch, _xf(Vector3(hx, 8.25, hz)), 11.6, 11.6, 0.22, 24, pad_yel, true, true)
	_add_cyl(st_arch, _xf(Vector3(hx, 8.35, hz)), 10.3, 10.3, 0.22, 24, pad_dk, true, true)
	_add_box(st_arch, _xf(Vector3(hx - 3.0, 8.52, hz)), Vector3(1.5, 0.20, 8.6), pad_yel)
	_add_box(st_arch, _xf(Vector3(hx + 3.0, 8.52, hz)), Vector3(1.5, 0.20, 8.6), pad_yel)
	_add_box(st_arch, _xf(Vector3(hx, 8.52, hz)), Vector3(6.8, 0.20, 1.5), pad_yel)
	# Connected perimeter aviation safety netting frame (radial outriggers + outer & mid perimeter rings!)
	var heli_lights: Array = []
	for hi in range(12):
		var ha0 := float(hi) * TAU / 12.0
		var ha1 := float(hi + 1) * TAU / 12.0
		var hp0 := Vector3(hx + cos(ha0) * 13.6, 8.05, hz + sin(ha0) * 13.6)
		var hp1 := Vector3(hx + cos(ha0) * 15.4, 8.55, hz + sin(ha0) * 15.4)
		var hp1_n := Vector3(hx + cos(ha1) * 15.4, 8.55, hz + sin(ha1) * 15.4)
		var hpm := hp0.lerp(hp1, 0.5)
		var hpm_n := Vector3(hx + cos(ha1) * 14.5, 8.30, hz + sin(ha1) * 14.5)
		_add_beam(st_steel, hp0, hp1, 0.14, steel_dk)
		_add_beam(st_steel, hp1, hp1_n, 0.14, steel_dk)
		_add_beam(st_steel, hpm, hpm_n, 0.09, dome_rib)
		if hi % 2 == 0:
			heli_lights.append(Vector3(hx + cos(ha0) * 13.3, 8.45, hz + sin(ha0) * 13.3))
	# Striped aviation windsock mast at corner of helipad
	_add_cyl(st_steel, _xf(Vector3(hx + 16.5, 11.5, hz - 9.0)), 0.18, 0.12, 9.0, 8, dome_w, true, true)
	_add_cyl(st_steel, _xf(Vector3(hx + 18.2, 15.6, hz - 9.0), Vector3(0.0, 0.0, 82.0)), 0.55, 0.24, 3.2, 8, steel_red, true, true)

	# 7. Tall 4-Sided X-Braced Red/White Lattice Telemetry & Weather Mast (Rear NE Corner, well clear of helipad!)
	var mx := 44.0
	var mz := -26.0
	var my0 := 7.0
	var mh := 54.0
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in corners:
		_add_beam(st_steel, Vector3(mx + c.x * 3.8, my0, mz + c.y * 3.8), Vector3(mx + c.x * 0.9, my0 + mh, mz + c.y * 0.9), 0.55, steel_red)
	var lvls := [0.0, 13.5, 27.0, 40.5, 52.0]
	for li in range(lvls.size() - 1):
		var y0: float = float(lvls[li]); var y1: float = float(lvls[li + 1])
		var w0 := lerpf(3.8, 0.9, y0 / mh); var w1 := lerpf(3.8, 0.9, y1 / mh)
		for ci in range(4):
			var c0: Vector2 = corners[ci]; var c1: Vector2 = corners[(ci + 1) % 4]
			var p00 := Vector3(mx + c0.x * w0, my0 + y0, mz + c0.y * w0)
			var p10 := Vector3(mx + c1.x * w0, my0 + y0, mz + c1.y * w0)
			var p01 := Vector3(mx + c0.x * w1, my0 + y1, mz + c0.y * w1)
			var p11 := Vector3(mx + c1.x * w1, my0 + y1, mz + c1.y * w1)
			_add_beam(st_steel, p01, p11, 0.30, dome_w)
			# Full diagonal X-bracing on every tier face!
			_add_beam(st_steel, p00, p11, 0.16, dome_w if (li % 2 == 0) else steel_red)
			_add_beam(st_steel, p10, p01, 0.16, dome_w if (li % 2 == 0) else steel_red)
	_add_cyl(st_smooth, _xf(Vector3(mx, my0 + 40.5, mz + 3.0), Vector3(90.0, 0.0, 0.0)), 3.2, 3.2, 1.5, 16, dome_w, true, true)
	_add_cyl(st_steel, _xf(Vector3(mx, my0 + mh + 2.0, mz)), 0.85, 0.45, 2.8, 8, steel_red, true, true)

	# Commit the 4 cleanly separated AAA material passes!
	st_smooth.index()
	st_smooth.generate_normals()
	var smooth_mi := MeshInstance3D.new()
	smooth_mi.name = "ObservatoryDomesSmooth"
	smooth_mi.mesh = st_smooth.commit()
	smooth_mi.material_override = _vcol_mat(0.28, 0.34)
	root.add_child(smooth_mi)

	st_arch.generate_normals()
	var arch_mi := MeshInstance3D.new()
	arch_mi.name = "ObservatoryConcreteArch"
	arch_mi.mesh = st_arch.commit()
	arch_mi.material_override = _make_coastal_masonry_mat()
	root.add_child(arch_mi)

	st_steel.generate_normals()
	var steel_mi := MeshInstance3D.new()
	steel_mi.name = "ObservatorySteelIndustrial"
	steel_mi.mesh = st_steel.commit()
	steel_mi.material_override = _make_weathered_steel_mat(0.16, -10.0, 1.45)
	root.add_child(steel_mi)

	st_glass.generate_normals()
	var glass_mi := MeshInstance3D.new()
	glass_mi.name = "ObservatoryArchGlass"
	glass_mi.mesh = st_glass.commit()
	glass_mi.material_override = _vcol_mat(0.06, 0.36)
	root.add_child(glass_mi)

	# Glowing red aviation beacons on both dome crowns & mast apex + green helipad perimeter touchdown lights!
	var beacon_mat := _emissive_mat(Color(1.0, 0.22, 0.14), 5.0)
	var bcn_sp := SphereMesh.new()
	bcn_sp.radius = 0.95
	bcn_sp.height = 1.9
	for bpos in [Vector3(dx1, 54.0, dz1), Vector3(dx2, 40.2, dz2), Vector3(mx, my0 + mh + 3.8, mz)]:
		var bm := MeshInstance3D.new()
		bm.mesh = bcn_sp
		bm.material_override = beacon_mat
		bm.position = bpos
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bm)

	var hlight_mat := _emissive_mat(Color(0.22, 1.0, 0.45), 4.2)
	var hlight_sp := SphereMesh.new()
	hlight_sp.radius = 0.35
	hlight_sp.height = 0.70
	for hpos in heli_lights:
		var hm := MeshInstance3D.new()
		hm.mesh = hlight_sp
		hm.material_override = hlight_mat
		hm.position = hpos
		hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(hm)

	# Tight per-element flight-sim colliders (terrace, helipad deck, ops hall, twin domes, protruding telescope barrel & full 57m telemetry mast!)
	_add_box_col(root, Vector3(0.0, -9.0, 0.0), Vector3(114.0, 32.0, 84.0))
	_add_box_col(root, Vector3(hx, 7.6, hz), Vector3(28.0, 1.6, 28.0))               # Helipad deck top at y = 8.4
	_add_box_col(root, Vector3(4.0, 13.5, -6.0), Vector3(66.0, 13.0, 38.0))
	_add_box_col(root, Vector3(dx1, 20.0, dz1), Vector3(46.0, 23.0, 46.0))
	_add_box_col(root, Vector3(dx1, 42.0, dz1), Vector3(34.0, 23.0, 34.0))
	_add_box_col(root, Vector3(dx1, 46.5, dz1 + 20.5), Vector3(6.0, 9.0, 11.5))    # Protruding optical telescope barrel!
	_add_box_col(root, Vector3(dx2, 24.5, dz2), Vector3(28.0, 31.0, 28.0))
	_add_box_col(root, Vector3(mx, my0 + mh * 0.5 + 1.5, mz), Vector3(7.6, mh + 5.0, 7.6))
	return root

# ==============================================================================
# #20 LARGE DEEP-SPACE PARABOLIC SATELLITE DISH (TRACKING ARRAY LANDMARK)
# ==============================================================================
static func build_large_satellite_dish(
	parent: Node3D,
	pos: Vector3,
	rot_y: float = 0.0,
	dish_radius: float = 22.0,
	elev_deg: float = 36.0,
	include_bunker: bool = true
) -> Node3D:
	var root := Node3D.new()
	root.name = "SatelliteDish"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.58, 0.59, 0.57)
	var conc_dk := Color(0.36, 0.37, 0.36)
	var dish_w := Color(0.94, 0.96, 0.98)
	var dish_back := Color(0.68, 0.72, 0.76)
	var steel := Color(0.46, 0.50, 0.55)
	var accent_red := Color(0.84, 0.22, 0.16)
	var glass := Color(0.14, 0.38, 0.52)

	var scale_k: float = dish_radius / 22.0
	var ped_h: float = 18.0 * scale_k
	var ped_r: float = 7.2 * scale_k

	# Deep 34m volcanic concrete foundation plinth (zero floating corners on steep island ridges)
	_add_frustum(st, _xf(Vector3(0.0, -34.0, 0.0)), Vector2(ped_r * 3.4, ped_r * 3.4), Vector2(ped_r * 2.5, ped_r * 2.5), 37.5, conc_dk, conc)
	# Heavy cylindrical concrete azimuth pedestal + turntable ring
	_add_cyl(st, _xf(Vector3(0.0, 3.5 + ped_h * 0.5, 0.0)), ped_r * 1.12, ped_r * 0.92, ped_h, 16, conc, true, true)
	_add_cyl(st, _xf(Vector3(0.0, 3.5 + ped_h + 1.4, 0.0)), ped_r * 1.05, ped_r * 1.05, 2.8, 16, steel, true, true)

	# Structural Steel Elevation Yoke A-Frame
	var pivot := Vector3(0.0, 3.5 + ped_h + 7.5 * scale_k, 0.0)
	var yoke_w: float = 5.4 * scale_k
	for sx in [-1.0, 1.0]:
		_add_beam(st, Vector3(sx * yoke_w * 1.15, 3.5 + ped_h + 1.5, -2.5 * scale_k), Vector3(sx * yoke_w, pivot.y, 0.0), 1.05 * scale_k, steel)
		_add_beam(st, Vector3(sx * yoke_w * 1.15, 3.5 + ped_h + 1.5, 2.5 * scale_k), Vector3(sx * yoke_w, pivot.y, 0.0), 1.05 * scale_k, steel)
	_add_beam(st, Vector3(-yoke_w, pivot.y, 0.0), Vector3(yoke_w, pivot.y, 0.0), 1.2 * scale_k, steel)

	# Tilted Parabolic Dish Transform (elev_deg above horizon, facing +Z local)
	# Offset dish vertex +2.2*scale_k forward along dish +Z so elevation yoke stays cleanly behind the mirror
	var dish_basis := Basis(Vector3.RIGHT, deg_to_rad(-elev_deg))
	var yoke_xf := Transform3D(dish_basis, pivot)
	var dish_origin := pivot + dish_basis * Vector3(0.0, 0.0, 2.2 * scale_k)
	var dish_xf := Transform3D(dish_basis, dish_origin)

	# Steel hub collar + counterweight housing cleanly behind the dish vertex
	_add_cyl(st, yoke_xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, 0.6 * scale_k)), 2.8 * scale_k, 3.2 * scale_k, 2.8 * scale_k, 12, steel, true, true)
	_add_box(st, yoke_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -3.6 * scale_k)), Vector3(8.5 * scale_k, 6.2 * scale_k, 6.2 * scale_k), conc_dk, steel)

	# True Multi-Ring Concave Paraboloid Bowl (both gleaming front reflective surface + truss back)
	var segs := 20
	var rings := 5
	var depth_k: float = 0.24 * dish_radius
	for ri in range(rings):
		var f0 := float(ri) / float(rings)
		var f1 := float(ri + 1) / float(rings)
		var r0 := f0 * dish_radius
		var r1 := f1 * dish_radius
		var z0 := f0 * f0 * depth_k
		var z1 := f1 * f1 * depth_k
		var c_front := dish_w.lerp(Color(0.86, 0.90, 0.94), f1 * 0.35)
		var c_back := dish_back.darkened(0.12 * f1)
		for si in range(segs):
			var a0 := float(si) * TAU / float(segs)
			var a1 := float(si + 1) * TAU / float(segs)
			var p00 := dish_xf * Vector3(cos(a0) * r0, sin(a0) * r0, z0)
			var p01 := dish_xf * Vector3(cos(a1) * r0, sin(a1) * r0, z0)
			var p10 := dish_xf * Vector3(cos(a0) * r1, sin(a0) * r1, z1)
			var p11 := dish_xf * Vector3(cos(a1) * r1, sin(a1) * r1, z1)
			# Front reflective face
			_add_tri(st, p00, p10, p11, c_front)
			if ri > 0:
				_add_tri(st, p00, p11, p01, c_front)
			# Back structural face (offset slightly -0.85m along dish -Z for solid thickness)
			var back_off := dish_basis * Vector3(0.0, 0.0, -0.85 * scale_k)
			_add_tri(st, p00 + back_off, p11 + back_off, p10 + back_off, c_back)
			if ri > 0:
				_add_tri(st, p00 + back_off, p01 + back_off, p11 + back_off, c_back)

	# Structural Curved Radial Back Ribs (3 parabolic segments offset -1.45m behind mirror so zero bleed-through!)
	var rib_fracs := [0.14, 0.44, 0.74, 0.99]
	for si in range(0, segs, 2):
		var a := float(si) * TAU / float(segs)
		var ca := cos(a)
		var sa := sin(a)
		for r_i in range(rib_fracs.size() - 1):
			var fa: float = rib_fracs[r_i]
			var fb: float = rib_fracs[r_i + 1]
			var p_a := dish_xf * Vector3(ca * dish_radius * fa, sa * dish_radius * fa, fa * fa * depth_k - 1.45 * scale_k)
			var p_b := dish_xf * Vector3(ca * dish_radius * fb, sa * dish_radius * fb, fb * fb * depth_k - 1.45 * scale_k)
			_add_beam(st, p_a, p_b, 0.50 * scale_k, steel)
	for si in range(segs):
		var a0 := float(si) * TAU / float(segs)
		var a1 := float(si + 1) * TAU / float(segs)
		var rim0 := dish_xf * Vector3(cos(a0) * dish_radius, sin(a0) * dish_radius, depth_k)
		var rim1 := dish_xf * Vector3(cos(a1) * dish_radius, sin(a1) * dish_radius, depth_k)
		_add_beam(st, rim0, rim1, 0.65 * scale_k, accent_red if (si % 4 == 0) else dish_back)

	# Quadrupod Feed-Horn Receiver Struts + Focal Pod
	var focal_pt := dish_xf * Vector3(0.0, 0.0, dish_radius * 0.78)
	for fi in range(4):
		var fa := float(fi) * TAU / 4.0 + PI * 0.25
		var base_r := dish_radius * 0.66
		var base_z := 0.66 * 0.66 * depth_k
		var strut_base := dish_xf * Vector3(cos(fa) * base_r, sin(fa) * base_r, base_z)
		_add_beam(st, strut_base, focal_pt, 0.52 * scale_k, steel)
	_add_cyl(st, dish_xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, dish_radius * 0.78)), 2.2 * scale_k, 1.5 * scale_k, 4.4 * scale_k, 10, accent_red, true, true)

	# Optional Adjacent Dish Operations Bunker (tucked tightly beside pedestal on graded summit pad)
	var bx := ped_r * 1.45 + 5.5
	var bz := -ped_r * 0.55
	if include_bunker:
		_add_frustum(st, _xf(Vector3(bx, -22.0, bz)), Vector2(20.0, 16.0), Vector2(17.0, 13.0), 24.5, conc_dk, conc)
		_add_box(st, _xf(Vector3(bx, 5.2, bz)), Vector3(15.5, 5.6, 11.5), conc, conc_dk)
		_add_box(st, _xf(Vector3(bx, 5.8, bz + 5.9)), Vector3(9.5, 2.0, 0.5), glass)

	_commit_mesh(root, st, _vcol_mat(0.48, 0.26), "SatelliteDishMesh")
	# Glowing red aviation warning beacon at the feed-horn apex
	var beacon_mat := _emissive_mat(Color(1.0, 0.22, 0.14), 4.2)
	var bm := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.95 * scale_k
	sp.height = 1.9 * scale_k
	bm.mesh = sp
	bm.material_override = beacon_mat
	bm.position = focal_pt + dish_basis * Vector3(0.0, 0.0, 2.8 * scale_k)
	bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bm)

	# Tight per-element colliders (pedestal, full-width dish bowl, protruding feed-horn, and optional bunker)
	_add_box_col(root, Vector3(0.0, -8.0 + ped_h * 0.5, 0.0), Vector3(ped_r * 2.6, 24.0 + ped_h, ped_r * 2.6))
	_add_box_col(root, dish_origin + dish_basis * Vector3(0.0, 0.0, depth_k * 0.55), Vector3(dish_radius * 1.95, dish_radius * 1.55, dish_radius * 1.45))
	_add_box_col(root, focal_pt, Vector3(5.5 * scale_k, 5.5 * scale_k, 6.5 * scale_k))
	if include_bunker:
		_add_box_col(root, Vector3(bx, -3.5, bz), Vector3(17.5, 23.0, 13.5))
	return root

# ==============================================================================
# AAA PROCEDURAL TRI-PLANAR PBR SHADERS & HIGH-RES GEOLOGICAL SCULPTING HELPERS
# ==============================================================================
static func _make_volcanic_rock_mat(
	moss_strength: float = 0.85,
	wet_level: float = 0.0,
	heat_glow_y: float = -9999.0,
	heat_center_xz: Vector2 = Vector2.ZERO
) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float moss_strength = 0.85;
uniform float wet_level = 0.0;
uniform float heat_glow_y = -9999.0;
uniform vec2 heat_center_xz = vec2(0.0, 0.0);

varying vec3 v_wpos;
varying vec3 v_wnorm;

float h21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	mat2 r = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * n2(p);
		p = r * p * 2.03 + vec2(13.1, 7.7);
		a *= 0.5;
	}
	return v;
}
float ridged_fbm(vec2 p) {
	float v = 0.0; float a = 0.52;
	mat2 r = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		float n = 1.0 - abs(2.0 * n2(p) - 1.0);
		v += a * n * n;
		p = r * p * 2.12 + vec2(7.3, 11.9);
		a *= 0.48;
	}
	return v;
}
float tri_ridged(vec3 p, vec3 w, float s) {
	return ridged_fbm(p.zy * s) * w.x + ridged_fbm(p.xz * s) * w.y + ridged_fbm(p.xy * s) * w.z;
}
float tri_fbm(vec3 p, vec3 w, float s) {
	return fbm(p.zy * s) * w.x + fbm(p.xz * s) * w.y + fbm(p.xy * s) * w.z;
}
void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 wn = normalize(v_wnorm);
	vec3 tw = pow(abs(wn), vec3(4.0));
	tw /= max(tw.x + tw.y + tw.z, 0.0001);

	// Sharp multi-scale ridged basalt cleavage, vertical columnar joints & stepped volcanic strata
	float macro = tri_fbm(v_wpos, tw, 0.024);
	float ridged_med = tri_ridged(v_wpos, tw, 0.095);
	float ridged_fine = tri_ridged(v_wpos, tw, 0.34);
	float col_joint = ridged_fbm(v_wpos.xz * 0.14 + vec2(v_wpos.y * 0.015, -v_wpos.y * 0.015));
	float strata_raw = fract(v_wpos.y * 0.18 + macro * 1.45);
	float strata_step = smoothstep(0.08, 0.22, strata_raw) * (1.0 - smoothstep(0.76, 0.94, strata_raw));
	float crevice = smoothstep(0.18, 0.62, ridged_med * 0.68 + col_joint * 0.32);

	// Chiseled basalt value hierarchy: deep charcoal fracture crevices, weathered slate faces, sun-bleached ridges
	bool is_volc = (heat_glow_y > -5000.0);
	vec3 basalt_crevice = is_volc ? vec3(0.038, 0.038, 0.045) : vec3(0.065, 0.070, 0.080);
	vec3 basalt_face = is_volc ? vec3(0.115, 0.112, 0.120) : vec3(0.20, 0.205, 0.220);
	vec3 basalt_ochre = is_volc ? vec3(0.205, 0.192, 0.184) : vec3(0.32, 0.295, 0.265);
	vec3 col = mix(basalt_crevice, basalt_face, 0.22 + 0.78 * crevice);
	col = mix(col, basalt_ochre, strata_step * 0.28 + smoothstep(0.62, 0.92, ridged_fine) * 0.26);
	col *= 0.80 + 0.36 * macro;

	// High-frequency fractured moss mask (clings to rough shelves & cracks instead of airbrushed paint!)
	float moss_break = ridged_fine * 0.55 + macro * 0.45;
	float up_mask = smoothstep(0.46, 0.72, wn.y + (moss_break - 0.5) * 0.42);
	float above_surf = smoothstep(wet_level + 8.0, wet_level + 18.0, v_wpos.y);
	float m_t = up_mask * above_surf * moss_strength;
	vec3 moss_dk = vec3(0.08, 0.21, 0.065);
	vec3 moss_sun = vec3(0.20, 0.38, 0.12);
	vec3 moss_col = mix(moss_dk, moss_sun, smoothstep(0.25, 0.78, ridged_fine * 0.6 + macro * 0.4));
	col = mix(col, moss_col, m_t * 0.92);

	// Wet dark glossy sea-spray zone (0..9m) + animated crisp white splash froth collar right along the waterline!
	float wet_t = 0.0;
	float spray_foam = 0.0;
	if (!is_volc) {
		wet_t = 1.0 - smoothstep(wet_level - 0.5, wet_level + 8.5 + macro * 3.5, v_wpos.y);
		col = mix(col, col * 0.42, wet_t * 0.88);
		float wave_h = wet_level + 1.6 + 1.2 * sin(TIME * 1.4 + v_wpos.x * 0.12 + v_wpos.z * 0.11) + (ridged_fine - 0.5) * 2.0;
		float foam_band = (1.0 - smoothstep(wave_h - 1.4, wave_h + 1.4, v_wpos.y)) * smoothstep(wet_level - 1.2, wet_level + 0.15, v_wpos.y);
		float foam_lace = smoothstep(0.32, 0.74, ridged_fine * 0.65 + n2(v_wpos.xz * 0.45 + vec2(TIME * 0.35, -TIME * 0.28)) * 0.35);
		spray_foam = clamp(foam_band * foam_lace * 0.95, 0.0, 0.95);
		col = mix(col, vec3(0.92, 0.97, 0.99), spray_foam);
	}

	// True 2-scale normalized analytic normal perturbation ((h0 - hx) / eps) for crisp chiseled basalt cleavage!
	float eps1 = 0.26;
	float h0 = tri_ridged(v_wpos, tw, 0.22);
	float hx = tri_ridged(v_wpos + vec3(eps1, 0.0, 0.0), tw, 0.22);
	float hy = tri_ridged(v_wpos + vec3(0.0, eps1, 0.0), tw, 0.22);
	float hz = tri_ridged(v_wpos + vec3(0.0, 0.0, eps1), tw, 0.22);
	vec3 g1 = vec3(h0 - hx, (h0 - hy) * 1.15, h0 - hz) / eps1;

	float eps2 = 0.09;
	float f0 = tri_ridged(v_wpos, tw, 0.95);
	float fx = tri_ridged(v_wpos + vec3(eps2, 0.0, 0.0), tw, 0.95);
	float fy = tri_ridged(v_wpos + vec3(0.0, eps2, 0.0), tw, 0.95);
	float fz = tri_ridged(v_wpos + vec3(0.0, 0.0, eps2), tw, 0.95);
	vec3 g2 = vec3(f0 - fx, f0 - fy, f0 - fz) / eps2;

	float bump_w = mix(0.85, 0.22, m_t) * (1.0 - spray_foam * 0.7);
	vec3 pnorm = normalize(wn + (g1 * 0.55 + g2 * 0.14) * bump_w);
	NORMAL = normalize((VIEW_MATRIX * vec4(pnorm, 0.0)).xyz);

	// Volcanic inward magma glow OR cool turquoise ocean-bounce fill under coastal sea-arch vaults!
	vec3 emit = vec3(0.0);
	if (is_volc) {
		vec2 d_xz = v_wpos.xz - heat_center_xz;
		float r_xz = length(d_xz);
		vec2 to_c = (r_xz > 0.01) ? (-d_xz / r_xz) : vec2(0.0);
		float inward = smoothstep(-0.1, 0.65, dot(normalize(vec2(wn.x, wn.z) + vec2(1e-5)), to_c));
		float radial_m = 1.0 - smoothstep(95.0, 175.0, r_xz);
		float height_m = (1.0 - smoothstep(heat_glow_y - 2.0, heat_glow_y + 28.0, v_wpos.y));
		float underside_m = 0.45 + 0.55 * clamp(-wn.y * 0.7 + 0.4, 0.0, 1.0);
		float gt = inward * radial_m * height_m * underside_m;
		emit = vec3(1.0, 0.28, 0.04) * gt * (0.28 + 0.55 * crevice);
	} else {
		float vault_bounce = clamp(-wn.y * 0.75 + 0.20, 0.0, 1.0) * (1.0 - smoothstep(wet_level, wet_level + 85.0, v_wpos.y));
		emit = vec3(0.04, 0.14, 0.19) * vault_bounce * (0.55 + 0.45 * crevice) + vec3(0.24, 0.30, 0.34) * spray_foam;
	}

	float obsidian_sheen = is_volc ? smoothstep(0.55, 0.85, ridged_fine) * 0.35 : 0.0;
	ALBEDO = col;
	EMISSION = emit;
	ROUGHNESS = mix(mix(0.88 - obsidian_sheen * 0.42, 0.94, m_t), 0.22, wet_t * (1.0 - spray_foam));
	SPECULAR = mix(0.24 + obsidian_sheen * 0.28, 0.64, wet_t);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("moss_strength", moss_strength)
	m.set_shader_parameter("wet_level", wet_level)
	m.set_shader_parameter("heat_glow_y", heat_glow_y)
	m.set_shader_parameter("heat_center_xz", heat_center_xz)
	return m

static func _make_weathered_steel_mat(
	rust_strength: float = 0.65,
	wet_level: float = 0.0,
	panel_scale: float = 1.0
) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float rust_strength = 0.65;
uniform float wet_level = 0.0;
uniform float panel_scale = 1.0;

varying vec3 v_wpos;
varying vec3 v_wnorm;
varying vec3 v_lpos;
varying vec3 v_lnorm;
varying vec3 v_vcol;

float h21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
	           mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * n2(p);
		p = p * 2.04 + vec2(13.7, 29.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_lpos = VERTEX;
	v_lnorm = normalize(NORMAL);
	v_vcol = COLOR.rgb;
}

void fragment() {
	vec3 wn = normalize(v_wnorm);
	vec3 ln = normalize(v_lnorm);
	vec3 wl = pow(abs(ln), vec3(4.0));
	wl /= max(0.001, wl.x + wl.y + wl.z);
	vec3 ww = pow(abs(wn), vec3(4.0));
	ww /= max(0.001, ww.x + ww.y + ww.z);

	// Local/object-space hull plate seams (staggered horizontal naval strakes aligned cleanly to the ship!)
	float ps = panel_scale;
	vec2 lx = v_lpos.zy * vec2(0.11, 0.42) * ps;
	float row_x = floor(lx.y);
	vec2 gx = abs(fract(vec2(lx.x + mod(row_x, 2.0) * 0.5, lx.y)) - 0.5);
	float seam_x = smoothstep(0.465, 0.496, max(gx.x * 0.92, gx.y));

	vec2 lz = v_lpos.xy * vec2(0.14, 0.42) * ps;
	float row_z = floor(lz.y);
	vec2 gz = abs(fract(vec2(lz.x + mod(row_z, 2.0) * 0.5, lz.y)) - 0.5);
	float seam_z = smoothstep(0.465, 0.496, max(gz.x * 0.92, gz.y));
	float seam = seam_x * wl.x + seam_z * wl.z;

	// World-space gravity rust drip streaks (always drip vertically downward with gravity!)
	float drip_x = fbm(vec2(v_wpos.z * 0.60, v_wpos.y * 0.09));
	float drip_z = fbm(vec2(v_wpos.x * 0.60, v_wpos.y * 0.09));
	float drip_y = fbm(v_wpos.xz * 0.22);
	float drip = drip_x * ww.x + drip_y * ww.y + drip_z * ww.z;

	float blotch = fbm(v_lpos.zy * 0.14) * wl.x + fbm(v_lpos.xz * 0.14) * wl.y + fbm(v_lpos.xy * 0.14) * wl.z;
	float pit = fbm(v_lpos.zy * 1.15) * wl.x + fbm(v_lpos.xz * 1.15) * wl.y + fbm(v_lpos.xy * 1.15) * wl.z;

	// Strict local-space teak wood deck detection (only upward local deck surfaces with warm teak color, NEVER rusted roofs!)
	float is_deck = smoothstep(0.84, 0.94, ln.y) * smoothstep(0.06, 0.14, v_vcol.r - v_vcol.b) * smoothstep(0.28, 0.34, v_vcol.g);
	// Smooth longitudinal bow-to-stern teak deck planks along local X (anti-aliased at distance via fwidth!)
	float px_fw = max(0.02, fwidth(v_lpos.x * 1.45));
	float plank_line = smoothstep(0.46 - px_fw, 0.495, abs(fract(v_lpos.x * 1.45) - 0.5)) * (1.0 - smoothstep(0.18, 0.45, px_fw));
	float plank_grain = fbm(vec2(v_lpos.x * 1.8, v_lpos.z * 0.22));

	// Rust & corrosion mask driven by vertical drips, plate seams, and blotches
	float rust_mask = smoothstep(0.45, 0.73, blotch * 0.60 + drip * 0.48 + seam * 0.20 + (pit - 0.5) * 0.20) * rust_strength;
	rust_mask *= (1.0 - is_deck * 0.65);

	vec3 rust_dark = vec3(0.24, 0.10, 0.05);
	vec3 rust_orange = vec3(0.50, 0.20, 0.08);
	vec3 rust_col = mix(rust_dark, rust_orange, smoothstep(0.30, 0.75, pit));

	// Subtle per-panel weathered paint variation + refined seam contrast (0.13 max instead of heavy graph paper!)
	vec3 base_col = v_vcol * (0.88 + 0.24 * blotch) * (1.0 - seam * 0.13);
	base_col = mix(base_col, base_col * (0.86 + 0.24 * plank_grain) * (1.0 - plank_line * 0.18), is_deck);
	vec3 col = mix(base_col, rust_col, clamp(rust_mask, 0.0, 0.90));

	// Waterline dark marine algae, salt-crust barnacles & glossy wet surf sheen (world-space height!)
	float wet_h = v_wpos.y - wet_level;
	float wet_t = 1.0 - smoothstep(-0.4, 3.4, wet_h + (blotch - 0.5) * 1.5);
	float algae_t = (1.0 - smoothstep(-0.8, 2.6, wet_h + (pit - 0.5) * 1.2)) * smoothstep(-3.2, -0.3, wet_h);
	float salt_crust = smoothstep(0.55, 0.82, pit) * smoothstep(0.4, 2.8, wet_h) * (1.0 - smoothstep(2.8, 4.6, wet_h));
	col = mix(col, vec3(0.08, 0.14, 0.07), algae_t * 0.68);
	col = mix(col, vec3(0.68, 0.66, 0.60), salt_crust * 0.34);
	col = mix(col, col * 0.58, wet_t * 0.52);

	float bump_h = pit * 0.30 - seam * 0.28 - plank_line * is_deck * 0.18;
	vec3 grad = vec3(dFdx(bump_h), dFdy(bump_h), 0.0);
	NORMAL = normalize(NORMAL - grad * 1.4);

	ALBEDO = col;
	METALLIC = mix(mix(0.40, 0.08, rust_mask), 0.04, is_deck) * (1.0 - algae_t);
	ROUGHNESS = mix(mix(0.54, 0.88, max(rust_mask, is_deck * 0.82)), 0.16, wet_t);
	SPECULAR = mix(0.40, 0.68, wet_t);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("rust_strength", rust_strength)
	m.set_shader_parameter("wet_level", wet_level)
	m.set_shader_parameter("panel_scale", panel_scale)
	return m

static func _add_sculpted_basalt(
	st: SurfaceTool,
	base_pos: Vector3,
	rad_x: float,
	rad_z: float,
	height: float,
	seed_val: float,
	segs: int = 16,
	rings: int = 12,
	flat_crown: float = 0.0
) -> void:
	# High-res chiseled terraced volcanic basalt outcrop (angular ridge steps & stratified cliff shelves, zero Play-Doh!)
	var ring_verts: Array = []
	for ri in range(rings + 1):
		var t := float(ri) / float(rings)
		# Quantized geological terrace shelves + broad talus base tapering into craggy fractured summit
		var strata_terrace: float = floorf(t * 4.5) / 4.5
		var t_step := lerpf(t, strata_terrace, 0.22)
		var profile := lerpf(1.26, lerpf(0.18, 0.56, flat_crown), pow(t_step, 1.06))
		var y := base_pos.y + t * height
		var cur: Array = []
		for si in range(segs):
			var a := float(si) * TAU / float(segs)
			# Sharp ridged angular flutes (1 - |sin|) for fractured basalt column silhouettes
			var r1 := (1.0 - absf(sin(a * 2.5 + seed_val * 1.3 + t * 0.8))) * 0.24
			var r2 := (1.0 - absf(cos(a * 4.5 - seed_val * 2.1 + t * 2.2))) * 0.14
			var r3 := sin(a * 7.0 + seed_val * 3.7 - t * 1.9) * 0.06
			var n := 0.84 + r1 + r2 + r3
			var y_off := (height * 0.045 * sin(a * 3.0 + seed_val) + height * 0.025 * cos(a * 5.0 - seed_val)) * sin(t * PI)
			var lean_x := sin(seed_val * 1.9) * rad_x * 0.16 * t
			var lean_z := cos(seed_val * 2.3) * rad_z * 0.16 * t
			cur.append(Vector3(
				base_pos.x + lean_x + cos(a) * rad_x * profile * n,
				y + y_off,
				base_pos.z + lean_z + sin(a) * rad_z * profile * n
			))
		ring_verts.append(cur)

	for ri in range(rings):
		var r0: Array = ring_verts[ri]
		var r1: Array = ring_verts[ri + 1]
		for si in range(segs):
			var sn := (si + 1) % segs
			st.add_vertex(r0[si]); st.add_vertex(r0[sn]); st.add_vertex(r1[sn])
			st.add_vertex(r0[si]); st.add_vertex(r1[sn]); st.add_vertex(r1[si])

	var top_ring: Array = ring_verts[rings]
	var apex := Vector3(
		base_pos.x + sin(seed_val * 1.9) * rad_x * 0.16,
		base_pos.y + height * lerpf(1.06, 1.01, flat_crown),
		base_pos.z + cos(seed_val * 2.3) * rad_z * 0.16
	)
	for si in range(segs):
		var sn := (si + 1) % segs
		st.add_vertex(top_ring[si]); st.add_vertex(top_ring[sn]); st.add_vertex(apex)

static func _add_craggy_rock(
	st: SurfaceTool,
	base_pos: Vector3,
	rad_x: float,
	rad_z: float,
	height: float,
	seed_val: float,
	side_col: Color,
	top_col: Color,
	segs: int = 8
) -> void:
	var rings := 4
	var prev_ring: Array = []
	for ri in range(rings + 1):
		var t := float(ri) / float(rings)
		var y := base_pos.y + t * height
		var taper := lerpf(1.18, 0.14, pow(t, 1.15))
		var cur_ring: Array = []
		for si in range(segs):
			var a := float(si) * TAU / float(segs)
			var n := 1.0 + 0.24 * sin(a * 3.0 + seed_val + t * 2.4) + 0.14 * cos(a * 5.0 - seed_val * 1.7 + t * 3.1)
			var y_jit := (0.08 * height * sin(a * 2.0 + seed_val * 2.3)) if (ri > 0 and ri < rings) else 0.0
			cur_ring.append(Vector3(
				base_pos.x + cos(a) * rad_x * taper * n,
				y + y_jit,
				base_pos.z + sin(a) * rad_z * taper * n
			))
		if ri > 0:
			for si in range(segs):
				var sn := (si + 1) % segs
				var c := top_col if (ri == rings and (si % 2 == 0)) else (side_col.darkened(0.08 * float((si + ri) % 3)))
				_add_quad(st, prev_ring[si], prev_ring[sn], cur_ring[sn], cur_ring[si], c)
		prev_ring = cur_ring
	var apex := Vector3(
		base_pos.x + sin(seed_val * 3.1) * rad_x * 0.12,
		base_pos.y + height * 1.09,
		base_pos.z + cos(seed_val * 2.7) * rad_z * 0.12
	)
	for si in range(segs):
		var sn := (si + 1) % segs
		_add_tri(st, prev_ring[si], prev_ring[sn], apex, top_col)

static func _make_reef_shoal_mat(tint: Color = Color(0.10, 0.72, 0.76), max_alpha: float = 0.56) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 reef_color : source_color = vec4(0.10, 0.72, 0.76, 0.56);
float h21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 2.0;
	float m1 = n2(UV * 6.5 + vec2(TIME * 0.05, -TIME * 0.04));
	float m2 = n2(UV * 14.0 - vec2(TIME * 0.08, TIME * 0.06));
	float patch = m1 * 0.65 + m2 * 0.35;
	float edge = 1.0 - smoothstep(0.32, 0.98, r + (patch - 0.5) * 0.32);
	float a = clamp(edge * (0.55 + 0.45 * patch) * reef_color.a, 0.0, 0.72);
	if (a < 0.015) discard;
	// Pure vivid tropical turquoise-emerald shallow reef shoal (NO white override!)
	vec3 deep_teal = reef_color.rgb * vec3(0.70, 0.88, 0.95);
	vec3 shallow_aqua = reef_color.rgb * vec3(1.18, 1.12, 1.05);
	ALBEDO = mix(deep_teal, shallow_aqua, smoothstep(0.25, 0.82, (1.0 - r) * 0.75 + patch * 0.45));
	ALPHA = a;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("reef_color", Color(tint.r, tint.g, tint.b, max_alpha))
	return m

static func _make_soft_foam_mat(tint: Color, max_alpha: float = 0.82) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 foam_color : source_color = vec4(0.92, 0.98, 1.0, 0.82);
float h21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 2.0;
	float ang = atan(d.y, d.x);
	// Animated concentric frothy wave-break rings + lacy sea-foam web radiating off rocky shorelines
	float n_warp = n2(UV * 9.5 + vec2(TIME * 0.14, -TIME * 0.12));
	float n_lace = n2(UV * 22.0 - vec2(TIME * 0.22, TIME * 0.18));
	float lace = 1.0 - abs(2.0 * n_lace - 1.0);
	float ring_wave = sin((r * 13.5 - TIME * 1.8) + n_warp * 3.8 + sin(ang * 4.0) * 0.9) * 0.5 + 0.5;
	float ring_band = smoothstep(0.28, 0.86, ring_wave) * smoothstep(0.18, 0.42, r) * (1.0 - smoothstep(0.62, 0.98, r + (n_warp - 0.5) * 0.24));
	float inner_churn = (1.0 - smoothstep(0.22, 0.64, r + (n_warp - 0.5) * 0.22)) * (0.45 + 0.55 * lace);
	float froth = clamp(inner_churn * 0.85 + ring_band * (0.45 + 0.65 * lace), 0.0, 1.0);
	float a = clamp(froth * foam_color.a, 0.0, 0.92);
	if (a < 0.02) discard;
	ALBEDO = mix(foam_color.rgb * 0.86, vec3(0.98, 0.995, 1.0), smoothstep(0.25, 0.78, froth));
	ALPHA = a;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("foam_color", Color(tint.r, tint.g, tint.b, max_alpha))
	return m

static func _make_magma_shader_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec3 v_wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	mat2 r = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * n2(p);
		p = r * p * 2.03 + vec2(9.1, 4.7);
		a *= 0.5;
	}
	return v;
}
void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// 100% mathematically continuous domain-warped tectonic fissure network (ZERO cell seams possible!)
	vec2 p = v_wpos.xz * 0.017;
	vec2 w1 = vec2(fbm(p * 0.85 + vec2(1.7, 3.2)), fbm(p * 0.85 + vec2(6.4, 2.8))) - vec2(0.5);
	vec2 wp = p + w1 * 1.45 + vec2(TIME * 0.008, -TIME * 0.006);

	// 2 intersecting domain-warped FBM zero-contour networks form natural polygonal cooled basalt slabs (~76% dark crust / ~24% molten fissures!)
	float field_a = fbm(wp * 1.25 + vec2(2.1, 5.4));
	float field_b = fbm(wp * 1.35 + vec2(8.7, 1.3) + w1 * 0.9);
	float field_c = fbm(wp * 2.80 - vec2(4.2, 6.1));

	float seam_a = 1.0 - smoothstep(0.008, 0.068, abs(field_a - 0.5));
	float seam_b = 1.0 - smoothstep(0.008, 0.062, abs(field_b - 0.5));
	float seam_c = (1.0 - smoothstep(0.006, 0.042, abs(field_c - 0.5))) * 0.62;
	float fissures = max(max(seam_a, seam_b), seam_c);

	// Localized active upwelling hotspots ONLY at 2 off-center zones
	vec2 rel = v_wpos.xz - vec2(0.0, -250.0);
	float vent_a = exp(-dot(rel - vec2(32.0, -26.0), rel - vec2(32.0, -26.0)) / 1850.0);
	float vent_b = exp(-dot(rel - vec2(-48.0, 28.0), rel - vec2(-48.0, 28.0)) / 1450.0) * 0.68;
	float upwelling = clamp(vent_a + vent_b, 0.0, 1.0);

	float pulse = 0.92 + 0.08 * sin(TIME * 1.4 + w1.x * 7.0);
	float heat = clamp((fissures * 0.92 + upwelling * 0.52 * (0.45 + 0.55 * fissures)) * pulse, 0.0, 1.0);

	// Dark wrinkled pahoehoe basalt crust plates with analytic normal relief
	float wr0 = fbm(wp * 5.2);
	float wrx = fbm((wp + vec2(0.06, 0.0)) * 5.2);
	float wrz = fbm((wp + vec2(0.0, 0.06)) * 5.2);
	vec3 pnorm = normalize(vec3((wr0 - wrx) * 2.4, 1.0, (wr0 - wrz) * 2.4));
	NORMAL = normalize((VIEW_MATRIX * vec4(pnorm, 0.0)).xyz);

	vec3 crust = mix(vec3(0.032, 0.030, 0.035), vec3(0.078, 0.072, 0.074), wr0);
	vec3 crimson = vec3(0.64, 0.05, 0.008);
	vec3 molten = vec3(1.0, 0.28, 0.02);
	vec3 core_hot = vec3(1.0, 0.80, 0.24);

	vec3 glow = mix(vec3(0.0), crimson, smoothstep(0.14, 0.42, heat));
	glow = mix(glow, molten, smoothstep(0.40, 0.74, heat));
	glow = mix(glow, core_hot, smoothstep(0.76, 0.98, heat));

	ALBEDO = mix(crust, glow * 0.35, smoothstep(0.22, 0.70, heat));
	EMISSION = glow * (1.85 + heat * 1.35) * smoothstep(0.12, 0.30, heat);
	ROUGHNESS = mix(0.84 - wr0 * 0.14, 0.28, smoothstep(0.35, 0.85, heat));
	SPECULAR = mix(0.26, 0.48, wr0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

static func _make_volcanic_plume_mat(lit_col: Color, shadow_col: Color, glow_col: Color, glow_str: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec4 lit_color : source_color = vec4(0.62, 0.64, 0.68, 0.46);
uniform vec4 shadow_color : source_color = vec4(0.24, 0.25, 0.28, 0.46);
uniform vec3 under_glow : source_color = vec3(1.0, 0.32, 0.06);
uniform float glow_strength = 0.0;

varying float v_seed;

void vertex() {
	v_seed = fract(sin(dot(NODE_POSITION_WORLD.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * sc.x,
		INV_VIEW_MATRIX[1] * sc.y,
		INV_VIEW_MATRIX[2] * sc.z,
		MODEL_MATRIX[3]
	);
}
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = UV - vec2(0.5);
	float dist = length(p);
	vec2 n_uv = UV * 3.8 + vec2(v_seed * 11.3, v_seed * 7.1) + vec2(TIME * 0.14, -TIME * 0.24);
	float fbm = noise2(n_uv) * 0.56 + noise2(n_uv * 2.2 + vec2(2.4, 1.7)) * 0.30 + noise2(n_uv * 4.5) * 0.14;
	float density = smoothstep(0.49, 0.07, dist + (fbm - 0.5) * 0.28);
	float alpha = density * lit_color.a * (0.68 + 0.42 * fbm);
	if (alpha < 0.015) discard;
	// Physically correct lighting: sunlit upper ash + warm molten magma glow illuminating the UNDERSIDE (p.y > 0 = bottom of quad!)
	float top_shade = clamp(0.55 - p.y * 1.1 + (fbm - 0.5) * 0.4, 0.0, 1.0);
	float bottom_lit = smoothstep(-0.18, 0.42, p.y + (fbm - 0.5) * 0.24) * glow_strength;
	vec3 ash_col = mix(shadow_color.rgb, lit_color.rgb, top_shade);
	ALBEDO = mix(ash_col, under_glow * 1.35, clamp(bottom_lit, 0.0, 0.85));
	ALPHA = clamp(alpha, 0.0, 0.86);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("lit_color", lit_col)
	m.set_shader_parameter("shadow_color", shadow_col)
	m.set_shader_parameter("under_glow", glow_col)
	m.set_shader_parameter("glow_strength", glow_str)
	return m

# ==============================================================================
# #21 ACTIVE CALDERA MAGMA VENT & VOLCANIC PLUME (ARCHIPELAGO FLAVOR #1 — AAA)
# ==============================================================================
static func build_caldera_magma_vent(parent: Node3D, pos: Vector3, radius: float = 152.0) -> Node3D:
	var root := Node3D.new()
	root.name = "CalderaMagmaVent"
	root.position = pos
	parent.add_child(root)

	# 1. Opaque Tectonic Magma Lake seated deeply INSIDE the warped caldera cauldron (32m above flat 195m floor, ~160m below rim!)
	# Single clean PlaneMesh extending cleanly into the warped volcanic cliff walls — ZERO floor poke-through, ZERO rim spill!
	var pool_y := 32.0
	var lake_r := radius * 1.95
	var lava_mi := MeshInstance3D.new()
	lava_mi.name = "CalderaMagmaMesh"
	var lava_plane := PlaneMesh.new()
	lava_plane.size = Vector2(lake_r * 2.0, lake_r * 2.0)
	lava_mi.mesh = lava_plane
	lava_mi.position = Vector3(0.0, pool_y, 0.0)
	lava_mi.material_override = _make_magma_shader_mat()
	lava_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lava_mi)

	# 2. 3 Asymmetric Multi-Tiered Fractured Basalt Headland Clusters anchored on inward-jutting bays (NO ring of lumps!)
	var st_rock := SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var headland_clusters := [
		# Cluster A (SE headland promontory — broad low cooled-lava bench + tall jagged cliff shoulder)
		{"x": 112.0, "z": 58.0, "rx": 46.0, "rz": 32.0, "h": 32.0, "s": 1.3, "fc": 0.42},
		{"x": 92.0, "z": 36.0, "rx": 24.0, "rz": 18.0, "h": 14.0, "s": 2.9, "fc": 0.58},
		# Cluster B (West volcanic headland cliff jutting into the lava bay)
		{"x": -118.0, "z": 24.0, "rx": 52.0, "rz": 36.0, "h": 40.0, "s": 4.4, "fc": 0.25},
		{"x": -94.0, "z": 46.0, "rx": 26.0, "rz": 19.0, "h": 16.5, "s": 6.2, "fc": 0.50},
		# Cluster C (North-Northeast fractured basalt shelf)
		{"x": 28.0, "z": -126.0, "rx": 44.0, "rz": 30.0, "h": 28.0, "s": 8.1, "fc": 0.36},
		{"x": -4.0, "z": -108.0, "rx": 22.0, "rz": 16.0, "h": 12.0, "s": 9.7, "fc": 0.60},
	]
	for hc in headland_clusters:
		_add_sculpted_basalt(st_rock, Vector3(float(hc.x), pool_y - 20.0, float(hc.z)), float(hc.rx), float(hc.rz), float(hc.h) + 12.0, float(hc.s), 14, 5, float(hc.fc))

	# 2 Low, Sharp Asymmetric Cooled-Obsidian Crust Ridges + 1 Off-Center Jagged Spatter Vent Rim
	var ridge_cfgs := [
		{"x": -42.0, "z": 36.0, "rx": 24.0, "rz": 11.0, "h": 7.5, "s": 2.3, "fc": 0.55},
		{"x": -22.0, "z": -48.0, "rx": 18.0, "rz": 10.0, "h": 6.2, "s": 6.1, "fc": 0.62},
	]
	for rc in ridge_cfgs:
		_add_sculpted_basalt(st_rock, Vector3(float(rc.x), pool_y - 3.5, float(rc.z)), float(rc.rx), float(rc.rz), float(rc.h), float(rc.s), 12, 4, float(rc.fc))

	# Off-center jagged hollow volcanic spatter cone rim over primary upwelling (32, -26) — recessed throat, ZERO bottlecap!
	var vent_xz := Vector2(32.0, -26.0)
	var v_segs := 16
	var v_ring_bot: Array = []
	var v_ring_top: Array = []
	var v_ring_in: Array = []
	for vi in range(v_segs):
		var va := float(vi) * TAU / float(v_segs)
		var vcrag := 1.0 + 0.22 * sin(va * 3.0 + 0.9) + 0.14 * cos(va * 5.0 - 1.2)
		var vh := 12.5 + 4.5 * sin(va * 3.0 + 0.4) + 2.5 * cos(va * 7.0)
		v_ring_bot.append(Vector3(vent_xz.x + cos(va) * 24.0 * vcrag, pool_y - 4.0, vent_xz.y + sin(va) * 22.0 * vcrag))
		v_ring_top.append(Vector3(vent_xz.x + cos(va) * 10.5 * vcrag, pool_y + vh, vent_xz.y + sin(va) * 9.5 * vcrag))
		v_ring_in.append(Vector3(vent_xz.x + cos(va) * 6.5 * vcrag, pool_y + 1.5, vent_xz.y + sin(va) * 6.0 * vcrag))
	for vi in range(v_segs):
		var vn := (vi + 1) % v_segs
		st_rock.add_vertex(v_ring_bot[vi]); st_rock.add_vertex(v_ring_bot[vn]); st_rock.add_vertex(v_ring_top[vn])
		st_rock.add_vertex(v_ring_bot[vi]); st_rock.add_vertex(v_ring_top[vn]); st_rock.add_vertex(v_ring_top[vi])
		st_rock.add_vertex(v_ring_top[vi]); st_rock.add_vertex(v_ring_top[vn]); st_rock.add_vertex(v_ring_in[vn])
		st_rock.add_vertex(v_ring_top[vi]); st_rock.add_vertex(v_ring_in[vn]); st_rock.add_vertex(v_ring_in[vi])

	st_rock.index()
	st_rock.generate_normals()
	var rock_mi := MeshInstance3D.new()
	rock_mi.name = "CalderaObsidianMesh"
	rock_mi.mesh = st_rock.commit()
	rock_mi.material_override = _make_volcanic_rock_mat(0.0, -9999.0, pos.y + pool_y, Vector2(pos.x, pos.z))
	root.add_child(rock_mi)

	# Controlled localized magma OmniLight3D (no harsh brown flood across outer terrain!)
	var glow := OmniLight3D.new()
	glow.position = Vector3(vent_xz.x * 0.5, pool_y + 24.0, vent_xz.y * 0.5)
	glow.light_color = Color(1.0, 0.36, 0.08)
	glow.light_energy = 5.8
	glow.omni_range = 225.0
	glow.omni_attenuation = 1.9
	glow.shadow_enabled = false
	root.add_child(glow)

	# 3. Physically Lit Volcanic Ash & Steam Plume anchored directly over the off-center spatter vent (32, -26)
	var puff_quad := QuadMesh.new()
	puff_quad.size = Vector2(1.0, 1.0)
	for k in range(20):
		var t := float(k) / 19.0
		var pm := MeshInstance3D.new()
		pm.mesh = puff_quad
		var drift_x := vent_xz.x + lerpf(0.0, 195.0, pow(t, 1.55)) + sin(float(k) * 1.9) * (10.0 + t * 28.0)
		var drift_z := vent_xz.y + lerpf(0.0, -105.0, pow(t, 1.55)) + cos(float(k) * 2.2) * (10.0 + t * 24.0)
		pm.position = Vector3(drift_x, pool_y + 18.0 + t * 440.0, drift_z)
		var s := lerpf(44.0, 240.0, pow(t, 0.82))
		pm.scale = Vector3(s, s * 0.88, s)
		var lit_c := Color(0.56, 0.54, 0.54).lerp(Color(0.74, 0.76, 0.80), minf(1.0, t * 1.8))
		var sh_c := Color(0.18, 0.16, 0.17).lerp(Color(0.32, 0.34, 0.38), minf(1.0, t * 1.6))
		var alpha := lerpf(0.68, 0.22, t)
		var glow_str := lerpf(0.95, 0.0, clampf(t * 2.6, 0.0, 1.0))
		pm.material_override = _make_volcanic_plume_mat(
			Color(lit_c.r, lit_c.g, lit_c.b, alpha),
			Color(sh_c.r, sh_c.g, sh_c.b, alpha),
			Color(1.0, 0.36, 0.06),
			glow_str
		)
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pm)

	var plume := GPUParticles3D.new()
	plume.name = "VolcanicPlumeParticles"
	plume.position = Vector3(vent_xz.x, pool_y + 14.0, vent_xz.y)
	plume.amount = 28
	plume.lifetime = 16.0
	plume.preprocess = 10.0
	plume.visibility_aabb = AABB(Vector3(-320, -20, -320), Vector3(640, 580, 640))
	var pproc := ParticleProcessMaterial.new()
	pproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pproc.emission_sphere_radius = 18.0
	pproc.direction = Vector3(0.32, 1.0, -0.18).normalized()
	pproc.spread = 15.0
	pproc.initial_velocity_min = 24.0
	pproc.initial_velocity_max = 38.0
	pproc.gravity = Vector3(2.6, 0.4, -1.4)
	pproc.scale_min = 42.0
	pproc.scale_max = 135.0
	plume.process_material = pproc
	var part_quad := QuadMesh.new()
	part_quad.size = Vector2(1.0, 1.0)
	part_quad.material = _make_volcanic_plume_mat(Color(0.68, 0.70, 0.74, 0.34), Color(0.26, 0.28, 0.32, 0.34), Color(1.0, 0.34, 0.06), 0.35)
	plume.draw_pass_1 = part_quad
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(plume)

	# Tiny sharp incandescent volcanic spark embers tapering to zero over lifetime (ZERO big orange polka-dots!)
	var embers := GPUParticles3D.new()
	embers.name = "VolcanicEmbers"
	embers.position = Vector3(0.0, pool_y + 4.0, 0.0)
	embers.amount = 90
	embers.lifetime = 5.5
	embers.preprocess = 4.0
	embers.visibility_aabb = AABB(Vector3(-180, -10, -180), Vector3(360, 220, 360))
	var eproc := ParticleProcessMaterial.new()
	eproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	eproc.emission_ring_radius = 92.0
	eproc.emission_ring_inner_radius = 6.0
	eproc.emission_ring_height = 4.0
	eproc.direction = Vector3(0.20, 1.0, -0.12).normalized()
	eproc.spread = 38.0
	eproc.initial_velocity_min = 14.0
	eproc.initial_velocity_max = 32.0
	eproc.gravity = Vector3(1.2, -1.8, -0.6)
	eproc.scale_min = 0.22
	eproc.scale_max = 0.55
	var sc_curve := CurveTexture.new()
	var c_res := Curve.new()
	c_res.add_point(Vector2(0.0, 1.0))
	c_res.add_point(Vector2(0.7, 0.6))
	c_res.add_point(Vector2(1.0, 0.0))
	sc_curve.curve = c_res
	eproc.scale_curve = sc_curve
	embers.process_material = eproc
	var ember_sp := SphereMesh.new()
	ember_sp.radius = 0.45
	ember_sp.height = 0.9
	ember_sp.radial_segments = 6
	ember_sp.rings = 3
	ember_sp.material = _emissive_mat(Color(1.0, 0.58, 0.10), 4.5)
	embers.draw_pass_1 = ember_sp
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(embers)
	return root

static func _add_scenic_trees(parent: Node3D, tree_cfgs: Array) -> void:
	# Places real cached tropical palms / broadleaf trees directly on landmark cliffs, arches & headlands for AAA scale!
	for cfg in tree_cfgs:
		var arch_name: String = str(cfg.get("arch", "tropical_palm"))
		var mesh: ArrayMesh = TreeProtos.get_cached_mesh(arch_name)
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = cfg.pos
		mi.rotation_degrees = Vector3(float(cfg.get("tilt_x", 0.0)), float(cfg.get("rot_y", 0.0)), float(cfg.get("tilt_z", 0.0)))
		var sc: float = float(cfg.get("scale", 1.0))
		mi.scale = Vector3(sc, sc, sc)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mi)

# ==============================================================================
# #22 FLY-THROUGH BASALT SEA ARCH ("NEEDLE ARCH") (ARCHIPELAGO FLAVOR #2 — AAA)
# ==============================================================================
static func build_basalt_sea_arch(
	parent: Node3D,
	pos: Vector3,
	rot_y: float = 0.0,
	span_w: float = 116.0,
	arch_h: float = 82.0
) -> Node3D:
	var root := Node3D.new()
	root.name = "BasaltSeaArch"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Monumental Asymmetric 32x18 Sculpted Geological Sea Arch (ZERO macaroni-pipe look!)
	# Wide terraced tidal-notched cliff piers rising into an asymmetric craggy natural rock bridge with mossy top plateau.
	var segs := 32
	var ring_pts := 18
	var rx := span_w * 0.58
	var ry := arch_h + 7.5
	var prev_ring: Array = []

	for si in range(segs + 1):
		var frac := float(si) / float(segs)
		var theta := lerpf(deg_to_rad(-18.0), deg_to_rad(198.0), frac)
		# Subtle natural geological asymmetry: left side rises heavier/broader, crown slopes gently right
		var asym_h := 1.0 + 0.075 * cos(theta * 1.15)
		var cx := -cos(theta) * rx
		var cy := sin(theta) * ry * asym_h
		var tang := Vector3(sin(theta) * rx, cos(theta) * ry * asym_h, 0.0).normalized()
		var rad_n := Vector3(-tang.y, tang.x, 0.0).normalized()
		var depth_n := Vector3(0.0, 0.0, 1.0)

		var height_t := clampf(sin(theta), 0.0, 1.0)
		# Heavy flaring cliff piers tapering into rugged terraced natural bridge crown
		var base_flare := 1.0 + 0.45 * pow(1.0 - height_t, 2.2)
		var asym_w := lerpf(1.18, 0.92, frac)
		var thick_r := lerpf(24.0, 13.5, pow(height_t, 0.72)) * base_flare * asym_w
		var thick_z := lerpf(32.0, 18.5, pow(height_t, 0.68)) * base_flare * asym_w
		# Natural ocean wave-cut tidal notch right near sea level (y = 0..10m)
		var wave_notch := 1.0 - 0.14 * exp(-pow((cy - 4.0) / 7.5, 2.0))

		var cur_ring: Array = []
		for ri in range(ring_pts):
			var a := float(ri) * TAU / float(ring_pts)
			var ca := cos(a)
			var sa := sin(a)
			# Sharp ridged geological basalt strata + angular fracture ribs (ZERO smooth clay!)
			var r1 := (1.0 - absf(sin(frac * 15.0 + a * 3.0 + 0.7))) * 0.22
			var r2 := (1.0 - absf(cos(frac * 27.0 - a * 5.0 + 1.4))) * 0.12
			var strata_q := sin(cy * 0.32 + a * 2.0) * 0.055
			var crag := 0.84 + r1 + r2 + strata_q
			var r_mod := thick_r * crag * wave_notch
			var z_mod := thick_z * crag * wave_notch
			if height_t > 0.55 and ca > 0.25:
				r_mod *= lerpf(1.0, 0.78, smoothstep(0.25, 0.95, ca) * smoothstep(0.55, 0.92, height_t))
				z_mod *= 1.14
			if height_t > 0.45 and ca < -0.2:
				r_mod *= 0.86
			var off := rad_n * (ca * r_mod) + depth_n * (sa * z_mod)
			var z_warp := sin(frac * PI * 2.0) * 6.5
			cur_ring.append(Vector3(cx, cy, z_warp) + off)

		if si > 0:
			for ri in range(ring_pts):
				var rn := (ri + 1) % ring_pts
				var p00: Vector3 = prev_ring[ri]
				var p01: Vector3 = prev_ring[rn]
				var p10: Vector3 = cur_ring[ri]
				var p11: Vector3 = cur_ring[rn]
				st.add_vertex(p00); st.add_vertex(p10); st.add_vertex(p11)
				st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p01)
		prev_ring = cur_ring

	# 2. Monumental Multi-Tiered Flanking Basalt Headland Bastions, Craggy Crown Buttresses & Jagged Reef Skerries
	# (Note: NO flat-topped low toy boulder; stack #8 reshaped to a jagged dark reef pinnacle!)
	var stack_cfgs := [
		# 0: Heavy West Headland Bastion & Terraced Cliff Shoulder (left side)
		{"pos": Vector3(-rx - 22.0, -24.0, 8.0), "rx": 34.0, "rz": 30.0, "h": 88.0, "s": 1.3, "fc": 0.48},
		# 1: Secondary West Sea-Stack Spire
		{"pos": Vector3(-rx - 44.0, -24.0, -14.0), "rx": 24.0, "rz": 22.0, "h": 62.0, "s": 2.8, "fc": 0.20},
		# 2: Low Jagged West Outer Skerry
		{"pos": Vector3(-rx - 52.0, -20.0, 26.0), "rx": 18.0, "rz": 16.0, "h": 34.0, "s": 4.1, "fc": 0.08},
		# 3: West Rear Buttress Shelf
		{"pos": Vector3(-rx - 14.0, -18.0, -28.0), "rx": 22.0, "rz": 19.0, "h": 42.0, "s": 5.5, "fc": 0.36},
		# 4: East Fractured Sea-Stack Fortress (right side)
		{"pos": Vector3(rx + 20.0, -24.0, -10.0), "rx": 30.0, "rz": 26.0, "h": 76.0, "s": 6.9, "fc": 0.46},
		# 5: East Secondary Craggy Pinnacle
		{"pos": Vector3(rx + 42.0, -24.0, 14.0), "rx": 22.0, "rz": 19.0, "h": 54.0, "s": 8.3, "fc": 0.12},
		# 6: East Outer Sea Needle
		{"pos": Vector3(rx + 56.0, -18.0, -18.0), "rx": 14.0, "rz": 13.0, "h": 29.0, "s": 9.7, "fc": 0.06},
		# 7: Jagged Front-Right Tidal Crag (reshaped from flat toy block to sharp wave-washed reef rock!)
		{"pos": Vector3(rx + 20.0, -18.0, 26.0), "rx": 17.0, "rz": 15.0, "h": 28.0, "s": 11.2, "fc": 0.06},
		# 8-9: Low jagged wave-washed reef skerries well outside the central fly-through channel
		{"pos": Vector3(-rx - 74.0, -14.0, -4.0), "rx": 15.0, "rz": 12.0, "h": 21.0, "s": 12.6, "fc": 0.08},
		{"pos": Vector3(rx + 72.0, -14.0, 26.0), "rx": 13.0, "rz": 11.0, "h": 19.5, "s": 14.1, "fc": 0.08},
		# 10-11: Craggy basalt crown ledges breaking up the smooth "rainbow hump" arch silhouette!
		{"pos": Vector3(-28.0, arch_h - 10.0, 4.0), "rx": 20.0, "rz": 18.0, "h": 26.0, "s": 16.4, "fc": 0.42},
		{"pos": Vector3(16.0, arch_h - 12.0, -3.0), "rx": 18.0, "rz": 16.0, "h": 23.0, "s": 19.1, "fc": 0.38},
	]
	for sc in stack_cfgs:
		_add_sculpted_basalt(st, sc.pos, float(sc.rx), float(sc.rz), float(sc.h), float(sc.s), 16, 12, float(sc.fc))

	# Keep crisp chiseled fracture normals (generate_normals WITHOUT global smooth-blur index()!)
	st.generate_normals()
	var arch_mi := MeshInstance3D.new()
	arch_mi.name = "BasaltSeaArchMesh"
	arch_mi.mesh = st.commit()
	arch_mi.material_override = _make_volcanic_rock_mat(0.95, 0.0, -9999.0)
	root.add_child(arch_mi)

	# 3. Mathematically Exact Tropical Trees (computed directly from leaned bastion top centers & arch crown — ZERO floating roots!)
	var bastion_top := func(idx: int) -> Vector3:
		var sc: Dictionary = stack_cfgs[idx]
		var bp: Vector3 = sc.pos
		var sv: float = float(sc.s)
		return Vector3(
			bp.x + sin(sv * 1.9) * float(sc.rx) * 0.16,
			bp.y + float(sc.h),
			bp.z + cos(sv * 2.3) * float(sc.rz) * 0.16
		)
	var w_top: Vector3 = bastion_top.call(0)
	var e_top: Vector3 = bastion_top.call(4)
	var wr_top: Vector3 = bastion_top.call(3)
	var cl_top: Vector3 = bastion_top.call(10)
	var cr_top: Vector3 = bastion_top.call(11)
	var arch_trees := [
		# Arch crown vegetated plateau (sunk -2.4m deep into the sculpted crown ledges!)
		{"arch": "tropical_palm", "pos": cl_top + Vector3(-2.0, -2.4, 1.5), "rot_y": 25.0, "tilt_z": 7.0, "scale": 1.15},
		{"arch": "broadleaf_oak", "pos": cl_top + Vector3(4.5, -2.6, -2.5), "rot_y": 75.0, "scale": 0.92},
		{"arch": "tropical_palm", "pos": Vector3(-2.0, ry + 7.2, 0.5), "rot_y": 140.0, "tilt_x": -5.0, "scale": 1.25},
		{"arch": "broadleaf_oak", "pos": cr_top + Vector3(-2.5, -2.4, 1.0), "rot_y": 195.0, "scale": 0.88},
		{"arch": "tropical_palm", "pos": cr_top + Vector3(2.8, -2.6, -1.8), "rot_y": 255.0, "tilt_z": -8.0, "scale": 1.08},
		# West Headland Bastion (strictly inside 0.40 * top_radius around exact leaned center!)
		{"arch": "broadleaf_oak", "pos": w_top + Vector3(-1.5, -2.4, -1.0), "rot_y": 42.0, "scale": 1.10},
		{"arch": "tropical_palm", "pos": w_top + Vector3(-5.0, -2.8, 3.2), "rot_y": 115.0, "tilt_z": 9.0, "scale": 1.20},
		{"arch": "tropical_palm", "pos": w_top + Vector3(4.2, -2.6, -3.5), "rot_y": 260.0, "tilt_x": 6.0, "scale": 1.05},
		# East Bastion (strictly inside exact leaned top plateau!)
		{"arch": "broadleaf_oak", "pos": e_top + Vector3(-1.0, -2.4, 0.5), "rot_y": 130.0, "scale": 1.02},
		{"arch": "tropical_palm", "pos": e_top + Vector3(3.8, -2.8, -2.8), "rot_y": 310.0, "tilt_z": -9.0, "scale": 1.15},
		# West Rear Buttress Shelf
		{"arch": "broadleaf_oak", "pos": wr_top + Vector3(0.5, -2.2, 0.0), "rot_y": 200.0, "scale": 0.85},
	]
	_add_scenic_trees(root, arch_trees)

	# 4. Vivid Separated Turquoise Reef Shoal + Concentric Animated Whitewater Surf Break Rings (y = 0.45..0.55m clearing wave troughs!)
	var reef_mat := _make_reef_shoal_mat(Color(0.08, 0.76, 0.78), 0.58)
	var surf_mat := _make_soft_foam_mat(Color(0.94, 0.99, 1.0), 0.86)
	var surf_quad := QuadMesh.new()
	surf_quad.size = Vector2(1.0, 1.0)
	for s_cfg in [
		{"pos": Vector3(-rx - 20.0, 0.34, 4.0), "sz": 175.0, "mat": reef_mat},
		{"pos": Vector3(rx + 20.0, 0.34, 4.0), "sz": 165.0, "mat": reef_mat},
		{"pos": Vector3(-rx - 4.0, 0.52, 0.0), "sz": 110.0, "mat": surf_mat},
		{"pos": Vector3(-rx - 36.0, 0.48, -4.0), "sz": 92.0, "mat": surf_mat},
		{"pos": Vector3(rx + 4.0, 0.52, 0.0), "sz": 106.0, "mat": surf_mat},
		{"pos": Vector3(rx + 34.0, 0.48, 8.0), "sz": 88.0, "mat": surf_mat},
		{"pos": Vector3(-rx - 74.0, 0.46, -4.0), "sz": 48.0, "mat": surf_mat},
		{"pos": Vector3(rx + 72.0, 0.46, 26.0), "sz": 44.0, "mat": surf_mat},
	]:
		var sm := MeshInstance3D.new()
		sm.mesh = surf_quad
		sm.material_override = s_cfg.mat
		sm.position = s_cfg.pos
		sm.rotation.x = -PI * 0.5
		sm.scale = Vector3(float(s_cfg.sz), float(s_cfg.sz), 1.0)
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(sm)

	# 5. Tight Tiered Fly-Through Colliders matching the visible inner basalt walls (~76m wide x 78m tall clear stunt corridor!)
	_add_box_col(root, Vector3(-rx - 12.0, 24.0, 2.0), Vector3(82.0, 48.0, 68.0))
	_add_box_col(root, Vector3(-rx - 18.0, 62.0, 0.0), Vector3(72.0, 38.0, 52.0))
	_add_box_col(root, Vector3(rx + 12.0, 24.0, 2.0), Vector3(80.0, 48.0, 64.0))
	_add_box_col(root, Vector3(rx + 18.0, 62.0, 0.0), Vector3(68.0, 36.0, 48.0))
	_add_box_col(root, Vector3(0.0, arch_h + 11.0, 0.0), Vector3(span_w * 0.96, 22.0, 36.0))
	return root

# ==============================================================================
# #23 CASCADING TROPICAL CLIFFSIDE WATERFALL & EMERALD COVE (ARCHIPELAGO FLAVOR #3 — AAA)
# ==============================================================================
static func build_tropical_waterfall(
	parent: Node3D,
	top_pos: Vector3,
	bot_pos: Vector3,
	width: float = 40.0
) -> Node3D:
	var root := Node3D.new()
	root.name = "TropicalWaterfall"
	root.position = bot_pos
	parent.add_child(root)

	var rel_top := top_pos - bot_pos
	var horiz := Vector3(rel_top.x, 0.0, rel_top.z)
	var horiz_len := maxf(1.0, horiz.length())
	var back_dir := horiz / horiz_len
	var right_dir := Vector3(-back_dir.z, 0.0, back_dir.x).normalized()
	var cliff_h := maxf(76.0, rel_top.y)
	var mid_y := cliff_h * 0.45
	var yaw_deg := rad_to_deg(atan2(-back_dir.x, -back_dir.z))
	var yaw_rad := deg_to_rad(yaw_deg)

	# 1. Continuous Monolithic U-Shaped Basalt Cliff Amphitheater (ZERO detached rock cones/cupcakes!)
	# Sweeps continuously around the recessed cove from left headland arm -> sheer back gorge wall with V-notch spillway -> right headland arm,
	# with wide flaring outer talus slopes merging smoothly into the volcanic island mountainside!
	var st_rock := SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)

	var u_segs := 38
	var u_rings: Array = []
	var cove_rx := width * 1.32
	var cove_rb := 38.0
	for si in range(u_segs + 1):
		var frac := float(si) / float(u_segs)
		# Sweep from Left Headland (-0.45*PI) -> Back Center Headwall (0.0) -> Right Headland (+0.45*PI)
		var ang := lerpf(-PI * 0.45, PI * 0.45, frac)
		var ca := cos(ang)
		var sa := sin(ang)
		var out_dir := (back_dir * ca + right_dir * sa).normalized()

		# Organic fractured horseshoe radius hugging tightly behind the cascade (zero black void behind right flank!)
		var crag_r := 1.0 + 0.08 * sin(frac * 17.0 + 0.6) + 0.04 * cos(frac * 29.0)
		var in_b := (ca * cove_rb + 8.0 * ca) * crag_r
		var in_r := sa * cove_rx * crag_r

		# Asymmetric cliff crest: deep V-notch river spillway at center, higher rugged left promontory arm, lower stepped right arm,
		# diving smoothly underground at both tips so zero abrupt grey lobes stick out!
		var notch_dip := exp(-pow(ang / 0.24, 2.0)) * 22.0
		var end_env := smoothstep(0.0, 0.20, frac) * smoothstep(1.0, 0.80, frac)
		var arm_taper := lerpf(1.0, 0.34, pow(absf(ang) / (PI * 0.45), 1.35))
		var asym := 1.0 + 0.14 * sin(-ang * 1.6 + 0.35)
		var raw_rim := (cliff_h + 18.0) * arm_taper * asym - notch_dip + 4.2 * sin(frac * 23.0) + 2.5 * cos(frac * 37.0)
		var rim_h := lerpf(-12.0, maxf(22.0, raw_rim), end_env)

		var base_c := back_dir * in_b + right_dir * in_r
		var cliff_thick := lerpf(40.0, 20.0, absf(ang) / (PI * 0.45)) * maxf(0.32, end_env)
		var prof := [
			base_c - out_dir * 3.0 + Vector3(0.0, -16.0, 0.0),
			base_c + out_dir * (2.0 + 2.5 * sin(frac * 19.0)) + Vector3(0.0, lerpf(-14.0, rim_h * 0.36, end_env), 0.0),
			base_c + out_dir * (7.0 + 3.0 * cos(frac * 25.0)) + Vector3(0.0, lerpf(-13.0, rim_h * 0.72, end_env), 0.0),
			base_c + out_dir * 14.0 + Vector3(0.0, rim_h, 0.0),
			base_c + out_dir * (14.0 + cliff_thick) + Vector3(0.0, lerpf(-14.0, rim_h * 0.88 - 4.0, end_env), 0.0),
			base_c + out_dir * (42.0 + cliff_thick * 1.7) + Vector3(0.0, -24.0, 0.0),
		]
		u_rings.append(prof)

	for si in range(u_segs):
		var p0: Array = u_rings[si]
		var p1: Array = u_rings[si + 1]
		for pi in range(p0.size() - 1):
			st_rock.add_vertex(p0[pi]); st_rock.add_vertex(p0[pi + 1]); st_rock.add_vertex(p1[pi + 1])
			st_rock.add_vertex(p0[pi]); st_rock.add_vertex(p1[pi + 1]); st_rock.add_vertex(p1[pi])

	# Tightly-oriented Mid-Cliff Basalt Bounce Terrace (strictly behind b >= 20m — ZERO protrusion into landing pool at b=0..18m!)
	_add_sculpted_basalt(st_rock, back_dir * 35.0 - right_dir * 11.0 + Vector3(0.0, -10.0, 0.0), 13.5, 16.0, mid_y + 10.0, 10.6, 14, 10, 0.56)
	_add_sculpted_basalt(st_rock, back_dir * 35.0 + right_dir * 12.0 + Vector3(0.0, -10.0, 0.0), 13.5, 16.0, mid_y + 9.5, 12.4, 14, 10, 0.54)
	# Visible Wet Basalt Splitter Crag protruding between the main lower cascade (left-center) and secondary cascade (right)!
	_add_sculpted_basalt(st_rock, back_dir * 25.0 + right_dir * 6.5 + Vector3(0.0, -8.0, 0.0), 6.2, 6.8, mid_y + 7.5, 7.3, 12, 8, 0.22)
	# Asymmetric Coastal Promontory Extension physically joined to the left amphitheater arm (NO detached symmetric rock muffins!)
	_add_sculpted_basalt(st_rock, back_dir * 22.0 - right_dir * (cove_rx * 0.92) + Vector3(0.0, -10.0, 0.0), 22.0, 24.0, 34.0, 6.1, 14, 10, 0.36)
	# Wide mossy inland gorge boulders & riverbank framing concealing the highland stream origin
	_add_sculpted_basalt(st_rock, back_dir * 96.0 - right_dir * 32.0 + Vector3(0.0, -6.0, 0.0), 34.0, 34.0, cliff_h + 22.0, 2.7, 14, 10, 0.22)
	_add_sculpted_basalt(st_rock, back_dir * 100.0 + right_dir * 34.0 + Vector3(0.0, -6.0, 0.0), 36.0, 34.0, cliff_h + 20.0, 4.9, 14, 10, 0.24)
	_add_sculpted_basalt(st_rock, back_dir * 124.0 - right_dir * 14.0 + Vector3(0.0, cliff_h - 4.0, 0.0), 18.0, 18.0, 26.0, 9.1, 12, 8, 0.25)
	_add_sculpted_basalt(st_rock, back_dir * 126.0 + right_dir * 16.0 + Vector3(0.0, cliff_h - 4.0, 0.0), 18.0, 18.0, 25.0, 11.4, 12, 8, 0.25)

	st_rock.generate_normals()
	var cliff_mi := MeshInstance3D.new()
	cliff_mi.name = "WaterfallCliffMesh"
	cliff_mi.mesh = st_rock.commit()
	# Set wet_level = -1.6 on landward cliff mesh so dry sandy talus flanks NEVER get painted with ocean surf foam!
	cliff_mi.material_override = _make_volcanic_rock_mat(0.95, -1.6, -9999.0)
	root.add_child(cliff_mi)

	# Separate Wave-Washed Cove Reef Skerries strictly inside the turquoise cove water (with wet surf foam collar!)
	var st_cove_rock := SurfaceTool.new()
	st_cove_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cr in [
		{"b": -4.0, "r": -width * 0.96, "rx": 12.0, "rz": 10.0, "h": 9.5, "s": 15.1},
		{"b": -10.0, "r": width * 0.88, "rx": 14.0, "rz": 11.0, "h": 8.2, "s": 17.8},
		{"b": 4.0, "r": width * 0.92, "rx": 11.0, "rz": 10.0, "h": 11.5, "s": 19.2},
	]:
		var cpos: Vector3 = back_dir * float(cr.b) + right_dir * float(cr.r) + Vector3(0.0, -7.0, 0.0)
		_add_sculpted_basalt(st_cove_rock, cpos, float(cr.rx), float(cr.rz), float(cr.h) + 7.0, float(cr.s), 12, 6, 0.35)
	st_cove_rock.generate_normals()
	var cove_rock_mi := MeshInstance3D.new()
	cove_rock_mi.name = "WaterfallCoveReefRocks"
	cove_rock_mi.mesh = st_cove_rock.commit()
	cove_rock_mi.material_override = _make_volcanic_rock_mat(0.45, 0.0, -9999.0)
	root.add_child(cove_rock_mi)

	# 2. Visible Winding Highland Mountain Stream emerging from dense jungle gorge -> Curved Roll-Over -> Rock-Split Cascades!
	var wf_mat := ShaderMaterial.new()
	wf_mat.shader = WATERFALL_SHADER
	wf_mat.set_shader_parameter("speed", 2.25)

	var st_wf := SurfaceTool.new()
	st_wf.begin(Mesh.PRIMITIVE_TRIANGLES)

	var add_stream_ribbon := func(pts: Array, half_ws: Array) -> void:
		var seg_n := pts.size() - 1
		for i in range(seg_n):
			var v0 := float(i) / float(seg_n)
			var v1 := float(i + 1) / float(seg_n)
			var c0: Vector3 = pts[i]
			var c1: Vector3 = pts[i + 1]
			var hw0: float = float(half_ws[i])
			var hw1: float = float(half_ws[i + 1])
			st_wf.set_uv(Vector2(0.0, v0)); st_wf.add_vertex(c0 - right_dir * hw0)
			st_wf.set_uv(Vector2(1.0, v0)); st_wf.add_vertex(c0 + right_dir * hw0)
			st_wf.set_uv(Vector2(1.0, v1)); st_wf.add_vertex(c1 + right_dir * hw1)
			st_wf.set_uv(Vector2(0.0, v0)); st_wf.add_vertex(c0 - right_dir * hw0)
			st_wf.set_uv(Vector2(1.0, v1)); st_wf.add_vertex(c1 + right_dir * hw1)
			st_wf.set_uv(Vector2(0.0, v1)); st_wf.add_vertex(c1 - right_dir * hw1)

	# A) Winding Highland Stream grounded on carved canyon bed (tapered narrow upstream inside jungle canopy!) -> Upper Cascade!
	var upper_pts: Array = []
	var upper_ws: Array = []
	for ri in range(11):
		var tf := float(ri) / 10.0
		var dist_b := lerpf(126.0, 42.0, tf)
		var river_y := lerpf(cliff_h + 14.5, cliff_h - 1.5, pow(tf, 0.90))
		var meander := sin(tf * PI) * 4.2
		upper_pts.append(back_dir * dist_b + right_dir * meander + Vector3(0.0, river_y, 0.0))
		upper_ws.append(lerpf(width * 0.10, width * 0.28, tf))
	# Seamless curved roll-over over basalt lip down onto mid-cliff bounce terrace (b=42 -> b=30)
	var lip_p := back_dir * 42.0 + Vector3(0.0, cliff_h - 1.5, 0.0)
	var mid_hit := back_dir * 30.0 + Vector3(0.0, mid_y - 1.0, 0.0)
	for ri in range(1, 11):
		var v := float(ri) / 10.0
		var c := lip_p.lerp(mid_hit, v) - back_dir * (sin(v * PI) * 7.2)
		c.y = lerpf(lip_p.y, mid_hit.y, pow(v, 1.48))
		upper_pts.append(c)
		upper_ws.append(lerpf(width * 0.28, width * 0.36, v))
	add_stream_ribbon.call(upper_pts, upper_ws)

	# B) Two Asymmetric Rock-Split Lower Cascades with smooth curved roll-over crests (separated by visible basalt splitter crag!)
	var lower_chutes := [
		# Primary roaring left-center cascade (half-width 7.8m -> 11.8m)
		{"crest_b": 33.0, "lip_b": 23.0, "bot_b": 7.5, "top_r": -7.5, "bot_r": -8.5, "top_y": mid_y + 1.4, "w0": 7.8, "w1": 11.8, "bulge": 5.5},
		# Secondary asymmetric right overflow chute spilling around the mossy basalt splitter crag (half-width 3.6m -> 5.8m)
		{"crest_b": 32.0, "lip_b": 22.5, "bot_b": 8.5, "top_r": 14.5, "bot_r": 16.0, "top_y": mid_y + 0.8, "w0": 3.6, "w1": 5.8, "bulge": 4.8},
	]
	for lc in lower_chutes:
		var lpts: Array = []
		var lws: Array = []
		var p_crest: Vector3 = back_dir * float(lc.crest_b) + right_dir * float(lc.top_r) + Vector3(0.0, float(lc.top_y), 0.0)
		var p_lip: Vector3 = back_dir * float(lc.lip_b) + right_dir * float(lc.top_r) + Vector3(0.0, float(lc.top_y) - 2.2, 0.0)
		var p_bot: Vector3 = back_dir * float(lc.bot_b) + right_dir * float(lc.bot_r) + Vector3(0.0, -1.5, 0.0)
		# Smooth horizontal-to-curved roll-over crest (eliminates 90-deg shower-curtain line!)
		for ci in range(4):
			var ct := float(ci) / 3.0
			var cc := p_crest.lerp(p_lip, ct)
			cc.y = lerpf(p_crest.y, p_lip.y, ct * ct)
			lpts.append(cc)
			lws.append(lerpf(float(lc.w0) * 0.88, float(lc.w0), ct))
		for ri in range(1, 11):
			var v := float(ri) / 10.0
			var c := p_lip.lerp(p_bot, v) - back_dir * (sin(v * PI) * float(lc.bulge))
			c.y = lerpf(p_lip.y, p_bot.y, pow(v, 1.42))
			lpts.append(c)
			lws.append(lerpf(float(lc.w0), float(lc.w1), v))
		add_stream_ribbon.call(lpts, lws)

	var wf_mi := MeshInstance3D.new()
	wf_mi.name = "WaterfallRibbonMesh"
	wf_mi.mesh = st_wf.commit()
	wf_mi.material_override = wf_mat
	wf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wf_mi)

	# Tightly-tucked Mid-Cliff Plunge Terrace Boil Pool (strictly seated ON the rock terrace, NEVER cantilevering into thin air!)
	var cove_quad := QuadMesh.new()
	cove_quad.size = Vector2(1.0, 1.0)
	var mid_pool := MeshInstance3D.new()
	mid_pool.mesh = cove_quad
	mid_pool.position = back_dir * 32.0 + Vector3(0.0, mid_y + 1.5, 0.0)
	mid_pool.rotation = Vector3(-PI * 0.5, yaw_rad, 0.0)
	mid_pool.scale = Vector3(width * 0.96, 13.5, 1.0)
	mid_pool.material_override = _make_soft_foam_mat(Color(0.96, 0.995, 1.0), 0.90)
	mid_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mid_pool)

	# 3. Natural Multi-Tree Coastal Jungle Clusters crowning the amphitheater rim, flanking hillside junctions & concealing highland stream headwaters!
	var sample_u_rim := func(frac_u: float, out_extra: float = 18.0) -> Vector3:
		var idx := clampi(int(round(frac_u * float(u_segs))), 0, u_segs)
		var p_crest: Vector3 = u_rings[idx][3]
		var p_back: Vector3 = u_rings[idx][4]
		return p_crest.lerp(p_back, clampf(out_extra / 34.0, 0.0, 1.0)) + Vector3(0.0, -2.6, 0.0)

	_add_scenic_trees(root, [
		# Left gorge rim & hillside junction cluster
		{"arch": "broadleaf_oak", "pos": sample_u_rim.call(0.32, 14.0), "rot_y": 35.0, "scale": 1.18},
		{"arch": "tropical_palm", "pos": sample_u_rim.call(0.27, 18.0), "rot_y": 115.0, "tilt_z": 7.0, "scale": 1.22},
		{"arch": "broadleaf_oak", "pos": sample_u_rim.call(0.21, 20.0), "rot_y": 210.0, "scale": 1.08},
		# Left coastal promontory cluster
		{"arch": "broadleaf_oak", "pos": back_dir * 22.0 - right_dir * (cove_rx * 0.92) + Vector3(0.0, 21.5, 0.0), "rot_y": 75.0, "scale": 0.98},
		{"arch": "tropical_palm", "pos": back_dir * 18.0 - right_dir * (cove_rx * 0.86) + Vector3(0.0, 19.5, 0.0), "rot_y": 180.0, "tilt_z": 9.0, "scale": 1.08},
		# Right gorge rim & hillside junction cluster
		{"arch": "broadleaf_oak", "pos": sample_u_rim.call(0.68, 14.0), "rot_y": 165.0, "scale": 1.15},
		{"arch": "tropical_palm", "pos": sample_u_rim.call(0.73, 18.0), "rot_y": 265.0, "tilt_z": -7.0, "scale": 1.20},
		{"arch": "broadleaf_oak", "pos": sample_u_rim.call(0.79, 20.0), "rot_y": 42.0, "scale": 1.04},
		{"arch": "tropical_palm", "pos": sample_u_rim.call(0.84, 15.0), "rot_y": 22.0, "tilt_z": -8.0, "scale": 1.02},
		# Dense Overarching Jungle Canopy framing & concealing the highland mountain stream headwaters!
		{"arch": "broadleaf_oak", "pos": back_dir * 96.0 - right_dir * 30.0 + Vector3(0.0, cliff_h + 13.0, 0.0), "rot_y": 55.0, "scale": 1.22},
		{"arch": "broadleaf_oak", "pos": back_dir * 100.0 + right_dir * 32.0 + Vector3(0.0, cliff_h + 11.0, 0.0), "rot_y": 240.0, "scale": 1.18},
		{"arch": "broadleaf_oak", "pos": back_dir * 120.0 - right_dir * 14.0 + Vector3(0.0, cliff_h + 17.5, 0.0), "rot_y": 120.0, "scale": 1.28},
		{"arch": "broadleaf_oak", "pos": back_dir * 122.0 + right_dir * 14.0 + Vector3(0.0, cliff_h + 17.0, 0.0), "rot_y": 310.0, "scale": 1.26},
		{"arch": "broadleaf_oak", "pos": back_dir * 130.0 + right_dir * 1.0 + Vector3(0.0, cliff_h + 16.5, 0.0), "rot_y": 195.0, "scale": 1.38},
		{"arch": "tropical_palm", "pos": back_dir * 116.0 - right_dir * 20.0 + Vector3(0.0, cliff_h + 15.0, 0.0), "rot_y": 25.0, "tilt_z": 8.0, "scale": 1.22},
		{"arch": "tropical_palm", "pos": back_dir * 118.0 + right_dir * 20.0 + Vector3(0.0, cliff_h + 14.5, 0.0), "rot_y": 205.0, "tilt_z": -8.0, "scale": 1.20},
	])

	# 4. Rotated Layered Outer Turquoise Shoal -> Inner Emerald Cove -> Violent Whitewater Impact Boil + Low Bright Mist!
	var outer_shoal := MeshInstance3D.new()
	outer_shoal.mesh = cove_quad
	outer_shoal.position = -back_dir * 32.0 + Vector3(0.0, 0.24, 0.0)
	outer_shoal.rotation = Vector3(-PI * 0.5, yaw_rad, 0.0)
	outer_shoal.scale = Vector3(width * 5.6, width * 5.0, 1.0)
	outer_shoal.material_override = _make_reef_shoal_mat(Color(0.06, 0.62, 0.72), 0.46)
	outer_shoal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_shoal)

	var lagoon_mi := MeshInstance3D.new()
	lagoon_mi.mesh = cove_quad
	lagoon_mi.position = -back_dir * 4.0 + Vector3(0.0, 0.38, 0.0)
	lagoon_mi.rotation = Vector3(-PI * 0.5, yaw_rad, 0.0)
	lagoon_mi.scale = Vector3(width * 3.3, width * 2.8, 1.0)
	lagoon_mi.material_override = _make_reef_shoal_mat(Color(0.10, 0.84, 0.82), 0.76)
	lagoon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lagoon_mi)

	# Completely unobstructed violent aerated whitewater boil right across the lower cascade landing line!
	var churn_mi := MeshInstance3D.new()
	churn_mi.mesh = cove_quad
	churn_mi.position = back_dir * 7.0 + right_dir * 1.5 + Vector3(0.0, 0.62, 0.0)
	churn_mi.rotation = Vector3(-PI * 0.5, yaw_rad, 0.0)
	churn_mi.scale = Vector3(width * 2.15, width * 1.45, 1.0)
	churn_mi.material_override = _make_soft_foam_mat(Color(0.98, 0.998, 1.0), 0.96)
	churn_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(churn_mi)

	# Dense low-riding sunlit white spray mist dissolving BOTH the mid-cliff bounce AND lagoon impact seam 100%!
	var mist_quad := QuadMesh.new()
	mist_quad.size = Vector2(1.0, 1.0)
	var mist_smat := ShaderMaterial.new()
	mist_smat.shader = SMOKE_PUFF_SHADER
	mist_smat.set_shader_parameter("lit_color", Color(0.99, 1.0, 1.0, 0.76))
	mist_smat.set_shader_parameter("shadow_color", Color(0.86, 0.95, 0.99, 0.66))
	for mp_cfg in [
		# Unobstructed dense splash boil directly in front of the lower ribbon-to-water impact line (b = 3..8m)
		{"p": back_dir * 6.0 - right_dir * 14.0 + Vector3(0.0, 5.5, 0.0), "s": 32.0},
		{"p": back_dir * 5.0 - right_dir * 4.5 + Vector3(0.0, 7.8, 0.0), "s": 44.0},
		{"p": back_dir * 6.0 + right_dir * 14.5 + Vector3(0.0, 5.8, 0.0), "s": 32.0},
		{"p": back_dir * 1.5 - right_dir * 2.0 + Vector3(0.0, 4.8, 0.0), "s": 38.0},
		# Mid-cliff bounce spray plume softening the upper-to-lower roll-over lip
		{"p": back_dir * 25.0 - right_dir * 8.0 + Vector3(0.0, mid_y + 3.2, 0.0), "s": 30.0},
		{"p": back_dir * 24.0 + right_dir * 11.0 + Vector3(0.0, mid_y + 2.8, 0.0), "s": 26.0},
	]:
		var mp := MeshInstance3D.new()
		mp.mesh = mist_quad
		mp.material_override = mist_smat
		mp.position = mp_cfg.p
		var ms: float = float(mp_cfg.s)
		mp.scale = Vector3(ms, ms * 0.68, ms)
		mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mp)

	# 5. Exact Silhouette-Matched Colliders (full inland shoulder coverage + clear airspace in front of upper waterfall!)
	_add_box_col(root, back_dir * 82.0 + Vector3(0.0, cliff_h * 0.66, 0.0), Vector3(width * 2.8, cliff_h * 1.32, 72.0), yaw_rad)
	_add_box_col(root, back_dir * 34.0 + Vector3(0.0, mid_y * 0.48, 0.0), Vector3(width * 1.5, mid_y, 24.0), yaw_rad)
	_add_box_col(root, back_dir * 24.0 - right_dir * (width * 1.48) + Vector3(0.0, cliff_h * 0.52, 0.0), Vector3(44.0, cliff_h * 1.06, 78.0), yaw_rad)
	_add_box_col(root, back_dir * 24.0 + right_dir * (width * 1.48) + Vector3(0.0, cliff_h * 0.50, 0.0), Vector3(44.0, cliff_h * 1.02, 78.0), yaw_rad)
	return root

# ==============================================================================
# #24 HALF-SUBMERGED WWII BATTLESHIP / CRUISER WRECK (ARCHIPELAGO FLAVOR #4 — AAA)
# ==============================================================================
static func build_battleship_wreck(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "BattleshipWreck"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	# 1. Asymmetric Jagged Fractured Basalt Reef Ridge physically wedging UNDER & AGAINST the grounded midship keel & bow!
	var st_reef := SurfaceTool.new()
	st_reef.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rc in [
		# Main jagged midship-starboard reef spur visibly wedging under the listing hull breach!
		{"p": Vector3(11.5, -10.5, -18.0), "rx": 12.0, "rz": 18.0, "h": 14.5, "s": 2.3},
		{"p": Vector3(16.5, -10.5, -6.0),  "rx": 10.0, "rz": 13.0, "h": 13.2, "s": 4.9},
		# Secondary jagged shoal reef teeth gripping the port bow & forward keel
		{"p": Vector3(-11.0, -10.5, -48.0), "rx": 10.5, "rz": 14.0, "h": 13.4, "s": 7.7},
		{"p": Vector3(-15.5, -10.5, -36.0), "rx": 8.0,  "rz": 10.0, "h": 12.1, "s": 10.4},
		# Low submerged/awash aft reef shelf under port quarter
		{"p": Vector3(-12.5, -10.5, 22.0), "rx": 11.0, "rz": 15.0, "h": 12.4, "s": 13.8},
	]:
		_add_sculpted_basalt(st_reef, rc.p, float(rc.rx), float(rc.rz), float(rc.h), float(rc.s), 14, 8, 0.08)
	st_reef.generate_normals()
	var reef_mi := MeshInstance3D.new()
	reef_mi.name = "WreckReefRocks"
	reef_mi.mesh = st_reef.commit()
	# Lower wet_level slightly (-0.45) so jagged dark volcanic teeth break the surf without overly stark white frosted-donut rings!
	reef_mi.material_override = _make_volcanic_rock_mat(0.18, -0.45, -9999.0)
	root.add_child(reef_mi)

	# Listing & stern-down hull transform (18.5 deg starboard roll + 5.2 deg pitch so stern sits half-submerged, clipper bow proud!)
	var hull_root := Node3D.new()
	hull_root.name = "WreckHullRoot"
	hull_root.position = Vector3(0.0, -1.0, 0.0)
	hull_root.rotation_degrees = Vector3(5.2, 0.0, 18.5)
	root.add_child(hull_root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hull_grey := Color(0.36, 0.39, 0.42)
	var hull_dk_grey := Color(0.26, 0.29, 0.32)
	var boot_black := Color(0.10, 0.11, 0.13)
	var hull_red := Color(0.46, 0.16, 0.11)
	var hull_rust := Color(0.42, 0.19, 0.10)
	var deck_teak := Color(0.46, 0.36, 0.24)
	var super_grey := Color(0.44, 0.47, 0.49)
	var gun_metal := Color(0.18, 0.20, 0.22)
	var dark_slit := Color(0.05, 0.06, 0.08)
	var canvas_tan := Color(0.58, 0.53, 0.44)

	# 2. Sleek 166m Raked Atlantic Clipper-Bow WWII Dreadnought Hull with Dark Charcoal Waterline Boot-Topping Belt!
	var hull_sections := [
		{"z_d": -88.0, "z_bt": -82.0, "z_wl": -80.5, "z_b": -74.5, "w": 0.40, "w_wl": 0.22, "w_b": 0.18, "h": 16.2}, # Raked Atlantic clipper bow!
		{"z_d": -75.0, "z_bt": -73.0, "z_wl": -72.2, "z_b": -69.5, "w": 6.6,  "w_wl": 4.2,  "w_b": 2.4,  "h": 15.1},
		{"z_d": -60.0, "z_bt": -59.5, "z_wl": -59.2, "z_b": -58.5, "w": 14.0, "w_wl": 11.2, "w_b": 7.6,  "h": 14.0},
		{"z_d": -42.0, "z_bt": -42.0, "z_wl": -42.0, "z_b": -42.0, "w": 20.6, "w_wl": 18.6, "w_b": 14.8, "h": 13.1},
		{"z_d": -20.0, "z_bt": -20.0, "z_wl": -20.0, "z_b": -20.0, "w": 24.4, "w_wl": 23.0, "w_b": 19.2, "h": 12.6},
		{"z_d":   8.0, "z_bt":   8.0, "z_wl":   8.0, "z_b":   8.0, "w": 24.6, "w_wl": 23.2, "w_b": 19.4, "h": 12.3},
		{"z_d":  32.0, "z_bt":  32.0, "z_wl":  32.0, "z_b":  32.0, "w": 22.4, "w_wl": 21.0, "w_b": 17.2, "h": 11.9},
		{"z_d":  54.0, "z_bt":  54.0, "z_wl":  54.0, "z_b":  54.0, "w": 17.2, "w_wl": 15.6, "w_b": 12.2, "h": 11.4},
		{"z_d":  70.0, "z_bt":  70.0, "z_wl":  70.0, "z_b":  70.0, "w": 11.4, "w_wl": 10.0, "w_b": 7.2,  "h": 10.9},
		{"z_d":  78.0, "z_bt":  78.0, "z_wl":  78.0, "z_b":  78.0, "w": 6.2,  "w_wl": 5.2,  "w_b": 3.4,  "h": 10.5},
	]
	# Helper to sample exact interpolated hull deck half-width, waterline half-width, and deck height at any z
	var sample_hull := func(zq: float) -> Vector3:
		for si in range(hull_sections.size() - 1):
			var a: Dictionary = hull_sections[si]
			var b: Dictionary = hull_sections[si + 1]
			var za: float = float(a.z_d); var zb: float = float(b.z_d)
			if zq >= za and zq <= zb:
				var tf := clampf((zq - za) / maxf(0.01, zb - za), 0.0, 1.0)
				return Vector3(
					lerpf(float(a.w) * 0.5, float(b.w) * 0.5, tf),
					lerpf(float(a.w_wl) * 0.5, float(b.w_wl) * 0.5, tf),
					lerpf(float(a.h) - 6.0, float(b.h) - 6.0, tf)
				)
		return Vector3(11.0, 10.5, 6.2)

	var y_bt := 1.9
	var y_wl := 0.5
	var yb := -15.0
	for i in range(hull_sections.size() - 1):
		var s0: Dictionary = hull_sections[i]
		var s1: Dictionary = hull_sections[i + 1]
		var zd0: float = float(s0.z_d); var zd1: float = float(s1.z_d)
		var zbt0: float = float(s0.z_bt); var zbt1: float = float(s1.z_bt)
		var zwl0: float = float(s0.z_wl); var zwl1: float = float(s1.z_wl)
		var zb0: float = float(s0.z_b); var zb1: float = float(s1.z_b)
		var w0: float = float(s0.w) * 0.5; var w1: float = float(s1.w) * 0.5
		var w0_wl: float = float(s0.w_wl) * 0.5; var w1_wl: float = float(s1.w_wl) * 0.5
		var w0_bt := lerpf(w0_wl, w0, 0.22); var w1_bt := lerpf(w1_wl, w1, 0.22)
		var w0_b: float = float(s0.w_b) * 0.5; var w1_b: float = float(s1.w_b) * 0.5
		var y0: float = float(s0.h) - 6.0; var y1: float = float(s1.h) - 6.0
		var col_up: Color = hull_grey.darkened(0.015 * float(i))
		var col_lo: Color = hull_red.darkened(0.015 * float(i))
		# Weathered teak main deck
		_add_quad(st, Vector3(-w0, y0, zd0), Vector3(w0, y0, zd0), Vector3(w1, y1, zd1), Vector3(-w1, y1, zd1), deck_teak)
		# Port: upper flared grey freeboard -> 1.4m dark charcoal boot-topping stripe -> antifouling red-oxide lower hull
		_add_quad(st, Vector3(-w0_bt, y_bt, zbt0), Vector3(-w0, y0, zd0), Vector3(-w1, y1, zd1), Vector3(-w1_bt, y_bt, zbt1), col_up)
		_add_quad(st, Vector3(-w0_wl, y_wl, zwl0), Vector3(-w0_bt, y_bt, zbt0), Vector3(-w1_bt, y_bt, zbt1), Vector3(-w1_wl, y_wl, zwl1), boot_black)
		_add_quad(st, Vector3(-w0_b, yb, zb0), Vector3(-w0_wl, y_wl, zwl0), Vector3(-w1_wl, y_wl, zwl1), Vector3(-w1_b, yb, zb1), col_lo)
		# Starboard: upper flared grey freeboard -> 1.4m dark charcoal boot-topping stripe -> antifouling red-oxide lower hull
		_add_quad(st, Vector3(w0, y0, zd0), Vector3(w0_bt, y_bt, zbt0), Vector3(w1_bt, y_bt, zbt1), Vector3(w1, y1, zd1), col_up.darkened(0.05))
		_add_quad(st, Vector3(w0_bt, y_bt, zbt0), Vector3(w0_wl, y_wl, zwl0), Vector3(w1_wl, y_wl, zwl1), Vector3(w1_bt, y_bt, zbt1), boot_black)
		_add_quad(st, Vector3(w0_wl, y_wl, zwl0), Vector3(w0_b, yb, zb0), Vector3(w1_b, yb, zb1), Vector3(w1_wl, y_wl, zwl1), col_lo.darkened(0.05))
		# Solid armored deck coaming/gunwale rail WITH grounded vertical stanchion posts (zero floating wires!)
		_add_beam(st, Vector3(-w0 + 0.22, y0 + 0.65, zd0), Vector3(-w1 + 0.22, y1 + 0.65, zd1), 0.16, hull_dk_grey)
		_add_beam(st, Vector3(w0 - 0.22, y0 + 0.65, zd0), Vector3(w1 - 0.22, y1 + 0.65, zd1), 0.16, hull_dk_grey)
		_add_beam(st, Vector3(-w0 + 0.22, y0 - 0.1, zd0), Vector3(-w0 + 0.22, y0 + 0.68, zd0), 0.14, hull_dk_grey)
		_add_beam(st, Vector3(w0 - 0.22, y0 - 0.1, zd0), Vector3(w0 - 0.22, y0 + 0.68, zd0), 0.14, hull_dk_grey)
	# Stern transom & raked bow stem knife-cap
	_add_quad(st, Vector3(-3.1, 4.5, 78.0), Vector3(3.1, 4.5, 78.0), Vector3(2.6, y_wl, 78.0), Vector3(-2.6, y_wl, 78.0), hull_dk_grey)
	_add_quad(st, Vector3(-2.6, y_wl, 78.0), Vector3(2.6, y_wl, 78.0), Vector3(1.7, yb, 78.0), Vector3(-1.7, yb, 78.0), hull_red.darkened(0.1))
	_add_quad(st, Vector3(-0.20, 10.2, -88.0), Vector3(0.20, 10.2, -88.0), Vector3(0.11, y_wl, -80.5), Vector3(-0.11, y_wl, -80.5), hull_dk_grey)
	_add_quad(st, Vector3(-0.11, y_wl, -80.5), Vector3(0.11, y_wl, -80.5), Vector3(0.09, yb, -74.5), Vector3(-0.09, yb, -74.5), hull_red.darkened(0.1))

	# Forecastle deck details: V-shaped steel wave breakwater, twin anchor windlasses, heavy anchor chains & flush bow hawsepipes!
	_add_beam(st, Vector3(0.0, 8.3, -63.0), Vector3(-5.8, 7.9, -57.0), 0.65, super_grey)
	_add_beam(st, Vector3(0.0, 8.3, -63.0), Vector3(5.8, 7.9, -57.0), 0.65, super_grey)
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		_add_cyl(st, _xf(Vector3(sxf * 2.1, 8.8, -66.5)), 0.92, 0.82, 1.35, 10, gun_metal, true, true)
		_add_beam(st, Vector3(sxf * 2.1, 8.4, -66.5), Vector3(sxf * 1.4, 9.2, -75.0), 0.24, hull_rust)
		# Flush contoured anchor hawsepipe collar + sleek tapered anchor shank & flukes hugging bow flare!
		var bh: Vector3 = sample_hull.call(-74.0)
		var hw_x := lerpf(bh.y, bh.x, 0.72)
		_add_cyl(st, _xf(Vector3(sxf * (hw_x - 0.15), 7.1, -74.0), Vector3(0.0, sxf * 20.0, 90.0)), 0.62, 0.62, 0.55, 10, dark_slit, true, true)
		_add_beam(st, Vector3(sxf * hw_x, 7.1, -74.0), Vector3(sxf * (hw_x + 0.12), 5.3, -73.8), 0.22, hull_rust)
		_add_beam(st, Vector3(sxf * (hw_x + 0.12), 5.3, -73.8), Vector3(sxf * (hw_x + 0.16), 5.8, -74.5), 0.24, hull_rust)
		_add_beam(st, Vector3(sxf * (hw_x + 0.12), 5.3, -73.8), Vector3(sxf * (hw_x + 0.16), 5.8, -73.1), 0.24, hull_rust)
		# Exact hull-interpolated porthole row seated flush on upper freeboard (ZERO floating portholes!)
		for pz in [-34.0, -24.0, -14.0, -4.0, 6.0, 16.0, 26.0]:
			var ph: Vector3 = sample_hull.call(float(pz))
			var px_hull := lerpf(ph.y, ph.x, 0.66)
			_add_box(st, _xf(Vector3(sxf * (px_hull - 0.08), 4.7, float(pz))), Vector3(0.32, 0.66, 0.66), dark_slit)

	# Contoured Flush Starboard Battle-Damage Torpedo/Reef Hull Scar (inset cleanly into hull curve with torn steel ribs — NOT a protruding shoebox!)
	var br_h: Vector3 = sample_hull.call(-12.0)
	var br_x := lerpf(br_h.y, br_h.x, 0.52)
	_add_box(st, _xf(Vector3(br_x - 0.35, 3.6, -12.0)), Vector3(0.9, 3.8, 8.8), dark_slit)
	for ri in range(4):
		var rz := -15.2 + float(ri) * 2.1
		_add_beam(st, Vector3(br_x - 0.05, 1.8, rz), Vector3(br_x + 0.22, 5.4, rz + 0.4), 0.20, hull_rust)

	# 3. Sloped Multi-Tier WWII Pagoda Bridge Superstructure & Armored Casemate Citadel
	# Lower armored citadel deckhouse with chamfered upper slope & catwalk overhang lip
	_add_frustum(st, _xf(Vector3(0.0, 6.4, 2.0)), Vector2(15.4, 44.0), Vector2(14.2, 42.0), 6.4, super_grey, hull_dk_grey)
	_add_box(st, _xf(Vector3(0.0, 13.0, 2.0)), Vector3(15.6, 0.45, 43.2), hull_dk_grey)
	# Secondary 5-inch dual-purpose casemate gun turrets tucked cleanly inside hull beam along citadel waist!
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		for sz in [-11.0, 12.0]:
			var sp := Vector3(sxf * 8.1, 11.4, float(sz))
			_add_cyl(st, _xf(sp + Vector3(0.0, -1.6, 0.0)), 1.9, 1.9, 2.6, 10, hull_dk_grey, true)
			_add_box(st, _xf(sp, Vector3(0.0, sxf * 68.0, 0.0)), Vector3(3.1, 2.0, 3.4), super_grey, hull_rust)
			var b_dir := Vector3(sxf * 0.92, 0.28, -0.18).normalized()
			_add_beam(st, sp + Vector3(0.0, 0.2, -0.42), sp + Vector3(0.0, 0.2, -0.42) + b_dir * 5.2, 0.16, gun_metal)
			_add_beam(st, sp + Vector3(0.0, 0.2, 0.42), sp + Vector3(0.0, 0.2, 0.42) + b_dir * 5.2, 0.16, gun_metal)

	# Sloped Forward Armored Pagoda Conning Tower (tapered frustum tiers + cantilevered catwalk galleries + angled wing struts!)
	_add_frustum(st, _xf(Vector3(0.0, 13.0, -10.5)), Vector2(11.6, 14.8), Vector2(10.0, 12.8), 6.2, super_grey, hull_dk_grey)
	_add_box(st, _xf(Vector3(0.0, 19.2, -10.8)), Vector3(11.4, 0.42, 13.6), hull_dk_grey) # Mid pagoda catwalk gallery
	_add_frustum(st, _xf(Vector3(0.0, 19.4, -11.5), Vector3(0.0, 0.0, 2.2)), Vector2(9.6, 10.8), Vector2(8.4, 9.2), 4.4, super_grey, hull_rust)
	# Cantilevered open navigation bridge wings with angled support struts & dark recessed viewport band
	_add_box(st, _xf(Vector3(0.0, 24.4, -12.2), Vector3(0.0, 0.0, 3.0)), Vector3(15.4, 2.2, 5.0), hull_grey, hull_dk_grey)
	_add_box(st, _xf(Vector3(0.0, 24.6, -14.75), Vector3(0.0, 0.0, 3.0)), Vector3(11.4, 0.90, 0.42), dark_slit)
	_add_beam(st, Vector3(-4.6, 21.2, -12.0), Vector3(-7.2, 23.4, -12.2), 0.24, hull_dk_grey)
	_add_beam(st, Vector3(4.6, 21.2, -12.0), Vector3(7.2, 23.4, -12.2), 0.24, hull_dk_grey)
	# Armored Fire-Control Director Hood with optical rangefinder ears
	_add_frustum(st, _xf(Vector3(0.0, 25.5, -11.8), Vector3(0.0, 12.0, 3.5)), Vector2(5.8, 6.6), Vector2(4.6, 5.2), 3.6, super_grey, hull_dk_grey)
	_add_cyl(st, _xf(Vector3(0.0, 28.1, -11.8), Vector3(0.0, 12.0, 90.0)), 0.68, 0.68, 8.6, 10, gun_metal, true, true)

	# Tall Braced Tripod Foremast + Crow's Nest + Yardarms + Wire Rigging Stays + WWII Mattress Radar Array
	var mast_top := Vector3(1.6, 44.5, -9.8)
	_add_beam(st, Vector3(0.0, 28.2, -11.8), mast_top, 0.64, hull_dk_grey)
	_add_beam(st, Vector3(-4.2, 23.5, -6.5), mast_top + Vector3(-0.3, -4.5, 0.0), 0.42, super_grey)
	_add_beam(st, Vector3(4.2, 23.5, -6.5), mast_top + Vector3(0.3, -4.5, 0.0), 0.42, super_grey)
	# Tensioned mast guy-wire stays down to bridge wings & forward deck
	_add_beam(st, mast_top + Vector3(-0.2, -2.5, 0.0), Vector3(-6.8, 25.4, -12.2), 0.09, gun_metal)
	_add_beam(st, mast_top + Vector3(0.2, -2.5, 0.0), Vector3(6.8, 25.4, -12.2), 0.09, gun_metal)
	_add_beam(st, mast_top + Vector3(0.0, -3.5, 0.0), Vector3(0.0, 13.5, -24.0), 0.09, gun_metal)
	# Crow's nest armored spotting platform + signal yardarms + WWII mattress air-search radar
	_add_cyl(st, _xf(mast_top + Vector3(-0.4, -7.2, 0.0), Vector3(0.0, 0.0, 4.0)), 2.5, 2.8, 1.8, 10, hull_dk_grey, true, true)
	_add_beam(st, mast_top + Vector3(-8.2, -5.2, 0.0), mast_top + Vector3(8.2, -3.6, 0.0), 0.26, hull_rust)
	_add_beam(st, mast_top + Vector3(-5.0, -1.6, 0.0), mast_top + Vector3(5.0, -0.8, 0.0), 0.20, hull_rust)
	var rad_c := mast_top + Vector3(0.2, 1.2, 0.0)
	_add_beam(st, rad_c + Vector3(-3.8, -1.4, 0.0), rad_c + Vector3(3.8, -1.4, 0.0), 0.16, gun_metal)
	_add_beam(st, rad_c + Vector3(-3.8, 1.4, 0.0), rad_c + Vector3(3.8, 1.4, 0.0), 0.16, gun_metal)
	for rx_i in [-3.8, -1.9, 0.0, 1.9, 3.8]:
		_add_beam(st, rad_c + Vector3(float(rx_i), -1.4, 0.0), rad_c + Vector3(float(rx_i), 1.4, 0.0), 0.14, gun_metal)

	# Streamlined Elliptical WWII Raked Smokestack Funnels (scaled X=0.64 oval profile + uptake casings + hooded caps!)
	var funnels := [
		{"pos": Vector3(0.0, 19.8, 4.5), "rot": Vector3(11.0, 0.0, 3.0), "r0": 4.4, "r1": 3.8, "h": 15.2},
		{"pos": Vector3(0.4, 17.6, 19.5), "rot": Vector3(14.0, 0.0, 9.5), "r0": 3.8, "r1": 3.2, "h": 12.4},
	]
	for fc in funnels:
		var f_base := _xf(fc.pos, fc.rot)
		var f_oval := Transform3D(f_base.basis.scaled(Vector3(0.64, 1.0, 1.0)), f_base.origin)
		var fh: float = float(fc.h)
		# Armored uptake casing seated cleanly into citadel roof
		_add_box(st, _xf(Vector3(fc.pos.x, 14.0, fc.pos.z - 0.8)), Vector3(float(fc.r0) * 1.4, 3.6, float(fc.r0) * 2.1), hull_dk_grey)
		_add_cyl(st, f_oval, float(fc.r0), float(fc.r1), fh, 16, hull_grey, true, true)
		_add_cyl(st, f_oval * Transform3D(Basis.IDENTITY, Vector3(0.0, fh * 0.48, 0.0)), float(fc.r1) + 0.16, float(fc.r1) + 0.10, 2.5, 16, gun_metal, true, true)
		_add_cyl(st, f_oval * Transform3D(Basis.IDENTITY, Vector3(0.0, fh * 0.54, 0.0)), float(fc.r1) * 0.78, float(fc.r1) * 0.78, 0.8, 14, dark_slit, true, true)
		# External steam pipes running up front face of elliptical funnel
		_add_beam(st, f_oval * Vector3(-0.9, -fh * 0.42, -float(fc.r0) - 0.12), f_oval * Vector3(-0.85, fh * 0.36, -float(fc.r1) - 0.12), 0.20, hull_rust)
		_add_beam(st, f_oval * Vector3(0.9, -fh * 0.42, -float(fc.r0) - 0.12), f_oval * Vector3(0.85, fh * 0.36, -float(fc.r1) - 0.12), 0.20, hull_rust)

	# Aft Secondary Fire-Control Tower + Short Aft Mast + Grounded Fantail Crane seated firmly into visible deck at z=55m!
	_add_frustum(st, _xf(Vector3(0.0, 13.0, 29.5)), Vector2(7.6, 8.8), Vector2(6.4, 7.2), 5.2, super_grey, hull_dk_grey)
	_add_beam(st, Vector3(0.0, 18.0, 29.5), Vector3(0.6, 28.5, 31.0), 0.38, hull_dk_grey)
	_add_beam(st, Vector3(-3.2, 24.8, 30.5), Vector3(3.8, 25.4, 30.5), 0.18, hull_rust)
	var crane_deck_y: float = sample_hull.call(55.0).z
	_add_cyl(st, _xf(Vector3(0.0, crane_deck_y + 0.4, 55.0)), 1.05, 0.85, 2.2, 10, hull_dk_grey, true, true)
	_add_beam(st, Vector3(0.0, crane_deck_y - 0.5, 55.0), Vector3(0.0, crane_deck_y + 7.2, 55.0), 0.42, hull_rust)
	_add_beam(st, Vector3(0.0, crane_deck_y + 6.4, 55.0), Vector3(2.8, crane_deck_y + 12.2, 64.0), 0.30, hull_rust)
	_add_beam(st, Vector3(0.0, crane_deck_y + 7.1, 55.0), Vector3(2.8, crane_deck_y + 12.2, 64.0), 0.12, gun_metal)

	# Circular AA Bofors Gun Tubs tucked cleanly INSIDE hull beam + Lifeboat Davits along Midship Waist
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		_add_cyl(st, _xf(Vector3(sxf * 8.2, 7.5, -24.0)), 1.95, 1.95, 1.5, 10, hull_dk_grey, true, true)
		_add_cyl(st, _xf(Vector3(sxf * 8.0, 7.2, 24.0)), 1.90, 1.90, 1.5, 10, hull_dk_grey, true, true)
		for dz in [1.0, 8.0]:
			var db := Vector3(sxf * 9.8, 6.5, float(dz))
			_add_beam(st, db, db + Vector3(sxf * 1.2, 3.6, 0.0), 0.18, super_grey)

	# 4. Three Detailed Armored Triple-16-Inch Main Gun Turrets (Turret A, Superfiring Turret B, Aft Turret X!)
	var turrets := [
		{"pos": Vector3(0.0, 8.8, -46.0), "barb_r": 5.2, "barb_h": 3.4, "yaw": -16.0, "elevs": [16.0, 19.0, 15.0], "dir": -1.0},
		{"pos": Vector3(0.0, 12.6, -30.5), "barb_r": 5.2, "barb_h": 6.8, "yaw": 36.0, "elevs": [29.0, 6.0, 26.0], "dir": -1.0},
		{"pos": Vector3(0.0, 7.6, 42.0), "barb_r": 4.4, "barb_h": 3.2, "yaw": -24.0, "elevs": [13.0, 14.0, 11.0], "dir": 1.0},
	]
	for t_cfg in turrets:
		var tp: Vector3 = t_cfg.pos
		var br: float = float(t_cfg.barb_r)
		var bh: float = float(t_cfg.barb_h)
		var tyaw: float = float(t_cfg.yaw)
		var tdir: float = float(t_cfg.dir)
		var elevs: Array = t_cfg.elevs
		var t_xf := _xf(tp, Vector3(0.0, tyaw, 0.0))
		_add_cyl(st, _xf(tp + Vector3(0.0, -bh * 0.5, 0.0)), br, br - 0.15, bh, 14, hull_dk_grey, true, true)
		_add_frustum(st, t_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.4, 0.0)), Vector2(9.2, 11.0), Vector2(7.6, 8.8), 3.7, super_grey, hull_dk_grey)
		_add_cyl(st, t_xf * Transform3D(Basis.from_euler(Vector3(0.0, 0.0, PI * 0.5)), Vector3(0.0, 1.85, -tdir * 2.1)), 0.52, 0.52, 10.2, 10, gun_metal, true, true)
		var bx_list := [-2.25, 0.0, 2.25]
		for bi in range(3):
			var bx: float = float(bx_list[bi])
			var el_rad := deg_to_rad(float(elevs[bi]))
			var b_root := t_xf * Vector3(bx, 1.20, tdir * 4.4)
			var b_vec := (t_xf.basis * Vector3(0.0, sin(el_rad), tdir * cos(el_rad))).normalized()
			_add_box(st, _xf(b_root, Vector3(0.0, tyaw, 0.0)), Vector3(1.40, 1.30, 1.55), canvas_tan)
			_add_beam(st, b_root, b_root + b_vec * 6.2, 0.56, gun_metal)
			_add_beam(st, b_root + b_vec * 6.0, b_root + b_vec * 15.0, 0.40, gun_metal)
			_add_beam(st, b_root + b_vec * 14.6, b_root + b_vec * 15.6, 0.48, hull_dk_grey)

	st.generate_normals()
	var wreck_mi := MeshInstance3D.new()
	wreck_mi.name = "BattleshipWreckMesh"
	wreck_mi.mesh = st.commit()
	wreck_mi.material_override = _make_weathered_steel_mat(0.68, 0.0, 1.0)
	hull_root.add_child(wreck_mi)

	# 5. Vivid Turquoise Tropical Reef Shoal + Elongated Directional Surf Break hugging the windward hull waterline & reef ridge!
	var surf_quad := QuadMesh.new()
	surf_quad.size = Vector2(1.0, 1.0)

	var outer_shoal := MeshInstance3D.new()
	outer_shoal.mesh = surf_quad
	outer_shoal.position = Vector3(2.0, 0.22, -6.0)
	outer_shoal.rotation.x = -PI * 0.5
	outer_shoal.scale = Vector3(118.0, 238.0, 1.0)
	outer_shoal.material_override = _make_reef_shoal_mat(Color(0.07, 0.66, 0.76), 0.56)
	outer_shoal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_shoal)

	var inner_shoal := MeshInstance3D.new()
	inner_shoal.mesh = surf_quad
	inner_shoal.position = Vector3(2.0, 0.34, -10.0)
	inner_shoal.rotation.x = -PI * 0.5
	inner_shoal.scale = Vector3(68.0, 192.0, 1.0)
	inner_shoal.material_override = _make_reef_shoal_mat(Color(0.14, 0.84, 0.84), 0.68)
	inner_shoal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner_shoal)

	var foam_mat := _make_soft_foam_mat(Color(0.96, 0.995, 1.0), 0.84)
	for s_cfg in [
		# Elongated directional surf bands hugging the hull flanks & jagged reef crest (NO circular soapy blobs!)
		{"x": 11.0, "z": -16.0, "sx": 26.0, "sz": 96.0},
		{"x": -10.0, "z": -38.0, "sx": 24.0, "sz": 78.0},
		{"x": 2.0, "z": 36.0, "sx": 28.0, "sz": 76.0},
	]:
		var sm := MeshInstance3D.new()
		sm.mesh = surf_quad
		sm.material_override = foam_mat
		sm.position = Vector3(float(s_cfg.x), 0.46, float(s_cfg.z))
		sm.rotation.x = -PI * 0.5
		sm.scale = Vector3(float(s_cfg.sx), float(s_cfg.sz), 1.0)
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(sm)

	# Tapered silhouette-matched hull colliders (narrow bow/stern + wide midship + superstructure + full tripod mast/radar!)
	_add_box_col(hull_root, Vector3(0.0, 4.5, -1.0), Vector3(24.0, 14.5, 90.0))   # Midship citadel
	_add_box_col(hull_root, Vector3(0.0, 5.2, -64.0), Vector3(11.0, 14.0, 42.0)) # Tapered clipper bow
	_add_box_col(hull_root, Vector3(0.0, 4.0, 58.0), Vector3(12.0, 12.0, 34.0))  # Tapered cruiser stern
	_add_box_col(hull_root, Vector3(0.0, 21.0, -3.0), Vector3(15.0, 26.0, 44.0)) # Pagoda & funnels
	_add_box_col(hull_root, Vector3(0.8, 39.0, -10.5), Vector3(6.5, 16.0, 8.0))  # Upper tripod mast & radar array
	return root

static func _make_coastal_masonry_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

varying vec3 v_wpos;
varying vec3 v_wnorm;
varying vec3 v_vcol;

float h21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
	           mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * n2(p);
		p = p * 2.05 + vec2(17.3, 31.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = COLOR.rgb;
}

void fragment() {
	vec3 wn = normalize(v_wnorm);
	vec3 w = pow(abs(wn), vec3(4.0));
	w /= max(0.001, w.x + w.y + w.z);

	vec2 uv_x = v_wpos.zy;
	vec2 uv_y = v_wpos.xz;
	vec2 uv_z = v_wpos.xy;

	// Subtle coastal stucco/masonry weathering & rain streaks
	float grain = fbm(uv_x * 1.1) * w.x + fbm(uv_y * 1.1) * w.y + fbm(uv_z * 1.1) * w.z;
	float streak = fbm(vec2(uv_x.x * 0.55, uv_x.y * 0.10)) * w.x + fbm(vec2(uv_z.x * 0.55, uv_z.y * 0.10)) * w.z + 0.5 * w.y;
	// Subtle dressed-stone horizontal courses
	float course = smoothstep(0.44, 0.49, abs(fract(v_wpos.y * 0.55) - 0.5));

	// Detect glass/metal vs painted masonry via vertex color saturation/darkness
	float is_dark = 1.0 - smoothstep(0.18, 0.36, max(v_vcol.r, max(v_vcol.g, v_vcol.b)));
	float is_glass = smoothstep(0.08, 0.22, v_vcol.b - v_vcol.r) * (1.0 - smoothstep(0.45, 0.72, v_vcol.r));

	vec3 col = v_vcol * (0.89 + 0.22 * grain) * (1.0 - course * 0.10 * (1.0 - is_glass));
	// Salt-spray & sea-mist vertical weathering
	float grime = smoothstep(0.48, 0.78, streak) * (1.0 - is_glass) * (1.0 - is_dark * 0.6);
	col = mix(col, col * vec3(0.76, 0.74, 0.70), grime * 0.42);
	// Damp moss/lichen creeping ONLY on lower stone retaining plinth (y < 18.8m — keeps cottage walls crisp!)
	float damp = (1.0 - smoothstep(14.0, 18.8, v_wpos.y + (grain - 0.5) * 1.8)) * (1.0 - is_glass);
	col = mix(col, vec3(0.22, 0.28, 0.18), damp * 0.35);

	float bump_h = (grain * 0.30 - course * 0.22) * (1.0 - is_glass);
	vec3 grad = vec3(dFdx(bump_h), dFdy(bump_h), 0.0);
	NORMAL = normalize(NORMAL - grad * 1.3);

	ALBEDO = col;
	METALLIC = mix(0.04, 0.55, is_dark * 0.7);
	ROUGHNESS = mix(mix(0.82, 0.38, is_dark), 0.12, is_glass);
	SPECULAR = mix(0.32, 0.85, is_glass);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

# ==============================================================================
# #25 HEADLAND STRIPED LIGHTHOUSE COMPOUND WITH ROTATING BEACON (ARCHIPELAGO FLAVOR #5 — AAA)
# ==============================================================================
static func build_coastal_lighthouse(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "CoastalLighthouse"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	# 1. Dramatic Sculpted Volcanic Basalt Coastal Promontory (+Z seaward into Pacific, -Z stepped rocky ridge into South Atoll bluff!)
	var plat_y := 18.0
	var st_rock := SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Main broad flat-crowned basalt promontory under tower & compound (rises from y=-16m underwater to y=18.5m!)
	_add_sculpted_basalt(st_rock, Vector3(0.0, -16.0, 0.0), 36.0, 34.0, 34.5, 1.7, 18, 12, 0.76)
	# Flanking inland/east & west rocky shelves + continuous stepped volcanic bluff ridge linking into South Atoll hillside (-Z)!
	_add_sculpted_basalt(st_rock, Vector3(17.0, -16.0, -10.0), 28.0, 26.0, 34.2, 4.2, 16, 12, 0.78)
	_add_sculpted_basalt(st_rock, Vector3(-14.0, -16.0, -12.0), 24.0, 24.0, 33.8, 7.6, 14, 10, 0.74)
	_add_sculpted_basalt(st_rock, Vector3(2.0, -14.0, -34.0), 32.0, 28.0, 27.5, 9.4, 14, 10, 0.42)
	_add_sculpted_basalt(st_rock, Vector3(-20.0, -14.0, -32.0), 22.0, 22.0, 23.0, 12.1, 12, 8, 0.32)
	_add_sculpted_basalt(st_rock, Vector3(24.0, -14.0, -28.0), 22.0, 22.0, 22.5, 15.7, 12, 8, 0.34)
	st_rock.generate_normals()
	var rock_mi := MeshInstance3D.new()
	rock_mi.name = "LighthouseHeadlandRock"
	rock_mi.mesh = st_rock.commit()
	# wet_level = -1.6 on landward headland basalt so dry sandy beach flanks NEVER get painted with white ocean surf foam!
	rock_mi.material_override = _make_volcanic_rock_mat(0.72, -1.6, -9999.0)
	root.add_child(rock_mi)

	# Separate True Seaward/In-Water Jagged Reef Stacks (+Z, asymmetric craggy profiles, ZERO uniform smooth muffins!)
	var st_sea_rock := SurfaceTool.new()
	st_sea_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_sculpted_basalt(st_sea_rock, Vector3(-24.0, -11.0, 30.0), 14.0, 9.5, 19.5, 11.3, 14, 8, 0.08)
	_add_sculpted_basalt(st_sea_rock, Vector3(19.0,  -11.0, 34.0), 10.5, 15.0, 16.2, 14.8, 14, 8, 0.10)
	_add_sculpted_basalt(st_sea_rock, Vector3(-3.0,  -11.0, 42.0), 15.5, 8.5, 14.8, 18.2, 12, 8, 0.06)
	st_sea_rock.generate_normals()
	var sea_rock_mi := MeshInstance3D.new()
	sea_rock_mi.name = "LighthouseSeaStacks"
	sea_rock_mi.mesh = st_sea_rock.commit()
	sea_rock_mi.material_override = _make_volcanic_rock_mat(0.22, -0.25, -9999.0)
	root.add_child(sea_rock_mi)

	# 2. AAA Striped Masonry Lighthouse Tower (Separate smooth-shaded mesh for silky-smooth 32-seg cylinder & cupola!)
	var st_smooth := SurfaceTool.new()
	st_smooth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stone_lt := Color(0.66, 0.65, 0.61)
	var stone_dk := Color(0.44, 0.44, 0.42)
	var stripe_w := Color(0.94, 0.94, 0.91)
	var stripe_r := Color(0.84, 0.17, 0.13)
	var iron_dk := Color(0.13, 0.15, 0.17)
	var brass := Color(0.76, 0.60, 0.24)
	var glass_dk := Color(0.14, 0.30, 0.42)
	var roof_red := Color(0.66, 0.19, 0.14)
	var timber := Color(0.40, 0.28, 0.18)
	var brick_red := Color(0.56, 0.24, 0.18)
	var crate_tan := Color(0.58, 0.44, 0.26)

	# Deep battered dressed-stone compound plinth seated firmly inside the promontory crown (ZERO protruding concrete wedges!)
	_add_cyl(st, _xf(Vector3(0.0, plat_y - 4.5, 1.0)), 14.6, 12.6, 10.5, 24, stone_dk, true, true)
	_add_cyl(st, _xf(Vector3(0.0, plat_y + 1.0, 1.0)), 12.8, 12.8, 0.65, 24, stone_lt, true, true)
	# Tucked stone foundations directly under cottage & oil-house (flush with promontory crown!)
	_add_box(st, _xf(Vector3(14.5, plat_y - 4.0, -8.5)), Vector3(16.5, 9.5, 14.5), stone_dk, stone_lt)
	_add_box(st, _xf(Vector3(-11.0, plat_y - 4.0, -10.0)), Vector3(10.5, 9.5, 10.0), stone_dk, stone_lt)

	# Tower Stone Base Plinth + Entry Vestibule Porch with Pitched Red Roof & Recessed Wooden Door
	var tower_y0 := plat_y + 3.2
	_add_cyl(st_smooth, _xf(Vector3(0.0, plat_y + 2.2, 1.0)), 7.6, 7.0, 3.2, 32, stone_lt, true, true)
	_add_box(st, _xf(Vector3(6.8, plat_y + 3.2, 1.0)), Vector3(3.4, 4.4, 3.8), stripe_w, stone_lt)
	_add_frustum(st, _xf(Vector3(6.9, plat_y + 5.4, 1.0)), Vector2(4.0, 4.4), Vector2(3.6, 0.35), 1.8, roof_red, roof_red.darkened(0.12))
	_add_box(st, _xf(Vector3(8.55, plat_y + 2.7, 1.0)), Vector3(0.35, 2.8, 1.6), brick_red)
	_add_box(st, _xf(Vector3(9.3, plat_y + 1.1, 1.0)), Vector3(1.8, 0.6, 2.4), stone_lt)

	# 6 Bold Alternating Red-and-White Tapered Tower Bands (32 segments + smooth indexed normals = ZERO vertical facets!)
	var bands := 6
	var band_h := 7.4
	for bi in range(bands):
		var t0 := float(bi) / float(bands)
		var t1 := float(bi + 1) / float(bands)
		var r0 := lerpf(6.7, 3.85, t0)
		var r1 := lerpf(6.7, 3.85, t1)
		var cy := tower_y0 + (float(bi) + 0.5) * band_h
		var bcol := stripe_w if (bi % 2 == 0) else stripe_r
		_add_cyl(st_smooth, _xf(Vector3(0.0, cy, 1.0)), r0, r1, band_h + 0.08, 32, bcol, true, true)
		if bi >= 1 and bi <= 4:
			var wa := float(bi) * 1.15 + 0.4
			var wr := lerpf(r0, r1, 0.5) - 0.15
			var wx := cos(wa) * wr
			var wz := 1.0 + sin(wa) * wr
			var w_xf := _xf(Vector3(wx, cy, wz), Vector3(0.0, -rad_to_deg(wa) + 90.0, 0.0))
			_add_box(st, w_xf, Vector3(1.25, 2.1, 0.65), stone_lt)
			_add_box(st, w_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.16)), Vector3(0.85, 1.65, 0.45), glass_dk)

	# Corbelled Cast-Iron Watchroom & Cantilevered Gallery Deck with 16 Angled Corbel Brackets!
	var gal_y := tower_y0 + float(bands) * band_h
	_add_cyl(st_smooth, _xf(Vector3(0.0, gal_y - 0.6, 1.0)), 4.1, 4.7, 1.4, 32, stone_dk, true, true)
	_add_cyl(st_smooth, _xf(Vector3(0.0, gal_y + 0.65, 1.0)), 6.1, 6.1, 1.2, 32, iron_dk, true, true)
	for ci in range(16):
		var ca := float(ci) * TAU / 16.0
		_add_beam(st, Vector3(cos(ca) * 3.9, gal_y - 1.6, 1.0 + sin(ca) * 3.9), Vector3(cos(ca) * 5.8, gal_y + 0.2, 1.0 + sin(ca) * 5.8), 0.24, iron_dk)
	for ri in range(16):
		var a0 := float(ri) * TAU / 16.0
		var a1 := float(ri + 1) * TAU / 16.0
		var p0 := Vector3(cos(a0) * 5.8, gal_y + 1.25, 1.0 + sin(a0) * 5.8)
		var p1 := Vector3(cos(a1) * 5.8, gal_y + 1.25, 1.0 + sin(a1) * 5.8)
		_add_beam(st, p0, p0 + Vector3(0.0, 1.9, 0.0), 0.16, iron_dk)
		_add_beam(st, p0 + Vector3(0.0, 1.9, 0.0), p1 + Vector3(0.0, 1.9, 0.0), 0.16, iron_dk)
		_add_beam(st, p0 + Vector3(0.0, 1.0, 0.0), p1 + Vector3(0.0, 1.0, 0.0), 0.11, iron_dk)

	# Lantern Room Watch Base, 8-Mullion Iron & Brass Cage, Smooth Ribbed Red Cupola Dome, Vent Ball & Lightning Finial
	_add_cyl(st_smooth, _xf(Vector3(0.0, gal_y + 2.1, 1.0)), 3.95, 3.95, 1.8, 24, iron_dk, true, true)
	for mi in range(8):
		var ma := float(mi) * TAU / 8.0
		_add_beam(st, Vector3(cos(ma) * 3.75, gal_y + 2.9, 1.0 + sin(ma) * 3.75), Vector3(cos(ma) * 3.75, gal_y + 8.6, 1.0 + sin(ma) * 3.75), 0.18, iron_dk)
	_add_cyl(st_smooth, _xf(Vector3(0.0, gal_y + 5.7, 1.0)), 2.95, 2.95, 0.35, 20, brass, true, true)
	_add_cyl(st_smooth, _xf(Vector3(0.0, gal_y + 7.2, 1.0)), 2.75, 2.75, 0.30, 20, brass, true, true)
	_add_cyl(st_smooth, _xf(Vector3(0.0, gal_y + 8.6, 1.0)), 4.15, 4.15, 0.65, 28, iron_dk, true, true)
	_add_dome(st_smooth, _xf(Vector3(0.0, gal_y + 8.85, 1.0)), 4.05, 4.3, 10, 28, stripe_r)
	_add_cyl(st_smooth, _xf(Vector3(0.0, gal_y + 13.4, 1.0)), 0.85, 0.85, 1.2, 16, brass, true, true)
	_add_cyl(st, _xf(Vector3(0.0, gal_y + 15.8, 1.0)), 0.24, 0.09, 4.2, 8, iron_dk, true, true)
	_add_beam(st, Vector3(-1.4, gal_y + 16.4, 1.0), Vector3(1.4, gal_y + 16.4, 1.0), 0.12, brass)

	# 3. Detailed Whitewashed Keeper's Cottage with Crisp Gable Roof, Eave Trim, Stone Chimney & Clean Porch Clearance!
	var cx := 15.0
	var cz := -8.5
	_add_box(st, _xf(Vector3(cx, plat_y + 4.1, cz)), Vector3(13.8, 6.8, 9.6), stripe_w, stone_lt)
	# Crisp white eave fascia trim + sharp pitched red gable roof (top_sz.y = 0.22!)
	_add_box(st, _xf(Vector3(cx, plat_y + 7.55, cz)), Vector3(14.8, 0.35, 10.6), stripe_w)
	_add_frustum(st, _xf(Vector3(cx, plat_y + 7.7, cz)), Vector2(15.6, 11.4), Vector2(14.6, 0.22), 4.6, roof_red, roof_red.darkened(0.14))
	# Tall stone & brick chimney rising cleanly through the gable roof
	_add_box(st, _xf(Vector3(cx + 4.4, plat_y + 9.8, cz - 2.0)), Vector3(1.8, 7.6, 1.8), stone_dk, brick_red)
	_add_box(st, _xf(Vector3(cx + 4.4, plat_y + 13.7, cz - 2.0)), Vector3(2.1, 0.45, 2.1), stone_lt)
	# Front covered timber porch cleanly below upper eave, framing the lower door & windows without clipping!
	_add_box(st, _xf(Vector3(cx, plat_y + 0.9, cz + 6.4)), Vector3(13.2, 0.6, 3.4), timber)
	_add_box(st, _xf(Vector3(cx, plat_y + 5.65, cz + 6.4), Vector3(13.0, 0.0, 0.0)), Vector3(13.8, 0.40, 3.8), roof_red)
	for px_o in [-5.8, -2.0, 2.0, 5.8]:
		_add_beam(st, Vector3(cx + float(px_o), plat_y + 1.1, cz + 7.8), Vector3(cx + float(px_o), plat_y + 5.2, cz + 7.8), 0.22, stripe_w)
	for wx_o in [-4.0, 4.0]:
		_add_box(st, _xf(Vector3(cx + float(wx_o), plat_y + 3.4, cz + 4.9)), Vector3(2.3, 2.1, 0.35), stone_lt)
		_add_box(st, _xf(Vector3(cx + float(wx_o), plat_y + 3.4, cz + 5.02)), Vector3(1.8, 1.6, 0.28), glass_dk)
	_add_box(st, _xf(Vector3(cx, plat_y + 2.7, cz + 4.95)), Vector3(1.7, 3.3, 0.35), brick_red)
	_add_box(st, _xf(Vector3(cx - 6.95, plat_y + 3.8, cz)), Vector3(0.35, 2.2, 2.2), stone_lt)
	_add_box(st, _xf(Vector3(cx - 7.05, plat_y + 3.8, cz)), Vector3(0.28, 1.7, 1.7), glass_dk)

	# 4. Oil-House / Coastal Storage Shed + Cargo Crates & Fuel Drums on West Terrace (-X, -Z)
	var sx := -11.0
	var sz := -10.0
	_add_box(st, _xf(Vector3(sx, plat_y + 2.7, sz)), Vector3(7.4, 4.2, 6.2), stone_lt, stone_dk)
	_add_frustum(st, _xf(Vector3(sx, plat_y + 4.8, sz)), Vector2(8.4, 7.2), Vector2(7.8, 0.25), 2.5, roof_red, roof_red.darkened(0.12))
	_add_box(st, _xf(Vector3(sx + 3.75, plat_y + 2.1, sz)), Vector3(0.3, 2.6, 1.6), timber)
	_add_box(st, _xf(Vector3(sx + 5.0, plat_y + 1.35, sz + 2.0), Vector3(0.0, 18.0, 0.0)), Vector3(1.7, 1.5, 1.7), crate_tan)
	_add_box(st, _xf(Vector3(sx + 5.2, plat_y + 2.65, sz + 1.8), Vector3(0.0, -12.0, 0.0)), Vector3(1.2, 1.1, 1.2), crate_tan.darkened(0.1))
	_add_cyl(st, _xf(Vector3(sx + 3.2, plat_y + 1.25, sz + 3.8)), 0.55, 0.55, 1.35, 10, stripe_r, true, true)
	_add_cyl(st, _xf(Vector3(sx + 4.4, plat_y + 1.25, sz + 4.1)), 0.55, 0.55, 1.35, 10, stripe_r.darkened(0.15), true, true)

	# Tightly Grounded Circular Stone Parapet & White Timber Safety Fence hugging r = 12.1m directly ON the stone apron rim!
	var fence_segs := 14
	for fi in range(fence_segs):
		var a0 := lerpf(-0.12 * PI, 1.12 * PI, float(fi) / float(fence_segs))
		var a1 := lerpf(-0.12 * PI, 1.12 * PI, float(fi + 1) / float(fence_segs))
		var fp0 := Vector3(cos(a0) * 12.1, plat_y + 1.35, 1.0 + sin(a0) * 12.1)
		var fp1 := Vector3(cos(a1) * 12.1, plat_y + 1.35, 1.0 + sin(a1) * 12.1)
		_add_beam(st, fp0, fp1, 0.52, stone_dk)
		_add_beam(st, fp0 + Vector3(0.0, 0.85, 0.0), fp1 + Vector3(0.0, 0.85, 0.0), 0.14, stripe_w)
		_add_beam(st, fp0, fp0 + Vector3(0.0, 1.05, 0.0), 0.16, stripe_w)
		if fi == fence_segs - 1:
			_add_beam(st, fp1, fp1 + Vector3(0.0, 1.05, 0.0), 0.16, stripe_w)

	var masonry_mat := _make_coastal_masonry_mat()
	st_smooth.index()
	st_smooth.generate_normals()
	var lh_smooth_mi := MeshInstance3D.new()
	lh_smooth_mi.name = "CoastalLighthouseTowerSmooth"
	lh_smooth_mi.mesh = st_smooth.commit()
	lh_smooth_mi.material_override = masonry_mat
	root.add_child(lh_smooth_mi)

	st.generate_normals()
	var lh_mi := MeshInstance3D.new()
	lh_mi.name = "CoastalLighthouseMesh"
	lh_mi.mesh = st.commit()
	lh_mi.material_override = masonry_mat
	root.add_child(lh_mi)

	# 5. Glowing Incandescent Fresnel Lantern Core + High-Legibility Dual-Cone Rotating Volumetric Beacon Beams!
	var lantern_y := gal_y + 5.75
	var core_mi := MeshInstance3D.new()
	var core_cyl := CylinderMesh.new()
	core_cyl.top_radius = 2.65
	core_cyl.bottom_radius = 2.65
	core_cyl.height = 5.4
	core_cyl.radial_segments = 24
	core_mi.mesh = core_cyl
	core_mi.position = Vector3(0.0, lantern_y, 1.0)
	core_mi.material_override = _emissive_mat(Color(1.0, 0.94, 0.72), 6.0)
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core_mi)

	var rotor := Node3D.new()
	rotor.name = "LighthouseBeaconRotor"
	rotor.position = Vector3(0.0, lantern_y, 1.0)
	var rot_script := GDScript.new()
	rot_script.source_code = "extends Node3D\nfunc _process(delta: float) -> void:\n\trotation.y += delta * 0.55\n"
	rot_script.reload()
	rotor.set_script(rot_script)
	root.add_child(rotor)

	var beam_sh := Shader.new()
	beam_sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 beam_color : source_color = vec4(1.0, 0.94, 0.68, 0.54);
varying float v_along;
void vertex() {
	v_along = clamp((48.0 - VERTEX.y) / 96.0, 0.0, 1.0);
}
void fragment() {
	float fade = pow(v_along, 1.32) * smoothstep(0.0, 0.14, v_along);
	float fresnel = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.20);
	float a = clamp(fade * fresnel * beam_color.a, 0.0, 0.64);
	ALBEDO = beam_color.rgb * (1.75 + v_along * 1.55);
	ALPHA = a;
}
"""
	var beam_mat_outer := ShaderMaterial.new()
	beam_mat_outer.shader = beam_sh
	beam_mat_outer.set_shader_parameter("beam_color", Color(1.0, 0.94, 0.66, 0.44))
	var beam_mat_inner := ShaderMaterial.new()
	beam_mat_inner.shader = beam_sh
	beam_mat_inner.set_shader_parameter("beam_color", Color(1.0, 0.97, 0.80, 0.62))

	var beam_outer_mesh := CylinderMesh.new()
	beam_outer_mesh.top_radius = 14.0
	beam_outer_mesh.bottom_radius = 1.6
	beam_outer_mesh.height = 96.0
	beam_outer_mesh.radial_segments = 24
	beam_outer_mesh.cap_top = false
	beam_outer_mesh.cap_bottom = false

	var beam_inner_mesh := CylinderMesh.new()
	beam_inner_mesh.top_radius = 6.2
	beam_inner_mesh.bottom_radius = 1.1
	beam_inner_mesh.height = 96.0
	beam_inner_mesh.radial_segments = 20
	beam_inner_mesh.cap_top = false
	beam_inner_mesh.cap_bottom = false

	for dir_s in [-1.0, 1.0]:
		var d: float = float(dir_s)
		for b_pair in [
			{"m": beam_outer_mesh, "mat": beam_mat_outer},
			{"m": beam_inner_mesh, "mat": beam_mat_inner},
		]:
			var bm := MeshInstance3D.new()
			bm.mesh = b_pair.m
			bm.material_override = b_pair.mat
			bm.position = Vector3(0.0, 0.0, d * 49.5)
			bm.rotation.x = d * PI * 0.5
			bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rotor.add_child(bm)

	# 6. Windswept Coastal Palms & Shrubs seated firmly on solid inland rocky shelves (ZERO cottage clipping or rim perching!)
	_add_scenic_trees(root, [
		{"arch": "tropical_palm", "pos": Vector3(-19.5, plat_y - 3.2, -20.5), "rot_y": 35.0, "tilt_z": 9.0, "scale": 1.08},
		{"arch": "broadleaf_oak", "pos": Vector3(-22.5, plat_y - 4.2, -27.5), "rot_y": 140.0, "scale": 0.94},
		{"arch": "tropical_palm", "pos": Vector3(25.5,  plat_y - 3.0, -20.0), "rot_y": 215.0, "tilt_z": -8.0, "scale": 1.10},
		{"arch": "broadleaf_oak", "pos": Vector3(28.0,  plat_y - 4.4, -26.5), "rot_y": 65.0, "scale": 0.90},
		{"arch": "tropical_palm", "pos": Vector3(4.0,   plat_y - 5.5, -34.0), "rot_y": 300.0, "tilt_z": 7.0, "scale": 1.06},
	])

	# 7. Vivid Turquoise Reef Shoal + Animated Whitewater Surf Break pushed seaward strictly around submerged sea stacks (ZERO beach sand clipping!)
	var surf_quad := QuadMesh.new()
	surf_quad.size = Vector2(1.0, 1.0)
	var reef_shoal := MeshInstance3D.new()
	reef_shoal.mesh = surf_quad
	reef_shoal.position = Vector3(0.0, 0.24, 42.0)
	reef_shoal.rotation.x = -PI * 0.5
	reef_shoal.scale = Vector3(128.0, 96.0, 1.0)
	reef_shoal.material_override = _make_reef_shoal_mat(Color(0.08, 0.70, 0.80), 0.54)
	reef_shoal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(reef_shoal)

	var surf_foam := MeshInstance3D.new()
	surf_foam.mesh = surf_quad
	surf_foam.position = Vector3(0.0, 0.44, 38.0)
	surf_foam.rotation.x = -PI * 0.5
	surf_foam.scale = Vector3(84.0, 62.0, 1.0)
	surf_foam.material_override = _make_soft_foam_mat(Color(0.96, 0.995, 1.0), 0.86)
	surf_foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(surf_foam)

	# Complete silhouette-matched colliders (headland + inland ridge + sea stacks + 3-tier full-height tower to y=84m + cottage + oil-house!)
	_add_box_col(root, Vector3(0.0, 9.0, 0.0), Vector3(60.0, 18.0, 58.0))
	_add_box_col(root, Vector3(2.0, 6.5, -34.0), Vector3(54.0, 15.0, 26.0))
	_add_box_col(root, Vector3(-24.0, 4.0, 30.0), Vector3(16.0, 12.0, 12.0))
	_add_box_col(root, Vector3(19.0, 3.0, 34.0), Vector3(13.0, 10.0, 16.0))
	_add_box_col(root, Vector3(0.0, 31.5, 1.0), Vector3(13.0, 27.0, 13.0))  # Lower tower shaft (y=18..45)
	_add_box_col(root, Vector3(0.0, 55.5, 1.0), Vector3(10.0, 21.0, 10.0))  # Upper tower shaft (y=45..66)
	_add_box_col(root, Vector3(0.0, 74.5, 1.0), Vector3(12.0, 19.0, 12.0))  # Gallery, lantern, cupola & finial (y=65..84)
	_add_box_col(root, Vector3(cx, plat_y + 6.0, cz), Vector3(15.5, 13.0, 12.0))
	_add_box_col(root, Vector3(sx, plat_y + 3.6, sz), Vector3(8.5, 7.5, 7.5))
	return root

# ==============================================================================
# #26 SHELTERED BAY HARBOR PIER, CRANES & OVERWATER DOCKS (ARCHIPELAGO FLAVOR #6 — AAA R2)
# ==============================================================================
static func build_harbor_pier_complex(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "HarborPierComplex"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	# 1. Split Rock-Armored Riprap Breakwater: Landward Dry Basalt (ZERO dry-sand foam!) vs. Seaward Waterline Armoring!
	var st_rock_dry := SurfaceTool.new()
	st_rock_dry.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rc in [
		# Tight interlocking jagged riprap armoring hugging West & East landward seawall corners
		{"p": Vector3(-69.0, -7.0, -28.0), "rx": 10.0, "rz": 12.0, "h": 12.0, "s": 1.3},
		{"p": Vector3(-72.0, -7.0, -14.0), "rx": 9.5,  "rz": 11.0, "h": 11.4, "s": 2.9},
		{"p": Vector3(-68.0, -7.0, -4.0),  "rx": 8.5,  "rz": 9.5,  "h": 10.8, "s": 4.7},
		{"p": Vector3(69.0,  -7.0, -28.0), "rx": 10.0, "rz": 12.0, "h": 11.8, "s": 6.4},
		{"p": Vector3(72.0,  -7.0, -14.0), "rx": 9.5,  "rz": 11.0, "h": 11.2, "s": 8.2},
		{"p": Vector3(68.0,  -7.0, -4.0),  "rx": 8.5,  "rz": 9.5,  "h": 10.6, "s": 9.9},
	]:
		_add_sculpted_basalt(st_rock_dry, rc.p, float(rc.rx), float(rc.rz), float(rc.h), float(rc.s), 12, 8, 0.12)
	st_rock_dry.generate_normals()
	var riprap_dry_mi := MeshInstance3D.new()
	riprap_dry_mi.name = "HarborRiprapDry"
	riprap_dry_mi.mesh = st_rock_dry.commit()
	riprap_dry_mi.material_override = _make_volcanic_rock_mat(0.35, -1.8, -9999.0)
	root.add_child(riprap_dry_mi)

	var st_rock_wet := SurfaceTool.new()
	st_rock_wet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rc in [
		# Seaward waterline riprap jetty toes seated in bay water (subtle wet_level = -0.45, zero frosted cupcake tops!)
		{"p": Vector3(-69.0, -8.0,  6.0), "rx": 9.0, "rz": 10.0, "h": 11.5, "s": 11.5},
		{"p": Vector3(-75.0, -8.0, 15.0), "rx": 8.0, "rz": 9.5,  "h": 10.4, "s": 13.8},
		{"p": Vector3(69.0,  -8.0,  6.0), "rx": 9.0, "rz": 10.0, "h": 11.2, "s": 15.6},
		{"p": Vector3(74.0,  -8.0, 14.0), "rx": 7.8, "rz": 9.0,  "h": 10.1, "s": 17.4},
	]:
		_add_sculpted_basalt(st_rock_wet, rc.p, float(rc.rx), float(rc.rz), float(rc.h), float(rc.s), 12, 8, 0.10)
	st_rock_wet.generate_normals()
	var riprap_wet_mi := MeshInstance3D.new()
	riprap_wet_mi.name = "HarborRiprapWet"
	riprap_wet_mi.mesh = st_rock_wet.commit()
	riprap_wet_mi.material_override = _make_volcanic_rock_mat(0.18, -0.45, -9999.0)
	root.add_child(riprap_wet_mi)

	# 3 Clean Material Passes:
	# - st_arch: matte coastal concrete, weathered timber pier decking, warehouse walls, vessel hulls/superstructures
	# - st_steel: weathered industrial steel (gantry cranes, steel rails, ISO corrugated containers, fuel tanks, mooring hardware)
	# - st_glass: glossy dark reflective maritime glass (warehouse office windows, crane operator cabs, vessel bridge windows)
	var st_arch := SurfaceTool.new()
	st_arch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Realistic desaturated maritime industrial palette (NO neon primary toy blocks!)
	var conc := Color(0.55, 0.56, 0.54)
	var conc_dk := Color(0.36, 0.37, 0.38)
	var gravel := Color(0.46, 0.44, 0.39)
	var steel_dk := Color(0.20, 0.22, 0.24)
	var steel_mid := Color(0.34, 0.37, 0.40)
	var rubber_blk := Color(0.10, 0.11, 0.12)
	var glass_dk := Color(0.08, 0.18, 0.28)
	var timber := Color(0.44, 0.35, 0.25)
	var piling := Color(0.22, 0.19, 0.16)
	var crane_ochre := Color(0.76, 0.56, 0.18)   # Weathered maritime safety ochre
	var crane_rust := Color(0.58, 0.22, 0.16)    # Oxidized port gantry rust-red
	var shed_wall := Color(0.50, 0.53, 0.55)
	var shed_roof := Color(0.29, 0.34, 0.39)
	var tank_w := Color(0.78, 0.79, 0.77)
	var boat_w := Color(0.86, 0.87, 0.85)
	var boat_navy := Color(0.30, 0.35, 0.40)
	var boat_tug := Color(0.18, 0.25, 0.34)
	var boat_teal := Color(0.18, 0.38, 0.40)
	var hull_red := Color(0.46, 0.16, 0.13)
	var boot_blk := Color(0.11, 0.12, 0.13)
	var rope_tan := Color(0.62, 0.55, 0.40)
	var crate_tan := Color(0.52, 0.40, 0.26)
	var cont_cols := [
		Color(0.56, 0.22, 0.18), # Oxidized cargo red
		Color(0.20, 0.34, 0.48), # Weathered slate navy
		Color(0.68, 0.52, 0.20), # Faded ochre gold
		Color(0.22, 0.40, 0.34), # Sun-bleached maritime green
		Color(0.44, 0.46, 0.46), # Weathered steel grey
	]

	# 2. Heavy Concrete Seawall Quay Apron + Rear Retaining Curb + Sloped Gravel Logistics Ramp into Hillside!
	_add_box(st_arch, _xf(Vector3(0.0, -5.0, -24.0)), Vector3(132.0, 17.5, 48.0), conc_dk, conc)
	_add_box(st_arch, _xf(Vector3(0.0, 3.85, -0.35)), Vector3(132.4, 0.65, 1.1), conc) # Seaward coping curb
	_add_box(st_arch, _xf(Vector3(0.0, 4.05, -47.6)), Vector3(132.4, 0.85, 1.0), conc_dk) # Rear concrete retaining curb
	# Sloped gravel logistics access apron blending the quay back edge organically into the sandy/green shore
	_add_frustum(st_arch, _xf(Vector3(6.0, 0.4, -55.5)), Vector2(118.0, 18.0), Vector2(106.0, 8.0), 3.4, gravel, gravel.darkened(0.08))
	for fx in range(-58, 60, 12):
		_add_box(st_arch, _xf(Vector3(float(fx), 2.1, 0.35)), Vector3(1.6, 2.2, 0.65), rubber_blk)

	# 3. Two Long Overwater Finger Piers (+Z) with Cross-Braced Pilings, Steel Crane Rails, Rubber Fenders & Bollards!
	var pier_xs := [-34.0, 26.0]
	for px_v in pier_xs:
		var px: float = float(px_v)
		_add_box(st_arch, _xf(Vector3(px, 2.8, 50.0)), Vector3(18.6, 1.7, 102.0), conc_dk, timber)
		_add_box(st_arch, _xf(Vector3(px - 9.0, 3.8, 50.0)), Vector3(0.8, 0.55, 102.0), conc)
		_add_box(st_arch, _xf(Vector3(px + 9.0, 3.8, 50.0)), Vector3(0.8, 0.55, 102.0), conc)
		# Twin steel gantry crane rails (weathered steel pass!)
		_add_box(st_steel, _xf(Vector3(px - 6.6, 3.8, 50.0)), Vector3(0.45, 0.35, 98.0), steel_dk)
		_add_box(st_steel, _xf(Vector3(px + 6.6, 3.8, 50.0)), Vector3(0.45, 0.35, 98.0), steel_dk)
		for pz in range(8, 100, 14):
			var pzf: float = float(pz)
			for sx in [-7.6, 0.0, 7.6]:
				_add_cyl(st_arch, _xf(Vector3(px + float(sx), -4.8, pzf)), 0.80, 0.80, 15.2, 8, piling, true)
			_add_beam(st_arch, Vector3(px - 7.6, 1.8, pzf), Vector3(px, -2.6, pzf), 0.24, piling)
			_add_beam(st_arch, Vector3(px + 7.6, 1.8, pzf), Vector3(px, -2.6, pzf), 0.24, piling)
			_add_box(st_arch, _xf(Vector3(px - 9.55, 2.5, pzf)), Vector3(0.55, 1.8, 1.8), rubber_blk)
			_add_box(st_arch, _xf(Vector3(px + 9.55, 2.5, pzf)), Vector3(0.55, 1.8, 1.8), rubber_blk)
		for bz in range(12, 98, 18):
			for bsx in [-8.2, 8.2]:
				var bx: float = px + float(bsx)
				_add_cyl(st_steel, _xf(Vector3(bx, 4.4, float(bz))), 0.52, 0.45, 1.15, 8, crane_ochre, true, true)
				_add_cyl(st_steel, _xf(Vector3(bx, 5.0, float(bz))), 0.68, 0.68, 0.22, 8, crane_ochre, true, true)
		_add_box(st_arch, _xf(Vector3(px + 3.2, 4.75, 10.5), Vector3(0.0, 14.0, 0.0)), Vector3(2.4, 2.1, 2.6), crate_tan)
		_add_box(st_arch, _xf(Vector3(px + 5.8, 4.5, 11.8), Vector3(0.0, -8.0, 0.0)), Vector3(1.8, 1.6, 1.8), crate_tan.darkened(0.12))

	# 4. Detailed Harbor Logistics Warehouse + Non-Clipping Z-Oriented Fuel Storage Tank Yard with Bund Wall & Piping!
	var wh_x := -34.0
	var wh_z := -30.0
	_add_box(st_arch, _xf(Vector3(wh_x, 10.2, wh_z)), Vector3(44.0, 13.0, 24.0), shed_wall, shed_roof)
	_add_frustum(st_arch, _xf(Vector3(wh_x, 16.7, wh_z)), Vector2(46.0, 26.0), Vector2(44.2, 2.2), 4.6, shed_roof, shed_roof.lightened(0.08))
	_add_box(st_steel, _xf(Vector3(wh_x, 10.6, wh_z + 13.8), Vector3(12.0, 0.0, 0.0)), Vector3(42.0, 0.45, 4.4), crane_rust)
	for ax in [-18.0, -6.0, 6.0, 18.0]:
		_add_beam(st_steel, Vector3(wh_x + float(ax), 13.2, wh_z + 12.0), Vector3(wh_x + float(ax), 10.2, wh_z + 15.6), 0.16, steel_dk)
	for dx in [-13.0, 0.0, 13.0]:
		_add_box(st_steel, _xf(Vector3(wh_x + float(dx), 6.9, wh_z + 12.1)), Vector3(6.8, 6.2, 0.45), steel_dk)
		_add_box(st_steel, _xf(Vector3(wh_x + float(dx), 6.9, wh_z + 12.2)), Vector3(6.0, 5.6, 0.35), rubber_blk)
		_add_box(st_steel, _xf(Vector3(wh_x + float(dx) - 3.5, 6.8, wh_z + 12.15)), Vector3(0.38, 6.0, 0.5), crane_ochre)
		_add_box(st_steel, _xf(Vector3(wh_x + float(dx) + 3.5, 6.8, wh_z + 12.15)), Vector3(0.38, 6.0, 0.5), crane_ochre)
	for wx in [-16.0, -9.5, -3.0, 3.0, 9.5, 16.0]:
		_add_box(st_glass, _xf(Vector3(wh_x + float(wx), 13.8, wh_z + 12.1)), Vector3(3.4, 2.0, 0.35), glass_dk)
	for vx in [-14.0, 0.0, 14.0]:
		_add_cyl(st_steel, _xf(Vector3(wh_x + float(vx), 21.8, wh_z)), 1.15, 1.35, 1.8, 10, steel_dk, true, true)
	# Twin horizontal coastal diesel fuel tanks oriented ALONG Z at x = -61.5 & -58.2? No: warehouse west wall is x = -56.0!
	# Place concrete containment bund at x = -61.2 (spanning -65.2..-57.2 -> 1.2m clear of warehouse wall!), tanks oriented along Z!
	_add_box(st_arch, _xf(Vector3(-61.2, 4.4, -30.0)), Vector3(7.6, 1.4, 17.5), conc_dk, conc)
	for tx in [-63.1, -59.3]:
		var txf: float = float(tx)
		_add_box(st_arch, _xf(Vector3(txf, 5.4, -34.5)), Vector3(2.4, 1.6, 1.2), conc_dk)
		_add_box(st_arch, _xf(Vector3(txf, 5.4, -25.5)), Vector3(2.4, 1.6, 1.2), conc_dk)
		_add_cyl(st_steel, _xf(Vector3(txf, 7.6, -30.0), Vector3(90.0, 0.0, 0.0)), 1.55, 1.55, 13.5, 14, tank_w, true, true)
		# Overhead steel fuel manifold pipe connecting cleanly into warehouse west wall (x = -56.0)
		_add_beam(st_steel, Vector3(txf, 9.2, -26.0), Vector3(txf, 10.6, -26.0), 0.18, steel_dk)
	_add_beam(st_steel, Vector3(-63.1, 10.6, -26.0), Vector3(-56.0, 10.6, -26.0), 0.20, steel_dk)

	# 5. Authentic ISO 40ft Shipping Container Stacks (3.0m W x 2.9m H x 12.2m L — matching Crane #0 hoisted container!)
	var cont_groups := [
		# Row 1 (front yard, z = -19.0): 3-wide blocks of real 40ft containers
		{"x":  2.0, "z": -19.0, "h": 3},
		{"x":  5.3, "z": -19.0, "h": 2},
		{"x":  8.6, "z": -19.0, "h": 3},
		{"x": 15.5, "z": -19.0, "h": 2},
		{"x": 18.8, "z": -19.0, "h": 3},
		{"x": 22.1, "z": -19.0, "h": 2},
		{"x": 36.0, "z": -20.0, "h": 2},
		{"x": 39.3, "z": -20.0, "h": 1},
		# Row 2 (rear yard, z = -34.0)
		{"x":  2.0, "z": -34.0, "h": 2},
		{"x":  5.3, "z": -34.0, "h": 3},
		{"x": 15.5, "z": -34.0, "h": 3},
		{"x": 18.8, "z": -34.0, "h": 2},
		{"x": 36.0, "z": -34.0, "h": 2},
		{"x": 39.3, "z": -34.0, "h": 2},
	]
	for si in range(cont_groups.size()):
		var sk: Dictionary = cont_groups[si]
		var sx: float = float(sk.x)
		var sz: float = float(sk.z)
		var sh: int = int(sk.h)
		for lvl in range(sh):
			var c_col: Color = cont_cols[(si * 3 + lvl * 2) % cont_cols.size()]
			var cy := 5.25 + float(lvl) * 3.05
			_add_box(st_steel, _xf(Vector3(sx, cy, sz)), Vector3(3.0, 2.9, 12.2), c_col, c_col.lightened(0.05))
			# Top & bottom structural corner-casting rails + recessed end-door frame
			_add_box(st_steel, _xf(Vector3(sx, cy + 1.40, sz)), Vector3(3.08, 0.18, 12.3), steel_dk)
			_add_box(st_steel, _xf(Vector3(sx, cy - 1.40, sz)), Vector3(3.08, 0.18, 12.3), steel_dk)
			_add_box(st_steel, _xf(Vector3(sx, cy, sz + 6.12)), Vector3(2.6, 2.5, 0.12), c_col.darkened(0.18))

	# 6. Two Detailed Rail-Mounted A-Frame Lattice Port Gantry Cranes (Cross-Braced Boom Trusses, Counterweight, Trolley & Spreader!)
	var beacon_positions: Array = []
	for ci in range(2):
		var cx: float = float(pier_xs[ci])
		var cz: float = 28.0 + float(ci) * 34.0
		var side_reach: float = 1.0 if ci == 0 else -1.0
		# Wheeled steel rail bogies seated directly on the twin pier rails
		for lx_s in [-6.6, 6.6]:
			var bx := cx + float(lx_s)
			_add_box(st_steel, _xf(Vector3(bx, 4.7, cz)), Vector3(1.5, 1.6, 15.0), steel_dk, crane_ochre)
			for wz in [-6.2, -4.6, 4.6, 6.2]:
				_add_cyl(st_steel, _xf(Vector3(bx, 4.15, cz + float(wz)), Vector3(0.0, 0.0, 90.0)), 0.55, 0.55, 0.9, 10, rubber_blk, true, true)
		# Tapered Portal Legs + Side X-Bracing + High Portal Cross-Tie Beams
		var top_y := 24.5
		for lx_s in [-6.6, 6.6]:
			var bx := cx + float(lx_s)
			var tx := cx + float(lx_s) * 0.72
			for lz_s in [-5.8, 5.8]:
				_add_beam(st_steel, Vector3(bx, 5.4, cz + float(lz_s)), Vector3(tx, top_y, cz + float(lz_s) * 0.76), 0.65, crane_ochre)
			_add_beam(st_steel, Vector3(bx, 6.2, cz - 5.6), Vector3(tx, top_y - 1.0, cz + 4.3), 0.24, crane_ochre)
			_add_beam(st_steel, Vector3(bx, 6.2, cz + 5.6), Vector3(tx, top_y - 1.0, cz - 4.3), 0.24, crane_ochre)
		_add_beam(st_steel, Vector3(cx - 5.6, 13.5, cz - 5.1), Vector3(cx + 5.6, 13.5, cz - 5.1), 0.42, crane_rust)
		_add_beam(st_steel, Vector3(cx - 5.6, 13.5, cz + 5.1), Vector3(cx + 5.6, 13.5, cz + 5.1), 0.42, crane_rust)
		# Sleek Industrial Machinery House + A-Frame Apex Tower
		_add_box(st_steel, _xf(Vector3(cx, 25.8, cz)), Vector3(10.6, 2.8, 9.6), steel_mid, crane_ochre)
		var apex_l := Vector3(cx, 39.2, cz - 3.6)
		var apex_r := Vector3(cx, 39.2, cz + 3.6)
		_add_beam(st_steel, Vector3(cx - 4.4, 26.2, cz - 4.2), apex_l, 0.54, crane_rust)
		_add_beam(st_steel, Vector3(cx + 4.4, 26.2, cz - 4.2), apex_l, 0.54, crane_rust)
		_add_beam(st_steel, Vector3(cx - 4.4, 26.2, cz + 4.2), apex_r, 0.54, crane_rust)
		_add_beam(st_steel, Vector3(cx + 4.4, 26.2, cz + 4.2), apex_r, 0.54, crane_rust)
		_add_beam(st_steel, apex_l, apex_r, 0.58, crane_ochre)
		beacon_positions.append(Vector3(cx, 40.0, cz))
		# Twin-Girder Cross-Braced Outreach Boom + Dark Steel Backreach Counterweight Block + Tie-Back Forestays!
		var tip_out_x := cx + side_reach * 27.0
		var tip_back_x := cx - side_reach * 14.0
		for bz_o in [-2.5, 2.5]:
			var bzf: float = float(bz_o)
			_add_beam(st_steel, Vector3(tip_back_x, 26.8, cz + bzf), Vector3(tip_out_x, 28.4, cz + bzf), 0.68, crane_ochre)
			_add_beam(st_steel, Vector3(cx, 39.2, cz + bzf * 1.25), Vector3(tip_out_x - side_reach * 2.0, 28.4, cz + bzf), 0.22, steel_dk)
			_add_beam(st_steel, Vector3(cx, 39.2, cz + bzf * 1.25), Vector3(tip_back_x + side_reach * 1.0, 26.8, cz + bzf), 0.22, steel_dk)
		# Transverse ladder/X-truss bracing along the entire 41m twin-girder boom!
		for bi in range(8):
			var bf0 := float(bi) / 8.0
			var bf1 := float(bi + 1) / 8.0
			var bx0 := lerpf(tip_back_x, tip_out_x, bf0)
			var bx1 := lerpf(tip_back_x, tip_out_x, bf1)
			var by0 := lerpf(26.8, 28.4, bf0)
			var by1 := lerpf(26.8, 28.4, bf1)
			_add_beam(st_steel, Vector3(bx0, by0, cz - 2.5), Vector3(bx0, by0, cz + 2.5), 0.24, crane_rust)
			_add_beam(st_steel, Vector3(bx0, by0, cz - 2.5), Vector3(bx1, by1, cz + 2.5), 0.18, steel_dk)
		# Heavy dark steel backreach counterweight housing
		_add_box(st_steel, _xf(Vector3(tip_back_x + side_reach * 1.6, 26.8, cz)), Vector3(3.6, 2.4, 5.8), steel_dk, crane_rust)
		# Rolling Trolley + Underslung Glass Operator Cab + Hoist Cables + Hanging Spreader Beam!
		var trol_x := cx + side_reach * 13.5
		_add_box(st_steel, _xf(Vector3(trol_x, 26.4, cz)), Vector3(4.0, 1.3, 5.4), steel_dk, crane_rust)
		_add_box(st_steel, _xf(Vector3(trol_x + side_reach * 1.4, 24.4, cz)), Vector3(2.8, 2.4, 3.0), boat_w, steel_dk)
		_add_box(st_glass, _xf(Vector3(trol_x + side_reach * 2.85, 24.1, cz), Vector3(0.0, 0.0, side_reach * 14.0)), Vector3(0.32, 1.6, 2.5), glass_dk)
		var sp_y := 13.5 if ci == 0 else 17.5
		for hx in [-1.4, 1.4]:
			for hz in [-2.2, 2.2]:
				_add_beam(st_steel, Vector3(trol_x + float(hx), 25.8, cz + float(hz)), Vector3(trol_x + float(hx), sp_y, cz + float(hz)), 0.10, steel_dk)
		_add_box(st_steel, _xf(Vector3(trol_x, sp_y, cz)), Vector3(3.2, 0.85, 12.2), crane_ochre)
		# Crane #0 actively hoisting an ISO 40ft cargo container (3.0 x 2.9 x 12.2m — exact match to yard stacks!)
		if ci == 0:
			_add_box(st_steel, _xf(Vector3(trol_x, sp_y - 1.9, cz)), Vector3(3.0, 2.9, 12.2), cont_cols[0], cont_cols[0].lightened(0.05))

	# 7. Three Distinct Lofted-Hull Moored Vessels snugged tight against rubber pier fenders WITH taut mooring lines!
	var add_lofted_hull := func(xf: Transform3D, secs: Array, hull_col: Color, deck_col: Color) -> void:
		for i in range(secs.size() - 1):
			var a: Dictionary = secs[i]; var b: Dictionary = secs[i + 1]
			var wa: float = float(a.w) * 0.5; var wb: float = float(b.w) * 0.5
			var ya: float = float(a.h); var yb_c: float = float(b.h)
			var za: float = float(a.z); var zb: float = float(b.z)
			_add_quad(st_arch, xf * Vector3(-wa, ya, za), xf * Vector3(wa, ya, za), xf * Vector3(wb, yb_c, zb), xf * Vector3(-wb, yb_c, zb), deck_col)
			_add_quad(st_arch, xf * Vector3(-wa * 0.88, 0.5, za), xf * Vector3(-wa, ya, za), xf * Vector3(-wb, yb_c, zb), xf * Vector3(-wb * 0.88, 0.5, zb), hull_col)
			_add_quad(st_arch, xf * Vector3(wa, ya, za), xf * Vector3(wa * 0.88, 0.5, za), xf * Vector3(wb * 0.88, 0.5, zb), xf * Vector3(wb, yb_c, zb), hull_col.darkened(0.06))
			# Charcoal waterline boot-top + red antifouling lower hull
			_add_quad(st_arch, xf * Vector3(-wa * 0.84, -0.3, za), xf * Vector3(-wa * 0.88, 0.5, za), xf * Vector3(-wb * 0.88, 0.5, zb), xf * Vector3(-wb * 0.84, -0.3, zb), boot_blk)
			_add_quad(st_arch, xf * Vector3(wa * 0.88, 0.5, za), xf * Vector3(wa * 0.84, -0.3, za), xf * Vector3(wb * 0.84, -0.3, zb), xf * Vector3(wb * 0.88, 0.5, zb), boot_blk)
			_add_quad(st_arch, xf * Vector3(-wa * 0.70, -3.5, za), xf * Vector3(-wa * 0.84, -0.3, za), xf * Vector3(-wb * 0.84, -0.3, zb), xf * Vector3(-wb * 0.70, -3.5, zb), hull_red)
			_add_quad(st_arch, xf * Vector3(wa * 0.84, -0.3, za), xf * Vector3(wa * 0.70, -3.5, za), xf * Vector3(wb * 0.70, -3.5, zb), xf * Vector3(wb * 0.84, -0.3, zb), hull_red)
			# Perimeter gunwale/bulwark rail
			_add_beam(st_arch, xf * Vector3(-wa + 0.16, ya + 0.45, za), xf * Vector3(-wb + 0.16, yb_c + 0.45, zb), 0.16, boat_w)
			_add_beam(st_arch, xf * Vector3(wa - 0.16, ya + 0.45, za), xf * Vector3(wb - 0.16, yb_c + 0.45, zb), 0.16, boat_w)
		var last_s: Dictionary = secs[secs.size() - 1]
		var lw: float = float(last_s.w) * 0.5; var lz: float = float(last_s.z); var ly: float = float(last_s.h)
		_add_quad(st_arch, xf * Vector3(-lw, ly, lz), xf * Vector3(lw, ly, lz), xf * Vector3(lw * 0.70, -3.5, lz), xf * Vector3(-lw * 0.70, -3.5, lz), hull_col)

	# Vessel A (East Pier Outer, snugged tight at x = 39.8 -> 0.35m from rubber fender at x = 35.8!): 30m Coastal Patrol Cutter
	var v1 := _xf(Vector3(39.8, 1.0, 68.0), Vector3(0.0, 1.5, 0.0))
	add_lofted_hull.call(v1, [
		{"z": -16.0, "w": 0.35, "h": 4.3},
		{"z": -10.5, "w": 5.0,  "h": 3.8},
		{"z":   0.0, "w": 7.6,  "h": 3.4},
		{"z":  13.5, "w": 6.4,  "h": 3.2},
	], boat_navy, conc)
	_add_frustum(st_arch, v1 * _xf(Vector3(0.0, 3.3, -1.5)), Vector2(5.4, 11.5), Vector2(4.6, 9.2), 3.6, boat_w, conc)
	_add_box(st_arch, v1 * _xf(Vector3(0.0, 5.8, -4.5)), Vector3(6.6, 0.9, 2.2), boat_w) # Stepped bridge wings
	_add_box(st_glass, v1 * _xf(Vector3(0.0, 5.8, -6.2)), Vector3(4.3, 1.0, 0.5), glass_dk)
	_add_beam(st_steel, v1 * Vector3(0.0, 6.8, -2.5), v1 * Vector3(0.0, 14.2, -1.0), 0.24, steel_dk)
	_add_beam(st_steel, v1 * Vector3(-2.6, 11.5, -1.5), v1 * Vector3(2.6, 11.5, -1.5), 0.16, steel_dk)
	_add_cyl(st_steel, v1 * _xf(Vector3(0.0, 4.3, -9.8)), 0.95, 0.85, 1.2, 10, boat_navy, true, true)
	_add_beam(st_steel, v1 * Vector3(0.0, 4.5, -10.5), v1 * Vector3(0.0, 4.9, -13.5), 0.16, steel_dk)
	# Taut mooring lines to East Pier bollards (x = 34.2)
	_add_beam(st_arch, v1 * Vector3(-2.6, 3.9, -10.0), Vector3(34.2, 4.6, 48.0), 0.10, rope_tan)
	_add_beam(st_arch, v1 * Vector3(-3.1, 3.4,  11.5), Vector3(34.2, 4.6, 84.0), 0.10, rope_tan)

	# Vessel B (West Pier Inner Slip, snugged tight at x = -20.0 -> 0.4m from fender at x = -24.2!): 21m Rounded-Bow Harbor Tugboat
	var v2 := _xf(Vector3(-20.0, 1.0, 60.0), Vector3(0.0, -1.5, 0.0))
	add_lofted_hull.call(v2, [
		{"z": -10.8, "w": 3.2, "h": 3.8},
		{"z":  -7.5, "w": 7.4, "h": 3.5},
		{"z":   1.5, "w": 8.4, "h": 3.1},
		{"z":  10.2, "w": 7.0, "h": 2.9},
	], boat_tug, hull_red)
	_add_box(st_arch, v2 * _xf(Vector3(0.0, 2.4, -10.9)), Vector3(3.6, 1.8, 0.85), rubber_blk) # Bow pushing fender
	_add_box(st_arch, v2 * _xf(Vector3(0.0, 5.0, -2.0)), Vector3(5.4, 3.8, 7.6), boat_w, crane_rust)
	_add_box(st_glass, v2 * _xf(Vector3(0.0, 5.7, -5.85)), Vector3(4.6, 1.15, 0.4), glass_dk)
	_add_cyl(st_steel, v2 * _xf(Vector3(0.0, 8.2, 1.6), Vector3(8.0, 0.0, 0.0)), 1.15, 0.95, 4.2, 10, crane_ochre, true, true)
	_add_cyl(st_steel, v2 * _xf(Vector3(0.0, 10.3, 1.9), Vector3(8.0, 0.0, 0.0)), 0.98, 0.98, 0.9, 10, rubber_blk, true, true)
	_add_cyl(st_steel, v2 * _xf(Vector3(0.0, 3.6, 6.8)), 0.45, 0.45, 1.4, 8, steel_dk, true, true) # Aft towing bitt
	# Taut mooring lines to West Pier inner bollards (x = -25.8)
	_add_beam(st_arch, v2 * Vector3(-3.2, 3.6, -7.2), Vector3(-25.8, 4.6, 48.0), 0.10, rope_tan)
	_add_beam(st_arch, v2 * Vector3(-3.4, 3.1,  8.5), Vector3(-25.8, 4.6, 66.0), 0.10, rope_tan)

	# Vessel C (West Pier Outer, snugged tight at x = -47.8 -> 0.4m from fender at x = -43.8!): 24m Flared-Bow Pacific Fishing Trawler
	var v3 := _xf(Vector3(-47.8, 1.0, 44.0), Vector3(0.0, -1.5, 0.0))
	add_lofted_hull.call(v3, [
		{"z": -12.5, "w": 0.45, "h": 4.2},
		{"z":  -8.0, "w": 6.0,  "h": 3.7},
		{"z":   1.0, "w": 7.8,  "h": 3.2},
		{"z":  11.8, "w": 6.8,  "h": 3.0},
	], boat_teal, boat_w)
	_add_box(st_arch, v3 * _xf(Vector3(0.0, 5.2, -4.2)), Vector3(5.0, 3.8, 7.2), boat_w, crane_rust)
	_add_box(st_glass, v3 * _xf(Vector3(0.0, 5.9, -7.85)), Vector3(4.2, 1.1, 0.4), glass_dk)
	_add_box(st_arch, v3 * _xf(Vector3(0.0, 3.5, 3.2)), Vector3(4.2, 0.7, 4.6), conc_dk) # Fish-hold hatch
	_add_beam(st_steel, v3 * Vector3(0.0, 7.0, -3.2), v3 * Vector3(0.0, 14.2, -2.8), 0.22, boat_w)
	_add_beam(st_steel, v3 * Vector3(-2.4, 5.2, -2.5), v3 * Vector3(-9.2, 12.0, -1.5), 0.15, steel_dk)
	_add_beam(st_steel, v3 * Vector3(2.4, 5.2, -2.5), v3 * Vector3(9.2, 12.0, -1.5), 0.15, steel_dk)
	_add_beam(st_steel, v3 * Vector3(-3.0, 3.2, 10.2), v3 * Vector3(-2.3, 9.4, 10.9), 0.22, steel_dk)
	_add_beam(st_steel, v3 * Vector3(3.0, 3.2, 10.2), v3 * Vector3(2.3, 9.4, 10.9), 0.22, steel_dk)
	_add_beam(st_steel, v3 * Vector3(-2.3, 9.4, 10.9), v3 * Vector3(2.3, 9.4, 10.9), 0.22, steel_dk)
	# Taut mooring lines to West Pier outer bollards (x = -42.2)
	_add_beam(st_arch, v3 * Vector3(2.8, 3.8, -8.2), Vector3(-42.2, 4.6, 30.0), 0.10, rope_tan)
	_add_beam(st_arch, v3 * Vector3(3.3, 3.2, 10.0), Vector3(-42.2, 4.6, 48.0), 0.10, rope_tan)

	# 8. Gooseneck Harbor Dock Floodlight Masts with Proper Angled Lamp Hoods!
	var lamp_positions: Array = []
	for pi_idx in range(pier_xs.size()):
		var px: float = float(pier_xs[pi_idx])
		var lx: float = px + (-8.2 if pi_idx == 0 else 8.2)
		var arm_dir: float = 1.0 if pi_idx == 0 else -1.0
		for lz in [18.0, 54.0, 90.0]:
			_add_cyl(st_steel, _xf(Vector3(lx, 7.2, float(lz))), 0.22, 0.14, 6.8, 6, steel_dk, true, true)
			_add_beam(st_steel, Vector3(lx, 10.4, float(lz)), Vector3(lx + arm_dir * 1.4, 10.9, float(lz)), 0.12, steel_dk)
			# Angled dark steel floodlight housing hood
			_add_box(st_steel, _xf(Vector3(lx + arm_dir * 1.45, 10.95, float(lz)), Vector3(0.0, 0.0, arm_dir * -20.0)), Vector3(0.9, 0.32, 0.65), steel_dk)
			lamp_positions.append(Vector3(lx + arm_dir * 1.45, 10.72, float(lz)))

	# Commit the 3 cleanly separated material passes!
	st_arch.generate_normals()
	var arch_mi := MeshInstance3D.new()
	arch_mi.name = "HarborArchConcreteMesh"
	arch_mi.mesh = st_arch.commit()
	arch_mi.material_override = _vcol_mat(0.84, 0.04)
	root.add_child(arch_mi)

	st_steel.generate_normals()
	var steel_mi := MeshInstance3D.new()
	steel_mi.name = "HarborSteelIndustrialMesh"
	steel_mi.mesh = st_steel.commit()
	steel_mi.material_override = _make_weathered_steel_mat(0.26, 0.0, 1.55)
	root.add_child(steel_mi)

	st_glass.generate_normals()
	var glass_mi := MeshInstance3D.new()
	glass_mi.name = "HarborMaritimeGlassMesh"
	glass_mi.mesh = st_glass.commit()
	glass_mi.material_override = _vcol_mat(0.08, 0.28)
	root.add_child(glass_mi)

	# Warm harbor dock floodlight lenses tucked cleanly under each angled hood + red crane-apex aviation beacons!
	var lamp_mat := _emissive_mat(Color(1.0, 0.88, 0.58), 4.5)
	var lamp_box := BoxMesh.new()
	lamp_box.size = Vector3(0.72, 0.16, 0.48)
	for lpos in lamp_positions:
		var lm := MeshInstance3D.new()
		lm.mesh = lamp_box
		lm.material_override = lamp_mat
		lm.position = lpos
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lm)

	var bcn_mat := _emissive_mat(Color(1.0, 0.18, 0.12), 5.0)
	var bcn_sp := SphereMesh.new()
	bcn_sp.radius = 0.50
	bcn_sp.height = 1.00
	for bpos in beacon_positions:
		var bm := MeshInstance3D.new()
		bm.mesh = bcn_sp
		bm.material_override = bcn_mat
		bm.position = bpos
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bm)

	# 9. Tropical Coastal Palms framing the riprap breakwater shoulders & clearly readable shallow turquoise harbor bay!
	_add_scenic_trees(root, [
		{"arch": "tropical_palm", "pos": Vector3(-74.0, 3.8, -32.0), "rot_y": 40.0, "tilt_z": 7.0, "scale": 1.08},
		{"arch": "broadleaf_oak", "pos": Vector3(-78.0, 3.5, -42.0), "rot_y": 150.0, "scale": 1.02},
		{"arch": "tropical_palm", "pos": Vector3(74.0, 3.6, -30.0), "rot_y": 230.0, "tilt_z": -8.0, "scale": 1.10},
		{"arch": "broadleaf_oak", "pos": Vector3(76.0, 3.4, -40.0), "rot_y": 60.0, "scale": 0.98},
	])

	var water_quad := QuadMesh.new()
	water_quad.size = Vector2(1.0, 1.0)
	var bay_shoal := MeshInstance3D.new()
	bay_shoal.mesh = water_quad
	bay_shoal.position = Vector3(0.0, 0.34, 48.0)
	bay_shoal.rotation.x = -PI * 0.5
	bay_shoal.scale = Vector3(235.0, 180.0, 1.0)
	bay_shoal.material_override = _make_reef_shoal_mat(Color(0.08, 0.62, 0.72), 0.50)
	bay_shoal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bay_shoal)

	# Complete tight flight-sim colliders (quay, warehouse, fuel tanks, containers, piers, crane portals, 41m crane booms, hoisted container & all 3 vessels!)
	_add_box_col(root, Vector3(0.0, -3.0, -24.0), Vector3(134.0, 14.0, 48.0))     # Quay deck top at y = 4.0
	_add_box_col(root, Vector3(-34.0, 11.0, -30.0), Vector3(46.0, 18.5, 26.0))    # Warehouse
	_add_box_col(root, Vector3(-61.2, 6.8, -30.0), Vector3(8.0, 6.5, 16.5))       # Fuel tanks
	_add_box_col(root, Vector3(20.0, 8.8, -26.5), Vector3(46.0, 9.5, 30.0))       # ISO Container yard
	for ci in range(2):
		var px: float = float(pier_xs[ci])
		var cz_c := 28.0 + float(ci) * 34.0
		var s_reach: float = 1.0 if ci == 0 else -1.0
		_add_box_col(root, Vector3(px, 0.75, 50.0), Vector3(19.0, 6.0, 102.0))    # Pier deck top at y = 3.75
		_add_box_col(root, Vector3(px, 21.5, cz_c), Vector3(14.5, 37.5, 12.5))    # Crane portal & apex
		_add_box_col(root, Vector3(px + s_reach * 6.5, 27.6, cz_c), Vector3(43.0, 3.4, 6.2)) # Full 41m outreach + backreach boom!
	# Crane #0 hoisted container collider
	_add_box_col(root, Vector3(-34.0 + 13.5, 11.6, 28.0), Vector3(3.4, 3.6, 12.6))
	# Moored Vessel colliders (hull + superstructure/masts)
	_add_box_col(root, Vector3(39.8, 5.5, 68.0), Vector3(8.0, 11.5, 30.0))        # Patrol Cutter
	_add_box_col(root, Vector3(-20.0, 5.0, 60.0), Vector3(8.8, 10.5, 21.5))       # Harbor Tugboat
	_add_box_col(root, Vector3(-47.8, 6.0, 44.0), Vector3(8.4, 12.5, 24.5))       # Fishing Trawler
	return root
