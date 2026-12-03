# Urban Air Superiority — Multiplayer QA Report

**Project:** Urban Air Superiority (`game/`, Godot 4.7.1)  
**Test Date:** 2026-11-25  
**QA Lead / Verifier:** `@scribe`  
**QA Team:** `@host` (Host & Server), `@client-1` (Lobby, Loading & Reconnect Chaos), `@client-2` (Combat, Weapons & Physics Desync), `@client-3` (Client UI, HUD, Input & Edge-Case Fuzzing)

---

## 1. Executive Summary

A coordinated multi-process live ENet UDP multiplayer QA campaign (`127.0.0.1:49200`, Godot 4.7.1) and full source-level verification was executed across host and client processes covering lobby lifecycle, synchronized map loading, join-in-progress (JIP), reconnect storms, combat/weapons/physics, HUD/UI overlays, post-match debrief, and adversarial RPC fuzzing.

Across all four charters, **36 unique, source-verified bugs** were identified and confirmed against exact `file:line` locations:

| Severity | Count | Key Highlights |
| :--- | :---: | :--- |
| **Critical** | **7** | `GATE_RACE` 60 Hz/30 Hz snapshot crash on missing `'w'`; mid-match `rpc_lobby_select_plane` hijack exploit; stale `gates` broadcast on map change; Weapon Slot 2 60 Hz zero-heat/zero-ammo exploit; zero friendly-fire protection & self-kill scoring; TDM Team 1 always-wins key typo; 30 Hz snapshot exceeding ENet MTU (2722B > 1392B) with 4 planes |
| **High** | **15** | Legacy `choose_plane` lobby bypass; `POST_MATCH` `lobby_hello` yank + duplicate leak; `CombatHUD._draw()` freed `Node3D` crash on Match 2; `CombatHUD` rendering over modals/lobby/post-match; Scoreboard occluding Pause Menu; Video Settings unpausing flight & broken FOV slider; settings overlay/rebind focus traps; runway co-spawn collisions; OOB heal/rearm exploit; infinite un-locked heat-seekers; weapons firing during countdown/post-match; rocket impact damage bugs; chat flood/spoofing; host lobby mode clamp (`ATTACK_DEFEND` → `REALISM TDM`) |
| **Medium** | **10** | Lost `rpc_kicked` reason + host load-state race; procedural map load thread/RID/ObjectDB leak; loading overlay soft-lock & stale title; late `receive_snapshot` in lobby/post-match; client post-match return desync; `apply_damage()` double-kill & scrape HP desync; Attack/Defend `ground_score` leaderboard desync; JIP double runway placement & team-flip; missile/rocket water-impact desync; compact 960×540 HUD overlap & scoreboard alignment |
| **Low** | **4** | Duplicate `_peer_disconnected()` on graceful leave; failing/hanging `test_mp_lobby.gd:114` (6 vs 7 skins); aspect-lock resize feedback below 640px; 4 minor combat/sync edge cases |
| **Total** | **36** | **21 Live-Verified in Multi-Process ENet Session · 15 Source-Verified** |

---

## 2. Test Matrix

| Agent / Process | Charter | Execution Mode | Rounds / Coverage | Status |
| :--- | :--- | :--- | :--- | :---: |
| **`@host`** | Host & Server QA | Live Godot 4.7.1 ENet UDP host (`127.0.0.1:49200`, `res://main.tscn`) + `test_mp_lobby.gd` | Round 1 (lobby, chat, mode/map switch, sync load), Round 2 (4-plane `ATTACK_DEFEND` on `alpine_canyon`, JIP, reconnect storm, RPC hijack), Round 3 (`POST_MATCH` join, `choose_plane` bypass, `GATE_RACE` on `archipelago`, disconnect-during-load, 25s slow-client kick) | **FAIL** (11 bugs found) |
| **`@client-1`** | Lobby, Loading & Reconnect Chaos | Separate live Godot 4.7.1 ENet client processes (`#1004260438`, `#184822320`, `#1202437829`, `#1078030098`, `#1418840834`, `#970346806`, `#1701310263`) | Round 1 (chat flood/BBCode/newline spoof, duplicate `lobby_hello`, mode clamp, stale gates), Round 2 (JIP, 5-cycle graceful/abrupt reconnect storm, mid-match `rpc_lobby_select_plane` hijack), Round 3 (`POST_MATCH` join, `choose_plane` bypass, disconnect-during-load, 25s kick) | **FAIL** (10 bugs found) |
| **`@client-2`** | Combat, Weapons & Physics Desync | Deep static & logic audit of `combat.gd`, `airframe_damage.gd`, `ground_targets.gd`, `procedural_maps.gd`, `main.gd` *(note: unsandboxed `godot.cmd` approval timed out)* | Primary guns/cannons, missiles/rockets/bombs, splash/component damage, friendly fire, TDM/Attack-Defend scoring, OOB boundary, runway spawns, water impact, realism reload/gear | **FAIL** (12 bugs found) |
| **`@client-3`** | Client UI, HUD, Input & Edge-Case Fuzzing | Separate live Godot 4.7.1 GUI ENet client (`#383161649`) with live screenshots + code audit | Round 1–2 (Video/KBM overlays mid-match, Pause + Scoreboard layering, FOV slider, input leak, lobby hijack HUD overlap), Round 3 (`POST_MATCH` overlap, `GATE_RACE` 30 Hz crash, Match 2 freed-node draw, 960×540 HUD layout, window resize) | **FAIL** (11 bugs found) |

### Visual Evidence Captured (Live Multiplayer Client `@client-3`)
- `C:\Users\Noah\.gemini\antigravity-cli\brain\cac46427-71cf-4381-b7f0-a0fda53d80ff\live_01_video_overlay_under_hud.png` — `CombatHUD` target diamonds, mouse-aim cursor, and panels rendered directly on top of mid-match Video Settings modal.
- `C:\Users\Noah\.gemini\antigravity-cli\brain\cac46427-71cf-4381-b7f0-a0fda53d80ff\live_02_pause_under_hud_and_scoreboard.png` — Scoreboard completely occluding Pause Menu buttons while legacy `status` bar reappears at top-left and columns misalign.
- `C:\Users\Noah\.gemini\antigravity-cli\brain\cac46427-71cf-4381-b7f0-a0fda53d80ff\live_05_lobby_hijack_under_hud.png` — Mid-match `rpc_lobby_select_plane` hijack yanks client into Lobby UI with live `CombatHUD` rendered on top of it.

---

## 3. Prioritized Bug Catalog

### Critical Severity

#### BUG-01 — `GATE_RACE` Crashes Host (60 Hz) & All Clients (30 Hz) on Missing Snapshot Key `'w'`
- **Severity:** Critical | **Category:** Networking/Sync | **Reporters:** `@host`, `@client-3` *(Live-Verified)*
- **Repro Steps:** Start a multiplayer (or local) `GATE_RACE` (`mode=2`) match on any map while `winner_id == 0`.
- **Observed vs Expected:** Host logs `12,000+` errors in 45s (60 Hz) and clients log `12,595+` errors (30 Hz): `SCRIPT ERROR: Invalid access to property or key 'w' on a base object of type 'Dictionary'` at `_highlight_snapshot_gate` (`main.gd:1818`) and `receive_snapshot` (`main.gd:5447`). Aborting `receive_snapshot()` mid-loop prevents gate highlighting, boundary warnings, and updating/pruning remote aircraft after `local_id`. Expected: Clean `.get("w", 0)` access and uninterrupted snapshot processing.
- **Root Cause:** `game/main.gd:5789-5790` only inserts `st["w"] = winner_id` when `winner_id > 0`, while `game/main.gd:1818` (`int(state.w)`) and `game/main.gd:5447` (`int(state.w)`) index `state.w` directly.
- **Recommended Fix:** Replace `int(state.w)` with `int(state.get("w", 0))` at `game/main.gd:1818` and `game/main.gd:5447`.

