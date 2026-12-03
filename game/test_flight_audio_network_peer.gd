extends "res://test_boundary_network_peer.gd"

var effects: Array = []
var blasts := 0
const EFFECT = preload("res://explosion_effect.gd")

func watch(node: Node) -> void:
    if node is AudioStreamPlayer3D:
        blasts += 1
    if node.get_script() == EFFECT:
        effects.append(node)

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    role = args[0]
    directory = args[1]
    port = int(args[2])
    scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    node_added.connect(watch)
    await process_frame
    start_race(role == "host")
    var p: Dictionary = {}
    if role == "host":
        mark("ready")
        if not await wait_state("both"): return
        if not await wait_command("boundary"): return
        p = scene.players[1]
        put_out(1)
        p.out_time = 4.9
        if not await wait_for(func(): return p.teleports == 1, "boundary recovery"): return
        check(effects.is_empty(), "boundary produced explosion")
        mark("boundary_done")
    else:
        if not await wait_state("connected"): return
    if not await wait_command("check_boundary"): return
    check(effects.is_empty() and blasts == 0, "boundary produced explosion")
    check(scene.flight_audio != null, "local audio missing")
    mark("boundary_checked")
    if role == "host":
        if not await wait_command("crash"): return
        # A real physics body in the flight path; _fly performs the ray sweep.
        var wall := StaticBody3D.new()
        var shape := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size = Vector3(100, 100, 2)
        shape.shape = box
        wall.add_child(shape)
        scene.add_child(wall)
        wall.position = Vector3(0, 1500, 0)
        p.node.position = Vector3(0, 1500, 15)
        p.node.look_at(Vector3(0, 1500, 0), Vector3.UP)
        p.velocity = Vector3.FORWARD * 150.0
        p.controls = Vector3.ZERO
        if not await wait_for(func(): return effects.size() > 0, "collision explosion"): return
        check(p.teleports == 1 and p.destroyed and p.respawn_in > 0, "collision did not enter watch state")
        wall.queue_free()
    if not await wait_command("check_crash"): return
    if not await wait_for(func(): return effects.size() > 0, "remote crash effect"): return
    await process_frame
    if not await wait_for(func(): return scene.visuals.has(1) and scene.visuals[1].get("destroyed", false), "destroyed snapshot"): return
    check(not scene.visuals[1].node.visible, "destroyed aircraft visible")
    if role == "host":
        check(not scene.visuals[1].cockpit.visible, "destroyed cockpit visible")
        scene._follow_camera(scene.visuals[1].node, 0.016)
        check(scene.camera.global_position.distance_to(scene.visuals[1].target_position) < 40.0, "camera not watching crash")
    check(effects.size() == 1, "expected exactly one effect, got " + str(effects.size()))
    check(blasts == 1, "expected exactly one audio blast: " + str(blasts))
    var effect: Node3D = effects[0]
    check(is_instance_valid(effect), "effect already freed")
    var pos := effect.global_position
    check(pos.distance_to(Vector3(0, 1500, 1)) < 2.0, "wrong collision position: " + str(pos))
    check(effect.get_child_count() > 0 and effect.flash != null, "effect not built")
    var position_file := FileAccess.open(directory.path_join(role + "_position"), FileAccess.WRITE)
    position_file.store_string("%0.6f,%0.6f,%0.6f" % [pos.x, pos.y, pos.z])
    position_file.close()
    var respawn_position: Vector3 = scene.players[1].node.position if role == "host" else Vector3.ZERO
    mark("effect_checked")
    var effect_id := effect.get_instance_id()
    if not await wait_for(func(): return not is_instance_id_valid(effect_id), "effect cleanup", 10.0): return
    await create_timer(1.0).timeout
    check(effects.size() == 1, "extra effect after respawn")
    if role == "host":
        check(scene.players[1].teleports == 2 and not scene.players[1].destroyed, "no respawn")
        check(scene.players[1].node.position.distance_to(respawn_position) > 1.0, "no movement after respawn")
    mark("cleaned")
    if role == "a":
        if not await wait_command("rejoin"): return
        if not await leave(): return
        start_race(false)
        if not await wait_state("connected"): return
        await create_timer(2.0).timeout
        check(effects.size() == 1, "old crash replayed on rejoin")
        mark("rejoined_clean")
    if not await wait_command("finish"): return
    check(effects.size() == 1 and blasts == 1, "unexpected later explosion")
    quit(0)
