extends RefCounted
## Apply only to the selected paint surfaces of a livery GLB; never mutate imported resources.

const FINISH_SHADER = preload("paint.gdshader")
const PALETTES = ["apex-red", "arctic-signal", "midnight-circuit", "sunset-edition", "jade-kintsugi", "pop-art"]

static func apply_to(airframe: Node3D, slug: String, detail_map: Texture2D) -> int:
    var finish := PALETTES.find(slug)
    if finish < 0 or detail_map == null or detail_map.get_size() != Vector2(1024, 1024):
        return 0
    var cache: Dictionary[StandardMaterial3D, ShaderMaterial] = {}
    var count := 0
    for part in airframe.find_children("*", "MeshInstance3D", true, false):
        var instance := part as MeshInstance3D
        if instance.mesh == null:
            continue
        for i in instance.mesh.get_surface_count():
            var src := instance.mesh.surface_get_material(i) as StandardMaterial3D
            if src == null or src.albedo_texture == null or src.albedo_texture.get_size() != Vector2(1024, 1024):
                continue
            # ponytail: 1024² albedo identifies paint on these fixed livery GLBs, not arbitrary models.
            if not cache.has(src):
                var mat := ShaderMaterial.new()
                mat.shader = FINISH_SHADER
                mat.set_shader_parameter("livery", src.albedo_texture)
                mat.set_shader_parameter("detail_map", detail_map)
                mat.set_shader_parameter("paint_tint", src.albedo_color)
                mat.set_shader_parameter("finish", finish)
                mat.set_shader_parameter("source_roughness", src.roughness)
                mat.set_shader_parameter("source_metallic", src.metallic)
                cache[src] = mat
            instance.set_surface_override_material(i, cache[src])
            count += 1
    return count
