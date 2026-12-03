extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node3D = load("res://main.tscn").instantiate()
	root.add_child(game)
	for _i in range(4):
		await physics_frame
	if game.has_node("AlephTerrain"):
		var tm := game.get_node("AlephTerrain").get_child(0) as MeshInstance3D
		if tm and tm.get_child_count() == 0:
			tm.create_trimesh_collision()

	var total_floating := 0
	for mid in ["big_sur", "alpine_canyon", "archipelago", "seattle"]:
		game._select_map(mid, false)
		for _i in range(6):
			await physics_frame
		var space := game.get_world_3d().direct_space_state
		var water_node := game.get_node_or_null("CoastalWater" if mid == "big_sur" else "CityWorld/WaterPlane") as Node3D
		var sea_y: float = water_node.global_position.y if water_node != null else game._current_sea_level()
		var sea_mismatch := 0
		if absf(game._current_sea_level() - sea_y) > 0.1:
			sea_mismatch = 1
			printerr("SEA_LEVEL_MISMATCH on %s: _current_sea_level()=%.2f vs rendered water=%.2f" % [mid, game._current_sea_level(), sea_y])
		var froot := game.find_child("InstancedForest", true, false) if mid != "big_sur" else game.find_child("BigSurForest", true, false)
		var tree_count := 0
		var floating := 0
		var in_water := 0
		var max_gap := 0.0
		var min_above_water := 9999.0
		var worst_info := ""
		if froot != null:
			for c in froot.get_children():
				if c is MultiMeshInstance3D and c.multimesh != null:
					var mm: MultiMesh = c.multimesh
					var gxf: Transform3D = c.global_transform
					for i in range(mm.instance_count):
						tree_count += 1
						var t: Transform3D = gxf * mm.get_instance_transform(i)
						var p: Vector3 = t.origin
						var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 80.0, p.z), Vector3(p.x, p.y - 120.0, p.z))
						q.collision_mask = 1
						var hit := space.intersect_ray(q)
						if hit.is_empty():
							floating += 1
							if worst_info.is_empty():
								worst_info = "NO_HIT at %s" % str(p.round())
						else:
							var hit_y: float = float(hit.position.y)
							var above_w: float = hit_y - sea_y
							min_above_water = minf(min_above_water, above_w)
							if hit_y <= sea_y + 0.5:
								in_water += 1
								if worst_info.is_empty():
									worst_info = "IN_WATER hit_y=%.2f sea_y=%.2f at %s" % [hit_y, sea_y, str(p.round())]
							var gap: float = p.y - hit_y
							if gap > 0.35:
								floating += 1
								if gap > max_gap:
									max_gap = gap
									worst_info = "gap=%.2fm at %s hit_y=%.2f" % [gap, str(p.round()), hit_y]
		var wf_floating := 0
		var wf_root := game.find_child("CliffWaterfalls", true, false)
		if wf_root != null:
			for w in wf_root.get_children():
				if w is MeshInstance3D:
					var wp: Vector3 = w.global_position
					var q2 := PhysicsRayQueryParameters3D.create(wp + Vector3(0, 120, 0), wp + Vector3(0, -180, 0))
					q2.collision_mask = 1
					if space.intersect_ray(q2).is_empty():
						wf_floating += 1
		# Check SAMBatteries, AirfieldAAATurrets, and GroundTargets (including naval frigates!)
		var struct_floating := 0
		for sname in ["SAMBatteries", "AirfieldAAATurrets"]:
			var sroot := game.find_child(sname, true, false)
			if sroot != null:
				for c in sroot.get_children():
					if c is Node3D:
						var sp: Vector3 = c.global_position
						var qs := PhysicsRayQueryParameters3D.create(Vector3(sp.x, sp.y + 80.0, sp.z), Vector3(sp.x, sea_y - 20.0, sp.z))
						qs.collision_mask = 1
						var hs := space.intersect_ray(qs)
						var on_land := (not hs.is_empty()) and (sp.y - float(hs.position.y)) <= 2.5
						var on_sea_platform := sp.y <= sea_y + 6.0 and sp.y >= sea_y - 0.5
						if not on_land and not on_sea_platform:
							struct_floating += 1
							printerr("FLOATING %s on %s at %s (sea=%.1f)" % [sname, mid, str(sp.round()), sea_y])
		for gt in game.get_map_ground_targets():
			var gp: Vector3 = gt.get("pos", Vector3.ZERO)
			var kind: String = str(gt.get("kind", ""))
			if kind == "naval_frigate":
				if absf(gp.y - sea_y) > 0.5:
					struct_floating += 1
					printerr("FLOATING_BOAT %s on %s at y=%.2f (sea=%.2f)" % [str(gt.get("id", "")), mid, gp.y, sea_y])
			else:
				var ex_rids: Array[RID] = []
				var gt_node := game.find_child(str(gt.get("id", "")), true, false)
				if gt_node != null:
					var tc := gt_node.find_child("TargetCollider", true, false)
					if tc is CollisionObject3D:
						ex_rids.append(tc.get_rid())
				var qg := PhysicsRayQueryParameters3D.create(Vector3(gp.x, gp.y + 40.0, gp.z), Vector3(gp.x, sea_y - 20.0, gp.z))
				qg.collision_mask = 1
				qg.exclude = ex_rids
				var hg := space.intersect_ray(qg)
				var on_land := (not hg.is_empty()) and (gp.y - float(hg.position.y)) <= 13.5
				var on_sea_platform := gp.y <= sea_y + 6.5 and gp.y >= sea_y - 0.5
				if not on_land and not on_sea_platform:
					struct_floating += 1
					printerr("FLOATING_TARGET %s on %s at %s hit=%s (sea=%.1f)" % [str(gt.get("id", "")), mid, str(gp.round()), str(hg.get("position", "NONE")), sea_y])
		print("MAP=%-14s | trees=%4d | floating=%4d | in_water=%4d | structs_float=%d | sea_ok=%s | min_above_sea=%.2fm (sea=%.1f)" % [mid, tree_count, floating, in_water, struct_floating, str(sea_mismatch == 0), min_above_water, sea_y])
		total_floating += floating + in_water + wf_floating + struct_floating + sea_mismatch

	print("GROUNDING_AUDIT_TOTAL_FLOATING=%d" % total_floating)
	quit(0 if total_floating == 0 else 1)
