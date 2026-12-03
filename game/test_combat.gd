extends SceneTree

# ==============================================================================
# HEADLESS TEST SUITE: test_combat.gd
# Milestone 5: Combat Module Architecture, Server Simulation & Weapon Systems
# ==============================================================================

const CombatManager = preload("res://combat.gd")

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("======================================================================")
	print("  STARTING HEADLESS TEST SUITE: test_combat.gd")
	print("======================================================================")
	
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	
	await _test_1_archetype_loadouts_and_stats()
	await _test_2_gun_heat_overheat_lockout_and_cooldown()
	await _test_3_heat_seeker_missile_lock_acquisition(scene)
	await _test_4_trench_lock_breaking_geometry_occlusion(scene)
	await _test_5_stealth_bomber_immunity(scene)
	await _test_6_rocket_and_bomb_physics_and_splash_damage(scene)
	await _test_7_flare_deployment_and_missile_decoy(scene)
	await _test_8_raw_stick_auto_gimbal_primary_fire(scene)
	await _test_9_primary_gun_plane_hit_registration(scene)
	await _test_10_rocket_plane_hit_and_missile_terrain_collision(scene)
	await _test_11_decoyed_missile_flare_cloud_detonation_and_disconnect(scene)
	await _test_12_weapon_cycling_and_slot_selection(scene)
	await _test_13_radar_missile_long_range_and_hard_deck(scene)
	await _test_14_heat_seeker_no_lock_and_in_range(scene)
	await _test_15_realism_tdm_ammo_reload_and_airfield_rearm(scene)
	await _test_16_heavy_bomb_ground_survival_radius_and_ccip(scene)
	
	print("======================================================================")
	print("  ALL 16 COMBAT & WEAPON TESTS PASSED SUCCESSFULLY!")
	print("======================================================================")
	scene.queue_free()
	await process_frame
	quit(0)

# ------------------------------------------------------------------------------
# TEST 1: Archetype Loadout Initialization & Stats
# ------------------------------------------------------------------------------
func _test_1_archetype_loadouts_and_stats() -> void:
	print("[TEST 1] Verifying archetype loadout initialization & stats...")
	var cm := CombatManager.new()
	
	# Trainer (0)
	cm.register_player(1, CombatManager.Archetype.TRAINER)
	var st0: Dictionary = cm.get_state(1)
	assert(st0.hp == 60.0 and st0.max_hp == 60.0 and st0.armor_reduction == 0.0, "Trainer stats mismatch")
	assert(st0.is_stealth == false, "Trainer should not be stealth")
	
	# Brawler (1)
	cm.register_player(2, CombatManager.Archetype.BRAWLER)
	var st1: Dictionary = cm.get_state(2)
	assert(st1.hp == 120.0 and st1.max_hp == 120.0 and is_equal_approx(st1.armor_reduction, 0.30), "Brawler stats mismatch")
	assert(st1.is_stealth == false, "Brawler should not be stealth")
	
	# Stealth Bomber (2)
	cm.register_player(3, CombatManager.Archetype.STEALTH_BOMBER)
	var st2: Dictionary = cm.get_state(3)
	assert(st2.hp == 95.0 and st2.max_hp == 95.0 and is_equal_approx(st2.armor_reduction, 0.15), "Bomber stats mismatch")
	assert(st2.is_stealth == true, "Stealth Bomber MUST have is_stealth = true")
	
	# Interceptor (3)
	cm.register_player(4, CombatManager.Archetype.INTERCEPTOR)
	var st3: Dictionary = cm.get_state(4)
	assert(st3.hp == 60.0 and st3.max_hp == 60.0 and st3.armor_reduction == 0.0, "Interceptor stats mismatch")
	assert(st3.is_stealth == false, "Interceptor should not be stealth")
	
	print("  -> TEST 1 PASSED: Archetype loadouts and stats correctly initialized.")

# ------------------------------------------------------------------------------
# TEST 2: Gun Heat Accumulation, Overheat Lockout, and Cooldown Recovery
# ------------------------------------------------------------------------------
func _test_2_gun_heat_overheat_lockout_and_cooldown() -> void:
	print("[TEST 2] Verifying gun heat accumulation, lockout, and recovery...")
	var cm := CombatManager.new()
	cm.register_player(10, CombatManager.Archetype.INTERCEPTOR) # Light MG: 14 rps, 3.2 heat/shot, 38 cooling/s
	
	# Case 2A: Continuous firing to overheat
	var shot_count := 0
	for step in 200: # ~3.3 seconds at 60 Hz
		var res: Dictionary = cm.update_gun_heat_and_cooldowns(10, 1.0 / 60.0, true)
		if res.can_fire:
			shot_count += 1
		if res.is_overheated:
			break
			
	var st: Dictionary = cm.get_state(10)
	assert(st.is_overheated == true, "Gun must trigger overheat lockout at 100 heat")
	assert(st.gun_heat >= 100.0, "Heat must be 100.0 at overheat")
	assert(shot_count >= 50 and shot_count <= 60, "Light MG should fire ~55-57 shots before overheat, got: %d" % shot_count)
	
	# Case 2B: Lockout persists while cooling down
	var _res_mid: Dictionary = cm.update_gun_heat_and_cooldowns(10, 1.0, false) # Cool for 1.0s (38 heat dissipated)
	assert(st.gun_heat < 65.0 and st.gun_heat > 55.0, "Heat should be ~62 after 1.0s cooling, got: %f" % st.gun_heat)
	assert(st.is_overheated == true, "Lockout must persist while heat > 0")
	var try_fire: Dictionary = cm.update_gun_heat_and_cooldowns(10, 0.016, true)
	assert(try_fire.can_fire == false, "Player must NOT be able to fire while overheated")
	
	# Case 2C: Cooling completely to 0 clears lockout
	for step in 150: # 2.5s cooling
		cm.update_gun_heat_and_cooldowns(10, 1.0 / 60.0, false)
	assert(st.gun_heat == 0.0, "Heat must fully dissipate to 0.0")
	assert(st.is_overheated == false, "Lockout must clear once heat returns to 0.0")
	
	# Case 2D: Non-overheated cooling
	for step in 30: # Fire 0.5s (~7 shots, ~22 heat)
		cm.update_gun_heat_and_cooldowns(10, 1.0 / 60.0, true)
	assert(st.gun_heat > 15.0 and st.gun_heat < 30.0, "Partial firing should accumulate ~22 heat, got: %f" % st.gun_heat)
	assert(st.is_overheated == false, "Partial firing should not overheat")
	for step in 60: # Release trigger and cool 1.0s
		cm.update_gun_heat_and_cooldowns(10, 1.0 / 60.0, false)
	assert(st.gun_heat == 0.0, "Gun should cool back to 0 without lockout")
	
	print("  -> TEST 2 PASSED: Gun heat accumulation, lockout, and cooldown recovery verified.")

