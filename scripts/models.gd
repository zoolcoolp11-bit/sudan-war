extends RefCounted
# Loads free CC0 GLB models fetched at build time when present,
# and builds polished procedural low-poly versions as a guaranteed fallback.

var _scenes := {}
var _materials := {}

const C_PLAYER := Color(0.16, 0.42, 0.36)
const C_ENEMY := Color(0.56, 0.12, 0.11)
const C_SKIN := Color(0.56, 0.38, 0.25)
const C_DARK := Color(0.10, 0.09, 0.08)
const C_METAL := Color(0.16, 0.16, 0.17)
const C_SAND := Color(0.76, 0.62, 0.42)
const C_WOOD := Color(0.36, 0.24, 0.14)

func mat(color: Color, rough := 0.85, metal := 0.0, emis := Color(0, 0, 0), emis_energy := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s|%.1f" % [color.to_html(), rough, metal, emis.to_html(), emis_energy]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if emis_energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = emis_energy
	_materials[key] = m
	return m

func tex_mat(tex_name: String, fallback: Color, rough := 0.92, uv_scale := 0.16) -> StandardMaterial3D:
	var key := "tex|%s|%s|%.2f|%.2f" % [tex_name, fallback.to_html(), rough, uv_scale]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = fallback
	m.roughness = rough
	for ext in ["jpg", "png", "webp"]:
		var p := "res://textures/%s_color.%s" % [tex_name, ext]
		if ResourceLoader.exists(p):
			var t = load(p)
			if t != null:
				m.albedo_texture = t
				m.albedo_color = Color(1, 1, 1)
				m.uv1_triplanar = true
				m.uv1_triplanar_sharpness = 4.0
				m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
				break
	m.roughness = rough
	m.metallic = 0.0
	_materials[key] = m
	return m

func glow_mat(color: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "glow|%s|%.1f" % [color.to_html(), energy]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials[key] = m
	return m

func unshaded(color: Color) -> StandardMaterial3D:
	var key := "unshaded|" + color.to_html()
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_materials[key] = m
	return m

func has_model(model_name: String) -> bool:
	return ResourceLoader.exists("res://assets/models/%s.glb" % model_name)

func get_scene(model_name: String):
	if _scenes.has(model_name):
		return _scenes[model_name]
	var path := "res://assets/models/%s.glb" % model_name
	var scn = null
	if ResourceLoader.exists(path):
		scn = load(path)
	_scenes[model_name] = scn
	return scn

func _collect(node: Node, xf: Transform3D, out: Array) -> void:
	var cur := xf
	if node is Node3D:
		cur = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out.append(cur * mi.mesh.get_aabb())
	for c in node.get_children():
		_collect(c, cur, out)

func aabb_of(root: Node) -> AABB:
	var out: Array = []
	_collect(root, Transform3D.IDENTITY, out)
	if out.is_empty():
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))
	var r: AABB = out[0]
	for i in range(1, out.size()):
		r = r.merge(out[i])
	return r

func make_prop(model_name: String, height: float, rot_y := 0.0) -> Node3D:
	var scn = get_scene(model_name)
	if scn == null:
		return null
	var holder := Node3D.new()
	var inst: Node3D = scn.instantiate()
	holder.add_child(inst)
	var a := aabb_of(inst)
	var s := height / maxf(a.size.y, 0.001)
	inst.scale = Vector3.ONE * s
	inst.rotation.y = rot_y
	var a2 := aabb_of(inst)
	inst.position = Vector3(-a2.get_center().x, -a2.position.y, -a2.get_center().z)
	return holder

func make_vehicle_model(model_name: String, length: float) -> Node3D:
	var scn = get_scene(model_name)
	if scn == null:
		return null
	var holder := Node3D.new()
	var inst: Node3D = scn.instantiate()
	holder.add_child(inst)
	var a := aabb_of(inst)
	var s := length / maxf(maxf(a.size.x, a.size.z), 0.001)
	inst.scale = Vector3.ONE * s
	var r := PI
	if a.size.x > a.size.z:
		r += PI * 0.5
	inst.rotation.y = r
	var a2 := aabb_of(inst)
	inst.position = Vector3(-a2.get_center().x, -a2.position.y, -a2.get_center().z)
	return holder

func add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, m: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

func box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return add_mesh(parent, bm, pos, m, rot)

func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, m: Material, rot := Vector3.ZERO, top_r := -1.0, segs := 12) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius if top_r < 0.0 else top_r
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	return add_mesh(parent, cm, pos, m, rot)

func ball(parent: Node3D, radius: float, pos: Vector3, m: Material, scl := Vector3.ONE) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	return add_mesh(parent, sm, pos, m, Vector3.ZERO, scl)

