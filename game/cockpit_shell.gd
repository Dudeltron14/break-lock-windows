extends Node3D
## Original, game-scale interior geometry. +Y up; pilot at (0, 1.5, 0).
## x = half-width, y = upper edge, z = longitudinal station.
const PROFILES := [
	# F-16: uninterrupted bubble, low charcoal coaming, warm gray painted tub.
	{"name":"Viper", "body":"424951", "top":"24282d", "edge":"596169", "w":0.94, "sill":1.02, "arch":[], "panel":[Vector3(0,1.175,-1.15), Vector3(.43,1.16,-1.12), Vector3(.76,1.075,-1.08), Vector3(.94,1.06,-1.02)]},
	# Hornet: wide, squared avionics deck, heavier sill and a windscreen bow.
	{"name":"Hornet", "body":"43474b", "top":"22272c", "edge":"575d60", "w":1.01, "sill":1.04, "arch":[1.06,1.06,1.99,-1.82,.047], "panel":[Vector3(0,1.20,-1.35),Vector3(.37,1.20,-1.33), Vector3(.71,1.12,-1.25),Vector3(1.01,1.10,-1.10)]},
	# Gripen: compact, folded composite dash and a slim, forward windscreen bow.
	{"name":"Gripen", "body":"343940", "top":"20242b", "edge":"52616b", "w":0.91, "sill":1.015, "arch":[.93,1.03,1.99,-1.98,.026], "panel":[Vector3(0,1.17,-1.37), Vector3(.31,1.17,-1.35),Vector3(.64,1.14,-1.31),Vector3(.91,1.065,-1.13)]},
	# Su-35: broad scalloped eyebrows surrounding a recessed center stack.
	{"name":"Flanker", "body":"414b52", "top":"292f36", "edge":"66747a", "w":1.00, "sill":1.03, "arch":[1.03,1.06,2.11,-1.92,.028], "panel":[Vector3(0,1.17,-1.39),Vector3(.30,1.18,-1.37),Vector3(.53,1.25,-1.35),Vector3(.77,1.20,-1.29),Vector3(1.0,1.09,-1.12)]},
	# Foxbat: narrow glazed aperture, raised analog instrument cowl.
	{"name":"Foxbat", "body":"386361", "top":"28383a", "edge":"5c827c", "w":0.90, "sill":1.09, "arch":[.89,1.105,1.94,-1.63,.055], "panel":[Vector3(0,1.235,-1.39),Vector3(.31,1.235,-1.33),Vector3(.61,1.20,-1.26),Vector3(.90,1.12,-1.12)]},
	# Dragon: raised center avionics spine, stepped side cheeks, slate-gray tub.
	{"name":"Dragon", "body":"3b4b55", "top":"242d37", "edge":"576b79", "w":0.96, "sill":1.035, "arch":[.99,1.05,2.10,-2.01,.032], "panel":[Vector3(0,1.21,-1.44),Vector3(.295,1.21,-1.42),Vector3(.39,1.127,-1.34),Vector3(.74,1.123,-1.26),Vector3(.96,1.07,-1.12)]},
]
const ARCH_CURVES := [0.92, 0.58, 0.90, 0.78, 1.38, 0.52]

