extends VBoxContainer

const ACTIONS := ["Pitch", "Roll", "Yaw", "Throttle"]
const EXTRA_ACTIONS := ["Boost", "FirePrimary", "FireSecondary", "Flares", "CycleWeapon", "Camera", "FreeLook", "Pause"]
const WIZARD_STEPS := ["Pitch", "Roll", "Yaw", "Throttle", "Airbrake", "Boost", "FirePrimary", "FireSecondary", "Flares", "CycleWeapon", "Camera", "FreeLook", "Pause"]
const DEADZONE := 0.06

const ACTION_LABELS := {
    "Pitch": "PITCH",
    "Roll": "ROLL",
    "Yaw": "YAW",
    "Throttle": "THROTTLE",
    "Airbrake": "AIRBRAKE",
    "Boost": "BOOST (AFTERBURNER)",
    "FirePrimary": "PRIMARY FIRE (CANNON)",
    "FireSecondary": "SECONDARY FIRE (MISSILE)",
    "Flares": "FLARES (COUNTERMEASURES)",
    "CycleWeapon": "CYCLE WEAPON",
    "Camera": "CYCLE CAMERA",
    "FreeLook": "FREE LOOK",
    "Pause": "PAUSE / MENU",
}


const INPUT_METHOD_MOUSE_KB := "mouse_keyboard"
const INPUT_METHOD_CONTROLLER := "controller"

signal back_requested
signal wizard_requested
signal input_method_changed(method: String)
signal kbm_keybinds_requested
signal video_settings_requested

var profile: Dictionary
var profiles: Dictionary = {}
var type_profiles: Dictionary = {}
var deferred_types: Dictionary = {}
var settings_path := "user://fpv_controls.json"
var primary_input_method: String = INPUT_METHOD_MOUSE_KB
var active_device := -1
var device_guid := ""
var device_type := ""
var waiting_for := ""
var bind_origin := {}
var last_seen_axis := {}
var calibrating := false
var observed := {}
var wizard_step := -1
var input_method_option: OptionButton
var device_list: OptionButton
var calibration_button: Button
var wizard_button: Button
var wizard_layer: ColorRect
var wizard_prompt: Label
var wizard_status: Label
var wizard_bar: HBoxContainer
var hint: Label


static func classify_device_type(device_name: String, guid: String = "") -> String:
    var key := (device_name + " " + guid).to_lower()
    for token in ["radiomaster", "zorro", "opentx", "edgetx", "frsky", "taranis", "boxer", "tx16", "tx12", "elrs", "betafpv", "jumper", " TBS ", "crossfire", "fpv"]:
        if token.strip_edges() in key:
            return "fpv_radio"
    for token in ["xbox", "xinput", "045e", "x-box"]:
        if token in key:
            return "xbox_pad"
    for token in ["dualsense", "dualshock", "playstation", "ps4", "ps5", "054c", "wireless controller"]:
        if token in key:
            return "playstation_pad"
    for token in ["nintendo", "pro controller", "joy-con", "057e"]:
        if token in key:
            return "switch_pad"
    for token in ["thrustmaster", "logitech extreme", "vkb", "virpil", "hotas", "saitek", "flight stick"]:
        if token in key:
            return "flight_stick"
    var slug := device_name.strip_edges().to_lower()
    return "generic:" + slug if not slug.is_empty() else ("guid:" + guid if not guid.is_empty() else "generic")


static func is_raw_stick_device_type(type_string: String) -> bool:
    return type_string in ["fpv_radio", "xbox_pad", "playstation_pad", "switch_pad", "flight_stick"] \
        or type_string.begins_with("generic") \
        or type_string.begins_with("guid")


func is_raw_stick_active() -> bool:
    if active_device < 0 or not Input.get_connected_joypads().has(active_device):
        return false
    var dtype := device_type if not device_type.is_empty() else classify_device_type(Input.get_joy_name(active_device), Input.get_joy_guid(active_device))
    return is_raw_stick_device_type(dtype)


func get_primary_input_method() -> String:
    return primary_input_method


func is_controller_primary() -> bool:
    return primary_input_method == INPUT_METHOD_CONTROLLER


func set_primary_input_method(method: String, save: bool = true) -> void:
    var normalized := INPUT_METHOD_CONTROLLER if method == INPUT_METHOD_CONTROLLER else INPUT_METHOD_MOUSE_KB
    if primary_input_method == normalized:
        if input_method_option:
            input_method_option.select(1 if normalized == INPUT_METHOD_CONTROLLER else 0)
        return
    primary_input_method = normalized
    if input_method_option:
        input_method_option.select(1 if normalized == INPUT_METHOD_CONTROLLER else 0)
    if save:
        _save_profile()
    input_method_changed.emit(primary_input_method)


