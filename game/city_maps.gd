extends RefCounted

const ProceduralMaps = preload("res://procedural_maps.gd")

const IDS := ["big_sur", "alpine_canyon", "archipelago", "seattle"]
const LABELS := ["BIG SUR", "ALPINE CANYON", "PACIFIC ARCHIPELAGO", "GREATER SEATTLE"]

static func is_procedural_map(id: String) -> bool:
    return ProceduralMaps.is_procedural_map(id)

static func sea_level(id: String) -> float:
    return ProceduralMaps.sea_level(id)

static func metadata(id: String) -> Dictionary:
    if id not in IDS or id == "big_sur":
        return {}
    if ProceduralMaps.is_procedural_map(id):
        return ProceduralMaps.metadata(id)
    var path := "res://maps/%s/metadata.json" % id
    if not FileAccess.file_exists(path):
        return {}
    var data = JSON.parse_string(FileAccess.get_file_as_string(path))
    if not (data is Dictionary) or data.get("id") != id or data.get("mesh_file") != "res://maps/%s/city.glb" % id:
        return {}
    if not FileAccess.file_exists(data.mesh_file) or not ResourceLoader.exists(data.mesh_file):
        return {}
    if not _numbers(data.get("spawn"), 3) or not _numbers(data.get("bounds"), 2):
        return {}
    if data.bounds[0] <= 0 or data.bounds[1] <= 0 or not (data.get("gates") is Array) or data.gates.size() < 2 or data.gates.size() > 32:
        return {}
    if not (data.get("gate_radius") is float or data.get("gate_radius") is int) or float(data.gate_radius) != 14.0:
        return {}
    for point in data.gates:
        if not _numbers(point, 3):
            return {}
    return data

static func _numbers(value, size: int) -> bool:
    if not (value is Array) or value.size() != size:
        return false
    for item in value:
        if not (item is float or item is int) or not is_finite(float(item)):
            return false
    return true

static func vector(value: Array) -> Vector3:
    return Vector3(value[0], value[1], value[2])

static func spawn(id: String) -> Vector3:
    return vector(metadata(id).spawn)

static func course(id: String) -> Array:
    var result: Array = []
    for point in metadata(id).gates:
        result.append(vector(point))
    return result

# Opt in with instantiate(metadata, true); the original capture remains the default.
static func instantiate(data: Dictionary, stylized: bool = false, packed: PackedScene = null, collisions: bool = true) -> Node3D:
    var map_id: String = str(data.get("id", ""))
    if ProceduralMaps.is_procedural_map(map_id):
        return ProceduralMaps.build_map(map_id)
    if packed == null:
        packed = ResourceLoader.load(data.mesh_file) as PackedScene
    if packed == null:
        return null
    var city := packed.instantiate() as Node3D
    if city == null:
        return null
    city.name = "CityWorld"
    var meshes := city.find_children("*", "MeshInstance3D", true, false)
    if city is MeshInstance3D:
        meshes.push_front(city)
    if meshes.is_empty():
        city.free()
        return null
    var id: String = data.get("id", "")
    var material: ShaderMaterial = null
    if stylized:
        material = ShaderMaterial.new()
        material.shader = load("res://shaders/city_stylized.gdshader")
        for kind in ["ground", "vegetation"]:
            material.set_shader_parameter(kind + "_tex", load("res://textures/stylized_city/%s.png" % kind))
        var facade_path := "res://textures/stylized_city/%s_facade.png" % id
        if not ResourceLoader.exists(facade_path):
            facade_path = "res://textures/stylized_city/facade.png"
        material.set_shader_parameter("facade_tex", load(facade_path))
        var heights: Array = []
        var samples = data.get("ground_samples", [])
        if samples is Array:
            for sample in samples:
                if (sample is float or sample is int) and is_finite(float(sample)):
                    heights.append(float(sample))
        heights.sort()
        if not heights.is_empty():
            var middle := heights.size() / 2
            var baseline: float = heights[middle]
            if heights.size() % 2 == 0:
                baseline = (baseline + heights[middle - 1]) / 2.0
            material.set_shader_parameter("ground_height", baseline)
        var palettes_res = preload("res://textures/stylized_city/palettes.gd")
        var colors: Array = palettes_res.COLORS.get(id, [])
        if colors.size() >= 6:
            for i in range(4):
                var rgb: Array = colors[[0, 1, 2, 5][i]]
                material.set_shader_parameter("palette_%d" % i, Color8(rgb[0], rgb[1], rgb[2]))
        var veg_list: Array = []
        if "VEGETATION" in palettes_res and palettes_res.VEGETATION.has(id):
            veg_list = palettes_res.VEGETATION[id]
        elif "VEGETATION_COLORS" in palettes_res and palettes_res.VEGETATION_COLORS.has(id):
            veg_list = palettes_res.VEGETATION_COLORS[id]
        if not veg_list.is_empty() and veg_list[0] is Array and veg_list[0].size() >= 3:
            var vrgb: Array = veg_list[0]
            material.set_shader_parameter("vegetation_color", Color8(vrgb[0], vrgb[1], vrgb[2]))
        else:
            material.set_shader_parameter("vegetation_color", Color8(56, 115, 46))
    var chunk_idx := 0
    for mesh in meshes:
        if stylized and mesh.mesh != null:
            var chunk_mat: ShaderMaterial = material.duplicate() as ShaderMaterial
            var photo_tex: Texture2D = null
            var active_mat: Material = mesh.get_active_material(0)
            if active_mat is BaseMaterial3D and active_mat.albedo_texture != null:
                photo_tex = active_mat.albedo_texture
            elif mesh.mesh.get_surface_count() > 0:
                var surf_mat: Material = mesh.mesh.surface_get_material(0)
                if surf_mat is BaseMaterial3D and surf_mat.albedo_texture != null:
                    photo_tex = surf_mat.albedo_texture
            if photo_tex == null:
                var chunk_file := "res://maps/%s/city_%d.jpg" % [id, chunk_idx]
                if ResourceLoader.exists(chunk_file):
                    photo_tex = load(chunk_file) as Texture2D
                elif ResourceLoader.exists("res://maps/%s/city_0.jpg" % id):
                    photo_tex = load("res://maps/%s/city_0.jpg" % id) as Texture2D
            if photo_tex != null:
                chunk_mat.set_shader_parameter("photo_tex", photo_tex)
            mesh.material_override = chunk_mat
            chunk_idx += 1
        if collisions:
            add_collision(mesh)
    return city


static func add_collision(mesh: MeshInstance3D) -> void:
    if mesh.mesh != null and mesh.find_children("*", "StaticBody3D", false, false).is_empty():
        mesh.create_trimesh_collision()
