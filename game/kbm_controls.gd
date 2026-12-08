extends VBoxContainer

signal back_requested
signal bindings_changed

const SETTINGS_PATH := "user://kbm_keybinds.json"

const SECTIONS := [
	{
		"title": "FLIGHT & THROTTLE",
		"actions": ["ThrottleUp", "ThrottleDown", "Boost", "Airbrake", "Gear", "PitchUp", "PitchDown", "RollLeft", "RollRight", "YawLeft", "YawRight"],
	},
	{
		"title": "WEAPONS & COMBAT",
		"actions": ["FirePrimary", "FireSecondary", "Reload", "Flares", "WeaponGuns", "WeaponMissiles", "CycleWeapon"],
	},
	{
		"title": "CAMERA & HUD",
		"actions": ["Camera", "BomberView", "FreeLook", "Scoreboard"],
	},
	{
		"title": "WSO / CO-PILOT & TGP",
		"actions": ["WsoTgpView", "WsoFlir", "WsoLaser", "WsoPredator", "WsoExitFpv", "WsoDetach"],
	},
]

const ACTION_LABELS := {
	"ThrottleUp": "THROTTLE UP",
	"ThrottleDown": "THROTTLE DOWN",
	"Boost": "BOOST (AFTERBURNER)",
	"Airbrake": "AIRBRAKE",
	"Gear": "LANDING GEAR",
	"PitchUp": "PITCH UP",
	"PitchDown": "PITCH DOWN",
	"RollLeft": "ROLL LEFT",
	"RollRight": "ROLL RIGHT",
	"YawLeft": "YAW LEFT",
	"YawRight": "YAW RIGHT",
	"FirePrimary": "FIRE PRIMARY (GUNS / CANNONS / WSO POD)",
	"FireSecondary": "FIRE SECONDARY (MISSILES)",
	"Reload": "RELOAD PRIMARY (REALISM)",
	"Flares": "DEPLOY FLARES (PILOT / WSO)",
	"WeaponGuns": "SELECT PRIMARY WEAPON / WSO LASER AGM",
	"WeaponCannons": "SELECT PRIMARY WEAPON (ALT)",
	"WeaponMissiles": "SELECT MISSILES / WSO A2A POD",
	"CycleWeapon": "CYCLE WEAPON",
	"Camera": "TOGGLE COCKPIT / CHASE VIEW",
	"BomberView": "BOMBER VIEW (BOMBSIGHT)",
	"FreeLook": "FREE LOOK (HOLD)",
	"Scoreboard": "SCOREBOARD",
	"WsoTgpView": "WSO: TOGGLE REAR COCKPIT / BELLY TGP",
	"WsoFlir": "WSO: CYCLE FLIR (EO-TV / WHOT / NVG)",
	"WsoLaser": "WSO: TOGGLE LASER DESIGNATION (2X LOCK)",
	"WsoPredator": "WSO: SELECT PREDATOR FPV MISSILE",
	"WsoExitFpv": "WSO: EXIT PREDATOR FPV CAMERA",
	"WsoDetach": "WSO: DETACH TO SOLO (ON DEATH / AIRSTRIP)",
}

const DEFAULT_BINDINGS := {
	"ThrottleUp": {"kind": "key", "code": KEY_R},
	"ThrottleDown": {"kind": "key", "code": KEY_C},
	"Boost": {"kind": "key", "code": KEY_SHIFT},
	"Airbrake": {"kind": "key", "code": KEY_CTRL},
	"Gear": {"kind": "key", "code": KEY_G},
	"PitchUp": {"kind": "key", "code": KEY_S},
	"PitchDown": {"kind": "key", "code": KEY_W},
	"RollLeft": {"kind": "key", "code": KEY_A},
	"RollRight": {"kind": "key", "code": KEY_D},
	"YawLeft": {"kind": "key", "code": KEY_Q},
	"YawRight": {"kind": "key", "code": KEY_E},
	"FirePrimary": {"kind": "mouse", "code": MOUSE_BUTTON_LEFT},
	"FireSecondary": {"kind": "mouse", "code": MOUSE_BUTTON_RIGHT},
	"Reload": {"kind": "key", "code": KEY_T},
	"Flares": {"kind": "key", "code": KEY_X},
	"WeaponGuns": {"kind": "key", "code": KEY_1},
	"WeaponCannons": {"kind": "key", "code": KEY_1},
	"WeaponMissiles": {"kind": "key", "code": KEY_2},
	"CycleWeapon": {"kind": "key", "code": KEY_F},
	"Camera": {"kind": "key", "code": KEY_V},
	"BomberView": {"kind": "key", "code": KEY_B},
	"FreeLook": {"kind": "key", "code": KEY_ALT},
	"Scoreboard": {"kind": "key", "code": KEY_TAB},
	"WsoTgpView": {"kind": "key", "code": KEY_V},
	"WsoFlir": {"kind": "key", "code": KEY_T},
	"WsoLaser": {"kind": "mouse", "code": MOUSE_BUTTON_RIGHT},
	"WsoPredator": {"kind": "key", "code": KEY_3},
	"WsoExitFpv": {"kind": "key", "code": KEY_E},
	"WsoDetach": {"kind": "key", "code": KEY_B},
}

