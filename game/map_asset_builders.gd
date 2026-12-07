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

# ==============================================================================
# ORGANIC NATURAL SCULPTING & INLINE SHADER HELPERS (VOLCANIC / COASTAL ASSETS)
# ==============================================================================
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
		# Broad anchored base tapering organically to a jagged peak (never a flat box!)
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
	# Uneven jagged peak vertex capping the top ring
	var apex := Vector3(
		base_pos.x + sin(seed_val * 3.1) * rad_x * 0.12,
		base_pos.y + height * 1.09,
		base_pos.z + cos(seed_val * 2.7) * rad_z * 0.12
	)
	for si in range(segs):
		var sn := (si + 1) % segs
		_add_tri(st, prev_ring[si], prev_ring[sn], apex, top_col)

static func _make_soft_foam_mat(tint: Color, max_alpha: float = 0.72) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 foam_color : source_color = vec4(0.84, 0.96, 0.98, 0.72);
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
	float wave = n2(vec2(ang * 3.5, r * 4.5 - TIME * 0.55)) * 0.65 + n2(UV * 11.0 + vec2(TIME * 0.18, -TIME * 0.14)) * 0.35;
	float edge = 1.0 - smoothstep(0.45, 0.98, r + (wave - 0.5) * 0.24);
	float core_foam = smoothstep(0.28, 0.82, wave + (1.0 - r) * 0.35);
	float a = clamp(edge * (0.45 + 0.55 * core_foam) * foam_color.a, 0.0, 0.88);
	if (a < 0.015) discard;
	ALBEDO = mix(foam_color.rgb * 0.82, vec3(0.96, 0.99, 1.0), core_foam);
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
render_mode unshaded, cull_disabled;
float h21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.3);
	return fract(p.x * p.y);
}
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return n2(p) * 0.54 + n2(p * 2.1 + vec2(1.7, 3.1)) * 0.30 + n2(p * 4.4 - vec2(2.3, 1.1)) * 0.16;
}
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 2.0;
	vec2 p = UV * 5.2 + vec2(TIME * 0.04, -TIME * 0.03);
	float f1 = fbm(p);
	float f2 = fbm(p * 1.9 + vec2(f1 * 1.4, -f1 * 1.1));
	// Molten veins glow brightest along FBM ridges & near core; cooled obsidian plates float on top
	float crack = 1.0 - abs(f2 * 2.0 - 1.0);
	float heat = clamp(pow(crack, 2.2) * 1.35 + (1.0 - r) * 0.55 - 0.18, 0.0, 1.0);
	float rim_cool = 1.0 - smoothstep(0.68, 0.99, r + (f1 - 0.5) * 0.22);
	heat *= rim_cool;
	vec3 crust = vec3(0.08, 0.07, 0.08);
	vec3 red_lava = vec3(0.95, 0.20, 0.02);
	vec3 hot_lava = vec3(1.0, 0.72, 0.16);
	vec3 col = mix(crust, red_lava, smoothstep(0.14, 0.48, heat));
	col = mix(col, hot_lava, smoothstep(0.52, 0.88, heat));
	ALBEDO = col * (1.0 + heat * 1.45);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

