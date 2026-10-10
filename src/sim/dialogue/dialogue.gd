class_name Dialogue
extends RefCounted
## One conversational turn between the player and an NPC: the context a
## backend sees, validation of what it proposes, and execution of the one
## action it may take through the systems that already own that effect.

## A haggled price may go this far below the list price, further for a friend.
const HAGGLE_FLOOR := 0.7
const FRIEND_DISCOUNT := 0.1
## Opinion at or above which an NPC follows, gives things away, haggles lower.
const FRIENDLY := 30.0
## Opinion at or above which a witness agrees to keep quiet.
const QUIET_MIN := 0.0
const LINE_MAX := 240
const RUMORS_SENT := 6
## Shelf stock counts when it lies within this distance of the vendor (as
## Pickup.vendor).
const SHELF_RANGE := 14.0

## name -> args: {arg: Variant type}, check: precondition method (always holds
## when ""), run: effect method returning the gist the NPC keeps, or gist: a
## fixed gist. See docs/tracks/dialogue.md for the table with crimes.
const ACTIONS := {
	"say_only": {"args": {}, "check": "", "run": ""},
	"sell": {"args": {"item": TYPE_STRING, "price": TYPE_INT}, "check": "_can_sell", "run": "_sell"},
	"give": {"args": {"item": TYPE_STRING}, "check": "_can_give", "run": "_give"},
	"refuse": {"args": {}, "check": "", "run": "", "gist": "asked for something and I said no"},
	"lie": {"args": {"about": TYPE_STRING}, "check": "_can_lie", "run": "_lie"},
	"follow": {"args": {}, "check": "_can_follow", "run": "_follow"},
	"stop_following": {"args": {}, "check": "_can_stop_following", "run": "_stop_following"},
	"call_police": {"args": {}, "check": "_holds_crimes", "run": "_call_police"},
	"report": {"args": {"crime": TYPE_STRING}, "check": "_can_report", "run": "_report"},
	"stay_quiet": {"args": {}, "check": "_can_stay_quiet", "run": "_stay_quiet"},
	"attack": {"args": {}, "check": "_can_attack", "run": "_attack"},
	"flee": {"args": {"threatened": TYPE_BOOL}, "check": "", "run": "_flee"},
	"offer_job": {"args": {"job": TYPE_STRING}, "check": "_can_offer_job", "run": "_offer_job"},
	"hire": {"args": {"job": TYPE_STRING}, "check": "_can_hire", "run": "_hire"},
	"turn_in": {"args": {"job": TYPE_STRING}, "check": "_can_turn_in", "run": "_turn_in"},
	"buy_stolen": {"args": {"item": TYPE_STRING, "price": TYPE_INT}, "check": "_can_buy_stolen", "run": "_buy_stolen"},
	"pay_debt": {"args": {"threatened": TYPE_BOOL}, "check": "_can_pay_debt", "run": "_pay_debt"},
	"rent": {"args": {}, "check": "_can_rent", "run": "_rent"},
}
const FOLLOWERS := ["resident", "pedestrian"]
const CRIME_WORDS := {
	"theft": "stealing", "car_theft": "stealing a car", "vandalism": "smashing things up", "discharge": "firing a gun",
	"assault": "attacking someone", "murder": "killing someone", "assault_officer": "attacking an officer",
	"trespass": "trespassing", "looting": "robbing a body", "arson": "setting a fire", "brawl": "throwing punches",
}


## Regard the NPC holds for the actor: its own opinion when it judges people
## personally, its faction's standing otherwise (what hostile_to reads).
## The player's reputation colors it (Career.regard_bonus).
static func opinion(brain: NpcBrain, actor_id: String) -> float:
	var bonus: float = Game.world.economy.career.regard_bonus(brain.role) if Game.player and actor_id == Game.player.persist_id else 0.0
	if brain.body.faction in Factions.INDIVIDUAL:
		return brain.opinions.get(actor_id, 0.0) + bonus
	return Game.world.factions.get_standing(brain.body.faction, actor_id) + bonus


