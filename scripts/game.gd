extends Node3D
# جيش ضد جيش — main game: builds the world, runs menu/play/pause/win/lose,
# handles audio pool, effects, HUD, touch and desktop input.

static var autostart := false

var models = null
var audio = null
var world = null
var player = null
var vehicle = null
var enemies: Array = []
var controls = null
var ui_font = null
var menu_cam: Camera3D = null

var state := "menu"
var sound_on := true
var shadows_on := true
var high_quality := true
var settings_btn_sound: Button = null
var settings_btn_shadows: Button = null
var settings_btn_quality: Button = null
var menu_root: Control = null
var overlay_root: Control = null
var overlay_vbox: VBoxContainer = null

var sfx_players: Array = []
var sfx_idx := 0
var wind_player: AudioStreamPlayer = null
var groove_player: AudioStreamPlayer = null

var enemies_total := 0
var enemies_killed := 0
var shots_fired := 0
var shots_hit := 0
var elapsed := 0.0
var menu_t := 0.0
var shake_amount := 0.0

func _ready() -> void:
	models = load("res://scripts/models.gd").new()
	audio = load("res://scripts/audio_bank.gd").new()
	ui_font = _load_font()
	_load_settings()
	_build_audio()
	_build_world()
	_build_ui()
	_build_menu()
	_build_overlay()
	_apply_quality()
	_update_menu_labels()
	if autostart:
		autostart = false
		call_deferred("_start_game")
	else:
		_enter_menu()

func _load_font():
	if ResourceLoader.exists("res://fonts/DroidKufi-Arabic.ttf"):
		var f = load("res://fonts/DroidKufi-Arabic.ttf")
		if f != null:
			return f
	return ThemeDB.fallback_font

func _build_audio() -> void:
	for i in range(12):
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	wind_player = AudioStreamPlayer.new()
	add_child(wind_player)
	wind_player.stream = audio.get_stream("wind")
	wind_player.volume_db = -21.0
	wind_player.play()
	groove_player = AudioStreamPlayer.new()
	add_child(groove_player)
	groove_player.stream = audio.get_stream("groove")
	groove_player.volume_db = -25.0
	groove_player.play()

func _build_world() -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	world.setup(self)

	player = load("res://scripts/player.gd").new()
	add_child(player)
	player.setup(self)
	var sp: Vector3 = world.player_spawn
	player.global_position = Vector3(sp.x, world.height_at(sp.x, sp.z) + 0.1, sp.z)
	player.yaw = 0.0
	player.pitch = 0.14
	player.rotation.y = 0.0
	player.died.connect(_on_player_died)
	player.shot_fired.connect(_on_player_shot)

	for i in range(world.enemy_spawns.size()):
		var pos: Vector3 = world.enemy_spawns[i]
		var e = load("res://scripts/enemy.gd").new()
		add_child(e)
		e.setup(self, Vector3(pos.x, world.height_at(pos.x, pos.z), pos.z), i)
		enemies.append(e)
	enemies_total = enemies.size()

	vehicle = load("res://scripts/vehicle.gd").new()
	world.pickup_root.add_child(vehicle)
	vehicle.setup(self, world.pickup_root)

	menu_cam = Camera3D.new()
	menu_cam.fov = 55.0
	menu_cam.far = 260.0
	add_child(menu_cam)
	menu_cam.position = Vector3(26, 10, 34)
	menu_cam.look_at(Vector3(0, 2.0, 8.0), Vector3.UP)
	menu_cam.current = true

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	controls = load("res://scripts/touch_controls.gd").new()
	layer.add_child(controls)
	controls.pause_pressed.connect(_on_pause_pressed)
	controls.enabled = false

