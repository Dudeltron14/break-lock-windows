extends PanelContainer

# ==============================================================================
# POST-MATCH SUMMARY & SKIN PROGRESSION DEBRIEF (game/post_match_screen.gd)
# Shows last-game performance stats + per-skin progress journey for the plane flown
# ==============================================================================

const Progression = preload("res://progression.gd")

signal return_to_lobby_requested
signal play_again_requested
signal open_collection_requested
signal main_menu_requested

var _progression: ProgressionManager = null
var _thumb_cache: Dictionary = {}

var _result_label: Label
var _subtitle_label: Label
var _stats_row: HBoxContainer
var _leaderboard_panel: PanelContainer
var _team_score_label: Label
var _leaderboard_rows: VBoxContainer
var _skins_grid: GridContainer
var _footer_hint: Label
var _btn_primary: Button
var _btn_secondary: Button
var _btn_collection: Button
var _btn_menu: Button

var _is_multiplayer: bool = false
var _is_host: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.025, 0.048, 0.078, 0.96)
	bg.set_content_margin_all(24)
	add_theme_stylebox_override("panel", bg)
	_build_ui()

func _panel_style(bg_col: Color, border_col: Color, border_w: int = 1, radius: int = 6, pad: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg_col
	s.border_color = border_col
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s

func _get_thumb(plane_type: int, slug: String) -> Texture2D:
	var key := "%d:%s" % [plane_type, slug]
	if _thumb_cache.has(key):
		return _thumb_cache[key]
	var path := Progression.get_skin_thumb_path(plane_type, slug)
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_thumb_cache[key] = tex
	return tex

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	# Header banner
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.095, 0.145, 0.96), Color("efc87f"), 2, 6, 14))
	root.add_child(header)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	header.add_child(hv)

	_result_label = Label.new()
	_result_label.text = "MATCH COMPLETE"
	_result_label.add_theme_font_size_override("font_size", 30)
	_result_label.add_theme_color_override("font_color", Color("ffdf80"))
	hv.add_child(_result_label)

	_subtitle_label = Label.new()
	_subtitle_label.text = "POST-MATCH DEBRIEF & SKIN PROGRESSION"
	_subtitle_label.add_theme_font_size_override("font_size", 14)
	_subtitle_label.add_theme_color_override("font_color", Color("b8d0e4"))
	hv.add_child(_subtitle_label)

	# Performance Stats Strip
	_stats_row = HBoxContainer.new()
	_stats_row.add_theme_constant_override("separation", 10)
	root.add_child(_stats_row)

	# Final Match Leaderboard & Team Score Panel
	_leaderboard_panel = PanelContainer.new()
	_leaderboard_panel.name = "FinalLeaderboardPanel"
	_leaderboard_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.06, 0.10, 0.94), Color(0.28, 0.48, 0.65, 0.65), 1, 6, 10))
	root.add_child(_leaderboard_panel)
	var lb_vb := VBoxContainer.new()
	lb_vb.add_theme_constant_override("separation", 6)
	_leaderboard_panel.add_child(lb_vb)
	var lb_hdr := HBoxContainer.new()
	lb_vb.add_child(lb_hdr)
	var lb_title := Label.new()
	lb_title.text = "FINAL MATCH LEADERBOARD"
	lb_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb_title.add_theme_font_size_override("font_size", 14)
	lb_title.add_theme_color_override("font_color", Color("efd19a"))
	lb_hdr.add_child(lb_title)
	_team_score_label = Label.new()
	_team_score_label.name = "TeamScoreLabel"
	_team_score_label.add_theme_font_size_override("font_size", 14)
	_team_score_label.add_theme_color_override("font_color", Color("8bd9ff"))
	lb_hdr.add_child(_team_score_label)
	var lb_scroll := ScrollContainer.new()
	lb_scroll.custom_minimum_size.y = 110
	lb_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb_vb.add_child(lb_scroll)
	_leaderboard_rows = VBoxContainer.new()
	_leaderboard_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leaderboard_rows.add_theme_constant_override("separation", 3)
	lb_scroll.add_child(_leaderboard_rows)

	# Section Title for Skin Journey
	var journey_lbl := Label.new()
	journey_lbl.text = "AIRCRAFT SKIN UNLOCK JOURNEY"
	journey_lbl.add_theme_font_size_override("font_size", 16)
	journey_lbl.add_theme_color_override("font_color", Color("efd19a"))
	root.add_child(journey_lbl)

	# Scrollable 3-column grid of all 6 unlockable skins for the flown aircraft
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	_skins_grid = GridContainer.new()
	_skins_grid.columns = 3
	_skins_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skins_grid.add_theme_constant_override("h_separation", 14)
	_skins_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_skins_grid)

	# Footer action bar
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)

	_footer_hint = Label.new()
	_footer_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_hint.add_theme_font_size_override("font_size", 13)
	_footer_hint.add_theme_color_override("font_color", Color("9ec0d8"))
	footer.add_child(_footer_hint)

	_btn_collection = Button.new()
	_btn_collection.name = "OpenCollection"
	_btn_collection.text = "COLLECTION & SKINS"
	_btn_collection.custom_minimum_size = Vector2(200, 42)
	_btn_collection.pressed.connect(func(): open_collection_requested.emit())
	footer.add_child(_btn_collection)

	_btn_primary = Button.new()
	_btn_primary.name = "PrimaryAction"
	_btn_primary.theme_type_variation = &"PrimaryMenuButton"
	_btn_primary.text = "RETURN TO LOBBY"
	_btn_primary.custom_minimum_size = Vector2(230, 42)
	_btn_primary.pressed.connect(func():
		if _is_multiplayer:
			return_to_lobby_requested.emit()
		else:
			play_again_requested.emit()
	)
	footer.add_child(_btn_primary)

	_btn_secondary = Button.new()
	_btn_secondary.name = "SecondaryAction"
	_btn_secondary.text = "MAIN MENU"
	_btn_secondary.custom_minimum_size = Vector2(170, 42)
	_btn_secondary.pressed.connect(func(): main_menu_requested.emit())
	footer.add_child(_btn_secondary)

