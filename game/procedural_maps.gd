extends RefCounted

# ==============================================================================
# PROCEDURAL & REAL-DATA 3D MAP GENERATOR (game/procedural_maps.gd)
# High-Res 257x257 HeightMapShape3D + Layered MultiMeshInstance3D + Landmarks
# Zero photogrammetry blobs, fast load times, crisp architectural detail
# ==============================================================================

const TERRAIN_SHADER = preload("res://shaders/terrain_realistic.gdshader")
const WATER_SHADER = preload("res://shaders/map_water.gdshader")
const TOWER_SHADER = preload("res://shaders/tower_glass.gdshader")
const GroundTargets = preload("res://ground_targets.gd")
const TreePrototypes = preload("res://tree_prototypes.gd")
const MapAssets = preload("res://map_asset_builders.gd")
const BUILDING_LIBRARY_PATH := "res://models/building-library.glb"
const SEATTLE_FIT_PATH := "res://models/seattle-fit.json"

static var _building_lib_cache: Dictionary = {}
static var _building_lib_loaded: bool = false

static func _load_building_meshes() -> Dictionary:
	if _building_lib_loaded:
		return _building_lib_cache
	_building_lib_loaded = true
	if not ResourceLoader.exists(BUILDING_LIBRARY_PATH):
		return _building_lib_cache
	var packed := load(BUILDING_LIBRARY_PATH) as PackedScene
	if packed == null:
		return _building_lib_cache
	var lib := packed.instantiate()
	for part in lib.find_children("*", "MeshInstance3D", true, false):
		var mi := part as MeshInstance3D
		if mi and mi.mesh != null:
			_building_lib_cache[str(mi.name).replace("_", "-")] = mi.mesh
	lib.free()
	return _building_lib_cache

static func _add_lib_mesh(parent: Node3D, meshes: Dictionary, asset_name: String, pos: Vector3, rot_y: float = 0.0, scale_v: Vector3 = Vector3.ONE) -> bool:
	if not meshes.has(asset_name):
		return false
	var mi := MeshInstance3D.new()
	mi.name = asset_name
	mi.mesh = meshes[asset_name]
	mi.position = pos
	mi.rotation.y = rot_y
	mi.scale = scale_v
	parent.add_child(mi)
	return true

static func _add_box_collider(parent: Node3D, pos: Vector3, size: Vector3, rot_y: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	body.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)

static func _sample_target_y(heights: PackedFloat32Array, grid: int, world_w: float, world_h: float, cx: float, cz: float, min_y: float) -> float:
	# Seat ground target directly on center terrain surface (with 14m FoundationPlinth below for slopes)
	# so adjacent steep ridges never hoist the target 15-27m into mid-air!
	var h: float = _sample_height(heights, grid, world_w, world_h, cx, cz)
	return maxf(min_y, h)

static func _find_open_water_pos(heights: PackedFloat32Array, grid: int, world_w: float, world_h: float, start_x: float, start_z: float, sea_y: float, clearance: float = 45.0, min_depth: float = 2.5) -> Vector3:
	# Spiral outward from desired water coordinate until a clear deep-water patch is found
	for ring in range(0, 18):
		var r: float = float(ring) * 110.0
		var steps: int = 1 if ring == 0 else 16
		for s in range(steps):
			var ang: float = TAU * float(s) / float(steps)
			var cx: float = start_x + cos(ang) * r
			var cz: float = start_z + sin(ang) * r
			if absf(cx) > world_w * 0.45 or absf(cz) > world_h * 0.45:
				continue
			var max_h: float = _sample_height(heights, grid, world_w, world_h, cx, cz)
			for ox in [-clearance, 0.0, clearance]:
				for oz in [-clearance, 0.0, clearance]:
					max_h = maxf(max_h, _sample_height(heights, grid, world_w, world_h, cx + ox, cz + oz))
			if max_h < sea_y - min_depth:
				return Vector3(cx, sea_y, cz)
	return Vector3(start_x, sea_y, start_z)

static func _add_ground_target(parent: Node3D, kind: String, pos: Vector3, rot_y: float, team: int, target_id: String, add_plinth: bool = true) -> Dictionary:
	var catalog: Dictionary = GroundTargets.get_catalog()
	var spec: Dictionary = catalog.get(kind, catalog["command_bunker"])
	var fp: Vector3 = spec.get("footprint", Vector3(20.0, 10.0, 20.0))

	var inst: Node3D = GroundTargets.create_instance(kind, false)
	inst.name = target_id
	inst.position = pos
	inst.rotation.y = rot_y
	parent.add_child(inst)

	# Grounded sloped concrete retaining plinth so land targets never float over sloped hillsides
	if add_plinth and str(spec.get("domain", "land")) == "land":
		MapAssets.build_target_plinth(inst, fp, 16.0)

	# Solid physics collider so bombs, rockets, bullets, and aircraft physically interact with the target
	var body := StaticBody3D.new()
	body.name = "TargetCollider"
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = fp
	cs.shape = box
	body.position = Vector3(0.0, fp.y * 0.5, 0.0)
	body.add_child(cs)
	inst.add_child(body)

	return {
		"id": target_id,
		"kind": kind,
		"team": team,
		"pos": pos,
		"rot_y": rot_y,
		"footprint": fp,
		"max_hp": float(spec.get("max_hp", 150.0)),
		"points": int(spec.get("points", 250)),
		"node": inst,
	}

static func _as_vec3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

static func _add_terrain_highway(parent: Node3D, heights: PackedFloat32Array, grid: int, world_w: float, world_h: float, pts: Array[Vector2], width: float, mat: Material) -> void:
	if pts.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := width * 0.5
	var skirt_drop := 12.0
	var top_l: Array[Vector3] = []
	var top_r: Array[Vector3] = []
	var bot_l: Array[Vector3] = []
	var bot_r: Array[Vector3] = []
	for i in range(pts.size()):
		var p: Vector2 = pts[i]
		var prev_p: Vector2 = pts[maxi(0, i - 1)]
		var next_p: Vector2 = pts[mini(pts.size() - 1, i + 1)]
		var tang := (next_p - prev_p).normalized()
		var right := Vector2(-tang.y, tang.x)
		var pl := p - right * half_w
		var pr := p + right * half_w
		var hc: float = _sample_height(heights, grid, world_w, world_h, p.x, p.y)
		var hl: float = _sample_height(heights, grid, world_w, world_h, pl.x, pl.y)
		var hr: float = _sample_height(heights, grid, world_w, world_h, pr.x, pr.y)
		var deck_y: float = maxf(6.0, maxf(hc, maxf(hl, hr)) + 1.4)
		top_l.append(Vector3(pl.x, deck_y, pl.y))
		top_r.append(Vector3(pr.x, deck_y, pr.y))
		bot_l.append(Vector3(pl.x, deck_y - skirt_drop, pl.y))
		bot_r.append(Vector3(pr.x, deck_y - skirt_drop, pr.y))
	for i in range(pts.size() - 1):
		# Road deck quad
		st.set_normal(Vector3.UP)
		st.add_vertex(top_l[i]); st.add_vertex(top_r[i]); st.add_vertex(top_r[i + 1])
		st.add_vertex(top_l[i]); st.add_vertex(top_r[i + 1]); st.add_vertex(top_l[i + 1])
		# Left embankment skirt
		st.set_normal(Vector3.LEFT)
		st.add_vertex(bot_l[i]); st.add_vertex(top_l[i]); st.add_vertex(top_l[i + 1])
		st.add_vertex(bot_l[i]); st.add_vertex(top_l[i + 1]); st.add_vertex(bot_l[i + 1])
		# Right embankment skirt
		st.set_normal(Vector3.RIGHT)
		st.add_vertex(top_r[i]); st.add_vertex(bot_r[i]); st.add_vertex(bot_r[i + 1])
		st.add_vertex(top_r[i]); st.add_vertex(bot_r[i + 1]); st.add_vertex(top_r[i + 1])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

const MAP_CONFIGS := {
	"alpine_canyon": {
		"id": "alpine_canyon",
		"label": "ALPINE CANYON (PROCEDURAL)",
		"bounds": [2800.0, 2800.0],
		"spawn": [0.0, 320.0, 2100.0],
		"gate_radius": 65.0,
		"sea_level": 14.0,
		"gates": [
			[0.0, 220.0, 1400.0],
			[-260.0, 195.0, 550.0],
			[210.0, 205.0, -350.0],
			[-120.0, 260.0, -1350.0],
			[420.0, 380.0, -1550.0],
			[780.0, 440.0, -650.0],
			[620.0, 360.0, 520.0],
			[280.0, 260.0, 1320.0],
		],
	},
	"archipelago": {
		"id": "archipelago",
		"label": "PACIFIC ARCHIPELAGO (PROCEDURAL)",
		"bounds": [3200.0, 3200.0],
		"spawn": [0.0, 260.0, 2300.0],
		"gate_radius": 70.0,
		"sea_level": 0.0,
		"gates": [
			[0.0, 165.0, 1450.0],
			[620.0, 150.0, 520.0],
			[1050.0, 190.0, -240.0],
			[450.0, 240.0, -980.0],
			[-520.0, 215.0, -1320.0],
			[-1220.0, 160.0, -420.0],
			[-1080.0, 145.0, 560.0],
			[-420.0, 155.0, 1280.0],
		],
	},
	"seattle": {
		"id": "seattle",
		"label": "GREATER SEATTLE (REAL DEM + OSM)",
		"bounds": [4200.0, 5600.0],
		"spawn": [-1700.0, 340.0, 950.0],
		"gate_radius": 65.0,
		"sea_level": 0.0,
		"gates": [
			[-1600.0, 230.0, 200.0],
			[-1350.0, 270.0, -650.0],
			[-450.0, 250.0, -1250.0],
			[650.0, 240.0, -1050.0],
			[1650.0, 270.0, -250.0],
			[1450.0, 230.0, 850.0],
			[350.0, 220.0, 1350.0],
			[-850.0, 215.0, 1180.0],
		],
	},
}

static func is_procedural_map(id: String) -> bool:
	return MAP_CONFIGS.has(id)

static func metadata(id: String) -> Dictionary:
	if not MAP_CONFIGS.has(id):
		return {}
	return MAP_CONFIGS[id].duplicate(true)

static func sea_level(id: String) -> float:
	if MAP_CONFIGS.has(id):
		return float(MAP_CONFIGS[id].get("sea_level", 0.0))
	return 40.0 if id == "big_sur" else 0.0

static func build_map(id: String) -> Node3D:
	match id:
		"alpine_canyon":
			return _build_alpine_canyon()
		"archipelago":
			return _build_archipelago()
		"seattle":
			return _build_seattle()
		_:
			return null