func capsule(parent: Node3D, radius: float, height: float, pos: Vector3, m: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	cm.radial_segments = 12
	cm.rings = 4
	return add_mesh(parent, cm, pos, m, rot, scl)

func make_soldier(kind: String) -> Node3D:
	var model_name := "soldier"
	if kind == "enemy":
		if has_model("enemy"):
			model_name = "enemy"
		else:
			model_name = "soldier"
	if has_model(model_name):
		var p := make_prop(model_name, 1.82, PI)
		if p != null:
			return p
	return _procedural_soldier(kind)

func _procedural_soldier(kind: String) -> Node3D:
	var root := Node3D.new()
	var uniform: Color = C_PLAYER if kind == "player" else C_ENEMY
	var uniform_dark: Color = Color(0.10, 0.25, 0.21) if kind == "player" else Color(0.30, 0.07, 0.07)
	var pants := Color(0.24, 0.22, 0.16)
	var vest := Color(0.22, 0.20, 0.14)
	var m_uniform := mat(uniform, 0.9)
	var m_dark := mat(uniform_dark, 0.9)
	var m_pants := mat(pants, 0.95)
	var m_vest := mat(vest, 0.9)
	var m_skin := mat(C_SKIN, 0.8)
	var m_boot := mat(Color(0.09, 0.07, 0.05), 0.7)
	var m_scarf := mat(Color(0.85, 0.78, 0.62), 0.95)
	capsule(root, 0.115, 0.86, Vector3(-0.14, 0.45, 0), m_pants)
	capsule(root, 0.115, 0.86, Vector3(0.14, 0.45, 0), m_pants)
	box(root, Vector3(0.16, 0.12, 0.30), Vector3(-0.14, 0.07, -0.04), m_boot)
	box(root, Vector3(0.16, 0.12, 0.30), Vector3(0.14, 0.07, -0.04), m_boot)
	box(root, Vector3(0.42, 0.2, 0.28), Vector3(0, 0.9, 0), m_pants)
	box(root, Vector3(0.44, 0.07, 0.30), Vector3(0, 1.0, 0), mat(Color(0.08, 0.07, 0.05), 0.6))
	capsule(root, 0.25, 0.78, Vector3(0, 1.30, 0), m_uniform, Vector3.ZERO, Vector3(1.0, 1.0, 0.72))
	capsule(root, 0.255, 0.56, Vector3(0, 1.32, -0.01), m_vest, Vector3.ZERO, Vector3(1.02, 1.0, 0.80))
	box(root, Vector3(0.12, 0.16, 0.08), Vector3(-0.14, 1.22, -0.20), mat(Color(0.14, 0.13, 0.10), 0.85))
	box(root, Vector3(0.12, 0.16, 0.08), Vector3(0.14, 1.22, -0.20), mat(Color(0.14, 0.13, 0.10), 0.85))
	capsule(root, 0.095, 0.52, Vector3(-0.34, 1.30, -0.10), m_uniform, Vector3(-0.9, 0, 0.25))
	capsule(root, 0.095, 0.52, Vector3(0.32, 1.30, -0.18), m_uniform, Vector3(-1.15, 0, -0.35))
	ball(root, 0.08, Vector3(-0.26, 1.22, -0.38), m_skin)
	ball(root, 0.08, Vector3(0.22, 1.22, -0.48), m_skin)
	cyl(root, 0.11, 0.12, Vector3(0, 1.66, 0), m_skin)
	cyl(root, 0.16, 0.12, Vector3(0, 1.65, 0), m_scarf, Vector3.ZERO, 0.14, 14)
	ball(root, 0.145, Vector3(0, 1.79, -0.01), m_skin, Vector3(1.0, 1.08, 1.0))
	ball(root, 0.17, Vector3(0, 1.86, 0.0), m_dark, Vector3(1.0, 0.72, 1.05))
	cyl(root, 0.158, 0.05, Vector3(0, 1.80, 0), mat(uniform, 0.7), Vector3.ZERO, 0.155, 14)
	box(root, Vector3(0.32, 0.42, 0.16), Vector3(0, 1.34, 0.25), mat(Color(0.18, 0.17, 0.12), 0.9))
	return root

func make_rifle() -> Node3D:
	var scn = get_scene("rifle")
	if scn != null:
		var holder := Node3D.new()
		var inst: Node3D = scn.instantiate()
		holder.add_child(inst)
		var a := aabb_of(inst)
		var s := 0.92 / maxf(maxf(a.size.x, maxf(a.size.y, a.size.z)), 0.001)
		inst.scale = Vector3.ONE * s
		if a.size.y >= a.size.x and a.size.y >= a.size.z:
			inst.rotation.x = PI * 0.5
		elif a.size.x > a.size.z:
			inst.rotation.y = PI * 0.5
		var a2 := aabb_of(inst)
		inst.position = -a2.get_center()
		return holder
	return _procedural_rifle()

func _procedural_rifle() -> Node3D:
	var root := Node3D.new()
	var m_gun := mat(C_METAL, 0.35, 0.75)
	var m_wood := mat(Color(0.34, 0.21, 0.11), 0.75)
	var m_black := mat(Color(0.07, 0.07, 0.08), 0.5, 0.4)
	box(root, Vector3(0.06, 0.12, 0.44), Vector3(0, 0, 0.02), m_gun)
	box(root, Vector3(0.07, 0.10, 0.20), Vector3(0, 0, -0.30), m_wood)
	cyl(root, 0.018, 0.46, Vector3(0, 0.02, -0.60), m_gun, Vector3(PI * 0.5, 0, 0), -1.0, 10)
	cyl(root, 0.028, 0.09, Vector3(0, 0.02, -0.85), m_black, Vector3(PI * 0.5, 0, 0), -1.0, 10)
	box(root, Vector3(0.055, 0.15, 0.32), Vector3(0, -0.03, 0.38), m_wood)
	box(root, Vector3(0.05, 0.24, 0.10), Vector3(0, -0.17, -0.06), m_black, Vector3(0.22, 0, 0))
	box(root, Vector3(0.05, 0.16, 0.07), Vector3(0, -0.13, 0.14), m_black, Vector3(-0.25, 0, 0))
	box(root, Vector3(0.035, 0.06, 0.12), Vector3(0, 0.09, -0.05), m_black)
	return root

func make_technical(faction: Color) -> Node3D:
	var root := Node3D.new()
	var body_model: Node3D = null
	if has_model("pickup"):
		body_model = make_vehicle_model("pickup", 4.9)
		if body_model != null:
			root.add_child(body_model)
	if body_model == null:
		root.add_child(_procedural_pickup(faction))
	var turret := Node3D.new()
	turret.name = "Turret"
	turret.position = Vector3(0, 1.55, 0.95)
	root.add_child(turret)
	box(turret, Vector3(0.34, 0.16, 0.34), Vector3(0, -0.30, 0), mat(C_METAL, 0.4, 0.7))
	cyl(turret, 0.08, 0.38, Vector3(0, -0.10, 0), mat(C_METAL, 0.4, 0.7))
	box(turret, Vector3(0.9, 0.62, 0.05), Vector3(0, -0.02, -0.25), mat(faction.darkened(0.25), 0.55, 0.5))
	box(turret, Vector3(0.18, 0.18, 0.55), Vector3(0, 0.05, -0.18), mat(C_METAL, 0.35, 0.8))
	cyl(turret, 0.035, 1.15, Vector3(0, 0.07, -0.95), mat(Color(0.09, 0.09, 0.10), 0.35, 0.85), Vector3(PI * 0.5, 0, 0), 0.028, 10)
	cyl(turret, 0.055, 0.18, Vector3(0, 0.07, -1.5), mat(C_METAL, 0.35, 0.8), Vector3(PI * 0.5, 0, 0), -1.0, 10)
	box(turret, Vector3(0.24, 0.26, 0.32), Vector3(0.34, -0.02, -0.05), mat(Color(0.22, 0.26, 0.14), 0.7, 0.2))
	var mz := Marker3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, 0.07, -1.62)
	turret.add_child(mz)
	cyl(root, 0.025, 2.2, Vector3(-0.92, 2.5, 1.9), mat(C_METAL, 0.5, 0.6), Vector3.ZERO, -1.0, 8)
	box(root, Vector3(0.02, 0.5, 0.85), Vector3(-0.92, 3.25, 2.3), mat(faction, 0.9))
	box(root, Vector3(0.025, 0.16, 0.85), Vector3(-0.92, 3.16, 2.3), mat(Color(0.95, 0.92, 0.82), 0.9))
	return root

