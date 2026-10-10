class_name Openers
extends RefCounted
## NPCs who speak first. Each row reads the same context a backend sees
## (Dialogue.context) and returns a line, or "" when it has nothing to say,
## so an opener can only mention what the NPC actually knows. Rows are tried
## in order; the first line wins.

## [kind, method]
const ROWS := [
	["grief", "_grief"],
	["witness", "_witness"],
	["friend", "_friend"],
	["vendor", "_vendor"],
]
## Deaths and crimes older than this are not brought up unprompted.
const GRIEF_HOURS := 48
const WITNESS_SECONDS := 600


## {kind, line} for the first row with something to say, or {}.
func pick(c: Dictionary) -> Dictionary:
	if c["npc"]["mood"] == "scared":
		return {}
	for row in ROWS:
		var line: String = call(row[1], c)
		if line != "":
			return {"kind": row[0], "line": line}
	return {}


func _grief(c: Dictionary) -> String:
	var deaths: Array = c["life"]["deaths"].duplicate()
	deaths.reverse()
	for d in deaths:
		if d["was_my"] == "" or d["ago_h"] > GRIEF_HOURS:
			continue
		if d["killer"] == "you":
			return "You killed %s. My %s. I won't forget it." % [d["who"], d["was_my"]]
		if d["killer"].begins_with("nobody"):
			return "%s is gone. I keep expecting to see them on the corner." % d["who"]
		return "%s is dead. %s did it, and nobody's doing a thing." % [d["who"], d["killer"]]
	return ""


func _witness(c: Dictionary) -> String:
	var rumors: Array = c["rumors"].filter(func(r): return r["how"] == "saw" and r["who_id"] == c["player"]["id"] and r["ago_s"] < WITNESS_SECONDS)
	if rumors.is_empty():
		return ""
	var deed: String = Dialogue.CRIME_WORDS.get(rumors[-1]["crime"], rumors[-1]["crime"])
	if not c["witnessed"].is_empty():
		return "Hey! I saw you %s. I'm calling it in." % deed
	if c["player"]["opinion"] >= Dialogue.FRIENDLY:
		return "I saw you %s back there. What was that about?" % deed
	return "I saw you %s. I know your face now." % deed


func _friend(c: Dictionary) -> String:
	if c["player"]["opinion"] < Dialogue.FRIENDLY:
		return ""
	var known: String = c["player"].get("known_as", "")
	var hello := "Hey, %s!" % known if known != "" else "Hey, it's you!"
	if not c["talks"].is_empty():
		return "%s Last time you %s." % [hello, c["talks"][-1]["gist"]]
	return "%s Good to see you." % hello


## A deal halfway between the list price and the haggling floor, on the item
## with the most room that the player can afford.
func _vendor(c: Dictionary) -> String:
	var rows: Array = c["sells"].filter(func(r): return (r["price"] + r["lowest"]) / 2 <= c["player"]["money"])
	if rows.is_empty() or c["player"]["hostile"]:
		return ""
	var best: Dictionary = rows[0]
	for r in rows:
		if r["price"] - r["lowest"] > best["price"] - best["lowest"]:
			best = r
	var deal: int = (best["price"] + best["lowest"]) / 2
	if c["npc"]["role"] in Goods.DEALERS:
		return "Psst. %s, $%d. Today only." % [best["name"], deal]
	return "%s, just $%d for you today!" % [best["name"], deal]
