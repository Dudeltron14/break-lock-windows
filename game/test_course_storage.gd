extends SceneTree

const CourseStorage := preload("res://course_storage.gd")
const NetworkUtils := preload("res://network_utils.gd")

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, msg: String) -> bool:
	if not ok:
		push_error("COURSE_STORAGE_TEST_FAIL: " + msg)
		quit(1)
	return ok

func _dummy_valid(points: Array, minimum: int = 2, _map_id: String = "") -> bool:
	if points.size() < minimum:
		return false
	for p in points:
		if not (p is Vector3) or not p.is_finite():
			return false
	return true

func _cleanup_map(map_id: String) -> void:
	for s in CourseStorage.SLOTS:
		for ext in ["", ".bak", ".tmp"]:
			var p := ProjectSettings.globalize_path(CourseStorage.slot_path(map_id, s) + ext)
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(p)
	for ext in ["", ".bak"]:
		var lp := ProjectSettings.globalize_path(CourseStorage.legacy_path(map_id) + ext)
		if FileAccess.file_exists(lp):
			DirAccess.remove_absolute(lp)

func _run() -> void:
	var test_map := "test_slot_arena"
	_cleanup_map(test_map)
	var val := Callable(self, "_dummy_valid")

	# 1. Path traversal / slot sanitization
	if not _check(CourseStorage.sanitize_slot("../../evil") == "slot_1", "Path traversal slot must fall back to slot_1"): return
	if not _check(CourseStorage.sanitize_slot("slot_2") == "slot_2", "Valid slot_2 must pass sanitization"): return
	if not _check(CourseStorage.sanitize_id("../bad/map", "big_sur") == "badmap", "sanitize_id must strip path separators"): return

	# 2. Legacy backward-compatible fallback on slot_1
	var legacy_pts := [Vector3(10, 200, 30), Vector3(250, 220, -180)]
	var lf := FileAccess.open(CourseStorage.legacy_path(test_map), FileAccess.WRITE)
	lf.store_string(JSON.stringify({"version": 1, "map": test_map, "gates": [[10, 200, 30], [250, 220, -180]]}))
	lf.close()
	var loaded_legacy := CourseStorage.read_course(test_map, val, "slot_1")
	if not _check(loaded_legacy == legacy_pts, "slot_1 must fall back to legacy user://course_<map>.json"): return
	if not _check(CourseStorage.read_course(test_map, val, "slot_2").is_empty(), "slot_2 must NOT read legacy slot_1 file"): return

	# 3. Independent multi-slot save/load (slot_1, slot_2, slot_3)
	var s1_pts := [Vector3(0, 150, 0), Vector3(400, 180, -300)]
	var s2_pts := [Vector3(-100, 300, 50), Vector3(120, 320, -500), Vector3(500, 340, -100)]
	var s3_pts := [Vector3(50, 250, 250), Vector3(-250, 260, -250)]
	if not _check(CourseStorage.save_course(test_map, s1_pts, val, "slot_1"), "Save slot_1 must succeed"): return
	if not _check(CourseStorage.save_course(test_map, s2_pts, val, "slot_2"), "Save slot_2 must succeed"): return
	if not _check(CourseStorage.save_course(test_map, s3_pts, val, "slot_3"), "Save slot_3 must succeed"): return
	if not _check(CourseStorage.read_course(test_map, val, "slot_1") == s1_pts, "slot_1 save must override legacy fallback"): return
	if not _check(CourseStorage.read_course(test_map, val, "slot_2") == s2_pts, "slot_2 must reload independently"): return
	if not _check(CourseStorage.read_course(test_map, val, "slot_3") == s3_pts, "slot_3 must reload independently"): return
	if not _check(CourseStorage.list_saved_slots(test_map, val) == ["slot_1", "slot_2", "slot_3"], "list_saved_slots must find all 3 slots"): return

	# 4. Atomic .bak fallback when primary slot file is corrupted
	var s1_pts_v2 := [Vector3(0, 160, 10), Vector3(410, 190, -310)]
	if not _check(CourseStorage.save_course(test_map, s1_pts_v2, val, "slot_1"), "Overwrite slot_1 must rotate previous to .bak"): return
	var bad := FileAccess.open(CourseStorage.slot_path(test_map, "slot_1"), FileAccess.WRITE)
	bad.store_string("{corrupt json")
	bad.close()
	if not _check(CourseStorage.read_course(test_map, val, "slot_1") == s1_pts, "Corrupt primary must recover from .bak"): return

	# 4b. Reject wrong-map JSON and oversized (>8192B) JSON
	var wrong_map := FileAccess.open(CourseStorage.slot_path(test_map, "slot_3"), FileAccess.WRITE)
	wrong_map.store_string(JSON.stringify({"version": 1, "map": "other_map", "gates": [[0, 100, 0], [500, 100, 0]]}))
	wrong_map.close()
	if not _check(CourseStorage.read_course(test_map, val, "slot_3").is_empty(), "Wrong-map JSON must be rejected"): return
	var huge := FileAccess.open(CourseStorage.slot_path(test_map, "slot_3"), FileAccess.WRITE)
	huge.store_string(" ".repeat(9000))
	huge.close()
	if not _check(CourseStorage.read_course(test_map, val, "slot_3").is_empty(), "Oversized (>8192B) JSON must be rejected"): return

	# 5. NetworkUtils extracted helpers verification
	if not _check(NetworkUtils.normalize_lobby_origin("play.dudeltron14.win/", "https://x") == "https://play.dudeltron14.win", "normalize_lobby_origin https"): return
	if not _check(NetworkUtils.normalize_lobby_origin("HTTPS://Example.com/", "https://x") == "https://Example.com", "normalize_lobby_origin uppercase HTTPS"): return
	if not _check(NetworkUtils.normalize_lobby_origin("127.0.0.1:8080", "https://x") == "http://127.0.0.1:8080", "normalize_lobby_origin localhost http"): return
	if not _check(NetworkUtils.ws_url_for_room("https://play.dudeltron14.win", "ab12c", "https://x") == "wss://play.dudeltron14.win/ws/AB12C", "ws_url_for_room wss"): return
	if not _check(NetworkUtils.build_room_invite_url("https://play.dudeltron14.win/", "f7k9m") == "https://play.dudeltron14.win/?room=F7K9M", "build_room_invite_url"): return
	if not _check(NetworkUtils.build_room_invite_url("https://play.dudeltron14.win", "") == "", "empty room code must return empty invite URL"): return
	var test_cfg := "user://test_lobby_origin_tmp.cfg"
	var cfg_abs := ProjectSettings.globalize_path(test_cfg)
	if FileAccess.file_exists(cfg_abs): DirAccess.remove_absolute(cfg_abs)
	if not _check(NetworkUtils.detect_lobby_origin("https://default.test", test_cfg) == "https://default.test", "detect_lobby_origin fallback"): return
	var cf := FileAccess.open(test_cfg, FileAccess.WRITE)
	cf.store_string("https://custom.test/\n")
	cf.close()
	if not _check(NetworkUtils.detect_lobby_origin("https://default.test", test_cfg) == "https://custom.test", "detect_lobby_origin cfg override"): return
	DirAccess.remove_absolute(cfg_abs)
	if not _check(NetworkUtils.sanitize_username("  Ace\nPilot\t12345678901234567890 ") == "AcePilot 123456789", "sanitize_username"): return
	var sample_ifaces := [
		{"name": "eth0", "friendly": "Ethernet", "addresses": ["100.80.1.2"]},
		{"name": "tailscale0", "friendly": "Tailscale", "addresses": ["fd7a:115c::1", "100.99.4.5"]},
	]
	if not _check(NetworkUtils.tailscale_ipv4(sample_ifaces) == "100.99.4.5", "tailscale_ipv4"): return

	_cleanup_map(test_map)
	print("COURSE_STORAGE_AND_NETWORK_UTILS_TEST passed (3-slot isolation, legacy fallback, .bak recovery, path safety, NetworkUtils)")
	quit(0)
