class_name Storyteller
extends Node
## Schedules neighborhood events by tension. Every game hour (a beat) quiet
## raises tension and violence lowers it; then, with probability tension/100,
## one EVENT row whose preconditions hold fires. Events only hand people
## errands or poke existing systems (Law via a swing, fire, death); nothing is
## scripted past that point. See docs/tracks/life.md.

const QUIET_RISE := 6.0
const VIOLENCE_DROP := 8.0
const START_TENSION := 20.0
const LOG_KEPT := 40
const PARK := Vector3(-14.5, 0.0, -27.5)
const PARK_RADIUS := 7.0
## How far an errand may send someone: the event happens near them or not at all.
const ERRAND_REACH := 30.0
const MUG_REACH := 15.0
const FIRE_CLEARANCE := 25.0
## Rows: min_tension, intensity spent when fired, cooldown in game hours,
## violent, and methods _pre_<id>, _run_<id>, _done_<id>.
const EVENTS := {
	"street_performer": {"min_tension": 0.0, "intensity": 5.0, "cooldown": 10.0, "violent": false, "weight": 3.0},
	"lost_wallet": {"min_tension": 0.0, "intensity": 5.0, "cooldown": 16.0, "violent": false, "weight": 2.0},
	"protest": {"min_tension": 20.0, "intensity": 10.0, "cooldown": 48.0, "violent": false, "weight": 1.5},
	"domestic_argument": {"min_tension": 25.0, "intensity": 15.0, "cooldown": 24.0, "violent": false, "weight": 2.0},
	"mugging": {"min_tension": 40.0, "intensity": 30.0, "cooldown": 24.0, "violent": true, "weight": 2.0},
	"house_fire": {"min_tension": 45.0, "intensity": 30.0, "cooldown": 48.0, "violent": true, "weight": 1.0},
	"old_age": {"min_tension": 30.0, "intensity": 25.0, "cooldown": 168.0, "violent": false, "weight": 0.5},
}
const LINES := {
	"perform": ["~ la la laaa ~", "~ strum strum ~", "This one's for the neighborhood!"],
	"protest": ["Fix our streets!", "What do we want? Safe streets!", "No more crime!"],
	"argue": ["You never listen!", "Don't start with me!", "I'm sick of this!"],
	"wallet": ["Where's my wallet?!"],
	"returned": ["You dropped this.", "Here, this is yours."],
}

var persist_id := "storyteller"
var tension := START_TENSION
## Fired events, oldest first: {id, beat, hour, tension_before, tension_after, who, data}.
var log: Array = []
## Per beat: {beat, start, drifted (before any event), tension (after), fired, violence}. Not saved.
var history: Array = []
## The test runner keeps the neighborhood scripted; a test wakes it.
var awake := true
var _beat := -1
var _violence := 0
var _last_fired := {}
var _rng := RandomNumberGenerator.new()
## actor id -> crimes committed since the world was built (event checks).
var _crimes := {}


func _ready() -> void:
	Game.register(self)
	_rng.seed = Game.world.world_seed ^ 0x5eed
	var runner: Script = get_tree().get_script()
	awake = runner == null or runner.resource_path != "res://tests/run.gd"
	Events.crime_committed.connect(_on_crime)


func _on_crime(c: Dictionary) -> void:
	_crimes[c["actor_id"]] = _crimes.get(c["actor_id"], 0) + 1
	if c["type"] in NpcBrain.VIOLENT:
		note_violence()


static func hour_seconds() -> float:
	return World.DAY_SECONDS / 24.0


func note_violence() -> void:
	_violence += 1


func _physics_process(_delta: float) -> void:
	var b := int(Game.sim_time / hour_seconds())
	if _beat < 0:
		_beat = b
		return
	if b <= _beat:
		return
	var hours := mini(b - _beat, 24)
	_beat = b
	if not awake:
		_violence = 0
		return
	beat(hours)


