extends Node3D

## Retractable Tricycle Landing Gear Visual & Hydraulic Animation (game/landing_gear.gd)
## Attached to each aircraft visual; smoothly deploys/retracts via set_progress(0.0..1.0).
## Includes dark recessed wheel-well backing, hydraulic retraction actuators, scissor torque
## links, nose taxi/landing light with lens, and beveled multi-part tires with hubs.

const GEAR_CONFIGS := {
	# Per-aircraft local attachment points (nose = -Z, tail = +Z, right = +X, belly = -Y)
	0: {"nose": Vector3(0.0, -0.34, -1.25), "main_x": 0.62, "main_y": -0.30, "main_z": 0.42, "len": 0.78, "wheel_r": 0.14}, # F-16
	1: {"nose": Vector3(0.0, -0.34, -1.55), "main_x": 0.85, "main_y": -0.28, "main_z": 0.48, "len": 0.80, "wheel_r": 0.15}, # F/A-18F
	2: {"nose": Vector3(0.0, -0.36, -1.20), "main_x": 0.65, "main_y": -0.32, "main_z": 0.45, "len": 0.76, "wheel_r": 0.14}, # Gripen
	3: {"nose": Vector3(0.0, -0.34, -1.65), "main_x": 0.96, "main_y": -0.30, "main_z": 0.55, "len": 0.82, "wheel_r": 0.16}, # Su-35
	4: {"nose": Vector3(0.0, -0.36, -1.70), "main_x": 0.92, "main_y": -0.32, "main_z": 0.58, "len": 0.82, "wheel_r": 0.16}, # MiG-25
	5: {"nose": Vector3(0.0, -0.36, -1.35), "main_x": 0.72, "main_y": -0.32, "main_z": 0.48, "len": 0.78, "wheel_r": 0.14}, # J-10
}

static var _strut_mat: StandardMaterial3D
static var _oleo_mat: StandardMaterial3D
static var _dark_metal_mat: StandardMaterial3D
static var _tire_mat: StandardMaterial3D
static var _hub_mat: StandardMaterial3D
static var _door_mat: StandardMaterial3D
static var _well_mat: StandardMaterial3D
static var _lamp_lens_mat: StandardMaterial3D

var _nose_pivot: Node3D
var _left_pivot: Node3D
var _right_pivot: Node3D
var _nose_door: Node3D
var _left_door: Node3D
var _right_door: Node3D
var _progress: float = -1.0

static func _ensure_materials() -> void:
	if _strut_mat == null:
		_strut_mat = StandardMaterial3D.new()
		_strut_mat.albedo_color = Color(0.76, 0.79, 0.82)
		_strut_mat.metallic = 0.48
		_strut_mat.roughness = 0.36
	if _oleo_mat == null:
		_oleo_mat = StandardMaterial3D.new()
		_oleo_mat.albedo_color = Color(0.90, 0.93, 0.96)
		_oleo_mat.metallic = 0.92
		_oleo_mat.roughness = 0.14
	if _dark_metal_mat == null:
		_dark_metal_mat = StandardMaterial3D.new()
		_dark_metal_mat.albedo_color = Color(0.20, 0.23, 0.27)
		_dark_metal_mat.metallic = 0.65
		_dark_metal_mat.roughness = 0.45
	if _tire_mat == null:
		_tire_mat = StandardMaterial3D.new()
		_tire_mat.albedo_color = Color(0.09, 0.095, 0.105)
		_tire_mat.roughness = 0.90
		_tire_mat.metallic = 0.04
	if _hub_mat == null:
		_hub_mat = StandardMaterial3D.new()
		_hub_mat.albedo_color = Color(0.62, 0.66, 0.70)
		_hub_mat.metallic = 0.68
		_hub_mat.roughness = 0.32
	if _door_mat == null:
		_door_mat = StandardMaterial3D.new()
		_door_mat.albedo_color = Color(0.36, 0.40, 0.45)
		_door_mat.metallic = 0.25
		_door_mat.roughness = 0.62
	if _well_mat == null:
		_well_mat = StandardMaterial3D.new()
		_well_mat.albedo_color = Color(0.04, 0.045, 0.05)
		_well_mat.roughness = 0.95
		_well_mat.metallic = 0.10
	if _lamp_lens_mat == null:
		_lamp_lens_mat = StandardMaterial3D.new()
		_lamp_lens_mat.albedo_color = Color(1.0, 0.96, 0.84)
		_lamp_lens_mat.roughness = 0.08
		_lamp_lens_mat.metallic = 0.10
		_lamp_lens_mat.emission_enabled = true
		_lamp_lens_mat.emission = Color(1.0, 0.94, 0.78)
		_lamp_lens_mat.emission_energy_multiplier = 2.6