# ------------------------------------------------------------------------------
# SHARED HEIGHTMAP MESH + NATIVE HeightMapShape3D BUILDER
# ------------------------------------------------------------------------------
static func _build_terrain_node(heights: PackedFloat32Array, grid: int, world_w: float, world_h: float, mat: ShaderMaterial) -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain"

	var step_x: float = world_w / float(grid - 1)
	var step_z: float = world_h / float(grid - 1)
	var half_w: float = world_w * 0.5
	var half_h: float = world_h * 0.5

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.resize(grid * grid)
	norms.resize(grid * grid)
	uvs.resize(grid * grid)

	for gz in range(grid):
		var wz: float = -half_h + float(gz) * step_z
		for gx in range(grid):
			var idx: int = gz * grid + gx
			var wx: float = -half_w + float(gx) * step_x
			verts[idx] = Vector3(wx, heights[idx], wz)
			uvs[idx] = Vector2(float(gx) / float(grid - 1), float(gz) / float(grid - 1))

	for gz in range(grid):
		var zm: int = maxi(0, gz - 1)
		var zp: int = mini(grid - 1, gz + 1)
		for gx in range(grid):
			var xm: int = maxi(0, gx - 1)
			var xp: int = mini(grid - 1, gx + 1)
			var dx: float = (heights[gz * grid + xp] - heights[gz * grid + xm]) / (float(xp - xm) * step_x)
			var dz: float = (heights[zp * grid + gx] - heights[zm * grid + gx]) / (float(zp - zm) * step_z)
			norms[gz * grid + gx] = Vector3(-dx, 1.0, -dz).normalized()

	indices.resize((grid - 1) * (grid - 1) * 6)
	var ptr := 0
	for gz in range(grid - 1):
		for gx in range(grid - 1):
			var i00: int = gz * grid + gx
			var i10: int = i00 + 1
			var i01: int = i00 + grid
			var i11: int = i01 + 1
			indices[ptr] = i00
			indices[ptr + 1] = i10
			indices[ptr + 2] = i11
			indices[ptr + 3] = i00
			indices[ptr + 4] = i11
			indices[ptr + 5] = i01
			ptr += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.material_override = mat
	root.add_child(mi)
	root.set_meta("heightmap_info", {"heights": heights, "grid": grid, "world_w": world_w, "world_h": world_h})

	var body := StaticBody3D.new()
	body.name = "TerrainCollider"
	body.collision_layer = 1
	body.collision_mask = 1
	var hshape := HeightMapShape3D.new()
	hshape.map_width = grid
	hshape.map_depth = grid
	hshape.map_data = heights
	var col := CollisionShape3D.new()
	col.shape = hshape
	col.scale = Vector3(step_x, 1.0, step_z)
	body.add_child(col)
	root.add_child(body)
	return root

static func _sample_height(heights: PackedFloat32Array, grid: int, world_w: float, world_h: float, wx: float, wz: float) -> float:
	var u: float = clampf((wx / world_w) + 0.5, 0.0, 1.0) * float(grid - 1)
	var v: float = clampf((wz / world_h) + 0.5, 0.0, 1.0) * float(grid - 1)
	var x0: int = clampi(int(floor(u)), 0, grid - 1)
	var z0: int = clampi(int(floor(v)), 0, grid - 1)
	var x1: int = mini(x0 + 1, grid - 1)
	var z1: int = mini(z0 + 1, grid - 1)
	var fx: float = u - float(x0)
	var fz: float = v - float(z0)
	var h00: float = heights[z0 * grid + x0]
	var h10: float = heights[z0 * grid + x1]
	var h01: float = heights[z1 * grid + x0]
	var h11: float = heights[z1 * grid + x1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)

static func _add_water_plane(parent: Node3D, size_x: float, size_z: float, y_level: float, deep: Color, shallow: Color) -> void:
	var water := MeshInstance3D.new()
	water.name = "WaterPlane"
	var pm := PlaneMesh.new()
	pm.size = Vector2(size_x, size_z)
	water.mesh = pm
	water.position = Vector3(0.0, y_level, 0.0)
	var wmat := ShaderMaterial.new()
	wmat.shader = WATER_SHADER
	wmat.set_shader_parameter("deep_color", deep)
	wmat.set_shader_parameter("shallow_color", shallow)
	water.material_override = wmat
	parent.add_child(water)

static func _add_box_structure(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot_y: float = 0.0, collide: bool = true) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)

