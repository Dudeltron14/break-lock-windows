class_name BotAI
extends RefCounted

## Whisker Raycast AI Bot with Combat State Machine & Urban Trench Tactics
## Implements Milestone 7 Step 7: Multi-directional whiskers, time-slicing,
## quadratic lead intercept, heat-managed firing, flare defense, and high-yaw steering.

const MouseAim = preload("res://mouse_aim.gd")
const CombatManager = preload("res://combat.gd")

enum State {
	LOITER = 0,
	PURSUIT = 1,
	ENGAGEMENT = 2,
	DEFENSIVE_TRENCH_BREAK = 3,
}
# Alias for backwards compatibility with any naming
const BotCombatState = State

enum Personality {
	ROOKIE = 0,
	AGGRESSIVE = 1,
	BOOM_AND_ZOOM = 2,
	ACE = 3,
}
const PERSONALITY_NAMES := ["ROOKIE", "AGGRESSIVE", "BOOM & ZOOM", "ACE"]
const PERSONALITY_CONFIGS := {
	Personality.ROOKIE: {
		"name": "ROOKIE",
		"reaction_rate": 2.4,        # Slowest reaction to sudden break turns
		"aim_wander_deg": 5.2,       # Wider gun dispersion
		"turn_authority": 0.72,      # Less crisp turn rate in pursuit
		"overshoot_dist": 190.0,     # Overshoots easily when closing
		"overshoot_closing": 18.0,
		"engagement_patience": 4.2,  # Breaks off quickly if target jinks
		"break_off_duration": 3.6,
		"speed_match_gain": 0.25,    # Poor speed matching -> easy to force overshoot
		"break_turn_shake_rad": 0.85,
	},
	Personality.AGGRESSIVE: {
		"name": "AGGRESSIVE",
		"reaction_rate": 4.2,
		"aim_wander_deg": 3.0,
		"turn_authority": 0.86,
		"overshoot_dist": 150.0,     # Pushes hard -> chopping throttle forces overshoot
		"overshoot_closing": 24.0,
		"engagement_patience": 6.5,
		"break_off_duration": 2.6,
		"speed_match_gain": 0.35,
		"break_turn_shake_rad": 1.15,
	},
	Personality.BOOM_AND_ZOOM: {
		"name": "BOOM & ZOOM",
		"reaction_rate": 3.8,
		"aim_wander_deg": 2.4,
		"turn_authority": 0.80,      # Prefers energy passes over turn fights
		"overshoot_dist": 210.0,     # Pulls up & extends early after a slashing pass
		"overshoot_closing": 20.0,
		"engagement_patience": 3.4,  # Short burst window, then climbs away to reset
		"break_off_duration": 4.2,
		"speed_match_gain": 0.15,    # Keeps high speed instead of matching slow turns
		"break_turn_shake_rad": 0.95,
	},
	Personality.ACE: {
		"name": "ACE",
		"reaction_rate": 6.0,        # Sharp, but still human-shakeable
		"aim_wander_deg": 1.7,
		"turn_authority": 0.94,
		"overshoot_dist": 120.0,
		"overshoot_closing": 32.0,
		"engagement_patience": 8.5,
		"break_off_duration": 2.2,
		"speed_match_gain": 0.55,
		"break_turn_shake_rad": 1.45,
	},
}

enum GameMode {
	URBAN_FFA = 0,
	URBAN_TDM = 1,
	GATE_RACE = 2,
	REALISM_TDM = 3,
	ATTACK_DEFEND = 4,
}

enum WhiskerID {
	FWD_CENTER = 0,
	FRONT_LEFT = 1,
	FRONT_RIGHT = 2,
	FRONT_UP = 3,
	FRONT_DOWN = 4,
	CORNER_UP_L = 5,
	CORNER_UP_R = 6,
	CORNER_DN_L = 7,
	CORNER_DN_R = 8,
	LATERAL_LEFT = 9,
	LATERAL_RIGHT = 10,
	VENTRAL_LOCAL = 11,
	VENTRAL_WORLD = 12,
	COUNT = 13
}

const WHISKER_RANGES := {
	WhiskerID.FWD_CENTER: 280.0,
	WhiskerID.FRONT_LEFT: 185.0,
	WhiskerID.FRONT_RIGHT: 185.0,
	WhiskerID.FRONT_UP: 165.0,
	WhiskerID.FRONT_DOWN: 185.0,
	WhiskerID.CORNER_UP_L: 165.0,
	WhiskerID.CORNER_UP_R: 165.0,
	WhiskerID.CORNER_DN_L: 165.0,
	WhiskerID.CORNER_DN_R: 165.0,
	WhiskerID.LATERAL_LEFT: 95.0,
	WhiskerID.LATERAL_RIGHT: 95.0,
	WhiskerID.VENTRAL_LOCAL: 85.0,
	WhiskerID.VENTRAL_WORLD: 110.0
}

const WHISKER_WEIGHTS := {
	WhiskerID.FWD_CENTER: 3.5,
	WhiskerID.FRONT_LEFT: 2.0,
	WhiskerID.FRONT_RIGHT: 2.0,
	WhiskerID.FRONT_UP: 2.2,
	WhiskerID.FRONT_DOWN: 2.4,
	WhiskerID.CORNER_UP_L: 1.8,
	WhiskerID.CORNER_UP_R: 1.8,
	WhiskerID.CORNER_DN_L: 1.8,
	WhiskerID.CORNER_DN_R: 1.8,
	WhiskerID.LATERAL_LEFT: 1.2,
	WhiskerID.LATERAL_RIGHT: 1.2,
	WhiskerID.VENTRAL_LOCAL: 2.8,
	WhiskerID.VENTRAL_WORLD: 2.8
}

const ARCHETYPE_LOOKAHEAD_MULT := {
	0: 1.0,  # Trainer (F-16)
	1: 0.80, # Brawler (F/A-18F, tight corners, high scrape armor)
	2: 0.90, # Stealth Bomber (Gripen)
	3: 1.15, # Interceptor (Su-35, fragile, cautious, early avoidance)
	4: 1.25, # Foxbat (MiG-25, supersonic boom-and-zoom, extra lookahead)
	5: 0.95, # Dragon (J-10, agile knife-fighter)
}

const COLLISION_MASK_STATIC := 1

const CONSTANTS := {
	"MAX_DETECTION_RANGE": 2400.0,
	"ENGAGEMENT_RANGE": 650.0,
	"MIN_FIRE_RANGE": 15.0,
	"RAMMING_AVOID_RANGE": 75.0,
	"STEALTH_ACQUISITION_RANGE": 650.0,
	"CONVERGENCE_ANGLE_DEG": 4.0,
	"AUTO_GIMBAL_ANGLE_DEG": 2.5,
	"GUN_HEAT_CUTOFF": 85.0,
	"TRENCH_OCCLUSION_REQUIRED": 0.5,
	"DEFENSIVE_HP_RATIO": 0.35,
	"RECOVERY_HP_RATIO": 0.50,
}

# --- Instance State ---
var bot_id: int = 0
var archetype: int = 3
var team: int = 0
var personality: int = Personality.AGGRESSIVE
var main_ref: WeakRef

var current_state: int = State.LOITER
var state_time: float = 0.0
var target_id: int = 0
var target_last_pos: Vector3 = Vector3.ZERO
var target_last_vel: Vector3 = Vector3.ZERO
var target_lost_timer: float = 0.0

# Human-like imperfect pursuit & personality state
var perceived_target_pos: Vector3 = Vector3.ZERO
var perceived_target_vel: Vector3 = Vector3.ZERO
var _has_perceived_target: bool = false
var _prev_target_heading: Vector3 = Vector3.ZERO
var _aim_phase: float = 0.0
var break_off_timer: float = 0.0
var break_off_dir: Vector3 = Vector3.UP
var engagement_timer: float = 0.0

var skyline_altitude: float = 380.0
var target_altitude: float = 380.0
var patrol_center: Vector3 = Vector3.ZERO
var patrol_angle: float = 0.0
var patrol_radius: float = 350.0

var commanded_throttle: float = 0.70
var commanded_boosting: bool = false
var commanded_brake: bool = false
var commanded_controls: Vector3 = Vector3.ZERO
var request_fire_primary: bool = false
var request_fire_secondary: bool = false
var request_deploy_flares: bool = false

var obstacle_detected: bool = false
var repulsion_vector: Vector3 = Vector3.ZERO
var obstacle_urgency: float = 0.0
var closest_obstacle_dist: float = 9999.0
var closest_obstacle_normal: Vector3 = Vector3.UP
var wall_tangent: Vector3 = Vector3.ZERO

var frame_count: int = 0
var cached_hits: Dictionary = {}
var ray_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()

var prev_pitch_err: float = 0.0
var prev_roll_err: float = 0.0
var prev_yaw_err: float = 0.0

var instructor_state: Dictionary = {}
var last_scrape_timer: float = 0.0
var scrape_deflection_normal: Vector3 = Vector3.ZERO
var incoming_missile_id: int = 0
var under_attack_timer: float = 0.0
var is_raw_stick: bool = true
var takeoff_climb_timer: float = 0.0
var rtb_active: bool = false
var rtb_final := false
var rtb_go_around := false
var rtb_reposition := false
var rtb_turn_side := 1.0