func context(brain: NpcBrain, player: Humanoid) -> Dictionary:
	var body := brain.body
	var regard := opinion(brain, player.persist_id)
	var h: float = Game.world.hour()
	var career: Career = Game.world.economy.career
	var outfit := career.outfit_of(player)
	return {
		"npc": {"id": body.persist_id, "name": body.display_name, "role": brain.role, "faction": body.faction,
			"mood": _mood(brain, regard), "doing": _doing(brain), "hunger": roundi(body.hunger), "money": body.money,
			"inventory": Array(body.inventory)},
		"player": {"id": player.persist_id, "name": player.display_name, "known_as": brain.player_name, "opinion": regard, "hostile": brain.hostile_to(player.persist_id),
			"wanted": Game.world.law.wanted, "money": player.money, "armed": player.armed, "weapon": player.weapon,
			"reputation": {"street": roundi(career.rep["street"]), "civic": roundi(career.rep["civic"])},
			"wearing": Items.display_name(outfit) if outfit != "" else "own clothes"},
		"jobs": career.offers(brain, player).map(func(id): return _job_row(id)),
		"my_jobs": _my_jobs(brain, player),
		"owes": _owes(brain),
		"buys_stolen": _fence_offers(brain, player),
		"rent": {"price": Goods.APARTMENT["rent"], "days": Goods.APARTMENT["days"], "paid_days_left": snappedf(career.days_left(), 0.1)} if brain.role == "landlord" else {},
		"time": "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)],
		"place": _place(brain),
		"sells": stock(brain, regard),
		"rumors": _rumors(brain),
		"witnessed": brain.held_crimes().map(func(c): return {"id": c["id"], "crime": c["type"], "who_id": c["actor_id"]}),
		"talks": brain.talks.map(func(t): return {"gist": t["gist"], "ago_s": roundi(Game.sim_time - t["time"])}),
		"following": brain.following(),
		"life": _life(brain),
	}


## Who this NPC is to its neighbors and how it feels: compact, for the model.
func _life(brain: NpcBrain) -> Dictionary:
	var life: Life = Game.world.economy.life
	var m := brain.mood()
	return {
		"traits": brain.traits,
		"mood": roundi(m),
		"feeling": "grieving" if brain.mourning() else "miserable" if m < -40.0 else "low" if m < -10.0 else "good" if m > 10.0 else "ok",
		"because": brain.mood_reasons().slice(0, 3).map(func(r): return r["why"]),
		"tired": roundi(brain.sleep),
		"lonely": roundi(brain.lonely),
		"close_to": life.ties(brain.body.persist_id).slice(0, 4).map(func(t): return {"name": _name_of(t["id"]), "kind": t["kind"],
			"strength": roundi(t["strength"]), "dead": Game.entity(t["id"]) is Humanoid and Game.entity(t["id"]).dead}),
		"deaths": life.deaths.slice(-3).map(func(d): return {"who": d["name"], "killer": _name_of(d["killer"]) if d["killer"] != "" else "nobody (natural)",
			"ago_h": roundi((Game.sim_time - d["time"]) / World.DAY_SECONDS * 24.0), "was_my": life.relation(brain.body.persist_id, d["who"]).get("kind", "")}),
		"news": life.storyteller.headlines(3),
	}


func _mood(brain: NpcBrain, regard: float) -> String:
	match brain.state:
		NpcBrain.State.REPORT:
			return "alarmed"
		NpcBrain.State.FLEE, NpcBrain.State.COWER:
			return "scared"
	if brain.mourning():
		return "grieving"
	if regard <= Factions.HOSTILE:
		return "hostile"
	if regard < 0.0:
		return "wary"
	return "friendly" if regard >= FRIENDLY else "calm"


func _doing(brain: NpcBrain) -> String:
	if brain.following():
		return "following the player"
	if not brain.schedule.is_empty():
		var row: Dictionary = brain.schedule[Population.current(brain.schedule, Game.world.hour())]
		return "%s (%s)" % [row["do"], row["place"]]
	return "working" if brain.body.is_in_group("vendor") or brain.role == "guard" else "walking around"


func _place(brain: NpcBrain) -> String:
	var best := "street"
	var best_d := 12.0
	for id in brain.places:
		var d: float = brain.body.global_position.distance_to(brain.places[id]["pos"])
		if d < best_d:
			best_d = d
			best = id
	return best


