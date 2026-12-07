extends Node3D
class_name ServiceCutsceneDirector

# ==============================================================================
# MONSTER HUNTER-STYLE PROCEDURAL 3D REARM / REPAIR / AERIAL REFUEL CUTSCENES
# High-detail grounded 3D ground support equipment (Fuel Bowser Truck, MJ-1
# Munitions Loader Cart, Tarmac Floodlight Carts), realistic forward-pointing
# ordnance on underwing pylons, velocity-stretched incandescent welding sparks,
# and smooth rhythmic camera cinematography unique to all 6 aircraft.
# ==============================================================================

const ServiceAssets = preload("res://service_assets.gd")
const PROBE_TIP := Vector3(0.0, 0.096, -1.33)
const TOP_OFF_BEAT := 0.64
const TRANSFER_STOP := 0.685
const UNLATCH_START := 0.750

const AIRCRAFT_NAMES := [
	"F-16 FIGHTING FALCON",
	"F/A-18F SUPER HORNET",
	"JAS 39 GRIPEN",
	"Su-35 FLANKER-E",
	"MiG-25 FOXBAT",
	"J-10 VIGOROUS DRAGON",
]

var active: bool = false
var mode: String = "runway"
var plane_type: int = 0
var elapsed: float = 0.0
var duration: float = 6.5
var _target_plane: Node3D = null
var _tanker_drogue: Node3D = null
var _drogue_visual: Node3D
var _tanker_hose: Node3D
var _hose_anchor: Vector3
var _hose_end_rest: Vector3
var _hose_rest_sag: float = 1.35
var _hose_recoil_dirty: bool = false
var _receiver_model: Node3D = null
var _receiver_rest: Transform3D
var _plumes: Dictionary = {}
var _props_root: Node3D = null
var _beat_index: int = -1
var _ready_triggered: bool = false
var _ground_y_local: float = -1.25 # Tarmac surface in plane-local Y (wheels rest here)

var _prop_parts: Dictionary = {}
var _sparks: Array[Dictionary] = []
var _spark_mesh: BoxMesh = null
var _weld_light: OmniLight3D = null
var _sfx_player: AudioStreamPlayer = null
var _sfx_cache: Dictionary = {}

var cam_world_pos: Vector3 = Vector3.ZERO
var cam_look_pos: Vector3 = Vector3.ZERO
var cam_fov: float = 48.0
var current_beat_label: String = ""

func _ready() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = "Engines" if AudioServer.get_bus_index("Engines") >= 0 else "Master"
	_sfx_player.volume_db = -3.0
	add_child(_sfx_player)
	_build_sfx_bank()

func _build_sfx_bank() -> void:
	_sfx_cache["clunk"] = _synth_clunk(115.0, 0.16)
	_sfx_cache["lock"] = _synth_lock_snap(540.0, 0.14)
	_sfx_cache["spark"] = _synth_spark(0.24)
	_sfx_cache["fuel"] = _synth_rising_chime(340.0, 680.0, 0.36)
	_sfx_cache["ready"] = _synth_ready_fanfare()

func _make_wav(samples: PackedByteArray, rate: int = 22050) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	return wav

