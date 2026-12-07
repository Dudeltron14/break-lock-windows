extends PanelContainer

# ==============================================================================
# MULTIPLAYER LOBBY, CHAT & SYNCHRONIZED LOADING OVERLAY (game/mp_lobby_ui.gd)
# ==============================================================================

signal plane_selected(plane_idx: int)
signal wso_pilot_selected(pilot_id: int)
signal team_selected(team_pref: int)
signal ready_toggled(is_ready: bool)
signal kick_peer_requested(peer_id: int)
signal bot_count_changed(count: int)
signal bot_personality_changed(personality_idx: int)
signal mode_changed(mode_idx: int)
signal map_changed(map_id: String)
signal weather_changed(weather_idx: int)
signal time_of_day_changed(tod_idx: int)
signal chat_submitted(text: String)
signal start_match_requested
signal leave_lobby_requested

var _header_title: Label
var _header_sub: Label
var _share_label: Label
var _copy_invite_btn: Button
var _invite_url: String = ""
var _map_value: Label
var _map_select: OptionButton
var _map_ids: Array[String] = []
var _mode_label: Label
var _mode_select: OptionButton
var _bot_label: Label
var _bot_spin: SpinBox
var _bot_personality_select: OptionButton
var _bot_personality_row: HBoxContainer
var _weather_time_label: Label
var _weather_select: OptionButton
var _time_select: OptionButton
const WEATHER_LABELS: Array[String] = ["DYNAMIC", "CLEAR", "OVERCAST", "RAINSTORM"]
const TIME_LABELS: Array[String] = ["DYNAMIC", "DAY", "SUNSET", "NIGHT", "DAWN"]
var _plane_select: OptionButton
var _seat_select: OptionButton
var _seat_pilot_ids: Array[int] = [0]
var _team_row: HBoxContainer
var _team_select: OptionButton
var _dossier_label: Label
var _ready_btn: Button
var _local_ready: bool = false
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _chat_send_btn: Button
var _roster_box: VBoxContainer
var _status_label: Label
var _start_btn: Button
var _leave_btn: Button

var _lobby_content: VBoxContainer
var _loading_overlay: PanelContainer
var _loading_title: Label
var _loading_sub: Label
var _loading_roster: VBoxContainer
var _loading_timer_label: Label

var _is_host: bool = false
var _updating_ui: bool = false
const MAX_CHAT_ENTRIES := 150
var _chat_entries: Array[String] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.022, 0.045, 0.075, 0.95)
	bg.set_content_margin_all(24)
	add_theme_stylebox_override("panel", bg)
	_build_ui()
	visibility_changed.connect(func():
		if is_visible_in_tree() and not _loading_overlay.visible:
			_plane_select.grab_focus()
	)