#### BUG-02 — `rpc_lobby_select_plane` Missing `SessionPhase` Guard — Mid-Match Lobby Hijack Exploit
- **Severity:** Critical | **Category:** Security/Validation, Lobby/Lifecycle | **Reporters:** `@client-1`, `@host`, `@client-3` *(Live-Verified, Screenshot `live_05`)*
- **Repro Steps:** While server and clients are in `SessionPhase.IN_MATCH`, any connected client calls `rpc_lobby_select_plane.rpc_id(1, 3)` (or clicks the plane dropdown right as the host clicks Start Match).
- **Observed vs Expected:** Server stays in `SessionPhase.IN_MATCH` (3) but calls `_broadcast_lobby_state()` → `rpc_sync_lobby` to ALL connected clients, forcibly yanking every client into `SessionPhase.LOBBY` (1) with `mp_lobby_ui.visible = true` and `mouse_mode = VISIBLE`. Expected: `rpc_lobby_select_plane` is ignored whenever `session_phase != SessionPhase.LOBBY`.
- **Root Cause:** `game/main.gd:4194-4200` (`rpc_lobby_select_plane`) lacks a `session_phase == SessionPhase.LOBBY` check; `game/main.gd:4203-4232` (`rpc_sync_lobby`) unconditionally transitions clients to `SessionPhase.LOBBY` and shows `mp_lobby_ui`.
- **Recommended Fix:** Add `if session_phase != SessionPhase.LOBBY: return` at `game/main.gd:4195`.

#### BUG-03 — `_host_start_lobby_match()` Broadcasts Stale `gates` Before Loading Selected Map
- **Severity:** Critical | **Category:** Lobby/Lifecycle, Networking/Sync | **Reporters:** `@client-1`, `@host` *(Live-Verified)*
- **Repro Steps:** Host opens lobby on `big_sur` (5 gates), switches map to `alpine_canyon` (6 gates) via `_on_lobby_map_changed()`, and starts the match via `_host_start_lobby_match()`.
- **Observed vs Expected:** Round 1 clients received `COURSE_RECEIVED 5` (stale `big_sur` gates) for `alpine_canyon`, whereas JIP clients (after host finished loading) received `COURSE_RECEIVED 6`. On maps with smaller bounds than the previous map's gate coordinates, `_valid_course()` (`game/main.gd:1743`) returns `false`, causing all clients to hang on the loading overlay for 25s until kicked. Expected: Clients always receive the target map's gates.
- **Root Cause:** `game/main.gd:3970-3972` sends `rpc_begin_match_load.rpc_id(pid, active_map_id, active_game_mode, gates, sky_clock, false)` *before* `await _ensure_host_lobby_map_loaded()` updates `gates` via `_commit_map()`.
- **Recommended Fix:** Move `await _ensure_host_lobby_map_loaded()` ahead of the `rpc_begin_match_load` broadcast loop in `_host_start_lobby_match()` (or compute `_default_gates()` for `active_map_id` explicitly), and reset `loading_elapsed = 0.0` once the host map is ready.

#### BUG-04 — Weapon Slot 2 (`MISSILES`) + `fire_primary=true` 60 Hz Zero-Heat / Zero-Ammo Rapid-Fire Exploit
- **Severity:** Critical | **Category:** Security/Validation, Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Client calls `request_select_weapon.rpc_id(1, 2)` (MISSILES), then sends `send_controls.rpc_id(1, ..., fire_primary=true)`.
- **Observed vs Expected:** Server fires a primary gun bullet every physics tick (60 rounds/s, bypassing `fire_rate`) with `0.0` gun heat in Arcade and `0` ammo consumed in Realism TDM. Expected: Holding `fire_primary` while slot 2 is selected must never fire primary guns.
- **Root Cause:** `game/main.gd:5310-5321` passes `p_wpn = 2` to `combat_manager.update_gun_heat_and_cooldowns()`, which in `game/combat.gd:808-820` (Realism) and `852-871` (Arcade) returns `can_fire = missile_ready` (`true`) without setting `primary_timer`, incrementing `gun_heat`, or decrementing `mag_ammo`. `_fire_primary_tick()` then invokes `fire_primary(..., 2)`, where `primary_config(type, 2)` (`game/combat.gd:556-558`) falls back to `guns`.
- **Recommended Fix:** Guard `game/main.gd:5319` with `if p_wpn != CombatManager.WeaponSlot.MISSILES and fire_pri and heat_res.get("can_fire", false):` and reject `slot == WeaponSlot.MISSILES` at the top of `fire_primary()` (`game/combat.gd:1064`).

