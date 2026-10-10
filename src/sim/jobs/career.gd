class_name Career
extends Node
## What the player has earned and owes: reputation, jobs, outfits worn and the
## apartment's rent. Rules live in Jobs and Goods rows; this node checks them
## against the world each frame and applies what dialogue and verbs decide.

signal changed

const REP_AXES := ["street", "civic"]
## Civic reputation lost per wanted star of each reported crime of the player's.
const CIVIC_PER_STAR := 3.0
const THREAT_CIVIC := -5.0
## Regard a giver gains for a job well done.
const THANKS := 15.0
const REGARD_AXIS := {"fence": "street", "crew": "street"}
const REGARD_PER_REP := 0.5

var persist_id := "career"
var rep := {"street": 0.0, "civic": 0.0}
## job id -> {state: offered|active|done|failed, giver, step, since, collected, threatened}
var jobs := {}
## actor id -> outfit item id (absent: their own clothes)
var outfits := {}
var rent_until := 0.0
var _reported := {}
var _interiors := {}


func _ready() -> void:
	Game.register(self)
	Events.crime_reported.connect(_on_reported)
	Events.player_busted.connect(_on_busted)
	for row in LevelMicro.data()["interiors"]:
		var size: Vector3 = row["size"]
		_interiors[row["id"]] = AABB(row["pos"] - Vector3(size.x / 2, 1.0, size.z / 2), Vector3(size.x, size.y + 1.0, size.z))


func add_rep(axis: String, delta: float) -> void:
	if delta == 0.0:
		return
	rep[axis] = clampf(rep[axis] + delta, -100.0, 100.0)
	Events.toast.emit("%s rep %+d" % [axis.capitalize(), roundi(delta)])
	changed.emit()


## How much the player's name adds to an NPC's regard: street reputation with
## the fence and his crew, civic reputation with everyone else.
func regard_bonus(role: String) -> float:
	return rep[REGARD_AXIS.get(role, "civic")] * REGARD_PER_REP


func state(job: String) -> String:
	return jobs.get(job, {}).get("state", "")


func active() -> Array:
	return jobs.keys().filter(func(id): return jobs[id]["state"] == "active")


# --- Offering and hiring -------------------------------------------------------

## Jobs this NPC would offer the player right now.
func offers(brain: NpcBrain, player: Humanoid) -> Array:
	var regard := Dialogue.opinion(brain, player.persist_id)
	return Jobs.offered_by(brain.body.persist_id).filter(func(id): return state(id) not in ["active", "done"] and _needs_hold(id, regard))


func _needs_hold(job: String, regard: float) -> bool:
	var n: Dictionary = Jobs.row(job)["needs"]
	return rep["street"] >= n.get("street_min", -INF) and rep["street"] < n.get("street_max", INF) \
		and rep["civic"] >= n.get("civic_min", -INF) and regard >= n.get("opinion_min", Factions.HOSTILE + 1.0)


func offer(job: String, giver: String) -> void:
	jobs[job] = {"state": "offered", "giver": giver}
	changed.emit()


func offered_by(job: String, giver: String) -> bool:
	return state(job) == "offered" and jobs[job]["giver"] == giver


func hire(job: String, giver: NpcBrain, player: Humanoid) -> void:
	var row := Jobs.row(job)
	jobs[job] = {"state": "active", "giver": giver.body.persist_id, "step": 0, "since": Game.sim_time, "collected": 0, "threatened": false}
	for item in row["start"].get("give", []):
		player.add_item(item)
	if row["start"].get("follow", false):
		giver.follow(player)
	Events.toast.emit("New job: " + row["title"])
	changed.emit()


## Every step has latched.
func steps_done(job: String) -> bool:
	return state(job) == "active" and jobs[job]["step"] >= Jobs.row(job)["steps"].size()


func can_turn_in(job: String, giver: String, player: Humanoid) -> bool:
	if not steps_done(job) or jobs[job]["giver"] != giver:
		return false
	var take: String = Jobs.row(job)["turn_in"].get("take", "")
	if take == "collected":
		return player.money >= jobs[job]["collected"]
	return take == "" or take in player.inventory