func _style_button(b: Button, fs := 26) -> void:
	b.add_theme_font_override("font", ui_font)
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", Color(1.0, 0.93, 0.82))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.55))
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.78, 0.45))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.10, 0.07, 0.92)
	sb.border_color = Color(0.95, 0.55, 0.25, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(10)
	b.add_theme_stylebox_override("normal", sb)
	var sb2: StyleBoxFlat = sb.duplicate()
	sb2.bg_color = Color(0.36, 0.17, 0.10, 0.96)
	b.add_theme_stylebox_override("hover", sb2)
	b.add_theme_stylebox_override("pressed", sb2)
	var sb3: StyleBoxFlat = sb.duplicate()
	sb3.bg_color = Color(0.14, 0.09, 0.07, 0.9)
	b.add_theme_stylebox_override("disabled", sb3)
	b.custom_minimum_size = Vector2(420, 56)

func _label(text: String, fs: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", ui_font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.02, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	return l

func _build_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	menu_root = Control.new()
	menu_root.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.add_child(menu_root)
	menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.02, 0.38)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	menu_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.05, 0.035, 0.03, 0.78)
	psb.border_color = Color(0.85, 0.42, 0.20, 0.6)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(16)
	psb.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", psb)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	vb.add_child(_label("جيش ضد جيش", 64, Color(1.0, 0.72, 0.38)))
	vb.add_child(_label("مدينة الرمال — كتيبة الصقور ضد كتيبة العقارب", 22, Color(0.95, 0.88, 0.78)))
	vb.add_child(_label("لعبة حرب 3D — نسخة تجريبية 1.0", 17, Color(0.78, 0.72, 0.64)))

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	vb.add_child(gap)

	var b_start := Button.new()
	b_start.text = "ابدأ المعركة"
	_style_button(b_start, 30)
	b_start.pressed.connect(_start_game)
	vb.add_child(b_start)

	settings_btn_sound = Button.new()
	_style_button(settings_btn_sound, 22)
	settings_btn_sound.pressed.connect(_toggle_sound)
	vb.add_child(settings_btn_sound)

	settings_btn_shadows = Button.new()
	_style_button(settings_btn_shadows, 22)
	settings_btn_shadows.pressed.connect(_toggle_shadows)
	vb.add_child(settings_btn_shadows)

	settings_btn_quality = Button.new()
	_style_button(settings_btn_quality, 22)
	settings_btn_quality.pressed.connect(_toggle_quality)
	vb.add_child(settings_btn_quality)

	var b_about := Button.new()
	b_about.text = "حول اللعبة"
	_style_button(b_about, 22)
	b_about.pressed.connect(_show_about)
	vb.add_child(b_about)

	vb.add_child(_label("تحكم: عصا يسار للحركة، اسحب يمين للنظر، زر نار للرمي. على الكيبورد: WASD + ماوس.", 15, Color(0.75, 0.7, 0.62)))

func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	overlay_root = Control.new()
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(overlay_root)
	overlay_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_root.visible = false

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.015, 0.72)
	overlay_root.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	overlay_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.06, 0.04, 0.03, 0.92)
	psb.border_color = Color(0.9, 0.48, 0.22, 0.75)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(16)
	psb.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", psb)
	center.add_child(panel)
	overlay_vbox = VBoxContainer.new()
	overlay_vbox.add_theme_constant_override("separation", 12)
	panel.add_child(overlay_vbox)

func _show_overlay(title: String, subtitle: String, body: String, buttons: Array) -> void:
	for c in overlay_vbox.get_children():
		overlay_vbox.remove_child(c)
		c.queue_free()
	overlay_vbox.add_child(_label(title, 46, Color(1.0, 0.74, 0.4)))
	if subtitle != "":
		overlay_vbox.add_child(_label(subtitle, 22, Color(0.95, 0.88, 0.78)))
	if body != "":
		var bl := _label(body, 19, Color(0.9, 0.84, 0.74))
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size = Vector2(520, 0)
		overlay_vbox.add_child(bl)
	for b in buttons:
		var btn := Button.new()
		btn.text = b["text"]
		_style_button(btn, 24)
		btn.pressed.connect(b["cb"])
		overlay_vbox.add_child(btn)
	overlay_root.visible = true

func _update_menu_labels() -> void:
	if settings_btn_sound != null:
		settings_btn_sound.text = "الصوت: " + ("تشغيل" if sound_on else "إيقاف")
	if settings_btn_shadows != null:
		settings_btn_shadows.text = "الظلال: " + ("تشغيل" if shadows_on else "إيقاف")
	if settings_btn_quality != null:
		settings_btn_quality.text = "الجودة: " + ("عالية" if high_quality else "خفيفة")

