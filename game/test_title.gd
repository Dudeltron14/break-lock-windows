extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    assert(scene.menu.visible and not scene.status.visible)
    assert(scene.menu.get_node("Actions").get_child_count() == 8)
    assert(scene.menu.has_node("Actions/ControllerSetup"))
    assert(scene.menu.has_node("Actions/Multiplayer"))
    assert(scene.menu.has_node("Actions/FlightManual"))
    assert(scene.menu.get_node("Actions/PlayRace").has_focus())
    assert(scene.intro_plane != null and scene.intro_plane.get_child_count() > 0)
    assert(not scene.visuals.has(-1))
    assert(not scene.get_node("RaceGate_0").visible)
    var before: Vector3 = scene.intro_plane.global_position
    await create_timer(0.15).timeout
    assert(scene.intro_plane.global_position.distance_to(before) > 0.5)
    before = scene.intro_plane.global_position
    scene.intro_clock += 2.0
    scene._update_intro()
    assert(scene.intro_plane.global_position.distance_to(before) > 30.0)
    scene._join("", scene.PORT)
    assert(scene.menu.visible and scene.title_status.text == "Enter a server address")
    var button := scene.menu.get_node("Actions/PlayRace") as Button
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.position = button.get_global_rect().get_center()
    click.pressed = true
    root.get_viewport().push_input(click, true)
    click.pressed = false
    root.get_viewport().push_input(click, true)
    await process_frame
    assert(scene.menu.get_node("Flow/MapScreen").visible and not scene.menu.get_node("Actions").visible)
    scene.menu.get_node("Flow/MapScreen/Back").pressed.emit()
    assert(scene.menu.get_node("Actions").visible and scene.menu.get_node("Actions/PlayRace").has_focus())
    # Verify Illustrated Flight & Combat Manual chapters & back transition
    scene.menu.get_node("Actions/FlightManual").pressed.emit()
    var manual: Control = scene.menu.get_node("Flow/ManualScreen")
    assert(manual.visible and manual.CHAPTERS.size() == 5)
    manual.select_chapter(2)
    assert("LEAD" in manual._title_label.text)
    assert(manual._image_rect.texture != null)
    (manual.find_child("BackTop", true, false) as Button).pressed.emit()
    assert(scene.menu.get_node("Actions").visible and scene.menu.get_node("Actions/PlayRace").has_focus())
    assert(scene.menu.visible and scene.intro_plane != null and not scene.status.visible)
    print("TITLE_TEST six actions, singleplayer/multiplayer, illustrated manual, focus, flyby motion, map/back transition passed")
    quit(0)