## Hands over what the giver wanted and pays the reward. Returns the gist.
func turn_in(job: String, giver: NpcBrain, player: Humanoid) -> String:
	var row := Jobs.row(job)
	var t: Dictionary = row["turn_in"]
	var pay: int = row["reward"].get("money", 0)
	var take: String = t.get("take", "")
	if take == "collected":
		var owed: int = jobs[job]["collected"]
		player.money -= owed
		pay += floori(owed * t.get("cut", 0.0))
		Game.world.economy.deposit(giver.body.faction, owed)
	elif take != "":
		player.inventory.erase(take)
		player.stolen.erase(take)
		giver.body.inventory.append(take)
	player.money += pay
	Game.world.economy.deposit(giver.body.faction, -pay)
	jobs[job]["state"] = "done"
	giver._hold_against(player.persist_id, -THANKS)
	if giver.following():
		giver.stop_following()
	Events.toast.emit("Job done: %s  +$%d" % [row["title"], pay])
	for axis in REP_AXES:
		add_rep(axis, row["reward"].get(axis, 0.0))
	changed.emit()
	return "finished the job \"%s\" for me, paid $%d" % [row["title"], pay]


func _fail(job: String, why: String) -> void:
	jobs[job]["state"] = "failed"
	Events.toast.emit("Job failed: %s (%s)" % [Jobs.row(job)["title"], why])
	changed.emit()


# --- Debts -----------------------------------------------------------------------

## The active debt job whose debtor is this NPC and is still unpaid, or "".
func debt_owed_by(npc_id: String) -> String:
	for job in active():
		if Jobs.row(job).get("debtor", "") == npc_id and jobs[job]["collected"] == 0:
			return job
	return ""


## The debtor hands over what they owe, or all they carry if less.
func collect(job: String, debtor: Humanoid, player: Humanoid, threatened: bool) -> int:
	var amount := mini(Jobs.row(job)["debt"], debtor.money)
	debtor.money -= amount
	player.money += amount
	jobs[job]["collected"] = amount
	jobs[job]["threatened"] = threatened
	if threatened:
		add_rep("civic", THREAT_CIVIC)
	changed.emit()
	return amount


# --- Checking jobs against the world ------------------------------------------------

func _physics_process(_delta: float) -> void:
	var player: Humanoid = Game.player
	if player == null:
		return
	for job in active():
		var row := Jobs.row(job)
		var j: Dictionary = jobs[job]
		if Game.sim_time - j["since"] > row["limit"] / 24.0 * World.DAY_SECONDS:
			_fail(job, "out of time")
			continue
		var failed := ""
		for f in row["fail"]:
			if _check(f, j, player):
				failed = f["check"].replace("_", " ")
				break
		if failed != "":
			_fail(job, failed)
			continue
		var steps: Array = row["steps"]
		if j["step"] < steps.size() and _check(steps[j["step"]], j, player):
			j["step"] += 1
			Events.toast.emit(("Done: %s" % steps[j["step"] - 1]["text"]) if j["step"] < steps.size() else "%s: go see %s" % [row["title"], giver_name(job)])
			changed.emit()


func giver_name(job: String) -> String:
	var g := Game.entity(Jobs.row(job)["giver"]) as Humanoid
	return g.display_name if g else "them"


