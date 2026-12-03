extends RefCounted
class_name AirframeFracture

# ==============================================================================
# REAL 3D AIRFRAME MESH SEVERING UTILITY
# Splits any instantiated .glb aircraft's actual MeshInstance3D triangles in
# plane-local space so catastrophic damage (>=98% wear) physically severs the
# real 3D left wing, right wing, or tail off the aircraft and spawns the actual
# textured severed 3D geometry as tumbling debris.
# ==============================================================================

const AirframeDamageRef = preload("res://airframe_damage.gd")

static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and node.mesh != null:
		out.append(node)
	for c in node.get_children():
		_collect_meshes(c, out)

static func _in_sever_region(cid: int, plane_pt: Vector3) -> bool:
	match cid:
		AirframeDamageRef.Component.LEFT_WING:
			return plane_pt.x < -0.72 and plane_pt.z > -2.6 and plane_pt.z < 2.6
		AirframeDamageRef.Component.RIGHT_WING:
			return plane_pt.x > 0.72 and plane_pt.z > -2.6 and plane_pt.z < 2.6
		AirframeDamageRef.Component.TAIL:
			return plane_pt.z > 1.35 and (plane_pt.y > 0.12 or absf(plane_pt.x) > 0.45)
	return false

static func _build_submesh_from_tris(
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	uvs: PackedVector2Array,
	tri_indices: PackedInt32Array,
	center_offset: Vector3 = Vector3.ZERO
) -> Array:
	var n_tri := tri_indices.size()
	if n_tri < 3:
		return []
	var has_n := norms.size() == verts.size()
	var has_uv := uvs.size() == verts.size()
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_uv := PackedVector2Array()
	out_v.resize(n_tri)
	if has_n:
		out_n.resize(n_tri)
	if has_uv:
		out_uv.resize(n_tri)
	for i in range(n_tri):
		var idx := tri_indices[i]
		out_v[i] = verts[idx] - center_offset
		if has_n:
			out_n[i] = norms[idx]
		if has_uv:
			out_uv[i] = uvs[idx]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = out_v
	if has_n:
		arr[Mesh.ARRAY_NORMAL] = out_n
	if has_uv:
		arr[Mesh.ARRAY_TEX_UV] = out_uv
	return arr

