class_name ProgressionManager
extends RefCounted

# ==============================================================================
# PROGRESSION, PER-AIRCRAFT ACHIEVEMENTS & SKIN COLLECTION (game/progression.gd)
# ==============================================================================

const SAVE_PATH := "user://progression.json"

const AIRCRAFT_META := {
	0: {"id": "f16", "folder": "f16", "prefix": "f16", "name": "F-16 FIGHTING FALCON", "short": "F-16"},
	1: {"id": "fa18f", "folder": "fa18", "prefix": "fa18f", "name": "F/A-18F SUPER HORNET", "short": "F/A-18F"},
	2: {"id": "gripen", "folder": "gripen", "prefix": "gripen", "name": "JAS 39 GRIPEN", "short": "GRIPEN"},
	3: {"id": "su35", "folder": "su35", "prefix": "su35", "name": "SU-35 FLANKER-E", "short": "SU-35"},
	4: {"id": "mig25", "folder": "mig25", "prefix": "mig25", "name": "MIG-25 FOXBAT", "short": "MIG-25"},
	5: {"id": "j10", "folder": "j10", "prefix": "j10", "name": "J-10 VIGOROUS DRAGON", "short": "J-10"},
}

const SKIN_CATALOG := [
	{
		"slug": "default",
		"name": "STANDARD ISSUE",
		"finish_desc": "Factory combat coat",
		"swatch": Color("6b7885"),
		"rarity": "COMMON",
		"achievement_id": "",
	},
	{
		"slug": "arctic-signal",
		"name": "ARCTIC SIGNAL",
		"finish_desc": "Speckled matte ceramic & orange enamel",
		"swatch": Color("e8eef5"),
		"rarity": "COMMON",
		"achievement_id": "first_blood",
	},
	{
		"slug": "apex-red",
		"name": "APEX RED",
		"finish_desc": "Candy-flake gloss with satin stripes",
		"swatch": Color("d92626"),
		"rarity": "COMMON",
		"achievement_id": "gunslinger",
	},
	{
		"slug": "sunset-edition",
		"name": "SUNSET EDITION",
		"finish_desc": "Brushed metal with copper-to-violet shift",
		"swatch": Color("e87a24"),
		"rarity": "RARE",
		"achievement_id": "canyon_ace",
	},
	{
		"slug": "pop-art",
		"name": "POP ART",
		"finish_desc": "Pearlescent printed halftone enamel",
		"swatch": Color("2496e8"),
		"rarity": "RARE",
		"achievement_id": "untouchable",
	},
	{
		"slug": "midnight-circuit",
		"name": "MIDNIGHT CIRCUIT",
		"finish_desc": "Dark woven composite with emissive traces",
		"swatch": Color("5b2be0"),
		"rarity": "EPIC",
		"achievement_id": "veteran_pilot",
	},
	{
		"slug": "jade-kintsugi",
		"name": "JADE KINTSUGI",
		"finish_desc": "Jade bands with metallic gold inlay",
		"swatch": Color("1f8a70"),
		"rarity": "LEGENDARY",
		"achievement_id": "air_superiority",
	},
	{
		"slug": "void-bloom",
		"name": "VOID BLOOM",
		"finish_desc": "Animated parallax dark-matter field with flickering embers",
		"swatch": Color("9b30ff"),
		"rarity": "MYTHIC",
		"achievement_id": "void_mastery",
	},
]

const ACHIEVEMENT_DEFS := [
	{
		"id": "first_blood",
		"title": "COMBAT VETERAN",
		"desc": "Score 35 cumulative air-to-air kills while flying this aircraft.",
		"skin": "arctic-signal",
		"rarity": "COMMON",
		"stat": "kills",
		"target": 35,
	},
	{
		"id": "gunslinger",
		"title": "GUNSLINGER",
		"desc": "Score 25 kills using Guns or Cannons while flying this aircraft.",
		"skin": "apex-red",
		"rarity": "COMMON",
		"stat": "gun_kills",
		"target": 25,
	},
	{
		"id": "canyon_ace",
		"title": "ACE OF THE CANYON",
		"desc": "Achieve a 5-kill streak in a single life while flying this aircraft.",
		"skin": "sunset-edition",
		"rarity": "RARE",
		"stat": "best_streak",
		"target": 5,
	},
	{
		"id": "untouchable",
		"title": "UNTOUCHABLE",
		"desc": "Evade 15 incoming missiles using Flares while flying this aircraft.",
		"skin": "pop-art",
		"rarity": "RARE",
		"stat": "evasions",
		"target": 15,
	},
	{
		"id": "veteran_pilot",
		"title": "SKY REAPER",
		"desc": "Score 75 cumulative air-to-air kills while flying this aircraft.",
		"skin": "midnight-circuit",
		"rarity": "EPIC",
		"stat": "kills",
		"target": 75,
	},
	{
		"id": "air_superiority",
		"title": "AIR SUPERIORITY",
		"desc": "Win 3 combat matches while flying this aircraft.",
		"skin": "jade-kintsugi",
		"rarity": "LEGENDARY",
		"stat": "wins",
		"target": 3,
	},
	{
		"id": "void_mastery",
		"title": "VOID HARBINGER",
		"desc": "Score 150 cumulative air-to-air kills while flying this aircraft.",
		"skin": "void-bloom",
		"rarity": "MYTHIC",
		"stat": "kills",
		"target": 150,
	},
]

