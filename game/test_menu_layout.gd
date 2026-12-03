extends SceneTree

var failures: Array[String] = []
var output := ""

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var size := Vector2i(1280, 720)
    var port := 49173
    for arg in OS.get_cmdline_user_args():
        if arg == "--menu-narrow":
            size = Vector2i(1024, 768)
        elif arg.begins_with("--menu-captures="):
            output = arg.get_slice("=", 1)
        elif arg.begins_with("--menu-port="):
            port = arg.get_slice("=", 1).to_int()
    var game: Node3D = load("res://main.tscn").instantiate()
    root.add_child(game)
    game.video_panel.settings["fixed_aspect"] = false
    root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
    root.mode = Window.MODE_WINDOWED
    root.size = size
    var actions: Control = game.menu.get_node("Actions")
    var flow: Control = game.menu.get_node("Flow")
    var play: Button = actions.get_node("PlayRace")
    var multiplayer: Button = actions.get_node("Multiplayer")
    game.network_port.value = port
    game.mp_host_port_spin.value = port
    var focus := play.get_theme_stylebox("focus") as StyleBoxFlat
    check(focus != null and not focus.draw_center, "Focus ring must not cover the button")
    var idle: StyleBox = actions.get_node("FlightManual").get_theme_stylebox("normal")
    check(play.get_theme_stylebox("normal") == idle and multiplayer.get_theme_stylebox("normal") == idle, "Idle play buttons look selected")
    await sample("01-title", actions, ["PlayRace", "Multiplayer", "CourseEditor"])
    multiplayer.mouse_entered.emit()
    check(play.has_focus(), "Hover stole keyboard focus")
    key_tap(KEY_DOWN)
    check(multiplayer.has_focus(), "Down did not move title focus to Multiplayer")
    key_tap(KEY_UP)
    var accept := InputEventAction.new()
    accept.action = &"ui_accept"
    accept.pressed = true
    root.push_input(accept)
    accept.pressed = false
    root.push_input(accept)
    var map := flow.get_node("MapScreen") as Control
    await sample("02-map", map, ["Course", "Continue", "Back"])
    check(not map.get_node("HostNetRow").is_visible_in_tree(), "Solo map exposed legacy hosting fields")
    press(map, "Continue")
    var aircraft := flow.get_node("PlaneScreen") as Control
    await sample("03-aircraft", aircraft, ["Aircraft", "Continue", "Back"])
    press(aircraft, "Continue")
    var mission := flow.get_node("NetworkScreen") as Control
    await sample("04-mission", mission, ["GameMode", "BotPersonality", "HostRace", "Back"])
    check("SINGLEPLAYER MISSION SETUP" in mission.get_node("NetworkTitle").text, "Wrong solo setup heading")
    for legacy in ["PortRow", "HostBind", "ServerAddress", "JoinRace"]:
        check(not mission.get_node(legacy).is_visible_in_tree(), "Solo setup exposed " + legacy)
    press(mission, "HostRace")
    check(game.session_phase == game.SessionPhase.IN_MATCH and game.local_id == 1, "Solo launch did not enter flight")
    var escape := InputEventKey.new()
    escape.keycode = KEY_ESCAPE
    escape.pressed = true
    root.push_input(escape)
    await sample("13-flight-menu", game.pause_menu, ["Resume", "Leave"])
    press(game.pause_menu, "VideoSettings")
    await sample("10-video", game.video_overlay, ["DisplayMode", "Back"])
    press(game.video_overlay, "Back")
    check(game.pause_menu.get_node("Resume").has_focus(), "Video Back did not restore pause focus")
    press(game.pause_menu, "Leave")
    await create_timer(0.25).timeout
    press(actions, "Multiplayer")
    var choice := flow.get_node("MpChoiceScreen") as Control
    await sample("05-multiplayer", choice, ["HostGame", "JoinGame", "Back"])
    press(choice, "JoinGame")
    var join := flow.get_node("MpJoinScreen") as Control
    await sample("06-join", join, ["JoinIp", "JoinPort", "JoinLobby", "Back"])
    press(join, "Back")
    press(choice, "HostGame")
    game._host_bind_display = "HOST 127.0.0.1:%d" % port
    game._refresh_local_lobby_ui()
    check(game.session_phase == game.SessionPhase.LOBBY and not mission.is_visible_in_tree(), "Host did not go straight to lobby")
    await sample("14-lobby", game.mp_lobby_ui, ["LobbyPlaneSelect", "StartMatch", "LeaveLobby", "LobbyChatInput"])
    game.mp_lobby_ui.hide()
    game.mp_lobby_ui.show()
    game.mp_lobby_ui.show_loading("Big Sur", "Urban FFA", game._lobby_peers_array())
    await sample("15-loading", game.mp_lobby_ui.get_node("LoadingOverlay"))
    key_tap(KEY_ENTER)
    var lobby_plane := game.mp_lobby_ui.find_child("LobbyPlaneSelect", true, false) as OptionButton
    check(not lobby_plane.get_popup().visible, "Enter opened aircraft picker during loading")
    lobby_plane.get_popup().hide()
    game.mp_lobby_ui.hide_loading()
    check(lobby_plane.has_focus(), "Leaving loading did not restore lobby focus")
    press(game.mp_lobby_ui, "LeaveLobby")
    await create_timer(0.25).timeout
    press(actions, "FlightManual")
    var manual := flow.get_node("ManualScreen") as Control
    await sample("07-manual", manual, ["Chapter_0", "BackTop"])
    press(manual, "BackTop")
    press(actions, "ControllerSetup")
    await sample("08-controls", game.controller_panel, ["Device", "Back"])
    press(game.controller_panel, "TabVideo")
    press(game.video_overlay, "Back")
    check(game.controller_panel.find_child("TabVideo", true, false).has_focus(), "Video Back did not restore settings focus")
    press(game.controller_panel, "CustomizeKbmKeybinds")
    await sample("09-keybinds", game.kbm_overlay, ["Back"])
    press(game.kbm_overlay, "Back")
    check(game.controller_panel.find_child("CustomizeKbmKeybinds", true, false).has_focus(), "Keybind Back did not restore settings focus")
    press(game.controller_panel, "TabVideo")
    var display_mode := game.video_overlay.find_child("DisplayMode", true, false) as OptionButton
    game.controller_panel.select_connected_device(0, "Test Controller", "layout-test-unconfigured")
    check(display_mode.has_focus(), "Controller wizard stole Video Settings focus")
    key_tap(KEY_ENTER)
    check(game.controller_panel.wizard_step == 0, "Enter advanced the wizard behind Video Settings")
    display_mode.get_popup().hide()
    press(game.video_overlay, "Back")
    check(game.controller_panel.find_child("WizardSkip", true, false).has_focus(), "Video Back did not hand focus to the waiting wizard")
    game.controller_panel._cancel_setup()
    press(game.controller_panel, "Back")
    press(actions, "Collection")
    await sample("11-collection", game.collection_screen, ["Back", "OwnedOnlyToggle"])
    press(game.collection_screen, "OpenAchievements")
    await sample("12-achievements", game.achievements_screen, ["Back", "AircraftFilter"])
    press(game.achievements_screen, "Back")
    if not output.is_empty():
        game.post_match_screen.show_summary(game.progression, {"won": true, "total_pilots": 4, "map_label": "Big Sur"}, {}, {}, false, false)
        await sample("16-debrief", game.post_match_screen, ["PrimaryAction", "SecondaryAction"])
        game.post_match_screen.hide()
    press(actions, "CourseEditor")
    await sample("17-course-editor", game.editor, ["GateList"])
    check(root.size == size, "Window resized unexpectedly")
    if failures.is_empty():
        print("MENU_LAYOUT_OK ", root.size)
    else:
        for failure in failures:
            push_error("MENU_LAYOUT_FAIL " + failure)
    quit(0 if failures.is_empty() else 1)

