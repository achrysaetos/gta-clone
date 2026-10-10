class_name Processes
## Repetition lives here, never in programs. A row runs for each mind on that
## mind's Senses slice (every 0.2 s) until it does something, then rests for
## `rest_min` game minutes, scaled by the mind's traits. What a row does is a
## function here, matched by id; programs it makes go through Interp.
##
## Process := {id, every_min, guard: Pred, body: {macro, args}, subject: Ent}
## e.g. tend shift_roster presence gossip business_books patrol grow

## id -> Process row
const ROWS := {
	# An idle mind passes what it knows to an idle neighbor who has not heard
	# it: stories in the store (through inform) to anyone, and the brain's
	# crime memories and company to its own faction.
	# 12.8 game minutes is the 8 s that a chat used to cool down for.
	&"gossip": {"rest_min": 12.8, "pace_trait": "chat_cooldown"},
}
## How sure a mind must be of a story to pass it on.
const PASS_ON_AT := 0.3


static func tick(agency: Agency, interp: Interp, mind: int) -> void:
	var view := interp.store
	var now := view.now_min()
	for id in ROWS:
		if now < agency.rest_until(id, mind):
			continue
		var did := false
		match id:
			&"gossip": did = _gossip(interp, mind)
		if did:
			var brain := _brain(view, mind)
			var pace: float = brain.trait_value(ROWS[id]["pace_trait"], 1.0) if brain else 1.0
			agency.rest(id, mind, now + ROWS[id]["rest_min"] * pace)


static func _brain(view: Store, mind: int) -> NpcBrain:
	var n := view.node_of(mind)
	return n.get_node_or_null("Brain") if n else null


## True when the mind told someone something.
static func _gossip(interp: Interp, mind: int) -> bool:
	var view := interp.store
	var brain := _brain(view, mind)
	if brain == null or not brain.free_to_chat():
		return false
	var stories := view.edges(mind, &"knows")
	var ids := stories.keys().filter(func(i): return stories[i] >= PASS_ON_AT)
	ids.sort()
	if brain.memory.is_empty() and ids.is_empty() and brain.lonely < NpcBrain.LONELY / 2.0:
		return false
	var reach: float = NpcBrain.CHAT_RANGE * brain.trait_value("chat_range", 1.0)
	for other in Crowd.near(brain.get_tree(), brain.body.global_position, reach):
		if other == brain.body or not other.is_in_group("npc") or other.global_position.distance_to(brain.body.global_position) > reach:
			continue
		var them: NpcBrain = other.get_node_or_null("Brain")
		if them == null or not them.free_to_listen():
			continue
		var them_e := view.eid_of(other)
		var news: Array = ids.filter(func(i): return them_e >= 0 and not view.knows(them_e, i))
		# Crime memories and idle company stay among neighbors of one faction.
		var kin: bool = other.faction == brain.body.faction and them.free_to_chat()
		var fresh: bool = kin and brain.memory.any(func(m): return not them.knows(m))
		var company: bool = kin and brain.memory.is_empty() and ids.is_empty()
		if news.is_empty() and not fresh and not company:
			continue
		if not news.is_empty():
			var prog: Variant = IR.Program.parse({"steps": [{"op": &"inform", "who": them_e, "info": news[0]}]}, {})
			if prog is IR.Program:
				interp.submit(mind, prog, &"process")
		brain.chat_with(them, not news.is_empty(), kin)
		return true
	return false
