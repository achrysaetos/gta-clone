class_name Factions
extends Node
## Who belongs where, how each faction regards each actor, and who owns what.
## Standing is per faction per actor id; below HOSTILE the faction refuses
## service, locks its doors and treats the actor as a threat.

const HOSTILE := -40.0
## Members of these factions judge people personally (NpcBrain.opinions) and
## learn about crimes only by seeing them or hearing about them.
const INDIVIDUAL := ["civilian"]

var persist_id := "factions"
## faction -> {actor_id: standing}
var standing := {}
## owned entity persist_id -> owner id (faction name or actor id)
var owners := {}


func _ready() -> void:
	Game.register(self)


func get_standing(faction: String, actor_id: String) -> float:
	return standing.get(faction, {}).get(actor_id, 0.0)


func adjust(faction: String, actor_id: String, delta: float) -> void:
	if faction == "":
		return
	if not standing.has(faction):
		standing[faction] = {}
	standing[faction][actor_id] = clampf(get_standing(faction, actor_id) + delta, -100.0, 100.0)


func is_hostile(faction: String, actor_id: String) -> bool:
	return get_standing(faction, actor_id) <= HOSTILE


func owner_of(entity: Node) -> String:
	return owners.get(entity.persist_id, entity.owner_faction)


func transfer(entity: Node, new_owner: String) -> void:
	owners[entity.persist_id] = new_owner


func save_state() -> Dictionary:
	return {"standing": standing.duplicate(true), "owners": owners.duplicate()}


func load_state(d: Dictionary) -> void:
	standing = d["standing"].duplicate(true)
	owners = d["owners"].duplicate()
