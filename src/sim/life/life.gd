class_name Life
extends Node
## The neighborhood's social fabric: who is tied to whom (relationship rows),
## who is what kind of person (TRAITS), and what a death does to the people
## left behind. Seeded from the residents' schedules at world build; brains
## read it, events change it. See docs/tracks/life.md.

## kind -> seeded strength, grief (mood for a day when the other dies), and how
## many times a stranger's grievance the survivor holds against the killer.
const KINDS := {
	"partner": {"strength": 85.0, "grief": -70.0, "hate": 5.0},
	"family": {"strength": 70.0, "grief": -60.0, "hate": 4.0},
	"friend": {"strength": 45.0, "grief": -35.0, "hate": 2.5},
	"coworker": {"strength": 25.0, "grief": -15.0, "hate": 1.5},
	"rival": {"strength": -40.0, "grief": 10.0, "hate": 0.0},
}
## Kinds whose survivors may take revenge (hothead) and change their day.
const CLOSE := ["partner", "family", "friend"]
## Behavior each trait changes; brains read these keys (NpcBrain.trait_value).
const TRAITS := {
	"brave": {"confronts": true},
	"timid": {"flees_all": true, "report_time": 2.0},
	"greedy": {"steals_fed": true, "keeps_found": true, "mugs": true},
	"kind": {"returns_found": true},
	"gossip": {"chat_cooldown": 0.25, "chat_range": 2.0, "rumor_keep": 0.8},
	"hothead": {"brawls": true, "avenges": true},
	"lawful": {"reports_all": true},
}
const OPPOSED := [["brave", "timid"], ["greedy", "kind"], ["lawful", "greedy"]]
## A non-lawful resident keeps quiet about crimes by anyone tied this closely.
const LOYAL_AT := 40.0
## Regard lost per point of harm seen done to someone the witness is tied to,
## at full strength.
const HARM_SEEN := 1.0
const MOURN_DAYS := 1.0

var persist_id := "life"
## "a|b" (ids sorted) -> {kind, strength}
var relations := {}
## Deaths the neighborhood remembers: {who, name, killer, time}.
var deaths: Array = []
var storyteller: Storyteller
var _seeded := false


func _ready() -> void:
	Game.register(self)
	storyteller = Storyteller.new()
	storyteller.name = "Storyteller"
	add_child(storyteller)
	Events.died.connect(_on_died)
	Events.damaged.connect(_on_damaged)
	_seed.call_deferred()


static func key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


func relation(a: String, b: String) -> Dictionary:
	return relations.get(key(a, b), {})


func strength(a: String, b: String) -> float:
	return relation(a, b).get("strength", 0.0)


func relate(a: String, b: String, kind: String, value := NAN) -> void:
	relations[key(a, b)] = {"kind": kind, "strength": KINDS[kind]["strength"] if is_nan(value) else value}


## Moves a tie by `delta`, creating it as `kind` if there was none. A tie
## that sinks below zero turns rival.
func nudge(a: String, b: String, delta: float, kind := "friend") -> void:
	var r: Dictionary = relation(a, b)
	if r.is_empty():
		relate(a, b, kind, delta)
		return
	r["strength"] = clampf(r["strength"] + delta, -100.0, 100.0)
	if r["strength"] < 0.0:
		r["kind"] = "rival"


## Everyone `id` is tied to: [{id, kind, strength}], strongest first.
func ties(id: String) -> Array:
	var out := []
	for k: String in relations:
		var pair := k.split("|")
		if id in pair:
			out.append({"id": pair[1] if pair[0] == id else pair[0], "kind": relations[k]["kind"], "strength": relations[k]["strength"]})
	out.sort_custom(func(x, y): return x["strength"] > y["strength"])
	return out


