extends Node3D
# Builds the fictional Sudanese town «مدينة الرمال»: terrain, sunset sky,
# city street, village huts, ruins, palms, cover and the armed pickup.

var game = null
var models = null
var noise := FastNoiseLite.new()
var sun: DirectionalLight3D = null
var env_node: WorldEnvironment = null
var dust: CPUParticles3D = null
var player_spawn := Vector3(0, 0, 40)
var enemy_spawns: Array = []
var pickup_root: Node3D = null
var pickup_pos := Vector3(11.5, 0, 8.0)
var pickup_rot := 0.35
var _rng := RandomNumberGenerator.new()

const PLAY_RADIUS := 58.0

func setup(game_ref) -> void:
	game = game_ref
	models = game.models
	_rng.seed = 31337
	noise.seed = 7
	noise.frequency = 0.014
	noise.fractal_octaves = 3
	_setup_env()
	_build_terrain()
	_build_roads()
	_build_town()
	_build_square()
	_build_village()
	_build_ruins()
	_build_desert()
	_build_palms_and_rocks()
	_build_dust()
	_setup_spawns()

func height_at(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	var flat := smoothstep(50.0, 92.0, r)
	if flat <= 0.001:
		return 0.0
	var n1 := noise.get_noise_2d(x, z) * 7.0 + 2.0
	var n2 := (noise.get_noise_2d(x * 0.45 + 120.0, z * 0.45 - 60.0) + 0.35) * 5.0
	return flat * maxf(n1 + n2, 0.0)

func _setup_env() -> void:
	env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.08, 0.11, 0.25)
	sm.sky_horizon_color = Color(0.96, 0.46, 0.25)
	sm.ground_bottom_color = Color(0.14, 0.09, 0.06)
	sm.ground_horizon_color = Color(0.80, 0.42, 0.26)
	sm.sky_curve = 0.18
	sm.ground_curve = 0.08
	sm.sun_angle_max = 18.0
	sm.sun_curve = 0.06
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.48, 0.32)
	env.fog_light_energy = 0.9
	env.fog_density = 0.0055
	env.fog_sky_affect = 0.35
	env.glow_enabled = false
	env_node.environment = env
	add_child(env_node)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, 128.0, 0.0)
	sun.light_color = Color(1.0, 0.78, 0.56)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_max_distance = 75.0
	add_child(sun)

func apply_quality(shadows: bool, high: bool) -> void:
	if sun != null:
		sun.shadow_enabled = shadows
	if dust != null:
		dust.amount = 110 if high else 45

func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := 120.0
	var res := 56
	var step := (half * 2.0) / float(res)
	for zi in range(res):
		for xi in range(res):
			var x0 := -half + float(xi) * step
			var z0 := -half + float(zi) * step
			var x1 := x0 + step
			var z1 := z0 + step
			var p00 := Vector3(x0, height_at(x0, z0), z0)
			var p10 := Vector3(x1, height_at(x1, z0), z0)
			var p01 := Vector3(x0, height_at(x0, z1), z1)
			var p11 := Vector3(x1, height_at(x1, z1), z1)
			_add_terrain_tri(st, p00, p10, p11)
			_add_terrain_tri(st, p00, p11, p01)
	var mesh := st.commit()
	var mat := models.tex_mat("sand", Color(0.72, 0.57, 0.38), 0.97, 0.11)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func _add_terrain_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for p in [a, b, c]:
		var nrm := _terrain_normal(p.x, p.z)
		st.set_normal(nrm)
		st.set_uv(Vector2(p.x, p.z) * 0.1)
		st.add_vertex(p)

func _terrain_normal(x: float, z: float) -> Vector3:
	var e := 1.2
	var hl := height_at(x - e, z)
	var hr := height_at(x + e, z)
	var hd := height_at(x, z - e)
	var hu := height_at(x, z + e)
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()