func _on_input_method_selected(index: int) -> void:
    set_primary_input_method(INPUT_METHOD_CONTROLLER if index == 1 else INPUT_METHOD_MOUSE_KB, true)


func _default_profile() -> Dictionary:
    var axes := {}
    for action in ACTIONS:
        axes[action] = {"axis": -1, "invert": false, "min": -1.0, "center": 0.0, "max": 1.0}
    var buttons := {}
    for action in EXTRA_ACTIONS:
        buttons[action] = {"button": -1, "axis": -1, "direction": 1.0}
    return {"axes": axes, "radio_throttle": true, "brake_button": -1, "brake_axis": -1, "brake_direction": 1.0, "buttons": buttons}

func _normalize_profile(target: Dictionary) -> Dictionary:
    target.brake_button = int(target.get("brake_button", -1))
    target.brake_axis = int(target.get("brake_axis", -1))
    target.brake_direction = float(target.get("brake_direction", 1.0))
    for action in ACTIONS:
        target.axes[action].axis = int(target.axes[action].axis)
    var buttons: Dictionary = target.get("buttons", {}) if target.get("buttons") is Dictionary else {}
    for action in EXTRA_ACTIONS:
        var entry: Dictionary = buttons.get(action, {}) if buttons.get(action) is Dictionary else {}
        buttons[action] = {
            "button": int(entry.get("button", -1)),
            "axis": int(entry.get("axis", -1)),
            "direction": float(entry.get("direction", 1.0)) if absf(float(entry.get("direction", 1.0))) == 1.0 else 1.0,
        }
    target["buttons"] = buttons
    return target