func _procedural_pickup(faction: Color) -> Node3D:
	var root := Node3D.new()
	var paint := mat(Color(0.72, 0.62, 0.44), 0.55, 0.25)
	var dark := mat(Color(0.12, 0.11, 0.10), 0.6, 0.3)
	var glass := mat(Color(0.10, 0.16, 0.18), 0.15, 0.1)
	var tire := mat(Color(0.06, 0.06, 0.06), 0.95)
	var rim := mat(Color(0.45, 0.42, 0.36), 0.5, 0.6)
	box(root, Vector3(1.86, 0.55, 4.75), Vector3(0, 0.86, 0), paint)
	box(root, Vector3(1.90, 0.16, 4.6), Vector3(0, 0.62, 0), dark)
	box(root, Vector3(1.78, 0.26, 1.25), Vector3(0, 1.22, -1.68), paint)
	box(root, Vector3(1.80, 0.10, 0.12), Vector3(0, 1.36, -2.28), dark)
	box(root, Vector3(1.74, 0.62, 1.78), Vector3(0, 1.58, -0.38), paint)
	box(root, Vector3(1.70, 0.46, 0.06), Vector3(0, 1.64, -1.26), glass, Vector3(-0.18, 0, 0))
	box(root, Vector3(1.76, 0.42, 1.15), Vector3(0, 1.66, -0.35), glass)
	box(root, Vector3(1.78, 0.52, 0.10), Vector3(0, 1.62, 0.48), paint)
	box(root, Vector3(1.72, 0.08, 1.72), Vector3(0, 1.93, -0.36), paint)
	box(root, Vector3(0.10, 0.52, 1.95), Vector3(-0.90, 1.38, 1.40), paint)
	box(root, Vector3(0.10, 0.52, 1.95), Vector3(0.90, 1.38, 1.40), paint)
	box(root, Vector3(1.86, 0.52, 0.10), Vector3(0, 1.38, 2.35), paint)
	box(root, Vector3(1.70, 0.06, 1.85), Vector3(0, 1.14, 1.38), dark)
	box(root, Vector3(1.96, 0.22, 0.20), Vector3(0, 0.70, -2.42), dark)
	box(root, Vector3(1.96, 0.20, 0.18), Vector3(0, 0.72, 2.42), dark)
	for sx in [-0.55, 0.55]:
		cyl(root, 0.035, 0.75, Vector3(sx, 1.05, -2.50), dark)
		box(root, Vector3(0.28, 0.16, 0.06), Vector3(sx, 1.10, -2.36), mat(Color(1.0, 0.9, 0.6), 0.2, 0.0, Color(1.0, 0.8, 0.4), 2.0))
	box(root, Vector3(1.0, 0.06, 0.06), Vector3(0, 1.40, -2.50), dark)
	box(root, Vector3(1.0, 0.06, 0.06), Vector3(0, 0.92, -2.50), dark)
	for wz in [-1.48, 1.42]:
		for wx in [-0.92, 0.92]:
			cyl(root, 0.44, 0.30, Vector3(wx, 0.44, wz), tire, Vector3(0, 0, PI * 0.5), -1.0, 16)
			cyl(root, 0.22, 0.32, Vector3(wx, 0.44, wz), rim, Vector3(0, 0, PI * 0.5), -1.0, 12)
	cyl(root, 0.035, 1.5, Vector3(-0.78, 1.95, 0.55), dark)
	cyl(root, 0.035, 1.5, Vector3(0.78, 1.95, 0.55), dark)
	cyl(root, 0.035, 1.6, Vector3(0, 2.68, 0.55), dark, Vector3(0, 0, PI * 0.5))
	box(root, Vector3(0.02, 0.14, 3.0), Vector3(-0.945, 1.05, 0.0), mat(faction, 0.9))
	box(root, Vector3(0.02, 0.14, 3.0), Vector3(0.945, 1.05, 0.0), mat(faction, 0.9))
	return root