## What a vendor has on its shelves: [{item, name, price, lowest, stock}].
## Dealers (Goods.DEALERS) sell from their pockets, which never run dry.
func stock(brain: NpcBrain, regard: float) -> Array:
	var body := brain.body
	var floor_ := HAGGLE_FLOOR - (FRIEND_DISCOUNT if regard >= FRIENDLY else 0.0)
	var row := func(item: String) -> Dictionary:
		var price: int = Items.def(item)["price"]
		return {"item": item, "name": Items.display_name(item), "price": price, "lowest": ceili(price * floor_), "stock": 0}
	if Goods.DEALERS.has(brain.role):
		var out := []
		for item in Goods.DEALERS[brain.role]:
			var r: Dictionary = row.call(item)
			r["stock"] = 1
			out.append(r)
		return out
	if not body.is_in_group("vendor"):
		return []
	var rows := {}
	for p in _shelf(body, ""):
		if not rows.has(p.item_id):
			rows[p.item_id] = row.call(p.item_id)
		rows[p.item_id]["stock"] += 1
	return rows.values()


func _job_row(id: String) -> Dictionary:
	var r := Jobs.row(id)
	var cut := floori(r.get("debt", 0) * r["turn_in"].get("cut", 0.0))
	return {"job": id, "title": r["title"], "pitch": r["pitch"], "pay": r["reward"].get("money", 0) + cut}


## This NPC's jobs with the player: offered, active (with the step reached and
## whether it is ready to turn in), done or failed.
func _my_jobs(brain: NpcBrain, player: Humanoid) -> Array:
	var career: Career = Game.world.economy.career
	var out := []
	for id in Jobs.offered_by(brain.body.persist_id):
		var s := career.state(id)
		if s == "":
			continue
		var r := _job_row(id)
		r["state"] = s
		if s == "active":
			var steps: Array = Jobs.row(id)["steps"]
			var at: int = career.jobs[id]["step"]
			r["ready"] = career.can_turn_in(id, brain.body.persist_id, player)
			r["next"] = steps[at]["text"] if at < steps.size() else "come back to me"
		out.append(r)
	return out


func _owes(brain: NpcBrain) -> Dictionary:
	var job: String = Game.world.economy.career.debt_owed_by(brain.body.persist_id)
	if job == "":
		return {}
	return {"job": job, "to": Game.entity(Jobs.row(job)["giver"]).display_name, "amount": Jobs.row(job)["debt"]}


## What a fence would pay for the player's stolen goods: [{item, name, price}].
func _fence_offers(brain: NpcBrain, player: Humanoid) -> Array:
	if brain.role != "fence":
		return []
	var street: float = Game.world.economy.career.rep["street"]
	var out := []
	for item in player.stolen:
		if item in player.inventory and not out.any(func(r): return r["item"] == item):
			out.append({"item": item, "name": Items.display_name(item), "price": Goods.fence_price(item, street)})
	return out


## Untaken shelf pickups the vendor's faction owns, nearest first.
func _shelf(body: Humanoid, item: String) -> Array:
	var out := []
	for n in body.get_tree().get_nodes_in_group("interactable"):
		if n is Pickup and not n.taken and n.owner_faction == body.faction and not Items.def(n.item_id).get("till", false) \
				and (item == "" or n.item_id == item) and n.global_position.distance_to(body.global_position) < SHELF_RANGE:
			out.append(n)
	out.sort_custom(func(a, b): return a.global_position.distance_to(body.global_position) < b.global_position.distance_to(body.global_position))
	return out


func _rumors(brain: NpcBrain) -> Array:
	var out := []
	for m in brain.memory.slice(-RUMORS_SENT):
		var saw: bool = m["kind"].begins_with("saw_")
		var crime: String = m["kind"].trim_prefix("saw_").trim_prefix("heard_")
		var row := {"how": "saw" if saw else "heard", "crime": crime, "who": _name_of(m["subject"]), "who_id": m["subject"],
			"severity": m.get("severity", 1.0), "ago_s": roundi(Game.sim_time - m["time"])}
		if m.has("from"):
			row["from"] = _name_of(m["from"])
		out.append(row)
	return out