func check(ok: bool, message: String) -> void:
    if not ok:
        failures.append(message)

func key_tap(code: Key) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = true
    root.push_input(event)
    event.pressed = false
    root.push_input(event)

func press(panel: Control, key: String) -> void:
    var button := panel.find_child(key, true, false) as Button
    if button and button.is_visible_in_tree() and not button.disabled:
        button.pressed.emit()
    else:
        failures.append("Cannot press " + key)

func sample(label: String, panel: Control, keys: Array[String] = []) -> void:
    for i in 3:
        await process_frame
    if not panel.is_visible_in_tree():
        failures.append(label + " not visible")
        return
    var bounds := root.get_visible_rect().grow(2)
    if panel.get_parent().name == "Flow":
        bounds = bounds.intersection(panel.get_parent().get_global_rect().grow(2))
    for key in keys:
        var widget := panel.find_child(key, true, false) as Control
        check(widget != null and widget.is_visible_in_tree() and bounds.encloses(widget.get_global_rect()), label + " missing or clipped " + key)
    if not keys.is_empty():
        var focused := root.gui_get_focus_owner()
        check(focused != null and panel.is_ancestor_of(focused), label + " has no keyboard focus")
    if not output.is_empty():
        await RenderingServer.frame_post_draw
        var image := root.get_texture().get_image()
        check(image.get_size() == root.size, label + " capture size differs from window")
        check(image.save_png(output.path_join(label + ".png")) == OK, label + " capture failed")