func add_static_box(base_pos: Vector3, size: Vector3, rot_y := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = Vector3(base_pos.x, base_pos.y + size.y * 0.5, base_pos.z)
	body.rotation.y = rot_y
	add_child(body)
	return body

func _build_roads() -> void:
	var asphalt := models.tex_mat("asphalt", Color(0.22, 0.21, 0.20), 0.92, 0.25)
	var curb := models.mat(Color(0.62, 0.58, 0.50), 0.95)
	models.box(self, Vector3(10.0, 0.06, 160.0), Vector3(0, 0.0, 0), asphalt)
	models.box(self, Vector3(130.0, 0.06, 9.0), Vector3(0, 0.005, 9.0), asphalt)
	for i in range(-12, 13):
		if abs(i) < 2:
			continue
		models.box(self, Vector3(0.18, 0.02, 2.4), Vector3(0, 0.05, float(i) * 5.5), models.mat(Color(0.82, 0.72, 0.42), 0.9))
	for sx in [-5.2, 5.2]:
		models.box(self, Vector3(0.35, 0.18, 130.0), Vector3(sx, 0.09, 0), curb)
	for sz in [4.4, 13.6]:
		models.box(self, Vector3(120.0, 0.18, 0.35), Vector3(0, 0.09, sz), curb)

func _place(node: Node3D, x: float, z: float, rot_y := 0.0) -> Node3D:
	node.position = Vector3(x, height_at(x, z), z)
	node.rotation.y = rot_y
	add_child(node)
	return node

func _build_town() -> void:
	var specs := [
		[-17.0, 27.0, 12.0, 10.0, 7.0, 2, "بقالة النخيل", -PI * 0.5],
		[17.0, 30.0, 13.0, 10.0, 9.0, 3, "ورشة الميكانيكا", PI * 0.5],
		[-17.0, 12.0, 11.0, 10.0, 8.0, 2, "شاي وقهوة", -PI * 0.5],
		[17.0, 14.0, 12.0, 10.0, 6.5, 2, "", PI * 0.5],
		[-17.0, -5.0, 12.0, 10.0, 6.0, 2, "صيدلية الرمال", -PI * 0.5],
		[17.0, -8.0, 13.0, 10.0, 9.5, 3, "مخبز الحلة", PI * 0.5],
		[-17.0, -23.0, 13.0, 11.0, 7.5, 2, "", -PI * 0.5],
		[17.0, -29.0, 12.0, 10.0, 7.0, 2, "ملابس", PI * 0.5],
		[-18.0, -40.0, 11.0, 10.0, 5.5, 2, "", -PI * 0.5],
		[18.0, -45.0, 12.0, 10.0, 8.0, 2, "", PI * 0.5],
	]
	for s in specs:
		var bx: float = s[0]
		var bz: float = s[1]
		var w: float = s[2]
		var d: float = s[3]
		var h: float = s[4]
		var st: int = s[5]
		var label: String = s[6]
		var rot_y: float = s[7]
		var wall_col := Color(0.78, 0.68, 0.52) if int(abs(bx) + abs(bz)) % 3 != 0 else Color(0.72, 0.58, 0.45)
		var tex := "plaster" if int(abs(bx) + abs(bz)) % 4 != 0 else "brick"
		var b := models.make_building(w, d, h, tex, wall_col, st, label)
		_place(b, bx, bz, rot_y)
		add_static_box(Vector3(bx, 0.0, bz), Vector3(d, h, w))

	for i in range(5):
		var side := -1.0 if i % 2 == 0 else 1.0
		var hx := side * float(34 + (i % 2) * 8)
		var hz := -34.0 + float(i) * 14.0
		var hh := 4.6 + float(i % 3) * 1.2
		var hb := models.make_building(8.0, 7.5, hh, "plaster", Color(0.74, 0.63, 0.48), 1, "")
		_place(hb, hx, hz, side * PI * 0.5)
		add_static_box(Vector3(hx, 0.0, hz), Vector3(7.5, hh, 8.0))

	var curb := models.mat(Color(0.66, 0.60, 0.50), 0.95)
	models.box(self, Vector3(2.6, 0.14, 96.0), Vector3(-8.4, 0.07, -6.0), curb)
	models.box(self, Vector3(2.6, 0.14, 96.0), Vector3(8.4, 0.07, -6.0), curb)

	for lz in [34.0, 18.0, 2.0, -14.0, -32.0, -48.0]:
		_place(models.make_lamp(), 5.4, lz, PI)
		_place(models.make_lamp(), -5.4, lz, 0.0)
	for pz in [24.0, -2.0, -30.0]:
		_place(models.make_round_top(), -10.8, pz, 0.0)

func _build_square() -> void:
	pickup_root = Node3D.new()
	pickup_root.position = Vector3(pickup_pos.x, height_at(pickup_pos.x, pickup_pos.z), pickup_pos.z)
	pickup_root.rotation.y = pickup_rot
	add_child(pickup_root)
	var tech := models.make_technical(models.C_PLAYER)
	pickup_root.add_child(tech)
	add_static_box(pickup_root.position, Vector3(2.1, 1.9, 4.9), pickup_rot)

	var bag_spots := [
		[4.5, 14.5, 0.2], [1.5, 4.0, PI * 0.5], [-3.5, 12.0, 0.0],
		[15.0, 15.5, 1.3], [20.0, 6.0, 0.0], [-10.3, -12.0, 0.6],
		[5.5, -16.0, 0.0], [-6.0, -30.0, 0.1], [10.0, -36.0, PI * 0.5],
	]
	for b in bag_spots:
		var n: Node3D = models.make_sandbags()
		_place(n, float(b[0]), float(b[1]), float(b[2]))
		add_static_box(Vector3(float(b[0]), 0.0, float(b[1])), Vector3(2.9, 1.1, 1.1), float(b[2]))

	var barrier_spots := [
		[-1.0, 20.0, 0.0], [3.0, -8.0, 0.15], [-14.0, 6.0, PI * 0.5],
		[24.5, -4.0, 0.1], [-24.5, -19.0, 0.4], [24.0, 22.0, 0.0],
	]
	for b in barrier_spots:
		var n2: Node3D = models.make_barrier()
		_place(n2, float(b[0]), float(b[1]), float(b[2]))
		add_static_box(Vector3(float(b[0]), 0.0, float(b[1])), Vector3(3.0, 0.95, 0.7), float(b[2]))

	var stall_pos := Vector3(23.0, 0.0, 15.0)
	var st_node: Node3D = models.make_market_stall()
	_place(st_node, stall_pos.x, stall_pos.z, -0.4)
	add_static_box(stall_pos, Vector3(3.0, 2.5, 2.0), -0.4)

	var crate_spots := [
		[7.0, 18.0, 0.3], [8.1, 18.2, 1.1], [18.5, 3.0, 0.0],
		[-9.0, 2.0, 0.5], [10.0, -12.0, 0.2], [-33.0, 12.0, 0.7],
	]
	for c in crate_spots:
		_place(models.make_crate(), float(c[0]), float(c[1]), float(c[2]))
		add_static_box(Vector3(float(c[0]), 0.0, float(c[1])), Vector3(0.95, 0.9, 0.95), float(c[2]))

	var barrel_spots := [
		[5.8, 8.0], [6.6, 8.4], [24.8, 21.0], [-8.0, 15.5], [-8.8, 15.0],
		[26.0, 9.0], [-4.0, -24.0], [20.0, -20.0], [16.0, 2.0],
	]
	for br in barrel_spots:
		_place(models.make_barrel(), float(br[0]), float(br[1]), 0.0)
		add_static_box(Vector3(float(br[0]), 0.0, float(br[1])), Vector3(0.66, 0.95, 0.66))
	for i in range(6):
		var dx := _rng.randf_range(-10.0, 22.0)
		var dz := _rng.randf_range(-24.0, 24.0)
		var stain := MeshInstance3D.new()
		var qm := CylinderMesh.new()
		qm.top_radius = _rng.randf_range(0.5, 1.3)
		qm.bottom_radius = qm.top_radius
		qm.height = 0.02
		qm.radial_segments = 12
		stain.mesh = qm
		stain.material_override = models.mat(Color(0.08, 0.07, 0.06), 0.6)
		add_child(stain)
		stain.position = Vector3(dx, 0.05, dz)

func _build_village() -> void:
	var huts := [
		[-42.0, 14.0, 0.4], [-49.0, 2.0, 1.2], [-38.0, -10.0, 2.2], [-52.0, -18.0, 0.9],
	]
	for h in huts:
		var hut: Node3D = models.make_hut()
		_place(hut, float(h[0]), float(h[1]), float(h[2]))
		add_static_box(Vector3(float(h[0]), 0.0, float(h[1])), Vector3(4.2, 2.5, 4.2), float(h[2]))
	_place(models.make_well(), -44.5, 8.0, 0.0)
	add_static_box(Vector3(-44.5, 0.0, 8.0), Vector3(2.1, 1.0, 2.1))
	for i in range(3):
		var sx := -35.0 - float(i % 2) * 5.0
		var sz := 4.0 + float(i) * 7.0
		var shack := models.make_building(5.0, 4.5, 3.2, "plaster", Color(0.66, 0.55, 0.40), 1, "")
		_place(shack, sx, sz, float(i) * 0.5)
		add_static_box(Vector3(sx, 0.0, sz), Vector3(5.0, 3.2, 4.5), float(i) * 0.5)

func _build_ruins() -> void:
	var ruin_model: Node3D = models.make_prop("ruin_house", 6.5, 0.4)
	if ruin_model == null:
		ruin_model = models.make_ruin(7.0, 6.0, 4.5)
	_place(ruin_model, 33.0, -24.0, 0.4)
	var a := models.aabb_of(ruin_model)
	add_static_box(Vector3(33.0, 0.0, -24.0), Vector3(maxf(a.size.x * 0.75, 4.5), 4.2, maxf(a.size.z * 0.75, 4.5)), 0.4)
	var wall_spots := [[27.0, -20.0, 0.2], [37.0, -18.0, 1.3], [30.0, -32.0, 0.0], [40.0, -28.0, 1.1]]
	for ws in wall_spots:
		var wall: Node3D = models.make_prop("ruin_wall", 2.4, float(ws[2]))
		if wall == null:
			wall = models.make_ruin(3.2, 0.5, 2.4)
		_place(wall, float(ws[0]), float(ws[1]), float(ws[2]))
		add_static_box(Vector3(float(ws[0]), 0.0, float(ws[1])), Vector3(3.0, 2.2, 0.8), float(ws[2]))
	var dest: Node3D = models.make_prop("destroyed_building", 8.0, 2.0)
	if dest != null:
		_place(dest, 46.0, -46.0, 2.0)
		var da := models.aabb_of(dest)
		add_static_box(Vector3(46.0, 0.0, -46.0), Vector3(maxf(da.size.x * 0.7, 5.0), 6.0, maxf(da.size.z * 0.7, 5.0)), 2.0)
	else:
		var r2 := models.make_ruin(8.0, 7.0, 5.0)
		_place(r2, 46.0, -46.0, 2.0)
		add_static_box(Vector3(46.0, 0.0, -46.0), Vector3(6.5, 4.5, 5.5), 2.0)

func _build_desert() -> void:
	for i in range(26):
		var ang := _rng.randf_range(0.0, TAU)
		var rad := _rng.randf_range(46.0, 74.0)
		var x := cos(ang) * rad
		var z := sin(ang) * rad
		if abs(x) < 26.0 and z > -42.0 and z < 46.0:
			continue
		var rock: Node3D = models.make_rock(_rng.randf_range(0.6, 1.6))
		_place(rock, x, z, _rng.randf_range(0.0, TAU))
	for i in range(14):
		var ang2 := _rng.randf_range(0.0, TAU)
		var rad2 := _rng.randf_range(40.0, 68.0)
		var bx := cos(ang2) * rad2
		var bz := sin(ang2) * rad2
		if abs(bx) < 25.0 and bz > -42.0 and bz < 46.0:
			continue
		_place(models.make_bush(), bx, bz, _rng.randf_range(0.0, TAU))

func _build_palms_and_rocks() -> void:
	var palm_spots := [
		[-9.5, 35.0], [9.5, 40.0], [-9.5, 22.0], [9.5, 24.0], [-9.5, 4.0],
		[9.5, -2.0], [-9.5, -16.0], [9.5, -20.0], [-9.5, -36.0], [9.5, -38.0],
		[-33.0, 20.0], [-45.0, 22.0], [-56.0, 10.0], [-35.0, -22.0], [-56.0, -6.0],
		[28.0, 30.0], [38.0, 20.0], [44.0, 4.0], [30.0, -6.0], [26.0, -38.0],
		[48.0, -20.0], [-26.0, 36.0], [26.0, -50.0], [-20.0, -52.0],
	]
	for p in palm_spots:
		var px: float = p[0]
		var pz: float = p[1]
		var ph := _rng.randf_range(6.0, 8.5)
		var palm: Node3D = models.make_palm(ph)
		_place(palm, px, pz, 0.0)
		add_static_box(Vector3(px, 0.0, pz), Vector3(0.5, ph * 0.7, 0.5))

func _build_dust() -> void:
	dust = CPUParticles3D.new()
	dust.amount = 110
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(45, 6, 45)
	dust.direction = Vector3(1, 0.08, 0.25)
	dust.spread = 30.0
	dust.gravity = Vector3(0.25, 0.02, 0.0)
	dust.initial_velocity_min = 0.3
	dust.initial_velocity_max = 1.0
	dust.scale_amount_min = 0.04
	dust.scale_amount_max = 0.12
	dust.color = Color(0.95, 0.78, 0.55, 0.30)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.14, 0.14)
	var dm := StandardMaterial3D.new()
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.vertex_color_use_as_albedo = true
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = dm
	dust.mesh = qm
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.position = Vector3(0, 4.0, 0)
	add_child(dust)

func _setup_spawns() -> void:
	player_spawn = Vector3(0, 0, 40)
	enemy_spawns = [
		Vector3(8.0, 0, 2.0),
		Vector3(-8.5, 0, 5.5),
		Vector3(10.5, 0, 21.5),
		Vector3(-42.0, 0, 1.0),
		Vector3(-31.0, 0, -15.0),
		Vector3(28.5, 0, -17.0),
		Vector3(38.0, 0, -31.0),
		Vector3(2.0, 0, -21.0),
		Vector3(10.5, 0, -41.0),
		Vector3(-24.0, 0, 24.0),
	]