func setup(id: int, p_archetype: int, p_team: int, main_scene: Node3D = null, p_personality: int = -1) -> void:
	bot_id = id
	archetype = p_archetype
	team = p_team
	if p_personality >= 0 and p_personality <= Personality.ACE:
		personality = p_personality
	else:
		# Varied default mix across bots based on ID + archetype flavor
		personality = posmod(id + p_archetype, 4)
	_aim_phase = float(id) * 1.73
	_has_perceived_target = false
	_prev_target_heading = Vector3.ZERO
	break_off_timer = 0.0
	engagement_timer = 0.0
	if main_scene:
		main_ref = weakref(main_scene)
		if main_scene.has_method("_spawn_position"):
			var sp: Vector3 = main_scene._spawn_position()
			skyline_altitude = maxf(380.0, sp.y + 60.0)
			patrol_center = Vector3(sp.x, skyline_altitude, sp.z)
		else:
			skyline_altitude = 380.0
			patrol_center = Vector3(0, skyline_altitude, 0)
	else:
		skyline_altitude = 380.0
		patrol_center = Vector3(0, skyline_altitude, 0)

	target_altitude = skyline_altitude
	current_state = State.LOITER
	patrol_angle = randf() * TAU
	patrol_radius = randf_range(250.0, 450.0)
	frame_count = 0
	cached_hits.clear()
	instructor_state.clear()
	ray_query = PhysicsRayQueryParameters3D.new()
	ray_query.collision_mask = COLLISION_MASK_STATIC
	ray_query.collide_with_areas = false
	ray_query.collide_with_bodies = true

## Computes local or world unit direction vector for whisker
static func get_whisker_direction(whisker_id: int, basis: Basis) -> Vector3:
	match whisker_id:
		WhiskerID.FWD_CENTER:
			return -basis.z
		WhiskerID.FRONT_LEFT:
			return (basis * Vector3(-0.4226, 0.0, -0.9063)).normalized()
		WhiskerID.FRONT_RIGHT:
			return (basis * Vector3(0.4226, 0.0, -0.9063)).normalized()
		WhiskerID.FRONT_UP:
			return (basis * Vector3(0.0, 0.4226, -0.9063)).normalized()
		WhiskerID.FRONT_DOWN:
			return (basis * Vector3(0.0, -0.4226, -0.9063)).normalized()
		WhiskerID.CORNER_UP_L:
			return (basis * Vector3(-0.397, 0.342, -0.852)).normalized()
		WhiskerID.CORNER_UP_R:
			return (basis * Vector3(0.397, 0.342, -0.852)).normalized()
		WhiskerID.CORNER_DN_L:
			return (basis * Vector3(-0.397, -0.342, -0.852)).normalized()
		WhiskerID.CORNER_DN_R:
			return (basis * Vector3(0.397, -0.342, -0.852)).normalized()
		WhiskerID.LATERAL_LEFT:
			return (basis * Vector3(-0.9659, 0.0, -0.2588)).normalized()
		WhiskerID.LATERAL_RIGHT:
			return (basis * Vector3(0.9659, 0.0, -0.2588)).normalized()
		WhiskerID.VENTRAL_LOCAL:
			return -basis.y
		WhiskerID.VENTRAL_WORLD:
			return Vector3.DOWN
		_:
			return -basis.z

## Evaluates whiskers using 3-tier time-sliced scheduling
func update_whiskers(
	origin: Vector3,
	basis: Basis,
	velocity: Vector3,
	space_state: PhysicsDirectSpaceState3D,
	force_burst: bool = false,
	dt: float = 0.01667
) -> Dictionary:
	var air_speed: float = velocity.length()
	var type_mult: float = float(ARCHETYPE_LOOKAHEAD_MULT.get(archetype, 1.0))
	var frame := frame_count
	frame_count += 1
	
	# Determine active whisker subset for this frame
	var active_ids: Array[int] = []
	if force_burst:
		for i in WhiskerID.COUNT:
			active_ids.append(i)
	else:
		# Tier 1: Every frame (60 Hz)
		active_ids.append(WhiskerID.FWD_CENTER)
		active_ids.append(WhiskerID.VENTRAL_WORLD)
		active_ids.append(WhiskerID.FRONT_DOWN)
		
		# Tier 2: Alternating frames (30 Hz)
		if frame % 2 == 0:
			active_ids.append(WhiskerID.FRONT_LEFT)
			active_ids.append(WhiskerID.FRONT_RIGHT)
			active_ids.append(WhiskerID.FRONT_UP)
		else:
			active_ids.append(WhiskerID.CORNER_UP_L)
			active_ids.append(WhiskerID.CORNER_UP_R)
			active_ids.append(WhiskerID.CORNER_DN_L)
			active_ids.append(WhiskerID.CORNER_DN_R)
		
		# Tier 3: Rotating every 3rd frame (20 Hz)
		var t3_mod := frame % 3
		if t3_mod == 0:
			active_ids.append(WhiskerID.LATERAL_LEFT)
		elif t3_mod == 1:
			active_ids.append(WhiskerID.LATERAL_RIGHT)
		else:
			active_ids.append(WhiskerID.VENTRAL_LOCAL)

	# Age existing hits
	for k in cached_hits.keys():
		cached_hits[k]["age"] = float(cached_hits[k].get("age", 0.0)) + dt
		if float(cached_hits[k]["age"]) > 0.20:
			cached_hits.erase(k)
	
	if ray_query == null:
		ray_query = PhysicsRayQueryParameters3D.new()
	ray_query.collision_mask = COLLISION_MASK_STATIC
	ray_query.collide_with_areas = false
	ray_query.collide_with_bodies = true
	
	var origin_eye: Vector3 = origin + basis * Vector3(0.0, 1.0, 0.0)
	var speed_scale: float = clampf(air_speed / 145.0, 0.85, 2.6) * type_mult
	
	if space_state:
		for wid in active_ids:
			var dir: Vector3 = get_whisker_direction(wid, basis)
			var base_range: float = float(WHISKER_RANGES[wid])
			var max_dist: float = base_range * speed_scale
			
			# Offset origin 2.2m ahead to prevent hitting plane hitbox
			var ray_start: Vector3 = origin_eye + dir * 2.2
			var ray_end: Vector3 = origin_eye + dir * max_dist
			
			ray_query.from = ray_start
			ray_query.to = ray_end
			
			var hit: Dictionary = space_state.intersect_ray(ray_query)
			if not hit.is_empty():
				var hit_pos: Vector3 = hit.position
				var hit_norm: Vector3 = hit.normal
				var dist: float = origin_eye.distance_to(hit_pos)
				cached_hits[wid] = {
					"hit": true,
					"dist": dist,
					"max_range": max_dist,
					"pos": hit_pos,
					"normal": hit_norm,
					"dir": dir,
					"age": 0.0
				}
			else:
				cached_hits.erase(wid)

	# Dynamic burst escalation: if FWD_CENTER or FRONT_DOWN detects obstacle, refresh all rays immediately
	var fwd_close: bool = cached_hits.has(WhiskerID.FWD_CENTER) and float(cached_hits[WhiskerID.FWD_CENTER]["dist"]) < 140.0 * speed_scale
	var dn_close: bool = cached_hits.has(WhiskerID.FRONT_DOWN) and float(cached_hits[WhiskerID.FRONT_DOWN]["dist"]) < 110.0 * speed_scale
	if (fwd_close or dn_close) and not force_burst:
		return update_whiskers(origin, basis, velocity, space_state, true, dt)
	
	# Process cached hits into repulsion and urgency
	obstacle_detected = false
	var repulsion := Vector3.ZERO
	var max_urgency := 0.0
	closest_obstacle_dist = 9999.0
	closest_obstacle_normal = Vector3.UP
	wall_tangent = Vector3.ZERO
	
	for wid in cached_hits:
		obstacle_detected = true
		var hit_info: Dictionary = cached_hits[wid]
		var dist: float = float(hit_info["dist"])
		var max_range: float = float(hit_info["max_range"])
		var norm: Vector3 = hit_info["normal"]
		var ray_dir: Vector3 = hit_info["dir"]
		
		var p: float = clampf(1.0 - (dist / max_range), 0.0, 1.0)
		var u: float = pow(p, 1.35) # Early-acting avoidance curve for canyon/high-speed clearance
		var weight: float = float(WHISKER_WEIGHTS.get(wid, 1.0))
		var normalized_u: float = clampf(u * (weight / 2.2), 0.0, 1.0)
		if normalized_u > max_urgency:
			max_urgency = normalized_u
		
		if dist < closest_obstacle_dist:
			closest_obstacle_dist = dist
			closest_obstacle_normal = norm
			var fwd := -basis.z
			var raw_tan := fwd - fwd.dot(norm) * norm
			if not raw_tan.is_zero_approx():
				wall_tangent = raw_tan.normalized()
				# Never let emergency wall tangent slide downward into a canyon floor
				if norm.y > -0.25 and wall_tangent.y < 0.15:
					wall_tangent = Vector3(wall_tangent.x, 0.25, wall_tangent.z).normalized()
		
		# Reflection vector blended with surface normal
		var refl: Vector3 = ray_dir - 2.0 * ray_dir.dot(norm) * norm
		var rep_dir: Vector3 = (norm * 0.75 + refl.normalized() * 0.25).normalized()
		
		# Add strong vertical climb escape for terrain/canyon walls (anything that isn't an overhead ceiling)
		if norm.y > -0.25:
			var climb_bias: float = 0.65 if (wid == WhiskerID.FWD_CENTER or wid == WhiskerID.FRONT_DOWN or wid == WhiskerID.VENTRAL_WORLD) else 0.35
			rep_dir = (rep_dir + Vector3.UP * climb_bias).normalized()
			
		repulsion += rep_dir * (weight * u)
		
	obstacle_urgency = clampf(max_urgency, 0.0, 1.0)
	if not repulsion.is_zero_approx():
		repulsion_vector = repulsion.normalized()
		# Guarantee positive climb escape when urgency is elevated near terrain/canyon walls
		if obstacle_urgency > 0.30 and closest_obstacle_normal.y > -0.25 and repulsion_vector.y < 0.28:
			repulsion_vector = Vector3(repulsion_vector.x, 0.35, repulsion_vector.z).normalized()
	else:
		repulsion_vector = Vector3.ZERO
	
	return {
		"obstacle_detected": obstacle_detected,
		"repulsion": repulsion_vector,
		"urgency": obstacle_urgency,
		"closest_dist": closest_obstacle_dist,
		"closest_norm": closest_obstacle_normal,
		"wall_tangent": wall_tangent
	}