## One beat covering `hours` game hours since the last.
func beat(hours := 1) -> void:
	var fired := ""
	var start := tension
	if _violence == 0:
		tension += QUIET_RISE * hours
	else:
		tension -= VIOLENCE_DROP * _violence
	tension = clampf(tension, 0.0, 100.0)
	var drifted := tension
	var violence := _violence
	_violence = 0
	if _rng.randf() * 100.0 < tension:
		fired = _fire_one()
	history.append({"beat": _beat, "start": start, "drifted": drifted, "tension": tension, "fired": fired, "violence": violence})
	if history.size() > 400:
		history.pop_front()


func _eligible() -> Array:
	var out := []
	for id in EVENTS:
		var row: Dictionary = EVENTS[id]
		if row["min_tension"] > tension:
			continue
		if _last_fired.has(id) and _beat - _last_fired[id] < row["cooldown"]:
			continue
		var ctx: Variant = call("_pre_" + id)
		if ctx != null:
			out.append([id, ctx])
	return out


func _fire_one() -> String:
	var options := _eligible()
	if options.is_empty():
		return ""
	var total := 0.0
	for o in options:
		total += EVENTS[o[0]]["weight"]
	var pick := _rng.randf() * total
	var chosen: Array = options[-1]
	for o in options:
		pick -= EVENTS[o[0]]["weight"]
		if pick <= 0.0:
			chosen = o
			break
	return fire(chosen[0], chosen[1])


## Runs event `id` with the context its precondition found. Returns the id.
func fire(id: String, ctx: Dictionary) -> String:
	var before := tension
	var data: Dictionary = call("_run_" + id, ctx)
	tension = clampf(tension - EVENTS[id]["intensity"], 0.0, 100.0)
	_last_fired[id] = _beat
	var h: float = Game.world.hour()
	log.append({"id": id, "beat": _beat, "time": snappedf(Game.sim_time, 0.1), "hour": snappedf(h, 0.01), "tension_before": before,
		"tension_after": tension, "who": data.get("who", ""), "data": data})
	if log.size() > LOG_KEPT:
		log.pop_front()
	return id


## Whether a logged event has changed the world the way it should.
func done(entry: Dictionary) -> bool:
	return call("_done_" + entry["id"], entry["data"])


## The latest few events as short sentences, newest first.
func headlines(n := 4) -> Array:
	var out := []
	for e in log.slice(-n):
		out.push_front("%02d:%02d %s" % [int(e["hour"]), int(fmod(e["hour"], 1.0) * 60.0), _headline(e)])
	return out


func _headline(e: Dictionary) -> String:
	var who: String = _name(e["who"])
	match e["id"]:
		"street_performer": return "%s is busking in the park" % who
		"lost_wallet": return "%s lost a wallet" % who
		"protest": return "Neighbors are protesting in the park"
		"domestic_argument": return "%s and %s are fighting" % [who, _name(e["data"].get("other", ""))]
		"mugging": return "%s mugged %s" % [who, _name(e["data"].get("victim", ""))]
		"house_fire": return "A fire broke out by the %s apartments" % e["data"].get("place", "").trim_prefix("home_apt_").trim_prefix("home_").to_upper()
		"old_age": return "%s passed away" % who
	return e["id"]


static func _name(id: String) -> String:
	var e := Game.entity(id)
	return e.display_name if e is Humanoid else "someone"


# --- Who is around ---------------------------------------------------------

## Residents on the street, alive and minding their own business: not at a
## meal (the diner can lock them in at closing) and not near a fire.
func _free_residents() -> Array:
	var fires := get_tree().get_nodes_in_group("flammable").filter(func(f): return f.burning)
	return Life.residents(get_tree()).filter(func(n): return not n.dead and not n.inside and n.vehicle == null \
		and n.get_node("Brain").state == NpcBrain.State.ROUTINE and n.get_node("Brain").story.is_empty() \
		and n.get_node("Brain")._entry()["do"] in ["stroll", "sit"] \
		and not fires.any(func(f): return f.global_position.distance_to(n.global_position) < FIRE_CLEARANCE))


static func _nearest(nodes: Array, to: Vector3) -> Node3D:
	var best: Node3D = null
	for n in nodes:
		if best == null or n.global_position.distance_to(to) < best.global_position.distance_to(to):
			best = n
	return best


func _until(hours: float) -> float:
	return Game.sim_time + hours * hour_seconds()


