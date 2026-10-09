class_name CarFx
## Vehicle effects built from code: flames, the explosion, the scorch mark
## and the siren wail.

const RATE := 22050

static var _siren: AudioStreamWAV
static var _scorch_tex: GradientTexture2D


## Two-tone wail: the pitch sweeps 550-1350 Hz twice per loop.
static func siren_stream() -> AudioStreamWAV:
	if _siren:
		return _siren
	var length := 4.0
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 950.0 - 400.0 * cos(t * TAU * 2.0 / length)
		phase = fmod(phase + TAU * f / RATE, TAU)
		var s := sin(phase)
		data.encode_s16(i * 2, int(clampf(s * 0.45 + signf(s) * 0.2, -1.0, 1.0) * 30000))
	_siren = AudioStreamWAV.new()
	_siren.format = AudioStreamWAV.FORMAT_16_BITS
	_siren.mix_rate = RATE
	_siren.data = data
	_siren.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_siren.loop_end = n
	return _siren


static func _additive(color_ramp: Gradient, radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 8
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.material = mat
	return m


static func _fire_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(0.9, 0.55, 0.15, 0.7))
	g.add_point(0.35, Color(0.85, 0.25, 0.04, 0.55))
	g.set_color(2, Color(0.3, 0.05, 0.01, 0.0))
	return g


static func flames(scale: float) -> Node3D:
	var root := Node3D.new()
	var f := CPUParticles3D.new()
	f.amount = int(70 * scale)
	f.lifetime = 0.9
	f.direction = Vector3.UP
	f.spread = 18.0
	f.initial_velocity_min = 1.2
	f.initial_velocity_max = 2.8
	f.gravity = Vector3(0, 1.8, 0)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	f.emission_box_extents = Vector3(0.6, 0.1, 0.5) * scale
	f.scale_amount_min = 1.2 * scale
	f.scale_amount_max = 2.6 * scale
	f.color_ramp = _fire_ramp()
	f.mesh = _additive(f.color_ramp, 0.13)
	root.add_child(f)
	var smoke := CPUParticles3D.new()
	smoke.amount = int(28 * scale)
	smoke.lifetime = 3.5
	smoke.direction = Vector3.UP
	smoke.spread = 10.0
	smoke.initial_velocity_min = 1.4
	smoke.initial_velocity_max = 2.4
	smoke.gravity = Vector3(0.4, 0.5, 0)
	smoke.scale_amount_min = 2.0 * scale
	smoke.scale_amount_max = 4.0 * scale
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	sm.radial_segments = 8
	sm.rings = 4
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.12, 0.11, 0.1, 0.4)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = smat
	smoke.mesh = sm
	smoke.position.y = 1.0
	root.add_child(smoke)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.18)
	light.light_energy = 3.0
	light.omni_range = 9.0 * scale
	light.position.y = 1.2
	root.add_child(light)
	var tw := light.create_tween().set_loops()
	tw.tween_property(light, "light_energy", 2.0, 0.12)
	tw.tween_property(light, "light_energy", 3.4, 0.16)
	return root


static func explosion(at: Vector3) -> void:
	var root: Node = Game.world
	if root == null:
		return
	var ball := CPUParticles3D.new()
	ball.one_shot = true
	ball.explosiveness = 0.95
	ball.amount = 60
	ball.lifetime = 0.9
	ball.direction = Vector3.UP
	ball.spread = 180.0
	ball.initial_velocity_min = 3.0
	ball.initial_velocity_max = 9.0
	ball.gravity = Vector3(0, 2.0, 0)
	ball.damping_min = 4.0
	ball.damping_max = 6.0
	ball.scale_amount_min = 3.0
	ball.scale_amount_max = 6.0
	ball.color_ramp = _fire_ramp()
	ball.mesh = _additive(ball.color_ramp, 0.25)
	root.add_child(ball)
	ball.global_position = at
	ball.emitting = true
	ball.finished.connect(ball.queue_free)
	Fx.burst(at, Vector3.UP, Color(0.12, 0.12, 0.13), 30, 12.0, 0.18, 1.6)
	Fx.burst(at, Vector3.UP, Color(1.0, 0.7, 0.3), 40, 16.0, 0.06, 0.8)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.25)
	l.light_energy = 14.0
	l.omni_range = 22.0
	root.add_child(l)
	l.global_position = at + Vector3.UP
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.7)
	tw.tween_callback(l.queue_free)
	Sfx.play_at("crash", at, 10.0, 0.45)
	Sfx.play_at("gunshot", at, 8.0, 0.35)


static func scorch() -> Decal:
	if _scorch_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.02, 0.02, 0.02, 0.92))
		g.add_point(0.55, Color(0.05, 0.04, 0.03, 0.6))
		g.set_color(2, Color(0.08, 0.07, 0.06, 0.0))
		_scorch_tex = GradientTexture2D.new()
		_scorch_tex.gradient = g
		_scorch_tex.fill = GradientTexture2D.FILL_RADIAL
		_scorch_tex.fill_from = Vector2(0.5, 0.5)
		_scorch_tex.fill_to = Vector2(1.0, 0.5)
		_scorch_tex.width = 128
		_scorch_tex.height = 128
	var d := Decal.new()
	d.size = Vector3(6.5, 3.0, 6.5)
	d.texture_albedo = _scorch_tex
	return d