func _synth_clunk(freq: float, dur: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(rate)
		var env: float = exp(-t * 28.0)
		var s: float = (sin(TAU * freq * t * (1.0 - t * 2.5)) * 0.7 + sin(TAU * freq * 2.7 * t) * 0.3) * env
		data.encode_s16(i * 2, clampi(int(s * 24000.0), -32767, 32767))
	return _make_wav(data, rate)

func _synth_lock_snap(freq: float, dur: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(rate)
		var env: float = exp(-t * 34.0)
		var s: float = (sin(TAU * freq * t) * 0.55 + sin(TAU * freq * 1.5 * t) * 0.45) * env
		data.encode_s16(i * 2, clampi(int(s * 22000.0), -32767, 32767))
	return _make_wav(data, rate)

func _synth_spark(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in range(n):
		var t: float = float(i) / float(rate)
		var env: float = exp(-t * 11.0) * (0.5 + 0.5 * sin(t * 95.0))
		var s: float = rng.randf_range(-1.0, 1.0) * 0.42 * env
		data.encode_s16(i * 2, clampi(int(s * 20000.0), -32767, 32767))
	return _make_wav(data, rate)

func _synth_rising_chime(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(rate)
		var u: float = t / dur
		var freq: float = lerpf(f0, f1, u)
		var env: float = sin(u * PI) * 0.65
		var s: float = (sin(TAU * freq * t) * 0.7 + sin(TAU * freq * 2.0 * t) * 0.25) * env
		data.encode_s16(i * 2, clampi(int(s * 21000.0), -32767, 32767))
	return _make_wav(data, rate)

func _synth_ready_fanfare() -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.78
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(rate)
		var s := 0.0
		if t < 0.14:
			s = (sin(TAU * 523.25 * t) + 0.35 * sin(TAU * 1046.5 * t)) * exp(-t * 14.0) * 0.55
		elif t < 0.28:
			var lt: float = t - 0.14
			s = (sin(TAU * 659.25 * lt) + 0.35 * sin(TAU * 1318.5 * lt)) * exp(-lt * 14.0) * 0.58
		else:
			var lt2: float = t - 0.28
			s = (sin(TAU * 783.99 * lt2) * 0.45 + sin(TAU * 1046.5 * lt2) * 0.45 + sin(TAU * 523.25 * lt2) * 0.25) * exp(-lt2 * 4.2) * 0.65
		data.encode_s16(i * 2, clampi(int(s * 26000.0), -32767, 32767))
	return _make_wav(data, rate)

func _play_sfx(key: String) -> void:
	if _sfx_player and _sfx_cache.has(key):
		_sfx_player.bus = "Engines" if AudioServer.get_bus_index("Engines") >= 0 else "Master"
		_sfx_player.stream = _sfx_cache[key]
		_sfx_player.play()

func start_runway_cutscene(plane_node: Node3D, p_type: int, dur: float = 6.5) -> void:
	stop_cutscene()
	if not is_instance_valid(plane_node):
		return
	active = true
	mode = "runway"
	plane_type = clampi(p_type, 0, 5)
	duration = maxf(4.5, dur)
	elapsed = 0.0
	_beat_index = -1
	_ready_triggered = false
	_target_plane = plane_node
	_tanker_drogue = null
	_find_plumes()
	for plume: Node3D in _plumes:
		plume.hide()
	_build_runway_diorama()
	_play_sfx("clunk")

func start_air_refuel_cutscene(plane_node: Node3D, drogue_node: Node3D, p_type: int, dur: float = 4.5) -> void:
	stop_cutscene()
	if not is_instance_valid(plane_node):
		return
	active = true
	mode = "air_refuel"
	plane_type = clampi(p_type, 0, 5)
	duration = maxf(3.0, dur)
	elapsed = 0.0
	_beat_index = -1
	_ready_triggered = false
	_target_plane = plane_node
	_tanker_drogue = drogue_node
	if is_instance_valid(drogue_node):
		_drogue_visual = drogue_node.get_node_or_null("Visual") as Node3D
		if _drogue_visual and drogue_node.get_parent():
			_tanker_hose = drogue_node.get_parent().get_node_or_null("ServiceHose") as Node3D
			if _tanker_hose:
				_hose_anchor = _tanker_hose.get_node("StartCoupling").position
				_hose_end_rest = _tanker_hose.get_node("EndCoupling").position
				_hose_rest_sag = float(_tanker_hose.get_meta("hose_sag", 1.35))
	# The production visual puts its imported airframe (or mesh fallback) first.
	_receiver_model = plane_node.get_child(0) as Node3D if plane_node.get_child_count() > 0 else null
	if is_instance_valid(_receiver_model):
		_receiver_rest = _receiver_model.transform
	_find_plumes()
	_build_air_refuel_props()
	_play_sfx("lock")

func stop_cutscene() -> void:
	active = false
	if is_instance_valid(_receiver_model):
		_receiver_model.transform = _receiver_rest
	_receiver_model = null
	for plume: Node3D in _plumes:
		if is_instance_valid(plume):
			plume.position = _plumes[plume][0]
			plume.rotation = Vector3.ZERO
			if mode == "runway":
				plume.visible = _plumes[plume][1]
				plume.scale = _plumes[plume][2]
	_plumes.clear()
	_target_plane = null
	_tanker_drogue = null
	if is_instance_valid(_drogue_visual):
		_drogue_visual.position = Vector3.ZERO
	if is_instance_valid(_tanker_hose):
		_tanker_hose.transform = Transform3D.IDENTITY
		ServiceAssets.update_curved_hose(_tanker_hose, _hose_anchor, _hose_end_rest, _hose_rest_sag, 24, 12)
	_hose_recoil_dirty = false
	_drogue_visual = null
	_tanker_hose = null
	_prop_parts.clear()
	_weld_light = null
	if is_instance_valid(_props_root):
		_props_root.queue_free()
		_props_root = null
	for sp in _sparks:
		if is_instance_valid(sp.get("node")):
			sp.node.queue_free()
	_sparks.clear()

func _find_plumes() -> void:
	for pivot in _target_plane.get_children():
		if not pivot is Node3D or pivot.get_child_count() != 2:
			continue
		var cone := pivot.get_child(0) as MeshInstance3D
		var mat := cone.material_override as ShaderMaterial if cone else null
		if mat and mat.shader and mat.shader.resource_path == "res://shaders/afterburner_plume.gdshader":
			_plumes[pivot] = [pivot.position, pivot.visible, pivot.scale]

func _build_runway_diorama() -> void:
	_props_root = Node3D.new()
	_props_root.name = "ServiceDiorama"
	_target_plane.add_child(_props_root)

	# 1. Dual Mobile Tarmac Floodlight Carts (firmly grounded on runway at y = _ground_y_local)
	# Illuminates the aircraft's metallic paint, wings, and underside like a real flight-line!
	var light_l := ServiceAssets.build_worklight_cart(_props_root, 4.8)
	light_l.position = Vector3(-4.8, _ground_y_local, -3.2)
	light_l.rotation_degrees.y = -48.0
	var light_r := ServiceAssets.build_worklight_cart(_props_root, 4.2)
	light_r.position = Vector3(5.2, _ground_y_local, 2.6)
	light_r.rotation_degrees.y = 132.0

	# 2. Grounded 3D Military Fuel Bowser Truck parked on the starboard side + ONE continuous extruded rubber hose
	var truck_d := ServiceAssets.build_fuel_truck(_props_root)
	var truck_root: Node3D = truck_d["root"]
	truck_root.position = Vector3(4.6, _ground_y_local, -0.6)
	truck_root.rotation_degrees.y = -12.0
	var hose_start: Vector3 = truck_root.transform * Vector3(truck_d["hose_anchor"])
	var hose_end := Vector3(0.46, -0.34, -0.55) # Ventral starboard fuselage refueling receptacle
	var hose_d: Dictionary = ServiceAssets.build_curved_hose(_props_root, hose_start, hose_end, 0.52)
	_prop_parts["fuel_truck"] = truck_root
	_prop_parts["truck_park"] = truck_root.position
	_prop_parts["hose_anchor"] = hose_start
	_prop_parts["hose_anchor_local"] = Vector3(truck_d["hose_anchor"])
	_prop_parts["hose_end"] = hose_end
	_prop_parts["fuel_beacon"] = truck_d.get("beacon")
	_prop_parts["fuel_pump_wheel"] = truck_d.get("pump_wheel")
	_prop_parts["fuel_hose"] = hose_d["root"]
	_prop_parts["fuel_curve_pts"] = hose_d["curve_pts"]
	_prop_parts["fuel_pulses"] = hose_d["pulses"]
	_prop_parts["fuel_nozzle"] = hose_d["nozzle"]

	# 3. Grounded 3D MJ-1B "Jammer" Munitions Loader Cart positioned cleanly under the active hardpoint
	var loader_d := ServiceAssets.build_ordnance_loader(_props_root)
	var loader_root: Node3D = loader_d["root"]
	var loader_lift: Node3D = loader_d["lift"]
	_prop_parts["loader_root"] = loader_root
	_prop_parts["loader_lift"] = loader_lift
	_prop_parts["loader_piston"] = loader_d.get("piston")
	_prop_parts["loader_scissor_a"] = loader_d.get("scissor_a")
	_prop_parts["loader_scissor_b"] = loader_d.get("scissor_b")
	_update_loader_hydraulics(0.38)

	# 4. Flickering blue-white welding arc OmniLight3D (only active during repair spark bursts)
	_weld_light = OmniLight3D.new()
	_weld_light.light_color = Color(0.72, 0.88, 1.0)
	_weld_light.light_energy = 0.0
	_weld_light.omni_range = 1.65
	_props_root.add_child(_weld_light)

	# 5. Aircraft-specific high-detail ordnance mounted cleanly UNDER wings/belly (strictly y <= -0.55, ZERO poke-through!)
	match plane_type:
		0: # TRAINER: AIM-9X Sidewinder IR missiles hoisted cleanly under wings (y = -0.58)
			loader_root.position = Vector3(-1.55, _ground_y_local, 0.35)
			var m_lift := ServiceAssets.build_missile(loader_lift, 1.45, 0.045, Color("eef2f6"), Color("e8b224"))
			m_lift.position = Vector3(0.0, 0.09, 0.0)
			var m_stbd := ServiceAssets.build_missile(_props_root, 1.45, 0.045, Color("eef2f6"), Color("e8b224"))
			m_stbd.position = Vector3(1.55, -0.58, 0.35)
			_prop_parts["ord_lift"] = m_lift
			_prop_parts["ord_stbd"] = m_stbd

		1: # A-10 BRAWLER: 7-tube Hydra 70 rocket pods hoisted cleanly under wing pylons (zero nose/roof clipping!)
			loader_root.position = Vector3(-1.60, _ground_y_local, 0.30)
			var pod_lift := ServiceAssets.build_hydra_pod(loader_lift)
			pod_lift.position = Vector3(0.0, 0.14, 0.0)
			var pod_r := ServiceAssets.build_hydra_pod(_props_root)
			pod_r.position = Vector3(1.60, -0.58, 0.30)
			_prop_parts["ord_lift"] = pod_lift
			_prop_parts["ord_r"] = pod_r

		2: # GRIPEN STEALTH: GBU-31 JDAM hoisted cleanly under ventral belly pylon (y = -0.62)
			loader_root.position = Vector3(0.0, _ground_y_local, 0.25)
			var jdam := ServiceAssets.build_jdam_bomb(loader_lift)
			jdam.position = Vector3(0.0, 0.13, 0.0)
			_prop_parts["jdam"] = jdam

		3: # F/A-18 INTERCEPTOR: Retractable nose probe + AIM-120 AMRAAM missiles cleanly under wings (y = -0.58)
			loader_root.position = Vector3(-1.65, _ground_y_local, 0.35)
			var m_lift := ServiceAssets.build_missile(loader_lift, 1.65, 0.048, Color("f0f4f8"), Color("e8a620"))
			m_lift.position = Vector3(0.0, 0.09, 0.0)
			var m_stbd := ServiceAssets.build_missile(_props_root, 1.65, 0.048, Color("f0f4f8"), Color("e8a620"))
			m_stbd.position = Vector3(1.65, -0.58, 0.35)

			_prop_parts["ord_lift"] = m_lift
			_prop_parts["ord_stbd"] = m_stbd

		4: # MIG-25 FOXBAT: Heavy Mach-3 R-40 interceptor missiles cleanly under outer wings (y = -0.60)
			loader_root.position = Vector3(-1.90, _ground_y_local, 0.45)
			var m_lift := ServiceAssets.build_missile(loader_lift, 2.05, 0.062, Color("e6ecf2"), Color("d93426"))
			m_lift.position = Vector3(0.0, 0.11, 0.0)
			var m_stbd := ServiceAssets.build_missile(_props_root, 2.05, 0.062, Color("e6ecf2"), Color("d93426"))
			m_stbd.position = Vector3(1.90, -0.60, 0.45)
			_prop_parts["ord_lift"] = m_lift
			_prop_parts["ord_stbd"] = m_stbd

		5: # J-10 DRAGON: PL-12 radar missiles cleanly under delta wings (y = -0.58)
			loader_root.position = Vector3(-1.55, _ground_y_local, 0.40)
			var m_lift := ServiceAssets.build_missile(loader_lift, 1.65, 0.046, Color("eef2f6"), Color("38b6ff"))
			m_lift.position = Vector3(0.0, 0.09, 0.0)
			var m_stbd := ServiceAssets.build_missile(_props_root, 1.65, 0.046, Color("eef2f6"), Color("38b6ff"))
			m_stbd.position = Vector3(1.55, -0.58, 0.40)
			_prop_parts["ord_lift"] = m_lift
			_prop_parts["ord_stbd"] = m_stbd

	var store: Node3D = _prop_parts.get("ord_lift", _prop_parts.get("jdam"))
	_prop_parts["store"] = store
	_prop_parts["loader_park"] = loader_root.position
	var latch := Node3D.new()
	_props_root.add_child(latch)
	latch.position = loader_root.position + store.position + Vector3.UP * (0.65 if plane_type in [1, 2] else 0.70)
	var steel := ServiceAssets.mat(Color("465662"), 0.35, 0.6)
	var jaw_paint := ServiceAssets.mat(Color("ec6b38"), 0.42, 0.2, 0.22)
	ServiceAssets._box(latch, Vector3(0.51, 0.09, 0.32), Vector3(0.0, 0.18, 0.0), steel)
	var jaws: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var jaw := ServiceAssets._box(latch, Vector3(0.10, 0.22, 0.27), Vector3(side * 0.24, 0.08, 0.0), jaw_paint)
		ServiceAssets._box(jaw, Vector3(0.13, 0.045, 0.27), Vector3(-side * 0.045, -0.085, 0.0), jaw_paint)
		jaws.append(jaw)
	_prop_parts["lock_jaws"] = jaws
	# Fitted to the upper wing of each production airframe; skin swaps retain geometry.
	var panel := Vector3(-0.68, [-0.300, -0.239, -0.151, -0.215, -0.272, -0.425][plane_type], 0.64)
	ServiceAssets._box(_props_root, Vector3(0.22, 0.05, 0.63), panel, ServiceAssets.mat(Color("7b8490"), 0.44))
	var seam_nodes: Array[MeshInstance3D] = []
	var damaged := ServiceAssets.mat(Color("241b19"), 0.92)
	for i in range(6):
		var bead := ServiceAssets._box(_props_root, Vector3(0.037, 0.009, 0.076),
			panel + Vector3(0.0, 0.028, -0.25 + i * 0.10), damaged, Vector3(0.0, 11.0 if i % 2 == 0 else -11.0, 0.0))
		seam_nodes.append(bead)
	_prop_parts["weld_panel"] = panel
	_prop_parts["weld_beads"] = seam_nodes
	_prop_parts["weld_finished"] = ServiceAssets.mat(Color("b49d80"), 0.38, 0.45)
	var torch := Node3D.new()
	_props_root.add_child(torch)
	torch.hide()
	ServiceAssets._cyl(torch, 0.065, 0.035, 0.22, Vector3(0.0, 0.11, 0.0), ServiceAssets.mat(Color("eeb36c")))
	ServiceAssets._cyl(torch, 0.080, 0.065, 0.22, Vector3(0.0, 0.33, 0.0), ServiceAssets.mat(Color("46505a")))
	# Keep the grip on the far side of the contact point in the repair insert.
	ServiceAssets._box(torch, Vector3(0.55, 0.15, 0.18), Vector3(0.24, 0.40, 0.0), ServiceAssets.mat(Color("d47c28")))
	ServiceAssets._box(torch, Vector3(0.17, 0.18, 0.21), Vector3(0.46, 0.40, 0.0), ServiceAssets.mat(Color("252b35")))
	torch.rotation_degrees.z = -23.0
	var arc_mat := ServiceAssets.mat(Color("e1faff"))
	arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arc_mat.emission_enabled = true
	arc_mat.emission = Color("8edcff")
	arc_mat.emission_energy_multiplier = 3.0
	_prop_parts["weld_arc"] = ServiceAssets._cyl(torch, 0.027, 0.042, 0.090, Vector3(0.0, -0.045, 0.0), arc_mat)
	_prop_parts["torch"] = torch

func _build_air_refuel_props() -> void:
	_props_root = Node3D.new()
	_props_root.name = "AirRefuelProps"
	_target_plane.add_child(_props_root)
	# Sleek machined titanium & brass refueling probe extending from starboard nose chine
	var probe := ServiceAssets.build_fighter_probe(_props_root, Vector3(0.55, 0.02, -1.86))
	_prop_parts["air_probe"] = probe
	# Keep the opening fixed while the shaft disappears into it, then shut the cap.
	var hatch := Node3D.new()
	_props_root.add_child(hatch)
	hatch.position = probe.position + Vector3(0.0, 0.086, -0.105)
	ServiceAssets._box(hatch, Vector3(0.18, 0.16, 0.027), Vector3(0.0, -0.08, 0.0),
		ServiceAssets.mat(Color("94a9b8"), 0.4, 0.25))
	_prop_parts["probe_hatch"] = hatch
	var contact := OmniLight3D.new()
	contact.position = PROBE_TIP
	contact.light_color = Color("6bf6bf")
	contact.light_energy = 0.0
	contact.omni_range = 1.15
	probe.add_child(contact)
	_prop_parts["air_contact"] = contact
	var amber := ServiceAssets.mat(Color("ffbf58"), 0.38, 0.12, 2.0)
	var bands: Array[MeshInstance3D] = []
	for i in range(3):
		bands.append(ServiceAssets._cyl(probe, 0.064, 0.064, 0.056, Vector3(0.0, 0.055, -0.42 - i * 0.17), amber, Vector3(90, 0, 0)))
	_prop_parts["flow_bands"] = bands
	var sleeve := ServiceAssets._cyl(probe, 0.091, 0.091, 0.17, Vector3(0.0, 0.077, -0.96), ServiceAssets.mat(Color("40515d")), Vector3(90, 0, 0))
	_prop_parts["shutoff_sleeve"] = sleeve
	_prop_parts["completion_ring"] = ServiceAssets._cyl(sleeve, 0.096, 0.096, 0.068, Vector3.ZERO,
		ServiceAssets.mat(Color("55f2ba"), 0.34, 0.2, 2.1))
	# Side-facing fill window on the fixed probe housing, readable with no HUD.
	var meter := Node3D.new()
	meter.position = probe.position + Vector3(0.095, 0.12, 0.14)
	_props_root.add_child(meter)
	ServiceAssets._box(meter, Vector3(0.085, 0.22, 0.68), Vector3.ZERO, ServiceAssets.mat(Color("29333d"), 0.44))
	var track := ServiceAssets.mat(Color("111c25"))
	ServiceAssets._box(meter, Vector3(0.010, 0.12, 0.50), Vector3(0.045, 0.018, 0.052), track)
	var amber_display := ServiceAssets.mat(Color("ffae31"), 0.46, 0.0, 0.9, Color("ffae31"))
	var green_display := ServiceAssets.mat(Color("42ffad"), 0.46, 0.0, 1.3, Color("42ffad"))
	_prop_parts["fill_amber"] = amber_display
	_prop_parts["fill_green"] = green_display
	_prop_parts["fill_bar"] = ServiceAssets._box(meter, Vector3(0.010, 0.085, 0.48), Vector3(0.054, 0.018, 0.052), amber_display)
	for i in range(5):
		ServiceAssets._box(meter, Vector3(0.011, 0.025, 0.012), Vector3(0.05, -0.067, -0.188 + i * 0.12), ServiceAssets.mat(Color("bdc8ca")))
	_prop_parts["full_lamp"] = ServiceAssets._box(meter, Vector3(0.015, 0.12, 0.065), Vector3(0.053, 0.018, -0.255), green_display)
	var fill := OmniLight3D.new()
	fill.position = Vector3(2.5, 1.05, -2.7)
	fill.light_color = Color("ffd7ac")
	fill.light_energy = 1.9
	fill.omni_range = 5.5
	_props_root.add_child(fill)

func _spawn_welding_sparks(local_pos: Vector3, count: int = 18) -> void:
	if not is_instance_valid(_target_plane):
		return
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.014, 0.014, 0.15)
	var world_o: Vector3 = _target_plane.global_transform * local_pos
	var floor_y: float = (_target_plane.global_transform * Vector3(0.0, _ground_y_local, 0.0)).y
	for _i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = _spark_mesh
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = Color(1.0, 0.94, 0.72)
		sm.emission_enabled = true
		sm.emission = Color(1.0, 0.85, 0.45)
		sm.emission_energy_multiplier = 4.5
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = world_o
		add_child(mi)
		var vel := _target_plane.global_basis * Vector3(randf_range(-2.6, 0.45), randf_range(0.7, 2.6), randf_range(-1.8, 1.8))
		_sparks.append({
			"node": mi,
			"mat": sm,
			"vel": vel,
			"floor_y": floor_y,
			"age": 0.0,
			"life": randf_range(0.17, 0.38),
		})

func _update_sparks(delta: float) -> void:
	var i := _sparks.size() - 1
	while i >= 0:
		var sp: Dictionary = _sparks[i]
		sp.age += delta
		var n: MeshInstance3D = sp.node
		if sp.age >= sp.life or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			_sparks.remove_at(i)
		else:
			var t: float = sp.age / sp.life
			sp.vel.y -= 13.5 * delta
			n.position += sp.vel * delta
			# Realistic bounce off tarmac floor!
			if n.position.y < float(sp.floor_y) + 0.03:
				n.position.y = float(sp.floor_y) + 0.03
				sp.vel.y = absf(sp.vel.y) * 0.42
				sp.vel.x *= 0.72
				sp.vel.z *= 0.72
			# Align needle strictly along velocity vector (looks like real motion-blurred welding sparks)
			if sp.vel.length_squared() > 0.05:
				var target_p: Vector3 = n.position + sp.vel
				var up_r := Vector3.UP if absf(sp.vel.normalized().dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
				n.look_at(target_p, up_r)
			var spd_stretch: float = clampf(sp.vel.length() * 0.22, 0.35, 1.4)
			n.scale = Vector3(1.0 - t * 0.5, 1.0 - t * 0.5, spd_stretch * (1.0 - t * 0.4))
			var sm: StandardMaterial3D = sp.mat
			var col: Color = Color(1.0, 0.94, 0.72).lerp(Color(1.0, 0.32, 0.06), clampf(t * 1.4, 0.0, 1.0))
			sm.albedo_color = col
			sm.emission = col
			sm.emission_energy_multiplier = lerpf(4.5, 0.4, t)
		i -= 1

func update_cutscene(delta: float) -> Dictionary:
	_update_sparks(delta)
	if not active or not is_instance_valid(_target_plane):
		stop_cutscene()
		return {"active": false}

	elapsed += delta
	var prog: float = clampf(elapsed / duration, 0.0, 1.0)
	var pxf: Transform3D = _target_plane.global_transform
	var ready_stamp: float = 0.0

	if mode == "runway":
		_update_runway_choreography(prog, pxf, delta)
		if prog >= 0.78:
			ready_stamp = clampf((prog - 0.78) / 0.22, 0.0, 1.0)
			if not _ready_triggered:
				_ready_triggered = true
				_play_sfx("ready")
	else:
		_update_air_refuel_choreography(prog, pxf, delta)
		if prog >= 0.81:
			ready_stamp = clampf((prog - 0.81) / 0.19, 0.0, 1.0)
			if not _ready_triggered:
				_ready_triggered = true
				_play_sfx("ready")

	var finished: bool = elapsed >= duration
	if finished:
		stop_cutscene()

	return {
		"active": not finished,
		"finished": finished,
		"mode": mode,
		"title": "AIRFIELD SERVICE" if mode == "runway" else "AERIAL REFUELING",
		"plane_label": AIRCRAFT_NAMES[plane_type],
		"beat_label": current_beat_label,
		"progress": prog,
		"ready_stamp": ready_stamp,
		"can_cancel": mode == "air_refuel",
	}

func _update_loader_hydraulics(lift_y: float) -> void:
	var piston = _prop_parts.get("loader_piston")
	if is_instance_valid(piston):
		var base_y := 0.28
		var span := maxf(0.10, lift_y - base_y)
		piston.scale.y = span / 0.22
		piston.position.y = base_y + span * 0.5
	var rise := clampf(lift_y - 0.34, 0.02, 0.52)
	var ang_rad := asin(clampf(rise / 0.62, 0.0, 0.92))
	var sc_a = _prop_parts.get("loader_scissor_a")
	if is_instance_valid(sc_a):
		sc_a.rotation.x = -ang_rad
	var sc_b = _prop_parts.get("loader_scissor_b")
	if is_instance_valid(sc_b):
		sc_b.rotation.x = ang_rad

func _set_beat(idx: int, label: String, sfx_key: String = "") -> void:
	current_beat_label = label
	if idx != _beat_index:
		_beat_index = idx
		if not sfx_key.is_empty():
			_play_sfx(sfx_key)


func _update_runway_choreography(prog: float, pxf: Transform3D, delta: float) -> void:
	var local_cam := Vector3(5.8, 2.0, -7.0)
	var local_look := Vector3(0.0, 0.0, 0.0)
	cam_fov = 44.0
	if _weld_light:
		_weld_light.light_energy = 0.0
	var lift: Node3D = _prop_parts.loader_lift
	var loader: Node3D = _prop_parts.loader_root
	var store: Node3D = _prop_parts.store
	var torch: Node3D = _prop_parts.torch
	var lift_top := 0.65 if plane_type in [1, 2] else 0.70
	var rise := smoothstep(0.02, 0.24, prog)
	var withdrawal := smoothstep(0.35, 0.59, prog)
	var lock := smoothstep(0.30, 0.333, prog)
	var lower := smoothstep(0.334, 0.369, prog)
	lift.position.y = lerpf(0.38, lift_top, rise)
	if lock >= 1.0 and store.get_parent() == lift:
		store.reparent(_props_root)
	lift.position.y = lerpf(lift.position.y, 0.38, lower)
	for i in range(2):
		_prop_parts.lock_jaws[i].position.x = (-1.0 if i == 0 else 1.0) * lerpf(0.24, 0.095 if plane_type not in [1, 2] else 0.148, lock)
	_update_loader_hydraulics(lift.position.y)
	loader.position = Vector3(_prop_parts.loader_park) + Vector3(-4.0, 0.0, 0.35) * withdrawal
	torch.visible = prog >= 0.387 and prog < 0.555
	var load_from := Vector3(-4.65, -0.36, -1.36)
	var load_to := Vector3(-4.45, -0.38, -0.99)
	var load_look := Vector3(Vector3(_prop_parts.loader_park).x, -0.62, 0.25)
	if plane_type == 1:
		load_from = Vector3(-4.6, 0.40, -3.4)
		load_to = Vector3(-3.4, 0.20, -1.6)
		load_look = Vector3(-1.55, -0.52, 0.25)
	elif plane_type == 2:
		load_from = Vector3(-4.2, 0.20, -3.6)
		load_to = Vector3(-3.0, 0.05, -2.0)
		load_look = Vector3(0.0, -0.58, 0.15)

	if prog < 0.30:
		# BEAT 1: MJ-1 Jammer hydraulic lift smoothly raises aircraft-specific ordnance onto hardpoint!
		var u: float = prog / 0.30

		var b_lbl := "HOISTING HYDRA 70 PODS" if plane_type == 1 else ("LOADING GBU-31 JDAM" if plane_type == 2 else ("HOISTING MACH-3 R-40 MISSILE" if plane_type == 4 else "HOISTING WING ORDNANCE"))
		_set_beat(0, b_lbl, "clunk")

		local_cam = load_from.lerp(load_to, smoothstep(0.0, 1.0, u))
		local_look = load_look
		cam_fov = 38.0

	elif prog < 0.56:
		# BEAT 2: Ordnance locked onto pylon + welding arc repair sparks along fuselage!
		var u := clampf((prog - 0.377) / 0.183, 0.0, 1.0)
		var b_lbl := "HYDRA 70 PODS LOCKED · HULL REPAIR" if plane_type == 1 else ("WEAPONS BAY LOCKED · HULL REPAIR" if plane_type == 2 else "ORDNANCE LOCKED · HULL REPAIR")
		_set_beat(1, "LOCKING ORDNANCE" if lock < 1.0 else b_lbl, "lock")
		if u >= 0.27 and u - delta / (duration * 0.183) < 0.27:
			_play_sfx("spark")
		var panel: Vector3 = _prop_parts.weld_panel
		var progress := smoothstep(0.27, 0.70, u)
		var seam := panel + Vector3(0.0, 0.034, lerpf(-0.26, 0.26, progress))
		var touch := smoothstep(0.11, 0.26, u) * (1.0 - smoothstep(0.71, 0.90, u))
		torch.position = seam + torch.basis.y * lerpf(0.58, 0.09, touch)
		_prop_parts.weld_arc.visible = touch >= 0.999
		_weld_light.position = seam + Vector3(-0.15, 0.26, 0.0)

		_weld_light.light_energy = touch * (1.5 + 0.42 * sin(elapsed * TAU * 21.0))
		for bead: MeshInstance3D in _prop_parts.weld_beads:
			if bead.position.z <= seam.z and u >= 0.27:
				bead.material_override = _prop_parts.weld_finished
				bead.rotation.y = 0.0
		for pulse: float in [0.27, 0.33, 0.39, 0.45, 0.51, 0.57, 0.63, 0.69]:
			if u >= pulse and u - delta / (duration * 0.183) < pulse:
				_spawn_welding_sparks(seam, 7)
		# Keep the just-locked store in frame as the camera rises over the same wing.
		var bridge := smoothstep(0.370, 0.423, prog)
		local_cam = load_to.lerp(panel + Vector3(-1.75, 1.48, -0.90).lerp(Vector3(-1.55, 1.58, -0.54), u), bridge)
		local_look = load_look.lerp(panel + Vector3(-0.13, 0.12, 0.0), bridge)
		cam_fov = lerpf(38.0, 36.0, bridge)

	elif prog < 0.78:
		# BEAT 3: Starboard Fuel Bowser Truck pumping fuel through ONE continuous hose with live pressure pulses, spinning pump wheel, beacon strobe & vapor vents!
		var u: float = (prog - 0.56) / 0.22
		_set_beat(2, "PRESSURIZED FUEL TRANSFER · %d%%" % int(roundf(lerpf(25.0, 100.0, u))), "fuel")
		var pump_wheel = _prop_parts.get("fuel_pump_wheel")
		if is_instance_valid(pump_wheel):
			pump_wheel.rotation.x = u * TAU * 4.5
		var beacon = _prop_parts.get("fuel_beacon")
		if is_instance_valid(beacon):
			var strobe: float = 0.85 + 0.35 * absf(sin(u * PI * 6.0))
			beacon.scale = Vector3(strobe, strobe, strobe)
		var pulses: Array = _prop_parts.get("fuel_pulses", [])
		var cpts: PackedVector3Array = _prop_parts.get("fuel_curve_pts", PackedVector3Array())
		if cpts.size() >= 2:
			for pi in range(pulses.size()):
				var pnode: Node3D = pulses[pi]
				if not is_instance_valid(pnode):
					continue
				var t_flow: float = fposmod(u * 2.4 + float(pi) / float(pulses.size()), 1.0)
				var fidx: float = t_flow * float(cpts.size() - 1)
				var i0: int = clampi(int(floor(fidx)), 0, cpts.size() - 2)
				var frac: float = fidx - float(i0)
				var pos_p: Vector3 = cpts[i0].lerp(cpts[i0 + 1], frac)
				var tang_p: Vector3 = (cpts[i0 + 1] - cpts[i0]).normalized()
				pnode.visible = true
				pnode.position = pos_p
				var ref_v := Vector3.UP if absf(tang_p.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
				var x_ax: Vector3 = ref_v.cross(tang_p).normalized()
				var z_ax: Vector3 = x_ax.cross(tang_p).normalized()
				pnode.basis = Basis(x_ax, tang_p, z_ax)
		local_cam = Vector3(2.75, 0.95, -4.2).lerp(Vector3(2.8, 0.62, -3.7), u)
		local_look = Vector3(2.15, -0.42, -0.10)
		cam_fov = 43.0

	else:
		# BEAT 4: Dramatic floodlit hero pull-back & "ARMED & READY!" reveal
		var u: float = (prog - 0.78) / 0.22
		_set_beat(3, "ARMED & READY FOR TAKEOFF", "")
		for pnode in _prop_parts.get("fuel_pulses", []):
			if is_instance_valid(pnode):
				pnode.visible = false
		_prop_parts.fuel_truck.position = Vector3(_prop_parts.truck_park) + Vector3(0.8, 0.0, 5.4) * smoothstep(0.30, 0.77, u)
		var hose: Node3D = _prop_parts.fuel_hose
		var reel := smoothstep(0.0, 0.29, u)
		if reel < 0.98:
			var h_start: Vector3 = _prop_parts.fuel_truck.transform * Vector3(_prop_parts.hose_anchor_local)
			var h_end: Vector3 = _prop_parts.hose_end
			var retract_end := h_end.lerp(h_start, reel)
			# Slight natural droop as the coupling detaches from the ventral receptacle and reels onto the truck
			retract_end.y -= sin(reel * PI) * 0.22
			ServiceAssets.update_curved_hose(hose, h_start, retract_end, 0.52 * (1.0 - reel), 12, 10)
			hose.visible = true
		else:
			hose.visible = false
		var spool := smoothstep(0.43, 0.75, u)
		for plume: Node3D in _plumes:
			if is_instance_valid(plume):
				plume.visible = spool > 0.01
				plume.scale = Vector3(0.73, 0.73, lerpf(0.05, 0.83, spool))
		# Reveal the powered jet and the clear runway ahead, not the departing truck.
		var pullback := smoothstep(0.05, 1.0, u)
		local_cam = Vector3(-3.15, 0.52, 6.9).lerp(Vector3(-3.6, 1.85, 10.0), pullback)
		local_look = Vector3(0.0, 0.12, -0.7).lerp(Vector3(0.0, 0.25, -2.65), pullback)
		cam_fov = 46.0

	cam_world_pos = pxf * local_cam
	cam_world_pos.y = maxf(cam_world_pos.y, (pxf * Vector3(0.0, _ground_y_local + 0.45, 0.0)).y)
	cam_look_pos = pxf * local_look

func _update_air_refuel_choreography(prog: float, pxf: Transform3D, _delta: float) -> void:
	var probe: Node3D = _prop_parts.air_probe
	if is_instance_valid(_drogue_visual):
		var recoil := smoothstep(UNLATCH_START, 0.771, prog) * (1.0 - smoothstep(0.775, 0.854, prog))
		var displacement := Vector3(-0.10, 0.25, -0.48) * recoil
		_drogue_visual.position = displacement
		if is_instance_valid(_tanker_hose):
			if recoil > 0.0001:
				var dyn_sag := _hose_rest_sag * (1.0 + 0.35 * recoil)
				ServiceAssets.update_curved_hose(_tanker_hose, _hose_anchor, _hose_end_rest + displacement, dyn_sag, 16, 10)
				_hose_recoil_dirty = true
			elif _hose_recoil_dirty:
				ServiceAssets.update_curved_hose(_tanker_hose, _hose_anchor, _hose_end_rest, _hose_rest_sag, 24, 12)
				_hose_recoil_dirty = false
	var basket := Vector3(0.42, 0.35, -3.0)
	if is_instance_valid(_tanker_drogue):
		var coupling := _drogue_visual if is_instance_valid(_drogue_visual) else _tanker_drogue
		basket = pxf.affine_inverse() * coupling.to_global(Vector3(0.0, 0.0, 0.16))
	# The existing formation lerp trails a moving tanker; compensate only in the shot.
	var seated := (basket - probe.position - PROBE_TIP).limit_length(12.0)
	var approach := smoothstep(0.30, 0.46, prog)
	var unlatch := smoothstep(UNLATCH_START, 0.80, prog)
	var retract := smoothstep(0.813, 0.867, prog)
	var release := smoothstep(0.905, 0.995, prog)
	var can_seat := is_instance_valid(_tanker_drogue) and (probe.position + PROBE_TIP + seated).distance_to(basket) < 0.04
	var docked := can_seat and approach >= 1.0 and unlatch == 0.0
	var roll := Basis(Vector3.FORWARD, 0.52 * release)
	var offset := seated * approach + Vector3(0.0, 0.0, 0.72) * (1.0 - approach) + Vector3(0.0, 0.0, 1.65) * unlatch + Vector3(5.4, -1.1, 4.6) * release
	_props_root.transform = Transform3D(roll, offset)
	if is_instance_valid(_receiver_model):
		_receiver_model.transform = _props_root.transform * _receiver_rest
	for plume: Node3D in _plumes:
		if is_instance_valid(plume):
			plume.position = _props_root.transform * Vector3(_plumes[plume][0])
			plume.rotation = roll.get_euler()
	probe.scale.z = lerpf(0.065, 1.0, smoothstep(0.06, 0.26, prog)) * lerpf(1.0, 0.065, retract)
	_prop_parts.probe_hatch.rotation.x = 1.62 * smoothstep(0.015, 0.06, prog) * (1.0 - smoothstep(0.868, 0.889, prog))
	var flowing := docked and prog < TRANSFER_STOP
	for i in _prop_parts.flow_bands.size():
		var band: Node3D = _prop_parts.flow_bands[i]
		band.visible = flowing
		var phase := fposmod(float(i) / 3.0 + elapsed * 1.45, 1.0)
		band.position = Vector3(0.0, lerpf(0.078, 0.028, phase), lerpf(-0.91, -0.18, phase))
	var shut := smoothstep(TRANSFER_STOP, 0.702, prog) if can_seat else 0.0
	var sleeve: Node3D = _prop_parts.shutoff_sleeve
	sleeve.visible = prog >= 0.26 and prog < 0.88
	sleeve.position = Vector3(0.0, lerpf(0.077, 0.055, shut), lerpf(-0.96, -0.65, shut))
	_prop_parts.completion_ring.visible = shut >= 1.0
	_prop_parts.air_contact.light_energy = 1.4 if flowing else 0.0
	var full := can_seat and prog >= TRANSFER_STOP
	var fill_bar: MeshInstance3D = _prop_parts.fill_bar
	var fill_amount := lerpf(0.04, 1.0, clampf(inverse_lerp(0.46, TRANSFER_STOP, prog), 0.0, 1.0)) if can_seat else 0.04
	fill_bar.scale.z = fill_amount
	fill_bar.position.z = 0.292 - 0.24 * fill_amount
	fill_bar.material_override = _prop_parts.fill_green if full else _prop_parts.fill_amber
	_prop_parts.full_lamp.visible = full
	var local_cam: Vector3
	var local_look: Vector3
	var tip := probe.position + offset + PROBE_TIP
	var gap := (basket - tip).limit_length(10.0)
	var dock_view := tip + gap * 0.5
	var dock_cam := dock_view + Vector3(4.7 + 0.86 * gap.length(), 0.85, 1.8)
	# Hold the basket collar and fixed probe housing together through cap closure.
	var disconnect_view := (offset + probe.position).lerp(basket + Vector3(0.0, 0.0, 0.56), 0.5)
	var disconnect_cam := disconnect_view + Vector3(4.9, 0.80, 0.65)

	if prog < 0.30:
		_set_beat(0, "EXTENDING REFUELING PROBE", "lock")
		local_cam = offset + Vector3(4.0, 0.55, -1.3)
		local_look = offset + Vector3(0.52, 0.04, -2.35)
		cam_fov = 36.0
	elif prog < TOP_OFF_BEAT:
		_set_beat(1, "PROBE DOCKED · TRANSFERRING FUEL" if docked else "APPROACHING BASKET", "lock")
		if docked and prog - _delta / duration < 0.46:
			_play_sfx("fuel")
		local_look = dock_view
		local_cam = dock_cam
		cam_fov = 39.0
	elif prog < 0.81:
		_set_beat(2, ("TANKER FORMATION · TOP-OFF COMPLETE" if prog >= TRANSFER_STOP else "FINISHING FUEL TRANSFER") if can_seat else "TANKER FORMATION")
		if can_seat and prog >= TRANSFER_STOP and prog - _delta / duration < TRANSFER_STOP:
			_play_sfx("clunk")
		# Stay on the sleeve through cutoff, then ease to the disconnect two-shot.
		var disconnect := smoothstep(0.725, 0.765, prog)
		var insert := smoothstep(TOP_OFF_BEAT, 0.664, prog)
		var contact_view := probe.position + offset + Vector3(0.0, 0.08, -0.53)
		local_look = dock_view.lerp(contact_view, insert).lerp(disconnect_view, disconnect)
		local_cam = dock_cam.lerp(contact_view + Vector3(4.25, 0.74, 0.88), insert).lerp(disconnect_cam, disconnect)
		cam_fov = lerpf(39.0, 33.0, insert)
	else:
		_set_beat(3, "REFUELED & READY · BREAKING AWAY", "")
		var widen := smoothstep(0.899, 0.984, prog)
		local_cam = disconnect_cam.lerp(seated + Vector3(25.0, 5.5, 14.5), widen)
		local_look = disconnect_view.lerp(seated + Vector3(1.7, 0.05, -12.2), widen)
		cam_fov = lerpf(33.0, 52.0, widen)

	cam_world_pos = pxf * local_cam
	cam_look_pos = pxf * local_look