# --- Events ----------------------------------------------------------------

## Someone out on the street busks at the bench nearest them.
func _pre_street_performer() -> Variant:
	var free := _free_residents()
	if free.is_empty():
		return null
	var p: Humanoid = free[_rng.randi() % free.size()]
	var places: Dictionary = p.get_node("Brain").places
	var bench := ""
	for id in places:
		if id.begins_with("bench_") and (bench == "" or p.global_position.distance_to(places[id]["pos"]) < p.global_position.distance_to(places[bench]["pos"])):
			bench = id
	if bench == "" or p.global_position.distance_to(places[bench]["pos"]) > ERRAND_REACH:
		return null
	return {"who": p.persist_id, "place": bench}


func _run_street_performer(ctx: Dictionary) -> Dictionary:
	var b: NpcBrain = Game.entity(ctx["who"]).get_node("Brain")
	b.story = {"do": "perform", "place": ctx["place"], "until": _until(1.5), "tips": 0, "played": 0}
	return {"who": ctx["who"], "place": ctx["place"]}


func _done_street_performer(d: Dictionary) -> bool:
	var b: NpcBrain = Game.entity(d["who"]).get_node("Brain")
	return b.story.get("played", 0) > 0 or d.get("played", false)


func _pre_lost_wallet() -> Variant:
	var free := _free_residents().filter(func(n): return n.money >= 10)
	if free.size() < 2:
		return null
	var owner: Humanoid = free[_rng.randi() % free.size()]
	var finder := _nearest(free.filter(func(n): return n != owner), owner.global_position)
	if finder.global_position.distance_to(owner.global_position) > ERRAND_REACH:
		return null
	return {"who": owner.persist_id, "finder": finder.persist_id}


func _run_lost_wallet(ctx: Dictionary) -> Dictionary:
	var owner: Humanoid = Game.entity(ctx["who"])
	var amount := owner.money
	owner.money = 0
	Game.world.economy.deposit(owner.persist_id, amount)
	var wallet := Pickup.new()
	wallet.item_id = "cash"
	wallet.owner_faction = owner.persist_id
	Game.world.get_node("Content").add_child(wallet)
	wallet.global_position = owner.global_position + Vector3.UP * 0.3
	Game.world.speech(owner, LINES["wallet"][0])
	var finder: NpcBrain = Game.entity(ctx["finder"]).get_node("Brain")
	finder.story = {"do": "fetch", "wallet": wallet, "owner": owner.persist_id, "until": _until(2.0)}
	return {"who": owner.persist_id, "finder": ctx["finder"], "amount": amount, "wallet": wallet}


func _done_lost_wallet(d: Dictionary) -> bool:
	return is_instance_valid(d["wallet"]) and d["wallet"].taken


func _pre_protest() -> Variant:
	var free := _free_residents()
	if free.size() < 4:
		return null
	free.sort_custom(func(a, b): return a.global_position.distance_to(PARK) < b.global_position.distance_to(PARK))
	if free[3].global_position.distance_to(PARK) > ERRAND_REACH * 1.5:
		return null
	return {"who": free.slice(0, 4).map(func(n): return n.persist_id)}


func _run_protest(ctx: Dictionary) -> Dictionary:
	var i := 0
	for id in ctx["who"]:
		var spot := PARK + Vector3(cos(i * TAU / 4.0), 0, sin(i * TAU / 4.0)) * 3.6
		Game.entity(id).get_node("Brain").story = {"do": "protest", "pos": spot, "until": _until(1.0)}
		i += 1
	return {"who": ctx["who"][0], "crowd": ctx["who"]}


func _done_protest(d: Dictionary) -> bool:
	return d["crowd"].filter(func(id): return Game.entity(id).global_position.distance_to(PARK) < PARK_RADIUS).size() >= 3


func _pre_domestic_argument() -> Variant:
	var life: Life = get_parent()
	var free := _free_residents()
	for a in free:
		for t in life.ties(a.persist_id):
			if t["kind"] in ["partner", "family"] and free.any(func(n): return n.persist_id == t["id"] and n.global_position.distance_to(a.global_position) < ERRAND_REACH):
				return {"who": a.persist_id, "other": t["id"]}
	return null


