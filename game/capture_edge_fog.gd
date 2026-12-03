extends SceneTree

# Run with Compatibility and a real display: --script res://capture_edge_fog.gd -- --map=big_sur
# Images are written to user://edge_fog_<map>_<view>_<on|off>.png.
func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_process(false)
    scene.set_physics_process(false)
    for child in root.find_children("*", "CanvasLayer", true, false):
        child.visible = false
    var bounds: Vector2 = scene._map_bounds()
    var altitude: float = scene._spawn_position().y + 100.0
    var views := {
        "center": [Vector3(0, altitude, 0), Vector3(bounds.x, altitude, 0)],
        "outward": [Vector3(bounds.x - 100, altitude, 0), Vector3(bounds.x + 100, altitude, 0)],
        "inward": [Vector3(bounds.x - 100, altitude, 0), Vector3(0, altitude, 0)],
    }
    for view in views:
        scene.camera.position = views[view][0]
        scene.camera.look_at(views[view][1], Vector3.UP)
        for enabled in [false, true]:
            scene.get_node("EdgeFog").visible = enabled
            for frame in 5:
                await process_frame
            await RenderingServer.frame_post_draw
            var image := root.get_texture().get_image()
            if image == null or image.is_empty():
                push_error("EDGE_FOG_CAPTURE requires a working GPU display")
                quit(1)
                return
            var path := "user://edge_fog_%s_%s_%s.png" % [scene.active_map_id, view, "on" if enabled else "off"]
            var error := image.save_png(path)
            if error != OK:
                push_error("EDGE_FOG_CAPTURE cannot save " + path)
                quit(1)
                return
            print(ProjectSettings.globalize_path(path))
    quit(0)