# ------------------------------------------------------------------------------
# TEST 3: Heat-Seeker Missile Lock Acquisition (1.6s LOS)
# ------------------------------------------------------------------------------
func _test_3_heat_seeker_missile_lock_acquisition(scene: Node3D) -> void:
	print("[TEST 3] Verifying heat-seeker missile lock acquisition (1.6s LOS)...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR) # Shooter
	cm.register_player(2, CombatManager.Archetype.TRAINER)     # Target
	
	var shooter_pos := Vector3(0, 100, 0)
	var shooter_fwd := Vector3(0, 0, -1)
	var target_pos := Vector3(0, 100, -300) # Directly in boresight at 300m range
	
	var all_players := {
		1: {"p": shooter_pos, "destroyed": false},
		2: {"p": target_pos, "destroyed": false}
	}
	
	# Advance 0.8s (halfway)
	for step in 48: # 48 * (1/60) = 0.8s
		cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	var st_half: Dictionary = cm.get_state(1)
	assert(st_half.lock_state == CombatManager.LockState.ACQUIRING, "Lock state should be ACQUIRING at 0.8s")
	assert(absf(st_half.lock_progress - 0.5) < 0.05, "Lock progress should be ~0.5 at 0.8s, got: %f" % st_half.lock_progress)
	
	# Advance remaining 0.86s (reaching 1.66s total)
	for step in 52:
		cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	var st_full: Dictionary = cm.get_state(1)
	assert(st_full.lock_state == CombatManager.LockState.LOCKED, "Lock state must transition to LOCKED after 1.6s LOS")
	assert(st_full.lock_progress == 1.0, "Lock progress must reach 1.0")
	assert(st_full.lock_target_id == 2, "Lock target must be Player 2")
	
	# Test secondary fire launches missile (lock remains maintained for multiple launches)
	var launch: Dictionary = cm.fire_secondary(1, shooter_pos, shooter_fwd, Vector3(0, 0, -150), all_players)
	assert(launch.success == true, "Secondary missile launch must succeed when locked")
	assert(cm.get_state(1).lock_state == CombatManager.LockState.LOCKED, "Lock must be maintained for multiple missile launches")
	assert(cm.get_state(1).missile_charges == 1, "Missile charges must decrement to 1")
	assert(is_equal_approx(cm.get_state(1).secondary_cooldown, 1.5), "Debounce cooldown must be 1.5s")
	
	# Fire second missile on same lock after 1.5s debounce
	for s in 100: # ~1.66s
		cm.update_gun_heat_and_cooldowns(1, 1.0 / 60.0, false, CombatManager.WeaponSlot.MISSILES)
	var launch2: Dictionary = cm.fire_secondary(1, shooter_pos, shooter_fwd, Vector3(0, 0, -150), all_players)
	assert(launch2.success == true, "Second missile launch on same lock must succeed")
	assert(cm.get_state(1).missile_charges == 0, "Missile charges must decrement to 0")
	
	# Verify missile charge replenishment
	for s in 600: # 10.0s (+1 charge)
		cm.update_gun_heat_and_cooldowns(1, 1.0 / 60.0, false, CombatManager.WeaponSlot.MISSILES)
	assert(cm.get_state(1).missile_charges == 1, "Missile charge must replenish to 1 after 10.0s")
	for s in 600: # 10.0s (+1 charge)
		cm.update_gun_heat_and_cooldowns(1, 1.0 / 60.0, false, CombatManager.WeaponSlot.MISSILES)
	assert(cm.get_state(1).missile_charges == 2, "Missile charge must replenish back to 2 after 20.0s total")
	
	print("  -> TEST 3 PASSED: Heat-seeker missile lock acquisition (1.6s LOS) verified.")

# ------------------------------------------------------------------------------
# TEST 4: Trench Lock-Breaking (Raycast Occlusion Breaking Lock after >0.5s)
# ------------------------------------------------------------------------------
func _test_4_trench_lock_breaking_geometry_occlusion(scene: Node3D) -> void:
	print("[TEST 4] Verifying trench lock-breaking (>0.5s obstacle occlusion)...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(2, CombatManager.Archetype.TRAINER)
	
	var shooter_pos := Vector3(0, 120, 0)
	var shooter_fwd := Vector3(0, 0, -1)
	var target_pos := Vector3(0, 120, -200)
	
	var all_players := {
		1: {"p": shooter_pos, "destroyed": false},
		2: {"p": target_pos, "destroyed": false}
	}
	
	# 1. Establish full lock (1.7s)
	for step in 102:
		cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	assert(cm.get_state(1).lock_state == CombatManager.LockState.LOCKED, "Pre-condition: Must be locked")
	
	# 2. Add building obstacle between shooter and target at z = -100
	var building := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 80, 10)
	shape.shape = box
	building.add_child(shape)
	scene.add_child(building)
	building.global_position = Vector3(0, 120, -100)
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	# 3. Target is occluded for 0.8s (grace period <= 1.2s)
	for step in 48: # 0.8s
		cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	var st_grace: Dictionary = cm.get_state(1)
	assert(st_grace.lock_state == CombatManager.LockState.LOCKED, "Lock must be PRESERVED during <1.2s trench occlusion")
	assert(st_grace.occlusion_time > 0.78, "Occlusion timer must accumulate")
	
	# 4. Target stays occluded past 1.2s (another 30 frames -> 1.3s total)
	for step in 30: # 0.5s -> 1.3s total
		cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	var st_broken: Dictionary = cm.get_state(1)
	assert(st_broken.lock_state == CombatManager.LockState.NONE, "Lock MUST BREAK after >1.2s building occlusion!")
	assert(st_broken.lock_progress == 0.0, "Lock progress must reset to 0.0")
	assert(st_broken.lock_target_id == 0, "Target ID must reset")
	
	building.queue_free()
	await scene.get_tree().physics_frame
	print("  -> TEST 4 PASSED: Trench lock-breaking after >0.5s occlusion verified.")

# ------------------------------------------------------------------------------
# TEST 5: Stealth Bomber Immunity to Radar and Missile Locks
# ------------------------------------------------------------------------------
func _test_5_stealth_bomber_immunity(scene: Node3D) -> void:
	print("[TEST 5] Verifying Stealth Bomber immunity to radar/missile locks...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(3, CombatManager.Archetype.STEALTH_BOMBER)
	
	var shooter_pos := Vector3(0, 50, 0)
	var shooter_fwd := Vector3(0, 0, -1)
	var stealth_pos := Vector3(0, 50, -200) # In clear boresight
	
	var all_players := {
		1: {"p": shooter_pos, "destroyed": false},
		3: {"p": stealth_pos, "destroyed": false}
	}
	
	# Attempt to acquire lock for 1.5 seconds (> 0.8s threshold)
	for step in 90:
		cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
		
	var st: Dictionary = cm.get_state(1)
	assert(st.lock_state == CombatManager.LockState.NONE, "Stealth Bomber MUST NOT be lockable! State must remain NONE")
	assert(st.lock_progress == 0.0, "Stealth Bomber lock progress must remain 0.0")
	assert(st.lock_target_id == 0, "Stealth Bomber target ID must remain 0")
	
	print("  -> TEST 5 PASSED: Stealth Bomber passive lock immunity verified.")

# ------------------------------------------------------------------------------
# TEST 6: Rocket Salvo & Bomb Drop Physics & Splash Damage
# ------------------------------------------------------------------------------
func _test_6_rocket_and_bomb_physics_and_splash_damage(scene: Node3D) -> void:
	print("[TEST 6] Verifying rocket salvo / bomb drop physics & splash damage...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	# Create floor at y = 0
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 2, 200)
	shape.shape = box
	ground.add_child(shape)
	scene.add_child(ground)
	ground.global_position = Vector3(0, -1.0, 0)
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	# Part 6A: Rocket Pod Salvo & Direct / Splash Damage
	cm.register_player(20, CombatManager.Archetype.BRAWLER)
	cm.register_player(21, CombatManager.Archetype.TRAINER) # 100 HP, 0% armor
	var p21 := {"p": Vector3(3.0, 0, -50.0), "destroyed": false, "hp": 100.0, "armor_reduction": 0.0}
	var players_rocket := {20: {"p": Vector3(0, 0, 0)}, 21: p21}
	
	var res_sec: Dictionary = cm.fire_secondary(20, Vector3(0, 0, 0), Vector3(0, 0, -1), Vector3.ZERO, players_rocket)
	assert(res_sec.success == true and res_sec.type == CombatManager.WeaponType.ROCKET_POD, "Rocket salvo must launch")
	assert(cm.active_projectiles.size() == 4, "Rocket pod must spawn 4 rockets in salvo")
	
	# Part 6B: Heavy Payload Bomb One-Shot Kill Across All Aircraft
	cm.active_projectiles.clear()
	cm.register_player(30, CombatManager.Archetype.STEALTH_BOMBER)
	cm.register_player(31, CombatManager.Archetype.INTERCEPTOR) # 60 HP, 0% armor
	cm.register_player(32, CombatManager.Archetype.BRAWLER)     # 120 HP, 30% armor
	
	var p31 := {"p": Vector3(5.0, 0, 0), "destroyed": false, "hp": 60.0, "armor_reduction": 0.0}
	var p32 := {"p": Vector3(8.0, 0, 0), "destroyed": false, "hp": 120.0, "armor_reduction": 0.30}
	var players_bomb := {30: {"p": Vector3(0, 50, 0)}, 31: p31, 32: p32}
	
	# Drop bomb directly above ground at (0, 10, 0)
	cm.fire_secondary(30, Vector3(0, 10, 0), Vector3(0, 0, -1), Vector3(0, 0, 0), players_bomb)
	
	# Advance simulation until bomb hits ground
	for step in 60:
		cm.update_projectiles(1.0 / 60.0, space, players_bomb)
		if p31.destroyed:
			break
			
	assert(p31.hp == 0.0 and p31.destroyed == true, "Fragile Interceptor caught in bomb blast inner radius must be destroyed")
	assert(p32.hp == 0.0 and p32.destroyed == true, "Heavy bomb direct/inner-radius hit must one-shot even the Brawler, got HP: %f" % p32.hp)
	
	ground.queue_free()
	await scene.get_tree().physics_frame
	print("  -> TEST 6 PASSED: Rocket salvo & bomb drop kinematics and splash damage verified.")

# ------------------------------------------------------------------------------
# TEST 7: Flare Deployment Breaking Missile Tracking
# ------------------------------------------------------------------------------
func _test_7_flare_deployment_and_missile_decoy(scene: Node3D) -> void:
	print("[TEST 7] Verifying flare deployment breaking missile tracking...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(2, CombatManager.Archetype.TRAINER)
	
	var target_p := {"p": Vector3(0, 100, -200), "destroyed": false, "hp": 100.0, "armor_reduction": 0.0}
	var all_players := {
		1: {"p": Vector3(0, 100, 0), "destroyed": false},
		2: target_p
	}
	
	# Manually spawn incoming missile targeting Player 2
	cm.active_projectiles.append({
		"id": 999,
		"type": CombatManager.ProjectileType.HEAT_SEEKER_MISSILE,
		"owner_id": 1,
		"position": Vector3(0, 100, -100),
		"prev_position": Vector3(0, 100, -100),
		"velocity": Vector3(0, 0, -300),
		"speed": 320.0,
		"turn_rate": deg_to_rad(65.0),
		"target_id": 2,
		"damage": 55.0,
		"proximity_radius": 4.0,
		"lifetime": 0.0,
		"max_lifetime": 4.5,
		"occlusion_timer": 0.0,
		"tracking_lost": false,
		"decoyed": false,
		"decoy_target_pos": Vector3.ZERO
	})
	
	# Target deploys flares!
	var deployed: bool = cm.deploy_flares(2, target_p.p, Basis.IDENTITY, Vector3(0, 0, -100))
	assert(deployed == true, "Flare deployment must succeed")
	assert(cm.get_state(2).flare_cooldown > 19.5, "Flare cooldown must be 20.0s")
	
	var missile: Dictionary = cm.active_projectiles[0]
	assert(missile.decoyed == true, "Incoming missile MUST be tagged decoyed = true upon flare deployment")
	
	# Advance simulation frames
	for step in 60:
		cm.update_projectiles(1.0 / 60.0, space, all_players)
		
	# Verify Target took 0 damage
	assert(target_p.hp == 100.0, "Target plane must take NO damage after successfully decoying missile with flares!")
	print("  -> TEST 7 PASSED: Flare deployment cleanly breaks missile tracking and decoys homing trajectory.")

# ------------------------------------------------------------------------------
# TEST 8: Raw-Stick Auto-Gimbal Primary Gun Fire Integration
# ------------------------------------------------------------------------------
func _test_8_raw_stick_auto_gimbal_primary_fire(scene: Node3D) -> void:
	print("[TEST 8] Verifying raw-stick auto-gimbal primary fire integration...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	
	# Target positioned 1.5 degrees off boresight at 200m
	var target_off := Vector3(5.23, 100, -200) # angle = atan(5.23 / 200) = 1.5 deg
	var all_players := {
		1: {"p": Vector3(0, 100, 0), "destroyed": false},
		2: {"p": target_off, "destroyed": false}
	}
	
	# Case 8A: Mouse-Aim / Keyboard (is_raw_stick = false)
	var fire_mouse: Dictionary = cm.fire_primary(1, Vector3(0, 100, 0), Vector3(0, 0, -1), false, all_players, space)
	assert(fire_mouse.direction.is_equal_approx(Vector3(0, 0, -1)), "Non-raw stick fire must be strictly along forward boresight")
	
	# Case 8B: Raw-Stick Gamepad / FPV Radio (is_raw_stick = true)
	var fire_stick: Dictionary = cm.fire_primary(1, Vector3(0, 100, 0), Vector3(0, 0, -1), true, all_players, space)
	var expected_dir := (target_off - Vector3(0, 100, 0)).normalized()
	assert(fire_stick.direction.is_equal_approx(expected_dir), "Raw-stick fire must auto-gimbal directly toward target within 2.5 deg cone")
	
	print("  -> TEST 8 PASSED: Raw-stick auto-gimbal primary fire integration verified.")

# ------------------------------------------------------------------------------
# TEST 9: Primary Gun Plane Hit Registration & Damage
# ------------------------------------------------------------------------------
func _test_9_primary_gun_plane_hit_registration(scene: Node3D) -> void:
	print("[TEST 9] Verifying primary gun plane hit registration & damage...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR) # Primary damage = 5.0
	cm.register_player(2, CombatManager.Archetype.TRAINER)     # 100 HP, 0% armor
	
	var shooter_pos := Vector3(0, 100, 0)
	var forward := Vector3(0, 0, -1)
	
	# Case 9A: Direct hit (target at 100m straight ahead, distance = 0.0m <= 3.5m)
	var all_players := {
		1: {"p": shooter_pos, "destroyed": false},
		2: {"p": Vector3(0, 100, -100), "destroyed": false, "hp": 100.0, "armor_reduction": 0.0}
	}
	var res_hit: Dictionary = cm.fire_primary(1, shooter_pos, forward, false, all_players, space)
	assert(res_hit.hit_player_id == 2, "Primary fire must register hit on target plane within 3.5m radius")
	assert(is_equal_approx(all_players[2].hp, 95.0), "Target plane HP must decrease by 5.0 damage (100.0 -> 95.0)")
	
	# Case 9B: Lateral miss (target at 4.0m lateral offset > 3.5m radius)
	all_players[2].p = Vector3(4.0, 100, -100)
	var res_miss: Dictionary = cm.fire_primary(1, shooter_pos, forward, false, all_players, space)
	assert(res_miss.hit_player_id == 0, "Target plane at 4.0m offset must NOT be hit (outside 3.5m bounding radius)")
	assert(is_equal_approx(all_players[2].hp, 95.0), "Target plane HP must not change on miss")
	
	# Case 9C: Bounding radius edge hit (target at 3.0m lateral offset <= 3.5m)
	all_players[2].p = Vector3(3.0, 100, -100)
	var res_edge: Dictionary = cm.fire_primary(1, shooter_pos, forward, false, all_players, space)
	assert(res_edge.hit_player_id == 2, "Target plane at 3.0m offset must be hit (inside 3.5m bounding radius)")
	assert(is_equal_approx(all_players[2].hp, 90.0), "Target plane HP must decrease to 90.0")
	
	# Case 9D: Obstacle occlusion blocks bullet before target plane
	all_players[2].p = Vector3(0, 100, -100)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 20, 4)
	shape.shape = box
	wall.add_child(shape)
	scene.add_child(wall)
	wall.global_position = Vector3(0, 100, -50)
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	var res_blocked: Dictionary = cm.fire_primary(1, shooter_pos, forward, false, all_players, space)
	assert(res_blocked.hit_player_id == 0, "Bullet must be blocked by building before reaching target at -100m")
	assert(is_equal_approx(all_players[2].hp, 90.0), "Target behind building must take no damage")
	
	wall.queue_free()
	await scene.get_tree().physics_frame
	print("  -> TEST 9 PASSED: Primary gun hit registration, bounding radius, and occlusion verified.")

# ------------------------------------------------------------------------------
# TEST 10: Rocket Plane Hit Registration & Missile Terrain Swept Collision
# ------------------------------------------------------------------------------
func _test_10_rocket_plane_hit_and_missile_terrain_collision(scene: Node3D) -> void:
	print("[TEST 10] Verifying rocket plane hit registration & missile terrain collision...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	# Case 10A: Dumb Rocket mid-air strike on enemy plane within 3.0m
	cm.register_player(1, CombatManager.Archetype.BRAWLER)
	cm.register_player(2, CombatManager.Archetype.TRAINER) # 100 HP, 0% armor
	
	var all_players := {
		1: {"p": Vector3(0, 50, 0), "destroyed": false},
		2: {"p": Vector3(1.0, 50, -50), "destroyed": false, "hp": 100.0, "armor_reduction": 0.0}
	}
	
	cm.active_projectiles.append({
		"id": 501,
		"type": CombatManager.ProjectileType.DUMB_ROCKET,
		"owner_id": 1,
		"position": Vector3(0, 50, -10),
		"prev_position": Vector3(0, 50, -10),
		"velocity": Vector3(0, 0, -220), # Heading straight past target
		"gravity": 0.0,
		"direct_damage": 40.0,
		"splash_inner": 5.0,
		"splash_outer": 15.0,
		"splash_damage": 40.0,
		"lifetime": 0.0,
		"max_lifetime": 3.0,
	})
	
	var events_rocket := cm.update_projectiles(0.25, space, all_players) # travels ~55m to z = -65
	assert(cm.active_projectiles.size() == 0, "Rocket must detonate upon direct strike with aircraft")
	assert(events_rocket.size() > 0 and events_rocket[0].event == "rocket_impact", "Rocket impact event emitted")
	assert(events_rocket[0].hit_player_id == 2, "Rocket must register hit on target plane 2")
	assert(all_players[2].hp <= 20.0, "Target plane must suffer direct (40) and splash (40) damage, HP <= 20.0, got: %f" % all_players[2].hp)
	
	# Case 10B: Heat-seeker missile swept static geometry collision (building impact)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(50, 50, 4)
	shape.shape = box
	wall.add_child(shape)
	scene.add_child(wall)
	wall.global_position = Vector3(0, 50, -50)
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame
	
	cm.active_projectiles.append({
		"id": 502,
		"type": CombatManager.ProjectileType.HEAT_SEEKER_MISSILE,
		"owner_id": 1,
		"position": Vector3(0, 50, -20),
		"prev_position": Vector3(0, 50, -20),
		"velocity": Vector3(0, 0, -320),
		"speed": 320.0,
		"turn_rate": deg_to_rad(65.0),
		"target_id": 2,
		"damage": 55.0,
		"proximity_radius": 4.0,
		"lifetime": 0.0,
		"max_lifetime": 4.5,
		"occlusion_timer": 0.0,
		"tracking_lost": true, # Ballistic path directly into wall
		"decoyed": false,
		"decoy_target_pos": Vector3.ZERO
	})
	
	var events_missile := cm.update_projectiles(0.2, space, all_players) # travels ~64m past wall at -50
	assert(cm.active_projectiles.size() == 0, "Missile must detonate against building wall")
	assert(events_missile.size() > 0 and events_missile[0].event == "missile_impact", "Missile impact event emitted on terrain collision")
	
	wall.queue_free()
	await scene.get_tree().physics_frame
	print("  -> TEST 10 PASSED: Rocket aerial plane strike and missile terrain collision verified.")

# ------------------------------------------------------------------------------
# TEST 11: Decoyed Missile Flare Cloud Detonation & Target Disconnect Cleanup
# ------------------------------------------------------------------------------
func _test_11_decoyed_missile_flare_cloud_detonation_and_disconnect(scene: Node3D) -> void:
	print("[TEST 11] Verifying decoyed missile flare cloud detonation & target disconnect...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	
	# Case 11A: Decoyed missile proximity detonation at flare cloud (<= 5.0m)
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(2, CombatManager.Archetype.TRAINER)
	
	var all_players := {
		1: {"p": Vector3(0, 100, 0), "destroyed": false},
		2: {"p": Vector3(0, 100, -200), "destroyed": false, "hp": 100.0}
	}
	
	cm.active_projectiles.append({
		"id": 601,
		"type": CombatManager.ProjectileType.HEAT_SEEKER_MISSILE,
		"owner_id": 1,
		"position": Vector3(0, 100, -98), # 2.0m away from flare cloud at (0, 100, -100)
		"prev_position": Vector3(0, 100, -98),
		"velocity": Vector3(0, 0, -320),
		"speed": 320.0,
		"turn_rate": deg_to_rad(65.0),
		"target_id": 2,
		"damage": 55.0,
		"proximity_radius": 4.0,
		"lifetime": 0.5,
		"max_lifetime": 4.5,
		"occlusion_timer": 0.0,
		"tracking_lost": false,
		"decoyed": true,
		"decoy_target_pos": Vector3(0, 100, -100)
	})
	
	var events_decoy := cm.update_projectiles(0.016, space, all_players)
	assert(cm.active_projectiles.size() == 0, "Decoyed missile must detonate harmlessly at flare cloud within 5.0m")
	assert(events_decoy.size() > 0 and events_decoy[0].event == "missile_decoyed_detonation", "Decoy detonation event emitted")
	assert(all_players[2].hp == 100.0, "Target plane must remain undamaged after flare decoy detonation")
	
	# Case 11B: Target disconnect / erasure in all_players sets tracking_lost = true
	cm.active_projectiles.append({
		"id": 602,
		"type": CombatManager.ProjectileType.HEAT_SEEKER_MISSILE,
		"owner_id": 1,
		"position": Vector3(0, 50, 0),
		"prev_position": Vector3(0, 50, 0),
		"velocity": Vector3(0, 0, -320),
		"speed": 320.0,
		"turn_rate": deg_to_rad(65.0),
		"target_id": 999, # Target not present in all_players!
		"damage": 55.0,
		"proximity_radius": 4.0,
		"lifetime": 0.1,
		"max_lifetime": 4.5,
		"occlusion_timer": 0.0,
		"tracking_lost": false,
		"decoyed": false,
		"decoy_target_pos": Vector3.ZERO
	})
	
	cm.update_projectiles(0.016, space, all_players)
	assert(cm.active_projectiles.size() == 1, "Missile remains active on ballistic trajectory")
	assert(cm.active_projectiles[0].tracking_lost == true, "Missile targeting disconnected player must lose tracking")
	
	print("  -> TEST 11 PASSED: Flare cloud detonation & target disconnect handling verified.")

# ------------------------------------------------------------------------------
# TEST 12: Single Primary Weapon Per Plane (GUNS or CANNONS) + MISSILES
# ------------------------------------------------------------------------------
func _test_12_weapon_cycling_and_slot_selection(scene: Node3D) -> void:
	print("[TEST 12] Verifying single primary weapon per plane (GUNS or CANNONS) + MISSILES...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state
	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR) # GUNS primary
	cm.register_player(2, CombatManager.Archetype.TRAINER)     # GUNS primary
	cm.register_player(3, CombatManager.Archetype.BRAWLER)     # CANNONS primary

	# Initial weapon matches plane's single primary slot
	assert(cm.get_selected_weapon(1) == CombatManager.WeaponSlot.GUNS, "Interceptor initial weapon must be GUNS")
	assert(cm.get_selected_weapon(3) == CombatManager.WeaponSlot.CANNONS, "Brawler initial weapon must be CANNONS")

	# Cycling toggles strictly between primary and MISSILES (never selects the other primary)
	assert(cm.cycle_weapon(1, 1) == CombatManager.WeaponSlot.MISSILES, "Interceptor cycle must go GUNS -> MISSILES")
	assert(cm.cycle_weapon(1, 1) == CombatManager.WeaponSlot.GUNS, "Interceptor cycle must wrap MISSILES -> GUNS")
	assert(cm.cycle_weapon(3, 1) == CombatManager.WeaponSlot.MISSILES, "Brawler cycle must go CANNONS -> MISSILES")
	assert(cm.cycle_weapon(3, 1) == CombatManager.WeaponSlot.CANNONS, "Brawler cycle must wrap MISSILES -> CANNONS")

	# Direct selection of CANNONS on a GUNS plane snaps to GUNS; GUNS on a CANNONS plane snaps to CANNONS
	cm.select_weapon(1, CombatManager.WeaponSlot.CANNONS)
	assert(cm.get_selected_weapon(1) == CombatManager.WeaponSlot.GUNS, "GUNS plane cannot select CANNONS")
	cm.select_weapon(3, CombatManager.WeaponSlot.GUNS)
	assert(cm.get_selected_weapon(3) == CombatManager.WeaponSlot.CANNONS, "CANNONS plane cannot select GUNS")

	# Firing Brawler CANNONS hits target and applies cannon damage (28.0)
	var all_players := {
		3: {"p": Vector3(0, 50, 0), "destroyed": false},
		2: {"p": Vector3(0, 50, -100), "destroyed": false, "hp": 100.0, "armor_reduction": 0.0}
	}
	var res_cannon: Dictionary = cm.fire_active_weapon(3, Vector3(0, 50, 0), Vector3(0, 0, -1), Vector3.ZERO, false, all_players, space)
	assert(res_cannon.success == true and res_cannon.hit_player_id == 2, "Brawler cannon fire must hit target")
	assert(is_equal_approx(res_cannon.damage, 28.0), "Brawler cannon damage must be 28.0")
	assert(is_equal_approx(all_players[2].hp, 72.0), "Target HP reduced by 28.0 from cannon hit")

	# Selecting MISSILES on Brawler launches rocket pod salvo
	cm.select_weapon(3, CombatManager.WeaponSlot.MISSILES)
	var res_missiles: Dictionary = cm.fire_active_weapon(3, Vector3(0, 50, 0), Vector3(0, 0, -1), Vector3.ZERO, false, all_players, space)
	assert(res_missiles.success == true and res_missiles.type == CombatManager.WeaponType.ROCKET_POD, "Active weapon MISSILES on Brawler launches rocket pod salvo")

	print("  -> TEST 12 PASSED: Single primary weapon per plane + MISSILES verified.")

# ------------------------------------------------------------------------------
# TEST 13: Radar Missile (2x Range, Flare Immunity, & Hard Deck Lock Break)
# ------------------------------------------------------------------------------
func _test_13_radar_missile_long_range_and_hard_deck(scene: Node3D) -> void:
	print("[TEST 13] Verifying radar missile 2x range, flare immunity, and hard deck counterplay...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state

	var trainer_sec: Dictionary = CombatManager.ARCHETYPE_CONFIGS[CombatManager.Archetype.TRAINER].secondary
	var inter_sec: Dictionary = CombatManager.ARCHETYPE_CONFIGS[CombatManager.Archetype.INTERCEPTOR].secondary
	assert(inter_sec.type == CombatManager.WeaponType.RADAR_MISSILE, "Interceptor AIM-120 AMRAAM must be RADAR_MISSILE")
	assert(is_equal_approx(float(inter_sec.lock_range), float(trainer_sec.lock_range) * 2.0), "Radar missile range must be 2x heat-seeker range")

	cm.register_player(1, CombatManager.Archetype.INTERCEPTOR)
	cm.register_player(2, CombatManager.Archetype.TRAINER)

	var shooter_pos := Vector3(0, 200, 0)
	var shooter_fwd := Vector3(0, 0, -1)
	var all_players := {
		1: {"p": shooter_pos, "destroyed": false},
		2: {"p": Vector3(0, 200, -3500), "destroyed": false, "hp": 100.0, "armor_reduction": 0.0}
	}

	# 1. Verify lock acquisition at 3500m (well beyond 2000m heat-seeker range)
	for _s in 105:
		cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	assert(cm.get_state(1).lock_state == CombatManager.LockState.LOCKED, "Radar missile must acquire lock at 3500m above hard deck")

	# 2. Launch radar missile and verify countermeasures decoy it
	var launch: Dictionary = cm.fire_secondary(1, shooter_pos, shooter_fwd, Vector3(0, 0, -150), all_players)
	assert(launch.success == true and launch.type == CombatManager.WeaponType.RADAR_MISSILE, "Radar missile launch must succeed")
	cm.deploy_flares(2, all_players[2].p, Basis.IDENTITY, Vector3(0, 0, -100))
	cm.update_projectiles(1.0 / 60.0, space, all_players)
	var m_proj: Dictionary = {}
	for p in cm.active_projectiles:
		if int(p.get("type", -1)) == CombatManager.ProjectileType.RADAR_MISSILE:
			m_proj = p
			break
	assert(not m_proj.is_empty(), "Radar missile must remain active")
	assert(bool(m_proj.get("decoyed", false)), "Countermeasures must decoy radar missiles")

	# 3. Clear flares, re-acquire, fire second radar missile, then dive below hard deck -> loses tracking
	cm.get_state(2)["flare_active_timer"] = 0.0
	cm.get_state(1).secondary_cooldown = 0.0
	for _s in 105:
		cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	assert(cm.get_state(1).lock_state == CombatManager.LockState.LOCKED, "Radar missile must re-acquire once countermeasures finish")
	var launch2: Dictionary = cm.fire_secondary(1, shooter_pos, shooter_fwd, Vector3(0, 0, -150), all_players)
	assert(launch2.success == true, "Second radar missile launch must succeed")
	var m_proj2: Dictionary = cm.active_projectiles[-1]
	all_players[2].p = Vector3(0, 25, -3500)
	cm.update_projectiles(1.0 / 60.0, space, all_players)
	assert(bool(m_proj2.get("tracking_lost", false)), "Radar missile must lose tracking when target dives below hard deck")

	cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	assert(cm.get_state(1).lock_state == CombatManager.LockState.NONE, "Radar cannot maintain or acquire lock below hard deck")

	print("  -> TEST 13 PASSED: Radar missile 2x range, countermeasure decoy, and hard deck counterplay verified.")

# ------------------------------------------------------------------------------
# TEST 14: Heat-Seeker Fire-Without-Lock & In-Range Acquisition
# ------------------------------------------------------------------------------
func _test_14_heat_seeker_no_lock_and_in_range(scene: Node3D) -> void:
	print("[TEST 14] Verifying heat-seeker fire-without-lock, instant in-range detection, and free-flight IR acquisition...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state

	cm.register_player(1, CombatManager.Archetype.TRAINER) # AIM-9X HEAT_SEEKER
	cm.register_player(2, CombatManager.Archetype.BRAWLER)

	var shooter_pos := Vector3(0, 150, 0)
	var shooter_fwd := Vector3(0, 0, -1)
	var all_players := {
		1: {"p": shooter_pos, "destroyed": false},
		2: {"p": Vector3(0, 150, -800), "destroyed": false, "hp": 220.0, "armor_reduction": 0.7}
	}

	# 1. Fire heat-seeker WITHOUT ever calling update_heat_seeker_lock -> must succeed immediately
	var launch_no_lock: Dictionary = cm.fire_secondary(1, shooter_pos, shooter_fwd, Vector3(0, 0, -120), all_players)
	assert(launch_no_lock.success == true and launch_no_lock.type == CombatManager.WeaponType.HEAT_SEEKER, "Heat-seeker must fire without requiring a lock")

	# 2. Onboard IR seeker acquires target in forward cone during flight
	cm.update_projectiles(1.0 / 60.0, space, all_players)
	var hs_proj: Dictionary = cm.active_projectiles[0]
	assert(int(hs_proj.get("target_id", 0)) == 2, "Free-flight heat-seeker must latch onto target entering its IR seeker cone")

	# 3. Single-tick update_heat_seeker_lock immediately reports target in range (no 1.6s wait)
	var ir_res: Dictionary = cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	assert(int(ir_res.target_id) == 2 and int(ir_res.lock_state) == CombatManager.LockState.LOCKED, "Heat-seeker must immediately report in-range target on first tick")

	# 4. Out of range (>2000m) clears in-range state
	all_players[2].p = Vector3(0, 150, -2600)
	var ir_far: Dictionary = cm.update_heat_seeker_lock(1, shooter_pos, shooter_fwd, all_players, space, 1.0 / 60.0)
	assert(int(ir_far.target_id) == 0 and int(ir_far.lock_state) == CombatManager.LockState.NONE, "Heat-seeker must clear in-range state beyond 2000m")

	print("  -> TEST 14 PASSED: Heat-seeker fire-without-lock, instant in-range detection, and free-flight IR acquisition verified.")

# ------------------------------------------------------------------------------
# TEST 15: Realism TDM (Magazine/Reserve Ammo, Reload, No Cooldowns, Airfield Rearm)
# ------------------------------------------------------------------------------
func _test_15_realism_tdm_ammo_reload_and_airfield_rearm(_scene: Node3D) -> void:
	print("[TEST 15] Verifying Realism TDM ammo, magazine reload, finite missiles/flares, & airfield rearm...")
	var cm := CombatManager.new()
	cm.realism_mode = true
	cm.register_player(1, CombatManager.Archetype.BRAWLER) # 45 mag / 180 reserve, 4 rockets, 5 flares
	var cs: Dictionary = cm.get_state(1)
	assert(int(cs.mag_ammo) == 45 and int(cs.reserve_ammo) == 180, "Brawler starts with 45/180 cannon ammo")

	# Fire 10 shots -> no gun heat accumulated, mag decrements to 35
	var fired := 0
	for _step in 120:
		var r := cm.update_gun_heat_and_cooldowns(1, 0.02, true)
		if r.can_fire:
			fired += 1
			if fired >= 10:
				break
	assert(fired == 10 and int(cs.mag_ammo) == 35 and float(cs.gun_heat) == 0.0 and not cs.is_overheated, "Realism mode uses magazine ammo with zero overheat")

	# Manual reload via start_reload() transfers 10 rounds from reserve -> mag
	assert(cm.start_reload(1), "Manual reload must start when mag < mag_size and reserve > 0")
	assert(float(cs.reload_timer) > 0.0, "Reload timer must be active")
	var blocked := cm.update_gun_heat_and_cooldowns(1, 0.05, true)
	assert(not blocked.can_fire, "Cannot fire while reloading")
	for _t in 30:
		cm.update_gun_heat_and_cooldowns(1, 0.1, false)
	assert(int(cs.mag_ammo) == 45 and int(cs.reserve_ammo) == 170, "Reload must top up mag from reserve (45/170)")

	# Finite missiles & flares do NOT auto-refill over time
	var all_p := {1: {"p": Vector3(0, 150, 0), "destroyed": false}}
	cm.select_weapon(1, CombatManager.WeaponSlot.MISSILES)
	assert(cm.fire_secondary(1, Vector3(0, 150, 0), Vector3(0, 0, -1), Vector3.ZERO, all_p).success, "First rocket salvo must fire")
	assert(int(cs.missile_charges) == 3, "Missile/rocket charges decrement in realism mode")
	for _wait in 20:
		cm.update_gun_heat_and_cooldowns(1, 1.0, false)
	assert(int(cs.missile_charges) == 3, "Missiles must NOT auto-refill in realism mode")
	assert(cm.deploy_flares(1, Vector3(0, 150, 0), Basis.IDENTITY, Vector3.ZERO), "Flare deploy must succeed")
	assert(int(cs.flare_charges) == 4, "Flare charges must decrement in realism mode")

	# Damage hull & verify airfield rearm_and_repair restores everything
	cs.hp = 40.0
	assert(cm.needs_rearm_or_repair(1), "Damaged/spent aircraft must need airfield rearm & repair")
	cm.rearm_and_repair(1)
	assert(is_equal_approx(float(cs.hp), float(cs.max_hp)), "Airfield repair must restore full HP")
	assert(int(cs.mag_ammo) == 45 and int(cs.reserve_ammo) == 180, "Airfield rearm must restore full mag & reserve ammo")
	assert(int(cs.missile_charges) == 4 and int(cs.flare_charges) == 5, "Airfield rearm must restore full missiles & flares")
	assert(not cm.needs_rearm_or_repair(1), "Fully rearmed & repaired aircraft no longer needs rearm")

	print("  -> TEST 15 PASSED: Realism TDM ammo, reload, finite ordnance/flares, & airfield rearm/repair verified.")

# ------------------------------------------------------------------------------
# TEST 16: Heavy Bomb Ground Survival, Enlarged Blast Radius, & CCIP Prediction
# ------------------------------------------------------------------------------
func _test_16_heavy_bomb_ground_survival_radius_and_ccip(scene: Node3D) -> void:
	print("[TEST 16] Verifying GBU-31 bomb survives high-altitude drop to ground, 65m blast radius, & CCIP accuracy...")
	var cm := CombatManager.new()
	var space := scene.get_world_3d().direct_space_state

	# Build a large flat ground slab at y = 0 directly below the bomber
	var ground := StaticBody3D.new()
	var g_shape := CollisionShape3D.new()
	var g_box := BoxShape3D.new()
	g_box.size = Vector3(2000.0, 2.0, 2000.0)
	g_shape.shape = g_box
	ground.add_child(g_shape)
	scene.add_child(ground)
	ground.global_position = Vector3(0.0, -1.0, -600.0)
	await scene.get_tree().physics_frame
	await scene.get_tree().physics_frame

	cm.register_player(1, CombatManager.Archetype.STEALTH_BOMBER)
	cm.register_player(2, CombatManager.Archetype.TRAINER) # 60 HP, 0% armor

	var drop_origin := Vector3(0.0, 900.0, 0.0) # High altitude -> >10s fall time (previously expired at 8s!)
	var plane_vel := Vector3(0.0, 0.0, -70.0)

	# 1. Predict CCIP impact point
	var ccip: Dictionary = CombatManager.predict_bomb_impact(drop_origin, plane_vel, space, 0.0, CombatManager.Archetype.STEALTH_BOMBER)
	assert(bool(ccip.get("hit", false)), "CCIP must predict ground impact from 900m altitude")
	assert(float(ccip.get("tti", 0.0)) > 9.0, "High-altitude bomb TTI must exceed 9.0s (got %.2f)" % float(ccip.get("tti", 0.0)))
	assert(is_equal_approx(float(ccip.get("radius", 0.0)), 65.0), "GBU-31 blast radius must be 65.0m")

	var predicted_pos: Vector3 = ccip.pos
	# Place target plane 45m away from predicted impact (inside 65m outer blast radius!)
	var all_players := {
		1: {"p": drop_origin, "destroyed": false, "hp": 110.0, "armor_reduction": 0.2},
		2: {"p": predicted_pos + Vector3(45.0, 2.0, 0.0), "destroyed": false, "hp": 60.0, "armor_reduction": 0.0},
	}

	# 2. Drop GBU-31 and simulate until ground impact
	var fire_res: Dictionary = cm.fire_secondary(1, drop_origin, Vector3(0.0, 0.0, -1.0), plane_vel, all_players)
	assert(fire_res.success == true and fire_res.type == CombatManager.WeaponType.HEAVY_BOMB, "GBU-31 drop must succeed")
	assert(cm.active_projectiles.size() == 1, "GBU-31 projectile must be active")

	var impact_ev: Dictionary = {}
	var sim_time := 0.0
	var dt := 1.0 / 60.0
	while sim_time < 25.0 and cm.active_projectiles.size() > 0:
		var evs := cm.update_projectiles(dt, space, all_players)
		sim_time += dt
		for ev in evs:
			if ev.event == "bomb_detonation":
				impact_ev = ev
				break
		if not impact_ev.is_empty():
			break

	assert(not impact_ev.is_empty(), "GBU-31 must survive >10s fall and detonate on ground (not expire mid-air)")
	assert(sim_time > 9.0, "Actual fall time must exceed 9.0s, got %.2f" % sim_time)
	var actual_pos: Vector3 = impact_ev.pos
	assert(actual_pos.distance_to(predicted_pos) < 8.0, "CCIP predicted impact must match actual bomb impact within 8m (err=%.2fm)" % actual_pos.distance_to(predicted_pos))
	assert(float(all_players[2].hp) < 60.0, "Target 45m from impact must suffer splash damage within 65m blast radius (hp=%.1f)" % float(all_players[2].hp))

	ground.queue_free()
	await scene.get_tree().physics_frame
	print("  -> TEST 16 PASSED: GBU-31 ground survival (%.2fs fall), 65m splash, & CCIP accuracy (err=%.2fm) verified." % [sim_time, actual_pos.distance_to(predicted_pos)])
