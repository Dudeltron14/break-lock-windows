class_name CombatManager
extends RefCounted

# ==============================================================================
# COMBAT MANAGER (game/combat.gd)
# Server-Authoritative Combat Sandbox, Archetype Loadouts & Weapons Simulation
# ==============================================================================

const MouseAim = preload("res://mouse_aim.gd")
const AirframeDamage = preload("res://airframe_damage.gd")
const REALISM_HULL_BONUS := 75.0
# Indexed by AirframeDamage component ID; part wear is independent of hull armor.
const COMPONENT_HP := [75.0, 36.0, 36.0, 52.0, 52.0, 40.0]
const COMPONENT_HULL_SCALE := [1.0, 0.5, 0.5, 1.0, 1.0, 0.7]
const SERIOUS_DAMAGE := 0.6

enum Archetype {
	TRAINER = 0,
	BRAWLER = 1,
	STEALTH_BOMBER = 2,
	INTERCEPTOR = 3,
	FOXBAT = 4,
	DRAGON = 5,
}

enum WeaponSlot {
	GUNS = 0,
	CANNONS = 1,
	MISSILES = 2,
}
const WEAPON_SLOT_NAMES := ["GUNS", "CANNONS", "MISSILES"]

enum WeaponType {
	LIGHT_MG = 0,
	ROTARY_CANNON = 1,
	LIGHT_DEFENSIVE_MG = 2,
	HEAT_SEEKER = 3,
	ROCKET_POD = 4,
	HEAVY_BOMB = 5,
	FLARES = 6,
	RADAR_MISSILE = 7,
}

enum LockState {
	NONE = 0,
	ACQUIRING = 1,
	LOCKED = 2,
}

enum ProjectileType {
	BULLET = 0,
	HEAT_SEEKER_MISSILE = 1,
	DUMB_ROCKET = 2,
	BOMB = 3,
	FLARE = 4,
	RADAR_MISSILE = 5,
	LASER_AGM = 6,
	WSO_A2A_MISSILE = 7,
	WSO_PREDATOR = 8,
}

const RADAR_HARD_DECK_AGL := 90.0
const HEAT_SEEKER_HARD_DECK_AGL := 35.0

const ARCHETYPE_CONFIGS := {
	Archetype.TRAINER: {
		"name": "Trainer",
		"hp": 60.0,
		"max_hp": 60.0,
		"armor_reduction": 0.0,
		"is_stealth": false,
		"primary_slot": WeaponSlot.GUNS,
		"mag_size": 100,
		"max_reserve_ammo": 400,
		"max_flares": 4,
		"reload_duration": 2.0,
		"guns": {
			"type": WeaponType.LIGHT_MG,
			"name": "M197 20mm Light MG",
			"fire_rate": 20.0,
			"heat_per_shot": 2.0,
			"cooling_rate": 35.0,
			"cool_delay": 0.20,
			"damage": 5.0,
			"speed": 880.0,
			"lifetime": 1.2,
		},
		"cannons": {
			"type": WeaponType.ROTARY_CANNON,
			"name": "GAU-12 25mm Equalizer",
			"fire_rate": 8.0,
			"heat_per_shot": 6.5,
			"cooling_rate": 28.0,
			"cool_delay": 0.22,
			"damage": 26.0,
			"speed": 800.0,
			"lifetime": 1.4,
		},
		"missiles": {
			"type": WeaponType.HEAT_SEEKER,
			"name": "AIM-9X Sidewinder",
			"cooldown": 6.0,
			"lock_acquisition_time": 1.6,
			"lock_cone_deg": 25.0,
			"lock_range": 2000.0,
			"occlusion_break_time": 1.2,
			"speed": 235.0,
			"turn_rate_deg": 150.0,
			"damage": 120.0,
			"proximity_radius": 8.5,
			"lifetime": 14.0,
		},
		"primary": {
			"type": WeaponType.LIGHT_MG,
			"name": "M197 20mm Light MG",
			"fire_rate": 20.0,
			"heat_per_shot": 2.0,
			"cooling_rate": 35.0,
			"cool_delay": 0.20,
			"damage": 5.0,
			"speed": 880.0,
			"lifetime": 1.2,
		},
		"secondary": {
			"type": WeaponType.HEAT_SEEKER,
			"name": "AIM-9X Sidewinder",
			"cooldown": 6.0,
			"lock_acquisition_time": 1.6,
			"lock_cone_deg": 25.0,
			"lock_range": 2000.0,
			"occlusion_break_time": 1.2,
			"speed": 235.0,
			"turn_rate_deg": 150.0,
			"damage": 120.0,
			"proximity_radius": 8.5,
			"lifetime": 14.0,
		},
		"utility": {
			"type": WeaponType.FLARES,
			"cooldown": 20.0,
			"duration": 3.0,
			"count": 3,
		}
	},
	Archetype.BRAWLER: {
		"name": "Brawler / CAS",
		"hp": 120.0,
		"max_hp": 120.0,
		"armor_reduction": 0.30,
		"is_stealth": false,
		"primary_slot": WeaponSlot.CANNONS,
		"mag_size": 45,
		"max_reserve_ammo": 180,
		"max_flares": 5,
		"reload_duration": 2.4,
		"guns": {
			"type": WeaponType.LIGHT_MG,
			"name": "Twin GAU-19 .50 Cal",
			"fire_rate": 22.0,
			"heat_per_shot": 1.8,
			"cooling_rate": 32.0,
			"cool_delay": 0.20,
			"damage": 4.5,
			"speed": 850.0,
			"lifetime": 1.1,
		},
		"cannons": {
			"type": WeaponType.ROTARY_CANNON,
			"name": "GAU-8/A 30mm Avenger",
			"fire_rate": 8.5,
			"heat_per_shot": 6.0,
			"cooling_rate": 25.0,
			"cool_delay": 0.25,
			"damage": 28.0,
			"speed": 780.0,
			"lifetime": 1.4,
		},
		"missiles": {
			"type": WeaponType.ROCKET_POD,
			"name": "Hydra 70 Rocket Pod",
			"cooldown": 0.22,
			"salvo_count": 4,
			"salvo_interval": 0.08,
			"speed": 220.0,
			"gravity": 3.0,
			"direct_damage": 180.0,
			"splash_inner_radius": 5.0,
			"splash_outer_radius": 15.0,
			"splash_damage": 180.0,
			"lifetime": 3.0,
		},
		"primary": {
			"type": WeaponType.ROTARY_CANNON,
			"name": "GAU-8/A 30mm Avenger",
			"fire_rate": 8.5,
			"heat_per_shot": 6.0,
			"cooling_rate": 25.0,
			"cool_delay": 0.25,
			"damage": 28.0,
			"speed": 780.0,
			"lifetime": 1.4,
		},
		"secondary": {
			"type": WeaponType.ROCKET_POD,
			"name": "Hydra 70 Rocket Pod",
			"cooldown": 0.22,
			"salvo_count": 4,
			"salvo_interval": 0.08,
			"speed": 220.0,
			"gravity": 3.0,
			"direct_damage": 180.0,
			"splash_inner_radius": 5.0,
			"splash_outer_radius": 15.0,
			"splash_damage": 180.0,
			"lifetime": 3.0,
		},
		"utility": {
			"type": WeaponType.FLARES,
			"cooldown": 30.0,
			"duration": 3.0,
			"count": 3,
		}
	},
	Archetype.STEALTH_BOMBER: {
		"name": "Stealth Bomber",
		"hp": 95.0,
		"max_hp": 95.0,
		"armor_reduction": 0.15,
		"is_stealth": true,
		"primary_slot": WeaponSlot.CANNONS,
		"mag_size": 40,
		"max_reserve_ammo": 160,
		"max_flares": 4,
		"reload_duration": 2.2,
		"guns": {
			"type": WeaponType.LIGHT_DEFENSIVE_MG,
			"name": "Defensive Vulcan 20mm",
			"fire_rate": 18.0,
			"heat_per_shot": 2.0,
			"cooling_rate": 30.0,
			"cool_delay": 0.20,
			"damage": 5.0,
			"speed": 840.0,
			"lifetime": 1.1,
		},
		"cannons": {
			"type": WeaponType.ROTARY_CANNON,
			"name": "Heavy Autocannon 30mm",
			"fire_rate": 7.5,
			"heat_per_shot": 6.5,
			"cooling_rate": 26.0,
			"cool_delay": 0.24,
			"damage": 28.0,
			"speed": 780.0,
			"lifetime": 1.4,
		},
		"missiles": {
			"type": WeaponType.HEAVY_BOMB,
			"name": "GBU-31 Penetrator",
			"cooldown": 8.0,
			"initial_down_speed": 4.0,
			"gravity": 16.0,
			"drag": 0.05,
			"direct_damage": 250.0,
			"splash_inner_radius": 22.0,
			"splash_outer_radius": 65.0,
			"splash_damage": 250.0,
			"lifetime": 60.0,
		},
		"primary": {
			"type": WeaponType.LIGHT_DEFENSIVE_MG,
			"name": "Defensive Vulcan 20mm",
			"fire_rate": 18.0,
			"heat_per_shot": 2.0,
			"cooling_rate": 30.0,
			"cool_delay": 0.20,
			"damage": 5.0,
			"speed": 840.0,
			"lifetime": 1.1,
		},
		"secondary": {
			"type": WeaponType.HEAVY_BOMB,
			"name": "GBU-31 Penetrator",
			"cooldown": 8.0,
			"initial_down_speed": 4.0,
			"gravity": 16.0,
			"drag": 0.05,
			"direct_damage": 250.0,
			"splash_inner_radius": 22.0,
			"splash_outer_radius": 65.0,
			"splash_damage": 250.0,
			"lifetime": 60.0,
		},
		"utility": {
			"type": WeaponType.FLARES,
			"cooldown": 20.0,
			"duration": 3.0,
			"count": 3,
		}
	},
	Archetype.INTERCEPTOR: {
		"name": "Interceptor",
		"hp": 60.0,
		"max_hp": 60.0,
		"armor_reduction": 0.0,
		"is_stealth": false,
		"primary_slot": WeaponSlot.GUNS,
		"mag_size": 110,
		"max_reserve_ammo": 440,
		"max_flares": 5,
		"reload_duration": 2.1,
		"guns": {
			"type": WeaponType.LIGHT_MG,
			"name": "M61A2 20mm Vulcan",
			"fire_rate": 24.0,
			"heat_per_shot": 1.8,
			"cooling_rate": 38.0,
			"cool_delay": 0.18,
			"damage": 5.0,
			"speed": 920.0,
			"lifetime": 1.2,
		},
		"cannons": {
			"type": WeaponType.ROTARY_CANNON,
			"name": "BK-27 27mm Mauser",
			"fire_rate": 8.5,
			"heat_per_shot": 6.5,
			"cooling_rate": 30.0,
			"cool_delay": 0.20,
			"damage": 27.0,
			"speed": 820.0,
			"lifetime": 1.4,
		},
		"missiles": {
			"type": WeaponType.RADAR_MISSILE,
			"name": "AIM-120 AMRAAM",
			"cooldown": 6.0,
			"lock_acquisition_time": 1.6,
			"lock_cone_deg": 25.0,
			"lock_range": 4000.0,
			"hard_deck_agl": RADAR_HARD_DECK_AGL,
			"occlusion_break_time": 1.2,
			"speed": 285.0,
			"turn_rate_deg": 155.0,
			"damage": 120.0,
			"proximity_radius": 8.5,
			"lifetime": 20.0,
		},
		"primary": {
			"type": WeaponType.LIGHT_MG,
			"name": "M61A2 20mm Vulcan",
			"fire_rate": 24.0,
			"heat_per_shot": 1.8,
			"cooling_rate": 38.0,
			"cool_delay": 0.18,
			"damage": 5.0,
			"speed": 920.0,
			"lifetime": 1.2,
		},
		"secondary": {
			"type": WeaponType.RADAR_MISSILE,
			"name": "AIM-120 AMRAAM",
			"cooldown": 6.0,
			"lock_acquisition_time": 1.6,
			"lock_cone_deg": 25.0,
			"lock_range": 4000.0,
			"hard_deck_agl": RADAR_HARD_DECK_AGL,
			"occlusion_break_time": 1.2,
			"speed": 285.0,
			"turn_rate_deg": 155.0,
			"damage": 120.0,
			"proximity_radius": 8.5,
			"lifetime": 20.0,
		},
		"utility": {
			"type": WeaponType.FLARES,
			"cooldown": 20.0,
			"duration": 3.0,
			"count": 3,
		}
	},
	Archetype.FOXBAT: {
		"name": "MiG-25 Foxbat",
		"hp": 80.0,
		"max_hp": 80.0,
		"armor_reduction": 0.10,
		"is_stealth": false,
		"primary_slot": WeaponSlot.CANNONS,
		"mag_size": 35,
		"max_reserve_ammo": 140,
		"max_flares": 4,
		"reload_duration": 2.3,
		"guns": {
			"type": WeaponType.LIGHT_MG,
			"name": "GSh-6-23 23mm Rotary",
			"fire_rate": 22.0,
			"heat_per_shot": 1.9,
			"cooling_rate": 36.0,
			"cool_delay": 0.20,
			"damage": 5.5,
			"speed": 960.0,
			"lifetime": 1.2,
		},
		"cannons": {
			"type": WeaponType.ROTARY_CANNON,
			"name": "GSh-30-1 30mm Heavy",
			"fire_rate": 7.5,
			"heat_per_shot": 7.0,
			"cooling_rate": 28.0,
			"cool_delay": 0.22,
			"damage": 30.0,
			"speed": 520.0,
			"lifetime": 1.4,
		},
		"missiles": {
			"type": WeaponType.RADAR_MISSILE,
			"name": "R-40 Acrid Snap-Lock",
			"cooldown": 5.5,
			"max_charges": 3,
			"lock_acquisition_time": 1.1,
			"lock_cone_deg": 24.0,
			"lock_range": 3200.0,
			"hard_deck_agl": RADAR_HARD_DECK_AGL,
			"occlusion_break_time": 1.2,
			"speed": 320.0,
			"turn_rate_deg": 145.0,
			"damage": 120.0,
			"proximity_radius": 8.5,
			"lifetime": 18.0,
		},
		"primary": {
			"type": WeaponType.LIGHT_MG,
			"name": "GSh-6-23 23mm Rotary",
			"fire_rate": 22.0,
			"heat_per_shot": 1.9,
			"cooling_rate": 36.0,
			"cool_delay": 0.20,
			"damage": 5.5,
			"speed": 960.0,
			"lifetime": 1.2,
		},
		"secondary": {
			"type": WeaponType.RADAR_MISSILE,
			"name": "R-40 Acrid Snap-Lock",
			"cooldown": 5.5,
			"max_charges": 3,
			"lock_acquisition_time": 1.1,
			"lock_cone_deg": 24.0,
			"lock_range": 3200.0,
			"hard_deck_agl": RADAR_HARD_DECK_AGL,
			"occlusion_break_time": 1.2,
			"speed": 320.0,
			"turn_rate_deg": 145.0,
			"damage": 120.0,
			"proximity_radius": 8.5,
			"lifetime": 18.0,
		},
		"utility": {
			"type": WeaponType.FLARES,
			"cooldown": 24.0,
			"duration": 3.0,
			"count": 3,
		}
	},
	Archetype.DRAGON: {
		"name": "J-10 Vigorous Dragon",
		"hp": 60.0,
		"max_hp": 60.0,
		"armor_reduction": 0.0,
		"is_stealth": false,
		"primary_slot": WeaponSlot.GUNS,
		"mag_size": 120,
		"max_reserve_ammo": 480,
		"max_flares": 5,
		"reload_duration": 1.9,
		"guns": {
			"type": WeaponType.LIGHT_MG,
			"name": "Type 23-3 23mm Twin",
			"fire_rate": 25.0,
			"heat_per_shot": 1.5,
			"cooling_rate": 44.0,
			"cool_delay": 0.16,
			"damage": 5.5,
			"speed": 940.0,
			"lifetime": 1.2,
		},
		"cannons": {
			"type": WeaponType.ROTARY_CANNON,
			"name": "Type 23-3 AP Burst",
			"fire_rate": 9.5,
			"heat_per_shot": 5.5,
			"cooling_rate": 36.0,
			"cool_delay": 0.18,
			"damage": 25.0,
			"speed": 500.0,
			"lifetime": 1.4,
		},
		"missiles": {
			"type": WeaponType.HEAT_SEEKER,
			"name": "PL-10 High-Off-Boresight",
			"cooldown": 5.5,
			"lock_acquisition_time": 1.0,
			"lock_cone_deg": 35.0,
			"lock_range": 2000.0,
			"occlusion_break_time": 1.2,
			"speed": 265.0,
			"turn_rate_deg": 190.0,
			"damage": 120.0,
			"proximity_radius": 8.5,
			"lifetime": 14.0,
		},
		"primary": {
			"type": WeaponType.LIGHT_MG,
			"name": "Type 23-3 23mm Twin",
			"fire_rate": 25.0,
			"heat_per_shot": 1.5,
			"cooling_rate": 44.0,
			"cool_delay": 0.16,
			"damage": 5.5,
			"speed": 940.0,
			"lifetime": 1.2,
		},
		"secondary": {
			"type": WeaponType.HEAT_SEEKER,
			"name": "PL-10 High-Off-Boresight",
			"cooldown": 5.5,
			"lock_acquisition_time": 1.0,
			"lock_cone_deg": 35.0,
			"lock_range": 2000.0,
			"occlusion_break_time": 1.2,
			"speed": 265.0,
			"turn_rate_deg": 190.0,
			"damage": 120.0,
			"proximity_radius": 8.5,
			"lifetime": 14.0,
		},
		"utility": {
			"type": WeaponType.FLARES,
			"cooldown": 15.0,
			"duration": 3.0,
			"count": 3,
		}
	}
}

