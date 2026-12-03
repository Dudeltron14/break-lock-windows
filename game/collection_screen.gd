extends Control

# ==============================================================================
# COLLECTION SCREEN (game/collection_screen.gd)
# Implements UI-COL-001 Dimensional Drawing:
#   Header strip (H2) -> Filter strip (H3) -> Category rail (W2) + 5-col Grid (W3)
# ==============================================================================

const Progression = preload("res://progression.gd")

signal back_requested
signal achievements_requested
signal skin_equipped(plane_type: int, skin_slug: String)

var progression: ProgressionManager
var selected_category: int = -1 # -1 = ALL AIRCRAFT, 0..5 = specific aircraft
var show_owned_only: bool = false

var _owned_badge: Label
var _hint_label: Label
var _owned_toggle: CheckButton
var _rail_box: VBoxContainer
var _grid_root: VBoxContainer
var _thumb_cache: Dictionary = {}

func setup(prog: ProgressionManager) -> void:
	progression = prog
	if is_inside_tree():
		refresh()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	if progression != null:
		refresh()

func _panel_style(bg: Color, border: Color, bw: int = 1, radius: int = 4, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.025, 0.045, 0.070, 0.96)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# --- H2: FULL-FRAME HEADER STRIP ---
	var header_panel := PanelContainer.new()
	header_panel.custom_minimum_size.y = 62
	header_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.07, 0.11, 0.98), Color("efc87f") * Color(1, 1, 1, 0.45), 1, 0, 10))
	root.add_child(header_panel)

	var hbar := HBoxContainer.new()
	hbar.add_theme_constant_override("separation", 14)
	header_panel.add_child(hbar)

	var back_btn := Button.new()
	back_btn.name = "Back"
	back_btn.text = "◀  BACK"
	back_btn.custom_minimum_size = Vector2(104, 38)
	back_btn.pressed.connect(func(): back_requested.emit())
	hbar.add_child(back_btn)

	var title := Label.new()
	title.text = "AIRCRAFT SKIN COLLECTION"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("fff9ed"))
	hbar.add_child(title)

	_owned_badge = Label.new()
	_owned_badge.text = "OWNED: 6 / 48"
	_owned_badge.add_theme_font_size_override("font_size", 13)
	_owned_badge.add_theme_color_override("font_color", Color("efc87f"))
	hbar.add_child(_owned_badge)

	var ach_btn := Button.new()
	ach_btn.name = "OpenAchievements"
	ach_btn.text = "★ ACHIEVEMENTS"
	ach_btn.custom_minimum_size = Vector2(165, 38)
	ach_btn.pressed.connect(func(): achievements_requested.emit())
	hbar.add_child(ach_btn)

	# --- OUTER MARGIN WRAPPER (S1 / S2 / S8) ---
	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 22)
	root.add_child(margin)

	var body_col := VBoxContainer.new()
	body_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_col.add_theme_constant_override("separation", 12)
	margin.add_child(body_col)

	# --- H3: FILTER ZONE ---
	var filter_row := HBoxContainer.new()
	filter_row.custom_minimum_size.y = 38
	filter_row.add_theme_constant_override("separation", 16)
	body_col.add_child(filter_row)

	_owned_toggle = CheckButton.new()
	_owned_toggle.name = "OwnedOnlyToggle"
	_owned_toggle.text = "SHOW OWNED ONLY"
	_owned_toggle.toggled.connect(func(pressed: bool):
		show_owned_only = pressed
		_rebuild_grid()
	)
	filter_row.add_child(_owned_toggle)

	_hint_label = Label.new()
	_hint_label.text = "Click an unlocked livery tile to equip it for that aircraft. Complete per-plane achievements to unlock more skins."
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color("d8cab4"))
	filter_row.add_child(_hint_label)

	# --- H4: TWO-COLUMN PANEL VIEWPORT (W2 RAIL + S3 GAP + W3 LIST) ---
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	body_col.add_child(split)

	# W2: Category Rail
	var rail_panel := PanelContainer.new()
	rail_panel.custom_minimum_size.x = 265
	rail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.06, 0.095, 0.94), Color(0.32, 0.44, 0.56, 0.65), 1, 4, 10))
	split.add_child(rail_panel)

	var rail_scroll := ScrollContainer.new()
	rail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_panel.add_child(rail_scroll)

	_rail_box = VBoxContainer.new()
	_rail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rail_box.add_theme_constant_override("separation", 6)
	rail_scroll.add_child(_rail_box)

	# W3: List Viewport (Grouped 5-column Tile Grid)
	var list_panel := PanelContainer.new()
	list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.052, 0.085, 0.94), Color(0.32, 0.44, 0.56, 0.65), 1, 4, 12))
	split.add_child(list_panel)

	var list_scroll := ScrollContainer.new()
	list_scroll.name = "CollectionScroll"
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.follow_focus = true
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_child(list_scroll)

	_grid_root = VBoxContainer.new()
	_grid_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_root.add_theme_constant_override("separation", 14)
	list_scroll.add_child(_grid_root)