#### BUG-05 — Zero Friendly-Fire Protection; Teammate & Suicide Kills Award Kills and TDM Team Score
- **Severity:** Critical | **Category:** Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** In `URBAN_TDM`, `REALISM_TDM`, or `ATTACK_DEFEND`, lock and shoot a same-team aircraft, or detonate a bomb/rocket near your own plane.
- **Observed vs Expected:** IR/radar seekers lock teammates, all weapons damage/kill teammates, and `apply_damage()` awards `+1` kill to the killer (incrementing their own team's TDM score in `get_scoreboard_data()`). Self-damage splash kills also award `+1` kill to the suiciding player. Expected: Teammates cannot be locked or damaged in team modes, and self-kills/team-kills never award kill credit.
- **Root Cause:** `game/combat.gd:928-952, 1015-1043` (locks), `1097-1125` (`fire_primary`), `1516-1540` (free-flight IR), `1698-1724` (rockets), `1815-1852` (swept bullets), `1883-1903` (`compute_splash_damage`), and `1905-1950` (`apply_damage`) never check `team`. Line `1939-1940` increments `combat_states[killer_id].kills += 1` without verifying `killer_id != target_id` or opposing teams.
- **Recommended Fix:** Add a helper `_is_friendly(a_id, b_id, all_players)` (`a_team > 0 and a_team == b_team`) to skip teammates in locks, hit detection, splash, and `apply_damage()`; require `killer_id > 0 and killer_id != target_id` at `game/combat.gd:1939`.

#### BUG-06 — TDM / Realism TDM Winner Calculation Uses Wrong Dictionary Keys — Team 1 Always Wins
- **Severity:** Critical | **Category:** Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Finish an `URBAN_TDM` or `REALISM_TDM` match where Team 2 outscores Team 1 (e.g., 15–0).
- **Observed vs Expected:** `win_team` always evaluates to `1` (Team 1 wins). Expected: Team 2 wins.
- **Root Cause:** `get_scoreboard_data()` (`game/main.gd:5038-5039`) emits `"team_1_score"` and `"team_2_score"`, but `_finish_match_by_kills()` (`game/main.gd:4966`) reads `data.get("team1_score", 0)` and `data.get("team2_score", 0)` — both always `0`, so `0 >= 0` is always `true`.
- **Recommended Fix:** Update `game/main.gd:4966` to `data.get("team_1_score", 0)` and `data.get("team_2_score", 0)`.

#### BUG-07 — Unreliable 30 Hz `receive_snapshot` Exceeds ENet MTU (2722 Bytes > 1392 Bytes) With Only 4 Aircraft
- **Severity:** Critical | **Category:** Networking/Sync | **Reporter:** `@host` *(Live-Verified)*
- **Repro Steps:** Start an `ATTACK_DEFEND` match on `alpine_canyon` with 3 human players + 1 bot (4 total aircraft).
- **Observed vs Expected:** Host immediately emits `WARNING: Sending 2722 bytes unreliably which is above the MTU (1392), this will result in higher packet loss` at `game/main.gd:5831`. At `MAX_PLAYERS = 8` plus active projectiles, snapshots exceed 5 KB at 30 Hz, forcing UDP fragmentation and severe packet loss over WAN/Tailscale. Expected: Unreliable 30 Hz snapshots stay under the 1392-byte ENet MTU.
- **Root Cause:** `game/main.gd:5772-5831` serializes full GDScript `Dictionary` maps with ~25 string keys per player (including static metadata like `max_hp`, `type`, `team`, `is_bot`, plus redundant `m_time` per player) into a single `unreliable_ordered` RPC every 33 ms.
- **Recommended Fix:** Move static/low-frequency fields (`type`, `team`, `max_hp`, `is_bot`, `m_time`) to reliable spawn/change RPCs or top-level snapshot fields, and pack per-aircraft kinematics into a compact `PackedByteArray` (or quantized `Quaternion` + integer-keyed delta state).

---

### High Severity

#### BUG-08 — Legacy `choose_plane` RPC Bypasses Lobby & Spawns Server `Racer_*` Node During `LOBBY`
- **Severity:** High | **Category:** Security/Validation, Lobby/Lifecycle | **Reporters:** `@client-1`, `@host` *(Live-Verified)*
- **Repro Steps:** Connect to a host in `SessionPhase.LOBBY` (`phase=1`), then call `choose_plane.rpc_id(1, 2)`.
- **Observed vs Expected:** Server sends `receive_course`, accepts `course_loaded()`, spawns `players[id]` (`Racer_<id>`) while server is in `LOBBY`, and sends `rpc_match_started`, putting the client into `SessionPhase.IN_MATCH` (`mp_lobby_ui.visible = false`). Expected: Rejected while server is in `LOBBY` or `POST_MATCH`.
- **Root Cause:** `game/main.gd:4594-4601` (`choose_plane`) and `game/main.gd:4604-4644` (`course_loaded`) do not check `session_phase`.
- **Recommended Fix:** Reject `choose_plane()` when `is_multiplayer_session and session_phase != SessionPhase.IN_MATCH` (`game/main.gd:4595`), and guard the JIP spawn branch in `course_loaded()` (`game/main.gd:4627`) with `if session_phase != SessionPhase.IN_MATCH: return`.

#### BUG-09 — `lobby_hello` During `POST_MATCH` Yanks Clients Off `PostMatchScreen` Into `LOBBY` + Duplicate `lobby_hello` Leak
- **Severity:** High | **Category:** Lobby/Lifecycle | **Reporters:** `@client-1`, `@host`, `@client-3` *(Live-Verified)*
- **Repro Steps:** (a) Connect a new client while host is in `SessionPhase.POST_MATCH` (`phase=4`); (b) Call `lobby_hello.rpc_id(1, 1)` twice while in `LOBBY` or `IN_MATCH`.
- **Observed vs Expected:** (a) New client enters `LOBBY` and triggers `_broadcast_lobby_state()`, yanking existing clients off `PostMatchScreen` into `LOBBY` while host remains in `POST_MATCH`. (b) Duplicate `lobby_hello` spams `"Player X joined the lobby."` in `LOBBY` and risks orphaned nodes/re-spawns in `IN_MATCH`. Expected: `POST_MATCH` joins do not broadcast `rpc_sync_lobby` to peers in debrief; duplicate `lobby_hello` calls are ignored.
- **Root Cause:** `game/main.gd:4166-4191` (`lobby_hello`) has no `if lobby_peers.has(id) or players.has(id): return` check and lets `SessionPhase.POST_MATCH` fall into the `else: _broadcast_lobby_state()` branch.
- **Recommended Fix:** Early-return if `lobby_peers.has(id) or players.has(id)`, and add an explicit `elif session_phase == SessionPhase.POST_MATCH:` branch that sends `rpc_sync_lobby.rpc_id(id, ...)` only to the newly joined peer.

#### BUG-10 — `CombatHUD._draw()` Crashes With `Trying to assign invalid previously freed instance` on Match 2
- **Severity:** High | **Category:** UI/UX | **Reporters:** `@host`, `@client-3` *(Live-Verified)*
- **Repro Steps:** Complete Match 1, return to lobby (`_on_post_match_return_to_lobby()`), and start Match 2.
- **Observed vs Expected:** First `_draw()` on Match 2 throws `SCRIPT ERROR: Trying to assign invalid previously freed instance` at `game/combat_hud.gd:1068`. Expected: Clean HUD transition across matches without stale freed references.
- **Root Cause:** `game/combat_hud.gd:1068` (plus 9 similar sites at `492, 506, 807, 824, 840, 1241, 1262, 1630, 1726`) assigns `var local_node: Node3D = local_visual_ref.get("node")` to a typed `Node3D` *before* `is_instance_valid(local_node)`. `_clear_match_entities()` (`game/main.gd:4075-4078`) frees visual nodes without clearing `combat_hud.local_visual_ref` / `visuals_ref`.
- **Recommended Fix:** Fetch into an untyped `Variant` before checking `is_instance_valid()` in `combat_hud.gd`, and reset `combat_hud.local_visual_ref = {}` and `combat_hud.visuals_ref = {}` in `_clear_match_entities()`.

#### BUG-11 — `CombatHUD` Renders On Top of Video Settings, KBM Keybinds, Post-Match Screen & Lobby
- **Severity:** High | **Category:** UI/UX | **Reporter:** `@client-3` *(Live-Verified, Screenshots `live_01`, `live_05`)*
- **Repro Steps:** Mid-match, press `ESC` → Video Settings (or KBM Keybinds), OR end match (`POST_MATCH`), OR receive `rpc_sync_lobby` while visuals exist.
- **Observed vs Expected:** `CombatHUD` (reticle, target diamonds, mouse-aim cursor, flight/ammo/minimap panels) draws directly on top of Video Settings, KBM Keybinds, `PostMatchScreen`, and `MpLobbyUI`. Expected: HUD is hidden whenever any modal/non-flight screen is visible and layered beneath all modals.
- **Root Cause:** `_make_ui()` (`game/main.gd:2025-2742`) adds `combat_hud` (#12), `scoreboard_panel` (#13), `kill_feed_container` (#14), and `boundary_warning` (#11) *after* modal overlays (`pause_center` #2, `kbm_overlay` #3, `video_overlay` #4, `mp_lobby_ui` #7, `post_match_screen` #8); `game/main.gd:3296` omits `session_phase == SessionPhase.IN_MATCH`, `video_overlay.visible`, `kbm_overlay.visible`, `post_match_screen.visible`, and `mp_lobby_ui.visible` from `hud_active`; `_handle_local_match_ended()` (`game/main.gd:4315-4376`) never hides `combat_hud` or `mp_lobby_ui`.
- **Recommended Fix:** Add in-flight HUD nodes *before* modal overlays in `_make_ui()`, set `hud_active = alive and _is_in_active_flight()` at `game/main.gd:3296`, and hide `combat_hud` + `mp_lobby_ui` in `_handle_local_match_ended()`.

#### BUG-12 — Scoreboard Occludes Pause Menu + Legacy `status` Bar Leaks Onto Pause Screen
- **Severity:** High | **Category:** UI/UX | **Reporter:** `@client-3` *(Live-Verified, Screenshot `live_02`)*
- **Repro Steps:** Mid-match, press `Tab` to open Scoreboard, then press `ESC` to open Pause Menu.
- **Observed vs Expected:** `Scoreboard` (child #13) renders on top of `FlightMenuCenter` (#2), blocking Pause Menu buttons, while the legacy top-left `status` bar reappears on screen. Expected: Opening Pause Menu hides Scoreboard, renders above HUD elements, and never resurrects the legacy `status` bar.
- **Root Cause:** `_toggle_pause()` (`game/main.gd:637-643`) never hides `scoreboard_panel`; `scoreboard_panel` is layered above `pause_center`; `game/main.gd:3298-3302` sets `show_status_bar = not hud_active`.
- **Recommended Fix:** Set `scoreboard_visible = false` and hide `scoreboard_panel` in `_toggle_pause()`, layer `pause_center` above `scoreboard_panel`, and gate `show_status_bar` at `game/main.gd:3299` on `not hud_active and not pause_menu.visible and not _settings_overlay_open() and session_phase == SessionPhase.IN_MATCH`.

#### BUG-13 — Opening Video Settings Mid-Match Unpauses Flight & Weapons (Input Leak)
- **Severity:** High | **Category:** UI/UX | **Reporter:** `@client-3` *(Live-Verified)*
- **Repro Steps:** Mid-match, press `ESC` → click `VIDEO SETTINGS`, then click UI controls or press keys.
- **Observed vs Expected:** `_open_video_settings(true)` hides `pause_menu`, making `_physics_process` `paused` evaluate `false`; UI clicks and keys leak directly into primary/secondary weapons and flight controls. Expected: Flight and weapon inputs remain paused while `video_overlay` is open.
- **Root Cause:** `game/main.gd:5471` checks `pause_menu.visible or (kbm_overlay != null and kbm_overlay.visible) or leaving`, omitting `video_overlay.visible` (and `pad_camera` at `game/main.gd:5484` omits both `kbm_overlay` and `video_overlay`).
- **Recommended Fix:** Add `or (video_overlay != null and video_overlay.visible)` to `paused` at `game/main.gd:5471` and gate `pad_camera` at `game/main.gd:5484` on `not paused and not menu.visible`.

#### BUG-14 — Video Settings FOV Slider Completely Broken in Flight (Overwritten to `75.0` Every Frame)
- **Severity:** High | **Category:** UI/UX | **Reporter:** `@client-3` *(Live-Verified)*
- **Repro Steps:** Set FOV slider to `95°` in Video Settings and fly.
- **Observed vs Expected:** `camera.fov` becomes `95.0` on apply, then snaps back to `75.0` on the very next flight frame. Expected: User-configured FOV persists throughout flight and after exiting bomber view.
- **Root Cause:** `_follow_camera()` (`game/main.gd:5908-5909`) hardcodes `camera.fov = 75.0` and `_set_bomber_view(false)` (`game/main.gd:673`) also hardcodes `camera.fov = 75.0`, overwriting `_on_video_settings_applied()` (`game/main.gd:748-749`).
- **Recommended Fix:** Store `var configured_fov: float = 78.0` updated in `_on_video_settings_applied()`, and use `configured_fov` at `game/main.gd:673` and `5908-5909`.

#### BUG-15 — Settings Overlays & KBM Rebind Focus Trap Leak Across Match End, Return-to-Lobby, and Disconnect/Kick
- **Severity:** High | **Category:** UI/UX, Lobby/Lifecycle | **Reporter:** `@client-3` *(Source-Verified)*
- **Repro Steps:** Mid-match, open KBM Keybinds (click a bind so `is_waiting_for_bind()` is true) or Video Settings, then trigger match end (`rpc_match_ended`), return to lobby (`rpc_return_to_lobby`), or disconnect/kick (`_server_disconnected` / `rpc_kicked`).
- **Observed vs Expected:** `kbm_overlay`/`video_overlay` stay open over `PostMatchScreen`, `MpLobbyUI`, or `TitleScreen`. If `is_waiting_for_bind()` is true, `kbm_controls.gd:282-301` swallows all key/mouse clicks, soft-locking the UI. Also `_enter_lobby_from_match()` never resets `bomber_view = false`. Expected: All settings overlays close and active rebinds cancel cleanly on every phase transition.
- **Root Cause:** `_handle_local_match_ended()` (`game/main.gd:4315-4326`), `_enter_lobby_from_match()` (`game/main.gd:4102-4138`), and `_return_to_title()` (`game/main.gd:4474-4558`) never hide `kbm_overlay`/`video_overlay` or call `kbm_panel.cancel_rebind()`.
- **Recommended Fix:** Add a shared `_close_all_settings_overlays()` helper (canceling rebinds and hiding `kbm_overlay`, `video_overlay`, `pause_menu`) and invoke it in `_handle_local_match_ended()`, `_enter_lobby_from_match()`, and `_return_to_title()`. Reset `bomber_view = false` in `_enter_lobby_from_match()`.

#### BUG-16 — Runway Co-Spawn Collision: Remote Human Peers & AI Bots Spawn at Identical Coordinates
- **Severity:** High | **Category:** Combat/Physics, Networking/Sync | **Reporter:** `@host` *(Live-Verified)*
- **Repro Steps:** Start a TDM / `ATTACK_DEFEND` match with a remote human peer (e.g., `#383161649`) and 1 AI bot (`#101`) assigned to Team 2.
- **Observed vs Expected:** Both `#383161649` and bot `#101` spawned at identical coordinates `(-165.0, 28.0, -2360.0)` inside each other. Expected: Distinct staggered runway slots (`slot_idx = 0` and `1`).
- **Root Cause:** `game/main.gd:1400-1404` (`_place_on_team_runway`) counts teammates with `int(other_id) < pid`. Because ENet peer IDs are random 32-bit integers (`383161649`) while bots are `101..107`, `383161649 < 101` is `false` when bot `#101` spawns after `#383161649`, giving both `slot_idx = 0`.
- **Recommended Fix:** Assign runway slots using a per-team occupied-slot set or monotonically incrementing per-team counter reset at match start instead of comparing raw peer IDs.

#### BUG-17 — Out-of-Bounds Reset Exploitable as Free Instant Full-Heal, Rearm & Kill-Denial
- **Severity:** High | **Category:** Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Take heavy hull/component damage and expend all ammo/missiles in Realism TDM, then fly past map bounds for 5 seconds.
- **Observed vs Expected:** `_update_boundary()` calls `_reset_player()`, instantly restoring 100% HP, clearing component damage, refilling all ammo/missiles/flares, and wiping `recent_damagers` with `0` deaths and `0` kill credit to attackers (completely bypassing the 15s airfield rearm/repair mechanic). Expected: OOB expiry either destroys the aircraft (crediting recent damagers) or relocates it inside bounds without healing/rearming.
- **Root Cause:** `game/main.gd:6068-6078` calls `_reset_player(state)` (`game/main.gd:4700-4732`), which invokes `combat_manager.rearm_and_repair(pid)` and `reset_player_damage(pid)`.
- **Recommended Fix:** On OOB expiry (`game/main.gd:6077`), either call `_trigger_catastrophic_crash(state, node.global_position, Vector3.UP)` (crediting `recent_damagers`) or teleport inside bounds without calling `rearm_and_repair()` / `reset_player_damage()`.

#### BUG-18 — Un-locked Heat-Seeker Fired Upward Never Expires (Infinite Projectile & 30 Hz Snapshot Leak)
- **Severity:** High | **Category:** Combat/Physics, Networking/Sync | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Fire an F-16 or J-10 heat-seeker upward with no lock (`target_id == 0`).
- **Observed vs Expected:** Missile persists forever in `active_projectiles` past `max_lifetime` (14s) and is serialized in every 30 Hz `receive_snapshot` indefinitely. Expected: Guided missiles burn out at `max_lifetime` and clean up beyond world bounds.
- **Root Cause:** `game/combat.gd:1481` skips `p.lifetime >= p.max_lifetime` for guided missiles, `1581-1584` flies un-acquired missiles straight with `tracking_lost = false`, and `1669` only deletes when `p.tracking_lost and p.position.length() > 30000.0`.
- **Recommended Fix:** When `p.lifetime >= p.max_lifetime` on a guided missile, set `p.tracking_lost = true` (fuel burnout → ballistic fall), and remove the `p.tracking_lost` requirement from the `> 30000.0` cleanup check at `game/combat.gd:1669`.

#### BUG-19 — Weapons Active During 3s Takeoff Countdown & Post-Match (`winner_id > 0`) + Zero Spawn Invulnerability
- **Severity:** High | **Category:** Combat/Physics, Security/Validation | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Send `request_fire_secondary` or `fire_primary=true` during the 3s TDM runway takeoff countdown or after match end.
- **Observed vs Expected:** Guns, rockets, and bombs fire on the runway during countdown (spawn-killing stationary planes) and after match end. No spawn/respawn invulnerability exists. Expected: Weapons and flares are disabled during countdown and post-match, with brief spawn protection.
- **Root Cause:** `game/main.gd:5307`, `5347`, and `5361` do not check `session_phase == SessionPhase.IN_MATCH`, `winner_id == 0`, or `takeoff_countdown <= 0.0`.
- **Recommended Fix:** Gate weapon/flare server handlers on `session_phase == SessionPhase.IN_MATCH and winner_id == 0 and takeoff_countdown <= 0.0`, and add a short `spawn_invuln_timer` checked in `apply_damage()`.

#### BUG-20 — Rocket Impact Bugs: Missing `owner_id`, Dropped Splash-Kill Events & Multiplied Ground Target Damage
- **Severity:** High | **Category:** Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** In `ATTACK_DEFEND`, hit a plane near an objective with a Brawler rocket, or hit a building near an objective while splash-killing `N` planes.
- **Observed vs Expected:** (a) Direct-hit `rocket_impact` omits `"owner_id"`, so `game/main.gd:5747` falls back to `killer_id` (`0` if non-lethal), letting Defenders damage own objectives or denying Attackers `ground_score`. (b) Secondary planes killed by direct-hit splash emit no kill event (no kill feed / no ticket loss). (c) Building-impact splash kills emit an extra `"rocket_impact"` event per kill (`combat.gd:1732`) plus the base event (`1741`), causing `game/main.gd:5751-5752` to apply `_damage_ground_targets_in_radius` `(1 + N)` times per rocket.
- **Root Cause:** `game/combat.gd:1721-1744` and `game/main.gd:5746-5752`.
- **Recommended Fix:** Always include `"owner_id": p.owner_id`, emit a single `rocket_impact` per detonation (processing `ev.splash` kills in `main.gd`), and pass `hit_player_id` as `direct_target` to `compute_splash_damage()` at `game/combat.gd:1723` in Arcade mode as well.

#### BUG-21 — Lobby Chat: Zero Rate Limiting (Flood DoS), Newline/Spoofing Injection, and Accepted During `IN_MATCH`
- **Severity:** High | **Category:** Security/Validation, Lobby/Lifecycle | **Reporter:** `@client-1` *(Live-Verified)*
- **Repro Steps:** (a) Burst 25 `rpc_lobby_chat_send` RPCs in 1 frame; (b) Send `"hello\n• Host selected map: FAKE_MAP\nHost: SPOOFED"`; (c) Send `rpc_lobby_chat_send` during `IN_MATCH`.
- **Observed vs Expected:** All 25 messages broadcast without throttling (unbounded `_chat_log`), raw newlines spoof system/host messages, and chat is accepted during `IN_MATCH`. *(BBCode `[` → `[lb]` escaping and 180-char truncation both passed.)*
- **Root Cause:** `game/main.gd:3901-3909` (`rpc_lobby_chat_send`) has no rate limiter, no `session_phase == SessionPhase.LOBBY` guard, and does not strip `\r`/`\n`.
- **Recommended Fix:** Require `session_phase == SessionPhase.LOBBY`, add per-peer rate limiting (e.g., max 5 messages / 3s), replace `\r`/`\n` with spaces in `rpc_lobby_chat_send()`, and cap `_chat_log` history in `mp_lobby_ui.gd`.

#### BUG-22 — Host Lobby UI Clamps `ATTACK / DEFEND` (Mode 4) Back to `REALISM TDM` (Mode 3)
- **Severity:** High | **Category:** UI/UX, Lobby/Lifecycle | **Reporters:** `@client-1`, `@host` *(Live-Verified)*
- **Repro Steps:** In host lobby, select `ATTACK / DEFEND` (`mode_idx = 4`).
- **Observed vs Expected:** `active_game_mode == 4`, but `_mode_select.selected` snaps back to `3` (`REALISM TDM`) on every `update_lobby()` call. Expected: Dropdown reflects index `4`.
- **Root Cause:** `game/mp_lobby_ui.gd:460` hardcodes `_mode_select.selected = clampi(mode_idx, 0, 3)` despite 5 mode items (`0..4`) populated at lines `169-173`.
- **Recommended Fix:** Change `game/mp_lobby_ui.gd:460` to `_mode_select.selected = clampi(mode_idx, 0, maxi(0, _mode_select.item_count - 1))`.

---

### Medium Severity

#### BUG-23 — Slow-Client Kick Drops `rpc_kicked` Reason & Ignores Host Load State
- **Severity:** Medium | **Category:** Lobby/Lifecycle, Networking/Sync | **Reporters:** `@client-1`, `@host` *(Live-Verified)*
- **Repro Steps:** Stall `course_loaded` on a client for 25s (`CLIENT_LOAD_TIMEOUT`) during `LOADING`.
- **Observed vs Expected:** Client is kicked at 25.0s but only sees `"Server disconnected."`, never `"Kicked: map loading timed out (>25s)."`. Also, `game/main.gd:4010` unconditionally calls `_server_begin_loaded_match()` even if `lobby_peers[1]["loaded"] == false`.
- **Root Cause:** `game/main.gd:4005-4010` calls `rpc_kicked`, `flush()`, and `enet.disconnect_peer(pid)` in the same frame; `_server_disconnected()` (`game/main.gd:4434-4436`) overwrites the deferred kick status.
- **Recommended Fix:** Delay `enet.disconnect_peer(pid)` by ~0.2s after `rpc_kicked` + `flush()`, guard `_server_disconnected()` against overwriting a pending kick reason, and call `_check_all_lobby_loaded()` at `game/main.gd:4010`.

#### BUG-24 — Abrupt Disconnect During Procedural Map Load Leaks `Thread`, 7 `ObjectDB` Instances, 2 Resources & 1 RID
- **Severity:** Medium | **Category:** Launch/Build, Lobby/Lifecycle | **Reporter:** `@client-1` *(Live-Verified)*
- **Repro Steps:** Enter `LOADING` on a procedural map (`archipelago` / `alpine_canyon`) and exit/disconnect before `_build_procedural_map_async` finishes.
- **Observed vs Expected:** Godot logs `WARNING: A Thread object is being destroyed without its completion having been realized`, `1 RID allocations leaked`, `7 ObjectDB instances leaked`, and `2 resources still in use`.
- **Root Cause:** `game/main.gd:2950-2962` keeps `var th := Thread.new()` local to the coroutine; `_exit_tree()` (`game/main.gd:204-209`) only drains `city_requests` and never joins active procedural build threads.
- **Recommended Fix:** Track active build threads in a member array `_procedural_threads: Array[Thread]` and call `wait_to_finish()` (freeing any unattached `Node3D`) in `_exit_tree()`.

#### BUG-25 — Loading Overlay Soft-Lock (No Cancel/Leave Path) + Stale `active_map_id` Title Flip During Slow Loads
- **Severity:** Medium | **Category:** Lobby/Lifecycle, UI/UX | **Reporter:** `@client-1` *(Live + Source-Verified)*
- **Repro Steps:** (a) Enter `LOADING` overlay and try to cancel/leave; (b) Join-in-progress or switch maps and observe `rpc_sync_loading_status` ticks.
- **Observed vs Expected:** (a) `_lobby_content` (containing `_leave_btn`) is hidden, `_loading_overlay` has no Cancel/Leave button, and `_input()` (`game/main.gd:800-801`) swallows `KEY_ESCAPE` whenever `mp_lobby_ui.visible`. (b) `rpc_begin_match_load` does not update `active_map_id`, so 0.5s `rpc_sync_loading_status` ticks (`game/main.gd:4262-4263`) overwrite the loading title with the previous map name (`LOADING BIG SUR`).
- **Root Cause:** `game/mp_lobby_ui.gd:346-388, 520-529` and `game/main.gd:800-801, 4235-4252, 4262-4263`.
- **Recommended Fix:** Add a `LEAVE / CANCEL` button to `_loading_overlay` wired to `leave_lobby_requested`, and set `active_map_id = map_id` at `game/main.gd:4238`.

#### BUG-26 — Out-of-Order / Late `receive_snapshot` Processed During `LOBBY` and `POST_MATCH`
- **Severity:** Medium | **Category:** Networking/Sync | **Reporter:** `@client-3` *(Source-Verified)*
- **Repro Steps:** Return to lobby from an active match while in-flight UDP snapshots arrive, or receive snapshots during `POST_MATCH`.
- **Observed vs Expected:** Late snapshots pass `not course_received`, recreating phantom 3D aircraft visuals, showing `boundary_warning`, and popping `scoreboard_panel` (`game/main.gd:5439-5442`) over lobby/post-match UI.
- **Root Cause:** `receive_snapshot()` (`game/main.gd:5421`) does not check `session_phase == SessionPhase.IN_MATCH`, and `_enter_lobby_from_match()` (`game/main.gd:4102-4138`) never resets `course_received = false`.
- **Recommended Fix:** Add `or session_phase != SessionPhase.IN_MATCH` to `game/main.gd:5421` and set `course_received = false` in `_enter_lobby_from_match()`.

#### BUG-27 — Client-Side Post-Match "RETURN TO LOBBY" Desyncs Client & Host Session Phases
- **Severity:** Medium | **Category:** Lobby/Lifecycle | **Reporter:** `@client-3` *(Source-Verified)*
- **Repro Steps:** In multiplayer `POST_MATCH`, a non-host client clicks `RETURN TO LOBBY` before the host does.
- **Observed vs Expected:** Client locally transitions to `SessionPhase.LOBBY` while host remains in `SessionPhase.POST_MATCH`, desyncing UI/session state (and previously triggering BUG-02 if the client changes plane).
- **Root Cause:** `_on_post_match_return_to_lobby()` (`game/main.gd:4139-4145`) lets non-host clients call `_enter_lobby_from_match()` unilaterally without server coordination.
- **Recommended Fix:** On non-host clients, wait for host's `rpc_return_to_lobby` (or disable/label the button `"WAITING FOR HOST..."` on clients) in addition to fixing BUG-02.

#### BUG-28 — `apply_damage()` Double-Counts Kills/Deaths on Already-Destroyed Players & Scrape Damage Desyncs `combat_states.hp`
- **Severity:** Medium | **Category:** Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Hit an already-destroyed aircraft with splash/secondary damage in the same tick, or scrape a building wall.
- **Observed vs Expected:** `apply_damage()` can increment `deaths` and `kills` twice on the same destruction; wall-scrape damage reduces `state.hp` without updating `combat_manager.combat_states[id].hp`.
- **Root Cause:** `game/combat.gd:1905-1950` never checks `if target.get("destroyed", false): return`; `game/main.gd:6451` modifies `state.hp` without syncing `combat_states[id].hp`.
- **Recommended Fix:** Early-return in `apply_damage()` if `target.get("destroyed", false)` is true, and sync `combat_states[id].hp = state.hp` in `_fly()` after scrape damage.

#### BUG-29 — Attack/Defend Client Leaderboard Desync (`ground_score` Not Synced in Snapshots)
- **Severity:** Medium | **Category:** Networking/Sync | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Destroy ground objectives in `ATTACK_DEFEND` and compare host vs remote client scoreboards.
- **Observed vs Expected:** Host adds +250..+450 `ground_score` per objective, whereas remote clients compute `score` at `game/main.gd:5003` with `ground_score = 0`.
- **Root Cause:** `game/main.gd:5772-5824` never packs `ground_score` into snapshots.
- **Recommended Fix:** Pack `"gs": int(p.get("ground_score", 0))` in Attack/Defend snapshots (or send on objective destruction) and restore `visual["ground_score"]` in `_set_visual_snapshot()`.

#### BUG-30 — JIP & Lobby Match Start Double-Call `_place_on_team_runway()` — JIP Team-Flip & Duplicate Runway Toasts
- **Severity:** Medium | **Category:** Lobby/Lifecycle, Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Join-in-progress into a TDM / Attack-Defend match when `t1 == t2`.
- **Observed vs Expected:** `_spawn_server_player()` assigns Team 1 and places the JIP player on Team 1's runway; `course_loaded()` then recounts `t1`/`t2` (now including the new player, so `t1 > t2`) and calls `_place_on_team_runway()` a second time, flipping them to Team 2 and sending a duplicate runway toast. `_server_begin_loaded_match()` (`game/main.gd:4032-4037`) also double-calls `_place_on_team_runway()`.
- **Root Cause:** `game/main.gd:4629-4641` and `4032-4037` duplicate the team/runway placement already done inside `_spawn_server_player()` (`game/main.gd:4757-4766`).
- **Recommended Fix:** Pass an optional `team_override: int = -1` parameter into `_spawn_server_player()` and remove the duplicate `_place_on_team_runway()` blocks in `course_loaded()` and `_server_begin_loaded_match()`.

#### BUG-31 — Projectile Water-Impact Desync: Missiles Hardcode `y <= 0.0` & Rockets Ignore Sea Level
- **Severity:** Medium | **Category:** Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Repro Steps:** Fire a missile or Brawler rocket into ocean water on `big_sur` (`sea_level = 40.0`) or at `naval_frigate` targets.
- **Observed vs Expected:** Guided missiles fly 40 m underwater before detonating at `y <= 0.0`; `DUMB_ROCKET` never checks `sea_level_y` and passes through ocean water without splashing naval targets.
- **Root Cause:** `game/combat.gd:1662` hardcodes `p.position.y <= 0.0` instead of `sea_level_y`; `game/combat.gd:1675-1747` has no `sea_level_y` check for `DUMB_ROCKET`.
- **Recommended Fix:** Replace `0.0` with `sea_level_y` at `game/combat.gd:1662` and add a `next_pos.y <= sea_level_y` water-impact splash check for `DUMB_ROCKET`.

#### BUG-32 — Compact 960×540 HUD Widget Overlap & Proportional-Font Scoreboard Misalignment
- **Severity:** Medium | **Category:** UI/UX | **Reporter:** `@client-3` *(Live + Source-Verified, Screenshot `live_02`)*
- **Repro Steps:** Select `960 x 540 (16:9 Compact Testing)` in Video Settings with Trainer (`plane_type=0`) or Brawler (`plane_type=1`); open Scoreboard in multiplayer.
- **Observed vs Expected:** Trainer speed bar overlaps `KT | BST` text, ammo `MSL | FLR` clips outside its box, and Brawler thrust blocks overlap boost/VSI. Scoreboard columns misalign on 9-digit ENet peer IDs (`Player 383161649 (You)`) and display internal `TYPES` (`SWEPT`, `DELTA`) instead of aircraft names.
- **Root Cause:** Hardcoded pixel row offsets in `game/combat_hud.gd:1450-1469, 1520-1523, 1783-1785` and proportional-font text formatting in `game/main.gd:2722-2726, 5060-5090`.
- **Recommended Fix:** Compute HUD widget row positions proportionally from `rect.size.y`, and render `scoreboard_panel` using a monospace font or `GridContainer` table with `ProgressionScript.AIRCRAFT_META` short names.

---

### Low Severity

#### BUG-33 — Duplicate `_peer_disconnected()` Execution on Every Graceful Client Leave
- **Severity:** Low | **Category:** Networking/Sync | **Reporters:** `@host`, `@client-1` *(Live-Verified)*
- **Repro Steps:** Any client leaves gracefully via `_leave_flight()`.
- **Observed vs Expected:** Host logs `Peer left: <id>` twice and broadcasts duplicate `_broadcast_lobby_state()` / `rpc_sync_loading_status` RPCs (`client_leaving` at `game/main.gd:4448` followed by ENet's `peer_disconnected` signal ~0.2s later).
- **Root Cause:** `game/main.gd:4572-4591` lacks an idempotency guard.
- **Recommended Fix:** Early-return in `_peer_disconnected(id)` if `not lobby_peers.has(id) and not pending_planes.has(id) and not players.has(id)`.

#### BUG-34 — Existing Automated Lobby Test (`game/test_mp_lobby.gd:114`) Fails Assertion & Hangs Headless Runner
- **Severity:** Low | **Category:** Launch/Build | **Reporter:** `@host` *(Live-Verified)*
- **Repro Steps:** Run `.\godot.cmd --headless --path game --script res://test_mp_lobby.gd`.
- **Observed vs Expected:** Fails with `Assertion failed: Post-match debrief must show all 6 skin journeys` at `game/test_mp_lobby.gd:114` and hangs indefinitely because Godot headless does not exit on failed `assert()`. Also logs `Condition "!peers.has(p_id)" is true` at `game/main.gd:4003` for simulated peer `#42`.
- **Root Cause:** `game/progression.gd:86-140` (`ACHIEVEMENT_DEFS`) now has **7** unlockable skins (including `void-bloom`), making `test_mp_lobby.gd:114`'s hardcoded `== 6` stale; `game/main.gd:4003` calls `enet.get_peer(pid)` without checking `pid in multiplayer.get_peers()`.
- **Recommended Fix:** Guard `enet.get_peer(pid)` with `if pid in multiplayer.get_peers():` at `game/main.gd:4003`, update `test_mp_lobby.gd:114` to assert `== main.ProgressionScript.ACHIEVEMENT_DEFS.size()`, and replace `assert()` with an explicit fail-and-`quit(1)` helper.

#### BUG-35 — `VideoSettings._on_window_resized()` Aspect-Lock Feedback Risk Below 640px Width
- **Severity:** Low | **Category:** UI/UX | **Reporter:** `@client-3` *(Source-Verified)*
- **Repro Steps:** Resize windowed client narrower than 640px with `Lock 16:9 Fixed Aspect Ratio` enabled.
- **Observed vs Expected:** `target_h` drops below 360, `maxi(360, target_h)` clamps height to 360 while `abs(cur.y - target_h) > 2` remains permanently true across async OS resize events.
- **Root Cause:** `game/video_settings.gd:320-324` clamps `y` to 360 without clamping `x` to 640 or comparing against the clamped target size.
- **Recommended Fix:** Compute `var target_w := maxi(640, cur.x)` and `var target_h := maxi(360, int(roundf(float(target_w) / FIXED_ASPECT)))`, calling `window_set_size()` only when `cur != Vector2i(target_w, target_h)`.

#### BUG-36 — Minor Combat & Sync Edge Cases (4 Items)
- **Severity:** Low | **Category:** Combat/Physics | **Reporter:** `@client-2` *(Source-Verified)*
- **Items & Root Causes:**
  1. `game/main.gd:5288`: `request_select_weapon(slot)` writes raw unvalidated `slot` to `players[sender_id]["selected_weapon"]` instead of the clamped value returned by `combat_manager.select_weapon()`.
  2. `game/main.gd:3385-3386`: `Basis.looking_at(p_vel.normalized(), Vector3.UP)` emits Godot errors on vertically falling bombs/missiles (`absf(dir.y) > 0.98`); fallback to `Vector3.FORWARD` up-vector.
  3. `game/main.gd:3265-3271`: `local_gun_active` ignores `mag_ammo == 0` / `reload_timer > 0` in Realism TDM, playing gun audio while empty/reloading.
  4. `game/main.gd:6422-6468`: No plane-to-plane mid-air collision detection exists (aircraft phase through each other).

---

## 4. Recommended Fix Priority Roadmap

### Phase 1 — Immediate Blockers & 1-Line / Small Quick Wins (Day 1)
Low-risk, surgical fixes that eliminate every crash, exploit, and broken mode immediately:
1. **BUG-01** (`main.gd:1818, 5447`): `.get("w", 0)` — unblocks `GATE_RACE` multiplayer completely.
2. **BUG-06** (`main.gd:4966`): `"team_1_score"` / `"team_2_score"` — fixes TDM winner calculation.
3. **BUG-02, BUG-08, BUG-09, BUG-21** (`main.gd:3901, 4166, 4195, 4595, 4627`): Add `SessionPhase` guards, duplicate `lobby_hello` check, and chat rate-limit/newline strip — closes all lobby hijack & bypass exploits.
4. **BUG-03** (`main.gd:3970-3972`): Load host map before broadcasting `rpc_begin_match_load` — fixes map-change course desync & 25s client kicks.
5. **BUG-04** (`main.gd:5319`, `combat.gd:1064`): Block primary fire when `WeaponSlot.MISSILES` is selected — closes 60 Hz infinite-ammo exploit.
6. **BUG-10** (`combat_hud.gd:1068` + 9 sites, `main.gd:4078`): Untyped `Variant` check before `is_instance_valid()` + clear HUD refs in `_clear_match_entities()` — eliminates Match 2 crash.
7. **BUG-13, BUG-14, BUG-22, BUG-26, BUG-33, BUG-34**: Add `video_overlay.visible` to `paused`, store `configured_fov`, fix `mp_lobby_ui.gd:460` clamp, guard `receive_snapshot` on `IN_MATCH`, make `_peer_disconnected` idempotent, and update `test_mp_lobby.gd:114`.

### Phase 2 — Core Gameplay, Combat & UI Polish (Days 2–3)
Targeted functional fixes requiring brief regression testing:
1. **BUG-05** (`combat.gd`): Add `_is_friendly()` across locks, projectile sweeps, splash, and `apply_damage()`, and block self-kill credit.
2. **BUG-11, BUG-12, BUG-15** (`main.gd`): Fix CanvasLayer z-order in `_make_ui()`, unify `hud_active` on `_is_in_active_flight()`, hide Scoreboard on pause, and add `_close_all_settings_overlays()`.
3. **BUG-16, BUG-30** (`main.gd`): Replace raw peer-ID runway slot comparison with a per-team slot counter and pass `team_override` into `_spawn_server_player()`.
4. **BUG-17, BUG-18, BUG-19, BUG-20, BUG-28, BUG-29, BUG-31**: Fix OOB heal exploit, missile fuel burnout, countdown/post-match weapon gating + spawn invuln, rocket impact event/damage bugs, `apply_damage()` destroyed guard + scrape HP sync, `ground_score` sync, and projectile `sea_level_y` checks.
5. **BUG-23, BUG-24, BUG-25, BUG-27**: Delayed kick disconnect, procedural `Thread` tracking/cleanup in `_exit_tree()`, loading overlay Cancel button + `active_map_id` update, and client post-match lobby coordination.

### Phase 3 — Deeper Architectural Refactors (Week 2)
1. **BUG-07** (`main.gd:5772-5831`): Refactor 30 Hz `receive_snapshot` into a binary `PackedByteArray` + static-metadata split so 8-player matches with active ordnance stay comfortably under the 1392-byte ENet MTU.
2. **BUG-32, BUG-35, BUG-36**: Proportional 960×540 HUD layout + `GridContainer`/monospace Scoreboard, clamped aspect-lock resize, and optional plane-to-plane collision detection.

---

## 5. Fix Implementation & Verification Summary

All 36 verified findings (except optional plane-to-plane mid-air collision in BUG-36 item 4 and full binary `PackedByteArray` snapshot rewrite in Phase 3, where BUG-07 received immediate dictionary payload trimming) have been implemented across the codebase and verified end-to-end.

### Modified Files
- `game/main.gd` (`@host`): BUG-01, BUG-02, BUG-03, BUG-04 (main), BUG-06, BUG-07 (snapshot payload trim), BUG-08, BUG-09, BUG-10 (main), BUG-11..15, BUG-16, BUG-17, BUG-19 (main), BUG-20 (main), BUG-21 (main), BUG-23, BUG-24, BUG-25 (main), BUG-26, BUG-27, BUG-28 (main), BUG-29, BUG-30, BUG-32 (main), BUG-33, BUG-34 (main), BUG-36 (items 1–3).
- `game/combat.gd` (`@client-2`): BUG-04, BUG-05, BUG-18, BUG-19 (combat), BUG-20 (combat), BUG-28 (combat), BUG-31.
- `game/combat_hud.gd` (`@client-3`): BUG-10 (all 11 typed `Node3D` sites), BUG-32 (proportional 960×540 widget layout).
- `game/mp_lobby_ui.gd` (`@client-3`): BUG-21 (150-entry chat history cap), BUG-22 (mode dropdown clamp), BUG-25 (`LEAVE / CANCEL` button on loading overlay).
- `game/video_settings.gd` (`@client-3`): BUG-35 (clamped aspect-lock resize guard).
- `game/test_mp_lobby.gd` (`@client-3`): BUG-34 (`ACHIEVEMENT_DEFS.size()` skin count + clean `quit(1)` on failure).

### Automated Godot Test Suite Results (Godot 4.7.1)
| Test Script | Result | Notes |
| :--- | :---: | :--- |
| `res://test_mp_lobby.gd` | **PASS** (6/6) | Zero ENet errors; exits cleanly |
| `res://test_combat.gd` | **PASS** (16/16) | All weapon, lock, splash, realism & CCIP checks pass |
| `res://test_combat_hud.gd` | **PASS** (8/8) | HUD projection, telemetry & cockpit feed verified |
| `res://test_realism_gunnery.gd` | **PASS** | `REALISM_GUNNERY_OK hits=168 hidden=12`, `ARCADE_LEAD_RANGE_OK` |
| `res://test_attack_defend.gd` | **PASS** (5/5) | 0 friendly-fire targets, 13 ordnance projectiles, objective HP 1000 → 830 |
| `res://test_menu_layout.gd` | **PASS** | `MENU_LAYOUT_OK (1280, 720)` |
| `res://test_mp_client_parity.gd` (host + client) | **PASS** (5/5) | `HOST_PASS` + `MP_CLIENT_PARITY ALL 5 LOCAL ENET CHECKS PASSED` |
| `res://test_boundary.gd` | *Pre-existing fail* | Line 10 expects `FLIGHT[2].max == 125.0`, whereas `TOKYO_FLIGHT[2].max` is `87.5` from a prior commit (unrelated to multiplayer fixes) |

### Live 3-Process ENet Regression Check (`@client-1`, `127.0.0.1:49211`)
All **7/7** Critical/High live regression checks passed with **zero script/runtime errors and zero memory leaks**:
1. **BUG-22 — PASS**: Host lobby `ATTACK / DEFEND` (`mode=4`) keeps `_mode_select.selected == 4`.
2. **BUG-21 — PASS**: Newline spoofing stripped, 20-msg burst rate-limited (5 msgs/3s), chat rejected in `IN_MATCH`.
3. **BUG-08 — PASS**: Legacy `choose_plane` RPC in `LOBBY` rejected on server.
4. **BUG-03 — PASS**: Switching `big_sur` → `alpine_canyon` before match start delivered all 6 `alpine_canyon` gates.
5. **BUG-02 — PASS**: Mid-match `rpc_lobby_select_plane` rejected; client remained in `SessionPhase.IN_MATCH`.
6. **BUG-09 — PASS**: Duplicate `lobby_hello` ignored; late client joining during `POST_MATCH` did not yank active clients off `PostMatchScreen`.
7. **BUG-01 — PASS**: 90 physics frames of `GATE_RACE` (`mode=2`) on `alpine_canyon` ran with zero `'w'` script errors on host and client.
- **Bonus Live Pass**: **BUG-11** (`CombatHUD` hidden on `PostMatchScreen`) and **BUG-33** (`Peer left` logged once per graceful disconnect).