static func _add_cylinder_structure(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, height: float, mat: Material, rot_x: float = 0.0, rot_z: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = Vector3(rot_x, 0.0, rot_z)
	parent.add_child(mi)

# ------------------------------------------------------------------------------
# LAYERED 3D TREE MESH GENERATORS (Multi-Tier Pine & Tropical Palm Canopy)
# ------------------------------------------------------------------------------
static func _append_cone_tier(st: SurfaceTool, y_bot: float, y_top: float, r_bot: float, r_top: float, segs: int, col_bot: Color, col_top: Color, rot_offset: float = 0.0) -> void:
	for s in range(segs):
		var a0: float = rot_offset + (float(s) / float(segs)) * TAU
		var a1: float = rot_offset + (float(s + 1) / float(segs)) * TAU
		var b0 := Vector3(cos(a0) * r_bot, y_bot, sin(a0) * r_bot)
		var b1 := Vector3(cos(a1) * r_bot, y_bot, sin(a1) * r_bot)
		var t0 := Vector3(cos(a0) * r_top, y_top, sin(a0) * r_top)
		var t1 := Vector3(cos(a1) * r_top, y_top, sin(a1) * r_top)
		st.set_color(col_bot); st.add_vertex(b0)
		st.set_color(col_bot); st.add_vertex(b1)
		st.set_color(col_top); st.add_vertex(t1)
		if r_top > 0.05:
			st.set_color(col_bot); st.add_vertex(b0)
			st.set_color(col_top); st.add_vertex(t1)
			st.set_color(col_top); st.add_vertex(t0)

static func _build_layered_pine_mesh(base_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_col := Color(0.24, 0.16, 0.10)
	_append_cone_tier(st, 0.0, 6.0, 1.3, 0.9, 5, trunk_col, trunk_col, 0.0)
	_append_cone_tier(st, 4.5, 13.0, 6.8, 1.4, 6, base_col * 0.78, base_col * 1.05, 0.0)
	_append_cone_tier(st, 9.5, 18.0, 5.4, 1.0, 6, base_col * 0.88, base_col * 1.15, 0.5)
	_append_cone_tier(st, 14.0, 22.5, 3.6, 0.0, 6, base_col * 0.96, base_col * 1.25, 1.0)
	st.generate_normals()
	return st.commit()

static func _build_tropical_palm_mesh(base_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_col := Color(0.36, 0.27, 0.18)
	_append_cone_tier(st, 0.0, 13.0, 1.2, 0.7, 5, trunk_col, trunk_col * 1.1, 0.0)
	# Lush layered tropical umbrella canopy
	_append_cone_tier(st, 11.0, 15.0, 7.6, 4.2, 7, base_col * 0.80, base_col * 1.12, 0.0)
	_append_cone_tier(st, 14.0, 18.5, 5.6, 0.5, 7, base_col * 0.95, base_col * 1.28, 0.45)
	st.generate_normals()
	return st.commit()

static func _add_instanced_trees(parent: Node3D, heights: PackedFloat32Array, grid: int, world_w: float, world_h: float, min_h: float, max_h: float, count: int, seed_val: int, tree_color: Color, tropical: bool = false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var transforms: Array[Transform3D] = []
	for _i in range(count * 3):
		if transforms.size() >= count:
			break
		var wx: float = rng.randf_range(-world_w * 0.46, world_w * 0.46)
		var wz: float = rng.randf_range(-world_h * 0.46, world_h * 0.46)
		var h: float = _sample_height(heights, grid, world_w, world_h, wx, wz)
		if h < min_h or h > max_h:
			continue
		var hx: float = _sample_height(heights, grid, world_w, world_h, wx + 15.0, wz)
		var hz: float = _sample_height(heights, grid, world_w, world_h, wx, wz + 15.0)
		if absf(hx - h) > 10.5 or absf(hz - h) > 10.5:
			continue
		var sc: float = rng.randf_range(0.75, 1.55)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.88, 1.28), sc))
		transforms.append(Transform3D(b, Vector3(wx, h - 1.5, wz)))
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _build_tropical_palm_mesh(tree_color) if tropical else _build_layered_pine_mesh(tree_color)
	mm.instance_count = transforms.size()
	for idx in range(transforms.size()):
		mm.set_instance_transform(idx, transforms[idx])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "InstancedForest"
	mmi.multimesh = mm
	var tmat := StandardMaterial3D.new()
	tmat.vertex_color_use_as_albedo = true
	tmat.roughness = 0.88
	mmi.material_override = tmat
	parent.add_child(mmi)

static func _add_suspension_bridge(parent: Node3D, p_start: Vector3, p_end: Vector3, deck_y: float, tower_h: float, width: float, mat_steel: Material, mat_road: Material) -> void:
	var mid: Vector3 = (p_start + p_end) * 0.5
	var span_vec: Vector3 = p_end - p_start
	span_vec.y = 0.0
	var length: float = span_vec.length()
	var yaw: float = atan2(span_vec.x, span_vec.z)
	var root := Node3D.new()
	root.position = Vector3(mid.x, deck_y, mid.z)
	root.rotation.y = yaw
	parent.add_child(root)

	# Bridge deck + side guardrails (flyable underneath!)
	_add_box_structure(root, Vector3.ZERO, Vector3(width, 4.5, length), mat_road, 0.0, true)
	for sx in [-width * 0.48, width * 0.48]:
		_add_box_structure(root, Vector3(sx, 3.2, 0.0), Vector3(1.2, 2.2, length), mat_steel, 0.0, false)

	var tz_pos: float = length * 0.28
	for tz in [-tz_pos, tz_pos]:
		for tx in [-width * 0.54, width * 0.54]:
			_add_box_structure(root, Vector3(tx, tower_h * 0.36, tz), Vector3(4.5, tower_h, 5.5), mat_steel, 0.0, true)
		_add_box_structure(root, Vector3(0.0, tower_h * 0.80, tz), Vector3(width * 1.15, 4.2, 4.5), mat_steel, 0.0, true)
		_add_box_structure(root, Vector3(0.0, tower_h * 0.44, tz), Vector3(width * 1.15, 3.2, 3.5), mat_steel, 0.0, false)

	# Vertical suspender cables & sagged main catenary segments
	var steps := 10
	for side in [-width * 0.52, width * 0.52]:
		for si in range(steps):
			var frac0: float = float(si) / float(steps)
			var frac1: float = float(si + 1) / float(steps)
			var z0: float = lerpf(-tz_pos, tz_pos, frac0)
			var z1: float = lerpf(-tz_pos, tz_pos, frac1)
			var sag0: float = pow((frac0 - 0.5) * 2.0, 2.0)
			var sag1: float = pow((frac1 - 0.5) * 2.0, 2.0)
			var y0: float = lerpf(12.0, tower_h * 0.82, sag0)
			var y1: float = lerpf(12.0, tower_h * 0.82, sag1)
			var seg_mid := Vector3(side, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
			var seg_len: float = Vector2(z1 - z0, y1 - y0).length()
			var pitch: float = atan2(y1 - y0, z1 - z0)
			var c_mi := MeshInstance3D.new()
			var c_bm := BoxMesh.new()
			c_bm.size = Vector3(1.1, 1.1, seg_len + 1.0)
			c_mi.mesh = c_bm
			c_mi.material_override = mat_steel
			c_mi.position = seg_mid
			c_mi.rotation.x = -pitch
			root.add_child(c_mi)
			if si > 0 and si < steps:
				_add_box_structure(root, Vector3(side, y0 * 0.5, z0), Vector3(0.7, y0, 0.7), mat_steel, 0.0, false)

static func _sample_runway_max_height(heights: PackedFloat32Array, grid: int, world_w: float, world_h: float, cx: float, cz: float, width: float, length: float, min_y: float = 4.0) -> float:
	var max_h := min_y
	var half_w := width * 0.65
	var half_l := length * 0.54
	for xi in range(-2, 3):
		var sx: float = cx + float(xi) * (half_w * 0.5)
		for zi in range(-8, 9):
			var sz: float = cz + float(zi) * (half_l / 8.0)
			var h := _sample_height(heights, grid, world_w, world_h, sx, sz)
			if h > max_h:
				max_h = h
	return max_h

static func _add_runway(parent: Node3D, pos: Vector3, width: float, length: float, rot_y: float, asphalt: Material, stripe: Material, runway_name: String = "") -> Node3D:
	var rroot := Node3D.new()
	if not runway_name.is_empty():
		rroot.name = runway_name
	rroot.position = pos
	rroot.rotation.y = rot_y
	parent.add_child(rroot)
	# Deep grounded foundation embankment so runways never float over hills or water
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.26, 0.27, 0.28)
	base_mat.roughness = 0.92
	_add_box_structure(rroot, Vector3(0.0, -32.0, 0.0), Vector3(width + 12.0, 62.0, length + 12.0), base_mat, 0.0, false)
	# Solid asphalt deck (top surface at local y = +1.25)
	_add_box_structure(rroot, Vector3.ZERO, Vector3(width, 2.5, length), asphalt, 0.0, true)
	# Centerline dashes
	var dashes := int(length / 46.0)
	for i in range(dashes):
		var dz: float = -length * 0.42 + float(i) * (length * 0.84 / float(maxi(1, dashes - 1)))
		_add_box_structure(rroot, Vector3(0.0, 1.38, dz), Vector3(2.2, 0.25, 18.0), stripe, 0.0, false)
	# Threshold piano-key markings at both ends so pilots spot the runway from miles out
	for end_sign in [-1.0, 1.0]:
		var tz: float = end_sign * (length * 0.465)
		for k in [-3, -2, -1, 1, 2, 3]:
			_add_box_structure(rroot, Vector3(float(k) * (width * 0.115), 1.38, tz), Vector3(2.2, 0.25, 14.0), stripe, 0.0, false)
	return rroot

# ==============================================================================
# MAP 1: ALPINE CANYON (257x257 HIGH-RES TERRAIN + DETAILED LANDMARKS)
# ==============================================================================
static func _build_alpine_canyon() -> Node3D:
	var root := Node3D.new()
	root.name = "CityWorld"
	var grid := 257
	var world_w := 6400.0
	var world_h := 6400.0

	var noise := FastNoiseLite.new()
	noise.seed = 90421
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 5
	noise.frequency = 0.00052

	var detail := FastNoiseLite.new()
	detail.seed = 31337
	detail.fractal_octaves = 4
	detail.frequency = 0.0024

	var heights := PackedFloat32Array()
	heights.resize(grid * grid)

	for gz in range(grid):
		var wz: float = -world_h * 0.5 + float(gz) / float(grid - 1) * world_h
		var river_x: float = sin(wz * 0.00125) * 440.0 + cos(wz * 0.00065) * 210.0
		for gx in range(grid):
			var wx: float = -world_w * 0.5 + float(gx) / float(grid - 1) * world_w
			var dist_river: float = absf(wx - river_x)
			var canyon_t: float = smoothstep(140.0, 700.0, dist_river)
			var ridge: float = (noise.get_noise_2d(wx, wz) * 0.5 + 0.5)
			var fine: float = detail.get_noise_2d(wx, wz) * 34.0
			var peak_h: float = 165.0 + pow(ridge, 1.35) * 760.0 + fine
			var south_flat: float = smoothstep(1620.0, 2320.0, wz) * (1.0 - smoothstep(250.0, 600.0, dist_river))
			var h: float = lerpf(4.0, peak_h, canyon_t)
			h = lerpf(h, 68.0, south_flat * 0.88)
			heights[gz * grid + gx] = h

	var tmat := ShaderMaterial.new()
	tmat.shader = TERRAIN_SHADER
	tmat.set_shader_parameter("low_color", Color(0.18, 0.30, 0.16))
	tmat.set_shader_parameter("mid_color", Color(0.11, 0.21, 0.12))
	tmat.set_shader_parameter("rock_color", Color(0.32, 0.31, 0.30))
	tmat.set_shader_parameter("high_color", Color(0.92, 0.95, 0.98))
	tmat.set_shader_parameter("shore_color", Color(0.42, 0.41, 0.38))
	tmat.set_shader_parameter("water_level", 14.0)
	tmat.set_shader_parameter("snow_line", 410.0)
	tmat.set_shader_parameter("snow_blend", 130.0)
	root.add_child(_build_terrain_node(heights, grid, world_w, world_h, tmat))

	_add_water_plane(root, world_w, world_h, 14.0, Color(0.04, 0.22, 0.30), Color(0.10, 0.42, 0.48))

	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.64, 0.63, 0.60)
	concrete.roughness = 0.88
	var foam := StandardMaterial3D.new()
	foam.albedo_color = Color(0.84, 0.93, 0.97)
	foam.roughness = 0.35
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.76, 0.22, 0.18)
	steel.roughness = 0.42
	steel.metallic = 0.55
	var road := StandardMaterial3D.new()
	road.albedo_color = Color(0.19, 0.20, 0.22)
	road.roughness = 0.85
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.94, 0.92, 0.82)

	var lib := _load_building_meshes()

	# Hydroelectric Dam with buttresses, spillway gates/chutes, waterfall & powerhouse + substation
	var dam_z := -1150.0
	var dam_cx: float = sin(dam_z * 0.00125) * 440.0 + cos(dam_z * 0.00065) * 210.0
	MapAssets.build_alpine_dam_and_powerhouse(root, dam_cx, dam_z, 14.0)

	# Two detailed fly-under suspension bridges (piers anchored deep into canyon floor below water)
	for bz in [420.0, -320.0]:
		var bcx: float = sin(bz * 0.00125) * 440.0 + cos(bz * 0.00065) * 210.0
		MapAssets.build_suspension_bridge(
			root,
			Vector3(bcx - 360.0, 0.0, bz),
			Vector3(bcx + 360.0, 0.0, bz),
			135.0, 96.0, 22.0,
			Color(0.76, 0.22, 0.18), -10.0,
			"AlpineBridge_%d" % int(bz)
		)

	# Geodesic radar observatory stations on flanking peaks (with deep retaining foundation plinths)
	for peak in [Vector2(-980.0, -450.0), Vector2(1050.0, 300.0)]:
		var best_x: float = peak.x
		var best_z: float = peak.y
		var best_y: float = _sample_height(heights, grid, world_w, world_h, peak.x, peak.y)
		# Sample footprint to seat observatory cleanly on top of the peak without mast/base clipping
		for ox in [-28.0, 0.0, 28.0]:
			for oz in [-22.0, 0.0, 22.0]:
				var sy: float = _sample_height(heights, grid, world_w, world_h, peak.x + ox, peak.y + oz)
				if sy > best_y:
					best_y = sy
		MapAssets.build_alpine_observatory(root, Vector3(best_x, best_y + 1.5, best_z))

	# Southern valley forward airbase (Team 1 Runway, facing North -Z)
	var af_z := 2060.0
	var af_x: float = sin(af_z * 0.00125) * 440.0 + cos(af_z * 0.00065) * 210.0
	var af_y: float = _sample_runway_max_height(heights, grid, world_w, world_h, af_x, af_z, 44.0, 620.0, 24.0)
	MapAssets.build_runway(root, Vector3(af_x, af_y + 2.0, af_z), 44.0, 620.0, 0.0, 56.0, "Team1Runway")
	for hz_off in [-70.0, 30.0]:
		var hx1: float = af_x + 56.0
		var hz1: float = af_z + hz_off
		MapAssets.build_hangar(root, Vector3(hx1, af_y + 1.2, hz1), 0.0, 28.0)

	# Northern canyon forward airbase (Team 2 Opposing Runway, facing South +Z)
	var naf_z := -2100.0
	var naf_x: float = sin(naf_z * 0.00125) * 440.0 + cos(naf_z * 0.00065) * 210.0
	var naf_y: float = _sample_runway_max_height(heights, grid, world_w, world_h, naf_x, naf_z, 44.0, 620.0, 24.0)
	MapAssets.build_runway(root, Vector3(naf_x, naf_y + 2.0, naf_z), 44.0, 620.0, PI, 56.0, "Team2Runway")
	for hz_off in [-70.0, 30.0]:
		var hx2: float = naf_x - 56.0
		var hz2: float = naf_z + hz_off
		MapAssets.build_hangar(root, Vector3(hx2, naf_y + 1.2, hz2), PI, 28.0)

	root.set_meta("team_runways", [
		{"team": 1, "name": "SOUTH VALLEY AIRBASE", "center": Vector3(af_x, af_y + 3.25, af_z), "heading": 0.0, "width": 44.0, "length": 620.0},
		{"team": 2, "name": "NORTH CANYON AIRBASE", "center": Vector3(naf_x, naf_y + 3.25, naf_z), "heading": PI, "width": 44.0, "length": 620.0},
	])

	# Static 3D Ground Targets (4 per team — verified on dry riverbank/valley terrain well above river y=14)
	var t1_fwd_z := af_z - 520.0
	var t1_fwd_river_x: float = sin(t1_fwd_z * 0.00125) * 440.0 + cos(t1_fwd_z * 0.00065) * 210.0
	var t1_fwd_x: float = t1_fwd_river_x - 245.0 # West dry riverbank well above river water
	var t2_fwd_z := naf_z + 520.0
	var t2_fwd_river_x: float = sin(t2_fwd_z * 0.00125) * 440.0 + cos(t2_fwd_z * 0.00065) * 210.0
	var t2_fwd_x: float = t2_fwd_river_x + 245.0 # East dry riverbank well above river water
	var alpine_targets: Array = []
	var alpine_specs := [
		{"id": "t1_sam_south", "kind": "sam_site", "team": 1, "x": af_x - 110.0, "z": af_z - 120.0, "rot": 0.25},
		{"id": "t1_fuel_south", "kind": "fuel_depot", "team": 1, "x": af_x + 135.0, "z": af_z + 185.0, "rot": 0.0},
		{"id": "t1_bunker_south", "kind": "command_bunker", "team": 1, "x": af_x - 135.0, "z": af_z + 150.0, "rot": -0.35},
		{"id": "t1_sam_fwd", "kind": "sam_site", "team": 1, "x": t1_fwd_x, "z": t1_fwd_z, "rot": -0.2},
		{"id": "t2_sam_north", "kind": "sam_site", "team": 2, "x": naf_x + 110.0, "z": naf_z + 120.0, "rot": PI + 0.25},
		{"id": "t2_fuel_north", "kind": "fuel_depot", "team": 2, "x": naf_x - 135.0, "z": naf_z - 185.0, "rot": PI},
		{"id": "t2_bunker_north", "kind": "command_bunker", "team": 2, "x": naf_x + 135.0, "z": naf_z - 150.0, "rot": PI - 0.35},
		{"id": "t2_sam_fwd", "kind": "sam_site", "team": 2, "x": t2_fwd_x, "z": t2_fwd_z, "rot": PI - 0.2},
	]
	for sp in alpine_specs:
		var ty: float = _sample_target_y(heights, grid, world_w, world_h, float(sp.x), float(sp.z), 18.0)
		alpine_targets.append(_add_ground_target(root, str(sp.kind), Vector3(float(sp.x), ty, float(sp.z)), float(sp.rot), int(sp.team), str(sp.id), true))
	root.set_meta("ground_targets", alpine_targets)

	TreePrototypes.populate_heightmap_forest(
		root, heights, grid, world_w, world_h, 26.0, 390.0, 1800, 7771,
		[
			{"arch": "alpine_spruce", "weight": 0.65, "min_h": 95.0, "max_h": 390.0},
			{"arch": "alpine_spruce", "weight": 0.30, "min_h": 26.0, "max_h": 110.0},
			{"arch": "coastal_redwood", "weight": 0.45, "min_h": 26.0, "max_h": 185.0},
			{"arch": "broadleaf_oak", "weight": 0.25, "min_h": 26.0, "max_h": 105.0},
		],
		[], 9.5
	)
	return root

