extends RefCounted
class_name TreePrototypes

# ==============================================================================
# 4 UNIQUE PROTOTYPE TREE DESIGNS FOR MAP TREE FILL (game/tree_prototypes.gd)
# Designed for high-altitude & low-level AGL depth perception and MultiMesh3D
# instancing (~300-650 tris per tree, vertex-AO shaded, PBR Forward+ HDR ready).
# ==============================================================================

const ARCHETYPES := [
	"coastal_redwood",
	"alpine_spruce",
	"tropical_palm",
	"broadleaf_oak",
]

const SPECS := {
	"coastal_redwood": {
		"title": "1. COASTAL REDWOOD",
		"biomes": "Big Sur Â· Greater Seattle",
		"height_m": 26.0,
		"canopy_w_m": 9.8,
		"summary": "Tall tiered evergreen spire with cinnamon bark & drooping boughs for strong vertical altitude cues.",
	},
	"alpine_spruce": {
		"title": "2. ALPINE SNOW SPRUCE",
		"biomes": "Alpine Canyon Â· High Ridges",
		"height_m": 20.5,
		"canopy_w_m": 8.4,
		"summary": "Dense blue-spruce conifer with downward-swept whorls & sunlit snow-frosted upper bough tips.",
	},
	"tropical_palm": {
		"title": "3. PACIFIC COCONUT PALM",
		"biomes": "Pacific Archipelago Â· Coasts",
		"height_m": 16.8,
		"canopy_w_m": 10.6,
		"summary": "Curved ringed trunk, coconut cluster & 11 arched pinnate fronds with golden-green tropical canopy.",
	},
	"broadleaf_oak": {
		"title": "4. BROADLEAF OAK",
		"biomes": "Seattle Parks Â· Valleys",
		"height_m": 17.5,
		"canopy_w_m": 14.2,
		"summary": "Gnarled branching trunk splitting into 5 limbs under a wide, sculpted multi-lobed deciduous crown.",
	},
}

static var _mesh_cache: Dictionary = {}
static var _cache_mutex: Mutex = Mutex.new()

static func get_cached_mesh(archetype: String) -> ArrayMesh:
	_cache_mutex.lock()
	if _mesh_cache.has(archetype):
		var cached: ArrayMesh = _mesh_cache[archetype]
		_cache_mutex.unlock()
		return cached
	var built: ArrayMesh = build_tree_mesh(archetype, 1337)
	_mesh_cache[archetype] = built
	_cache_mutex.unlock()
	return built

static func _make_bark_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat

