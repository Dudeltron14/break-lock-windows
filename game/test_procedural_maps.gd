extends SceneTree

const CityMaps = preload("res://city_maps.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	print("======================================================================")
	print("  TESTING PROCEDURAL & REAL-DATA 3D MAPS")
	print("======================================================================")
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	for map_id in ["alpine_canyon", "archipelago", "seattle"]:
		var t0 := Time.get_ticks_msec()
		var ok: bool = scene._select_map(map_id)
		var ms := Time.get_ticks_msec() - t0
		assert(ok, "Failed to select map: %s" % map_id)
		var cw := scene.get_node_or_null("CityWorld")
		assert(cw != null, "CityWorld missing for %s" % map_id)
		var hshapes := cw.find_children("*", "CollisionShape3D", true, false)
		assert(hshapes.size() > 0, "No CollisionShape3D found for %s" % map_id)
		await physics_frame
		await physics_frame
		var space := scene.get_world_3d().direct_space_state
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 2000, 0), Vector3(0, -500, 0)))
		assert(not hit.is_empty(), "Downward raycast missed terrain on %s" % map_id)
		print("  -> %s PASSED: built in %d ms | colliders=%d | center_ground_y=%.1f" % [map_id, ms, hshapes.size(), hit.position.y])

	print("======================================================================")
	print("  ALL 3 NEW MAPS VERIFIED CLEANLY!")
	print("======================================================================")
	scene.queue_free()
	await process_frame
	quit(0)
