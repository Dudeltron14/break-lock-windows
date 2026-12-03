extends RefCounted
class_name ServiceAssets

# ==============================================================================
# HIGH-DETAIL 3D GROUND SUPPORT EQUIPMENT, ORDNANCE & REFUELING ASSETS
# Multi-part PBR-shaded military flight-line models:
# - Fuel Bowser Truck (domed tank, catwalk/railings, hatches, rear ladder,
#   beveled cab w/ windshield frame/mirrors/grille/headlights, mudguards,
#   multi-part tires/hubs, side hose reel drum & pressure gauge panel)
# - MJ-1B Munitions Loader (low-profile wing-clearing chassis, operator seat &
#   control console, articulated scissor lift + telescoping hydraulic cylinder,
#   padded ordnance cradle, hazard striping)
# - Tarmac Floodlight Carts (towable trailer w/ hitch & outriggers, louvered
#   generator w/ exhaust stack, telescoping collared mast, dual visored lamps)
# - Swept trapezoidal airfoil ordnance fins & subtle pressurized flow indicators
# ==============================================================================

static func mat(col: Color, rough: float = 0.45, metal: float = 0.25, emit_e: float = 0.0, emit_col: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.01:
		m.emission_enabled = true
		m.emission = emit_col if emit_col != Color.BLACK else col
		m.emission_energy_multiplier = emit_e
	return m

static func _box(parent: Node3D, sz: Vector3, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 16) -> MeshInstance3D:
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
	parent.add_child(mi)
	return mi

static func _hemi(parent: Node3D, radius: float, height: float, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = height
	sm.is_hemisphere = true
	sm.radial_segments = segs
	sm.rings = 10
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func _wheel(parent: Node3D, pos: Vector3, radius: float, width: float, tire_m: Material, rim_m: Material, hub_m: Material = null) -> void:
	# Beveled multi-part military tire: central tread band + slightly recessed sidewalls + deep rim + lug hub
	_cyl(parent, radius, radius, width * 0.72, pos, tire_m, Vector3(0, 0, 90), 18)
	_cyl(parent, radius * 0.93, radius * 0.93, width, pos, tire_m, Vector3(0, 0, 90), 18)
	_cyl(parent, radius * 0.54, radius * 0.54, width + 0.022, pos, rim_m, Vector3(0, 0, 90), 12)
	var cap_m: Material = hub_m if hub_m != null else rim_m
	_cyl(parent, radius * 0.24, radius * 0.28, width + 0.048, pos, cap_m, Vector3(0, 0, 90), 8)

static func _swept_fin(parent: Node3D, root_chord: float, tip_chord: float, span: float, sweep_z: float, thickness: float, pos: Vector3, rot_z_deg: float, m: Material) -> MeshInstance3D:
	# Extruded trapezoidal diamond-section airfoil fin extending along +X (nose is -Z, tail is +Z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)

	var r_le := Vector3(0.0, 0.0, -root_chord * 0.5)
	var r_te := Vector3(0.0, 0.0, root_chord * 0.5)
	var r_mid_z: float = lerpf(r_le.z, r_te.z, 0.38)
	var r_top := Vector3(0.0, thickness * 0.5, r_mid_z)
	var r_bot := Vector3(0.0, -thickness * 0.5, r_mid_z)

	var t_le_z: float = r_le.z + sweep_z
	var t_te_z: float = t_le_z + tip_chord
	var t_le := Vector3(span, 0.0, t_le_z)
	var t_te := Vector3(span, 0.0, t_te_z)
	var t_mid_z: float = lerpf(t_le_z, t_te_z, 0.38)
	var t_top := Vector3(span, thickness * 0.24, t_mid_z)
	var t_bot := Vector3(span, -thickness * 0.24, t_mid_z)

	var add_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)

	# Upper surfaces (leading + trailing)
	add_quad.call(r_le, t_le, t_top, r_top)
	add_quad.call(r_top, t_top, t_te, r_te)
	# Lower surfaces (leading + trailing)
	add_quad.call(r_bot, t_bot, t_le, r_le)
	add_quad.call(r_te, t_te, t_bot, r_bot)
	# Tip cap
	st.add_vertex(t_le); st.add_vertex(t_te); st.add_vertex(t_top)
	st.add_vertex(t_le); st.add_vertex(t_bot); st.add_vertex(t_te)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = Vector3(0.0, 0.0, rot_z_deg)
	parent.add_child(mi)
	return mi

static func _basis_y_along(dir: Vector3) -> Basis:
	var y_ax: Vector3 = dir.normalized()
	if y_ax.length_squared() < 0.0001:
		return Basis.IDENTITY
	var ref_v := Vector3.UP if absf(y_ax.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_ax: Vector3 = ref_v.cross(y_ax).normalized()
	var z_ax: Vector3 = x_ax.cross(y_ax).normalized()
	return Basis(x_ax, y_ax, z_ax)

# ------------------------------------------------------------------------------
# 1. GROUNDED 3D MILITARY FUEL BOWSER TRUCK (Origin at tarmac ground y = 0)
# ------------------------------------------------------------------------------
static func build_fuel_truck(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "FuelBowserTruck"
	parent.add_child(root)

	var olive := mat(Color("45523b"), 0.62, 0.18)
	var olive_dark := mat(Color("343e2d"), 0.68, 0.18)
	var steel := mat(Color("828c94"), 0.34, 0.78)
	var dark_steel := mat(Color("252a30"), 0.52, 0.62)
	var chrome := mat(Color("cfd6dc"), 0.20, 0.90)
	var brass := mat(Color("cfa244"), 0.28, 0.86)
	var tire := mat(Color("15171a"), 0.90, 0.05)
	var glass := mat(Color("1a2a36"), 0.14, 0.48)
	var amber := mat(Color("ffaa18"), 0.25, 0.10, 1.8)
	var headlight_m := mat(Color("fff0cc"), 0.12, 0.05, 1.6)
	var taillight_m := mat(Color("d6281e"), 0.28, 0.10, 0.9)
	var red_stripe := mat(Color("c43426"), 0.45, 0.15)
	var white_m := mat(Color("dde2e6"), 0.50, 0.12)

	# 6 Grounded multi-part wheels (radius 0.36m -> bottom touches y = 0.0)
	for wx in [-0.84, 0.84]:
		for wz in [-1.52, 0.72, 1.54]:
			_wheel(root, Vector3(wx, 0.36, wz), 0.36, 0.27, tire, dark_steel, olive_dark)

	# Twin chassis frame rails, crossmembers, front & rear heavy bumpers
	for rx in [-0.46, 0.46]:
		_box(root, Vector3(0.14, 0.22, 4.48), Vector3(rx, 0.56, 0.02), dark_steel)
	_box(root, Vector3(1.48, 0.16, 4.18), Vector3(0.0, 0.62, 0.04), dark_steel)
	# Front bumper + tow shackles + rear bumper + taillights
	_box(root, Vector3(1.74, 0.20, 0.20), Vector3(0.0, 0.56, -2.28), dark_steel)
	for tx in [-0.52, 0.52]:
		_box(root, Vector3(0.08, 0.09, 0.12), Vector3(tx, 0.56, -2.40), steel)
	_box(root, Vector3(1.68, 0.18, 0.16), Vector3(0.0, 0.56, 2.34), dark_steel)
	for lx in [-0.66, 0.66]:
		_box(root, Vector3(0.18, 0.08, 0.05), Vector3(lx, 0.57, 2.43), taillight_m)

	# Wheel arches & mudguards
	for wx in [-0.84, 0.84]:
		# Front fender arch + mudflap
		_box(root, Vector3(0.34, 0.06, 0.88), Vector3(wx, 0.82, -1.52), olive_dark)
		_box(root, Vector3(0.32, 0.28, 0.03), Vector3(wx, 0.34, -1.08), tire)
		# Rear tandem mudguard + rear mudflap
		_box(root, Vector3(0.36, 0.06, 1.72), Vector3(wx, 0.82, 1.13), olive_dark)
		_box(root, Vector3(0.34, 0.30, 0.03), Vector3(wx, 0.34, 1.98), tire)

	# Beveled forward cab (lower nose/grille + upper cabin + sloped roof)
	_box(root, Vector3(1.62, 0.54, 1.38), Vector3(0.0, 0.96, -1.54), olive)
	_box(root, Vector3(1.56, 0.52, 1.18), Vector3(0.0, 1.44, -1.46), olive)
	_box(root, Vector3(1.48, 0.08, 1.06), Vector3(0.0, 1.72, -1.44), olive_dark)
	# Windshield frame + recessed glass + A-pillars + twin wipers
	_box(root, Vector3(1.46, 0.44, 0.07), Vector3(0.0, 1.45, -2.06), dark_steel, Vector3(-14, 0, 0))
	_box(root, Vector3(1.34, 0.36, 0.04), Vector3(0.0, 1.45, -2.09), glass, Vector3(-14, 0, 0))
	_box(root, Vector3(0.04, 0.38, 0.06), Vector3(0.0, 1.45, -2.10), dark_steel, Vector3(-14, 0, 0))
	for wx in [-0.36, 0.30]:
		_box(root, Vector3(0.24, 0.016, 0.02), Vector3(wx, 1.32, -2.12), dark_steel, Vector3(-14, 0, 14))
	# Front radiator grille slats + recessed headlights + amber turn markers
	_box(root, Vector3(0.92, 0.30, 0.05), Vector3(0.0, 0.94, -2.23), dark_steel)
	for gi in range(4):
		_box(root, Vector3(0.86, 0.028, 0.04), Vector3(0.0, 0.84 + float(gi) * 0.068, -2.25), steel)
	for hx in [-0.62, 0.62]:
		_box(root, Vector3(0.22, 0.14, 0.06), Vector3(hx, 0.92, -2.23), dark_steel)
		_box(root, Vector3(0.16, 0.09, 0.04), Vector3(hx, 0.92, -2.25), headlight_m)
		_box(root, Vector3(0.08, 0.05, 0.04), Vector3(hx + (0.14 if hx > 0.0 else -0.14), 0.92, -2.24), amber)
	# Cab doors, recessed side windows, door handles & side mirrors on brackets
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.04, 0.78, 0.78), Vector3(sx * 0.81, 1.18, -1.46), olive_dark)
		_box(root, Vector3(0.04, 0.34, 0.62), Vector3(sx * 0.80, 1.44, -1.44), glass)
		_box(root, Vector3(0.04, 0.03, 0.14), Vector3(sx * 0.84, 1.12, -1.24), dark_steel)
		# Mirror arm + mirror housing
		_box(root, Vector3(0.16, 0.025, 0.025), Vector3(sx * 0.88, 1.54, -1.90), dark_steel)
		_box(root, Vector3(0.16, 0.025, 0.025), Vector3(sx * 0.88, 1.34, -1.90), dark_steel)
		_box(root, Vector3(0.05, 0.24, 0.12), Vector3(sx * 0.96, 1.44, -1.90), dark_steel)
	# Roof strobe beacon with protective base
	_cyl(root, 0.10, 0.12, 0.05, Vector3(0.0, 1.78, -1.44), dark_steel, Vector3.ZERO, 12)
	var beacon := _cyl(root, 0.075, 0.085, 0.15, Vector3(0.0, 1.88, -1.44), amber, Vector3.ZERO, 12)

	# Domed aluminum fuel tank with elliptical end-caps, mounting saddles & straps
	var tank_y := 1.40
	var tank_z := 0.56
	var tank_len := 2.45
	var tank_r := 0.72
	_cyl(root, tank_r, tank_r, tank_len, Vector3(0.0, tank_y, tank_z), steel, Vector3(90, 0, 0), 24)
	# Front & rear domed hemispherical end-caps
	_hemi(root, tank_r, tank_r * 0.55, Vector3(0.0, tank_y, tank_z - tank_len * 0.5), steel, Vector3(-90, 0, 0), 24)
	_hemi(root, tank_r, tank_r * 0.55, Vector3(0.0, tank_y, tank_z + tank_len * 0.5), steel, Vector3(90, 0, 0), 24)
	# Tank structural mounting cradles & steel bands + hazard stripe
	for sz in [-0.40, 0.56, 1.52]:
		_cyl(root, tank_r + 0.028, tank_r + 0.028, 0.09, Vector3(0.0, tank_y, sz), dark_steel, Vector3(90, 0, 0), 24)
		_box(root, Vector3(1.28, 0.24, 0.16), Vector3(0.0, 0.78, sz), dark_steel)
	_cyl(root, tank_r + 0.018, tank_r + 0.018, 0.24, Vector3(0.0, tank_y, tank_z), red_stripe, Vector3(90, 0, 0), 24)
	_cyl(root, tank_r + 0.020, tank_r + 0.020, 0.06, Vector3(0.0, tank_y, tank_z), white_m, Vector3(90, 0, 0), 24)

	# Top catwalk deck, safety railings & 3 fill hatches
	_box(root, Vector3(0.62, 0.04, 2.38), Vector3(0.0, tank_y + tank_r + 0.03, tank_z), dark_steel)
	for rx in [-0.30, 0.30]:
		_box(root, Vector3(0.028, 0.028, 2.34), Vector3(rx, tank_y + tank_r + 0.22, tank_z), steel)
		for pz in [-0.55, 0.18, 0.92, 1.65]:
			_cyl(root, 0.014, 0.014, 0.20, Vector3(rx, tank_y + tank_r + 0.12, pz), steel, Vector3.ZERO, 8)
	for hz in [-0.15, 0.56, 1.28]:
		_cyl(root, 0.16, 0.18, 0.08, Vector3(0.0, tank_y + tank_r + 0.07, hz), dark_steel, Vector3.ZERO, 14)
		_cyl(root, 0.12, 0.12, 0.04, Vector3(0.0, tank_y + tank_r + 0.12, hz), chrome, Vector3.ZERO, 14)

	# Rear pump manifold cabinet + rear access ladder
	_box(root, Vector3(1.42, 0.68, 0.44), Vector3(0.0, 1.02, 2.12), olive)
	_box(root, Vector3(1.30, 0.54, 0.04), Vector3(0.0, 1.02, 2.35), olive_dark)
	# Rear access ladder on starboard rear side
	for lx in [0.34, 0.66]:
		_cyl(root, 0.018, 0.018, 1.68, Vector3(lx, 1.48, 2.39), dark_steel, Vector3.ZERO, 8)
	for ri in range(6):
		_cyl(root, 0.013, 0.013, 0.32, Vector3(0.50, 0.78 + float(ri) * 0.27, 2.39), chrome, Vector3(0, 0, 90), 8)

	# Detailed side hose reel drum + pressure gauge panel (port side facing aircraft)
	_box(root, Vector3(0.28, 0.64, 1.10), Vector3(-0.78, 1.00, 0.05), olive_dark)
	# Recessed pressure gauge panel with 2 dials + brass manifold valves
	_box(root, Vector3(0.04, 0.36, 0.44), Vector3(-0.92, 1.06, -0.22), dark_steel)
	for gz in [-0.32, -0.12]:
		_cyl(root, 0.065, 0.065, 0.03, Vector3(-0.94, 1.12, gz), chrome, Vector3(0, 0, 90), 14)
		_cyl(root, 0.052, 0.052, 0.034, Vector3(-0.945, 1.12, gz), white_m, Vector3(0, 0, 90), 14)
		_cyl(root, 0.028, 0.028, 0.05, Vector3(-0.94, 0.96, gz), brass, Vector3(0, 0, 90), 10)
	# Hose reel drum housing + animated side pump flow-wheel
	_cyl(root, 0.26, 0.26, 0.16, Vector3(-0.84, 1.02, 0.40), dark_steel, Vector3(0, 0, 90), 18)
	_cyl(root, 0.22, 0.22, 0.18, Vector3(-0.84, 1.02, 0.40), tire, Vector3(0, 0, 90), 18)
	var pump_wheel := Node3D.new()
	pump_wheel.position = Vector3(-0.93, 1.02, 0.40)
	root.add_child(pump_wheel)
	_cyl(pump_wheel, 0.20, 0.20, 0.05, Vector3.ZERO, dark_steel, Vector3(0, 0, 90), 14)
	_box(pump_wheel, Vector3(0.07, 0.34, 0.04), Vector3(-0.02, 0.0, 0.0), red_stripe)
	_box(pump_wheel, Vector3(0.07, 0.04, 0.34), Vector3(-0.02, 0.0, 0.0), red_stripe)
	_cyl(pump_wheel, 0.05, 0.05, 0.09, Vector3(-0.02, 0.0, 0.0), brass, Vector3(0, 0, 90), 10)

	return {"root": root, "beacon": beacon, "pump_wheel": pump_wheel, "hose_anchor": Vector3(-0.96, 1.02, 0.40)}

# ------------------------------------------------------------------------------
# 2. GROUNDED 3D MJ-1B "JAMMER" HYDRAULIC MUNITIONS LOADER CART (y = 0 tarmac)
# Low-profile chassis engineered to clear fighter port wings with ample margin!
# ------------------------------------------------------------------------------
static func build_ordnance_loader(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "MJ1OrdnanceLoader"
	parent.add_child(root)

	var yellow := mat(Color("d99b1e"), 0.46, 0.22)
	var yellow_dark := mat(Color("b47c14"), 0.54, 0.22)
	var dark_steel := mat(Color("252b31"), 0.48, 0.68)
	var chrome := mat(Color("d4dce2"), 0.16, 0.94)
	var tire := mat(Color("15171a"), 0.90, 0.05)
	var pad_rubber := mat(Color("1c1f24"), 0.88, 0.08)
	var hazard_blk := mat(Color("1a1c1e"), 0.65, 0.20)
	var gauge_m := mat(Color("78e0a0"), 0.25, 0.10, 0.5)

	# 4 Grounded low-profile heavy-duty wheels (radius 0.18m -> bottom at y = 0.0)
	for wx in [-0.54, 0.54]:
		for wz in [-0.82, 0.82]:
			_wheel(root, Vector3(wx, 0.18, wz), 0.18, 0.16, tire, dark_steel, yellow_dark)

	# Low-profile MJ-1B armored chassis deck (top at y = 0.38m -> well below wings!)
	_box(root, Vector3(1.06, 0.20, 2.08), Vector3(0.0, 0.28, 0.0), yellow)
	_box(root, Vector3(1.10, 0.08, 0.14), Vector3(0.0, 0.24, -1.04), dark_steel)
	_box(root, Vector3(1.10, 0.08, 0.14), Vector3(0.0, 0.24, 1.04), dark_steel)
	# Hazard striping along front & rear bumpers and side skirts
	for i in range(5):
		var hx: float = -0.40 + float(i) * 0.20
		_box(root, Vector3(0.09, 0.07, 0.02), Vector3(hx, 0.24, -1.11), hazard_blk if i % 2 == 0 else yellow)
		_box(root, Vector3(0.09, 0.07, 0.02), Vector3(hx, 0.24, 1.11), hazard_blk if i % 2 == 0 else yellow)

	# Low-profile rear engine cowling with louver vents (top at y = 0.52m, clears F/A-18F wing easily!)
	_box(root, Vector3(0.96, 0.16, 0.64), Vector3(0.0, 0.44, 0.68), yellow)
	_box(root, Vector3(0.84, 0.03, 0.52), Vector3(0.0, 0.525, 0.68), yellow_dark)
	for vi in range(3):
		_box(root, Vector3(0.98, 0.022, 0.10), Vector3(0.0, 0.44, 0.52 + float(vi) * 0.16), dark_steel)

	# Compact low-slung operator station on starboard front corner (max height y = 0.60m!)
	_box(root, Vector3(0.32, 0.06, 0.30), Vector3(0.34, 0.41, 0.14), pad_rubber) # seat cushion
	_box(root, Vector3(0.30, 0.16, 0.05), Vector3(0.34, 0.49, 0.28), pad_rubber, Vector3(-12, 0, 0)) # low backrest
	# Hydraulic control console + angled steering column & wheel (tucked low, y <= 0.60m)
	_box(root, Vector3(0.24, 0.14, 0.22), Vector3(0.34, 0.45, -0.42), dark_steel)
	_box(root, Vector3(0.08, 0.04, 0.06), Vector3(0.34, 0.53, -0.42), gauge_m)
	for li in range(3):
		_cyl(root, 0.008, 0.008, 0.08, Vector3(0.27 + float(li) * 0.03, 0.55, -0.35), chrome, Vector3(12, 0, 0), 6)
	_cyl(root, 0.020, 0.024, 0.22, Vector3(0.34, 0.48, -0.24), dark_steel, Vector3(-32, 0, 0), 8)
	# Compact steering wheel rim
	var sw := MeshInstance3D.new()
	var sw_t := TorusMesh.new()
	sw_t.inner_radius = 0.075
	sw_t.outer_radius = 0.095
	sw_t.rings = 14
	sw_t.ring_segments = 6
	sw.mesh = sw_t
	sw.material_override = pad_rubber
	sw.position = Vector3(0.34, 0.57, -0.17)
	sw.rotation_degrees = Vector3(-32, 0, 0)
	root.add_child(sw)

	# Hydraulic lift base cylinder barrel + telescoping chrome piston rod (animated by service_cutscene.gd!)
	_cyl(root, 0.072, 0.078, 0.16, Vector3(-0.08, 0.34, -0.18), dark_steel, Vector3.ZERO, 12)
	var piston := _cyl(root, 0.044, 0.046, 0.22, Vector3(-0.08, 0.38, -0.18), chrome, Vector3.ZERO, 12)

	# Articulated scissor-lift arm pair (pivoted at chassis y = 0.34, updated in service_cutscene.gd!)
	var scissor_a := Node3D.new()
	scissor_a.position = Vector3(-0.08, 0.34, -0.46)
	root.add_child(scissor_a)
	for sx in [-0.22, 0.22]:
		_box(scissor_a, Vector3(0.036, 0.045, 0.62), Vector3(sx, 0.0, 0.31), dark_steel)
	var scissor_b := Node3D.new()
	scissor_b.position = Vector3(-0.08, 0.34, 0.10)
	root.add_child(scissor_b)
	for sx in [-0.26, 0.26]:
		_box(scissor_b, Vector3(0.036, 0.045, 0.62), Vector3(sx, 0.0, -0.31), yellow_dark)

	# Padded ordnance cradle tray on lift_node
	var lift_node := Node3D.new()
	lift_node.position = Vector3(-0.08, 0.42, -0.18)
	root.add_child(lift_node)
	_box(lift_node, Vector3(0.64, 0.055, 1.24), Vector3.ZERO, dark_steel)
	for sx in [-0.29, 0.29]:
		_box(lift_node, Vector3(0.045, 0.095, 1.16), Vector3(sx, 0.055, 0.0), yellow)
	# Curved V-block rubber ordnance cradle rollers (front & rear)
	for cz in [-0.38, 0.38]:
		_box(lift_node, Vector3(0.46, 0.04, 0.10), Vector3(0.0, 0.045, cz), dark_steel)
		_box(lift_node, Vector3(0.16, 0.045, 0.12), Vector3(-0.14, 0.075, cz), pad_rubber, Vector3(0, 0, -28))
		_box(lift_node, Vector3(0.16, 0.045, 0.12), Vector3(0.14, 0.075, cz), pad_rubber, Vector3(0, 0, 28))

	return {
		"root": root,
		"lift": lift_node,
		"piston": piston,
		"scissor_a": scissor_a,
		"scissor_b": scissor_b,
	}

# ------------------------------------------------------------------------------
# 3. GROUNDED 3D MOBILE TARMAC FLOODLIGHT & GPU POWER CART (illuminates plane!)
# ------------------------------------------------------------------------------
static func build_worklight_cart(parent: Node3D, light_energy: float = 4.2) -> Node3D:
	var root := Node3D.new()
	root.name = "TarmacWorklightCart"
	parent.add_child(root)

	var yellow := mat(Color("d69820"), 0.48, 0.20)
	var yellow_dark := mat(Color("ab7614"), 0.56, 0.20)
	var dark_steel := mat(Color("24292e"), 0.50, 0.66)
	var steel := mat(Color("68727a"), 0.38, 0.78)
	var tire := mat(Color("16181a"), 0.90, 0.05)
	var lamp_glow := mat(Color("ffebc2"), 0.16, 0.05, 1.85, Color("ffe2a8"))

	# 2 grounded detailed wheels + mudguards
	for wx in [-0.46, 0.46]:
		_wheel(root, Vector3(wx, 0.22, 0.0), 0.22, 0.14, tire, dark_steel, yellow_dark)
		_box(root, Vector3(0.18, 0.035, 0.48), Vector3(wx, 0.47, 0.0), dark_steel)

	# Trailer frame + A-frame tow hitch + coupler ring
	_box(root, Vector3(0.82, 0.08, 1.18), Vector3(0.0, 0.24, 0.0), dark_steel)
	_box(root, Vector3(0.05, 0.05, 0.68), Vector3(-0.18, 0.24, -0.86), dark_steel, Vector3(0, -18, 0))
	_box(root, Vector3(0.05, 0.05, 0.68), Vector3(0.18, 0.24, -0.86), dark_steel, Vector3(0, 18, 0))
	_cyl(root, 0.045, 0.045, 0.05, Vector3(0.0, 0.24, -1.20), steel, Vector3.ZERO, 10)
	# 4 Outrigger stabilizer legs + ground footpads (firmly on y = 0)
	for ox in [-0.44, 0.44]:
		for oz in [-0.48, 0.48]:
			_box(root, Vector3(0.16, 0.04, 0.04), Vector3(ox * 1.16, 0.24, oz), dark_steel)
			_cyl(root, 0.022, 0.022, 0.24, Vector3(ox * 1.32, 0.12, oz), steel, Vector3.ZERO, 8)
			_box(root, Vector3(0.12, 0.025, 0.12), Vector3(ox * 1.32, 0.012, oz), dark_steel)

	# Generator housing with louver vents + control panel + vertical exhaust stack
	_box(root, Vector3(0.76, 0.50, 1.02), Vector3(0.0, 0.53, 0.02), yellow)
	_box(root, Vector3(0.78, 0.05, 1.06), Vector3(0.0, 0.79, 0.02), yellow_dark)
	for sx in [-0.39, 0.39]:
		for vi in range(4):
			_box(root, Vector3(0.02, 0.032, 0.52), Vector3(sx, 0.42 + float(vi) * 0.075, 0.04), dark_steel)
	_box(root, Vector3(0.38, 0.24, 0.03), Vector3(0.0, 0.54, 0.54), dark_steel)
	# Vertical exhaust pipe + muffler + rain cap
	_cyl(root, 0.045, 0.045, 0.24, Vector3(0.24, 0.90, 0.32), dark_steel, Vector3.ZERO, 10)
	_cyl(root, 0.024, 0.024, 0.34, Vector3(0.24, 1.16, 0.32), steel, Vector3.ZERO, 10)
	_box(root, Vector3(0.07, 0.016, 0.07), Vector3(0.24, 1.34, 0.32), dark_steel, Vector3(12, 0, 0))

	# Telescoping 3-stage mast with clamping collar rings
	_cyl(root, 0.056, 0.060, 0.90, Vector3(0.0, 1.24, -0.10), dark_steel, Vector3.ZERO, 12)
	_cyl(root, 0.072, 0.072, 0.06, Vector3(0.0, 1.68, -0.10), yellow, Vector3.ZERO, 12)
	_cyl(root, 0.042, 0.045, 0.82, Vector3(0.0, 2.08, -0.10), steel, Vector3.ZERO, 12)
	_cyl(root, 0.058, 0.058, 0.055, Vector3(0.0, 2.48, -0.10), yellow, Vector3.ZERO, 12)
	_cyl(root, 0.030, 0.033, 0.62, Vector3(0.0, 2.78, -0.10), steel, Vector3.ZERO, 12)

	# Crossbar yoke + dual articulated floodlight housings with visors & protective grilles
	_box(root, Vector3(0.86, 0.05, 0.05), Vector3(0.0, 3.08, -0.10), dark_steel)
	for lx in [-0.30, 0.30]:
		var head := Node3D.new()
		head.position = Vector3(lx, 3.12, -0.10)
		head.rotation_degrees = Vector3(-12.0, -8.0 if lx > 0.0 else 8.0, 0.0)
		root.add_child(head)
		# Lamp housing + cooling fins
		_box(head, Vector3(0.30, 0.22, 0.16), Vector3.ZERO, dark_steel)
		# Recessed warm reflector lens
		_box(head, Vector3(0.24, 0.16, 0.025), Vector3(0.0, 0.0, -0.076), lamp_glow)
		# Top & side sun visors / glare hoods
		_box(head, Vector3(0.31, 0.018, 0.10), Vector3(0.0, 0.115, -0.11), dark_steel, Vector3(14, 0, 0))
		_box(head, Vector3(0.018, 0.22, 0.09), Vector3(-0.155, 0.0, -0.10), dark_steel)
		_box(head, Vector3(0.018, 0.22, 0.09), Vector3(0.155, 0.0, -0.10), dark_steel)
		# Protective wire grille bars across lens
		for gi in range(3):
			_box(head, Vector3(0.26, 0.010, 0.010), Vector3(0.0, -0.05 + float(gi) * 0.05, -0.095), steel)

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 3.0, -0.45)
	fill.light_color = Color(1.0, 0.94, 0.84)
	fill.light_energy = light_energy
	fill.omni_range = 18.0
	fill.omni_attenuation = 1.2
	root.add_child(fill)
	return root

# ------------------------------------------------------------------------------
# 4. CONTINUOUS SMOOTH EXTRUDED 3D FUEL HOSE + SUBTLE FLOW PULSE INDICATORS
# ------------------------------------------------------------------------------
static func build_curved_hose(parent: Node3D, p_start: Vector3, p_end: Vector3, sag: float = 0.55) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	root.name = "ServiceHose"
	root.set_meta("hose_sag", sag)
	var hose_m := mat(Color("1b2026"), 0.74, 0.16)
	var brass_m := mat(Color("cfa244"), 0.26, 0.88)
	var steel_m := mat(Color("343b42"), 0.42, 0.72)
	# Warm moving bands stay legible against the dark hose in the muted insert.
	var pulse_m := mat(Color("ffd078"), 0.30, 0.30, 2.0, Color("ffb236"))

	var radius := 0.048
	var tube_mi := MeshInstance3D.new()
	tube_mi.name = "HoseTube"
	tube_mi.mesh = ImmediateMesh.new()
	tube_mi.material_override = hose_m
	root.add_child(tube_mi)

	# Machined brass quick-disconnect couplings aligned cleanly along start & end tangents!
	var start_noz := Node3D.new()
	start_noz.name = "StartCoupling"
	root.add_child(start_noz)
	_cyl(start_noz, 0.068, 0.068, 0.14, Vector3.ZERO, brass_m, Vector3.ZERO, 12)
	_cyl(start_noz, 0.080, 0.080, 0.04, Vector3(0.0, -0.04, 0.0), steel_m, Vector3.ZERO, 6)

	var end_noz := Node3D.new()
	end_noz.name = "EndCoupling"
	root.add_child(end_noz)
	_cyl(end_noz, 0.064, 0.074, 0.16, Vector3.ZERO, brass_m, Vector3.ZERO, 14)
	_cyl(end_noz, 0.084, 0.084, 0.045, Vector3(0.0, 0.05, 0.0), steel_m, Vector3.ZERO, 12)

	var pts := update_curved_hose(root, p_start, p_end, sag, 24, 12, radius)

	# 3 subtle pressurized flow-indicator collars that travel smoothly along the continuous hose
	var pulses: Array[Node3D] = []
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 0.96
	torus.outer_radius = radius * 1.65
	torus.rings = 16
	torus.ring_segments = 6
	for _k in range(3):
		var p_mi := MeshInstance3D.new()
		p_mi.mesh = torus
		p_mi.material_override = pulse_m
		p_mi.visible = false
		root.add_child(p_mi)
		pulses.append(p_mi)

	return {"root": root, "tube": tube_mi, "curve_pts": pts, "pulses": pulses, "nozzle": end_noz, "start_noz": start_noz}

## Dynamically updates a ServiceHose node's catenary tube ImmediateMesh and rigid start/end couplings
## in-place (zero scale distortion, exact endpoint attachment, safe on short/degenerate spans).
static func update_curved_hose(
	hose_root: Node3D,
	p_start: Vector3,
	p_end: Vector3,
	sag: float = 0.55,
	steps: int = 16,
	radial: int = 10,
	radius: float = 0.048
) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if not is_instance_valid(hose_root):
		return pts
	var tube_mi := hose_root.get_node_or_null("HoseTube") as MeshInstance3D
	var start_noz := hose_root.get_node_or_null("StartCoupling") as Node3D
	var end_noz := hose_root.get_node_or_null("EndCoupling") as Node3D
	var span := p_start.distance_to(p_end)
	if not p_start.is_finite() or not p_end.is_finite() or not is_finite(sag) or span < 0.05:
		if tube_mi:
			tube_mi.visible = false
		if end_noz:
			end_noz.visible = false
		return pts
	var segs := maxi(steps, 6)
	var rad_segs := maxi(radial, 6)
	pts.resize(segs + 1)
	for i in range(segs + 1):
		var t: float = float(i) / float(segs)
		var pt: Vector3 = p_start.lerp(p_end, t)
		pt.y -= sin(t * PI) * maxf(sag, 0.0)
		pts[i] = pt

	var rings: Array[PackedVector3Array] = []
	var norms: Array[PackedVector3Array] = []
	var prev_up := Vector3.UP
	for i in range(segs + 1):
		var tang: Vector3
		if i == 0:
			tang = (pts[1] - pts[0]).normalized()
		elif i == segs:
			tang = (pts[segs] - pts[segs - 1]).normalized()
		else:
			tang = (pts[i + 1] - pts[i - 1]).normalized()
		if tang.length_squared() < 0.0001:
			tang = Vector3.FORWARD
		var right: Vector3 = tang.cross(prev_up)
		if right.length_squared() < 0.0001:
			right = tang.cross(Vector3.RIGHT)
		right = right.normalized()
		var up: Vector3 = right.cross(tang).normalized()
		prev_up = up
		var ring := PackedVector3Array()
		var nring := PackedVector3Array()
		ring.resize(rad_segs)
		nring.resize(rad_segs)
		for r in range(rad_segs):
			var a: float = TAU * float(r) / float(rad_segs)
			var nrm := (right * cos(a) + up * sin(a)).normalized()
			nring[r] = nrm
			ring[r] = pts[i] + nrm * radius
		rings.append(ring)
		norms.append(nring)

	if tube_mi:
		var im := tube_mi.mesh as ImmediateMesh
		if im == null:
			im = ImmediateMesh.new()
			tube_mi.mesh = im
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(segs):
			var r0 := rings[i]
			var r1 := rings[i + 1]
			var n0 := norms[i]
			var n1 := norms[i + 1]
			for r in range(rad_segs):
				var rn := (r + 1) % rad_segs
				# Godot 4 uses CW front-face winding: (v2 - v0).cross(v1 - v0) aligns with outward normal +N.
				im.surface_set_normal(n0[r]); im.surface_add_vertex(r0[r])
				im.surface_set_normal(n0[rn]); im.surface_add_vertex(r0[rn])
				im.surface_set_normal(n1[rn]); im.surface_add_vertex(r1[rn])
				im.surface_set_normal(n0[r]); im.surface_add_vertex(r0[r])
				im.surface_set_normal(n1[rn]); im.surface_add_vertex(r1[rn])
				im.surface_set_normal(n1[r]); im.surface_add_vertex(r1[r])
		im.surface_end()
		tube_mi.visible = true

	var start_dir: Vector3 = (pts[1] - pts[0]).normalized()
	var end_dir: Vector3 = (pts[segs] - pts[segs - 1]).normalized()
	if start_noz:
		start_noz.visible = true
		start_noz.position = p_start
		start_noz.basis = _basis_y_along(start_dir)
	if end_noz:
		end_noz.visible = true
		end_noz.position = p_end
		end_noz.basis = _basis_y_along(end_dir)
	return pts

# ------------------------------------------------------------------------------
# 5. HIGH-DETAIL AERODYNAMIC MISSILES & ORDNANCE (Nose strictly points -Z!)
# ------------------------------------------------------------------------------
static func build_missile(parent: Node3D, length: float = 1.65, rad: float = 0.052, body_col: Color = Color("e8edf2"), band_col: Color = Color("d9a62e")) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var body_m := mat(body_col, 0.36, 0.25)
	var nose_m := mat(Color("222830"), 0.22, 0.65)
	var seeker_m := mat(Color("18222c"), 0.08, 0.88)
	var band_m := mat(band_col, 0.40, 0.20)
	var fin_m := mat(Color("343c44"), 0.42, 0.68)
	var rail_m := mat(Color("4c545c"), 0.45, 0.72)
	var noz_m := mat(Color("1e2226"), 0.45, 0.80)

	# LAU-127 mounting pylon rail on top of missile
	_box(root, Vector3(rad * 1.1, rad * 1.35, length * 0.70), Vector3(0.0, rad * 1.38, 0.0), rail_m)
	# Cylindrical body aligned along Z (CylinderMesh is Y-axis; rotate -90 deg X so +Y -> -Z nose!)
	_cyl(root, rad, rad, length * 0.78, Vector3(0.0, 0.0, length * 0.06), body_m, Vector3(-90, 0, 0), 16)
	# Forward-pointing aerodynamic seeker nose cone + IR/radar dome tip at -Z
	_cyl(root, rad * 0.36, rad, length * 0.20, Vector3(0.0, 0.0, -length * 0.42), nose_m, Vector3(-90, 0, 0), 16)
	_hemi(root, rad * 0.36, rad * 0.42, Vector3(0.0, 0.0, -length * 0.52), seeker_m, Vector3(-90, 0, 0), 14)
	# Rocket motor exhaust nozzle at +Z
	_cyl(root, rad * 0.92, rad * 0.72, length * 0.05, Vector3(0.0, 0.0, length * 0.47), noz_m, Vector3(-90, 0, 0), 14)
	# Warhead yellow tactical band + rocket motor brown band
	_cyl(root, rad * 1.03, rad * 1.03, length * 0.065, Vector3(0.0, 0.0, -length * 0.18), band_m, Vector3(-90, 0, 0), 16)
	_cyl(root, rad * 1.02, rad * 1.02, length * 0.04, Vector3(0.0, 0.0, length * 0.14), mat(Color("6e4422"), 0.45, 0.2), Vector3(-90, 0, 0), 16)

	# Cruciform swept trapezoidal airfoil rear stabilizer fins & forward canards!
	for i in range(4):
		var ang_deg: float = 45.0 + float(i) * 90.0
		_swept_fin(root, length * 0.16, length * 0.085, rad * 2.45, length * 0.068, 0.012, Vector3(0.0, 0.0, length * 0.36), ang_deg, fin_m)
		_swept_fin(root, length * 0.095, length * 0.036, rad * 1.55, length * 0.052, 0.009, Vector3(0.0, 0.0, -length * 0.24), ang_deg, fin_m)
	return root

static func build_hydra_pod(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var olive := mat(Color("3d473a"), 0.58, 0.30)
	var steel := mat(Color("2c3238"), 0.42, 0.72)
	var warhead := mat(Color("c43828"), 0.40, 0.25)

	# Pylon lug on top
	_box(root, Vector3(0.08, 0.12, 0.82), Vector3(0.0, 0.18, 0.0), steel)
	# Main 7-tube LAU-131 rocket pod cylinder (-Z forward)
	_cyl(root, 0.145, 0.145, 1.05, Vector3.ZERO, olive, Vector3(-90, 0, 0), 18)
	# Front & rear bezels + 7 visible recessed rocket tubes with warhead tips
	_cyl(root, 0.152, 0.152, 0.06, Vector3(0.0, 0.0, -0.52), steel, Vector3(-90, 0, 0), 18)
	_cyl(root, 0.150, 0.140, 0.08, Vector3(0.0, 0.0, 0.53), steel, Vector3(-90, 0, 0), 18)
	_cyl(root, 0.026, 0.032, 0.08, Vector3(0.0, 0.0, -0.56), warhead, Vector3(-90, 0, 0), 8)
	for i in range(6):
		var a: float = TAU * float(i) / 6.0
		_cyl(root, 0.025, 0.030, 0.08, Vector3(cos(a) * 0.078, sin(a) * 0.078, -0.56), warhead, Vector3(-90, 0, 0), 8)
	return root

static func build_jdam_bomb(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var olive := mat(Color("374036"), 0.54, 0.30)
	var steel := mat(Color("454c54"), 0.40, 0.70)
	var yellow := mat(Color("dfb024"), 0.40, 0.20)

	# Mk-84 aerodynamic body + tapered nose fuze (-Z forward)
	_cyl(root, 0.135, 0.145, 1.15, Vector3(0.0, 0.0, 0.05), olive, Vector3(-90, 0, 0), 18)
	_cyl(root, 0.026, 0.135, 0.36, Vector3(0.0, 0.0, -0.70), olive, Vector3(-90, 0, 0), 18)
	_cyl(root, 0.142, 0.142, 0.10, Vector3(0.0, 0.0, -0.45), yellow, Vector3(-90, 0, 0), 18)
	# JDAM dorsal GPS conduit fairing + mid-body strakes
	_box(root, Vector3(0.055, 0.045, 1.05), Vector3(0.0, 0.145, 0.15), steel)
	for sx in [-1.0, 1.0]:
		_swept_fin(root, 0.56, 0.36, 0.10, 0.16, 0.014, Vector3(0.0, 0.0, 0.02), 0.0 if sx > 0.0 else 180.0, steel)
	# JDAM GPS tail guidance kit + 4 swept trapezoidal airfoil tail fins
	_cyl(root, 0.145, 0.105, 0.38, Vector3(0.0, 0.0, 0.80), steel, Vector3(-90, 0, 0), 18)
	for i in range(4):
		var ang_deg: float = 45.0 + float(i) * 90.0
		_swept_fin(root, 0.26, 0.14, 0.24, 0.11, 0.016, Vector3(0.0, 0.0, 0.86), ang_deg, steel)
	return root

static func build_gau8_drum(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var steel := mat(Color("384048"), 0.42, 0.72)
	var brass := mat(Color("d4a442"), 0.28, 0.88)
	var dark := mat(Color("22262b"), 0.55, 0.60)
	_cyl(root, 0.28, 0.28, 0.78, Vector3.ZERO, steel, Vector3(-90, 0, 0), 18)
	_cyl(root, 0.30, 0.30, 0.06, Vector3(0, 0, -0.36), dark, Vector3(-90, 0, 0), 18)
	_cyl(root, 0.30, 0.30, 0.06, Vector3(0, 0, 0.36), dark, Vector3(-90, 0, 0), 18)
	for i in range(8):
		var a: float = TAU * float(i) / 8.0
		_cyl(root, 0.032, 0.032, 0.82, Vector3(cos(a) * 0.20, sin(a) * 0.20, 0.0), brass, Vector3(-90, 0, 0), 8)
	return root

# ------------------------------------------------------------------------------
# 6. REALISTIC SLATTED METALLIC DROGUE BASKET & PROBE
# ------------------------------------------------------------------------------
static func build_realistic_drogue(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "RealisticDrogue"
	parent.add_child(root)
	var visual := Node3D.new()
	visual.name = "Visual"
	root.add_child(visual)

	var steel := mat(Color("363d44"), 0.35, 0.82)
	var canopy_w := mat(Color("e6ebf0"), 0.65, 0.10)
	var stripe_o := mat(Color("e85c24"), 0.55, 0.12)
	var led_g := mat(Color("38ff98"), 0.18, 0.05, 1.35)

	# Central machined coupling reception hub (facing aft +Z where fighter probe enters)
	_cyl(visual, 0.16, 0.22, 0.48, Vector3(0.0, 0.0, -0.18), steel, Vector3(90, 0, 0), 16)
	# Subtle docking status LED ring inside coupling throat
	var led := MeshInstance3D.new()
	var t_led := TorusMesh.new()
	t_led.inner_radius = 0.14
	t_led.outer_radius = 0.175
	t_led.rings = 16
	t_led.ring_segments = 6
	led.mesh = t_led
	led.rotation_degrees.x = 90.0
	led.position = Vector3(0.0, 0.0, 0.06)
	led.material_override = led_g
	visual.add_child(led)

	# 8 radial strut ribs fanning aft to the parachute stabilization ring
	for i in range(8):
		var a: float = TAU * float(i) / 8.0
		var rib := _box(visual, Vector3(0.03, 0.03, 0.92), Vector3(cos(a) * 0.38, sin(a) * 0.38, 0.42), steel)
		rib.look_at_from_position(Vector3(cos(a) * 0.38, sin(a) * 0.38, 0.42), Vector3(cos(a) * 0.68, sin(a) * 0.68, 0.86), Vector3.UP)

	# Open-ended ribbed parachute stabilization collar (white + high-vis orange band)
	var ring_w := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.58
	cm.bottom_radius = 0.72
	cm.height = 0.34
	cm.radial_segments = 20
	cm.cap_top = false
	cm.cap_bottom = false
	ring_w.mesh = cm
	ring_w.rotation_degrees.x = -90.0
	ring_w.position = Vector3(0.0, 0.0, 0.72)
	var mw := canopy_w.duplicate() as StandardMaterial3D
	mw.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_w.material_override = mw
	visual.add_child(ring_w)

	var ring_o := MeshInstance3D.new()
	var cmo := CylinderMesh.new()
	cmo.top_radius = 0.69
	cmo.bottom_radius = 0.74
	cmo.height = 0.12
	cmo.radial_segments = 20
	cmo.cap_top = false
	cmo.cap_bottom = false
	ring_o.mesh = cmo
	ring_o.rotation_degrees.x = -90.0
	ring_o.position = Vector3(0.0, 0.0, 0.88)
	var mo := stripe_o.duplicate() as StandardMaterial3D
	mo.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_o.material_override = mo
	visual.add_child(ring_o)
	return root

static func build_fighter_probe(parent: Node3D, mount: Vector3) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = mount
	var ti := mat(Color("78828c"), 0.30, 0.85)
	var brass := mat(Color("d6ae52"), 0.22, 0.92)
	var dark := mat(Color("282e34"), 0.45, 0.70)
	# Base housing + angled titanium boom extending forward (-Z) + machined probe tip
	_box(parent, Vector3(0.18, 0.15, 0.42), mount + Vector3(0.0, 0.0, 0.12), dark)
	_cyl(root, 0.032, 0.045, 1.25, Vector3(0.0, 0.04, -0.58), ti, Vector3(-86, 0, 0), 12)
	_cyl(root, 0.042, 0.028, 0.18, Vector3(0.0, 0.09, -1.24), brass, Vector3(-86, 0, 0), 12)
	return root
