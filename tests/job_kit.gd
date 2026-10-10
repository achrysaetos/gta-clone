class_name JobKit
extends RefCounted
## Shared moves for tests/test_jobs.gd and tests/test_heist.gd: talking to an
## NPC through the chat box, facing things, and the hold-E verb picker.


## Opens a chat with `npc` (T) if none is open, says `line`, and returns the
## validated reply {line, action, args} ({} if none came).
static func ask(h: GameHarness, npc: Humanoid, line: String) -> Dictionary:
	Talk.backend = ScriptedBackend.new()
	if Talk.partner == null or Talk.partner.body != npc:
		await close(h)
		DialogueScenes.freeze(npc)
		await DialogueScenes.stand_by(h, npc)
		await h.tap("talk")
		if not h.check(Talk.partner != null and Talk.partner.body == npc, "T opened a chat with %s" % npc.display_name):
			return {}
	var got := []
	var cb := func(brain: NpcBrain, reply: Dictionary): if brain.body == npc: got.append(reply)
	Talk.replied.connect(cb)
	await _type(h, line)
	for i in 120:
		if not got.is_empty():
			break
		await h.step()
	Talk.replied.disconnect(cb)
	if got.is_empty():
		h.check(false, "%s answered \"%s\"" % [npc.display_name, line])
		return {}
	h.note("%s: %s  [%s]" % [npc.display_name, got[0]["line"], got[0]["action"]])
	return got[0]


static func close(h: GameHarness) -> void:
	if Talk.box:
		await _key(h, KEY_ESCAPE)
		await h.step(2)


static func _type(h: GameHarness, text: String) -> void:
	for ch in text:
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = ch.unicode_at(0)
		Input.parse_input_event(ev)
	await h.step(1)
	await _key(h, KEY_ENTER)


static func _key(h: GameHarness, code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await h.step(1)


## Stands the player `back` metres from `target` on the side of `from`, facing it.
static func face(h: GameHarness, target: Vector3, from: Vector3, back := 1.0) -> void:
	var dir := target - from
	dir.y = 0.0
	dir = dir.normalized()
	h.player.global_position = Vector3(target.x, h.player.global_position.y, target.z) - dir * back + Vector3.UP * 0.1
	h.player.rotation.y = atan2(-dir.x, -dir.z)
	h.player.velocity = Vector3.ZERO
	await h.step(3)


## Holds E to open the picker, steps to the option whose label starts with
## `prefix` using X, and lets go. Returns whether that option was there.
static func pick(h: GameHarness, prefix: String) -> bool:
	var pc: PlayerController = h.player.get_node("Controller")
	h.press("interact")
	await h.seconds(PlayerController.PICKER_HOLD + 0.1)
	var found := false
	var seen: Array = pc.picker.map(func(o): return o["label"])
	for i in pc.picker.size():
		if pc.picker[pc.picked]["label"].begins_with(prefix):
			found = true
			break
		await h.tap("weapon_next")
	await h.step(2)
	h.release("interact")
	await h.step(2)
	return h.check(found, "the picker offered \"%s\" (had %s)" % [prefix, str(seen)])


static func prop(kind: String, near: Vector3) -> Destructible:
	var best: Destructible = null
	for id in Game.entities():
		var e = Game.entity(id)
		if e is Destructible and e.kind == kind and (best == null or e.global_position.distance_to(near) < best.global_position.distance_to(near)):
			best = e
	return best


static func career(h: GameHarness) -> Career:
	return h.world.economy.career