func _ready() -> void:
    _load_profiles()
    profile = profiles.get(device_guid, _default_profile())


    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    offset_left = 28
    offset_top = 16
    offset_right = -28
    offset_bottom = -36
    add_theme_constant_override("separation", 5)

    var header_box := HBoxContainer.new()
    header_box.add_theme_constant_override("separation", 12)
    add_child(header_box)

    var title_vbox := VBoxContainer.new()
    title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    title_vbox.add_theme_constant_override("separation", 2)
    header_box.add_child(title_vbox)

    var eyebrow := Label.new()
    eyebrow.text = "FLIGHT TELEMETRY & JOYSTICK CALIBRATION"
    eyebrow.add_theme_font_size_override("font_size", 11)
    eyebrow.add_theme_color_override("font_color", Color("efc87f"))
    title_vbox.add_child(eyebrow)

    var title := Label.new()
    title.text = "SETTINGS  /  INPUT & CONTROLLER SETUP"
    title.add_theme_font_size_override("font_size", 22)
    title.add_theme_color_override("font_color", Color("fff9ed"))
    title_vbox.add_child(title)

    hint = Label.new()
    hint.text = "Select your primary input method below. For USB joysticks or FPV radios, connect and bind axes."
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    hint.add_theme_font_size_override("font_size", 12)
    hint.add_theme_color_override("font_color", Color("9ecad8"))
    title_vbox.add_child(hint)

    var method_row := HBoxContainer.new()
    method_row.name = "InputMethodRow"
    method_row.custom_minimum_size.y = 36
    method_row.add_theme_constant_override("separation", 12)
    add_child(method_row)
    var method_label := Label.new()
    method_label.text = "PRIMARY INPUT METHOD"
    method_label.custom_minimum_size.x = 185
    method_label.add_theme_font_size_override("font_size", 13)
    method_label.add_theme_color_override("font_color", Color("efc87f"))
    method_row.add_child(method_label)
    input_method_option = OptionButton.new()
    input_method_option.name = "InputMethod"
    input_method_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    input_method_option.custom_minimum_size.y = 34
    input_method_option.add_item("MOUSE & KEYBOARD (PRIMARY)", 0)
    input_method_option.add_item("CONTROLLER / JOYSTICK (PRIMARY)", 1)
    input_method_option.select(1 if primary_input_method == INPUT_METHOD_CONTROLLER else 0)
    input_method_option.item_selected.connect(_on_input_method_selected)
    method_row.add_child(input_method_option)

    var kbm_btn := Button.new()
    kbm_btn.name = "CustomizeKbmKeybinds"
    kbm_btn.text = "⌨  CUSTOMIZE KEYBOARD & MOUSE KEYBINDS"
    kbm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var tab_row := HBoxContainer.new()
    tab_row.name = "SettingsTabs"
    tab_row.add_theme_constant_override("separation", 8)
    add_child(tab_row)
    var tab_controls := Button.new()
    tab_controls.name = "TabControls"
    tab_controls.text = "● CONTROLS & INPUT"
    tab_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    tab_controls.custom_minimum_size.y = 34
    tab_controls.disabled = true
    tab_row.add_child(tab_controls)
    var tab_video := Button.new()
    tab_video.name = "TabVideo"
    tab_video.text = "VIDEO SETTINGS"
    tab_video.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    tab_video.custom_minimum_size.y = 34
    tab_video.pressed.connect(func(): video_settings_requested.emit())
    tab_row.add_child(tab_video)

    kbm_btn.custom_minimum_size.y = 34
    kbm_btn.pressed.connect(func(): kbm_keybinds_requested.emit())
    add_child(kbm_btn)

    device_list = OptionButton.new()
    device_list.fit_to_longest_item = false
    device_list.name = "Device"
    device_list.custom_minimum_size.y = 36
    device_list.item_selected.connect(_select_device)
    add_child(device_list)

    var sec_flight := Label.new()
    sec_flight.text = "PRIMARY FLIGHT AXES"
    sec_flight.add_theme_font_size_override("font_size", 13)
    sec_flight.add_theme_color_override("font_color", Color("efc87f"))
    add_child(sec_flight)

    for action in ACTIONS:
        var row := HBoxContainer.new()
        row.name = action
        row.custom_minimum_size.y = 30
        row.add_theme_constant_override("separation", 10)
        add_child(row)
        var label := Label.new()
        label.text = action.to_upper()
        label.custom_minimum_size.x = 95
        label.add_theme_font_size_override("font_size", 13)
        label.add_theme_color_override("font_color", Color("fff9ed"))
        row.add_child(label)
        var bind := Button.new()
        bind.name = "Bind"
        bind.text = "MOVE STICK TO BIND"
        bind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        bind.custom_minimum_size.y = 28
        bind.clip_text = true
        bind.pressed.connect(_begin_bind.bind(action))
        row.add_child(bind)
        var invert := CheckBox.new()
        invert.name = "Invert"
        invert.text = "Invert"
        invert.add_theme_font_size_override("font_size", 12)
        invert.toggled.connect(func(enabled: bool): profile.axes[action].invert = enabled; _save_profile())
        row.add_child(invert)
        var live := Label.new()
        live.name = "Live"
        live.text = "0.00"
        live.custom_minimum_size.x = 55
        live.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        live.add_theme_font_size_override("font_size", 12)
        live.add_theme_color_override("font_color", Color("70e0ff"))
        row.add_child(live)

    var radio := CheckBox.new()
    radio.name = "RadioThrottle"
    radio.text = "Radio throttle: low = engine off, high = full power (uncheck for spring-centered throttle)"
    radio.add_theme_font_size_override("font_size", 12)
    radio.button_pressed = true
    radio.toggled.connect(func(enabled: bool): profile.radio_throttle = enabled; _save_profile())
    add_child(radio)

    var sec_actions := Label.new()
    sec_actions.text = "COMBAT & FLIGHT CONTROLS"
    sec_actions.add_theme_font_size_override("font_size", 13)
    sec_actions.add_theme_color_override("font_color", Color("efc87f"))
    add_child(sec_actions)

    var brake := Button.new()
    brake.name = "Airbrake"
    brake.text = "AIRBRAKE SWITCH  /  CLICK TO BIND"
    brake.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    brake.custom_minimum_size.y = 30
    brake.clip_text = true
    brake.pressed.connect(_begin_bind.bind("Airbrake"))
    add_child(brake)

    var extras := GridContainer.new()
    extras.name = "Extras"
    extras.columns = 2
    extras.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    extras.add_theme_constant_override("h_separation", 10)
    extras.add_theme_constant_override("v_separation", 4)
    add_child(extras)
    for action in EXTRA_ACTIONS:
        var btn := Button.new()
        btn.name = action
        var lbl: String = ACTION_LABELS.get(action, action.to_upper())
        btn.text = "%s  /  CLICK TO BIND" % lbl
        btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        btn.custom_minimum_size.y = 30
        btn.clip_text = true
        btn.pressed.connect(_begin_bind.bind(action))
        extras.add_child(btn)

    var sec_wiz := Label.new()
    sec_wiz.text = "CALIBRATION & SETUP ACTIONS"
    sec_wiz.add_theme_font_size_override("font_size", 13)
    sec_wiz.add_theme_color_override("font_color", Color("efc87f"))
    add_child(sec_wiz)

    wizard_button = Button.new()
    wizard_button.name = "RunWizard"
    wizard_button.text = "★ RUN SETUP WIZARD (AUTO-DETECT ALL 13 BINDINGS)"
    wizard_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    wizard_button.custom_minimum_size.y = 34
    wizard_button.pressed.connect(start_wizard)
    add_child(wizard_button)

    calibration_button = Button.new()
    calibration_button.name = "Calibrate"
    calibration_button.text = "CALIBRATE  /  SWEEP ALL STICKS"
    calibration_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    calibration_button.custom_minimum_size.y = 30
    calibration_button.pressed.connect(func(): _finish_calibration() if calibrating else _start_calibration())
    add_child(calibration_button)

    var reset := Button.new()
    reset.name = "Reset"
    reset.text = "RESET THIS CONTROLLER"
    reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    reset.custom_minimum_size.y = 28
    reset.pressed.connect(func(): _cancel_setup(); last_seen_axis.clear(); profile = _default_profile(); _update_labels(); _save_profile())
    add_child(reset)

    var back := Button.new()
    back.name = "Back"
    back.text = "◀  BACK TO TITLE"
    back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    back.custom_minimum_size.y = 36
    back.pressed.connect(_back)
    add_child(back)
    wizard_layer = ColorRect.new()
    wizard_layer.name = "WizardLayer"
    wizard_layer.top_level = true
    wizard_layer.z_index = 20
    wizard_layer.color = Color(0.015, 0.045, 0.075, 0.96)
    wizard_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    wizard_layer.hide()
    add_child(wizard_layer)
    var wizard_box := VBoxContainer.new()
    wizard_box.name = "WizardBox"
    wizard_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    wizard_box.offset_left = -380
    wizard_box.offset_right = 380
    wizard_box.offset_top = -170
    wizard_box.offset_bottom = 170
    wizard_box.alignment = BoxContainer.ALIGNMENT_CENTER
    wizard_box.add_theme_constant_override("separation", 18)
    wizard_layer.add_child(wizard_box)
    var wizard_header := Label.new()
    wizard_header.name = "WizardTitle"
    wizard_header.text = "CONTROLLER SETUP WIZARD"
    wizard_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    wizard_header.add_theme_font_size_override("font_size", 28)
    wizard_header.add_theme_color_override("font_color", Color("fff9ed"))
    wizard_box.add_child(wizard_header)
    wizard_prompt = Label.new()
    wizard_prompt.name = "WizardPrompt"
    wizard_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    wizard_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    wizard_prompt.add_theme_font_size_override("font_size", 24)
    wizard_prompt.add_theme_color_override("font_color", Color("fff9ed"))
    wizard_box.add_child(wizard_prompt)
    wizard_status = Label.new()
    wizard_status.name = "WizardStatus"
    wizard_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    wizard_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    wizard_status.add_theme_font_size_override("font_size", 17)
    wizard_status.add_theme_color_override("font_color", Color("efd19a"))
    wizard_box.add_child(wizard_status)
    wizard_bar = HBoxContainer.new()
    wizard_bar.name = "WizardBar"
    wizard_bar.add_theme_constant_override("separation", 12)
    wizard_bar.hide()
    wizard_box.add_child(wizard_bar)
    var skip := Button.new()
    skip.name = "WizardSkip"
    skip.text = "SKIP THIS STEP"
    skip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    skip.pressed.connect(skip_wizard_step)
    wizard_bar.add_child(skip)
    var finish := Button.new()
    finish.name = "WizardFinish"
    finish.theme_type_variation = &"PrimaryMenuButton"
    finish.text = "FINISH"
    finish.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    finish.pressed.connect(finish_wizard)
    wizard_bar.add_child(finish)
    var defer := Button.new()
    defer.name = "WizardDefer"
    defer.text = "DEFER FOR NOW"
    defer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    defer.pressed.connect(defer_wizard)
    wizard_bar.add_child(defer)
    Input.joy_connection_changed.connect(func(_id: int, _connected: bool): _refresh_devices())
    _update_labels()
    _refresh_devices()