func make_palm(height := 6.0) -> Node3D:
	var p := make_prop("palm", height, randf() * TAU)
	if p != null:
		return p
	var root := Node3D.new()
	var m_trunk := mat(Color(0.38, 0.27, 0.16), 0.95)
	var m_leaf := mat(Color(0.17, 0.32, 0.12), 0.85)
	var segs := 5
	var lean := Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35))
	var top := Vector3.ZERO
	for i in range(segs):
		var t := float(i) / float(segs)
		var r := lerpf(0.24, 0.14, t)
		var pos := Vector3(0, height / float(segs) * (t + 0.5), 0) + lean * t
		cyl(root, r, height / float(segs) + 0.12, pos, m_trunk, Vector3.ZERO, r * 0.9, 8)
		top = pos
	top.y += height / float(segs) * 0.45
	for i in range(9):
		var ang := TAU * float(i) / 9.0 + randf() * 0.2
		var dirv := Vector3(cos(ang), 0, sin(ang))
		var frond_pos := top + dirv * 1.15 + Vector3(0, -0.25, 0)
		var fr := capsule(root, 0.18, 2.6, frond_pos, m_leaf, Vector3(0, -ang, 0), Vector3(1.0, 1.0, 0.16))
		if fr != null:
			fr.rotation = Vector3(0, -ang, 0.38)
	for i in range(3):
		var a := TAU * float(i) / 3.0
		ball(root, 0.16, top + Vector3(cos(a) * 0.25, -0.15, sin(a) * 0.25), mat(Color(0.42, 0.30, 0.14), 0.9))
	return root

