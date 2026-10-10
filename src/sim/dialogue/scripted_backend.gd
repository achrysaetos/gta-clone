class_name ScriptedBackend
extends DialogueBackend
## Deterministic keyword rules: the test backend and the offline fallback.
## Every reply is built from the context alone, so whatever the NPC claims
## comes from what it actually knows.

## Intents in priority order: [intent, phrases]. A phrase matches whole words.
const INTENTS := [
	["threat", ["kill you", "hurt you", "or else", "shoot you", "beat you", "give me your money", "hand it over", "end you", "you're dead", "youre dead"]],
	["quiet", ["don't tell", "dont tell", "keep quiet", "keep it quiet", "don't report", "dont report", "don't call", "dont call",
		"between us", "you didn't see", "you didnt see", "forget what you saw", "keep your mouth shut", "say nothing"]],
	["police", ["call the police", "call the cops", "call security", "report it"]],
	["done", ["done", "finished", "it's done", "its done", "got your", "here's your", "heres your", "delivered", "made it", "we're here", "were here"]],
	["job", ["job", "work", "gig", "anything for me", "need a hand", "need help", "hiring", "earn"]],
	["yes", ["yes", "yeah", "ok", "okay", "sure", "i'm in", "im in", "i'll do it", "ill do it", "count me in", "deal"]],
	["debt", ["you owe", "pay up", "debt", "owe money", "pay what you owe", "pay back"]],
	["fence", ["sell", "fence", "what'll you give", "what will you give", "how much for", "buy this", "take this"]],
	["rent", ["rent", "room", "apartment", "place to stay"]],
	["buy", ["buy", "sell me", "i'll take", "ill take", "how much", "price", "cost", "deal", "discount", "cheaper", "i'll give you", "ill give you", "i'll pay"]],
	["who", ["who", "what did you see", "what happened", "did you see", "seen anything", "hear anything", "heard anything", "news", "gossip", "rumor", "rumors"]],
	["stop", ["stop following", "go home", "leave me", "stay here", "wait here"]],
	["follow", ["follow me", "come with me", "come along", "walk with me"]],
	["give", ["give me", "can i have", "spare"]],
	["greet", ["hi", "hello", "hey", "yo", "morning", "evening", "sup"]],
]
const GREETINGS := {
	"shopkeeper": "Welcome in. Need anything?",
	"guard": "Move along, citizen.",
	"driver": "What do you want?",
}
const FLEE_LINES := {"shopkeeper": "Take what you want, just don't hurt me!", "guard": "You're threatening an officer?"}


func reply(context: Dictionary, player_line: String) -> Dictionary:
	var said := _normalize(player_line)
	for row in INTENTS:
		for phrase in row[1]:
			if said.contains(" %s " % phrase):
				var r: Variant = call("_" + row[0], context, said)
				if r != null:
					return r
	return _default(context)


## Lowercase words padded with spaces, punctuation dropped except $ and '.
static func _normalize(line: String) -> String:
	var out := ""
	for ch in line.to_lower():
		out += ch if ch.is_valid_identifier() or ch.is_valid_int() or ch in ["$", "'"] else " "
	return " %s " % " ".join(out.split(" ", false))


static func _say(line: String, action := "say_only", args := {}) -> Dictionary:
	return {"line": line, "action": action, "args": args}


func _threat(c: Dictionary, _said: String) -> Variant:
	if not c["owes"].is_empty():
		return _say("Okay, okay! Here, it's all I've got!", "pay_debt", {"threatened": true})
	if c["player"]["hostile"] and c["npc"]["role"] in Dialogue.FOLLOWERS:
		return _say("You want trouble? Fine!", "attack")
	return _say(FLEE_LINES.get(c["npc"]["role"], "Whoa, okay! Somebody help!"), "flee", {"threatened": true})


func _quiet(c: Dictionary, _said: String) -> Variant:
	if c["witnessed"].is_empty():
		return _say("Keep quiet about what?")
	if c["player"]["opinion"] >= Dialogue.QUIET_MIN:
		return _say("Fine. I didn't see anything.", "stay_quiet")
	return _say("No chance. I'm calling it in.", "refuse")


func _done(c: Dictionary, _said: String) -> Variant:
	for j in c["my_jobs"]:
		if j["state"] == "active" and j["ready"]:
			return _say("Nice work. Here's your $%d." % j["pay"], "turn_in", {"job": j["job"]})
	for j in c["my_jobs"]:
		if j["state"] == "active":
			return _say("Not yet you're not. %s." % j["next"])
	return null


## Offers the job the player named, else the first one going.
func _job(c: Dictionary, said: String) -> Variant:
	for j in c["my_jobs"]:
		if j["state"] == "active":
			return _say("You're already doing something for me. %s." % j["next"])
	if c["jobs"].is_empty():
		return _say("Nothing for you right now.") if c["npc"]["role"] in ["fence", "crew"] or not c["my_jobs"].is_empty() else null
	var j: Dictionary = c["jobs"][0]
	for row in c["jobs"]:
		if said.contains(" %s " % row["job"]):
			j = row
	return _say("%s Pays $%d. You in?" % [j["pitch"], j["pay"]], "offer_job", {"job": j["job"]})


func _yes(c: Dictionary, _said: String) -> Variant:
	for j in c["my_jobs"]:
		if j["state"] == "offered":
			return _say("Good. Don't let me down.", "hire", {"job": j["job"]})
	return null