const FLARE_SALVO_DURATION := 4.0
const FLARE_BURST_INTERVAL := 0.5
const WSO_MAX_AGM := 2
const WSO_MAX_A2A := 2
const WSO_AGM_RELOAD := 10.0
const WSO_A2A_RELOAD := 8.0
const WSO_MAX_FLARES := 4
const WSO_FLARE_RECHARGE := 12.0
const WSO_FLARE_COOLDOWN := 3.0
const WSO_LASER_LOCK_MULT := 2.0

var combat_states: Dictionary = {}
var wso_states: Dictionary = {}
var active_projectiles: Array[Dictionary] = []
var _next_proj_id: int = 1
var sea_level_y: float = 0.0
var realism_mode: bool = false

func register_wso(wso_id: int, pilot_id: int, team: int = 0) -> Dictionary:
	var prev: Dictionary = wso_states.get(wso_id, {})
	var st: Dictionary = {
		"wso_id": wso_id,
		"pilot_id": pilot_id,
		"team": team,
		"selected_weapon": 0, # 0 = Laser AGM/SDB, 1 = Off-Boresight A2A Pod
		"agm_ammo": WSO_MAX_AGM,
		"a2a_ammo": WSO_MAX_A2A,
		"agm_reload_timer": 0.0,
		"a2a_reload_timer": 0.0,
		"fire_cooldown": 0.0,
		"flares": WSO_MAX_FLARES,
		"max_flares": WSO_MAX_FLARES,
		"flare_cooldown": 0.0,
		"flare_recharge_timer": 0.0,
		"designate_active": false,
		"designate_target_id": 0,
		"designate_point": Vector3.ZERO,
		"recent_designated": {}, # target_id -> expire_timer
		"kills": int(prev.get("kills", 0)),
		"assists": int(prev.get("assists", 0)),
		"deaths": int(prev.get("deaths", 0)),
		"score": int(prev.get("score", 0)),
		"flares_decoyed": int(prev.get("flares_decoyed", 0)),
		"active_predator_id": 0,
	}
	wso_states[wso_id] = st
	return st

func unregister_wso(wso_id: int) -> void:
	destroy_wso_predator_for_wso(wso_id)
	wso_states.erase(wso_id)

func destroy_wso_predator_for_wso(wso_id: int) -> void:
	if wso_states.has(wso_id):
		wso_states[wso_id]["active_predator_id"] = 0
	var i := active_projectiles.size() - 1
	while i >= 0:
		var p: Dictionary = active_projectiles[i]
		if int(p.get("type", -1)) == ProjectileType.WSO_PREDATOR and int(p.get("owner_id", 0)) == wso_id:
			active_projectiles.remove_at(i)
		i -= 1

func destroy_wso_predator_for_pilot(pilot_id: int) -> void:
	var wid := get_wso_for_pilot(pilot_id)
	if wid > 0:
		destroy_wso_predator_for_wso(wid)
	var i := active_projectiles.size() - 1
	while i >= 0:
		var p: Dictionary = active_projectiles[i]
		if int(p.get("type", -1)) == ProjectileType.WSO_PREDATOR and int(p.get("pilot_id", 0)) == pilot_id:
			active_projectiles.remove_at(i)
		i -= 1

func get_wso_for_pilot(pilot_id: int) -> int:
	for wid in wso_states:
		if int(wso_states[wid].get("pilot_id", 0)) == pilot_id:
			return int(wid)
	return 0

func step_wso_cooldowns(delta: float) -> void:
	for wid in wso_states:
		var ws: Dictionary = wso_states[wid]
		if float(ws.fire_cooldown) > 0.0:
			ws.fire_cooldown = maxf(0.0, float(ws.fire_cooldown) - delta)
		if float(ws.flare_cooldown) > 0.0:
			ws.flare_cooldown = maxf(0.0, float(ws.flare_cooldown) - delta)
		# Auto-reload Laser AGM/SDB, A2A Pod & Flares only outside Realism TDM (Realism requires runway rearm!)
		if not realism_mode:
			if int(ws.agm_ammo) < WSO_MAX_AGM:
				ws.agm_reload_timer = float(ws.agm_reload_timer) + delta
				if float(ws.agm_reload_timer) >= WSO_AGM_RELOAD:
					ws.agm_reload_timer = 0.0
					ws.agm_ammo = mini(WSO_MAX_AGM, int(ws.agm_ammo) + 1)
			else:
				ws.agm_reload_timer = 0.0
			if int(ws.a2a_ammo) < WSO_MAX_A2A:
				ws.a2a_reload_timer = float(ws.a2a_reload_timer) + delta
				if float(ws.a2a_reload_timer) >= WSO_A2A_RELOAD:
					ws.a2a_reload_timer = 0.0
					ws.a2a_ammo = mini(WSO_MAX_A2A, int(ws.a2a_ammo) + 1)
			else:
				ws.a2a_reload_timer = 0.0
			if int(ws.flares) < int(ws.max_flares):
				ws.flare_recharge_timer = float(ws.flare_recharge_timer) + delta
				if float(ws.flare_recharge_timer) >= WSO_FLARE_RECHARGE:
					ws.flare_recharge_timer = 0.0
					ws.flares = mini(int(ws.max_flares), int(ws.flares) + 1)
			else:
				ws.flare_recharge_timer = 0.0
		# Decay recent designation credit window (8s)
		var rec: Dictionary = ws.get("recent_designated", {})
		var expired: Array = []
		for tid in rec:
			rec[tid] = float(rec[tid]) - delta
			if float(rec[tid]) <= 0.0:
				expired.append(tid)
		for tid in expired:
			rec.erase(tid)

func update_wso_designation(wso_id: int, active: bool, target_id: int, world_point: Vector3) -> void:
	if not wso_states.has(wso_id):
		return
	var ws: Dictionary = wso_states[wso_id]
	ws.designate_active = active
	ws.designate_target_id = target_id if active else 0
	ws.designate_point = world_point if active else Vector3.ZERO
	if active and target_id > 0:
		var rec: Dictionary = ws.get("recent_designated", {})
		rec[target_id] = 20.0
		ws["recent_designated"] = rec

func deploy_wso_flares(wso_id: int, pilot_id: int, plane_pos: Vector3, plane_basis: Basis, plane_vel: Vector3) -> Dictionary:
	if not wso_states.has(wso_id) or not combat_states.has(pilot_id):
		return {"deployed": false, "decoyed_count": 0}
	var ws: Dictionary = wso_states[wso_id]
	if float(ws.flare_cooldown) > 0.0 or int(ws.flares) <= 0:
		return {"deployed": false, "decoyed_count": 0}
	ws.flares = int(ws.flares) - 1
	ws.flare_cooldown = WSO_FLARE_COOLDOWN
	var cs: Dictionary = combat_states[pilot_id]
	cs["flare_active_timer"] = maxf(float(cs.get("flare_active_timer", 0.0)), FLARE_SALVO_DURATION)
	cs["flare_burst_timer"] = FLARE_BURST_INTERVAL
	# Count how many active missiles targeting pilot_id get decoyed by this WSO flare pop
	var before_decoyed := 0
	for p in active_projectiles:
		if (p.type == ProjectileType.HEAT_SEEKER_MISSILE or p.type == ProjectileType.RADAR_MISSILE or p.type == ProjectileType.WSO_A2A_MISSILE or p.type == ProjectileType.LASER_AGM) and int(p.get("target_id", 0)) == pilot_id and not bool(p.get("decoyed", false)):
			before_decoyed += 1
	_spawn_flare_burst(pilot_id, plane_pos, plane_basis, plane_vel)
	if before_decoyed > 0:
		ws.flares_decoyed = int(ws.flares_decoyed) + before_decoyed
		ws.score = int(ws.score) + before_decoyed * 50
	return {"deployed": true, "decoyed_count": before_decoyed}

func fire_wso_weapon(wso_id: int, pilot_id: int, origin: Vector3, aim_dir: Vector3, plane_vel: Vector3, all_players: Dictionary) -> Dictionary:
	if not wso_states.has(wso_id) or not combat_states.has(pilot_id):
		return {}
	var ws: Dictionary = wso_states[wso_id]
	if float(ws.fire_cooldown) > 0.0:
		return {}
	var sel: int = int(ws.get("selected_weapon", 0))
	var dir_n: Vector3 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector3.DOWN
	var des_tid: int = int(ws.get("designate_target_id", 0)) if bool(ws.get("designate_active", false)) else 0
	if des_tid > 0 and (des_tid == pilot_id or _is_friendly(wso_id, des_tid, all_players)):
		des_tid = 0

	if sel == 0:
		# Laser-Guided AGM / SDB
		if int(ws.agm_ammo) <= 0:
			return {}
		ws.agm_ammo = int(ws.agm_ammo) - 1
		ws.fire_cooldown = 0.85
		var launch_spd: float = maxf(plane_vel.length() + 45.0, 210.0)
		var proj: Dictionary = {
			"id": _next_proj_id,
			"type": ProjectileType.LASER_AGM,
			"owner_id": wso_id,
			"pilot_id": pilot_id,
			"position": origin,
			"prev_position": origin,
			"velocity": dir_n * launch_spd,
			"speed": 265.0,
			"turn_rate": deg_to_rad(135.0),
			"turn_rate_deg": 135.0,
			"damage": 135.0,
			"splash_radius": 38.0,
			"proximity_radius": 9.5,
			"target_id": des_tid,
			"laser_point": ws.get("designate_point", Vector3.ZERO),
			"has_laser_point": bool(ws.get("designate_active", false)) and des_tid == 0,
			"decoyed": false,
			"decoy_target_pos": Vector3.ZERO,
			"tracking_lost": false,
			"occlusion_timer": 0.0,
			"lifetime": 0.0,
			"max_lifetime": 16.0,
			"seeker_range": 2800.0,
			"seeker_cone_rad": deg_to_rad(45.0),
		}
		_next_proj_id += 1
		active_projectiles.append(proj)
		return proj
	elif sel == 2:
		# Predator FPV Camera-Guided Missile (uses 2nd missile rack ammo)
		if int(ws.a2a_ammo) <= 0:
			return {}
		ws.a2a_ammo = int(ws.a2a_ammo) - 1
		ws.fire_cooldown = 1.0
		var launch_spd: float = maxf(plane_vel.length() + 40.0, 210.0)
		var p_basis: Basis = Basis.looking_at(dir_n, Vector3.UP if absf(dir_n.y) < 0.95 else Vector3.RIGHT)
		var proj: Dictionary = {
			"id": _next_proj_id,
			"type": ProjectileType.WSO_PREDATOR,
			"owner_id": wso_id,
			"pilot_id": pilot_id,
			"position": origin,
			"prev_position": origin,
			"velocity": dir_n * launch_spd,
			"basis": p_basis,
			"speed": 235.0,
			"boost_speed": 340.0,
			"steer_pitch": 0.0,
			"steer_yaw": 0.0,
			"pred_boost": false,
			"damage": 165.0,
			"splash_radius": 45.0,
			"proximity_radius": 11.0,
			"target_id": 0,
			"decoyed": false,
			"tracking_lost": false,
			"fuel": 18.0,
			"fuel_max": 18.0,
			"lifetime": 0.0,
			"max_lifetime": 45.0,
		}
		ws["active_predator_id"] = _next_proj_id
		_next_proj_id += 1
		active_projectiles.append(proj)
		return proj
	else:
		# Off-Boresight A2A Pod Missile
		if int(ws.a2a_ammo) <= 0:
			return {}
		ws.a2a_ammo = int(ws.a2a_ammo) - 1
		ws.fire_cooldown = 0.75
		# If no designated air target, auto-pick best enemy in wide 40-deg pod cone
		var target_id: int = des_tid
		if target_id == 0:
			var best_ang: float = deg_to_rad(40.0)
			for cid in all_players:
				if cid == pilot_id or cid == wso_id or _is_friendly(wso_id, cid, all_players):
					continue
				var cp: Dictionary = all_players[cid]
				if cp.get("destroyed", false):
					continue
				var cpos: Vector3 = cp.node.global_position if (cp.has("node") and is_instance_valid(cp.node)) else cp.get("p", Vector3.ZERO)
				var to_c: Vector3 = cpos - origin
				var d: float = to_c.length()
				if d < 10.0 or d > 2400.0:
					continue
				var ang: float = acos(clampf(dir_n.dot(to_c / d), -1.0, 1.0))
				if ang < best_ang:
					best_ang = ang
					target_id = cid
		var launch_spd: float = maxf(plane_vel.length() + 55.0, 245.0)
		var proj: Dictionary = {
			"id": _next_proj_id,
			"type": ProjectileType.WSO_A2A_MISSILE,
			"owner_id": wso_id,
			"pilot_id": pilot_id,
			"position": origin,
			"prev_position": origin,
			"velocity": dir_n * launch_spd,
			"speed": 295.0,
			"turn_rate": deg_to_rad(185.0),
			"turn_rate_deg": 185.0,
			"damage": 115.0,
			"proximity_radius": 9.0,
			"target_id": target_id,
			"decoyed": false,
			"decoy_target_pos": Vector3.ZERO,
			"tracking_lost": false,
			"occlusion_timer": 0.0,
			"lifetime": 0.0,
			"max_lifetime": 14.0,
			"seeker_range": 2400.0,
			"seeker_cone_rad": deg_to_rad(42.0),
		}
		_next_proj_id += 1
		active_projectiles.append(proj)
		return proj

func steer_wso_predator(wso_id: int, pitch_in: float, yaw_in: float, boost_in: bool) -> bool:
	if not wso_states.has(wso_id):
		return false
	var pred_id: int = int(wso_states[wso_id].get("active_predator_id", 0))
	if pred_id <= 0:
		return false
	for p in active_projectiles:
		if int(p.get("id", 0)) == pred_id and int(p.get("type", -1)) == ProjectileType.WSO_PREDATOR:
			p["steer_pitch"] = clampf(pitch_in, -1.0, 1.0)
			p["steer_yaw"] = clampf(yaw_in, -1.0, 1.0)
			p["pred_boost"] = boost_in
			return true
	wso_states[wso_id]["active_predator_id"] = 0
	return false

