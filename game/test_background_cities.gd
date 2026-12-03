extends SceneTree

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var started := Time.get_ticks_msec()
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    if not scene.menu.visible or not scene.has_method("_city_cache_ready"):
        push_error("BACKGROUND_CITY_TEST: title must be visible with a background city cache")
        quit(1)
        return
    print("BACKGROUND_CITY_TEST title_ms=", Time.get_ticks_msec() - started)
    assert(scene.city_requests.is_empty() and scene.city_cache.is_empty())
    var deadline := Time.get_ticks_msec() + 120000
    while scene.city_requests.is_empty() and Time.get_ticks_msec() < deadline:
        await process_frame
    assert(not scene.city_requests.is_empty(), "no background request")
    var id: String = scene.city_requests.keys()[0]
    assert(scene._request_city(id, scene.city_requests[id]) and scene.city_requests.size() == 1)
    var path: String = scene.city_requests[id]
    scene.queue_free()
    await process_frame
    scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.city_prefetch_delay = 9999.0
    assert(scene._request_city(id, path))
    scene._open_map()
    for i in scene.map_select.item_count:
        if scene.map_select.get_item_metadata(i)[0] == id:
            scene.map_select.select(i)
            break
    scene._map_continue()
    await process_frame
    scene._cancel_map_load()
    while not scene._city_cache_ready(id) and Time.get_ticks_msec() < deadline:
        await process_frame
    assert(scene._city_cache_ready(id) and scene.active_map_id == "big_sur", "cancel/drain failed")
    if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
        push_error("BACKGROUND_CITY_TEST: orphaned threaded request after scene replacement")
        quit(1)
        return
    scene._open_map()
    for i in scene.map_select.item_count:
        if scene.map_select.get_item_metadata(i)[0] == id:
            scene.map_select.select(i)
            break
    started = Time.get_ticks_msec()
    scene._map_continue()
    while scene.map_loading and Time.get_ticks_msec() < deadline:
        await process_frame
    assert(scene.active_map_id == id, "cached selection failed")
    print("BACKGROUND_CITY_TEST cached_selection_ms=", Time.get_ticks_msec() - started)
    scene._dismiss_title()
    var index: int = scene.city_prefetch_index
    for i in 120:
        await process_frame
    assert(scene.city_prefetch_index == index, "scheduled background request during flight")

    # Disconnect while receive_course is waiting on an in-flight city load must not apply stale course.
    scene.local_id = 2
    scene.course_received = false
    scene.active_map_id = "big_sur"
    var mid_id := "tokyo"
    scene.city_cache.erase(mid_id)
    var mid_data: Dictionary = scene.CityMaps.metadata(mid_id)
    assert(scene._request_city(mid_id, mid_data.mesh_file))
    var stale_gates: Array = scene.CityMaps.course(mid_id)
    scene._client_apply_course(stale_gates, 50.0, mid_id)
    await process_frame
    scene._return_to_title("Disconnected")
    while scene.city_requests.has(mid_id) and Time.get_ticks_msec() < deadline:
        await process_frame
    await process_frame
    assert(not scene.course_received and scene.active_map_id == "big_sur", "stale course applied after disconnect")

    # Scene removal during collision construction must free building_city without orphan nodes.
    var before_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
    var scene2 = load("res://main.tscn").instantiate()
    root.add_child(scene2)
    scene2.city_prefetch_delay = 9999.0
    scene2.city_cache[mid_id] = scene.city_cache[mid_id]
    scene2._open_map()
    for i in scene2.map_select.item_count:
        if scene2.map_select.get_item_metadata(i)[0] == mid_id:
            scene2.map_select.select(i)
            break
    scene2._map_continue()
    while not scene2.status.text.begins_with("Building collisions:") and Time.get_ticks_msec() < deadline:
        await process_frame
    assert(scene2.status.text.begins_with("Building collisions:"), "Never reached collision construction")
    scene2.queue_free()
    await process_frame
    await process_frame
    assert(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == before_orphans, "Collision construction left orphan nodes")

    print("BACKGROUND_CITY_TEST passed")
    scene.queue_free()
    await process_frame
    quit(0)