## Computes steering control deflection (pitch, roll, yaw) directly from obstacle repulsion
func compute_whisker_steering(plane_basis: Basis) -> Vector3:
	if repulsion_vector.is_zero_approx():
		return Vector3.ZERO
		
	var right: Vector3 = plane_basis.x
	var up: Vector3 = plane_basis.y
	var fwd: Vector3 = -plane_basis.z
	
	var dx: float = repulsion_vector.dot(right)
	var dy: float = repulsion_vector.dot(up)
	var dz: float = repulsion_vector.dot(fwd)
	
	# If obstacle is directly ahead, pitch up assertively
	var e_pitch: float = atan2(dy, dz)
	var e_yaw: float = atan2(dx, dz)
	var e_roll: float = atan2(dx, dy)
	
	var pitch_cmd: float = clampf(e_pitch * 2.4, -1.0, 1.0)
	var roll_cmd: float = clampf(e_roll * 1.5, -1.0, 1.0)
	var yaw_cmd: float = clampf(e_yaw * 2.2, -1.0, 1.0)
	
	return Vector3(pitch_cmd, roll_cmd, yaw_cmd)

## Evaluates whether approaching an obstacle will result in glancing scrape or catastrophic crash
func evaluate_collision_trajectory(velocity: Vector3, normal: Vector3, distance: float) -> Dictionary:
	var vel_len := velocity.length()
	var vel_norm := velocity / vel_len if vel_len > 0.001 else Vector3.FORWARD
	var n_norm := normal.normalized()
	
	var dot_normal: float = absf(vel_norm.dot(n_norm))
	var v_perp: float = absf(velocity.dot(n_norm))
	
	# Matches collision scrape condition in game/main.gd:
	# dot_normal > 0.5 or v_perp > 50.0 -> catastrophic crash
	var is_emergency: bool = (dot_normal > 0.5 or v_perp > 50.0)
	
	var steering_intensity: float = 0.0
	if is_emergency:
		steering_intensity = clampf(0.9 + dot_normal * 0.1, 0.9, 1.0)
	else:
		# Shallow glancing scrape approach: proportional, smooth deflection
		steering_intensity = clampf(dot_normal * 1.5, 0.05, 0.45)
		
	return {
		"is_emergency": is_emergency,
		"steering_intensity": steering_intensity,
		"dot_normal": dot_normal,
		"v_perp": v_perp
	}

## Analytical quadratic lead pursuit solver (At^2 + Bt + C = 0)
static func calculate_lead_intercept(
	shooter_pos: Vector3,
	target_pos: Vector3,
	target_vel: Vector3,
	projectile_speed: float,
	projectile_gravity: float = 0.0
) -> Dictionary:
	return CombatManager.calculate_lead_intercept(shooter_pos, target_pos, target_vel, projectile_speed, projectile_gravity)

## Instance wrapper for predictive lead math
func compute_predictive_lead(
	shooter_pos: Vector3,
	target_pos: Vector3,
	target_vel: Vector3,
	bullet_speed: float,
	gravity: float = 0.0
) -> Vector3:
	var res := calculate_lead_intercept(shooter_pos, target_pos, target_vel, bullet_speed, gravity)
	return res.predicted_pos

## Primary gun firing evaluation respecting convergence cone, distance and gun heat
func evaluate_primary_fire(
	fwd_dir: Vector3,
	target_lead_dir: Vector3,
	distance: float = 300.0,
	heat: float = 0.0,
	is_overheated: bool = false
) -> bool:
	if is_overheated or heat >= CONSTANTS.GUN_HEAT_CUTOFF:
		return false
	if distance < CONSTANTS.MIN_FIRE_RANGE or distance > 800.0:
		return false
		
	var fwd := fwd_dir.normalized()
	var to_lead := target_lead_dir.normalized()
	var dot := clampf(fwd.dot(to_lead), -1.0, 1.0)
	var angle_deg := rad_to_deg(acos(dot))
	return angle_deg <= CONSTANTS.CONVERGENCE_ANGLE_DEG

## Resolve at the actual muzzle after every aircraft has advanced this tick.
func realism_shot_direction(shooter: Dictionary, players: Dictionary, space: PhysicsDirectSpaceState3D, muzzle: Vector3, slot: int) -> Vector3:
	var target: Dictionary = players.get(target_id, {})
	if target.is_empty() or target.get("destroyed", false) or int(target.get("team", 0)) == team:
		return Vector3.ZERO
	var pose: Transform3D = target.node.global_transform
	var center := pose * CombatManager.AirframeDamage.aim_center(int(target.type))
	var weapon := CombatManager.primary_config(archetype, slot)
	var lead := CombatManager.primary_intercept(muzzle, center, target.velocity, weapon)
	if lead.is_empty() or float(lead.time_to_hit) > 0.40 or muzzle.distance_to(pose.origin) < CONSTANTS.MIN_FIRE_RANGE:
		return Vector3.ZERO
	# ponytail: extrapolate only the current turn over a short burst; a jink after launch still beats the shot.
	var velocity: Vector3 = target.velocity
	var acceleration: Vector3 = target.get("shot_acceleration", Vector3.ZERO)
	for _step in 2:
		lead = CombatManager.primary_intercept(muzzle, center, velocity + acceleration * (0.4 * float(lead.time_to_hit)), weapon)
		if lead.is_empty() or float(lead.time_to_hit) > 0.40:
			return Vector3.ZERO
	var basis: Basis = shooter.node.global_basis
	# Fine correction only inside the existing convergence cone. No tracking after launch.
	var wander: float = float(_personality_cfg().aim_wander_deg) * 0.055
	var aim: Vector3 = lead.predicted_pos + wander * (basis.x * sin(_aim_phase * 2.1 + bot_id) + basis.y * cos(_aim_phase * 1.6 + bot_id * 0.7))
	var dir := (aim - muzzle).normalized()
	if not evaluate_primary_fire(-basis.z, dir, muzzle.distance_to(pose.origin)):
		return Vector3.ZERO
	if space:
		var query := PhysicsRayQueryParameters3D.create(muzzle, aim)
		query.collision_mask = COLLISION_MASK_STATIC
		if not space.intersect_ray(query).is_empty():
			return Vector3.ZERO
	return dir

## Secondary weapon release logic for heat seekers, rockets, and bombs
func evaluate_secondary_launch(
	lock_state: int,
	lock_progress: float,
	cooldown: float,
	distance: float
) -> bool:
	if cooldown > 0.0:
		return false
	if archetype == 0 or archetype == 3 or archetype == 4 or archetype == 5:
		# Heat-seeker & radar missiles: Requires confirmed LOCKED state (lock_state = 2)
		return lock_state == 2 and lock_progress >= 0.90
	elif archetype == 1:
		# Dumb-fire rockets (Brawler): fire when within 450m
		return distance <= 450.0 and distance >= 80.0
	elif archetype == 2:
		# Heavy bomb (Stealth Bomber): release when close
		return distance <= 200.0
	return lock_state == 2

## Incoming missile threat reaction: flares + canyon dive
func process_threat_warnings(bot_state: Dictionary, incoming_threats: Array, dt: float) -> void:
	if not incoming_threats.is_empty():
		current_state = State.DEFENSIVE_TRENCH_BREAK
		request_deploy_flares = true
		target_altitude = 65.0
		commanded_throttle = 1.0
		commanded_boosting = true