func _enter_menu() -> void:
	state = "menu"
	menu_root.visible = true
	overlay_root.visible = false
	controls.enabled = false
	controls.reset_inputs()
	player.set_active(false)
	menu_cam.current = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _start_game() -> void:
	state = "playing"
	menu_root.visible = false
	overlay_root.visible = false
	controls.enabled = true
	controls.reset_inputs()
	controls.message = "نظّف المدينة من كتيبة العقارب — الكروزر المركّب يدعمك بالنار"
	controls.message_t = 5.0
	player.set_active(true)
	if not OS.has_feature("android") and not OS.has_feature("ios") and not OS.has_feature("headless"):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_pause_pressed() -> void:
	if state == "playing":
		_pause_game()
	elif state == "paused":
		_resume_game()

func _pause_game() -> void:
	if state != "playing":
		return
	state = "paused"
	player.active = false
	controls.enabled = false
	controls.reset_inputs()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_show_overlay("توقف مؤقت", "المعركة واقفة", "", [
		{"text": "كمّل اللعب", "cb": _resume_game},
		{"text": "إعادة من الأول", "cb": _restart},
		{"text": "القائمة الرئيسية", "cb": _to_menu},
	])

func _resume_game() -> void:
	if state != "paused":
		return
	state = "playing"
	overlay_root.visible = false
	player.active = true
	controls.enabled = true
	controls.reset_inputs()
	if not OS.has_feature("android") and not OS.has_feature("ios") and not OS.has_feature("headless"):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _restart() -> void:
	autostart = true
	get_tree().paused = false
	call_deferred("_reload")

func _to_menu() -> void:
	autostart = false
	get_tree().paused = false
	call_deferred("_reload")

func _reload() -> void:
	get_tree().reload_current_scene()

func _show_about() -> void:
	var txt := "قصة ومجموعات خيالية بالكامل — ما في أطراف أو أحداث حقيقية.\n\n"
	txt += "موديلات 3D مجانية: Mint.gg (CC0)، Grab3D (CC0)، بندقية من Vinish.Dev (CC BY 4.0).\n"
	txt += "تكسترات من ambientCG (CC0)، خط Noto Kufi Arabic (OFL).\n"
	txt += "الأصوات مولّدة داخل اللعبة.\n\n"
	txt += "اللعب: عصا يسار للحركة، اسحب يمين للنظر، زر نار، تصويب، تلقيم.\n"
	txt += "الهدف: القضاء على كتيبة العقارب كلها."
	_show_overlay("حول اللعبة", "", txt, [{"text": "رجوع", "cb": _hide_overlay}])

func _hide_overlay() -> void:
	overlay_root.visible = false

func _on_player_died() -> void:
	if state != "playing":
		return
	state = "lost"
	controls.enabled = false
	controls.reset_inputs()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_show_overlay("انتهت المعركة", "الجنود سقطوا — كتيبة العقارب سيطرت على المدينة", _stats_text(), [
		{"text": "حاول تاني", "cb": _restart},
		{"text": "القائمة الرئيسية", "cb": _to_menu},
	])

func _win_game() -> void:
	if state != "playing":
		return
	state = "won"
	player.active = false
	controls.enabled = false
	controls.reset_inputs()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	play_sfx("win", -1.0)
	_show_overlay("حررت المدينة!", "كتيبة العقارب انسحبت — مدينة الرمال صارت لكتيبة الصقور", _stats_text(), [
		{"text": "العب تاني", "cb": _restart},
		{"text": "القائمة الرئيسية", "cb": _to_menu},
	])

func _stats_text() -> String:
	var acc := 0.0
	if shots_fired > 0:
		acc = float(shots_hit) / float(shots_fired) * 100.0
	var mins := int(elapsed) / 60
	var secs := int(elapsed) % 60
	return "القتلات: %d من %d\nالدقة: %d%%\nالوقت: %d:%02d" % [enemies_killed, enemies_total, int(round(acc)), mins, secs]

func _on_player_shot(hit_enemy: bool) -> void:
	shots_fired += 1
	if hit_enemy:
		shots_hit += 1
		controls.hitmarker_t = 0.22
	for e in enemies:
		if e != null and is_instance_valid(e) and e.alive:
			if player.global_position.distance_to(e.global_position) < 42.0:
				e.alert()

func on_enemy_killed(_enemy) -> void:
	enemies_killed += 1
	if enemies_killed >= enemies_total:
		call_deferred("_win_game")