static func build_canopy_glass_mesh(kind: int) -> ArrayMesh:
	var k := clampi(kind, 0, PROFILES.size() - 1)
	var p: Dictionary = PROFILES[k]
	var arch: Array = p.arch
	var curve: float = ARCH_CURVES[k]
	var w: float = float(p.w)
	var sill: float = float(p.sill)
	var has_arch := not arch.is_empty()
	var arch_rx: float = float(arch[0]) if has_arch else (w + 0.03)
	var arch_y0: float = float(arch[1]) if has_arch else (sill + 0.015)
	var arch_y1: float = float(arch[2]) if has_arch else 2.12
	var arch_z: float = float(arch[3]) if has_arch else -1.55
	var arch_sweep: float = 0.19 if has_arch else 0.14
	var nose_z: float = arch_z - (0.52 if has_arch else 0.80)
	var aft_z: float = 0.78
	var aft_rx: float = w + 0.085
	var aft_y0: float = sill - 0.012
	var aft_y1: float = maxf(arch_y1 + 0.04, 2.14)
	var cols := 25
	var rows := 15
	# Align a mesh ring directly on the windscreen bow plane (exact f = 1.0) for a 5 mm gasket seal.
	var arch_row := 4 if has_arch else 5
	var v_arch := float(arch_row) / float(rows - 1)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows:
		var v := float(j) / float(rows - 1)
		for i in cols:
			var u := float(i) / float(cols - 1)
			var a := u * PI
			var ca := cos(a)
			var sa := maxf(0.0, sin(a))
			var pos: Vector3
			if v <= v_arch:
				var f := v / v_arch # 0 at nose coaming -> 1 at exact windscreen bow
				var taper := sqrt(clampf(0.10 + 0.90 * f, 0.0, 1.0))
				var rx := arch_rx * taper
				var y_base := lerpf(arch_y0 - 0.06, arch_y0, f)
				var y_top := lerpf(arch_y0 + (arch_y1 - arch_y0) * 0.22, arch_y1, taper)
				var z_here := lerpf(nose_z, arch_z + arch_sweep * absf(ca), f)
				var y_here := lerpf(y_base, y_top, pow(sa, curve))
				pos = Vector3(-rx * ca, y_here, z_here)
			else:
				var f := (v - v_arch) / (1.0 - v_arch) # 0 at windscreen bow -> 1 at aft canopy hoop
				var rx := lerpf(arch_rx, aft_rx, f)
				var y_base := lerpf(arch_y0, aft_y0, f)
				var y_top := lerpf(arch_y1, aft_y1, f)
				var c_here := lerpf(curve, 0.82, f * 0.55)
				var z_bow := arch_z + arch_sweep * absf(ca)
				var z_here := lerpf(z_bow, aft_z, f)
				var y_here := lerpf(y_base, y_top, pow(sa, c_here))
				pos = Vector3(-rx * ca, y_here, z_here)
			# Tiny 5 mm outward bias seats glass flush on the outside of the bow gasket with zero interior poke-through.
			var out_dir := Vector3(-ca, sa, 0.0).normalized()
			pos += out_dir * 0.005
			surface.set_uv(Vector2(u, v))
			surface.add_vertex(pos)
			if j > 0 and i > 0:
				var n := j * cols + i
				for idx: int in [n - cols - 1, n - cols, n, n - cols - 1, n, n - 1]:
					surface.add_index(idx)
	surface.generate_normals()
	return surface.commit()

var _batches: Dictionary = {}

static func material(color: Color, roughness := 0.76, metal := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.29)
	mat.roughness = roughness
	mat.metallic = metal
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.075
	mat.metallic_specular = 0.27
	return mat