func _get_thumb(plane_type: int, slug: String) -> Texture2D:
	var path := Progression.get_skin_thumb_path(plane_type, slug)
	if _thumb_cache.has(path):
		return _thumb_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_thumb_cache[path] = tex
	return tex

func refresh() -> void:
	if progression == null:
		return
	var stats := progression.get_summary_stats()
	if _owned_badge:
		_owned_badge.text = "OWNED: %d / %d SKINS" % [stats.unlocked_skins, stats.total_skins]
	_rebuild_rail()
	_rebuild_grid()

func _rebuild_rail() -> void:
	for c in _rail_box.get_children():
		c.queue_free()

	var hdr := Label.new()
	hdr.text = "AIRCRAFT CATEGORIES"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", Color("efc87f"))
	_rail_box.add_child(hdr)

	var all_btn := Button.new()
	all_btn.text = "ALL AIRCRAFT"
	all_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	all_btn.custom_minimum_size.y = 34
	if selected_category == -1:
		all_btn.add_theme_color_override("font_color", Color("ffdf80"))
	all_btn.pressed.connect(func():
		selected_category = -1
		refresh()
	)
	_rail_box.add_child(all_btn)

	for p_type in range(6):
		var meta: Dictionary = Progression.AIRCRAFT_META[p_type]
		var cnt: int = progression.get_plane_unlocked_skin_count(p_type)
		var btn := Button.new()
		btn.text = "%s   (%d/%d)" % [meta.short, cnt, Progression.SKIN_CATALOG.size()]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size.y = 34
		if selected_category == p_type:
			btn.add_theme_color_override("font_color", Color("ffdf80"))
		btn.pressed.connect(func():
			selected_category = p_type
			refresh()
		)
		_rail_box.add_child(btn)

func _rebuild_grid() -> void:
	for c in _grid_root.get_children():
		c.queue_free()

	var planes_to_show: Array[int] = []
	if selected_category >= 0:
		planes_to_show.append(selected_category)
	else:
		for i in range(6):
			planes_to_show.append(i)

	for p_type in planes_to_show:
		var pmeta: Dictionary = Progression.AIRCRAFT_META[p_type]
		var equipped_slug: String = progression.get_equipped_skin(p_type)
		var eq_meta := Progression.get_skin_meta(equipped_slug)
		var unlocked_cnt: int = progression.get_plane_unlocked_skin_count(p_type)

		# H5: Group Title Band
		var band := PanelContainer.new()
		band.custom_minimum_size.y = 52
		band.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.10, 0.15, 0.95), Color("efc87f") * Color(1, 1, 1, 0.35), 1, 3, 8))
		_grid_root.add_child(band)

		var bcol := VBoxContainer.new()
		bcol.add_theme_constant_override("separation", 1)
		band.add_child(bcol)

		var gtitle := Label.new()
		gtitle.text = "%s   ·   %d / %d UNLOCKED" % [pmeta.name, unlocked_cnt, Progression.SKIN_CATALOG.size()]
		gtitle.add_theme_font_size_override("font_size", 15)
		gtitle.add_theme_color_override("font_color", Color("fff9ed"))
		bcol.add_child(gtitle)

		var gsub := Label.new()
		gsub.text = "EQUIPPED: %s — %s" % [eq_meta.name, eq_meta.finish_desc]
		gsub.add_theme_font_size_override("font_size", 11)
		gsub.add_theme_color_override("font_color", Color("b8d0e4"))
		bcol.add_child(gsub)

		# Wrap the livery cards to the available width.
		var grid := HFlowContainer.new()
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 16)
		grid.add_theme_constant_override("v_separation", 16)
		_grid_root.add_child(grid)

		var shown_any := false
		for skin in Progression.SKIN_CATALOG:
			var slug: String = skin.slug
			var unlocked: bool = progression.is_skin_unlocked(p_type, slug)
			if show_owned_only and not unlocked:
				continue
			shown_any = true
			var is_equipped: bool = (slug == equipped_slug)
			grid.add_child(_make_tile(p_type, skin, unlocked, is_equipped))

		if not shown_any:
			var empty_lbl := Label.new()
			empty_lbl.text = "No owned skins match this filter."
			empty_lbl.add_theme_color_override("font_color", Color("8899aa"))
			_grid_root.add_child(empty_lbl)

