class_name Fx
## Short-lived visual effects. Every effect frees itself.

## surface -> bursts, each [color, amount, speed, size, life, gravity].
## Flesh sprays and drips, metal throws fast sparks, stone sparks once and
## leaves a slow dust puff.
const SURFACES := {
	"flesh": [[Color(0.55, 0.05, 0.04), 14, 3.2, 0.07, 0.45, 9.8], [Color(0.32, 0.02, 0.02), 6, 1.2, 0.05, 0.7, 9.8]],
	"metal": [[Color(1.0, 0.86, 0.5), 16, 7.5, 0.035, 0.22, 14.0], [Color(1.0, 0.55, 0.2), 5, 3.0, 0.03, 0.35, 9.8]],
	"stone": [[Color(1.0, 0.8, 0.45), 4, 5.0, 0.03, 0.15, 9.8], [Color(0.62, 0.6, 0.56), 10, 1.4, 0.12, 0.9, 1.2]],
}
const MAX_DECALS := 24
const DECAL_LIFE := 30.0

static var _decals: Array[Decal] = []
static var _blood_texture: GradientTexture2D


static func _root() -> Node:
	return Game.world


static func _glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.cast_shadow = false
	return mat


## A bright streak along the bullet's path that fades in a few frames.
static func tracer(from: Vector3, to: Vector3) -> void:
	var root := _root()
	var length := from.distance_to(to)
	if root == null or length < 0.1:
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.025, 0.025, length)
	var mat := _glow(Color(1.0, 0.9, 0.6, 0.9))
	box.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.FORWARD), (from + to) / 2.0)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.07)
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


## The visible flame at the muzzle: an elongated glow pointing along the shot,
## plus the light flash.
static func muzzle(pos: Vector3, dir: Vector3) -> void:
	flash(pos)
	var root := _root()
	if root == null:
		return
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	sphere.radial_segments = 8
	sphere.rings = 4
	var mat := _glow(Color(1.0, 0.82, 0.45, 1.0))
	sphere.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.FORWARD) * Basis.from_scale(Vector3(1.0, 1.0, 2.6)), pos + dir.normalized() * 0.15)
	mi.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.3, 0.3, 0.8), 0.05)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.05)
	tw.tween_callback(mi.queue_free)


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
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = color.v > 0.8
	mat.emission = color
	box.material = mat
	p.mesh = box
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


## A bullet or blow landing on a surface: "flesh", "metal" or "stone".
static func impact(pos: Vector3, normal: Vector3, surface: String) -> void:
	for b in SURFACES[surface]:
		burst(pos, normal, b[0], b[1], b[2], b[3], b[4], b[5])
	if surface == "metal":
		flash(pos, Color(1.0, 0.8, 0.5), 1.5, 0.04)


## A blood stain on the ground under `at`, splashed along `dir`. The oldest
## stain goes once there are MAX_DECALS; each fades after DECAL_LIFE.
static func blood(at: Vector3, dir: Vector3) -> void:
	var root := _root() as Node3D
	if root == null:
		return
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, at + Vector3.DOWN * 3.0, Layers.WORLD | Layers.PROP)
	var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var d := Decal.new()
	var s := randf_range(0.55, 0.95)
	d.size = Vector3(s, 0.5, s * randf_range(1.0, 1.6))
	d.texture_albedo = _blood()
	d.modulate = Color(0.42, 0.02, 0.02, 0.0)
	d.add_to_group("blood_decal")
	root.add_child(d)
	var flat := Vector3(dir.x, 0, dir.z)
	d.global_position = hit.position + (flat.normalized() * s * 0.4 if flat.length() > 0.01 else Vector3.ZERO)
	d.rotation.y = atan2(-flat.x, -flat.z) if flat.length() > 0.01 else randf() * TAU
	var tw := d.create_tween()
	tw.tween_property(d, "modulate:a", 0.95, 0.15)
	tw.tween_interval(DECAL_LIFE)
	tw.tween_property(d, "modulate:a", 0.0, 2.0)
	tw.tween_callback(d.queue_free)
	_decals = _decals.filter(func(x): return is_instance_valid(x))
	_decals.append(d)
	while _decals.size() > MAX_DECALS:
		_decals.pop_front().queue_free()


static func _blood() -> GradientTexture2D:
	if _blood_texture == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 0.7, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
		_blood_texture = GradientTexture2D.new()
		_blood_texture.gradient = g
		_blood_texture.fill = GradientTexture2D.FILL_RADIAL
		_blood_texture.fill_from = Vector2(0.5, 0.5)
		_blood_texture.fill_to = Vector2(1.0, 0.5)
		_blood_texture.width = 64
		_blood_texture.height = 64
	return _blood_texture


static func shake(amount: float) -> void:
	var cam = Game.world.camera if Game.world else null
	if cam:
		cam.shake(amount)
