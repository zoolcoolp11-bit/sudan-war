extends Control
# In-game HUD + touch controls, all drawn in code (no textures).

signal pause_pressed

const JOY_R := 88.0

var enabled := false
var font = null
var move := Vector2.ZERO
var look_delta := Vector2.ZERO
var fire_held := false
var aim_held := false
var reload_pressed := false
var health := 100.0
var max_health := 100.0
var ammo := 30
var mag_size := 30
var enemies_left := 10
var total_enemies := 10
var hitmarker_t := 0.0
var damage_t := 0.0
var reload_ratio := 0.0
var reloading := false
var message := ""
var message_t := 0.0
var aim_offset := 0.0

var joy_index := -1
var joy_base := Vector2.ZERO
var joy_vec := Vector2.ZERO
var look_index := -1
var look_last := Vector2.ZERO
var roles := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists("res://fonts/DroidKufi-Arabic.ttf"):
		font = load("res://fonts/DroidKufi-Arabic.ttf")
	if font == null:
		font = ThemeDB.fallback_font

func reset_inputs() -> void:
	move = Vector2.ZERO
	look_delta = Vector2.ZERO
	fire_held = false
	aim_held = false
	reload_pressed = false
	joy_index = -1
	look_index = -1
	joy_vec = Vector2.ZERO
	roles.clear()

func _btn_positions() -> Dictionary:
	var s := size
	if s.x < 50.0 or s.y < 50.0:
		s = get_viewport_rect().size
	return {
		"fire": Vector2(s.x - 128.0, s.y - 140.0),
		"aim": Vector2(s.x - 300.0, s.y - 96.0),
		"reload": Vector2(s.x - 118.0, s.y - 330.0),
		"pause": Vector2(s.x - 52.0, 52.0),
	}

func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)

func _press(index: int, pos: Vector2) -> void:
	var s := size
	if s.x < 50.0 or s.y < 50.0:
		s = get_viewport_rect().size
	var b := _btn_positions()
	if pos.distance_to(b["fire"]) <= 100.0:
		roles[index] = "fire"
		fire_held = true
		return
	if pos.distance_to(b["aim"]) <= 70.0:
		roles[index] = "aim"
		aim_held = true
		return
	if pos.distance_to(b["reload"]) <= 62.0:
		roles[index] = "reload"
		reload_pressed = true
		return
	if pos.distance_to(b["pause"]) <= 46.0:
		pause_pressed.emit()
		return
	if pos.x < s.x * 0.46 and pos.y > s.y * 0.30:
		roles[index] = "joy"
		joy_index = index
		joy_base = pos
		joy_vec = Vector2.ZERO
		move = Vector2.ZERO
	else:
		roles[index] = "look"
		look_index = index
		look_last = pos

func _release(index: int) -> void:
	var role: String = roles.get(index, "")
	if role == "fire":
		fire_held = false
	elif role == "aim":
		aim_held = false
	elif role == "joy":
		joy_index = -1
		joy_vec = Vector2.ZERO
		move = Vector2.ZERO
	elif role == "look":
		look_index = -1
	roles.erase(index)

func _drag(index: int, pos: Vector2) -> void:
	var role: String = roles.get(index, "")
	if role == "joy":
		var d := pos - joy_base
		if d.length() > JOY_R:
			d = d.normalized() * JOY_R
		joy_vec = d / JOY_R
		move = joy_vec
	elif role == "look":
		look_delta += pos - look_last
		look_last = pos

func _process(delta: float) -> void:
	if hitmarker_t > 0.0:
		hitmarker_t -= delta
	if damage_t > 0.0:
		damage_t -= delta
	if message_t > 0.0:
		message_t -= delta
	queue_redraw()

func _screen() -> Vector2:
	var s := size
	if s.x < 50.0 or s.y < 50.0:
		s = get_viewport_rect().size
	return s

