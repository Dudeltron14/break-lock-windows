extends SceneTree

var failed := false

func _initialize() -> void:
    call_deferred("_test")

func _check(ok: bool, message: String) -> void:
    if not ok:
        push_error("POV_TEST " + message)
        failed = true

func _key(code: Key, pressed: bool, location: KeyLocation = KEY_LOCATION_UNSPECIFIED) -> InputEventKey:
    var event := InputEventKey.new()
    event.keycode = code
    event.physical_keycode = code
    event.location = location
    event.pressed = pressed
    return event

func _test() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.local_id = 1
    scene.menu.hide()
    var local: Node3D = scene._make_plane_visual(1, 0)
    var remote: Node3D = scene._make_plane_visual(2, 0)
    local.global_position = Vector3(300, 800, -500)
    local.global_basis = Basis(Vector3.UP, 0.8) * Basis(Vector3.RIGHT, 0.3)
    scene._input(_key(KEY_V, true))
    _check(scene.first_person and not local.visible and remote.visible, "POV must hide only local visual")
    scene._follow_camera(local, 1.0)
    _check((-scene.camera.global_basis.z).dot(-local.global_basis.z) > 0.999, "first-person heading")
    _check(scene.camera.global_position.distance_to(local.global_position + local.global_basis * Vector3(0, 1.5, 0)) < 0.01, "eye follows aircraft")
    scene._input(_key(KEY_ALT, true, KEY_LOCATION_RIGHT))
    _check(not scene.free_look, "right Alt must not activate")
    scene._input(_key(KEY_ALT, true, KEY_LOCATION_LEFT))
    _check(scene.free_look and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "left Alt captures")
    var motion := InputEventMouseMotion.new()
    motion.relative = Vector2(10000, -10000)
    scene._input(motion)
    _check(absf(scene.look_yaw) <= scene.look_yaw_limit and absf(scene.look_pitch) <= scene.look_pitch_limit, "mouse limits")
    var analog := Vector4(0.8, -0.7, 0.4, -1.0)
    var flight: Vector4 = scene._flight_controls(analog, Vector4.ZERO)
    _check(flight == Vector4(0, 0, 0.4, -1), "look stick must not fly; yaw/brake retained")
    _check(scene._flight_controls(analog, Vector4(1, -1, 0, 0)) == Vector4(1, -1, 0.4, -1), "keyboard flight priority")
    scene.look_yaw = 0.0
    scene.look_pitch = 0.0
    scene._update_look(analog, 0.1)
    _check(scene.look_yaw > 0 and scene.look_pitch < 0, "calibrated stick drives look direction")
    scene._follow_camera(local, 1.0)
    _check((-scene.camera.global_basis.z).dot(-local.global_basis.z) < 0.999, "look rotates camera relative to aircraft")
    scene._input(_key(KEY_ALT, false, KEY_LOCATION_LEFT))
    _check(not scene.free_look and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "release restores mouse")
    var before: float = absf(scene.look_yaw)
    scene._update_look(Vector4.ZERO, 0.1)
    _check(absf(scene.look_yaw) < before, "release recenters")
    _check(scene._flight_controls(analog, Vector4.ZERO) == analog, "flight stick restored")
    scene._input(_key(KEY_ALT, true, KEY_LOCATION_LEFT))
    scene.menu.show()
    scene._update_look(analog, 0.1)
    _check(not scene.free_look and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "menu releases capture")
    scene.menu.hide()
    scene._input(_key(KEY_ALT, true, KEY_LOCATION_LEFT))
    scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    _check(not scene.free_look, "focus loss releases capture")
    scene._input(_key(KEY_V, true))
    _check(not scene.first_person and local.visible and remote.visible, "third person restores local visual")
    if failed:
        quit(1)
        return
    print("POV_TEST passed")
    quit(0)
