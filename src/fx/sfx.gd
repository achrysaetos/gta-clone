extends Node
## Synthesized sound bank. Sounds are generated from code at startup so the
## project has no audio asset dependency; each entry is a recipe, not a file.

const RATE := 22050

var _streams := {}


func _ready() -> void:
	_streams["gunshot"] = _make(0.32, func(t, r): return (r.randf() * 2 - 1) * exp(-t * 22.0) * 0.9 + sin(t * 2 * PI * 90.0) * exp(-t * 14.0) * 0.6)
	_streams["impact"] = _make(0.12, func(t, r): return (r.randf() * 2 - 1) * exp(-t * 45.0) * 0.6)
	_streams["glass"] = _make(0.6, func(t, r): return ((r.randf() * 2 - 1) * 0.4 + sin(t * 2 * PI * (3200.0 + r.randf() * 2400.0)) * 0.5) * exp(-t * 7.0))
	_streams["crash"] = _make(0.5, func(t, r): return ((r.randf() * 2 - 1) * 0.8 + sin(t * 2 * PI * 55.0) * 0.5) * exp(-t * 9.0))
	_streams["pickup"] = _make(0.14, func(t, _r): return sin(t * 2 * PI * (660.0 + t * 3000.0)) * exp(-t * 18.0) * 0.5)
	_streams["cash"] = _make(0.25, func(t, _r): return (sin(t * 2 * PI * 1320.0) + sin(t * 2 * PI * 1980.0)) * 0.25 * exp(-t * 12.0))
	_streams["door"] = _make(0.3, func(t, r): return ((r.randf() * 2 - 1) * 0.2 + sin(t * 2 * PI * 120.0) * 0.4) * exp(-t * 10.0))
	_streams["hurt"] = _make(0.2, func(t, r): return (r.randf() * 2 - 1) * 0.3 * exp(-t * 20.0) + sin(t * 2 * PI * 220.0) * exp(-t * 15.0) * 0.4)
	_streams["click"] = _make(0.05, func(t, _r): return sin(t * 2 * PI * 2000.0) * exp(-t * 80.0) * 0.4)
	_streams["step"] = _make(0.09, func(t, r): return ((r.randf() * 2 - 1) * 0.5 + sin(t * 2 * PI * 85.0) * 0.6) * exp(-t * 60.0))
	_streams["alert"] = _make(0.5, func(t, _r): return (sin(t * 2 * PI * 880.0) * 0.3 + sin(t * 2 * PI * 1320.0) * 0.2) * (1.0 if fmod(t, 0.25) < 0.16 else 0.0) * exp(-t * 2.0))
	_streams["relief"] = _make(0.6, func(t, _r): return sin(t * 2 * PI * (520.0 - t * 300.0)) * 0.3 * exp(-t * 4.0))
	var lp := [0.0, 0.0]
	_streams["city"] = _make_loop(6.0, func(t, r):
		lp[0] = lp[0] * 0.995 + (r.randf() * 2 - 1) * 0.005
		lp[1] = lp[1] * 0.9 + (r.randf() * 2 - 1) * 0.1
		return lp[0] * 9.0 + lp[1] * 0.04 + sin(t * 2 * PI * 47.0) * 0.03 * (0.6 + 0.4 * sin(t * 1.3)))
	_streams["engine"] = _make_loop(1.0, func(t, r): return sin(t * 2 * PI * 50.0) * 0.35 + sin(t * 2 * PI * 100.0) * 0.2 + (r.randf() * 2 - 1) * 0.05)


func stream(name: String) -> AudioStream:
	return _streams[name]


## Non-positional sound (UI and stingers).
func play_ui(name: String, volume_db := -6.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _streams[name]
	p.volume_db = volume_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Fire-and-forget positional sound.
func play_at(name: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if Game.world == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.unit_size = 12.0
	p.max_distance = 80.0
	Game.world.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func _make(length: float, fn: Callable) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(length)
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := clampf(fn.call(float(i) / RATE, rng), -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


func _make_loop(length: float, fn: Callable) -> AudioStreamWAV:
	var w := _make(length, fn)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = int(length * RATE)
	return w
