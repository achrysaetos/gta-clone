class_name Law
extends Node
## Turns world events into crimes, crimes into reports, and reports into open
## cases, one per suspect (the player or any NPC). Runs pursuit bookkeeping
## until each suspect escapes or is caught. Witnessing is not decided here:
## NPCs perceive crimes and decide to report.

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
	"brawl": [1, 1.0],
}
## What hurting someone is, by how it was done (Humanoid.last_hit_kind).
const HARM := {"weapon": "assault", "melee": "brawl"}
const SEARCH_TIME := 9.0
const SEARCH_TIME_PER_STAR := 4.0

signal arrested(suspect: Humanoid, officer: Humanoid)

var persist_id := "law"
## suspect id -> {stars, last_known, unseen, reported: {crime id: true}}
var cases := {}
## suspect id -> crimes with ids below this were settled when that case
## closed; late reports of them are ignored.
var _settled_below := {}
var _next_crime := 1

## The player's wanted level (what the HUD shows).
var wanted: int:
	get:
		return stars(_player_id())


func _ready() -> void:
	Game.register(self)
	Events.noise.connect(_on_noise)
	Events.damaged.connect(_on_damaged)
	Events.died.connect(_on_died)
	Events.prop_broken.connect(_on_prop_broken)
	Events.crime_reported.connect(_on_reported)


func _player_id() -> String:
	return Game.player.persist_id if Game.player else ""


## Records a crime. Returns the crime record for witnesses to perceive.
func commit(actor: Node, type: String, at: Vector3, victim_faction := "") -> Dictionary:
	if actor == null or not actor is Humanoid or _is_authority(actor):
		return {}
	var crime := {
		"id": _next_crime, "type": type, "actor": actor, "actor_id": actor.persist_id,
		"position": at, "stars": CRIMES[type][0], "severity": CRIMES[type][1],
		"victim_faction": victim_faction, "time": Game.sim_time, "outfit": _outfit(actor),
	}
	_next_crime += 1
	Events.crime_committed.emit(crime)
	return crime


## What the suspect had on ("" for their own clothes): witnesses describe it.
func _outfit(actor: Node) -> String:
	return Game.world.economy.career.outfit_of(actor)


func _is_authority(actor: Node) -> bool:
	return actor.faction == "security"


func _on_noise(at: Vector3, _radius: float, kind: String, source: Node) -> void:
	if kind == "gunshot":
		commit(source, "discharge", at)


func _on_damaged(target: Node, _amount: float, source: Node, at: Vector3) -> void:
	if target is Humanoid and source != target and not target.dead:
		var type: String = "assault_officer" if target.faction == "security" else HARM[target.last_hit_kind]
		commit(source, type, at, target.faction)


func _on_died(entity: Node, killer: Node) -> void:
	if killer and entity is Humanoid:
		commit(killer, "murder", entity.global_position, entity.faction)


func _on_prop_broken(prop: Node, cause: Node) -> void:
	if prop.owner_faction != "":
		commit(cause, "vandalism", prop.global_position, prop.owner_faction)


## A report opens or raises the suspect's case and sends security after them.
func _on_reported(_reporter: Node, crime: Dictionary) -> void:
	var actor: Node = crime["actor"]
	var id: String = crime["actor_id"]
	if actor.dead or id == "" or crime["id"] < _settled_below.get(id, 0):
		return
	if not cases.has(id):
		cases[id] = {"stars": 0, "last_known": actor.global_position, "unseen": 0.0, "reported": {}, "outfit": crime.get("outfit", "")}
	var c: Dictionary = cases[id]
	c["last_known"] = actor.global_position
	c["unseen"] = 0.0
	if c["reported"].has(crime["id"]):
		return
	c["reported"][crime["id"]] = true
	if crime["stars"] > c["stars"]:
		c["stars"] = crime["stars"]
		if id == _player_id():
			Events.wanted_changed.emit(c["stars"])
	for g in get_tree().get_nodes_in_group("security"):
		g.dispatch(c["last_known"], id)


func has_case(id: String) -> bool:
	return cases.has(id)


func stars(id: String) -> int:
	return cases[id]["stars"] if cases.has(id) else 0


func last_known(id: String) -> Vector3:
	return cases[id]["last_known"] if cases.has(id) else Vector3.ZERO


## Open cases, most wanted first.
func suspects() -> Array:
	var ids := cases.keys()
	ids.sort_custom(func(a, b): return cases[a]["stars"] > cases[b]["stars"])
	return ids


## Called by security NPCs each time they see a suspect; an officer who sees
## them updates the description to what they wear now.
func suspect_seen(id: String, pos: Vector3, seen: Humanoid = null) -> void:
	if cases.has(id):
		cases[id]["last_known"] = pos
		cases[id]["unseen"] = 0.0
		if seen:
			cases[id]["outfit"] = _outfit(seen)


## Whether someone with an open case matches its description.
func recognizes(id: String, suspect: Humanoid) -> bool:
	return not cases.has(id) or cases[id]["outfit"] == _outfit(suspect)


func _physics_process(delta: float) -> void:
	for id in cases.keys():
		var c: Dictionary = cases[id]
		c["unseen"] += delta
		var suspect := Game.entity(id) as Humanoid
		# The player's case outlives a death until the respawn clears it.
		if suspect == null or suspect.dead and id != _player_id():
			close(id)
		elif c["unseen"] > SEARCH_TIME + SEARCH_TIME_PER_STAR * c["stars"]:
			close(id)
			if id == _player_id():
				Events.toast.emit("You lost them")


## An officer has the suspect in hand: the case closes by arrest.
func arrest(suspect: Humanoid, officer: Humanoid) -> void:
	close(suspect.persist_id)
	arrested.emit(suspect, officer)
	if suspect == Game.player:
		Events.player_busted.emit()


## Clears the player's case (after WASTED or BUSTED).
func clear() -> void:
	close(_player_id())


func close(id: String) -> void:
	var was := stars(id)
	cases.erase(id)
	_settled_below[id] = _next_crime
	for g in get_tree().get_nodes_in_group("security"):
		g.stand_down(id)
	if id == _player_id() and was > 0:
		Events.wanted_changed.emit(0)


func save_state() -> Dictionary:
	var out := {}
	for id in cases:
		var c: Dictionary = cases[id]
		out[id] = {"stars": c["stars"], "last_known": SaveSystem.arr(c["last_known"]), "unseen": c["unseen"], "reported": c["reported"].keys(), "outfit": c["outfit"]}
	return {"cases": out, "next_crime": _next_crime, "settled_below": _settled_below.duplicate()}


func load_state(d: Dictionary) -> void:
	cases.clear()
	for id in d["cases"]:
		var c: Dictionary = d["cases"][id]
		var reported := {}
		for crime_id in c["reported"]:
			reported[int(crime_id)] = true
		cases[id] = {"stars": int(c["stars"]), "last_known": SaveSystem.v3(c["last_known"]), "unseen": c["unseen"], "reported": reported, "outfit": c.get("outfit", "")}
	_next_crime = int(d["next_crime"])
	_settled_below.clear()
	for id in d["settled_below"]:
		_settled_below[id] = int(d["settled_below"][id])


## Runs once every entity has loaded, so guards are not reset after dispatch.
func after_load() -> void:
	for id in suspects():
		for g in get_tree().get_nodes_in_group("security"):
			g.dispatch(cases[id]["last_known"], id)