func show_summary(
	progression: ProgressionManager,
	summary: Dictionary,
	pre_stats: Dictionary,
	pre_unlocked: Dictionary,
	is_multiplayer: bool,
	is_host: bool
) -> void:
	_progression = progression
	_is_multiplayer = is_multiplayer
	_is_host = is_host

	var plane_type: int = clampi(int(summary.get("plane_type", 0)), 0, 5)
	var pmeta: Dictionary = Progression.AIRCRAFT_META.get(plane_type, Progression.AIRCRAFT_META[0])
	var won: bool = bool(summary.get("won", false))
	var placement: int = int(summary.get("placement", 1))
	var total_pilots: int = maxi(1, int(summary.get("total_pilots", 1)))
	var map_label: String = str(summary.get("map_label", "COMBAT ZONE"))
	var mode_label: String = str(summary.get("mode_label", "URBAN FFA"))

	if won:
		_result_label.text = "★ VICTORY  ·  #%d OF %d" % [placement, total_pilots]
		_result_label.add_theme_color_override("font_color", Color("ffdf66"))
	else:
		_result_label.text = "MATCH COMPLETE  ·  #%d OF %d" % [placement, total_pilots]
		_result_label.add_theme_color_override("font_color", Color("9cd6ff"))

	_subtitle_label.text = "%s   |   %s   |   AIRCRAFT FLOWN: %s" % [map_label.to_upper(), mode_label.to_upper(), pmeta.name]

	# Populate stats strip
	for c in _stats_row.get_children():
		c.queue_free()

	var kills: int = int(summary.get("kills", 0))
	var gun_kills: int = int(summary.get("gun_kills", 0))
	var assists: int = int(summary.get("assists", 0))
	var deaths: int = int(summary.get("deaths", 0))
	var kd: float = float(kills) if deaths == 0 else float(kills) / float(deaths)
	var streak: int = int(summary.get("best_streak", 0))
	var evasions: int = int(summary.get("evasions", 0))

	var cards := [
		["KILLS", str(kills), Color("55e8a0")],
		["GUN KILLS", str(gun_kills), Color("ffcf55")],
		["ASSISTS", str(assists), Color("8bd9ff")],
		["DEATHS", str(deaths), Color("ff7a7a")],
		["K/D RATIO", "%.2f" % kd, Color("f4f1e7")],
		["BEST STREAK", str(streak), Color("ff9e55")],
		["EVASIONS", str(evasions), Color("b088ff")],
	]
	for card in cards:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", _panel_style(Color(0.045, 0.08, 0.125, 0.94), Color(0.24, 0.42, 0.56, 0.55), 1, 5, 10))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		pc.add_child(vb)
		var l_val := Label.new()
		l_val.text = card[1]
		l_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_val.add_theme_font_size_override("font_size", 24)
		l_val.add_theme_color_override("font_color", card[2])
		vb.add_child(l_val)
		var l_key := Label.new()
		l_key.text = card[0]
		l_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_key.add_theme_font_size_override("font_size", 11)
		l_key.add_theme_color_override("font_color", Color("9bb4c8"))
		vb.add_child(l_key)
		_stats_row.add_child(pc)

	# Populate Final Leaderboard & Team Scores
	if is_instance_valid(_leaderboard_rows):
		for c in _leaderboard_rows.get_children():
			_leaderboard_rows.remove_child(c)
			c.queue_free()
		var entries: Array = summary.get("entries", [])
		var team_scores: Dictionary = summary.get("team_scores", {})
		var win_team: int = int(summary.get("win_team", 0))
		var local_pid: int = int(summary.get("local_id", 0))
		if _team_score_label:
			var custom_banner: String = str(summary.get("score_banner", ""))
			if not custom_banner.is_empty():
				_team_score_label.text = custom_banner
				_team_score_label.visible = true
			elif not team_scores.is_empty():
				var b_sc: int = int(team_scores.get(1, 0))
				var r_sc: int = int(team_scores.get(2, 0))
				var w_tag := "  ·  BLUE WINS" if win_team == 1 else ("  ·  RED WINS" if win_team == 2 else "")
				_team_score_label.text = "BLUE %d  —  %d RED%s" % [b_sc, r_sc, w_tag]
				_team_score_label.visible = true
			else:
				_team_score_label.visible = false
		_leaderboard_panel.visible = not entries.is_empty()
		for idx in range(entries.size()):
			var e: Dictionary = entries[idx]
			var is_me: bool = (local_pid > 0 and int(e.get("id", -1)) == local_pid)
			var e_team: int = int(e.get("team", 0))
			var r_row := HBoxContainer.new()
			r_row.add_theme_constant_override("separation", 10)
			var l_rank := Label.new()
			l_rank.text = "#%d" % (idx + 1)
			l_rank.custom_minimum_size.x = 34
			l_rank.add_theme_font_size_override("font_size", 13)
			l_rank.add_theme_color_override("font_color", Color("ffdf66") if idx == 0 else Color("9bb4c8"))
			r_row.add_child(l_rank)
			var l_name := Label.new()
			var t_pref := "[BLUE] " if e_team == 1 else ("[RED] " if e_team == 2 else "")
			var clean_name: String = str(e.get("name", "Pilot")).trim_suffix(" (You)")
			l_name.text = t_pref + clean_name + (" (YOU)" if is_me else "")
			l_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l_name.add_theme_font_size_override("font_size", 13)
			l_name.add_theme_color_override("font_color", Color("ffdf66") if is_me else (Color("7cc8ff") if e_team == 1 else (Color("ff8a7a") if e_team == 2 else Color("f4f1e7"))))
			r_row.add_child(l_name)
			var l_stat := Label.new()
			var is_gate_race: bool = (int(summary.get("game_mode", -1)) == 2) or (mode_label.to_upper() == "GATE RACE")
			if is_gate_race and e.has("time"):
				l_stat.text = "%.1fs" % float(e.get("time", 0.0))
			elif e.has("kills"):
				l_stat.text = "%d K  ·  %d A  ·  %d D  ·  %d PTS" % [int(e.get("kills", 0)), int(e.get("assists", 0)), int(e.get("deaths", 0)), int(e.get("score", 0))]
			elif e.has("time"):
				l_stat.text = "%.1fs" % float(e.get("time", 0.0))
			else:
				l_stat.text = str(e.get("score", 0))
			l_stat.add_theme_font_size_override("font_size", 13)
			l_stat.add_theme_color_override("font_color", Color("55e8a0") if is_me else Color("cfe2f2"))
			r_row.add_child(l_stat)
			_leaderboard_rows.add_child(r_row)

	# Populate skin progression cards for the flown aircraft
	for c in _skins_grid.get_children():
		c.queue_free()

	var newly_unlocked_count := 0
	for def in Progression.ACHIEVEMENT_DEFS:
		var ach_id: String = str(def.id)
		var skin_slug: String = str(def.skin)
		var smeta: Dictionary = Progression.get_skin_meta(skin_slug)
		var rarity_col: Color = Progression.RARITY_COLORS.get(def.rarity, Color.WHITE)
		var prog: Dictionary = _progression.get_achievement_progress(plane_type, ach_id) if _progression else {"current": 0, "target": int(def.target), "ratio": 0.0, "unlocked": false}
		var was_unlocked: bool = pre_unlocked.has(ach_id)
		var is_unlocked: bool = bool(prog.unlocked)
		var just_unlocked: bool = is_unlocked and not was_unlocked
		if just_unlocked:
			newly_unlocked_count += 1

		var stat_key: String = str(def.stat)
		var before_val: int = int(pre_stats.get(stat_key, 0))
		var after_val: int = int(prog.current)
		var delta_val: int = maxi(0, after_val - before_val)

		var border_col := Color("ffcf55") if just_unlocked else (rarity_col * Color(1, 1, 1, 0.78) if is_unlocked else Color(0.24, 0.36, 0.48, 0.65))
		var bg_col := Color(0.09, 0.13, 0.08, 0.96) if just_unlocked else (Color(0.05, 0.09, 0.14, 0.95) if is_unlocked else Color(0.04, 0.068, 0.105, 0.92))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _panel_style(bg_col, border_col, 2 if just_unlocked else 1, 6, 10))
		_skins_grid.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(92, 68)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.texture = _get_thumb(plane_type, skin_slug)
		thumb.modulate = Color.WHITE if is_unlocked else Color(0.55, 0.60, 0.68, 0.85)
		row.add_child(thumb)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)

		var top_r := HBoxContainer.new()
		info.add_child(top_r)
		var title_l := Label.new()
		title_l.text = "%s  (%s)" % [smeta.name, def.title]
		title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_l.clip_text = true
		title_l.add_theme_font_size_override("font_size", 13)
		title_l.add_theme_color_override("font_color", Color("ffdf66") if just_unlocked else Color("fff9ed"))
		top_r.add_child(title_l)

		var badge := Label.new()
		if just_unlocked:
			badge.text = "★ UNLOCKED!"
			badge.add_theme_color_override("font_color", Color("ffcf55"))
		elif is_unlocked:
			badge.text = "OWNED"
			badge.add_theme_color_override("font_color", Color("55e8a0"))
		else:
			badge.text = str(def.rarity)
			badge.add_theme_color_override("font_color", rarity_col)
		badge.add_theme_font_size_override("font_size", 11)
		top_r.add_child(badge)

		var desc_l := Label.new()
		desc_l.text = str(def.desc)
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.add_theme_font_size_override("font_size", 11)
		desc_l.add_theme_color_override("font_color", Color("9ab4c8"))
		info.add_child(desc_l)

		var bar_row := HBoxContainer.new()
		bar_row.add_theme_constant_override("separation", 8)
		info.add_child(bar_row)

		var pbar := ProgressBar.new()
		pbar.min_value = 0.0
		pbar.max_value = float(prog.target)
		pbar.value = float(prog.current)
		pbar.show_percentage = false
		pbar.custom_minimum_size = Vector2(0, 14)
		pbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = Color("ffcf55") if just_unlocked else (Color("48d890") if is_unlocked else Color("3ba8f0"))
		fill_sb.set_corner_radius_all(3)
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(0.08, 0.13, 0.19, 1.0)
		bg_sb.set_corner_radius_all(3)
		pbar.add_theme_stylebox_override("fill", fill_sb)
		pbar.add_theme_stylebox_override("background", bg_sb)
		bar_row.add_child(pbar)

		var pct_l := Label.new()
		var delta_str := " (+%d)" % delta_val if delta_val > 0 else ""
		pct_l.text = "%d / %d%s" % [int(prog.current), int(prog.target), delta_str]
		pct_l.add_theme_font_size_override("font_size", 12)
		pct_l.add_theme_color_override("font_color", Color("55e8a0") if delta_val > 0 else Color("d8e6f2"))
		bar_row.add_child(pct_l)

	# Configure footer buttons for Multiplayer vs Singleplayer
	if is_multiplayer:
		_btn_collection.hide()
		_btn_primary.text = "RETURN ALL TO LOBBY" if is_host else "RETURN TO LOBBY"
		_btn_secondary.text = "DISCONNECT"
		_footer_hint.text = (
			"You unlocked %d new skin(s) on %s! Return to the lobby to pick planes and start the next round." % [newly_unlocked_count, pmeta.short]
			if newly_unlocked_count > 0 else
			"All pilots remain connected. Return to the lobby when ready for the next sortie."
		)
	else:
		_btn_collection.show()
		_btn_primary.text = "FLY AGAIN"
		_btn_secondary.text = "MAIN MENU"
		_footer_hint.text = (
			"★ %d new skin(s) unlocked on %s! Check Collection & Skins to equip." % [newly_unlocked_count, pmeta.short]
			if newly_unlocked_count > 0 else
			"Progress saved automatically for %s." % pmeta.name
		)

	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_btn_primary.grab_focus()
