# Break Lock (Windows Forward+ Edition)

> **Seize the Canyon · Dominate the Sky**

![Urban Air Superiority Title Screen](docs/screenshots/title_screen.png)

[![Godot Engine](https://img.shields.io/badge/Godot-4.7+-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org)
[![Resolution](https://img.shields.io/badge/Display-1080p_FHD-success)](#)
[![Multiplayer](https://img.shields.io/badge/Multiplayer-ENet_Sync-orange)](#)
[![Releases](https://img.shields.io/badge/Builds-Auto_Windows_Releases-brightgreen)](https://lfs.dudeltron14.win/Dudeltron14/urban-air-superiority/releases)

**Urban Air Superiority** is a fast-paced 3D tactical combat flight simulator built in Godot 4. Launch from opposing team runways in squadron formation, dogfight between Seattle skyscrapers, coastal canyons, and Pacific islands, and land back at your home airfield to repair and rearm.

---

## In-Game Showcase

| Seattle Skyline Dogfight & Imperial HUD | First-Person 3D Cockpit View |
| :---: | :---: |
| ![Combat HUD](docs/screenshots/dogfight_combat.png) | ![Cockpit View](docs/screenshots/cockpit_view.png) |
| *Live Imperial HUD (`MPH`, `FT`, `MI`), ballistic lead pip, single-primary weapon panel & non-overlapping match leader.* | *Per-aircraft combiner glass HUD with reactive 3D dials, attitude sphere & tactical radar.* |

| Team Runway Squadron Formation | Aircraft Skin Collection & Mythic Void Bloom |
| :---: | :---: |
| ![Runway Squadron Takeoff](docs/screenshots/runway_takeoff.png) | ![Skin Collection](docs/screenshots/skin_collection.png) |
| *Staggered 2-column echelon takeoff with retractable landing gear, 3-second hold & airfield rearm/repair.* | *48 unlockable per-aircraft skins across Common, Rare, Epic, Legendary & Mythic (Void Bloom) tiers.* |

| Live Tactical Leaderboard | Controller & FPV Radio Setup |
| :---: | :---: |
| ![Leaderboard](docs/screenshots/leaderboard.png) | ![Controller Wizard](docs/screenshots/controller_setup.png) |
| *Real-time team & pilot scoring, assists, K/D ratios, and post-match progression debrief.* | *Full 1080p responsive setup supporting Mouse & Keyboard, HOTAS, Gamepads, and FPV Radios.* |

---

## Core Features

### 1. Four Combat Modes & Team Runway Operations
- **Urban FFA (Free-For-All)**: 15-minute aerial skirmish — every pilot for themselves.
- **Urban TDM (Team Deathmatch)**: Blue vs. Red squadron combat starting in staggered 2-column echelon formation on opposing team runways with a synchronized 3-second takeoff countdown.
- **Realism TDM**: No gun overheat or infinite missile/flare cooldowns — every jet carries finite magazine & reserve ammo, finite missiles/ordnance, and finite flare salvos. Reload mid-flight (<kbd>T</kbd>), or lower landing gear (<kbd>G</kbd>), land at your `[HOME BASE]` airfield, and come to a complete stop for 15 seconds to repair, rearm, and reposition for takeoff.
- **Gate Race**: High-speed aerobatic time trial through checkpoint rings.

### 2. Six Playable Fighter Jets (Single Primary Weapon + Secondary Ordnance)
Each aircraft carries **one dedicated primary weapon** (either high-ROF **Guns** or heavy 30mm **Cannons**) plus its secondary missiles/ordnance:

| Aircraft | Role | Hull / Armor | Primary Weapon (Slot 1) | Secondary Ordnance (Slot 2) | Realism Ammo / Flares |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **F-16 Fighting Falcon** | Agile All-Rounder | 60 HP · 0% | **GUNS** · M197 20mm Light MG | AIM-9X Heat-Seekers (`2`) | `100 / 400` · `4` Flares |
| **F/A-18F Super Hornet** | Armored Brawler / CAS | 120 HP · 30% | **CANNONS** · GAU-8/A 30mm | Hydra 70 Rocket Pods (`4`) | `45 / 180` · `5` Flares |
| **JAS 39 Gripen** | Radar-Stealth Striker | 95 HP · 15% | **CANNONS** · Heavy 30mm | GBU-31 Heavy Bombs (`4`) · **Passive Stealth** | `40 / 160` · `4` Flares |
| **Su-35 Flanker-E** | Air Superiority | 60 HP · 0% | **GUNS** · M61A2 20mm Vulcan | AIM-120 AMRAAM Radar (`2` · 2.5 mi) | `110 / 440` · `5` Flares |
| **MiG-25 Foxbat** | Supersonic Interceptor | 80 HP · 10% | **CANNONS** · GSh-30-1 30mm | R-40 Acrid Snap-Lock Radar (`3` · 2.0 mi) | `35 / 140` · `4` Flares |
| **J-10 Vigorous Dragon** | Knife-Fight Dogfighter | 60 HP · 0% | **GUNS** · Type 23-3 23mm Twin | PL-10 High-Off-Boresight IR (`2`) | `120 / 480` · `5` Flares |

### 3. Four Dual-Runway Combat Zones
- **Big Sur**: Coastal cliffs, ocean haze, and opposing North/South Coastal Airfields.
- **Seattle**: Real-elevation Puget Sound, Lake Union & Lake Washington, Space Needle, Lumen Field, T-Mobile Park, Sea-Tac International & North Seattle Airfield.
- **Alpine Canyon**: Winding mountain gorge, hydroelectric dam, observatories, and opposing valley airbases.
- **Pacific Archipelago**: Tropical volcanic islands, carrier group, suspension bridge, and opposing island airbases.

### 4. Retractable Landing Gear, AI Personalities & Progression
- **War Thunder-Style Landing Gear & Runway Physics**: Animated tricycle gear & bay doors on all 6 jets, 300 MPH max safe gear speed with flashing HUD overspeed warning, smooth wheel rotation & gradual liftoff, taxi steering, wheel braking, and 15-second airfield rearm & repair.
- **Autonomous AI Squadrons**: 4 selectable bot personalities (*Rookie*, *Aggressive*, *Boom & Zoom*, *Ace*) that take off in formation, retract gear, dogfight with realistic imperfections, and RTB to land & rearm when low on missiles, flares, or ammo.
- **Per-Aircraft Skin Progression**: 48 skins across **Common**, **Rare**, **Epic**, **Legendary**, and **Mythic** (*Void Bloom* animated parallax dark-matter shader).

---

## Default Controls (All Rebindable in Settings)

| Action | Keyboard / Mouse |
| :--- | :--- |
| **Pitch & Yaw Aim** | Mouse (zero roll wobble) |
| **Manual Pitch / Roll / Yaw** | <kbd>W</kbd>/<kbd>S</kbd> Pitch · <kbd>A</kbd>/<kbd>D</kbd> Roll · <kbd>Q</kbd>/<kbd>E</kbd> Yaw |
| **Throttle Up / Down** | <kbd>R</kbd> / <kbd>C</kbd> |
| **Afterburner Boost / Airbrake & Wheel Brake** | <kbd>Shift</kbd> / <kbd>Ctrl</kbd> |
| **Landing Gear** | <kbd>G</kbd> (slow below 300 MPH to deploy) |
| **Fire Primary / Secondary** | <kbd>Left Click</kbd> (or <kbd>Space</kbd>) / <kbd>Right Click</kbd> |
| **Select Primary / Missiles / Cycle** | <kbd>1</kbd> / <kbd>2</kbd> / <kbd>F</kbd> or Mouse Wheel |
| **Reload Primary (Realism TDM)** | <kbd>T</kbd> |
| **Deploy Flares** | <kbd>X</kbd> |
| **Cockpit / 3rd-Person View · Free Look · Scoreboard** | <kbd>V</kbd> · Hold <kbd>Left Alt</kbd> · Hold <kbd>Tab</kbd> |

---

## Multiplayer & Automated Windows Releases

- **Authoritative ENet Multiplayer**: Lobby with live chat, synchronized loading, join-in-progress, velocity-integrated client smoothing, live bullet/cannon tracers, and full Host/Client HUD & audio parity over LAN or Tailscale.
- **Automatic Windows Builds**: Grab the latest verified Windows ZIP from the [Releases](https://lfs.dudeltron14.win/Dudeltron14/urban-air-superiority/releases) page.

## Running Headless Tests

```powershell
.\godot.cmd --headless --path game --script res://test_combat.gd
.\godot.cmd --headless --path game --script res://test_combat_hud.gd
.\godot.cmd --headless --path game --script res://test_landing_gear.gd
.\godot.cmd --headless --path game --script res://test_bot_ai.gd
.\godot.cmd --headless --path game --script res://test_progression.gd
```