func release_wso_predator(wso_id: int) -> void:
	if wso_states.has(wso_id):
		wso_states[wso_id]["active_predator_id"] = 0

static func get_primary_slot(plane_type: int) -> int:
	var arche: int = clampi(plane_type, 0, 5)
	return int(ARCHETYPE_CONFIGS[arche].get("primary_slot", WeaponSlot.GUNS))

static func primary_config(plane_type: int, slot: int) -> Dictionary:
	var cfg: Dictionary = ARCHETYPE_CONFIGS[clampi(plane_type, 0, 5)]
	return cfg.get("cannons", cfg.primary) if slot == WeaponSlot.CANNONS else cfg.get("guns", cfg.primary)

## Analytical quadratic lead pursuit solver (At^2 + Bt + C = 0)
static func calculate_lead_intercept(
	shooter_pos: Vector3,
	target_pos: Vector3,
	target_vel: Vector3,
	projectile_speed: float,
	projectile_gravity: float = 0.0
) -> Dictionary:
	var delta_pos := target_pos - shooter_pos
	var dist := delta_pos.length()

	if dist < 0.1 or projectile_speed <= 0.0:
		return {
			"aim_dir": delta_pos.normalized() if not delta_pos.is_zero_approx() else Vector3.FORWARD,
			"predicted_pos": target_pos,
			"time_to_hit": 0.0,
			"valid": false
		}

	var v_sq := target_vel.length_squared()
	var p_sq := projectile_speed * projectile_speed
	var A := v_sq - p_sq
	var B := 2.0 * delta_pos.dot(target_vel)
	var C := delta_pos.length_squared()

	var time_to_hit := 0.0
	var valid := false

	if absf(A) < 1e-4:
		if absf(B) > 1e-4:
			var t := -C / B
			if t > 0.0:
				time_to_hit = t
				valid = true
	else:
		var disc := B * B - 4.0 * A * C
		if disc >= 0.0:
			var sqrt_disc := sqrt(disc)
			var t1 := (-B - sqrt_disc) / (2.0 * A)
			var t2 := (-B + sqrt_disc) / (2.0 * A)

			if t1 > 0.0 and t2 > 0.0:
				time_to_hit = minf(t1, t2)
				valid = true
			elif t1 > 0.0:
				time_to_hit = t1
				valid = true
			elif t2 > 0.0:
				time_to_hit = t2
				valid = true

	if not valid:
		time_to_hit = dist / projectile_speed

	var predicted_pos := target_pos + target_vel * time_to_hit
	if projectile_gravity > 0.0:
		predicted_pos.y += 0.5 * projectile_gravity * time_to_hit * time_to_hit

	var aim_dir := (predicted_pos - shooter_pos).normalized()
	return {
		"aim_dir": aim_dir,
		"predicted_pos": predicted_pos,
		"time_to_hit": time_to_hit,
		"valid": valid
	}

## Finite-flight solution shared by the HUD and authoritative bot fire.
static func primary_intercept(muzzle: Vector3, aim: Vector3, velocity: Vector3, weapon: Dictionary) -> Dictionary:
	var lead := calculate_lead_intercept(muzzle, aim, velocity, weapon.speed)
	return lead if lead.valid and lead.time_to_hit <= weapon.lifetime else {}

func register_player(id: int, type: int) -> void:
	var arche: int = clampi(type, 0, 5)
	var cfg: Dictionary = ARCHETYPE_CONFIGS[arche]
	var max_chg: int = int(cfg.secondary.get("max_charges", 4 if cfg.secondary.type == WeaponType.ROCKET_POD or cfg.secondary.type == WeaponType.HEAVY_BOMB else 2))
	var pri_slot: int = get_primary_slot(arche)
	var mag_sz: int = int(cfg.get("mag_size", 100))
	var res_max: int = int(cfg.get("max_reserve_ammo", 400))
	var fl_max: int = int(cfg.get("max_flares", 4))
	var rl_dur: float = float(cfg.get("reload_duration", 2.2))
	var hull_bonus := REALISM_HULL_BONUS if realism_mode else 0.0
	combat_states[id] = {
		"id": id,
		"type": arche,
		"hp": cfg.hp + hull_bonus,
		"max_hp": cfg.max_hp + hull_bonus,
		"component_damage": {},
		"armor_reduction": cfg.armor_reduction,
		"is_stealth": cfg.is_stealth,
		"selected_weapon": pri_slot,
		"primary_slot": pri_slot,
		"gun_heat": 0.0,
		"is_overheated": false,
		"cool_delay_timer": 0.0,
		"primary_timer": 0.0,
		"secondary_cooldown": 0.0,
		"flare_cooldown": 0.0,
		"flare_active_timer": 0.0,
		"flare_burst_timer": 0.0,
		"last_flare_pos": Vector3.ZERO,
		"flare_charges": fl_max,
		"max_flare_charges": fl_max,
		"mag_ammo": mag_sz,
		"mag_size": mag_sz,
		"reserve_ammo": res_max,
		"max_reserve_ammo": res_max,
		"reload_timer": 0.0,
		"reload_duration": rl_dur,
		"missile_charges": max_chg,
		"max_missile_charges": max_chg,
		"missile_refill_timer": 10.0,
		"lock_state": LockState.NONE,
		"lock_target_id": 0,
		"lock_progress": 0.0,
		"occlusion_time": 0.0,
		"kills": 0,
		"deaths": 0,
		"assists": 0,
		"kill_streak": 0,
		"is_ace": false,
		"bounty_score": 0,
		"last_killer_id": 0,
		"time_since_damage": 99.0,
		"damage_dealt": 0.0,
		"recent_damagers": {},
		"is_raw_stick": false,
	}

func cycle_weapon(id: int, _direction: int = 1) -> int:
	if not combat_states.has(id):
		return WeaponSlot.GUNS
	var cs: Dictionary = combat_states[id]
	var pri_slot: int = get_primary_slot(int(cs.get("type", 0)))
	var cur: int = int(cs.get("selected_weapon", pri_slot))
	var next_slot: int = WeaponSlot.MISSILES if cur != WeaponSlot.MISSILES else pri_slot
	cs["selected_weapon"] = next_slot
	return next_slot

func select_weapon(id: int, slot: int) -> int:
	if not combat_states.has(id):
		return WeaponSlot.GUNS
	var cs: Dictionary = combat_states[id]
	var pri_slot: int = get_primary_slot(int(cs.get("type", 0)))
	var valid_slot: int = WeaponSlot.MISSILES if slot == WeaponSlot.MISSILES else pri_slot
	cs["selected_weapon"] = valid_slot
	return valid_slot

func start_reload(id: int) -> bool:
	if not realism_mode or not combat_states.has(id):
		return false
	var cs: Dictionary = combat_states[id]
	if float(cs.get("reload_timer", 0.0)) > 0.0:
		return false
	var mag: int = int(cs.get("mag_ammo", 0))
	var mag_sz: int = int(cs.get("mag_size", 100))
	var res: int = int(cs.get("reserve_ammo", 0))
	if mag >= mag_sz or res <= 0:
		return false
	cs["reload_timer"] = float(cs.get("reload_duration", 2.2))
	return true

func needs_rearm_or_repair(id: int, boost_level: float = 1.0) -> bool:
	if not combat_states.has(id):
		return false
	var cs: Dictionary = combat_states[id]
	if float(cs.get("hp", 100.0)) < float(cs.get("max_hp", 100.0)) - 0.5:
		return true
	if boost_level < 0.96:
		return true
	if realism_mode:
		if not cs.component_damage.is_empty():
			return true
		if int(cs.get("missile_charges", 0)) < int(cs.get("max_missile_charges", 2)):
			return true
		if int(cs.get("mag_ammo", 0)) < int(cs.get("mag_size", 100)):
			return true
		if int(cs.get("reserve_ammo", 0)) < int(cs.get("max_reserve_ammo", 400)):
			return true
		if int(cs.get("flare_charges", 0)) < int(cs.get("max_flare_charges", 4)):
			return true
		var wid: int = get_wso_for_pilot(id)
		if wid > 0 and wso_states.has(wid):
			var ws: Dictionary = wso_states[wid]
			if int(ws.get("agm_ammo", WSO_MAX_AGM)) < WSO_MAX_AGM or int(ws.get("a2a_ammo", WSO_MAX_A2A)) < WSO_MAX_A2A or int(ws.get("flares", WSO_MAX_FLARES)) < int(ws.get("max_flares", WSO_MAX_FLARES)):
				return true
	return false

func rearm_and_repair(id: int) -> void:
	if not combat_states.has(id):
		return
	var cs: Dictionary = combat_states[id]
	cs["hp"] = float(cs.get("max_hp", 100.0))
	cs["component_damage"] = {}
	cs["mag_ammo"] = int(cs.get("mag_size", 100))
	cs["reserve_ammo"] = int(cs.get("max_reserve_ammo", 400))
	cs["reload_timer"] = 0.0
	cs["missile_charges"] = int(cs.get("max_missile_charges", 2))
	cs["missile_refill_timer"] = 10.0
	cs["flare_charges"] = int(cs.get("max_flare_charges", 4))
	cs["gun_heat"] = 0.0
	cs["is_overheated"] = false
	cs["secondary_cooldown"] = 0.0
	cs["flare_cooldown"] = 0.0
	# Also restock any attached WSO crew member on runway rearm!
	var wid: int = get_wso_for_pilot(id)
	if wid > 0 and wso_states.has(wid):
		var ws: Dictionary = wso_states[wid]
		ws["agm_ammo"] = WSO_MAX_AGM
		ws["a2a_ammo"] = WSO_MAX_A2A
		ws["flares"] = int(ws.get("max_flares", WSO_MAX_FLARES))
		ws["agm_reload_timer"] = 0.0
		ws["a2a_reload_timer"] = 0.0
		ws["flare_recharge_timer"] = 0.0

func rearm_and_repair_step(id: int, frac: float, player_state: Dictionary = {}) -> void:
	# Progressive per-second airfield service so pilots can abort & scramble early if attacked
	if not combat_states.has(id):
		return
	var cs: Dictionary = combat_states[id]
	var max_h: float = float(cs.get("max_hp", 100.0))
	var cur_h: float = float(cs.get("hp", max_h))
	var new_h: float = minf(max_h, cur_h + max_h * frac)
	cs["hp"] = new_h
	if not player_state.is_empty():
		player_state["hp"] = new_h
	# Progressively heal damaged airframe components
	if cs.has("component_damage") and cs.component_damage is Dictionary:
		var wear: Dictionary = cs.component_damage
		for k in wear.keys():
			var nv: float = maxf(0.0, float(wear[k]) - frac * 1.25)
			if nv <= 0.01:
				wear.erase(k)
			else:
				wear[k] = nv
	# Progressively replenish magazine, reserve ammo, flares, and missiles
	var mag_sz: int = int(cs.get("mag_size", 100))
	cs["mag_ammo"] = mini(mag_sz, int(cs.get("mag_ammo", mag_sz)) + maxi(1, int(ceilf(float(mag_sz) * frac))))
	var res_max: int = int(cs.get("max_reserve_ammo", 400))
	cs["reserve_ammo"] = mini(res_max, int(cs.get("reserve_ammo", res_max)) + maxi(1, int(ceilf(float(res_max) * frac))))
	cs["reload_timer"] = 0.0
	var max_fl: int = int(cs.get("max_flare_charges", 4))
	if int(cs.get("flare_charges", max_fl)) < max_fl:
		cs["flare_charges"] = mini(max_fl, int(cs.get("flare_charges", 0)) + 1)
	var max_msl: int = int(cs.get("max_missile_charges", 2))
	if int(cs.get("missile_charges", max_msl)) < max_msl:
		cs["missile_charges"] = mini(max_msl, int(cs.get("missile_charges", 0)) + 1)
	cs["gun_heat"] = 0.0
	cs["is_overheated"] = false

func get_selected_weapon(id: int) -> int:
	if not combat_states.has(id):
		return WeaponSlot.GUNS
	return int(combat_states[id].get("selected_weapon", WeaponSlot.GUNS))

func unregister_player(id: int) -> void:
	combat_states.erase(id)
	var i := active_projectiles.size() - 1
	while i >= 0:
		if active_projectiles[i].get("owner_id", 0) == id:
			active_projectiles.remove_at(i)
		elif active_projectiles[i].get("target_id", 0) == id:
			active_projectiles[i].tracking_lost = true
		i -= 1

func get_state(id: int) -> Dictionary:
	return combat_states.get(id, {})

func has_serious_component_damage(id: int) -> bool:
	if realism_mode and combat_states.has(id):
		for severity in combat_states[id].component_damage.values():
			if severity >= SERIOUS_DAMAGE:
				return true
	return false