func make_bush() -> Node3D:
	var root := Node3D.new()
	var m := mat(Color(0.26, 0.30, 0.14), 0.95)
	ball(root, 0.55, Vector3(0, 0.35, 0), m, Vector3(1.1, 0.7, 1.0))
	ball(root, 0.40, Vector3(0.45, 0.28, 0.2), m, Vector3(1.0, 0.7, 1.0))
	ball(root, 0.36, Vector3(-0.4, 0.26, -0.15), m, Vector3(1.0, 0.7, 1.0))
	return root

func make_rock(scale_f := 1.0) -> Node3D:
	var root := Node3D.new()
	var m := mat(Color(0.40, 0.33, 0.26), 0.98)
	ball(root, 0.8 * scale_f, Vector3(0, 0.3 * scale_f, 0), m, Vector3(1.3, 0.75, 1.05))
	ball(root, 0.45 * scale_f, Vector3(0.75 * scale_f, 0.15 * scale_f, 0.3 * scale_f), m, Vector3(1.0, 0.7, 1.0))
	ball(root, 0.35 * scale_f, Vector3(-0.6 * scale_f, 0.12 * scale_f, 0.35 * scale_f), m)
	return root

func make_sandbags() -> Node3D:
	var p := make_prop("sandbags", 1.05, 0.0)
	if p != null:
		return p
	var root := Node3D.new()
	var m_bag := mat(Color(0.66, 0.55, 0.36), 0.98)
	var m_bag2 := mat(Color(0.58, 0.48, 0.31), 0.98)
	for row in range(4):
		var y := 0.14 + row * 0.26
		var count := 5 if row < 3 else 3
		for i in range(count):
			var x := (float(i) - float(count - 1) * 0.5) * 0.52 + (0.26 if row % 2 == 1 else 0.0)
			box(root, Vector3(0.52, 0.26, 0.42), Vector3(x, y, 0), m_bag if (i + row) % 2 == 0 else m_bag2, Vector3(0, 0.04 * ((i % 3) - 1), 0))
	for i in range(4):
		var x2 := (float(i) - 1.5) * 0.54
		box(root, Vector3(0.52, 0.26, 0.42), Vector3(x2, 0.14, 0.45), m_bag2)
		box(root, Vector3(0.52, 0.26, 0.42), Vector3(x2 + 0.1, 0.40, 0.45), m_bag)
	return root

func make_barrier() -> Node3D:
	var p := make_prop("barrier", 0.95, 0.0)
	if p != null:
		return p
	var root := Node3D.new()
	var m := tex_mat("plaster", Color(0.58, 0.56, 0.52), 0.95, 0.4)
	box(root, Vector3(3.0, 0.24, 0.62), Vector3(0, 0.12, 0), m)
	box(root, Vector3(2.8, 0.55, 0.34), Vector3(0, 0.48, 0), m)
	box(root, Vector3(3.0, 0.20, 0.44), Vector3(0, 0.85, 0), m)
	box(root, Vector3(0.35, 0.55, 0.40), Vector3(-1.2, 0.48, 0), mat(Color(0.86, 0.24, 0.14), 0.9))
	box(root, Vector3(0.35, 0.55, 0.40), Vector3(1.2, 0.48, 0), mat(Color(0.86, 0.24, 0.14), 0.9))
	return root

func make_crate() -> Node3D:
	var p := make_prop("crate", 0.9, 0.0)
	if p != null:
		return p
	var root := Node3D.new()
	var m := mat(Color(0.30, 0.34, 0.22), 0.7, 0.25)
	var frame := mat(Color(0.14, 0.14, 0.12), 0.5, 0.4)
	box(root, Vector3(0.9, 0.8, 0.9), Vector3(0, 0.4, 0), m)
	box(root, Vector3(0.96, 0.10, 0.96), Vector3(0, 0.78, 0), frame)
	box(root, Vector3(0.96, 0.10, 0.96), Vector3(0, 0.06, 0), frame)
	for sx in [-0.44, 0.44]:
		box(root, Vector3(0.08, 0.82, 0.08), Vector3(sx, 0.42, -0.44), frame)
		box(root, Vector3(0.08, 0.82, 0.08), Vector3(sx, 0.42, 0.44), frame)
	return root