func _panel_style(bg_col: Color, border_col: Color, border_w: int = 1, radius: int = 6, pad: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg_col
	s.border_color = border_col
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s

func _build_ui() -> void:
	_lobby_content = VBoxContainer.new()
	var root := _lobby_content
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	# Header
	var hdr := PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", _panel_style(Color(0.045, 0.09, 0.14, 0.96), Color("efc87f"), 2, 6, 14))
	root.add_child(hdr)

	var hrow := HBoxContainer.new()
	hdr.add_child(hrow)

	var hleft := VBoxContainer.new()
	hleft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hleft.add_theme_constant_override("separation", 2)
	hrow.add_child(hleft)

	_header_title = Label.new()
	_header_title.text = "MULTIPLAYER LOBBY"
	_header_title.add_theme_font_size_override("font_size", 26)
	_header_title.add_theme_color_override("font_color", Color("fff9ed"))
	hleft.add_child(_header_title)

	_header_sub = Label.new()
	_header_sub.text = "Select your airframe and wait for the host to launch the sortie."
	_header_sub.add_theme_font_size_override("font_size", 13)
	_header_sub.add_theme_color_override("font_color", Color("b8d0e4"))
	hleft.add_child(_header_sub)

	var hright := HBoxContainer.new()
	hright.add_theme_constant_override("separation", 10)
	hrow.add_child(hright)

	_share_label = Label.new()
	_share_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_share_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_share_label.add_theme_font_size_override("font_size", 15)
	_share_label.add_theme_color_override("font_color", Color("ffdf80"))
	hright.add_child(_share_label)

	_copy_invite_btn = Button.new()
	_copy_invite_btn.name = "RoomCodeCopyButton"
	_copy_invite_btn.text = ""
	_copy_invite_btn.tooltip_text = "Click to copy Room Code to clipboard"
	_copy_invite_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_copy_invite_btn.custom_minimum_size = Vector2(210, 38)
	_copy_invite_btn.add_theme_font_size_override("font_size", 16)
	_copy_invite_btn.add_theme_color_override("font_color", Color("ffdf80"))
	_copy_invite_btn.add_theme_color_override("font_hover_color", Color("fff9ed"))
	var rc_normal := _panel_style(Color(0.08, 0.14, 0.21, 0.96), Color("efc87f"), 2, 6, 8)
	var rc_hover := _panel_style(Color(0.14, 0.24, 0.34, 0.98), Color("fff2cc"), 2, 6, 8)
	_copy_invite_btn.add_theme_stylebox_override("normal", rc_normal)
	_copy_invite_btn.add_theme_stylebox_override("hover", rc_hover)
	_copy_invite_btn.add_theme_stylebox_override("pressed", rc_hover)
	_copy_invite_btn.visible = false
	_copy_invite_btn.pressed.connect(_on_copy_invite_pressed)
	hright.add_child(_copy_invite_btn)

	# Main 2-column body: Left = Mission, Aircraft & Squadron Chat | Right = Connected Pilots Roster
	var body := HBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root.add_child(body)

	# Left column
	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.2
	left.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.068, 0.105, 0.92), Color(0.24, 0.42, 0.56, 0.55), 1, 6, 16))
	body.add_child(left)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	left.add_child(lv)

	var sec1 := Label.new()
	sec1.text = "MISSION BRIEFING"
	sec1.add_theme_font_size_override("font_size", 15)
	sec1.add_theme_color_override("font_color", Color("efd19a"))
	lv.add_child(sec1)

	var map_row := HBoxContainer.new()
	lv.add_child(map_row)
	var ml := Label.new()
	ml.text = "COMBAT ZONE:"
	ml.custom_minimum_size.x = 140
	ml.add_theme_font_size_override("font_size", 14)
	ml.add_theme_color_override("font_color", Color("9ab4c8"))
	map_row.add_child(ml)
	_map_value = Label.new()
	_map_value.text = "BIG SUR"
	_map_value.add_theme_font_size_override("font_size", 15)
	_map_value.add_theme_color_override("font_color", Color("fff9ed"))
	map_row.add_child(_map_value)
	_map_select = OptionButton.new()
	_map_select.name = "LobbyMapSelect"
	_map_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_select.item_selected.connect(func(idx: int):
		if not _updating_ui and _is_host and idx >= 0 and idx < _map_ids.size():
			map_changed.emit(_map_ids[idx])
	)
	map_row.add_child(_map_select)

	var mode_row := HBoxContainer.new()
	lv.add_child(mode_row)
	var mod_l := Label.new()
	mod_l.text = "GAME MODE:"
	mod_l.custom_minimum_size.x = 140
	mod_l.add_theme_font_size_override("font_size", 14)
	mod_l.add_theme_color_override("font_color", Color("9ab4c8"))
	mode_row.add_child(mod_l)
	_mode_label = Label.new()
	_mode_label.text = "URBAN FFA"
	_mode_label.add_theme_font_size_override("font_size", 15)
	_mode_label.add_theme_color_override("font_color", Color("ffdf80"))
	mode_row.add_child(_mode_label)
	_mode_select = OptionButton.new()
	_mode_select.name = "LobbyModeSelect"
	_mode_select.add_item("URBAN FFA · Free For All", 0)
	_mode_select.add_item("URBAN TDM · Team Deathmatch", 1)
	_mode_select.add_item("GATE RACE · 3-Lap Aerial Course", 2)
	_mode_select.add_item("REALISM TDM · Ammo, Reload & Airfield Rearm", 3)
	_mode_select.add_item("ATTACK / DEFEND · Strike Objectives vs. Defenders", 4)
	_mode_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_select.item_selected.connect(func(idx: int):
		if not _updating_ui and _is_host:
			mode_changed.emit(_mode_select.get_item_id(idx))
	)
	mode_row.add_child(_mode_select)

	var bot_row := HBoxContainer.new()
	lv.add_child(bot_row)
	var bl := Label.new()
	bl.text = "AI BOT FILL:"
	bl.custom_minimum_size.x = 140
	bl.add_theme_font_size_override("font_size", 14)
	bl.add_theme_color_override("font_color", Color("9ab4c8"))
	bot_row.add_child(bl)
	_bot_label = Label.new()
	_bot_label.text = "3 BOTS"
	_bot_label.add_theme_font_size_override("font_size", 15)
	_bot_label.add_theme_color_override("font_color", Color("8bd9ff"))
	bot_row.add_child(_bot_label)
	_bot_spin = SpinBox.new()
	_bot_spin.name = "LobbyBotSpin"
	_bot_spin.min_value = 0
	_bot_spin.max_value = 7
	_bot_spin.value = 3
	_bot_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bot_spin.value_changed.connect(func(val: float):
		if not _updating_ui and _is_host:
			bot_count_changed.emit(int(val))
	)
	bot_row.add_child(_bot_spin)

	_bot_personality_row = HBoxContainer.new()
	lv.add_child(_bot_personality_row)
	var bpl := Label.new()
	bpl.text = "AI PERSONALITY:"
	bpl.custom_minimum_size.x = 140
	bpl.add_theme_font_size_override("font_size", 14)
	bpl.add_theme_color_override("font_color", Color("9ab4c8"))
	_bot_personality_row.add_child(bpl)
	_bot_personality_select = OptionButton.new()
	_bot_personality_select.name = "LobbyBotPersonality"
	for p_lbl in ["MIXED (ALL)", "ROOKIE", "AGGRESSIVE", "BOOM & ZOOM", "ACE"]:
		_bot_personality_select.add_item(p_lbl)
	_bot_personality_select.selected = 0
	_bot_personality_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bot_personality_select.item_selected.connect(func(idx: int):
		if not _updating_ui and _is_host:
			bot_personality_changed.emit(idx)
	)
	_bot_personality_row.add_child(_bot_personality_select)

	var wx_row := HBoxContainer.new()
	wx_row.name = "WeatherTimeRow"
	wx_row.add_theme_constant_override("separation", 6)
	lv.add_child(wx_row)
	var wxl := Label.new()
	wxl.text = "WEATHER / TIME:"
	wxl.custom_minimum_size.x = 140
	wxl.add_theme_font_size_override("font_size", 14)
	wxl.add_theme_color_override("font_color", Color("9ab4c8"))
	wx_row.add_child(wxl)
	_weather_time_label = Label.new()
	_weather_time_label.name = "LobbyWeatherTimeValue"
	_weather_time_label.text = "DYNAMIC  ·  DYNAMIC"
	_weather_time_label.add_theme_font_size_override("font_size", 14)
	_weather_time_label.add_theme_color_override("font_color", Color("a8e4ff"))
	wx_row.add_child(_weather_time_label)
	_weather_select = OptionButton.new()
	_weather_select.name = "LobbyWeatherSelect"
	for wl in WEATHER_LABELS:
		_weather_select.add_item(wl)
	_weather_select.selected = 0
	_weather_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weather_select.item_selected.connect(func(idx: int):
		if not _updating_ui and _is_host:
			weather_changed.emit(idx)
	)
	wx_row.add_child(_weather_select)
	_time_select = OptionButton.new()
	_time_select.name = "LobbyTimeSelect"
	for tl in TIME_LABELS:
		_time_select.add_item(tl)
	_time_select.selected = 0
	_time_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_select.item_selected.connect(func(idx: int):
		if not _updating_ui and _is_host:
			time_of_day_changed.emit(idx)
	)
	wx_row.add_child(_time_select)

	var sep := HSeparator.new()
	lv.add_child(sep)

	var plane_row := HBoxContainer.new()
	lv.add_child(plane_row)
	var pl_lbl := Label.new()
	pl_lbl.text = "YOUR AIRFRAME:"
	pl_lbl.custom_minimum_size.x = 140
	pl_lbl.add_theme_font_size_override("font_size", 14)
	pl_lbl.add_theme_color_override("font_color", Color("efd19a"))
	plane_row.add_child(pl_lbl)

	_plane_select = OptionButton.new()
	_plane_select.name = "LobbyPlaneSelect"
	_plane_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plane_select.custom_minimum_size.y = 38
	_plane_select.item_selected.connect(func(idx: int):
		if not _updating_ui:
			plane_selected.emit(idx)
	)
	plane_row.add_child(_plane_select)

	var seat_row := HBoxContainer.new()
	lv.add_child(seat_row)
	var seat_lbl := Label.new()
	seat_lbl.text = "CREW SEAT:"
	seat_lbl.custom_minimum_size.x = 140
	seat_lbl.add_theme_font_size_override("font_size", 14)
	seat_lbl.add_theme_color_override("font_color", Color("8bd9ff"))
	seat_row.add_child(seat_lbl)

	_seat_select = OptionButton.new()
	_seat_select.name = "LobbySeatSelect"
	_seat_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seat_select.custom_minimum_size.y = 34
	_seat_select.add_item("PILOT  ·  Fly Your Own Aircraft")
	_seat_select.item_selected.connect(func(idx: int):
		if not _updating_ui and idx >= 0 and idx < _seat_pilot_ids.size():
			wso_pilot_selected.emit(_seat_pilot_ids[idx])
	)
	seat_row.add_child(_seat_select)

	_team_row = HBoxContainer.new()
	_team_row.name = "TeamSelectRow"
	lv.add_child(_team_row)
	var team_lbl := Label.new()
	team_lbl.text = "TEAM:"
	team_lbl.custom_minimum_size.x = 140
	team_lbl.add_theme_font_size_override("font_size", 14)
	team_lbl.add_theme_color_override("font_color", Color("8bd9ff"))
	_team_row.add_child(team_lbl)

	_team_select = OptionButton.new()
	_team_select.name = "LobbyTeamSelect"
	_team_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_team_select.custom_minimum_size.y = 34
	_team_select.add_item("AUTO-BALANCE", 0)
	_team_select.add_item("BLUE SQUADRON (ATTACKERS)", 1)
	_team_select.add_item("RED SQUADRON (DEFENDERS)", 2)
	_team_select.item_selected.connect(func(idx: int):
		if not _updating_ui:
			team_selected.emit(_team_select.get_item_id(idx))
	)
	_team_row.add_child(_team_select)

	var dossier_panel := PanelContainer.new()
	dossier_panel.name = "LobbyDossierPanel"
	dossier_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.055, 0.09, 0.90), Color(0.28, 0.48, 0.64, 0.55), 1, 5, 8))
	lv.add_child(dossier_panel)
	_dossier_label = Label.new()
	_dossier_label.name = "LobbyDossierLabel"
	_dossier_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dossier_label.add_theme_font_size_override("font_size", 11)
	_dossier_label.add_theme_color_override("font_color", Color("cfe2f2"))
	_dossier_label.text = "Select an airframe to inspect its role, hull, and weapons loadout."
	dossier_panel.add_child(_dossier_label)

	# Squadron Lobby Chat (replaces giant plane description box)
	var chat_hdr := Label.new()
	chat_hdr.text = "SQUADRON CHAT"
	chat_hdr.add_theme_font_size_override("font_size", 14)
	chat_hdr.add_theme_color_override("font_color", Color("efd19a"))
	lv.add_child(chat_hdr)

	var chat_panel := PanelContainer.new()
	chat_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.048, 0.082, 0.94), Color(0.26, 0.44, 0.58, 0.65), 1, 5, 10))
	lv.add_child(chat_panel)

	var chat_v := VBoxContainer.new()
	chat_v.add_theme_constant_override("separation", 8)
	chat_panel.add_child(chat_v)

	_chat_log = RichTextLabel.new()
	_chat_log.name = "LobbyChatLog"
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.selection_enabled = true
	_chat_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.add_theme_font_size_override("normal_font_size", 13)
	chat_v.add_child(_chat_log)

	var chat_input_row := HBoxContainer.new()
	chat_input_row.add_theme_constant_override("separation", 8)
	chat_v.add_child(chat_input_row)

	_chat_input = LineEdit.new()
	_chat_input.name = "LobbyChatInput"
	_chat_input.placeholder_text = "Type a message and press Enter..."
	_chat_input.max_length = 180
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.text_submitted.connect(func(_t: String): _send_chat())
	chat_input_row.add_child(_chat_input)

	_chat_send_btn = Button.new()
	_chat_send_btn.name = "LobbyChatSend"
	_chat_send_btn.text = "SEND"
	_chat_send_btn.custom_minimum_size = Vector2(90, 34)
	_chat_send_btn.pressed.connect(_send_chat)
	chat_input_row.add_child(_chat_send_btn)

	# Right column: Roster
	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 0.95
	right.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.068, 0.105, 0.92), Color(0.24, 0.42, 0.56, 0.55), 1, 6, 16))
	body.add_child(right)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)

	var rtitle := Label.new()
	rtitle.text = "CONNECTED PILOTS"
	rtitle.add_theme_font_size_override("font_size", 15)
	rtitle.add_theme_color_override("font_color", Color("efd19a"))
	rv.add_child(rtitle)

	var rscroll := ScrollContainer.new()
	rscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(rscroll)

	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 6)
	rscroll.add_child(_roster_box)

	# Footer bar
	var ftr := HBoxContainer.new()
	ftr.add_theme_constant_override("separation", 12)
	root.add_child(ftr)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color("9ec0d8"))
	ftr.add_child(_status_label)

	_start_btn = Button.new()
	_start_btn.name = "StartMatch"
	_ready_btn = Button.new()
	_ready_btn.name = "ReadyToggle"
	_ready_btn.text = "READY UP"
	_ready_btn.custom_minimum_size = Vector2(165, 44)
	_ready_btn.pressed.connect(func():
		_local_ready = not _local_ready
		_update_ready_btn_visual()
		ready_toggled.emit(_local_ready)
	)
	ftr.add_child(_ready_btn)

	_start_btn.theme_type_variation = &"PrimaryMenuButton"
	_start_btn.text = "START MATCH"
	_start_btn.custom_minimum_size = Vector2(220, 44)
	_start_btn.pressed.connect(func(): start_match_requested.emit())
	ftr.add_child(_start_btn)

	_leave_btn = Button.new()
	_leave_btn.name = "LeaveLobby"
	_leave_btn.text = "LEAVE LOBBY"
	_leave_btn.custom_minimum_size = Vector2(180, 44)
	_leave_btn.pressed.connect(func(): leave_lobby_requested.emit())
	ftr.add_child(_leave_btn)

	# Synchronized Loading Overlay
	_loading_overlay = PanelContainer.new()
	_loading_overlay.name = "LoadingOverlay"
	_loading_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.add_theme_stylebox_override("panel", _panel_style(Color(0.015, 0.032, 0.058, 0.97), Color("efc87f"), 2, 8, 28))
	_loading_overlay.hide()
	add_child(_loading_overlay)

	var load_center := VBoxContainer.new()
	load_center.alignment = BoxContainer.ALIGNMENT_CENTER
	load_center.add_theme_constant_override("separation", 14)
	_loading_overlay.add_child(load_center)

	_loading_title = Label.new()
	_loading_title.text = "DEPLOYING TO COMBAT ZONE..."
	_loading_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_title.add_theme_font_size_override("font_size", 28)
	_loading_title.add_theme_color_override("font_color", Color("ffdf80"))
	load_center.add_child(_loading_title)

	_loading_sub = Label.new()
	_loading_sub.text = "Waiting for all pilots to finish loading the map..."
	_loading_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_sub.add_theme_font_size_override("font_size", 15)
	_loading_sub.add_theme_color_override("font_color", Color("b8d0e4"))
	load_center.add_child(_loading_sub)

	_loading_timer_label = Label.new()
	_loading_timer_label.text = ""
	_loading_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_timer_label.add_theme_font_size_override("font_size", 13)
	_loading_timer_label.add_theme_color_override("font_color", Color("ff9e55"))
	load_center.add_child(_loading_timer_label)

	var lpanel := PanelContainer.new()
	lpanel.custom_minimum_size = Vector2(520, 220)
	lpanel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lpanel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.06, 0.10, 0.95), Color(0.26, 0.46, 0.62, 0.65), 1, 6, 14))
	load_center.add_child(lpanel)

	_loading_roster = VBoxContainer.new()
	_loading_roster.add_theme_constant_override("separation", 6)
	lpanel.add_child(_loading_roster)

	var cancel_load_btn := Button.new()
	cancel_load_btn.name = "CancelLoad"
	cancel_load_btn.text = "LEAVE / CANCEL"
	cancel_load_btn.custom_minimum_size = Vector2(200, 40)
	cancel_load_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel_load_btn.pressed.connect(func(): leave_lobby_requested.emit())
	load_center.add_child(cancel_load_btn)

