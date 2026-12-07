extends VBoxContainer

# ==============================================================================
# VIDEO SETTINGS PANEL (game/video_settings.gd)
# Display mode (Windowed 16:9 Fixed, Borderless, Exclusive Fullscreen),
# Resolution, V-Sync, FPS Cap, MSAA, Render Scale, FOV, Shadows + JSON persistence
# ==============================================================================

signal back_requested
signal settings_applied(settings: Dictionary)
signal upload_log_requested

const SETTINGS_PATH := "user://video_settings.json"
const FIXED_ASPECT := 16.0 / 9.0

const DISPLAY_MODES := [
	{"id": "windowed", "label": "WINDOWED (16:9 FIXED)"},
	{"id": "borderless", "label": "BORDERLESS FULLSCREEN"},
	{"id": "fullscreen", "label": "EXCLUSIVE FULLSCREEN"},
]

const RESOLUTIONS := [
	{"label": "960 x 540  (16:9 Compact Testing)", "w": 960, "h": 540},
	{"label": "1280 x 720  (16:9 HD)", "w": 1280, "h": 720},
	{"label": "1600 x 900  (16:9 HD+)", "w": 1600, "h": 900},
	{"label": "1920 x 1080 (16:9 Full HD)", "w": 1920, "h": 1080},
	{"label": "2560 x 1440 (16:9 QHD)", "w": 2560, "h": 1440},
]

const VSYNC_MODES := [
	{"id": "enabled", "label": "ON (ENABLED)", "mode": DisplayServer.VSYNC_ENABLED},
	{"id": "disabled", "label": "OFF (DISABLED)", "mode": DisplayServer.VSYNC_DISABLED},
	{"id": "adaptive", "label": "ADAPTIVE", "mode": DisplayServer.VSYNC_ADAPTIVE},
]

const FPS_CAPS := [
	{"label": "UNLIMITED", "fps": 0},
	{"label": "60 FPS", "fps": 60},
	{"label": "90 FPS", "fps": 90},
	{"label": "120 FPS", "fps": 120},
	{"label": "144 FPS", "fps": 144},
]

const MSAA_MODES := [
	{"label": "OFF", "msaa": Viewport.MSAA_DISABLED},
	{"label": "2x MSAA", "msaa": Viewport.MSAA_2X},
	{"label": "4x MSAA", "msaa": Viewport.MSAA_4X},
	{"label": "8x MSAA", "msaa": Viewport.MSAA_8X},
]

const RENDER_SCALES := [
	{"label": "75%", "scale": 0.75},
	{"label": "85%", "scale": 0.85},
	{"label": "100% (NATIVE)", "scale": 1.0},
	{"label": "125%", "scale": 1.25},
]

var settings_path: String = SETTINGS_PATH
var settings: Dictionary = {}

var _mode_opt: OptionButton
var _res_opt: OptionButton
var _vsync_opt: OptionButton
var _fps_opt: OptionButton
var _msaa_opt: OptionButton
var _scale_opt: OptionButton
var _fov_slider: HSlider
var _fov_val_label: Label
var _vol_slider: HSlider
var _vol_val_label: Label
var _eng_vol_slider: HSlider
var _eng_vol_label: Label
var _wpn_vol_slider: HSlider
var _wpn_vol_label: Label
var _warn_vol_slider: HSlider
var _warn_vol_label: Label
var _shadows_chk: CheckBox
var _ssr_chk: CheckBox
var _volfog_chk: CheckBox
var _bloom_chk: CheckBox
var _fps_chk: CheckBox
var _aspect_chk: CheckBox
var _status_label: Label
var _updating_ui: bool = false
var _enforcing_aspect: bool = false

func _init(custom_path: String = SETTINGS_PATH) -> void:
	settings_path = custom_path
	settings = _default_settings()

