extends Node3D

const DURATION := 1.9
const POOL_SIZE := 4
static var _shared_fire_mesh: SphereMesh
static var _shared_smoke_mesh: SphereMesh
static var _shared_spark_mesh: BoxMesh
static var _shared_ring_mesh: TorusMesh
static var _pool: Array = []
static var _pool_parent_id: int = 0
static var _pool_cursor: int = 0

var age := 0.0
var active := false
var pieces: Array[Dictionary] = []
var fire_material: StandardMaterial3D
var core_material: StandardMaterial3D
var smoke_material: StandardMaterial3D
var spark_material: StandardMaterial3D
var shock_material: StandardMaterial3D
var flash_mesh: MeshInstance3D
var shock_ring: MeshInstance3D
var shock_dome: MeshInstance3D

static func _ensure_shared_meshes() -> void:
	if _shared_fire_mesh == null:
		_shared_fire_mesh = SphereMesh.new()
		_shared_fire_mesh.radial_segments = 8
		_shared_fire_mesh.rings = 4
	if _shared_smoke_mesh == null:
		_shared_smoke_mesh = SphereMesh.new()
		_shared_smoke_mesh.radial_segments = 8
		_shared_smoke_mesh.rings = 4
	if _shared_spark_mesh == null:
		_shared_spark_mesh = BoxMesh.new()
		_shared_spark_mesh.size = Vector3(0.14, 0.14, 1.35)
	if _shared_ring_mesh == null:
		_shared_ring_mesh = TorusMesh.new()
		_shared_ring_mesh.inner_radius = 0.86
		_shared_ring_mesh.outer_radius = 1.0
		_shared_ring_mesh.rings = 20
		_shared_ring_mesh.ring_segments = 8

static func get_prewarm_materials() -> Array[StandardMaterial3D]:
	_ensure_shared_meshes()
	var mats: Array[StandardMaterial3D] = []
	var m_em := StandardMaterial3D.new()
	m_em.albedo_color = Color(1.0, 0.4, 0.05)
	m_em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_em.emission_enabled = true
	m_em.emission = Color(1.0, 0.4, 0.05)
	m_em.emission_energy_multiplier = 2.0
	mats.append(m_em)
	var m_sm := StandardMaterial3D.new()
	m_sm.albedo_color = Color(0.11, 0.105, 0.1, 0.9)
	m_sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mats.append(m_sm)
	return mats

static func prewarm_pool(parent: Node3D) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var pid := parent.get_instance_id()
	if _pool_parent_id != pid:
		_pool.clear()
		_pool_parent_id = pid
		_pool_cursor = 0
	var clean_pool: Array = []
	for item in _pool:
		if is_instance_valid(item) and item.get_parent() == parent:
			clean_pool.append(item)
	_pool = clean_pool
	while _pool.size() < POOL_SIZE:
		var fx := new()
		fx.visible = false
		fx.set_process(false)
		parent.add_child(fx)
		fx._build()
		_pool.append(fx)

static func spawn(parent: Node3D, world_position: Vector3, scale_mult: float = 1.0) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	prewarm_pool(parent)
	var effect = _pool[_pool_cursor % _pool.size()]
	_pool_cursor = (_pool_cursor + 1) % _pool.size()
	effect._trigger(world_position, scale_mult)
	return effect

