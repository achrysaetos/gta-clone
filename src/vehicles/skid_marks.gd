class_name SkidMarks
extends Node3D
## Tire marks laid while a car slides: one pooled ring of decals per world.
## A mark holds for HOLD seconds, fades over FADE, and the oldest is reused
## once all POOL are down, so marks never add up past a fixed cost.

const POOL := 96
const HOLD := 6.0
const FADE := 4.0
## Distance a wheel travels between marks; each mark spans that stretch.
const STEP := 0.45
const WIDTH := 0.24
const DARK := Color(0.03, 0.03, 0.03, 0.8)

static var _texture: GradientTexture2D

var _decals: Array[Decal] = []
var _born: PackedFloat32Array = []
var _next := 0


## The world's skid marks, created on first use.
static func of(world: Node) -> SkidMarks:
	var marks := world.get_node_or_null("SkidMarks") as SkidMarks
	if marks == null:
		marks = SkidMarks.new()
		marks.name = "SkidMarks"
		world.add_child(marks)
	return marks


## A mark on the ground from `from` to `to` (a wheel's contact points).
func lay(from: Vector3, to: Vector3) -> void:
	var span := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if span.length() < 0.05:
		return
	var d: Decal
	if _decals.size() < POOL:
		d = Decal.new()
		d.texture_albedo = _tex()
		add_child(d)
		_decals.append(d)
		_born.append(0.0)
	d = _decals[_next]
	_born[_next] = Game.sim_time
	_next = (_next + 1) % POOL
	d.size = Vector3(WIDTH, 0.4, span.length() + 0.08)
	d.global_transform = Transform3D(Basis.looking_at(span.normalized()), (from + to) / 2.0)
	d.modulate = DARK
	d.visible = true


## Marks still showing.
func showing() -> int:
	return _decals.filter(func(d): return d.visible).size()


func _process(_delta: float) -> void:
	var now := Game.sim_time
	for i in _decals.size():
		var d := _decals[i]
		if not d.visible:
			continue
		var age := now - _born[i] - HOLD
		if age <= 0.0:
			continue
		var a := DARK.a * (1.0 - age / FADE)
		d.visible = a > 0.0
		d.modulate.a = maxf(a, 0.0)


static func _tex() -> GradientTexture2D:
	if _texture == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		_texture = GradientTexture2D.new()
		_texture.gradient = g
		_texture.width = 32
		_texture.height = 4
	return _texture