var settings_path: String = SETTINGS_PATH
var bindings: Dictionary = {}
var mouse_aim_sensitivity: float = 1.0
var mouse_look_sensitivity: float = 1.0
var mouse_invert_y: bool = false
var mouse_roll_enabled: bool = false
var waiting_for: String = ""
var _action_buttons: Dictionary = {}
var _hint_label: Label
var _aim_sens_slider: HSlider
var _aim_sens_val: Label
var _look_sens_slider: HSlider
var _look_sens_val: Label
var _invert_y_check: CheckButton
var _mouse_roll_check: CheckButton

func _ready() -> void:
	bindings = _default_bindings()
	_load_bindings()
	_build_ui()
	_refresh_labels()

func _default_bindings() -> Dictionary:
	var out := {}
	for action in DEFAULT_BINDINGS:
		out[action] = DEFAULT_BINDINGS[action].duplicate()
	return out

func is_waiting_for_bind() -> bool:
	return not waiting_for.is_empty()

func cancel_rebind() -> void:
	waiting_for = ""
	if _hint_label:
		_hint_label.text = "Click any action to rebind to a keyboard key or mouse button. Press ESC to cancel."
	_refresh_labels()

func is_action_pressed(action: String) -> bool:
	if not bindings.has(action):
		return false
	var b: Dictionary = bindings[action]
	var kind: String = str(b.get("kind", "key"))
	var code: int = int(b.get("code", 0))
	if code <= 0:
		return false
	if kind == "mouse":
		return Input.is_mouse_button_pressed(code as MouseButton)
	return Input.is_key_pressed(code as Key)

func matches_event(action: String, event: InputEvent) -> bool:
	if not bindings.has(action):
		return false
	var b: Dictionary = bindings[action]
	var kind: String = str(b.get("kind", "key"))
	var code: int = int(b.get("code", 0))
	if code <= 0:
		return false
	if kind == "mouse" and event is InputEventMouseButton:
		return int(event.button_index) == code
	if kind == "key" and event is InputEventKey:
		return int(event.keycode) == code
	return false

func set_binding(action: String, kind: String, code: int, save: bool = true) -> void:
	if not DEFAULT_BINDINGS.has(action) or code <= 0:
		return
	var norm_kind := "mouse" if kind == "mouse" else "key"
	# Clear duplicate binding on any other action to avoid accidental conflicts
	for other in bindings:
		if other != action:
			var ob: Dictionary = bindings[other]
			if str(ob.get("kind", "")) == norm_kind and int(ob.get("code", 0)) == code:
				bindings[other] = {"kind": "key", "code": 0}
	bindings[action] = {"kind": norm_kind, "code": code}
	if save:
		_save_bindings()
	_refresh_labels()
	bindings_changed.emit()

func reset_defaults(save: bool = true) -> void:
	waiting_for = ""
	bindings = _default_bindings()
	mouse_aim_sensitivity = 1.0
	mouse_look_sensitivity = 1.0
	mouse_invert_y = false
	mouse_roll_enabled = false
	if save:
		_save_bindings()
	_refresh_labels()
	if _hint_label:
		_hint_label.text = "All keyboard & mouse bindings restored to defaults."
	bindings_changed.emit()

