extends Node3D
# The armed pickup («الكروزر المركّب»): its heavy gun tracks and fires at the
# nearest enemy while the player holds the area.

var game = null
var models = null
var pickup_root: Node3D = null
var turret: Node3D = null
var muzzle: Marker3D = null
var flash_mesh: MeshInstance3D = null
var fire_cd := 0.8
var flash_t := 0.0
var current_target = null
var _rng := RandomNumberGenerator.new()

func setup(game_ref, root_node: Node3D) -> void:
	game = game_ref
	models = game.models
	pickup_root = root_node
	_rng.seed = 5150
	turret = root_node.find_child("Turret", true, false)
	muzzle = root_node.find_child("Muzzle", true, false)
	if muzzle != null:
		flash_mesh = MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.16
		fm.height = 0.32
		flash_mesh.mesh = fm
		flash_mesh.material_override = models.glow_mat(Color(1.0, 0.7, 0.28), 5.0)
		flash_mesh.visible = false
		muzzle.add_child(flash_mesh)

func _physics_process(delta: float) -> void:
	if game.state != "playing" or turret == null or muzzle == null:
		return
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0 and flash_mesh != null:
			flash_mesh.visible = false
	var best = null
	var best_d := 42.0
	for e in game.enemies:
		if e == null or not is_instance_valid(e) or not e.alive:
			continue
		var d: float = pickup_root.global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	current_target = best
	if best == null:
		turret.rotation.y += delta * 0.25
		return
	var target_pos: Vector3 = best.global_position + Vector3(0, 1.25, 0)
	var to_t := target_pos - turret.global_position
	var local := pickup_root.global_transform.basis.inverse() * to_t
	var want_yaw := atan2(-local.x, -local.z)
	turret.rotation.y = lerp_angle(turret.rotation.y, want_yaw, clampf(delta * 7.0, 0.0, 1.0))
	fire_cd -= delta
	if fire_cd <= 0.0 and abs(angle_difference(turret.rotation.y, want_yaw)) < 0.22:
		fire_cd = 0.30
		_try_fire(best, target_pos)

func _try_fire(target, target_pos: Vector3) -> void:
	var from := muzzle.global_position
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, target_pos, 5)
	var hit := space.intersect_ray(q)
	var end_pos := target_pos
	if not hit.is_empty():
		var col = hit.collider
		if col != null and col.has_method("take_damage") and col == target:
			col.take_damage(_rng.randf_range(15.0, 22.0), hit.position, (end_pos - from).normalized())
		end_pos = hit.position
		game.spawn_impact(end_pos, hit.normal, false)
	flash_t = 0.05
	if flash_mesh != null:
		flash_mesh.visible = true
		flash_mesh.rotation.z = _rng.randf() * TAU
	game.play_sfx("turret", -4.0, _rng.randf_range(0.9, 1.05))
	game.spawn_tracer(from, end_pos, false)
