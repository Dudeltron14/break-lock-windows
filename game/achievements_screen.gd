extends Control

# ==============================================================================
# ACHIEVEMENTS SCREEN (game/achievements_screen.gd)
# Implements UI-ACH-001 Dimensional Drawing:
#   Summary panel + meter + 4 rarity counts (H2) -> Column header (H3) -> Rows (H5)
# ==============================================================================

const Progression = preload("res://progression.gd")

signal back_requested
signal collection_requested

var progression: ProgressionManager
var filter_plane: int = -1 # -1 = ALL AIRCRAFT, 0..5 = specific plane

var _summary_sub: Label
var _summary_count: Label
var _summary_bar: ProgressBar
var _rarity_labels: Dictionary = {}
var _plane_filter: OptionButton
var _rows_box: VBoxContainer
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

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 60)
	margin.add_theme_constant_override("margin_right", 60)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var col := VBoxContainer.new()
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)

	# --- H2: SUMMARY PANEL + METER + 4 RARITY COUNTS ---
	var sum_panel := PanelContainer.new()
	sum_panel.custom_minimum_size.y = 124
	sum_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.042, 0.075, 0.118, 0.96), Color("efc87f") * Color(1, 1, 1, 0.55), 1, 5, 14))
	col.add_child(sum_panel)

	var sum_row := HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 18)
	sum_panel.add_child(sum_row)

	var left_sum := VBoxContainer.new()
	left_sum.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_sum.add_theme_constant_override("separation", 8)
	sum_row.add_child(left_sum)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	left_sum.add_child(top_bar)

	var back_btn := Button.new()
	back_btn.name = "Back"
	back_btn.text = "◀  BACK"
	back_btn.custom_minimum_size = Vector2(102, 34)
	back_btn.pressed.connect(func(): back_requested.emit())
	top_bar.add_child(back_btn)

	var title := Label.new()
	title.text = "PILOT ACHIEVEMENTS & SKIN UNLOCKS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color("fff9ed"))
	top_bar.add_child(title)

	var col_btn := Button.new()
	col_btn.name = "OpenCollection"
	col_btn.text = "COLLECTION →"
	col_btn.custom_minimum_size = Vector2(145, 34)
	col_btn.pressed.connect(func(): collection_requested.emit())
	top_bar.add_child(col_btn)

	_summary_sub = Label.new()
	_summary_sub.text = "0 / 42 COMPLETED  (0%)  ·  Challenges unlock skins ONLY for the aircraft you fly."
	_summary_sub.add_theme_font_size_override("font_size", 12)
	_summary_sub.add_theme_color_override("font_color", Color("d8cab4"))
	left_sum.add_child(_summary_sub)

	# W4 x H7: Summary Progress Meter
	_summary_bar = ProgressBar.new()
	_summary_bar.min_value = 0.0
	_summary_bar.max_value = 100.0
	_summary_bar.show_percentage = false
	_summary_bar.custom_minimum_size.y = 20
	left_sum.add_child(_summary_bar)

	# Count Box
	var cnt_panel := PanelContainer.new()
	cnt_panel.custom_minimum_size = Vector2(96, 90)
	cnt_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.045, 0.075, 0.95), Color("efc87f") * Color(1, 1, 1, 0.4), 1, 4, 8))
	sum_row.add_child(cnt_panel)

	_summary_count = Label.new()
	_summary_count.text = "0 / 42"
	_summary_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_summary_count.add_theme_font_size_override("font_size", 20)
	_summary_count.add_theme_color_override("font_color", Color("ffdf80"))
	cnt_panel.add_child(_summary_count)

	# 5 Rarity Counters
	var rar_panel := PanelContainer.new()
	rar_panel.custom_minimum_size = Vector2(180, 108)
	rar_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.045, 0.075, 0.95), Color(0.32, 0.44, 0.56, 0.6), 1, 4, 8))
	sum_row.add_child(rar_panel)

	var rar_box := VBoxContainer.new()
	rar_box.add_theme_constant_override("separation", 2)
	rar_panel.add_child(rar_box)
	for r_name in ["COMMON", "RARE", "EPIC", "LEGENDARY", "MYTHIC"]:
		var rl := Label.new()
		rl.text = "%-10s 0 / 0" % r_name
		rl.add_theme_font_size_override("font_size", 11)
		rl.add_theme_color_override("font_color", Progression.RARITY_COLORS[r_name])
		rar_box.add_child(rl)
		_rarity_labels[r_name] = rl

	# --- W2 LIST FRAME (H3 HEADER + H4 SCROLLABLE BODY) ---
	var list_frame := PanelContainer.new()
	list_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_frame.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.052, 0.085, 0.95), Color(0.32, 0.44, 0.56, 0.65), 1, 5, 0))
	col.add_child(list_frame)

	var lcol := VBoxContainer.new()
	lcol.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lcol.add_theme_constant_override("separation", 0)
	list_frame.add_child(lcol)

	# H3: Column Header Bar
	var hdr_panel := PanelContainer.new()
	hdr_panel.custom_minimum_size.y = 46
	hdr_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.055, 0.09, 0.14, 0.98), Color(0.35, 0.48, 0.62, 0.5), 1, 0, 10))
	lcol.add_child(hdr_panel)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	hdr_panel.add_child(hrow)

	_plane_filter = OptionButton.new()
	_plane_filter.name = "AircraftFilter"
	_plane_filter.custom_minimum_size = Vector2(210, 28)
	_plane_filter.add_item("ALL AIRCRAFT (42)", -1)
	for p_type in range(6):
		_plane_filter.add_item(Progression.AIRCRAFT_META[p_type].name, p_type)
	_plane_filter.item_selected.connect(func(idx: int):
		filter_plane = _plane_filter.get_item_id(idx)
		_rebuild_rows()
	)
	hrow.add_child(_plane_filter)

	var h_desc := Label.new()
	h_desc.text = "ACHIEVEMENT & SKIN REWARD"
	h_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_desc.add_theme_font_size_override("font_size", 12)
	h_desc.add_theme_color_override("font_color", Color("efc87f"))
	hrow.add_child(h_desc)

	var h_pct := Label.new()
	h_pct.text = "PROGRESS"
	h_pct.custom_minimum_size.x = 90
	h_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_pct.add_theme_font_size_override("font_size", 12)
	h_pct.add_theme_color_override("font_color", Color("efc87f"))
	hrow.add_child(h_pct)

	var h_date := Label.new()
	h_date.text = "UNLOCKED"
	h_date.custom_minimum_size.x = 135
	h_date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_date.add_theme_font_size_override("font_size", 12)
	h_date.add_theme_color_override("font_color", Color("efc87f"))
	hrow.add_child(h_date)

	# H4: Scrollable List Body
	var scroll := ScrollContainer.new()
	scroll.name = "AchievementsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lcol.add_child(scroll)

	var row_margin := MarginContainer.new()
	row_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_margin.add_theme_constant_override("margin_left", 18)
	row_margin.add_theme_constant_override("margin_right", 18)
	row_margin.add_theme_constant_override("margin_top", 14)
	row_margin.add_theme_constant_override("margin_bottom", 14)
	scroll.add_child(row_margin)

	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 14)
	row_margin.add_child(_rows_box)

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
	var st := progression.get_summary_stats()
	_summary_sub.text = "%d / %d COMPLETED  (%.0f%%)  ·  Skins unlock exclusively for the aircraft you fly when earned." % [st.completed, st.total, st.percent]
	_summary_count.text = "%d / %d" % [st.completed, st.total]
	_summary_bar.value = st.percent
	for r_name in _rarity_labels:
		var lbl: Label = _rarity_labels[r_name]
		lbl.text = "%-10s %d / %d" % [r_name, int(st.rarity_done.get(r_name, 0)), int(st.rarity_tot.get(r_name, 0))]
	_rebuild_rows()

