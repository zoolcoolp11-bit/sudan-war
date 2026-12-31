extends CharacterBody3D
# Enemy soldier of the fictional «كتيبة العقارب»: notices the player, closes in,
# takes cover-ish positions, fires bursts, and dies with feedback.

var game = null
var models = null
var player = null
var health := 65.0
var max_health := 65.0
var alive := true
var alerted := false
var shoot_cd := 1.0
var burst_left := 0
var burst_timer := 0.0
var strafe_dir := 1.0
var strafe_t := 0.0
var model_root: Node3D = null
var hands: Node3D = null
var muzzle: Marker3D = null
var flash_mesh: MeshInstance3D = null
var bar_root: Node3D = null
var bar_fg: MeshInstance3D = null
var _flash_t := 0.0
var _rng := RandomNumberGenerator.new()
var _variant := 0

func setup(game_ref, spawn_pos: Vector3, variant: int) -> void:
	game = game_ref
	models = game.models
	player = game.player
	_variant = variant
	_rng.seed = 9000 + variant * 137
	shoot_cd = 0.8 + float(variant % 4) * 0.35
	global_position = Vector3(spawn_pos.x, spawn_pos.y + 0.05, spawn_pos.z)
	rotation.y = _rng.randf_range(0.0, TAU)
	collision_layer = 4
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.78
	cs.shape = cap
	cs.position = Vector3(0, 0.89, 0)
	add_child(cs)

	model_root = Node3D.new()
	add_child(model_root)
	var visual: Node3D = models.make_soldier("enemy")
	model_root.add_child(visual)
	var scarf := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.165
	cm.bottom_radius = 0.185
	cm.height = 0.16
	cm.radial_segments = 14
	scarf.mesh = cm
	scarf.material_override = models.mat(models.C_ENEMY, 0.85)
	scarf.position = Vector3(0, 1.60, 0)
	model_root.add_child(scarf)

	hands = Node3D.new()
	hands.position = Vector3(0.22, 1.28, -0.34)
	model_root.add_child(hands)
	var rifle: Node3D = models.make_rifle()
	hands.add_child(rifle)
	rifle.position = Vector3(0, 0, -0.10)
	muzzle = Marker3D.new()
	muzzle.position = Vector3(0, 0.03, -0.92)
	hands.add_child(muzzle)

	flash_mesh = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.09
	fm.height = 0.18
	flash_mesh.mesh = fm
	flash_mesh.material_override = models.glow_mat(Color(1.0, 0.55, 0.2), 4.0)
	flash_mesh.visible = false
	muzzle.add_child(flash_mesh)

	bar_root = Node3D.new()
	bar_root.position = Vector3(0, 2.18, 0)
	add_child(bar_root)
	var bg := MeshInstance3D.new()
	var q1 := QuadMesh.new()
	q1.size = Vector2(0.86, 0.12)
	bg.mesh = q1
	bg.material_override = _bb_mat(Color(0.05, 0.03, 0.03, 0.85))
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar_root.add_child(bg)
	bar_fg = MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(0.80, 0.08)
	bar_fg.mesh = q2
	bar_fg.material_override = _bb_mat(Color(0.85, 0.15, 0.10, 1.0))
	bar_fg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar_fg.position = Vector3(0, 0, 0.01)
	bar_root.add_child(bar_fg)
	bar_root.visible = false

func _bb_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func alert() -> void:
	if alive:
		alerted = true

func _update_bar() -> void:
	bar_root.visible = true
	var ratio := clampf(health / max_health, 0.0, 1.0)
	bar_fg.scale.x = maxf(ratio, 0.001)
	bar_fg.position.x = -(1.0 - ratio) * 0.40