func _back() -> void:
    _cancel_setup()
    back_requested.emit()

func _set_wizard_mode(active: bool) -> void:
    for child in get_children():
        if child == wizard_layer:
            continue
        if child is CanvasItem:
            child.visible = not active
    if wizard_layer:
        wizard_layer.visible = active
        if active:
            wizard_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    if wizard_bar:
        wizard_bar.visible = active
        if active:
            focus_wizard_skip()

func focus_wizard_skip() -> bool:
    if not wizard_bar or not wizard_bar.is_visible_in_tree():
        return false
    var skip := wizard_bar.get_node("WizardSkip") as Button
    if skip.get_focus_mode_with_override() == Control.FOCUS_NONE:
        return false
    skip.grab_focus()
    return true

func _cancel_setup() -> void:
    waiting_for = ""
    bind_origin.clear()
    calibrating = false
    observed.clear()
    wizard_step = -1
    _set_wizard_mode(false)
    if calibration_button:
        calibration_button.text = "CALIBRATE  /  SWEEP ALL STICKS"

func _refresh_devices() -> void:
    _cancel_setup()
    device_list.clear()
    var selected := -1
    for id in Input.get_connected_joypads():
        var index := device_list.item_count
        device_list.add_item(Input.get_joy_name(id))
        device_list.set_item_metadata(index, id)
        if Input.get_joy_guid(id) == device_guid or (device_guid.is_empty() and selected == -1):
            selected = index
    # Saved GUID of a disconnected device must not lock the panel out: fall back to the first connected device.
    if selected < 0 and device_list.item_count > 0:
        selected = 0
    if selected < 0:
        active_device = -1

        device_list.add_item("NO CONTROLLER  /  CONNECT USB JOYSTICK")
        device_list.set_item_disabled(device_list.item_count - 1, true)
    else:
        device_list.select(selected)
        _select_device(selected)

