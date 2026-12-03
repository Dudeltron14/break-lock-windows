extends SceneTree

const EXPECTED := {
    "big_sur": Vector3(1400.0, 8500.0, 0.31),
    "seattle": Vector3(1150.0, 7500.0, 0.24),
    "archipelago": Vector3(1050.0, 6200.0, 0.28),
    "alpine_canyon": Vector3(950.0, 5000.0, 0.16),
}
const WAVE_GAIN := {"big_sur": 1.0, "seattle": 0.60, "archipelago": 1.15, "alpine_canyon": 0.33}

func _initialize() -> void:
    call_deferred("_run")

func _finish(ok: bool, message: String) -> void:
    if ok:
        print("COASTAL_PASS ", message)
    else:
        push_error("COASTAL_FAIL " + message)
    quit(0 if ok else 1)

func _run() -> void:
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_process(false)
    scene.set_physics_process(false)
    await process_frame
    var args := OS.get_cmdline_user_args()
    var requested_look: String = scene._arg_value(args, "--coastal-look=", "cinematic")
    var look: String = requested_look if requested_look in ["legacy", "lite", "cinematic"] else "cinematic"
    var check: String = scene._arg_value(args, "--coastal-check=", "routing")
    var enhanced := look in ["lite", "cinematic"]
    var cinematic := look == "cinematic" and RenderingServer.get_current_rendering_method() == "forward_plus"
    var prev_cloud_id := 0
    var prev_cloud_origin := Vector3.INF
    for id in ["big_sur", "seattle", "archipelago", "alpine_canyon", "big_sur"]:
        scene._set_sky_time(450.0)
        if not scene._select_map(id) or scene.active_map_id != id or not is_equal_approx(float(scene.sky_clock), 450.0):
            _finish(false, id + " selection or clock continuity failed")
            return
        var error := _check_map(scene, id, check, enhanced, cinematic, args, prev_cloud_id, prev_cloud_origin)
        if not error.is_empty():
            _finish(false, id + " " + error)
            return
        var lc := scene.get_node_or_null("LowClouds") as MultiMeshInstance3D
        if lc != null and lc.multimesh != null and lc.multimesh.instance_count > 0:
            prev_cloud_id = lc.get_instance_id()
            prev_cloud_origin = lc.multimesh.get_instance_transform(0).origin
        print("COASTAL_MAP_PASS ", id, " ", check)
    _finish(true, check)

