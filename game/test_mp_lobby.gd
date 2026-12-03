extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("TEST_MP_LOBBY_FAIL: " + msg)
		quit(1)
		return false
	return true

func _run() -> void:
	print("======================================================================")
	print("  TESTING MULTIPLAYER LOBBY, LOADING, KICK, JIP & POST-MATCH DEBRIEF")
	print("======================================================================")

	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	# 1. Multiplayer button opens Host/Join choice screen first
	main.menu.get_node("Actions/Multiplayer").pressed.emit()
	await process_frame
	if not _check(main.menu.get_node("Flow/MpChoiceScreen").visible, "Multiplayer must show Host/Join choice first"): return
	if not _check(main.menu.has_node("Flow/MpChoiceScreen/HostGame"), "HostGame button must exist"): return
	if not _check(main.menu.has_node("Flow/MpChoiceScreen/JoinGame"), "JoinGame button must exist"): return
	print("[TEST 1] PASSED: Multiplayer opens Host vs Join prompt first.")

	# 2. Join Game prompts for IP and Port
	main.menu.get_node("Flow/MpChoiceScreen/JoinGame").pressed.emit()
	await process_frame
	if not _check(main.menu.get_node("Flow/MpJoinScreen").visible, "JoinGame must open MpJoinScreen"): return
	if not _check(main.mp_join_ip != null and main.mp_join_port != null, "Join screen must have IP & Port inputs"): return
	main.menu.get_node("Flow/MpJoinScreen/Back").pressed.emit()
	await process_frame
	if not _check(main.menu.get_node("Flow/MpChoiceScreen").visible, "Back from Join must return to MpChoiceScreen"): return
	print("[TEST 2] PASSED: Join flow prompts for Host IP & Port.")

	# 3. Host flow: clicking HOST GAME takes player straight into the Lobby
	main.mp_host_port_spin.value = 7411
	main.menu.get_node("Flow/MpChoiceScreen/HostGame").pressed.emit()
	await process_frame
	if not _check(main.session_phase == main.SessionPhase.LOBBY, "HostGame must enter SessionPhase.LOBBY directly"): return
	if not _check(main.mp_lobby_ui.visible, "MpLobbyUI must be visible immediately"): return
	if not _check(main.is_multiplayer_session, "Must be marked as multiplayer session"): return
	if not _check(main.lobby_peers.has(1), "Host peer must be in lobby"): return

	# Verify uniform plane descriptions with zero parentheses
	for p_idx in range(main.TYPES.size()):
		var lbl: String = str(main.PLANE_MODELS[p_idx].label)
		if not _check("(" not in lbl and ")" not in lbl, "Plane label must not contain parentheses: " + lbl): return
		main._update_plane_dossier(p_idx)
		if not _check("(" not in main.plane_dossier_label.text and ")" not in main.plane_dossier_label.text, "Plane dossier must not contain parentheses"): return

	# Host selects plane, map, bot count, and sends lobby chat
	main._on_lobby_plane_selected(5) # J-10
	if not _check(int(main.lobby_peers[1].plane) == 5, "Host plane must update in lobby"): return
	main._on_lobby_map_changed("alpine_canyon")
	if not _check(main.active_map_id == "alpine_canyon", "Host must be able to change map in lobby"): return
	main._on_lobby_chat_submitted("Ready to fly!")
	if not _check("Ready to fly!" in main.mp_lobby_ui._chat_log.get_parsed_text(), "Lobby chat must display sent messages"): return
	if not _check(not main._is_in_active_flight(), "Lobby must not count as active flight"): return
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	main._input(click)
	if not _check(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "Clicking in lobby must NEVER capture mouse"): return
	main._on_lobby_bot_count_changed(2)
	if not _check(main.bot_count == 2, "Host must be able to change bot count in lobby"): return
	print("[TEST 3] PASSED: Host jumps straight into Lobby, sets map/plane/bots, chats, zero parentheses in plane descriptions.")

	# 4. Synchronized Loading & Slow-Client Kick
	# Reset map to big_sur so host load completes synchronously in unit test
	main._on_lobby_map_changed("big_sur")
	# Add a simulated slow client peer #42 who never finishes loading
	main.lobby_peers[42] = {"id": 42, "name": "Player 42", "plane": 3, "loaded": false, "is_host": false}
	main._host_start_lobby_match()
	await process_frame
	if not _check(main.session_phase == main.SessionPhase.LOADING, "Start Match with remote peer must enter LOADING"): return
	if not _check(main.mp_lobby_ui._loading_overlay.visible, "Loading overlay must be visible"): return
	if not _check(main.pending_planes.has(42), "Remote peer must be in pending_planes while loading"): return

	# Simulate timeout expiry -> slow client #42 kicked, host starts match
	main.loading_elapsed = main.CLIENT_LOAD_TIMEOUT + 0.1
	main._server_kick_slow_clients()
	if not _check(not main.lobby_peers.has(42), "Slow client #42 must be removed from lobby_peers on kick"): return
	if not _check(not main.pending_planes.has(42), "Slow client #42 must be removed from pending_planes on kick"): return
	if not _check(main.session_phase == main.SessionPhase.IN_MATCH, "Match must start after kicking slow client"): return
	if not _check(not main.mp_lobby_ui.visible, "Lobby/Loading UI must hide once match starts"): return
	if not _check(main.players.has(1), "Host player must be spawned in match"): return
	if not _check(main.bot_instances.size() == 2, "2 configured bots must be spawned"): return
	print("[TEST 4] PASSED: Synchronized loading & slow-client timeout kick verified.")

	# 5. Join-in-progress verification
	main.pending_planes[77] = 1 # Simulated JIP client #77 choosing F/A-18F
	main._spawn_server_player(77, 1)
	if not _check(main.players.has(77) and int(main.players[77].type) == 1, "Join-in-progress player must spawn into active match"): return
	print("[TEST 5] PASSED: Join-in-progress spawn into active match verified.")

	# 6. Post-Match Performance Tracking, Skin Progression & Return to Lobby
	var test_prog_path := "user://test_mp_postmatch_prog.json"
	if FileAccess.file_exists(test_prog_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_prog_path))
	main.progression = main.ProgressionScript.new(test_prog_path)
	main._begin_local_match_tracking(5) # J-10
	main._local_add_kill_feed(1, 101, "Guns", [])
	main._local_add_kill_feed(1, 102, "Missile", [])
	main._record_local_evasion()
	main._finish_match_by_kills()
	await process_frame

	if not _check(main.session_phase == main.SessionPhase.POST_MATCH, "Match end must enter POST_MATCH"): return
	if not _check(main.post_match_screen.visible, "PostMatchScreen must be visible after match end"): return
	var last_m: Dictionary = main.progression.get_last_match()
	if not _check(int(last_m.get("kills", 0)) >= 2, "Last match summary must record kills"): return
	if not _check(int(last_m.get("gun_kills", 0)) == 1, "Last match summary must record gun kills"): return
	if not _check(int(last_m.get("evasions", 0)) == 1, "Last match summary must record evasions"): return
	if not _check(int(last_m.get("plane_type", -1)) == 5, "Last match summary must record aircraft flown (J-10)"): return
	if not _check(main.post_match_screen._skins_grid.get_child_count() == main.ProgressionScript.ACHIEVEMENT_DEFS.size(), "Post-match debrief must show all skin journeys"): return

	# Return to lobby from post-match without disconnecting
	main._on_post_match_return_to_lobby()
	await process_frame
	if not _check(main.session_phase == main.SessionPhase.LOBBY, "Post-match return must re-enter SessionPhase.LOBBY"): return
	if not _check(main.mp_lobby_ui.visible and not main.post_match_screen.visible, "Lobby UI must reappear and PostMatch hide"): return
	if not _check(main.players.is_empty() and main.bot_instances.is_empty(), "Match entities must be cleared on return to lobby"): return
	if not _check(main.multiplayer.multiplayer_peer is ENetMultiplayerPeer, "ENet host connection must remain alive in lobby"): return
	print("[TEST 6] PASSED: Post-match debrief, skin progression journey, and return-to-lobby verified.")

	if FileAccess.file_exists(test_prog_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_prog_path))
	main._return_to_title("Done")
	print("======================================================================")
	print("  ALL 6 MULTIPLAYER LOBBY & POST-MATCH PROGRESSION TESTS PASSED!")
	print("======================================================================")
	quit(0)