static func format_code(kind: String, code: int) -> String:
	if code <= 0:
		return "UNBOUND"
	if kind == "mouse":
		match code:
			MOUSE_BUTTON_LEFT: return "LMB"
			MOUSE_BUTTON_RIGHT: return "RMB"
			MOUSE_BUTTON_MIDDLE: return "MMB"
			MOUSE_BUTTON_WHEEL_UP: return "WHEEL UP"
			MOUSE_BUTTON_WHEEL_DOWN: return "WHEEL DOWN"
			MOUSE_BUTTON_XBUTTON1: return "MOUSE 4"
			MOUSE_BUTTON_XBUTTON2: return "MOUSE 5"
			_: return "MOUSE %d" % code
	match code:
		KEY_SHIFT: return "SHIFT"
		KEY_CTRL: return "CTRL"
		KEY_ALT: return "ALT"
		KEY_SPACE: return "SPACE"
		KEY_TAB: return "TAB"
		KEY_ENTER: return "ENTER"
		KEY_BACKSPACE: return "BACKSPACE"
		_:
			var kstr := OS.get_keycode_string(code as Key)
			return kstr.to_upper() if not kstr.is_empty() else "KEY %d" % code

func format_binding(action: String) -> String:
	if not bindings.has(action):
		return "UNBOUND"
	var b: Dictionary = bindings[action]
	return format_code(str(b.get("kind", "key")), int(b.get("code", 0)))

