extends SceneTree

const GroundTargets = preload("res://ground_targets.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	print("======================================================================")
	print("  STARTING HEADLESS TEST SUITE: test_ground_targets.gd")
	print("======================================================================")

	var catalog: Dictionary = GroundTargets.get_catalog()
	assert(catalog.size() == 4, "Expected 4 ground target archetypes, got %d" % catalog.size())

	var mat_intact := GroundTargets.get_material(false)
	var mat_wreck := GroundTargets.get_material(true)
	assert(mat_intact != null and mat_wreck != null and mat_intact != mat_wreck, "Shared intact & wreck materials must exist and be distinct")
	assert(mat_intact.vertex_color_use_as_albedo and mat_wreck.vertex_color_use_as_albedo, "Materials must use vertex color albedo")

	for kind in catalog.keys():
		for destroyed in [false, true]:
			var state_lbl := "wreck" if destroyed else "intact"
			var mesh: ArrayMesh = GroundTargets.get_mesh(kind, destroyed)
			assert(mesh != null, "%s (%s) mesh must not be null" % [kind, state_lbl])
			assert(mesh.get_surface_count() == 1, "%s (%s) must be baked into 1 surface (1 draw call)" % [kind, state_lbl])
			var tris: int = GroundTargets.get_triangle_count(kind, destroyed)
			assert(tris >= 40 and tris <= 3000, "%s (%s) triangle count out of performant budget (40..3000): %d" % [kind, state_lbl, tris])
			var aabb: AABB = mesh.get_aabb()
			assert(aabb.size.x > 5.0 and aabb.size.y > 2.0 and aabb.size.z > 5.0, "%s (%s) AABB too small: %s" % [kind, state_lbl, str(aabb.size)])

			var inst: Node3D = GroundTargets.create_instance(kind, destroyed)
			assert(inst != null and inst.get_child_count() == 1, "%s (%s) instance must contain single MeshInstance3D" % [kind, state_lbl])
			inst.free()

			print("  [OK] %-15s (%-6s): %4d tris | 1 draw call | AABB=%.1fx%.1fx%.1fm" % [kind, state_lbl, tris, aabb.size.x, aabb.size.y, aabb.size.z])

	print("  [OK] All 4 ground target models & wreck states passed mesh/budget checks.")

	# Verify all 3 procedural maps + Big Sur spawn balanced Team 1 / Team 2 ground targets
	var pm := preload("res://procedural_maps.gd")
	for map_id in ["alpine_canyon", "archipelago", "seattle"]:
		var mroot: Node3D = pm.build_map(map_id)
		assert(mroot != null and mroot.has_meta("ground_targets"), "%s must expose ground_targets metadata" % map_id)
		var gts: Array = mroot.get_meta("ground_targets")
		assert(gts.size() >= 8, "%s must spawn at least 8 ground targets, got %d" % [map_id, gts.size()])
		var t1 := 0
		var t2 := 0
		for gt in gts:
			var n: Node3D = gt.get("node")
			assert(n != null and is_instance_valid(n), "%s target %s must have valid Node3D" % [map_id, str(gt.get("id", ""))])
			assert(n.get_node_or_null("TargetCollider") != null, "%s target %s must have TargetCollider" % [map_id, str(gt.get("id", ""))])
			if int(gt.get("team", 0)) == 1:
				t1 += 1
			elif int(gt.get("team", 0)) == 2:
				t2 += 1
		assert(t1 == t2 and t1 >= 4, "%s must have balanced Team 1 (%d) and Team 2 (%d) targets" % [map_id, t1, t2])
		print("  [OK] Map %-14s: %2d ground targets spawned (Team 1: %d, Team 2: %d)" % [map_id, gts.size(), t1, t2])
		mroot.free()

	# Verify Big Sur via main.tscn
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var bs_gts: Array = scene.get_map_ground_targets()
	assert(bs_gts.size() == 8, "big_sur must expose 8 ground targets via get_map_ground_targets(), got %d" % bs_gts.size())
	print("  [OK] Map %-14s: %2d ground targets spawned via get_map_ground_targets()" % ["big_sur", bs_gts.size()])
	scene.queue_free()
	await process_frame

	print("======================================================================")
	print("  ALL GROUND TARGET MODEL & MAP PLACEMENT TESTS PASSED CLEANLY!")
	print("======================================================================")
	quit(0)