func _run_domestic_argument(ctx: Dictionary) -> Dictionary:
	var life: Life = get_parent()
	var before := life.strength(ctx["who"], ctx["other"])
	var a: NpcBrain = Game.entity(ctx["who"]).get_node("Brain")
	var b: NpcBrain = Game.entity(ctx["other"]).get_node("Brain")
	a.story = {"do": "argue", "with": ctx["other"], "until": _until(1.0)}
	b.story = {"do": "argue", "with": ctx["who"], "until": _until(1.0)}
	return {"who": ctx["who"], "other": ctx["other"], "before": before}


func _done_domestic_argument(d: Dictionary) -> bool:
	return get_parent().strength(d["who"], d["other"]) < d["before"]


func _pre_mugging() -> Variant:
	var free := _free_residents()
	var muggers := free.filter(func(n): return n.get_node("Brain").trait_value("mugs", false))
	for m in muggers:
		var victims := free.filter(func(n): return n != m and n.money > 0 and n.global_position.distance_to(m.global_position) < MUG_REACH)
		if not victims.is_empty():
			return {"who": m.persist_id, "victim": _nearest(victims, m.global_position).persist_id}
	return null


func _run_mugging(ctx: Dictionary) -> Dictionary:
	var victim: Humanoid = Game.entity(ctx["victim"])
	Game.entity(ctx["who"]).get_node("Brain").mug(victim)
	return {"who": ctx["who"], "victim": ctx["victim"], "money": victim.money, "crimes": _crimes.get(ctx["who"], 0)}


## The victim was robbed, or the mugger at least hit someone (a crime on the
## books) before the victim got away.
func _done_mugging(d: Dictionary) -> bool:
	return Game.entity(d["victim"]).money < d["money"] or _crimes.get(d["who"], 0) > d["crimes"]


func _pre_house_fire() -> Variant:
	var places: Dictionary = Life.residents(get_tree())[0].get_node("Brain").places if not Life.residents(get_tree()).is_empty() else {}
	var best: Node = null
	var best_place := ""
	for id in places:
		if not id.begins_with("home_"):
			continue
		for n in get_tree().get_nodes_in_group("flammable"):
			if n.burning or n.broken or n.fuel <= 0.0:
				continue
			var d: float = n.global_position.distance_to(places[id]["pos"])
			if d < 15.0 and (best == null or d < best.global_position.distance_to(places[best_place]["pos"])):
				best = n
				best_place = id
	return {"prop": best, "place": best_place} if best else null


func _run_house_fire(ctx: Dictionary) -> Dictionary:
	ctx["prop"].ignite()
	return {"who": "", "place": ctx["place"], "prop": ctx["prop"]}


func _done_house_fire(d: Dictionary) -> bool:
	return d["prop"].burning or d["prop"].broken


func _pre_old_age() -> Variant:
	var elders := Life.residents(get_tree()).filter(func(n): return not n.dead and Population.archetype_of(n.get_node("Brain").schedule) == "retiree")
	return {"who": elders[_rng.randi() % elders.size()].persist_id} if not elders.is_empty() else null


func _run_old_age(ctx: Dictionary) -> Dictionary:
	var body: Humanoid = Game.entity(ctx["who"])
	if body.inside:
		body.set_inside(false)
	body.die(null)
	return {"who": ctx["who"]}


func _done_old_age(d: Dictionary) -> bool:
	return Game.entity(d["who"]).dead


func save_state() -> Dictionary:
	return {"tension": tension, "last_fired": _last_fired.duplicate(), "beat": _beat,
		"log": log.map(func(e): return {"id": e["id"], "beat": e["beat"], "time": e["time"], "hour": e["hour"], "tension_before": e["tension_before"],
			"tension_after": e["tension_after"], "who": e["who"], "data": {}})}


func load_state(d: Dictionary) -> void:
	tension = d["tension"]
	_beat = int(d["beat"])
	_last_fired = {}
	for k in d["last_fired"]:
		_last_fired[k] = int(d["last_fired"][k])
	log = d.get("log", []).duplicate(true)
