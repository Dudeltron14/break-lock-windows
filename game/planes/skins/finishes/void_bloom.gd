extends RefCounted
## Apply only to the branded plate in the six Void Bloom GLBs.

const SHADER = preload("void_bloom.gdshader")

static func apply_to(airframe: Node3D, phase: float = 0.0) -> int:
    var cache: Dictionary[Texture2D, ShaderMaterial] = {}
    var count := 0
    for part in airframe.find_children("*", "MeshInstance3D", true, false):
        var instance := part as MeshInstance3D
        if instance.mesh == null:
            continue
        for i in instance.mesh.get_surface_count():
            var src := instance.mesh.surface_get_material(i) as StandardMaterial3D
            if src == null or src.albedo_texture == null:
                continue
            var plate := src.albedo_texture
            if plate.get_size() != Vector2(1024, 1024):
                continue
            # ponytail: fixed atlas size identifies paint on these six checked GLBs only.
            if not cache.has(plate):
                var material := ShaderMaterial.new()
                material.shader = SHADER
                material.set_shader_parameter("livery", plate)
                material.set_shader_parameter("phase_offset", phase)
                cache[plate] = material
            instance.set_surface_override_material(i, cache[plate])
            count += 1
    return count
