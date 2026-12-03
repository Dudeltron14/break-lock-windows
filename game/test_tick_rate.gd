extends SceneTree

var ticks := 0
var sends := 0
var receives := 0

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var hosting := "--sample-host" in args
    var dedicated := "--server" in args
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    if hosting:
        scene.host_bind.text = "127.0.0.1"
        scene.network_port.value = 7391
        scene._gui_host()
    elif not dedicated:
        scene._join("127.0.0.1", 7391)
    var deadline := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < deadline:
        if (hosting or dedicated) and scene.players.size() >= (1 if dedicated else 2):
            break
        if not hosting and not dedicated and scene.local_id > 1 and scene.visuals.has(scene.local_id):
            break
        await create_timer(0.05).timeout
    if Time.get_ticks_msec() >= deadline:
        push_error("TICK_TEST connection timed out")
        quit(1)
        return
    scene.snapshot_sent.connect(func(): sends += 1)
    scene.snapshot_received.connect(func(): receives += 1)
    physics_frame.connect(func(): ticks += 1)
    var start := Time.get_ticks_usec()
    await create_timer(3.0, true, false, true).timeout
    var elapsed := float(Time.get_ticks_usec() - start) / 1000000.0
    print("TICK_SAMPLE server=", hosting or dedicated, " configured=", Engine.physics_ticks_per_second, " seconds=", elapsed, " ticks=", ticks, " sends=", sends, " receives=", receives)
    if Engine.physics_ticks_per_second != 60:
        push_error("TICK_TEST physics target is not 60")
        quit(1)
    elif (hosting or dedicated) and (absi(ticks - sends) > 2 or float(ticks) / elapsed < 40.0):
        push_error("TICK_TEST send per tick failed or machine could not sustain 40 Hz")
        quit(1)
    elif not hosting and not dedicated and float(receives) / elapsed < 35.0:
        push_error("TICK_TEST client received fewer than 35 snapshots/s")
        quit(1)
    else:
        if hosting or dedicated:
            await create_timer(4.0, true, false, true).timeout
        quit(0)