static func create_for_plane(plane_type: int) -> Node3D:
	var gear := new()
	gear.name = "LandingGear"
	gear._build(clampi(plane_type, 0, 5))
	gear.set_progress(0.0)
	return gear

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _make_wheel_well(pos: Vector3, sz: Vector3) -> void:
	# Dark recessed wheel-well cavity + interior structural ribs
	_add_box(self, sz, pos, _well_mat)
	_add_box(self, Vector3(sz.x + 0.03, 0.015, sz.z + 0.03), pos + Vector3(0.0, -sz.y * 0.5 + 0.008, 0.0), _dark_metal_mat)

func _build(plane_type: int) -> void:
	_ensure_materials()
	var cfg: Dictionary = GEAR_CONFIGS.get(plane_type, GEAR_CONFIGS[0])
	var strut_len: float = float(cfg.len)
	var wheel_r: float = float(cfg.wheel_r)

	# 1. Nose gear assembly + recessed wheel well + bay door
	var nose_p: Vector3 = cfg.nose
	_make_wheel_well(nose_p + Vector3(0.0, -0.012, 0.18), Vector3(0.22, 0.024, 0.54))

	_nose_pivot = _make_leg(strut_len, wheel_r * 0.85, true)
	_nose_pivot.position = nose_p
	add_child(_nose_pivot)

	_nose_door = _make_bay_door(Vector3(0.24, 0.028, 0.56), Vector3(-0.12, 0.0, 0.0))
	_nose_door.position = nose_p + Vector3(0.12, 0.02, 0.18)
	add_child(_nose_door)

	# 2. Left & Right main gear assemblies + recessed wheel wells + bay doors
	var mx: float = float(cfg.main_x)
	var my: float = float(cfg.main_y)
	var mz: float = float(cfg.main_z)

	_make_wheel_well(Vector3(-mx, my - 0.016, mz), Vector3(0.26, 0.024, 0.56))
	_left_pivot = _make_leg(strut_len * 1.04, wheel_r, false)
	_left_pivot.position = Vector3(-mx, my, mz)
	add_child(_left_pivot)

	_left_door = _make_bay_door(Vector3(0.30, 0.028, 0.62), Vector3(-0.15, 0.0, 0.0))
	_left_door.position = Vector3(-mx - 0.12, my + 0.02, mz)
	add_child(_left_door)

	_make_wheel_well(Vector3(mx, my - 0.016, mz), Vector3(0.26, 0.024, 0.56))
	_right_pivot = _make_leg(strut_len * 1.04, wheel_r, false)
	_right_pivot.position = Vector3(mx, my, mz)
	add_child(_right_pivot)

	_right_door = _make_bay_door(Vector3(0.30, 0.028, 0.62), Vector3(0.15, 0.0, 0.0))
	_right_door.position = Vector3(mx + 0.12, my + 0.02, mz)
	add_child(_right_door)