func select_connected_device(id: int, device_name: String, guid: String) -> void:
    _cancel_setup()
    active_device = id
    device_guid = guid
    device_type = classify_device_type(device_name, guid)
    if profiles.has(guid):
        profile = _normalize_profile(profiles[guid].duplicate(true))
        _update_labels()
        _save_profile()
    elif type_profiles.has(device_type):
        profile = _normalize_profile(type_profiles[device_type].duplicate(true))
        _update_labels()
        _save_profile()
    else:
        profile = _default_profile()
        _update_labels()
        if not deferred_types.has(device_type):
            start_wizard()

func _select_device(index: int) -> void:
    if index < 0 or index >= device_list.item_count or device_list.is_item_disabled(index):
        return
    var id := int(device_list.get_item_metadata(index))
    select_connected_device(id, Input.get_joy_name(id), Input.get_joy_guid(id))

func _open_for_wizard() -> void:
    var p := get_parent()
    if p is Control and not p.visible:
        var menu_node := p.get_parent()
        if menu_node and menu_node.visible:
            for node_name in ["Actions", "Mast", "Footer"]:
                if menu_node.has_node(node_name):
                    menu_node.get_node(node_name).hide()
            p.show()
            for child in p.get_children():
                if child is VBoxContainer:
                    child.visible = child == self
    else:
        show()

func start_wizard() -> void:
    if active_device < 0:
        if hint:
            hint.text = "Select a connected controller first."
        return
    deferred_types.erase(device_type)
    wizard_step = 0
    _open_for_wizard()
    wizard_requested.emit()
    _advance_wizard(0)

func _advance_wizard(step: int) -> void:
    if step >= WIZARD_STEPS.size():
        finish_wizard()
        return
    _begin_bind(WIZARD_STEPS[step], step)

func skip_wizard_step() -> void:
    if wizard_step < 0:
        return
    _advance_wizard(wizard_step + 1)

func finish_wizard() -> void:
    var was_wizard := wizard_step >= 0
    _cancel_setup()
    if was_wizard:
        if hint:
            hint.text = "Controller wizard complete. Calibrate sticks if needed."
        _update_labels()
        _save_profile()

func defer_wizard() -> void:
    if not device_type.is_empty():
        deferred_types[device_type] = true
    _cancel_setup()
    if hint:
        hint.text = "Wizard deferred. Click any control below to bind manually."

func _begin_bind(action: String, step: int = -1) -> void:
    if active_device < 0:
        hint.text = "No joystick found. Connect the radio in USB Joystick mode."
        return
    _cancel_setup()
    wizard_step = step
    _set_wizard_mode(step >= 0)
    waiting_for = action
    bind_origin = last_seen_axis.duplicate()
    var dev_name := Input.get_joy_name(active_device)
    if dev_name.is_empty():
        dev_name = device_type if not device_type.is_empty() else "controller"
    var display_name: String = ACTION_LABELS.get(action, action.to_upper())
    if step >= 0:
        var prompt_text := "STEP %d OF %d — %s: move or press the control you want for %s" % [step + 1, WIZARD_STEPS.size(), display_name, display_name]
        hint.text = prompt_text
        if wizard_prompt:
            wizard_prompt.text = prompt_text
        if wizard_status:
            wizard_status.text = "Device: %s  ·  Press Esc to cancel" % dev_name
    else:
        hint.text = "Move or press the control for %s on %s now." % [display_name, dev_name]

func _axis_conflict(axis: int, for_action: String) -> String:
    for other in ACTIONS:
        if other != for_action and profile.axes[other].axis == axis:
            return other
    if for_action != "Airbrake" and int(profile.get("brake_axis", -1)) == axis:
        return "Airbrake"
    if profile.get("buttons") is Dictionary:
        for other in EXTRA_ACTIONS:
            if other != for_action and int(profile.buttons.get(other, {}).get("axis", -1)) == axis:
                return other
    return ""