func _name_of(id: String) -> String:
	var e := Game.entity(id)
	if e == Game.player:
		return "you"
	return e.display_name if e is Humanoid else "someone"


## What the player's line tells the NPC before it answers: a name the player
## gives ("my name is Sam", "call me Sam") is kept and used from then on.
func hear(brain: NpcBrain, player_line: String) -> void:
	var m := RegEx.create_from_string("(?i)\\b(?:my name is|my name's|call me|the name's|name's|names)\\s+([a-z][a-z'-]{1,15})").search(player_line)
	if m:
		brain.player_name = m.get_string(1).capitalize()


# --- Validation ---------------------------------------------------------------

## The boundary: whatever a backend returned becomes a well-formed reply whose
## action holds right now, or a say_only carrying the reason in "degraded".
func validate(raw: Variant, brain: NpcBrain, player: Humanoid, player_line: String) -> Dictionary:
	if not raw is Dictionary:
		return _degrade(_fallback_line(brain), "reply is not an object")
	var line: Variant = raw.get("line")
	if not line is String or line.strip_edges() == "":
		return _degrade(_fallback_line(brain), "no line")
	line = line.strip_edges().left(LINE_MAX)
	var action: Variant = raw.get("action", "say_only")
	if not action is String or not ACTIONS.has(action):
		return _degrade(line, "unknown action %s" % str(action))
	var raw_args: Variant = raw.get("args", {})
	if not raw_args is Dictionary:
		return _degrade(line, "args is not an object")
	var args := {}
	var schema: Dictionary = ACTIONS[action]["args"]
	for key in schema:
		var v: Variant = _coerce(raw_args.get(key), schema[key])
		if v == null:
			return _degrade(line, "%s: bad arg %s" % [action, key])
		args[key] = v
	var check: String = ACTIONS[action]["check"]
	if check != "" and not call(check, args, brain, player, player_line):
		return _degrade(line, "%s: precondition failed" % action)
	return {"line": line, "action": action, "args": args}


## What validate() would accept right now: action -> {arg: [values]} for
## each string or bool argument, the values for which its precondition holds
## on this NPC, this player and this line (integer arguments are left open).
## Arguments are tried from what the world offers (stock, pockets, jobs,
## crimes, memories), never from the backend.
func available(brain: NpcBrain, player: Humanoid, player_line: String) -> Dictionary:
	var out := {}
	for action in ACTIONS:
		var check: String = ACTIONS[action]["check"]
		var holds := _bindings(action, brain, player).filter(func(args): return check == "" or call(check, args, brain, player, player_line))
		if holds.is_empty():
			continue
		var allowed := {}
		for key in ACTIONS[action]["args"]:
			if ACTIONS[action]["args"][key] != TYPE_INT:
				allowed[key] = []
				for args in holds:
					if not args[key] in allowed[key]:
						allowed[key].append(args[key])
		out[action] = allowed
	return out


## Every combination of candidate values for the action's arguments.
func _bindings(action: String, brain: NpcBrain, player: Humanoid) -> Array:
	var combos := [{}]
	for key in ACTIONS[action]["args"]:
		var next := []
		for c in combos:
			for v in _candidates(key, brain, player):
				var d: Dictionary = c.duplicate()
				d[key] = v
				next.append(d)
		combos = next
	return combos


func _candidates(key: String, brain: NpcBrain, player: Humanoid) -> Array:
	var regard := opinion(brain, player.persist_id)
	match key:
		"item":
			return stock(brain, regard).map(func(r): return r["item"]) + Array(brain.body.inventory) + _fence_offers(brain, player).map(func(r): return r["item"])
		"price":
			return stock(brain, regard).map(func(r): return r["lowest"]) + _fence_offers(brain, player).map(func(r): return r["price"])
		"job":
			return Jobs.ROWS.keys()
		"crime", "about":
			return Law.CRIMES.keys() + brain.memory.map(func(m): return m["subject"])
		"threatened":
			return [true, false]
	return []


## JSON numbers arrive as floats; an integral float is a valid int.
func _coerce(v: Variant, type: int) -> Variant:
	if type == TYPE_INT and v is float and is_equal_approx(v, roundf(v)):
		return int(v)
	return v if typeof(v) == type else null