static func sever_part(plane_root: Node3D, model_root: Node3D, cid: int) -> Dictionary:
	if not is_instance_valid(plane_root) or not is_instance_valid(model_root):
		return {}
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	if meshes.is_empty():
		return {}

	var plane_inv: Transform3D = plane_root.global_transform.affine_inverse()
	var debris_root := Node3D.new()
	debris_root.name = "SeveredPart_%d" % cid

	# First pass: collect severed geometry per mesh and compute average centroid in plane-local space
	var severed_entries: Array[Dictionary] = []
	var centroid_sum := Vector3.ZERO
	var centroid_count := 0

	for mi in meshes:
		if not mi.has_meta("_orig_mesh"):
			mi.set_meta("_orig_mesh", mi.mesh)
		var src_mesh: Mesh = mi.mesh
		if src_mesh == null:
			continue
		var to_plane: Transform3D = plane_inv * mi.global_transform
		var keep_mesh := ArrayMesh.new()
		var kept_any_surf := false
		var mi_sever_surfs: Array[Dictionary] = []

		for s in range(src_mesh.get_surface_count()):
			if src_mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arrays: Array = src_mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if verts.is_empty():
				continue
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

			var keep_idx := PackedInt32Array()
			var sev_idx := PackedInt32Array()
			var tri_count: int = (indices.size() / 3) if not indices.is_empty() else (verts.size() / 3)

			for t in range(tri_count):
				var i0: int = indices[t * 3] if not indices.is_empty() else (t * 3)
				var i1: int = indices[t * 3 + 1] if not indices.is_empty() else (t * 3 + 1)
				var i2: int = indices[t * 3 + 2] if not indices.is_empty() else (t * 3 + 2)
				var c_local: Vector3 = (verts[i0] + verts[i1] + verts[i2]) / 3.0
				var c_plane: Vector3 = to_plane * c_local
				if _in_sever_region(cid, c_plane):
					sev_idx.append(i0)
					sev_idx.append(i1)
					sev_idx.append(i2)
					centroid_sum += c_plane
					centroid_count += 1
				else:
					keep_idx.append(i0)
					keep_idx.append(i1)
					keep_idx.append(i2)

			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.material_override
			if mat == null:
				mat = src_mesh.surface_get_material(s)

			if keep_idx.size() >= 3:
				var keep_arr := _build_submesh_from_tris(verts, norms, uvs, keep_idx)
				if not keep_arr.is_empty():
					keep_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, keep_arr)
					if mat != null:
						keep_mesh.surface_set_material(keep_mesh.get_surface_count() - 1, mat)
					kept_any_surf = true

			if sev_idx.size() >= 3:
				mi_sever_surfs.append({
					"verts": verts,
					"norms": norms,
					"uvs": uvs,
					"idx": sev_idx,
					"mat": mat,
					"to_plane": to_plane,
				})

		if not mi_sever_surfs.is_empty():
			if kept_any_surf:
				mi.mesh = keep_mesh
				mi.visible = true
			else:
				mi.visible = false
			severed_entries.append({
				"surfs": mi_sever_surfs,
				"to_plane": to_plane,
			})

	if centroid_count == 0 or severed_entries.is_empty():
		debris_root.queue_free()
		return {}

	var centroid_plane: Vector3 = centroid_sum / float(centroid_count)

	# Build the severed 3D piece centered around centroid_plane so it tumbles naturally!
	for entry in severed_entries:
		var to_plane: Transform3D = entry["to_plane"]
		var deb_mi := MeshInstance3D.new()
		var deb_mesh := ArrayMesh.new()
		for sd in entry["surfs"]:
			var src_v: PackedVector3Array = sd["verts"]
			var src_n: PackedVector3Array = sd["norms"]
			var src_uv: PackedVector2Array = sd["uvs"]
			var s_idx: PackedInt32Array = sd["idx"]
			var n_tri := s_idx.size()
			var has_n := src_n.size() == src_v.size()
			var has_uv := src_uv.size() == src_v.size()
			var out_v := PackedVector3Array()
			var out_n := PackedVector3Array()
			var out_uv := PackedVector2Array()
			out_v.resize(n_tri)
			if has_n:
				out_n.resize(n_tri)
			if has_uv:
				out_uv.resize(n_tri)
			var norm_basis: Basis = to_plane.basis.inverse().transposed()
			for i in range(n_tri):
				var vi := s_idx[i]
				out_v[i] = (to_plane * src_v[vi]) - centroid_plane
				if has_n:
					out_n[i] = (norm_basis * src_n[vi]).normalized()
				if has_uv:
					out_uv[i] = src_uv[vi]
			var d_arr := []
			d_arr.resize(Mesh.ARRAY_MAX)
			d_arr[Mesh.ARRAY_VERTEX] = out_v
			if has_n:
				d_arr[Mesh.ARRAY_NORMAL] = out_n
			if has_uv:
				d_arr[Mesh.ARRAY_TEX_UV] = out_uv
			deb_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d_arr)
			if sd["mat"] != null:
				deb_mesh.surface_set_material(deb_mesh.get_surface_count() - 1, sd["mat"])
		deb_mi.mesh = deb_mesh
		debris_root.add_child(deb_mi)

	return {
		"node": debris_root,
		"world_pos": plane_root.global_transform * centroid_plane,
		"basis": plane_root.global_basis,
	}

static func restore_all(model_root: Node3D) -> void:
	if not is_instance_valid(model_root):
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	for mi in meshes:
		if mi.has_meta("_orig_mesh"):
			var orig = mi.get_meta("_orig_mesh")
			if orig is Mesh:
				mi.mesh = orig
			mi.visible = true