func _make_leg(length: float, wheel_r: float, is_nose: bool) -> Node3D:
	var pivot := Node3D.new()

	# Upper hydraulic oleo barrel + mounting trunnion collar
	var r_up: float = 0.038 if is_nose else 0.046
	_add_cyl(pivot, r_up * 1.35, r_up * 1.35, 0.06, Vector3(0.0, -0.04, 0.0), _dark_metal_mat, Vector3.ZERO, 12)
	_add_cyl(pivot, r_up, r_up * 0.90, length * 0.58, Vector3(0.0, -length * 0.29, 0.0), _strut_mat, Vector3.ZERO, 14)
	# Lower gland seal collar at bottom of upper cylinder
	_add_cyl(pivot, r_up * 1.15, r_up * 1.10, 0.045, Vector3(0.0, -length * 0.57, 0.0), _dark_metal_mat, Vector3.ZERO, 14)

	# Lower chrome oleo piston + axle fork block
	_add_cyl(pivot, 0.029, 0.028, length * 0.42, Vector3(0.0, -length * 0.77, 0.0), _oleo_mat, Vector3.ZERO, 14)
	_add_cyl(pivot, 0.038, 0.038, 0.055, Vector3(0.0, -length + wheel_r * 0.2, 0.0), _dark_metal_mat, Vector3(0.0, 0.0, 90.0), 12)

	# Articulated V-shaped scissor torque links connecting upper barrel to lower axle collar
	var torque_z: float = 0.055 if is_nose else -0.062
	var torque_sign: float = 1.0 if is_nose else -1.0
	var knee_y: float = -length * 0.69
	_add_box(pivot, Vector3(0.028, 0.018, 0.13), Vector3(0.0, -length * 0.62, torque_z), _strut_mat, Vector3(torque_sign * 34.0, 0.0, 0.0))
	_add_box(pivot, Vector3(0.028, 0.018, 0.13), Vector3(0.0, -length * 0.76, torque_z), _strut_mat, Vector3(-torque_sign * 34.0, 0.0, 0.0))
	_add_cyl(pivot, 0.014, 0.014, 0.036, Vector3(0.0, knee_y, torque_z + torque_sign * 0.048), _dark_metal_mat, Vector3(0.0, 0.0, 90.0), 10)

	# Diagonal drag brace + telescoping hydraulic retraction actuator (barrel + chrome piston)
	var brace_z: float = 0.15 if is_nose else -0.14
	var brace_ang: float = -34.0 if is_nose else 30.0
	_add_cyl(pivot, 0.020, 0.020, length * 0.52, Vector3(0.0, -length * 0.27, brace_z), _strut_mat, Vector3(brace_ang, 0.0, 0.0), 10)
	# Hydraulic retraction actuator mounted alongside the drag brace
	var act_x: float = 0.055 if is_nose else -0.065
	_add_cyl(pivot, 0.018, 0.018, length * 0.24, Vector3(act_x, -length * 0.14, brace_z * 0.55), _dark_metal_mat, Vector3(brace_ang * 0.85, 0.0, 0.0), 10)
	_add_cyl(pivot, 0.011, 0.011, length * 0.24, Vector3(act_x, -length * 0.30, brace_z * 0.95), _oleo_mat, Vector3(brace_ang * 0.85, 0.0, 0.0), 10)

	# Nose taxi/landing light assembly with housing, mounting bracket & glowing optical lens
	if is_nose:
		var lamp_y := -length * 0.42
		_add_box(pivot, Vector3(0.044, 0.024, 0.055), Vector3(0.0, lamp_y, -0.042), _dark_metal_mat)
		_add_cyl(pivot, 0.038, 0.032, 0.048, Vector3(0.0, lamp_y, -0.070), _dark_metal_mat, Vector3(90.0, 0.0, 0.0), 14)
		_add_cyl(pivot, 0.031, 0.031, 0.012, Vector3(0.0, lamp_y, -0.094), _lamp_lens_mat, Vector3(90.0, 0.0, 0.0), 14)

	# Beveled multi-part tire(s) with recessed metallic rims, brake hubs & axle
	var tire_offsets: Array = [-0.062, 0.062] if is_nose else [0.0]
	var tire_w: float = 0.072 if is_nose else 0.135
	if is_nose:
		_add_cyl(pivot, 0.022, 0.022, 0.16, Vector3(0.0, -length + wheel_r * 0.2, 0.0), _dark_metal_mat, Vector3(0.0, 0.0, 90.0), 10)

	for ox in tire_offsets:
		var tpos := Vector3(ox, -length + wheel_r * 0.2, 0.0)
		# Beveled tire: wider central tread band + slightly narrower beveled sidewalls
		_add_cyl(pivot, wheel_r, wheel_r, tire_w * 0.66, tpos, _tire_mat, Vector3(0.0, 0.0, 90.0), 18)
		_add_cyl(pivot, wheel_r * 0.92, wheel_r * 0.92, tire_w, tpos, _tire_mat, Vector3(0.0, 0.0, 90.0), 18)
		# Metallic wheel rim + recessed inner hub + lug cap
		_add_cyl(pivot, wheel_r * 0.54, wheel_r * 0.54, tire_w + 0.012, tpos, _hub_mat, Vector3(0.0, 0.0, 90.0), 14)
		_add_cyl(pivot, wheel_r * 0.34, wheel_r * 0.34, tire_w + 0.022, tpos, _dark_metal_mat, Vector3(0.0, 0.0, 90.0), 10)
		_add_cyl(pivot, wheel_r * 0.18, wheel_r * 0.20, tire_w + 0.030, tpos, _strut_mat, Vector3(0.0, 0.0, 90.0), 8)

	return pivot

func _make_bay_door(size: Vector3, local_offset: Vector3) -> Node3D:
	var hinge := Node3D.new()
	_add_box(hinge, size, local_offset, _door_mat)
	# Interior door stiffener rib & red warning edge trim
	_add_box(hinge, Vector3(size.x * 0.78, 0.010, size.z * 0.84), local_offset + Vector3(0.0, size.y * 0.5 + 0.004, 0.0), _strut_mat)
	return hinge

func set_progress(p: float) -> void:
	var clamped := clampf(p, 0.0, 1.0)
	if is_equal_approx(clamped, _progress):
		return
	_progress = clamped
	visible = clamped > 0.01
	if not visible:
		return

	# Doors swing open first (0.0 -> 0.30), then struts swing down smoothly (0.12 -> 1.0)
	var door_t := smoothstep(0.0, 0.30, clamped)
	var leg_t := smoothstep(0.12, 1.0, clamped)

	if _nose_pivot:
		# Stowed = folded backward (+94 deg), deployed = vertical (0 deg)
		_nose_pivot.rotation_degrees.x = lerpf(94.0, 0.0, leg_t)
	if _left_pivot:
		# Stowed = folded inward (+88 deg), deployed = slight outward stance (-6 deg)
		_left_pivot.rotation_degrees.z = lerpf(88.0, -6.0, leg_t)
	if _right_pivot:
		_right_pivot.rotation_degrees.z = lerpf(-88.0, 6.0, leg_t)

	if _nose_door:
		_nose_door.rotation_degrees.z = lerpf(0.0, -82.0, door_t)
	if _left_door:
		_left_door.rotation_degrees.z = lerpf(0.0, 82.0, door_t)
	if _right_door:
		_right_door.rotation_degrees.z = lerpf(0.0, -82.0, door_t)