func _check_map(scene, id: String, check: String, enhanced: bool, cinematic: bool, args: PackedStringArray, prev_cloud_id: int, prev_cloud_origin: Vector3) -> String:
    var env: Environment = scene.sky_environment
    if check == "routing":
        var actual := Vector3(env.fog_depth_begin, env.fog_depth_end, env.fog_density)
        if env.fog_enabled != enhanced or (enhanced and not actual.is_equal_approx(EXPECTED[id])):
            return "haze/profile mismatch"
        if env.glow_enabled != cinematic:
            return "glow must be Cinematic Forward+ only"
        var expected_tonemap := Environment.TONE_MAPPER_AGX if cinematic else Environment.TONE_MAPPER_FILMIC
        if env.tonemap_mode != expected_tonemap:
            return "tonemap must be AgX in Cinematic Forward+ only"
        if not is_equal_approx(float(scene.sun_light.directional_shadow_max_distance), 500.0):
            return "directional_shadow_max_distance must remain 500.0 for crisp cockpit shadows"
        if scene.get_node("EdgeFog").get_child_count() != 12:
            return "stationary perimeter curtains changed"
        # Editor visibility must hide depth haze and LowClouds, then restore them cleanly.
        if scene.editor != null:
            scene.editor.visible = true
            scene._update_edge_fog()
            var lc := scene.get_node_or_null("LowClouds") as Node3D
            var editor_ok := (not env.fog_enabled) and (lc == null or not lc.visible)
            scene.editor.visible = false
            scene._update_edge_fog()
            if not editor_ok or env.fog_enabled != enhanced or (lc != null and lc.visible != enhanced):
                return "editor visibility did not toggle coastal haze/clouds"
    elif check == "sky":
        if enhanced:
            var mat := env.sky.sky_material as ShaderMaterial
            if mat == null or mat.shader.resource_path != "res://shaders/coastal_sky.gdshader":
                return "coastal sky not bound in enhanced look"
            if not mat.shader.code.contains("AT_CUBEMAP_PASS"):
                return "coastal sky missing AT_CUBEMAP_PASS solar disc clamp"
            scene._set_sky_time(450.0)
            var dusk: Vector3 = mat.get_shader_parameter("sun_dir")
            var dusk_gain: float = mat.get_shader_parameter("sun_gain")
            scene._set_sky_time(900.0)
            var night_gain: float = mat.get_shader_parameter("sun_gain")
            var stars: float = mat.get_shader_parameter("star_gain")
            if not (dusk.y > 0.0 and dusk.x < -0.9 and dusk_gain > 0.6 and night_gain < 0.01 and stars > 0.9 and not scene.get_node("CloudField").visible):
                return "sky does not follow the original clock"
        else:
            if not (env.sky.sky_material is ProceduralSkyMaterial) or not scene.get_node("CloudField").visible:
                return "legacy look must retain ProceduralSkyMaterial and CloudField"
    elif check == "water":
        var mesh := scene.get_node_or_null("CoastalWater" if id == "big_sur" else "CityWorld/WaterPlane") as MeshInstance3D
        if mesh == null or not mesh.is_visible_in_tree():
            return "active map water missing"
        var mat := mesh.material_override as ShaderMaterial
        if mat == null:
            return "active water lost its shader material"
        var expected_gain := float(WAVE_GAIN[id]) if enhanced else 1.0
        if mat.get_shader_parameter("coastal_reflection") != enhanced or not is_equal_approx(float(mat.get_shader_parameter("coastal_waves")), expected_gain):
            return "water uniforms/profile mismatch"
        var height := 2.0 if id == "big_sur" else (14.0 if id == "alpine_canyon" else 0.0)
        if not is_equal_approx(mesh.position.y, height) or not is_equal_approx(float(scene.camera.near), 5.0) or mat.shader.code.contains("ALPHA ="):
            return "water opacity, elevation, or camera near plane changed"
        if id != "big_sur":
            if not mat.shader.code.contains("coastal_fresnel"):
                return "water_realistic.gdshader missing perturbed-normal coastal_fresnel"
            var hidden := scene.get_node("CoastalWater") as MeshInstance3D
            var hidden_mat := hidden.material_override as ShaderMaterial
            if hidden.is_visible_in_tree() or hidden_mat.get_shader_parameter("coastal_reflection") != false:
                return "Big Sur water remained active after map switch"
    elif check == "clouds":
        var lc := scene.get_node_or_null("LowClouds") as MultiMeshInstance3D
        if enhanced:
            if lc == null or lc.multimesh == null or lc.multimesh.instance_count <= 0:
                return "LowClouds MultiMesh missing in enhanced look"
            if lc.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
                return "LowClouds must not cast shadows"
            if not lc.find_children("*", "CollisionObject3D", true, false).is_empty():
                return "LowClouds must not have collision"
            if not lc.visible or scene.get_node("CloudField").visible:
                return "LowClouds must replace CloudField visibility in enhanced look"
            if lc.get_meta("map_id", "") != id or (prev_cloud_id != 0 and lc.get_instance_id() == prev_cloud_id):
                return "LowClouds was not replaced on map switch"
            if DisplayServer.get_name() != "headless":
                var origin := lc.multimesh.get_instance_transform(0).origin
                if prev_cloud_origin != Vector3.INF and origin.is_equal_approx(prev_cloud_origin):
                    return "LowClouds instance transforms did not change on map switch"
        else:
            if lc != null or not scene.get_node("CloudField").visible:
                return "Legacy look must not create LowClouds and must keep CloudField visible"
    elif check == "ssr":
        var wanted: bool = cinematic and str(scene._arg_value(args, "--coastal-ssr=", "")) == id
        if env.ssr_enabled != wanted or (wanted and env.ssr_max_steps > 32):
            return "SSR must be explicit, map-specific, and Forward+ only"
    else:
        return "unknown check " + check
    return ""
