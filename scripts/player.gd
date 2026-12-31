extends CharacterBody3D
# Third-person player soldier: movement, camera, rifle shooting, health.

signal died
signal shot_fired(hit_enemy: bool)

var game = null
var models = null
var camera: Camera3D = null
var model_root: Node3D = null
var hands: Node3D = null
var muzzle: Marker3D = null
var flash_mesh: MeshInstance3D = null
var flash_light: OmniLight3D = null
var health := 100.0
var max_health := 100.0
var mag := 30
var mag_size := 30
var reloading := false
var reload_t := 0.0
var shoot_cd := 0.0
var yaw := 0.0
var pitch := 0.12
var active := false
var aiming := false
var cam_dist := 4.2
var bob_t := 0.0
var moving := false
var sprinting := false
var flash_t := 0.0
var _r_down := false
var _is_dead := false

func setup(game_ref) -> void:
	game = game_ref
	models = game.models
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.40
	cap.height = 1.80
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)

	model_root = Node3D.new()
	add_child(model_root)
	var visual: Node3D = models.make_soldier("player")
	model_root.add_child(visual)
	hands = Node3D.new()
	hands.position = Vector3(0.22, 1.28, -0.34)
	model_root.add_child(hands)
	var rifle: Node3D = models.make_rifle()
	hands.add_child(rifle)
	rifle.position = Vector3(0, 0.0, -0.10)
	muzzle = Marker3D.new()
	muzzle.position = Vector3(0, 0.03, -0.92)
	hands.add_child(muzzle)

	flash_mesh = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.08
	fm.height = 0.16
	flash_mesh.mesh = fm
	flash_mesh.material_override = models.glow_mat(Color(1.0, 0.72, 0.28), 4.0)
	flash_mesh.visible = false
	muzzle.add_child(flash_mesh)
	flash_light = OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.62, 0.25)
	flash_light.light_energy = 3.5
	flash_light.omni_range = 7.0
	flash_light.visible = false
	muzzle.add_child(flash_light)

	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.1
	camera.far = 260.0
	game.add_child(camera)

func set_active(v: bool) -> void:
	active = v
	if camera != null:
		camera.current = v

func _unhandled_input(event: InputEvent) -> void:
	if not active or _is_dead:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0030
		pitch += event.relative.y * 0.0026
		pitch = clampf(pitch, -0.55, 1.05)

func _physics_process(delta: float) -> void:
	if not active or _is_dead:
		return
	if game.controls != null and game.controls.enabled:
		var ld: Vector2 = game.controls.look_delta
		if ld.length() > 0.01:
			yaw -= ld.x * 0.0042
			pitch += ld.y * 0.0034
			pitch = clampf(pitch, -0.55, 1.05)
		game.controls.look_delta = Vector2.ZERO
	rotation.y = yaw

	var move_vec := Vector2.ZERO
	if game.controls != null and game.controls.enabled:
		move_vec = game.controls.move
	var kx := 0.0
	var ky := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kx -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kx += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		ky -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		ky += 1.0
	if abs(kx) > 0.01 or abs(ky) > 0.01:
		move_vec = Vector2(kx, ky)
	if move_vec.length() > 1.0:
		move_vec = move_vec.normalized()

	aiming = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_Q)
	if game.controls != null and game.controls.enabled and game.controls.aim_held:
		aiming = true

	sprinting = Input.is_key_pressed(KEY_SHIFT) or (game.controls != null and game.controls.enabled and game.controls.move.length() > 0.92)
	var speed := 5.2
	if aiming:
		speed = 3.3
	elif sprinting:
		speed = 7.4

	var yb := Basis(Vector3.UP, yaw)
	var dir := yb.x * move_vec.x + yb.z * move_vec.y
	moving = dir.length() > 0.1
	var target := dir * speed
	velocity.x = move_toward(velocity.x, target.x, 38.0 * delta)
	velocity.z = move_toward(velocity.z, target.z, 38.0 * delta)
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.5
	move_and_slide()

	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > 78.0:
		flat = flat.normalized() * 78.0
		global_position.x = flat.x
		global_position.z = flat.y

	if moving and is_on_floor():
		bob_t += delta * (11.0 if sprinting else 8.0)
		model_root.position.y = sin(bob_t) * 0.035
		model_root.rotation.z = sin(bob_t * 0.5) * 0.025
	else:
		bob_t = 0.0
		model_root.position.y = lerpf(model_root.position.y, 0.0, 0.15)
		model_root.rotation.z = lerpf(model_root.rotation.z, 0.0, 0.15)

	shoot_cd = maxf(shoot_cd - delta, 0.0)
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0:
			flash_mesh.visible = false
			flash_light.visible = false
	if reloading:
		reload_t -= delta
		if reload_t <= 0.0:
			reloading = false
			mag = mag_size
	var want_reload := Input.is_key_pressed(KEY_R)
	if game.controls != null and game.controls.enabled and game.controls.reload_pressed:
		game.controls.reload_pressed = false
		want_reload = true
	if want_reload and not _r_down:
		start_reload()
	_r_down = want_reload
	var want_fire := false
	if game.controls != null and game.controls.enabled and game.controls.fire_held:
		want_fire = true
	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		want_fire = true
	if Input.is_key_pressed(KEY_F):
		want_fire = true
	if want_fire and not reloading and shoot_cd <= 0.0:
		if mag > 0:
			fire_shot()
		else:
			game.play_sfx("empty", -4.0)
			shoot_cd = 0.25
			start_reload()

