class_name Building
extends Node
## Keeps an interior readable from the overhead camera: while the followed
## actor is inside, the roof and every wall facing the camera are hidden.
## Visibility only; collision is untouched.

var interior: AABB
var roof: Node3D
## Each entry: {"normal": outward Vector3, "nodes": Array[Node3D]}
var sides: Array = []


func add_side(normal: Vector3, nodes: Array) -> void:
	sides.append({"normal": normal, "nodes": nodes})


func _process(_delta: float) -> void:
	var p: Node3D = Game.player
	if p == null or roof == null:
		return
	var inside := interior.has_point(p.global_position + Vector3.UP * 0.5)
	roof.visible = not inside
	var to_cam: Vector3 = Game.world.camera.global_basis.z
	to_cam.y = 0
	to_cam = to_cam.normalized()
	for side in sides:
		var show: bool = not inside or side["normal"].dot(to_cam) < 0.2
		for n in side["nodes"]:
			n.visible = show