func _draw() -> void:
	if not enabled:
		return
	var s := _screen()
	var w := s.x
	var h := s.y
	if damage_t > 0.0:
		var a: float = clampf(damage_t * 1.6, 0.0, 0.55)
		var rc := Color(0.85, 0.05, 0.04, a)
		draw_rect(Rect2(0, 0, w, 34), rc)
		draw_rect(Rect2(0, h - 34, w, 34), rc)
		draw_rect(Rect2(0, 0, 34, h), rc)
		draw_rect(Rect2(w - 34, 0, 34, h), rc)
	if font != null:
		var col := Color(1, 1, 1, 0.85)
		var gap := 7.0 + aim_offset * 8.0 + (10.0 if move.length() > 0.2 else 0.0)
		var cl := 9.0
		var cx := w * 0.5
		var cy := h * 0.5
		for off in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var p1: Vector2 = Vector2(cx, cy) + (off as Vector2) * gap
			var p2: Vector2 = Vector2(cx, cy) + (off as Vector2) * (gap + cl)
			draw_line(p1, p2, Color(0, 0, 0, 0.55), 4.0)
			draw_line(p1, p2, col, 2.0)
		draw_circle(Vector2(cx, cy), 2.2, Color(1, 1, 1, 0.9))
	if hitmarker_t > 0.0:
		var ha: float = clampf(hitmarker_t / 0.22, 0.0, 1.0)
		var hc := Color(1.0, 0.25, 0.2, ha)
		var c := Vector2(w * 0.5, h * 0.5)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + (d as Vector2) * 8.0, c + (d as Vector2) * 20.0, Color(0, 0, 0, ha * 0.6), 5.0)
			draw_line(c + (d as Vector2) * 8.0, c + (d as Vector2) * 20.0, hc, 3.0)
	draw_rect(Rect2(20, 20, 316, 72), Color(0.04, 0.03, 0.03, 0.55))
	draw_rect(Rect2(20, 20, 4, 72), Color(0.16, 0.62, 0.50, 0.9))
	if font != null:
		draw_string(font, Vector2(34, 45), "كتيبة الصقور", HORIZONTAL_ALIGNMENT_LEFT, 280, 20, Color(0.85, 0.95, 0.9))
	var hp_ratio: float = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	draw_rect(Rect2(34, 56, 286, 16), Color(0.12, 0.10, 0.09, 0.95))
	var hp_col := Color(0.22, 0.78, 0.42) if hp_ratio > 0.5 else (Color(0.95, 0.68, 0.18) if hp_ratio > 0.25 else Color(0.9, 0.18, 0.14))
	draw_rect(Rect2(36, 58, 282 * hp_ratio, 12), hp_col)
	if font != null:
		draw_string(font, Vector2(34, 96), "كتيبة العقارب: %d / %d" % [enemies_left, total_enemies], HORIZONTAL_ALIGNMENT_LEFT, 300, 18, Color(1.0, 0.82, 0.62))
	var b := _btn_positions()
	var pc: Vector2 = b["pause"]
	draw_circle(pc, 28.0, Color(0.05, 0.04, 0.04, 0.55))
	draw_rect(Rect2(pc.x - 9, pc.y - 10, 6, 20), Color(1, 1, 1, 0.85))
	draw_rect(Rect2(pc.x + 3, pc.y - 10, 6, 20), Color(1, 1, 1, 0.85))
	if font != null:
		var ammo_col := Color(1.0, 0.92, 0.78) if ammo > 5 else Color(1.0, 0.35, 0.28)
		draw_string(font, Vector2(w - 220, 56), "%d / %d" % [ammo, mag_size], HORIZONTAL_ALIGNMENT_RIGHT, 150, 34, ammo_col)
		draw_string(font, Vector2(w - 220, 82), "الذخيرة", HORIZONTAL_ALIGNMENT_RIGHT, 150, 17, Color(1, 0.9, 0.8, 0.75))
		if reloading:
			draw_rect(Rect2(w - 230, 94, 160, 10), Color(0, 0, 0, 0.5))
			draw_rect(Rect2(w - 230, 94, 160 * reload_ratio, 10), Color(1.0, 0.72, 0.3))
			draw_string(font, Vector2(w - 230, 124), "تلقيم...", HORIZONTAL_ALIGNMENT_RIGHT, 160, 17, Color(1.0, 0.8, 0.5))
	if joy_index != -1 or enabled:
		var jb := joy_base
		if jb == Vector2.ZERO:
			jb = Vector2(175, h - 175)
		draw_circle(jb, JOY_R, Color(0.05, 0.04, 0.04, 0.28))
		draw_arc(jb, JOY_R, 0.0, TAU, 40, Color(1, 1, 1, 0.35), 2.5)
		var kp := jb + joy_vec * JOY_R
		draw_circle(kp, 36.0, Color(1.0, 0.86, 0.62, 0.55))
		draw_arc(kp, 36.0, 0.0, TAU, 28, Color(1, 1, 1, 0.6), 2.0)
	var fp: Vector2 = b["fire"]
	draw_circle(fp, 76.0, Color(0.72, 0.14, 0.10, 0.72) if fire_held else Color(0.28, 0.07, 0.06, 0.55))
	draw_arc(fp, 76.0, 0.0, TAU, 44, Color(1.0, 0.72, 0.55, 0.85), 3.5)
	var ap: Vector2 = b["aim"]
	draw_circle(ap, 50.0, Color(0.15, 0.28, 0.26, 0.75) if aim_held else Color(0.07, 0.10, 0.10, 0.5))
	draw_arc(ap, 50.0, 0.0, TAU, 36, Color(1, 1, 1, 0.55), 2.5)
	var rp: Vector2 = b["reload"]
	draw_circle(rp, 44.0, Color(0.06, 0.05, 0.05, 0.5))
	draw_arc(rp, 44.0, 0.0, TAU, 32, Color(1, 0.85, 0.65, 0.6), 2.5)
	if font != null:
		_center_text(font, fp, "نار", 26, Color(1, 1, 1, 0.95))
		_center_text(font, ap, "تصويب", 18, Color(1, 1, 1, 0.9))
		_center_text(font, rp, "تلقيم", 18, Color(1, 0.92, 0.8, 0.9))
	if message_t > 0.0 and message != "" and font != null:
		var ma: float = clampf(message_t * 1.5, 0.0, 1.0)
		draw_rect(Rect2(w * 0.5 - 330, h * 0.20, 660, 52), Color(0.04, 0.03, 0.03, 0.62 * ma))
		draw_string(font, Vector2(w * 0.5 - 330, h * 0.20 + 35), message, HORIZONTAL_ALIGNMENT_CENTER, 660, 24, Color(1.0, 0.86, 0.62, ma))

func _center_text(f, center: Vector2, text: String, fs: int, color: Color) -> void:
	var ts: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
	draw_string(f, Vector2(center.x - ts.x * 0.5, center.y + ts.y * 0.3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
