extends SceneTree
# Generates the app icons at build time (no binary files in the repo).

func _init() -> void:
	_make(192, "res://icon_192.png")
	_make(432, "res://icon_432.png")
	_make(432, "res://icon_432_bg.png")
	quit()

func _make(size: int, path: String) -> void:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var t := float(y) / float(size)
			var u := float(x) / float(size)
			var c := _sky(t)
			var dx := u - 0.62
			var dy := t - 0.40
			var d := sqrt(dx * dx + dy * dy)
			if d < 0.17:
				c = c.lerp(Color(1.0, 0.82, 0.42), clampf((0.17 - d) / 0.04, 0.0, 1.0) * 0.9)
			var dune1 := 0.66 + sin(u * TAU * 2.2 + 0.5) * 0.045 - u * 0.05
			if t > dune1:
				c = Color(0.34, 0.22, 0.14)
			var dune2 := 0.78 + sin(u * TAU * 1.7 + 2.0) * 0.035
			if t > dune2:
				c = Color(0.19, 0.12, 0.08)
			if u > 0.44 and u < 0.86 and t > 0.62 and t < 0.72:
				c = Color(0.07, 0.05, 0.04)
			if u > 0.54 and u < 0.70 and t > 0.55 and t < 0.63:
				c = Color(0.07, 0.05, 0.04)
			if u > 0.66 and u < 0.78 and t > 0.565 and t < 0.585:
				c = Color(0.07, 0.05, 0.04)
			if absf(u - 0.20) < 0.012 and t > 0.50 and t < 0.74:
				c = Color(0.08, 0.05, 0.04)
			var vx := u - 0.5
			var vy := t - 0.5
			var vig := clampf(1.0 - (vx * vx + vy * vy) * 2.2, 0.35, 1.0)
			c = Color(c.r * vig, c.g * vig, c.b * vig)
			img.set_pixel(x, y, c)
	img.save_png(path)
	print("icon saved: ", path)

func _sky(t: float) -> Color:
	if t < 0.62:
		var k := t / 0.62
		return Color(0.10 + 0.86 * k, 0.07 + 0.40 * k, 0.14 + 0.08 * k)
	var k2 := (t - 0.62) / 0.38
	return Color(0.96 - 0.40 * k2, 0.47 - 0.13 * k2, 0.22 - 0.04 * k2)