func _make_tile(plane_type: int, skin: Dictionary, unlocked: bool, is_equipped: bool) -> Control:
	var slug: String = skin.slug
	var rarity_col: Color = Progression.RARITY_COLORS.get(skin.rarity, Color.WHITE)
	var border_col := Color("ffcf55") if is_equipped else (rarity_col * Color(1, 1, 1, 0.72) if unlocked else Color(0.28, 0.34, 0.42, 0.55))
	var bg_col := Color(0.08, 0.13, 0.19, 0.96) if is_equipped else (Color(0.055, 0.09, 0.135, 0.94) if unlocked else Color(0.035, 0.048, 0.068, 0.85))

	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(185, 224)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var idle_style := _panel_style(bg_col, border_col, 2 if is_equipped else 1, 5, 8)
	var hover_bg := Color(0.11, 0.21, 0.30, 0.98) if unlocked else Color(0.06, 0.09, 0.13, 0.94)
	var hover_border := Color("ffe082") if unlocked else Color("efc87f") * Color(1, 1, 1, 0.72)
	var hover_style := _panel_style(hover_bg, hover_border, 2, 5, 8)
	tile.add_theme_stylebox_override("panel", idle_style)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	tile.add_child(v)

	# Top row: Z1 Swatch square (24x24) + Rarity label
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)

	var swatch := ColorRect.new()
	swatch.color = skin.swatch if unlocked else skin.swatch * Color(0.5, 0.5, 0.5, 0.8)
	swatch.custom_minimum_size = Vector2(24, 24)
	top.add_child(swatch)

	var r_lbl := Label.new()
	r_lbl.text = str(skin.rarity)
	r_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r_lbl.add_theme_font_size_override("font_size", 10)
	r_lbl.add_theme_color_override("font_color", rarity_col if unlocked else rarity_col * Color(0.65, 0.65, 0.65, 0.8))
	top.add_child(r_lbl)

	# Center: Livery preview image slot
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(160, 122)
	thumb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.texture = _get_thumb(plane_type, slug)
	thumb.modulate = Color.WHITE if unlocked else Color(0.38, 0.42, 0.48, 0.72)
	v.add_child(thumb)

	# Bottom row: Skin name + Equipped / Locked badge
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 6)
	v.add_child(bot)

	var name_lbl := Label.new()
	name_lbl.text = str(skin.name)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color("fff9ed") if unlocked else Color("7d8a98"))
	bot.add_child(name_lbl)

	var st_lbl := Label.new()
	st_lbl.text = "★ EQP" if is_equipped else ("OWNED" if unlocked else "LOCKED")
	st_lbl.add_theme_font_size_override("font_size", 10)
	st_lbl.add_theme_color_override("font_color", Color("ffcf55") if is_equipped else (Color("55e8a0") if unlocked else Color("ff6b6b")))
	bot.add_child(st_lbl)

	# Invisible click overlay button spanning the tile
	var btn := Button.new()
	btn.flat = true
	btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func(): tile.add_theme_stylebox_override("panel", hover_style))
	btn.mouse_exited.connect(func(): tile.add_theme_stylebox_override("panel", idle_style))
	btn.focus_entered.connect(func(): tile.add_theme_stylebox_override("panel", hover_style))
	btn.focus_exited.connect(func(): tile.add_theme_stylebox_override("panel", idle_style))
	btn.pressed.connect(func():
		if unlocked:
			progression.equip_skin(plane_type, slug)
			if _hint_label:
				_hint_label.text = "Equipped %s on %s." % [skin.name, Progression.AIRCRAFT_META[plane_type].name]
			skin_equipped.emit(plane_type, slug)
			refresh()
		else:
			var ach := Progression.get_achievement_def(str(skin.achievement_id))
			var prog := progression.get_achievement_progress(plane_type, str(skin.achievement_id))
			if _hint_label and not ach.is_empty():
				_hint_label.text = "LOCKED (%s) — Complete [%s]: %s (%d/%d)" % [
					Progression.AIRCRAFT_META[plane_type].short, ach.title, ach.desc, prog.current, prog.target
				]
	)
	tile.add_child(btn)
	return tile