func _degrade(line: String, reason: String) -> Dictionary:
	return {"line": line, "action": "say_only", "args": {}, "degraded": reason}


func _fallback_line(brain: NpcBrain) -> String:
	return "Sorry, what?" if brain.role != "guard" else "Move along."


# --- Execution ----------------------------------------------------------------

## Applies a validated reply. Returns the gist the NPC remembers.
func execute(reply: Dictionary, brain: NpcBrain, player: Humanoid, player_line: String) -> String:
	var row: Dictionary = ACTIONS[reply["action"]]
	if row["run"] != "":
		return call(row["run"], reply["args"], brain, player)
	return row.get("gist", "said \"%s\"" % player_line.strip_edges().left(40))


func _can_sell(args: Dictionary, brain: NpcBrain, player: Humanoid, line: String) -> bool:
	if not _asked_for(args["item"], line):
		return false
	var offered := ScriptedBackend._number(ScriptedBackend._normalize(line))
	if offered >= 0 and args["price"] > offered:
		return false
	var regard := opinion(brain, player.persist_id)
	if regard <= Factions.HOSTILE:
		return false
	for row in stock(brain, regard):
		if row["item"] == args["item"]:
			return args["price"] >= row["lowest"] and args["price"] <= row["price"] and player.money >= args["price"]
	return false


## A sale needs the player to have named the item: a model may not sell what
## nobody asked to buy. A price the player named is the most they agreed to.
static func _asked_for(item: String, line: String) -> bool:
	var said := ScriptedBackend._normalize(line)
	var words: Array = [item.replace("_", " ")] + Array(Items.display_name(item).to_lower().split(" ")).filter(func(w): return w.length() > 3)
	return words.any(func(w): return said.contains(" %s " % w))


