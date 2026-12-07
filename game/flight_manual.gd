extends VBoxContainer

signal back_requested

const CHAPTERS := [
	{
		"id": "flight",
		"tab": "1. FLIGHT & INPUTS",
		"title": "CHAPTER 1  ·  FLIGHT CONTROLS, TAKEOFF & LANDING",
		"subtitle": "Mouse Pitch/Yaw Aim, Manual Roll, Landing Gear, Runway Operations & Controller Flight",
		"image": "res://manual/ch1_flight_controls.png",
		"caption": "In-game Settings & Controls screen — rebind any Keyboard/Mouse action or configure a Controller / FPV Radio.",
		"body": """PRIMARY INPUT METHOD (SETTINGS & PAUSE MENU)
• Open SETTINGS & CONTROLS from the title screen (or press Esc mid-flight) to choose MOUSE & KEYBOARD or CONTROLLER / JOYSTICK as your primary input, and rebind any keyboard or mouse action.

MOUSE & KEYBOARD CONTROLS (DEFAULTS)
• Mouse Aim: Controls Pitch & Yaw smoothly without roll wobble. Pull smoothly past vertical for full 360° loops.
• Flight Axes: W / S Pitch  ·  A / D Roll  ·  Q / E Yaw (rolling with A/D works smoothly alongside mouse aim).
• Throttle & Speed: R Throttle Up  ·  C Throttle Down  ·  Hold Left Shift Afterburner Boost  ·  Hold Left Ctrl Airbrake / Wheel Brake.
• Landing Gear & Reload: Press G to deploy/retract Landing Gear  ·  Press T to Reload primary weapon (Realism TDM).
• Camera & HUD: Press V to toggle Cockpit / 3rd-Person view  ·  Hold Left Alt + Mouse to Free-Look  ·  Press Tab to toggle Scoreboard  ·  Press H for In-Flight Controls Cheat-Sheet  ·  Press Enter for Squadron Chat  ·  F1–F4 Quick Radio Callouts.

RUNWAY TAKEOFF, LANDING & AIRFIELD REARM
• Takeoff: Apply full throttle (R + Shift) down the runway centerline. Once above takeoff speed, pull back smoothly to rotate and lift off, then press G to retract gear.
• Landing: Press G to lower landing gear on approach, line up with your team's runway, keep wings level with a gentle descent, touch down smoothly, and hold Left Ctrl to apply wheel brakes.
• Taxiing: While on the ground, apply light throttle (10–30%) and steer with Q / E (or Mouse Yaw / A / D) to taxi along the runway; hold Left Ctrl to apply wheel brakes.
• Rearm & Repair: Come to a complete stop (< 3 mph) on your friendly runway for 15 seconds to fully repair your hull and refill ammo, missiles, and flares — once finished, you are automatically repositioned at the takeoff threshold ready to launch again.

CONTROLLER / USB JOYSTICK / FPV RADIO
• Connect any Xbox, PlayStation, HOTAS, or USB FPV Radio and bind axes in SETTINGS & CONTROLS for direct raw-stick flight and analog throttle.""",
	},
	{
		"id": "cockpit",
		"tab": "2. COCKPIT & HUD",
		"title": "CHAPTER 2  ·  PER-AIRCRAFT COCKPIT HUDS & INSTRUMENTS",
		"subtitle": "Unique Avionics Suites, Imperial Telemetry & Reactive 3D Cockpit Gauges for Every Airframe",
		"image": "res://manual/ch2_cockpit_hud.png",
		"caption": "Live in-game Cockpit view displaying per-aircraft HUD telemetry, mini-map, targeting overlay, and reactive 3D instruments.",
		"body": """LIVE COCKPIT & CHASE HUD ELEMENTS
Each aircraft features its own tailored cockpit HUD layout, color palette, reticle, and mini-map style using Imperial flight units:
• Targeting Overlay: Bore reticle, flight-path marker, enemy target diamonds (solid = clear LOS, dashed = occluded), ballistic lead pip, and missile lock-on ring.
• Tactical Mini-Map: Real-time radar showing aircraft bearings and altitudes (the JAS 39 Gripen stays hidden from enemy radar).
• Weapons & Ammo Panel: Two-slot weapon selector ([1] Primary Gun or Cannon · [2] Missiles/Ordnance), heat bar (Arcade) or magazine/reserve ammo & reload progress (Realism TDM), missile charges, and flare status.
• Flight & Airfield Telemetry: Live MPH airspeed, FT altitude, FT/S climb rate, MI/FT target distances, Landing Gear status pill, [HOME BASE] friendly runway waypoint in TDM modes, and live Rearm & Repair progress bar.

REACTIVE 3D COCKPIT INSTRUMENTS
• Analog airspeed, altitude, RPM, and compass dials react continuously to flight telemetry.
• Gimballed 3D attitude spheres & horizon ladders track pitch and roll in real time.
• Animated 3D throttle levers and emissive VSI / throttle / boost / weapon bar stacks respond to every maneuver.""",
	},
	{
		"id": "guns",
		"tab": "3. GUNS & LEAD AIM",
		"title": "CHAPTER 3  ·  PRIMARY WEAPONS, RELOADING & BALLISTIC LEAD",
		"subtitle": "Single Primary Loadouts, Thermal vs. Realism Ammo Management & Leading Moving Targets",
		"image": "res://manual/ch3_guns_lead.png",
		"caption": "In-game aerial dogfight showing target diamonds, ballistic lead pip, tracers, and close-quarters gunnery.",
		"body": """SINGLE PRIMARY WEAPON + MISSILES
• Every jet carries ONE dedicated primary weapon (either high-ROF Guns OR heavy 30mm Cannons) plus its secondary Missiles/Ordnance:
  - GUNS (Slot 1): F-16 (M197 20mm MG), Su-35 (M61A2 20mm Vulcan), J-10 (Type 23-3 23mm Twin).
  - CANNONS (Slot 1): F/A-18F (GAU-8/A 30mm), JAS 39 Gripen (Heavy 30mm Autocannon), MiG-25 (GSh-30-1 30mm).
• Weapon Switching: Press 1 (Primary) or 2 (Missiles), or press F / Mouse Wheel to toggle between them.
• Firing: Left Mouse Button / Spacebar / Controller FirePrimary fires your active weapon.

ARCADE HEAT vs. REALISM TDM AMMO & RELOAD
• Arcade Modes (FFA / Urban TDM): Sustained bursts build gun heat. Release the trigger before 100% to avoid overheat lockout.
• Realism TDM: No gun overheat! Each aircraft carries a finite magazine and reserve ammo pool. Press T (rebindable) to reload mid-flight from reserve, or empty a magazine to auto-reload. When Winchester (0/0), land at your friendly airfield to rearm.

BALLISTIC LEAD INDICATOR & SUPERSONIC AUDIO
• Whenever your Primary weapon (Slot 1) is active, hostile aircraft within 1.0 mi (5,250 ft) display a tethered Lead Aim Circle + Center Pip ahead of their nose. Aim at the Lead Pip to account for bullet travel time.
• Incoming enemy gunfire whizzing near your fuselage produces directional supersonic crack/flyby audio.""",
	},
	{
		"id": "missiles",
		"tab": "4. MISSILES & FLARES",
		"title": "CHAPTER 4  ·  MISSILES, RADAR LOCKS, HARD DECK & FLARES",
		"subtitle": "IR Heat-Seekers, Long-Range Radar Missiles, Hard-Deck Counterplay & Multi-Burst Flares",
		"image": "res://manual/ch4_missiles_flares.png",
		"caption": "In-game tactical view — launch missiles at stand-off range, dive below the radar hard deck, or pop flares to break locks.",
		"body": """HEAT-SEEKERS, RADAR MISSILES & ORDNANCE (SLOT 2 / RIGHT-CLICK)
• Heat-Seekers (F-16 AIM-9X, J-10 PL-10): 1.2 mi lock range. Can also be fired free-flight without waiting for a full lock — the onboard IR seeker latches onto hot targets entering its forward cone.
• Radar Missiles (Su-35 AIM-120 AMRAAM · 2.5 mi, MiG-25 R-40 Acrid · 2.0 mi): Require a solid 1.6s (1.1s on MiG-25) radar lock before launch, with crisp pulsed acquisition pips and a continuous lock tone.
• Ground/Brawler Ordnance: F/A-18F fires 4-rocket Hydra 70 salvos; JAS 39 Gripen drops heavy GBU-31 splash bombs.
• Arcade vs. Realism TDM: In Arcade modes, missile charges replenish automatically over time. In Realism TDM, missiles, rockets, and bombs are finite per sortie — land at your airfield to rearm.

RADAR HARD DECK & FLARE SALVOS (X KEY)
• Radar Hard Deck: Diving below 300 ft AGL breaks enemy radar missile locks and tracking (ground clutter counterplay).
• Defensive RWR & Flares: When locked, the RWR alarm and ENEMY LOCK DETECTED banner trigger. Press X to eject a 4-second paired flare salvo that blocks new locks and decoys incoming missiles.
• In Realism TDM, flares have finite charges (4–5 salvos per jet) and refill upon landing at your home airfield.""",
	},
	{
		"id": "modes",
		"tab": "5. AIRCRAFT & MODES",
		"title": "CHAPTER 5  ·  AIRCRAFT ROSTER, MAPS, MODES & PROGRESSION",
		"subtitle": "Six Authentic Fighter Jets, Four Dual-Runway Combat Zones, Four Game Modes & 48 Unlockable Skins",
		"image": "res://manual/ch5_modes_scoring.png",
		"caption": "In-game Match Scoreboard & Leaderboard tracking kills, assists, deaths, team scores, and rankings.",
		"body": """SIX PLAYABLE AIRCRAFT
• F-16 FIGHTING FALCON (60 HP): Agile all-rounder · 20mm Light MG + AIM-9X Heat-Seekers (100/400 Realism ammo).
• F/A-18F SUPER HORNET (120 HP · 30% Armor): Armored brawler · 30mm GAU-8 Cannon + Hydra 70 Rocket Pods (45/180).
• JAS 39 GRIPEN (95 HP · 15% Armor · STEALTH): Immune to radar/missile locks & hidden from enemy radar · 30mm Cannon + GBU-31 Bombs (40/160) · Afterburner Boost temporarily breaks its 245 mph cap.
• SU-35 FLANKER-E (60 HP): High-agility air superiority · 20mm Vulcan + 2.5 mi AIM-120 AMRAAM Radar Missiles (110/440).
• MIG-25 FOXBAT (80 HP · 10% Armor): Supersonic boom-and-zoom interceptor · 30mm GSh-30-1 Cannon + 3x Snap-Lock R-40 Radar Missiles (35/140).
• J-10 VIGOROUS DRAGON (60 HP): Knife-fight dogfighter · 23mm Twin Guns + High-Off-Boresight PL-10 Heat-Seekers (120/480).

COMBAT ZONES & GAME MODES
• Four Maps (all with dual opposing team runways & race ring circuits): Big Sur, Seattle, Alpine Canyon, and Pacific Archipelago.
• Modes: Urban FFA, Urban TDM, Realism TDM (finite ammo/missiles/flares, component damage, visual/WSO spotting, airfield repair & rearm), and Attack / Defend (armored strike objectives resistant to guns/cannons — use Hydra rockets, GBU-31 bombs, Laser AGMs, or Predator FPV).
• Scoring & Skin Progression: Press Tab to toggle the scoreboard (Kills +100, Assists +50, Shared WSO Crew Credit). Complete per-aircraft challenges in ACHIEVEMENTS to unlock 48 skins across Common, Rare, Epic, Legendary, and Mythic (Void Bloom) tiers.""",
	},
	{
		"id": "wso",
		"tab": "6. WSO & REALISM",
		"title": "CHAPTER 6  ·  WSO CO-PILOT, BELLY TGP / FLIR & REALISM SPOTTING",
		"subtitle": "Tandem Rear-Seat Operations, Gimbaled FLIR Pod, Predator FPV Missiles & Visual Recon",
		"image": "res://manual/ch2_cockpit_hud.png",
		"caption": "Ride in the rear seat of any friend's jet (or launch Solo WSO with an AI Pilot) to run FLIR recon, independent flares, Laser AGMs, and Predator FPV missiles.",
		"body": """BOARDING AS WSO (MULTIPLAYER & SOLO AI PILOT)
• Multiplayer Lobby: Pick "RIDE AS WSO -> [Pilot]" under CREW SEAT to board any friend's jet (all 6 aircraft supported). Crew members respawn together in the same jet.
• Solo WSO (AI Pilot): Click SOLO WSO (AI PILOT) on the title screen to jump straight into the rear cockpit with an AI pilot flying your jet.
• Detach & Takeover: Press B on death or while landed on the airstrip to detach into your own solo jet. If your pilot disconnects mid-match, you automatically take over flight controls!

WSO CONTROLS & VIEWPOINTS (REBINDABLE IN SETTINGS)
• Rear-Seat 3D Cockpit (Default): Move Mouse freely (±165° yaw, -45°..+75° pitch) with zero snap-back to scan the sky and read all 4 live MFDs (Tactical, TGP Gimbal, CMDS/RWR, Stores/Flight).
• Belly TGP / FLIR Camera (V): Toggle fullscreen aircraft-relative gimbaled belly pod · Mouse slews gimbal · Mouse Wheel zooms 1x / 3x / 8x · Press T to cycle EO-TV / FLIR WHOT / FLIR NV-Green (enemy aircraft & ground objectives glow bright white/green hot in FLIR!).
• Laser Designation (Right-Click / L): Lases air or ground targets, doubling (2x) your Pilot's radar lock speed and guiding Laser AGMs.
• Independent WSO Flares (X / F): 4 dedicated WSO flare salvos on their own recharge pool — decoy incoming missiles without spending your Pilot's flares (+50 bonus).
• WSO Ordnance (1 / 2 / 3 or Q to cycle, Left-Click to fire):
  - [1] LASER AGM / SDB (2x, auto-reload): Guides onto lased air or ground targets with heavy splash damage.
  - [2] OFF-BORESIGHT A2A POD (2x, auto-reload): Wide-cone agile air-to-air missile.
  - [3] PREDATOR FPV MISSILE: Launches a nose-camera FPV missile you steer directly with Mouse / WASD (Hold Shift / LMB to boost, press E or V to exit FPV early).

REALISM MODE SPOTTING & SHARED CREW CREDIT
• Realism Spotting: Enemy aircraft are hidden from radar/minimap and have no red targeting diamond until spotted for 5 seconds (flying directly at them or into their flight path within visible distance) — OR spotted instantly by a WSO scanning with TGP/FLIR or laser designation!
• Shared Crew Credit: WSO kills grant the Pilot an Assist, and Pilot kills on WSO-designated targets grant the WSO an Assist.""",
	},
]

