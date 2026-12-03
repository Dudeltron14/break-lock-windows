extends SceneTree

const CityMaps = preload("res://city_maps.gd")

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	print("--- Running Test City Foliage & De-lighting ---")
	var source := Node3D.new()
	var mesh1 := MeshInstance3D.new()
	mesh1.name = "Chunk0"
	mesh1.mesh = BoxMesh.new()
	var test_mat := StandardMaterial3D.new()
	var gradient_img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	gradient_img.fill(Color(0.2, 0.6, 0.2)) # green foliage color
	test_mat.albedo_texture = ImageTexture.create_from_image(gradient_img)
	mesh1.set_surface_override_material(0, test_mat)
	source.add_child(mesh1)
	mesh1.owner = source

	var mesh2 := MeshInstance3D.new()
	mesh2.name = "Chunk1"
	mesh2.mesh = BoxMesh.new()
	source.add_child(mesh2)
	mesh2.owner = source

	var packed := PackedScene.new()
	assert(packed.pack(source) == OK)
	var temp_path := "user://test_foliage_mesh.tscn"
	assert(ResourceSaver.save(packed, temp_path) == OK)
	source.free()

	for id in ["new_york", "tokyo", "chicago"]:
		var data := {"id": id, "mesh_file": temp_path, "ground_samples": [10.0, 20.0, 30.0]}
		var city := CityMaps.instantiate(data, true)
		assert(city != null)
		var chunk0: MeshInstance3D = city.get_node("Chunk0") as MeshInstance3D
		var chunk1: MeshInstance3D = city.get_node("Chunk1") as MeshInstance3D
		assert(chunk0 != null and chunk1 != null)

		# Verify material was duplicated per chunk
		assert(chunk0.material_override != chunk1.material_override)
		assert(chunk0.material_override is ShaderMaterial)
		assert(chunk1.material_override is ShaderMaterial)

		var mat0 := chunk0.material_override as ShaderMaterial
		var mat1 := chunk1.material_override as ShaderMaterial

		# Verify photo_tex was extracted from surface material for chunk0
		var photo0 = mat0.get_shader_parameter("photo_tex")
		assert(photo0 != null, "photo_tex should be extracted on chunk0")

		# Verify vegetation_color is passed to shader
		var veg_col = mat0.get_shader_parameter("vegetation_color")
		assert(veg_col is Color, "vegetation_color should be a Color uniform")
		print("City ", id, " vegetation_color: ", veg_col)

		# Verify palette colors
		for i in range(4):
			var p_col = mat0.get_shader_parameter("palette_%d" % i)
			assert(p_col is Color, "palette_%d should be a Color uniform" % i)

		city.free()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
	print("TEST_CITY_FOLIAGE_AND_DELIGHTING: ALL CHECKS PASSED")
	quit(0)