func make_barrel() -> Node3D:
	var root := Node3D.new()
	var col := Color(0.48, 0.16, 0.12) if randf() > 0.5 else Color(0.18, 0.30, 0.42)
	var m := mat(col, 0.55, 0.35)
	var m2 := mat(col.darkened(0.3), 0.5, 0.4)
	cyl(root, 0.30, 0.95, Vector3(0, 0.475, 0), m, Vector3.ZERO, -1.0, 14)
	cyl(root, 0.32, 0.07, Vector3(0, 0.25, 0), m2, Vector3.ZERO, -1.0, 14)
	cyl(root, 0.32, 0.07, Vector3(0, 0.72, 0), m2, Vector3.ZERO, -1.0, 14)
	cyl(root, 0.31, 0.04, Vector3(0, 0.95, 0), m2, Vector3.ZERO, -1.0, 14)
	return root

func make_round_top() -> Node3D:
	var root := Node3D.new()
	var m := mat(Color(0.18, 0.17, 0.14), 0.9)
	cyl(root, 0.14, 0.9, Vector3(0, 0.45, 0), m)
	box(root, Vector3(0.95, 0.08, 0.12), Vector3(0.1, 0.92, 0), mat(Color(0.32, 0.22, 0.12), 0.9), Vector3(0, 0, 0.12))
	box(root, Vector3(0.16, 0.20, 0.20), Vector3(0.05, 0.86, 0), m)
	box(root, Vector3(0.05, 0.55, 0.30), Vector3(-0.43, 1.2, 0), mat(Color(0.6, 0.55, 0.42), 0.9))
	return root

func make_lamp() -> Node3D:
	var root := Node3D.new()
	var m := mat(Color(0.16, 0.15, 0.14), 0.5, 0.6)
	cyl(root, 0.09, 5.2, Vector3(0, 2.6, 0), m, Vector3.ZERO, -1.0, 8)
	box(root, Vector3(0.9, 0.08, 0.08), Vector3(0.4, 5.15, 0), m)
	box(root, Vector3(0.5, 0.1, 0.22), Vector3(0.82, 5.05, 0), mat(Color(1.0, 0.82, 0.5), 0.2, 0.0, Color(1.0, 0.75, 0.4), 2.2))
	return root

func _arabic_font():
	if _materials.has("__font"):
		return _materials["__font"]
	var f = null
	if ResourceLoader.exists("res://fonts/DroidKufi-Arabic.ttf"):
		f = load("res://fonts/DroidKufi-Arabic.ttf")
	_materials["__font"] = f
	return f