## Evaluates combat state transitions (LOITER, PURSUIT, ENGAGEMENT, DEFENSIVE_TRENCH_BREAK)
func evaluate_state_machine(
	bot_state: Dictionary,
	all_players: Dictionary,
	space_state: PhysicsDirectSpaceState3D,
	delta: float,
	game_mode: int = GameMode.URBAN_FFA
) -> void:
	state_time += delta
	var node: Node3D = bot_state.get("node")
	var bot_pos: Vector3 = node.global_position if (node and is_instance_valid(node)) else bot_state.get("p", Vector3.ZERO)
	var bot_basis: Basis = node.global_basis if (node and is_instance_valid(node)) else Basis.IDENTITY
	var bot_hp: float = float(bot_state.get("hp", 100.0))
	var bot_max_hp: float = float(bot_state.get("max_hp", 100.0))
	var hp_ratio := bot_hp / maxf(1.0, bot_max_hp)
	var low_hp_under_attack := (hp_ratio <= CONSTANTS.DEFENSIVE_HP_RATIO and under_attack_timer > 0.0)

	match current_state:
		State.LOITER:
			target_altitude = maxf(skyline_altitude, 380.0)
			commanded_throttle = 0.70
			commanded_boosting = false
			commanded_brake = false
			
			if incoming_missile_id > 0 or low_hp_under_attack:
				_enter_state(State.DEFENSIVE_TRENCH_BREAK)
				return
				
			var t_id := select_target(bot_pos, -bot_basis.z, all_players, null, space_state, game_mode)
			if t_id > 0:
				target_id = t_id
				_enter_state(State.PURSUIT)
				return
				
		State.PURSUIT:
			if incoming_missile_id > 0 or low_hp_under_attack:
				_enter_state(State.DEFENSIVE_TRENCH_BREAK)
				return
				
			if not all_players.has(target_id) or all_players[target_id].get("destroyed", false):
				target_id = 0
				_enter_state(State.LOITER)
				return
				
			var target_plane: Dictionary = all_players[target_id]
			var t_pos: Vector3 = target_plane.node.global_position if (target_plane.has("node") and is_instance_valid(target_plane.node)) else target_plane.get("p", Vector3.ZERO)
			var dist := bot_pos.distance_to(t_pos)
			
			var has_los := true
			if space_state:
				var q := PhysicsRayQueryParameters3D.create(bot_pos, t_pos)
				q.collision_mask = COLLISION_MASK_STATIC
				has_los = space_state.intersect_ray(q).is_empty()
				
			if not has_los:
				target_lost_timer += delta
				if target_lost_timer > 3.0:
					target_id = 0
					_enter_state(State.LOITER)
					return
			else:
				target_lost_timer = 0.0
				target_last_pos = t_pos
				target_last_vel = target_plane.get("velocity", Vector3.ZERO)
				
			var fwd := -bot_basis.z.normalized()
			var to_t := (t_pos - bot_pos).normalized()
			var angle_deg := rad_to_deg(acos(clampf(fwd.dot(to_t), -1.0, 1.0)))
			
			commanded_throttle = 1.0
			commanded_boosting = (dist > 400.0)
			
			if dist <= CONSTANTS.ENGAGEMENT_RANGE and angle_deg <= 25.0 and has_los:
				_enter_state(State.ENGAGEMENT)
				return
				
		State.ENGAGEMENT:
			if incoming_missile_id > 0 or low_hp_under_attack:
				_enter_state(State.DEFENSIVE_TRENCH_BREAK)
				return
				
			if not all_players.has(target_id) or all_players[target_id].get("destroyed", false):
				target_id = 0
				_enter_state(State.LOITER)
				return
				
			var target_plane_eng: Dictionary = all_players[target_id]
			var t_pos_eng: Vector3 = target_plane_eng.node.global_position if (target_plane_eng.has("node") and is_instance_valid(target_plane_eng.node)) else target_plane_eng.get("p", Vector3.ZERO)
			var dist_eng := bot_pos.distance_to(t_pos_eng)
			
			if dist_eng > CONSTANTS.ENGAGEMENT_RANGE * 1.15:
				_enter_state(State.PURSUIT)
				return
				
			if space_state:
				var q_eng := PhysicsRayQueryParameters3D.create(bot_pos, t_pos_eng)
				q_eng.collision_mask = COLLISION_MASK_STATIC
				if not space_state.intersect_ray(q_eng).is_empty():
					_enter_state(State.PURSUIT)
					return
					
		State.DEFENSIVE_TRENCH_BREAK:
			target_altitude = 65.0
			commanded_throttle = 1.0
			commanded_boosting = true
			
			if incoming_missile_id == 0 and state_time >= CONSTANTS.TRENCH_OCCLUSION_REQUIRED + 0.3:
				if hp_ratio >= CONSTANTS.RECOVERY_HP_RATIO:
					var counter_target := select_target(bot_pos, -bot_basis.z, all_players, null, space_state, game_mode)
					if counter_target > 0:
						target_id = counter_target
						_enter_state(State.PURSUIT)
						return
				_enter_state(State.LOITER)
				return

func _personality_cfg() -> Dictionary:
	return PERSONALITY_CONFIGS.get(personality, PERSONALITY_CONFIGS[Personality.AGGRESSIVE])

func _enter_state(new_state: int) -> void:
	current_state = new_state
	state_time = 0.0
	if new_state != State.ENGAGEMENT:
		engagement_timer = 0.0
	if new_state == State.LOITER:
		_has_perceived_target = false
		_prev_target_heading = Vector3.ZERO

func _trigger_break_off(bot_basis: Basis, duration: float, bot_alt: float = 400.0) -> void:
	break_off_timer = maxf(break_off_timer, duration)
	var side_sign: float = 1.0 if ((bot_id + int(state_time * 3.0)) % 2 == 0) else -1.0
	var up_bias: float = -0.22 if bot_alt > 720.0 else 0.22
	break_off_dir = (-bot_basis.z * 0.55 + bot_basis.x * (0.72 * side_sign) + Vector3.UP * up_bias).normalized()
	engagement_timer = 0.0

## Target acquisition with FFA vs TDM team filtering and stealth bomber passive lock immunity
func select_target(
	bot_pos: Vector3,
	bot_fwd: Vector3,
	all_players: Dictionary,
	combat_manager: CombatManager,
	space_state: PhysicsDirectSpaceState3D,
	game_mode: int
) -> int:
	var best_id := 0
	var highest_score := -1.0
	var fwd_norm := bot_fwd.normalized()
	
	for pid in all_players:
		if pid == bot_id:
			continue
		var target: Dictionary = all_players[pid]
		if target.get("destroyed", false):
			continue
		
		# Team check for TDM / Attack-Defend
		if (game_mode == GameMode.URBAN_TDM or game_mode == GameMode.REALISM_TDM or game_mode == GameMode.ATTACK_DEFEND) and int(target.get("team", 0)) == team:
			continue
			
		var target_pos: Vector3 = target.node.global_position if (target.has("node") and is_instance_valid(target.node)) else target.get("p", Vector3.ZERO)
		var to_target := target_pos - bot_pos
		var dist := to_target.length()
		
		var is_stealth: bool = int(target.get("type", 0)) == 2
		var max_range: float = CONSTANTS.STEALTH_ACQUISITION_RANGE if is_stealth else CONSTANTS.MAX_DETECTION_RANGE
		if dist > max_range or dist < 1.0:
			continue
			
		var dir_norm := to_target / dist
		var forward_dot := clampf(fwd_norm.dot(dir_norm), -1.0, 1.0)
		
		var target_hp: float = float(target.get("hp", 100.0))
		var target_max_hp: float = float(target.get("max_hp", 100.0))
		var hp_fraction: float = clampf(target_hp / maxf(1.0, target_max_hp), 0.0, 1.0)
		
		var score := (1.0 - (dist / max_range)) * 0.4 + ((forward_dot + 1.0) * 0.5) * 0.4 + (1.0 - hp_fraction) * 0.2
		if pid == target_id:
			score += 0.25
			
		if score > highest_score:
			if space_state:
				var q := PhysicsRayQueryParameters3D.create(bot_pos, target_pos)
				q.collision_mask = COLLISION_MASK_STATIC
				var hit := space_state.intersect_ray(q)
				if not hit.is_empty():
					if pid != target_id or target_lost_timer > 1.0:
						continue
					score *= 0.3
			highest_score = score
			best_id = pid
			
	return best_id

