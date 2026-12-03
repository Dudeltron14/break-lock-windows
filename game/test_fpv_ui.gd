extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    if not scene.has_method("_merge_controls") or scene._merge_controls(Vector4(0.5, -0.4, 0.2, 0.8), Vector4(0, 1, 0, -1)) != Vector4(0.5, 1, 0.2, -1):
        push_error("FPV_UI_TEST analog controls must feed flight, with held keys taking priority")
        quit(1)
        return
    var setup := scene.menu.get_node_or_null("Actions/ControllerSetup") as Button
    if setup == null:
        push_error("FPV_UI_TEST missing title controller setup button")
        quit(1)
        return
    setup.pressed.emit()
    var panel := scene.menu.get_node_or_null("Flow/ControllerScreen") as Control
    if panel == null or not panel.visible or not panel.has_node("Device") or not panel.has_node("Pitch/Bind") or not panel.has_node("Throttle/Bind") or not panel.has_node("Calibrate"):
        push_error("FPV_UI_TEST missing accessible joystick setup and calibration")
        quit(1)
        return
    panel.settings_path = "user://test-fpv-ui.json"
    panel.profile = panel._default_profile() # The panel loads the player's real profile in _ready; bind scenarios must start unbound.
    panel.active_device = 5
    panel.device_guid = "test-device"
    panel.get_node("Pitch/Bind").pressed.emit()
    var motion := InputEventJoypadMotion.new()
    motion.device = 5
    motion.axis = 3
    motion.axis_value = 0.9
    panel._input(motion)
    if panel.profile.axes.Pitch.axis != 3:
        push_error("FPV_UI_TEST moving a stick did not bind the detected axis")
        quit(1)
        return
    # A radio's idle throttle can sit at -1: bind only an axis that actually moves.
    motion.axis = 1
    motion.axis_value = -1.0
    Input.parse_input_event(motion)
    Input.flush_buffered_events()
    panel.get_node("Roll/Bind").pressed.emit()
    motion.axis_value = -0.98
    panel._input(motion)
    if panel.profile.axes.Roll.axis != -1 or panel.waiting_for != "Roll":
        push_error("FPV_UI_TEST stationary low throttle stole another stick's binding")
        quit(1)
        return
    motion.axis = 0
    motion.axis_value = 0.8
    panel._input(motion)
    if panel.profile.axes.Roll.axis != 0:
        push_error("FPV_UI_TEST newly moved stick was not assigned")
        quit(1)
        return
    panel.get_node("Yaw/Bind").pressed.emit()
    panel._start_calibration()
    if panel.waiting_for != "":
        push_error("FPV_UI_TEST calibration must cancel pending rebinding")
        quit(1)
        return
    panel._observe_axis(3, -0.72)
    panel._observe_axis(3, 0.78)
    panel._finish_calibration()
    if not is_equal_approx(panel.profile.axes.Pitch.min, -0.72) or not is_equal_approx(panel.profile.axes.Pitch.max, 0.78):
        push_error("FPV_UI_TEST calibration did not record observed endpoints")
        quit(1)
        return
    var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(panel.settings_path))
    if not (saved is Dictionary) or saved.get("version") != 1 or not saved.profiles.has("test-device") or not is_equal_approx(saved.profiles["test-device"].axes.Pitch.max, 0.78):
        push_error("FPV_UI_TEST saved controller mapping was not persisted by GUID")
        quit(1)
        return
    var restored: Control = load("res://fpv_controls.gd").new()
    restored.settings_path = panel.settings_path
    root.add_child(restored)

    if restored.device_guid != "test-device" or restored.profile.axes.Pitch.axis != 3 or not restored.get_node("Pitch/Bind").text.begins_with("AXIS 3"):
        push_error("FPV_UI_TEST saved controller profile was not restored at startup")
        quit(1)
        return
    restored.queue_free()
    DirAccess.remove_absolute(ProjectSettings.globalize_path(panel.settings_path))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(panel.settings_path + ".bak"))
    panel.get_node("Airbrake").pressed.emit()
    motion.axis = 4
    motion.axis_value = -0.9
    panel._input(motion)
    if panel.waiting_for != "" or panel.profile.get("brake_axis", -1) != 4 or panel._controls_from_axes({4: -1.0}, false).w != 0.0 or not panel.brake_active:
        push_error("FPV_UI_TEST radio switch axis did not bind and apply airbrake")
        quit(1)
        return
    panel.get_node("Throttle/Bind").pressed.emit()
    var escape := InputEventKey.new()
    escape.keycode = KEY_ESCAPE
    escape.pressed = true
    panel._input(escape)
    if panel.waiting_for != "" or not panel.is_visible_in_tree():
        push_error("FPV_UI_TEST Escape must cancel capture without leaving setup")
        quit(1)
        return
    panel.get_node("Throttle/Bind").pressed.emit()
    panel._refresh_devices()
    if panel.active_device != -1 or panel.waiting_for != "" or panel.read_controls() != Vector4.ZERO:
        push_error("FPV_UI_TEST disconnect must cancel capture and neutralize input")
        quit(1)
        return
    var reset := panel.get_node_or_null("Reset") as Button
    if reset == null:
        push_error("FPV_UI_TEST no reset for conflicting controller bindings")
        quit(1)
        return
    reset.pressed.emit()
    if panel.profile.axes.Pitch.axis != -1 or panel.profile.get("brake_axis", -1) != -1:
        push_error("FPV_UI_TEST reset left stale bindings active")
        quit(1)
        return
    # Primary input method selection, persistence, pause-menu toggle, and mouse-hijack isolation.
    var input_opt := panel.get_node_or_null("InputMethodRow/InputMethod") as OptionButton
    if input_opt == null or input_opt.item_count < 2:
        push_error("FPV_UI_TEST missing primary input method selector in settings")
        quit(1)
        return
    panel.set_primary_input_method("controller", true)
    if panel.get_primary_input_method() != "controller" or scene.active_control_mode != 1 or input_opt.selected != 1:
        push_error("FPV_UI_TEST selecting controller primary input method did not update active_control_mode")
        quit(1)
        return
    var pause_toggle := scene.pause_menu.get_node_or_null("InputMethodToggle") as Button
    if pause_toggle == null or pause_toggle.text != "INPUT: CONTROLLER":
        push_error("FPV_UI_TEST pause menu input method toggle not synced to controller")
        quit(1)
        return
    var saved_method: Variant = JSON.parse_string(FileAccess.get_file_as_string(panel.settings_path))
    if not (saved_method is Dictionary) or saved_method.get("primary_input_method") != "controller":
        push_error("FPV_UI_TEST primary_input_method was not persisted to settings file")
        quit(1)
        return
    var restored_method: Control = load("res://fpv_controls.gd").new()
    restored_method.settings_path = panel.settings_path
    root.add_child(restored_method)
    if restored_method.get_primary_input_method() != "controller" or restored_method.input_method_option.selected != 1:
        push_error("FPV_UI_TEST primary_input_method was not restored on startup")
        quit(1)
        return
    restored_method.queue_free()
    # Stray mouse motion must not hijack active_control_mode when controller is primary.
    var stray_mouse := InputEventMouseMotion.new()
    stray_mouse.relative = Vector2(25.0, -15.0)
    scene.local_id = 1
    scene.menu.hide()
    scene._input(stray_mouse)
    if scene.active_control_mode != 1:
        push_error("FPV_UI_TEST stray mouse motion hijacked controller primary input mode")
        quit(1)
        return
    scene.local_id = 0
    scene.menu.show()
    # Pause-menu toggle switches back to Mouse & Keyboard cleanly.
    pause_toggle.pressed.emit()
    if panel.get_primary_input_method() != "mouse_keyboard" or scene.active_control_mode != 0 or pause_toggle.text != "INPUT: MOUSE & KEYBOARD":
        push_error("FPV_UI_TEST pause menu toggle did not switch back to mouse_keyboard")
        quit(1)
        return
    DirAccess.remove_absolute(ProjectSettings.globalize_path(panel.settings_path))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(panel.settings_path + ".bak"))
    panel.get_node("Back").pressed.emit()
    if panel.waiting_for != "":
        push_error("FPV_UI_TEST leaving setup must cancel pending stick capture")
        quit(1)
        return
    if not scene.menu.get_node("Actions").visible:
        push_error("FPV_UI_TEST cannot return to title")
        quit(1)
        return
    print("FPV_UI_TEST controller setup visible, bindable and escapable")
    quit(0)