func _update_ready_btn_visual() -> void:
	if not is_instance_valid(_ready_btn):
		return
	if _local_ready:
		_ready_btn.text = "READY ✓"
		_ready_btn.modulate = Color(0.55, 1.0, 0.72)
	else:
		_ready_btn.text = "READY UP"
		_ready_btn.modulate = Color(1.0, 0.88, 0.55)

func _send_chat() -> void:
	if not _chat_input:
		return
	var msg := _chat_input.text.strip_edges()
	if msg.is_empty():
		return
	_chat_input.text = ""
	chat_submitted.emit(msg)

func append_chat(sender: String, text: String, is_system: bool = false) -> void:
	if not _chat_log:
		return
	var safe_sender := sender.replace("[", "[lb]")
	var safe_text := text.replace("[", "[lb]")
	var entry := (
		"[color=#efd19a]• %s[/color]" % safe_text
		if is_system else
		"[color=#8bd9ff][b]%s:[/b][/color] [color=#f4f1e7]%s[/color]" % [safe_sender, safe_text]
	)
	_chat_entries.append(entry)
	if _chat_entries.size() > MAX_CHAT_ENTRIES:
		_chat_entries = _chat_entries.slice(_chat_entries.size() - MAX_CHAT_ENTRIES)
		_chat_log.clear()
		_chat_log.append_text("\n".join(_chat_entries) + "\n")
	else:
		_chat_log.append_text(entry + "\n")

