extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _check(ok: bool, message: String) -> bool:
    if not ok:
        push_error("CAMERA_FOLLOW_TEST " + message)
        quit(1)
    return ok

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.local_id = 1
    var plane: Node3D = scene._make_plane_visual(1, 0)
    plane.global_position = Vector3(300, 800, -500)
    plane.global_basis = Basis(Vector3.UP, deg_to_rad(50.0)) * Basis(Vector3.RIGHT, deg_to_rad(25.0))
    if not _check(scene.has_method("_follow_camera"), "missing heading-follow camera"):
        return
    var start := plane.global_position + Vector3(0, 12, 65)
    scene.camera.global_position = start
    scene._follow_camera(plane, 0.1)
    var once: Vector3 = scene.camera.global_position
    scene.camera.global_position = start
    for i in 10:
        scene._follow_camera(plane, 0.01)
    if not _check(once.distance_to(scene.camera.global_position) < 0.02, "follow changes with frame rate"):
        return
    scene._follow_camera(plane, 1.0)
    var relative: Vector3 = scene.camera.global_position - plane.global_position
    var flat_back := Vector3(plane.global_basis.z.x, 0, plane.global_basis.z.z).normalized()
    if not _check(relative.dot(flat_back) > 13 and relative.y < 10, "camera does not stay behind a climbing aircraft"):
        return
    var forward: Vector3 = -plane.global_basis.z
    if not _check((-scene.camera.global_basis.z).dot(forward) > 0.8, "camera does not look along heading"):
        return
    print("CAMERA_FOLLOW_TEST pitched heading, tight chase and frame-rate-independent follow passed")
    quit(0)
