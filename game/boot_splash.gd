extends Control

const MAIN_SCENE_PATH := "res://main.tscn"
const SPLASH_ART_PATH := "res://textures/splash_art.png"
const ASSETS_PROBE_PATH := "res://textures/menu_reel.ogv"
const ASSETS_PACK_PATH := "user://assets_v1.pck"
const ASSETS_PACK_TMP := "user://assets_v1.pck.tmp"
const ASSETS_PACK_URL := "https://github.com/Dudeltron14/break-lock-windows/releases/latest/download/BreakLock-Assets.pck"
const SPLASH_BG_COLOR := Color(0.025, 0.045, 0.08, 1.0)
const VideoSettingsScript := preload("res://video_settings.gd")

var _targets: Array[Dictionary] = []
var _loaded_refs: Array = []
var _main_packed: PackedScene = null
var _displayed_progress := 0.0
var _elapsed := 0.0
var _warming := false
var _downloading_assets := false
var _asset_http: HTTPRequest = null
var _skip_btn: Button = null

var _overlay_layer: CanvasLayer
var _root_panel: Control
var _bar_fill: ColorRect
var _bar_track: Control
var _status_label: Label
var _pct_label: Label
var _pulse_dot: ColorRect

func _ready() -> void:
	if "--server" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		get_tree().call_deferred("change_scene_to_file", MAIN_SCENE_PATH)
		return

	RenderingServer.set_default_clear_color(SPLASH_BG_COLOR)
	VideoSettingsScript.apply_display_mode_early(get_window(), VideoSettingsScript.load_saved_settings())
	_build_ui()
	_ensure_assets_pack()

func _build_ui() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 100
	add_child(_overlay_layer)

	_root_panel = Control.new()
	_root_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(_root_panel)

	var bg := ColorRect.new()
	bg.color = Color(0.025, 0.045, 0.08, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_panel.add_child(bg)

	if ResourceLoader.exists(SPLASH_ART_PATH):
		var art := TextureRect.new()
		art.texture = load(SPLASH_ART_PATH)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_root_panel.add_child(art)

	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.015, 0.028, 0.055, 0.0),
		Color(0.015, 0.028, 0.055, 0.45),
		Color(0.012, 0.022, 0.042, 0.92),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0.5, 0.0)
	grad_tex.fill_to = Vector2(0.5, 1.0)
	grad_tex.width = 64
	grad_tex.height = 256
	var scrim := TextureRect.new()
	scrim.texture = grad_tex
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_panel.add_child(scrim)

	var footer := MarginContainer.new()
	footer.anchor_left = 0.0
	footer.anchor_right = 1.0
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_top = -220
	footer.offset_bottom = 0
	footer.add_theme_constant_override("margin_left", 64)
	footer.add_theme_constant_override("margin_right", 64)
	footer.add_theme_constant_override("margin_bottom", 46)
	_root_panel.add_child(footer)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_theme_constant_override("separation", 8)
	footer.add_child(vbox)

	var eyebrow := Label.new()
	eyebrow.text = "TACTICAL JET COMBAT   /   URBAN CANYONS"
	eyebrow.add_theme_font_size_override("font_size", 13)
	eyebrow.add_theme_color_override("font_color", Color("efd19a"))
	vbox.add_child(eyebrow)

	var title := Label.new()
	title.text = "BREAK LOCK"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color("fff9ed"))
	vbox.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	vbox.add_child(spacer)

	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 10)
	vbox.add_child(status_row)

	_pulse_dot = ColorRect.new()
	_pulse_dot.custom_minimum_size = Vector2(10, 10)
	_pulse_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pulse_dot.color = Color("efc87f")
	status_row.add_child(_pulse_dot)

	_status_label = Label.new()
	_status_label.text = "INITIALIZING FLIGHT SYSTEMS..."
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97, 0.92))
	status_row.add_child(_status_label)

	_pct_label = Label.new()
	_pct_label.text = "0%"
	_pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_label.add_theme_font_size_override("font_size", 15)
	_pct_label.add_theme_color_override("font_color", Color("efc87f"))
	status_row.add_child(_pct_label)

	var track_panel := PanelContainer.new()
	track_panel.custom_minimum_size = Vector2(0, 12)
	var track_style := StyleBoxFlat.new()
	track_style.bg_color = Color(0.06, 0.10, 0.16, 0.90)
	track_style.border_color = Color(0.937, 0.784, 0.498, 0.55)
	track_style.set_border_width_all(1)
	track_style.set_corner_radius_all(3)
	track_panel.add_theme_stylebox_override("panel", track_style)
	vbox.add_child(track_panel)

	_bar_track = Control.new()
	_bar_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_track.size_flags_vertical = Control.SIZE_EXPAND_FILL
	track_panel.add_child(_bar_track)

	_bar_fill = ColorRect.new()
	_bar_fill.color = Color("efc87f")
	_bar_fill.anchor_top = 0.0
	_bar_fill.anchor_bottom = 1.0
	_bar_fill.anchor_left = 0.0
	_bar_fill.anchor_right = 0.02
	_bar_fill.offset_left = 2
	_bar_fill.offset_top = 2
	_bar_fill.offset_bottom = -2
	_bar_track.add_child(_bar_fill)

	var skip_row := HBoxContainer.new()
	skip_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(skip_row)
	_skip_btn = Button.new()
	_skip_btn.name = "SkipAssetDownload"
	_skip_btn.text = "SKIP DOWNLOAD (USE BASE AIRCRAFT)"
	_skip_btn.custom_minimum_size = Vector2(260, 32)
	_skip_btn.visible = false
	_skip_btn.pressed.connect(_skip_asset_download)
	skip_row.add_child(_skip_btn)

