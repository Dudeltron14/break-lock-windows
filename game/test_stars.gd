extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    var cover: Texture2D = scene.sky_material.sky_cover
    if cover == null:
        push_error("STARS_TEST missing equirectangular sky cover")
        quit(1)
        return
    var image := cover.get_image()
    var dim := image.get_size()
    var levels: Dictionary = {}
    var tinted := false
    var bright_opaque := false
    for y in range(0, dim.y / 2, 2):
        for x in range(0, dim.x, 2):
            var color := image.get_pixel(x, y)
            if color.get_luminance() > 0.08:
                levels[int(color.get_luminance() * 10.0)] = true
                tinted = tinted or absf(color.r - color.b) > 0.04
                bright_opaque = bright_opaque or (color.get_luminance() > 0.4 and color.get_luminance() < 0.7 and color.a > 0.98)
    if levels.size() < 4 or not tinted or not bright_opaque:
        push_error("STARS_TEST stars need a range of brightnesses and non-white spectral tints")
        quit(1)
        return
    for item in [[0.0, 0.0], [450.0, 0.24], [900.0, 1.0], [1350.0, 0.24], [1800.0, 0.0]]:
        scene._set_sky_time(item[0])
        var energy: float = scene.sky_material.sky_cover_modulate.r
        if absf(energy - item[1]) > 0.02:
            push_error("STARS_TEST clock %.0f expected %.2f star energy; got %.3f" % [item[0], item[1], energy])
            quit(1)
            return
    scene._set_sky_time(900.0)
    var before_image: Image = scene.sky_material.sky_cover.get_image()
    scene._set_sky_time(906.0)
    var after_image: Image = scene.sky_material.sky_cover.get_image()
    var brightened := false
    var dimmed := false
    for y in range(0, dim.y / 2, 2):
        for x in range(0, dim.x, 2):
            var before := before_image.get_pixel(x, y)
            if before.get_luminance() > 0.4:
                var difference := after_image.get_pixel(x, y).get_luminance() - before.get_luminance()
                brightened = brightened or difference > 0.01
                dimmed = dimmed or difference < -0.01
        if brightened and dimmed:
            break
    if not (brightened and dimmed):
        push_error("STARS_TEST bright stars should scintillate independently over time")
        quit(1)
        return
    scene._set_sky_time(675.0)
    if not (0.24 < scene.sky_material.sky_cover_modulate.r and scene.sky_material.sky_cover_modulate.r < 1.0):
        push_error("STARS_TEST star light must blend gradually through twilight")
        quit(1)
        return
    scene._set_sky_time(1125.0)
    if not (0.24 < scene.sky_material.sky_cover_modulate.r and scene.sky_material.sky_cover_modulate.r < 1.0):
        push_error("STARS_TEST star light must fade gradually toward dawn")
        quit(1)
        return
    print("STARS_TEST PASS: varied-color/brightness stars, independent twinkle, dusk/night/dawn fades, 1800s wrap")
    quit(0)