func make_building(w: float, d: float, h: float, wall_tex := "plaster", wall_color := Color(0.78, 0.69, 0.55), stories := 2, label := "") -> Node3D:
	var root := Node3D.new()
	var m_wall := tex_mat(wall_tex, wall_color, 0.95, 0.22)
	var m_trim := mat(wall_color.darkened(0.25), 0.9)
	var m_roof := mat(Color(0.42, 0.36, 0.30), 0.95)
	var m_glass := mat(Color(0.10, 0.14, 0.16), 0.2, 0.1, Color(0.9, 0.55, 0.25), 0.35)
	var m_glass_dark := mat(Color(0.07, 0.09, 0.10), 0.15, 0.1)
	var m_wood := mat(Color(0.32, 0.22, 0.13), 0.85)
	var m_metal := mat(C_METAL, 0.5, 0.6)
	box(root, Vector3(w, h, d), Vector3(0, h * 0.5, 0), m_wall)
	box(root, Vector3(w + 0.16, 0.35, d + 0.16), Vector3(0, 0.175, 0), m_trim)
	box(root, Vector3(w + 0.3, 0.22, d + 0.3), Vector3(0, h + 0.11, 0), m_roof)
	var pr := 0.22
	box(root, Vector3(w + 0.3, 0.55, pr), Vector3(0, h + 0.40, -d * 0.5 - 0.04), m_trim)
	box(root, Vector3(w + 0.3, 0.55, pr), Vector3(0, h + 0.40, d * 0.5 + 0.04), m_trim)
	box(root, Vector3(pr, 0.55, d + 0.3), Vector3(-w * 0.5 - 0.04, h + 0.40, 0), m_trim)
	box(root, Vector3(pr, 0.55, d + 0.3), Vector3(w * 0.5 + 0.04, h + 0.40, 0), m_trim)
	var floor_h := h / float(maxi(stories, 1))
	for st in range(stories):
		var cy := floor_h * (float(st) + 0.58)
		var cols := maxi(2, int(w / 3.2))
		for c in range(cols):
			var wx := (float(c) - float(cols - 1) * 0.5) * (w / float(cols))
			if st == 0 and c == 0:
				box(root, Vector3(1.25, 2.15, 0.12), Vector3(wx, 1.08, -d * 0.5 - 0.02), m_wood)
				box(root, Vector3(1.45, 0.18, 0.22), Vector3(wx, 2.24, -d * 0.5 - 0.06), m_trim)
				continue
			var ww := 1.15
			var wh := 1.35
			var gm: Material = m_glass if (st + c) % 3 != 0 else m_glass_dark
			box(root, Vector3(ww, wh, 0.10), Vector3(wx, cy + 0.1, -d * 0.5 - 0.03), gm)
			box(root, Vector3(ww + 0.24, 0.12, 0.16), Vector3(wx, cy + 0.1 + wh * 0.5 + 0.08, -d * 0.5 - 0.05), m_trim)
			box(root, Vector3(ww + 0.24, 0.12, 0.16), Vector3(wx, cy + 0.1 - wh * 0.5 - 0.08, -d * 0.5 - 0.05), m_trim)
			box(root, Vector3(0.10, wh, 0.14), Vector3(wx - ww * 0.5 - 0.08, cy + 0.1, -d * 0.5 - 0.04), m_trim)
			box(root, Vector3(0.10, wh, 0.14), Vector3(wx + ww * 0.5 + 0.08, cy + 0.1, -d * 0.5 - 0.04), m_trim)
			box(root, Vector3(ww, wh, 0.10), Vector3(wx, cy + 0.1, d * 0.5 + 0.03), gm)
			if c == 0:
				box(root, Vector3(0.10, wh, 1.0), Vector3(-w * 0.5 - 0.03, cy + 0.1, 0), gm)
				box(root, Vector3(0.10, wh, 1.0), Vector3(w * 0.5 + 0.03, cy + 0.1, 0), gm)
	box(root, Vector3(w * 0.86, 0.10, 1.5), Vector3(0, 2.55, -d * 0.5 - 0.72), mat(Color(0.55, 0.24, 0.16), 0.9), Vector3(0.10, 0, 0))
	box(root, Vector3(w * 0.86, 0.05, 0.06), Vector3(0, 2.42, -d * 0.5 - 1.44), m_metal)
	for ax in [-w * 0.40, w * 0.40]:
		cyl(root, 0.035, 2.5, Vector3(ax, 1.25, -d * 0.5 - 1.4), m_metal, Vector3.ZERO, -1.0, 6)
	if stories >= 2:
		box(root, Vector3(w * 0.58, 0.12, 1.0), Vector3(0, floor_h + 0.15, -d * 0.5 - 0.48), m_roof)
		box(root, Vector3(w * 0.58, 0.72, 0.06), Vector3(0, floor_h + 0.55, -d * 0.5 - 0.96), m_metal)
	cyl(root, 0.72, 1.5, Vector3(w * 0.25, h + 1.0, d * 0.15), mat(Color(0.85, 0.85, 0.82), 0.4, 0.2), Vector3.ZERO, -1.0, 14)
	cyl(root, 0.45, 0.06, Vector3(-w * 0.25, h + 0.9, -d * 0.1), mat(Color(0.82, 0.82, 0.80), 0.5, 0.3), Vector3(-0.6, 0.5, 0), -1.0, 14)
	box(root, Vector3(0.8, 0.5, 0.4), Vector3(-w * 0.2, h + 0.45, d * 0.28), mat(Color(0.72, 0.70, 0.66), 0.7))
	box(root, Vector3(w * 0.99, 0.25, 0.04), Vector3(0, 0.55, -d * 0.5 - 0.01), mat(wall_color.darkened(0.35), 0.98))
	if label != "":
		var lbl := Label3D.new()
		lbl.text = label
		lbl.font = _arabic_font()
		lbl.font_size = 96
		lbl.pixel_size = 0.006
		lbl.modulate = Color(1.0, 0.88, 0.6)
		lbl.outline_size = 18
		lbl.outline_modulate = Color(0.12, 0.06, 0.04)
		lbl.position = Vector3(0, 2.75, -d * 0.5 - 1.42)
		lbl.rotation = Vector3(0, 0, 0)
		root.add_child(lbl)
	return root

