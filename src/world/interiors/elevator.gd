class_name Elevator
extends Node3D
## The call point in front of a generated building's elevator on one floor.
## Riding it (Verbs ride_up / ride_down) moves the rider to the next floor
## and has the building load that floor and unload the rest.

var building: InteriorBuilding
var level := 0
var interact_radius := 1.6


func _ready() -> void:
	add_to_group("interactable")


func interact_position() -> Vector3:
	return global_position


func verb_props(_actor: Humanoid) -> Dictionary:
	return {"name": "elevator", "elevator": true, "can_up": level < building.floor_count() - 1, "can_down": level > 0,
		"up_to": str(level + 2), "down_to": "lobby" if level == 1 else str(level)}


func ride(actor: Humanoid, step: int) -> void:
	building.ride(actor, level + step)
