extends SceneTree

func _initialize() -> void:
    call_deferred("_run_tests")

func _run_tests() -> void:
    print("--- Starting Flight Physics & Building Scrape Test Suite ---")
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    
    await _test_1_turn_rates(scene)
    await _test_2_airflow_alignment(scene)
    await _test_3_steep_direct_impacts(scene)
    await _test_4_shallow_glancing_scrapes(scene)
    await _test_5_armor_scaled_damage_brawler_vs_interceptor(scene)
    
    print("ALL 5 FLIGHT PHYSICS TESTS PASSED!")
    scene.queue_free()
    await process_frame
    quit(0)

func _test_1_turn_rates(scene: Node3D) -> void:
    print("[TEST 1] Verifying FPV turn rates...")
    # Roll rates: snappy roll authority (>3.2 rad/s for agile aircraft like delta and interceptor)
    assert(scene.FLIGHT[2].roll > 3.2, "Delta roll rate should exceed 3.2 rad/s, got: %f" % scene.FLIGHT[2].roll)
    assert(scene.FLIGHT[3].roll > 3.2, "Interceptor roll rate should exceed 3.2 rad/s, got: %f" % scene.FLIGHT[3].roll)
    
    # Yaw rates: high yaw authority (2.0-2.8 rad/s) across aircraft (buffed for nimbler smaller airframes)
    for i in scene.TYPES.size():
        var yaw: float = scene.FLIGHT[i].yaw
        assert(yaw >= 2.0 and yaw <= 2.8, "Plane %s (%d) yaw rate %f outside 2.0-2.8 rad/s" % [scene.TYPES[i], i, yaw])
    
    # Pitch rates: responsive pitch authority (>= 1.5 rad/s)
    for i in scene.TYPES.size():
        var pitch: float = scene.FLIGHT[i].pitch
        assert(pitch >= 1.50, "Plane %s (%d) pitch rate %f below 1.50 rad/s" % [scene.TYPES[i], i, pitch])
    
    # Dynamic flight test: measure actual angular delta over 0.1s in _fly
    scene._spawn_server_player(101, 3) # Interceptor
    var p_interceptor: Dictionary = scene.players[101]
    p_interceptor.controls = Vector3(0, 1.0, 0) # Full roll input
    p_interceptor.velocity = -p_interceptor.node.global_basis.z * scene.FLIGHT[3].cruise
    p_interceptor.node.basis = Basis.IDENTITY
    scene._fly(p_interceptor, 0.1)
    var roll_angle: float = absf(p_interceptor.node.rotation.z)
    var dynamic_roll_rate: float = roll_angle / 0.1
    assert(dynamic_roll_rate > 3.0, "Dynamic roll rate %f rad/s should exceed 3.0" % dynamic_roll_rate)
    
    # Measure dynamic yaw rate
    p_interceptor.node.basis = Basis.IDENTITY
    p_interceptor.controls = Vector3(0, 0, 1.0) # Full yaw input
    scene._fly(p_interceptor, 0.1)
    var yaw_angle: float = absf(p_interceptor.node.rotation.y)
    var dynamic_yaw_rate: float = yaw_angle / 0.1
    assert(dynamic_yaw_rate >= 1.5, "Dynamic yaw rate %f rad/s should be high authority" % dynamic_yaw_rate)
    
    p_interceptor.node.queue_free()
    scene.players.erase(101)
    print("  -> TEST 1 PASSED: Turn rates meet all FPV agility targets.")