func make_ruin(w := 6.0, d := 5.0, h := 4.2) -> Node3D:
	var root := Node3D.new()
	var m := tex_mat("brick", Color(0.62, 0.48, 0.36), 0.96, 0.3)
	var m2 := tex_mat("brick", Color(0.48, 0.38, 0.29), 0.96, 0.3)
	box(root, Vector3(w, h * 0.72, 0.35), Vector3(0, h * 0.36, -d * 0.5), m)
	box(root, Vector3(w * 0.55, h, 0.35), Vector3(-w * 0.22, h * 0.5, d * 0.5), m)
	box(root, Vector3(w * 0.30, h * 0.45, 0.35), Vector3(w * 0.32, h * 0.225, d * 0.5), m)
	box(root, Vector3(0.35, h * 0.8, d * 0.85), Vector3(-w * 0.5, h * 0.4, 0), m2)
	box(root, Vector3(0.35, h * 0.42, d * 0.5), Vector3(w * 0.5, h * 0.21, d * 0.18), m2)
	box(root, Vector3(1.3, 1.3, 0.38), Vector3(0.8, h * 0.42, -d * 0.5), mat(Color(0.05, 0.04, 0.04), 1.0))
	for i in range(4):
		cyl(root, 0.025, 0.9, Vector3(-w * 0.5 + 0.3 + i * 0.55, h * 0.45 + 0.4, d * 0.5), mat(Color(0.22, 0.16, 0.12), 0.8), Vector3(0.15 * i, 0, 0.2), -1.0, 6)
	for i in range(9):
		var rx := randf_range(-w * 0.4, w * 0.4)
		var rz := randf_range(-d * 0.35, d * 0.35)
		box(root, Vector3(randf_range(0.35, 0.9), randf_range(0.22, 0.5), randf_range(0.3, 0.8)), Vector3(rx, 0.2, rz), m2, Vector3(randf_range(-0.3, 0.3), randf() * 3.0, randf_range(-0.3, 0.3)))
	return root

func make_hut() -> Node3D:
	var p := make_prop("hut", 4.4, randf() * TAU)
	if p != null:
		return p
	var root := Node3D.new()
	var m_wall := mat(Color(0.62, 0.46, 0.30), 0.97)
	var m_roof := mat(Color(0.66, 0.55, 0.32), 0.98)
	cyl(root, 2.2, 2.4, Vector3(0, 1.2, 0), m_wall, Vector3.ZERO, 2.05, 16)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.15
	cone.bottom_radius = 3.0
	cone.height = 2.3
	cone.radial_segments = 16
	cone.rings = 2
	add_mesh(root, cone, Vector3(0, 3.55, 0), m_roof)
	box(root, Vector3(0.95, 1.75, 0.15), Vector3(0, 0.88, -2.18), mat(Color(0.18, 0.12, 0.08), 0.9))
	box(root, Vector3(0.9, 0.5, 0.08), Vector3(1.4, 1.5, -1.72), mat(Color(0.08, 0.07, 0.06), 0.9), Vector3(0, -0.5, 0))
	return root

func make_market_stall() -> Node3D:
	var p := make_prop("market", 2.6, 0.0)
	if p != null:
		return p
	var root := Node3D.new()
	var m_wood := mat(C_WOOD, 0.9)
	var m_red := mat(Color(0.72, 0.16, 0.12), 0.9)
	var m_white := mat(Color(0.92, 0.88, 0.78), 0.9)
	for sx in [-1.2, 1.2]:
		for sz in [-0.7, 0.7]:
			box(root, Vector3(0.1, 2.3, 0.1), Vector3(sx, 1.15, sz), m_wood)
	box(root, Vector3(2.8, 0.1, 1.8), Vector3(0, 2.35, 0), m_red, Vector3(0.12, 0, 0))
	box(root, Vector3(0.7, 0.08, 1.85), Vector3(0.6, 2.42, 0), m_white, Vector3(0.12, 0, 0))
	box(root, Vector3(2.4, 0.12, 1.2), Vector3(0, 0.95, 0), m_wood)
	for i in range(4):
		ball(root, 0.16, Vector3(-0.8 + i * 0.5, 1.12, 0.1), mat(Color(0.85, 0.45, 0.12) if i % 2 == 0 else Color(0.72, 0.16, 0.12), 0.85))
	return root

func make_well() -> Node3D:
	var root := Node3D.new()
	var m := mat(Color(0.55, 0.50, 0.42), 0.95)
	cyl(root, 0.95, 0.9, Vector3(0, 0.45, 0), m, Vector3.ZERO, 0.85, 16)
	cyl(root, 0.75, 0.92, Vector3(0, 0.46, 0), mat(Color(0.04, 0.05, 0.06), 0.4), Vector3.ZERO, -1.0, 16)
	box(root, Vector3(0.12, 2.2, 0.12), Vector3(-1.0, 1.6, 0), mat(C_WOOD, 0.9))
	box(root, Vector3(0.12, 2.2, 0.12), Vector3(1.0, 1.6, 0), mat(C_WOOD, 0.9))
	box(root, Vector3(2.4, 0.12, 0.12), Vector3(0, 2.65, 0), mat(C_WOOD, 0.9))
	return root
