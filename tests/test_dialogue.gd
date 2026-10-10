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
		{"line": "I'll give you $5 for the medkit.", "reply": {"line": "Make it $18.", "action": "sell", "args": {"item": "medkit", "price": 18}}},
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
	_serve(h, server, JSON.stringify({"prompt": "<s>CONTEXT: {}\nNOW:<|im_end|>\n<|im_start|>assistant\n"}), got)
	_serve(h, server, "{}", got)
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
	h.check(got.size() == 4 and got[0].begins_with("GET /v1/models"), "probed /v1/models")
	var warm: String = got[1] if got.size() == 4 else ""
	h.check(warm.begins_with("POST /apply-template") and warm.contains("Marta") and not warm.contains("Twenty"), "opening the chat templated her context")
	h.check(got.size() == 4 and got[2].begins_with("POST /completion") and got[2].contains("\"prompt\":\"<s>CONTEXT: {}\\nNOW:\"") and got[2].contains("\"n_predict\":0"),
		"and warmed the server with it, cut where the reply goes on")
	var req: String = got[-1] if got.size() == 4 else ""
	var head: String = req.substr(req.find("CONTEXT:"), req.find("NOW:") - req.find("CONTEXT:"))
	h.check(head != "" and warm.contains(head), "the reply's prompt starts with what was warmed, so the cache holds")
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


## Answers one request on `server` as a chunked event stream of chat deltas,
## a few frames apart, the way llama-server streams.
func _stream(h: GameHarness, server: TCPServer, pieces: Array, got: Array, frames_apart := 8) -> void:
	var peer: StreamPeerTCP = null
	var data := PackedByteArray()
	for i in 600:
		if peer == null and server.is_connection_available():
			peer = server.take_connection()
		if peer:
			peer.poll()
			var n := peer.get_available_bytes()
			if n > 0:
				data.append_array(peer.get_data(n)[1])
			var text := data.get_string_from_utf8()
			var head := text.find("\r\n\r\n")
			var m := RegEx.create_from_string("(?i)content-length: *(\\d+)").search(text)
			if head >= 0 and data.size() - head - 4 >= (int(m.get_string(1)) if m else 0):
				got.append(text)
				break
		await h.tree.process_frame
	if peer == null:
		return
	peer.put_data("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n".to_utf8_buffer())
	var events: Array = pieces.map(func(p): return "data: %s\n\n" % JSON.stringify({"choices": [{"index": 0, "delta": {"content": p}}]}))
	events.append("data: [DONE]\n\n")
	for e in events:
		var b: PackedByteArray = e.to_utf8_buffer()
		peer.put_data(("%x\r\n" % b.size()).to_utf8_buffer() + b + "\r\n".to_utf8_buffer())
		for f in frames_apart:
			await h.tree.process_frame
	peer.put_data("0\r\n\r\n".to_utf8_buffer())
	await h.tree.process_frame
	peer.disconnect_from_host()