func _input(event: InputEvent) -> void:
    if event is InputEventJoypadMotion:
        var previous: Variant = last_seen_axis.get(event.axis)
        last_seen_axis[event.axis] = event.axis_value
        if not waiting_for.is_empty() and not bind_origin.has(event.axis):
            var polled := Input.get_joy_axis(active_device, event.axis)
            bind_origin[event.axis] = float(previous) if previous != null else (event.axis_value if absf(event.axis_value) > 0.92 else polled)
    if not is_visible_in_tree() or focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED:
        return
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        if waiting_for.is_empty() and not calibrating and wizard_step < 0:
            _back()
        else:
            if wizard_step >= 0 and not device_type.is_empty():
                deferred_types[device_type] = true
            _cancel_setup()
            hint.text = "Capture cancelled. Your saved bindings are unchanged."
        get_viewport().set_input_as_handled()
        return
    if active_device < 0 or (waiting_for.is_empty() and event.device != active_device):
        return
    var step := wizard_step
    if event is InputEventJoypadMotion:
        if calibrating and event.device == active_device:
            _observe_axis(event.axis, event.axis_value)
        if waiting_for.is_empty() or absf(event.axis_value - float(bind_origin.get(event.axis, event.axis_value))) < 0.45:
            return
        var conflict := _axis_conflict(event.axis, waiting_for)
        if not conflict.is_empty():
            last_seen_axis[event.axis] = float(bind_origin.get(event.axis, 0.0))
            var msg := "Axis %d is already bound to %s. Move a different stick." % [event.axis, conflict]
            hint.text = msg
            if wizard_status:
                wizard_status.text = msg
            return
        if waiting_for == "Airbrake":
            if absf(event.axis_value) < 0.5:
                return
            profile.brake_axis = event.axis
            profile.brake_direction = signf(event.axis_value)
            profile.brake_button = -1
        elif waiting_for in EXTRA_ACTIONS:
            if absf(event.axis_value) < 0.5:
                return
            profile.buttons[waiting_for] = {"button": -1, "axis": event.axis, "direction": signf(event.axis_value)}
        else:
            profile.axes[waiting_for] = {"axis": event.axis, "invert": false, "min": -1.0, "center": 0.0, "max": 1.0}
        last_seen_axis[event.axis] = 0.0
        hint.text = "%s bound to axis %d. Calibrate after binding all axes." % [waiting_for, event.axis]
    elif event is InputEventJoypadButton and event.pressed and (waiting_for == "Airbrake" or waiting_for in EXTRA_ACTIONS):
        if waiting_for == "Airbrake":
            profile.brake_button = event.button_index
            profile.brake_axis = -1
        else:
            profile.buttons[waiting_for] = {"button": event.button_index, "axis": -1, "direction": 1.0}
        hint.text = "%s bound to button %d." % [waiting_for, event.button_index]
    else:
        return
    waiting_for = ""
    # Flight reads this calibrated profile directly.
    _update_labels()
    _save_profile()
    if step >= 0:
        _advance_wizard(step + 1)
    if get_viewport():
        get_viewport().set_input_as_handled()

func _start_calibration() -> void:
    if active_device < 0:
        hint.text = "Select a connected controller first."
        return
    _cancel_setup()
    calibrating = true
    calibration_button.text = "FINISH  /  CENTER STICKS FIRST"
    hint.text = "Sweep every bound stick to both ends, return pitch/roll/yaw to center, then Finish."

func _observe_axis(axis: int, value: float) -> void:
    last_seen_axis[axis] = value
    if not calibrating:
        return
    if not observed.has(axis):
        observed[axis] = {"min": value, "max": value}
    observed[axis].min = minf(observed[axis].min, value)
    observed[axis].max = maxf(observed[axis].max, value)

func _finish_calibration() -> void:
    calibrating = false
    calibration_button.text = "CALIBRATE  /  SWEEP ALL STICKS"
    for action in ACTIONS:
        var binding: Dictionary = profile.axes[action]
        var axis: int = binding.axis
        if axis < 0 or not observed.has(axis) or observed[axis].max - observed[axis].min < 0.3:
            continue
        binding.min = observed[axis].min
        binding.max = observed[axis].max
        binding.center = clampf(Input.get_joy_axis(active_device, axis), binding.min, binding.max)
    hint.text = "Calibration complete. Re-center sticks if they drift; throttle mode is adjustable."
    _save_profile()