const RARITY_COLORS := {
	"COMMON": Color("b8c4d0"),
	"RARE": Color("3bb4ff"),
	"EPIC": Color("b066ff"),
	"LEGENDARY": Color("ffbf36"),
	"MYTHIC": Color("ff4df0"),
}

var save_path: String = SAVE_PATH
var data: Dictionary = {}

func _init(custom_save_path: String = SAVE_PATH) -> void:
	save_path = custom_save_path
	_init_empty_data()
	load_data()

func _init_empty_data() -> void:
	data = {"version": 1, "planes": {}}
	for p_type in AIRCRAFT_META:
		var key := str(p_type)
		data.planes[key] = {
			"equipped": "default",
			"stats": {"kills": 0, "gun_kills": 0, "best_streak": 0, "evasions": 0, "wins": 0},
			"unlocked": {}, # ach_id -> ISO date string
		}

func _plane_bucket(plane_type: int) -> Dictionary:
	var key := str(clampi(plane_type, 0, 5))
	if not data.planes.has(key):
		data.planes[key] = {
			"equipped": "default",
			"stats": {"kills": 0, "gun_kills": 0, "best_streak": 0, "evasions": 0, "wins": 0},
			"unlocked": {},
		}
	return data.planes[key]

static func get_skin_meta(slug: String) -> Dictionary:
	for s in SKIN_CATALOG:
		if s.slug == slug:
			return s
	return SKIN_CATALOG[0]

static func get_achievement_def(ach_id: String) -> Dictionary:
	for a in ACHIEVEMENT_DEFS:
		if a.id == ach_id:
			return a
	return {}

static func get_skin_glb_path(plane_type: int, skin_slug: String) -> String:
	var meta: Dictionary = AIRCRAFT_META.get(clampi(plane_type, 0, 5), AIRCRAFT_META[0])
	if skin_slug == "default" or skin_slug.is_empty():
		return "res://planes/%s.glb" % meta.prefix
	return "res://planes/skins/%s/%s-%s.glb" % [meta.folder, meta.prefix, skin_slug]

static func get_skin_detail_path(skin_slug: String) -> String:
	if skin_slug == "default" or skin_slug.is_empty():
		return ""
	return "res://planes/skins/finishes/%s-detail.png" % skin_slug

static func get_skin_thumb_path(plane_type: int, skin_slug: String) -> String:
	var meta: Dictionary = AIRCRAFT_META.get(clampi(plane_type, 0, 5), AIRCRAFT_META[0])
	var slug := skin_slug if not skin_slug.is_empty() else "default"
	return "res://planes/skins/%s/thumb_%s.png" % [meta.folder, slug]

func is_achievement_unlocked(plane_type: int, ach_id: String) -> bool:
	var bucket := _plane_bucket(plane_type)
	return bucket.unlocked.has(ach_id)

func get_achievement_date(plane_type: int, ach_id: String) -> String:
	var bucket := _plane_bucket(plane_type)
	return str(bucket.unlocked.get(ach_id, ""))

func get_achievement_progress(plane_type: int, ach_id: String) -> Dictionary:
	var def := get_achievement_def(ach_id)
	if def.is_empty():
		return {"current": 0, "target": 1, "ratio": 0.0, "unlocked": false}
	var bucket := _plane_bucket(plane_type)
	var unlocked: bool = bucket.unlocked.has(ach_id)
	var target: int = maxi(1, int(def.target))
	var cur: int = target if unlocked else mini(target, int(bucket.stats.get(def.stat, 0)))
	return {
		"current": cur,
		"target": target,
		"ratio": clampf(float(cur) / float(target), 0.0, 1.0),
		"unlocked": unlocked,
	}

func is_skin_unlocked(plane_type: int, skin_slug: String) -> bool:
	if skin_slug == "default" or skin_slug.is_empty():
		return true
	var meta := get_skin_meta(skin_slug)
	var ach_id: String = str(meta.get("achievement_id", ""))
	if ach_id.is_empty():
		return true
	return is_achievement_unlocked(plane_type, ach_id)

func get_equipped_skin(plane_type: int) -> String:
	var bucket := _plane_bucket(plane_type)
	var eq := str(bucket.get("equipped", "default"))
	return eq if is_skin_unlocked(plane_type, eq) else "default"

func equip_skin(plane_type: int, skin_slug: String) -> bool:
	if not is_skin_unlocked(plane_type, skin_slug):
		return false
	var bucket := _plane_bucket(plane_type)
	bucket["equipped"] = skin_slug
	save_data()
	return true

