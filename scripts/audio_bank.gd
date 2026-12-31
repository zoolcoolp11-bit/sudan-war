extends RefCounted
# Synthesizes every sound in the game at runtime (no external audio files).

var _cache := {}

func _pack(samples: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var n := samples.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var v: float = clampf(samples[i], -1.0, 1.0)
		bytes.encode_s16(i * 2, int(round(v * 30000.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav

func get_stream(name: String) -> AudioStreamWAV:
	if _cache.has(name):
		return _cache[name]
	var s: AudioStreamWAV
	match name:
		"shot": s = _shot(0.20, 118.0, 1.0)
		"enemy_shot": s = _shot(0.26, 82.0, 0.72)
		"turret": s = _shot(0.15, 96.0, 1.15)
		"hit": s = _hit()
		"kill": s = _kill()
		"reload": s = _reload()
		"empty": s = _click(0.045, 1900.0)
		"hurt": s = _hurt()
		"win": s = _win()
		"lose": s = _lose()
		"wind": s = _wind()
		"groove": s = _groove()
		_:
			s = _click(0.05, 900.0)
	_cache[name] = s
	return s

func _shot(dur: float, thump: float, gain: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(thump * 31.0)
	var lp := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var env := exp(-t * 26.0)
		var x := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.45 + x * 0.55
		var th := sin(TAU * thump * t * (1.0 - t * 1.2)) * exp(-t * 16.0)
		var crack := x * exp(-t * 90.0) * 0.7
		out[i] = (lp * env * 0.75 + th * 0.65 + crack) * gain
	return _pack(out, rate, false)

func _hit() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.09)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(rate)
		out[i] = (sin(TAU * 1450.0 * t) * 0.5 + sin(TAU * 2200.0 * t) * 0.25) * exp(-t * 45.0)
	return _pack(out, rate, false)

func _kill() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.38)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(rate)
		var low := sin(TAU * 74.0 * t * (1.0 - t * 0.8)) * exp(-t * 10.0)
		var tone := sin(TAU * (520.0 + t * 1300.0) * t) * exp(-t * 8.0) * 0.35
		out[i] = low * 0.8 + tone
	return _pack(out, rate, false)

func _click(dur: float, freq: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in n:
		var t := float(i) / float(rate)
		var x := rng.randf_range(-1.0, 1.0)
		out[i] = (sin(TAU * freq * t) * 0.4 + x * 0.4) * exp(-t * 70.0)
	return _pack(out, rate, false)

func _reload() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.62)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in n:
		var t := float(i) / float(rate)
		var v := 0.0
		if t < 0.12:
			v += (sin(TAU * 900.0 * t) * 0.35 + rng.randf_range(-1.0, 1.0) * 0.35) * exp(-t * 50.0)
		var t2 := t - 0.34
		if t2 > 0.0 and t2 < 0.14:
			v += (sin(TAU * 620.0 * t2) * 0.4 + rng.randf_range(-1.0, 1.0) * 0.45) * exp(-t2 * 45.0)
		out[i] = v
	return _pack(out, rate, false)

func _hurt() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.25)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(rate)
		out[i] = sin(TAU * 110.0 * t * (1.0 - t * 2.0)) * exp(-t * 15.0) * 0.8
	return _pack(out, rate, false)

func _tone_seq(notes: Array, dur_each: float, gain := 0.45) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur_each * float(notes.size()))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(rate)
		var idx := int(t / dur_each)
		if idx >= notes.size():
			idx = notes.size() - 1
		var local := t - float(idx) * dur_each
		var f := float(notes[idx])
		var env := exp(-local * 3.5)
		out[i] = (sin(TAU * f * local) * 0.6 + sin(TAU * f * 2.0 * local) * 0.2) * env * gain
	return _pack(out, rate, false)

func _win() -> AudioStreamWAV:
	return _tone_seq([392.0, 523.25, 659.25, 783.99, 1046.5], 0.19, 0.5)

func _lose() -> AudioStreamWAV:
	return _tone_seq([392.0, 329.63, 261.63, 196.0], 0.28, 0.45)

func _wind() -> AudioStreamWAV:
	var rate := 8000
	var dur := 3.0
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var comps: Array = []
	for k in range(14, 46):
		comps.append([float(k) / dur, rng.randf_range(0.0, TAU), 1.0 / float(k)])
	for i in n:
		var t := float(i) / float(rate)
		var v := 0.0
		for c in comps:
			v += sin(TAU * float(c[0]) * t + float(c[1])) * float(c[2])
		out[i] = v * 0.5
	return _pack(out, rate, true)

func _groove() -> AudioStreamWAV:
	var rate := 8000
	var dur := 4.0
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var hits := [0.0, 0.5, 1.0, 1.25, 1.75, 2.0, 2.5, 3.0, 3.25, 3.75]
	for i in n:
		var t := float(i) / float(rate)
		var v := 0.0
		v += sin(TAU * 73.42 * t) * 0.16 + sin(TAU * 110.0 * t) * 0.07
		for h in hits:
			var dt := t - float(h)
			if dt >= 0.0 and dt < 0.22:
				var f := 88.0 if (int(float(h) * 4.0) % 4 == 0) else 132.0
				v += sin(TAU * f * dt * (1.0 - dt * 1.5)) * exp(-dt * 18.0) * 0.5
				v += rng.randf_range(-1.0, 1.0) * exp(-dt * 70.0) * 0.12
		out[i] = v
	return _pack(out, rate, true)
