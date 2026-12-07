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
const TOWER_SHADER = preload("res://shaders/tower_glass.gdshader")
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
# #19 ARCHIPELAGO VOLCANIC TWIN-DOME OBSERVATORY COMPLEX (HERO LANDMARK)
# ==============================================================================
static func build_archipelago_observatory(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "ArchipelagoObservatory"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.62, 0.63, 0.60)
	var conc_dk := Color(0.38, 0.39, 0.38)
	var basalt := Color(0.26, 0.25, 0.26)
	var dome_w := Color(0.94, 0.96, 0.98)
	var dome_rib := Color(0.72, 0.76, 0.81)
	var slit_blk := Color(0.06, 0.08, 0.11)
	var tube_met := Color(0.36, 0.40, 0.46)
	var glass := Color(0.14, 0.38, 0.52)
	var steel_red := Color(0.82, 0.22, 0.16)
	var pad_dk := Color(0.22, 0.24, 0.27)
	var pad_yel := Color(0.96, 0.80, 0.18)

	# Massive 44m-deep volcanic retaining plinth so ZERO corners ever float on caldera slopes
	_add_frustum(st, _xf(Vector3(0.0, -44.0, 0.0)), Vector2(138.0, 106.0), Vector2(114.0, 84.0), 47.0, basalt, conc_dk)
	# Upper concrete science terrace deck
	_add_box(st, _xf(Vector3(0.0, 5.5, 0.0)), Vector3(106.0, 5.0, 76.0), conc, conc_dk)

	# Main Operations Hall & Elevated Glass Gallery
	_add_box(st, _xf(Vector3(4.0, 14.0, -6.0)), Vector3(64.0, 12.0, 38.0), conc, conc_dk)
	_add_box(st, _xf(Vector3(4.0, 15.0, 13.2)), Vector3(44.0, 4.4, 0.8), glass)
	_add_box(st, _xf(Vector3(4.0, 15.0, -25.2)), Vector3(44.0, 4.4, 0.8), glass)

	# PRIMARY GIANT OBSERVATORY DOME (34m diameter, west side)
	var dx1 := -24.0
	var dz1 := -4.0
	_add_cyl(st, _xf(Vector3(dx1, 20.0, dz1)), 22.5, 21.5, 22.0, 24, conc, true)
	# Concrete buttress ribs around primary drum
	for bi in range(8):
		var ba := float(bi) * TAU / 8.0
		_add_box(st, _xf(Vector3(dx1 + cos(ba) * 21.8, 19.0, dz1 + sin(ba) * 21.8), Vector3(0.0, -rad_to_deg(ba), 0.0)), Vector3(2.8, 20.0, 2.2), conc_dk)
	# Gleaming white segmented hemisphere dome + true curved meridian ribs
	_add_dome(st, _xf(Vector3(dx1, 30.8, dz1)), 21.2, 22.5, 10, 24, dome_w)
	for az_deg in [-55.0, 55.0, 125.0, -125.0]:
		var az := deg_to_rad(az_deg)
		var ca := cos(az)
		var sa := sin(az)
		for seg_i in range(5):
			var th0 := deg_to_rad(8.0 + float(seg_i) * 14.5)
			var th1 := deg_to_rad(8.0 + float(seg_i + 1) * 14.5)
			var p0 := Vector3(dx1 + ca * 21.35 * cos(th0), 30.8 + 22.65 * sin(th0), dz1 + sa * 21.35 * cos(th0))
			var p1 := Vector3(dx1 + ca * 21.35 * cos(th1), 30.8 + 22.65 * sin(th1), dz1 + sa * 21.35 * cos(th1))
			_add_beam(st, p0, p1, 0.55, dome_rib)
	# Twin shutter rails + recessed dark aperture + visible optical telescope barrel with lens cavity
	_add_box(st, _xf(Vector3(dx1, 43.2, dz1 + 15.2), Vector3(-36.0, 0.0, 0.0)), Vector3(9.2, 23.0, 4.4), dome_rib)
	_add_box(st, _xf(Vector3(dx1, 43.5, dz1 + 16.6), Vector3(-36.0, 0.0, 0.0)), Vector3(5.6, 21.0, 2.6), slit_blk)
	_add_cyl(st, _xf(Vector3(dx1, 45.0, dz1 + 18.8), Vector3(54.0, 0.0, 0.0)), 2.1, 2.4, 11.0, 12, tube_met, true, true)
	_add_cyl(st, _xf(Vector3(dx1, 48.3, dz1 + 23.3), Vector3(54.0, 0.0, 0.0)), 2.35, 2.35, 1.1, 12, conc_dk, true, true)
	_add_cyl(st, _xf(Vector3(dx1, 48.65, dz1 + 23.75), Vector3(54.0, 0.0, 0.0)), 1.75, 1.75, 0.35, 12, slit_blk, true, true)

	# SECONDARY AUXILIARY DOME (20m diameter, east side)
	var dx2 := 30.0
	var dz2 := -10.0
	_add_cyl(st, _xf(Vector3(dx2, 18.0, dz2)), 13.5, 13.0, 16.0, 18, conc, true)
	_add_dome(st, _xf(Vector3(dx2, 25.8, dz2)), 12.8, 13.5, 8, 18, dome_w)
	_add_box(st, _xf(Vector3(dx2, 33.4, dz2 + 9.2), Vector3(-34.0, 0.0, 0.0)), Vector3(5.2, 13.5, 2.8), dome_rib)
	_add_box(st, _xf(Vector3(dx2, 33.6, dz2 + 10.1), Vector3(-34.0, 0.0, 0.0)), Vector3(3.0, 12.2, 1.8), slit_blk)

	# South-East Cantilevered Helipad with Yellow 'H' Marking (wide-open 360° rotor clearance)
	var hx := 26.0
	var hz := 24.0
	_add_cyl(st, _xf(Vector3(hx, 8.2, hz)), 13.5, 13.5, 1.2, 18, pad_dk, true, true)
	_add_cyl(st, _xf(Vector3(hx, 8.85, hz)), 11.5, 11.5, 0.25, 18, pad_yel, true, true)
	_add_cyl(st, _xf(Vector3(hx, 8.95, hz)), 10.2, 10.2, 0.25, 18, pad_dk, true, true)
	_add_box(st, _xf(Vector3(hx - 3.0, 9.15, hz)), Vector3(1.5, 0.22, 8.6), pad_yel)
	_add_box(st, _xf(Vector3(hx + 3.0, 9.15, hz)), Vector3(1.5, 0.22, 8.6), pad_yel)
	_add_box(st, _xf(Vector3(hx, 9.15, hz)), Vector3(6.8, 0.22, 1.5), pad_yel)

	# Tall Braced Red/White Telemetry Mast on Rear NE Corner (well clear of SE helipad)
	var mx := 44.0
	var mz := -26.0
	var my0 := 8.0
	var mh := 52.0
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in corners:
		_add_beam(st, Vector3(mx + c.x * 3.6, my0, mz + c.y * 3.6), Vector3(mx + c.x * 0.9, my0 + mh, mz + c.y * 0.9), 0.62, steel_red)
	for lvl in [14.0, 28.0, 40.0, 50.0]:
		var w := lerpf(3.6, 0.9, lvl / mh)
		for ci in range(4):
			var c0: Vector2 = corners[ci]; var c1: Vector2 = corners[(ci + 1) % 4]
			_add_beam(st, Vector3(mx + c0.x * w, my0 + lvl, mz + c0.y * w), Vector3(mx + c1.x * w, my0 + lvl, mz + c1.y * w), 0.38, dome_w)
	_add_cyl(st, _xf(Vector3(mx, my0 + 40.0, mz + 3.0), Vector3(90.0, 0.0, 0.0)), 3.2, 3.2, 1.5, 10, dome_w, true, true)
	_add_cyl(st, _xf(Vector3(mx, my0 + mh + 2.2, mz)), 1.0, 1.0, 2.2, 8, Color(0.98, 0.16, 0.12), true)

	_commit_mesh(root, st, _vcol_mat(0.50, 0.24), "ArchipelagoObservatoryMesh")
	# Warm glowing aviation beacons on primary dome & mast apex
	var beacon_mat := _emissive_mat(Color(1.0, 0.22, 0.14), 4.5)
	for bpos in [Vector3(dx1, 53.6, dz1), Vector3(dx2, 39.6, dz2), Vector3(mx, my0 + mh + 3.6, mz)]:
		var bm := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 1.15
		sp.height = 2.3
		bm.mesh = sp
		bm.material_override = beacon_mat
		bm.position = bpos
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bm)

	# Tight per-element flight-sim colliders (zero invisible wall over helipad, full mast & plinth coverage)
	_add_box_col(root, Vector3(0.0, -18.0, 0.0), Vector3(112.0, 52.0, 82.0))
	_add_box_col(root, Vector3(4.0, 14.0, -6.0), Vector3(64.0, 12.0, 38.0))
	_add_box_col(root, Vector3(dx1, 20.0, dz1), Vector3(42.0, 22.0, 42.0))
	_add_box_col(root, Vector3(dx1, 41.0, dz1), Vector3(32.0, 22.0, 32.0))
	_add_box_col(root, Vector3(dx2, 24.0, dz2), Vector3(26.0, 30.0, 26.0))
	_add_box_col(root, Vector3(mx, my0 + mh * 0.5, mz), Vector3(7.5, mh + 4.0, 7.5))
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