func _debt(c: Dictionary, _said: String) -> Variant:
	if c["owes"].is_empty():
		return null
	if c["player"]["opinion"] >= Dialogue.FRIENDLY:
		return _say("Fine, tell %s we're square." % c["owes"]["to"], "pay_debt", {"threatened": false})
	return _say("I'll pay %s when I've got it." % c["owes"]["to"], "refuse")


func _fence(c: Dictionary, said: String) -> Variant:
	var rows: Array = c["buys_stolen"]
	if rows.is_empty():
		return null
	var row: Dictionary = rows[0]
	for r in rows:
		if said.contains(" %s " % r["item"]) or said.contains(" %s " % r["name"].to_lower()):
			row = r
	var ask := _number(said)
	if ask > row["price"]:
		return _say("$%d for that? $%d, take it or leave it." % [ask, row["price"]], "refuse")
	var price: int = ask if ask > 0 else row["price"]
	return _say("$%d for the %s. Pleasure." % [price, row["name"]], "buy_stolen", {"item": row["item"], "price": price})


func _rent(c: Dictionary, _said: String) -> Variant:
	if c["rent"].is_empty():
		return null
	var price: int = c["rent"]["price"]
	if c["player"]["money"] < price:
		return _say("It's $%d a week, up front." % price)
	return _say("$%d for the week. The bed's made and the shelf is yours." % price, "rent")


func _police(c: Dictionary, _said: String) -> Variant:
	if c["witnessed"].is_empty():
		return _say("Call them about what?")
	return _say("I'm calling them right now!", "call_police")


func _buy(c: Dictionary, said: String) -> Variant:
	if c["sells"].is_empty():
		return null
	var row: Dictionary = {}
	for r in c["sells"]:
		for word in [r["item"], r["name"].to_lower()]:
			if said.contains(" %s " % word):
				row = r
	if row.is_empty():
		var menu: Array = c["sells"].map(func(r): return "%s $%d" % [r["name"], r["price"]])
		return _say("I've got %s." % ", ".join(menu))
	var offer := _number(said)
	if offer < 0:
		if said.contains(" how much ") or said.contains(" price ") or said.contains(" cost "):
			return _say("The %s is $%d." % [row["name"], row["price"]])
		offer = row["price"]
	offer = mini(offer, row["price"])
	if c["player"]["money"] < offer:
		return _say("Come back when you've got $%d." % offer)
	if offer < row["lowest"]:
		return _say("$%d? I can do $%d, no lower." % [offer, row["lowest"]], "refuse")
	return _say("Deal. $%d for the %s." % [offer, row["name"]], "sell", {"item": row["item"], "price": offer})


## The first whole number in the line, or -1.
static func _number(said: String) -> int:
	for word in said.split(" ", false):
		var digits := word.trim_prefix("$")
		if digits.is_valid_int():
			return int(digits)
	return -1


func _who(c: Dictionary, _said: String) -> Variant:
	var rumors: Array = c["rumors"].duplicate()
	if rumors.is_empty():
		return _say("Haven't seen a thing.")
	rumors.sort_custom(func(a, b): return a["severity"] > b["severity"] or a["severity"] == b["severity"] and a["ago_s"] < b["ago_s"])
	var r: Dictionary = rumors[0]
	var deed: String = Dialogue.CRIME_WORDS.get(r["crime"], r["crime"])
	if r["who_id"] == c["player"]["id"] and c["player"]["opinion"] < 0.0:
		return _say("Me? I didn't see anything.", "lie", {"about": r["crime"]})
	if r["how"] == "saw":
		return _say("I saw %s %s, with my own eyes." % [r["who"], deed])
	return _say("%s told me %s was %s." % [r.get("from", "Someone"), r["who"], deed])


func _stop(c: Dictionary, _said: String) -> Variant:
	if c["following"]:
		return _say("Alright, see you around.", "stop_following")
	return null


func _follow(c: Dictionary, _said: String) -> Variant:
	if c["following"]:
		return _say("I'm right behind you.")
	if c["npc"]["role"] in Dialogue.FOLLOWERS and c["player"]["opinion"] >= Dialogue.FRIENDLY:
		return _say("Sure, lead the way.", "follow")
	return _say("I don't even know you.", "refuse")


func _give(c: Dictionary, said: String) -> Variant:
	for item in c["npc"]["inventory"]:
		if said.contains(" %s " % item) or said.contains(" %s " % Items.display_name(item).to_lower()):
			if c["player"]["opinion"] >= Dialogue.FRIENDLY:
				return _say("Here, take it.", "give", {"item": item})
			return _say("Get your own.", "refuse")
	return _say("I've got nothing for you.", "refuse")


func _greet(c: Dictionary, _said: String) -> Variant:
	if not c["talks"].is_empty():
		return _say("Oh, it's you again. Last time you %s." % c["talks"][-1]["gist"])
	return _default(c)


func _default(c: Dictionary) -> Dictionary:
	match c["npc"]["mood"]:
		"hostile":
			return _say("Get lost.")
		"scared", "alarmed":
			return _say("Not now!")
	var rep: Dictionary = c["player"]["reputation"]
	if c["npc"]["role"] in ["fence", "crew"]:
		return _say("Word gets around. Looking for work?" if rep["street"] >= 20 else "You lost? Ask if you want work.")
	if rep["civic"] >= 15:
		return _say("Good to see you. Folks say you've been helping out.")
	if rep["street"] >= 20:
		return _say("I know who you run with. Make it quick.")
	return _say(GREETINGS.get(c["npc"]["role"], "Hey. Nice %s." % ("night" if c["time"] < "06" or c["time"] > "19" else "day")))