func start_reload() -> void:
	if reloading or mag >= mag_size or _is_dead:
		return
	reloading = true
	reload_t = 1.6
	game.play_sfx("reload", -3.0)

func fire_shot() -> void:
	mag -= 1
	shoot_cd = 0.105
	pitch = clampf(pitch - (0.011 if not aiming else 0.006), -0.55, 1.05)
	flash_t = 0.045
	flash_mesh.visible = true
	flash_light.visible = true
	flash_mesh.rotation.z = randf() * TAU
	game.play_sfx("shot", -2.0, randf_range(0.94, 1.08))
	game.shake_camera(0.06 if not aiming else 0.03)

	var cam_fwd := -camera.global_transform.basis.z
	var spread := 0.011
	if moving:
		spread += 0.014
	if aiming:
		spread = 0.004
	if sprinting and moving:
		spread += 0.02
	var rv := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * spread
	var dir := (cam_fwd + rv).normalized()
	var from := camera.global_position
	var to := from + dir * 130.0
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 5)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var end_pos := to
	var hit_enemy := false
	if not hit.is_empty():
		end_pos = hit.position
		var col = hit.collider
		if col != null and col.has_method("take_damage"):
			col.take_damage(24.0 if aiming else 21.0, hit.position, dir)
			hit_enemy = true
			game.spawn_impact(hit.position, hit.normal, true)
		else:
			game.spawn_impact(hit.position, hit.normal, false)
	game.spawn_tracer(muzzle.global_position, end_pos, true)
	shot_fired.emit(hit_enemy)

func take_damage(amount: float, _from_pos := Vector3.ZERO) -> void:
	if _is_dead or not active:
		return
	health -= amount
	game.on_player_hurt(amount)
	if health <= 0.0:
		health = 0.0
		_is_dead = true
		active = false
		game.play_sfx("lose", -2.0)
		died.emit()

func heal(amount: float) -> void:
	health = minf(max_health, health + amount)

func get_reload_ratio() -> float:
	if not reloading:
		return 0.0
	return 1.0 - clampf(reload_t / 1.6, 0.0, 1.0)

func _process(delta: float) -> void:
	if camera == null:
		return
	if not active and not _is_dead and game.state != "menu":
		return
	var target_dist := 2.3 if aiming else 4.2
	if _is_dead:
		target_dist = 6.0
	cam_dist = lerpf(cam_dist, target_dist, clampf(delta * 8.0, 0.0, 1.0))
	var target_fov := 52.0 if aiming else 72.0
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 8.0, 0.0, 1.0))
	_update_camera()

func _update_camera() -> void:
	var focus := global_position + Vector3(0, 1.55, 0)
	if _is_dead:
		focus.y = 0.7
	var yb := Basis(Vector3.UP, yaw)
	var back := yb.z
	var right := yb.x
	var cp := cos(pitch)
	var sp := sin(pitch)
	var aim_dir := -(back * cp + Vector3.UP * sp).normalized()
	var shoulder := right * (0.45 if aiming else 0.62)
	var desired := focus + shoulder - aim_dir * cam_dist
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(focus, desired, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var cam_pos := desired
	if not hit.is_empty():
		var d := focus.distance_to(hit.position)
		if d < cam_dist:
			cam_pos = focus + (desired - focus).normalized() * maxf(d - 0.25, 0.8)
	if game != null and game.shake_amount > 0.0:
		cam_pos += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * game.shake_amount
	camera.global_position = cam_pos
	camera.look_at(cam_pos + aim_dir * 12.0, Vector3.UP)