func clear_chat() -> void:
	_chat_entries.clear()
	if _chat_log:
		_chat_log.clear()

func populate_planes(plane_labels: Array[String]) -> void:
	_updating_ui = true
	_plane_select.clear()
	for lbl in plane_labels:
		_plane_select.add_item(lbl)
	_updating_ui = false

func populate_maps(map_ids: Array[String], map_labels: Array[String]) -> void:
	_updating_ui = true
	_map_ids = map_ids.duplicate()
	_map_select.clear()
	for lbl in map_labels:
		_map_select.add_item(lbl)
	_updating_ui = false

func set_dossier(text: String) -> void:
	if is_instance_valid(_dossier_label):
		_dossier_label.text = text if not text.is_empty() else "Select an airframe to inspect its role, hull, and weapons loadout."

func set_invite_url(code_or_url: String) -> void:
	var raw := code_or_url.strip_edges()
	# Always extract just the Room Code if a full URL was ever passed
	var q_idx := raw.find("room=")
	if q_idx >= 0:
		raw = raw.substr(q_idx + 5).split("&")[0].strip_edges().to_upper()
	_invite_url = raw.to_upper()
	if _copy_invite_btn:
		var has_code := not _invite_url.is_empty()
		_copy_invite_btn.visible = has_code
		if _share_label:
			_share_label.visible = not has_code
		if has_code:
			_copy_invite_btn.text = "ROOM CODE: %s  [CLICK TO COPY]" % _invite_url