func update_gun_heat_and_cooldowns(id: int, delta: float, is_firing_primary: bool, weapon_slot: int = -1) -> Dictionary:
	if not combat_states.has(id):
		return {"can_fire": false, "heat": 0.0, "is_overheated": false}
	var cs: Dictionary = combat_states[id]
	var pri_slot: int = get_primary_slot(int(cs.get("type", 0)))
	var slot: int = weapon_slot if weapon_slot >= 0 else int(cs.get("selected_weapon", pri_slot))
	if slot != WeaponSlot.MISSILES:
		slot = pri_slot
	var arche_cfg: Dictionary = ARCHETYPE_CONFIGS[cs.type]
	var cfg := primary_config(cs.type, slot)
	
	cs["time_since_damage"] = float(cs.get("time_since_damage", 99.0)) + delta
	var overdrive_mul: float = 1.45 if (not realism_mode and bool(cs.get("is_ace", false))) else 1.0
	cs.primary_timer = maxf(0.0, cs.primary_timer - delta)
	cs.secondary_cooldown = maxf(0.0, cs.secondary_cooldown - delta * overdrive_mul)
	cs.flare_cooldown = maxf(0.0, cs.flare_cooldown - delta)

	# Realism TDM: magazine + reserve ammo + manual/auto reload, NO gun overheat & NO missile auto-refill
	if realism_mode:
		cs.gun_heat = 0.0
		cs.is_overheated = false
		var rl: float = float(cs.get("reload_timer", 0.0))
		if rl > 0.0:
			rl = maxf(0.0, rl - delta)
			cs["reload_timer"] = rl
			if rl <= 0.0:
				var mag_sz: int = int(cs.get("mag_size", 100))
				var cur_mag: int = int(cs.get("mag_ammo", 0))
				var cur_res: int = int(cs.get("reserve_ammo", 0))
				var need: int = maxi(0, mag_sz - cur_mag)
				var load_amt: int = mini(need, cur_res)
				cs["mag_ammo"] = cur_mag + load_amt
				cs["reserve_ammo"] = cur_res - load_amt
		if slot == WeaponSlot.MISSILES:
			var missile_ready: bool = cs.secondary_cooldown <= 0.0 and int(cs.get("missile_charges", 0)) > 0
			return {
				"can_fire": false,
				"heat": 0.0,
				"is_overheated": false,
				"secondary_ready": missile_ready,
				"charges": int(cs.get("missile_charges", 0)),
				"refill_timer": 0.0,
				"mag_ammo": int(cs.get("mag_ammo", 0)),
				"reserve_ammo": int(cs.get("reserve_ammo", 0)),
				"reload_timer": float(cs.get("reload_timer", 0.0)),
			}
		var cur_m: int = int(cs.get("mag_ammo", 0))
		var cur_r: int = int(cs.get("reserve_ammo", 0))
		if float(cs.get("reload_timer", 0.0)) > 0.0:
			return {"can_fire": false, "heat": 0.0, "is_overheated": false, "mag_ammo": cur_m, "reserve_ammo": cur_r, "reload_timer": float(cs.get("reload_timer", 0.0))}
		if is_firing_primary:
			if cur_m <= 0:
				if cur_r > 0:
					cs["reload_timer"] = float(cs.get("reload_duration", 2.2))
				return {"can_fire": false, "heat": 0.0, "is_overheated": false, "mag_ammo": cur_m, "reserve_ammo": cur_r, "reload_timer": float(cs.get("reload_timer", 0.0))}
			if cs.primary_timer <= 0.0:
				cur_m -= 1
				cs["mag_ammo"] = cur_m
				cs.primary_timer = 1.0 / cfg.fire_rate
				if cur_m <= 0 and cur_r > 0:
					cs["reload_timer"] = float(cs.get("reload_duration", 2.2))
				return {"can_fire": true, "heat": 0.0, "is_overheated": false, "mag_ammo": cur_m, "reserve_ammo": cur_r, "reload_timer": float(cs.get("reload_timer", 0.0))}
		return {"can_fire": false, "heat": 0.0, "is_overheated": false, "mag_ammo": cur_m, "reserve_ammo": cur_r, "reload_timer": 0.0}
	
	# Arcade modes: Missile charge replenishment (+1 charge every 10s up to max)
	var max_m_chg: int = int(cs.get("max_missile_charges", 2))
	var cur_m_chg: int = int(cs.get("missile_charges", max_m_chg))
	if cur_m_chg < max_m_chg:
		var rfl: float = float(cs.get("missile_refill_timer", 10.0)) - delta * overdrive_mul
		if rfl <= 0.0:
			cs["missile_charges"] = cur_m_chg + 1
			cs["missile_refill_timer"] = 10.0
		else:
			cs["missile_refill_timer"] = rfl
	else:
		cs["missile_refill_timer"] = 10.0
	
	if slot == WeaponSlot.MISSILES:
		var sec_type: int = arche_cfg.secondary.type
		var missile_ready: bool = cs.secondary_cooldown <= 0.0
		if sec_type == WeaponType.HEAT_SEEKER or sec_type == WeaponType.RADAR_MISSILE:
			missile_ready = missile_ready and (int(cs.get("missile_charges", 2)) > 0)
		if cs.is_overheated:
			cs.gun_heat = maxf(0.0, cs.gun_heat - arche_cfg.primary.cooling_rate * delta)
			if cs.gun_heat <= 0.001:
				cs.gun_heat = 0.0
				cs.is_overheated = false
		else:
			cs.gun_heat = maxf(0.0, cs.gun_heat - arche_cfg.primary.cooling_rate * delta)
		return {
			"can_fire": false,
			"heat": cs.gun_heat,
			"is_overheated": cs.is_overheated,
			"secondary_ready": missile_ready,
			"charges": int(cs.get("missile_charges", 2)),
			"refill_timer": float(cs.get("missile_refill_timer", 10.0))
		}

	if cs.is_overheated:
		cs.gun_heat = maxf(0.0, cs.gun_heat - cfg.cooling_rate * delta)
		if cs.gun_heat <= 0.001:
			cs.gun_heat = 0.0
			cs.is_overheated = false
		return {"can_fire": false, "heat": cs.gun_heat, "is_overheated": cs.is_overheated}
	else:
		if is_firing_primary:
			if cs.primary_timer <= 0.0:
				cs.gun_heat += cfg.heat_per_shot
				cs.primary_timer = 1.0 / cfg.fire_rate
				cs.cool_delay_timer = cfg.cool_delay
				if cs.gun_heat >= 100.0:
					cs.gun_heat = 100.0
					cs.is_overheated = true
				return {"can_fire": true, "heat": cs.gun_heat, "is_overheated": cs.is_overheated}
			else:
				return {"can_fire": false, "heat": cs.gun_heat, "is_overheated": false}
		else:
			if cs.cool_delay_timer > 0.0:
				cs.cool_delay_timer = maxf(0.0, cs.cool_delay_timer - delta)
			else:
				cs.gun_heat = maxf(0.0, cs.gun_heat - cfg.cooling_rate * delta)
			return {"can_fire": false, "heat": cs.gun_heat, "is_overheated": false}

static func is_below_hard_deck(target_pos: Vector3, space_state: PhysicsDirectSpaceState3D, hard_deck_agl: float = RADAR_HARD_DECK_AGL, floor_y: float = 0.0) -> bool:
	if target_pos.y <= floor_y + hard_deck_agl:
		return true
	if space_state:
		var q := PhysicsRayQueryParameters3D.create(target_pos, target_pos - Vector3(0.0, hard_deck_agl, 0.0))
		q.collision_mask = 1
		if not space_state.intersect_ray(q).is_empty():
			return true
	return false

func _is_friendly(a_id: int, b_id: int, all_players: Dictionary) -> bool:
	if a_id <= 0 or b_id <= 0 or a_id == b_id:
		return false
	# Pilot & their WSO are always friendly to each other
	if wso_states.has(a_id) and int(wso_states[a_id].get("pilot_id", 0)) == b_id:
		return true
	if wso_states.has(b_id) and int(wso_states[b_id].get("pilot_id", 0)) == a_id:
		return true
	var a_eff: int = int(wso_states[a_id].get("pilot_id", a_id)) if wso_states.has(a_id) else a_id
	var b_eff: int = int(wso_states[b_id].get("pilot_id", b_id)) if wso_states.has(b_id) else b_id
	if a_eff == b_eff:
		return true
	var a_team: int = int(all_players.get(a_eff, {}).get("team", combat_states.get(a_eff, {}).get("team", wso_states.get(a_id, {}).get("team", 0))))
	var b_team: int = int(all_players.get(b_eff, {}).get("team", combat_states.get(b_eff, {}).get("team", wso_states.get(b_id, {}).get("team", 0))))
	return a_team > 0 and a_team == b_team

func update_heat_seeker_lock(shooter_id: int, shooter_pos: Vector3, shooter_fwd: Vector3, all_players: Dictionary, space_state: PhysicsDirectSpaceState3D, delta: float) -> Dictionary:
	if not combat_states.has(shooter_id):
		return {"lock_state": LockState.NONE, "target_id": 0, "progress": 0.0}
	var cs: Dictionary = combat_states[shooter_id]
	var arche: int = cs.type
	var sec_cfg: Dictionary = ARCHETYPE_CONFIGS[arche].secondary
	var is_radar: bool = (sec_cfg.type == WeaponType.RADAR_MISSILE)
	if sec_cfg.type != WeaponType.HEAT_SEEKER and not is_radar:
		return {"lock_state": LockState.NONE, "target_id": 0, "progress": 0.0}
	
	var max_range: float = sec_cfg.lock_range
	var max_cone_rad: float = deg_to_rad(sec_cfg.lock_cone_deg)
	var hard_deck_agl: float = float(sec_cfg.get("hard_deck_agl", RADAR_HARD_DECK_AGL))
	var fwd_norm: Vector3 = shooter_fwd.normalized()
	
	if not is_radar:
		# Heat-seekers (passive IR) do not require a lock-on countdown; immediately report when a valid
		# heat target is within seeker range & cone with clear LOS.
		var best_ir_id := 0
		var best_ir_angle := max_cone_rad
		for other_id in all_players:
			if other_id == shooter_id or _is_friendly(shooter_id, other_id, all_players):
				continue
			var p_ir: Dictionary = all_players[other_id]
			var c_ir: Dictionary = combat_states.get(other_id, {})
			var is_stealth_ir: bool = bool(c_ir.get("is_stealth", false)) or int(p_ir.get("type", c_ir.get("type", 0))) == int(Archetype.STEALTH_BOMBER)
			var is_flaring_ir: bool = float(c_ir.get("flare_active_timer", 0.0)) > 0.0
			if p_ir.get("destroyed", false) or is_stealth_ir or is_flaring_ir:
				continue
			var pos_ir: Vector3 = p_ir.node.global_position if (p_ir.has("node") and is_instance_valid(p_ir.node)) else p_ir.get("p", Vector3.ZERO)
			var to_ir: Vector3 = pos_ir - shooter_pos
			var dist_ir: float = to_ir.length()
			if dist_ir < 0.1 or dist_ir > max_range:
				continue
			var dir_ir: Vector3 = to_ir / dist_ir
			var angle_ir: float = acos(clampf(fwd_norm.dot(dir_ir), -1.0, 1.0))
			if angle_ir <= best_ir_angle:
				if space_state:
					var q_ir := PhysicsRayQueryParameters3D.create(shooter_pos, pos_ir)
					q_ir.collision_mask = 1
					if not space_state.intersect_ray(q_ir).is_empty():
						continue
				best_ir_angle = angle_ir
				best_ir_id = other_id
		cs.occlusion_time = 0.0
		if best_ir_id > 0:
			cs.lock_target_id = best_ir_id
			cs.lock_progress = 1.0
			cs.lock_state = LockState.LOCKED
		else:
			cs.lock_target_id = 0
			cs.lock_progress = 0.0
			cs.lock_state = LockState.NONE
		return {"lock_state": cs.lock_state, "target_id": cs.lock_target_id, "progress": cs.lock_progress, "occlusion": 0.0}

	# Radar missile: full lock acquisition with hard deck & LOS occlusion
	# Determine if current target is still valid
	var current_target_id: int = cs.lock_target_id
	var has_valid_current := false
	var target_pos := Vector3.ZERO
	
	if current_target_id > 0 and all_players.has(current_target_id) and not _is_friendly(shooter_id, current_target_id, all_players):
		var p_cur: Dictionary = all_players[current_target_id]
		var c_cur: Dictionary = combat_states.get(current_target_id, {})
		var is_stealth_cur: bool = bool(c_cur.get("is_stealth", false)) or int(p_cur.get("type", c_cur.get("type", 0))) == int(Archetype.STEALTH_BOMBER)
		var is_flaring_cur: bool = float(c_cur.get("flare_active_timer", 0.0)) > 0.0
		if not p_cur.get("destroyed", false) and not is_stealth_cur and not is_flaring_cur:
			var pos_cur: Vector3 = p_cur.node.global_position if (p_cur.has("node") and is_instance_valid(p_cur.node)) else p_cur.get("p", Vector3.ZERO)
			var below_deck_cur: bool = is_radar and is_below_hard_deck(pos_cur, space_state, hard_deck_agl, sea_level_y)
			if not below_deck_cur:
				var to_cur: Vector3 = pos_cur - shooter_pos
				var dist_cur: float = to_cur.length()
				if dist_cur > 0.1 and dist_cur <= max_range:
					var dir_cur: Vector3 = to_cur / dist_cur
					if acos(clampf(fwd_norm.dot(dir_cur), -1.0, 1.0)) <= max_cone_rad:
						has_valid_current = true
						target_pos = pos_cur
	
	if has_valid_current:
		# Check occlusion for existing target
		var occluded := false
		if space_state:
			var query := PhysicsRayQueryParameters3D.create(shooter_pos, target_pos)
			query.collision_mask = 1 # Static geometry
			var hit := space_state.intersect_ray(query)
			if not hit.is_empty():
				occluded = true
		
		if occluded:
			cs.occlusion_time += delta
			if cs.occlusion_time > sec_cfg.occlusion_break_time:
				# Trench break!
				cs.lock_state = LockState.NONE
				cs.lock_progress = 0.0
				cs.lock_target_id = 0
				cs.occlusion_time = 0.0
		else:
			cs.occlusion_time = 0.0
			if cs.lock_state == LockState.ACQUIRING:
				var lock_mult: float = 1.0
				var wso_id: int = get_wso_for_pilot(shooter_id)
				if wso_id > 0:
					var ws_l: Dictionary = wso_states[wso_id]
					if bool(ws_l.get("designate_active", false)) and int(ws_l.get("designate_target_id", 0)) == current_target_id:
						lock_mult = WSO_LASER_LOCK_MULT
				cs.lock_progress += (delta * lock_mult) / sec_cfg.lock_acquisition_time
				if cs.lock_progress >= 1.0:
					cs.lock_progress = 1.0
					cs.lock_state = LockState.LOCKED
	else:
		# Find best candidate in cone with clear LOS
		var best_id := 0
		var best_angle := max_cone_rad
		for other_id in all_players:
			if other_id == shooter_id or _is_friendly(shooter_id, other_id, all_players):
				continue
			var p_other: Dictionary = all_players[other_id]
			var c_other: Dictionary = combat_states.get(other_id, {})
			var is_stealth_other: bool = bool(c_other.get("is_stealth", false)) or int(p_other.get("type", c_other.get("type", 0))) == int(Archetype.STEALTH_BOMBER)
			var is_flaring_other: bool = float(c_other.get("flare_active_timer", 0.0)) > 0.0
			if p_other.get("destroyed", false) or is_stealth_other or is_flaring_other:
				continue
			var pos_other: Vector3 = p_other.node.global_position if (p_other.has("node") and is_instance_valid(p_other.node)) else p_other.get("p", Vector3.ZERO)
			if is_radar and is_below_hard_deck(pos_other, space_state, hard_deck_agl, sea_level_y):
				continue
			var to_other: Vector3 = pos_other - shooter_pos
			var dist_other: float = to_other.length()
			if dist_other < 0.1 or dist_other > max_range:
				continue
			var dir_other: Vector3 = to_other / dist_other
			var angle: float = acos(clampf(fwd_norm.dot(dir_other), -1.0, 1.0))
			if angle <= best_angle:
				# Candidate must have clear LOS to begin acquisition
				if space_state:
					var q := PhysicsRayQueryParameters3D.create(shooter_pos, pos_other)
					q.collision_mask = 1
					var hit := space_state.intersect_ray(q)
					if not hit.is_empty():
						continue
				best_angle = angle
				best_id = other_id
		
		if best_id > 0:
			cs.lock_target_id = best_id
			cs.lock_progress = 0.0
			cs.occlusion_time = 0.0
			cs.lock_state = LockState.ACQUIRING
		else:
			cs.lock_target_id = 0
			cs.lock_progress = 0.0
			cs.occlusion_time = 0.0
			cs.lock_state = LockState.NONE
	
	return {"lock_state": cs.lock_state, "target_id": cs.lock_target_id, "progress": cs.lock_progress, "occlusion": cs.occlusion_time}