static func residents(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("npc").filter(func(n): return n.has_node("Brain") and not n.get_node("Brain").schedule.is_empty())


static func _place_of(brain: NpcBrain, activity: String) -> String:
	for row in brain.schedule:
		if row["do"] == activity:
			return row["place"]
	return ""


## Ties from shared places, traits from a hash of id and seed. Deterministic,
## so a load rebuilds the same fabric before applying saved changes.
func _seed() -> void:
	if _seeded or not is_inside_tree():
		return
	_seeded = true
	var seed_value: int = Game.world.world_seed
	var people := residents(get_tree())
	people.sort_custom(func(x, y): return x.persist_id < y.persist_id)
	for p in people:
		assign_traits(p.get_node("Brain"), seed_value)
	var by := {"home": {}, "work": {}, "sit": {}}
	for p in people:
		for what in by:
			var place := _place_of(p.get_node("Brain"), what)
			if place != "":
				by[what][place] = by[what].get(place, []) + [p.persist_id]
	for place in by["sit"]:
		_tie_all(by["sit"][place], "friend")
	for place in by["work"]:
		_tie_all(by["work"][place], "coworker")
	for place in by["home"]:
		var ids: Array = by["home"][place]
		_tie_all(ids, "family")
		if ids.size() >= 2:
			relate(ids[0], ids[1], "partner")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var coworkers := relations.keys().filter(func(k): return relations[k]["kind"] == "coworker")
	coworkers.sort()
	if not coworkers.is_empty():
		var pair: PackedStringArray = coworkers[rng.randi() % coworkers.size()].split("|")
		relate(pair[0], pair[1], "rival")


## Later kinds overwrite earlier ones: home beats work beats bench.
func _tie_all(ids: Array, kind: String) -> void:
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			relate(ids[i], ids[j], kind)


static func assign_traits(brain: NpcBrain, seed_value: int) -> void:
	var names := TRAITS.keys()
	var h := hash(brain.body.persist_id + str(seed_value))
	var first: String = names[h % names.size()]
	brain.traits = [first]
	var second: String = names[(h / 7) % names.size()]
	if (h / 49) % 2 == 0 and second != first and not OPPOSED.any(func(p): return first in p and second in p):
		brain.traits.append(second)


func _brain(id: String) -> NpcBrain:
	var e := Game.entity(id)
	return e.get_node("Brain") if e and e.has_node("Brain") else null


## Seeing someone hurt a person you are tied to turns you against the attacker,
## and a resident attacker becomes your rival.
func _on_damaged(target: Node, amount: float, source: Node, _at: Vector3) -> void:
	if not (target is Humanoid and source is Humanoid) or source == target:
		return
	for t in ties(target.persist_id):
		if t["strength"] <= 0.0 or t["id"] == source.persist_id:
			continue
		var b := _brain(t["id"])
		if b == null or b.body.dead or not b.can_see_actor(source):
			continue
		b._hold_against(source.persist_id, amount * HARM_SEEN * t["strength"] / 100.0)
		b.add_mood("saw %s hurt" % target.display_name, -10.0, 1.0)
		if source.has_node("Brain") and source.persist_id != Game.player.persist_id:
			nudge(t["id"], source.persist_id, -amount, "rival")


## A death ripples: the dead are remembered, and everyone tied to them grieves,
## stays home for a day, and holds the killer to account by how close they were.
func _on_died(entity: Node, killer: Node) -> void:
	if not entity is Humanoid or not entity.has_node("Brain"):
		return
	var killer_id: String = killer.persist_id if killer is Humanoid and killer != entity else ""
	deaths.append({"who": entity.persist_id, "name": entity.display_name, "killer": killer_id, "time": snappedf(Game.sim_time, 0.1)})
	for t in ties(entity.persist_id):
		var b := _brain(t["id"])
		if b == null or b.body.dead:
			continue
		var row: Dictionary = KINDS[t["kind"]]
		b.add_mood("%s died" % entity.display_name, row["grief"], 24.0 * MOURN_DAYS)
		b.remember("death", entity.persist_id, entity.global_position, 3.0)
		b.memory[-1]["by"] = killer_id
		if t["kind"] in CLOSE:
			b.mourning_until = Game.sim_time + World.DAY_SECONDS * MOURN_DAYS
		if killer_id == "" or killer_id == t["id"]:
			continue
		b._hold_against(killer_id, b._cfg["standing_hit"] * Law.CRIMES["murder"][1] * row["hate"])
		if t["kind"] in ["partner", "family"] and b.trait_value("avenges", false):
			b.vendetta = killer_id
	storyteller.note_violence()


func save_state() -> Dictionary:
	return {"relations": relations.duplicate(true), "deaths": deaths.duplicate(true)}


func load_state(d: Dictionary) -> void:
	_seeded = true
	relations = d["relations"].duplicate(true)
	deaths = d.get("deaths", []).duplicate(true)