func _test_2_airflow_alignment(scene: Node3D) -> void:
    print("[TEST 2] Verifying airflow velocity alignment factor (4.8)...")
    scene._spawn_server_player(102, 0)
    var state: Dictionary = scene.players[102]
    var cruise: float = scene.FLIGHT[0].cruise
    
    # Align nose along +X, while velocity starts completely along -Z (a 90 degree sideslip)
    state.node.basis = Basis.IDENTITY.rotated(Vector3.UP, -PI * 0.5)
    var forward: Vector3 = -state.node.global_basis.z # Points in +X direction
    assert(forward.is_equal_approx(Vector3.RIGHT), "Forward should point +X")
    
    state.velocity = Vector3(0, 0, -cruise) # Lateral relative to nose
    state.speed = cruise
    state.controls = Vector3.ZERO
    state.throttle = 1.0
    state.throttle_target = 1.0
    
    # Simulate 60 physics steps (1.0 second at 60 Hz) cornering with full throttle
    for step in 60:
        scene._fly(state, 1.0 / 60.0)
    
    # Check that lateral velocity along Z has decayed tightly
    var lateral_speed: float = absf(state.velocity.z)
    var forward_alignment: float = state.velocity.normalized().dot(forward)
    assert(lateral_speed < cruise * 0.05, "Lateral drift should be under 5 percent after 1.0s, got: %f" % lateral_speed)
    assert(forward_alignment > 0.95, "Velocity should tightly track nose (>0.95 alignment), got: %f" % forward_alignment)
    
    state.node.queue_free()
    scene.players.erase(102)
    print("  -> TEST 2 PASSED: Airflow velocity alignment tightly eliminates centrifugal drift.")

func _test_3_steep_direct_impacts(scene: Node3D) -> void:
    print("[TEST 3] Verifying steep direct impacts trigger destruction...")
    var wall := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(100, 100, 2)
    shape.shape = box
    wall.add_child(shape)
    scene.add_child(wall)
    wall.global_position = Vector3(0, 1500, 0)
    await scene.get_tree().physics_frame
    await scene.get_tree().physics_frame
    
    # Case 3A: Head-on steep impact (dot_normal = 1.0 > 0.5)
    scene._spawn_server_player(103, 0)
    var state: Dictionary = scene.players[103]
    state.node.global_position = Vector3(0, 1498.5, 6) # Eye at (0, 1500, 6)
    state.node.look_at(Vector3(0, 1498.5, 0), Vector3.UP)
    state.velocity = Vector3(0, 0, -100.0) # Directly into wall face at z = 1.0
    state.speed = 100.0
    scene._fly(state, 0.1) # Eye sweeps to z=-4, hitting wall at z=1
    
    assert(state.destroyed == true, "Head-on collision must destroy plane")
    assert(is_equal_approx(state.respawn_in, 2.0), "Respawn timer must be 2.0s")
    assert(state.velocity == Vector3.ZERO and state.speed == 0.0, "Velocity must zero out on crash")
    assert(state.hp == 0.0, "HP must drop to 0 on catastrophic destruction")
    
    # Case 3B: High perpendicular velocity (v_perp > 50.0) at shallow angle
    scene._spawn_server_player(104, 1) # Brawler
    var state_perp: Dictionary = scene.players[104]
    state_perp.node.global_position = Vector3(0, 1498.5, 6)
    state_perp.node.look_at(Vector3(0, 1498.5, 0), Vector3.UP)
    state_perp.velocity = Vector3(0, 137.47, -60.0)
    state_perp.speed = state_perp.velocity.length()
    scene._fly(state_perp, 0.1)
    assert(state_perp.destroyed == true, "High perpendicular impact velocity (>50 m/s) must trigger destruction")
    
    state.node.queue_free()
    state_perp.node.queue_free()
    scene.players.erase(103)
    scene.players.erase(104)
    wall.queue_free()
    await scene.get_tree().physics_frame
    print("  -> TEST 3 PASSED: Direct nose-in & high v_perp impacts trigger catastrophic destruction.")