func fire_primary(shooter_id: int, muzzle_pos: Vector3, forward: Vector3, is_raw_stick: bool, all_players: Dictionary, space_state: PhysicsDirectSpaceState3D, weapon_slot: int = -1, rewind_sec: float = 0.0) -> Dictionary:
	if not combat_states.has(shooter_id):
		return {"success": false}
	var cs: Dictionary = combat_states[shooter_id]
	if cs.is_overheated:
		return {"success": false, "reason": "overheated"}
	
	var slot: int = weapon_slot if weapon_slot >= 0 else int(cs.get("selected_weapon", WeaponSlot.GUNS))
	if slot == WeaponSlot.MISSILES:
		return {"success": false, "reason": "wrong_slot"}
	var primary_cfg := primary_config(cs.type, slot)
	var fire_dir := forward.normalized()
	
	# Arcade assistance pulls toward current position, not the ballistic intercept.
	if is_raw_stick and not realism_mode:
		var candidate_targets: Array = []
		for pid in all_players:
			if pid != shooter_id and not all_players[pid].get("destroyed", false) and not _is_friendly(shooter_id, pid, all_players):
				candidate_targets.append(all_players[pid])
		var best_target_pos: Vector3 = MouseAim.find_best_auto_gimbal_target(muzzle_pos, forward, candidate_targets, 1200.0, 60.0)
		if best_target_pos != Vector3.ZERO:
			fire_dir = MouseAim.compute_auto_gimbal_dir(muzzle_pos, forward, best_target_pos, true, 2.5)
	
	# Raycast bullet sweep
	var bullet_range: float = primary_cfg.speed * primary_cfg.lifetime
	var bullet_end := muzzle_pos + fire_dir * bullet_range
	var hit_pos := bullet_end
	var building_hit_dist := bullet_range
	
	if not realism_mode and space_state:
		var q := PhysicsRayQueryParameters3D.create(muzzle_pos, bullet_end)
		q.collision_mask = 1
		var hit := space_state.intersect_ray(q)
		if not hit.is_empty():
			hit_pos = hit.position
			building_hit_dist = muzzle_pos.distance_to(hit_pos)
	
	# Plane hit registration against candidate enemy planes in all_players
	var hit_player_id: int = 0
	var min_hit_dist: float = building_hit_dist
	var hitscan_radius: float = 4.5 if rewind_sec > 0.0 else 3.5

	# Realism rounds resolve only on the flight sweep, never on the launch ray.
	for pid in ([] if realism_mode else all_players.keys()):
		if pid == shooter_id or _is_friendly(shooter_id, pid, all_players):
			continue
		var target: Dictionary = all_players[pid]
		if target.get("destroyed", false):
			continue
		var target_pos: Vector3 = _pose_at_rewind(target, rewind_sec).origin
		
		# Project target onto bullet ray
		var to_target: Vector3 = target_pos - muzzle_pos
		var t: float = to_target.dot(fire_dir)
		if t >= 0.0 and t <= min_hit_dist:
			var closest_pt: Vector3 = muzzle_pos + fire_dir * t
			var dist: float = target_pos.distance_to(closest_pt)
			if dist <= hitscan_radius:
				min_hit_dist = t
				hit_player_id = pid
				hit_pos = closest_pt
	
	var actual_damage: float = 0.0
	var killed := false
	var killer_id := 0
	var assist_ids: Array[int] = []
	if hit_player_id > 0:
		var dmg_res: Dictionary = apply_damage(hit_player_id, primary_cfg.damage, all_players, shooter_id)
		actual_damage = dmg_res.actual_damage
		killed = bool(dmg_res.get("killed", false))
		killer_id = int(dmg_res.get("killer_id", 0))
		assist_ids = dmg_res.get("assist_ids", [])
	
	# Spawn visible projectile for tracers and client visualization
	var is_cannon: bool = (slot == WeaponSlot.CANNONS)
	var proj_id := _next_proj_id
	_next_proj_id += 1
	var max_life: float = primary_cfg.lifetime
	if hit_pos != bullet_end:
		max_life = clampf(muzzle_pos.distance_to(hit_pos) / primary_cfg.speed, 0.04, primary_cfg.lifetime)
	active_projectiles.append({
		"id": proj_id,
		"type": ProjectileType.BULLET,
		"is_cannon": is_cannon,
		"owner_id": shooter_id,
		"position": muzzle_pos,
		"prev_position": muzzle_pos,
		"velocity": fire_dir * primary_cfg.speed,
		"speed": primary_cfg.speed,
		"damage": primary_cfg.damage,
		"already_hit": (hit_player_id > 0),
		"rewind_sec": rewind_sec,
		"lifetime": 0.0,
		"max_lifetime": max_life,
	})
	
	return {
		"success": true,
		"direction": fire_dir,
		"heat": cs.gun_heat,
		"overheated": cs.is_overheated,
		"hit_pos": hit_pos,
		"hit_player_id": hit_player_id,
		"damage": primary_cfg.damage,
		"actual_damage": actual_damage,
		"killed": killed,
		"killer_id": killer_id,
		"assist_ids": assist_ids,
		"is_cannon": is_cannon,
		"proj_id": proj_id
	}

func fire_secondary(shooter_id: int, origin: Vector3, forward: Vector3, shooter_vel: Vector3, all_players: Dictionary) -> Dictionary:
	if not combat_states.has(shooter_id):
		return {"success": false}
	var cs: Dictionary = combat_states[shooter_id]
	if cs.secondary_cooldown > 0.0:
		return {"success": false, "reason": "cooldown"}
	
	var sec_cfg: Dictionary = ARCHETYPE_CONFIGS[cs.type].secondary
	if sec_cfg.type == WeaponType.HEAT_SEEKER or sec_cfg.type == WeaponType.RADAR_MISSILE:
		if int(cs.get("missile_charges", 2)) <= 0:
			return {"success": false, "reason": "no_charges"}
		var is_radar_wpn: bool = (sec_cfg.type == WeaponType.RADAR_MISSILE)
		if is_radar_wpn and (cs.lock_state != LockState.LOCKED or cs.lock_target_id == 0):
			return {"success": false, "reason": "not_locked"}
		var init_target_id: int = cs.lock_target_id if (is_radar_wpn or cs.lock_state == LockState.LOCKED) else 0
		var proj_id := _next_proj_id
		_next_proj_id += 1
		active_projectiles.append({
			"id": proj_id,
			"type": ProjectileType.RADAR_MISSILE if is_radar_wpn else ProjectileType.HEAT_SEEKER_MISSILE,
			"owner_id": shooter_id,
			"position": origin,
			"prev_position": origin,
			"velocity": shooter_vel + forward.normalized() * 60.0,
			"speed": sec_cfg.speed,
			"turn_rate": deg_to_rad(sec_cfg.turn_rate_deg),
			"target_id": init_target_id,
			"damage": sec_cfg.damage,
			"proximity_radius": sec_cfg.proximity_radius,
			"hard_deck_agl": float(sec_cfg.get("hard_deck_agl", RADAR_HARD_DECK_AGL)),
			"seeker_range": float(sec_cfg.get("lock_range", 2000.0)),
			"seeker_cone_rad": deg_to_rad(float(sec_cfg.get("lock_cone_deg", 25.0))),
			"lifetime": 0.0,
			"max_lifetime": sec_cfg.lifetime,
			"occlusion_timer": 0.0,
			"tracking_lost": false,
			"decoyed": false,
			"decoy_target_pos": Vector3.ZERO,
		})
		cs["missile_charges"] = int(cs.get("missile_charges", 2)) - 1
		cs.secondary_cooldown = 1.5 # 1.5s launch debounce spacing between missiles
		# Multiple missiles can be fired on the same lock without re-acquiring
		return {"success": true, "type": sec_cfg.type, "proj_id": proj_id}
		
	elif sec_cfg.type == WeaponType.ROCKET_POD:
		if realism_mode:
			if int(cs.get("missile_charges", 0)) <= 0:
				return {"success": false, "reason": "no_charges"}
			cs["missile_charges"] = int(cs.get("missile_charges", 0)) - 1
		var proj_ids := []
		for r in sec_cfg.salvo_count:
			var proj_id := _next_proj_id
			_next_proj_id += 1
			proj_ids.append(proj_id)
			var spread := Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), 0.0)
			active_projectiles.append({
				"id": proj_id,
				"type": ProjectileType.DUMB_ROCKET,
				"owner_id": shooter_id,
				"position": origin + spread,
				"prev_position": origin + spread,
				"velocity": shooter_vel + forward.normalized() * sec_cfg.speed,
				"gravity": sec_cfg.gravity,
				"direct_damage": sec_cfg.direct_damage,
				"splash_inner": sec_cfg.splash_inner_radius,
				"splash_outer": sec_cfg.splash_outer_radius,
				"splash_damage": sec_cfg.splash_damage,
				"lifetime": 0.0,
				"max_lifetime": sec_cfg.lifetime,
			})
		cs.secondary_cooldown = sec_cfg.cooldown
		return {"success": true, "type": WeaponType.ROCKET_POD, "proj_ids": proj_ids}
		
	elif sec_cfg.type == WeaponType.HEAVY_BOMB:
		if realism_mode:
			if int(cs.get("missile_charges", 0)) <= 0:
				return {"success": false, "reason": "no_charges"}
			cs["missile_charges"] = int(cs.get("missile_charges", 0)) - 1
		var proj_id := _next_proj_id
		_next_proj_id += 1
		active_projectiles.append({
			"id": proj_id,
			"type": ProjectileType.BOMB,
			"owner_id": shooter_id,
			"position": origin,
			"prev_position": origin,
			"velocity": Vector3(shooter_vel.x, -sec_cfg.initial_down_speed, shooter_vel.z),
			"gravity": sec_cfg.gravity,
			"drag": sec_cfg.drag,
			"direct_damage": sec_cfg.direct_damage,
			"splash_inner": sec_cfg.splash_inner_radius,
			"splash_outer": sec_cfg.splash_outer_radius,
			"splash_damage": sec_cfg.splash_damage,
			"lifetime": 0.0,
			"max_lifetime": sec_cfg.lifetime,
		})
		cs.secondary_cooldown = 1.5 if realism_mode else sec_cfg.cooldown
		return {"success": true, "type": WeaponType.HEAVY_BOMB, "proj_id": proj_id}
		
	return {"success": false}

func fire_active_weapon(shooter_id: int, muzzle_pos: Vector3, forward: Vector3, shooter_vel: Vector3, is_raw_stick: bool, all_players: Dictionary, space_state: PhysicsDirectSpaceState3D) -> Dictionary:
	if not combat_states.has(shooter_id):
		return {"success": false}
	var cs: Dictionary = combat_states[shooter_id]
	var slot: int = int(cs.get("selected_weapon", WeaponSlot.GUNS))
	if slot == WeaponSlot.MISSILES:
		return fire_secondary(shooter_id, muzzle_pos, forward, shooter_vel, all_players)
	else:
		return fire_primary(shooter_id, muzzle_pos, forward, is_raw_stick, all_players, space_state, slot)

func _find_nearest_live_flare(owner_id: int, from_pos: Vector3, preferred_id: int = 0) -> Dictionary:
	var best: Dictionary = {}
	var best_d_sq := INF
	for proj in active_projectiles:
		if int(proj.get("type", -1)) == ProjectileType.FLARE and int(proj.get("owner_id", 0)) == owner_id:
			if preferred_id > 0 and int(proj.get("id", 0)) == preferred_id:
				return proj
			var d_sq: float = from_pos.distance_squared_to(Vector3(proj.get("position", Vector3.ZERO)))
			if d_sq < best_d_sq:
				best_d_sq = d_sq
				best = proj
	return best

# Per-aircraft rear ventral flare dispenser bay offsets in local aircraft space (+Z = tail, -Y = belly)
const FLARE_DISPENSERS := {
	0: {"offset": Vector3(0.0, -0.34, 1.55), "half_x": 0.32}, # F-16 ALE-40/47 rear ventral
	1: {"offset": Vector3(0.0, -0.36, 1.65), "half_x": 0.42}, # F/A-18F ALE-47 belly pods
	2: {"offset": Vector3(0.0, -0.30, 1.45), "half_x": 0.34}, # Gripen BOP-C rear wing-root
	3: {"offset": Vector3(0.0, -0.24, 2.05), "half_x": 0.38}, # Su-35 UV-30M rear tailboom
	4: {"offset": Vector3(0.0, -0.36, 1.95), "half_x": 0.46}, # MiG-25 rear ventral bays
	5: {"offset": Vector3(0.0, -0.34, 1.65), "half_x": 0.34}, # J-10 rear ventral dispensers
}

func _spawn_flare_burst(player_id: int, plane_pos: Vector3, plane_basis: Basis, plane_vel: Vector3) -> void:
	if not combat_states.has(player_id):
		return
	var cs: Dictionary = combat_states[player_id]
	var util_cfg: Dictionary = ARCHETYPE_CONFIGS[cs.type].utility
	var disp: Dictionary = FLARE_DISPENSERS.get(int(cs.type), FLARE_DISPENSERS[0])
	var disp_offset: Vector3 = disp.offset
	var disp_half_x: float = float(disp.half_x)
	var flare_origin: Vector3 = plane_pos + plane_basis * disp_offset
	cs["last_flare_pos"] = flare_origin

	# Eject dramatic angel-wing flare bursts from rear dispenser bays outward/backward so they separate immediately even in a dive
	var burst_count: int = maxi(4, int(util_cfg.get("count", 4)))
	var first_flare_id: int = 0
	for f in burst_count:
		var proj_id := _next_proj_id
		_next_proj_id += 1
		if first_flare_id == 0:
			first_flare_id = proj_id
		var side: float = -1.0 if (f % 2 == 0) else 1.0
		var tier: float = 1.0 if (f < 2) else 0.72
		var eject_lat: Vector3 = plane_basis.x * (side * randf_range(45.0, 65.0) * tier)
		var eject_up: Vector3 = plane_basis.y * randf_range(10.0, 22.0)
		var eject_back: Vector3 = plane_basis.z * randf_range(16.0, 26.0)
		var jitter := Vector3(randf_range(-2.0, 2.0), randf_range(-1.5, 1.5), randf_range(-2.0, 2.0))
		var spawn_pos: Vector3 = flare_origin + plane_basis.x * (side * (disp_half_x + 0.14 * float(f / 2))) + jitter * 0.12
		active_projectiles.append({
			"id": proj_id,
			"type": ProjectileType.FLARE,
			"owner_id": player_id,
			"position": spawn_pos,
			"prev_position": spawn_pos,
			"velocity": plane_vel * 0.45 + eject_lat + eject_up + eject_back + jitter,
			"lifetime": 0.0,
			"max_lifetime": maxf(4.2, float(util_cfg.get("duration", 4.2))),
		})

	# Redirect all incoming guided missiles (heat-seekers and radar missiles) targeting this player onto the live moving flares/chaff
	for p in active_projectiles:
		if (p.type == ProjectileType.HEAT_SEEKER_MISSILE or p.type == ProjectileType.RADAR_MISSILE or p.type == ProjectileType.WSO_A2A_MISSILE or p.type == ProjectileType.LASER_AGM) and p.target_id == player_id and not p.decoyed:
			p.decoyed = true
			p["decoy_flare_owner_id"] = player_id
			p["decoy_flare_id"] = first_flare_id
			p.decoy_target_pos = flare_origin

	# Break active locks targeting this player
	for other_id in combat_states:
		if combat_states[other_id].lock_target_id == player_id:
			combat_states[other_id].lock_state = LockState.NONE
			combat_states[other_id].lock_progress = 0.0
			combat_states[other_id].lock_target_id = 0

func deploy_flares(player_id: int, plane_pos: Vector3, plane_basis: Basis, plane_vel: Vector3) -> bool:
	if not combat_states.has(player_id):
		return false
	var cs: Dictionary = combat_states[player_id]
	if cs.flare_cooldown > 0.0:
		return false
	if realism_mode:
		if int(cs.get("flare_charges", 0)) <= 0:
			return false
		cs["flare_charges"] = int(cs.get("flare_charges", 0)) - 1

	var util_cfg: Dictionary = ARCHETYPE_CONFIGS[cs.type].utility
	cs.flare_cooldown = 1.5 if realism_mode else util_cfg.cooldown
	cs["flare_active_timer"] = FLARE_SALVO_DURATION
	cs["flare_burst_timer"] = FLARE_BURST_INTERVAL
	_spawn_flare_burst(player_id, plane_pos, plane_basis, plane_vel)
	return true

func update_active_flares(player_id: int, plane_pos: Vector3, plane_basis: Basis, plane_vel: Vector3, delta: float) -> bool:
	if not combat_states.has(player_id):
		return false
	var cs: Dictionary = combat_states[player_id]
	var rem: float = float(cs.get("flare_active_timer", 0.0))
	if rem <= 0.0:
		return false
	rem = maxf(0.0, rem - delta)
	cs["flare_active_timer"] = rem

	# Continuously prevent locks and decoy any guided missiles targeting this plane during the 4s countermeasure salvo
	var disp_u: Dictionary = FLARE_DISPENSERS.get(int(cs.type), FLARE_DISPENSERS[0])
	var decoy_pt: Vector3 = cs.get("last_flare_pos", plane_pos + plane_basis * Vector3(disp_u.offset))
	for p in active_projectiles:
		if (p.type == ProjectileType.HEAT_SEEKER_MISSILE or p.type == ProjectileType.RADAR_MISSILE or p.type == ProjectileType.WSO_A2A_MISSILE or p.type == ProjectileType.LASER_AGM) and p.target_id == player_id and not p.decoyed:
			p.decoyed = true
			p["decoy_flare_owner_id"] = player_id
			var live_fl := _find_nearest_live_flare(player_id, p.position)
			p["decoy_flare_id"] = int(live_fl.get("id", 0))
			p.decoy_target_pos = live_fl.get("position", decoy_pt)
	for other_id in combat_states:
		if combat_states[other_id].lock_target_id == player_id:
			combat_states[other_id].lock_state = LockState.NONE
			combat_states[other_id].lock_progress = 0.0
			combat_states[other_id].lock_target_id = 0

	var popped := false
	if rem > 0.0:
		var bt: float = float(cs.get("flare_burst_timer", FLARE_BURST_INTERVAL)) - delta
		if bt <= 0.0:
			bt += FLARE_BURST_INTERVAL
			_spawn_flare_burst(player_id, plane_pos, plane_basis, plane_vel)
			popped = true
		cs["flare_burst_timer"] = bt
	return popped