func _init(kind: int) -> void:
	var p: Dictionary = PROFILES[kind]
	name = "%sInterior" % p.name
	var body := material(Color(p.body))
	var top := material(Color(p.top), 0.88)
	var edge := material(Color(p.edge), 0.57, 0.14)
	var rubber := material(Color("191e24"), 0.94)
	var hardware := material(Color("6d7576"), 0.45, 0.32)
	var lever := material(Color("9e6453"), 0.66)
	var w: float = p.w
	var sill: float = p.sill

	# Molded anti-glare cap: raised lip, underside seam, and a sloped top surface.
	var rim: Array[Vector3] = []
	for i in range(p.panel.size() - 1, 0, -1):
		var q: Vector3 = p.panel[i]
		rim.append(Vector3(-q.x, q.y, q.z))
	for q in p.panel:
		rim.append(q)
	for i in range(rim.size() - 1):
		var a := rim[i]
		var b := rim[i + 1]
		var aft := Vector3(0, -.031, .038)
		var fore := Vector3(0, -.071, -.31)
		_quad(top, b, a, a + fore, b + fore)
		_quad(edge, a, b, b + aft, a + aft)
		_quad(rubber, a + aft, b + aft, b + Vector3(0,-.070,.013), a + Vector3(0,-.070,.013))
		var base_a := Vector3(a.x,.38,a.z+.03)
		var base_b := Vector3(b.x,.38,b.z+.03)
		_quad(body, a + Vector3(0,-.070,.013), b + Vector3(0,-.070,.013),base_b,base_a)
	# Lower footwell, kick plates and pedal pads. No collision or input.
	_chamfer_box(Vector3(0,.47,-1.05), Vector3(w*1.85,.43,.32), .055, body)
	_chamfer_box(Vector3(0,.37,-.27), Vector3(w*2.02,.09,2.38), .035, rubber)
	for s: float in [-1.0, 1.0]:
		_chamfer_box(Vector3(s*.21,.52,-.80), Vector3(.20,.15,.095), .023, hardware, Basis(Vector3.RIGHT, -.34))
		for i in 4:
			_chamfer_box(Vector3(s*.21,.49+i*.024,-.744), Vector3(.15,.009,.014), .003, rubber)

	# Canopy gasket, angled wall liners and removable avionics trays.
	for s: float in [-1.0, 1.0]:
		_rail(Vector3(s*w,sill-.014,-1.17), Vector3(s*(w+.07),sill-.044,.86), .073,.045,edge)
		_rail(Vector3(s*(w+.03),sill+.015,-1.18), Vector3(s*(w+.10),sill-.013,.86), .032,.016,rubber)
		_chamfer_box(Vector3(s*(w+.024),.69,-.13),Vector3(.158,.65,1.98),.046,body,Basis(Vector3.BACK,-s*.06))
		_chamfer_box(Vector3(s*(w-.12),.92,-.08),Vector3(.24,.105,1.69),.029,top)
		for i in 3:
			var z := -.62 + i*.39
			var x := s*(w-.135)
			_chamfer_box(Vector3(x,.978,z),Vector3(.207,.018,.32),.008,body)
			for dx: float in [-.082,.082]:
				for dz: float in [-.129,.129]:
					_chamfer_box(Vector3(x+dx,.990,z+dz),Vector3(.015,.011,.015),.003,hardware)
			for j in (4 if kind == 2 or kind == 5 else 5):
				var key := Vector3(x+s*(-.045+.031*(j%2)),.993,z-.09+.041*j)
				_chamfer_box(key,Vector3(.027,.012,.024),.004,rubber)
				_chamfer_box(key+Vector3(0,.009,0),Vector3(.013,.009,.016),.003,edge)
			var knob := Vector3(x+s*.047,1.006,z+.062)
			_chamfer_box(knob,Vector3(.043,.04,.042),.009,hardware,Basis(Vector3.UP,.24*i))
			_chamfer_box(knob+Vector3(0,.022,0),Vector3(.013,.005,.024),.002,top)
		_chamfer_box(Vector3(s*(w-.115),.996,.66),Vector3(.145,.035,.125),.018,lever)
		var placard := Label3D.new()
		placard.text = "AUXILIARY" if s < 0.0 else "CONSOLE"
		placard.pixel_size = .00055
		placard.font_size = 14
		placard.outline_size = 0
		placard.modulate = Color("bdc3c1")
		placard.position = Vector3(s*(w-.123),.992,-.52)
		placard.rotation.x = -PI*.5
		add_child(placard)

	if not p.arch.is_empty():
		var arch: Array = p.arch
		var curve: float = ARCH_CURVES[kind]
		var prev := Vector3(-arch[0],arch[1],arch[3]+.19)
		_rail(Vector3(-w,sill,-1.16),prev,arch[4],.052,top)
		for i in range(1, 25):
			var t := PI*float(i)/24.0
			var point := Vector3(-arch[0]*cos(t),lerpf(arch[1],arch[2],pow(maxf(0.0,sin(t)),curve)),arch[3]+.19*absf(cos(t)))
			_rail(prev,point,arch[4],.042,top)
			_rail(prev+Vector3(0,-.018,.027),point+Vector3(0,-.018,.027),arch[4]*.27,.012,edge)
			prev = point
		_rail(prev,Vector3(w,sill,-1.16),arch[4],.052,top)
	# The large rails terminate behind the pilot, outside the forward sight line.
	for s: float in [-1.0,1.0]:
		_rail(Vector3(s*(w+.03),sill-.055,.83),Vector3(s*.66,2.16,.64),.076,.069,top)
		_chamfer_box(Vector3(s*.365,1.06,.57),Vector3(.102,.53,.15),.037,body)
	_chamfer_box(Vector3(0,1.20,.61),Vector3(.60,.59,.153),.074,rubber)
	_chamfer_box(Vector3(0,.85,.62),Vector3(.70,.52,.15),.068,body)
	_chamfer_box(Vector3(0,.72,.20),Vector3(.66,.136,.77),.046,rubber)
	# Sculpted ergonomic HOTAS control stick with dust boot, palm shelf, hat switches & trigger
	var grip := Vector3(w-.18,1.055,-.30) if kind == 0 else Vector3(0,.83,-.57)
	var shaft := grip - Vector3(0,.14 if kind == 0 else .37,.05)
	var boot_pos := shaft + Vector3(0,.035,0)
	_chamfer_box(boot_pos, Vector3(.105,.065,.105), .028, rubber) # gimbal dust boot
	_rail(shaft, grip - Vector3(0,.035,0), .038, .042, hardware)
	# Contoured ergonomic palm shelf & lower grip body
	_chamfer_box(grip + Vector3(.010,-.055,.012), Vector3(.084,.020,.082), .008, rubber, Basis(Vector3.RIGHT,-.18))
	_chamfer_box(grip + Vector3(0,-.008,.004), Vector3(.056,.118,.062), .018, rubber, Basis(Vector3.RIGHT,-.20))
	# Sculpted angled upper HOTAS head with weapon-release pickle, 4-way castle trim hat & TMS switch
	_chamfer_box(grip + Vector3(.012,.064,-.014), Vector3(.068,.048,.072), .016, rubber, Basis(Vector3.RIGHT,-.12))
	# Red weapon-release (pickle) button on top-right
	_chamfer_box(grip + Vector3(.028,.092,-.008), Vector3(.018,.014,.018), .005, lever)
	# 4-way castle trim hat switch on top-left
	_chamfer_box(grip + Vector3(-.006,.092,-.018), Vector3(.010,.014,.010), .003, hardware)
	_chamfer_box(grip + Vector3(-.006,.102,-.018), Vector3(.024,.009,.024), .004, edge)
	# Thumb TMS/DMS hat switch on inner flank
	_chamfer_box(grip + Vector3(-.026,.056,.004), Vector3(.014,.018,.018), .005, hardware)
	# Dual-stage metal trigger & guard on forward (-Z) face
	_chamfer_box(grip + Vector3(0,.036,-.042), Vector3(.014,.034,.020), .004, hardware, Basis(Vector3.RIGHT,.28))
	# Subtle center console seam strips
	for strip: float in [-.021,.021]:
		_rail(Vector3(strip,.397,-1.14), Vector3(strip,.397,-.68), .012,.010,edge)
	if kind == 1 or kind == 3:
		# Inset fast-release handles on the heavier console assemblies.
		for s: float in [-1.0,1.0]:
			var x := s*(w-.14)
			_rail(Vector3(x,1.01,.10),Vector3(x,1.073,.10),.029,.024,hardware)
			_rail(Vector3(x,1.01,.25),Vector3(x,1.073,.25),.029,.024,hardware)
			_rail(Vector3(x,1.073,.10),Vector3(x,1.073,.25),.027,.031,rubber)
	if kind == 4:
		var bay := Vector3(-w+.14,1.035,-.32)
		_chamfer_box(bay,Vector3(.175,.029,.22),.014,top)
		for s: float in [-1.0,1.0]:
			_chamfer_box(bay+Vector3(s*.049,.026,0),Vector3(.049,.035,.166),.013,lever)

	# Flat faces are grouped by material, not emitted as individual draw calls.
	for mat in _batches:
		var st: SurfaceTool = _batches[mat]
		st.set_material(mat)
		st.generate_normals()
		var part := MeshInstance3D.new()
		part.mesh = st.commit()
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	_batches.clear()