func _test_4_shallow_glancing_scrapes(scene: Node3D) -> void:
    print("[TEST 4] Verifying shallow glancing scrapes deflect velocity, decay speed, and apply damage...")
    var wall := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(2, 100, 100) # Wall normal along +X (face at x = 1.0)
    shape.shape = box
    wall.add_child(shape)
    scene.add_child(wall)
    wall.global_position = Vector3(0, 1500, 0)
    await scene.get_tree().physics_frame
    await scene.get_tree().physics_frame
    
    scene._spawn_server_player(105, 0) # Trainer (100 HP, 0% reduction)
    var state: Dictionary = scene.players[105]
    state.node.basis = Basis.IDENTITY
    state.node.global_position = Vector3(1.3, 1498.5, 0) # Eye at (1.3, 1500, 0)
    state.velocity = Vector3(-15.0, 0, -100.0)
    state.speed = state.velocity.length()
    var init_hp: float = state.hp
    
    scene._fly(state, 0.05)
    
    assert(state.destroyed == false, "Glancing scrape must NOT destroy plane")
    assert(state.hp < init_hp, "Plane must take damage from scrape")
    assert(state.hp > 0.0, "Plane must survive scrape damage")
    assert(state.velocity.x > 0.0, "Velocity must be deflected away from surface normal (v_x > 0), got: %f" % state.velocity.x)
    assert(absf(state.velocity.z) < 95.0 and absf(state.velocity.z) > 70.0, "Tangential speed should decay with friction, got v_z: %f" % state.velocity.z)
    assert(state.node.global_position.x >= 1.0, "Position must be nudged outward to prevent tunneling, got x: %f" % state.node.global_position.x)
    
    state.node.queue_free()
    scene.players.erase(105)
    wall.queue_free()
    await scene.get_tree().physics_frame
    print("  -> TEST 4 PASSED: Shallow glancing scrapes deflect velocity, decay speed, and apply armor-scaled damage.")

func _test_5_armor_scaled_damage_brawler_vs_interceptor(scene: Node3D) -> void:
    print("[TEST 5] Verifying Brawler takes 70% less damage than Interceptor...")
    var wall := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(2, 100, 100)
    shape.shape = box
    wall.add_child(shape)
    scene.add_child(wall)
    wall.global_position = Vector3(0, 1500, 0)
    await scene.get_tree().physics_frame
    await scene.get_tree().physics_frame
    
    # Plane 1: Interceptor (index 3, 60 HP, 0% reduction)
    scene._spawn_server_player(106, 3)
    var interceptor: Dictionary = scene.players[106]
    assert(interceptor.max_hp == 60.0 and interceptor.hp == 60.0 and interceptor.armor_reduction == 0.0)
    interceptor.node.basis = Basis.IDENTITY
    interceptor.node.global_position = Vector3(1.005, 1498.5, 0) # Eye at (1.005, 1500, 0)
    interceptor.velocity = Vector3(-10.0, 0, -48.98979)
    interceptor.speed = 50.0
    interceptor.throttle = 0.0
    interceptor.throttle_target = 0.0
    scene._fly(interceptor, 0.001) # 1ms sweep into wall face at x = 1.0
    var interceptor_damage: float = interceptor.max_hp - interceptor.hp
    assert(absf(interceptor_damage - 35.0) < 0.5, "Interceptor should take ~35.0 damage, got: %f" % interceptor_damage)
    assert(interceptor.destroyed == false, "Interceptor survives with 25 HP left")
    
    # Plane 2: Brawler (index 1, 220 HP, 70% reduction)
    scene._spawn_server_player(107, 1)
    var brawler: Dictionary = scene.players[107]
    assert(brawler.max_hp == 220.0 and brawler.hp == 220.0 and is_equal_approx(brawler.armor_reduction, 0.70))
    brawler.node.basis = Basis.IDENTITY
    brawler.node.global_position = Vector3(1.005, 1498.5, 0)
    brawler.velocity = Vector3(-10.0, 0, -48.98979)
    brawler.speed = 50.0
    brawler.throttle = 0.0
    brawler.throttle_target = 0.0
    scene._fly(brawler, 0.001)
    var brawler_damage: float = brawler.max_hp - brawler.hp
    assert(absf(brawler_damage - 10.5) < 0.2, "Brawler should take ~10.5 damage, got: %f" % brawler_damage)
    
    # Assert Brawler takes exactly 70% less damage than Interceptor
    assert(is_equal_approx(brawler_damage, interceptor_damage * 0.30), "Brawler damage should be exactly 30% of Interceptor")
    var reduction: float = (interceptor_damage - brawler_damage) / interceptor_damage
    assert(is_equal_approx(reduction, 0.70), "Armor reduction ratio must be exactly 0.70, got: %f" % reduction)
    
    interceptor.node.queue_free()
    brawler.node.queue_free()
    scene.players.erase(106)
    scene.players.erase(107)
    wall.queue_free()
    await scene.get_tree().physics_frame
    print("  -> TEST 5 PASSED: Brawler takes exactly 70% less damage than Interceptor.")