var _chapter_buttons: Array[Button] = []
var _title_label: Label
var _subtitle_label: Label
var _image_rect: TextureRect
var _caption_label: Label
var _body_label: Label
var _scroll: ScrollContainer
var _active_index: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 24
	offset_top = 16
	offset_right = -24
	offset_bottom = -20
	add_theme_constant_override("separation", 10)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	var eyebrow := Label.new()
	eyebrow.text = "BREAK LOCK  ·  PILOT FIELD REFERENCE"
	eyebrow.add_theme_font_size_override("font_size", 11)
	eyebrow.add_theme_color_override("font_color", Color("efc87f"))
	title_box.add_child(eyebrow)

	var main_title := Label.new()
	main_title.text = "TACTICAL FLIGHT & COMBAT MANUAL"
	main_title.add_theme_font_size_override("font_size", 24)
	main_title.add_theme_color_override("font_color", Color("fff9ed"))
	title_box.add_child(main_title)

	var back_top := Button.new()
	back_top.name = "BackTop"
	back_top.text = "◀  BACK TO TITLE"
	back_top.custom_minimum_size = Vector2(180, 38)
	back_top.pressed.connect(func(): back_requested.emit())
	header.add_child(back_top)

	# Main split: Left chapter sidebar + Right illustrated content pane
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	add_child(split)

	var sidebar := VBoxContainer.new()
	sidebar.name = "ChapterList"
	sidebar.custom_minimum_size.x = 225
	sidebar.add_theme_constant_override("separation", 6)
	split.add_child(sidebar)

	var chap_hdr := Label.new()
	chap_hdr.text = "CHAPTERS"
	chap_hdr.add_theme_font_size_override("font_size", 12)
	chap_hdr.add_theme_color_override("font_color", Color("9ecad8"))
	sidebar.add_child(chap_hdr)

	_chapter_buttons.clear()
	for i in CHAPTERS.size():
		var ch: Dictionary = CHAPTERS[i]
		var btn := Button.new()
		btn.name = "Chapter_%d" % i
		btn.text = str(ch.tab)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size.y = 40
		btn.pressed.connect(select_chapter.bind(i))
		sidebar.add_child(btn)
		_chapter_buttons.append(btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(spacer)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 6)
	sidebar.add_child(nav_row)
	var prev_btn := Button.new()
	prev_btn.name = "PrevChapter"
	prev_btn.text = "◀ PREV"
	prev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_btn.custom_minimum_size.y = 34
	prev_btn.pressed.connect(func(): select_chapter(posmod(_active_index - 1, CHAPTERS.size())))
	nav_row.add_child(prev_btn)
	var next_btn := Button.new()
	next_btn.name = "NextChapter"
	next_btn.text = "NEXT ▶"
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_btn.custom_minimum_size.y = 34
	next_btn.pressed.connect(func(): select_chapter(posmod(_active_index + 1, CHAPTERS.size())))
	nav_row.add_child(next_btn)

	# Content panel
	var content_panel := PanelContainer.new()
	content_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var cbox := StyleBoxFlat.new()
	cbox.bg_color = Color(0.015, 0.04, 0.07, 0.90)
	cbox.border_width_left = 2
	cbox.border_width_top = 1
	cbox.border_width_right = 1
	cbox.border_width_bottom = 1
	cbox.border_color = Color("efc87f")
	cbox.content_margin_left = 18
	cbox.content_margin_right = 18
	cbox.content_margin_top = 14
	cbox.content_margin_bottom = 14
	content_panel.add_theme_stylebox_override("panel", cbox)
	split.add_child(content_panel)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_panel.add_child(_scroll)

	var content_vbox := VBoxContainer.new()
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vbox.add_theme_constant_override("separation", 8)
	_scroll.add_child(content_vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 20)
	_title_label.add_theme_color_override("font_color", Color("efc87f"))
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.add_theme_color_override("font_color", Color("9ecad8"))
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content_vbox.add_child(_subtitle_label)

	var img_frame := PanelContainer.new()
	img_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ibox := StyleBoxFlat.new()
	ibox.bg_color = Color(0.01, 0.02, 0.04, 0.95)
	ibox.border_width_left = 1
	ibox.border_width_top = 1
	ibox.border_width_right = 1
	ibox.border_width_bottom = 1
	ibox.border_color = Color(0.45, 0.72, 0.85, 0.55)
	ibox.content_margin_left = 4
	ibox.content_margin_right = 4
	ibox.content_margin_top = 4
	ibox.content_margin_bottom = 4
	img_frame.add_theme_stylebox_override("panel", ibox)
	content_vbox.add_child(img_frame)

	_image_rect = TextureRect.new()
	_image_rect.name = "ChapterImage"
	_image_rect.custom_minimum_size = Vector2(0, 310)
	_image_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img_frame.add_child(_image_rect)

	_caption_label = Label.new()
	_caption_label.add_theme_font_size_override("font_size", 11)
	_caption_label.add_theme_color_override("font_color", Color("a9bcc4"))
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content_vbox.add_child(_caption_label)

	_body_label = Label.new()
	_body_label.name = "ChapterBody"
	_body_label.add_theme_font_size_override("font_size", 14)
	_body_label.add_theme_color_override("font_color", Color("f4f1e7"))
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content_vbox.add_child(_body_label)

	select_chapter(0)


func select_chapter(index: int) -> void:
	_active_index = clampi(index, 0, CHAPTERS.size() - 1)
	var ch: Dictionary = CHAPTERS[_active_index]
	if _title_label:
		_title_label.text = str(ch.title)
	if _subtitle_label:
		_subtitle_label.text = str(ch.subtitle)
	if _caption_label:
		_caption_label.text = str(ch.caption)
	if _body_label:
		_body_label.text = str(ch.body)
	if _image_rect:
		var img_path: String = str(ch.image)
		var tex: Texture2D = load(img_path) as Texture2D if ResourceLoader.exists(img_path) else null
		if tex == null:
			var abs_path := ProjectSettings.globalize_path(img_path)
			if FileAccess.file_exists(abs_path):
				var img := Image.load_from_file(abs_path)
				if img != null and not img.is_empty():
					tex = ImageTexture.create_from_image(img)
		_image_rect.texture = tex
	if _scroll:
		_scroll.scroll_vertical = 0
	for i in _chapter_buttons.size():
		var b: Button = _chapter_buttons[i]
		if i == _active_index:
			b.add_theme_color_override("font_color", Color("efc87f"))
		else:
			b.remove_theme_color_override("font_color")


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		back_requested.emit()