func test_a_reply_streams_into_the_bubble(h: GameHarness) -> void:
	var server := TCPServer.new()
	h.check_eq(server.listen(0, "127.0.0.1"), OK, "fake server listening")
	var http := HttpBackend.new("http://127.0.0.1:%d" % server.get_local_port())
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	await DialogueScenes.stand_by(h, marta)
	h.player.money = 100
	var till := h.world.economy.balance("shop")
	Talk.backend = http
	await h.tap("talk")
	var got := []
	_serve(h, server, "{}", [])
	_stream(h, server, ["{\"line\": \"", "Twenty", " it", " is,", " \\\"friend\\\".", "\", \"action\": \"sell\", \"args\": {\"item\": \"medkit\", \"price\": 20}}"], got)
	var final := []
	Talk.replied.connect(func(_b, r): final.append(r), CONNECT_ONE_SHOT)
	await _type(h, "Twenty for the medkit?")
	var bubbles := []
	var waiting := []
	for i in 300:
		if not final.is_empty():
			break
		for c in marta.get_children():
			if c is Label3D and c.has_meta("talk_bubble") and (bubbles.is_empty() or bubbles[-1] != c.text):
				bubbles.append(c.text)
				if c.text == "Twenty it":
					h.shot("dialogue2_streaming")
		if Talk.box and Talk.box._waiting.visible and (waiting.is_empty() or waiting[-1] != Talk.box._waiting.text):
			waiting.append(Talk.box._waiting.text)
		await h.step()
	h.note("bubble: %s; box: %s; first word %d ms of %d ms" % [str(bubbles), str(waiting), http.first_word_ms, http.last_ms])
	h.check(got.size() == 1 and got[0].contains("\"stream\":true"), "asked the server to stream")
	h.check(got.size() == 1 and got[0].find("\"line\":{") >= 0 and got[0].find("\"line\":{") < got[0].find("\"args\":{"), "with the line before the args in the schema, so it streams early")
	h.check(got.size() == 1 and got[0].contains("\"sell\"") and not got[0].contains("\"attack\""), "offered only what the world allows: sell, not attack")
	var line := "Twenty it is, \"friend\"."
	h.check(not final.is_empty() and final[0]["line"] == line, "the whole line arrived: %s" % str(final))
	h.check(bubbles.has("Twenty") and bubbles.has("Twenty it is,"), "words appeared in the bubble as they streamed")
	h.check(waiting.has("Marta: Twenty it"), "and in the chat box")
	h.check(http.first_word_ms >= 0 and http.first_word_ms < http.last_ms, "the first word came before the reply finished")
	h.check_eq(h.world.economy.balance("shop") - till, 20, "the action parsed from the finished stream ran")
	server.stop()
	_scripted()


func _wait_opener(h: GameHarness, seconds: float) -> Array:
	var got := []
	var cb := func(brain: NpcBrain, o: Dictionary): got.append([brain.body.persist_id, o["kind"], o["line"]])
	Talk.spoke_first.connect(cb)
	for i in int(seconds * 60):
		if not got.is_empty():
			break
		await h.step()
	Talk.spoke_first.disconnect(cb)
	return got


func test_a_vendor_calls_out_a_deal_the_player_can_take(h: GameHarness) -> void:
	_scripted()
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	DialogueScenes.freeze(marta)
	h.player.money = 60
	await DialogueScenes.stand_by(h, marta, 2.5)
	var heard := await _wait_opener(h, 3.0)
	h.note(str(heard))
	if not h.check(heard.size() == 1 and heard[0][0] == "npc_shopkeeper" and heard[0][1] == "vendor", "Marta called out a deal unprompted"):
		return
	var m := RegEx.create_from_string("^(.+), just \\$(\\d+)").search(heard[0][2])
	var row: Dictionary = Talk.dialogue.stock(marta.get_node("Brain"), 0.0).filter(func(r): return m and r["name"] == m.get_string(1))[0]
	var deal := int(m.get_string(2))
	h.check(deal <= h.player.money, "one the player can afford")
	h.check(deal >= row["lowest"] and deal < row["price"], "a real deal: $%d between her floor $%d and list $%d" % [deal, row["lowest"], row["price"]])
	h.check(h.world.hud.notices().has("Marta: " + heard[0][2]), "in the HUD feed")
	h.shot("dialogue2_vendor_opener")
	h.check(await _wait_opener(h, Talk.OPENER_GAP + 2.0) == [], "she does not repeat herself")
	await DialogueScenes.stand_by(h, marta)
	await h.tap("talk")
	if not h.check(Talk.box != null, "T opened the chat"):
		return
	h.check(Talk.box.lines()[0] == "Marta: " + heard[0][2], "the chat opens on what she called out")
	var till := h.world.economy.balance("shop")
	var reply := await _ask(h, marta, "I'll take the %s for $%d" % [row["name"].to_lower(), deal])
	h.check_eq(h.world.economy.balance("shop") - till, deal, "the deal she offered is the price she took: %s" % reply)
	await _key(h, KEY_ESCAPE)