static func _default_settings() -> Dictionary:
	return {
		"display_mode": "windowed",
		"resolution_idx": 1, # 1280x720
		"fixed_aspect": true,
		"vsync": "enabled",
		"fps_cap": 0,
		"msaa_idx": 1, # 2x MSAA
		"render_scale_idx": 2, # 100%
		"fov": 78.0,
		"master_volume": 100.0,
		"engine_volume": 100.0,
		"weapons_volume": 100.0,
		"warnings_volume": 100.0,
		"shadows": true,
		"ssr": true,
		"volumetric_fog": true,
		"bloom": true,
		"show_fps": false,
	}

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	load_settings()
	_build_ui()
	_sync_ui_from_settings()
	if DisplayServer.get_name() != "headless":
		var win := get_window()
		if win and not win.size_changed.is_connected(_on_window_resized):
			win.size_changed.connect(_on_window_resized)
	apply_settings(false)

func _build_ui() -> void:
	var title := Label.new()
	title.text = "VIDEO & AUDIO SETTINGS"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("fff9ed"))
	add_child(title)

	var sub := Label.new()
	sub.text = "Switch between Windowed (fixed 16:9 aspect ratio) and Fullscreen, and tune visual quality & master volume."
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color("b8d0e4"))
	add_child(sub)

	_mode_opt = _add_option_row("DISPLAY MODE", "DisplayMode")
	for m in DISPLAY_MODES:
		_mode_opt.add_item(m.label)
	_mode_opt.item_selected.connect(func(idx: int):
		if _updating_ui:
			return
		settings["display_mode"] = DISPLAY_MODES[clampi(idx, 0, DISPLAY_MODES.size() - 1)].id
		apply_settings(true)
	)

	_res_opt = _add_option_row("WINDOW RESOLUTION", "Resolution")
	for r in RESOLUTIONS:
		_res_opt.add_item(r.label)
	_res_opt.item_selected.connect(func(idx: int):
		if _updating_ui:
			return
		settings["resolution_idx"] = clampi(idx, 0, RESOLUTIONS.size() - 1)
		apply_settings(true)
	)

	_aspect_chk = CheckBox.new()
	_aspect_chk.name = "FixedAspect"
	_aspect_chk.text = "Lock 16:9 Fixed Aspect Ratio in Windowed Mode"
	_aspect_chk.add_theme_font_size_override("font_size", 13)
	_aspect_chk.toggled.connect(func(on: bool):
		if _updating_ui:
			return
		settings["fixed_aspect"] = on
		apply_settings(true)
	)
	add_child(_aspect_chk)

	_vsync_opt = _add_option_row("V-SYNC", "VSync")
	for v in VSYNC_MODES:
		_vsync_opt.add_item(v.label)
	_vsync_opt.item_selected.connect(func(idx: int):
		if _updating_ui:
			return
		settings["vsync"] = VSYNC_MODES[clampi(idx, 0, VSYNC_MODES.size() - 1)].id
		apply_settings(true)
	)

	_fps_opt = _add_option_row("FRAME RATE LIMIT", "FpsCap")
	for f in FPS_CAPS:
		_fps_opt.add_item(f.label)
	_fps_opt.item_selected.connect(func(idx: int):
		if _updating_ui:
			return
		settings["fps_cap"] = FPS_CAPS[clampi(idx, 0, FPS_CAPS.size() - 1)].fps
		apply_settings(true)
	)

	_msaa_opt = _add_option_row("ANTI-ALIASING (MSAA)", "Msaa")
	for a in MSAA_MODES:
		_msaa_opt.add_item(a.label)
	_msaa_opt.item_selected.connect(func(idx: int):
		if _updating_ui:
			return
		settings["msaa_idx"] = clampi(idx, 0, MSAA_MODES.size() - 1)
		apply_settings(true)
	)

	_scale_opt = _add_option_row("3D RENDER SCALE", "RenderScale")
	for sc in RENDER_SCALES:
		_scale_opt.add_item(sc.label)
	_scale_opt.item_selected.connect(func(idx: int):
		if _updating_ui:
			return
		settings["render_scale_idx"] = clampi(idx, 0, RENDER_SCALES.size() - 1)
		apply_settings(true)
	)

	var fov_row := HBoxContainer.new()
	fov_row.add_theme_constant_override("separation", 12)
	add_child(fov_row)
	var fov_lbl := Label.new()
	fov_lbl.text = "FIELD OF VIEW (FOV)"
	fov_lbl.custom_minimum_size.x = 200
	fov_lbl.add_theme_font_size_override("font_size", 14)
	fov_lbl.add_theme_color_override("font_color", Color("efd19a"))
	fov_row.add_child(fov_lbl)
	_fov_slider = HSlider.new()
	_fov_slider.name = "FovSlider"
	_fov_slider.min_value = 65.0
	_fov_slider.max_value = 105.0
	_fov_slider.step = 1.0
	_fov_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fov_slider.value_changed.connect(func(val: float):
		if _fov_val_label:
			_fov_val_label.text = "%d°" % int(roundf(val))
		if _updating_ui:
			return
		settings["fov"] = val
		apply_settings(true)
	)
	fov_row.add_child(_fov_slider)
	_fov_val_label = Label.new()
	_fov_val_label.custom_minimum_size.x = 46
	_fov_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fov_val_label.add_theme_font_size_override("font_size", 14)
	_fov_val_label.add_theme_color_override("font_color", Color("fff9ed"))
	fov_row.add_child(_fov_val_label)

	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 12)
	add_child(vol_row)
	var vol_lbl := Label.new()
	vol_lbl.text = "MASTER VOLUME"
	vol_lbl.custom_minimum_size.x = 200
	vol_lbl.add_theme_font_size_override("font_size", 14)
	vol_lbl.add_theme_color_override("font_color", Color("efd19a"))
	vol_row.add_child(vol_lbl)
	_vol_slider = HSlider.new()
	_vol_slider.name = "MasterVolumeSlider"
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 100.0
	_vol_slider.step = 1.0
	_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vol_slider.value_changed.connect(func(val: float):
		if _vol_val_label:
			_vol_val_label.text = "MUTE" if val <= 0.5 else ("%d%%" % int(roundf(val)))
		if _updating_ui:
			return
		settings["master_volume"] = val
		apply_settings(true)
	)
	vol_row.add_child(_vol_slider)
	_vol_val_label = Label.new()
	_vol_val_label.custom_minimum_size.x = 46
	_vol_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vol_val_label.add_theme_font_size_override("font_size", 14)
	_vol_val_label.add_theme_color_override("font_color", Color("fff9ed"))
	vol_row.add_child(_vol_val_label)

	var mix_defs := [
		["ENGINE VOLUME", "engine_volume", "EngineVolumeSlider"],
		["WEAPONS & SFX", "weapons_volume", "WeaponsVolumeSlider"],
		["WARNINGS & RWR", "warnings_volume", "WarningsVolumeSlider"],
	]
	for md in mix_defs:
		var mrow := HBoxContainer.new()
		mrow.add_theme_constant_override("separation", 12)
		add_child(mrow)
		var mlbl := Label.new()
		mlbl.text = md[0]
		mlbl.custom_minimum_size.x = 200
		mlbl.add_theme_font_size_override("font_size", 13)
		mlbl.add_theme_color_override("font_color", Color("cfe2f2"))
		mrow.add_child(mlbl)
		var msl := HSlider.new()
		msl.name = md[2]
		msl.min_value = 0.0
		msl.max_value = 100.0
		msl.step = 1.0
		msl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mval := Label.new()
		mval.custom_minimum_size.x = 46
		mval.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		mval.add_theme_font_size_override("font_size", 13)
		mval.add_theme_color_override("font_color", Color("fff9ed"))
		var key_s: String = md[1]
		msl.value_changed.connect(func(v: float):
			mval.text = "MUTE" if v <= 0.5 else ("%d%%" % int(roundf(v)))
			if _updating_ui:
				return
			settings[key_s] = v
			apply_settings(true)
		)
		mrow.add_child(msl)
		mrow.add_child(mval)
		if key_s == "engine_volume":
			_eng_vol_slider = msl
			_eng_vol_label = mval
		elif key_s == "weapons_volume":
			_wpn_vol_slider = msl
			_wpn_vol_label = mval
		else:
			_warn_vol_slider = msl
			_warn_vol_label = mval

	_shadows_chk = CheckBox.new()
	_shadows_chk.name = "Shadows"
	_shadows_chk.text = "Dynamic Directional Sun Shadows & Cockpit SSAO"
	_shadows_chk.add_theme_font_size_override("font_size", 13)
	_shadows_chk.toggled.connect(func(on: bool):
		if _updating_ui:
			return
		settings["shadows"] = on
		apply_settings(true)
	)
	add_child(_shadows_chk)

	_ssr_chk = CheckBox.new()
	_ssr_chk.name = "SsrReflections"
	_ssr_chk.text = "Screen-Space Water Reflections (SSR)"
	_ssr_chk.add_theme_font_size_override("font_size", 13)
	_ssr_chk.toggled.connect(func(on: bool):
		if _updating_ui:
			return
		settings["ssr"] = on
		apply_settings(true)
	)
	add_child(_ssr_chk)

	_volfog_chk = CheckBox.new()
	_volfog_chk.name = "VolumetricFog"
	_volfog_chk.text = "Volumetric Atmospheric Fog"
	_volfog_chk.add_theme_font_size_override("font_size", 13)
	_volfog_chk.toggled.connect(func(on: bool):
		if _updating_ui:
			return
		settings["volumetric_fog"] = on
		apply_settings(true)
	)
	add_child(_volfog_chk)

	_bloom_chk = CheckBox.new()
	_bloom_chk.name = "HdrBloom"
	_bloom_chk.text = "HDR Bloom & Afterburner Glow"
	_bloom_chk.add_theme_font_size_override("font_size", 13)
	_bloom_chk.toggled.connect(func(on: bool):
		if _updating_ui:
			return
		settings["bloom"] = on
		apply_settings(true)
	)
	add_child(_bloom_chk)

	_fps_chk = CheckBox.new()
	_fps_chk.name = "ShowFps"
	_fps_chk.text = "Show In-Flight FPS & Ping Overlay"
	_fps_chk.add_theme_font_size_override("font_size", 13)
	_fps_chk.toggled.connect(func(on: bool):
		if _updating_ui:
			return
		settings["show_fps"] = on
		apply_settings(true)
	)
	add_child(_fps_chk)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color("55e8a0"))
	add_child(_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	add_child(btn_row)

	var reset_btn := Button.new()
	reset_btn.name = "ResetVideo"
	reset_btn.text = "RESET DEFAULTS"
	reset_btn.custom_minimum_size = Vector2(160, 38)
	reset_btn.pressed.connect(func():
		settings = _default_settings()
		_sync_ui_from_settings()
		apply_settings(true)
	)
	btn_row.add_child(reset_btn)

	var logs_btn := Button.new()
	logs_btn.name = "OpenLogsFolder"
	logs_btn.text = "OPEN LOGS"
	logs_btn.tooltip_text = "Open the folder containing godot.log"
	logs_btn.custom_minimum_size = Vector2(120, 38)
	logs_btn.pressed.connect(func():
		var logs_dir := ProjectSettings.globalize_path("user://logs")
		DirAccess.make_dir_recursive_absolute(logs_dir)
		OS.shell_open(logs_dir)
		if _status_label:
			_status_label.text = "Opened logs folder (godot.log)"
	)
	btn_row.add_child(logs_btn)

	var upload_btn := Button.new()
	upload_btn.name = "UploadDebugLog"
	upload_btn.text = "SEND LOG"
	upload_btn.tooltip_text = "Upload your current debug log directly to the Break Lock server for review"
	upload_btn.custom_minimum_size = Vector2(120, 38)
	upload_btn.pressed.connect(func():
		upload_log_requested.emit()
		if _status_label:
			_status_label.text = "Uploading debug log to server..."
	)
	btn_row.add_child(upload_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(spacer)

	var back_btn := Button.new()
	back_btn.name = "Back"
	back_btn.text = "BACK"
	back_btn.custom_minimum_size = Vector2(150, 38)
	back_btn.pressed.connect(func(): back_requested.emit())
	btn_row.add_child(back_btn)

func _add_option_row(label_text: String, node_name: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size.x = 200
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color("efd19a"))
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.name = node_name
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.custom_minimum_size.y = 34
	row.add_child(opt)
	return opt

func _sync_ui_from_settings() -> void:
	_updating_ui = true
	var mode_id := str(settings.get("display_mode", "windowed"))
	for i in range(DISPLAY_MODES.size()):
		if DISPLAY_MODES[i].id == mode_id:
			_mode_opt.selected = i
			break
	_res_opt.selected = clampi(int(settings.get("resolution_idx", 1)), 0, RESOLUTIONS.size() - 1)
	_res_opt.disabled = (mode_id != "windowed")
	_aspect_chk.button_pressed = bool(settings.get("fixed_aspect", true))
	var vs_id := str(settings.get("vsync", "enabled"))
	for i in range(VSYNC_MODES.size()):
		if VSYNC_MODES[i].id == vs_id:
			_vsync_opt.selected = i
			break
	var cap := int(settings.get("fps_cap", 0))
	for i in range(FPS_CAPS.size()):
		if FPS_CAPS[i].fps == cap:
			_fps_opt.selected = i
			break
	_msaa_opt.selected = clampi(int(settings.get("msaa_idx", 1)), 0, MSAA_MODES.size() - 1)
	_scale_opt.selected = clampi(int(settings.get("render_scale_idx", 2)), 0, RENDER_SCALES.size() - 1)
	var fov_val := clampf(float(settings.get("fov", 78.0)), 65.0, 105.0)
	_fov_slider.value = fov_val
	_fov_val_label.text = "%d°" % int(roundf(fov_val))
	if _vol_slider:
		var vol_val := clampf(float(settings.get("master_volume", 100.0)), 0.0, 100.0)
		_vol_slider.value = vol_val
		if _vol_val_label:
			_vol_val_label.text = "MUTE" if vol_val <= 0.5 else ("%d%%" % int(roundf(vol_val)))
	for pair in [[_eng_vol_slider, _eng_vol_label, "engine_volume"], [_wpn_vol_slider, _wpn_vol_label, "weapons_volume"], [_warn_vol_slider, _warn_vol_label, "warnings_volume"]]:
		var sl: HSlider = pair[0]
		var lb: Label = pair[1]
		if sl:
			var vv := clampf(float(settings.get(pair[2], 100.0)), 0.0, 100.0)
			sl.value = vv
			if lb:
				lb.text = "MUTE" if vv <= 0.5 else ("%d%%" % int(roundf(vv)))
	_shadows_chk.button_pressed = bool(settings.get("shadows", true))
	if _ssr_chk:
		_ssr_chk.button_pressed = bool(settings.get("ssr", true))
	if _volfog_chk:
		_volfog_chk.button_pressed = bool(settings.get("volumetric_fog", true))
	if _bloom_chk:
		_bloom_chk.button_pressed = bool(settings.get("bloom", true))
	if _fps_chk:
		_fps_chk.button_pressed = bool(settings.get("show_fps", false))
	_updating_ui = false

func _on_window_resized() -> void:
	if _enforcing_aspect or DisplayServer.get_name() == "headless":
		return
	if str(settings.get("display_mode", "windowed")) != "windowed":
		return
	if not bool(settings.get("fixed_aspect", true)):
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var cur := DisplayServer.window_get_size()
	if cur.x <= 0 or cur.y <= 0:
		return
	var target_w := maxi(640, cur.x)
	var target_h := maxi(360, int(roundf(float(target_w) / FIXED_ASPECT)))
	var target_size := Vector2i(target_w, target_h)
	if cur != target_size and (cur.x < 640 or abs(cur.y - target_h) > 2):
		_enforcing_aspect = true
		DisplayServer.window_set_size(target_size)
		_enforcing_aspect = false

func apply_settings(save: bool = true) -> void:
	var mode_id := str(settings.get("display_mode", "windowed"))
	if _res_opt:
		_res_opt.disabled = (mode_id != "windowed")
	var fixed_aspect := bool(settings.get("fixed_aspect", true))
	var res: Dictionary = RESOLUTIONS[clampi(int(settings.get("resolution_idx", 1)), 0, RESOLUTIONS.size() - 1)]

	# Engine FPS cap & Audio mixer buses (Master, Engines, Weapons, Warnings)
	Engine.max_fps = maxi(0, int(settings.get("fps_cap", 0)))
	_apply_bus_volume("Master", float(settings.get("master_volume", 100.0)), false)
	_apply_bus_volume("Engines", float(settings.get("engine_volume", 100.0)), true)
	_apply_bus_volume("Weapons", float(settings.get("weapons_volume", 100.0)), true)
	_apply_bus_volume("Warnings", float(settings.get("warnings_volume", 100.0)), true)

	# Viewport MSAA, 3D scale & aspect lock
	var vp := get_viewport()
	if vp:
		var msaa_entry: Dictionary = MSAA_MODES[clampi(int(settings.get("msaa_idx", 1)), 0, MSAA_MODES.size() - 1)]
		vp.msaa_3d = msaa_entry.msaa
		var scale_entry: Dictionary = RENDER_SCALES[clampi(int(settings.get("render_scale_idx", 2)), 0, RENDER_SCALES.size() - 1)]
		vp.scaling_3d_scale = float(scale_entry.scale)

	if DisplayServer.get_name() != "headless":
		_enforcing_aspect = true
		apply_display_mode_early(get_window(), settings)
		_enforcing_aspect = false

		var vs_id := str(settings.get("vsync", "enabled"))
		for v in VSYNC_MODES:
			if v.id == vs_id:
				DisplayServer.window_set_vsync_mode(v.mode)
				break

	if save:
		save_settings()
		if _status_label:
			_status_label.text = "✓ Video settings applied & saved (%s%s)" % [
				mode_id.to_upper(),
				" · %dx%d" % [int(res.w), int(res.h)] if mode_id == "windowed" else ""
			]
	settings_applied.emit(settings.duplicate())

static func _apply_bus_volume(bus_name: String, pct: float, create_if_missing: bool = true) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0 and create_if_missing:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
	if idx >= 0:
		var clamped := clampf(pct, 0.0, 100.0)
		AudioServer.set_bus_mute(idx, clamped <= 0.5)
		if clamped > 0.5:
			AudioServer.set_bus_volume_db(idx, linear_to_db(clamped / 100.0))

static func load_saved_settings(path: String = SETTINGS_PATH) -> Dictionary:
	var loaded := _default_settings()
	if not FileAccess.file_exists(path):
		return loaded
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		for k in loaded:
			if parsed.has(k):
				loaded[k] = parsed[k]
	return loaded

static func apply_display_mode_early(win: Window, s: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode_id := str(s.get("display_mode", "windowed"))
	var fixed_aspect := bool(s.get("fixed_aspect", true))
	var res: Dictionary = RESOLUTIONS[clampi(int(s.get("resolution_idx", 1)), 0, RESOLUTIONS.size() - 1)]
	if win:
		var target_aspect := Window.CONTENT_SCALE_ASPECT_KEEP if fixed_aspect else Window.CONTENT_SCALE_ASPECT_EXPAND
		if win.content_scale_aspect != target_aspect:
			win.content_scale_aspect = target_aspect

	var cur_mode := DisplayServer.window_get_mode()
	if mode_id == "windowed":
		if DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS):
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		if cur_mode != DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var target_size := Vector2i(int(res.w), int(res.h))
		if DisplayServer.window_get_size() != target_size or cur_mode != DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_size(target_size)
			var screen_idx := DisplayServer.window_get_current_screen()
			var usable := DisplayServer.screen_get_usable_rect(screen_idx)
			var centered := usable.position + (usable.size - target_size) / 2
			DisplayServer.window_set_position(Vector2i(maxi(usable.position.x, centered.x), maxi(usable.position.y, centered.y)))
	elif mode_id == "borderless":
		if cur_mode != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif mode_id == "fullscreen":
		if cur_mode != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)

func save_settings() -> void:
	var f := FileAccess.open(settings_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings, "  "))

func load_settings() -> void:
	settings = load_saved_settings(settings_path)