func _has_los() -> bool:
	var from := global_position + Vector3(0, 1.45, 0)
	var to := player.global_position + Vector3(0, 1.25, 0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty()

func _physics_process(delta: float) -> void:
	if not alive or game.state != "playing":
		return
	if player == null or not player.active:
		return
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			flash_mesh.visible = false

	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	if dist > 48.0:
		return
	if dist < 34.0:
		alerted = true

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.5

	if alerted:
		var want_yaw := atan2(-to_p.x, -to_p.z)
		rotation.y = lerp_angle(rotation.y, want_yaw, clampf(delta * 5.0, 0.0, 1.0))
		var move_dir := Vector3.ZERO
		if dist > 17.0:
			move_dir = to_p.normalized() * 0.55
		elif dist < 7.0:
			move_dir = -to_p.normalized() * 0.50
		else:
			strafe_t -= delta
			if strafe_t <= 0.0:
				strafe_t = _rng.randf_range(1.4, 3.0)
				strafe_dir = -strafe_dir
			var side := Vector3(-to_p.z, 0.0, to_p.x).normalized() * strafe_dir
			move_dir = side * 0.42
		velocity.x = move_toward(velocity.x, move_dir.x * 3.6, 16.0 * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * 3.6, 16.0 * delta)

		shoot_cd -= delta
		if shoot_cd <= 0.0 and dist < 30.0 and _has_los():
			shoot_cd = _rng.randf_range(1.2, 2.0)
			burst_left = 2 + (1 if dist < 20.0 else 0)
			burst_timer = 0.0
		if burst_left > 0:
			burst_timer -= delta
			if burst_timer <= 0.0:
				burst_timer = 0.14
				burst_left -= 1
				_fire()
	else:
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)

	move_and_slide()

func _fire() -> void:
	if not alive or player == null or not player.active:
		return
	var from := muzzle.global_position
	var chest := player.global_position + Vector3(0, 1.2, 0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, chest, 1)
	q.exclude = [get_rid()]
	var wall = space.intersect_ray(q)
	var end_pos := chest
	var did_hit := false
	if not wall.is_empty():
		end_pos = wall.position
		game.spawn_impact(end_pos, wall.normal, false)
	else:
		var dist := from.distance_to(chest)
		var chance := clampf(0.62 - dist * 0.012, 0.16, 0.55)
		if _rng.randf() < chance:
			end_pos = chest + Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.25, 0.25))
			did_hit = true
		else:
			end_pos = chest + Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-0.8, 1.4), _rng.randf_range(-1.6, 1.6))
	_flash_t = 0.05
	flash_mesh.visible = true
	game.play_sfx("enemy_shot", -7.0, _rng.randf_range(0.88, 1.1))
	game.spawn_tracer(from, end_pos, false)
	if did_hit:
		player.take_damage(_rng.randf_range(6.0, 9.0), from)

func take_damage(amount: float, hit_pos: Vector3, dir: Vector3) -> void:
	if not alive:
		return
	health -= amount
	alerted = true
	_update_bar()
	game.play_sfx("hit", -5.0, _rng.randf_range(0.92, 1.12))
	if model_root != null:
		var tw := create_tween()
		model_root.rotation.x = -0.18
		tw.tween_property(model_root, "rotation:x", 0.0, 0.18)
	if health <= 0.0:
		_die(dir)

func _die(dir: Vector3) -> void:
	alive = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	var cs := get_child(0)
	if cs is CollisionShape3D:
		(cs as CollisionShape3D).set_deferred("disabled", true)
	bar_root.visible = false
	game.play_sfx("kill", -4.0, _rng.randf_range(0.92, 1.08))
	var fall_sign := 1.0
	if abs(dir.x) > 0.2:
		fall_sign = -1.0 if dir.x > 0.0 else 1.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(model_root, "rotation:z", fall_sign * PI * 0.5, 0.45)
	tw.tween_property(model_root, "position:y", 0.25, 0.45)
	game.on_enemy_killed(self)
	set_physics_process(false)
	get_tree().create_timer(6.0).timeout.connect(_cleanup)

func _cleanup() -> void:
	if not is_instance_valid(self):
		return
	var tw := create_tween()
	tw.tween_property(model_root, "position:y", -1.2, 1.5)
	tw.tween_callback(queue_free)
