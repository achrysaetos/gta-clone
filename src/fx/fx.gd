class_name Fx
## Short-lived visual effects. Every effect frees itself.


static func _root() -> Node:
	return Game.world


static func tracer(from: Vector3, to: Vector3) -> void:
	var root := _root()
	if root == null:
		return
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.08)
	tw.tween_callback(mi.queue_free)


static func flash(pos: Vector3, color := Color(1.0, 0.75, 0.4), energy := 4.0, life := 0.06) -> void:
	var root := _root()
	if root == null:
		return
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = 5.0
	root.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, life)
	tw.tween_callback(l.queue_free)


static func burst(pos: Vector3, normal: Vector3, color: Color, amount := 10, speed := 4.0, size := 0.06, life := 0.5, gravity := 9.8) -> void:
	var root := _root()
	if root == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.direction = normal if normal.length() > 0.1 else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -gravity, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = color.v > 0.8
	mat.emission = color
	box.material = mat
	p.mesh = box
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


static func impact(pos: Vector3, normal: Vector3, flesh: bool) -> void:
	if flesh:
		burst(pos, normal, Color(0.55, 0.06, 0.05), 12, 3.0, 0.07, 0.45)
	else:
		burst(pos, normal, Color(1.0, 0.8, 0.45), 8, 6.0, 0.04, 0.25)
		burst(pos, normal, Color(0.55, 0.53, 0.5), 6, 2.0, 0.09, 0.6)


static func shake(amount: float) -> void:
	var cam = Game.world.camera if Game.world else null
	if cam:
		cam.shake(amount)