## High-authority yaw rudder PD steering (Kp=2.2, Kd=0.30) blended with MouseAim virtual instructor
func solve_steering(plane_basis: Basis, desired_dir: Vector3, dt: float, urgency: float) -> Vector3:
	var right: Vector3 = plane_basis.x
	var up: Vector3 = plane_basis.y
	var fwd: Vector3 = -plane_basis.z
	
	var dir := desired_dir.normalized()
	var dx: float = dir.dot(right)
	var dy: float = dir.dot(up)
	var dz: float = dir.dot(fwd)
	var total_err: float = acos(clampf(dz, -1.0, 1.0))
	
	# Pitch PD
	var e_pitch: float = atan2(dy, dz)
	var d_pitch: float = (e_pitch - prev_pitch_err) / dt if dt > 0.0 else 0.0
	prev_pitch_err = e_pitch
	var pitch_cmd: float = clampf(2.4 * e_pitch + 0.35 * d_pitch, -1.0, 1.0)
	
	# Bank-to-turn vs level roll (atan2 properly rights inverted aircraft)
	var e_roll_btt: float = atan2(dx, dy)
	var e_roll_level: float = atan2(right.y, up.y)
	var w_angle: float = smoothstep(0.05, 0.25, total_err)
	var w_lat: float = smoothstep(0.04, 0.18, absf(dx))
	var w_btt: float = w_angle * w_lat
	
	# In narrow corridors / high obstacle urgency: keep wings level, rely on high-authority yaw rudder
	if urgency > 0.35:
		w_btt *= 0.35
		
	var e_roll: float = w_btt * e_roll_btt + (1.0 - w_btt) * e_roll_level
	var d_roll: float = (e_roll - prev_roll_err) / dt if dt > 0.0 else 0.0
	prev_roll_err = e_roll
	var roll_cmd: float = clampf(2.8 * e_roll + 0.35 * d_roll, -1.0, 1.0)
	
	# High-authority yaw rudder controller: Kp = 2.2, Kd = 0.30
	var e_yaw: float = atan2(dx, dz)
	var d_yaw: float = (e_yaw - prev_yaw_err) / dt if dt > 0.0 else 0.0
	prev_yaw_err = e_yaw
	
	var yaw_direct: float = clampf(2.2 * e_yaw + 0.30 * d_yaw, -1.0, 1.0)
	var yaw_coord: float = clampf(dx * 1.0, -0.5, 0.5)
	var yaw_cmd: float = lerpf(yaw_coord, yaw_direct, clampf(urgency * 1.6, 0.0, 1.0))
	
	return Vector3(pitch_cmd, roll_cmd, yaw_cmd)

## Registers a building scrape event to apply deflection bias
func notify_scrape(normal: Vector3) -> void:
	last_scrape_timer = 0.40
	scrape_deflection_normal = normal

func _fly_realism_approach(p: Dictionary, main_node: Node3D, runway: Dictionary, space_state: PhysicsDirectSpaceState3D = null) -> void:
	var runway_basis := Basis(Vector3.UP, float(runway.heading))
	var touchdown: Vector3 = runway.center + runway_basis.z * float(runway.length) * 0.25
	var basis: Basis = p.node.global_basis
	var offset: Vector3 = runway_basis.inverse() * (p.node.global_position - touchdown)
	var velocity: Vector3 = p.velocity
	var track := runway_basis.inverse() * velocity
	var speed := velocity.length()
	var forward := -basis.z
	var alignment := forward.dot(-runway_basis.z)
	var half_width := float(runway.width) * 0.5
	var gear: bool = p.get("gear_deployed", false)

	# Establish a centerline track before descending. An unstable final climbs
	# past the deck before turning back, instead of chasing the touchdown point.
	if rtb_final and (offset.z < -float(runway.length) * 0.35 or (offset.y < 22.0 and (absf(offset.x + track.x * 2.0) > half_width * 0.65 or alignment < 0.85))):
		rtb_final = false
		rtb_go_around = true
	if rtb_go_around and offset.z < -float(runway.length) * 0.9 and offset.y > 55.0:
		rtb_go_around = false
	var near_deck := offset.y < 22.0
	var capture_width := half_width * (0.65 if near_deck else 3.5)
	if not rtb_go_around and not rtb_reposition and offset.z > 0.0 and offset.z < 1100.0 and absf(offset.x) < capture_width and absf(track.x) < (12.0 if near_deck else 35.0) and alignment > 0.93:
		rtb_final = true
	if not rtb_go_around and not rtb_final and not rtb_reposition and offset.z < 300.0:
		rtb_reposition = true
		rtb_turn_side = 1.0 if offset.x >= 0.0 else -1.0
	if rtb_reposition and offset.z > 1450.0:
		rtb_reposition = false

	var target_speed := 105.0
	var lateral := offset.x + track.x * 2.8
	var path := Vector3(clampf(-lateral / 125.0, -4.0, 4.0), 0.0, 1.0 if rtb_reposition else -1.0).normalized()
	var target_height := 120.0
	if rtb_go_around:
		path = Vector3.FORWARD
	elif rtb_final:
		# Follow the projected ground track, compensating for damaged-airframe pull
		# without removing the underlying handling penalties.
		path = Vector3(clampf(-(offset.x + track.x * 0.8) / 60.0, -0.55, 0.55), 0, -1).normalized()
		target_height = maxf(-3.5, (offset.z - 110.0) * 0.073)
		target_speed = 65.0
	var desired := runway_basis * path
	# Terrain-clearance probe during RTB pattern & high final so ridges/cliffs never block the approach
	if space_state != null and (not rtb_final or offset.y > 45.0):
		var origin: Vector3 = p.node.global_position
		var probe_dirs: Array[Vector3] = [
			(forward + Vector3(0.0, -0.04, 0.0)).normalized(),
			(desired + Vector3(0.0, -0.04, 0.0)).normalized(),
		]
		var max_clear_h: float = target_height
		for pdir in probe_dirs:
			var q := PhysicsRayQueryParameters3D.create(origin, origin + pdir * 340.0)
			q.collision_mask = COLLISION_MASK_STATIC
			var hit := space_state.intersect_ray(q)
			if not hit.is_empty():
				# Ignore flat ground / runway deck hits near touchdown elevation so valid glideslope approaches are never aborted
				if hit.position.y <= touchdown.y + 8.0:
					continue
				var req_h: float = (hit.position.y - touchdown.y) + 90.0
				if req_h > max_clear_h:
					max_clear_h = req_h
					if rtb_final:
						rtb_final = false
						rtb_go_around = true
						path = Vector3.FORWARD
						desired = runway_basis * path
		target_height = max_clear_h
	if gear != (rtb_final and (gear or speed < 120.0)):
		main_node._server_toggle_gear(bot_id)

	var yaw := atan2(desired.dot(basis.x), desired.dot(forward))
	# Keep a turn direction near 180°, where the shortest-angle sign is unstable.
	if absf(yaw) > 2.5:
		yaw = rtb_turn_side * absf(yaw)
	var track_error := path.x - track.x / maxf(speed, 1.0)
	var desired_sink := clampf((target_height - offset.y) * 0.48, -11.0, 16.0)
	var nose_y := desired_sink / maxf(speed, 35.0) + (desired_sink - velocity.y) * 0.022
	var pitch := clampf((nose_y - forward.y) * 2.8, -0.62, 0.65)
	p.controls = Vector3(pitch, clampf(basis.x.y * 4.0, -0.9, 0.9), clampf(yaw * 3.2 + (track_error * 1.6 if rtb_final else 0.0), -1.0, 1.0))
	p.throttle_target = clampf((0.38 if rtb_final else 0.53) + (target_speed - speed) * 0.027, 0.06, 1.0)
	p.brake = speed > target_speed + 12.0
	p.boosting = rtb_go_around and speed < 85.0
	p.is_raw_stick = is_raw_stick
	p.fire_primary = false
	p.input_age = 0.0