func _material(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat

func _build() -> void:
	_ensure_shared_meshes()
	fire_material = _material(Color(1.0, 0.42, 0.08), 2.6)
	core_material = _material(Color(1.0, 0.86, 0.42), 3.2)
	smoke_material = _material(Color(0.14, 0.13, 0.12, 0.88))
	spark_material = _material(Color(1.0, 0.72, 0.18), 3.6)
	shock_material = _material(Color(0.96, 0.98, 1.0, 0.55), 0.8)
	shock_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Rich multi-layer explosion: warm fireball + billowing smoke + radial debris streaks + pressure shockwave!
	for kind in ["fire", "smoke", "spark", "debris"]:
		var count: int = {"fire": 5, "smoke": 6, "spark": 5, "debris": 4}[kind]
		for i in count:
			var mesh := MeshInstance3D.new()
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.mesh = _shared_spark_mesh if kind in ["spark", "debris"] else (_shared_fire_mesh if kind == "fire" else _shared_smoke_mesh)
			mesh.material_override = (core_material if i % 2 == 0 else fire_material) if kind == "fire" else (spark_material if kind == "spark" else smoke_material)
			add_child(mesh)
			pieces.append({"node": mesh, "kind": kind, "velocity": Vector3.UP, "size": 1.0})
	flash_mesh = MeshInstance3D.new()
	flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash_mesh.mesh = _shared_fire_mesh
	flash_mesh.material_override = core_material
	flash_mesh.scale = Vector3.ONE * 3.4
	add_child(flash_mesh)
	shock_ring = MeshInstance3D.new()
	shock_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shock_ring.mesh = _shared_ring_mesh
	shock_ring.material_override = shock_material
	add_child(shock_ring)
	shock_dome = MeshInstance3D.new()
	shock_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shock_dome.mesh = _shared_fire_mesh
	shock_dome.material_override = shock_material
	add_child(shock_dome)

func _trigger(world_position: Vector3, scale_mult: float = 1.0) -> void:
	global_position = world_position
	scale = Vector3.ONE * clampf(scale_mult, 0.5, 5.0)
	age = 0.0
	active = true
	visible = true
	set_process(true)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for piece in pieces:
		var kind: String = piece.kind
		var direction := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.45, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var speed := rng.randf_range(3.0, 7.0) if kind in ["fire", "smoke"] else rng.randf_range(9.0, 20.0)
		var size := rng.randf_range(0.7, 1.25) if kind in ["fire", "smoke"] else rng.randf_range(0.5, 1.2)
		piece["velocity"] = direction * speed
		piece["size"] = size
		var mesh: MeshInstance3D = piece.node
		mesh.position = Vector3.ZERO
		mesh.scale = Vector3.ONE * 0.25
		mesh.visible = true
	if flash_mesh:
		flash_mesh.scale = Vector3.ONE * 3.6
		flash_mesh.visible = true
	if shock_ring:
		shock_ring.scale = Vector3.ONE * 0.8
		shock_ring.visible = true
	if shock_dome:
		shock_dome.scale = Vector3.ONE * 0.8
		shock_dome.visible = true

func _process(delta: float) -> void:
	if not active:
		set_process(false)
		return
	age += delta
	if age >= DURATION:
		active = false
		visible = false
		set_process(false)
		return
	var fire_alpha := clampf((0.95 - age) / 0.35, 0.0, 1.0)
	fire_material.albedo_color = Color(1.0, lerpf(0.32, 0.68, clampf(1.0 - age * 2.0, 0.0, 1.0)), 0.06, fire_alpha)
	core_material.albedo_color.a = fire_alpha
	smoke_material.albedo_color.a = 0.85 * clampf((DURATION - age) / 0.65, 0.0, 1.0)
	spark_material.albedo_color.a = clampf((1.25 - age) / 0.45, 0.0, 1.0)
	var shock_t: float = clampf(age / 0.46, 0.0, 1.0)
	if shock_material:
		shock_material.albedo_color.a = pow(1.0 - shock_t, 1.6) * 0.52
	if shock_ring:
		var r_sc: float = lerpf(1.2, 16.5, 1.0 - pow(1.0 - shock_t, 2.4))
		shock_ring.visible = shock_t < 0.99
		shock_ring.scale = Vector3(r_sc, r_sc * 0.25, r_sc)
	if shock_dome:
		var d_sc: float = lerpf(1.0, 11.5, 1.0 - pow(1.0 - shock_t, 2.2))
		shock_dome.visible = shock_t < 0.92
		shock_dome.scale = Vector3(d_sc, d_sc * 0.72, d_sc)
	if flash_mesh:
		var f_sc := 4.2 * clampf(1.0 - age / 0.35, 0.0, 1.0)
		flash_mesh.visible = f_sc > 0.05
		flash_mesh.scale = Vector3.ONE * maxf(0.05, f_sc)
	for piece in pieces:
		var mesh: MeshInstance3D = piece.node
		var kind: String = piece.kind
		var velocity: Vector3 = piece.velocity
		if kind == "fire":
			mesh.position = velocity * minf(age, 0.65) * 0.5
			mesh.scale = Vector3.ONE * piece.size * (0.25 + 1.8 * minf(age * 3.0, 1.0))
			mesh.visible = fire_alpha > 0.0
		elif kind == "smoke":
			mesh.position = velocity * age * 0.45 + Vector3.UP * age * 1.8
			mesh.scale = Vector3.ONE * piece.size * (0.25 + age * 1.5)
		else:
			mesh.position = velocity * age + Vector3.DOWN * 5.0 * age * age
			mesh.scale = Vector3.ONE * piece.size
			if velocity.length_squared() > 0.01:
				mesh.look_at(mesh.global_position + velocity, Vector3.UP)
			if kind == "spark":
				mesh.visible = age < 1.25
