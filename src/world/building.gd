class_name Building
extends Node
## Hides a building's roof while the followed actor is inside, so interiors
## stay readable from the overhead camera.

var interior: AABB
var roof: Node3D


func _process(_delta: float) -> void:
	var p: Node3D = Game.player
	if p == null or roof == null:
		return
	roof.visible = not interior.has_point(p.global_position + Vector3.UP * 0.5)