static func predict_bomb_impact(origin: Vector3, plane_vel: Vector3, space_state: PhysicsDirectSpaceState3D, floor_y: float = 0.0, plane_type: int = Archetype.STEALTH_BOMBER) -> Dictionary:
	var cfg: Dictionary = ARCHETYPE_CONFIGS.get(clampi(plane_type, 0, 5), ARCHETYPE_CONFIGS[Archetype.STEALTH_BOMBER]).secondary
	var grav: float = float(cfg.get("gravity", 16.0))
	var drag: float = float(cfg.get("drag", 0.05))
	var init_dn: float = float(cfg.get("initial_down_speed", 4.0))
	var outer_r: float = float(cfg.get("splash_outer_radius", 65.0))
	var pos: Vector3 = origin
	var vel: Vector3 = Vector3(plane_vel.x, -init_dn, plane_vel.z)
	var step_dt: float = 0.08
	var t: float = 0.0
	for _i in 350: # up to 28 seconds of fall
		var prev_pos: Vector3 = pos
		vel.y -= grav * step_dt
		vel.x -= vel.x * drag * step_dt
		vel.z -= vel.z * drag * step_dt
		pos += vel * step_dt
		t += step_dt
		if space_state:
			var q := PhysicsRayQueryParameters3D.create(prev_pos, pos)
			q.collision_mask = 1
			var hit := space_state.intersect_ray(q)
			if not hit.is_empty():
				return {"hit": true, "pos": Vector3(hit.position), "normal": Vector3(hit.normal), "tti": t, "radius": outer_r}
		if pos.y <= floor_y:
			var frac: float = clampf((prev_pos.y - floor_y) / maxf(0.001, prev_pos.y - pos.y), 0.0, 1.0)
			var water_pos: Vector3 = prev_pos.lerp(pos, frac)
			water_pos.y = floor_y
			return {"hit": true, "pos": water_pos, "normal": Vector3.UP, "tti": t, "radius": outer_r}
	return {"hit": false, "pos": pos, "normal": Vector3.UP, "tti": t, "radius": outer_r}

func _pose_at_rewind(target: Dictionary, rewind_sec: float) -> Transform3D:
	var node: Node3D = target.get("node")
	var current_pose: Transform3D = node.global_transform if is_instance_valid(node) else Transform3D(target.get("basis", Basis.IDENTITY), target.get("p", Vector3.ZERO))
	if rewind_sec <= 0.001 or not target.has("pose_history"):
		return current_pose
	var hist: Array = target.get("pose_history", [])
	if hist.size() < 2:
		return current_pose
	var target_t: float = (Time.get_ticks_msec() * 0.001) - rewind_sec
	for idx in range(hist.size() - 1, 0, -1):
		var a: Array = hist[idx - 1]
		var b: Array = hist[idx]
		var ta: float = float(a[0])
		var tb: float = float(b[0])
		if target_t >= ta and target_t <= tb:
			var frac: float = clampf((target_t - ta) / maxf(0.0001, tb - ta), 0.0, 1.0)
			var pa: Transform3D = a[1]
			var pb: Transform3D = b[1]
			var q: Quaternion = pa.basis.get_rotation_quaternion().slerp(pb.basis.get_rotation_quaternion(), frac)
			return Transform3D(Basis(q), pa.origin.lerp(pb.origin, frac))
	if target_t <= float(hist[0][0]):
		return hist[0][1]
	return current_pose

func _nearest_component_world(pid: int, target: Dictionary, world_pos: Vector3) -> int:
	var node: Node3D = target.get("node")
	var pose: Transform3D = node.global_transform if is_instance_valid(node) else Transform3D(target.get("basis", Basis.IDENTITY), target.get("p", Vector3.ZERO))
	var arche: int = int(target.type) if target.has("type") else int(combat_states.get(pid, {}).get("type", 0))
	return AirframeDamage.nearest_component(arche, pose.affine_inverse() * world_pos)

func _component_contact(pid: int, target: Dictionary, start: Vector3, end: Vector3, motion_fraction: float = 0.0, rewind_sec: float = 0.0) -> Dictionary:
	var pose: Transform3D = _pose_at_rewind(target, rewind_sec)
	# ponytail: sweep relative translation in the current orientation; interpolate rotation if tight turns produce visible misses.
	if motion_fraction > 0.0 and rewind_sec <= 0.001:
		var motion: Vector3 = pose.origin - Vector3(target.get("projectile_previous_position", pose.origin))
		start += motion
		end += motion * (1.0 - motion_fraction)
	var world_to_local := pose.affine_inverse()
	var arche: int = target.type if target.has("type") else int(combat_states.get(pid, {}).get("type", 0))
	var pad: float = 1.35 if rewind_sec > 0.001 else 0.95
	return AirframeDamage.hit(arche, world_to_local * start, world_to_local * end, pad)

func _first_component_contact(all_players: Dictionary, owner_id: int, start: Vector3, end: Vector3, full_end: Vector3, wall: bool) -> Dictionary:
	var motion_fraction := 1.0
	if wall:
		motion_fraction = start.distance_to(end) / maxf(0.0001, start.distance_to(full_end))
	var best: Dictionary = {}
	var best_t := 1.0
	for pid in all_players:
		if pid == owner_id or all_players[pid].get("destroyed", false) or _is_friendly(owner_id, pid, all_players):
			continue
		var contact := _component_contact(pid, all_players[pid], start, end, motion_fraction)
		if contact.is_empty() or (wall and contact.t >= 1.0):
			continue
		if contact.t < best_t or (contact.t == best_t and (best.is_empty() or pid < best.pid)):
			best_t = contact.t
			best = contact
			best["pid"] = pid
	return best

