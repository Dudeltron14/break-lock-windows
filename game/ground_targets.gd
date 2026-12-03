class_name GroundTargetModels
extends RefCounted

# ==============================================================================
# HIGH-DETAIL PROCEDURAL PBR 3D GROUND TARGET LIBRARY (game/ground_targets.gd)
# ------------------------------------------------------------------------------
# Single-surface vertex-colored ArrayMeshes (1 draw call per model, MultiMesh-ready)
# Built for crisp readability both up close and from 1,500+ FT in Bomber View.
#
# Target Catalog:
#   - "sam_site"       : Mobile SAM Launcher + Radar Mast (~18m x 10m x 11m)
#   - "fuel_depot"     : Fuel Storage & Ammo Compound     (~36m x 26m x 11m)
#   - "command_bunker" : Fortified Concrete Command Post  (~26m x 22m x 10m)
#   - "naval_frigate"  : Stealth Guided-Missile Frigate   (~68m x 14m x 19m)
# ==============================================================================

const CATALOG := {
	"sam_site": {
		"label": "MOBILE SAM / RADAR SITE",
		"domain": "land",
		"footprint": Vector3(18.0, 10.5, 11.0),
		"max_hp": 120.0,
		"points": 250,
	},
	"fuel_depot": {
		"label": "FUEL & AMMO DEPOT",
		"domain": "land",
		"footprint": Vector3(36.0, 11.0, 26.0),
		"max_hp": 180.0,
		"points": 300,
	},
	"command_bunker": {
		"label": "FORTIFIED COMMAND BUNKER",
		"domain": "land",
		"footprint": Vector3(26.0, 10.5, 22.0),
		"max_hp": 240.0,
		"points": 350,
	},
	"naval_frigate": {
		"label": "GUIDED-MISSILE FRIGATE",
		"domain": "water",
		"footprint": Vector3(14.0, 19.0, 68.0),
		"max_hp": 320.0,
		"points": 450,
	},
}

static var _mesh_cache: Dictionary = {}
static var _shared_mat: StandardMaterial3D = null
static var _wreck_mat: StandardMaterial3D = null

static func get_catalog() -> Dictionary:
	return CATALOG

static func get_material(destroyed: bool = false) -> StandardMaterial3D:
	if _shared_mat == null:
		_shared_mat = StandardMaterial3D.new()
		_shared_mat.vertex_color_use_as_albedo = true
		_shared_mat.roughness = 0.62
		_shared_mat.metallic = 0.24
		_shared_mat.cull_mode = BaseMaterial3D.CULL_BACK
	if _wreck_mat == null:
		_wreck_mat = StandardMaterial3D.new()
		_wreck_mat.vertex_color_use_as_albedo = true
		_wreck_mat.roughness = 0.90
		_wreck_mat.metallic = 0.12
		_wreck_mat.cull_mode = BaseMaterial3D.CULL_BACK
	return _wreck_mat if destroyed else _shared_mat

static func get_mesh(kind: String, destroyed: bool = false) -> ArrayMesh:
	var key := "%s_%s" % [kind, "wreck" if destroyed else "intact"]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mesh: ArrayMesh
	match kind:
		"sam_site":
			mesh = _build_sam_site(destroyed)
		"fuel_depot":
			mesh = _build_fuel_depot(destroyed)
		"command_bunker":
			mesh = _build_command_bunker(destroyed)
		"naval_frigate":
			mesh = _build_naval_frigate(destroyed)
		_:
			push_warning("Unknown ground target kind: %s" % kind)
			mesh = _build_command_bunker(destroyed)
	_mesh_cache[key] = mesh
	return mesh