func _check(c: Dictionary, j: Dictionary, player: Humanoid) -> bool:
	match c["check"]:
		"npc_has":
			var npc := Game.entity(c["npc"]) as Humanoid
			return npc != null and c["item"] in npc.inventory
		"given_elsewhere":
			for n in get_tree().get_nodes_in_group("humanoid"):
				if n != player and n.persist_id != c["npc"] and c["item"] in n.inventory:
					return true
			return false
		"dead":
			var npc := Game.entity(c["npc"]) as Humanoid
			return npc == null or npc.dead
		"detained":
			var npc := Game.entity(c["npc"]) as Humanoid
			return npc != null and npc.get_node("Brain").state == NpcBrain.State.DETAINED
		"in_container":
			var box := _prop_near(c["kind"], c["at"])
			return box != null and box.contents.any(func(e): return e["id"] == c["item"])
		"stolen_from":
			var p := Game.entity(c["pickup"]) as Pickup
			return p != null and p.taken and c["item"] in player.inventory and c["item"] in player.stolen
		"taken":
			var p := Game.entity(c["pickup"]) as Pickup
			return p != null and p.taken
		"collected":
			return j["collected"] > 0
		"npc_near":
			var npc := Game.entity(c["npc"]) as Humanoid
			return npc != null and not npc.inside and npc.global_position.distance_to(c["at"]) < c["radius"]
		"inside":
			return inside(c["place"], player) and Game.world.economy.is_open(c["place"]) == c.get("open", true)
		"unlocked_closed":
			var door := Game.entity(c["door"]) as Door
			return door != null and not door.locked and Game.world.economy.closed_up(c["business"])
		"secured":
			var door := Game.entity(c["door"]) as Door
			return door != null and inside(c["place"], player) and (door.locked or door.wedged())
		"away":
			var center: Vector3 = _interiors[c["place"]].get_center()
			return Vector2(player.global_position.x - center.x, player.global_position.z - center.z).length() > c["radius"] \
				and Game.world.law.wanted == 0
	assert(false, "no job check " + c["check"])
	return false


func inside(place: String, actor: Node3D) -> bool:
	return _interiors.has(place) and _interiors[place].has_point(actor.global_position + Vector3.UP * 0.5)


func _prop_near(kind: String, at: Vector3) -> Destructible:
	var best: Destructible = null
	for n in get_tree().get_nodes_in_group("nav_source"):
		if n is Destructible and n.kind == kind and (best == null or n.global_position.distance_to(at) < best.global_position.distance_to(at)):
			best = n
	return best


func _on_reported(_reporter: Node, crime: Dictionary) -> void:
	if Game.player == null or crime["actor_id"] != Game.player.persist_id or _reported.has(crime["id"]):
		return
	_reported[crime["id"]] = true
	add_rep("civic", -CIVIC_PER_STAR * crime["stars"])


func _on_busted() -> void:
	for job in active():
		if Jobs.row(job).get("crime", false):
			_fail(job, "busted")


# --- Outfits and the apartment ---------------------------------------------------------

func outfit_of(actor: Node) -> String:
	return outfits.get(actor.persist_id, "")


## Puts on clothes from the pockets; what was worn goes back in the pocket.
func wear(actor: Humanoid, item: String) -> void:
	var was := outfit_of(actor)
	actor.inventory.erase(item)
	if was != "":
		actor.inventory.append(was)
	outfits[actor.persist_id] = item
	Goods.dress(actor, item)
	changed.emit()


func rented() -> bool:
	return Game.sim_time < rent_until


func rent() -> void:
	rent_until = maxf(rent_until, Game.sim_time) + Goods.APARTMENT["days"] * World.DAY_SECONDS
	changed.emit()


## Rest until morning in the rented bed: heals, passes time, saves.
func sleep(actor: Humanoid) -> void:
	Game.world.set_hour(Goods.WAKE_HOUR)
	actor.heal(actor.max_hp)
	SaveSystem.save("quick")
	changed.emit()


func days_left() -> float:
	return maxf(rent_until - Game.sim_time, 0.0) / World.DAY_SECONDS


func save_state() -> Dictionary:
	return {"rep": rep.duplicate(), "jobs": jobs.duplicate(true), "outfits": outfits.duplicate(), "rent_until": rent_until}


func load_state(d: Dictionary) -> void:
	rep = d["rep"].duplicate()
	jobs = d["jobs"].duplicate(true)
	for id in jobs:
		for k in ["step", "collected"]:
			if jobs[id].has(k):
				jobs[id][k] = int(jobs[id][k])
	outfits = d["outfits"].duplicate()
	rent_until = d["rent_until"]
	for id in outfits:
		var body := Game.entity(id) as Humanoid
		if body:
			Goods.dress(body, outfits[id])
	changed.emit()
