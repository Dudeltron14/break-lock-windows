extends RefCounted
class_name CombatPropsBuilder

# ==============================================================================
# HIGH-CRAFT 3D AIR-COMBAT & DYNAMIC ASSETS BUILDER (game/combat_props_builder.gd)
# Modular procedural 3D meshes, PBR materials & shader setups for:
#   1. E-3 Sentry AWACS / KC-135 Tanker Aircraft (SurfaceTool lofted airframe)
#   2. Big Sur Offshore Supercarrier Decks (flared hull, angled deck, island)
#   3. Dedicated In-Flight Rockets, Mk-82/JDAM Bombs, Billboard Flares & Smoke
#   4. Fresnel Hex-Grid Spawn Shield & Sculpted Metallic Gold Ace Halo Crown
#   5. Twin-35mm SPAAG/CIWS AAA Turrets & Patriot/S-300 Quad-Canister SAM TELs
#   6. Playable Aircraft (F-16 / F/A-18F) Smooth-Normal & PBR Material Polish
# ==============================================================================

static var _smoothed_mesh_cache: Dictionary = {}

# ------------------------------------------------------------------------------
# SHARED MATERIAL & PRIMITIVE HELPERS
# ------------------------------------------------------------------------------
static func _mat(col: Color, rough: float = 0.50, metal: float = 0.25, emit_e: float = 0.0, emit_col: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.01:
		m.emission_enabled = true
		m.emission = emit_col if emit_col != Color.BLACK else col
		m.emission_energy_multiplier = emit_e
	return m

static func _box(parent: Node3D, sz: Vector3, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO, cast_sh: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not cast_sh:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 16, cast_sh: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not cast_sh:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

# Loft a closed ring of cross-sections (Array of PackedVector3Array, all same ring size)
static func _loft_rings(rings: Array, mat: Material, cap_start: bool = true, cap_end: bool = true, smooth: bool = true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_rings: int = rings.size()
	if n_rings < 2:
		return ArrayMesh.new()
	var segs: int = (rings[0] as PackedVector3Array).size()
	for r in range(n_rings - 1):
		var a: PackedVector3Array = rings[r]
		var b: PackedVector3Array = rings[r + 1]
		var v0: float = float(r) / float(n_rings - 1)
		var v1: float = float(r + 1) / float(n_rings - 1)
		for i in range(segs):
			var j: int = (i + 1) % segs
			var u0: float = float(i) / float(segs)
			var u1: float = float(i + 1) / float(segs)
			if smooth:
				st.set_smooth_group(0)
			else:
				st.set_smooth_group(-1)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(a[i])
			st.set_uv(Vector2(u0, v1)); st.add_vertex(b[i])
			st.set_uv(Vector2(u1, v1)); st.add_vertex(b[j])
			st.set_uv(Vector2(u0, v0)); st.add_vertex(a[i])
			st.set_uv(Vector2(u1, v1)); st.add_vertex(b[j])
			st.set_uv(Vector2(u1, v0)); st.add_vertex(a[j])
	if cap_start:
		var r0: PackedVector3Array = rings[0]
		var c0 := Vector3.ZERO
		for p in r0:
			c0 += p
		c0 /= float(segs)
		for i in range(segs):
			var j: int = (i + 1) % segs
			st.set_smooth_group(-1)
			st.add_vertex(c0)
			st.add_vertex(r0[i])
			st.add_vertex(r0[j])
	if cap_end:
		var rn: PackedVector3Array = rings[n_rings - 1]
		var cn := Vector3.ZERO
		for p in rn:
			cn += p
		cn /= float(segs)
		for i in range(segs):
			var j: int = (i + 1) % segs
			st.set_smooth_group(-1)
			st.add_vertex(cn)
			st.add_vertex(rn[j])
			st.add_vertex(rn[i])
	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() > 0 and mat != null:
		mesh.surface_set_material(0, mat)
	return mesh

static func _ellipse_ring(z_pos: float, rx: float, ry: float, y_center: float, segs: int = 20) -> PackedVector3Array:
	var pts := PackedVector3Array()
	pts.resize(segs)
	for i in range(segs):
		var ang: float = TAU * float(i) / float(segs)
		pts[i] = Vector3(cos(ang) * rx, y_center + sin(ang) * ry, z_pos)
	return pts

# Symmetric NACA-like airfoil ring at span coordinate `x_pos` (horizontal wing)
static func _wing_airfoil_ring(x_pos: float, z_le: float, z_te: float, y_mid: float, thick: float) -> PackedVector3Array:
	var c: float = z_te - z_le
	var ht: float = thick * 0.5
	# 10-point closed airfoil loop around chord (counter-clockwise looking from +X)
	return PackedVector3Array([
		Vector3(x_pos, y_mid, z_le),
		Vector3(x_pos, y_mid + ht * 0.68, z_le + c * 0.12),
		Vector3(x_pos, y_mid + ht * 1.00, z_le + c * 0.32),
		Vector3(x_pos, y_mid + ht * 0.72, z_le + c * 0.62),
		Vector3(x_pos, y_mid + ht * 0.22, z_le + c * 0.88),
		Vector3(x_pos, y_mid, z_te),
		Vector3(x_pos, y_mid - ht * 0.16, z_le + c * 0.86),
		Vector3(x_pos, y_mid - ht * 0.48, z_le + c * 0.58),
		Vector3(x_pos, y_mid - ht * 0.68, z_le + c * 0.30),
		Vector3(x_pos, y_mid - ht * 0.45, z_le + c * 0.12),
	])

# Vertical fin airfoil ring at height `y_pos`
static func _vfin_airfoil_ring(y_pos: float, z_le: float, z_te: float, thick: float) -> PackedVector3Array:
	var c: float = z_te - z_le
	var ht: float = thick * 0.5
	return PackedVector3Array([
		Vector3(0.0, y_pos, z_le),
		Vector3(ht * 0.72, y_pos, z_le + c * 0.16),
		Vector3(ht * 1.00, y_pos, z_le + c * 0.36),
		Vector3(ht * 0.62, y_pos, z_le + c * 0.68),
		Vector3(0.0, y_pos, z_te),
		Vector3(-ht * 0.62, y_pos, z_le + c * 0.68),
		Vector3(-ht * 1.00, y_pos, z_le + c * 0.36),
		Vector3(-ht * 0.72, y_pos, z_le + c * 0.16),
	])

# ==============================================================================
# 1. E-3 SENTRY AWACS / KC-135 TANKER AIRCRAFT
# ==============================================================================
static func build_awacs_tanker_airframe(plane_root: Node3D) -> Node3D:
	var airframe_mat := _mat(Color(0.72, 0.75, 0.78), 0.42, 0.28)
	var belly_mat := _mat(Color(0.56, 0.60, 0.64), 0.48, 0.32)
	var radome_mat := _mat(Color(0.18, 0.20, 0.23), 0.55, 0.20)
	var cockpit_mat := _mat(Color(0.07, 0.13, 0.19), 0.08, 0.72)
	cockpit_mat.clearcoat_enabled = true
	cockpit_mat.clearcoat = 0.85
	var engine_cowl_mat := _mat(Color(0.64, 0.68, 0.72), 0.36, 0.42)
	var intake_lip_mat := _mat(Color(0.84, 0.87, 0.90), 0.18, 0.88)
	var exhaust_mat := _mat(Color(0.16, 0.17, 0.19), 0.45, 0.78)
	var dome_white_mat := _mat(Color(0.84, 0.86, 0.88), 0.38, 0.18)
	var dome_stripe_mat := _mat(Color(0.10, 0.11, 0.13), 0.48, 0.22)
	var cheatline_mat := _mat(Color(0.18, 0.24, 0.34), 0.45, 0.25)
	var nav_red := _mat(Color(1.0, 0.18, 0.14), 0.2, 0.1, 3.5)
	var nav_grn := _mat(Color(0.18, 1.0, 0.38), 0.2, 0.1, 3.5)

	# --- 1A. Lofted Ogive Fuselage (Nose tip z=-21.5 -> Tailcone z=+21.2) ---
	var fuse_sections := [
		[-19.2, 1.05, 1.00, -0.35],
		[-17.4, 1.68, 1.62, -0.15],
		[-15.0, 2.08, 2.15, 0.05],
		[-12.0, 2.18, 2.30, 0.08],
		[-4.0,  2.20, 2.32, 0.08],
		[6.0,   2.20, 2.32, 0.08],
		[11.5,  2.05, 2.16, 0.18],
		[16.0,  1.45, 1.55, 0.48],
		[19.2,  0.78, 0.88, 0.82],
		[21.2,  0.22, 0.28, 1.02],
	]
	var fuse_rings: Array = []
	for s in fuse_sections:
		fuse_rings.append(_ellipse_ring(float(s[0]), float(s[1]), float(s[2]), float(s[3]), 24))
	var fuse_mi := MeshInstance3D.new()
	fuse_mi.name = "Fuselage"
	fuse_mi.mesh = _loft_rings(fuse_rings, airframe_mat, true, true, true)
	plane_root.add_child(fuse_mi)

	# --- 1B. Matte Charcoal Ogive Nose Radome (z=-21.8..-19.1) ---
	var nose_rings: Array = [
		_ellipse_ring(-21.8, 0.06, 0.06, -0.58, 20),
		_ellipse_ring(-21.3, 0.42, 0.38, -0.54, 20),
		_ellipse_ring(-20.4, 0.78, 0.74, -0.45, 20),
		_ellipse_ring(-19.15, 1.07, 1.02, -0.35, 20),
	]
	var nose_mi := MeshInstance3D.new()
	nose_mi.name = "NoseRadome"
	nose_mi.mesh = _loft_rings(nose_rings, radome_mat, true, true, true)
	plane_root.add_child(nose_mi)

	# --- 1C. Wrap-Around Flight Deck Cockpit Glazing (flush proud on nose crown) ---
	var gl_angles := [-52.0, -26.0, 0.0, 26.0, 52.0]
	for gi in range(gl_angles.size()):
		var ang_r: float = deg_to_rad(gl_angles[gi])
		var wx: float = sin(ang_r) * 1.62
		var wz: float = -17.05 + (1.0 - cos(ang_r)) * 1.85
		var pane := _box(plane_root, Vector3(0.76, 0.58, 0.24), Vector3(wx, 1.16, wz), cockpit_mat, Vector3(-24.0, -gl_angles[gi], 0.0), false)
		pane.name = "CockpitPane_%d" % gi

	# Fuselage cheatline accent strip along both sides
	for sgn in [-1.0, 1.0]:
		_box(plane_root, Vector3(0.10, 0.28, 26.5), Vector3(sgn * 2.18, 0.22, -1.0), cheatline_mat, Vector3.ZERO, false)

	# Wing-root belly fairing blister
	var fairing := _cyl(plane_root, 1.9, 1.9, 12.0, Vector3(0.0, -1.35, 1.2), belly_mat, Vector3(90, 0, 0), 16)
	fairing.scale = Vector3(1.15, 1.0, 0.52)

	# --- 1D. Swept Tapered Airfoil Main Wings + 4 Pylon-Mounted Turbofan Nacelles ---
	for sgn in [-1.0, 1.0]:
		var w_rings: Array = []
		if sgn > 0.0:
			w_rings = [
				_wing_airfoil_ring(1.6,  -3.6,  4.4, -0.75, 1.15),
				_wing_airfoil_ring(7.5,  -0.4,  5.6, -0.35, 0.85),
				_wing_airfoil_ring(14.5,  3.6,  7.6,  0.18, 0.56),
				_wing_airfoil_ring(22.5,  8.4, 10.7,  0.82, 0.28),
			]
		else:
			w_rings = [
				_wing_airfoil_ring(-22.5,  8.4, 10.7,  0.82, 0.28),
				_wing_airfoil_ring(-14.5,  3.6,  7.6,  0.18, 0.56),
				_wing_airfoil_ring(-7.5,  -0.4,  5.6, -0.35, 0.85),
				_wing_airfoil_ring(-1.6,  -3.6,  4.4, -0.75, 1.15),
			]
		var w_mi := MeshInstance3D.new()
		w_mi.name = "Wing_%s" % ("R" if sgn > 0.0 else "L")
		w_mi.mesh = _loft_rings(w_rings, airframe_mat, true, true, true)
		plane_root.add_child(w_mi)

		# Wingtip navigation light & HF antenna probe
		_box(plane_root, Vector3(0.28, 0.22, 0.55), Vector3(sgn * 22.65, 0.84, 8.75), nav_grn if sgn > 0.0 else nav_red, Vector3.ZERO, false)
		_cyl(plane_root, 0.04, 0.08, 2.2, Vector3(sgn * 22.55, 0.82, 11.4), radome_mat, Vector3(90, 0, 0), 8, false)

		# Two under-wing pylon-mounted turbofan nacelles per wing (inner & outer)
		var eng_specs := [
			{"x": 7.2,  "y": -1.75, "z": -1.2, "scale": 1.05},
			{"x": 13.8, "y": -1.10, "z":  2.6, "scale": 0.96},
		]
		for es in eng_specs:
			var ex: float = sgn * float(es.x)
			var ey: float = float(es.y)
			var ez: float = float(es.z)
			var esc: float = float(es.scale)
			# Swept aerodynamic pylon
			_box(plane_root, Vector3(0.32 * esc, 1.35 * esc, 3.6 * esc), Vector3(ex, ey + 1.05 * esc, ez + 1.1 * esc), belly_mat, Vector3(16, 0, 0))
			# Lofted turbofan cowl
			var cowl_rings: Array = [
				_ellipse_ring(ez - 2.35 * esc, 0.88 * esc, 0.88 * esc, ey, 16),
				_ellipse_ring(ez - 1.50 * esc, 1.04 * esc, 1.04 * esc, ey, 16),
				_ellipse_ring(ez + 0.60 * esc, 0.98 * esc, 0.98 * esc, ey, 16),
				_ellipse_ring(ez + 1.85 * esc, 0.72 * esc, 0.72 * esc, ey, 16),
			]
			var cowl_mi := MeshInstance3D.new()
			cowl_mi.mesh = _loft_rings(cowl_rings, engine_cowl_mat, false, true, true)
			for ci in range(cowl_mi.mesh.get_surface_count()):
				cowl_mi.mesh.surface_set_material(ci, engine_cowl_mat)
			# Shift X of nacelle via node position
			var nac_root := Node3D.new()
			nac_root.position = Vector3(ex, 0.0, 0.0)
			plane_root.add_child(nac_root)
			nac_root.add_child(cowl_mi)
			# Metallic intake lip ring + recessed dark fan face
			var lip := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.72 * esc
			tm.outer_radius = 0.92 * esc
			tm.rings = 16
			tm.ring_segments = 8
			lip.mesh = tm
			lip.rotation_degrees.x = 90.0
			lip.position = Vector3(0.0, ey, ez - 2.32 * esc)
			lip.material_override = intake_lip_mat
			nac_root.add_child(lip)
			_cyl(nac_root, 0.76 * esc, 0.76 * esc, 0.25, Vector3(0.0, ey, ez - 1.95 * esc), exhaust_mat, Vector3(90, 0, 0), 14, false)
			# Rear hot core exhaust cone
			_cyl(nac_root, 0.26 * esc, 0.56 * esc, 1.45 * esc, Vector3(0.0, ey, ez + 2.45 * esc), exhaust_mat, Vector3(90, 0, 0), 14)

	# --- 1E. Swept Tapered Vertical Tail Fin & Horizontal Stabilizers ---
	var vf_rings: Array = [
		_vfin_airfoil_ring(1.3, 11.2, 19.6, 0.78),
		_vfin_airfoil_ring(5.2, 14.2, 20.6, 0.52),
		_vfin_airfoil_ring(9.8, 17.6, 21.8, 0.26),
	]
	var vf_mi := MeshInstance3D.new()
	vf_mi.name = "VerticalTail"
	vf_mi.mesh = _loft_rings(vf_rings, airframe_mat, true, true, true)
	plane_root.add_child(vf_mi)
	# Top tail beacon
	_box(plane_root, Vector3(0.24, 0.30, 0.42), Vector3(0.0, 9.95, 19.2), nav_red, Vector3.ZERO, false)

	for sgn in [-1.0, 1.0]:
		var hs_rings: Array = []
		if sgn > 0.0:
			hs_rings = [
				_wing_airfoil_ring(0.8, 14.5, 19.4, 0.95, 0.52),
				_wing_airfoil_ring(8.8, 18.2, 20.8, 1.65, 0.20),
			]
		else:
			hs_rings = [
				_wing_airfoil_ring(-8.8, 18.2, 20.8, 1.65, 0.20),
				_wing_airfoil_ring(-0.8, 14.5, 19.4, 0.95, 0.52),
			]
		var hs_mi := MeshInstance3D.new()
		hs_mi.name = "HStab_%s" % ("R" if sgn > 0.0 else "L")
		hs_mi.mesh = _loft_rings(hs_rings, airframe_mat, true, true, true)
		plane_root.add_child(hs_mi)

	# --- 1F. Twin Swept Airfoil Struts + Lenticular E-3 Sentry Rotodome ---
	for sx in [-1.35, 1.35]:
		var strut_rings: Array = [
			_vfin_airfoil_ring(1.85, 2.2, 5.8, 0.44),
			_vfin_airfoil_ring(4.85, 3.2, 6.2, 0.36),
		]
		var st_mi := MeshInstance3D.new()
		st_mi.mesh = _loft_rings(strut_rings, airframe_mat, true, true, true)
		st_mi.position = Vector3(sx, 0.0, 0.0)
		st_mi.rotation_degrees.z = -8.0 if sx > 0.0 else 8.0
		plane_root.add_child(st_mi)

	var dome_node := Node3D.new()
	dome_node.name = "Rotodome"
	dome_node.position = Vector3(0.0, 5.25, 4.5)
	plane_root.add_child(dome_node)

	# Lenticular airfoil-section disc built via SurfaceTool (32 radial segments)
	var dome_rings: Array = []
	var d_segs := 32
	var profile := [
		[0.05,  0.64],
		[1.60,  0.60],
		[3.20,  0.46],
		[4.55,  0.22],
		[5.10,  0.00],
		[4.55, -0.22],
		[3.20, -0.46],
		[1.60, -0.60],
		[0.05, -0.64],
	]
	for pr in profile:
		var rad: float = float(pr[0])
		var yy: float = float(pr[1])
		var ring := PackedVector3Array()
		ring.resize(d_segs)
		for i in range(d_segs):
			var a: float = TAU * float(i) / float(d_segs)
			ring[i] = Vector3(cos(a) * rad, yy, sin(a) * rad)
		dome_rings.append(ring)
	var dome_mi := MeshInstance3D.new()
	dome_mi.mesh = _loft_rings(dome_rings, dome_white_mat, true, true, true)
	dome_node.add_child(dome_mi)

	# Iconic E-3 Sentry black radar antenna stripe wrapped cleanly inside the lenticular dome
	_box(dome_node, Vector3(7.4, 1.12, 1.55), Vector3.ZERO, dome_stripe_mat, Vector3.ZERO, false)
	_box(dome_node, Vector3(9.2, 0.58, 1.45), Vector3.ZERO, dome_stripe_mat, Vector3.ZERO, false)
	_cyl(dome_node, 1.15, 1.30, 0.55, Vector3(0.0, -0.58, 0.0), belly_mat, Vector3.ZERO, 16)

	# --- 1G. Ventral Centerline Hose-Reel Refueling Pod (anchors hose at (0, -1.4, 17.5)) ---
	_cyl(plane_root, 0.52, 0.62, 5.4, Vector3(0.0, -1.42, 15.0), belly_mat, Vector3(90, 0, 0), 14)
	_cyl(plane_root, 0.08, 0.52, 1.6, Vector3(0.0, -1.42, 11.6), radome_mat, Vector3(-90, 0, 0), 12)
	_cyl(plane_root, 0.44, 0.44, 0.4, Vector3(0.0, -1.42, 17.65), exhaust_mat, Vector3(90, 0, 0), 12)

	return dome_node

# ==============================================================================
# 2. BIG SUR OFFSHORE NAVAL AIRCRAFT CARRIER (680m x 56m runway preserved!)
# ==============================================================================
static func build_big_sur_carrier(rroot: Node3D, team_id: int) -> void:
	var deck_mat := _mat(Color(0.25, 0.27, 0.30), 0.86, 0.08)
	var hull_mat := _mat(Color(0.44, 0.48, 0.53), 0.64, 0.22)
	var dark_hull_mat := _mat(Color(0.28, 0.32, 0.37), 0.70, 0.28)
	var waterline_red := _mat(Color(0.46, 0.14, 0.12), 0.70, 0.15)
	var stripe_w := _mat(Color(0.94, 0.93, 0.88), 0.65, 0.05)
	var stripe_y := _mat(Color(0.92, 0.74, 0.16), 0.62, 0.08)
	var steel_mat := _mat(Color(0.24, 0.27, 0.31), 0.48, 0.62)
	var bridge_glass := _mat(Color(0.10, 0.18, 0.24), 0.10, 0.65, 0.55, Color(0.95, 0.68, 0.28))
	var radar_panel := _mat(Color(0.46, 0.50, 0.54), 0.45, 0.35)
	var light_amber := _mat(Color(1.0, 0.76, 0.20), 0.2, 0.1, 3.0)
	var light_green := _mat(Color(0.18, 1.0, 0.42), 0.2, 0.1, 3.2)
	var light_red := _mat(Color(1.0, 0.20, 0.16), 0.2, 0.1, 3.2)

	# --- 2A. Flared Carrier Hull reaching well below Pacific waterline (y = -18..0 local) ---
	var hull_rings: Array = []
	var hull_z := [
		[-358.0,  2.2,  4.0,  0.0],   # Sharp flared bow prow
		[-340.0, 14.0, 22.0, -0.5],   # Bow flare
		[-285.0, 23.0, 27.5, -0.5],   # Forward beam
		[0.0,    24.5, 28.0, -0.5],   # Midships beam
		[280.0,  23.5, 27.5, -0.5],   # Aft beam
		[342.0,  19.0, 25.0, -0.5],   # Transom stern
	]
	for hz in hull_z:
		var zc: float = float(hz[0])
		var wb: float = float(hz[1]) # Waterline half-width
		var wt: float = float(hz[2]) # Deck-edge half-width
		var top_y: float = float(hz[3])
		hull_rings.append(PackedVector3Array([
			Vector3(-wt, top_y, zc),
			Vector3( wt, top_y, zc),
			Vector3( wb, -11.5, zc),
			Vector3( wb * 0.76, -18.5, zc),
			Vector3(-wb * 0.76, -18.5, zc),
			Vector3(-wb, -11.5, zc),
		]))
	var hull_mi := MeshInstance3D.new()
	hull_mi.name = "CarrierHull"
	hull_mi.mesh = _loft_rings(hull_rings, hull_mat, true, true, false)
	rroot.add_child(hull_mi)

	# Red anti-fouling boot-top waterline belt (visible right at y = 2.0 ocean surface -> local y = -12.75)
	_box(rroot, Vector3(49.2, 2.2, 650.0), Vector3(0.0, -12.8, 0.0), waterline_red)

	# --- 2B. Solid Main Flight Deck (EXACT 56m x 2.5m x 680m top at local y=+1.25 / world y=16.0) ---
	var deck := _box(rroot, Vector3(56.0, 2.5, 680.0), Vector3.ZERO, deck_mat)
	deck.name = "FlightDeck"
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(56.0, 2.5, 680.0)
	cs.shape = shape
	body.add_child(cs)
	rroot.add_child(body)

	# Port-side angled flight deck overhang & sponson + starboard island sponson
	_box(rroot, Vector3(16.0, 2.4, 340.0), Vector3(-35.0, -0.05, 45.0), deck_mat)
	_box(rroot, Vector3(12.0, 6.5, 320.0), Vector3(-32.0, -4.4, 45.0), dark_hull_mat)
	# Starboard sponson supporting the island superstructure (completely outside x = +28 runway edge!)
	_box(rroot, Vector3(17.0, 2.4, 155.0), Vector3(36.0, -0.05, 52.0), deck_mat)
	_box(rroot, Vector3(14.0, 8.0, 145.0), Vector3(34.5, -5.2, 52.0), dark_hull_mat)

	# --- 2C. Painted Runway Markings, Foul Lines, Catapult Tracks, JBDs & Arrestor Wires ---
	# Centerline dashes
	for i in range(14):
		var dz: float = -285.0 + float(i) * (570.0 / 13.0)
		_box(rroot, Vector3(2.2, 0.08, 18.0), Vector3(0.0, 1.29, dz), stripe_w, Vector3.ZERO, false)
	# Threshold piano keys at bow & stern
	for end_sign in [-1.0, 1.0]:
		for k in [-3, -2, -1, 1, 2, 3]:
			_box(rroot, Vector3(2.4, 0.08, 14.0), Vector3(float(k) * 6.4, 1.29, end_sign * 316.0), stripe_w, Vector3.ZERO, false)
	# Yellow foul-line border stripes along both sides of the main runway
	for fx in [-25.2, 25.2]:
		_box(rroot, Vector3(0.95, 0.08, 650.0), Vector3(fx, 1.29, 0.0), stripe_y, Vector3.ZERO, false)
	# Angled deck landing box accent on port overhang
	_box(rroot, Vector3(1.4, 0.08, 220.0), Vector3(-31.5, 1.29, 55.0), stripe_w, Vector3(0.0, 5.0, 0.0), false)
	_box(rroot, Vector3(0.85, 0.08, 220.0), Vector3(-40.5, 1.29, 55.0), stripe_y, Vector3(0.0, 5.0, 0.0), false)

	# Bow painted hull numbers ("71" South Team 1, "76" North Team 2)
	_add_carrier_deck_number(rroot, "71" if team_id == 1 else "76", Vector3(12.0, 1.30, -278.0), stripe_w)

	# Two Bow Catapult Tracks + Raised Jet Blast Deflectors (JBDs) on outer catapult lanes
	for cat_x in [-16.5, 16.5]:
		_box(rroot, Vector3(0.55, 0.10, 165.0), Vector3(cat_x, 1.29, -200.0), steel_mat, Vector3.ZERO, false)
		_box(rroot, Vector3(2.4, 0.08, 165.0), Vector3(cat_x, 1.27, -200.0), dark_hull_mat, Vector3.ZERO, false)
		# Raised louvered Jet Blast Deflector (visual only, no collider)
		_box(rroot, Vector3(8.5, 0.45, 5.8), Vector3(cat_x, 2.35, -112.0), steel_mat, Vector3(-28.0, 0.0, 0.0), false)
		_box(rroot, Vector3(8.6, 0.12, 0.55), Vector3(cat_x, 1.32, -109.2), stripe_y, Vector3.ZERO, false)

	# 4 Stern Arrestor Wires + yellow fairlead sheaves
	for aw_z in [176.0, 194.0, 212.0, 230.0]:
		_box(rroot, Vector3(48.0, 0.12, 0.24), Vector3(0.0, 1.31, aw_z), steel_mat, Vector3.ZERO, false)
		for sx in [-24.4, 24.4]:
			_box(rroot, Vector3(1.2, 0.28, 1.2), Vector3(sx, 1.38, aw_z), stripe_y, Vector3.ZERO, false)

	# --- 2D. Deck-Edge Aircraft Elevators (2 Starboard, 1 Port) ---
	var elev_specs := [
		Vector3(33.5, 0.9, -120.0),
		Vector3(33.5, 0.9, 195.0),
		Vector3(-34.5, 0.9, -195.0),
	]
	for ep in elev_specs:
		_box(rroot, Vector3(13.0, 1.2, 34.0), ep, dark_hull_mat)
		_box(rroot, Vector3(12.2, 0.10, 33.0), ep + Vector3(0.0, 0.62, 0.0), deck_mat, Vector3.ZERO, false)
		_box(rroot, Vector3(12.8, 0.12, 1.0), ep + Vector3(0.0, 0.65, 16.5), stripe_y, Vector3.ZERO, false)
		_box(rroot, Vector3(12.8, 0.12, 1.0), ep + Vector3(0.0, 0.65, -16.5), stripe_y, Vector3.ZERO, false)

	# --- 2E. Detailed Starboard Island Superstructure (at x=+36.0, z=+52.0 — clear of runway!) ---
	var isl := Node3D.new()
	isl.name = "CarrierIsland"
	isl.position = Vector3(36.0, 1.25, 52.0)
	rroot.add_child(isl)
	# Lower armored island base
	_box(isl, Vector3(13.0, 14.0, 62.0), Vector3(0.0, 7.0, 0.0), hull_mat)
	# Mid superstructure + funnel exhaust housing
	_box(isl, Vector3(11.2, 10.5, 44.0), Vector3(0.4, 18.5, 2.0), hull_mat)
	_box(isl, Vector3(9.4, 5.0, 16.0), Vector3(0.6, 25.5, 12.0), dark_hull_mat) # Funnel stack
	_box(isl, Vector3(9.8, 1.4, 16.6), Vector3(0.6, 28.4, 12.0), steel_mat) # Funnel cap
	# Pri-Fly & Navigation Bridge tiers with wrap-around dark reflective glazing
	_box(isl, Vector3(12.6, 4.2, 18.0), Vector3(-1.2, 23.8, -14.0), hull_mat)
	_box(isl, Vector3(13.0, 2.1, 18.4), Vector3(-1.2, 24.1, -14.0), bridge_glass, Vector3.ZERO, false)
	_box(isl, Vector3(10.8, 3.6, 14.0), Vector3(-0.6, 28.0, -13.0), hull_mat)
	_box(isl, Vector3(11.2, 1.8, 14.4), Vector3(-0.6, 28.2, -13.0), bridge_glass, Vector3.ZERO, false)
	# SPY Phased-Array Radar octagonal panels on forward & port island faces
	_box(isl, Vector3(0.45, 5.2, 5.2), Vector3(-6.6, 17.5, -16.0), radar_panel, Vector3(0, 0, 0), false)
	_box(isl, Vector3(5.2, 5.2, 0.45), Vector3(-1.0, 17.5, -22.2), radar_panel, Vector3(0, 0, 0), false)
	# Tapered Lattice Radar Mast + Yardarms + Air-Search Radar Dish + Obstruction Lights
	var mast_base := Vector3(0.0, 30.0, -6.0)
	_cyl(isl, 0.65, 1.85, 24.0, mast_base + Vector3(0.0, 12.0, 0.0), steel_mat, Vector3.ZERO, 8)
	# 4 tapered lattice corner legs
	for lx in [-1.6, 1.6]:
		for lz in [-1.6, 1.6]:
			_cyl(isl, 0.14, 0.24, 22.0, mast_base + Vector3(lx * 0.65, 11.0, lz * 0.65), steel_mat, Vector3(lz * 2.2, 0.0, -lx * 2.2), 6)
	# Horizontal yardarms & radar platforms
	_box(isl, Vector3(14.5, 0.65, 0.85), mast_base + Vector3(0.0, 14.0, 0.0), steel_mat)
	_box(isl, Vector3(9.5, 0.55, 0.70), mast_base + Vector3(0.0, 20.5, 0.0), steel_mat)
	# Long-range 3D air-search radar array bar
	_box(isl, Vector3(9.2, 2.2, 0.65), mast_base + Vector3(0.0, 16.4, 0.0), radar_panel)
	# TACAN dome & red masthead strobe
	_cyl(isl, 1.1, 1.1, 1.8, mast_base + Vector3(0.0, 24.6, 0.0), stripe_w, Vector3.ZERO, 12)
	_box(isl, Vector3(0.85, 0.85, 0.85), mast_base + Vector3(0.0, 26.2, 0.0), light_red, Vector3.ZERO, false)

	# --- 2F. Perimeter Safety Catwalks, Optical Landing System & Deck Edge Lights ---
	for side_x in [-29.2, 29.2]:
		_box(rroot, Vector3(2.2, 0.35, 656.0), Vector3(side_x, 0.65, 0.0), dark_hull_mat, Vector3.ZERO, false)
	# Optical Landing System ("Meatball" Fresnel lens box on port side)
	_box(rroot, Vector3(2.8, 3.2, 1.4), Vector3(-31.5, 3.0, 130.0), dark_hull_mat)
	_box(rroot, Vector3(2.2, 0.55, 0.3), Vector3(-31.5, 3.1, 130.8), light_green, Vector3.ZERO, false)
	_box(rroot, Vector3(0.55, 0.55, 0.35), Vector3(-31.5, 3.1, 130.9), light_amber, Vector3.ZERO, false)

	# Glowing deck edge lights along runway perimeter + green stern / red bow threshold lights
	for lz_i in range(15):
		var lz: float = -315.0 + float(lz_i) * 45.0
		for lx in [-27.6, 27.6]:
			_box(rroot, Vector3(0.65, 0.45, 0.65), Vector3(lx, 1.52, lz), light_amber, Vector3.ZERO, false)
	for tx in [-20.0, -10.0, 0.0, 10.0, 20.0]:
		_box(rroot, Vector3(0.85, 0.45, 0.65), Vector3(tx, 1.52, 338.5), light_green, Vector3.ZERO, false)
		_box(rroot, Vector3(0.85, 0.45, 0.65), Vector3(tx, 1.52, -338.5), light_red, Vector3.ZERO, false)

static func _add_carrier_deck_number(parent: Node3D, digits: String, origin: Vector3, mat: Material) -> void:
	# Clean 7-segment style painted deck numbers (each digit ~6.5m wide x 12m tall)
	var seg_map := {
		"7": [true, true, true, false, false, false, false],
		"1": [false, true, true, false, false, false, false],
		"6": [true, false, true, true, true, true, true],
	}
	var x_off := 0.0
	for ch_i in range(digits.length()):
		var ch := digits.substr(ch_i, 1)
		var segs: Array = seg_map.get(ch, [true, true, true, true, true, true, false])
		var cx: float = origin.x + x_off
		var cy: float = origin.y
		var cz: float = origin.z
		if segs[0]: _box(parent, Vector3(5.4, 0.08, 1.3), Vector3(cx, cy, cz - 5.2), mat, Vector3.ZERO, false) # Top
		if segs[1]: _box(parent, Vector3(1.3, 0.08, 5.2), Vector3(cx + 2.1, cy, cz - 2.6), mat, Vector3.ZERO, false) # Top-R
		if segs[2]: _box(parent, Vector3(1.3, 0.08, 5.2), Vector3(cx + 2.1, cy, cz + 2.6), mat, Vector3.ZERO, false) # Bot-R
		if segs[3]: _box(parent, Vector3(5.4, 0.08, 1.3), Vector3(cx, cy, cz + 5.2), mat, Vector3.ZERO, false) # Bot
		if segs[4]: _box(parent, Vector3(1.3, 0.08, 5.2), Vector3(cx - 2.1, cy, cz + 2.6), mat, Vector3.ZERO, false) # Bot-L
		if segs[5]: _box(parent, Vector3(1.3, 0.08, 5.2), Vector3(cx - 2.1, cy, cz - 2.6), mat, Vector3.ZERO, false) # Top-L
		if segs[6]: _box(parent, Vector3(5.4, 0.08, 1.3), Vector3(cx, cy, cz), mat, Vector3.ZERO, false) # Mid
		x_off += 7.6

# ==============================================================================
# 3. DEDICATED IN-FLIGHT ROCKET, MK-82/JDAM BOMB, FLARE & VOLUMETRIC SMOKE
# ==============================================================================
static func build_projectile_upgrades() -> Dictionary:
	# --- 3A. Aerodynamic Finned Hydra-70 / Zuni Rocket (multi-surface ArrayMesh, axis along +Y/-Y for rot_x=90) ---
	# Note: main.gd sets rotation_degrees.x = 90 on m_mesh, so local -Y points forward (-Z in projectile space)!
	var rocket_body_mat := _mat(Color(0.28, 0.32, 0.26), 0.48, 0.42)
	var rocket_warhead_mat := _mat(Color(0.18, 0.20, 0.22), 0.38, 0.65)
	var rocket_band_mat := _mat(Color(0.92, 0.78, 0.16), 0.42, 0.18)
	var rocket_glow_mat := _mat(Color(1.0, 0.82, 0.32), 0.2, 0.0, 8.5, Color(1.0, 0.52, 0.10))
	rocket_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var m_rocket := ArrayMesh.new()
	# Surface 0: Olive motor tube (y = -0.35 to +0.58)
	_append_cyl_surface(m_rocket, 0.095, 0.095, 0.94, Vector3(0.0, 0.12, 0.0), 12, rocket_body_mat)
	# Surface 1: Pointed ogive warhead (y = -0.35 to -0.82) + 4 swept tail fins
	_append_ogive_surface(m_rocket, 0.095, -0.35, -0.85, 12, rocket_warhead_mat, true)
	# Surface 2: Yellow warhead collar band
	_append_cyl_surface(m_rocket, 0.099, 0.099, 0.11, Vector3(0.0, -0.32, 0.0), 12, rocket_band_mat)
	# Surface 3: Incandescent exhaust nozzle glow cone at tail (y = +0.58 to +0.96)
	_append_cyl_surface(m_rocket, 0.075, 0.015, 0.42, Vector3(0.0, 0.78, 0.0), 10, rocket_glow_mat)

	# --- 3B. Dedicated Mk-82 / GBU-38 JDAM Bomb (multi-surface ArrayMesh, local -Y = nose forward) ---
	var bomb_olive := _mat(Color(0.24, 0.30, 0.20), 0.56, 0.28)
	var bomb_yellow := _mat(Color(0.94, 0.78, 0.12), 0.45, 0.15)
	var bomb_steel := _mat(Color(0.18, 0.20, 0.23), 0.42, 0.72)

	var m_bomb := ArrayMesh.new()
	# Surface 0: Teardrop/ogive Mk-82 bomb body (nose -0.95 -> belly 0.0 -> tapered tail +0.85)
	_append_bomb_body_surface(m_bomb, bomb_olive)
	# Surface 1: Seamless flush yellow HE warhead nose band + brass fuze tip
	_append_conical_band_surface(m_bomb, -0.74, 0.145, -0.58, 0.192, 14, bomb_yellow)
	_append_cyl_surface(m_bomb, 0.032, 0.055, 0.10, Vector3(0.0, -0.99, 0.0), 10, bomb_yellow)
	# Surface 2: Cruciform tail fins + JDAM mid-body strakes + tail shroud box
	_append_bomb_fins_surface(m_bomb, bomb_steel)

	# --- 3C. Soft Radial Billboard Flare (replaces 8x4 faceted SphereMesh) ---
	var m_flare := QuadMesh.new()
	m_flare.size = Vector2(2.6, 2.6)
	var mat_flare: Material
	if ResourceLoader.exists("res://shaders/flare_billboard.gdshader"):
		var fm := ShaderMaterial.new()
		fm.shader = load("res://shaders/flare_billboard.gdshader")
		mat_flare = fm
	else:
		var fb := _mat(Color(1.0, 0.98, 0.88), 0.2, 0.0, 10.0)
		fb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat_flare = fb

	# --- 3D. Soft Volumetric Noise-Shaded Smoke Puff Billboard ---
	var m_smoke := QuadMesh.new()
	m_smoke.size = Vector2(1.55, 1.55)
	var mat_smoke: Material
	if ResourceLoader.exists("res://shaders/smoke_puff.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/smoke_puff.gdshader")
		mat_smoke = sm
	else:
		var sfb := StandardMaterial3D.new()
		sfb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sfb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sfb.albedo_color = Color(0.92, 0.94, 0.96, 0.52)
		mat_smoke = sfb

	return {
		"m_rocket": m_rocket,
		"mat_rocket": rocket_body_mat,
		"m_bomb": m_bomb,
		"mat_bomb": bomb_olive,
		"m_flare": m_flare,
		"mat_flare": mat_flare,
		"m_smoke": m_smoke,
		"mat_smoke": mat_smoke,
	}

static func _append_cyl_surface(mesh: ArrayMesh, r_top: float, r_bot: float, h: float, offset: Vector3, segs: int, mat: Material) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	var st := SurfaceTool.new()
	st.create_from(cm, 0)
	var arr := st.commit_to_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(verts.size()):
		verts[i] += offset
	arr[Mesh.ARRAY_VERTEX] = verts
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

static func _append_ogive_surface(mesh: ArrayMesh, base_r: float, y_base: float, y_tip: float, segs: int, mat: Material, add_tail_fins: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 5
	var rings: Array = []
	for k in range(steps + 1):
		var t: float = float(k) / float(steps)
		var yy: float = lerpf(y_base, y_tip, t)
		var rr: float = base_r * pow(maxf(0.0, 1.0 - t * t), 0.72)
		rr = maxf(rr, 0.008)
		var ring := PackedVector3Array()
		ring.resize(segs)
		for i in range(segs):
			var a: float = TAU * float(i) / float(segs)
			ring[i] = Vector3(cos(a) * rr, yy, sin(a) * rr)
		rings.append(ring)
	for r in range(steps):
		var a: PackedVector3Array = rings[r]
		var b: PackedVector3Array = rings[r + 1]
		for i in range(segs):
			var j: int = (i + 1) % segs
			st.set_smooth_group(0)
			st.add_vertex(a[i]); st.add_vertex(a[j]); st.add_vertex(b[j])
			st.add_vertex(a[i]); st.add_vertex(b[j]); st.add_vertex(b[i])
	if add_tail_fins:
		# 4 swept cruciform tail fins near +Y rear (y = 0.25..0.60)
		for fi in range(4):
			var ang: float = PI * 0.5 * float(fi)
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var perp := Vector3(-sin(ang), 0.0, cos(ang)) * 0.014
			var r_in := base_r * 0.90
			var r_out := base_r * 2.75
			var p0 := dir * r_in + Vector3(0.0, 0.22, 0.0)
			var p1 := dir * r_out + Vector3(0.0, 0.44, 0.0)
			var p2 := dir * r_out + Vector3(0.0, 0.62, 0.0)
			var p3 := dir * r_in + Vector3(0.0, 0.58, 0.0)
			for side in [-1.0, 1.0]:
				var off: Vector3 = perp * float(side)
				st.set_smooth_group(-1)
				if side > 0.0:
					st.add_vertex(p0 + off); st.add_vertex(p1 + off); st.add_vertex(p2 + off)
					st.add_vertex(p0 + off); st.add_vertex(p2 + off); st.add_vertex(p3 + off)
				else:
					st.add_vertex(p0 + off); st.add_vertex(p2 + off); st.add_vertex(p1 + off)
					st.add_vertex(p0 + off); st.add_vertex(p3 + off); st.add_vertex(p2 + off)
	st.generate_normals()
	var arr := st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

static func _append_bomb_body_surface(mesh: ArrayMesh, mat: Material) -> void:
	var profile := [
		[-0.96, 0.03],
		[-0.84, 0.11],
		[-0.66, 0.17],
		[-0.40, 0.21],
		[0.05,  0.22],
		[0.42,  0.19],
		[0.72,  0.13],
		[0.92,  0.09],
	]
	var segs := 14
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for pr in profile:
		var yy: float = float(pr[0])
		var rr: float = float(pr[1])
		var ring := PackedVector3Array()
		ring.resize(segs)
		for i in range(segs):
			var a: float = TAU * float(i) / float(segs)
			ring[i] = Vector3(cos(a) * rr, yy, sin(a) * rr)
		rings.append(ring)
	for r in range(rings.size() - 1):
		var a: PackedVector3Array = rings[r]
		var b: PackedVector3Array = rings[r + 1]
		for i in range(segs):
			var j: int = (i + 1) % segs
			st.set_smooth_group(0)
			st.add_vertex(a[i]); st.add_vertex(a[j]); st.add_vertex(b[j])
			st.add_vertex(a[i]); st.add_vertex(b[j]); st.add_vertex(b[i])
	st.generate_normals()
	var arr := st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

static func _append_conical_band_surface(mesh: ArrayMesh, y0: float, r0: float, y1: float, r1: float, segs: int, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring0 := PackedVector3Array()
	var ring1 := PackedVector3Array()
	ring0.resize(segs)
	ring1.resize(segs)
	for i in range(segs):
		var a: float = TAU * float(i) / float(segs)
		ring0[i] = Vector3(cos(a) * r0, y0, sin(a) * r0)
		ring1[i] = Vector3(cos(a) * r1, y1, sin(a) * r1)
	for i in range(segs):
		var j: int = (i + 1) % segs
		st.set_smooth_group(0)
		st.add_vertex(ring0[i]); st.add_vertex(ring0[j]); st.add_vertex(ring1[j])
		st.add_vertex(ring0[i]); st.add_vertex(ring1[j]); st.add_vertex(ring1[i])
	st.generate_normals()
	var arr := st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

static func _append_bomb_fins_surface(mesh: ArrayMesh, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 4 cruciform tail fins + 4 mid-body JDAM strakes
	for fi in range(4):
		var ang: float = PI * 0.25 + PI * 0.5 * float(fi)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var perp := Vector3(-sin(ang), 0.0, cos(ang)) * 0.018
		# Tail fin
		var t0 := dir * 0.11 + Vector3(0.0, 0.54, 0.0)
		var t1 := dir * 0.44 + Vector3(0.0, 0.78, 0.0)
		var t2 := dir * 0.44 + Vector3(0.0, 0.98, 0.0)
		var t3 := dir * 0.09 + Vector3(0.0, 0.94, 0.0)
		# Mid-body JDAM strake
		var s0 := dir * 0.20 + Vector3(0.0, -0.20, 0.0)
		var s1 := dir * 0.29 + Vector3(0.0, 0.05, 0.0)
		var s2 := dir * 0.29 + Vector3(0.0, 0.34, 0.0)
		var s3 := dir * 0.19 + Vector3(0.0, 0.38, 0.0)
		for quad in [[t0, t1, t2, t3], [s0, s1, s2, s3]]:
			for side in [-1.0, 1.0]:
				var off: Vector3 = perp * float(side)
				st.set_smooth_group(-1)
				if side > 0.0:
					st.add_vertex(quad[0] + off); st.add_vertex(quad[1] + off); st.add_vertex(quad[2] + off)
					st.add_vertex(quad[0] + off); st.add_vertex(quad[2] + off); st.add_vertex(quad[3] + off)
				else:
					st.add_vertex(quad[0] + off); st.add_vertex(quad[2] + off); st.add_vertex(quad[1] + off)
					st.add_vertex(quad[0] + off); st.add_vertex(quad[3] + off); st.add_vertex(quad[2] + off)
	st.generate_normals()
	var arr := st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

# ==============================================================================
# 4. SPAWN SHIELD (FRESNEL HEX-GRID) & SCULPTED METALLIC GOLD ACE CROWN
# ==============================================================================
static func build_spawn_shield(root: Node3D) -> Dictionary:
	var shield_mi := MeshInstance3D.new()
	shield_mi.name = "SpawnShieldMesh"
	var sh_mesh := SphereMesh.new()
	sh_mesh.radius = 4.4
	sh_mesh.height = 8.8
	sh_mesh.radial_segments = 36
	sh_mesh.rings = 20
	shield_mi.mesh = sh_mesh
	shield_mi.scale = Vector3(1.15, 0.62, 1.45)

	var sh_mat: Material
	if ResourceLoader.exists("res://shaders/spawn_shield.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/spawn_shield.gdshader")
		sm.set_shader_parameter("shield_alpha", 0.85)
		sh_mat = sm
	else:
		var fb := StandardMaterial3D.new()
		fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fb.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fb.cull_mode = BaseMaterial3D.CULL_DISABLED
		fb.albedo_color = Color(0.18, 0.92, 1.0, 0.28)
		sh_mat = fb

	shield_mi.material_override = sh_mat
	shield_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mi.visible = false
	root.add_child(shield_mi)
	return {"mesh": shield_mi, "mat": sh_mat}

static func build_ace_crown(root: Node3D) -> Node3D:
	var ace_root := Node3D.new()
	ace_root.name = "AceCrownRoot"
	ace_root.position = Vector3(0.0, 3.3, 0.0)
	ace_root.visible = false

	# Sculpted PBR metallic gold with specular clearcoat shimmer + gentle warm self-glow
	var gold_mat := _mat(Color(1.0, 0.80, 0.24), 0.16, 0.95, 0.55, Color(1.0, 0.76, 0.18))
	gold_mat.clearcoat_enabled = true
	gold_mat.clearcoat = 0.80
	gold_mat.clearcoat_roughness = 0.12
	var bright_gold := _mat(Color(1.0, 0.90, 0.45), 0.10, 0.98, 0.95, Color(1.0, 0.85, 0.30))
	var ruby_accent := _mat(Color(0.95, 0.16, 0.14), 0.14, 0.35, 1.4, Color(1.0, 0.22, 0.14))

	# Primary beveled crown band (outer + inner filigreed rings)
	var base_ring := MeshInstance3D.new()
	var t_main := TorusMesh.new()
	t_main.inner_radius = 1.06
	t_main.outer_radius = 1.26
	t_main.rings = 32
	t_main.ring_segments = 14
	base_ring.mesh = t_main
	base_ring.scale = Vector3(1.0, 1.35, 1.0)
	base_ring.material_override = gold_mat
	base_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ace_root.add_child(base_ring)

	var upper_rim := MeshInstance3D.new()
	var t_up := TorusMesh.new()
	t_up.inner_radius = 1.12
	t_up.outer_radius = 1.22
	t_up.rings = 32
	t_up.ring_segments = 10
	upper_rim.mesh = t_up
	upper_rim.position = Vector3(0.0, 0.26, 0.0)
	upper_rim.material_override = bright_gold
	upper_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ace_root.add_child(upper_rim)

	# 10 sculpted laurel leaf-petals curving upward around the crown perimeter
	var leaf_mesh := _build_laurel_leaf_mesh(gold_mat)
	for li in range(10):
		var ang: float = TAU * float(li) / 10.0
		var leaf := MeshInstance3D.new()
		leaf.mesh = leaf_mesh
		leaf.position = Vector3(cos(ang) * 1.18, 0.18, sin(ang) * 1.18)
		leaf.rotation.y = -ang + PI * 0.5
		leaf.rotation.x = deg_to_rad(-16.0)
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ace_root.add_child(leaf)

	# 4 sculpted fleur/chevron crest spires with bright gold finial gems + central ruby cabochon
	for ci in range(4):
		var ang: float = PI * 0.5 * float(ci)
		var crest := Node3D.new()
		crest.position = Vector3(cos(ang) * 1.18, 0.28, sin(ang) * 1.18)
		crest.rotation.y = -ang + PI * 0.5
		ace_root.add_child(crest)
		var spire := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.02
		sm.bottom_radius = 0.20
		sm.height = 0.78
		sm.radial_segments = 6
		spire.mesh = sm
		spire.position = Vector3(0.0, 0.36, 0.0)
		spire.scale = Vector3(1.15, 1.0, 0.45)
		spire.material_override = bright_gold
		spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crest.add_child(spire)
		# Finial pearl orb atop spire
		var orb := MeshInstance3D.new()
		var om := SphereMesh.new()
		om.radius = 0.11
		om.height = 0.22
		om.radial_segments = 10
		om.rings = 6
		orb.mesh = om
		orb.position = Vector3(0.0, 0.80, 0.0)
		orb.material_override = bright_gold
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crest.add_child(orb)
		# Jewel cabochon at crest base
		var gem := MeshInstance3D.new()
		var gm := SphereMesh.new()
		gm.radius = 0.11
		gm.height = 0.22
		gm.radial_segments = 10
		gm.rings = 6
		gem.mesh = gm
		gem.position = Vector3(0.0, 0.04, 0.12)
		gem.scale = Vector3(1.0, 1.25, 0.6)
		gem.material_override = ruby_accent
		gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crest.add_child(gem)

	root.add_child(ace_root)
	return ace_root

static func _build_laurel_leaf_mesh(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [
		Vector3(0.0, 0.0, 0.0),
		Vector3(-0.22, 0.22, 0.04),
		Vector3(-0.18, 0.46, 0.08),
		Vector3(0.0, 0.64, 0.12),
		Vector3(0.18, 0.46, 0.08),
		Vector3(0.22, 0.22, 0.04),
	]
	var center := Vector3(0.0, 0.30, 0.09)
	for i in range(pts.size()):
		var j: int = (i + 1) % pts.size()
		st.set_smooth_group(0)
		st.add_vertex(center); st.add_vertex(pts[i]); st.add_vertex(pts[j])
		# Back face so it's solid from both sides
		st.add_vertex(center - Vector3(0, 0, 0.05)); st.add_vertex(pts[j]); st.add_vertex(pts[i])
	st.generate_normals()
	var m := st.commit()
	if m.get_surface_count() > 0:
		m.surface_set_material(0, mat)
	return m

# ==============================================================================
# 5A. TWIN-35MM SPAAG / CIWS AIRFIELD AAA TURRET EMPLACEMENT
# ==============================================================================
static func build_aaa_turret(t_root: Node3D, is_sea_platform: bool) -> Dictionary:
	var concrete_mat := _mat(Color(0.46, 0.47, 0.44), 0.88, 0.05)
	var armor_mat := _mat(Color(0.27, 0.31, 0.28), 0.62, 0.32)
	var dark_armor := _mat(Color(0.18, 0.20, 0.22), 0.52, 0.55)
	var gun_steel := _mat(Color(0.14, 0.16, 0.18), 0.34, 0.80)
	var radar_mat := _mat(Color(0.76, 0.80, 0.84), 0.40, 0.45)
	var hazard_y := _mat(Color(0.88, 0.70, 0.14), 0.55, 0.15)
	var optic_glass := _mat(Color(0.08, 0.22, 0.26), 0.08, 0.70, 0.6, Color(0.14, 0.85, 0.92))

	# --- Foundation: Deep octagonal concrete revetment (land) OR braced sea jacket platform (Big Sur) ---
	if is_sea_platform:
		# Offshore braced steel jacket platform reaching 12m underwater so it NEVER floats!
		_box(t_root, Vector3(11.0, 1.2, 11.0), Vector3(0.0, 3.6, 0.0), dark_armor)
		for edge in [-5.35, 5.35]:
			_box(t_root, Vector3(11.1, 0.16, 0.35), Vector3(0.0, 4.24, edge), hazard_y, Vector3.ZERO, false)
			_box(t_root, Vector3(0.35, 0.16, 11.1), Vector3(edge, 4.24, 0.0), hazard_y, Vector3.ZERO, false)
		for px in [-4.5, 4.5]:
			for pz in [-4.5, 4.5]:
				_cyl(t_root, 0.62, 0.72, 17.5, Vector3(px, -4.6, pz), dark_armor, Vector3.ZERO, 10)
		# Diagonal X-bracing struts
		for sgn in [-1.0, 1.0]:
			_cyl(t_root, 0.22, 0.22, 11.5, Vector3(0.0, -1.5, sgn * 4.5), armor_mat, Vector3(0, 0, 52), 8)
			_cyl(t_root, 0.22, 0.22, 11.5, Vector3(0.0, -1.5, sgn * 4.5), armor_mat, Vector3(0, 0, -52), 8)
			_cyl(t_root, 0.22, 0.22, 11.5, Vector3(sgn * 4.5, -1.5, 0.0), armor_mat, Vector3(52, 0, 0), 8)
			_cyl(t_root, 0.22, 0.22, 11.5, Vector3(sgn * 4.5, -1.5, 0.0), armor_mat, Vector3(-52, 0, 0), 8)
		# Central armored turret pedestal
		_cyl(t_root, 3.2, 3.6, 1.4, Vector3(0.0, 4.5, 0.0), armor_mat, Vector3.ZERO, 12)
	else:
		# Deep octagonal concrete bunker plinth extending 10m underground + blast parapet ring
		_cyl(t_root, 5.4, 7.0, 14.5, Vector3(0.0, -2.95, 0.0), concrete_mat, Vector3.ZERO, 8)
		# Chamfered octagonal blast parapet wall segments
		for bi in range(8):
			var ang: float = TAU * float(bi) / 8.0
			_box(t_root, Vector3(3.8, 1.25, 0.75), Vector3(cos(ang) * 4.9, 4.7, sin(ang) * 4.9), concrete_mat, Vector3(0, -rad_to_deg(ang) + 90.0, 0))
		_cyl(t_root, 3.1, 3.4, 1.2, Vector3(0.0, 4.5, 0.0), dark_armor, Vector3.ZERO, 12)

	# --- Swiveling Armored SPAAG / CIWS Turret Housing ---
	var yaw_node := Node3D.new()
	yaw_node.position = Vector3(0.0, 5.2, 0.0)
	t_root.add_child(yaw_node)

	# Main sloped armored hull + upper chamfered roof + rear counterweight bustle
	_box(yaw_node, Vector3(4.4, 2.1, 4.8), Vector3(0.0, 0.1, 0.1), armor_mat)
	_box(yaw_node, Vector3(3.8, 0.75, 4.0), Vector3(0.0, 1.35, 0.2), armor_mat)
	_box(yaw_node, Vector3(3.6, 1.6, 1.5), Vector3(0.0, 0.2, 2.9), dark_armor) # Rear bustle
	# Side twin-35mm ammunition drum panniers
	for sx in [-2.65, 2.65]:
		_box(yaw_node, Vector3(0.95, 1.65, 3.2), Vector3(sx, 0.15, -0.2), dark_armor)
		_box(yaw_node, Vector3(0.14, 0.35, 2.8), Vector3(sx + (0.48 if sx > 0 else -0.48), 0.15, -0.2), hazard_y, Vector3.ZERO, false)
	# Electro-optical FLIR tracking turret ball on roof front
	_cyl(yaw_node, 0.55, 0.62, 0.65, Vector3(0.0, 1.95, -1.25), dark_armor, Vector3.ZERO, 12)
	var flir := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.52; fm.height = 1.04; fm.radial_segments = 14; fm.rings = 8
	flir.mesh = fm
	flir.position = Vector3(0.0, 2.38, -1.25)
	flir.material_override = dark_armor
	yaw_node.add_child(flir)
	_cyl(yaw_node, 0.24, 0.24, 0.16, Vector3(0.0, 2.38, -1.72), optic_glass, Vector3(90, 0, 0), 12, false)

	# --- Elevating Dual 35mm Barrels with Recoil Sleeves & Slotted Muzzle Brakes ---
	var pitch_node := Node3D.new()
	pitch_node.position = Vector3(0.0, 0.55, -2.0)
	yaw_node.add_child(pitch_node)
	# Armored gun mantlet trunnion
	_box(pitch_node, Vector3(2.8, 1.35, 1.4), Vector3(0.0, 0.0, -0.2), dark_armor)
	for bx in [-0.78, 0.78]:
		# Perforated recoil cooling jacket sleeve
		_cyl(pitch_node, 0.30, 0.34, 2.2, Vector3(bx, 0.0, -1.5), dark_armor, Vector3(90, 0, 0), 12)
		# Tapered 35mm rifled barrel
		_cyl(pitch_node, 0.13, 0.20, 4.6, Vector3(bx, 0.0, -4.4), gun_steel, Vector3(90, 0, 0), 12)
		# Flared slotted muzzle brake
		_cyl(pitch_node, 0.21, 0.18, 0.68, Vector3(bx, 0.0, -6.75), gun_steel, Vector3(90, 0, 0), 10)
		_cyl(pitch_node, 0.24, 0.24, 0.14, Vector3(bx, 0.0, -6.52), dark_armor, Vector3(90, 0, 0), 10)

	# --- Spinning Curved Surveillance Dish Radar (seated solidly on turret roof) ---
	var radar_node := Node3D.new()
	radar_node.position = Vector3(0.0, 1.85, 1.35)
	yaw_node.add_child(radar_node)
	_cyl(radar_node, 0.34, 0.48, 1.8, Vector3(0.0, 0.55, 0.0), dark_armor, Vector3.ZERO, 10)
	# Curved 3-segment parabolic dish + feed horn arm
	_box(radar_node, Vector3(2.2, 1.35, 0.22), Vector3(0.0, 1.45, 0.0), radar_mat)
	_box(radar_node, Vector3(1.5, 1.25, 0.20), Vector3(-1.72, 1.45, -0.32), radar_mat, Vector3(0, 24, 0))
	_box(radar_node, Vector3(1.5, 1.25, 0.20), Vector3( 1.72, 1.45, -0.32), radar_mat, Vector3(0, -24, 0))
	_cyl(radar_node, 0.08, 0.10, 1.15, Vector3(0.0, 1.45, -0.62), dark_armor, Vector3(90, 0, 0), 8)
	_box(radar_node, Vector3(0.32, 0.28, 0.22), Vector3(0.0, 1.45, -1.18), hazard_y, Vector3.ZERO, false)

	return {"yaw_node": yaw_node, "pitch_node": pitch_node, "radar_node": radar_node}

# ==============================================================================
# 5B. PATRIOT / S-300 QUAD-CANISTER SAM BATTERY TEL LAUNCHER
# ==============================================================================
static func build_sam_battery(b_root: Node3D, is_sea_platform: bool) -> Dictionary:
	var concrete_mat := _mat(Color(0.45, 0.46, 0.43), 0.88, 0.06)
	var olive_mat := _mat(Color(0.24, 0.30, 0.22), 0.65, 0.22)
	var dark_steel := _mat(Color(0.18, 0.20, 0.22), 0.48, 0.65)
	var canister_mat := _mat(Color(0.30, 0.36, 0.26), 0.56, 0.28)
	var cap_mat := _mat(Color(0.84, 0.86, 0.88), 0.42, 0.20)
	var radar_face := _mat(Color(0.56, 0.60, 0.58), 0.44, 0.38)
	var hazard_y := _mat(Color(0.90, 0.72, 0.14), 0.52, 0.15)
	var strobe_red := _mat(Color(1.0, 0.20, 0.14), 0.2, 0.1, 3.2)

	# --- Foundation: Deep octagonal concrete launch pad (land) OR braced sea platform (Big Sur) ---
	if is_sea_platform:
		_box(b_root, Vector3(17.5, 1.4, 17.5), Vector3(0.0, 2.4, 0.0), dark_steel)
		for edge in [-8.55, 8.55]:
			_box(b_root, Vector3(17.6, 0.18, 0.45), Vector3(0.0, 3.16, edge), hazard_y, Vector3.ZERO, false)
			_box(b_root, Vector3(0.45, 0.18, 17.6), Vector3(edge, 3.16, 0.0), hazard_y, Vector3.ZERO, false)
		for px in [-7.2, 7.2]:
			for pz in [-7.2, 7.2]:
				_cyl(b_root, 0.82, 0.96, 17.0, Vector3(px, -5.8, pz), dark_steel, Vector3.ZERO, 10)
		for sgn in [-1.0, 1.0]:
			_cyl(b_root, 0.26, 0.26, 16.5, Vector3(0.0, -2.5, sgn * 7.2), olive_mat, Vector3(0, 0, 56), 8)
			_cyl(b_root, 0.26, 0.26, 16.5, Vector3(0.0, -2.5, sgn * 7.2), olive_mat, Vector3(0, 0, -56), 8)
			_cyl(b_root, 0.26, 0.26, 16.5, Vector3(sgn * 7.2, -2.5, 0.0), olive_mat, Vector3(56, 0, 0), 8)
			_cyl(b_root, 0.26, 0.26, 16.5, Vector3(sgn * 7.2, -2.5, 0.0), olive_mat, Vector3(-56, 0, 0), 8)
	else:
		# Deep concrete launch pad caisson extending 10m below ground + blast berm segments
		_cyl(b_root, 9.2, 11.4, 13.2, Vector3(0.0, -3.4, 0.0), concrete_mat, Vector3.ZERO, 8)
		_cyl(b_root, 7.6, 7.8, 0.25, Vector3(0.0, 3.28, 0.0), dark_steel, Vector3.ZERO, 12)
		for bi in range(4):
			var ang: float = PI * 0.25 + PI * 0.5 * float(bi)
			_box(b_root, Vector3(5.6, 1.15, 1.1), Vector3(cos(ang) * 8.4, 3.7, sin(ang) * 8.4), concrete_mat, Vector3(0, -rad_to_deg(ang) + 90.0, 0))

	# --- Rotating Armored TEL Launcher Chassis & Turntable ---
	var yaw_node := Node3D.new()
	yaw_node.position = Vector3(0.0, 3.8, 0.0)
	b_root.add_child(yaw_node)

	# Armored chassis bed + forward powerpack cab + 4 hydraulic outrigger stabilizer legs
	_box(yaw_node, Vector3(5.6, 1.65, 8.2), Vector3(0.0, 0.15, 0.0), olive_mat)
	_box(yaw_node, Vector3(4.8, 1.85, 2.4), Vector3(0.0, 1.35, -2.65), olive_mat) # Armored equipment cab
	_box(yaw_node, Vector3(3.6, 0.65, 0.20), Vector3(0.0, 1.75, -3.88), dark_steel) # Armored shutter slits
	for ox in [-3.4, 3.4]:
		for oz in [-2.8, 2.8]:
			_box(yaw_node, Vector3(1.4, 0.55, 0.75), Vector3(ox, -0.25, oz), dark_steel)
			_cyl(yaw_node, 0.36, 0.44, 1.1, Vector3(ox + (0.45 if ox > 0 else -0.45), -0.55, oz), hazard_y, Vector3.ZERO, 8)
	# Rear elevation trunnion yoke
	for tx in [-2.65, 2.65]:
		_box(yaw_node, Vector3(0.55, 2.4, 1.6), Vector3(tx, 1.45, 2.2), dark_steel)

	# --- Elevating Patriot-Style Quad-Canister Launch Rack ---
	var rack_node := Node3D.new()
	rack_node.position = Vector3(0.0, 1.85, 0.65)
	rack_node.rotation_degrees.x = 34.0
	yaw_node.add_child(rack_node)

	# Structural rack cradle frame
	_box(rack_node, Vector3(4.9, 0.38, 6.2), Vector3(0.0, 0.0, -0.4), dark_steel)
	var rail_nodes: Array[Node3D] = []
	var can_positions := [
		Vector3(-1.65, 0.92, -0.4),
		Vector3(-0.55, 0.92, -0.4),
		Vector3( 0.55, 0.92, -0.4),
		Vector3( 1.65, 0.92, -0.4),
	]
	for cp in can_positions:
		var m_holder := Node3D.new()
		m_holder.position = cp
		rack_node.add_child(m_holder)
		# Ribbed rectangular armored missile canister
		_box(m_holder, Vector3(0.96, 1.05, 6.8), Vector3.ZERO, canister_mat)
		# Structural reinforcement ribs along the canister
		for rz in [-2.4, -0.8, 0.8, 2.4]:
			_box(m_holder, Vector3(1.06, 1.14, 0.22), Vector3(0.0, 0.0, rz), dark_steel)
		# Front frangible launch cover (white/grey with red warning border) + rear exhaust blow-out cap
		_box(m_holder, Vector3(0.84, 0.92, 0.16), Vector3(0.0, 0.0, -3.44), cap_mat, Vector3.ZERO, false)
		_box(m_holder, Vector3(0.92, 0.14, 0.18), Vector3(0.0, 0.42, -3.46), strobe_red, Vector3.ZERO, false)
		_box(m_holder, Vector3(0.86, 0.94, 0.18), Vector3(0.0, 0.0,  3.44), dark_steel, Vector3.ZERO, false)
		rail_nodes.append(m_holder)

	# --- Phased-Array Fire-Control Radar Mast on Turntable Rear-Side ---
	var radar_node := Node3D.new()
	radar_node.position = Vector3(-2.3, 2.2, -2.5)
	yaw_node.add_child(radar_node)
	_cyl(radar_node, 0.28, 0.36, 3.6, Vector3(0.0, 1.5, 0.0), dark_steel, Vector3.ZERO, 10)
	# Angled octagonal Patriot-style phased-array radar face
	var array_housing := _box(radar_node, Vector3(2.8, 2.4, 0.65), Vector3(0.0, 3.6, 0.0), olive_mat, Vector3(-18.0, 0.0, 0.0))
	_box(array_housing, Vector3(2.4, 2.0, 0.14), Vector3(0.0, 0.0, -0.34), radar_face, Vector3.ZERO, false)
	_box(radar_node, Vector3(0.32, 0.32, 0.32), Vector3(0.0, 5.05, 0.15), strobe_red, Vector3.ZERO, false)

	return {"yaw_node": yaw_node, "rack_node": rack_node, "rails": rail_nodes, "radar_node": radar_node}

# ==============================================================================
# 6. PLAYABLE AIRCRAFT PARITY (F-16 & F/A-18F SMOOTH-NORMAL + PBR MATERIAL POLISH)
# ==============================================================================
static func polish_aircraft_model(model: Node3D, arche_idx: int, skin_slug: String) -> void:
	# Target F-16 (arche_idx == 0) and F/A-18F (arche_idx == 1), preserving all blend shapes & AirframeFracture!
	if DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(model) or (arche_idx != 0 and arche_idx != 1):
		return
	if skin_slug == "void-bloom":
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(model, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		# 1. Angle-weighted smooth normals (crease 52 deg) preserving all blend shapes!
		var smoothed: ArrayMesh = _get_or_build_smoothed_mesh(mi.mesh, 52.0)
		if smoothed != null:
			mi.mesh = smoothed
		# 2. PBR material polish (satin aerospace clearcoat on fuselage, glossy tinted canopy glass, metallic nozzles)
		for s in range(mi.mesh.get_surface_count()):
			var base_mat: Material = mi.get_active_material(s)
			if not (base_mat is StandardMaterial3D):
				continue
			var sm := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			var col: Color = sm.albedo_color
			var lum: float = col.r * 0.299 + col.g * 0.587 + col.b * 0.114
			var sname: String = mi.mesh.surface_get_name(s).to_lower() + " " + mi.name.to_lower()
			var is_recess: bool = sname.contains("recess") or sname.contains("liner") or (sm.albedo_texture == null and lum < 0.14)
			var is_canopy: bool = (
				not sname.contains("frame")
				and (
					sname.contains("canopy") or sname.contains("glass") or sname.contains("cockpit")
					or (sm.albedo_texture == null and lum < 0.24 and (col.b >= col.r * 0.95 or (col.r > 0.14 and col.g > 0.10 and col.b < 0.08)))
				)
			)
			var is_nozzle: bool = sname.contains("nozzle") or sname.contains("exhaust") or sname.contains("burn")
			if is_canopy:
				# Glossy gold/smoked-tinted fighter canopy glass
				sm.roughness = minf(sm.roughness, 0.06)
				sm.metallic = maxf(sm.metallic, 0.62)
				sm.clearcoat_enabled = true
				sm.clearcoat = 1.0
				sm.clearcoat_roughness = 0.04
			elif is_recess:
				# Keep recessed intake ducts & exhaust interiors dark matte
				sm.roughness = maxf(sm.roughness, 0.85)
				sm.metallic = minf(sm.metallic, 0.08)
			elif is_nozzle:
				sm.roughness = clampf(sm.roughness * 0.65, 0.24, 0.40)
				sm.metallic = maxf(sm.metallic, 0.80)
			else:
				# Aerospace low-observable / tactical satin paint finish
				sm.roughness = clampf(sm.roughness * 0.62, 0.30, 0.48)
				sm.metallic = clampf(maxf(sm.metallic, 0.26), 0.24, 0.46)
				sm.clearcoat_enabled = true
				sm.clearcoat = 0.32
				sm.clearcoat_roughness = 0.28
			mi.set_surface_override_material(s, sm)

static func _collect_mesh_instances(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c in node.get_children():
		_collect_mesh_instances(c, out)

static func _get_or_build_smoothed_mesh(src: Mesh, crease_deg: float) -> ArrayMesh:
	var key: int = src.get_instance_id()
	if _smoothed_mesh_cache.has(key):
		return _smoothed_mesh_cache[key] as ArrayMesh
	if not (src is ArrayMesh):
		return null
	var src_am := src as ArrayMesh
	var out := ArrayMesh.new()
	out.blend_shape_mode = src_am.blend_shape_mode
	var bs_count: int = src_am.get_blend_shape_count()
	for b in range(bs_count):
		out.add_blend_shape(src_am.get_blend_shape_name(b))
	var cos_thresh: float = cos(deg_to_rad(crease_deg))

	for s in range(src_am.get_surface_count()):
		var ptype := src_am.surface_get_primitive_type(s)
		var arrays := src_am.surface_get_arrays(s)
		var bs_arrays := src_am.surface_get_blend_shape_arrays(s)
		if ptype == Mesh.PRIMITIVE_TRIANGLES and arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var new_norms := _compute_creased_smooth_normals(verts, indices, cos_thresh)
			if new_norms.size() == verts.size():
				arrays[Mesh.ARRAY_NORMAL] = new_norms
		out.add_surface_from_arrays(ptype, arrays, bs_arrays)
		out.surface_set_name(s, src_am.surface_get_name(s))
		var smat := src_am.surface_get_material(s)
		if smat != null:
			out.surface_set_material(s, smat)

	_smoothed_mesh_cache[key] = out
	return out

static func _compute_creased_smooth_normals(verts: PackedVector3Array, indices: PackedInt32Array, cos_thresh: float) -> PackedVector3Array:
	var v_count: int = verts.size()
	var out_n := PackedVector3Array()
	out_n.resize(v_count)
	var tri_count: int = (indices.size() / 3) if not indices.is_empty() else (v_count / 3)
	if tri_count <= 0:
		return out_n

	# Group coincident vertex indices by quantized position and accumulate face normals per vertex
	var pos_groups: Dictionary = {}
	var vert_face_n := PackedVector3Array()
	vert_face_n.resize(v_count)
	for i in range(v_count):
		var v: Vector3 = verts[i]
		var qk := Vector3i(roundi(v.x * 2000.0), roundi(v.y * 2000.0), roundi(v.z * 2000.0))
		if not pos_groups.has(qk):
			pos_groups[qk] = PackedInt32Array([i])
		else:
			(pos_groups[qk] as PackedInt32Array).append(i)

	for t in range(tri_count):
		var i0: int = indices[t * 3] if not indices.is_empty() else (t * 3)
		var i1: int = indices[t * 3 + 1] if not indices.is_empty() else (t * 3 + 1)
		var i2: int = indices[t * 3 + 2] if not indices.is_empty() else (t * 3 + 2)
		var fn: Vector3 = (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
		if fn.length_squared() > 1e-12:
			vert_face_n[i0] += fn
			vert_face_n[i1] += fn
			vert_face_n[i2] += fn

	for i in range(v_count):
		var n0: Vector3 = vert_face_n[i]
		if n0.length_squared() < 1e-12:
			out_n[i] = Vector3.UP
			continue
		var n0_dir: Vector3 = n0.normalized()
		var v: Vector3 = verts[i]
		var qk := Vector3i(roundi(v.x * 2000.0), roundi(v.y * 2000.0), roundi(v.z * 2000.0))
		var grp: PackedInt32Array = pos_groups[qk]
		var acc := n0
		for j in grp:
			if j == i:
				continue
			var nj: Vector3 = vert_face_n[j]
			if nj.length_squared() > 1e-12 and n0_dir.dot(nj.normalized()) >= cos_thresh:
				acc += nj
		out_n[i] = acc.normalized() if acc.length_squared() > 1e-12 else n0_dir
	return out_n
