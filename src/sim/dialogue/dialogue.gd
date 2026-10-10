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
}
const FOLLOWERS := ["resident", "pedestrian"]
const CRIME_WORDS := {
	"theft": "stealing", "car_theft": "stealing a car", "vandalism": "smashing things up", "discharge": "firing a gun",
	"assault": "attacking someone", "murder": "killing someone", "assault_officer": "attacking an officer",
	"trespass": "trespassing", "looting": "robbing a body", "arson": "setting a fire", "brawl": "throwing punches",
}


## Regard the NPC holds for the actor: its own opinion when it judges people
## personally, its faction's standing otherwise (what hostile_to reads).
static func opinion(brain: NpcBrain, actor_id: String) -> float:
	if brain.body.faction in Factions.INDIVIDUAL:
		return brain.opinions.get(actor_id, 0.0)
	return Game.world.factions.get_standing(brain.body.faction, actor_id)


func context(brain: NpcBrain, player: Humanoid) -> Dictionary:
	var body := brain.body
	var regard := opinion(brain, player.persist_id)
	var h: float = Game.world.hour()
	return {
		"npc": {"id": body.persist_id, "name": body.display_name, "role": brain.role, "faction": body.faction,
			"mood": _mood(brain, regard), "doing": _doing(brain), "hunger": roundi(body.hunger), "money": body.money,
			"inventory": Array(body.inventory)},
		"player": {"id": player.persist_id, "name": player.display_name, "opinion": regard, "hostile": brain.hostile_to(player.persist_id),
			"wanted": Game.world.law.wanted, "money": player.money, "armed": player.armed, "weapon": player.weapon},
		"time": "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)],
		"place": _place(brain),
		"sells": stock(brain, regard),
		"rumors": _rumors(brain),
		"witnessed": brain.held_crimes().map(func(c): return {"id": c["id"], "crime": c["type"], "who_id": c["actor_id"]}),
		"talks": brain.talks.map(func(t): return {"gist": t["gist"], "ago_s": roundi(Game.sim_time - t["time"])}),
		"following": brain.following(),
	}


func _mood(brain: NpcBrain, regard: float) -> String:
	match brain.state:
		NpcBrain.State.REPORT:
			return "alarmed"
		NpcBrain.State.FLEE, NpcBrain.State.COWER:
			return "scared"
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
func stock(brain: NpcBrain, regard: float) -> Array:
	var body := brain.body
	if not body.is_in_group("vendor"):
		return []
	var rows := {}
	for p in _shelf(body, ""):
		if not rows.has(p.item_id):
			var price: int = Items.def(p.item_id)["price"]
			var floor_ := HAGGLE_FLOOR - (FRIEND_DISCOUNT if regard >= FRIENDLY else 0.0)
			rows[p.item_id] = {"item": p.item_id, "name": Items.display_name(p.item_id), "price": price, "lowest": ceili(price * floor_), "stock": 0}
		rows[p.item_id]["stock"] += 1
	return rows.values()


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
	var regard := opinion(brain, player.persist_id)
	if regard <= Factions.HOSTILE:
		return false
	for row in stock(brain, regard):
		if row["item"] == args["item"]:
			return args["price"] >= row["lowest"] and args["price"] <= row["price"] and player.money >= args["price"]
	return false


## A sale needs the player to have named the item: a model may not sell what
## nobody asked to buy.
static func _asked_for(item: String, line: String) -> bool:
	var said := ScriptedBackend._normalize(line)
	var words: Array = [item.replace("_", " ")] + Array(Items.display_name(item).to_lower().split(" ")).filter(func(w): return w.length() > 3)
	return words.any(func(w): return said.contains(" %s " % w))


func _sell(args: Dictionary, brain: NpcBrain, player: Humanoid) -> String:
	var price: int = args["price"]
	player.money -= price
	Game.world.economy.deposit(brain.body.faction, price)
	Sfx.play("cash", brain.body.global_position)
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