func _ensure_assets_pack() -> void:
	# Already bundled (editor or full build) -> boot immediately
	if ResourceLoader.exists(ASSETS_PROBE_PATH):
		_queue_loads()
		return
	# Already downloaded on a previous launch -> mount instantly
	if FileAccess.file_exists(ASSETS_PACK_PATH):
		var f := FileAccess.open(ASSETS_PACK_PATH, FileAccess.READ)
		var sz := f.get_length() if f else 0
		if f:
			f.close()
		if sz > 1024 * 1024 and ProjectSettings.load_resource_pack(ASSETS_PACK_PATH, false):
			_queue_loads()
			return
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ASSETS_PACK_PATH))
	# First launch of slim Windows client -> stream HD skins & menu video pack
	_downloading_assets = true
	if _skip_btn:
		_skip_btn.visible = true
	_set_progress(0.02, "FIRST-LAUNCH SETUP · DOWNLOADING HD SKINS & VIDEO PACK...")
	_asset_http = HTTPRequest.new()
	_asset_http.use_threads = true
	_asset_http.download_chunk_size = 262144
	_asset_http.timeout = 0
	_asset_http.download_file = ASSETS_PACK_TMP
	add_child(_asset_http)
	_asset_http.request_completed.connect(_on_assets_download_completed)
	var err := _asset_http.request(ASSETS_PACK_URL, PackedStringArray(["User-Agent: BreakLock-Windows/0.4"]))
	if err != OK:
		_finish_asset_download(false, "OFFLINE — CONTINUING WITH BASE AIRCRAFT...")

func _skip_asset_download() -> void:
	if not _downloading_assets:
		return
	if _asset_http:
		_asset_http.cancel_request()
	_finish_asset_download(false, "SKIPPED — CONTINUING WITH BASE AIRCRAFT...")

func _on_assets_download_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if not _downloading_assets:
		return
	if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
		var tmp_abs := ProjectSettings.globalize_path(ASSETS_PACK_TMP)
		var dst_abs := ProjectSettings.globalize_path(ASSETS_PACK_PATH)
		var f := FileAccess.open(ASSETS_PACK_TMP, FileAccess.READ)
		var sz := f.get_length() if f else 0
		if f:
			f.close()
		if sz > 1024 * 1024:
			if FileAccess.file_exists(ASSETS_PACK_PATH):
				DirAccess.remove_absolute(dst_abs)
			if DirAccess.rename_absolute(tmp_abs, dst_abs) == OK and ProjectSettings.load_resource_pack(ASSETS_PACK_PATH, false):
				_finish_asset_download(true, "HD ASSET PACK INSTALLED · INITIALIZING FLIGHT SYSTEMS...")
				return
	_finish_asset_download(false, "DOWNLOAD UNAVAILABLE — CONTINUING WITH BASE AIRCRAFT...")

func _finish_asset_download(_ok: bool, msg: String) -> void:
	_downloading_assets = false
	if _skip_btn:
		_skip_btn.visible = false
	if _asset_http:
		_asset_http.queue_free()
		_asset_http = null
	if FileAccess.file_exists(ASSETS_PACK_TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ASSETS_PACK_TMP))
	_set_progress(0.05, msg)
	_queue_loads()

