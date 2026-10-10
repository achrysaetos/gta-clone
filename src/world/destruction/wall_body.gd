class_name WallBody
extends StaticBody3D
## Collision of breakable walls. Bullets and cars reach the wall owner
## (`walls`, a "wall_set" member) through it.

var walls: Node


func _init(owner_: Node = null) -> void:
	walls = owner_
	collision_layer = Layers.WORLD
	collision_mask = 0


func take_damage(amount: float, source: Node, at: Vector3, dir: Vector3) -> void:
	var d := Destruction.ensure()
	if d and d.is_inside_tree():
		d.shot(walls, at, amount, source, dir)


## A car hit this wall at `velocity` (call deferred: collision changes
## cannot happen inside the contact callback). A car that broke through
## keeps half its speed.
func rammed(car: RigidBody3D, velocity: Vector3) -> void:
	var d := Destruction.ensure()
	if d != null and d.is_inside_tree() and is_instance_valid(car) and d.ram(walls, car, velocity):
		car.linear_velocity = velocity * 0.5