static func create_instance(kind: String, destroyed: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "GroundTarget_%s" % kind
	var mi := MeshInstance3D.new()
	mi.name = "BodyMesh"
	mi.mesh = get_mesh(kind, destroyed)
	mi.material_override = get_material(destroyed)
	root.add_child(mi)
	return root

static func get_triangle_count(kind: String, destroyed: bool = false) -> int:
	var m := get_mesh(kind, destroyed)
	if m == null or m.get_surface_count() == 0:
		return 0
	var arrays := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices = arrays[Mesh.ARRAY_INDEX]
	if indices != null and indices.size() > 0:
		return int(indices.size() / 3)
	return int(verts.size() / 3)

# ==============================================================================
# LOW-LEVEL GEOMETRY PRIMITIVES
# ==============================================================================

static func _tone(col: Color, destroyed: bool) -> Color:
	if not destroyed:
		return col
	var lum := col.r * 0.299 + col.g * 0.587 + col.b * 0.114
	var charred := Color(lum * 0.34, lum * 0.31, lum * 0.28, 1.0)
	return charred.darkened(0.28)

static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	# Godot 4 front-face winding is CLOCKWISE viewed from outside -> outward normal is (c - a) x (b - a)
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_add_tri(st, a, b, c, col)
	_add_tri(st, a, c, d, col)

static func _add_box(st: SurfaceTool, xform: Transform3D, size: Vector3, col: Color, top_col: Color = Color(-1, 0, 0)) -> void:
	var h := size * 0.5
	var p := [
		xform * Vector3(-h.x, -h.y, -h.z),
		xform * Vector3( h.x, -h.y, -h.z),
		xform * Vector3( h.x, -h.y,  h.z),
		xform * Vector3(-h.x, -h.y,  h.z),
		xform * Vector3(-h.x,  h.y, -h.z),
		xform * Vector3( h.x,  h.y, -h.z),
		xform * Vector3( h.x,  h.y,  h.z),
		xform * Vector3(-h.x,  h.y,  h.z),
	]
	var tc := top_col if top_col.r >= 0.0 else col.lightened(0.06)
	var sc := col.darkened(0.05)
	_add_quad(st, p[4], p[5], p[6], p[7], tc)
	_add_quad(st, p[3], p[2], p[1], p[0], col.darkened(0.18))
	_add_quad(st, p[3], p[7], p[6], p[2], col)
	_add_quad(st, p[1], p[5], p[4], p[0], col)
	_add_quad(st, p[2], p[6], p[5], p[1], sc)
	_add_quad(st, p[0], p[4], p[7], p[3], sc)

static func _add_frustum_box(st: SurfaceTool, xform: Transform3D, bot_size: Vector2, top_size: Vector2, height: float, col: Color, top_col: Color = Color(-1, 0, 0)) -> void:
	var bx := bot_size.x * 0.5
	var bz := bot_size.y * 0.5
	var tx := top_size.x * 0.5
	var tz := top_size.y * 0.5
	var p := [
		xform * Vector3(-bx, 0.0, -bz),
		xform * Vector3( bx, 0.0, -bz),
		xform * Vector3( bx, 0.0,  bz),
		xform * Vector3(-bx, 0.0,  bz),
		xform * Vector3(-tx, height, -tz),
		xform * Vector3( tx, height, -tz),
		xform * Vector3( tx, height,  tz),
		xform * Vector3(-tx, height,  tz),
	]
	var tc := top_col if top_col.r >= 0.0 else col.lightened(0.07)
	var sc := col.darkened(0.06)
	_add_quad(st, p[4], p[5], p[6], p[7], tc)
	_add_quad(st, p[3], p[2], p[1], p[0], col.darkened(0.2))
	_add_quad(st, p[3], p[7], p[6], p[2], col)
	_add_quad(st, p[1], p[5], p[4], p[0], col)
	_add_quad(st, p[2], p[6], p[5], p[1], sc)
	_add_quad(st, p[0], p[4], p[7], p[3], sc)

static func _add_cylinder(st: SurfaceTool, xform: Transform3D, r_bot: float, r_top: float, height: float, segs: int, col: Color, cap_top: bool = true, cap_bot: bool = false) -> void:
	var half_h := height * 0.5
	var top_center := xform * Vector3(0.0, half_h, 0.0)
	var bot_center := xform * Vector3(0.0, -half_h, 0.0)
	var top_col := col.lightened(0.08)
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := xform * Vector3(cos(a0) * r_bot, -half_h, sin(a0) * r_bot)
		var b1 := xform * Vector3(cos(a1) * r_bot, -half_h, sin(a1) * r_bot)
		var t0 := xform * Vector3(cos(a0) * r_top,  half_h, sin(a0) * r_top)
		var t1 := xform * Vector3(cos(a1) * r_top,  half_h, sin(a1) * r_top)
		_add_quad(st, b0, b1, t1, t0, col)
		if cap_top and r_top > 0.001:
			_add_tri(st, top_center, t0, t1, top_col)
		if cap_bot and r_bot > 0.001:
			_add_tri(st, bot_center, b1, b0, col.darkened(0.2))

static func _add_dome(st: SurfaceTool, xform: Transform3D, radius: float, height: float, lat_segs: int, lon_segs: int, col: Color) -> void:
	for la in range(lat_segs):
		var p0 := (PI * 0.5) * float(la) / float(lat_segs)
		var p1 := (PI * 0.5) * float(la + 1) / float(lat_segs)
		var r0 := cos(p0) * radius
		var y0 := sin(p0) * height
		var r1 := cos(p1) * radius
		var y1 := sin(p1) * height
		var c_band := col.lightened(0.06 * float(la) / float(lat_segs))
		for lo in range(lon_segs):
			var a0 := TAU * float(lo) / float(lon_segs)
			var a1 := TAU * float(lo + 1) / float(lon_segs)
			var v00 := xform * Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var v10 := xform * Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var v01 := xform * Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var v11 := xform * Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			if la == lat_segs - 1:
				_add_tri(st, v00, v10, v01, c_band)
			else:
				_add_quad(st, v00, v10, v11, v01, c_band)

static func _add_beam(st: SurfaceTool, p0: Vector3, p1: Vector3, thickness: float, col: Color) -> void:
	var diff := p1 - p0
	var length := diff.length()
	if length < 0.001:
		return
	var mid := (p0 + p1) * 0.5
	var up := diff / length
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var right := up.cross(ref).normalized()
	var fwd := right.cross(up).normalized()
	var b := Basis(right, up, fwd)
	_add_box(st, Transform3D(b, mid), Vector3(thickness, length, thickness), col)

static func _add_flat_ring(st: SurfaceTool, xform: Transform3D, r_in: float, r_out: float, segs: int, col: Color) -> void:
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var i0 := xform * Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var i1 := xform * Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var o0 := xform * Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var o1 := xform * Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		_add_quad(st, i0, o0, o1, i1, col)

static func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	return Transform3D(b, pos)

# ==============================================================================
# 1. MOBILE SAM / RADAR SITE ("sam_site")
# Revetted concrete pad + 8x8 TEL with detailed cab/wheels/hydraulics/canisters
# + companion radar truck with lattice mast & parabolic phased-array dish
# ==============================================================================
static func _build_sam_site(destroyed: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pad_col := _tone(Color(0.42, 0.43, 0.40), destroyed)
	var concrete_rim := _tone(Color(0.52, 0.52, 0.49), destroyed)
	var olive := _tone(Color(0.32, 0.38, 0.25), destroyed)
	var olive_dark := _tone(Color(0.22, 0.27, 0.18), destroyed)
	var steel := _tone(Color(0.24, 0.26, 0.29), destroyed)
	var steel_lt := _tone(Color(0.48, 0.50, 0.52), destroyed)
	var tire := _tone(Color(0.10, 0.10, 0.11), destroyed)
	var tube_col := _tone(Color(0.46, 0.50, 0.37), destroyed)
	var cap_col := _tone(Color(0.78, 0.20, 0.15), destroyed)
	var hazard_yel := _tone(Color(0.90, 0.74, 0.16), destroyed)
	var dish_col := _tone(Color(0.80, 0.82, 0.78), destroyed)
	var glass := _tone(Color(0.12, 0.22, 0.28), destroyed)
	var sandbag := _tone(Color(0.56, 0.50, 0.36), destroyed)

	# Beveled concrete firing pad + yellow perimeter safety stripes
	_add_frustum_box(st, _xf(Vector3(0.0, 0.0, 0.0)), Vector2(18.6, 12.0), Vector2(17.2, 10.6), 0.50, pad_col)
	if not destroyed:
		for sz in [-4.95, 4.95]:
			_add_box(st, _xf(Vector3(0.0, 0.53, sz)), Vector3(16.2, 0.06, 0.28), hazard_yel)
		for sx in [-8.25, 8.25]:
			_add_box(st, _xf(Vector3(sx, 0.53, 0.0)), Vector3(0.28, 0.06, 9.6), hazard_yel)

	# Corner concrete/sandbag blast revetments
	for rx_s in [-1.0, 1.0]:
		for rz_s in [-1.0, 1.0]:
			_add_frustum_box(st, _xf(Vector3(rx_s * 8.1, 0.5, rz_s * 4.7)), Vector2(2.6, 1.1), Vector2(1.8, 0.65), 1.35, sandbag)

	# 8x8 TEL Launcher Vehicle (offset left)
	var tx := -2.8
	var tilt := Vector3(5.0, 4.0, -7.0) if destroyed else Vector3.ZERO
	var v_xf := _xf(Vector3(tx, 0.5, 0.0), tilt)
	# Heavy main frame + wheel wells + side stowage/fuel tanks
	_add_box(st, v_xf * _xf(Vector3(0.0, 1.15, 0.0)), Vector3(3.3, 1.05, 9.4), olive)
	_add_box(st, v_xf * _xf(Vector3(0.0, 1.75, 0.4)), Vector3(3.5, 0.28, 6.2), olive_dark)
	for sx in [-1.55, 1.55]:
		_add_box(st, v_xf * _xf(Vector3(sx, 0.95, 0.0)), Vector3(0.45, 0.62, 1.65), steel)
	# Armored forward cab with split windshield, bumper, roof hatch, exhaust
	_add_box(st, v_xf * _xf(Vector3(0.0, 2.25, -3.2)), Vector3(3.15, 1.45, 2.65), olive_dark)
	_add_box(st, v_xf * _xf(Vector3(0.0, 1.15, -4.65)), Vector3(3.25, 0.52, 0.38), steel)
	_add_box(st, v_xf * _xf(Vector3(-0.72, 2.45, -4.52)), Vector3(1.15, 0.62, 0.14), glass)
	_add_box(st, v_xf * _xf(Vector3( 0.72, 2.45, -4.52)), Vector3(1.15, 0.62, 0.14), glass)
	_add_cylinder(st, v_xf * _xf(Vector3(-0.75, 3.05, -3.1)), 0.45, 0.42, 0.16, 8, steel, true)
	_add_cylinder(st, v_xf * _xf(Vector3(1.52, 2.35, -1.85)), 0.14, 0.14, 2.1, 6, steel_lt, true)
	# 8 chunky wheels with recessed hubs/rims
	for wz in [-3.4, -1.2, 1.2, 3.4]:
		for wx_s in [-1.68, 1.68]:
			var wx_f: float = float(wx_s)
			_add_cylinder(st, v_xf * _xf(Vector3(wx_f, 0.78, float(wz)), Vector3(0.0, 0.0, 90.0)), 0.78, 0.78, 0.56, 10, tire, true, true)
			var hub_x: float = wx_f + (0.29 if wx_f > 0.0 else -0.29)
			_add_cylinder(st, v_xf * _xf(Vector3(hub_x, 0.78, float(wz)), Vector3(0.0, 0.0, 90.0)), 0.40, 0.40, 0.12, 8, olive_dark, true, true)
	# Stabilizer outriggers with jack pads
	for oz in [-2.2, 2.6]:
		_add_box(st, _xf(Vector3(tx, 0.88, oz)), Vector3(5.6, 0.34, 0.44), steel)
		for ox in [-2.65, 2.65]:
			_add_cylinder(st, _xf(Vector3(tx + ox, 0.62, oz)), 0.42, 0.32, 0.28, 6, steel_lt, true)

	# Turret pedestal + hydraulic lift pistons + 4 ribbed SAM missile canisters
	_add_cylinder(st, v_xf * _xf(Vector3(0.0, 2.15, 1.45)), 1.42, 1.25, 0.95, 10, olive_dark, true)
	var rack_rot := Vector3(12.0, 18.0, -24.0) if destroyed else Vector3(38.0, 14.0, 0.0)
	var rack_xf := v_xf * _xf(Vector3(0.0, 4.35, 1.55), rack_rot)
	_add_box(st, rack_xf, Vector3(2.85, 1.55, 3.8), olive_dark)
	# Hydraulic elevation pistons
	for px in [-0.95, 0.95]:
		_add_beam(st, v_xf * Vector3(px, 2.2, 0.6), rack_xf * Vector3(px, -0.65, -0.8), 0.18, steel_lt)
	for rx in [-0.74, 0.74]:
		for ry in [-0.40, 0.40]:
			var tube_pos := rack_xf * Vector3(rx, ry, 0.0)
			var tube_b := rack_xf.basis * Basis.from_euler(Vector3(deg_to_rad(90.0), 0.0, 0.0))
			_add_cylinder(st, Transform3D(tube_b, tube_pos), 0.35, 0.35, 5.5, 10, tube_col, true, true)
			# Structural canister clamping rings
			for cz_off in [-1.6, 0.0, 1.6]:
				_add_cylinder(st, Transform3D(tube_b, rack_xf * Vector3(rx, ry, cz_off)), 0.40, 0.40, 0.22, 10, steel, false, false)
			# Red nose radome cap & rear exhaust flange
			_add_cylinder(st, Transform3D(tube_b, rack_xf * Vector3(rx, ry, -2.85)), 0.34, 0.08, 0.48, 10, cap_col, true)
			_add_cylinder(st, Transform3D(tube_b, rack_xf * Vector3(rx, ry, 2.82)), 0.38, 0.32, 0.24, 10, steel, true)

	# Companion Search/Track Radar Shelter & Lattice Mast (offset right)
	var rx_p := 4.6
	_add_box(st, _xf(Vector3(rx_p, 1.75, 0.4)), Vector3(3.8, 2.5, 5.0), olive)
	_add_box(st, _xf(Vector3(rx_p, 2.95, 0.4)), Vector3(2.4, 0.55, 2.8), steel)
	# Generator louver vents & rooftop AC unit
	_add_box(st, _xf(Vector3(rx_p - 1.94, 1.85, 0.4)), Vector3(0.12, 1.2, 2.4), steel)
	_add_box(st, _xf(Vector3(rx_p + 1.94, 1.85, 0.4)), Vector3(0.12, 1.2, 2.4), steel)
	_add_box(st, _xf(Vector3(rx_p, 3.25, 2.1)), Vector3(1.2, 0.65, 1.1), steel_lt)
	# Power cable reel between shelter and TEL
	_add_cylinder(st, _xf(Vector3(1.3, 0.95, 2.2), Vector3(0.0, 0.0, 90.0)), 0.52, 0.52, 0.42, 8, steel, true, true)

	var mast_rot := Vector3(0.0, 22.0, 38.0) if destroyed else Vector3(0.0, 25.0, 0.0)
	var mast_base := _xf(Vector3(rx_p, 3.2, 0.4), mast_rot)
	# 4-leg lattice mast
	var mh := 3.6
	var mb := 0.55
	var mt := 0.30
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in corners:
		_add_beam(st, mast_base * Vector3(c.x * mb, 0.0, c.y * mb), mast_base * Vector3(c.x * mt, mh, c.y * mt), 0.11, steel_lt)
	for lvl in [1.2, 2.4, 3.5]:
		var lvl_f: float = float(lvl)
		var frac: float = lvl_f / mh
		var w: float = lerpf(mb, mt, frac)
		for ci in range(4):
			var c0: Vector2 = corners[ci]
			var c1: Vector2 = corners[(ci + 1) % 4]
			_add_beam(st, mast_base * Vector3(c0.x * w, lvl_f, c0.y * w), mast_base * Vector3(c1.x * w, lvl_f, c1.y * w), 0.08, steel)
	# Curved multi-panel phased-array / parabolic radar dish with feed horn
	var dish_xf := mast_base * _xf(Vector3(0.0, mh + 1.05, 0.0), Vector3(-10.0, 0.0, 0.0))
	_add_box(st, dish_xf, Vector3(2.4, 2.2, 0.36), dish_col, dish_col.lightened(0.1))
	_add_box(st, dish_xf * _xf(Vector3(-1.85, 0.0, -0.32), Vector3(0.0, -18.0, 0.0)), Vector3(1.6, 2.05, 0.32), dish_col)
	_add_box(st, dish_xf * _xf(Vector3( 1.85, 0.0, -0.32), Vector3(0.0,  18.0, 0.0)), Vector3(1.6, 2.05, 0.32), dish_col)
	_add_box(st, dish_xf * _xf(Vector3(0.0, 0.0, -0.28)), Vector3(4.6, 0.24, 0.20), cap_col)
	# Feed horn tripod in front of dish
	var horn_pt := dish_xf * Vector3(0.0, 0.0, -1.35)
	_add_beam(st, dish_xf * Vector3(-0.9, -0.7, -0.15), horn_pt, 0.08, steel)
	_add_beam(st, dish_xf * Vector3( 0.9, -0.7, -0.15), horn_pt, 0.08, steel)
	_add_beam(st, dish_xf * Vector3( 0.0,  0.8, -0.15), horn_pt, 0.08, steel)
	_add_box(st, dish_xf * _xf(Vector3(0.0, 0.0, -1.35)), Vector3(0.36, 0.36, 0.42), steel_lt)
	# Top warning beacon
	_add_cylinder(st, dish_xf * _xf(Vector3(0.0, 1.38, 0.0)), 0.24, 0.24, 0.44, 8, cap_col, true)
	_add_box(st, _xf(Vector3(rx_p, 0.56, -2.5)), Vector3(2.2, 0.22, 1.0), concrete_rim)

	return st.commit()

# ==============================================================================
# 2. FUEL DEPOT / AMMO STORAGE COMPOUND ("fuel_depot")
# Sloped retention berm + 2 ribbed silos with ladders/catwalks + manifold piping
# + horizontal tank on concrete cradles + pump house + palletized ammo crates
# ==============================================================================
static func _build_fuel_depot(destroyed: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var concrete := _tone(Color(0.50, 0.51, 0.48), destroyed)
	var berm := _tone(Color(0.42, 0.43, 0.40), destroyed)
	var tank_white := _tone(Color(0.86, 0.87, 0.84), destroyed)
	var hazard_red := _tone(Color(0.82, 0.20, 0.15), destroyed)
	var hazard_yel := _tone(Color(0.92, 0.74, 0.16), destroyed)
	var pipe_steel := _tone(Color(0.34, 0.37, 0.41), destroyed)
	var steel_lt := _tone(Color(0.56, 0.59, 0.62), destroyed)
	var crate_olive := _tone(Color(0.33, 0.40, 0.24), destroyed)
	var dark_trim := _tone(Color(0.16, 0.17, 0.18), destroyed)

	# Concrete compound slab + sloped perimeter retention berm with entry gap
	_add_frustum_box(st, _xf(Vector3(0.0, 0.0, 0.0)), Vector2(36.8, 26.8), Vector2(35.8, 25.8), 0.58, concrete)
	_add_frustum_box(st, _xf(Vector3(0.0, 0.55, -12.3)), Vector2(35.6, 1.9), Vector2(35.0, 0.9), 1.85, berm)
	_add_frustum_box(st, _xf(Vector3(-9.5, 0.55, 12.3)), Vector2(16.6, 1.9), Vector2(16.0, 0.9), 1.85, berm)
	_add_frustum_box(st, _xf(Vector3(10.5, 0.55, 12.3)), Vector2(14.6, 1.9), Vector2(14.0, 0.9), 1.85, berm)
	_add_frustum_box(st, _xf(Vector3(-17.3, 0.55, 0.0)), Vector2(1.9, 24.4), Vector2(0.9, 23.8), 1.85, berm)
	_add_frustum_box(st, _xf(Vector3( 17.3, 0.55, 0.0)), Vector2(1.9, 24.4), Vector2(0.9, 23.8), 1.85, berm)

	# 2 Large Vertical Cylindrical Fuel Silos with rib rings, domes, ladders & rooftop catwalk
	var silo_positions := [Vector3(-10.0, 0.58, -3.5), Vector3(1.5, 0.58, -3.5)]
	for idx in range(silo_positions.size()):
		var sp: Vector3 = silo_positions[idx]
		var h := 4.2 if destroyed else 8.4
		var tilt := Vector3(8.0, 0.0, -10.0 if idx == 0 else 9.0) if destroyed else Vector3.ZERO
		var sxf := _xf(sp, tilt)
		_add_cylinder(st, sxf * _xf(Vector3(0.0, h * 0.5, 0.0)), 4.65, 4.55, h, 16, tank_white, true)
		# Concrete foundation ring
		_add_cylinder(st, _xf(sp + Vector3(0.0, 0.35, 0.0)), 5.05, 4.95, 0.70, 16, berm, true)
		if not destroyed:
			# Structural wind-girder rib rings + red hazard band
			for ry in [2.6, 5.2]:
				_add_cylinder(st, sxf * _xf(Vector3(0.0, ry, 0.0)), 4.74, 4.74, 0.24, 16, steel_lt, false)
			_add_cylinder(st, sxf * _xf(Vector3(0.0, h - 1.25, 0.0)), 4.68, 4.68, 1.15, 16, hazard_red, false)
			# Conical roof + relief vent dome
			_add_cylinder(st, sxf * _xf(Vector3(0.0, h + 0.58, 0.0)), 4.55, 1.9, 1.15, 16, tank_white.darkened(0.05), true)
			_add_dome(st, sxf * _xf(Vector3(0.0, h + 1.10, 0.0)), 1.45, 0.75, 3, 10, steel_lt)
			_add_box(st, sxf * _xf(Vector3(0.0, h + 1.92, 0.0)), Vector3(1.2, 0.32, 1.2), hazard_yel)
			# Vertical steel access ladder on front (+Z) side
			for lx in [-0.36, 0.36]:
				_add_beam(st, sp + Vector3(lx, 0.4, 4.75), sp + Vector3(lx, h + 0.5, 4.75), 0.10, pipe_steel)
			for rung_i in range(1, 9):
				var ry2 := float(rung_i) * (h / 9.0)
				_add_beam(st, sp + Vector3(-0.36, ry2, 4.75), sp + Vector3(0.36, ry2, 4.75), 0.07, pipe_steel)

	# Rooftop catwalk bridge + guardrails connecting the two silos
	if not destroyed:
		var cw_y := 0.58 + 8.65
		_add_box(st, _xf(Vector3(-4.25, cw_y, -3.5)), Vector3(11.6, 0.22, 1.35), pipe_steel)
		for rz in [-4.12, -2.88]:
			_add_beam(st, Vector3(-10.0, cw_y + 0.95, rz), Vector3(1.5, cw_y + 0.95, rz), 0.09, hazard_yel)
			for px in [-9.0, -6.5, -4.25, -2.0, 0.5]:
				_add_beam(st, Vector3(px, cw_y, rz), Vector3(px, cw_y + 0.98, rz), 0.08, pipe_steel)
		# Overhead + ground manifold piping connecting silos to pump house & horizontal tank
		for pz in [-3.9, -3.1]:
			_add_cylinder(st, _xf(Vector3(6.8, 4.6, pz), Vector3(0.0, 0.0, 90.0)), 0.28, 0.28, 10.5, 8, steel_lt, true, true)
		_add_cylinder(st, _xf(Vector3(-4.2, 2.2, 1.6), Vector3(90.0, 0.0, 0.0)), 0.26, 0.26, 9.6, 8, pipe_steel, true, true)
		# Pipe support stanchions
		for px in [5.5, 8.2]:
			_add_beam(st, Vector3(px, 0.55, -3.9), Vector3(px, 4.6, -3.9), 0.18, pipe_steel)
			_add_beam(st, Vector3(px, 0.55, -3.1), Vector3(px, 4.6, -3.1), 0.18, pipe_steel)

	# Horizontal Pressurized Fuel Tank on concrete cradles (front-left)
	var htank_pos := Vector3(-4.2, 3.25 if not destroyed else 2.2, 6.8)
	var htank_rot := Vector3(0.0, 6.0, 82.0) if destroyed else Vector3(0.0, 0.0, 90.0)
	var hxf := _xf(htank_pos, htank_rot)
	_add_cylinder(st, hxf, 2.32, 2.32, 13.8, 12, tank_white, true, true)
	# Rounded pressure end-caps
	_add_dome(st, hxf * _xf(Vector3(0.0, 6.9, 0.0)), 2.30, 1.35, 3, 12, tank_white.darkened(0.04))
	_add_dome(st, hxf * _xf(Vector3(0.0, -6.9, 0.0), Vector3(180.0, 0.0, 0.0)), 2.30, 1.35, 3, 12, tank_white.darkened(0.04))
	if not destroyed:
		_add_cylinder(st, hxf, 2.38, 2.38, 2.1, 12, hazard_yel, false)
	for cx in [-8.6, -4.2, 0.2]:
		_add_frustum_box(st, _xf(Vector3(cx, 0.55, 6.8)), Vector2(1.2, 4.4), Vector2(0.95, 3.8), 1.85, berm)

	# Industrial Pump House & Munitions Shed (right side)
	var shed_h := 2.6 if destroyed else 5.4
	_add_box(st, _xf(Vector3(11.6, 0.58 + shed_h * 0.5, -3.2)), Vector3(7.6, shed_h, 10.0), berm.lightened(0.06), steel_lt)
	if not destroyed:
		# Pitched corrugated roof cap + roll-up bay door + louvers + rooftop HVAC
		_add_frustum_box(st, _xf(Vector3(11.6, 0.58 + shed_h, -3.2)), Vector2(8.0, 10.4), Vector2(4.2, 9.8), 1.1, pipe_steel)
		_add_box(st, _xf(Vector3(11.6, 2.4, 1.85)), Vector3(4.2, 3.4, 0.22), dark_trim)
		_add_box(st, _xf(Vector3(11.6, 4.3, 1.88)), Vector3(4.6, 0.35, 0.26), hazard_yel)
		_add_box(st, _xf(Vector3(11.6, 0.58 + shed_h + 1.45, -5.2)), Vector3(1.8, 0.85, 1.6), steel_lt)

	# Palletized stacked ammo crates (front-right) + yellow safety bollards
	for gx in [8.6, 12.6]:
		for gz in [4.6, 8.2]:
			_add_box(st, _xf(Vector3(gx, 0.72, gz)), Vector3(3.1, 0.28, 2.7), dark_trim)
			_add_box(st, _xf(Vector3(gx, 1.88, gz)), Vector3(2.85, 2.05, 2.45), crate_olive)
			_add_box(st, _xf(Vector3(gx, 1.88, gz)), Vector3(2.92, 0.24, 2.52), dark_trim)
	if not destroyed:
		for bx in [-1.5, 2.5]:
			_add_cylinder(st, _xf(Vector3(bx, 1.15, 11.9)), 0.20, 0.20, 1.25, 6, hazard_yel, true)

	return st.commit()

# ==============================================================================
# 3. FORTIFIED CONCRETE BUNKER / COMMAND POST ("command_bunker")
# Sloped reinforced citadel with buttress ribs + recessed embrasures + blast door
# + observation cupola + lattice comms mast & sat-dish + HESCO/sandbag berms
# ==============================================================================
static func _build_command_bunker(destroyed: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var concrete := _tone(Color(0.56, 0.55, 0.51), destroyed)
	var concrete_dark := _tone(Color(0.39, 0.39, 0.37), destroyed)
	var steel := _tone(Color(0.22, 0.24, 0.27), destroyed)
	var steel_lt := _tone(Color(0.52, 0.55, 0.58), destroyed)
	var slit := _tone(Color(0.05, 0.06, 0.07), destroyed)
	var sandbag := _tone(Color(0.58, 0.52, 0.38), destroyed)
	var accent := _tone(Color(0.88, 0.62, 0.16), destroyed)
	var red_beacon := _tone(Color(0.84, 0.18, 0.14), destroyed)

	# Ground apron pad
	_add_frustum_box(st, _xf(Vector3(0.0, 0.0, 0.0)), Vector2(26.8, 22.8), Vector2(25.0, 21.0), 0.55, concrete_dark)

	# Main sloped reinforced concrete citadel
	var main_h := 3.4 if destroyed else 6.5
	_add_frustum_box(st, _xf(Vector3(0.0, 0.55, 0.0)), Vector2(20.8, 16.8), Vector2(16.4, 12.8), main_h, concrete, concrete.lightened(0.05))
	# Structural exterior concrete buttress ribs along all 4 faces
	for rx in [-7.0, -2.5, 2.5, 7.0]:
		_add_frustum_box(st, _xf(Vector3(rx, 0.55, -8.2)), Vector2(1.3, 1.8), Vector2(1.0, 0.6), main_h * 0.92, concrete_dark)
	for rz in [-4.5, 0.0, 4.5]:
		_add_frustum_box(st, _xf(Vector3(-10.2, 0.55, rz)), Vector2(1.8, 1.3), Vector2(0.6, 1.0), main_h * 0.92, concrete_dark)
		_add_frustum_box(st, _xf(Vector3( 10.2, 0.55, rz)), Vector2(1.8, 1.3), Vector2(0.6, 1.0), main_h * 0.92, concrete_dark)

	# Lower main-wall recessed armored firing embrasures
	if not destroyed:
		for ex in [-4.8, 4.8]:
			_add_box(st, _xf(Vector3(ex, 4.2, -7.25)), Vector3(2.8, 0.95, 0.65), slit)
			_add_box(st, _xf(Vector3(ex, 4.95, -7.45)), Vector3(3.4, 0.45, 0.95), concrete_dark)

	# Upper armored observation cupola
	var cup_y := 0.55 + main_h
	var cup_h := 1.1 if destroyed else 2.45
	_add_frustum_box(st, _xf(Vector3(-1.5, cup_y, -0.5)), Vector2(9.6, 8.0), Vector2(8.0, 6.6), cup_h, concrete_dark, concrete)
	if not destroyed:
		# Recessed vision slits + overhanging armored brow
		_add_box(st, _xf(Vector3(-1.5, cup_y + 1.35, -4.18)), Vector3(6.2, 0.68, 0.48), slit)
		_add_box(st, _xf(Vector3(-1.5, cup_y + 1.35,  3.18)), Vector3(6.2, 0.68, 0.48), slit)
		_add_box(st, _xf(Vector3(-6.0, cup_y + 1.35, -0.5)), Vector3(0.48, 0.68, 4.8), slit)
		_add_box(st, _xf(Vector3( 3.0, cup_y + 1.35, -0.5)), Vector3(0.48, 0.68, 4.8), slit)
		_add_box(st, _xf(Vector3(-1.5, cup_y + cup_h + 0.16, -0.5)), Vector3(8.5, 0.30, 7.1), concrete)
		# Rooftop tactical cross & periscope hoods
		_add_box(st, _xf(Vector3(-1.5, cup_y + cup_h + 0.36, -0.5)), Vector3(4.8, 0.14, 0.85), accent)
		_add_box(st, _xf(Vector3(-1.5, cup_y + cup_h + 0.36, -0.5)), Vector3(0.85, 0.14, 4.2), accent)
		for px in [-3.4, 0.4]:
			_add_cylinder(st, _xf(Vector3(px, cup_y + cup_h + 0.68, -2.1)), 0.36, 0.30, 0.72, 8, steel, true)

	# Heavy armored blast door & entry vestibule + blast baffle wall (south face)
	_add_box(st, _xf(Vector3(0.0, 2.55, 8.3)), Vector3(6.4, 4.0, 3.3), concrete_dark)
	_add_box(st, _xf(Vector3(0.0, 2.25, 10.02)), Vector3(3.6, 3.2, 0.35), steel)
	if not destroyed:
		_add_box(st, _xf(Vector3(0.0, 4.05, 10.06)), Vector3(4.2, 0.36, 0.25), accent)
		_add_frustum_box(st, _xf(Vector3(0.0, 0.55, 11.4)), Vector2(5.4, 1.1), Vector2(4.6, 0.7), 2.3, concrete)

	# Rooftop 4-leg lattice comms mast + parabolic sat-dish + dipole antennas
	var mast_tilt := Vector3(15.0, 0.0, 42.0) if destroyed else Vector3.ZERO
	var m_base := _xf(Vector3(5.2, cup_y, 1.6), mast_tilt)
	var mh := 5.2
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in corners:
		_add_beam(st, m_base * Vector3(c.x * 0.55, 0.0, c.y * 0.55), m_base * Vector3(c.x * 0.20, mh, c.y * 0.20), 0.11, steel_lt)
	for lvl in [1.6, 3.2, 4.8]:
		var w := lerpf(0.55, 0.20, lvl / mh)
		for ci in range(4):
			var c0: Vector2 = corners[ci]
			var c1: Vector2 = corners[(ci + 1) % 4]
			_add_beam(st, m_base * Vector3(c0.x * w, lvl, c0.y * w), m_base * Vector3(c1.x * w, lvl, c1.y * w), 0.07, steel)
	# Parabolic sat-dish + beacon
	_add_cylinder(st, m_base * _xf(Vector3(0.0, 3.6, -0.45), Vector3(-35.0, 20.0, 0.0)), 1.75, 0.28, 0.52, 10, concrete.lightened(0.18), true)
	_add_cylinder(st, m_base * _xf(Vector3(0.0, mh + 0.35, 0.0)), 0.20, 0.14, 0.55, 8, red_beacon, true)
	if not destroyed:
		# Twin armored ventilation exhaust hoods
		for vx in [2.4, 5.2]:
			_add_box(st, _xf(Vector3(vx, cup_y + 0.95, -3.5)), Vector3(1.85, 1.9, 1.85), steel)
			_add_box(st, _xf(Vector3(vx, cup_y + 1.98, -3.5)), Vector3(2.15, 0.28, 2.15), concrete_dark)

	# Perimeter HESCO / sandbag defensive berms & concrete dragon's-teeth
	for bx in [-11.8, 11.8]:
		for bz in [-6.0, 0.0, 6.0]:
			_add_frustum_box(st, _xf(Vector3(bx, 0.55, bz)), Vector2(1.8, 4.8), Vector2(1.0, 4.2), 1.65, sandbag)
	for dx in [-8.0, -4.0, 4.0, 8.0]:
		_add_frustum_box(st, _xf(Vector3(dx, 0.55, -10.2)), Vector2(1.4, 1.4), Vector2(0.25, 0.25), 1.35, concrete_dark)

	return st.commit()

# ==============================================================================
# 4. STEALTH GUIDED-MISSILE FRIGATE ("naval_frigate")
# Multi-station flared warship hull with continuous red waterline boot,
# 57mm deck gun, 16-cell VLS deck, stepped bridge with glass & wings, CIWS,
# lattice sensor mast + SATCOM radomes, RHIB lifeboats, Harpoon tubes,
# aft hangar + marked helipad, deck railings, and waterline foam wake ring!
# ==============================================================================
static func _build_naval_frigate(destroyed: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hull_grey := _tone(Color(0.46, 0.50, 0.55), destroyed)
	var hull_dark := _tone(Color(0.35, 0.39, 0.44), destroyed)
	var hull_red := _tone(Color(0.58, 0.16, 0.13), destroyed)
	var boot_black := _tone(Color(0.14, 0.15, 0.17), destroyed)
	var deck_dark := _tone(Color(0.22, 0.25, 0.29), destroyed)
	var super_light := _tone(Color(0.62, 0.66, 0.70), destroyed)
	var bridge_glass := _tone(Color(0.08, 0.16, 0.24), destroyed)
	var marking := _tone(Color(0.94, 0.84, 0.22), destroyed)
	var radar_white := _tone(Color(0.90, 0.92, 0.94), destroyed)
	var boat_orange := _tone(Color(0.84, 0.36, 0.14), destroyed)
	var rail_col := _tone(Color(0.72, 0.75, 0.78), destroyed)
	var foam_col := Color(0.86, 0.95, 0.98)

	var root_xf := _xf(Vector3(0.0, -2.2, 0.0), Vector3(4.0, 0.0, 14.0)) if destroyed else Transform3D.IDENTITY

	# --- MULTI-STATION FLARED WARSHIP HULL (bow = -Z at -34.5, stern = +Z at +26.5) ---
	# Each station: [z, half_beam_keel, half_beam_wl, half_beam_deck, deck_y]
	var stations := [
		[-34.5, 0.05, 0.15, 0.25, 6.2],
		[-30.0, 1.15, 2.25, 2.95, 5.75],
		[-24.0, 3.05, 4.75, 5.45, 5.30],
		[-16.0, 4.85, 6.45, 6.35, 4.95],
		[ -6.0, 5.55, 6.95, 6.40, 4.85],
		[  8.0, 5.45, 6.85, 6.30, 4.85],
		[ 19.0, 4.65, 6.15, 5.80, 4.85],
		[ 26.5, 3.60, 5.20, 5.10, 4.85],
	]
	var y_keel := -1.8
	var y_wl := 1.05
	var y_boot := 1.45

	for si in range(stations.size() - 1):
		var s0: Array = stations[si]
		var s1: Array = stations[si + 1]
		var z0: float = s0[0]; var z1: float = s1[0]
		var bk0: float = s0[1]; var bk1: float = s1[1]
		var bw0: float = s0[2]; var bw1: float = s1[2]
		var bd0: float = s0[3]; var bd1: float = s1[3]
		var dy0: float = s0[4]; var dy1: float = s1[4]

		# Port (-X) and Starboard (+X) hull strips:
		# 1) Red anti-fouling lower hull (keel -> waterline)
		var pk0 := root_xf * Vector3(-bk0, y_keel, z0); var pk1 := root_xf * Vector3(-bk1, y_keel, z1)
		var pw0 := root_xf * Vector3(-bw0, y_wl, z0);   var pw1 := root_xf * Vector3(-bw1, y_wl, z1)
		var sk0 := root_xf * Vector3( bk0, y_keel, z0); var sk1 := root_xf * Vector3( bk1, y_keel, z1)
		var sw0 := root_xf * Vector3( bw0, y_wl, z0);   var sw1 := root_xf * Vector3( bw1, y_wl, z1)
		_add_quad(st, pk1, pk0, pw0, pw1, hull_red)
		_add_quad(st, sk0, sk1, sw1, sw0, hull_red)
		# Bottom keel closure
		_add_quad(st, pk0, pk1, sk1, sk0, hull_red.darkened(0.2))

		# 2) Dark waterline boot-topping band (y_wl -> y_boot)
		var pb0 := root_xf * Vector3(-bw0, y_boot, z0); var pb1 := root_xf * Vector3(-bw1, y_boot, z1)
		var sb0 := root_xf * Vector3( bw0, y_boot, z0); var sb1 := root_xf * Vector3( bw1, y_boot, z1)
		_add_quad(st, pw1, pw0, pb0, pb1, boot_black)
		_add_quad(st, sw0, sw1, sb1, sb0, boot_black)

		# 3) Angled stealth freeboard grey hull (y_boot -> deck_y)
		var pd0 := root_xf * Vector3(-bd0, dy0, z0); var pd1 := root_xf * Vector3(-bd1, dy1, z1)
		var sd0 := root_xf * Vector3( bd0, dy0, z0); var sd1 := root_xf * Vector3( bd1, dy1, z1)
		_add_quad(st, pb1, pb0, pd0, pd1, hull_grey.darkened(0.04))
		_add_quad(st, sb0, sb1, sd1, sd0, hull_grey)

		# 4) Main weather deck
		_add_quad(st, pd0, sd0, sd1, pd1, deck_dark)

	# Transom stern closure (z = +26.5)
	var st_last: Array = stations[stations.size() - 1]
	var sz_end: float = st_last[0]
	_add_quad(st,
		root_xf * Vector3(-st_last[1], y_keel, sz_end),
		root_xf * Vector3( st_last[1], y_keel, sz_end),
		root_xf * Vector3( st_last[2], y_wl, sz_end),
		root_xf * Vector3(-st_last[2], y_wl, sz_end),
		hull_red)
	_add_quad(st,
		root_xf * Vector3(-st_last[2], y_wl, sz_end),
		root_xf * Vector3( st_last[2], y_wl, sz_end),
		root_xf * Vector3( st_last[3], st_last[4], sz_end),
		root_xf * Vector3(-st_last[3], st_last[4], sz_end),
		hull_dark)

	# Deck perimeter safety railings & bow breakwater
	if not destroyed:
		for si in range(1, stations.size() - 1):
			var s0: Array = stations[si]
			var s1: Array = stations[si + 1]
			for sgn in [-1.0, 1.0]:
				var r0 := root_xf * Vector3(sgn * (float(s0[3]) - 0.2), float(s0[4]) + 0.72, float(s0[0]))
				var r1 := root_xf * Vector3(sgn * (float(s1[3]) - 0.2), float(s1[4]) + 0.72, float(s1[0]))
				_add_beam(st, r0, r1, 0.09, rail_col)
				_add_beam(st, root_xf * Vector3(sgn * (float(s0[3]) - 0.2), float(s0[4]), float(s0[0])), r0, 0.08, rail_col)
	# V-shaped bow wave breakwater
	_add_box(st, root_xf * _xf(Vector3(-1.8, 5.55, -24.5), Vector3(0.0, 26.0, 0.0)), Vector3(4.2, 0.75, 0.35), hull_dark)
	_add_box(st, root_xf * _xf(Vector3( 1.8, 5.55, -24.5), Vector3(0.0, -26.0, 0.0)), Vector3(4.2, 0.75, 0.35), hull_dark)

	# --- BOW 57MM STEALTH DECK GUN TURRET + BARREL ---
	_add_frustum_box(st, root_xf * _xf(Vector3(0.0, 5.0, -19.2)), Vector2(3.5, 4.4), Vector2(2.1, 2.7), 2.1, super_light)
	var gun_pitch := 65.0 if destroyed else 80.0
	_add_cylinder(st, root_xf * _xf(Vector3(0.0, 6.25, -23.0), Vector3(gun_pitch, 0.0, 0.0)), 0.24, 0.14, 5.2, 8, deck_dark, true)
	_add_cylinder(st, root_xf * _xf(Vector3(0.0, 6.1, -21.2), Vector3(gun_pitch, 0.0, 0.0)), 0.36, 0.32, 1.3, 8, hull_dark, true)

	# --- 16-CELL MK-41 VLS LAUNCH SYSTEM (4x4 hatch grid) ---
	_add_box(st, root_xf * _xf(Vector3(0.0, 5.15, -12.6)), Vector3(5.8, 0.65, 5.6), hull_dark)
	for vx in [-1.8, -0.6, 0.6, 1.8]:
		for vz in [-14.4, -13.2, -12.0, -10.8]:
			_add_box(st, root_xf * _xf(Vector3(vx, 5.52, vz)), Vector3(0.92, 0.14, 0.92), super_light.darkened(0.08))

	# --- STEPPED STEALTH BRIDGE SUPERSTRUCTURE ---
	_add_frustum_box(st, root_xf * _xf(Vector3(0.0, 4.85, -1.8)), Vector2(10.6, 15.8), Vector2(8.8, 13.0), 4.6, super_light)
	_add_frustum_box(st, root_xf * _xf(Vector3(0.0, 9.45, -3.5)), Vector2(8.0, 9.0), Vector2(6.5, 7.0), 3.3, super_light)
	# Recessed wrap-around bridge windows + port/starboard bridge wings
	_add_box(st, root_xf * _xf(Vector3(0.0, 11.4, -7.55)), Vector3(5.6, 1.05, 0.42), bridge_glass)
	_add_box(st, root_xf * _xf(Vector3(-3.65, 11.4, -6.2)), Vector3(0.38, 0.95, 2.4), bridge_glass)
	_add_box(st, root_xf * _xf(Vector3( 3.65, 11.4, -6.2)), Vector3(0.38, 0.95, 2.4), bridge_glass)
	# Bridge wings + nav lights
	_add_box(st, root_xf * _xf(Vector3(0.0, 10.75, -6.8)), Vector3(11.4, 0.42, 1.6), hull_grey)
	if not destroyed:
		_add_box(st, root_xf * _xf(Vector3(-5.65, 11.15, -6.8)), Vector3(0.32, 0.36, 0.36), Color(0.95, 0.15, 0.12))
		_add_box(st, root_xf * _xf(Vector3( 5.65, 11.15, -6.8)), Vector3(0.32, 0.36, 0.36), Color(0.14, 0.92, 0.24))

	# Forward CIWS Phalanx dome + barrel on bridge step
	_add_cylinder(st, root_xf * _xf(Vector3(0.0, 10.15, -8.5)), 0.72, 0.72, 1.25, 10, radar_white, true)
	_add_dome(st, root_xf * _xf(Vector3(0.0, 10.75, -8.5)), 0.72, 0.82, 3, 10, radar_white)
	_add_cylinder(st, root_xf * _xf(Vector3(0.0, 9.95, -9.55), Vector3(84.0, 0.0, 0.0)), 0.14, 0.10, 1.6, 6, deck_dark, true)

	# --- LATTICE & STEPPED MAIN SENSOR MAST + SATCOM RADOMES ---
	var mast_xf := root_xf * _xf(Vector3(0.0, 12.75, -3.0), Vector3(0.0, 0.0, 32.0) if destroyed else Vector3.ZERO)
	_add_frustum_box(st, mast_xf, Vector2(3.4, 3.8), Vector2(1.8, 2.0), 3.6, super_light)
	# Upper 4-leg lattice tower
	var lh := 2.4 if destroyed else 4.8
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in corners:
		_add_beam(st, mast_xf * Vector3(c.x * 0.85, 3.5, c.y * 0.95), mast_xf * Vector3(c.x * 0.32, 3.5 + lh, c.y * 0.35), 0.14, hull_grey)
	for lvl in [4.7, 6.0]:
		if lvl < 3.5 + lh:
			var w := lerpf(0.85, 0.32, (lvl - 3.5) / lh)
			for ci in range(4):
				var c0: Vector2 = corners[ci]
				var c1: Vector2 = corners[(ci + 1) % 4]
				_add_beam(st, mast_xf * Vector3(c0.x * w, lvl, c0.y * w), mast_xf * Vector3(c1.x * w, lvl, c1.y * w), 0.10, hull_dark)
	# Yardarm & rotating 3D radar bar
	if not destroyed:
		_add_box(st, mast_xf * _xf(Vector3(0.0, 5.6, 0.0)), Vector3(6.8, 0.22, 0.24), hull_dark)
		_add_box(st, mast_xf * _xf(Vector3(0.0, 3.5 + lh + 0.55, 0.0), Vector3(0.0, 22.0, 0.0)), Vector3(6.2, 0.72, 0.48), radar_white)
		_add_box(st, mast_xf * _xf(Vector3(0.0, 4.2, -1.35)), Vector3(2.8, 0.34, 0.32), radar_white)
	# Twin white SATCOM spherical radomes on superstructure sponsons
	for sx in [-2.6, 2.6]:
		_add_cylinder(st, root_xf * _xf(Vector3(sx, 12.9, -1.1)), 0.55, 0.55, 0.75, 8, hull_grey, true)
		_add_dome(st, root_xf * _xf(Vector3(sx, 13.25, -1.1)), 0.95, 0.95, 4, 10, radar_white)

	# --- AMIDSHIPS HARPOON CANISTERS & RHIB LIFEBOATS ---
	for sx in [-3.4, 3.4]:
		var s_rot := Vector3(0.0, 62.0 if sx > 0.0 else -62.0, 28.0 if sx > 0.0 else -28.0)
		var m_xf := root_xf * _xf(Vector3(sx, 6.2, 4.6), s_rot)
		for row in [-0.36, 0.36]:
			for col_i in [-0.36, 0.36]:
				_add_cylinder(st, m_xf * _xf(Vector3(row, col_i, 0.0), Vector3(90.0, 0.0, 0.0)), 0.24, 0.24, 3.8, 8, super_light, true, true)
	# Port & starboard RHIB rescue boats in davits
	for sx in [-5.1, 5.1]:
		_add_frustum_box(st, root_xf * _xf(Vector3(sx, 5.4, 2.2)), Vector2(1.4, 4.6), Vector2(1.7, 5.2), 0.95, boat_orange, deck_dark)
		for dz in [0.4, 4.0]:
			_add_beam(st, root_xf * Vector3(sx * 0.85, 5.0, dz), root_xf * Vector3(sx * 1.05, 6.8, dz), 0.14, hull_dark)

	# --- AFT FUNNEL, SECONDARY MAST & HELICOPTER HANGAR ---
	_add_frustum_box(st, root_xf * _xf(Vector3(0.0, 4.85, 11.0)), Vector2(9.6, 11.2), Vector2(8.0, 9.6), 4.4, super_light)
	# Twin angled stealth exhaust funnels with dark top grilles
	_add_frustum_box(st, root_xf * _xf(Vector3(0.0, 9.25, 7.6)), Vector2(4.4, 5.8), Vector2(3.1, 4.1), 3.6, hull_grey, boot_black)
	# Recessed dark open helicopter hangar bay door (facing stern +Z)
	_add_box(st, root_xf * _xf(Vector3(0.0, 6.85, 16.05)), Vector3(4.8, 3.6, 0.55), bridge_glass)
	# Aft CIWS / SATCOM dome on hangar roof
	_add_dome(st, root_xf * _xf(Vector3(0.0, 9.35, 13.8)), 0.88, 0.88, 3, 10, radar_white)

	# --- STERN HELIPAD WITH YELLOW CIRCLE & "H" MARKINGS ---
	if not destroyed:
		_add_box(st, root_xf * _xf(Vector3(0.0, 4.92, 21.4)), Vector3(9.4, 0.14, 9.6), deck_dark.darkened(0.10))
		_add_flat_ring(st, root_xf * _xf(Vector3(0.0, 5.02, 21.4)), 3.35, 3.72, 16, marking)
		_add_box(st, root_xf * _xf(Vector3(-1.55, 5.03, 21.4)), Vector3(0.52, 0.06, 3.8), marking)
		_add_box(st, root_xf * _xf(Vector3( 1.55, 5.03, 21.4)), Vector3(0.52, 0.06, 3.8), marking)
		_add_box(st, root_xf * _xf(Vector3( 0.0, 5.03, 21.4)), Vector3(3.10, 0.06, 0.52), marking)

	# --- WATERLINE FOAM / WAKE COLLAR (intact warship) ---
	if not destroyed:
		var wy := 0.22
		for si in range(stations.size() - 1):
			var s0: Array = stations[si]
			var s1: Array = stations[si + 1]
			var z0: float = s0[0]; var z1: float = s1[0]
			var bw0: float = float(s0[2]); var bw1: float = float(s1[2])
			var pad0: float = 1.6 if si == 0 else 2.2
			var pad1: float = 2.4 if si == stations.size() - 2 else 2.2
			for sgn in [-1.0, 1.0]:
				var in0 := Vector3(sgn * bw0, wy, z0)
				var in1 := Vector3(sgn * bw1, wy, z1)
				var out0 := Vector3(sgn * (bw0 + pad0), wy, z0)
				var out1 := Vector3(sgn * (bw1 + pad1), wy, z1)
				if sgn > 0.0:
					_add_quad(st, in0, out0, out1, in1, foam_col)
				else:
					_add_quad(st, out0, in0, in1, out1, foam_col)
		# Stern whitewater wake trail extending aft (subtle blended sea-foam)
		_add_quad(st,
			Vector3(-3.8, wy, 26.5), Vector3(3.8, wy, 26.5),
			Vector3( 5.0, wy, 35.5), Vector3(-5.0, wy, 35.5),
			Color(0.56, 0.78, 0.88))

	return st.commit()