func _queue_loads() -> void:
	# Maps load strictly on-demand when a match or lobby starts; only load main.tscn here for an instant menu boot.
	if OS.has_feature("web"):
		get_tree().call_deferred("change_scene_to_file", MAIN_SCENE_PATH)
		return
	var candidates := [
		{"path": MAIN_SCENE_PATH, "label": "INITIALIZING FLIGHT SYSTEMS...", "weight": 1.0},
	]
	for c in candidates:
		if ResourceLoader.exists(c.path):
			var err := ResourceLoader.load_threaded_request(c.path, "", false)
			if err == OK:
				_targets.append({"path": c.path, "label": c.label, "weight": c.weight, "done": false, "progress": 0.0})

	if _targets.is_empty():
		get_tree().call_deferred("change_scene_to_file", MAIN_SCENE_PATH)

func _set_progress(pct: float, label: String) -> void:
	_displayed_progress = clampf(pct, 0.0, 1.0)
	if _bar_fill:
		_bar_fill.anchor_right = clampf(_displayed_progress, 0.02, 1.0)
	if _status_label:
		_status_label.text = label
	if _pct_label:
		_pct_label.text = "%d%%" % int(round(_displayed_progress * 100.0))

func _process(delta: float) -> void:
	_elapsed += delta
	if _pulse_dot:
		var pulse := 0.45 + 0.55 * absf(sin(_elapsed * 4.5))
		_pulse_dot.color = Color(0.937, 0.784, 0.498, pulse)

	if _warming:
		return

	if _downloading_assets and _asset_http:
		var got := _asset_http.get_downloaded_bytes()
		var total := _asset_http.get_body_size()
		var got_mb := float(got) / (1024.0 * 1024.0)
		if total > 0:
			var tot_mb := float(total) / (1024.0 * 1024.0)
			var frac := clampf(float(got) / float(total), 0.01, 0.99)
			_set_progress(frac, "DOWNLOADING HD SKINS & VIDEO PACK (%.1f / %.1f MB)..." % [got_mb, tot_mb])
		else:
			_set_progress(0.05 + 0.05 * absf(sin(_elapsed * 2.0)), "DOWNLOADING HD SKINS & VIDEO PACK (%.1f MB)..." % got_mb)
		return

	var total_weight := 0.0
	var accum := 0.0
	var active_label := "INITIALIZING FLIGHT SYSTEMS..."
	var all_done := true

	for t in _targets:
		total_weight += float(t.weight)
		if t.done:
			accum += float(t.weight)
			continue
		var prog := []
		var status := ResourceLoader.load_threaded_get_status(t.path, prog)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			t.done = true
			t.progress = 1.0
			var res := ResourceLoader.load_threaded_get(t.path)
			if t.path == MAIN_SCENE_PATH and res is PackedScene:
				_main_packed = res
			elif res != null:
				_loaded_refs.append(res)
			accum += float(t.weight)
		elif status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			all_done = false
			var p: float = float(prog[0]) if not prog.is_empty() else float(t.progress)
			t.progress = maxf(float(t.progress), p)
			accum += float(t.weight) * float(t.progress)
			if active_label == "INITIALIZING FLIGHT SYSTEMS...":
				active_label = str(t.label)
		else:
			t.done = true
			t.progress = 1.0
			accum += float(t.weight)

	# First 50% of bar = threaded asset loads; remaining 50% = staggered GPU shader compilation.
	var load_pct := ((accum / total_weight) if total_weight > 0.0 else 1.0) * 0.50
	_set_progress(lerpf(_displayed_progress, load_pct, minf(1.0, delta * 10.0)), active_label)

	if all_done:
		_warming = true
		call_deferred("_staggered_scene_handoff")

func _staggered_scene_handoff() -> void:
	var tree := get_tree()
	if _main_packed == null:
		tree.change_scene_to_file(MAIN_SCENE_PATH)
		return

	_set_progress(0.55, "BUILDING FLIGHT WORLD...")
	await tree.process_frame

	var main_inst := _main_packed.instantiate()
	tree.root.add_child(main_inst)
	tree.current_scene = main_inst

	_set_progress(1.0, "READY FOR SORTIE")
	await tree.process_frame

	# Quick crisp fade-out of the splash overlay into the live 60 FPS title screen
	if is_instance_valid(_root_panel):
		var tw := create_tween()
		tw.tween_property(_root_panel, "modulate:a", 0.0, 0.18)
		await tw.finished

	queue_free()