# ==============================================================================
# #21 ACTIVE CALDERA MAGMA VENT & VOLCANIC PLUME (ARCHIPELAGO FLAVOR #1)
# ==============================================================================
static func build_caldera_magma_vent(parent: Node3D, pos: Vector3, radius: float = 128.0) -> Node3D:
	var root := Node3D.new()
	root.name = "CalderaMagmaVent"
	root.position = pos
	parent.add_child(root)

	var st_rock := SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)

	var obsidian := Color(0.10, 0.09, 0.11)
	var basalt := Color(0.17, 0.16, 0.17)
	var scorch := Color(0.22, 0.15, 0.12)
	var ash_rim := Color(0.13, 0.12, 0.12)

	# 1. Wide dark volcanic ash / cooled-basalt scorch apron so green grass never touches glowing lava
	var pool_y := 14.0
	var apron_segs := 28
	var apron_r := radius * 1.18
	for si in range(apron_segs):
		var a0 := float(si) * TAU / float(apron_segs)
		var a1 := float(si + 1) * TAU / float(apron_segs)
		var r0_in := radius * 0.52
		var r1_in := radius * 0.52
		var r0_out := apron_r * (0.92 + 0.10 * sin(a0 * 4.0 + 0.6))
		var r1_out := apron_r * (0.92 + 0.10 * sin(a1 * 4.0 + 0.6))
		var p00 := Vector3(cos(a0) * r0_in, pool_y - 1.5, sin(a0) * r0_in)
		var p01 := Vector3(cos(a1) * r1_in, pool_y - 1.5, sin(a1) * r1_in)
		var p10 := Vector3(cos(a0) * r0_out, pool_y + 7.0, sin(a0) * r0_out)
		var p11 := Vector3(cos(a1) * r1_out, pool_y + 7.0, sin(a1) * r1_out)
		_add_quad(st_rock, p00, p01, p11, p10, ash_rim if (si % 2 == 0) else obsidian)

	# 2. Multi-ring organic Magma Lake with animated FBM obsidian-crust & incandescent lava veins (ZERO pie-slice striping!)
	var st_lava := SurfaceTool.new()
	st_lava.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lava_rings := 5
	var lava_segs := 28
	var core_r := radius * 0.78
	for ri in range(lava_rings):
		var f0 := float(ri) / float(lava_rings)
		var f1 := float(ri + 1) / float(lava_rings)
		for si in range(lava_segs):
			var a0 := float(si) * TAU / float(lava_segs)
			var a1 := float(si + 1) * TAU / float(lava_segs)
			var n0 := 1.0 + 0.12 * sin(a0 * 5.0 + 0.4) * f0
			var n1 := 1.0 + 0.12 * sin(a1 * 5.0 + 0.4) * f0
			var m0 := 1.0 + 0.12 * sin(a0 * 5.0 + 0.4) * f1
			var m1 := 1.0 + 0.12 * sin(a1 * 5.0 + 0.4) * f1
			var p00 := Vector3(cos(a0) * core_r * f0 * n0, pool_y + f0 * f0 * 1.6, sin(a0) * core_r * f0 * n0)
			var p01 := Vector3(cos(a1) * core_r * f0 * n1, pool_y + f0 * f0 * 1.6, sin(a1) * core_r * f0 * n1)
			var p10 := Vector3(cos(a0) * core_r * f1 * m0, pool_y + f1 * f1 * 1.6, sin(a0) * core_r * f1 * m0)
			var p11 := Vector3(cos(a1) * core_r * f1 * m1, pool_y + f1 * f1 * 1.6, sin(a1) * core_r * f1 * m1)
			var uv00 := Vector2(0.5 + cos(a0) * f0 * 0.48, 0.5 + sin(a0) * f0 * 0.48)
			var uv01 := Vector2(0.5 + cos(a1) * f0 * 0.48, 0.5 + sin(a1) * f0 * 0.48)
			var uv10 := Vector2(0.5 + cos(a0) * f1 * 0.48, 0.5 + sin(a0) * f1 * 0.48)
			var uv11 := Vector2(0.5 + cos(a1) * f1 * 0.48, 0.5 + sin(a1) * f1 * 0.48)
			st_lava.set_uv(uv00); st_lava.add_vertex(p00)
			st_lava.set_uv(uv10); st_lava.add_vertex(p10)
			st_lava.set_uv(uv11); st_lava.add_vertex(p11)
			if ri > 0:
				st_lava.set_uv(uv00); st_lava.add_vertex(p00)
				st_lava.set_uv(uv11); st_lava.add_vertex(p11)
				st_lava.set_uv(uv01); st_lava.add_vertex(p01)
	var lava_mi := MeshInstance3D.new()
	lava_mi.name = "CalderaMagmaMesh"
	lava_mi.mesh = st_lava.commit()
	lava_mi.material_override = _make_magma_shader_mat()
	lava_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lava_mi)

	# 3. Sculpted craggy basalt spires & jagged volcanic rim outcrops (replacing boxy frustums!)
	for ci in range(16):
		var ca := float(ci) * TAU / 16.0 + 0.14
		var dist := radius * (0.72 + 0.24 * fmod(float(ci) * 0.37, 1.0))
		var rx := 18.0 + 10.0 * sin(float(ci) * 1.9)
		var rz := 15.0 + 8.0 * cos(float(ci) * 2.3)
		var sh := 16.0 + 14.0 * fmod(float(ci) * 0.61, 1.0)
		_add_craggy_rock(
			st_rock,
			Vector3(cos(ca) * dist, pool_y - 6.0, sin(ca) * dist),
			rx, rz, sh,
			float(ci) * 2.7,
			obsidian,
			scorch if (ci % 3 == 0) else basalt,
			7
		)
	# Irregular low craggy obsidian crust islands floating inside the magma lake
	for pi in range(5):
		var pa := float(pi) * TAU / 5.0 + 0.35
		var pr := core_r * (0.36 + 0.20 * float(pi % 2))
		_add_craggy_rock(
			st_rock,
			Vector3(cos(pa) * pr, pool_y - 1.2, sin(pa) * pr),
			14.0, 11.0, 5.2,
			float(pi) * 4.3 + 1.1,
			obsidian, basalt, 7
		)

	_commit_mesh(root, st_rock, _vcol_mat(0.88, 0.08), "CalderaObsidianMesh")

	# Warm volcanic underglow illuminating the sunken caldera bowl walls
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 32.0, 0.0)
	glow.light_color = Color(1.0, 0.42, 0.12)
	glow.light_energy = 10.5
	glow.omni_range = 360.0
	glow.omni_attenuation = 1.3
	glow.shadow_enabled = false
	root.add_child(glow)

	# 3. Towering Soft Volumetric FBM Volcanic Steam & Ash Plume (using SMOKE_PUFF_SHADER billboards)
	var puff_quad := QuadMesh.new()
	puff_quad.size = Vector2(1.0, 1.0)
	for k in range(14):
		var t := float(k) / 13.0
		var pm := MeshInstance3D.new()
		pm.mesh = puff_quad
		var drift_x := lerpf(0.0, 115.0, t * t) + sin(float(k) * 1.7) * 18.0
		var drift_z := lerpf(0.0, -65.0, t * t) + cos(float(k) * 2.1) * 16.0
		pm.position = Vector3(drift_x, 34.0 + t * 360.0, drift_z)
		var s := lerpf(62.0, 185.0, t)
		pm.scale = Vector3(s, s * 0.92, s)
		var pmat := ShaderMaterial.new()
		pmat.shader = SMOKE_PUFF_SHADER
		var lit_c := Color(0.95, 0.50, 0.28).lerp(Color(0.76, 0.78, 0.82), minf(1.0, t * 2.4))
		var sh_c := Color(0.42, 0.20, 0.14).lerp(Color(0.36, 0.38, 0.42), minf(1.0, t * 2.0))
		var alpha := lerpf(0.56, 0.24, t)
		pmat.set_shader_parameter("lit_color", Color(lit_c.r, lit_c.g, lit_c.b, alpha))
		pmat.set_shader_parameter("shadow_color", Color(sh_c.r, sh_c.g, sh_c.b, alpha))
		pm.material_override = pmat
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pm)

	var plume := GPUParticles3D.new()
	plume.name = "VolcanicPlumeParticles"
	plume.position = Vector3(0.0, 18.0, 0.0)
	plume.amount = 24
	plume.lifetime = 15.0
	plume.preprocess = 10.0
	plume.visibility_aabb = AABB(Vector3(-260, -20, -260), Vector3(520, 520, 520))
	var pproc := ParticleProcessMaterial.new()
	pproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pproc.emission_sphere_radius = 30.0
	pproc.direction = Vector3(0.26, 1.0, -0.15).normalized()
	pproc.spread = 15.0
	pproc.initial_velocity_min = 24.0
	pproc.initial_velocity_max = 36.0
	pproc.gravity = Vector3(2.4, 0.4, -1.2)
	pproc.scale_min = 48.0
	pproc.scale_max = 115.0
	plume.process_material = pproc
	var part_smat := ShaderMaterial.new()
	part_smat.shader = SMOKE_PUFF_SHADER
	part_smat.set_shader_parameter("lit_color", Color(0.74, 0.75, 0.78, 0.34))
	part_smat.set_shader_parameter("shadow_color", Color(0.34, 0.36, 0.40, 0.34))
	var part_quad := QuadMesh.new()
	part_quad.size = Vector2(1.0, 1.0)
	part_quad.material = part_smat
	plume.draw_pass_1 = part_quad
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(plume)
	return root