# ==============================================================================
# MAP 2: PACIFIC ARCHIPELAGO (257x257 VOLCANIC ISLANDS + CARRIER STRIKE GROUP)
# ==============================================================================
static func _build_archipelago() -> Node3D:
	var root := Node3D.new()
	root.name = "CityWorld"
	var grid := 257
	var world_w := 7400.0
	var world_h := 7400.0

	var noise := FastNoiseLite.new()
	noise.seed = 55123
	noise.fractal_octaves = 5
	noise.frequency = 0.00078

	var islands := [
		[0.0, -250.0, 1080.0, 560.0, true],
		[1550.0, 820.0, 740.0, 220.0, false],
		[-1480.0, 680.0, 720.0, 310.0, false],
		[1280.0, -1450.0, 620.0, 290.0, false],
		[-1220.0, -1380.0, 760.0, 380.0, false],
		[-1550.0, -820.0, 640.0, 135.0, false], # NW Atoll shelf grounding Team2Runway & airbase
		[120.0, 1720.0, 520.0, 165.0, false],
	]

	# Hero Landmark coordinates defined before heightmap so summit pads are smoothly graded into volcanic peaks
	# Sited on the broad SSW volcanic shoulder (outside the d_warp < 0.34 caldera collapse cliff, overlooking the glowing lava lake!)
	var obs_x := -215.0
	var obs_z := 215.0
	var dish_specs := [
		# SW Island 3-Dish VLA Tracking Array (cohesive diagonal arc aimed across the archipelago)
		{"x": -1480.0, "z": 680.0, "rot": 0.72, "rad": 24.0, "elev": 38.0, "bunker": true},
		{"x": -1585.0, "z": 765.0, "rot": 0.72, "rad": 16.0, "elev": 42.0, "bunker": false},
		{"x": -1375.0, "z": 595.0, "rot": 0.72, "rad": 16.0, "elev": 42.0, "bunker": false},
		# NW High Peak Monumental 52m Listening Dish overlooking Team 2 Atoll Airbase
		{"x": -1220.0, "z": -1380.0, "rot": 2.35, "rad": 26.0, "elev": 34.0, "bunker": true},
		# NE Island Twin Telemetry Outpost overlooking the northern carrier group
		{"x": 1280.0, "z": -1450.0, "rot": -2.25, "rad": 21.0, "elev": 36.0, "bunker": true},
		{"x": 1185.0, "z": -1370.0, "rot": -2.25, "rad": 14.0, "elev": 44.0, "bunker": false},
		# South Atoll Coastal Relay Dish overlooking the southern carrier corridor
		{"x": 120.0, "z": 1720.0, "rot": 3.10, "rad": 18.0, "elev": 40.0, "bunker": true},
	]
	var eval_raw_h := func(wx: float, wz: float) -> float:
		var n: float = noise.get_noise_2d(wx, wz)
		var rh := -24.0
		for isl in islands:
			var dx: float = wx - float(isl[0])
			var dz: float = wz - float(isl[1])
			var d: float = sqrt(dx * dx + dz * dz) / float(isl[2])
			if d < 1.35:
				var falloff: float = pow(maxf(0.0, 1.0 - d * 0.78), 1.75)
				var ih: float = -18.0 + falloff * (float(isl[3]) + n * 120.0)
				if bool(isl[4]):
					var ang: float = atan2(dz, dx)
					var rim_jagged: float = 26.0 * sin(ang * 4.0 + 0.7) + 16.0 * cos(ang * 7.0 - 1.2) + 10.0 * sin(ang * 13.0 + 2.4)
					# Raised craggy volcanic caldera rim peaking around d = 0.34
					var rim_band: float = exp(-pow((d - 0.34) / 0.08, 2.0))
					ih += rim_band * (44.0 + rim_jagged)
					# Radial erosion gullies & volcanic chutes carved into the upper flank & inner walls
					if d > 0.12 and d < 0.52:
						var gully_mask: float = sin(clampf((d - 0.12) / 0.40, 0.0, 1.0) * PI)
						var gully_v: float = absf(sin(ang * 9.0 + n * 4.5))
						ih -= pow(1.0 - gully_v, 2.4) * 26.0 * gully_mask
					# Deep steep-walled volcanic collapse caldera with warped non-circular bays & flat sunken floor at y=195m!
					var d_warp: float = d * (1.0 + 0.22 * sin(ang * 3.0 + 0.6) + 0.13 * cos(ang * 5.0 - 1.3) + 0.06 * sin(ang * 8.0 + 2.1) + n * 0.24)
					if d_warp < 0.34:
						var cauldron_t: float = smoothstep(0.34, 0.15, d_warp)
						var wall_crag: float = (sin(ang * 11.0 + d * 28.0) * 12.0 + cos(ang * 17.0 - d * 19.0) * 7.0) * sin(cauldron_t * PI)
						ih = lerpf(ih, 195.0, cauldron_t) + wall_crag
				rh = maxf(rh, ih)
		return rh
	var summit_pads: Array = [
		{"x": obs_x, "z": obs_z, "h": eval_raw_h.call(obs_x, obs_z) - 8.0, "inner": 84.0, "outer": 172.0},
	]
	for ds in dish_specs:
		if bool(ds.bunker):
			var px: float = float(ds.x)
			var pz: float = float(ds.z)
			summit_pads.append({"x": px, "z": pz, "h": eval_raw_h.call(px, pz) - 2.5, "inner": 30.0, "outer": 64.0})

	# Pre-locate the East Volcanic Coastal Cliff Waterfall Cove directly on the central island's shoreline
	# so the heightmap carves a real recessed horseshoe lagoon + sheer 86m coastal headland bluff!
	var wf_dir := Vector2(0.95, -0.32).normalized()
	var wf_shore_xz := Vector2(0.0, -250.0) + wf_dir * 1160.0
	for step_d in range(860, 1520, 10):
		var cand := Vector2(0.0, -250.0) + wf_dir * float(step_d)
		if float(eval_raw_h.call(cand.x, cand.y)) <= 1.5:
			wf_shore_xz = cand
			break
	var wf_cove_xz := wf_shore_xz - wf_dir * 42.0
	var wf_bluff_xz := wf_shore_xz - wf_dir * 145.0
	var wf_right := Vector2(-wf_dir.y, wf_dir.x)

	var heights := PackedFloat32Array()
	heights.resize(grid * grid)
	for gz in range(grid):
		var wz: float = -world_h * 0.5 + float(gz) / float(grid - 1) * world_h
		for gx in range(grid):
			var wx: float = -world_w * 0.5 + float(gx) / float(grid - 1) * world_w
			var h: float = eval_raw_h.call(wx, wz)
			# Smoothly flatten SE Island Airbase plateau (including hangar/tower/tank apron at x=1615..1670)
			var se_dx := maxf(0.0, absf(wx - 1585.0) - 125.0)
			var se_dz := maxf(0.0, absf(wz - 820.0) - 340.0)
			var se_dist := sqrt(se_dx * se_dx + se_dz * se_dz)
			if se_dist < 110.0:
				var flat_t := 1.0 - smoothstep(0.0, 110.0, se_dist)
				h = lerpf(h, 46.0, flat_t * 0.99)
			# Smoothly flatten NW Atoll Airbase plateau (including hangar/tower/tank apron at x=-1670..-1520)
			var nw_dx := maxf(0.0, absf(wx - (-1585.0)) - 125.0)
			var nw_dz := maxf(0.0, absf(wz - (-820.0)) - 340.0)
			var nw_dist := sqrt(nw_dx * nw_dx + nw_dz * nw_dz)
			if nw_dist < 110.0:
				var flat_nw := 1.0 - smoothstep(0.0, 110.0, nw_dist)
				h = lerpf(h, 30.0, flat_nw * 0.99)
			# Smoothly grade summit pads for the Caldera Rim Observatory and primary Satellite Dish outposts
			for sp in summit_pads:
				var sdx: float = wx - float(sp.x)
				var sdz: float = wz - float(sp.z)
				var sd: float = sqrt(sdx * sdx + sdz * sdz)
				if sd < float(sp.outer):
					var st_t: float = 1.0 - smoothstep(float(sp.inner), float(sp.outer), sd)
					h = lerpf(h, float(sp.h), st_t * 0.96)
			# Carve deeply recessed emerald horseshoe lagoon cove, sheer coastal cliff scarp & highland river gorge!
			var wf_rel := Vector2(wx, wz) - wf_cove_xz
			var wf_along := wf_rel.dot(wf_dir) # + seaward, - inland
			var wf_lat := absf(wf_rel.dot(wf_right))
			# 1) Deep recessed horseshoe bay cutting ~65m inland into the sandy coastline
			var cove_ell := sqrt(pow(maxf(0.0, wf_along + 32.0) / 96.0, 2.0) + pow(wf_lat / 84.0, 2.0))
			if wf_along > -52.0 and cove_ell < 1.38:
				var cove_t := (1.0 - smoothstep(0.50, 1.38, cove_ell)) * smoothstep(-52.0, -8.0, wf_along)
				h = lerpf(h, -7.0, cove_t * 0.98)
			# 2) Flanking rocky headland shoulders & steep cliff scarp rising behind the basalt amphitheater wall
			if wf_along <= -44.0 and wf_along > -245.0 and wf_lat < 195.0:
				var scarp_rise := smoothstep(-44.0, -88.0, wf_along) * (1.0 - smoothstep(95.0, 195.0, wf_lat)) * (1.0 - smoothstep(-175.0, -245.0, wf_along))
				var bluff_target := lerpf(78.0, 118.0, smoothstep(-68.0, -185.0, wf_along))
				h = lerpf(h, maxf(h, bluff_target), scarp_rise * 0.92)
			# 3) Highland mountain river gorge/notch feeding straight down from the volcanic slope to the upper waterfall lip!
			if wf_along < -46.0 and wf_along > -220.0 and wf_lat < 46.0:
				var gorge_t := (1.0 - smoothstep(10.0, 44.0, wf_lat)) * smoothstep(-42.0, -64.0, wf_along) * (1.0 - smoothstep(-185.0, -220.0, wf_along))
				var river_bed_h := lerpf(74.0, 112.0, clampf((-wf_along - 50.0) / 145.0, 0.0, 1.0))
				h = lerpf(h, minf(h, river_bed_h), gorge_t * 0.92)
			# Prevent shallow sandbar z-fighting coplanar with WaterPlane at y = 0.0
			if absf(h) < 1.35:
				h = -2.2 if h < 0.15 else 1.85
			heights[gz * grid + gx] = h

	var tmat := ShaderMaterial.new()
	tmat.shader = TERRAIN_SHADER
	tmat.set_shader_parameter("low_color", Color(0.16, 0.34, 0.14))
	tmat.set_shader_parameter("mid_color", Color(0.10, 0.25, 0.11))
	tmat.set_shader_parameter("rock_color", Color(0.24, 0.23, 0.25))
	tmat.set_shader_parameter("high_color", Color(0.32, 0.29, 0.28))
	tmat.set_shader_parameter("shore_color", Color(0.76, 0.70, 0.54))
	tmat.set_shader_parameter("water_level", 0.0)
	tmat.set_shader_parameter("snow_line", 480.0)
	tmat.set_shader_parameter("shore_height", 16.0)
	tmat.set_shader_parameter("volcano_center", Vector2(0.0, -250.0))
	tmat.set_shader_parameter("volcano_radius", 435.0)
	root.add_child(_build_terrain_node(heights, grid, world_w, world_h, tmat))

	_add_water_plane(root, world_w * 1.4, world_h * 1.4, 0.0, Color(0.02, 0.14, 0.28), Color(0.06, 0.38, 0.48))

	# Two Detailed Aircraft Carriers (flared hull, angled deck, catapults, bridge island + real F/A-18Fs)
	var carrier_cfgs := [
		{"pos": Vector3(-420.0, 0.0, 1080.0), "rot": 0.35, "num": 76},
		{"pos": Vector3(640.0, 0.0, -980.0), "rot": -0.65, "num": 68},
	]
	for c_cfg in carrier_cfgs:
		var cp: Vector3 = _find_open_water_pos(heights, grid, world_w, world_h, float(c_cfg.pos.x), float(c_cfg.pos.z), 0.0, 95.0, 3.5)
		MapAssets.build_aircraft_carrier(root, cp, float(c_cfg.rot), int(c_cfg.num))

	# Two Offshore Oil Rigs verified in deep open water (never beached on island hillsides!)
	for r_start in [Vector2(-1080.0, -140.0), Vector2(1180.0, -340.0)]:
		var rpos: Vector3 = _find_open_water_pos(heights, grid, world_w, world_h, r_start.x, r_start.y, 0.0, 80.0, 4.0)
		MapAssets.build_offshore_oil_rig(root, rpos)

	# Detailed fly-under suspension bridge (piers anchored deep into seabed/shores)
	MapAssets.build_suspension_bridge(
		root,
		Vector3(680.0, 0.0, 260.0),
		Vector3(1220.0, 0.0, 560.0),
		74.0, 88.0, 22.0,
		Color(0.56, 0.60, 0.65), -26.0,
		"ArchipelagoBridge"
	)

	# Hero Landmark #1: Large Pacific Twin-Dome Volcanic Observatory firmly grounded on the graded SSW summit plateau
	var obs_y: float = _sample_target_y(heights, grid, world_w, world_h, obs_x, obs_z, 18.0)
	MapAssets.build_archipelago_observatory(root, Vector3(obs_x, obs_y + 0.5, obs_z), 0.35)

	# Hero Landmark #2: Intentionally placed Deep-Space Satellite Dish Arrays crowning outer volcanic islands
	# Tight keepout (86m) strictly clearing the observatory terrace & rock skirt so highland foliage frames the shoulder!
	var arch_keepouts: Array = [Vector3(obs_x, obs_z, 86.0)]
	for ds in dish_specs:
		var dx_pos: float = float(ds.x)
		var dz_pos: float = float(ds.z)
		var dy: float = _sample_target_y(heights, grid, world_w, world_h, dx_pos, dz_pos, 12.0)
		MapAssets.build_large_satellite_dish(root, Vector3(dx_pos, dy + 0.5, dz_pos), float(ds.rot), float(ds.rad), float(ds.elev), bool(ds.bunker))
		arch_keepouts.append(Vector3(dx_pos, dz_pos, 56.0 if bool(ds.bunker) else 44.0))

	# Flavor Asset #1: Active Caldera Magma Vent & Volcanic Steam/Ash Plume inside Central Crater
	var crater_y: float = _sample_target_y(heights, grid, world_w, world_h, 0.0, -250.0, 24.0)
	MapAssets.build_caldera_magma_vent(root, Vector3(0.0, crater_y - 2.0, -250.0), 152.0)
	arch_keepouts.append(Vector3(0.0, -250.0, 390.0))

	# Flavor Asset #2: Fly-Through Volcanic Basalt Sea Arch ("Needle Arch") in wide-open SW coastal strait (well clear of carriers)
	var arch_pos: Vector3 = _find_open_water_pos(heights, grid, world_w, world_h, -1040.0, 1280.0, 0.0, 125.0, 3.0)
	MapAssets.build_basalt_sea_arch(root, arch_pos, 0.42, 116.0, 82.0)

	# Flavor Asset #3: Cascading Tropical Cliffside Waterfall & Emerald Horseshoe Cove (carved right into the East island cliff!)
	var wf_bot_xz := wf_cove_xz - wf_dir * 4.0
	var wf_top_xz := wf_cove_xz - wf_dir * 74.0
	var wf_top_y: float = 78.0
	MapAssets.build_tropical_waterfall(
		root,
		Vector3(wf_top_xz.x, wf_top_y, wf_top_xz.y),
		Vector3(wf_bot_xz.x, 0.0, wf_bot_xz.y),
		40.0
	)
	# Tight keepouts strictly inside the gorge/cove water so natural jungle frames the cliff rim cleanly (no bald halo!)
	arch_keepouts.append(Vector3(wf_top_xz.x, wf_top_xz.y, 44.0))
	arch_keepouts.append(Vector3(wf_bot_xz.x, wf_bot_xz.y, 52.0))

	# Flavor Asset #4: Half-Submerged WWII Battleship Wreck on a coral lagoon reef off South Atoll
	var wreck_pos: Vector3 = _find_open_water_pos(heights, grid, world_w, world_h, 580.0, 1280.0, 0.0, 105.0, 2.5)
	MapAssets.build_battleship_wreck(root, wreck_pos, -0.65)

	# Flavor Asset #5: Headland Striped Lighthouse Compound on South Atoll rocky western coastal promontory (jutting right into the ocean surf!)
	var lh_dir := Vector2(-0.88, -0.47).normalized()
	var lh_xz := Vector2(120.0, 1720.0) + lh_dir * 460.0
	for step_d in range(260, 760, 10):
		var cand := Vector2(120.0, 1720.0) + lh_dir * float(step_d)
		var ch: float = _sample_target_y(heights, grid, world_w, world_h, cand.x, cand.y, 4.0)
		if ch <= -1.8:
			lh_xz = cand + lh_dir * 8.0
			break
	MapAssets.build_coastal_lighthouse(root, Vector3(lh_xz.x, 0.0, lh_xz.y), atan2(lh_dir.x, lh_dir.y))
	arch_keepouts.append(Vector3(lh_xz.x, lh_xz.y, 58.0))

	# Flavor Asset #6: Sheltered Bay Harbor Pier, Cranes & Overwater Logistics Docks (SE Island SW sheltered cove into open water!)
	var hb_dir := Vector2(-0.84, 0.54).normalized()
	var hb_xz := Vector2(1550.0, 820.0) + hb_dir * 720.0
	for step_d in range(380, 1180, 12):
		var cand := Vector2(1550.0, 820.0) + hb_dir * float(step_d)
		var ch: float = _sample_target_y(heights, grid, world_w, world_h, cand.x, cand.y, 4.0)
		var ch_out: float = _sample_target_y(heights, grid, world_w, world_h, cand.x + hb_dir.x * 95.0, cand.y + hb_dir.y * 95.0, 4.0)
		if ch <= -1.2 and ch_out <= -2.5:
			hb_xz = cand - hb_dir * 10.0
			break
	var hb_rot := atan2(hb_dir.x, hb_dir.y)
	MapAssets.build_harbor_pier_complex(root, Vector3(hb_xz.x, 0.0, hb_xz.y), hb_rot)
	arch_keepouts.append(Vector3(hb_xz.x, hb_xz.y, 110.0))

	# SE Island Airbase (Team 1 Runway, facing North -Z)
	var se_y: float = _sample_runway_max_height(heights, grid, world_w, world_h, 1550.0, 820.0, 44.0, 620.0, 45.5)
	MapAssets.build_runway(root, Vector3(1550.0, se_y + 2.0, 820.0), 44.0, 620.0, 0.0, 54.0, "Team1Runway")
	for hz in [760.0, 860.0]:
		MapAssets.build_hangar(root, Vector3(1618.0, se_y + 1.5, hz), 0.0, 24.0)
	MapAssets.build_control_tower(root, Vector3(1618.0, se_y + 1.5, 675.0), 0.0, 44.0, 24.0)
	for tx in [1618.0, 1656.0]:
		MapAssets.build_storage_tank(root, Vector3(tx, se_y + 1.5, 955.0), 20.0)

	# NW Atoll Airbase (Team 2 Opposing Runway, facing South +Z, grounded on flattened NW atoll!)
	var nw_y: float = _sample_runway_max_height(heights, grid, world_w, world_h, -1550.0, -820.0, 44.0, 620.0, 29.5)
	MapAssets.build_runway(root, Vector3(-1550.0, nw_y + 2.0, -820.0), 44.0, 620.0, PI, 54.0, "Team2Runway")
	for hz in [-760.0, -860.0]:
		MapAssets.build_hangar(root, Vector3(-1618.0, nw_y + 1.5, hz), PI, 26.0)
	MapAssets.build_control_tower(root, Vector3(-1618.0, nw_y + 1.5, -675.0), PI, 44.0, 26.0)
	for tx in [-1618.0, -1656.0]:
		MapAssets.build_storage_tank(root, Vector3(tx, nw_y + 1.5, -955.0), 22.0)

	root.set_meta("team_runways", [
		{"team": 1, "name": "SE ISLAND AIRBASE", "center": Vector3(1550.0, se_y + 3.25, 820.0), "heading": 0.0, "width": 44.0, "length": 620.0},
		{"team": 2, "name": "NW ATOLL AIRBASE", "center": Vector3(-1550.0, nw_y + 3.25, -820.0), "heading": PI, "width": 44.0, "length": 620.0},
	])

	# Static 3D Ground & Naval Targets (5 per team — 3 land + 2 open-water naval frigates)
	var arch_targets: Array = []
	var arch_land := [
		{"id": "t1_sam_se", "kind": "sam_site", "team": 1, "x": 1440.0, "z": 680.0, "rot": -0.35},
		{"id": "t1_fuel_se", "kind": "fuel_depot", "team": 1, "x": 1455.0, "z": 980.0, "rot": 0.0},
		{"id": "t1_bunker_se", "kind": "command_bunker", "team": 1, "x": 1340.0, "z": 860.0, "rot": -0.5},
		{"id": "t2_sam_nw", "kind": "sam_site", "team": 2, "x": -1440.0, "z": -680.0, "rot": PI - 0.35},
		{"id": "t2_fuel_nw", "kind": "fuel_depot", "team": 2, "x": -1455.0, "z": -980.0, "rot": PI},
		{"id": "t2_bunker_nw", "kind": "command_bunker", "team": 2, "x": -1340.0, "z": -860.0, "rot": PI - 0.5},
	]
	for sp in arch_land:
		var ty: float = _sample_target_y(heights, grid, world_w, world_h, float(sp.x), float(sp.z), 8.0)
		arch_targets.append(_add_ground_target(root, str(sp.kind), Vector3(float(sp.x), ty, float(sp.z)), float(sp.rot), int(sp.team), str(sp.id), true))
	var arch_naval := [
		{"id": "t1_frigate_1", "team": 1, "x": 1820.0, "z": 420.0, "rot": 0.45},
		{"id": "t1_frigate_2", "team": 1, "x": 920.0, "z": 1480.0, "rot": 0.65},
		{"id": "t2_frigate_1", "team": 2, "x": -1820.0, "z": -420.0, "rot": PI + 0.45},
		{"id": "t2_frigate_2", "team": 2, "x": -920.0, "z": -1480.0, "rot": PI + 0.65},
	]
	for ns in arch_naval:
		var wpos: Vector3 = _find_open_water_pos(heights, grid, world_w, world_h, float(ns.x), float(ns.z), 0.0)
		arch_targets.append(_add_ground_target(root, "naval_frigate", wpos, float(ns.rot), int(ns.team), str(ns.id), false))
	root.set_meta("ground_targets", arch_targets)

	TreePrototypes.populate_heightmap_forest(
		root, heights, grid, world_w, world_h, 6.0, 270.0, 1750, 8821,
		[
			{"arch": "tropical_palm", "weight": 0.78, "min_h": 6.0, "max_h": 110.0},
			{"arch": "tropical_palm", "weight": 0.25, "min_h": 110.0, "max_h": 220.0},
			{"arch": "broadleaf_oak", "weight": 0.22, "min_h": 18.0, "max_h": 110.0},
			{"arch": "broadleaf_oak", "weight": 0.75, "min_h": 110.0, "max_h": 270.0},
		],
		arch_keepouts
	)
	return root