static func _make_foliage_material(double_sided: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.78
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED if double_sided else BaseMaterial3D.CULL_BACK
	# Subtle subsurface-like wrap sheen for sunlight filtering through canopy
	mat.rim_enabled = true
	mat.rim = 0.22
	mat.rim_tint = 0.65
	return mat

static func build_tree_mesh(archetype: String, seed_val: int = 1337) -> ArrayMesh:
	match archetype:
		"coastal_redwood":
			return _build_coastal_redwood(seed_val)
		"alpine_spruce":
			return _build_alpine_spruce(seed_val)
		"tropical_palm":
			return _build_tropical_palm(seed_val)
		"broadleaf_oak":
			return _build_broadleaf_oak(seed_val)
		_:
			return _build_coastal_redwood(seed_val)

# ------------------------------------------------------------------------------
# Geometry Helpers
# ------------------------------------------------------------------------------

static func _add_tapered_tube(
	st: SurfaceTool,
	spine: Array[Vector3],
	radii: Array[float],
	sides: int,
	col_base: Color,
	col_top: Color,
	ring_ridge: float = 0.0
) -> void:
	if spine.size() < 2 or spine.size() != radii.size():
		return
	var rings: Array[Array] = []
	var prev_up := Vector3.UP
	for i in range(spine.size()):
		var p: Vector3 = spine[i]
		var t: float = float(i) / float(spine.size() - 1)
		var tangent: Vector3
		if i == 0:
			tangent = (spine[1] - spine[0]).normalized()
		elif i == spine.size() - 1:
			tangent = (spine[i] - spine[i - 1]).normalized()
		else:
			tangent = (spine[i + 1] - spine[i - 1]).normalized()
		if tangent.length_squared() < 0.0001:
			tangent = Vector3.UP
		var ref := Vector3.RIGHT if absf(tangent.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		var right := tangent.cross(ref).normalized()
		var fwd := right.cross(tangent).normalized()
		if i > 0:
			# Parallel transport to avoid twist
			var projected := (prev_up - tangent * prev_up.dot(tangent))
			if projected.length_squared() > 0.0001:
				fwd = projected.normalized()
				right = tangent.cross(fwd).normalized()
		prev_up = fwd

		var r: float = radii[i]
		if ring_ridge != 0.0 and (i % 2 == 1):
			r *= (1.0 + ring_ridge)
		var ring_pts: Array = []
		var c: Color = col_base.lerp(col_top, t)
		for s in range(sides):
			var ang: float = TAU * float(s) / float(sides)
			var dir: Vector3 = right * cos(ang) + fwd * sin(ang)
			var pt: Vector3 = p + dir * r
			# Subtle directional shading around trunk circumference
			var shade: float = 0.88 + 0.14 * maxf(0.0, dir.x * 0.6 + dir.z * 0.4 + 0.5)
			ring_pts.append({"pos": pt, "n": dir.normalized(), "col": Color(c.r * shade, c.g * shade, c.b * shade, 1.0)})
		rings.append(ring_pts)

	for i in range(rings.size() - 1):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for s in range(sides):
			var sn: int = (s + 1) % sides
			var a: Dictionary = r0[s]
			var b: Dictionary = r0[sn]
			var c: Dictionary = r1[sn]
			var d: Dictionary = r1[s]
			_tri_n(st, a.pos, a.n, a.col, b.pos, b.n, b.col, c.pos, c.n, c.col)
			_tri_n(st, a.pos, a.n, a.col, c.pos, c.n, c.col, d.pos, d.n, d.col)

static func _tri(st: SurfaceTool, p0: Vector3, c0: Color, p1: Vector3, c1: Color, p2: Vector3, c2: Color) -> void:
	st.set_color(c0)
	st.add_vertex(p0)
	st.set_color(c1)
	st.add_vertex(p1)
	st.set_color(c2)
	st.add_vertex(p2)

static func _tri_n(st: SurfaceTool, p0: Vector3, n0: Vector3, c0: Color, p1: Vector3, n1: Vector3, c1: Color, p2: Vector3, n2: Vector3, c2: Color) -> void:
	st.set_normal(n0)
	st.set_color(c0)
	st.add_vertex(p0)
	st.set_normal(n1)
	st.set_color(c1)
	st.add_vertex(p1)
	st.set_normal(n2)
	st.set_color(c2)
	st.add_vertex(p2)

static func _add_conifer_whorl(
	st: SurfaceTool,
	center: Vector3,
	radius: float,
	height: float,
	droop: float,
	lobes: int,
	angle_offset: float,
	col_inner: Color,
	col_outer: Color,
	col_tip: Color,
	rng: RandomNumberGenerator
) -> void:
	# Multi-lobe scalloped conifer bough tier with smooth upward-blended foliage normals & drooping branch tips
	var apex := center + Vector3(0.0, height, 0.0)
	var under := center + Vector3(0.0, -droop * 0.45, 0.0)
	var pts: Array[Vector3] = []
	var norms_top: Array[Vector3] = []
	var norms_bot: Array[Vector3] = []
	var cols: Array[Color] = []
	var ring_n: int = lobes * 2
	for i in range(ring_n):
		var ang: float = angle_offset + TAU * float(i) / float(ring_n)
		var is_lobe_tip: bool = (i % 2 == 0)
		var r_mul: float = (1.0 + rng.randf_range(-0.10, 0.14)) if is_lobe_tip else rng.randf_range(0.56, 0.70)
		var y_off: float = (-droop * rng.randf_range(0.82, 1.22)) if is_lobe_tip else (-droop * 0.30)
		var p := center + Vector3(cos(ang) * radius * r_mul, y_off, sin(ang) * radius * r_mul)
		var out_dir := Vector3(cos(ang), 0.65 if is_lobe_tip else 0.80, sin(ang)).normalized()
		var bot_dir := Vector3(cos(ang) * 0.45, -0.85, sin(ang) * 0.45).normalized()
		var sun_k: float = clampf(0.5 + 0.5 * (cos(ang) * 0.55 + sin(ang) * 0.35), 0.0, 1.0)
		var c: Color = col_outer.lerp(col_tip, sun_k * (0.85 if is_lobe_tip else 0.25))
		if not is_lobe_tip:
			c = c.lerp(col_inner, 0.45)
		pts.append(p)
		norms_top.append(out_dir)
		norms_bot.append(bot_dir)
		cols.append(c)

	var apex_col: Color = col_outer.lerp(col_tip, 0.65)
	var under_col: Color = col_inner.darkened(0.28)
	for i in range(ring_n):
		var j: int = (i + 1) % ring_n
		# Top sloped bough skirt with smooth foliage normals
		_tri_n(st, apex, Vector3.UP, apex_col, pts[i], norms_top[i], cols[i], pts[j], norms_top[j], cols[j])
		# Shaded underside so viewing from below/low-pass looks solid & deep
		_tri_n(st, under, Vector3.DOWN, under_col, pts[j], norms_bot[j], cols[j].darkened(0.25), pts[i], norms_bot[i], cols[i].darkened(0.25))

static func _add_sculpted_blob(
	st: SurfaceTool,
	center: Vector3,
	radii: Vector3,
	col_bottom: Color,
	col_mid: Color,
	col_top: Color,
	rng: RandomNumberGenerator,
	lat_steps: int = 5,
	lon_steps: int = 10
) -> void:
	# Organic smooth-normal foliage cluster with upward-biased canopy normals & bottom-to-top AO
	var grid: Array[Array] = []
	var top_pt := center + Vector3(0.0, radii.y * rng.randf_range(0.95, 1.08), 0.0)
	var bot_pt := center + Vector3(0.0, -radii.y * rng.randf_range(0.75, 0.90), 0.0)
	var top_col := col_top
	var bot_col := col_bottom

	for la in range(1, lat_steps):
		var v: float = float(la) / float(lat_steps) # 0=top, 1=bottom
		var phi: float = PI * v
		var sin_p: float = sin(phi)
		var cos_p: float = cos(phi)
		var row: Array = []
		for lo in range(lon_steps):
			var theta: float = TAU * float(lo) / float(lon_steps) + float(la) * 0.35
			var n_dir := Vector3(sin_p * cos(theta), cos_p, sin_p * sin(theta))
			var lump: float = 0.88 + 0.22 * sin(theta * 3.0 + float(la) * 1.7) * 0.5 + 0.08 * cos(theta * 5.0 - float(la) * 1.1) + rng.randf_range(-0.05, 0.06)
			var pt := center + Vector3(n_dir.x * radii.x * lump, n_dir.y * radii.y * lump, n_dir.z * radii.z * lump)
			# Smooth foliage normal: blend radial outward normal with upward sky-light bias
			var smooth_n := (n_dir * 0.72 + Vector3.UP * 0.28).normalized()
			var h_t: float = clampf((n_dir.y + 1.0) * 0.5, 0.0, 1.0)
			var sun_t: float = clampf(0.5 + 0.5 * (n_dir.x * 0.6 + n_dir.y * 0.6 + n_dir.z * 0.3), 0.0, 1.0)
			var col: Color = col_bottom.lerp(col_mid, clampf(h_t * 1.35, 0.0, 1.0)).lerp(col_top, clampf((h_t - 0.32) * 1.25 * sun_t, 0.0, 1.0))
			row.append({"pos": pt, "n": smooth_n, "col": col})
		grid.append(row)

	# Top cap
	var first_row: Array = grid[0]
	for lo in range(lon_steps):
		var ln: int = (lo + 1) % lon_steps
		_tri_n(st, top_pt, Vector3.UP, top_col, first_row[lo].pos, first_row[lo].n, first_row[lo].col, first_row[ln].pos, first_row[ln].n, first_row[ln].col)
	# Middle bands
	for r in range(grid.size() - 1):
		var r0: Array = grid[r]
		var r1: Array = grid[r + 1]
		for lo in range(lon_steps):
			var ln: int = (lo + 1) % lon_steps
			_tri_n(st, r0[lo].pos, r0[lo].n, r0[lo].col, r1[ln].pos, r1[ln].n, r1[ln].col, r0[ln].pos, r0[ln].n, r0[ln].col)
			_tri_n(st, r0[lo].pos, r0[lo].n, r0[lo].col, r1[lo].pos, r1[lo].n, r1[lo].col, r1[ln].pos, r1[ln].n, r1[ln].col)
	# Bottom cap
	var last_row: Array = grid[grid.size() - 1]
	var bot_n := Vector3(0.0, -0.85, 0.0).normalized()
	for lo in range(lon_steps):
		var ln: int = (lo + 1) % lon_steps
		_tri_n(st, bot_pt, bot_n, bot_col, last_row[ln].pos, last_row[ln].n, last_row[ln].col, last_row[lo].pos, last_row[lo].n, last_row[lo].col)

# ==============================================================================
# PROTOTYPE 1: COASTAL REDWOOD / DOUGLAS FIR (26m tall)
# ==============================================================================
static func _build_coastal_redwood(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var mesh := ArrayMesh.new()

	# Surface 0: Cinnamon-red furrowed redwood trunk + buttress root flare
	var st_bark := SurfaceTool.new()
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine: Array[Vector3] = [
		Vector3(0.0, -0.4, 0.0),
		Vector3(0.04, 1.6, -0.02),
		Vector3(0.08, 6.2, 0.04),
		Vector3(-0.04, 12.5, 0.06),
		Vector3(0.02, 18.8, -0.03),
		Vector3(0.0, 24.2, 0.0),
	]
	var radii: Array[float] = [1.45, 0.96, 0.72, 0.50, 0.28, 0.08]
	_add_tapered_tube(st_bark, spine, radii, 8, Color("4a271a"), Color("6c3824"))
	st_bark.index()
	st_bark.generate_normals()
	st_bark.commit(mesh)
	mesh.surface_set_material(0, _make_bark_material())

	# Surface 1: 8 layered scalloped evergreen bough tiers from 6.5m to 26.2m
	var st_fol := SurfaceTool.new()
	st_fol.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_in := Color("122a1b")
	var col_mid := Color("1f4d2e")
	var col_tip := Color("3b7a44")
	var tiers := [
		{"y": 6.8,  "r": 4.9, "h": 3.4, "d": 1.35, "lobes": 7},
		{"y": 9.4,  "r": 4.6, "h": 3.2, "d": 1.20, "lobes": 7},
		{"y": 12.0, "r": 4.1, "h": 3.1, "d": 1.05, "lobes": 6},
		{"y": 14.5, "r": 3.5, "h": 2.9, "d": 0.90, "lobes": 6},
		{"y": 16.9, "r": 2.9, "h": 2.8, "d": 0.75, "lobes": 6},
		{"y": 19.2, "r": 2.3, "h": 2.6, "d": 0.62, "lobes": 5},
		{"y": 21.4, "r": 1.7, "h": 2.5, "d": 0.48, "lobes": 5},
		{"y": 23.4, "r": 1.05,"h": 2.8, "d": 0.30, "lobes": 5},
	]
	for idx in range(tiers.size()):
		var td: Dictionary = tiers[idx]
		var t_h: float = float(idx) / float(tiers.size() - 1)
		var c_out := col_mid.lerp(col_tip, t_h * 0.35)
		var c_top := col_tip.lightened(t_h * 0.14)
		var sway := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
		_add_conifer_whorl(
			st_fol,
			Vector3(0.0, td.y, 0.0) + sway,
			td.r, td.h, td.d, td.lobes,
			float(idx) * 0.73,
			col_in, c_out, c_top, rng
		)
	st_fol.commit(mesh)
	mesh.surface_set_material(1, _make_foliage_material(false))
	return mesh

# ==============================================================================
# PROTOTYPE 2: ALPINE SNOW-TIPPED SPRUCE (20.5m tall)
# ==============================================================================
static func _build_alpine_spruce(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 17
	var mesh := ArrayMesh.new()

	# Surface 0: Dark weathered alpine bark
	var st_bark := SurfaceTool.new()
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine: Array[Vector3] = [
		Vector3(0.0, -0.35, 0.0),
		Vector3(0.0, 2.2, 0.0),
		Vector3(0.05, 8.5, -0.04),
		Vector3(-0.03, 14.5, 0.03),
		Vector3(0.0, 19.2, 0.0),
	]
	var radii: Array[float] = [0.95, 0.62, 0.44, 0.24, 0.06]
	_add_tapered_tube(st_bark, spine, radii, 7, Color("2e2520"), Color("42362f"))
	st_bark.index()
	st_bark.generate_normals()
	st_bark.commit(mesh)
	mesh.surface_set_material(0, _make_bark_material())

	# Surface 1: Dense blue-spruce whorls with snow-frosted upper tips
	var st_fol := SurfaceTool.new()
	st_fol.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_in := Color("122226")
	var col_spruce := Color("214247")
	var col_frost := Color("d6e6f2")
	var tiers := [
		{"y": 3.0,  "r": 4.2, "h": 3.0, "d": 1.45, "lobes": 8, "snow": 0.18},
		{"y": 5.3,  "r": 3.9, "h": 2.9, "d": 1.35, "lobes": 7, "snow": 0.28},
		{"y": 7.6,  "r": 3.5, "h": 2.8, "d": 1.20, "lobes": 7, "snow": 0.40},
		{"y": 9.9,  "r": 3.0, "h": 2.7, "d": 1.05, "lobes": 6, "snow": 0.54},
		{"y": 12.1, "r": 2.5, "h": 2.6, "d": 0.90, "lobes": 6, "snow": 0.68},
		{"y": 14.2, "r": 1.95,"h": 2.5, "d": 0.72, "lobes": 5, "snow": 0.80},
		{"y": 16.2, "r": 1.35,"h": 2.4, "d": 0.52, "lobes": 5, "snow": 0.90},
		{"y": 18.0, "r": 0.80,"h": 2.6, "d": 0.30, "lobes": 5, "snow": 0.96},
	]
	for idx in range(tiers.size()):
		var td: Dictionary = tiers[idx]
		var tip_c := col_spruce.lerp(col_frost, td.snow)
		var out_c := col_spruce.lerp(col_frost, td.snow * 0.42)
		_add_conifer_whorl(
			st_fol,
			Vector3(0.0, td.y, 0.0),
			td.r, td.h, td.d, td.lobes,
			float(idx) * 0.89,
			col_in, out_c, tip_c, rng
		)
	st_fol.commit(mesh)
	mesh.surface_set_material(1, _make_foliage_material(false))
	return mesh

# ==============================================================================
# PROTOTYPE 3: PACIFIC COCONUT PALM (16.8m tall)
# ==============================================================================
static func _build_tropical_palm(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 41
	var mesh := ArrayMesh.new()

	# Surface 0: Gracefully curved, ringed sandy-brown palm trunk + coconuts
	var st_bark := SurfaceTool.new()
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine: Array[Vector3] = []
	var radii: Array[float] = []
	var segs := 12
	var total_h := 14.8
	var lean_x := 2.45
	var lean_z := 0.85
	for i in range(segs + 1):
		var t: float = float(i) / float(segs)
		# Classic S-curve coastal lean
		var curve: float = pow(t, 1.35) - 0.14 * sin(t * PI)
		var p := Vector3(lean_x * curve, -0.3 + (total_h + 0.3) * t, lean_z * curve)
		var r: float = lerpf(0.72, 0.28, pow(t, 0.65))
		if i == 0:
			r = 0.96
		spine.append(p)
		radii.append(r)
	_add_tapered_tube(st_bark, spine, radii, 7, Color("6b5642"), Color("8e7558"), 0.07)

	# Coconut cluster tucked beneath the crown
	var crown := spine[spine.size() - 1]
	for ci in range(5):
		var cang: float = TAU * float(ci) / 5.0 + 0.3
		var cpos := crown + Vector3(cos(cang) * 0.42, -0.45, sin(cang) * 0.42)
		_add_sculpted_blob(st_bark, cpos, Vector3(0.24, 0.28, 0.24), Color("3c2814"), Color("5c3d1e"), Color("785226"), rng, 3, 5)
	st_bark.generate_normals()
	st_bark.commit(mesh)
	mesh.surface_set_material(0, _make_bark_material())

	# Surface 1: 13 arched pinnate palm fronds (double-sided folded V-blades)
	var st_fol := SurfaceTool.new()
	st_fol.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frond_count := 13
	var col_stem := Color("244f1c")
	var col_mid := Color("3b7d26")
	var col_tip := Color("76b83e")
	for fi in range(frond_count):
		var is_upper: bool = (fi % 2 == 1)
		var ang: float = TAU * float(fi) / float(frond_count) + rng.randf_range(-0.10, 0.10)
		var fwd := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-fwd.z, 0.0, fwd.x)
		var frond_len: float = rng.randf_range(5.2, 6.2) if not is_upper else rng.randf_range(4.1, 5.0)
		var lift: float = rng.randf_range(1.8, 2.5) if is_upper else rng.randf_range(0.7, 1.3)
		var droop: float = rng.randf_range(2.6, 3.6) if not is_upper else rng.randf_range(1.3, 2.1)
		var f_segs := 6
		var prev_c := crown + Vector3(0.0, 0.15, 0.0)
		var prev_l := prev_c
		var prev_r := prev_c
		var prev_col := col_stem
		for s in range(1, f_segs + 1):
			var u: float = float(s) / float(f_segs)
			var arch_y: float = sin(u * PI * 0.72) * lift - pow(u, 2.1) * droop
			var cur_c := crown + Vector3(0.0, 0.15, 0.0) + fwd * (u * frond_len) + Vector3(0.0, arch_y, 0.0)
			# Leaflet blade width tapers at base and tip, folded downward into a V-profile
			var width: float = sin(pow(u, 0.78) * PI) * 1.15
			var v_fold: float = -width * 0.34
			var cur_l := cur_c + side * width + Vector3(0.0, v_fold, 0.0)
			var cur_r := cur_c - side * width + Vector3(0.0, v_fold, 0.0)
			var cur_col: Color = col_stem.lerp(col_mid, clampf(u * 1.5, 0.0, 1.0)).lerp(col_tip, pow(u, 1.4))
			var edge_col: Color = cur_col.lightened(0.08)
			if s == 1:
				_tri(st_fol, prev_c, prev_col, cur_c, cur_col, cur_l, edge_col)
				_tri(st_fol, prev_c, prev_col, cur_r, edge_col, cur_c, cur_col)
			else:
				_tri(st_fol, prev_c, prev_col, cur_c, cur_col, cur_l, edge_col)
				_tri(st_fol, prev_c, prev_col, cur_l, edge_col, prev_l, prev_col.lightened(0.06))
				_tri(st_fol, prev_c, prev_col, prev_r, prev_col.lightened(0.06), cur_r, edge_col)
				_tri(st_fol, prev_c, prev_col, cur_r, edge_col, cur_c, cur_col)
			prev_c = cur_c
			prev_l = cur_l
			prev_r = cur_r
			prev_col = cur_col

	st_fol.generate_normals()
	st_fol.commit(mesh)
	mesh.surface_set_material(1, _make_foliage_material(true))
	return mesh

# ==============================================================================
# PROTOTYPE 4: BROADLEAF OAK / URBAN MAPLE (17.5m tall, 14.2m canopy)
# ==============================================================================
static func _build_broadleaf_oak(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 99
	var mesh := ArrayMesh.new()

	# Surface 0: Sturdy gnarled trunk splitting into 5 major boughs
	var st_bark := SurfaceTool.new()
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark_lo := Color("3b2c22")
	var bark_hi := Color("594435")
	var trunk_spine: Array[Vector3] = [
		Vector3(0.0, -0.35, 0.0),
		Vector3(0.06, 1.8, -0.04),
		Vector3(-0.08, 4.5, 0.06),
		Vector3(0.04, 6.8, 0.0),
	]
	var trunk_radii: Array[float] = [1.28, 0.88, 0.72, 0.56]
	_add_tapered_tube(st_bark, trunk_spine, trunk_radii, 8, bark_lo, bark_hi)

	var branch_tips: Array[Vector3] = []
	var limb_defs := [
		{"ang": 0.25, "reach": 4.2, "y_end": 11.4},
		{"ang": 1.55, "reach": 4.5, "y_end": 10.8},
		{"ang": 2.75, "reach": 3.9, "y_end": 11.9},
		{"ang": 4.05, "reach": 4.4, "y_end": 10.6},
		{"ang": 5.30, "reach": 3.6, "y_end": 12.2},
	]
	for ld in limb_defs:
		var ang: float = float(ld.ang)
		var reach: float = float(ld.reach)
		var y_end: float = float(ld.y_end)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p0: Vector3 = Vector3(0.0, 6.2, 0.0) + dir * 0.25
		var p1: Vector3 = Vector3(0.0, 8.6, 0.0) + dir * (reach * 0.52)
		var p2: Vector3 = Vector3(0.0, y_end, 0.0) + dir * reach
		var limb_spine: Array[Vector3] = [p0, p1, p2]
		var limb_radii: Array[float] = [0.42, 0.28, 0.14]
		_add_tapered_tube(st_bark, limb_spine, limb_radii, 6, bark_hi, bark_hi.lightened(0.08))
		branch_tips.append(p2)

	st_bark.index()
	st_bark.generate_normals()
	st_bark.commit(mesh)
	mesh.surface_set_material(0, _make_bark_material())

	# Surface 1: Sculpted multi-lobed deciduous crown (smooth upward-biased canopy normals + 10 organic clusters)
	var st_fol := SurfaceTool.new()
	st_fol.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_shadow := Color("1c3b1a")
	var col_mid := Color("346e26")
	var col_sun := Color("63a838")

	# Central upper dome
	_add_sculpted_blob(st_fol, Vector3(0.0, 14.0, 0.0), Vector3(4.5, 3.6, 4.3), col_shadow, col_mid, col_sun.lightened(0.08), rng, 5, 10)
	# Limb canopy lobes
	for idx in range(branch_tips.size()):
		var tip: Vector3 = branch_tips[idx]
		var rx: float = rng.randf_range(3.0, 3.9)
		var ry: float = rng.randf_range(2.3, 3.0)
		var rz: float = rng.randf_range(3.0, 3.8)
		_add_sculpted_blob(st_fol, tip + Vector3(0.0, 0.85, 0.0), Vector3(rx, ry, rz), col_shadow, col_mid, col_sun, rng, 5, 10)
	# Mid-crown & shoulder filler clusters for rich volumetric silhouette
	_add_sculpted_blob(st_fol, Vector3(2.1, 12.8, -1.8), Vector3(3.3, 2.6, 3.1), col_shadow, col_mid, col_sun, rng, 4, 9)
	_add_sculpted_blob(st_fol, Vector3(-2.3, 12.4, 1.7), Vector3(3.4, 2.5, 3.3), col_shadow, col_mid, col_sun, rng, 4, 9)
	_add_sculpted_blob(st_fol, Vector3(-1.4, 14.6, -2.1), Vector3(2.8, 2.2, 2.7), col_shadow, col_mid, col_sun.lightened(0.10), rng, 4, 8)
	_add_sculpted_blob(st_fol, Vector3(1.9, 13.9, 2.0), Vector3(2.9, 2.3, 2.8), col_shadow, col_mid, col_sun.lightened(0.06), rng, 4, 8)

	st_fol.commit(mesh)
	mesh.surface_set_material(1, _make_foliage_material(false))
	return mesh

# ==============================================================================
# OPTIMIZED SPATIALLY-CHUNKED MULTIMESH FOREST GENERATORS
# Zero physics raycasts, cached meshes, 3x3 frustum-culled MultiMesh chunks,
# GPU distance culling, and automatic runway/target keep-out filtering.
# ==============================================================================

static func _is_excluded(wx: float, wz: float, keepouts: Array) -> bool:
	for ko in keepouts:
		# Vector3(cx, cz, radius) or Vector4(cx, cz, half_x, half_z)
		if ko is Vector3:
			var dx: float = wx - ko.x
			var dz: float = wz - ko.y
			if dx * dx + dz * dz < ko.z * ko.z:
				return true
		elif ko is Vector4:
			if absf(wx - ko.x) < ko.z and absf(wz - ko.y) < ko.w:
				return true
	return false

static func _collect_meta_keepouts(root: Node3D, extra_keepouts: Array = []) -> Array:
	var keepouts: Array = []
	for ko in extra_keepouts:
		keepouts.append(ko)
	if root.has_meta("team_runways"):
		var rws = root.get_meta("team_runways")
		if rws is Array:
			for rw in rws:
				if rw is Dictionary and rw.has("center"):
					var c: Vector3 = rw["center"]
					var w: float = float(rw.get("width", 44.0)) * 0.5 + 115.0
					var l: float = float(rw.get("length", 620.0)) * 0.5 + 140.0
					keepouts.append(Vector4(c.x, c.z, w, l))
	if root.has_meta("ground_targets"):
		var tgts = root.get_meta("ground_targets")
		if tgts is Array:
			for tg in tgts:
				if tg is Dictionary and tg.has("pos"):
					var p: Vector3 = tg["pos"]
					keepouts.append(Vector3(p.x, p.z, 78.0))
	return keepouts

static func _commit_chunked_multimeshes(
	parent: Node3D,
	group_name: String,
	buckets_by_arch: Dictionary,
	grid_divs: int,
	min_x: float,
	max_x: float,
	min_z: float,
	max_z: float,
	vis_range: float = 3400.0
) -> Node3D:
	var forest_root := Node3D.new()
	forest_root.name = group_name
	parent.add_child(forest_root)

	var span_x: float = maxf(1.0, max_x - min_x)
	var span_z: float = maxf(1.0, max_z - min_z)

	for arch in buckets_by_arch:
		var xforms: Array = buckets_by_arch[arch]
		if xforms.is_empty():
			continue
		var mesh: ArrayMesh = get_cached_mesh(str(arch))
		# Partition into grid_divs x grid_divs spatial cells for fast frustum & distance culling
		var cells: Dictionary = {}
		for xf in xforms:
			var t: Transform3D = xf
			var cx: int = clampi(int(((t.origin.x - min_x) / span_x) * float(grid_divs)), 0, grid_divs - 1)
			var cz: int = clampi(int(((t.origin.z - min_z) / span_z) * float(grid_divs)), 0, grid_divs - 1)
			var key: int = cz * grid_divs + cx
			if not cells.has(key):
				cells[key] = []
			cells[key].append(t)

		for key in cells:
			var list: Array = cells[key]
			if list.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = list.size()
			for idx in range(list.size()):
				mm.set_instance_transform(idx, list[idx])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_c%d" % [str(arch), int(key)]
			mmi.multimesh = mm
			mmi.visibility_range_end = vis_range
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			forest_root.add_child(mmi)

	return forest_root

static func _sample_hm(heights: PackedFloat32Array, grid: int, world_w: float, world_h: float, wx: float, wz: float) -> float:
	# Conservative minimum of both cell triangle diagonals (matches BOTH visual TerrainMesh i00->i11
	# AND Godot HeightMapShape3D physics collider i10->i01) so ZERO trees ever float on cell diagonals!
	var u: float = clampf((wx / world_w + 0.5) * float(grid - 1), 0.0, float(grid - 1) - 0.001)
	var v: float = clampf((wz / world_h + 0.5) * float(grid - 1), 0.0, float(grid - 1) - 0.001)
	var x0: int = int(u)
	var z0: int = int(v)
	var x1: int = mini(x0 + 1, grid - 1)
	var z1: int = mini(z0 + 1, grid - 1)
	var fx: float = u - float(x0)
	var fz: float = v - float(z0)
	var h00: float = heights[z0 * grid + x0]
	var h10: float = heights[z0 * grid + x1]
	var h01: float = heights[z1 * grid + x0]
	var h11: float = heights[z1 * grid + x1]
	var h_diag_a: float = (h00 + fx * (h10 - h00) + fz * (h11 - h10)) if (fx >= fz) else (h00 + fz * (h01 - h00) + fx * (h11 - h01))
	var h_diag_b: float = (h00 + fx * (h10 - h00) + fz * (h01 - h00)) if (fx + fz <= 1.0) else (h11 + (1.0 - fx) * (h01 - h11) + (1.0 - fz) * (h10 - h11))
	return minf(h_diag_a, h_diag_b)

static func _pick_archetype_for_height(biome_rules: Array, h: float, rng: RandomNumberGenerator) -> String:
	# biome_rules: Array of {arch, weight, min_h, max_h}
	var total_w: float = 0.0
	for rule in biome_rules:
		if h >= float(rule.get("min_h", -9999.0)) and h <= float(rule.get("max_h", 9999.0)):
			total_w += float(rule.get("weight", 1.0))
	if total_w <= 0.0001:
		return str(biome_rules[0].arch)
	var pick: float = rng.randf() * total_w
	var acc: float = 0.0
	for rule in biome_rules:
		if h >= float(rule.get("min_h", -9999.0)) and h <= float(rule.get("max_h", 9999.0)):
			acc += float(rule.get("weight", 1.0))
			if pick <= acc:
				return str(rule.arch)
	return str(biome_rules[0].arch)

static func populate_heightmap_forest(
	parent: Node3D,
	heights: PackedFloat32Array,
	grid: int,
	world_w: float,
	world_h: float,
	min_h: float,
	max_h: float,
	count: int,
	seed_val: int,
	biome_rules: Array,
	extra_keepouts: Array = [],
	max_slope_15m: float = 10.5
) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var keepouts := _collect_meta_keepouts(parent, extra_keepouts)
	var buckets: Dictionary = {}
	var placed: int = 0
	var occupied: Dictionary = {} # coarse 18m spatial hash to prevent tree stacking
	var half_w: float = world_w * 0.46
	var half_h: float = world_h * 0.46

	for _attempt in range(count * 8):
		if placed >= count:
			break
		var wx: float = rng.randf_range(-half_w, half_w)
		var wz: float = rng.randf_range(-half_h, half_h)
		var cell_key := Vector2i(int(floor(wx / 18.0)), int(floor(wz / 18.0)))
		if occupied.has(cell_key):
			continue
		if _is_excluded(wx, wz, keepouts):
			continue
		var h: float = _sample_hm(heights, grid, world_w, world_h, wx, wz)
		if h < min_h or h > max_h:
			continue
		# 4-directional slope check (+X, -X, +Z, -Z) so trees NEVER perch on sheer cliff lips!
		var h_px: float = _sample_hm(heights, grid, world_w, world_h, wx + 14.0, wz)
		var h_nx: float = _sample_hm(heights, grid, world_w, world_h, wx - 14.0, wz)
		var h_pz: float = _sample_hm(heights, grid, world_w, world_h, wx, wz + 14.0)
		var h_nz: float = _sample_hm(heights, grid, world_w, world_h, wx, wz - 14.0)
		var max_dh: float = maxf(maxf(absf(h_px - h), absf(h_nx - h)), maxf(absf(h_pz - h), absf(h_nz - h)))
		if max_dh > max_slope_15m:
			continue
		# Anchor trunk to the lowest terrain point across its +/- 2.2m root footprint so zero overhang ever floats!
		var min_foot_h: float = h
		for off in [Vector2(2.2, 0.0), Vector2(-2.2, 0.0), Vector2(0.0, 2.2), Vector2(0.0, -2.2)]:
			min_foot_h = minf(min_foot_h, _sample_hm(heights, grid, world_w, world_h, wx + off.x, wz + off.y))
		if min_foot_h < min_h - 2.0:
			continue
		occupied[cell_key] = true
		var arch: String = _pick_archetype_for_height(biome_rules, h, rng)
		var sc: float = rng.randf_range(0.84, 1.38)
		var sy: float = sc * rng.randf_range(0.90, 1.18)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		b = b.rotated(Vector3.RIGHT, rng.randf_range(-0.045, 0.045))
		b = b.rotated(Vector3.FORWARD, rng.randf_range(-0.045, 0.045))
		b = b.scaled(Vector3(sc, sy, sc))
		if not buckets.has(arch):
			buckets[arch] = []
		buckets[arch].append(Transform3D(b, Vector3(wx, min_foot_h - 0.95, wz)))
		placed += 1

	return _commit_chunked_multimeshes(parent, "InstancedForest", buckets, 3, -half_w, half_w, -half_h, half_h, 3400.0)

static func populate_mesh_forest(
	parent: Node3D,
	terrain_mesh_instance: MeshInstance3D,
	min_h: float,
	max_h: float,
	count: int,
	seed_val: int,
	biome_rules: Array,
	keepouts: Array = [],
	min_normal_y: float = 0.72,
	max_radius: float = 5400.0
) -> Node3D:
	if terrain_mesh_instance == null or terrain_mesh_instance.mesh == null:
		return null
	var arrays := terrain_mesh_instance.mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return null
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var vcount: int = verts.size()
	if vcount == 0:
		return null
	var has_norms: bool = norms.size() == vcount
	var xf_world: Transform3D = terrain_mesh_instance.transform
	if terrain_mesh_instance.get_parent() is Node3D:
		xf_world = (terrain_mesh_instance.get_parent() as Node3D).transform * xf_world
	var basis_n: Basis = xf_world.basis.orthonormalized()

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var buckets: Dictionary = {}
	var occupied: Dictionary = {}
	var placed: int = 0
	var max_r_sq: float = max_radius * max_radius
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_z: float = 1e9
	var max_z: float = -1e9

	for _attempt in range(count * 12):
		if placed >= count:
			break
		var vi: int = rng.randi_range(0, vcount - 1)
		if has_norms:
			var wn: Vector3 = basis_n * norms[vi]
			if wn.y < min_normal_y:
				continue
		var wp: Vector3 = xf_world * verts[vi]
		if wp.y < min_h or wp.y > max_h:
			continue
		if wp.x * wp.x + wp.z * wp.z > max_r_sq:
			continue
		var cell_key := Vector2i(int(floor(wp.x / 22.0)), int(floor(wp.z / 22.0)))
		if occupied.has(cell_key):
			continue
		if _is_excluded(wp.x, wp.z, keepouts):
			continue
		occupied[cell_key] = true
		min_x = minf(min_x, wp.x)
		max_x = maxf(max_x, wp.x)
		min_z = minf(min_z, wp.z)
		max_z = maxf(max_z, wp.z)
		var arch: String = _pick_archetype_for_height(biome_rules, wp.y, rng)
		var sc: float = rng.randf_range(0.86, 1.42)
		var sy: float = sc * rng.randf_range(0.92, 1.20)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		b = b.rotated(Vector3.RIGHT, rng.randf_range(-0.04, 0.04))
		b = b.rotated(Vector3.FORWARD, rng.randf_range(-0.04, 0.04))
		b = b.scaled(Vector3(sc, sy, sc))
		if not buckets.has(arch):
			buckets[arch] = []
		buckets[arch].append(Transform3D(b, Vector3(wp.x, wp.y - 0.85, wp.z)))
		placed += 1

	if placed == 0:
		return null
	return _commit_chunked_multimeshes(parent, "BigSurForest", buckets, 3, min_x, max_x, min_z, max_z, 3400.0)

