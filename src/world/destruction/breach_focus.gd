class_name BreachFocus
extends Node3D
## What the player's sledgehammer would hit: the breakable wall or door
## straight ahead. It joins the interactables so the breach verb shows up
## like any other; with nothing breakable ahead it offers nothing.

var interact_radius := 1.8
var _hit := {}


func _ready() -> void:
	add_to_group("interactable")


func _physics_process(_delta: float) -> void:
	var p: Humanoid = Game.player
	_hit = get_parent().facing(p) if p and not p.vehicle and not p.dead else {}
	if not _hit.is_empty():
		global_position = _hit["at"]


func interact_position() -> Vector3:
	return _hit["at"] if not _hit.is_empty() else Vector3(0, -1000, 0)


func verb_props(actor: Humanoid) -> Dictionary:
	if _hit.is_empty() or actor != Game.player:
		return {}
	return {"breachable": true, "name": _hit["material"], "owner_faction": _hit["owner"].owner_faction}