# ==============================================================================
# MAP 3: GREATER SEATTLE (257x257 REAL DEM + MULTI-TIER SKYLINES + LANDMARKS)
# ==============================================================================
static func _build_seattle() -> Node3D:
	var root := Node3D.new()
	root.name = "CityWorld"
	var data_path := "res://maps/seattle/seattle_data.json"
	var world_w := 9000.0
	var world_h := 12000.0
	var grid := 257
	var heights := PackedFloat32Array()
	var buildings: Array = []
	var lowrise: Array = []

	if FileAccess.file_exists(data_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(data_path))
		if parsed is Dictionary:
			world_w = float(parsed.get("arena_w", 9000.0))
			world_h = float(parsed.get("arena_h", 12000.0))
			grid = int(parsed.get("grid", 257))
			var h_rows: Array = parsed.get("heights", [])
			if h_rows.size() == grid:
				heights.resize(grid * grid)
				for gz in range(grid):
					var row: Array = h_rows[gz]
					for gx in range(grid):
						heights[gz * grid + gx] = float(row[gx])
			buildings = parsed.get("buildings", [])
			lowrise = parsed.get("lowrise", [])

	if heights.size() != grid * grid:
		heights.resize(grid * grid)
		for i in range(grid * grid):
			heights[i] = 28.0
	else:
		# Depress flat freshwater lake basins (Lake Washington & Lake Union sit at ~7.4m in the real DEM,
		# above Puget Sound Y=0.0) so the shared reflective WaterPlane fills both lakes cleanly.
		var lake_mask := PackedByteArray()
		lake_mask.resize(grid * grid)
		for gz in range(1, grid - 1):
			var wz: float = (float(gz) / float(grid - 1) - 0.5) * world_h
			if wz < -4300.0 or wz > 3200.0:
				continue
			for gx in range(1, grid - 1):
				var wx: float = (float(gx) / float(grid - 1) - 0.5) * world_w
				if wx < -2650.0 or wx > 1800.0:
					continue
				var idx: int = gz * grid + gx
				var v: float = heights[idx]
				if v >= 6.9 and v <= 7.95:
					var flat_nbrs := 0
					if absf(heights[idx - 1] - v) < 0.75: flat_nbrs += 1
					if absf(heights[idx + 1] - v) < 0.75: flat_nbrs += 1
					if absf(heights[idx - grid] - v) < 0.75: flat_nbrs += 1
					if absf(heights[idx + grid] - v) < 0.75: flat_nbrs += 1
					if flat_nbrs >= 3:
						lake_mask[idx] = 1
		for idx in range(grid * grid):
			if lake_mask[idx] == 1:
				heights[idx] = -2.5

	var tmat := ShaderMaterial.new()
	tmat.shader = TERRAIN_SHADER
	tmat.set_shader_parameter("low_color", Color(0.17, 0.27, 0.18))
	tmat.set_shader_parameter("mid_color", Color(0.11, 0.21, 0.13))
	tmat.set_shader_parameter("rock_color", Color(0.32, 0.33, 0.34))
	tmat.set_shader_parameter("high_color", Color(0.24, 0.32, 0.24))
	tmat.set_shader_parameter("shore_color", Color(0.38, 0.37, 0.34))
	tmat.set_shader_parameter("water_level", 0.0)
	tmat.set_shader_parameter("snow_line", 620.0)
	tmat.set_shader_parameter("shore_height", 10.0)
	tmat.set_shader_parameter("urban_grid_strength", 0.65)
	root.add_child(_build_terrain_node(heights, grid, world_w, world_h, tmat))

	_add_water_plane(root, world_w * 1.35, world_h * 1.35, 0.0, Color(0.03, 0.12, 0.21), Color(0.07, 0.24, 0.33))

	var tower_mat := ShaderMaterial.new()
	tower_mat.shader = TOWER_SHADER
	var style_palette := [
		Color(0.20, 0.33, 0.44), # Pacific Blue Glass
		Color(0.46, 0.50, 0.54), # Silver Steel Curtain
		Color(0.44, 0.37, 0.31), # Warm Bronze / Granite
		Color(0.16, 0.19, 0.23), # Dark Obsidian Tower
	]

	var tower_root := Node3D.new()
	tower_root.name = "SeattleSkylines"
	root.add_child(tower_root)
	var valid_tower_bases: Dictionary = {} # original idx -> Vector3
	var valid_lowrise_bases: Dictionary = {} # original idx -> Vector3
	var skirt_xforms: Array[Transform3D] = []
	var hvac_xforms: Array[Transform3D] = []
	var sea_y := 0.0

	if not buildings.is_empty():
		var tower_xforms: Array[Transform3D] = []
		var tower_cols: Array[Color] = []
		var setback_xforms: Array[Transform3D] = []
		var setback_cols: Array[Color] = []
		var spire_xforms: Array[Transform3D] = []

		var col_body := StaticBody3D.new()
		col_body.name = "BuildingColliders"
		col_body.collision_layer = 1
		tower_root.add_child(col_body)

		for idx in range(buildings.size()):
			var b: Array = buildings[idx]
			var bx: float = float(b[0])
			var bz: float = float(b[1])
			var bw: float = float(b[2])
			var bh: float = float(b[3])
			var bd: float = float(b[4])
			var st_idx: int = clampi(int(b[5]) if b.size() > 5 else 0, 0, 3)
			var has_setback: bool = (int(b[6]) == 1) if b.size() > 6 else (bh > 110.0)
			var has_spire: bool = (int(b[7]) == 1) if b.size() > 7 else false
			var raw_y: float = _sample_height(heights, grid, world_w, world_h, bx, bz)
			# Reject any building whose site or footprint edge sits in Lake Washington / Puget Sound!
			if raw_y <= sea_y + 1.5:
				continue
			var min_c: float = raw_y
			for ox in [-bw * 0.45, bw * 0.45]:
				for oz in [-bd * 0.45, bd * 0.45]:
					min_c = minf(min_c, _sample_height(heights, grid, world_w, world_h, bx + ox, bz + oz))
			if min_c <= sea_y + 0.35:
				continue
			var ground_y: float = raw_y
			valid_tower_bases[idx] = Vector3(bx, ground_y, bz)
			var center_pos := Vector3(bx, ground_y + bh * 0.5, bz)
			tower_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(bw, bh, bd)), center_pos))
			tower_cols.append(style_palette[st_idx])
			# Dark concrete hillside foundation skirt so zero towers cantilever off slopes
			skirt_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(bw + 0.6, 22.0, bd + 0.6)), Vector3(bx, ground_y - 10.8, bz)))
			# Rooftop mechanical HVAC penthouse unit
			var top_y := ground_y + bh
			if has_setback:
				var sb_h: float = bh * 0.18
				var sb_pos := Vector3(bx, ground_y + bh + sb_h * 0.5, bz)
				setback_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(bw * 0.66, sb_h, bd * 0.66)), sb_pos))
				setback_cols.append(style_palette[st_idx] * 1.1)
				top_y += sb_h
				if has_spire:
					spire_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(2.4, 38.0, 2.4)), Vector3(bx, top_y + 19.0, bz)))
			hvac_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(bw * 0.34, 4.2, bd * 0.34)), Vector3(bx + bw * 0.12, top_y + 2.1, bz - bd * 0.10)))

			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(bw, bh, bd)
			cs.shape = shape
			cs.position = center_pos
			col_body.add_child(cs)

		var bm := BoxMesh.new()
		bm.size = Vector3.ONE
		if not tower_xforms.is_empty():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = bm
			mm.instance_count = tower_xforms.size()
			for ti in range(tower_xforms.size()):
				mm.set_instance_transform(ti, tower_xforms[ti])
				mm.set_instance_color(ti, tower_cols[ti])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "OSMTowers"
			mmi.multimesh = mm
			mmi.material_override = tower_mat
			tower_root.add_child(mmi)

		if not setback_xforms.is_empty():
			var smm := MultiMesh.new()
			smm.transform_format = MultiMesh.TRANSFORM_3D
			smm.use_colors = true
			smm.mesh = bm
			smm.instance_count = setback_xforms.size()
			for i in range(setback_xforms.size()):
				smm.set_instance_transform(i, setback_xforms[i])
				smm.set_instance_color(i, setback_cols[i])
			var smmi := MultiMeshInstance3D.new()
			smmi.name = "TowerSetbacks"
			smmi.multimesh = smm
			smmi.material_override = tower_mat
			tower_root.add_child(smmi)

		if not spire_xforms.is_empty():
			var spmm := MultiMesh.new()
			spmm.transform_format = MultiMesh.TRANSFORM_3D
			var spm := CylinderMesh.new()
			spm.top_radius = 0.2
			spm.bottom_radius = 1.0
			spm.height = 1.0
			spmm.mesh = spm
			spmm.instance_count = spire_xforms.size()
			for i in range(spire_xforms.size()):
				spmm.set_instance_transform(i, spire_xforms[i])
			var spmmi := MultiMeshInstance3D.new()
			spmmi.name = "TowerSpires"
			spmmi.multimesh = spmm
			var spmat := StandardMaterial3D.new()
			spmat.albedo_color = Color(0.84, 0.86, 0.90)
			spmat.metallic = 0.7
			spmmi.material_override = spmat
			tower_root.add_child(spmmi)

	# Low-rise urban/suburban neighborhood blocks (rejecting water sites + adding hillside skirts!)
	if not lowrise.is_empty():
		var low_xforms: Array[Transform3D] = []
		var low_cols: Array[Color] = []
		var low_pal := [Color(0.36, 0.35, 0.33), Color(0.42, 0.38, 0.34), Color(0.31, 0.34, 0.37), Color(0.40, 0.34, 0.30)]
		for idx in range(lowrise.size()):
			var lb: Array = lowrise[idx]
			var lx: float = float(lb[0])
			var lz: float = float(lb[1])
			var lw: float = float(lb[2])
			var lh: float = float(lb[3])
			var ld: float = float(lb[4])
			var raw_gy: float = _sample_height(heights, grid, world_w, world_h, lx, lz)
			if raw_gy <= sea_y + 1.5:
				continue
			var min_lc: float = raw_gy
			for ox in [-lw * 0.45, lw * 0.45]:
				for oz in [-ld * 0.45, ld * 0.45]:
					min_lc = minf(min_lc, _sample_height(heights, grid, world_w, world_h, lx + ox, lz + oz))
			if min_lc <= sea_y + 0.35:
				continue
			valid_lowrise_bases[idx] = Vector3(lx, raw_gy, lz)
			low_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(lw, lh, ld)), Vector3(lx, raw_gy + lh * 0.5, lz)))
			low_cols.append(low_pal[clampi(int(lb[5]), 0, 3)])
			skirt_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(lw + 0.6, 18.0, ld + 0.6)), Vector3(lx, raw_gy - 8.8, lz)))
		if not low_xforms.is_empty():
			var lmm := MultiMesh.new()
			lmm.transform_format = MultiMesh.TRANSFORM_3D
			lmm.use_colors = true
			var lbm := BoxMesh.new()
			lbm.size = Vector3.ONE
			lmm.mesh = lbm
			lmm.instance_count = low_xforms.size()
			for li in range(low_xforms.size()):
				lmm.set_instance_transform(li, low_xforms[li])
				lmm.set_instance_color(li, low_cols[li])
			var lmmi := MultiMeshInstance3D.new()
			lmmi.name = "NeighborhoodBlocks"
			lmmi.multimesh = lmm
			lmmi.material_override = tower_mat
			tower_root.add_child(lmmi)

	# Batched dark concrete foundation skirts beneath ALL hillside Seattle buildings
	if not skirt_xforms.is_empty():
		var sk_mm := MultiMesh.new()
		sk_mm.transform_format = MultiMesh.TRANSFORM_3D
		var sk_bm := BoxMesh.new()
		sk_bm.size = Vector3.ONE
		sk_mm.mesh = sk_bm
		sk_mm.instance_count = skirt_xforms.size()
		for si in range(skirt_xforms.size()):
			sk_mm.set_instance_transform(si, skirt_xforms[si])
		var sk_mmi := MultiMeshInstance3D.new()
		sk_mmi.name = "HillsideFoundationSkirts"
		sk_mmi.multimesh = sk_mm
		var sk_mat := StandardMaterial3D.new()
		sk_mat.albedo_color = Color(0.24, 0.25, 0.26)
		sk_mat.roughness = 0.92
		sk_mmi.material_override = sk_mat
		tower_root.add_child(sk_mmi)

	# Batched rooftop HVAC units on downtown towers
	if not hvac_xforms.is_empty():
		var hv_mm := MultiMesh.new()
		hv_mm.transform_format = MultiMesh.TRANSFORM_3D
		var hv_bm := BoxMesh.new()
		hv_bm.size = Vector3.ONE
		hv_mm.mesh = hv_bm
		hv_mm.instance_count = hvac_xforms.size()
		for hi in range(hvac_xforms.size()):
			hv_mm.set_instance_transform(hi, hvac_xforms[hi])
		var hv_mmi := MultiMeshInstance3D.new()
		hv_mmi.name = "TowerRooftopHVAC"
		hv_mmi.multimesh = hv_mm
		var hv_mat := StandardMaterial3D.new()
		hv_mat.albedo_color = Color(0.44, 0.46, 0.48)
		hv_mat.roughness = 0.78
		hv_mat.metallic = 0.25
		hv_mmi.material_override = hv_mat
		tower_root.add_child(hv_mmi)

	# Replace placeholder Seattle boxes with render-only batched building-library models (skipping rejected water sites!)
	var lib := _load_building_meshes()
	if not lib.is_empty() and ResourceLoader.exists(SEATTLE_FIT_PATH):
		var fit_json = JSON.parse_string(FileAccess.get_file_as_string(SEATTLE_FIT_PATH))
		if fit_json is Dictionary:
			var b_fits: Array = fit_json.get("buildings", [])
			var l_fits: Array = fit_json.get("lowrise", [])
			if not b_fits.is_empty() and not l_fits.is_empty():
				var batches: Dictionary = {}
				var all_assets_present := true
				for pair in [[b_fits, valid_tower_bases], [l_fits, valid_lowrise_bases]]:
					var rows: Array = pair[0]
					var bases_map: Dictionary = pair[1]
					for row in rows:
						var r_idx: int = int(row.row)
						if not bases_map.has(r_idx):
							continue # Rejected water building
						var origin: Vector3 = bases_map[r_idx]
						for field in ["near", "crown", "spire"]:
							if not row.has(field):
								continue
							var item: Dictionary = row[field]
							var asset := str(item.asset)
							if not lib.has(asset):
								all_assets_present = false
								break
							if not batches.has(asset):
								batches[asset] = []
							batches[asset].append(Transform3D(Basis.from_scale(_as_vec3(item.scale)), origin + _as_vec3(item.offset)))
						if not all_assets_present:
							break
					if not all_assets_present:
						break
				if all_assets_present and not batches.is_empty():
					for asset_name in batches:
						var xforms: Array = batches[asset_name]
						var multi := MultiMesh.new()
						multi.transform_format = MultiMesh.TRANSFORM_3D
						multi.mesh = lib[asset_name]
						multi.instance_count = xforms.size()
						for bi in range(xforms.size()):
							multi.set_instance_transform(bi, xforms[bi])
						var batch := MultiMeshInstance3D.new()
						batch.name = "Lib_" + str(asset_name)
						batch.multimesh = multi
						tower_root.add_child(batch)
					for old_name in ["OSMTowers", "TowerSetbacks", "TowerSpires", "NeighborhoodBlocks"]:
						var old_node := tower_root.get_node_or_null(old_name)
						if old_node:
							old_node.hide()

	# Iconic Seattle Hero Skyscrapers (Columbia Center, Smith Tower, Rainier Square)
	var sample_cb := func(h_arr: PackedFloat32Array, g: int, ww: float, wh: float, x: float, z: float) -> float:
		return _sample_height(h_arr, g, ww, wh, x, z)
	MapAssets.build_seattle_hero_skyscrapers(root, heights, grid, world_w, world_h, sample_cb)

	# --- ICONIC GREATER SEATTLE LANDMARKS ---
	var white_arch := StandardMaterial3D.new()
	white_arch.albedo_color = Color(0.93, 0.94, 0.96)
	white_arch.roughness = 0.35
	var turf_mat := StandardMaterial3D.new()
	turf_mat.albedo_color = Color(0.14, 0.48, 0.18)
	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.55, 0.56, 0.58)
	var crane_mat := StandardMaterial3D.new()
	crane_mat.albedo_color = Color(0.86, 0.30, 0.14)
	var bridge_steel := StandardMaterial3D.new()
	bridge_steel.albedo_color = Color(0.68, 0.70, 0.72)
	bridge_steel.roughness = 0.6
	var bridge_road := StandardMaterial3D.new()
	bridge_road.albedo_color = Color(0.20, 0.21, 0.23)
	bridge_road.roughness = 0.85
	var stripe_w := StandardMaterial3D.new()
	stripe_w.albedo_color = Color(0.92, 0.92, 0.88)

	# 1. Space Needle (47.6205, -122.3493 -> x=-2628, z=-415) with bespoke model & preserved collider
	var sn_x := -2628.0
	var sn_z := -415.0
	var sn_y: float = maxf(5.0, _sample_height(heights, grid, world_w, world_h, sn_x, sn_z))
	var sn_root := Node3D.new()
	sn_root.name = "SpaceNeedle"
	sn_root.position = Vector3(sn_x, sn_y, sn_z)
	root.add_child(sn_root)
	if _add_lib_mesh(sn_root, lib, "space-needle", Vector3.ZERO):
		_add_box_collider(sn_root, Vector3(0.0, 110.0, 0.0), Vector3(30.0, 220.0, 30.0))
	else:
		_add_cylinder_structure(sn_root, Vector3(0.0, 88.0, 0.0), 8.0, 14.0, 176.0, white_arch)
		for leg_i in range(3):
			var a: float = float(leg_i) * (TAU / 3.0)
			_add_cylinder_structure(sn_root, Vector3(cos(a) * 18.0, 86.0, sin(a) * 18.0), 3.2, 6.2, 178.0, white_arch, sin(a) * 0.14, -cos(a) * 0.14)
		_add_cylinder_structure(sn_root, Vector3(0.0, 178.0, 0.0), 40.0, 32.0, 15.0, white_arch)
		_add_cylinder_structure(sn_root, Vector3(0.0, 214.0, 0.0), 0.8, 3.5, 58.0, white_arch)
		_add_box_structure(sn_root, Vector3(0.0, 110.0, 0.0), Vector3(30.0, 220.0, 30.0), white_arch, 0.0, true)

	# 2. Lumen Field & T-Mobile Park in SoDo (x=-2160, z=240..360)
	var lf_x := -2160.0
	var lf_z := 240.0
	var lf_y: float = maxf(4.0, _sample_height(heights, grid, world_w, world_h, lf_x, lf_z))
	if _add_lib_mesh(root, lib, "lumen-field", Vector3(lf_x, lf_y + 1.0, lf_z)):
		_add_box_collider(root, Vector3(lf_x, lf_y + 18.0, lf_z), Vector3(135.0, 34.0, 175.0))
	else:
		_add_box_structure(root, Vector3(lf_x, lf_y + 18.0, lf_z), Vector3(135.0, 34.0, 175.0), concrete_mat, 0.0, true)
		_add_box_structure(root, Vector3(lf_x, lf_y + 36.0, lf_z), Vector3(78.0, 2.0, 125.0), turf_mat, 0.0, false)
		for arch_x in [-46.0, 46.0]:
			_add_box_structure(root, Vector3(lf_x + arch_x, lf_y + 58.0, lf_z), Vector3(12.0, 10.0, 185.0), white_arch, 0.0, false)
	if _add_lib_mesh(root, lib, "t-mobile-park", Vector3(lf_x - 15.0, lf_y + 2.0, lf_z + 215.0)):
		_add_box_collider(root, Vector3(lf_x - 15.0, lf_y + 22.0, lf_z + 215.0), Vector3(145.0, 40.0, 145.0))
	else:
		_add_box_structure(root, Vector3(lf_x - 15.0, lf_y + 22.0, lf_z + 215.0), Vector3(145.0, 40.0, 145.0), concrete_mat, 0.0, true)
		_add_box_structure(root, Vector3(lf_x - 15.0, lf_y + 45.0, lf_z + 215.0), Vector3(150.0, 8.0, 120.0), white_arch, 0.0, false)

	# 3. Port of Seattle (Concrete quay wall, ship-to-shore gantry cranes & corrugated container stacks — well north of West Seattle Bridge!)
	MapAssets.build_port_terminal(root, -2610.0, 420.0, 5)

	# 4. SR-520 & I-90 Floating Bridges (pontoons, barriers, lights) + West Seattle Bridge (aligned clear of cranes, with abutments!) + I-5 / I-405 Highways
	MapAssets.build_floating_bridge(root, Vector3(-92.0, 0.0, -930.0), 1680.0, 28.0, 9.5, "SR520FloatingBridge")
	MapAssets.build_floating_bridge(root, Vector3(-430.0, 0.0, 370.0), 1100.0, 32.0, 9.5, "I90WestFloatingBridge")
	MapAssets.build_floating_bridge(root, Vector3(950.0, 0.0, 370.0), 780.0, 32.0, 14.0, "I90EastFloatingBridge")
	MapAssets.build_suspension_bridge(
		root,
		Vector3(-3180.0, 0.0, 920.0),
		Vector3(-2220.0, 0.0, 920.0),
		64.0, 66.0, 24.0,
		Color(0.68, 0.70, 0.72), -24.0,
		"WestSeattleBridge"
	)
	# I-5 & I-405 UV-mapped multi-lane terrain-hugging highways with jersey barriers & viaduct piers
	var i5_pts: Array[Vector2] = []
	var i405_pts: Array[Vector2] = []
	for hz in range(-4200, 4260, 60):
		i5_pts.append(Vector2(-2050.0 + sin(float(hz) * 0.0005) * 180.0, float(hz)))
		i405_pts.append(Vector2(1650.0 + cos(float(hz) * 0.0004) * 160.0, float(hz)))
	MapAssets.build_terrain_highway(root, heights, grid, world_w, world_h, i5_pts, 26.0, sample_cb, "Interstate5")
	MapAssets.build_terrain_highway(root, heights, grid, world_w, world_h, i405_pts, 24.0, sample_cb, "Interstate405")

	# 5. Sea-Tac International Airport (Team 1 South Airfield, facing North -Z)
	var st_y: float = _sample_runway_max_height(heights, grid, world_w, world_h, -1560.0, 4008.0, 118.0, 860.0, 4.0)
	MapAssets.build_runway(root, Vector3(-1600.0, st_y + 2.0, 4008.0), 38.0, 860.0, 0.0, 56.0, "Team1Runway")
	MapAssets.build_runway(root, Vector3(-1520.0, st_y + 2.0, 4008.0), 34.0, 780.0, 0.0, 56.0, "SeaTacParallelRunway")
	# Deep concrete foundation apron & skirt beneath Sea-Tac Terminal so it never cantilevers in mid-air!
	var apron_mat := StandardMaterial3D.new()
	apron_mat.albedo_color = Color(0.42, 0.43, 0.42)
	apron_mat.roughness = 0.90
	_add_box_structure(root, Vector3(-1435.0, st_y - 28.0, 4008.0), Vector3(84.0, 60.0, 336.0), apron_mat, 0.0, false)
	if _add_lib_mesh(root, lib, "seatac-terminal", Vector3(-1435.0, st_y + 2.0, 4008.0)):
		_add_box_collider(root, Vector3(-1435.0, st_y + 16.0, 4008.0), Vector3(72.0, 28.0, 320.0))
	else:
		_add_box_structure(root, Vector3(-1435.0, st_y + 16.0, 4008.0), Vector3(72.0, 28.0, 320.0), concrete_mat, 0.0, true)
	# Grounded Sea-Tac ATC Control Tower (flush on apron with deep concrete skirt, NO +18m float!)
	MapAssets.build_control_tower(root, Vector3(-1435.0, st_y + 2.0, 3830.0), 0.0, 62.0, 56.0)

	# 6. North Seattle / Paine Field (Team 2 Opposing Airfield, facing South +Z)
	var pf_x := 1200.0
	var pf_z := -3950.0
	var pf_y: float = _sample_runway_max_height(heights, grid, world_w, world_h, pf_x + 40.0, pf_z, 118.0, 860.0, 18.0)
	MapAssets.build_runway(root, Vector3(pf_x, pf_y + 2.0, pf_z), 38.0, 860.0, PI, 56.0, "Team2Runway")
	MapAssets.build_runway(root, Vector3(pf_x + 80.0, pf_y + 2.0, pf_z), 34.0, 780.0, PI, 56.0, "PaineParallelRunway")
	for hz_off in [-120.0, 60.0]:
		MapAssets.build_hangar(root, Vector3(pf_x - 62.0, pf_y + 1.5, pf_z + hz_off), PI, 58.0)
	# Grounded Paine Field ATC Control Tower (flush on apron with deep concrete skirt, NO pf_y + 18 float!)
	MapAssets.build_control_tower(root, Vector3(pf_x - 62.0, pf_y + 1.5, pf_z + 180.0), PI, 56.0, 58.0)

	root.set_meta("team_runways", [
		{"team": 1, "name": "SEA-TAC INTERNATIONAL", "center": Vector3(-1600.0, st_y + 3.25, 4008.0), "extra_centers": [Vector3(-1520.0, st_y + 3.25, 4008.0)], "heading": 0.0, "width": 38.0, "length": 860.0},
		{"team": 2, "name": "NORTH SEATTLE AIRFIELD", "center": Vector3(pf_x, pf_y + 3.25, pf_z), "extra_centers": [Vector3(pf_x + 80.0, pf_y + 3.25, pf_z)], "heading": PI, "width": 38.0, "length": 860.0},
	])

	# Static 3D Ground & Puget Sound Naval Targets (5 per team — ready for Attack/Defend mode)
	var seattle_targets: Array = []
	var seattle_land := [
		{"id": "t1_sam_seatac", "kind": "sam_site", "team": 1, "x": -1720.0, "z": 3820.0, "rot": 0.2},
		{"id": "t1_fuel_seatac", "kind": "fuel_depot", "team": 1, "x": -1765.0, "z": 4180.0, "rot": 0.0},
		{"id": "t1_bunker_seatac", "kind": "command_bunker", "team": 1, "x": -1320.0, "z": 3680.0, "rot": -0.3},
		{"id": "t2_sam_paine", "kind": "sam_site", "team": 2, "x": pf_x + 195.0, "z": pf_z + 160.0, "rot": PI + 0.2},
		{"id": "t2_fuel_paine", "kind": "fuel_depot", "team": 2, "x": pf_x - 190.0, "z": pf_z - 220.0, "rot": PI},
		{"id": "t2_bunker_paine", "kind": "command_bunker", "team": 2, "x": pf_x + 210.0, "z": pf_z - 280.0, "rot": PI - 0.3},
	]
	for sp in seattle_land:
		var ty: float = _sample_target_y(heights, grid, world_w, world_h, float(sp.x), float(sp.z), 8.0)
		seattle_targets.append(_add_ground_target(root, str(sp.kind), Vector3(float(sp.x), ty, float(sp.z)), float(sp.rot), int(sp.team), str(sp.id), true))
	var seattle_naval := [
		{"id": "t1_frigate_sound_1", "team": 1, "x": -2950.0, "z": 2600.0, "rot": 0.15},
		{"id": "t1_frigate_sound_2", "team": 1, "x": -3200.0, "z": 1750.0, "rot": -0.1},
		{"id": "t2_frigate_sound_1", "team": 2, "x": -2950.0, "z": -2400.0, "rot": PI + 0.15},
		{"id": "t2_frigate_sound_2", "team": 2, "x": -3200.0, "z": -1550.0, "rot": PI - 0.1},
	]
	for ns in seattle_naval:
		var wpos: Vector3 = _find_open_water_pos(heights, grid, world_w, world_h, float(ns.x), float(ns.z), 0.0)
		seattle_targets.append(_add_ground_target(root, "naval_frigate", wpos, float(ns.rot), int(ns.team), str(ns.id), false))
	root.set_meta("ground_targets", seattle_targets)

	TreePrototypes.populate_heightmap_forest(
		root, heights, grid, world_w, world_h, 12.0, 385.0, 2000, 20601,
		[
			{"arch": "coastal_redwood", "weight": 0.58, "min_h": 12.0, "max_h": 385.0},
			{"arch": "broadleaf_oak", "weight": 0.42, "min_h": 12.0, "max_h": 240.0},
		],
		[Vector3(0.0, 0.0, 480.0)]
	)
	return root
