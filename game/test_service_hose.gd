extends SceneTree

const ServiceAssetsRef = preload("res://service_assets.gd")
const ServiceCutsceneRef = preload("res://service_cutscene.gd")

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, msg: String) -> bool:
	if not ok:
		push_error("SERVICE_HOSE_TEST_FAIL: " + msg)
		quit(1)
	return ok

func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)

	# 1. Build catenary hose and verify ImmediateMesh + rigid orthonormal couplings
	var p_start := Vector3(3.2, -0.8, 0.4)
	var p_end := Vector3(0.46, -0.34, -0.55)
	var d: Dictionary = ServiceAssetsRef.build_curved_hose(host, p_start, p_end, 0.52)
	var hose: Node3D = d["root"]
	var tube := hose.get_node_or_null("HoseTube") as MeshInstance3D
	var start_c := hose.get_node_or_null("StartCoupling") as Node3D
	var end_c := hose.get_node_or_null("EndCoupling") as Node3D
	if not _check(tube != null and tube.mesh is ImmediateMesh, "HoseTube must use ImmediateMesh"): return
	if not _check(start_c != null and end_c != null, "StartCoupling and EndCoupling must exist"): return
	if not _check(start_c.position.distance_to(p_start) < 0.0001 and end_c.position.distance_to(p_end) < 0.0001, "Endpoints must match exactly"): return
	if not _check(is_equal_approx(start_c.basis.determinant(), 1.0) and is_equal_approx(end_c.basis.determinant(), 1.0), "Couplings must stay rigid orthonormal"): return

	# 2. Dynamic catenary update (recoil / sag increase) preserves rigid scale & exact attachment
	var disp := Vector3(-0.10, 0.25, -0.48)
	var pts := ServiceAssetsRef.update_curved_hose(hose, p_start, p_end + disp, 0.90, 16, 10)
	if not _check(pts.size() == 17, "Expected 17 curve points for 16 segments"): return
	if not _check(pts[0].distance_to(p_start) < 0.0001 and pts[16].distance_to(p_end + disp) < 0.0001, "Updated endpoints must stay exact"): return
	if not _check(start_c.position.distance_to(p_start) < 0.0001 and end_c.position.distance_to(p_end + disp) < 0.0001, "Couplings must track updated endpoints"): return
	var mid_straight := p_start.lerp(p_end + disp, 0.5)
	if not _check(absf((mid_straight.y - pts[8].y) - 0.90) < 0.01, "Midpoint catenary sag must equal 0.90m"): return
	if not _check(hose.scale.is_equal_approx(Vector3.ONE) and is_equal_approx(end_c.basis.determinant(), 1.0), "Hose and couplings must never squash or shear"): return

	# 2b. Verify CW front-face triangle winding aligns with outward vertex normals (Godot 4 CW convention)
	var arrays := (tube.mesh as ImmediateMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if not _check(verts.size() >= 6 and verts.size() % 3 == 0, "ImmediateMesh must emit valid triangle list"): return
	for ti in range(0, mini(verts.size(), 60), 3):
		var v0 := verts[ti]
		var v1 := verts[ti + 1]
		var v2 := verts[ti + 2]
		# In Godot 4 CW front-face winding, (v2 - v0).cross(v1 - v0) points along the outward front normal +N.
		var geo_n := (v2 - v0).cross(v1 - v0)
		var avg_n := (norms[ti] + norms[ti + 1] + norms[ti + 2]).normalized()
		if not _check(geo_n.dot(avg_n) > 0.0, "Triangle %d has inside-out winding relative to outward normal!" % (ti / 3)): return

	# 3. Degenerate short-span, NaN endpoint & NaN sag safety + visibility recovery
	var empty_pts := ServiceAssetsRef.update_curved_hose(hose, p_start, p_start + Vector3(0.01, 0.0, 0.0), 0.1)
	if not _check(empty_pts.is_empty() and not tube.visible and not end_c.visible, "Short degenerate span must hide tube/end cleanly"): return
	var nan_pts := ServiceAssetsRef.update_curved_hose(hose, Vector3(NAN, 0, 0), p_end, 0.5)
	if not _check(nan_pts.is_empty(), "Non-finite endpoints must fail safely"): return
	var nan_sag_pts := ServiceAssetsRef.update_curved_hose(hose, p_start, p_end, NAN)
	if not _check(nan_sag_pts.is_empty(), "Non-finite sag must fail safely"): return
	var recovered_pts := ServiceAssetsRef.update_curved_hose(hose, p_start, p_end, 0.52)
	if not _check(not recovered_pts.is_empty() and tube.visible and end_c.visible, "Valid update after degenerate span must restore tube & EndCoupling visibility"): return

	# 4. Ground service Beat 4 catenary reel retract + Air-refuel tanker hose recoil & clean restore
	var tanker_root := Node3D.new()
	host.add_child(tanker_root)
	var t_start := Vector3(0.0, -1.4, 17.5)
	var t_end := Vector3(0.0, -4.8, 33.5)
	var t_hose_d: Dictionary = ServiceAssetsRef.build_curved_hose(tanker_root, t_start, t_end, 1.35)
	var t_hose: Node3D = t_hose_d["root"]
	var drogue := ServiceAssetsRef.build_realistic_drogue(tanker_root)
	drogue.position = t_end

	var plane := Node3D.new()
	host.add_child(plane)
	var dir := ServiceCutsceneRef.new()
	host.add_child(dir)

	# Air-refuel recoil check at prog = 0.771 (peak recoil)
	dir.start_air_refuel_cutscene(plane, drogue, 0, 4.5)
	dir.elapsed = 4.5 * 0.771
	dir._update_air_refuel_choreography(0.771, plane.global_transform, 0.016)
	var t_end_c := t_hose.get_node("EndCoupling") as Node3D
	if not _check(t_hose.transform.is_equal_approx(Transform3D.IDENTITY), "Tanker hose root must NOT use shear transform"): return
	if not _check(t_end_c.position.distance_to(t_end) > 0.30, "Tanker hose EndCoupling must track drogue recoil"): return
	if not _check(is_equal_approx(t_end_c.basis.determinant(), 1.0), "Tanker EndCoupling must stay rigid orthonormal during recoil"): return

	# Clean finish restores tanker hose to exact rest geometry
	dir.stop_cutscene()
	if not _check(t_end_c.position.distance_to(t_end) < 0.001, "stop_cutscene must restore tanker hose EndCoupling to exact rest position"): return

	# Ground service Beat 4 reel retract check (zero hose.scale squash!)
	dir.start_runway_cutscene(plane, 0, 5.0)
	var g_hose: Node3D = dir._prop_parts["fuel_hose"]
	var g_end_c := g_hose.get_node("EndCoupling") as Node3D
	var g_start: Vector3 = dir._prop_parts["hose_anchor"]
	var g_end: Vector3 = dir._prop_parts["hose_end"]
	dir._update_runway_choreography(0.81, plane.global_transform, 0.016) # Beat 4 mid-reel (u ≈ 0.136, before truck moves)
	if not _check(g_hose.scale.is_equal_approx(Vector3.ONE), "Ground hose must retract via catenary spline, not scale squash"): return
	if not _check(g_end_c.position.distance_to(g_start) < g_end.distance_to(g_start), "Ground hose EndCoupling must reel toward truck anchor"): return
	dir._update_runway_choreography(0.855, plane.global_transform, 0.016) # Beat 4 truck departure (u ≈ 0.34): hose must already be retracted or attached to live truck anchor
	var live_anchor: Vector3 = dir._prop_parts["fuel_truck"].transform * Vector3(dir._prop_parts["hose_anchor_local"])
	var g_start_c := g_hose.get_node("StartCoupling") as Node3D
	if not _check(not g_hose.visible or g_start_c.position.distance_to(live_anchor) < 0.001, "Ground hose must never float detached from departing fuel truck"): return
	dir._update_runway_choreography(0.95, plane.global_transform, 0.016) # Beat 4 fully reeled
	if not _check(not g_hose.visible, "Ground hose must hide once fully reeled"): return
	dir.stop_cutscene()

	host.free()
	print("SERVICE_HOSE_CATENARY_TEST passed (ground reel retract + air-refuel recoil + CW winding + rigid couplings + degenerate safety)")
	quit(0)