func update_projectiles(delta: float, space_state: PhysicsDirectSpaceState3D, all_players: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var i := active_projectiles.size() - 1
	
	while i >= 0:
		var p: Dictionary = active_projectiles[i]
		if p.erase("defer_first_sweep"):
			i -= 1
			continue
		var swept_bullet: bool = realism_mode and p.type == ProjectileType.BULLET
		var travel_delta: float = minf(delta, maxf(0.0, p.max_lifetime - p.lifetime)) if swept_bullet else delta
		p.lifetime += delta
		p.prev_position = p.position
		
		var is_guided_missile: bool = (
			p.type == ProjectileType.HEAT_SEEKER_MISSILE
			or p.type == ProjectileType.RADAR_MISSILE
			or p.type == ProjectileType.LASER_AGM
			or p.type == ProjectileType.WSO_A2A_MISSILE
		)
		var is_bomb: bool = (p.type == ProjectileType.BOMB)
		if not is_guided_missile and not is_bomb and not swept_bullet and p.lifetime >= p.max_lifetime:
			active_projectiles.remove_at(i)
			i -= 1
			continue
			
		if is_guided_missile:
			if p.lifetime >= p.max_lifetime:
				p.tracking_lost = true
			var is_radar_m: bool = (p.type == ProjectileType.RADAR_MISSILE)
			var target_pos := Vector3.ZERO
			var target_vel := Vector3.ZERO
			var has_target := false
			
			var decoy_flare_owner: int = int(p.get("decoy_flare_owner_id", 0))
			if p.decoyed:
				if decoy_flare_owner > 0:
					var tracked_flare := _find_nearest_live_flare(decoy_flare_owner, p.position, int(p.get("decoy_flare_id", 0)))
					if not tracked_flare.is_empty():
						p["decoy_flare_id"] = int(tracked_flare.get("id", 0))
						target_pos = tracked_flare.position
						target_vel = tracked_flare.get("velocity", Vector3.ZERO)
						p.decoy_target_pos = target_pos
						has_target = true
					else:
						# All flares from the target plane have fully disappeared -> go straight/ballistic
						p.tracking_lost = true
				else:
					target_pos = p.decoy_target_pos
					has_target = true
			elif not p.tracking_lost:
				# Free-flight onboard IR seeker acquisition for heat-seekers fired without a pre-lock
				if (not is_radar_m) and int(p.get("target_id", 0)) == 0:
					var m_fwd: Vector3 = p.velocity.normalized() if p.velocity.length_squared() > 1.0 else Vector3.FORWARD
					var s_range: float = float(p.get("seeker_range", 2000.0))
					var s_cone: float = float(p.get("seeker_cone_rad", deg_to_rad(25.0)))
					var best_acq_id := 0
					var best_acq_ang := s_cone
					for cand_id in all_players:
						if cand_id == p.owner_id or _is_friendly(p.owner_id, cand_id, all_players):
							continue
						var cand: Dictionary = all_players[cand_id]
						if cand.get("destroyed", false):
							continue
						var c_cs: Dictionary = combat_states.get(cand_id, {})
						var is_st: bool = bool(c_cs.get("is_stealth", false)) or int(cand.get("type", c_cs.get("type", 0))) == int(Archetype.STEALTH_BOMBER)
						if is_st:
							continue
						var c_pos: Vector3 = cand.node.global_position if (cand.has("node") and is_instance_valid(cand.node)) else cand.get("p", Vector3.ZERO)
						var to_c: Vector3 = c_pos - p.position
						var d_c: float = to_c.length()
						if d_c < 0.1 or d_c > s_range:
							continue
						var ang_c: float = acos(clampf(m_fwd.dot(to_c / d_c), -1.0, 1.0))
						if ang_c <= best_acq_ang:
							if space_state:
								var sq := PhysicsRayQueryParameters3D.create(p.position, c_pos)
								sq.collision_mask = 1
								if not space_state.intersect_ray(sq).is_empty():
									continue
							best_acq_ang = ang_c
							best_acq_id = cand_id
					if best_acq_id > 0:
						p.target_id = best_acq_id
				if int(p.get("target_id", 0)) > 0 and all_players.has(p.target_id):
					var target_plane: Dictionary = all_players[p.target_id]
					var t_cs: Dictionary = combat_states.get(p.target_id, {})
					if float(t_cs.get("flare_active_timer", 0.0)) > 0.0:
						p.decoyed = true
						p["decoy_flare_owner_id"] = p.target_id
						var live_fl := _find_nearest_live_flare(p.target_id, p.position)
						if not live_fl.is_empty():
							p["decoy_flare_id"] = int(live_fl.get("id", 0))
							target_pos = live_fl.position
							target_vel = live_fl.get("velocity", Vector3.ZERO)
							p.decoy_target_pos = target_pos
							has_target = true
						else:
							p.tracking_lost = true
					elif not target_plane.get("destroyed", false):
						target_pos = target_plane.node.global_position if (target_plane.has("node") and is_instance_valid(target_plane.node)) else target_plane.get("p", Vector3.ZERO)
						target_vel = target_plane.get("velocity", Vector3.ZERO)
						var active_deck: float = float(p.get("hard_deck_agl", RADAR_HARD_DECK_AGL)) if is_radar_m else HEAT_SEEKER_HARD_DECK_AGL
						if is_below_hard_deck(target_pos, space_state, active_deck, sea_level_y):
							# Target dived below hard deck (90m AGL radar multipath / 35m AGL IR ground clutter) -> loses lock!
							p.tracking_lost = true
						else:
							has_target = true
							# Raycast occlusion check for in-flight missile trench break
							if space_state:
								var q := PhysicsRayQueryParameters3D.create(p.position, target_pos)
								q.collision_mask = 1
								var hit := space_state.intersect_ray(q)
								if not hit.is_empty():
									p.occlusion_timer += delta
									if p.occlusion_timer > 0.75:
										p.tracking_lost = true
								else:
									p.occlusion_timer = 0.0
					else:
						p.tracking_lost = true
				elif p.type == ProjectileType.LASER_AGM and bool(p.get("has_laser_point", false)):
					# Steer laser-guided AGM toward live WSO laser spot if active, else last spot
					var l_owner: int = int(p.get("owner_id", 0))
					if wso_states.has(l_owner) and bool(wso_states[l_owner].get("designate_active", false)):
						p["laser_point"] = wso_states[l_owner].get("designate_point", p.get("laser_point", Vector3.ZERO))
					target_pos = p.get("laser_point", Vector3.ZERO)
					target_vel = Vector3.ZERO
					has_target = true
				elif is_radar_m or int(p.get("target_id", 0)) != 0:
					p.tracking_lost = true
				else:
					# Un-acquired heat-seeker flies straight at cruise speed while scanning ahead
					if p.velocity.length_squared() > 1.0:
						p.velocity = p.velocity.normalized() * p.speed
					
			if has_target and not p.tracking_lost:
				var to_t: Vector3 = target_pos - p.position
				var dist: float = to_t.length()
				if p.decoyed and dist <= 8.5:
					# Detonate against the live flare!
					events.append({"event": "missile_decoyed_detonation", "pos": target_pos, "target_id": p.target_id})
					active_projectiles.remove_at(i)
					i -= 1
					continue
				elif p.type == ProjectileType.LASER_AGM and bool(p.get("has_laser_point", false)) and dist <= p.proximity_radius:
					# Laser-guided AGM detonates at designated ground/surface point with splash!
					var splash_r: float = float(p.get("splash_radius", 38.0))
					var hit_recs := compute_splash_damage(target_pos, splash_r * 0.4, splash_r, p.damage, all_players, p.owner_id)
					events.append({"event": "bomb_impact", "pos": target_pos, "owner_id": p.owner_id, "radius": splash_r, "damage": p.damage, "weapon_name": "WSO Laser AGM", "hits": hit_recs})
					active_projectiles.remove_at(i)
					i -= 1
					continue
				elif not realism_mode and not p.decoyed and dist <= p.proximity_radius:
					# Proximity fuse detonation!
					var dmg_res: Dictionary = apply_damage(p.target_id, p.damage, all_players, p.owner_id)
					var w_lbl := "WSO A2A Pod" if p.type == ProjectileType.WSO_A2A_MISSILE else ("WSO Laser AGM" if p.type == ProjectileType.LASER_AGM else ("Radar Missile" if is_radar_m else "Missile"))
					events.append({"event": "missile_hit", "pos": p.position, "owner_id": p.owner_id, "target_id": p.target_id, "damage": dmg_res.actual_damage, "killed": bool(dmg_res.get("killed", false)), "killer_id": int(dmg_res.get("killer_id", 0)), "assist_ids": dmg_res.get("assist_ids", []), "weapon_name": w_lbl})
					active_projectiles.remove_at(i)
					i -= 1
					continue
				# Proportional-navigation lead guidance (works for both live aircraft and moving flares!)
				var aim_pos: Vector3 = target_pos
				if target_vel.length_squared() > 1.0:
					var lead_t: float = clampf(dist / maxf(p.speed, 1.0), 0.0, 1.2) * 0.65
					aim_pos = target_pos + target_vel * lead_t
				var dir_to: Vector3 = (aim_pos - p.position).normalized()
				var cur_dir: Vector3 = p.velocity.normalized()
				var angle: float = cur_dir.angle_to(dir_to)
				var max_turn: float = p.turn_rate * delta
				var new_dir: Vector3 = cur_dir.slerp(dir_to, minf(1.0, max_turn / maxf(0.001, angle)))
				p.velocity = new_dir * p.speed
				
			if p.tracking_lost:
				# Unguided lost missile arcs down under gravity until it impacts terrain/building/water
				p.velocity.y -= 18.0 * delta

			p.position += p.velocity * delta

			var wall_hit: Dictionary = {}
			if realism_mode and space_state:
				var rq := PhysicsRayQueryParameters3D.create(p.prev_position, p.position, 1)
				wall_hit = space_state.intersect_ray(rq)
			var missile_end: Vector3 = wall_hit.get("position", p.position)
			var direct := _first_component_contact(all_players, p.owner_id, p.prev_position, missile_end, p.position, not wall_hit.is_empty()) if realism_mode else {}

			# Swept closest-point proximity fuse check (prevents high-speed tunneling past targets or flares)
			if not direct.is_empty() or (has_target and not p.tracking_lost):
				var seg: Vector3 = missile_end - p.prev_position
				var seg_len_sq: float = seg.length_squared()
				var seg_t: float = clampf((target_pos - p.prev_position).dot(seg) / seg_len_sq, 0.0, 1.0) if seg_len_sq > 0.0001 else 1.0
				var closest_pt: Vector3 = p.prev_position + seg * seg_t
				var swept_dist: float = closest_pt.distance_to(target_pos)
				if direct.is_empty() and p.decoyed and swept_dist <= 8.5:
					events.append({"event": "missile_decoyed_detonation", "pos": closest_pt, "target_id": p.target_id})
					active_projectiles.remove_at(i)
					i -= 1
					continue
				elif direct.is_empty() and p.type == ProjectileType.LASER_AGM and bool(p.get("has_laser_point", false)) and int(p.get("target_id", 0)) == 0 and swept_dist <= p.proximity_radius:
					var splash_r: float = float(p.get("splash_radius", 38.0))
					var hit_recs := compute_splash_damage(target_pos, splash_r * 0.4, splash_r, p.damage, all_players, p.owner_id)
					events.append({"event": "bomb_impact", "pos": target_pos, "owner_id": p.owner_id, "radius": splash_r, "damage": p.damage, "weapon_name": "WSO Laser AGM", "hits": hit_recs})
					active_projectiles.remove_at(i)
					i -= 1
					continue
				elif not direct.is_empty() or (not p.decoyed and swept_dist <= p.proximity_radius):
					var victim: int = direct.get("pid", p.target_id)
					var component: int = direct.get("component", -1)
					if component >= 0:
						closest_pt = Vector3(p.prev_position).lerp(missile_end, direct.t)
					elif realism_mode and all_players.has(victim):
						component = _nearest_component_world(victim, all_players[victim], closest_pt)
					var dmg_res: Dictionary = apply_damage(victim, p.damage, all_players, p.owner_id, component)
					var sw_lbl := "WSO A2A Pod" if p.type == ProjectileType.WSO_A2A_MISSILE else ("WSO Laser AGM" if p.type == ProjectileType.LASER_AGM else ("Radar Missile" if is_radar_m else "Missile"))
					events.append({"event": "missile_hit", "pos": closest_pt, "owner_id": p.owner_id, "target_id": victim, "component": component, "damage": dmg_res.actual_damage, "killed": bool(dmg_res.get("killed", false)), "killer_id": int(dmg_res.get("killer_id", 0)), "assist_ids": dmg_res.get("assist_ids", []), "weapon_name": sw_lbl})
					active_projectiles.remove_at(i)
					i -= 1
					continue
			
			# Swept trajectory raycast check against static scenery (collision_mask = 1)
			var imp_lbl := "WSO A2A Pod" if p.type == ProjectileType.WSO_A2A_MISSILE else ("WSO Laser AGM" if p.type == ProjectileType.LASER_AGM else ("Radar Missile" if is_radar_m else "Missile"))
			if not realism_mode and space_state:
				var q := PhysicsRayQueryParameters3D.create(p.prev_position, p.position)
				q.collision_mask = 1
				wall_hit = space_state.intersect_ray(q)
			if not wall_hit.is_empty():
				events.append({"event": "missile_impact", "pos": wall_hit.position, "owner_id": p.owner_id, "weapon_name": imp_lbl})
				active_projectiles.remove_at(i)
				i -= 1
				continue

			# Water / sea-level floor detonation (missiles never time out — they explode on impact)
			if p.position.y <= sea_level_y:
				events.append({"event": "missile_impact", "pos": Vector3(p.position.x, sea_level_y, p.position.z), "owner_id": p.owner_id, "weapon_name": imp_lbl})
				active_projectiles.remove_at(i)
				i -= 1
				continue

			# Safety cleanup if a missile exits far outside the world bounds
			if p.position.length() > 30000.0:
				events.append({"event": "missile_impact", "pos": p.position, "owner_id": p.owner_id, "weapon_name": imp_lbl})
				active_projectiles.remove_at(i)
				i -= 1
				continue
			
		elif p.type == ProjectileType.WSO_PREDATOR:
			var p_basis: Basis
			if p.has("basis"):
				p_basis = p["basis"]
			else:
				var init_dir: Vector3 = p.velocity.normalized() if p.velocity.length_squared() > 1.0 else Vector3.FORWARD
				var init_up: Vector3 = Vector3.RIGHT if absf(init_dir.y) > 0.96 else Vector3.UP
				p_basis = Basis.looking_at(init_dir, init_up)
			var fuel_rem: float = float(p.get("fuel", 0.0))
			var boosting_p: bool = bool(p.get("pred_boost", false)) and fuel_rem > 0.0
			var burn_rate: float = 1.85 if boosting_p else 1.0
			fuel_rem = maxf(0.0, fuel_rem - burn_rate * delta)
			p["fuel"] = fuel_rem
			if fuel_rem > 0.0:
				var yaw_rate: float = 1.65 * float(p.get("steer_yaw", 0.0)) * delta
				var pitch_rate: float = 1.55 * float(p.get("steer_pitch", 0.0)) * delta
				p_basis = (p_basis * Basis(Vector3.UP, yaw_rate) * Basis(Vector3.RIGHT, pitch_rate)).orthonormalized()
				# Keep roll gently level for comfortable FPV steering
				var fwd_p: Vector3 = (-p_basis.z).normalized()
				if absf(fwd_p.y) < 0.96:
					var level_b: Basis = Basis.looking_at(fwd_p, Vector3.UP)
					p_basis = p_basis.slerp(level_b, clampf(delta * 4.0, 0.0, 1.0))
				p["basis"] = p_basis
				var target_spd: float = float(p.get("boost_speed", 340.0)) if boosting_p else float(p.get("speed", 235.0))
				p.velocity = (-p_basis.z).normalized() * target_spd
			else:
				# Fuel exhausted: engine flameout, heavy gravity drop & nose dives toward the earth
				p["pred_boost"] = false
				p.velocity *= pow(0.86, delta)
				p.velocity.y -= 26.0 * delta
				if p.velocity.length_squared() > 4.0:
					var fall_dir: Vector3 = p.velocity.normalized()
					var fall_up: Vector3 = Vector3.RIGHT if absf(fall_dir.y) > 0.96 else Vector3.UP
					p_basis = p_basis.slerp(Basis.looking_at(fall_dir, fall_up), clampf(delta * 5.0, 0.0, 1.0))
				p["basis"] = p_basis
			var next_pos: Vector3 = p.position + p.velocity * delta
			var detonate := false
			var impact_pt: Vector3 = next_pos
			var direct_hit_id: int = 0
			# Check terrain/building impact
			if space_state:
				var pq := PhysicsRayQueryParameters3D.create(p.position, next_pos)
				pq.collision_mask = 1
				var phit := space_state.intersect_ray(pq)
				if not phit.is_empty():
					detonate = true
					impact_pt = phit.position
			if not detonate and next_pos.y <= sea_level_y:
				detonate = true
				impact_pt = Vector3(next_pos.x, sea_level_y, next_pos.z)
			# Check enemy aircraft proximity
			if not detonate:
				var prox_r: float = float(p.get("proximity_radius", 11.0))
				for pid in all_players:
					if pid == p.owner_id or pid == int(p.get("pilot_id", 0)) or _is_friendly(p.owner_id, pid, all_players):
						continue
					var tp: Dictionary = all_players[pid]
					if tp.get("destroyed", false):
						continue
					var tpos: Vector3 = tp.node.global_position if (tp.has("node") and is_instance_valid(tp.node)) else tp.get("p", Vector3.ZERO)
					if next_pos.distance_to(tpos) <= prox_r:
						detonate = true
						direct_hit_id = pid
						impact_pt = tpos
						break
			p.position = next_pos
			if detonate or p.lifetime >= p.max_lifetime:
				var splash_r: float = float(p.get("splash_radius", 45.0))
				var hit_recs := compute_splash_damage(impact_pt, splash_r * 0.45, splash_r, float(p.get("damage", 165.0)), all_players, p.owner_id)
				events.append({"event": "bomb_impact", "pos": impact_pt, "owner_id": p.owner_id, "radius": splash_r, "damage": float(p.get("damage", 165.0)), "weapon_name": "Predator FPV", "hits": hit_recs, "direct_hit_id": direct_hit_id})
				if wso_states.has(p.owner_id) and int(wso_states[p.owner_id].get("active_predator_id", 0)) == int(p.get("id", 0)):
					wso_states[p.owner_id]["active_predator_id"] = 0
				active_projectiles.remove_at(i)
				i -= 1
				continue

		elif p.type == ProjectileType.DUMB_ROCKET:
			p.velocity.y -= p.gravity * delta
			var next_pos: Vector3 = p.position + p.velocity * delta
			var hit_building := false
			var hit_water := false
			var impact_pos := next_pos
			
			# Check impact with static geometry
			if space_state:
				var q := PhysicsRayQueryParameters3D.create(p.prev_position, next_pos)
				q.collision_mask = 1
				var hit := space_state.intersect_ray(q)
				if not hit.is_empty():
					hit_building = true
					impact_pos = hit.position
			if not hit_building and next_pos.y <= sea_level_y:
				hit_water = true
				var frac: float = clampf((p.prev_position.y - sea_level_y) / maxf(0.001, p.prev_position.y - next_pos.y), 0.0, 1.0)
				impact_pos = Vector3(p.prev_position).lerp(next_pos, frac)
				impact_pos.y = sea_level_y
			
			# Check swept trajectory from prev_position to impact_pos against enemy planes within 3.0m
			var seg_vec: Vector3 = impact_pos - p.prev_position
			var seg_len_sq: float = seg_vec.length_squared()
			var hit_player_id: int = 0
			var min_t: float = 1.0
			var plane_impact_pos := impact_pos
			var rocket_component := -1

			for pid in ([] if realism_mode else all_players.keys()):
				if pid == p.owner_id or _is_friendly(p.owner_id, pid, all_players):
					continue
				var target: Dictionary = all_players[pid]
				if target.get("destroyed", false):
					continue
				var target_pos: Vector3 = target.node.global_position if (target.has("node") and is_instance_valid(target.node)) else target.get("p", Vector3.ZERO)
				var t: float = 0.0
				if seg_len_sq > 0.0001:
					t = clampf((target_pos - p.prev_position).dot(seg_vec) / seg_len_sq, 0.0, 1.0)
				var closest_pt: Vector3 = p.prev_position + seg_vec * t
				var dist: float = target_pos.distance_to(closest_pt)
				if dist <= 3.0 and t <= min_t:
					min_t = t
					hit_player_id = pid
					plane_impact_pos = closest_pt
			
			if realism_mode:
				var contact := _first_component_contact(all_players, p.owner_id, p.prev_position, impact_pos, next_pos, hit_building or hit_water)
				if not contact.is_empty():
					hit_player_id = contact.pid
					rocket_component = contact.component
					plane_impact_pos = Vector3(p.prev_position).lerp(impact_pos, contact.t)
			if hit_player_id > 0:
				if rocket_component < 0 and realism_mode and all_players.has(hit_player_id):
					rocket_component = _nearest_component_world(hit_player_id, all_players[hit_player_id], plane_impact_pos)
				var dmg_res := apply_damage(hit_player_id, p.direct_damage, all_players, p.owner_id, rocket_component)
				var splash_hits := compute_splash_damage(plane_impact_pos, p.splash_inner, p.splash_outer, p.splash_damage, all_players, p.owner_id, hit_player_id if realism_mode else 0)
				events.append({"event": "rocket_impact", "pos": plane_impact_pos, "owner_id": p.owner_id, "hit_player_id": hit_player_id, "component": rocket_component, "splash": splash_hits, "killed": bool(dmg_res.get("killed", false)), "killer_id": int(dmg_res.get("killer_id", 0)), "assist_ids": dmg_res.get("assist_ids", []), "weapon_name": "Rocket"})
				active_projectiles.remove_at(i)
				i -= 1
				continue
			elif hit_building or hit_water:
				var splash_hits := compute_splash_damage(impact_pos, p.splash_inner, p.splash_outer, p.splash_damage, all_players, p.owner_id)
				events.append({"event": "rocket_impact", "pos": impact_pos, "owner_id": p.owner_id, "splash": splash_hits, "weapon_name": "Rocket"})
				active_projectiles.remove_at(i)
				i -= 1
				continue
				
			p.position = next_pos
					
		elif p.type == ProjectileType.BOMB:
			p.velocity.y -= p.gravity * delta
			p.velocity.x -= p.velocity.x * p.drag * delta
			p.velocity.z -= p.velocity.z * p.drag * delta
			p.position += p.velocity * delta
			var bomb_hit_pos := Vector3.ZERO
			var bomb_hit := false
			if space_state:
				var q := PhysicsRayQueryParameters3D.create(p.prev_position, p.position)
				q.collision_mask = 1
				var hit := space_state.intersect_ray(q)
				if not hit.is_empty():
					bomb_hit = true
					bomb_hit_pos = hit.position
			if not bomb_hit and p.position.y <= sea_level_y:
				bomb_hit = true
				bomb_hit_pos = Vector3(p.position.x, sea_level_y, p.position.z)
			if bomb_hit:
				var splash_hits := compute_splash_damage(bomb_hit_pos, p.splash_inner, p.splash_outer, p.splash_damage, all_players, p.owner_id)
				for sh in splash_hits:
					if sh.get("killed", false):
						events.append({
							"event": "bomb_impact",
							"pos": bomb_hit_pos,
							"target_id": sh.target_id,
							"killed": true,
							"killer_id": sh.killer_id,
							"assist_ids": sh.assist_ids,
							"weapon_name": "Bomb"
						})
				events.append({"event": "bomb_detonation", "pos": bomb_hit_pos, "owner_id": p.owner_id, "splash": splash_hits})
				active_projectiles.remove_at(i)
				i -= 1
				continue
			elif p.lifetime >= 60.0:
				active_projectiles.remove_at(i)
				i -= 1
				continue
					
		elif p.type == ProjectileType.FLARE:
			p.velocity *= exp(-2.4 * delta) # strong aerodynamic drag for rapid separation behind jet
			p.velocity.y -= 14.0 * delta # gravity takes over after fast outward burst
			p.position += p.velocity * delta

		elif p.type == ProjectileType.BULLET:
			var next_b_pos: Vector3 = p.position + p.velocity * travel_delta
			if not bool(p.get("already_hit", false)):
				var b_seg_end := next_b_pos
				var b_hit_wall := false
				var b_hit_water := false
				var b_water_pos := Vector3.ZERO
				if space_state:
					var bq := PhysicsRayQueryParameters3D.create(p.prev_position, next_b_pos)
					bq.collision_mask = 1
					var bhit := space_state.intersect_ray(bq)
					if not bhit.is_empty():
						b_seg_end = bhit.position
						b_hit_wall = true
				# Detect bullet piercing the water surface (before any underwater floor hit)
				if p.prev_position.y > sea_level_y and b_seg_end.y <= sea_level_y:
					var w_frac: float = clampf((p.prev_position.y - sea_level_y) / maxf(0.001, p.prev_position.y - b_seg_end.y), 0.0, 1.0)
					b_water_pos = Vector3(p.prev_position).lerp(b_seg_end, w_frac)
					b_seg_end = b_water_pos
					b_hit_water = true
					b_hit_wall = false
				var b_seg: Vector3 = b_seg_end - p.prev_position
				var b_seg_len_sq: float = b_seg.length_squared()
				var hit_pid: int = 0
				var best_t: float = 1.0
				var hit_pt := b_seg_end
				var bullet_component := -1
				var motion_fraction := 0.0
				if swept_bullet and delta > 0.0:
					motion_fraction = travel_delta / delta
					if b_hit_wall:
						motion_fraction *= sqrt(b_seg_len_sq) / maxf(0.0001, Vector3(p.prev_position).distance_to(next_b_pos))
				var b_rewind: float = float(p.get("rewind_sec", 0.0))
				for pid in all_players:
					if pid == p.owner_id or _is_friendly(p.owner_id, pid, all_players):
						continue
					var tgt: Dictionary = all_players[pid]
					if tgt.get("destroyed", false):
						continue
					var t_pos: Vector3 = _pose_at_rewind(tgt, b_rewind).origin
					# Sweep relative to target motion so fast crossing jets never tunnel past bullets
					var t_motion: Vector3 = t_pos - Vector3(tgt.get("projectile_previous_position", t_pos)) if b_rewind <= 0.001 else Vector3.ZERO
					var rel_seg: Vector3 = b_seg - t_motion
					var rel_len_sq: float = rel_seg.length_squared()
					var seg_t: float = clampf((t_pos - t_motion - p.prev_position).dot(rel_seg) / rel_len_sq, 0.0, 1.0) if rel_len_sq > 0.0001 else 0.0
					var closest_pt: Vector3 = p.prev_position + b_seg * seg_t
					var tgt_at_t: Vector3 = (t_pos - t_motion) + t_motion * seg_t
					var d_to_t: float = closest_pt.distance_to(tgt_at_t)
					if swept_bullet:
						var contact := _component_contact(pid, tgt, p.prev_position, b_seg_end, motion_fraction, b_rewind)
						if not contact.is_empty():
							if (not b_hit_wall or contact.t < 1.0) and (contact.t < best_t or (contact.t == best_t and (hit_pid == 0 or pid < hit_pid))):
								best_t = contact.t
								hit_pid = pid
								bullet_component = contact.component
								hit_pt = Vector3(p.prev_position).lerp(b_seg_end, best_t)
							continue
					elif d_to_t <= 11.5 and seg_t <= best_t:
						best_t = seg_t
						hit_pid = pid
						hit_pt = closest_pt
						continue
					if d_to_t <= 48.0:
						var whizzed: Dictionary = p.get("whizzed_pids", {})
						if not whizzed.has(pid):
							whizzed[pid] = true
							p["whizzed_pids"] = whizzed
							events.append({
								"event": "bullet_whiz",
								"pos": closest_pt,
								"target_id": pid,
								"is_cannon": bool(p.get("is_cannon", false)),
								"proximity": clampf(1.0 - d_to_t / 48.0, 0.0, 1.0),
							})
				if hit_pid > 0:
					var dmg_res: Dictionary = apply_damage(hit_pid, p.damage, all_players, p.owner_id, bullet_component)
					events.append({
						"event": "bullet_hit",
						"pos": hit_pt,
						"owner_id": p.owner_id,
						"hit_player_id": hit_pid,
						"component": bullet_component,
						"proj_id": int(p.get("id", 0)),
						"is_cannon": bool(p.get("is_cannon", false)),
						"damage": dmg_res.actual_damage,
						"killed": bool(dmg_res.get("killed", false)),
						"killer_id": int(dmg_res.get("killer_id", 0)),
						"assist_ids": dmg_res.get("assist_ids", []),
						"weapon_name": "Cannon" if bool(p.get("is_cannon", false)) else "Guns",
					})
					active_projectiles.remove_at(i)
					i -= 1
					continue
				elif b_hit_water:
					events.append({
						"event": "bullet_water_splash",
						"pos": b_water_pos,
						"proj_id": int(p.get("id", 0)),
						"is_cannon": bool(p.get("is_cannon", false)),
						"vel": p.velocity,
					})
					active_projectiles.remove_at(i)
					i -= 1
					continue
				elif b_hit_wall:
					events.append({
						"event": "bullet_wall",
						"proj_id": int(p.get("id", 0)),
						"pos": b_seg_end,
						"owner_id": int(p.get("owner_id", 0)),
						"is_cannon": bool(p.get("is_cannon", false)),
						"damage": float(p.get("damage", 10.0)),
					})
					active_projectiles.remove_at(i)
					i -= 1
					continue
			p.position = next_b_pos
			if swept_bullet and p.lifetime >= p.max_lifetime:
				active_projectiles.remove_at(i)
			
		i -= 1
	return events

func compute_splash_damage(origin: Vector3, inner_radius: float, outer_radius: float, max_damage: float, all_players: Dictionary, attacker_id: int, direct_target: int = 0) -> Array[Dictionary]:
	var hit_records: Array[Dictionary] = []
	for pid in all_players:
		var p: Dictionary = all_players[pid]
		if pid == direct_target or p.get("destroyed", false) or _is_friendly(attacker_id, pid, all_players):
			continue
		var pos: Vector3 = p.node.global_position if (p.has("node") and is_instance_valid(p.node)) else p.get("p", Vector3.ZERO)
		var dist: float = origin.distance_to(pos)
		if dist <= outer_radius:
			var factor: float = 1.0 if dist <= inner_radius else (1.0 - (dist - inner_radius) / (outer_radius - inner_radius))
			var raw_dmg: float = max_damage * factor
			var splash_comp: int = _nearest_component_world(pid, p, origin) if realism_mode else -1
			var res: Dictionary = apply_damage(pid, raw_dmg, all_players, attacker_id, splash_comp)
			hit_records.append({
				"target_id": pid,
				"dist": dist,
				"damage": res.actual_damage,
				"killed": res.killed,
				"killer_id": int(res.get("killer_id", 0)),
				"assist_ids": res.get("assist_ids", [])
			})
	return hit_records

func apply_damage(target_id: int, raw_damage: float, all_players: Dictionary, attacker_id: int = 0, component: int = -1) -> Dictionary:
	if not all_players.has(target_id):
		return {"actual_damage": 0.0, "remaining_hp": 0.0, "killed": false, "killer_id": 0, "assist_ids": []}
	var target: Dictionary = all_players[target_id]
	if bool(target.get("destroyed", false)) or float(target.get("spawn_invuln", 0.0)) > 0.0:
		return {"actual_damage": 0.0, "remaining_hp": float(target.get("hp", 0.0)), "killed": false, "killer_id": 0, "assist_ids": []}
	if attacker_id > 0 and _is_friendly(attacker_id, target_id, all_players):
		return {"actual_damage": 0.0, "remaining_hp": float(target.get("hp", 0.0)), "killed": false, "killer_id": 0, "assist_ids": []}
	var cs: Dictionary = combat_states.get(target_id, {})
	var armor: float = float(target.get("armor_reduction", cs.get("armor_reduction", 0.0)))
	var actual_dmg: float = raw_damage * (1.0 - armor)
	if realism_mode and component >= 0 and component < COMPONENT_HP.size() and cs.has("component_damage"):
		var wear: Dictionary = cs.component_damage
		wear[component] = minf(1.0, float(wear.get(component, 0.0)) + raw_damage / COMPONENT_HP[component])
		actual_dmg *= COMPONENT_HULL_SCALE[component]
	
	target.hp = maxf(0.0, float(target.get("hp", 100.0)) - actual_dmg)
	if cs.has("hp"):
		cs.hp = target.hp
	if actual_dmg > 0.01 and not cs.is_empty():
		cs["time_since_damage"] = 0.0
		target["regen_active"] = false
	
	if attacker_id > 0 and attacker_id != target_id:
		if not cs.has("recent_damagers"):
			cs["recent_damagers"] = {}
		cs.recent_damagers[attacker_id] = float(cs.recent_damagers.get(attacker_id, 0.0)) + actual_dmg
		if combat_states.has(attacker_id):
			combat_states[attacker_id]["damage_dealt"] = float(combat_states[attacker_id].get("damage_dealt", 0.0)) + actual_dmg
	
	var killed := false
	var killer_id := 0
	var assist_ids: Array[int] = []
	var killer_streak := 0
	var streak_perk := ""
	var ace_bounty := false
	if target.hp <= 0.0:
		killed = true
		target.destroyed = true
		target.respawn_in = 2.0
		target.hp = 0.0
		target["regen_active"] = false
		var victim_was_ace: bool = bool(cs.get("is_ace", false))
		if cs.has("deaths"):
			cs.deaths += 1
		if not cs.is_empty():
			cs["kill_streak"] = 0
			cs["is_ace"] = false
		killer_id = attacker_id if (attacker_id > 0 and attacker_id != target_id) else 0
		if not cs.is_empty() and killer_id > 0:
			cs["last_killer_id"] = killer_id
		if killer_id > 0:
			if combat_states.has(killer_id):
				var kcs: Dictionary = combat_states[killer_id]
				kcs.kills += 1
				killer_streak = int(kcs.get("kill_streak", 0)) + 1
				kcs["kill_streak"] = killer_streak
				if not realism_mode:
					if int(kcs.get("last_killer_id", 0)) == target_id:
						kcs["last_killer_id"] = 0
						kcs["bounty_score"] = int(kcs.get("bounty_score", 0)) + 50
					if killer_streak == 3:
						streak_perk = "repair_refill"
						var kmax: float = float(kcs.get("max_hp", 100.0))
						var khp: float = minf(kmax, float(kcs.get("hp", kmax)) + kmax * 0.35)
						kcs["hp"] = khp
						kcs["flare_charges"] = int(kcs.get("max_flare_charges", 4))
						kcs["flare_cooldown"] = 0.0
						if all_players.has(killer_id):
							all_players[killer_id]["hp"] = khp
							all_players[killer_id]["boost"] = 1.0
					elif killer_streak >= 5 and not bool(kcs.get("is_ace", false)):
						kcs["is_ace"] = true
						streak_perk = "ace_activated"
					if victim_was_ace:
						ace_bounty = true
						kcs["bounty_score"] = int(kcs.get("bounty_score", 0)) + 150
			elif wso_states.has(killer_id):
				wso_states[killer_id].kills = int(wso_states[killer_id].get("kills", 0)) + 1
				wso_states[killer_id].score = int(wso_states[killer_id].get("score", 0)) + (300 if victim_was_ace else 150)
				if victim_was_ace:
					ace_bounty = true
		# Award assists to any other damagers who contributed damage before target exploded
		var damagers: Dictionary = cs.get("recent_damagers", {})
		for att_id in damagers:
			if att_id != killer_id:
				if combat_states.has(att_id):
					combat_states[att_id].assists = int(combat_states[att_id].get("assists", 0)) + 1
					assist_ids.append(att_id)
				elif wso_states.has(att_id):
					wso_states[att_id].assists = int(wso_states[att_id].get("assists", 0)) + 1
					wso_states[att_id].score = int(wso_states[att_id].get("score", 0)) + 75
					assist_ids.append(att_id)
		# Shared Crew Credit: WSO kill -> Pilot gets Assist; Pilot kill on WSO-designated target -> WSO gets Assist
		if killer_id > 0 and wso_states.has(killer_id):
			var crew_pilot_id: int = int(wso_states[killer_id].get("pilot_id", 0))
			if crew_pilot_id > 0 and crew_pilot_id != target_id and not assist_ids.has(crew_pilot_id) and combat_states.has(crew_pilot_id):
				combat_states[crew_pilot_id].assists = int(combat_states[crew_pilot_id].get("assists", 0)) + 1
				assist_ids.append(crew_pilot_id)
		elif killer_id > 0:
			var crew_wso_id: int = get_wso_for_pilot(killer_id)
			if crew_wso_id > 0 and not assist_ids.has(crew_wso_id) and wso_states.has(crew_wso_id):
				var ws_c: Dictionary = wso_states[crew_wso_id]
				var was_des: bool = (bool(ws_c.get("designate_active", false)) and int(ws_c.get("designate_target_id", 0)) == target_id) or ws_c.get("recent_designated", {}).has(target_id)
				if was_des:
					ws_c.assists = int(ws_c.get("assists", 0)) + 1
					ws_c.score = int(ws_c.get("score", 0)) + 75
					assist_ids.append(crew_wso_id)
		if cs.has("recent_damagers"):
			cs.recent_damagers.clear()
		clear_player_lock(target_id)
			
	return {"actual_damage": actual_dmg, "remaining_hp": target.hp, "killed": killed, "killer_id": killer_id, "assist_ids": assist_ids, "killer_streak": killer_streak, "streak_perk": streak_perk, "ace_bounty": ace_bounty}

func clear_player_lock(id: int) -> void:
	if combat_states.has(id):
		combat_states[id].lock_state = LockState.NONE
		combat_states[id].lock_progress = 0.0
		combat_states[id].lock_target_id = 0
		combat_states[id].occlusion_time = 0.0
	for other_id in combat_states:
		if int(combat_states[other_id].get("lock_target_id", 0)) == id:
			combat_states[other_id].lock_state = LockState.NONE
			combat_states[other_id].lock_progress = 0.0
			combat_states[other_id].lock_target_id = 0
			combat_states[other_id].occlusion_time = 0.0

func handle_crash_destruction(target_id: int) -> Dictionary:
	if not combat_states.has(target_id):
		return {"killer_id": 0, "assist_ids": []}
	var cs: Dictionary = combat_states[target_id]
	clear_player_lock(target_id)
	if cs.has("deaths"):
		cs.deaths += 1
	var damagers: Dictionary = cs.get("recent_damagers", {})
	var killer_id := 0
	var assist_ids: Array[int] = []
	
	if not damagers.is_empty():
		# Determine primary damager who dealt the most damage to this victim
		var max_dmg := -1.0
		for att_id in damagers:
			var d: float = float(damagers[att_id])
			if d > max_dmg and (combat_states.has(att_id) or wso_states.has(att_id)):
				max_dmg = d
				killer_id = att_id
		if killer_id > 0 and (combat_states.has(killer_id) or wso_states.has(killer_id)):
			if combat_states.has(killer_id):
				combat_states[killer_id].kills += 1
			elif wso_states.has(killer_id):
				wso_states[killer_id].kills = int(wso_states[killer_id].get("kills", 0)) + 1
				wso_states[killer_id].score = int(wso_states[killer_id].get("score", 0)) + 150
			for att_id in damagers:
				if att_id != killer_id:
					if combat_states.has(att_id):
						combat_states[att_id].assists = int(combat_states[att_id].get("assists", 0)) + 1
						assist_ids.append(att_id)
					elif wso_states.has(att_id):
						wso_states[att_id].assists = int(wso_states[att_id].get("assists", 0)) + 1
						wso_states[att_id].score = int(wso_states[att_id].get("score", 0)) + 75
						assist_ids.append(att_id)
			if wso_states.has(killer_id):
				var crew_pilot_id: int = int(wso_states[killer_id].get("pilot_id", 0))
				if crew_pilot_id > 0 and crew_pilot_id != target_id and not assist_ids.has(crew_pilot_id) and combat_states.has(crew_pilot_id):
					combat_states[crew_pilot_id].assists = int(combat_states[crew_pilot_id].get("assists", 0)) + 1
					assist_ids.append(crew_pilot_id)
					
	cs["recent_damagers"] = {}
	return {"killer_id": killer_id, "assist_ids": assist_ids}

func reset_player_damage(id: int) -> void:
	if combat_states.has(id) and combat_states[id].has("recent_damagers"):
		combat_states[id].recent_damagers.clear()
		combat_states[id]["component_damage"] = {}
	clear_player_lock(id)
