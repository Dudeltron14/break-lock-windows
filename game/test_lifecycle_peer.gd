extends SceneTree

var scene
var role: String
var directory: String
var port: int

func _initialize() -> void:
    call_deferred("_run")

func mark(name: String) -> void:
    var file := FileAccess.open(directory.path_join(role + "_" + name), FileAccess.WRITE)
    if file == null:
        push_error("Cannot write lifecycle marker " + name)
        quit(1)
        return
    file.store_string("ok")
    file.close()
    print("LIFECYCLE ", role, " ", name)

func wait_command(name: String) -> bool:
    var deadline := Time.get_ticks_msec() + 120000
    while not FileAccess.file_exists(directory.path_join(name)):
        if Time.get_ticks_msec() > deadline:
            push_error(role + " timed out waiting for command " + name)
            quit(1)
            return false
        await create_timer(0.1).timeout
    return true

func wait_state(name: String) -> bool:
    var deadline := Time.get_ticks_msec() + 120000
    while Time.get_ticks_msec() < deadline:
        var ready := false
        match name:
            "connected":
                ready = scene.local_id > 1 and not scene.menu.visible and scene.visuals.has(scene.local_id)
            "both":
                ready = scene.local_id == 1 and not scene.menu.visible and scene.players.size() == 3
            "one":
                ready = scene.local_id == 1 and not scene.menu.visible and scene.players.size() == 2
            "menu":
                ready = scene.local_id == 0 and scene.menu.visible and not scene.pause_menu.visible and scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer and scene.players.is_empty() and scene.visuals.is_empty()
        if ready:
            mark(name)
            return true
        await create_timer(0.1).timeout
    push_error(role + " timed out waiting for " + name + " id=" + str(scene.local_id) + " players=" + str(scene.players.size()))
    quit(1)
    return false

func start_race(hosting: bool) -> void:
    scene.menu.get_node("Actions/PlayRace").pressed.emit()
    scene.map_select.select(0)
    scene.menu.get_node("Flow/MapScreen/Continue").pressed.emit()
    scene.plane_select.select(0)
    scene.menu.get_node("Flow/PlaneScreen/Continue").pressed.emit()
    scene.network_port.value = port
    scene.host_bind.text = "127.0.0.1"
    scene.address.text = "127.0.0.1"
    var network = scene.menu.get_node("Flow/NetworkScreen")
    network.get_node("HostRace" if hosting else "JoinRace").pressed.emit()

func leave() -> bool:
    var escape := InputEventKey.new()
    escape.keycode = KEY_ESCAPE
    escape.pressed = true
    root.push_input(escape, true)
    await process_frame
    if not scene.pause_menu.visible:
        push_error(role + " Escape did not open flight menu")
        quit(1)
        return false
    scene.pause_menu.get_node("Leave").pressed.emit()
    return await wait_state("menu")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    role = args[0]
    directory = args[1]
    port = int(args[2])
    scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    start_race(role == "host")
    if role == "host":
        if scene.local_id != 1 or scene.menu.visible:
            push_error("Host UI did not start a race")
            quit(1)
            return
        mark("ready")
        if not await wait_state("both"): return
        if not await wait_command("check_one"): return
        if not await wait_state("one"): return
        if not await wait_command("check_rejoin"): return
        if not await wait_state("both"): return
        mark("rejoined")
        if not await wait_command("host_leave"): return
        if not await leave(): return
        if not await wait_command("rehost"): return
        start_race(true)
        if scene.local_id != 1 or scene.menu.visible or not scene.players.has(1):
            push_error("Same-port UI rehost failed")
            quit(1)
            return
        mark("rehosted")
    else:
        if not await wait_state("connected"): return
        if role == "a":
            if not await wait_command("a_leave"): return
            if not await leave(): return
            if not await wait_command("a_rejoin"): return
            start_race(false)
            if not await wait_state("connected"): return
            mark("rejoined")
        else:
            if not await wait_command("b_check"): return
            if scene.local_id <= 1 or scene.menu.visible or not scene.visuals.has(scene.local_id) or scene.multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
                push_error("Client B disconnected when A left")
                quit(1)
                return
            mark("still_connected")
        if not await wait_command("await_shutdown"): return
        if not await wait_state("menu"): return
        mark("shutdown")
    if not await wait_command("finish"): return
    quit(0)