# ==============================================================================
# #22 FLY-THROUGH BASALT SEA ARCH ("NEEDLE ARCH") (ARCHIPELAGO FLAVOR #2)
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

	var basalt_dk := Color(0.16, 0.16, 0.18)
	var basalt_mid := Color(0.24, 0.23, 0.25)
	var basalt_wet := Color(0.11, 0.12, 0.14)
	var moss := Color(0.15, 0.35, 0.13)
	var foam := Color(0.84, 0.94, 0.96)

	# Sculpted 16-segment hollow basalt arch spanning from -span_w*0.58 to +span_w*0.58
	var segs := 16
	var ring_pts := 8
	var rx := span_w * 0.58
	var ry := arch_h + 6.0
	var prev_ring: Array = []
	var prev_cy := 0.0

	for si in range(segs + 1):
		var frac := float(si) / float(segs)
		# Sweep from below seabed (-16 deg) up over the crown to +196 deg
		var theta := lerpf(deg_to_rad(-16.0), deg_to_rad(196.0), frac)
		var cx := -cos(theta) * rx
		var cy := sin(theta) * ry
		var tang := Vector3(sin(theta) * rx, cos(theta) * ry, 0.0).normalized()
		var rad_n := Vector3(-tang.y, tang.x, 0.0).normalized()
		var depth_n := Vector3(0.0, 0.0, 1.0)

		# Thicker craggy sea-level piers tapering cleanly into a sculpted natural bridge crown
		var height_t := clampf(sin(theta), 0.0, 1.0)
		var thick_r := lerpf(21.0, 11.5, pow(height_t, 0.75))
		var thick_z := lerpf(26.0, 15.0, pow(height_t, 0.75))

		var cur_ring: Array = []
		for ri in range(ring_pts):
			var a := float(ri) * TAU / float(ring_pts)
			var crag := 1.0 + 0.18 * sin(float(si) * 2.3 + float(ri) * 1.7) + 0.10 * cos(float(si) * 4.1 - float(ri) * 2.1)
			var off := rad_n * (cos(a) * thick_r * crag) + depth_n * (sin(a) * thick_z * crag)
			cur_ring.append(Vector3(cx, cy, 0.0) + off)

		if si > 0:
			var seg_center_y := (prev_cy + cy) * 0.5
			for ri in range(ring_pts):
				var rn := (ri + 1) % ring_pts
				var p00: Vector3 = prev_ring[ri]
				var p01: Vector3 = prev_ring[rn]
				var p10: Vector3 = cur_ring[ri]
				var p11: Vector3 = cur_ring[rn]
				var avg_y := (p00.y + p01.y + p10.y + p11.y) * 0.25
				var c := basalt_mid
				if avg_y < 6.0:
					c = basalt_wet
				elif avg_y > seg_center_y + 4.5 and avg_y > arch_h * 0.62:
					# Lush tropical moss cleanly on the TOP crown (never on the underside!)
					c = moss
				elif (si + ri) % 3 == 0:
					c = basalt_dk
				_add_quad(st, p00, p10, p11, p01, c)
		prev_ring = cur_ring
		prev_cy = cy

	# Flanking sculpted craggy basalt sea-stack pinnacles anchoring both sides into the ocean floor (ZERO boxy frustums!)
	var foam_mat := _make_soft_foam_mat(Color(0.84, 0.96, 0.98), 0.76)
	var surf_quad := QuadMesh.new()
	surf_quad.size = Vector2(1.0, 1.0)
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var bx: float = side * (rx + 18.0)
		_add_craggy_rock(st, Vector3(bx, -26.0, 12.0 * side), 22.0, 19.0, 62.0, 1.4 + side * 2.1, basalt_dk, moss, 8)
		_add_craggy_rock(st, Vector3(bx + side * 22.0, -26.0, -14.0 * side), 15.0, 14.0, 44.0, 4.7 - side * 1.3, basalt_mid, basalt_dk, 7)
		# Soft translucent FBM surf foam rings feathering organically into the ocean at y = 0.28
		for s_cfg in [
			{"pos": Vector3(side * rx, 0.28, 0.0), "sz": 78.0},
			{"pos": Vector3(bx, 0.26, 12.0 * side), "sz": 56.0},
		]:
			var sm := MeshInstance3D.new()
			sm.mesh = surf_quad
			sm.material_override = foam_mat
			sm.position = s_cfg.pos
			sm.rotation.x = -PI * 0.5
			sm.scale = Vector3(float(s_cfg.sz), float(s_cfg.sz), 1.0)
			sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(sm)

	_commit_mesh(root, st, _vcol_mat(0.86, 0.06), "BasaltSeaArchMesh")

	# Clean hollow fly-through colliders (widened outward to cover pinnacles while keeping 106.5m x 82m clear center tunnel!)
	_add_box_col(root, Vector3(-rx - 8.0, arch_h * 0.45, 0.0), Vector3(44.0, arch_h * 1.05, 48.0))
	_add_box_col(root, Vector3(rx + 8.0, arch_h * 0.45, 0.0), Vector3(44.0, arch_h * 1.05, 48.0))
	_add_box_col(root, Vector3(0.0, arch_h + 10.0, 0.0), Vector3(span_w * 0.96, 20.0, 32.0))
	return root