func _quad(mat: Material, a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	if not _batches.has(mat):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)
		_batches[mat] = surface
	var st: SurfaceTool = _batches[mat]
	for v in [a,b,c,a,c,d]:
		st.add_vertex(v)

func _rail(a: Vector3,b: Vector3,width: float,depth: float,mat: Material) -> void:
	var basis := Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	_chamfer_box((a+b)*.5,Vector3(width,a.distance_to(b)+.008,depth),minf(width,depth)*.22,mat,basis)

func _chamfer_box(center: Vector3,size: Vector3,bevel: float,mat: Material,basis := Basis.IDENTITY) -> void:
	var h := size*.5
	var rings: Array[PackedVector3Array] = []
	for z: float in [-h.z,-h.z+bevel,h.z-bevel,h.z]:
		var cap := is_equal_approx(absf(z),h.z)
		var x := h.x - (bevel*.55 if cap else 0.0)
		var y := h.y - (bevel*.55 if cap else 0.0)
		var t := bevel*(.53 if cap else 1.0)
		var ring := PackedVector3Array()
		for v: Vector2 in [Vector2(-x+t,-y),Vector2(x-t,-y),Vector2(x,-y+t),Vector2(x,y-t),Vector2(x-t,y),Vector2(-x+t,y),Vector2(-x,y-t),Vector2(-x,-y+t)]:
			ring.append(center+basis*Vector3(v.x,v.y,z))
		rings.append(ring)
	for row in 3:
		for i in 8:
			var j := (i+1)%8
			_quad(mat,rings[row][j],rings[row][i],rings[row+1][i],rings[row+1][j])
	for i in range(1,7):
		var st: SurfaceTool = _batches[mat]
		for v in [rings[0][0],rings[0][i],rings[0][i+1],rings[3][0],rings[3][i+1],rings[3][i]]:
			st.add_vertex(v)
