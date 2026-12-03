# Urban Air Superiority — Godot 4.7.1 Game Project

Open `project.godot` in Godot 4.7.1 (or launch via the repo's `godot.cmd --path game`). The game boots through `boot_splash.tscn` (applying saved display settings immediately) into a live looping flyby title screen over Big Sur (`main.tscn`).

## Playable Combat Zones & Race Maps

All four maps support solo/multiplayer combat, dual-runway takeoffs/rearming, and 3D race-ring courses:

- **Big Sur** (`big_sur`): 12.53 × 12.81 km coastal elevation mesh + mapped OSM roads/buildings + 5 default race rings.
- **Alpine Canyon** (`alpine_canyon`): Procedural alpine gorge and mountain ridge + 8-ring slalom circuit.
- **Pacific Archipelago** (`archipelago`): Procedural island chain with naval frigates + 8-ring coastal circuit.
- **Greater Seattle** (`seattle`): Real DEM + OSM skyline & Puget Sound waterfront + 8-ring circuit.

## Game Modes & Aircraft Roster

- **Game Modes:** `Urban FFA`, `Urban TDM`, `Gate Race`, `Realism TDM` (component damage, finite ammo/magazines/flares, runway rearm/repair), and `Attack / Defend` (destructible ground/naval objectives, 20 attacker tickets, 10-minute timer).
- **Six Playable Fighter Jets:** F-16 Fighting Falcon (`0`), F/A-18F Super Hornet (`1`), Saab JAS 39 Gripen (`2`), Sukhoi Su-35 Flanker-E (`3`), MiG-25 Foxbat (`4`), and Chengdu J-10 Vigorous Dragon (`5`), each with distinct cockpit HUD layouts, weapons, and unlockable skins (see `planes/*-LICENSE.txt` for CC BY 4.0 attribution).

## Key Systems

- **Course Editor:** Open **Course Editor** from the title screen to build or edit custom race-ring courses on **any of the 4 maps** via the built-in map selector. Middle-drag to orbit, Shift+middle-drag to pan, wheel to zoom, **F** to frame selected, **G** to move on map, **Delete/Backspace** to delete, and **X/Y/Z** handles to adjust 3D coordinates. Courses (2–32 rings) persist per map in `user://course.json` / `user://course_<map>.json` with `.bak` fallback recovery.
- **Flight & Combat:** Server-authoritative arcade/realism flight controller with mouse-aim, customizable KBM controls, and FPV/gamepad support (`Controller Setup`, persisted in `user://fpv_controls.json`). Includes primary guns/cannons, IR/radar missiles, unguided rockets, GBU-31 CCIP bombs, countermeasures, server-side RTT/2 lag compensation for remote-peer gunnery, and per-part airframe damage in Realism TDM.
- **30-Minute Sky Cycle & Coastal Lighting:** Procedural day/dusk/night/dawn transitions with stars, map-edge depth fog, and opt-in coastal lighting profiles (`Legacy`, `Lite`, `Cinematic`).
- **Camera:** Press **V** to toggle 3rd-person / 1st-person cockpit view (with live 2D SubViewport HUD and MFD telemetry/component damage readouts); hold **Alt** for free-look.

## Multiplayer & Private Dedicated Server

Host or join via the in-game **Multiplayer** lobby (supports chat, synchronized loading, join-in-progress, and post-match debrief). Host Bind IP auto-detects the local Tailscale IPv4 adapter when available and falls back to `127.0.0.1` for solo/local play.

To run a headless dedicated server with the Godot 4.7.1 console executable:

```text
godot --headless --path . -- --server --bind=<this PC's Tailscale IPv4> --port=7123
```

To join directly from the CLI:

```text
godot --path . -- --join=<host's Tailscale IPv4> --model=1
```

Allow **inbound UDP 7123** only on the Tailscale interface / authorized tailnet peers.

## Terrain, Audio & Asset Credits

- **Big Sur Terrain & OSM Overlay:** 12.53 × 12.81 km Big Sur/Bixby Creek elevation mesh derived via Aleph capture from AWS Terrain Tiles (USGS 3DEP/NED, GMTED2010, SRTM, NOAA ETOPO1; see https://registry.opendata.aws/terrain-tiles/). Mapped OSM roads and buildings from Geofabrik Northern California OSM extract (© OpenStreetMap contributors, ODbL).
- **Aircraft Models & Shaders:** Fighter jet GLB models licensed under CC BY 4.0 (see individual `planes/*-LICENSE.txt` and `planes/skins/*/LICENSE.txt` files). Shared shader noise utilities licensed under MIT (`planes/skins/finishes/SHADER-TOOLS-LICENSE.txt`).
- **Audio:** See `audio/PROVENANCE.md` for engine loops, procedural weapons/avionics audio, and SFX provenance.