# ==============================================================================
# #23 CASCADING TROPICAL CLIFFSIDE WATERFALL & PLUNGE POOL (ARCHIPELAGO FLAVOR #3)
# ==============================================================================
static func build_tropical_waterfall(
	parent: Node3D,
	top_pos: Vector3,
	bot_pos: Vector3,
	width: float = 36.0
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
	var drop_h := maxf(46.0, rel_top.y)
	var yaw_deg := rad_to_deg(atan2(-back_dir.x, -back_dir.z))

	# 1. Organic Asymmetric Basalt Cliff Cluster (8 overlapping craggy spires — ZERO brutalist boxes!)
	var st_rock := SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock_dk := Color(0.18, 0.18, 0.20)
	var rock_wet := Color(0.11, 0.13, 0.15)
	var moss := Color(0.13, 0.33, 0.12)

	var cliff_h := drop_h + 10.0
	var rock_cluster := [
		{"b": 50.0, "r": 0.0, "rx": width * 0.95, "rz": 34.0, "h": cliff_h + 4.0, "s": 1.1, "c": rock_wet},
		{"b": 38.0, "r": -width * 0.92, "rx": 34.0, "rz": 32.0, "h": cliff_h * 1.14, "s": 2.4, "c": rock_dk},
		{"b": 22.0, "r": -width * 1.38, "rx": 26.0, "rz": 24.0, "h": cliff_h * 0.72, "s": 3.8, "c": rock_wet},
		{"b": 56.0, "r": -width * 0.58, "rx": 30.0, "rz": 28.0, "h": cliff_h * 1.06, "s": 5.2, "c": rock_dk},
		{"b": 36.0, "r": width * 0.88, "rx": 32.0, "rz": 30.0, "h": cliff_h * 0.94, "s": 6.7, "c": rock_dk},
		{"b": 18.0, "r": width * 1.32, "rx": 24.0, "rz": 22.0, "h": cliff_h * 0.58, "s": 8.1, "c": rock_wet},
		{"b": 58.0, "r": width * 0.45, "rx": 28.0, "rz": 26.0, "h": cliff_h * 1.02, "s": 9.5, "c": rock_dk},
		{"b": 20.0, "r": width * 0.46, "rx": 18.0, "rz": 16.0, "h": cliff_h * 0.46, "s": 11.2, "c": rock_wet},
	]
	for rc in rock_cluster:
		var rpos: Vector3 = back_dir * float(rc.b) + right_dir * float(rc.r) + Vector3(0.0, -16.0, 0.0)
		_add_craggy_rock(st_rock, rpos, float(rc.rx), float(rc.rz), float(rc.h) + 16.0, float(rc.s), rc.c, moss, 8)

	# Irregular mossy basalt boulders framing the open-water turquoise plunge pool
	for bi in range(7):
		var ba := float(bi) * PI / 6.0 - PI * 0.5
		var bdir := (-back_dir * cos(ba) + right_dir * sin(ba)).normalized()
		var bpos := bdir * (width * 1.08 + 7.0 * sin(float(bi) * 2.1)) - back_dir * 8.0 + Vector3(0.0, -6.0, 0.0)
		_add_craggy_rock(st_rock, bpos, 11.0 + 3.0 * (bi % 2), 9.5 + 2.5 * (bi % 3), 11.0 + 5.0 * (bi % 2), float(bi) * 3.3, rock_wet, moss, 7)
	_commit_mesh(root, st_rock, _vcol_mat(0.86, 0.06), "WaterfallCliffMesh")

	# 2. Animated Staggered Multi-Chute WATERFALL_SHADER Cascade (natural staggered rock-ledge lips, no flat curtain!)
	var wf_mat := ShaderMaterial.new()
	wf_mat.shader = WATERFALL_SHADER
	wf_mat.set_shader_parameter("speed", 2.05)

	var ribbons := [
		{"off": -2.0, "w": width * 0.88, "lip_y": cliff_h - 4.0, "lip_b": 14.0, "bulge": 14.0},
		{"off": width * 0.48, "w": width * 0.40, "lip_y": cliff_h * 0.78, "lip_b": 11.0, "bulge": 10.0},
		{"off": -width * 0.46, "w": width * 0.34, "lip_y": cliff_h * 0.86, "lip_b": 12.0, "bulge": 9.5},
	]
	var st_wf := SurfaceTool.new()
	st_wf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 12
	for rb in ribbons:
		var roff: float = float(rb.off)
		var rw: float = float(rb.w) * 0.5
		var rbulge: float = float(rb.bulge)
		var lip_p := back_dir * float(rb.lip_b) + Vector3(0.0, float(rb.lip_y), 0.0) + right_dir * roff
		var splash_p := -back_dir * 14.0 + Vector3(0.0, 0.4, 0.0) + right_dir * (roff * 1.08)
		for ri in range(rows):
			var v0 := float(ri) / float(rows)
			var v1 := float(ri + 1) / float(rows)
			var c0 := lip_p.lerp(splash_p, v0) - back_dir * (sin(v0 * PI) * rbulge)
			var c1 := lip_p.lerp(splash_p, v1) - back_dir * (sin(v1 * PI) * rbulge)
			c0.y = lerpf(lip_p.y, splash_p.y, pow(v0, 1.38))
			c1.y = lerpf(lip_p.y, splash_p.y, pow(v1, 1.38))
			var w0 := lerpf(rw * 0.80, rw * 1.30, v0)
			var w1 := lerpf(rw * 0.80, rw * 1.30, v1)
			var l0 := c0 - right_dir * w0
			var r0 := c0 + right_dir * w0
			var l1 := c1 - right_dir * w1
			var r1 := c1 + right_dir * w1
			st_wf.set_uv(Vector2(0.0, v0)); st_wf.add_vertex(l0)
			st_wf.set_uv(Vector2(1.0, v0)); st_wf.add_vertex(r0)
			st_wf.set_uv(Vector2(1.0, v1)); st_wf.add_vertex(r1)
			st_wf.set_uv(Vector2(0.0, v0)); st_wf.add_vertex(l0)
			st_wf.set_uv(Vector2(1.0, v1)); st_wf.add_vertex(r1)
			st_wf.set_uv(Vector2(0.0, v1)); st_wf.add_vertex(l1)
	var wf_mi := MeshInstance3D.new()
	wf_mi.name = "WaterfallRibbonMesh"
	wf_mi.mesh = st_wf.commit()
	wf_mi.material_override = wf_mat
	wf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wf_mi)

	# 3. Soft Radial-Alpha Turquoise Plunge Pool + Volumetric FBM Splash Mist + Cliff Collider
	_add_box_col(root, back_dir * 40.0 + Vector3(0.0, cliff_h * 0.45, 0.0), Vector3(width * 2.4, cliff_h, 66.0), deg_to_rad(yaw_deg))
	var pool_mi := MeshInstance3D.new()
	var pool_quad := QuadMesh.new()
	pool_quad.size = Vector2(width * 2.8, width * 2.5)
	pool_mi.mesh = pool_quad
	pool_mi.position = -back_dir * 16.0 + Vector3(0.0, 0.30, 0.0)
	pool_mi.rotation.x = -PI * 0.5
	pool_mi.material_override = _make_soft_foam_mat(Color(0.52, 0.94, 0.98), 0.80)
	pool_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pool_mi)

	var mist_quad := QuadMesh.new()
	mist_quad.size = Vector2(1.0, 1.0)
	var mist_smat := ShaderMaterial.new()
	mist_smat.shader = SMOKE_PUFF_SHADER
	mist_smat.set_shader_parameter("lit_color", Color(0.95, 0.99, 1.0, 0.44))
	mist_smat.set_shader_parameter("shadow_color", Color(0.74, 0.88, 0.94, 0.40))
	for mi in range(6):
		var mp := MeshInstance3D.new()
		mp.mesh = mist_quad
		mp.material_override = mist_smat
		var spread := (float(mi) - 2.5) * (width * 0.28)
		mp.position = -back_dir * (16.0 + float(mi % 2) * 10.0) + right_dir * spread + Vector3(0.0, 14.0 + float(mi % 3) * 8.0, 0.0)
		var ms := 38.0 + float(mi % 3) * 14.0
		mp.scale = Vector3(ms, ms * 0.85, ms)
		mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mp)
	return root