func _evaluate_unlocks(plane_type: int) -> Array[Dictionary]:
	var bucket := _plane_bucket(plane_type)
	var newly_unlocked: Array[Dictionary] = []
	var today := Time.get_date_string_from_system()
	for def in ACHIEVEMENT_DEFS:
		if bucket.unlocked.has(def.id):
			continue
		var val: int = int(bucket.stats.get(def.stat, 0))
		if val >= int(def.target):
			bucket.unlocked[def.id] = today
			var smeta := get_skin_meta(def.skin)
			var pmeta: Dictionary = AIRCRAFT_META[clampi(plane_type, 0, 5)]
			newly_unlocked.append({
				"plane_type": plane_type,
				"plane_name": pmeta.short,
				"achievement_id": def.id,
				"title": def.title,
				"skin_slug": def.skin,
				"skin_name": smeta.name,
				"rarity": def.rarity,
			})
	return newly_unlocked

func record_kill(plane_type: int, weapon_name: String, current_streak: int = 1) -> Array[Dictionary]:
	var bucket := _plane_bucket(plane_type)
	bucket.stats["kills"] = int(bucket.stats.get("kills", 0)) + 1
	var w_low := weapon_name.to_lower()
	if "gun" in w_low or "cannon" in w_low:
		bucket.stats["gun_kills"] = int(bucket.stats.get("gun_kills", 0)) + 1
	if current_streak > int(bucket.stats.get("best_streak", 0)):
		bucket.stats["best_streak"] = current_streak
	var unlocked := _evaluate_unlocks(plane_type)
	save_data()
	return unlocked

func record_missile_evasion(plane_type: int) -> Array[Dictionary]:
	var bucket := _plane_bucket(plane_type)
	bucket.stats["evasions"] = int(bucket.stats.get("evasions", 0)) + 1
	var unlocked := _evaluate_unlocks(plane_type)
	save_data()
	return unlocked

func record_match_win(plane_type: int, kills_in_match: int = 0) -> Array[Dictionary]:
	var bucket := _plane_bucket(plane_type)
	if kills_in_match >= 1:
		bucket.stats["wins"] = int(bucket.stats.get("wins", 0)) + 1
	var unlocked := _evaluate_unlocks(plane_type)
	save_data()
	return unlocked

func get_plane_unlocked_skin_count(plane_type: int) -> int:
	var count := 0
	for s in SKIN_CATALOG:
		if is_skin_unlocked(plane_type, s.slug):
			count += 1
	return count

func get_summary_stats() -> Dictionary:
	var total := AIRCRAFT_META.size() * ACHIEVEMENT_DEFS.size()
	var completed := 0
	var rarity_done := {"COMMON": 0, "RARE": 0, "EPIC": 0, "LEGENDARY": 0, "MYTHIC": 0}
	var rarity_tot := {"COMMON": 0, "RARE": 0, "EPIC": 0, "LEGENDARY": 0, "MYTHIC": 0}
	for p_type in AIRCRAFT_META:
		for def in ACHIEVEMENT_DEFS:
			var r: String = str(def.rarity)
			rarity_tot[r] = int(rarity_tot.get(r, 0)) + 1
			if is_achievement_unlocked(p_type, def.id):
				completed += 1
				rarity_done[r] = int(rarity_done.get(r, 0)) + 1
	var total_skins := AIRCRAFT_META.size() * SKIN_CATALOG.size()
	var unlocked_skins := AIRCRAFT_META.size() + completed
	return {
		"completed": completed,
		"total": total,
		"percent": (float(completed) / float(maxi(1, total))) * 100.0,
		"rarity_done": rarity_done,
		"rarity_tot": rarity_tot,
		"unlocked_skins": unlocked_skins,
		"total_skins": total_skins,
	}

func get_plane_stats_snapshot(plane_type: int) -> Dictionary:
	var bucket := _plane_bucket(plane_type)
	return {
		"stats": bucket.stats.duplicate(true),
		"unlocked": bucket.unlocked.duplicate(true),
	}

func record_last_match(summary: Dictionary) -> void:
	data["last_match"] = summary.duplicate(true)
	save_data()

func get_last_match() -> Dictionary:
	var lm = data.get("last_match", {})
	return lm if lm is Dictionary else {}

func save_data() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "  "))

func load_data() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not (parsed is Dictionary):
		return
	var saved_planes = parsed.get("planes", {})
	if saved_planes is Dictionary:
		for p_type in AIRCRAFT_META:
			var key := str(p_type)
			if saved_planes.has(key) and saved_planes[key] is Dictionary:
				var sp: Dictionary = saved_planes[key]
				var bucket := _plane_bucket(p_type)
				bucket["equipped"] = str(sp.get("equipped", "default"))
				if sp.get("stats") is Dictionary:
					for sk in bucket.stats:
						bucket.stats[sk] = int(sp.stats.get(sk, 0))
				if sp.get("unlocked") is Dictionary:
					bucket["unlocked"] = sp.unlocked.duplicate()
	if parsed.get("last_match") is Dictionary:
		data["last_match"] = parsed.last_match.duplicate(true)