func _on_copy_invite_pressed() -> void:
	if _invite_url.is_empty():
		return
	DisplayServer.clipboard_set(_invite_url)
	if _copy_invite_btn:
		var code_snap := _invite_url
		_copy_invite_btn.text = "COPIED: %s" % code_snap
		var tw := create_tween()
		tw.tween_interval(1.8)
		tw.tween_callback(func():
			if is_instance_valid(_copy_invite_btn) and _invite_url == code_snap:
				_copy_invite_btn.text = "ROOM CODE: %s  [CLICK TO COPY]" % _invite_url
		)

func update_lobby(
	is_host: bool,
	share_info: String,
	map_id: String,
	map_label: String,
	mode_idx: int,
	mode_name: String,
	bot_count: int,
	local_plane: int,
	peers: Array,
	plane_short_names: Array,
	status_text: String = "",
	local_id: int = 1,
	local_wso_of: int = 0,
	weather_idx: int = 0,
	tod_idx: int = 0
) -> void:
	_is_host = is_host
	_updating_ui = true
	_header_title.text = "MULTIPLAYER LOBBY  ·  HOST" if is_host else "MULTIPLAYER LOBBY  ·  CONNECTED"
	_header_sub.text = (
		"Choose your map, mode, airframe, and AI bots, then launch when your squadron is ready."
		if is_host else
		"Select your airframe and chat while waiting for the host to launch the match."
	)
	_share_label.text = share_info
	_share_label.visible = _invite_url.is_empty()
	_map_select.visible = is_host
	_map_value.visible = not is_host
	_map_value.text = map_label.to_upper()
	var m_idx := _map_ids.find(map_id)
	if m_idx >= 0 and m_idx < _map_select.item_count:
		_map_select.selected = m_idx
	_mode_select.visible = is_host
	_mode_label.visible = not is_host
	var mode_item_idx: int = _mode_select.get_item_index(mode_idx)
	_mode_select.selected = mode_item_idx if mode_item_idx >= 0 else 0
	_mode_label.text = mode_name.to_upper()
	_bot_spin.visible = is_host
	_bot_label.visible = not is_host
	if _bot_personality_row:
		_bot_personality_row.visible = is_host
	_bot_spin.value = bot_count
	_bot_label.text = "%d AI BOT%s" % [bot_count, "" if bot_count == 1 else "S"]
	var wx_i: int = clampi(weather_idx, 0, WEATHER_LABELS.size() - 1)
	var td_i: int = clampi(tod_idx, 0, TIME_LABELS.size() - 1)
	if _weather_select:
		_weather_select.visible = is_host
		_weather_select.selected = wx_i
	if _time_select:
		_time_select.visible = is_host
		_time_select.selected = td_i
	if _weather_time_label:
		_weather_time_label.visible = not is_host
		_weather_time_label.text = "%s  ·  %s" % [WEATHER_LABELS[wx_i], TIME_LABELS[td_i]]
	if local_plane >= 0 and local_plane < _plane_select.item_count:
		_plane_select.selected = local_plane
	if _seat_select:
		_seat_select.clear()
		_seat_pilot_ids = [0, -1]
		_seat_select.add_item("PILOT  ·  Fly Your Own Aircraft")
		_seat_select.add_item("SPECTATOR  ·  Watch Live Pilots")
		# Track which pilots already have a WSO (other than local_id)
		var taken_pilots: Dictionary = {}
		var peer_names: Dictionary = {}
		for p in peers:
			var pid_i: int = int(p.get("id", 0))
			peer_names[pid_i] = str(p.get("name", "Pilot"))
			var wof: int = int(p.get("wso_of", 0))
			if wof > 0 and pid_i != local_id:
				taken_pilots[wof] = pid_i
		var sel_seat_idx := 1 if local_wso_of == -1 else 0
		for p in peers:
			var pid_i: int = int(p.get("id", 0))
			if pid_i <= 0 or pid_i == local_id:
				continue
			# Only allow riding with peers who are themselves Pilots (wso_of == 0) and don't have another WSO
			if int(p.get("wso_of", 0)) != 0:
				continue
			if taken_pilots.has(pid_i):
				continue
			var p_idx_s: int = clampi(int(p.get("plane", 0)), 0, maxi(0, plane_short_names.size() - 1))
			var p_air: String = str(plane_short_names[p_idx_s]) if not plane_short_names.is_empty() else "JET"
			_seat_pilot_ids.append(pid_i)
			_seat_select.add_item("RIDE AS WSO -> %s (%s)" % [str(p.get("name", "Pilot")), p_air])
			if local_wso_of == pid_i:
				sel_seat_idx = _seat_pilot_ids.size() - 1
		_seat_select.selected = sel_seat_idx
		_plane_select.disabled = (local_wso_of != 0)
	var show_teams: bool = (mode_idx == 1 or mode_idx == 3 or mode_idx == 4) # Urban TDM, Realism TDM, Attack/Defend
	if _team_row and _team_select:
		_team_row.visible = show_teams
		var local_team_pref := 0
		for p in peers:
			if int(p.get("id", 0)) == local_id:
				local_team_pref = clampi(int(p.get("team_pref", 0)), 0, 2)
				_local_ready = bool(p.get("ready", is_host))
				break
		_team_select.selected = local_team_pref
		_team_select.disabled = (local_wso_of > 0)
	_update_ready_btn_visual()
	if _ready_btn:
		_ready_btn.visible = not is_host
	_start_btn.visible = is_host
	_leave_btn.text = "CLOSE LOBBY" if is_host else "LEAVE LOBBY"
	if not status_text.is_empty():
		_status_label.text = status_text
	else:
		var ready_cnt := 0
		for p in peers:
			if bool(p.get("ready", bool(p.get("is_host", false)))):
				ready_cnt += 1
		_status_label.text = "%d/%d ready  ·  %d AI bot(s) queued" % [ready_cnt, peers.size(), bot_count]
	_updating_ui = false

	for c in _roster_box.get_children():
		c.queue_free()
	var roster_names: Dictionary = {}
	for peer in peers:
		roster_names[int(peer.get("id", 0))] = str(peer.get("name", "Pilot"))
	for peer in peers:
		var row := PanelContainer.new()
		var peer_id_i: int = int(peer.get("id", 0))
		var is_p_host: bool = bool(peer.get("is_host", false))
		var p_wso_of: int = int(peer.get("wso_of", 0))
		var p_team_pref: int = clampi(int(peer.get("team_pref", 0)), 0, 2)
		var p_ready: bool = bool(peer.get("ready", is_p_host))
		row.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.095, 0.145, 0.94), Color("ffcf55") if is_p_host else (Color("55e8a0") if p_wso_of > 0 else Color(0.24, 0.42, 0.56, 0.5)), 1, 4, 8))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		row.add_child(hb)

		var name_l := Label.new()
		var team_tag := ""
		if show_teams and p_wso_of == 0 and p_team_pref == 1:
			team_tag = " [BLUE]"
		elif show_teams and p_wso_of == 0 and p_team_pref == 2:
			team_tag = " [RED]"
		name_l.text = str(peer.get("name", "Pilot")) + (" [HOST]" if is_p_host else "") + team_tag
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_size_override("font_size", 14)
		var name_col := Color("ffdf80") if is_p_host else Color("fff9ed")
		if show_teams and not is_p_host and p_wso_of == 0:
			if p_team_pref == 1:
				name_col = Color("7cc8ff")
			elif p_team_pref == 2:
				name_col = Color("ff8877")
		name_l.add_theme_color_override("font_color", name_col)
		hb.add_child(name_l)

		var p_idx: int = clampi(int(peer.get("plane", 0)), 0, max(0, plane_short_names.size() - 1))
		var plane_l := Label.new()
		if p_wso_of == -1:
			plane_l.text = "SPECTATOR"
			plane_l.add_theme_color_override("font_color", Color("b8c8d8"))
		elif p_wso_of > 0:
			plane_l.text = "WSO -> %s" % str(roster_names.get(p_wso_of, "Pilot"))
			plane_l.add_theme_color_override("font_color", Color("78ff9e"))
		else:
			plane_l.text = str(plane_short_names[p_idx]) if not plane_short_names.is_empty() else "FIGHTER"
			plane_l.add_theme_color_override("font_color", Color("8bd9ff"))
		plane_l.add_theme_font_size_override("font_size", 13)
		hb.add_child(plane_l)

		var p_ping: int = int(peer.get("ping_ms", -1))
		if p_ping >= 0:
			var ping_l := Label.new()
			ping_l.text = "%dms" % p_ping
			ping_l.add_theme_font_size_override("font_size", 11)
			ping_l.add_theme_color_override("font_color", Color("55e8a0") if p_ping < 80 else (Color("ffcf40") if p_ping < 160 else Color("ff6655")))
			hb.add_child(ping_l)

		var st_l := Label.new()
		st_l.text = "READY" if p_ready else "NOT READY"
		st_l.add_theme_font_size_override("font_size", 12)
		st_l.add_theme_color_override("font_color", Color("55e8a0") if p_ready else Color("ffbb55"))
		hb.add_child(st_l)

		if is_host and not is_p_host and peer_id_i > 0 and peer_id_i != local_id:
			var kick_btn := Button.new()
			kick_btn.name = "Kick_%d" % peer_id_i
			kick_btn.text = "KICK"
			kick_btn.custom_minimum_size = Vector2(54, 24)
			kick_btn.modulate = Color(1.0, 0.62, 0.58)
			kick_btn.pressed.connect(func(): kick_peer_requested.emit(peer_id_i))
			hb.add_child(kick_btn)

		_roster_box.add_child(row)

	if bot_count > 0:
		var bot_row := PanelContainer.new()
		bot_row.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.06, 0.09, 0.85), Color(0.22, 0.34, 0.45, 0.45), 1, 4, 8))
		var bl := Label.new()
		bl.text = "+ %d AI Bot Pilot%s  ·  Auto-assigned airframes" % [bot_count, "" if bot_count == 1 else "s"]
		bl.add_theme_font_size_override("font_size", 13)
		bl.add_theme_color_override("font_color", Color("8ea8be"))
		bot_row.add_child(bl)
		_roster_box.add_child(bot_row)