func on_player_hurt(_amount: float) -> void:
	controls.damage_t = 1.0
	shake_camera(0.08)
	play_sfx("hurt", -6.0, randf_range(0.9, 1.1))

func shake_camera(amount: float) -> void:
	shake_amount = maxf(shake_amount, amount)

func play_sfx(name: String, vol_db := -6.0, pitch := 1.0) -> void:
	if not sound_on or sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = null
	for i in range(sfx_players.size()):
		var cand: AudioStreamPlayer = sfx_players[(sfx_idx + i) % sfx_players.size()]
		if not cand.playing:
			p = cand
			sfx_idx = (sfx_idx + i + 1) % sfx_players.size()
			break
	if p == null:
		p = sfx_players[sfx_idx % sfx_players.size()]
		sfx_idx = (sfx_idx + 1) % sfx_players.size()
	p.stream = audio.get_stream(name)
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()

func spawn_tracer(from: Vector3, to: Vector3, from_player: bool) -> void:
	var dist := from.distance_to(to)
	if dist < 0.3:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.018
	cm.bottom_radius = 0.018
	cm.height = 1.0
	cm.radial_segments = 5
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = models.glow_mat(Color(1.0, 0.82, 0.35) if from_player else Color(1.0, 0.42, 0.22), 3.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = (from + to) * 0.5
	var dir := (to - from).normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.97:
		up = Vector3.RIGHT
	mi.look_at(to, up)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	mi.scale = Vector3(1.0, dist, 1.0)
	_free_later(mi, 0.07)

func spawn_impact(pos: Vector3, normal: Vector3, on_enemy: bool) -> void:
	var p := CPUParticles3D.new()
	p.emitting = true
	p.one_shot = true
	p.amount = 7
	p.lifetime = 0.38
	p.explosiveness = 1.0
	var dirn := normal
	if dirn.length() < 0.01:
		dirn = Vector3.UP
	p.direction = dirn
	p.spread = 55.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, -4.0, 0)
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.14
	p.color = Color(0.78, 0.10, 0.08, 0.95) if on_enemy else Color(0.82, 0.70, 0.50, 0.8)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.16, 0.16)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = m
	p.mesh = qm
	p.position = pos
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	_free_later(p, 0.8)

func _free_later(n: Node, t: float) -> void:
	await get_tree().create_timer(t).timeout
	if is_instance_valid(n):
		n.queue_free()

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		sound_on = bool(cfg.get_value("game", "sound", true))
		shadows_on = bool(cfg.get_value("game", "shadows", true))
		high_quality = bool(cfg.get_value("game", "high", true))

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "sound", sound_on)
	cfg.set_value("game", "shadows", shadows_on)
	cfg.set_value("game", "high", high_quality)
	cfg.save("user://settings.cfg")

func _apply_quality() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), not sound_on)
	if world != null:
		world.apply_quality(shadows_on, high_quality)
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = 1.0 if high_quality else 0.75

func _toggle_sound() -> void:
	sound_on = not sound_on
	_apply_quality()
	_save_settings()
	_update_menu_labels()

func _toggle_shadows() -> void:
	shadows_on = not shadows_on
	_apply_quality()
	_save_settings()
	_update_menu_labels()

func _toggle_quality() -> void:
	high_quality = not high_quality
	_apply_quality()
	_save_settings()
	_update_menu_labels()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if state == "playing":
				_pause_game()
			elif state == "paused":
				_resume_game()

func _process(delta: float) -> void:
	shake_amount = maxf(shake_amount - delta * 1.8, 0.0)
	if state == "menu":
		menu_t += delta
		var ang := menu_t * 0.12
		menu_cam.global_position = Vector3(cos(ang) * 27.0, 10.0 + sin(menu_t * 0.21) * 1.4, sin(ang) * 27.0 + 8.0)
		menu_cam.look_at(Vector3(0, 2.2, 8.0), Vector3.UP)
	if state == "playing":
		elapsed += delta
	if controls != null and player != null:
		controls.health = player.health
		controls.max_health = player.max_health
		controls.ammo = player.mag
		controls.mag_size = player.mag_size
		controls.enemies_left = enemies_total - enemies_killed
		controls.total_enemies = enemies_total
		controls.reloading = player.reloading
		controls.reload_ratio = player.get_reload_ratio()
		controls.aim_offset = 1.0 if player.aiming else 0.0