func _sell(args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	var price: int = args["price"]
	player.money -= price
	Sfx.play("cash", brain.body.global_position)
	if Goods.DEALERS.has(brain.role):
		Game.world.economy.deposit(Goods.FENCE_ACCOUNT, price)
		player.add_item(args["item"])
	else:
		Game.world.economy.deposit(brain.body.faction, price)
		(_shelf(brain.body, args["item"])[0] as Pickup).take(player)
	return "bought %s for $%d" % [Items.display_name(args["item"]), price]


func _can_give(args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	return args["item"] in brain.body.inventory and opinion(brain, player.persist_id) >= FRIENDLY


func _give(args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	brain.body.inventory.erase(args["item"])
	player.add_item(args["item"])
	return "got %s from me" % Items.display_name(args["item"])


func _can_lie(args: Dictionary, brain: NpcBrain, _player: Humanoid, _line: String) -> bool:
	return brain.memory.any(func(m): return m["subject"] == args["about"] or m["kind"].ends_with("_" + args["about"]))


func _lie(args: Dictionary, _brain: NpcBrain, _player: Humanoid) -> String:
	return "asked about %s; I said I saw nothing" % args["about"]


func _can_follow(_args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	return brain.role in FOLLOWERS and not brain.following() and opinion(brain, player.persist_id) >= FRIENDLY


func _follow(_args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	brain.follow(player)
	return "asked me to come along"


func _can_stop_following(_args: Dictionary, brain: NpcBrain, _player: Humanoid, _line: String) -> bool:
	return brain.following()


func _stop_following(_args: Dictionary, brain: NpcBrain, _player: Humanoid) -> String:
	brain.stop_following()
	return "sent me home"


func _holds_crimes(_args: Dictionary, brain: NpcBrain, _player: Humanoid, _line: String) -> bool:
	return not brain.held_crimes().is_empty()


func _call_police(_args: Dictionary, brain: NpcBrain, _player: Humanoid) -> String:
	brain.report_held()
	return "watched me call the police"


func _can_report(args: Dictionary, brain: NpcBrain, _player: Humanoid, _line: String) -> bool:
	return brain.held_crimes().any(func(c): return c["type"] == args["crime"])


func _report(args: Dictionary, brain: NpcBrain, _player: Humanoid) -> String:
	brain.report_held(args["crime"])
	return "watched me report the %s" % args["crime"]


func _can_stay_quiet(args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	return _holds_crimes(args, brain, player, "") and opinion(brain, player.persist_id) >= QUIET_MIN


func _stay_quiet(_args: Dictionary, brain: NpcBrain, _player: Humanoid) -> String:
	var types: Array = brain.held_crimes().map(func(c): return c["type"])
	brain.drop_held()
	return "asked me to keep quiet about the %s" % ", ".join(types)


func _can_attack(_args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	return opinion(brain, player.persist_id) <= Factions.HOSTILE and not brain.body.restrained


func _attack(_args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	brain.strike(player)
	return "pushed me until I hit them"


## A threat is the player's crime: Law records it and everyone who sees it,
## the NPC included, reacts through perception.
func _flee(args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	if args["threatened"]:
		Game.world.law.commit(player, "assault", player.global_position, brain.body.faction)
		if brain.state == NpcBrain.State.TALK:
			brain.flee_from(player.global_position)
		return "threatened me"
	brain.flee_from(player.global_position)
	return "scared me off"


# --- Jobs, the fence, debts and rent (docs/tracks/goals.md) -----------------------

func _can_offer_job(args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	return args["job"] in Game.world.economy.career.offers(brain, player)


func _offer_job(args: Dictionary, brain: NpcBrain, _player: Humanoid) -> String:
	Game.world.economy.career.offer(args["job"], brain.body.persist_id)
	return "offered the job \"%s\"" % Jobs.row(args["job"])["title"]


func _can_hire(args: Dictionary, brain: NpcBrain, player: Humanoid, line: String) -> bool:
	var career: Career = Game.world.economy.career
	return career.offered_by(args["job"], brain.body.persist_id) and _can_offer_job(args, brain, player, line)


func _hire(args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	Game.world.economy.career.hire(args["job"], brain, player)
	return "took the job \"%s\"" % Jobs.row(args["job"])["title"]


func _can_turn_in(args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	return Jobs.ROWS.has(args["job"]) and Game.world.economy.career.can_turn_in(args["job"], brain.body.persist_id, player)


func _turn_in(args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	return Game.world.economy.career.turn_in(args["job"], brain, player)


func _can_buy_stolen(args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	for row in _fence_offers(brain, player):
		if row["item"] == args["item"]:
			return args["price"] > 0 and args["price"] <= row["price"] and Game.world.economy.balance(Goods.FENCE_ACCOUNT) >= args["price"]
	return false


func _buy_stolen(args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	var price: int = args["price"]
	player.inventory.erase(args["item"])
	player.stolen.erase(args["item"])
	brain.body.inventory.append(args["item"])
	player.money += price
	Game.world.economy.deposit(Goods.FENCE_ACCOUNT, -price)
	Sfx.play("cash", brain.body.global_position)
	return "sold me a hot %s for $%d" % [Items.display_name(args["item"]), price]


## A debtor pays a friend who asks, or anyone who threatens them; the threat
## is the player's assault, as with flee.
func _can_pay_debt(args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	return Game.world.economy.career.debt_owed_by(brain.body.persist_id) != "" \
		and (args["threatened"] or opinion(brain, player.persist_id) >= FRIENDLY)


func _pay_debt(args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	var career: Career = Game.world.economy.career
	var job := career.debt_owed_by(brain.body.persist_id)
	var paid := career.collect(job, brain.body, player, args["threatened"])
	Sfx.play("cash", brain.body.global_position)
	if args["threatened"]:
		_flee({"threatened": true}, brain, player)
		return "shook me down for $%d" % paid
	return "collected the $%d I owed" % paid


func _can_rent(_args: Dictionary, brain: NpcBrain, player: Humanoid, _line: String) -> bool:
	return brain.role == "landlord" and player.money >= Goods.APARTMENT["rent"] and opinion(brain, player.persist_id) > Factions.HOSTILE


func _rent(_args: Dictionary, _brain: NpcBrain, player: Humanoid) -> String:
	var rent: int = Goods.APARTMENT["rent"]
	player.money -= rent
	Game.world.economy.deposit(Goods.APARTMENT["account"], rent)
	Game.world.economy.career.rent()
	Sfx.play("cash", player.global_position)
	return "paid $%d for a week in the apartment" % rent
