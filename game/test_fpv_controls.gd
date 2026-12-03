extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _check(ok: bool, detail: String) -> bool:
    if not ok:
        push_error("FPV_TEST " + detail)
        quit(1)
    return ok

func _test() -> void:
    var script: GDScript = load("res://fpv_controls.gd")
    if not _check(script != null and script.can_instantiate(), "missing or invalid configurable controller input"):
        return
    var controls: Control = script.new()
    controls.profile = {"axes": {"Pitch": {"axis": 0, "min": -0.8, "center": 0.1, "max": 0.9, "invert": false}, "Throttle": {"axis": 1, "min": -0.8, "center": 0.1, "max": 0.9, "invert": false}}, "radio_throttle": true, "brake_button": -1}
    if not _check(controls._axis_value("Pitch", 0.1) == 0.0 and controls._axis_value("Pitch", 0.9) == 1.0 and controls._axis_value("Pitch", -0.8) == -1.0, "center and endpoint calibration"):
        return
    if not _check(controls._axis_value("Throttle", -0.8) == 0.0 and controls._axis_value("Throttle", 0.9) == 1.0, "radio throttle zero at low stick"):
        return
    controls.profile.radio_throttle = false
    if not _check(controls._axis_value("Throttle", -0.8) == -1.0 and controls._axis_value("Throttle", 0.1) == 0.0, "centered throttle includes airbrake"):
        return
    controls.profile.axes.Pitch.invert = true
    if not _check(controls._axis_value("Pitch", 0.9) == -1.0, "inverted mapped axis"):
        return
    if not _check(controls.has_method("_controls_from_axes"), "missing mapped control sampling"):
        return
    var flight: Vector4 = controls._controls_from_axes({0: 0.9, 1: 0.9}, false)
    if not _check(flight.x == -1.0 and flight.w == 1.0, "mapped analog flight axes"):
        return
    var braking: Vector4 = controls._controls_from_axes({0: 0.9, 1: 0.9}, true)
    if not _check(braking.w == 1.0 and controls.brake_active, "mapped airbrake is independent of throttle"):
        return
    var candidate: Dictionary = controls._default_profile()
    if not _check(controls._valid_profile(candidate), "default profile must be loadable"):
        return
    candidate.brake_axis = "bad"
    if not _check(not controls._valid_profile(candidate), "reject malformed switch axis from saved file"):
        return
    candidate.brake_axis = 2
    candidate.brake_direction = 0.0
    if not _check(not controls._valid_profile(candidate), "reject invalid switch direction from saved file"):
        return

    controls.settings_path = "user://test-fpv-controls-unit.json"
    DirAccess.remove_absolute(ProjectSettings.globalize_path(controls.settings_path))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(controls.settings_path + ".bak"))
    root.add_child(controls)
    controls.show()

    # Wizard triggers on first-seen controller type and has no Xbox preset auto-applied.
    controls.select_connected_device(7, "Xbox Wireless Controller", "045e-xbox-pad-1")
    if not _check(controls.device_type == "xbox_pad" and controls.wizard_step == 0 and controls.waiting_for == "Pitch", "wizard must trigger on first-seen controller type"):
        return
    if not _check(controls.profile.axes.Pitch.axis == -1 and controls.profile.axes.Throttle.axis == -1, "no default Xbox preset mapping may be auto-applied"):
        return
    var wizard_layer := controls.get_node_or_null("WizardLayer") as Control
    if not _check(wizard_layer != null and wizard_layer.visible and wizard_layer.top_level and wizard_layer.get_global_rect().size == root.get_visible_rect().size, "wizard must open a full-screen layer covering the window"):
        return
    if not _check(not controls.get_node("Pitch").visible and not controls.get_node("Calibrate").visible and not controls.get_node("Back").visible, "normal setup rows must be hidden while full-screen wizard is active"):
        return
    if not _check(controls.wizard_prompt != null and controls.wizard_prompt.text.begins_with("STEP 1 OF 13 — PITCH"), "wizard step 1 prompt text"):
        return

    # Stationary extreme axis (e.g. throttle sitting at -1) must not steal wizard/bind capture.
    var stationary := InputEventJoypadMotion.new()
    stationary.device = 7
    stationary.axis = 1
    stationary.axis_value = -1.0
    controls._input(stationary)
    stationary.axis_value = -0.97
    controls._input(stationary)
    if not _check(controls.profile.axes.Pitch.axis == -1 and controls.waiting_for == "Pitch", "stationary extreme axis must not steal bind"):
        return

    # Bind Pitch via motion event (even from a re-enumerated device id), verify duplicate axis rejection, then skip Roll, then finish wizard early.
    var move_pitch := InputEventJoypadMotion.new()
    move_pitch.device = 9
    move_pitch.axis = 3
    move_pitch.axis_value = 0.85
    controls._input(move_pitch)
    if not _check(controls.profile.axes.Pitch.axis == 3 and controls.wizard_step == 1 and controls.waiting_for == "Roll", "wizard advances to Roll after binding Pitch"):
        return
    # Duplicate axis already bound to Pitch must show conflict and let player retry Roll.
    controls._input(move_pitch)
    if not _check(controls.wizard_step == 1 and controls.waiting_for == "Roll" and controls.profile.axes.Roll.axis == -1 and "already bound to Pitch" in controls.wizard_status.text, "duplicate axis must show conflict and not steal bind"):
        return
    controls.skip_wizard_step()
    if not _check(controls.wizard_step == 2 and controls.waiting_for == "Yaw" and controls.wizard_prompt.text.begins_with("STEP 3 OF 13 — YAW"), "skip_wizard_step advances without binding"):
        return
    controls.finish_wizard()
    if not _check(controls.wizard_step == -1 and controls.waiting_for == "" and not wizard_layer.visible and controls.get_node("Pitch").visible and controls.get_node("Back").visible, "finish_wizard exits wizard cleanly to setup screen"):
        return

    # Switch to a new controller type (FPV radio): wizard triggers for the new type.
    controls.select_connected_device(8, "RadioMaster Zorro OpenTX", "radiomaster-zorro-1")
    if not _check(controls.device_type == "fpv_radio" and controls.wizard_step == 0 and controls.waiting_for == "Pitch" and wizard_layer.visible, "wizard triggers on newly seen FPV radio type"):
        return
    var move_radio := InputEventJoypadMotion.new()
    move_radio.device = 8
    move_radio.axis = 2
    move_radio.axis_value = -0.9
    controls._input(move_radio)
    controls.finish_wizard()
    if not _check(controls.profile.axes.Pitch.axis == 2, "FPV radio Pitch bound to axis 2"):
        return

    # Switch back to another unit of the known Xbox type (different GUID): restores xbox_pad profile without re-running wizard.
    controls.select_connected_device(10, "Xbox One XInput Controller", "045e-xbox-pad-2")
    if not _check(controls.device_type == "xbox_pad" and controls.wizard_step == -1 and controls.profile.axes.Pitch.axis == 3, "switching back to known controller type restores its per-type profile"):
        return

    # Switch back to another unit of the known FPV radio type: restores fpv_radio profile.
    controls.select_connected_device(11, "EdgeTX Boxer FPV Radio", "edgetx-boxer-2")
    if not _check(controls.device_type == "fpv_radio" and controls.wizard_step == -1 and controls.profile.axes.Pitch.axis == 2, "switching to another FPV radio restores fpv_radio profile"):
        return

    # Manually launch setup wizard via RunWizard button and walk through all 13 steps capturing a real bind per step.
    controls.get_node("Reset").pressed.emit()
    var run_btn := controls.get_node_or_null("RunWizard") as Button
    if not _check(run_btn != null, "missing RUN SETUP WIZARD button on setup screen"):
        return
    run_btn.pressed.emit()
    if not _check(controls.wizard_step == 0 and wizard_layer.visible and not controls.get_node("Pitch").visible, "RUN SETUP WIZARD button must open full-screen wizard"):
        return
    for i in controls.WIZARD_STEPS.size():
        var expected_action: String = controls.WIZARD_STEPS[i]
        if not _check(controls.wizard_step == i and controls.waiting_for == expected_action and wizard_layer.visible, "wizard step %d (%s) active" % [i, expected_action]):
            return
        if i < 5:
            var ev_axis := InputEventJoypadMotion.new()
            ev_axis.device = 11
            ev_axis.axis = i
            ev_axis.axis_value = 0.85
            controls._input(ev_axis)
        else:
            var ev_btn := InputEventJoypadButton.new()
            ev_btn.device = 11
            ev_btn.button_index = i - 5
            ev_btn.pressed = true
            controls._input(ev_btn)
    if not _check(controls.wizard_step == -1 and controls.waiting_for == "" and not wizard_layer.visible and controls.get_node("Pitch").visible, "completing all 13 wizard steps must exit cleanly to setup screen"):
        return
    if not _check(controls.profile.axes.Pitch.axis == 0 and controls.profile.axes.Roll.axis == 1 and controls.profile.axes.Yaw.axis == 2 and controls.profile.axes.Throttle.axis == 3 and controls.profile.brake_axis == 4 and controls.profile.buttons.Boost.button == 0 and controls.profile.buttons.FirePrimary.button == 1 and controls.profile.buttons.FireSecondary.button == 2 and controls.profile.buttons.Flares.button == 3 and controls.profile.buttons.CycleWeapon.button == 4 and controls.profile.buttons.Camera.button == 5 and controls.profile.buttons.FreeLook.button == 6 and controls.profile.buttons.Pause.button == 7, "all 13 wizard steps must persist captured bindings"):
        return

    # Verify combat action axis binding (e.g. analog trigger / radio switch)
    controls._begin_bind("FirePrimary")
    var trigger_motion := InputEventJoypadMotion.new()
    trigger_motion.device = 11
    trigger_motion.axis = 5
    trigger_motion.axis_value = 0.9
    controls._input(trigger_motion)
    if not _check(controls.profile.buttons.FirePrimary.axis == 5 and controls.is_action_active("FirePrimary", {5: 0.9}) and not controls.is_action_active("FirePrimary", {5: 0.1}), "combat action bindable to analog axis/trigger"):
        return

    DirAccess.remove_absolute(ProjectSettings.globalize_path(controls.settings_path))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(controls.settings_path + ".bak"))
    controls.free()
    print("FPV_TEST calibration, radio/centered throttle and inversion passed")
    quit(0)