func _build_ui() -> void:
	add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = "KEYBOARD & MOUSE KEYBINDS"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("fff9ed"))
	add_child(title)

	_hint_label = Label.new()
	_hint_label.text = "Click any action to rebind to a keyboard key or mouse button. Press ESC to cancel."
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color("d8cab4"))
	add_child(_hint_label)

	var scroll := ScrollContainer.new()
	scroll.name = "KeybindScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(560, 380)
	add_child(scroll)

	var list := VBoxContainer.new()
	list.name = "KeybindList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	# Mouse Aim & Free-Look Sensitivity + Invert Y-Axis
	var mouse_hdr := Label.new()
	mouse_hdr.text = "MOUSE AIM & CAMERA"
	mouse_hdr.add_theme_font_size_override("font_size", 13)
	mouse_hdr.add_theme_color_override("font_color", Color("efc87f"))
	list.add_child(mouse_hdr)

	var aim_row := HBoxContainer.new()
	aim_row.name = "Row_MouseAimSensitivity"
	aim_row.custom_minimum_size.y = 30
	aim_row.add_theme_constant_override("separation", 12)
	list.add_child(aim_row)
	var aim_lbl := Label.new()
	aim_lbl.text = "MOUSE AIM SENSITIVITY"
	aim_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aim_lbl.add_theme_font_size_override("font_size", 13)
	aim_lbl.add_theme_color_override("font_color", Color("fff9ed"))
	aim_row.add_child(aim_lbl)
	_aim_sens_slider = HSlider.new()
	_aim_sens_slider.name = "MouseAimSensitivitySlider"
	_aim_sens_slider.min_value = 0.25
	_aim_sens_slider.max_value = 2.50
	_aim_sens_slider.step = 0.05
	_aim_sens_slider.value = mouse_aim_sensitivity
	_aim_sens_slider.custom_minimum_size = Vector2(150, 24)
	aim_row.add_child(_aim_sens_slider)
	_aim_sens_val = Label.new()
	_aim_sens_val.custom_minimum_size = Vector2(54, 0)
	_aim_sens_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_aim_sens_val.add_theme_font_size_override("font_size", 13)
	_aim_sens_val.add_theme_color_override("font_color", Color("9cd6ff"))
	aim_row.add_child(_aim_sens_val)
	_aim_sens_slider.value_changed.connect(func(v: float):
		mouse_aim_sensitivity = clampf(v, 0.25, 2.50)
		_refresh_mouse_ui()
		_save_bindings()
		bindings_changed.emit()
	)

	var look_row := HBoxContainer.new()
	look_row.name = "Row_MouseLookSensitivity"
	look_row.custom_minimum_size.y = 30
	look_row.add_theme_constant_override("separation", 12)
	list.add_child(look_row)
	var look_lbl := Label.new()
	look_lbl.text = "FREE-LOOK / WSO SENSITIVITY"
	look_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look_lbl.add_theme_font_size_override("font_size", 13)
	look_lbl.add_theme_color_override("font_color", Color("fff9ed"))
	look_row.add_child(look_lbl)
	_look_sens_slider = HSlider.new()
	_look_sens_slider.name = "MouseLookSensitivitySlider"
	_look_sens_slider.min_value = 0.25
	_look_sens_slider.max_value = 2.50
	_look_sens_slider.step = 0.05
	_look_sens_slider.value = mouse_look_sensitivity
	_look_sens_slider.custom_minimum_size = Vector2(150, 24)
	look_row.add_child(_look_sens_slider)
	_look_sens_val = Label.new()
	_look_sens_val.custom_minimum_size = Vector2(54, 0)
	_look_sens_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_look_sens_val.add_theme_font_size_override("font_size", 13)
	_look_sens_val.add_theme_color_override("font_color", Color("9cd6ff"))
	look_row.add_child(_look_sens_val)
	_look_sens_slider.value_changed.connect(func(v: float):
		mouse_look_sensitivity = clampf(v, 0.25, 2.50)
		_refresh_mouse_ui()
		_save_bindings()
		bindings_changed.emit()
	)

	var inv_row := HBoxContainer.new()
	inv_row.name = "Row_MouseInvertY"
	inv_row.custom_minimum_size.y = 30
	inv_row.add_theme_constant_override("separation", 12)
	list.add_child(inv_row)
	var inv_lbl := Label.new()
	inv_lbl.text = "INVERT MOUSE Y-AXIS (PITCH)"
	inv_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_lbl.add_theme_font_size_override("font_size", 13)
	inv_lbl.add_theme_color_override("font_color", Color("fff9ed"))
	inv_row.add_child(inv_lbl)
	_invert_y_check = CheckButton.new()
	_invert_y_check.name = "MouseInvertYCheck"
	_invert_y_check.button_pressed = mouse_invert_y
	_invert_y_check.text = "INVERTED" if mouse_invert_y else "NORMAL"
	_invert_y_check.toggled.connect(func(on: bool):
		mouse_invert_y = on
		_refresh_mouse_ui()
		_save_bindings()
		bindings_changed.emit()
	)
	inv_row.add_child(_invert_y_check)

	var roll_row := HBoxContainer.new()
	roll_row.name = "Row_MouseRollEnabled"
	roll_row.custom_minimum_size.y = 30
	roll_row.add_theme_constant_override("separation", 12)
	list.add_child(roll_row)
	var roll_lbl := Label.new()
	roll_lbl.text = "MOUSE AUTO-ROLL (BANK-TO-TURN)"
	roll_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll_lbl.add_theme_font_size_override("font_size", 13)
	roll_lbl.add_theme_color_override("font_color", Color("fff9ed"))
	roll_row.add_child(roll_lbl)
	_mouse_roll_check = CheckButton.new()
	_mouse_roll_check.name = "MouseRollEnabledCheck"
	_mouse_roll_check.button_pressed = mouse_roll_enabled
	_mouse_roll_check.text = "ENABLED" if mouse_roll_enabled else "OFF"
	_mouse_roll_check.toggled.connect(func(on: bool):
		mouse_roll_enabled = on
		_refresh_mouse_ui()
		_save_bindings()
		bindings_changed.emit()
	)
	roll_row.add_child(_mouse_roll_check)

	for sec in SECTIONS:
		var hdr := Label.new()
		hdr.text = str(sec.title)
		hdr.add_theme_font_size_override("font_size", 13)
		hdr.add_theme_color_override("font_color", Color("efc87f"))
		list.add_child(hdr)

		for action in sec.actions:
			var row := HBoxContainer.new()
			row.name = "Row_" + action
			row.custom_minimum_size.y = 30
			row.add_theme_constant_override("separation", 12)
			list.add_child(row)

			var lbl := Label.new()
			lbl.text = str(ACTION_LABELS.get(action, action.to_upper()))
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.add_theme_font_size_override("font_size", 13)
			lbl.add_theme_color_override("font_color", Color("fff9ed"))
			row.add_child(lbl)

			var btn := Button.new()
			btn.name = "Bind_" + action
			btn.custom_minimum_size = Vector2(150, 28)
			btn.pressed.connect(_begin_rebind.bind(action))
			row.add_child(btn)
			_action_buttons[action] = btn

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	add_child(footer)

	var reset_btn := Button.new()
	reset_btn.name = "ResetDefaults"
	reset_btn.text = "RESET DEFAULTS"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.custom_minimum_size.y = 36
	reset_btn.pressed.connect(func(): reset_defaults(true))
	footer.add_child(reset_btn)

	var back_btn := Button.new()
	back_btn.name = "Back"
	back_btn.text = "◀  BACK"
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.custom_minimum_size.y = 36
	back_btn.pressed.connect(func():
		cancel_rebind()
		back_requested.emit()
	)
	footer.add_child(back_btn)