## Main server physics tick update
func update(
	delta: float,
	space_state: PhysicsDirectSpaceState3D,
	all_players: Dictionary,
	combat_manager: CombatManager
) -> void:
	if not all_players.has(bot_id):
		return
	var p: Dictionary = all_players[bot_id]
	if p.get("destroyed", false):
		return
		
	var node: Node3D = p.node
	if not is_instance_valid(node):
		return
		
	var bot_pos: Vector3 = node.global_position
	var bot_basis: Basis = node.global_basis
	var bot_vel: Vector3 = p.velocity

	# 0. Runway Formation Takeoff, Climb-Out, RTB Landing & Auto-Gear Retract
	var bot_on_ground: bool = bool(p.get("on_ground", false))
	var bot_gear_deployed: bool = bool(p.get("gear_deployed", false))
	var main_node: Node3D = main_ref.get_ref() as Node3D if main_ref else null
	var cs_self: Dictionary = combat_manager.get_state(bot_id) if combat_manager else {}

	# Solo WSO AI-pilot directives (F1=orbit, F2=attack_ground, F3=engage_air, F4=rtb)
	var wso_dir: String = str(p.get("wso_directive", ""))
	if wso_dir == "rtb" and main_node and main_node.has_method("_is_tdm_mode") and main_node._is_tdm_mode():
		rtb_active = true

	# Return to base for low stores or serious component damage (only RTB for missiles/ammo in Realism TDM; Arcade refills automatically).
	if main_node and main_node.has_method("_is_tdm_mode") and main_node._is_tdm_mode() and combat_manager and not cs_self.is_empty():
		var is_rlm_rtb: bool = combat_manager.realism_mode
		var low_missiles: bool = is_rlm_rtb and int(cs_self.get("missile_charges", 2)) <= 0
		var low_flares: bool = is_rlm_rtb and int(cs_self.get("flare_charges", 4)) <= 1
		var low_ammo: bool = is_rlm_rtb and (int(cs_self.get("mag_ammo", 100)) + int(cs_self.get("reserve_ammo", 400))) <= 15
		var damaged: bool = is_rlm_rtb and combat_manager.has_serious_component_damage(bot_id)
		if not rtb_active and not bot_on_ground and takeoff_climb_timer <= 0.0 and (low_missiles or low_flares or low_ammo or damaged):
			rtb_active = true
		elif rtb_active and wso_dir != "rtb" and (not is_rlm_rtb or not combat_manager.needs_rearm_or_repair(bot_id)):
			rtb_active = false
			rtb_final = false
			rtb_go_around = false
			rtb_reposition = false

	if bot_on_ground:
		if rtb_active:
			# Brake cleanly to a full stop on the runway to complete airfield rearm & repair
			p.controls = Vector3.ZERO
			p.throttle_target = 0.0
			p.boosting = false
			p.brake = true
			p.is_raw_stick = is_raw_stick
			p.fire_primary = false
			p.input_age = 0.0
			return
		var spd: float = bot_vel.length()
		var rotate_pitch: float = 0.72 if spd >= 42.0 else 0.0
		p.controls = Vector3(rotate_pitch, 0.0, 0.0)
		p.throttle_target = 1.0
		p.boosting = true
		p.brake = false
		p.is_raw_stick = is_raw_stick
		p.fire_primary = false
		p.input_age = 0.0
		takeoff_climb_timer = 2.4
		return
	elif not rtb_active and bot_gear_deployed and bot_vel.length() > 35.0:
		if main_node and main_node.has_method("_server_toggle_gear"):
			main_node._server_toggle_gear(bot_id)
	if takeoff_climb_timer > 0.0:
		takeoff_climb_timer = maxf(0.0, takeoff_climb_timer - delta)
		# Keep wings level and hold a gentle +13 deg climb-out (fwd_y = (-basis.z).y) before banking into dogfight
		var bank_err: float = clampf(bot_basis.x.y, -1.0, 1.0)
		var fwd_y: float = (-bot_basis.z).y
		var climb_pitch: float = clampf((0.22 - fwd_y) * 1.8, -0.25, 0.35)
		p.controls = Vector3(climb_pitch, 0.0, clampf(bank_err * 2.5, -0.6, 0.6))
		p.throttle_target = 1.0
		p.boosting = true
		p.brake = false
		p.is_raw_stick = is_raw_stick
		p.fire_primary = false
		p.input_age = 0.0
		if bot_vel.length() > 82.0 and takeoff_climb_timer < 1.2:
			takeoff_climb_timer = 0.0
		return

	# Active RTB Landing Approach (line up on friendly runway, slow below 300 mph, deploy gear, gentle touchdown)
	if rtb_active and main_node and main_node.has_method("get_team_runways"):
		var rws: Array = main_node.get_team_runways()
		var my_rw: Dictionary = {}
		for rw in rws:
			if int(rw.get("team", 1)) == team:
				my_rw = rw
				break
		if not my_rw.is_empty():
			if combat_manager.realism_mode:
				_fly_realism_approach(p, main_node, my_rw, space_state)
				return
			var rw_center: Vector3 = my_rw.get("center", Vector3.ZERO)
			var rw_heading: float = float(my_rw.get("heading", 0.0))
			var rw_len: float = float(my_rw.get("length", 620.0))
			var rw_basis := Basis(Vector3.UP, rw_heading)
			var rw_fwd := -rw_basis.z
			var td_pos: Vector3 = rw_center - rw_fwd * (rw_len * 0.25)
			var app_pos: Vector3 = td_pos - rw_fwd * 580.0 + Vector3.UP * 80.0
			var local_off: Vector3 = rw_basis.inverse() * (bot_pos - td_pos)
			# local_off.z > 0 means behind the touchdown zone (on final approach side)
			var on_final: bool = local_off.z > -40.0 and local_off.z < 900.0 and absf(local_off.x) < 110.0 and (-bot_basis.z).dot(rw_fwd) > 0.5
			var aim_pt: Vector3 = td_pos + Vector3.UP * (2.2 if local_off.z < 260.0 else 18.0) if on_final else app_pos
			# Terrain-clearance probe for Arcade RTB approach (when not on low final)
			if space_state != null and (not on_final or (bot_pos.y - td_pos.y) > 45.0):
				var aq := PhysicsRayQueryParameters3D.create(bot_pos, bot_pos + (aim_pt - bot_pos).normalized() * 340.0)
				aq.collision_mask = COLLISION_MASK_STATIC
				var ahit := space_state.intersect_ray(aq)
				if not ahit.is_empty() and ahit.position.y > td_pos.y + 8.0:
					aim_pt.y = maxf(aim_pt.y, ahit.position.y + 90.0)
			var to_aim: Vector3 = (aim_pt - bot_pos)
			var dist_aim: float = maxf(1.0, to_aim.length())
			var aim_dir: Vector3 = to_aim / dist_aim
			var local_dir: Vector3 = bot_basis.inverse() * aim_dir
			var pitch_cmd: float = clampf(local_dir.y * 2.2, -0.45, 0.55)
			var yaw_cmd: float = clampf(local_dir.x * 2.2, -0.75, 0.75)
			var roll_cmd: float = clampf(bot_basis.x.y * 2.4 + (0.0 if on_final else local_dir.x * 1.4), -0.7, 0.7)
			var spd_now: float = bot_vel.length()
			# Flare gently near the runway surface to keep sink rate soft
			var agl_rw: float = bot_pos.y - rw_center.y
			if on_final and agl_rw < 14.0 and bot_vel.y < -4.5:
				pitch_cmd = maxf(pitch_cmd, 0.28)
			# Deploy landing gear once on final and safely below max gear speed
			if on_final and not bot_gear_deployed and spd_now < 120.0:
				if main_node.has_method("_server_toggle_gear"):
					main_node._server_toggle_gear(bot_id)
			p.controls = Vector3(pitch_cmd, roll_cmd, yaw_cmd)
			p.throttle_target = 0.14 if on_final else 0.55
			p.brake = on_final and spd_now > 62.0
			p.boosting = false
			p.is_raw_stick = is_raw_stick
			p.fire_primary = false
			p.input_age = 0.0
			return
	
	# Scrape deflection recovery timer
	if last_scrape_timer > 0.0:
		last_scrape_timer = maxf(0.0, last_scrape_timer - delta)
		
	# 1. Incoming missile threat check
	incoming_missile_id = 0
	if combat_manager:
		for proj in combat_manager.active_projectiles:
			var ptype: int = int(proj.get("type", -1))
			if ptype == int(CombatManager.ProjectileType.HEAT_SEEKER_MISSILE) or ptype == int(CombatManager.ProjectileType.RADAR_MISSILE):
				if int(proj.get("target_id", 0)) == bot_id and not bool(proj.get("decoyed", false)) and not bool(proj.get("tracking_lost", false)):
					incoming_missile_id = int(proj.get("id", 0))
					break
					
	if incoming_missile_id > 0:
		process_threat_warnings(p, [{"id": incoming_missile_id}], delta)
		
	# 2. Update whiskers against static geometry
	update_whiskers(bot_pos, bot_basis, bot_vel, space_state, false, delta)
	
	# Apply scrape bias to repulsion if recently scraped
	if last_scrape_timer > 0.0:
		repulsion_vector = (repulsion_vector + scrape_deflection_normal * 2.0).normalized()
		obstacle_urgency = maxf(obstacle_urgency, 0.65)
		
	# Determine game mode from main scene if available
	var mode: int = GameMode.URBAN_FFA
	if main_ref and main_ref.get_ref():
		mode = int(main_ref.get_ref().get("active_game_mode"))
		
	var realism := mode == GameMode.REALISM_TDM
	var primary := CombatManager.primary_config(archetype, CombatManager.get_primary_slot(archetype))
	# 3. Update combat state machine
	evaluate_state_machine(p, all_players, space_state, delta, mode)
	
	# 4. Compute desired goal direction
	var goal_dir := -bot_basis.z
	request_fire_primary = false
	request_fire_secondary = false
	commanded_brake = false
	
	# Attack / Defend mode: Attacker bots strike ground objectives; Defender bots guard them
	var ad_override := false
	if wso_dir == "orbit" and not bot_on_ground and not rtb_active:
		# Smooth high-altitude orbit (~440m) with full flare evasion & whisker terrain avoidance intact
		var orb_ang: float = float(Time.get_ticks_msec()) * 0.00028
		var orb_pt := Vector3(cos(orb_ang) * 780.0, maxf(bot_pos.y, 440.0), sin(orb_ang) * 780.0)
		goal_dir = (orb_pt - bot_pos).normalized()
		ad_override = true
	if not ad_override and mode == GameMode.ATTACK_DEFEND and main_ref and main_ref.get_ref():
		var main_ad = main_ref.get_ref()
		var ad_targets: Dictionary = main_ad.get("attack_defend_targets") if main_ad else {}
		if not ad_targets.is_empty():
			var best_obj: Dictionary = {}
			var best_obj_d: float = INF
			var centroid := Vector3.ZERO
			var alive_cnt := 0
			for tid in ad_targets:
				var ot: Dictionary = ad_targets[tid]
				if bool(ot.get("destroyed", false)):
					continue
				var opos: Vector3 = ot.pos
				centroid += opos
				alive_cnt += 1
				var d_o: float = bot_pos.distance_to(opos)
				if d_o < best_obj_d:
					best_obj_d = d_o
					best_obj = ot
			if alive_cnt > 0:
				centroid /= float(alive_cnt)
				if team == 2:
					patrol_center = centroid
				elif team == 1 and not best_obj.is_empty() and wso_dir != "engage_air":
					var near_enemy_dist := INF
					if wso_dir != "attack_ground" and target_id > 0 and all_players.has(target_id):
						var etp: Dictionary = all_players[target_id]
						if not etp.get("destroyed", false):
							var epos: Vector3 = etp.node.global_position if (etp.has("node") and is_instance_valid(etp.node)) else etp.get("p", Vector3.ZERO)
							near_enemy_dist = bot_pos.distance_to(epos)
					var prioritize_obj: bool = (archetype == 2 or archetype == 1) or near_enemy_dist > 700.0
					if prioritize_obj:
						ad_override = true
						var opos: Vector3 = best_obj.pos
						var horiz_vec := Vector3(opos.x - bot_pos.x, 0.0, opos.z - bot_pos.z)
						var horiz_dist: float = horiz_vec.length()
						var c_st_ad: Dictionary = combat_manager.get_state(bot_id)
						var sec_cd_ad: float = float(c_st_ad.get("secondary_cooldown", 0.0))
						var heat_ad: float = float(c_st_ad.get("gun_heat", 0.0))
						var ovr_ad: bool = bool(c_st_ad.get("is_overheated", false))
						if archetype == 2:
							var bomb_alt: float = maxf(opos.y + 230.0, 260.0)
							var run_pt := Vector3(opos.x, bomb_alt, opos.z)
							if horiz_dist < 140.0:
								var fwd_h := Vector3(-bot_basis.z.x, 0.0, -bot_basis.z.z)
								fwd_h = fwd_h.normalized() if fwd_h.length_squared() > 0.01 else Vector3.FORWARD
								run_pt = bot_pos + fwd_h * 450.0 + Vector3(0.0, bomb_alt - bot_pos.y, 0.0)
							goal_dir = (run_pt - bot_pos).normalized()
							commanded_throttle = 0.82
							commanded_boosting = (horiz_dist > 1200.0)
							if sec_cd_ad <= 0.0 and horiz_dist < 900.0 and bot_pos.y > opos.y + 80.0:
								var ccip: Dictionary = CombatManager.predict_bomb_impact(bot_pos, bot_vel, space_state, opos.y, 2)
								if bool(ccip.get("hit", false)) and Vector3(ccip.pos).distance_to(opos) <= 52.0:
									request_fire_secondary = true
						else:
							var aim_pt := opos + Vector3(0.0, 12.0, 0.0)
							var dist_3d: float = bot_pos.distance_to(aim_pt)
							if dist_3d < 280.0 or bot_pos.y < opos.y + 85.0:
								var ext_h := Vector3(-bot_basis.z.x, 0.0, -bot_basis.z.z)
								ext_h = ext_h.normalized() if ext_h.length_squared() > 0.01 else Vector3.FORWARD
								goal_dir = (ext_h * 0.8 + Vector3.UP * 0.6).normalized()
								commanded_throttle = 1.0
								commanded_boosting = true
							else:
								var approach_pt: Vector3 = aim_pt if dist_3d < 950.0 else Vector3(opos.x, maxf(opos.y + 220.0, 240.0), opos.z)
								goal_dir = (approach_pt - bot_pos).normalized()
								commanded_throttle = 0.85
								commanded_boosting = (dist_3d > 1100.0)
								var align_dot: float = (-bot_basis.z).dot((aim_pt - bot_pos).normalized())
								if dist_3d < 780.0 and align_dot > 0.96:
									if archetype == 1 and sec_cd_ad <= 0.0:
										request_fire_secondary = true
									if not ovr_ad and heat_ad < 85.0:
										request_fire_primary = true

	if mode == GameMode.GATE_RACE:
		# In Gate Race: navigate sequentially through track gates
		var main_obj = main_ref.get_ref() if main_ref else null
		if main_obj and main_obj.get("gates"):
			var gates_arr: Array = main_obj.gates
			var gate_idx: int = int(p.get("gate", 0))
			if gate_idx < gates_arr.size():
				goal_dir = (gates_arr[gate_idx] - bot_pos).normalized()
		commanded_throttle = 0.90
		commanded_boosting = (obstacle_urgency < 0.20)
	elif not ad_override:
		match current_state:
			State.LOITER:
				var formed := false
				if mode == GameMode.URBAN_TDM or mode == GameMode.REALISM_TDM or mode == GameMode.ATTACK_DEFEND:
					var my_team: int = int(all_players.get(bot_id, {}).get("team", 0))
					var leader_id := 0
					for pid in all_players:
						if pid == bot_id:
							continue
						var pl: Dictionary = all_players[pid]
						if not pl.get("destroyed", false) and not bool(pl.get("is_bot", false)) and int(pl.get("team", 0)) == my_team and my_team > 0:
							leader_id = pid
							break
					if leader_id > 0:
						var ldr: Dictionary = all_players[leader_id]
						var ldr_node: Node3D = ldr.get("node")
						if is_instance_valid(ldr_node) and not bool(ldr.get("on_ground", false)):
							var slot_num: int = (bot_id % 4) + 1
							var side_s: float = 1.0 if (slot_num % 2 == 1) else -1.0
							var tier: float = float((slot_num + 1) / 2)
							var ldr_fwd := -ldr_node.global_basis.z
							var ldr_right := ldr_node.global_basis.x
							var form_pt: Vector3 = ldr_node.global_position + ldr_right * (side_s * 24.0 * tier) - ldr_fwd * (22.0 * tier) + Vector3.UP * (5.0 * tier)
							var to_form: Vector3 = form_pt - bot_pos
							var form_dist: float = to_form.length()
							goal_dir = (to_form.normalized() * clampf(form_dist / 90.0, 0.2, 1.0) + ldr_fwd * 0.75).normalized()
							commanded_throttle = clampf(float(ldr.get("throttle", 0.7)) + clampf((form_dist - 35.0) / 160.0, -0.15, 0.3), 0.45, 1.0)
							commanded_boosting = (form_dist > 260.0)
							formed = true
				if not formed:
					patrol_angle += 0.15 * delta
					var patrol_y: float = clampf(skyline_altitude, 320.0, 680.0)
					var patrol_target := Vector3(
						patrol_center.x + cos(patrol_angle) * patrol_radius,
						patrol_y,
						patrol_center.z + sin(patrol_angle) * patrol_radius
					)
					goal_dir = (patrol_target - bot_pos).normalized()
					commanded_throttle = 0.65
					commanded_boosting = false
				
			State.PURSUIT:
				if all_players.has(target_id):
					var pcfg: Dictionary = _personality_cfg()
					var tp: Dictionary = all_players[target_id]
					var t_pos: Vector3 = tp.node.global_position if (tp.has("node") and is_instance_valid(tp.node)) else tp.get("p", Vector3.ZERO)
					var t_vel: Vector3 = tp.get("velocity", Vector3.ZERO)
					var react_blend: float = clampf(delta * float(pcfg.reaction_rate), 0.0, 1.0)
					if not _has_perceived_target:
						perceived_target_pos = t_pos
						perceived_target_vel = t_vel
						_has_perceived_target = true
					else:
						perceived_target_pos = perceived_target_pos.lerp(t_pos, react_blend)
						perceived_target_vel = perceived_target_vel.lerp(t_vel, react_blend)
					if break_off_timer > 0.0:
						break_off_timer = maxf(0.0, break_off_timer - delta)
						goal_dir = break_off_dir
						commanded_throttle = 1.0
						commanded_boosting = true
					else:
						var muzzle_spd: float = float(primary.speed) if realism else float(CombatManager.ARCHETYPE_CONFIGS[archetype].primary.speed)
						goal_dir = calculate_lead_intercept(bot_pos, perceived_target_pos, perceived_target_vel, muzzle_spd).aim_dir
						commanded_throttle = 1.0
						commanded_boosting = (bot_pos.distance_to(t_pos) > 380.0)
					
			State.ENGAGEMENT:
				if all_players.has(target_id):
					var pcfg_e: Dictionary = _personality_cfg()
					var tp_eng: Dictionary = all_players[target_id]
					var t_pos_eng: Vector3 = tp_eng.node.global_position if (tp_eng.has("node") and is_instance_valid(tp_eng.node)) else tp_eng.get("p", Vector3.ZERO)
					var t_vel_eng: Vector3 = tp_eng.get("velocity", Vector3.ZERO)
					var dist_eng := bot_pos.distance_to(t_pos_eng)

					# Update lagged target perception so sharp player break turns cause realistic overshoot
					var react_e: float = clampf(delta * float(pcfg_e.reaction_rate), 0.0, 1.0)
					if not _has_perceived_target:
						perceived_target_pos = t_pos_eng
						perceived_target_vel = t_vel_eng
						_has_perceived_target = true
					else:
						perceived_target_pos = perceived_target_pos.lerp(t_pos_eng, react_e)
						perceived_target_vel = perceived_target_vel.lerp(t_vel_eng, react_e)

					# Detect sudden high-G target break turns & high-speed overshoots
					var t_heading: Vector3 = t_vel_eng.normalized() if t_vel_eng.length_squared() > 4.0 else Vector3.ZERO
					var target_turn_rate: float = 0.0
					if not t_heading.is_zero_approx() and not _prev_target_heading.is_zero_approx() and delta > 0.0001:
						target_turn_rate = acos(clampf(_prev_target_heading.dot(t_heading), -1.0, 1.0)) / delta
					if not t_heading.is_zero_approx():
						_prev_target_heading = t_heading

					var to_tgt_norm: Vector3 = (t_pos_eng - bot_pos) / maxf(dist_eng, 0.1)
					var closing_spd: float = (bot_vel - t_vel_eng).dot(to_tgt_norm)
					engagement_timer += delta

					var should_break_off := false
					if break_off_timer <= 0.0:
						if dist_eng < float(pcfg_e.overshoot_dist) and closing_spd > float(pcfg_e.overshoot_closing):
							should_break_off = true
						elif dist_eng < 280.0 and target_turn_rate > float(pcfg_e.break_turn_shake_rad) and engagement_timer > 1.2:
							should_break_off = true
						elif engagement_timer > float(pcfg_e.engagement_patience):
							should_break_off = true
						if should_break_off:
							_trigger_break_off(bot_basis, float(pcfg_e.break_off_duration), bot_pos.y)

					if break_off_timer > 0.0:
						# Pull up/off to reset attack instead of staying glued to the player's six
						break_off_timer = maxf(0.0, break_off_timer - delta)
						goal_dir = break_off_dir
						commanded_throttle = 1.0
						commanded_boosting = (personality == Personality.BOOM_AND_ZOOM)
					else:
						var muzzle_spd_eng: float = float(primary.speed) if realism else float(CombatManager.ARCHETYPE_CONFIGS[archetype].primary.speed)
						var lead_dir: Vector3 = calculate_lead_intercept(bot_pos, perceived_target_pos, perceived_target_vel, muzzle_spd_eng).aim_dir
						# Apply smooth human-like aim wander so bots don't laser-beam perfectly
						_aim_phase += delta
						var wander_rad: float = deg_to_rad(float(pcfg_e.aim_wander_deg))
						var wx: float = sin(_aim_phase * 2.1 + float(bot_id)) * wander_rad
						var wy: float = cos(_aim_phase * 1.6 + float(bot_id) * 0.7) * wander_rad * 0.8
						if realism:
							var target_node: Node3D = tp_eng.node
							var aim := target_node.global_transform * CombatManager.AirframeDamage.aim_center(int(tp_eng.type))
							goal_dir = calculate_lead_intercept(bot_pos, aim, t_vel_eng, primary.speed).aim_dir
						else:
							goal_dir = (lead_dir + bot_basis.x * wx + bot_basis.y * wy).normalized()
						
						var c_state: Dictionary = combat_manager.get_state(bot_id) if combat_manager else {}
						var gun_heat: float = float(c_state.get("gun_heat", 0.0))
						var is_overheated: bool = bool(c_state.get("is_overheated", false))
						
						request_fire_primary = obstacle_urgency < 0.45 if realism else evaluate_primary_fire(-bot_basis.z, goal_dir, dist_eng, gun_heat, is_overheated)
						
						var sec_cd: float = float(c_state.get("secondary_cooldown", 0.0))
						var lk_st: int = int(c_state.get("lock_state", 0))
						var lk_pr: float = float(c_state.get("lock_progress", 0.0))
						var lk_tg: int = int(c_state.get("lock_target_id", 0))
						
						var target_is_stealth: bool = int(tp_eng.get("type", 0)) == 2
						if not target_is_stealth:
							if evaluate_secondary_launch(lk_st, lk_pr, sec_cd, dist_eng):
								if archetype == 0 or archetype == 3 or archetype == 4 or archetype == 5:
									if lk_tg == target_id:
										request_fire_secondary = true
								else:
									request_fire_secondary = true
									
						# Imperfect speed matching (so chopping throttle + breaking forces overshoots!)
						var target_spd: float = t_vel_eng.length()
						var bot_spd: float = bot_vel.length()
						var match_gain: float = float(pcfg_e.speed_match_gain)
						if dist_eng < CONSTANTS.RAMMING_AVOID_RANGE:
							commanded_brake = true
							commanded_throttle = 0.25
						elif bot_spd > target_spd + 30.0 and dist_eng < 190.0:
							commanded_throttle = lerpf(0.92, 0.50, match_gain)
						else:
							var ideal_t: float = clampf(target_spd / 170.0, 0.55, 1.0)
							commanded_throttle = lerpf(0.95, ideal_t, match_gain)
						
			State.DEFENSIVE_TRENCH_BREAK:
				var c_state_def: Dictionary = combat_manager.get_state(bot_id) if combat_manager else {}
				var flare_cd: float = float(c_state_def.get("flare_cooldown", 0.0))
				if incoming_missile_id > 0 and flare_cd <= 0.0:
					request_deploy_flares = true
					
				# Trench dive trajectory
				var dive_down := Vector3(-bot_basis.z.x, -0.65, -bot_basis.z.z).normalized()
				if bot_pos.y > target_altitude + 25.0:
					goal_dir = dive_down
				else:
					goal_dir = Vector3(dive_down.x, 0.0, dive_down.z).normalized()
				commanded_throttle = 1.0
				commanded_boosting = true
				
	# 4b. Combat Altitude Ceiling (~3,000 ft / 900 m) so bots never spiral infinitely into the upper sky
	var ceiling_y: float = maxf(900.0, skyline_altitude + 240.0)
	if bot_pos.y > ceiling_y and mode != GameMode.GATE_RACE:
		var excess: float = clampf((bot_pos.y - ceiling_y) / 300.0, 0.0, 1.0)
		var to_arena := (Vector3(patrol_center.x, clampf(skyline_altitude, 320.0, 650.0), patrol_center.z) - bot_pos).normalized()
		goal_dir = goal_dir.lerp(to_arena, 0.45 + 0.50 * excess).normalized()
		goal_dir.y = minf(goal_dir.y, -0.18 - 0.35 * excess)
		goal_dir = goal_dir.normalized()

	# 5. Blend Goal Direction with Obstacle Avoidance
	var final_dir := goal_dir
	if obstacle_detected and obstacle_urgency > 0.0:
		if obstacle_urgency >= 0.72 and closest_obstacle_dist < 55.0 and not wall_tangent.is_zero_approx():
			# Emergency glancing escape: blend upward-safe wall tangent with strong climb repulsion
			final_dir = (wall_tangent * 0.45 + repulsion_vector * 0.55).normalized()
			commanded_throttle = 0.25
			commanded_brake = true
			commanded_boosting = false
		elif obstacle_urgency >= 0.45:
			final_dir = repulsion_vector
			commanded_throttle = 0.35
			commanded_brake = (closest_obstacle_dist < 110.0)
			commanded_boosting = false
		elif obstacle_urgency > 0.05:
			var blend_w: float = clampf(obstacle_urgency * 1.45, 0.0, 1.0)
			final_dir = ((1.0 - blend_w) * goal_dir + blend_w * repulsion_vector).normalized()
			if obstacle_urgency > 0.28:
				commanded_throttle = 0.55
				commanded_boosting = false
				
	# 6. Solve Steering (soften pursuit authority by personality, but keep 100% authority during obstacle avoidance)
	var controls := solve_steering(bot_basis, final_dir, delta, obstacle_urgency)
	if obstacle_urgency < 0.25 and (current_state == State.PURSUIT or current_state == State.ENGAGEMENT):
		var auth: float = float(_personality_cfg().turn_authority)
		controls = Vector3(controls.x * auth, controls.y * auth, controls.z * auth)
	commanded_controls = controls
	
	# Apply commands directly to player dictionary state
	p.controls = controls
	p.throttle_target = commanded_throttle
	p.boosting = commanded_boosting
	p.brake = commanded_brake
	p.is_raw_stick = is_raw_stick
	p.fire_primary = request_fire_primary
	p.input_age = 0.0
	
	# Trigger secondary weapon or flare deployment if requested
	if request_fire_secondary:
		request_fire_secondary = false
		if main_ref and main_ref.get_ref() and main_ref.get_ref().has_method("_server_fire_secondary"):
			main_ref.get_ref()._server_fire_secondary(bot_id)
			
	if request_deploy_flares:
		request_deploy_flares = false
		if main_ref and main_ref.get_ref() and main_ref.get_ref().has_method("_server_deploy_flares"):
			main_ref.get_ref()._server_deploy_flares(bot_id)
