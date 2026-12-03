extends SceneTree

const CityMaps = preload("res://city_maps.gd")

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var source := Node3D.new()
    var mesh := MeshInstance3D.new()
    mesh.mesh = BoxMesh.new()
    source.add_child(mesh)
    mesh.owner = source
    var packed := PackedScene.new()
    assert(packed.pack(source) == OK)
    var path := "user://stylization_test.tscn"
    assert(ResourceSaver.save(packed, path) == OK)
    source.free()
    for id in ["new_york", "tokyo", "chicago"]:
        var data := {"id": id, "mesh_file": path, "ground_samples": [210.0, 190.0, 200.0] }
        var original := CityMaps.instantiate(data)
        assert(original.get_child(0).material_override == null)
        original.free()
        var city := CityMaps.instantiate(data, true)
        var styled: MeshInstance3D = city.get_child(0)
        assert(styled.mesh is BoxMesh and styled.material_override is ShaderMaterial)
        assert(styled.find_children("*", "StaticBody3D", false, false).size() == 1)
        assert(is_equal_approx(styled.material_override.get_shader_parameter("ground_height"), 200.0))
        assert(styled.material_override.get_shader_parameter("facade_tex").resource_path.ends_with(id + "_facade.png"))
        var palettes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://textures/stylized_city/palettes.json"))
        var palette: Array = palettes[id].colors
        for i in range(4):
            var rgb: Array = palette[[0, 1, 2, 5][i]]
            assert(styled.material_override.get_shader_parameter("palette_%d" % i) == Color8(rgb[0], rgb[1], rgb[2]))
        for parameter in ["facade_tex", "ground_tex", "vegetation_tex"]:
            assert(styled.material_override.get_shader_parameter(parameter) is Texture2D)
        city.free()
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    print("CITY_STYLIZATION_TEST passed")
    quit()
