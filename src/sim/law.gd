class_name Law
extends Node
## Turns world events into crimes, crimes into reports, reports into a wanted
## level, and runs pursuit bookkeeping until the suspect escapes or is caught.
## Witnessing is not decided here: NPCs perceive crimes and decide to report.

## type -> [stars, severity]
const CRIMES := {
	"theft": [1, 1.0],
	"car_theft": [1, 1.5],
	"vandalism": [1, 0.5],
	"discharge": [2, 1.5],
	"assault": [2, 2.0],
	"murder": [3, 3.0],
	"assault_officer": [3, 3.0],
	"trespass": [1, 0.5],
	"looting": [1, 1.0],
	"arson": [2, 2.0],
}
const SEARCH_TIME := 9.0
const SEARCH_TIME_PER_STAR := 4.0

var persist_id := "law"
var wanted := 0
var suspect_id := ""
var last_known := Vector3.ZERO
var unseen_time := 0.0
var _reported := {}
## Crimes with ids below this were settled by a clear; late reports are ignored.
var _settled_below := 0
var _next_crime := 1


func _ready() -> void:
	Game.register(self)
	Events.noise.connect(_on_noise)
	Events.damaged.connect(_on_damaged)
	Events.died.connect(_on_died)
	Events.prop_broken.connect(_on_prop_broken)
	Events.crime_reported.connect(_on_reported)


## Records a crime. Returns the crime record for witnesses to perceive.
func commit(actor: Node, type: String, at: Vector3, victim_faction := "") -> Dictionary:
	if actor == null or not actor is Humanoid or _is_authority(actor):
		return {}
	var crime := {
		"id": _next_crime, "type": type, "actor": actor, "actor_id": actor.persist_id,
		"position": at, "stars": CRIMES[type][0], "severity": CRIMES[type][1],
		"victim_faction": victim_faction, "time": Game.sim_time,
	}
	_next_crime += 1
	Events.crime_committed.emit(crime)
	return crime


func _is_authority(actor: Node) -> bool:
	return actor.faction == "security"


func _on_noise(at: Vector3, _radius: float, kind: String, source: Node) -> void:
	if kind == "gunshot":
		commit(source, "discharge", at)


func _on_damaged(target: Node, _amount: float, source: Node, at: Vector3) -> void:
	if target is Humanoid and source != target and not target.dead:
		var type := "assault_officer" if target.faction == "security" else "assault"
		commit(source, type, at, target.faction)


func _on_died(entity: Node, killer: Node) -> void:
	if killer and entity is Humanoid:
		commit(killer, "murder", entity.global_position, entity.faction)


func _on_prop_broken(prop: Node, cause: Node) -> void:
	if prop.owner_faction != "":
		commit(cause, "vandalism", prop.global_position, prop.owner_faction)


## Only the player can be wanted. NPCs still witness and flee from crimes by
## other NPCs (a driver running someone over), but nobody is dispatched.
func _on_reported(_reporter: Node, crime: Dictionary) -> void:
	var actor: Node = crime["actor"]
	if actor != Game.player or actor.dead or crime["id"] < _settled_below:
		return
	suspect_id = crime["actor_id"]
	last_known = actor.global_position
	unseen_time = 0.0
	if _reported.has(crime["id"]):
		return
	_reported[crime["id"]] = true
	if crime["stars"] > wanted:
		_set_wanted(crime["stars"])
	for g in get_tree().get_nodes_in_group("security"):
		g.dispatch(last_known)


## Called by security NPCs each time they see the suspect.
func suspect_seen(pos: Vector3) -> void:
	last_known = pos
	unseen_time = 0.0


func suspect() -> Node:
	return Game.entity(suspect_id) if wanted > 0 else null


func _physics_process(delta: float) -> void:
	if wanted == 0:
		return
	unseen_time += delta
	if unseen_time > SEARCH_TIME + SEARCH_TIME_PER_STAR * wanted:
		_set_wanted(0)
		Events.toast.emit("You lost them")


func clear() -> void:
	_set_wanted(0)


func _set_wanted(level: int) -> void:
	wanted = level
	if level == 0:
		_reported.clear()
		_settled_below = _next_crime
		for g in get_tree().get_nodes_in_group("security"):
			g.stand_down()
	Events.wanted_changed.emit(level)


func save_state() -> Dictionary:
	return {"wanted": wanted, "suspect": suspect_id, "last_known": SaveSystem.arr(last_known), "unseen": unseen_time, "next_crime": _next_crime, "settled_below": _settled_below}


func load_state(d: Dictionary) -> void:
	suspect_id = d["suspect"]
	last_known = SaveSystem.v3(d["last_known"])
	unseen_time = d["unseen"]
	_next_crime = int(d["next_crime"])
	_settled_below = int(d["settled_below"])
	wanted = int(d["wanted"])


## Runs once every entity has loaded, so guards are not reset after dispatch.
func after_load() -> void:
	if wanted > 0:
		for g in get_tree().get_nodes_in_group("security"):
			g.dispatch(last_known)
