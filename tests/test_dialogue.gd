extends RefCounted
## Talking to NPCs: the chat opens on T, replies are grounded in what the NPC
## knows, and the one action a reply carries has a real effect or none.

const TAPE := "user://test_dialogue_tape.json"


func _scripted() -> void:
	Talk.backend = ScriptedBackend.new()


## Types into the focused chat box as key events, then presses Enter.
func _type(h: GameHarness, text: String) -> void:
	for ch in text:
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = ch.unicode_at(0)
		Input.parse_input_event(ev)
	await h.step(1)
	await _key(h, KEY_ENTER)


func _key(h: GameHarness, code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await h.step(1)


## Says a line through the chat box and returns the NPC's reply line ("" if
## none arrived within `timeout`).
func _ask(h: GameHarness, npc: Humanoid, line: String, timeout := 2.0) -> String:
	var got := []
	var cb := func(brain: NpcBrain, reply: Dictionary): if brain.body == npc: got.append(reply["line"])
	Talk.replied.connect(cb)
	await _type(h, line)
	for i in int(timeout * 60):
		if not got.is_empty():
			break
		await h.step()
	Talk.replied.disconnect(cb)
	return got[0] if not got.is_empty() else ""


func test_t_opens_a_chat_and_the_npc_stops_to_talk(h: GameHarness) -> void:
	_scripted()
	var priya: Humanoid = Game.entity("npc_ped_2")
	var brain: NpcBrain = priya.get_node("Brain")
	await h.seconds(1.5)
	await DialogueScenes.stand_by(h, priya, 1.6)
	await h.tap("talk")
	h.check(Talk.partner == brain, "T opened a conversation with the nearest NPC")
	h.check(Talk.box != null, "the chat box is open")
	h.check_eq(brain.state, NpcBrain.State.TALK, "she is talking")
	var at := priya.global_position
	var me := h.player.global_position
	var reply := await _ask(h, priya, "hey there, walk with me? wasd")
	h.check(reply != "", "she replied")
	h.check(h.world.hud.notices().has("Priya: " + reply), "in the HUD feed")
	h.check(priya.get_children().any(func(c): return c is Label3D and c.has_meta("talk_bubble") and c.text == reply), "and in a speech bubble")
	h.check(Talk.box.lines().any(func(l): return l == "Priya: " + reply), "and in the chat log")
	h.shot("dialogue_chat_open")
	await h.seconds(2.5)
	h.check(priya.global_position.distance_to(at) < 0.3, "her routine paused while talking (moved %.2f m)" % priya.global_position.distance_to(at))
	h.check(h.player.global_position.distance_to(me) < 0.3, "typing did not walk the player")
	await _key(h, KEY_ESCAPE)
	h.check(Talk.box == null and Talk.partner == null, "Esc closed the chat")
	h.check(not h.tree.paused, "Esc did not also pause the game")
	h.check_eq(brain.state, NpcBrain.State.ROUTINE, "she went back to her routine")
	await h.seconds(3.0)
	h.check(priya.global_position.distance_to(at) > 1.5, "and walked on (moved %.2f m)" % priya.global_position.distance_to(at))


func test_haggling_moves_the_real_till_and_price(h: GameHarness) -> void:
	_scripted()
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	await DialogueScenes.stand_by(h, marta)
	h.player.money = 100
	var till := h.world.economy.balance("shop")
	await h.tap("talk")
	h.check(Talk.partner == marta.get_node("Brain"), "talking to Marta")
	h.check(h.focus() == null, "no shelf prompt competes with the chat")
	var low := await _ask(h, marta, "I'll give you $5 for the medkit")
	h.check(low.contains("$18"), "a lowball gets her real floor as a counter: %s" % low)
	h.check_eq(h.world.economy.balance("shop"), till, "no sale, till untouched")
	h.check_eq(h.player.money, 100, "no sale, cash untouched")
	var deal := await _ask(h, marta, "Fine, I'll give you $20 for the medkit")
	h.check(deal.begins_with("Deal"), "she took $20: %s" % deal)
	h.check_eq(h.world.economy.balance("shop") - till, 20, "the till got the haggled price")
	h.check_eq(h.player.money, 80, "the player paid the haggled price, not the list $25")
	h.check("medkit" in h.player.inventory, "the medkit changed hands")
	h.check((Game.entity("pickup_medkit_1") as Pickup).taken, "off the shelf")
	h.shot("dialogue_haggle")


func _plead(h: GameHarness, prior: float, backend: DialogueBackend = ScriptedBackend.new()) -> Dictionary:
	Talk.backend = backend
	var priya := await DialogueScenes.witness(h, prior)
	var brain: NpcBrain = priya.get_node("Brain")
	var reports := []
	Events.crime_reported.connect(func(who, crime): reports.append([who, crime["type"]]))
	h.check_eq(brain.state, NpcBrain.State.REPORT, "she saw it and is about to report")
	await h.tap("talk")
	h.check(Talk.partner == brain, "caught her before she called")
	await h.seconds(4.0)
	h.check(reports.is_empty(), "she holds the report while talking")
	var reply := await _ask(h, priya, "Please, don't tell anyone. Keep it between us.")
	await _key(h, KEY_ESCAPE)
	await h.seconds(4.0)
	return {"reply": reply, "reported": reports.any(func(r): return r[0] == priya), "case": h.world.law.has_case("player"), "opinion": brain.opinions["player"]}


func test_a_friendly_witness_keeps_quiet(h: GameHarness) -> void:
	var r := await _plead(h, 40.0)
	h.note("opinion after the crime %.0f, reply %s" % [r["opinion"], r["reply"]])
	h.check(r["opinion"] >= Dialogue.QUIET_MIN, "still likes the player")
	h.check(not r["reported"], "the friend never reported it")
	h.check(not r["case"], "the law has no case")


func test_a_stranger_witness_reports_anyway(h: GameHarness) -> void:
	var r := await _plead(h, 0.0)
	h.note("opinion after the crime %.0f, reply %s" % [r["opinion"], r["reply"]])
	h.check(r["opinion"] < Dialogue.QUIET_MIN, "a stranger holds the vandalism against the player")
	h.check(r["reported"], "the stranger reported it after the talk")
	h.check(r["case"], "the law opened a case")


func test_a_lenient_model_cannot_buy_a_strangers_silence(h: GameHarness) -> void:
	var yes := {"line": "Sure, my lips are sealed.", "action": "stay_quiet", "args": {}}
	var r := await _plead(h, 0.0, DialogueTape.replaying([{"line": "Please, don't tell anyone. Keep it between us.", "reply": yes}]))
	h.check(r["reported"], "the opinion threshold overrules the model: reported")
	h.check(r["case"], "the law opened a case")
	_scripted()


func test_a_threat_is_an_assault_others_witness(h: GameHarness) -> void:
	_scripted()
	var jonah := await DialogueScenes.threat(h)
	var priya: Humanoid = Game.entity("npc_ped_2")
	var crimes := []
	Events.crime_committed.connect(func(c): crimes.append(c))
	await h.tap("talk")
	h.check(Talk.partner == jonah.get_node("Brain"), "talking to Jonah")
	var reply := await _ask(h, jonah, "Give me your money or else.")
	h.note("Jonah: " + reply)
	h.check(crimes.any(func(c): return c["type"] == "assault" and c["actor"] == h.player), "the threat was an assault on record")
	h.check(Talk.partner == null, "Jonah broke off the conversation")
	h.check_eq(jonah.get_node("Brain").state, NpcBrain.State.FLEE, "Jonah runs")
	h.check((priya.get_node("Brain") as NpcBrain).remembers("saw_assault", "player"), "Priya saw it happen")
	h.check((priya.get_node("Brain") as NpcBrain).hostile_to("player"), "and turned against the player")


func test_a_resident_names_who_they_heard_about(h: GameHarness) -> void:
	_scripted()
	await h.set_hour(4.0)
	var priya: Humanoid = Game.entity("npc_ped_2")
	var jonah: Humanoid = Game.entity("npc_ped_1")
	DialogueScenes.freeze(priya)
	priya.global_position = Vector3(36, 0.15, 7.5)
	await DialogueScenes.stand_by(h, priya)
	await h.tap("talk")
	var before := await _ask(h, priya, "Who did you see around here lately?")
	h.check(not before.contains("Ruth"), "she knows nothing yet: %s" % before)
	var story := {"kind": "saw_murder", "subject": "npc_driver_1", "pos": [0, 0, 0], "time": 0.0, "severity": 3.0}
	h.check((priya.get_node("Brain") as NpcBrain).hear(story, jonah.get_node("Brain")), "Jonah told her about Ruth")
	var after := await _ask(h, priya, "Who did you see around here lately?")
	h.check(after.contains("Ruth") and after.contains("Jonah") and after.contains("killing"), "she passes on the real rumor and its source: %s" % after)


func test_an_invalid_action_degrades_to_talk(h: GameHarness) -> void:
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	await DialogueScenes.stand_by(h, marta)
	h.player.money = 100
	var till := h.world.economy.balance("shop")
	var asks := "the medkit, the soda or the watch?"
	var turns := [
		{"line": asks, "reply": {"line": "Have a medkit on the house.", "action": "give", "args": {"item": "medkit"}}},
		{"line": asks, "reply": {"line": "Poof.", "action": "teleport", "args": {}}},
		{"line": asks, "reply": {"line": "A dollar, sure.", "action": "sell", "args": {"item": "medkit", "price": 1}}},
		{"line": asks, "reply": {"line": "Two watches!", "action": "sell", "args": {"item": "watch", "price": "lots"}}},
		{"line": asks, "reply": {"action": "sell", "args": {"item": "soda", "price": 3}}},
		{"line": "What have you got?", "reply": {"line": "Soda, sold!", "action": "sell", "args": {"item": "soda", "price": 3}}},
	]
	Talk.backend = DialogueTape.replaying(turns)
	await h.tap("talk")
	for t in turns:
		var reply := await Talk.say(t["line"])
		h.check_eq(reply["action"], "say_only", "%s degrades" % str(t["reply"]))
		h.check(reply.has("degraded"), "and says why: %s" % reply.get("degraded", ""))
	h.check_eq(Talk.dialogue.validate("not json", marta.get_node("Brain"), h.player, "")["action"], "say_only", "a non-object degrades")
	h.check_eq(h.world.economy.balance("shop"), till, "the till never moved")
	h.check_eq(h.player.money, 100, "nobody paid")
	h.check(h.player.inventory.is_empty(), "nothing changed hands")
	_scripted()


func test_the_npc_remembers_the_last_conversation(h: GameHarness) -> void:
	_scripted()
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	await DialogueScenes.stand_by(h, marta)
	h.player.money = 50
	await h.tap("talk")
	var first := await _ask(h, marta, "hello")
	h.check(not first.contains("Last time"), "first meeting: %s" % first)
	await _ask(h, marta, "I want to buy a soda")
	await _key(h, KEY_ESCAPE)
	SaveSystem.save("test_dialogue")
	await SaveSystem.load_slot("test_dialogue")
	marta = Game.entity("npc_shopkeeper")
	h.check(marta.get_node("Brain").talks.any(func(t): return t["gist"] == "bought Soda for $3"), "the gist survived save and load")
	await DialogueScenes.stand_by(h, marta)
	await h.tap("talk")
	var again := await _ask(h, marta, "hello again")
	h.check(again.contains("bought Soda for $3"), "she brings it up: %s" % again)


## Records a haggle, rebuilds the world, and replays the tape: same lines,
## same money moved.
func test_a_recorded_conversation_replays_exactly(h: GameHarness) -> void:
	var lines := ["hello", "I'll give you $19 for the medkit", "how much is the watch?"]
	var tape := DialogueTape.recording(ScriptedBackend.new())
	var runs := []
	for run in 2:
		if run == 1:
			await h.world.rebuild(h.world.world_seed)
			await h.step(5)
		Talk.backend = tape if run == 0 else DialogueTape.load_file(TAPE)
		var marta: Humanoid = Game.entity("npc_shopkeeper")
		await DialogueScenes.stand_by(h, marta)
		h.player.money = 100
		var till := h.world.economy.balance("shop")
		await h.tap("talk")
		var said := []
		for l in lines:
			said.append(await _ask(h, marta, l))
		runs.append({"said": said, "till": h.world.economy.balance("shop") - till, "money": h.player.money})
		await _key(h, KEY_ESCAPE)
		if run == 0:
			tape.save_file(TAPE)
	h.note(str(runs))
	h.check_eq(tape.turns.size(), lines.size(), "every turn recorded")
	h.check_eq(runs[1], runs[0], "the replay matches the recording")
	h.check_eq(runs[0]["till"], 19, "the recorded haggle sold at $19")
	_scripted()


func test_http_backend_talks_to_an_openai_compatible_server(h: GameHarness) -> void:
	var server := TCPServer.new()
	h.check_eq(server.listen(0, "127.0.0.1"), OK, "fake server listening")
	var url := "http://127.0.0.1:%d" % server.get_local_port()
	var http := HttpBackend.new(url)
	var got := []
	_serve(h, server, "{\"object\":\"list\",\"data\":[{\"id\":\"local\"}]}", got)
	h.check(await http.probe(), "probe sees the server")
	var content := JSON.stringify({"line": "Twenty it is.", "action": "sell", "args": {"item": "medkit", "price": 20}})
	_serve(h, server, JSON.stringify({"choices": [{"message": {"role": "assistant", "content": content}}]}), got)
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	await DialogueScenes.stand_by(h, marta)
	h.player.money = 100
	var till := h.world.economy.balance("shop")
	Talk.backend = http
	await h.tap("talk")
	var reply := await _ask(h, marta, "Twenty for the medkit?", 5.0)
	h.check_eq(reply, "Twenty it is.", "the model's line came through")
	h.check_eq(h.world.economy.balance("shop") - till, 20, "and its validated sale ran")
	h.check(got.size() == 2 and got[0].begins_with("GET /v1/models"), "probed /v1/models")
	var req: String = got[-1] if got.size() == 2 else ""
	h.check(req.begins_with("POST /v1/chat/completions"), "posted a chat completion")
	h.check(req.contains("\"json_schema\"") and req.contains("Marta") and req.contains("Twenty for the medkit?"), "with the schema, the context and the line")
	h.check(req.contains("\"enable_thinking\":false"), "with thinking off")
	h.check_eq(HttpBackend.parse_response("{\"choices\":[{\"message\":{\"content\":\"not json\"}}]}"), {}, "garbage content parses to nothing")
	var thought := JSON.stringify({"choices": [{"message": {"content": "<think>hmm</think>\n```json\n" + content + "\n```"}}]})
	h.check_eq(HttpBackend.parse_response(thought).get("action"), "sell", "leaked thinking and fences are stripped")
	for a in Dialogue.ACTIONS:
		h.check(HttpBackend.SYSTEM.contains(a + " {"), "the prompt explains %s" % a)
	http.timeout = 0.5
	var t1 := Time.get_ticks_msec()
	var slow: Dictionary = await http.reply(Talk.dialogue.context(marta.get_node("Brain"), h.player), "hello")
	h.check(slow.get("fallback", "") == "http 0" and Time.get_ticks_msec() - t1 < 1500, "a server that never answers times out into the scripted reply")
	server.stop()
	h.check(not await http.probe(), "no server, no backend")
	var t0 := Time.get_ticks_msec()
	var down: Dictionary = await http.reply(Talk.dialogue.context(marta.get_node("Brain"), h.player), "hello")
	h.check_eq(down.get("fallback"), "server down", "after a failure the dead server is skipped for the scripted reply")
	h.check(Time.get_ticks_msec() - t0 < 200, "at once")
	_scripted()


## Answers one HTTP request on `server` with `body`, recording the request.
func _serve(h: GameHarness, server: TCPServer, body: String, got: Array) -> void:
	var peer: StreamPeerTCP = null
	var data := PackedByteArray()
	for i in 300:
		if peer == null and server.is_connection_available():
			peer = server.take_connection()
		if peer:
			peer.poll()
			var n := peer.get_available_bytes()
			if n > 0:
				data.append_array(peer.get_data(n)[1])
			var text := data.get_string_from_utf8()
			var head := text.find("\r\n\r\n")
			if head >= 0:
				var m := RegEx.create_from_string("(?i)content-length: *(\\d+)").search(text)
				if data.size() - head - 4 >= (int(m.get_string(1)) if m else 0):
					got.append(text)
					var out := body.to_utf8_buffer()
					peer.put_data(("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % out.size()).to_utf8_buffer() + out)
					await h.tree.process_frame
					peer.disconnect_from_host()
					return
		await h.tree.process_frame


## Replies recorded from the local model (tools/dialogue_smoke.sh) replay in
## the same staged scenes and validate to the same actions.
func test_recorded_model_replies_replay(h: GameHarness) -> void:
	var fixture: Variant = HttpBackend._json(FileAccess.get_file_as_string("res://tests/fixtures/dialogue_live.json"))
	if not h.check(fixture is Dictionary, "fixture present"):
		return
	for i in fixture["turns"].size():
		var t: Dictionary = fixture["turns"][i]
		if i > 0:
			await h.world.rebuild(h.world.world_seed)
			await h.step(5)
		var npc := await DialogueScenes.stage(h, t["scene"])
		Talk.backend = DialogueTape.replaying([t])
		h.check(Talk.open(npc.get_node("Brain")), "%s: talking to %s" % [t["scene"], npc.display_name])
		var reply := await Talk.say(t["line"])
		Talk.close()
		h.check_eq(reply.get("line"), t["said"], "%s: same line" % t["scene"])
		h.check_eq(reply.get("action"), t["validated"], "%s: same validated action" % t["scene"])
	_scripted()