func show_loading(map_label: String, mode_name: String, peers: Array, seconds_left: float = -1.0, local_progress: String = "") -> void:
	_lobby_content.hide()
	_loading_overlay.show()
	_loading_title.text = "LOADING  %s  ·  %s" % [map_label.to_upper(), mode_name.to_upper()]
	_loading_sub.text = local_progress if not local_progress.is_empty() else "Synchronizing all pilots — match starts once everyone is ready."
	if seconds_left >= 0.0:
		_loading_timer_label.text = "Slow-client timeout in %ds" % ceili(maxf(0.0, seconds_left))
	else:
		_loading_timer_label.text = ""

	for c in _loading_roster.get_children():
		c.queue_free()
	for peer in peers:
		var hb := HBoxContainer.new()
		var nl := Label.new()
		nl.text = str(peer.get("name", "Pilot")) + (" [HOST]" if bool(peer.get("is_host", false)) else "")
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_font_size_override("font_size", 14)
		nl.add_theme_color_override("font_color", Color("fff9ed"))
		hb.add_child(nl)

		var loaded: bool = bool(peer.get("loaded", false))
		var sl := Label.new()
		sl.text = "✓ READY" if loaded else "LOADING MAP..."
		sl.add_theme_font_size_override("font_size", 13)
		sl.add_theme_color_override("font_color", Color("55e8a0") if loaded else Color("ffcf55"))
		hb.add_child(sl)
		_loading_roster.add_child(hb)

func hide_loading() -> void:
	if not _loading_overlay.visible:
		return
	_loading_overlay.hide()
	_lobby_content.show()
	if is_visible_in_tree():
		_plane_select.grab_focus()