# ==============================================================================
# #24 HALF-SUBMERGED WWII BATTLESHIP / CRUISER WRECK (ARCHIPELAGO FLAVOR #4)
# ==============================================================================
static func build_battleship_wreck(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "BattleshipWreck"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	# Listing & stern-down hull transform (19 deg starboard roll + 5.5 deg pitch so stern sits half-submerged, bow proud!)
	var hull_root := Node3D.new()
	hull_root.name = "WreckHullRoot"
	hull_root.position = Vector3(0.0, -1.2, 0.0)
	hull_root.rotation_degrees = Vector3(5.5, 0.0, 19.0)
	root.add_child(hull_root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hull_grey := Color(0.32, 0.35, 0.37)
	var hull_rust := Color(0.46, 0.22, 0.12)
	var hull_dk := Color(0.24, 0.14, 0.10)
	var deck_teak := Color(0.42, 0.34, 0.24)
	var super_grey := Color(0.40, 0.43, 0.45)
	var gun_metal := Color(0.22, 0.24, 0.26)

	# 1. 142m Flared Armored Battleship Hull with realistic horizontal waterline rust/antifouling belt
	var hull_sections := [
		{"z": -72.0, "w": 2.2, "h": 13.5},
		{"z": -56.0, "w": 11.5, "h": 13.0},
		{"z": -28.0, "w": 21.0, "h": 12.2},
		{"z": 12.0, "w": 22.0, "h": 11.8},
		{"z": 46.0, "w": 17.0, "h": 11.2},
		{"z": 70.0, "w": 8.5, "h": 10.6},
	]
	var belt_rust := hull_rust.lerp(hull_dk, 0.35)
	var y_wl := 1.6
	var yb := -14.0
	for i in range(hull_sections.size() - 1):
		var s0: Dictionary = hull_sections[i]
		var s1: Dictionary = hull_sections[i + 1]
		var z0: float = float(s0.z); var z1: float = float(s1.z)
		var w0: float = float(s0.w) * 0.5; var w1: float = float(s1.w) * 0.5
		var y0: float = float(s0.h) - 6.0; var y1: float = float(s1.h) - 6.0
		var col_up: Color = hull_grey.darkened(0.025 * float(i))
		var col_lo: Color = belt_rust.darkened(0.02 * float(i))
		var w0_wl := w0 * 0.94; var w1_wl := w1 * 0.94
		var w0_b := w0 * 0.78; var w1_b := w1 * 0.78
		# Teak/weathered steel deck
		_add_quad(st, Vector3(-w0, y0, z0), Vector3(w0, y0, z0), Vector3(w1, y1, z1), Vector3(-w1, y1, z1), deck_teak if (i % 2 == 0) else hull_rust.lerp(deck_teak, 0.55))
		# Port upper grey freeboard + lower rusted waterline belt
		_add_quad(st, Vector3(-w0_wl, y_wl, z0), Vector3(-w0, y0, z0), Vector3(-w1, y1, z1), Vector3(-w1_wl, y_wl, z1), col_up)
		_add_quad(st, Vector3(-w0_b, yb, z0), Vector3(-w0_wl, y_wl, z0), Vector3(-w1_wl, y_wl, z1), Vector3(-w1_b, yb, z1), col_lo)
		# Starboard upper grey freeboard + lower rusted waterline belt
		_add_quad(st, Vector3(w0, y0, z0), Vector3(w0_wl, y_wl, z0), Vector3(w1_wl, y_wl, z1), Vector3(w1, y1, z1), col_up.darkened(0.06))
		_add_quad(st, Vector3(w0_wl, y_wl, z0), Vector3(w0_b, yb, z0), Vector3(w1_b, yb, z1), Vector3(w1_wl, y_wl, z1), col_lo.darkened(0.06))
	# Weathered naval-grey transom stern cap
	_add_quad(st, Vector3(-4.25, 4.6, 70.0), Vector3(4.25, 4.6, 70.0), Vector3(3.3, yb, 70.0), Vector3(-3.3, yb, 70.0), hull_grey.darkened(0.15))

	# 2. Fractured Bridge Pagoda Superstructure & Listing Funnel
	_add_box(st, _xf(Vector3(0.0, 10.5, -4.0)), Vector3(13.5, 9.0, 26.0), super_grey, hull_rust)
	_add_box(st, _xf(Vector3(0.0, 18.0, -9.0), Vector3(0.0, 0.0, 4.0)), Vector3(9.5, 7.5, 13.0), super_grey, hull_rust)
	_add_box(st, _xf(Vector3(0.0, 23.2, -10.5), Vector3(0.0, 0.0, 6.0)), Vector3(12.5, 2.8, 5.2), hull_grey, hull_rust) # Bridge wings
	# Rusted raked funnel smokestack
	_add_cyl(st, _xf(Vector3(0.0, 17.5, 12.0), Vector3(12.0, 0.0, 5.0)), 3.8, 3.3, 14.5, 12, hull_rust, true, true)
	_add_cyl(st, _xf(Vector3(0.0, 24.4, 13.5), Vector3(12.0, 0.0, 5.0)), 3.4, 3.4, 2.2, 12, gun_metal, true, true)
	# Leaning broken tripod foremast
	var mast_top := Vector3(1.8, 38.0, -7.0)
	_add_beam(st, Vector3(0.0, 21.0, -10.0), mast_top, 0.72, hull_rust)
	_add_beam(st, Vector3(-3.2, 20.5, -5.0), mast_top, 0.52, super_grey)
	_add_beam(st, Vector3(3.2, 20.5, -5.0), mast_top, 0.52, super_grey)
	_add_beam(st, mast_top + Vector3(-5.8, -5.5, 0.0), mast_top + Vector3(5.8, -4.2, 0.0), 0.36, hull_rust) # Cross yardarm

	# 3. Forward Twin Main Gun Turrets (Turret B twisted askew with jagged elevated barrels!) + Aft Turret
	var turrets := [
		{"pos": Vector3(0.0, 8.8, -42.0), "yaw": -14.0, "elev": 18.0, "dir": -1.0},
		{"pos": Vector3(0.0, 11.4, -27.0), "yaw": 34.0, "elev": 28.0, "dir": -1.0},
		{"pos": Vector3(0.0, 7.6, 38.0), "yaw": -22.0, "elev": 12.0, "dir": 1.0},
	]
	for t_cfg in turrets:
		var tp: Vector3 = t_cfg.pos
		var tyaw: float = float(t_cfg.yaw)
		var telev: float = float(t_cfg.elev)
		var tdir: float = float(t_cfg.dir)
		var t_xf := _xf(tp, Vector3(0.0, tyaw, 0.0))
		_add_cyl(st, _xf(tp + Vector3(0.0, -1.6, 0.0)), 4.6, 4.6, 2.8, 12, hull_grey, true)
		_add_box(st, t_xf, Vector3(8.2, 3.6, 9.6), super_grey, hull_rust)
		for bx in [-2.1, 0.0, 2.1]:
			var b_start := t_xf * Vector3(float(bx), 0.3, tdir * 4.2)
			var b_end := t_xf * Vector3(float(bx), 0.3 + sin(deg_to_rad(telev)) * 13.5, tdir * (4.2 + cos(deg_to_rad(telev)) * 13.5))
			_add_beam(st, b_start, b_end, 0.44, gun_metal)

	_commit_mesh(hull_root, st, _vcol_mat(0.76, 0.34), "BattleshipWreckMesh")

	# 4. Turquoise Reef Shoal & Soft Whitewater Surf Collar hugging the grounded hull at y = 0.28
	var foam_mat := _make_soft_foam_mat(Color(0.56, 0.92, 0.94), 0.72)
	var surf_quad := QuadMesh.new()
	surf_quad.size = Vector2(1.0, 1.0)
	for s_z in [-44.0, 0.0, 42.0]:
		var sm := MeshInstance3D.new()
		sm.mesh = surf_quad
		sm.material_override = foam_mat
		sm.position = Vector3(4.0, 0.28, float(s_z))
		sm.rotation.x = -PI * 0.5
		sm.scale = Vector3(54.0, 68.0, 1.0)
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(sm)

	# Accurate hull & superstructure colliders
	_add_box_col(hull_root, Vector3(0.0, 4.0, 0.0), Vector3(22.0, 14.0, 138.0))
	_add_box_col(hull_root, Vector3(0.0, 22.0, -4.0), Vector3(13.0, 28.0, 32.0))
	return root

# ==============================================================================
# #25 HEADLAND STRIPED LIGHTHOUSE WITH ROTATING BEACON (ARCHIPELAGO FLAVOR #5)
# ==============================================================================
static func build_coastal_lighthouse(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "CoastalLighthouse"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var basalt := Color(0.20, 0.20, 0.22)
	var moss := Color(0.14, 0.34, 0.13)
	var conc := Color(0.62, 0.63, 0.60)
	var stripe_w := Color(0.95, 0.96, 0.97)
	var stripe_r := Color(0.86, 0.18, 0.14)
	var iron_dk := Color(0.14, 0.16, 0.18)
	var glass := Color(0.18, 0.44, 0.58)
	var roof_red := Color(0.68, 0.20, 0.16)

	# 1. Sculpted volcanic basalt promontory base + circular masonry plinth (zero floating corners!)
	_add_craggy_rock(st, Vector3(0.0, -28.0, 0.0), 34.0, 32.0, 31.0, 1.7, basalt, moss, 9)
	_add_craggy_rock(st, Vector3(16.0, -28.0, -8.0), 22.0, 20.0, 27.0, 4.2, basalt, moss, 8)
	_add_cyl(st, _xf(Vector3(0.0, -8.0, 0.0)), 14.5, 12.2, 24.0, 16, conc, true, true)

	# 2. Tall 46m Tapered Red-and-White Striped Lighthouse Tower (6 bold alternating bands!)
	var tower_y0 := 4.0
	var bands := 6
	var band_h := 7.2
	for bi in range(bands):
		var t0 := float(bi) / float(bands)
		var t1 := float(bi + 1) / float(bands)
		var r0 := lerpf(6.8, 3.9, t0)
		var r1 := lerpf(6.8, 3.9, t1)
		var cy := tower_y0 + (float(bi) + 0.5) * band_h
		var bcol := stripe_w if (bi % 2 == 0) else stripe_r
		_add_cyl(st, _xf(Vector3(0.0, cy, 0.0)), r0, r1, band_h + 0.08, 18, bcol, true, true)

	# Cantilevered black iron gallery deck, railing ring, lantern pillars & red cupola dome
	var gal_y := tower_y0 + float(bands) * band_h
	_add_cyl(st, _xf(Vector3(0.0, gal_y + 0.9, 0.0)), 5.8, 5.8, 1.8, 18, iron_dk, true, true)
	for ri in range(12):
		var a0 := float(ri) * TAU / 12.0
		var a1 := float(ri + 1) * TAU / 12.0
		_add_beam(st, Vector3(cos(a0) * 5.5, gal_y + 1.8, sin(a0) * 5.5), Vector3(cos(a0) * 5.5, gal_y + 3.6, sin(a0) * 5.5), 0.22, iron_dk)
		_add_beam(st, Vector3(cos(a0) * 5.5, gal_y + 3.6, sin(a0) * 5.5), Vector3(cos(a1) * 5.5, gal_y + 3.6, sin(a1) * 5.5), 0.22, iron_dk)
	# Open iron mullion cage framing the glowing lantern room + cupola cap + lightning finial
	for mi in range(8):
		var ma := float(mi) * TAU / 8.0
		_add_beam(st, Vector3(cos(ma) * 3.65, gal_y + 1.8, sin(ma) * 3.65), Vector3(cos(ma) * 3.65, gal_y + 7.9, sin(ma) * 3.65), 0.18, iron_dk)
	_add_dome(st, _xf(Vector3(0.0, gal_y + 7.8, 0.0)), 3.9, 4.2, 6, 14, stripe_r)
	_add_cyl(st, _xf(Vector3(0.0, gal_y + 13.5, 0.0)), 0.35, 0.14, 3.6, 8, iron_dk, true, true)

	# 3. Whitewashed Keeper's Cottage with Pitched Red Roof tucked beside tower
	var cx := 14.0
	var cz := -4.0
	_add_frustum(st, _xf(Vector3(cx, -18.0, cz)), Vector2(20.0, 15.0), Vector2(16.0, 12.0), 22.0, conc, conc)
	_add_box(st, _xf(Vector3(cx, 7.2, cz)), Vector3(13.5, 6.4, 9.5), stripe_w, conc)
	_add_frustum(st, _xf(Vector3(cx, 10.4, cz)), Vector2(14.8, 10.8), Vector2(13.2, 1.4), 4.2, roof_red, roof_red.darkened(0.1))
	_add_box(st, _xf(Vector3(cx - 2.8, 7.6, cz + 4.9)), Vector3(2.4, 2.2, 0.4), glass)
	_add_box(st, _xf(Vector3(cx + 2.8, 7.6, cz + 4.9)), Vector3(2.4, 2.2, 0.4), glass)

	_commit_mesh(root, st, _vcol_mat(0.54, 0.18), "CoastalLighthouseMesh")

	# 4. Glowing Incandescent Lantern Cylinder (visible through iron mullions!) + Rotating Volumetric Light Beams
	var lantern_y := gal_y + 4.85
	var core_mi := MeshInstance3D.new()
	var core_cyl := CylinderMesh.new()
	core_cyl.top_radius = 3.25
	core_cyl.bottom_radius = 3.25
	core_cyl.height = 5.6
	core_cyl.radial_segments = 16
	core_mi.mesh = core_cyl
	core_mi.position = Vector3(0.0, lantern_y, 0.0)
	core_mi.material_override = _emissive_mat(Color(1.0, 0.94, 0.72), 5.0)
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core_mi)

	var rotor := Node3D.new()
	rotor.name = "LighthouseBeaconRotor"
	rotor.position = Vector3(0.0, lantern_y, 0.0)
	var rot_script := GDScript.new()
	rot_script.source_code = "extends Node3D\nfunc _process(delta: float) -> void:\n\trotation.y += delta * 0.55\n"
	rot_script.reload()
	rotor.set_script(rot_script)
	root.add_child(rotor)

	var beam_sh := Shader.new()
	beam_sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 beam_color : source_color = vec4(1.0, 0.94, 0.68, 0.28);
varying float v_along;
void vertex() {
	// bottom (-39.0) = near lantern (1.0), top (+39.0) = far wide end (0.0)
	v_along = clamp((39.0 - VERTEX.y) / 78.0, 0.0, 1.0);
}
void fragment() {
	float fade = pow(v_along, 2.2) * smoothstep(0.0, 0.18, v_along);
	float fresnel = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.75);
	float a = clamp(fade * fresnel * beam_color.a, 0.0, 0.36);
	ALBEDO = beam_color.rgb * (1.1 + v_along * 0.9);
	ALPHA = a;
}
"""
	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = beam_sh
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 11.5
	beam_mesh.bottom_radius = 1.4
	beam_mesh.height = 78.0
	beam_mesh.radial_segments = 24
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	for dir_s in [-1.0, 1.0]:
		var d: float = float(dir_s)
		var bm := MeshInstance3D.new()
		bm.mesh = beam_mesh
		bm.material_override = beam_mat
		bm.position = Vector3(0.0, 0.0, d * 40.5)
		bm.rotation.x = d * PI * 0.5
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rotor.add_child(bm)

	# Tight tower + cottage colliders
	_add_box_col(root, Vector3(0.0, 26.0, 0.0), Vector3(13.0, 62.0, 13.0))
	_add_box_col(root, Vector3(cx, 6.0, cz), Vector3(15.0, 14.0, 11.0))
	return root

# ==============================================================================
# #26 SHELTERED BAY HARBOR PIER, CRANES & OVERWATER DOCKS (ARCHIPELAGO FLAVOR #6)
# ==============================================================================
static func build_harbor_pier_complex(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "HarborPierComplex"
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var conc := Color(0.56, 0.58, 0.57)
	var conc_dk := Color(0.34, 0.36, 0.37)
	var timber := Color(0.46, 0.34, 0.22)
	var piling := Color(0.22, 0.18, 0.15)
	var crane_yel := Color(0.94, 0.72, 0.12)
	var crane_red := Color(0.82, 0.22, 0.16)
	var shed_wall := Color(0.44, 0.48, 0.52)
	var shed_roof := Color(0.28, 0.34, 0.40)
	var boat_w := Color(0.92, 0.94, 0.96)
	var boat_hull := Color(0.20, 0.28, 0.36)
	var cont_cols := [
		Color(0.78, 0.22, 0.18),
		Color(0.18, 0.40, 0.68),
		Color(0.88, 0.66, 0.14),
		Color(0.18, 0.54, 0.46),
		Color(0.66, 0.28, 0.20),
	]

	# 1. Heavy Concrete Seawall Quay Apron anchored into shore (-Z is landward, +Z extends into open bay water)
	_add_box(st, _xf(Vector3(0.0, -5.0, -24.0)), Vector3(132.0, 17.5, 48.0), conc_dk, conc)

	# 2. Two Long Overwater Finger Piers (+Z) supported on dark timber/concrete pilings
	var pier_xs := [-34.0, 26.0]
	for px_v in pier_xs:
		var px: float = float(px_v)
		_add_box(st, _xf(Vector3(px, 3.0, 50.0)), Vector3(18.0, 1.8, 102.0), conc_dk, timber)
		for pz in range(8, 100, 14):
			for sx in [-7.2, 0.0, 7.2]:
				_add_cyl(st, _xf(Vector3(px + float(sx), -4.5, float(pz))), 0.85, 0.85, 15.0, 8, piling, true)
		# Mooring bollards along pier edges
		for bz in range(12, 98, 18):
			_add_cyl(st, _xf(Vector3(px - 7.8, 4.4, float(bz))), 0.65, 0.55, 1.2, 8, crane_yel, true, true)
			_add_cyl(st, _xf(Vector3(px + 7.8, 4.4, float(bz))), 0.65, 0.55, 1.2, 8, crane_yel, true, true)

	# 3. Harbor Logistics Warehouse on West Quay Apron
	_add_box(st, _xf(Vector3(-34.0, 10.2, -30.0)), Vector3(44.0, 13.0, 24.0), shed_wall, shed_roof)
	_add_frustum(st, _xf(Vector3(-34.0, 16.7, -30.0)), Vector2(45.5, 25.5), Vector2(44.0, 4.0), 4.6, shed_roof, shed_roof.lightened(0.08))

	# 4. Colorful Shipping Container Stacks on East & Center Quay Apron
	var stacks := [
		{"x": 4.0, "z": -20.0, "h": 3},
		{"x": 16.0, "z": -20.0, "h": 2},
		{"x": 28.0, "z": -20.0, "h": 3},
		{"x": 44.0, "z": -22.0, "h": 2},
		{"x": 4.0, "z": -34.0, "h": 2},
		{"x": 16.0, "z": -34.0, "h": 3},
		{"x": 44.0, "z": -34.0, "h": 2},
	]
	for si in range(stacks.size()):
		var sk: Dictionary = stacks[si]
		var sx: float = float(sk.x)
		var sz: float = float(sk.z)
		var sh: int = int(sk.h)
		for lvl in range(sh):
			var c_col: Color = cont_cols[(si + lvl * 2) % cont_cols.size()]
			_add_box(st, _xf(Vector3(sx, 5.5 + float(lvl) * 3.6, sz)), Vector3(9.6, 3.4, 11.5), c_col, c_col.lightened(0.08))

	# 5. Two Yellow-and-Red Harbor Gantry Cranes standing on the finger piers
	for ci in range(2):
		var cx: float = float(pier_xs[ci])
		var cz: float = 28.0 + float(ci) * 34.0
		var side_reach: float = 1.0 if ci == 0 else -1.0
		# Portal legs
		for lx in [-6.5, 6.5]:
			for lz in [-5.5, 5.5]:
				_add_beam(st, Vector3(cx + float(lx), 3.8, cz + float(lz)), Vector3(cx + float(lx) * 0.72, 24.0, cz + float(lz) * 0.72), 0.75, crane_yel)
		# Upper gantry deck & operator cab
		_add_box(st, _xf(Vector3(cx, 25.0, cz)), Vector3(11.0, 2.8, 10.0), crane_red, crane_yel)
		_add_box(st, _xf(Vector3(cx + side_reach * 5.0, 21.8, cz)), Vector3(3.6, 3.4, 3.8), boat_w, crane_red)
		# Long outreach crane boom + apex tie-back cables
		var apex := Vector3(cx, 37.5, cz)
		var tip_out := Vector3(cx + side_reach * 26.0, 29.0, cz)
		var tip_back := Vector3(cx - side_reach * 14.0, 26.0, cz)
		_add_beam(st, Vector3(cx, 25.8, cz), apex, 0.85, crane_red)
		_add_beam(st, tip_back, tip_out, 1.05, crane_yel)
		_add_beam(st, apex, tip_out, 0.32, conc_dk)
		_add_beam(st, apex, tip_back, 0.32, conc_dk)

	# 6. Three Moored Coastal Patrol Boats / Harbor Tugs alongside the piers
	var boats := [
		{"x": -16.0, "z": 58.0, "rot": 0.05},
		{"x": -52.0, "z": 42.0, "rot": -0.06},
		{"x": 44.0, "z": 66.0, "rot": 0.04},
	]
	for b in boats:
		var bxf := _xf(Vector3(float(b.x), 1.4, float(b.z)), Vector3(0.0, rad_to_deg(float(b.rot)), 0.0))
		_add_frustum(st, bxf * _xf(Vector3(0.0, -1.6, 0.0)), Vector2(7.6, 22.0), Vector2(9.2, 26.0), 3.6, boat_hull, conc)
		_add_box(st, bxf * _xf(Vector3(0.0, 4.2, -2.5)), Vector3(5.6, 4.2, 9.5), boat_w, crane_red)
		_add_beam(st, bxf * Vector3(0.0, 6.2, -3.5), bxf * Vector3(0.0, 12.5, -2.2), 0.28, conc_dk)

	# 7. Slender Dark-Iron Dock Lamp Posts along outer pier edges (supporting emissive floodlight globes!)
	var lamp_positions: Array = []
	for pi_idx in range(pier_xs.size()):
		var px: float = float(pier_xs[pi_idx])
		var lx: float = px + (-7.8 if pi_idx == 0 else 7.8)
		for lz in [18.0, 54.0, 90.0]:
			_add_cyl(st, _xf(Vector3(lx, 6.4, float(lz))), 0.22, 0.16, 5.2, 6, conc_dk, true, true)
			lamp_positions.append(Vector3(lx, 9.1, float(lz)))

	_commit_mesh(root, st, _vcol_mat(0.62, 0.22), "HarborPierComplexMesh")

	# Warm harbor dock floodlight globes mounted cleanly atop each pier lamp post
	var lamp_mat := _emissive_mat(Color(1.0, 0.86, 0.56), 4.2)
	var lamp_sp := SphereMesh.new()
	lamp_sp.radius = 0.48
	lamp_sp.height = 0.96
	for lpos in lamp_positions:
		var lm := MeshInstance3D.new()
		lm.mesh = lamp_sp
		lm.material_override = lamp_mat
		lm.position = lpos
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lm)

	# Tight per-element colliders (quay, warehouse, shipping container yard, cranes, piers)
	_add_box_col(root, Vector3(0.0, -2.0, -24.0), Vector3(132.0, 14.0, 48.0))
	_add_box_col(root, Vector3(-34.0, 11.0, -30.0), Vector3(45.0, 18.0, 25.0))
	_add_box_col(root, Vector3(24.0, 9.5, -27.0), Vector3(52.0, 11.0, 28.0))
	for ci in range(2):
		var px: float = float(pier_xs[ci])
		_add_box_col(root, Vector3(px, 1.5, 50.0), Vector3(18.0, 6.0, 102.0))
		_add_box_col(root, Vector3(px, 19.0, 28.0 + float(ci) * 34.0), Vector3(16.0, 34.0, 12.0))
	return root
