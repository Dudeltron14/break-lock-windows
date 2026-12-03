extends RefCounted
## Stateless networking, lobby origin URL, Tailscale IPv4, and callsign helpers
## extracted from main.gd (strangler modularization).

static func detect_lobby_origin(default_origin: String, cfg_path: String) -> String:
	if OS.has_feature("web") and ClassDB.class_exists(&"JavaScriptBridge"):
		var js_orig = JavaScriptBridge.eval("window.location.origin")
		if js_orig is String and not String(js_orig).strip_edges().is_empty():
			return String(js_orig).strip_edges().trim_suffix("/")
	if FileAccess.file_exists(cfg_path):
		var saved := FileAccess.get_file_as_string(cfg_path).strip_edges().trim_suffix("/")
		if not saved.is_empty():
			return saved
	return default_origin

static func normalize_lobby_origin(raw: String, fallback_origin: String) -> String:
	var s := raw.strip_edges().trim_suffix("/")
	if s.is_empty():
		return fallback_origin
	var low := s.to_lower()
	if low.begins_with("http://"):
		return "http://" + s.substr(7)
	if low.begins_with("https://"):
		return "https://" + s.substr(8)
	if low.begins_with("127.0.0.1") or low.begins_with("localhost"):
		return "http://" + s
	return "https://" + s

static func ws_url_for_room(origin: String, code: String, fallback_origin: String) -> String:
	var norm := normalize_lobby_origin(origin, fallback_origin)
	var ws_base := norm.replace("https://", "wss://").replace("http://", "ws://")
	return "%s/ws/%s" % [ws_base, code.strip_edges().to_upper()]

static func build_room_invite_url(origin: String, room_code: String) -> String:
	var clean_code := room_code.strip_edges().to_upper()
	if clean_code.is_empty():
		return ""
	return "%s/?room=%s" % [origin.strip_edges().trim_suffix("/"), clean_code]

static func tailscale_ipv4(interfaces: Array) -> String:
	for adapter in interfaces:
		if "tailscale" not in (str(adapter.get("name", "")) + " " + str(adapter.get("friendly", ""))).to_lower():
			continue
		for ip in adapter.get("addresses", []):
			var candidate := str(ip)
			if candidate.is_valid_ip_address() and ":" not in candidate:
				return candidate
	return ""

static func sanitize_username(raw: String, fallback: String = "Pilot") -> String:
	var clean := raw.replace("\r", "").replace("\n", "").replace("\t", " ").strip_edges()
	var out := ""
	for i in clean.length():
		var ch := clean.unicode_at(i)
		if ch >= 32 and ch <= 126:
			out += char(ch)
	out = out.strip_edges().substr(0, 18)
	return out if not out.is_empty() else fallback