func _valid_profile(candidate: Variant) -> bool:
    if not (candidate is Dictionary) or not (candidate.get("axes") is Dictionary) or not (candidate.get("radio_throttle") is bool) or not (candidate.get("brake_button") is float or candidate.get("brake_button") is int):
        return false
    if not is_finite(float(candidate.brake_button)) or candidate.brake_button < -1 or candidate.brake_button > 63 or candidate.brake_button != floorf(candidate.brake_button):
        return false
    var brake_axis: Variant = candidate.get("brake_axis", -1)
    var direction: Variant = candidate.get("brake_direction", 1.0)
    if not (brake_axis is float or brake_axis is int) or not is_finite(float(brake_axis)) or brake_axis < -1 or brake_axis > 31 or brake_axis != floorf(brake_axis):
        return false
    if not (direction is float or direction is int) or not is_finite(float(direction)) or absf(float(direction)) != 1.0:
        return false
    for action in ACTIONS:
        var binding: Variant = candidate.axes.get(action)
        if not (binding is Dictionary) or not (binding.get("axis") is float or binding.get("axis") is int) or not (binding.get("invert") is bool):
            return false
        if not is_finite(float(binding.axis)) or binding.axis < -1 or binding.axis > 31 or binding.axis != floorf(binding.axis):
            return false
        for field in ["min", "center", "max"]:
            if not (binding.get(field) is float or binding.get(field) is int) or not is_finite(float(binding[field])) or absf(float(binding[field])) > 1.5:
                return false
        if binding.max - binding.min < 0.2 or binding.center < binding.min or binding.center > binding.max:
            return false
    if candidate.has("buttons"):
        if not (candidate.buttons is Dictionary):
            return false
        for action in candidate.buttons:
            var btn: Variant = candidate.buttons[action]
            if not (btn is Dictionary):
                return false
            var b: Variant = btn.get("button", -1)
            var a: Variant = btn.get("axis", -1)
            var d: Variant = btn.get("direction", 1.0)
            if not (b is float or b is int) or not is_finite(float(b)) or b < -1 or b > 63 or b != floorf(b):
                return false
            if not (a is float or a is int) or not is_finite(float(a)) or a < -1 or a > 31 or a != floorf(a):
                return false
            if not (d is float or d is int) or not is_finite(float(d)) or absf(float(d)) != 1.0:
                return false
    return true

func _load_profiles() -> void:
    for path in [settings_path, settings_path + ".bak"]:
        var file := FileAccess.open(path, FileAccess.READ)
        if file == null or file.get_length() > 16384:
            continue
        var data: Variant = JSON.parse_string(file.get_as_text())
        if not (data is Dictionary) or data.get("version") != 1 or not (data.get("profiles") is Dictionary):
            continue
        for guid in data.profiles:
            if guid is String and not guid.is_empty() and _valid_profile(data.profiles[guid]):
                profiles[guid] = _normalize_profile(data.profiles[guid])
        if data.get("type_profiles") is Dictionary:
            for t in data.type_profiles:
                if t is String and not t.is_empty() and _valid_profile(data.type_profiles[t]):
                    type_profiles[t] = _normalize_profile(data.type_profiles[t])
        if data.get("primary_input_method") is String:
            var saved_method: String = data.primary_input_method
            if saved_method == INPUT_METHOD_CONTROLLER or saved_method == INPUT_METHOD_MOUSE_KB:
                primary_input_method = saved_method
        if data.get("selected_type") is String:
            device_type = data.selected_type
        if data.get("selected") is String:
            device_guid = data.selected
            if profiles.has(device_guid):
                profile = _normalize_profile(profiles[device_guid].duplicate(true))
            elif not device_type.is_empty() and type_profiles.has(device_type):
                profile = _normalize_profile(type_profiles[device_type].duplicate(true))
            else:
                profile = _default_profile()
        return

func _save_profile() -> void:
    _normalize_profile(profile)
    if not device_guid.is_empty():
        profiles[device_guid] = profile.duplicate(true)
    if not device_type.is_empty():
        type_profiles[device_type] = profile.duplicate(true)
    var payload := JSON.stringify({
        "version": 1,
        "primary_input_method": primary_input_method,
        "selected": device_guid,
        "selected_type": device_type,
        "profiles": profiles,
        "type_profiles": type_profiles,
    })
    var file := FileAccess.open(settings_path, FileAccess.WRITE)
    if file == null:
        hint.text = "Controller settings could not be saved."
        return
    file.store_string(payload)
    file.close()
    var bak := FileAccess.open(settings_path + ".bak", FileAccess.WRITE)
    if bak != null:
        bak.store_string(payload)
        bak.close()

func _process(_delta: float) -> void:
    if not is_visible_in_tree() or active_device < 0:
        return
    if not Input.get_connected_joypads().has(active_device):
        return
    for action in ACTIONS:
        var axis: int = profile.axes[action].axis
        if axis < 0:
            continue
        var raw := Input.get_joy_axis(active_device, axis)
        last_seen_axis[axis] = raw
        if calibrating:
            _observe_axis(axis, raw)
        get_node(action + "/Live").text = "%.2f" % _axis_value(action, raw)