func test_witnesses_and_friends_speak_first(h: GameHarness) -> void:
	_scripted()
	var priya := await DialogueScenes.witness(h, 0.0)
	var heard := await _wait_opener(h, 2.0)
	h.note(str(heard))
	h.check(heard.size() == 1 and heard[0][1] == "witness" and heard[0][2].contains("smashing things up"), "the witness confronts the player about what she saw")
	priya.global_position = Vector3(36, 0.15, 30)
	var jonah: Humanoid = Game.entity("npc_ped_1")
	DialogueScenes.freeze(jonah)
	jonah.global_position = h.player.global_position + Vector3(0, 0, 1.5)
	(jonah.get_node("Brain") as NpcBrain).opinions["player"] = 50.0
	h.check(await _wait_opener(h, 5.0) == [], "one opener at a time: Jonah waits his turn")
	heard = await _wait_opener(h, Talk.OPENER_GAP)
	h.note(str(heard))
	h.check(heard.size() == 1 and heard[0][0] == "npc_ped_1" and heard[0][1] == "friend", "then Jonah greets his friend")
	await DialogueScenes.stand_by(h, jonah)
	await h.tap("talk")
	await _ask(h, jonah, "Good to see you. My name is Sam, by the way.")
	await _key(h, KEY_ESCAPE)
	Talk.reset_openers()
	heard = await _wait_opener(h, 2.0)
	h.note(str(heard))
	h.check(heard.size() == 1 and heard[0][2].begins_with("Hey, Sam!"), "next time by the name the player gave him")


func test_a_mourner_mentions_the_death(h: GameHarness) -> void:
	_scripted()
	var mourner := await DialogueScenes.mourner(h)
	if not h.check(mourner != null, "found a resident with family"):
		return
	var brain: NpcBrain = mourner.get_node("Brain")
	var victim: String = DialogueScenes.names["$victim"]
	h.check(brain.mourning(), "%s mourns %s" % [mourner.display_name, victim])
	var heard := await _wait_opener(h, 2.0)
	h.note(str(heard))
	h.check(heard.size() == 1 and heard[0][1] == "grief", "the mourner speaks first")
	h.shot("dialogue2_mourner_opener")
	h.check(heard.size() == 1 and heard[0][2].contains(victim) and heard[0][2].contains("Ruth"), "about who died and who did it")


func test_a_follower_keeps_following_after_load(h: GameHarness) -> void:
	_scripted()
	await h.set_hour(4.0)
	var priya: Humanoid = Game.entity("npc_ped_2")
	DialogueScenes.freeze(priya)
	priya.global_position = Vector3(36, 0.15, 7.5)
	(priya.get_node("Brain") as NpcBrain).opinions["player"] = 50.0
	await DialogueScenes.stand_by(h, priya)
	await h.tap("talk")
	await _ask(h, priya, "Come with me.")
	await _key(h, KEY_ESCAPE)
	h.check_eq(priya.get_node("Brain").state, NpcBrain.State.FOLLOW, "she follows")
	SaveSystem.save("test_follow")
	await SaveSystem.load_slot("test_follow")
	priya = Game.entity("npc_ped_2")
	var brain: NpcBrain = priya.get_node("Brain")
	h.check_eq(brain.state, NpcBrain.State.FOLLOW, "still following after load")
	h.check(brain.following(), "and knows whom")
	var start := priya.global_position
	await h.walk_to(h.player.global_position + Vector3(-8, 0, 0), 8.0)
	await h.seconds(3.0)
	h.check(priya.global_position.distance_to(start) > 4.0 and priya.global_position.distance_to(h.player.global_position) < 4.0,
		"she walked after the player (%.1f m from them)" % priya.global_position.distance_to(h.player.global_position))
