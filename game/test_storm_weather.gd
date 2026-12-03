extends SceneTree

const Interior = preload("res://cockpit_shell.gd")

func _initialize() -> void:
    call_deferred("_test")

func _verify_canopy_glass_fit() -> bool:
    const COLS := 25
    const ROWS := 15
    for k in range(Interior.PROFILES.size()):
        var p: Dictionary = Interior.PROFILES[k]
        var mesh: ArrayMesh = Interior.build_canopy_glass_mesh(k)
        if mesh == null or mesh.get_surface_count() != 1:
            push_error("STORM_TEST canopy glass mesh missing for kind=%d" % k)
            return false
        var arrays := mesh.surface_get_arrays(0)
        var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        if verts.size() != COLS * ROWS or indices.size() != (COLS - 1) * (ROWS - 1) * 6:
            push_error("STORM_TEST canopy glass vertex/index mismatch for kind=%d (%d verts, %d idx)" % [k, verts.size(), indices.size()])
            return false
        var grid: Dictionary = {}
        for vi in range(verts.size()):
            var gi := roundi(uvs[vi].x * float(COLS - 1))
            var gj := roundi(uvs[vi].y * float(ROWS - 1))
            grid[Vector2i(gi, gj)] = {"pos": verts[vi], "uv": uvs[vi]}
        if grid.size() != COLS * ROWS:
            push_error("STORM_TEST canopy glass UV grid incomplete for kind=%d" % k)
            return false
        # 1. Verify +V strictly increases fore-to-aft (+Z) across every column
        for i in COLS:
            for j in range(1, ROWS):
                var prev: Dictionary = grid[Vector2i(i, j - 1)]
                var cur: Dictionary = grid[Vector2i(i, j)]
                if cur.uv.y <= prev.uv.y or cur.pos.z <= prev.pos.z:
                    push_error("STORM_TEST canopy +V/Z non-monotonic for kind=%d at i=%d j=%d" % [k, i, j])
                    return false
        # 2. Verify side-sill half-width clearance at aft rail (j = ROWS - 1)
        var aft_left: Vector3 = grid[Vector2i(0, ROWS - 1)].pos
        var aft_right: Vector3 = grid[Vector2i(COLS - 1, ROWS - 1)].pos
        var min_half_w: float = float(p.w) + 0.08
        if absf(aft_left.x) < min_half_w or absf(aft_right.x) < min_half_w:
            push_error("STORM_TEST canopy aft sill clearance too narrow for kind=%d (x=%.3f vs %.3f)" % [k, absf(aft_left.x), min_half_w])
            return false
        # 3. For every bowed airframe, verify exact 5 mm outward bow seal at arch_row (j = 4)
        var arch: Array = p.arch
        if not arch.is_empty():
            var curve: float = Interior.ARCH_CURVES[k]
            for i in COLS:
                var a := PI * float(i) / float(COLS - 1)
                var bow_pt := Vector3(
                    -float(arch[0]) * cos(a),
                    lerpf(float(arch[1]), float(arch[2]), pow(maxf(0.0, sin(a)), curve)),
                    float(arch[3]) + 0.19 * absf(cos(a))
                )
                var out_n := Vector3(-cos(a), maxf(0.0, sin(a)), 0.0).normalized()
                var expected := bow_pt + out_n * 0.005
                var actual: Vector3 = grid[Vector2i(i, 4)].pos
                var err := actual.distance_to(expected)
                if err > 0.001 or actual.distance_to(bow_pt) > 0.01:
                    push_error("STORM_TEST canopy bow seal error for kind=%d (%s) i=%d: err=%.5fm" % [k, p.name, i, err])
                    return false
    return true

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    scene.set_process(false)
    scene.set_physics_process(false)
    scene._set_sky_time(0.0)
    var storm := "--weather=storm" in OS.get_cmdline_user_args()
    var env: Environment = scene.sky_environment
    var rain: MeshInstance3D = scene.storm_rain
    var ok: bool = (rain != null) == (storm and DisplayServer.get_name() != "headless")
    ok = ok and (scene.sun_light.light_energy < 0.8) == storm
    if storm:
        var day: float = scene.sun_light.light_energy
        var sky := env.sky.sky_material as ShaderMaterial
        ok = ok and env.fog_enabled and env.fog_depth_begin < 900.0 and sky != null
        ok = ok and sky.get_shader_parameter("storm") == true
        if rain != null:
            ok = ok and rain.get_parent() == scene.camera and rain.visible
        scene._set_sky_time(900.0)
        ok = ok and scene.sun_light.light_energy < day and sky.get_shader_parameter("star_gain") == 0.0
        scene._set_sky_time(1800.0)
        ok = ok and scene.sky_clock == 0.0 and is_equal_approx(scene.sun_light.light_energy, day)
    ok = ok and _verify_canopy_glass_fit()
    if not ok:
        push_error("STORM_TEST expected opt-in overcast, haze, rain, and 6-airframe canopy bow seal")
    else:
        print("STORM_TEST passed (storm=%s, 6-airframe canopy bow seal & +V sweep verified)" % storm)
    quit(0 if ok else 1)