func _update_labels() -> void:
    _normalize_profile(profile)
    for action in ACTIONS:
        var row := get_node_or_null(action)
        if row == null:
            continue
        var axis: int = profile.axes[action].axis
        row.get_node("Bind").text = "AXIS %d  /  REBIND" % axis if axis >= 0 else "MOVE STICK TO BIND"
        row.get_node("Invert").set_pressed_no_signal(profile.axes[action].invert)
    if has_node("RadioThrottle"):
        get_node("RadioThrottle").set_pressed_no_signal(profile.radio_throttle)
    if has_node("Airbrake"):
        get_node("Airbrake").text = "AIRBRAKE  /  BUTTON %d" % profile.brake_button if profile.brake_button >= 0 else "AIRBRAKE SWITCH  /  CLICK TO BIND"
        if profile.get("brake_axis", -1) >= 0:
            get_node("Airbrake").text = "AIRBRAKE  /  AXIS %d %s" % [profile.brake_axis, "+" if profile.brake_direction > 0 else "−"]
    for action in EXTRA_ACTIONS:
        var btn := get_node_or_null("Extras/" + action) as Button
        if btn == null:
            continue
        var lbl: String = ACTION_LABELS.get(action, action.to_upper())
        var entry: Dictionary = profile.buttons.get(action, {"button": -1, "axis": -1, "direction": 1.0})
        if int(entry.get("button", -1)) >= 0:
            btn.text = "%s  /  BUTTON %d" % [lbl, int(entry.button)]
        elif int(entry.get("axis", -1)) >= 0:
            btn.text = "%s  /  AXIS %d %s" % [lbl, int(entry.axis), "+" if float(entry.get("direction", 1.0)) > 0 else "−"]
        else:
            btn.text = "%s  /  CLICK TO BIND" % lbl

func is_action_active(action: String, raw_axes: Dictionary = {}) -> bool:
    if not (profile.get("buttons") is Dictionary) or not profile.buttons.has(action):
        return false
    var entry: Dictionary = profile.buttons[action]
    var btn := int(entry.get("button", -1))
    var axis := int(entry.get("axis", -1))
    var dir := float(entry.get("direction", 1.0))
    if btn >= 0 and active_device >= 0 and Input.get_connected_joypads().has(active_device) and Input.is_joy_button_pressed(active_device, btn):
        return true
    if axis >= 0:
        var val: float = float(raw_axes[axis]) if raw_axes.has(axis) else (Input.get_joy_axis(active_device, axis) if active_device >= 0 and Input.get_connected_joypads().has(active_device) else 0.0)
        if val * dir > 0.5:
            return true
    return false


func _axis_value(action: String, raw: float) -> float:
    var binding: Dictionary = profile.axes[action]
    var low: float = binding.min
    var high: float = binding.max
    var center: float = binding.center
    if high - low < 0.2 or center < low or center > high:
        return 0.0
    if action == "Throttle" and profile.radio_throttle:
        var throttle := clampf((raw - low) / (high - low), 0.0, 1.0)
        if binding.invert:
            throttle = 1.0 - throttle
        return clampf((throttle - DEADZONE) / (1.0 - DEADZONE), 0.0, 1.0)
    var value := clampf((raw - center) / maxf(high - center if raw >= center else center - low, 0.01), -1.0, 1.0)
    if binding.invert:
        value = -value
    return signf(value) * clampf((absf(value) - DEADZONE) / (1.0 - DEADZONE), 0.0, 1.0)

var brake_active := false

func _controls_from_axes(raw_axes: Dictionary, brake_pressed: bool) -> Vector4:
    var values := {}
    for action in ACTIONS:
        var axis: int = profile.axes.get(action, {}).get("axis", -1)
        values[action] = _axis_value(action, float(raw_axes.get(axis, 0.0))) if axis >= 0 else 0.0
    var switch_brake := float(raw_axes.get(profile.get("brake_axis", -1), 0.0)) * float(profile.get("brake_direction", 1.0)) > 0.5
    brake_active = brake_pressed or switch_brake
    var power: float = values.Throttle if profile.radio_throttle else (values.Throttle + 1.0) * 0.5
    return Vector4(values.Pitch, values.Roll, values.Yaw, power)

func read_controls() -> Vector4:
    if active_device < 0 or not Input.get_connected_joypads().has(active_device):
        brake_active = false
        return Vector4.ZERO
    var raw_axes := {}
    for action in ACTIONS:
        var axis: int = profile.axes[action].axis
        if axis >= 0:
            raw_axes[axis] = Input.get_joy_axis(active_device, axis)
    var brake: bool = profile.brake_button >= 0 and Input.is_joy_button_pressed(active_device, profile.brake_button)
    if profile.get("brake_axis", -1) >= 0:
        raw_axes[int(profile.brake_axis)] = Input.get_joy_axis(active_device, int(profile.brake_axis))
    return _controls_from_axes(raw_axes, brake)