func _rebuild_rows() -> void:
	for c in _rows_box.get_children():
		c.queue_free()

	var planes: Array[int] = []
	if filter_plane >= 0:
		planes.append(filter_plane)
	else:
		for i in range(6):
			planes.append(i)

	for p_type in planes:
		var pmeta: Dictionary = Progression.AIRCRAFT_META[p_type]
		for def in Progression.ACHIEVEMENT_DEFS:
			var prog := progression.get_achievement_progress(p_type, def.id)
			var date_str := progression.get_achievement_date(p_type, def.id)
			var skin_meta := Progression.get_skin_meta(def.skin)
			_rows_box.add_child(_make_row(p_type, pmeta, def, skin_meta, prog, date_str))

func _make_row(plane_type: int, pmeta: Dictionary, def: Dictionary, skin_meta: Dictionary, prog: Dictionary, date_str: String) -> Control:
	var unlocked: bool = bool(prog.unlocked)
	var rarity_col: Color = Progression.RARITY_COLORS.get(def.rarity, Color.WHITE)
	var bg := Color(0.06, 0.105, 0.155, 0.96) if unlocked else Color(0.04, 0.065, 0.10, 0.92)
	var border := rarity_col * Color(1, 1, 1, 0.85) if unlocked else Color(0.28, 0.36, 0.45, 0.5)

	# H5: Representative Row (112px tall)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = 112
	panel.add_theme_stylebox_override("panel", _panel_style(bg, border, 2 if unlocked else 1, 5, 10))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)

	# W6 x H9: Badge / Skin Reward Preview Slot (shows unlocked skin once completed!)
	var badge_box := PanelContainer.new()
	badge_box.custom_minimum_size = Vector2(92, 92)
	badge_box.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.04, 0.065, 0.95), rarity_col * Color(1, 1, 1, 0.7 if unlocked else 0.35), 1, 4, 4))
	row.add_child(badge_box)

	var thumb := TextureRect.new()
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.texture = _get_thumb(plane_type, def.skin)
	thumb.modulate = Color.WHITE if unlocked else Color(0.22, 0.26, 0.32, 0.55)
	badge_box.add_child(thumb)

	# Center FLEX: Title, Description, Reward tag & Progress bar (W5 x H8)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 4)
	row.add_child(center)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	center.add_child(title_row)

	var t_lbl := Label.new()
	t_lbl.text = "[%s]  %s" % [pmeta.short, def.title]
	t_lbl.add_theme_font_size_override("font_size", 15)
	t_lbl.add_theme_color_override("font_color", Color("fff9ed") if unlocked else Color("c8d4e0"))
	title_row.add_child(t_lbl)

	var rew_lbl := Label.new()
	rew_lbl.text = "★ UNLOCKED: %s" % skin_meta.name if unlocked else "REWARD: %s SKIN (%s)" % [skin_meta.name, def.rarity]
	rew_lbl.add_theme_font_size_override("font_size", 11)
	rew_lbl.add_theme_color_override("font_color", Color("55f0a5") if unlocked else rarity_col)
	title_row.add_child(rew_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = str(def.desc)
	desc_lbl.add_theme_font_size_override("font_size", 12)
	desc_lbl.add_theme_color_override("font_color", Color("b8c8d8"))
	center.add_child(desc_lbl)

	if int(prog.target) > 1 or not unlocked:
		var pbar := ProgressBar.new()
		pbar.min_value = 0.0
		pbar.max_value = float(prog.target)
		pbar.value = float(prog.current)
		pbar.show_percentage = false
		pbar.custom_minimum_size = Vector2(0, 16)
		center.add_child(pbar)

	# Right columns: % + Date
	var pct_lbl := Label.new()
	pct_lbl.text = "%d%%" % roundi(float(prog.ratio) * 100.0)
	pct_lbl.custom_minimum_size.x = 90
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pct_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pct_lbl.add_theme_font_size_override("font_size", 16)
	pct_lbl.add_theme_color_override("font_color", Color("55f0a5") if unlocked else Color("99aabb"))
	row.add_child(pct_lbl)

	var date_lbl := Label.new()
	date_lbl.text = date_str if (unlocked and not date_str.is_empty()) else ("%d / %d" % [prog.current, prog.target])
	date_lbl.custom_minimum_size.x = 135
	date_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	date_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	date_lbl.add_theme_font_size_override("font_size", 12)
	date_lbl.add_theme_color_override("font_color", Color("ffdf80") if unlocked else Color("778899"))
	row.add_child(date_lbl)

	return panel