func _begin_rebind(action: String) -> void:
	waiting_for = action
	if _hint_label:
		_hint_label.text = "PRESS ANY KEY OR MOUSE BUTTON FOR %s (ESC TO CANCEL)..." % str(ACTION_LABELS.get(action, action))
	_refresh_labels()

func _refresh_mouse_ui() -> void:
	if is_instance_valid(_aim_sens_slider):
		_aim_sens_slider.set_value_no_signal(mouse_aim_sensitivity)
	if is_instance_valid(_aim_sens_val):
		_aim_sens_val.text = "%d%%" % roundi(mouse_aim_sensitivity * 100.0)
	if is_instance_valid(_look_sens_slider):
		_look_sens_slider.set_value_no_signal(mouse_look_sensitivity)
	if is_instance_valid(_look_sens_val):
		_look_sens_val.text = "%d%%" % roundi(mouse_look_sensitivity * 100.0)
	if is_instance_valid(_invert_y_check):
		_invert_y_check.set_pressed_no_signal(mouse_invert_y)
		_invert_y_check.text = "INVERTED" if mouse_invert_y else "NORMAL"
	if is_instance_valid(_mouse_roll_check):
		_mouse_roll_check.set_pressed_no_signal(mouse_roll_enabled)
		_mouse_roll_check.text = "ENABLED" if mouse_roll_enabled else "OFF"

func _refresh_labels() -> void:
	_refresh_mouse_ui()
	for action in _action_buttons:
		var btn: Button = _action_buttons[action]
		if not is_instance_valid(btn):
			continue
		if waiting_for == action:
			btn.text = "[ PRESS KEY... ]"
		else:
			btn.text = "[ %s ]" % format_binding(action)

func _input(event: InputEvent) -> void:
	if waiting_for.is_empty() or not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if event.keycode == KEY_ESCAPE:
			cancel_rebind()
			return
		var action := waiting_for
		waiting_for = ""
		set_binding(action, "key", int(event.keycode), true)
		if _hint_label:
			_hint_label.text = "%s bound to [ %s ]." % [str(ACTION_LABELS.get(action, action)), format_binding(action)]
	elif event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
		var action := waiting_for
		waiting_for = ""
		set_binding(action, "mouse", int(event.button_index), true)
		if _hint_label:
			_hint_label.text = "%s bound to [ %s ]." % [str(ACTION_LABELS.get(action, action)), format_binding(action)]

func _save_bindings() -> void:
	var file := FileAccess.open(settings_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({
			"version": 4,
			"bindings": bindings,
			"mouse_aim_sensitivity": mouse_aim_sensitivity,
			"mouse_look_sensitivity": mouse_look_sensitivity,
			"mouse_invert_y": mouse_invert_y,
			"mouse_roll_enabled": mouse_roll_enabled,
		}, "  "))

func _load_bindings() -> void:
	if not FileAccess.file_exists(settings_path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(settings_path))
	if not (parsed is Dictionary):
		return
	var saved_ver: int = int(parsed.get("version", 1))
	mouse_aim_sensitivity = clampf(float(parsed.get("mouse_aim_sensitivity", 1.0)), 0.25, 2.50)
	mouse_look_sensitivity = clampf(float(parsed.get("mouse_look_sensitivity", 1.0)), 0.25, 2.50)
	mouse_invert_y = bool(parsed.get("mouse_invert_y", false))
	mouse_roll_enabled = bool(parsed.get("mouse_roll_enabled", false))
	var saved = parsed.get("bindings", parsed)
	if not (saved is Dictionary):
		return
	for action in DEFAULT_BINDINGS:
		if saved.has(action) and saved[action] is Dictionary:
			var entry: Dictionary = saved[action]
			var kind := "mouse" if str(entry.get("kind", "key")) == "mouse" else "key"
			var code := int(entry.get("code", DEFAULT_BINDINGS[action].code))
			bindings[action] = {"kind": kind, "code": code}
	if saved_ver < 3:
		if int(bindings.RollLeft.code) == KEY_Q and int(bindings.RollRight.code) == KEY_E and int(bindings.YawLeft.code) == KEY_A and int(bindings.YawRight.code) == KEY_D:
			bindings.RollLeft = {"kind": "key", "code": KEY_A}
			bindings.RollRight = {"kind": "key", "code": KEY_D}
			bindings.YawLeft = {"kind": "key", "code": KEY_Q}
			bindings.YawRight = {"kind": "key", "code": KEY_E}
			_save_bindings()
