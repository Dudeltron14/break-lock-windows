extends RefCounted
## Multi-slot custom race course persistence with atomic .tmp/.bak writes and
## backward-compatible fallback reads from legacy user://course*.json files.

const SLOTS: Array[String] = ["slot_1", "slot_2", "slot_3"]
const SLOT_LABELS: Array[String] = ["SLOT 1  (DEFAULT)", "SLOT 2", "SLOT 3"]
const DEFAULT_SLOT := "slot_1"
const MAX_COURSE_BYTES := 8192

static func sanitize_id(raw: String, fallback: String) -> String:
	var s := raw.strip_edges().to_lower()
	var out := ""
	for i in s.length():
		var ch := s.unicode_at(i)
		var is_az := ch >= 97 and ch <= 122
		var is_09 := ch >= 48 and ch <= 57
		if is_az or is_09 or ch == 95 or ch == 45: # a-z, 0-9, _, -
			out += char(ch)
	if out.is_empty():
		return fallback
	return out.substr(0, 32)

static func sanitize_slot(slot: String) -> String:
	var clean := sanitize_id(slot, DEFAULT_SLOT)
	return clean if clean in SLOTS else DEFAULT_SLOT

static func legacy_path(map_id: String) -> String:
	var id := sanitize_id(map_id, "big_sur")
	return "user://course.json" if id == "big_sur" else "user://course_%s.json" % id

static func slot_path(map_id: String, slot: String = DEFAULT_SLOT) -> String:
	var id := sanitize_id(map_id, "big_sur")
	var s := sanitize_slot(slot)
	return "user://courses/%s/%s.json" % [id, s]

static func _candidate_paths(map_id: String, slot: String) -> Array[String]:
	var sp := slot_path(map_id, slot)
	var out: Array[String] = [sp, sp + ".bak"]
	if sanitize_slot(slot) == DEFAULT_SLOT:
		var lp := legacy_path(map_id)
		out.append(lp)
		out.append(lp + ".bak")
	return out

static func read_course(map_id: String, validator: Callable, slot: String = DEFAULT_SLOT) -> Array:
	var id := sanitize_id(map_id, "big_sur")
	for path in _candidate_paths(id, slot):
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > MAX_COURSE_BYTES:
			continue
		var parser := JSON.new()
		if parser.parse(file.get_as_text()) != OK:
			continue
		var data: Variant = parser.data
		if not (data is Dictionary) or data.get("version") != 1 or not (data.get("gates") is Array):
			continue
		if str(data.get("map", "big_sur")) != id:
			continue
		var points: Array = []
		var valid := true
		for entry in data.gates:
			if not (entry is Array) or entry.size() != 3:
				valid = false
				break
			for component in entry:
				if not (component is float or component is int):
					valid = false
			if not valid:
				break
			points.append(Vector3(float(entry[0]), float(entry[1]), float(entry[2])))
		if valid and validator.call(points, 2, id):
			return points
	return []

static func save_course(map_id: String, gates: Array, validator: Callable, slot: String = DEFAULT_SLOT) -> bool:
	var id := sanitize_id(map_id, "big_sur")
	if not validator.call(gates, 2, id):
		return false
	var target_res := slot_path(id, slot)
	var target_abs := ProjectSettings.globalize_path(target_res)
	var parent_dir := target_abs.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent_dir):
		if DirAccess.make_dir_recursive_absolute(parent_dir) != OK:
			return false
	var tmp_res := target_res + ".tmp"
	var file := FileAccess.open(tmp_res, FileAccess.WRITE)
	if file == null:
		return false
	var points := []
	for point in gates:
		points.append([point.x, point.y, point.z])
	file.store_string(JSON.stringify({"version": 1, "map": id, "slot": sanitize_slot(slot), "gates": points}))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	var tmp_abs := ProjectSettings.globalize_path(tmp_res)
	if not ok:
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)
		return false
	var bak_abs := target_abs + ".bak"
	if FileAccess.file_exists(target_abs):
		if FileAccess.file_exists(bak_abs):
			DirAccess.remove_absolute(bak_abs)
		if DirAccess.rename_absolute(target_abs, bak_abs) != OK:
			if FileAccess.file_exists(tmp_abs):
				DirAccess.remove_absolute(tmp_abs)
			return false
	if DirAccess.rename_absolute(tmp_abs, target_abs) != OK:
		if FileAccess.file_exists(bak_abs):
			DirAccess.rename_absolute(bak_abs, target_abs)
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)
		return false
	return true

static func list_saved_slots(map_id: String, validator: Callable) -> Array[String]:
	var found: Array[String] = []
	for s in SLOTS:
		if not read_course(map_id, validator, s).is_empty():
			found.append(s)
	return found

static func delete_course(map_id: String, slot: String = DEFAULT_SLOT) -> bool:
	var deleted := false
	for path in _candidate_paths(map_id, slot):
		if FileAccess.file_exists(path):
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK:
				deleted = true
	return deleted
