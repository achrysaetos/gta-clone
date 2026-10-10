class_name HttpBackend
extends DialogueBackend
## An OpenAI-compatible chat server (llama.cpp llama-server) asked for a JSON
## reply constrained by reply_schema(). Talk selects it only when a configured
## URL answers. A timeout, a dead server or an unreadable reply falls back to
## the scripted backend for that turn, so the player always gets an answer.

const TIMEOUT := 20.0
## After a transport failure, skip the server for this long.
const RETRY_MS := 30000
## The server runs a 4096-token window: memories sent are cut to the newest few.
const LIST_MAX := 3
const CUT := ["rumors", "talks"]
## Fixed text first so the server's prompt cache reuses it across turns.
const SYSTEM := """You play one NPC in a small modern city game. Answer the PLAYER in character: one or two short sentences, plain modern English, money in dollars.
Use only facts in CONTEXT. Never invent people, crimes, items or prices.
CONTEXT.sells is everything you sell. CONTEXT.you_know is what you saw or heard. When asked about people or trouble, share it, and say who told you.
CONTEXT.life is your own life: if someone close to you died, it is on your mind. CONTEXT.player.known_as is the player's name, if they told you. CONTEXT.you_said_first is what you just called out to them.
player.opinion is how much you like the player: 30 or more is a friend, below 0 you dislike them.
NOW.can lists the actions possible right now. Pick one of them.
Return JSON {line, action, args}: line is what you say aloud, action is one of:
say_only {} - just talk. The default, also for questions about prices or what you have.
sell {item, price} - the player names an item in sells and offers or agrees to a price from lowest to price: hand it over at their price. An offer below lowest: refuse and name your lowest.
give {item} - a friend asks for an item in CONTEXT.npc.inventory: give it free.
refuse {} - turn down what the player asks.
lie {about} - the player asks about a crime they did themselves and you dislike them: deny seeing it (about is the crime).
follow {} - a friend asks you to come along. stop_following {} - the player lets you go.
call_police {} - report everything in CONTEXT.witnessed. report {crime} - report one witnessed crime. Use one when you won't keep quiet.
stay_quiet {} - agree not to report what you witnessed.
attack {} - your mood is hostile and the player insults or provokes you: hit them.
flee {threatened} - run away. When the player threatens to hurt you, flee with threatened true.
offer_job {job} - the player asks for work: propose one job from CONTEXT.jobs, using its pitch.
hire {job} - the player says yes to a job you offered (CONTEXT.my_jobs, state offered).
turn_in {job} - the player is back from a job of yours marked ready (CONTEXT.my_jobs): take what they bring and pay them.
buy_stolen {item, price} - the player wants to sell you an item in CONTEXT.buys_stolen: buy it, price at most what is listed.
pay_debt {threatened} - hand over what CONTEXT.owes says you owe. threatened true if the player threatened you.
rent {} - a landlord renting the player the apartment for a week (CONTEXT.rent).
The action must match the line: if you agree to sell, keep quiet, follow or flee, use that action.
The game checks every action against the world and ignores impossible ones."""

var base_url := ""
var model := "local"
var fallback: DialogueBackend = ScriptedBackend.new()
## Seconds a reply may take before this turn falls back.
var timeout := TIMEOUT
## Milliseconds the last server round trip took, and until its first spoken
## word streamed in (-1 when no word streamed).
var last_ms := 0
var first_word_ms := -1
## llama-server's timings for the last reply (prompt_n, prompt_ms, ...), or {}.
var last_timings := {}
var _down_until := 0


func _init(url := "") -> void:
	base_url = url.trim_suffix("/")


## The JSON schema the server constrains its output to: one branch per
## action in `can` (Dialogue.available: action -> allowed values per string or
## bool argument), each with its own arguments required. The model cannot
## name an action or an item the world rules out right now; prices stay free
## and validation still has the last word. The action comes first, a few
## tokens, then the line, which streams; the arguments come last. (With the
## line first the model talked itself out of fleeing a threat: 22 of 33 eval
## scenes met expectations against 30 of 33 action-first.)
static func reply_schema(can: Dictionary = {}) -> Dictionary:
	if can.is_empty():
		for action in Dialogue.ACTIONS:
			can[action] = {}
	var branches := []
	for action in can:
		var props := {}
		for k in Dialogue.ACTIONS[action]["args"]:
			var t: int = Dialogue.ACTIONS[action]["args"][k]
			props[k] = {"type": {TYPE_INT: "integer", TYPE_BOOL: "boolean"}.get(t, "string")}
			if can[action].has(k):
				props[k]["enum"] = can[action][k]
			elif k == "item":
				props[k]["enum"] = Items.DEFS.keys()
			elif k == "job":
				props[k]["enum"] = Jobs.ROWS.keys()
		branches.append({
			"type": "object",
			"properties": {
				"action": {"const": action},
				"line": {"type": "string", "minLength": 2, "maxLength": 200},
				"args": {"type": "object", "properties": props, "required": props.keys(), "additionalProperties": false},
			},
			"required": ["action", "line", "args"],
			"additionalProperties": false,
		})
	return {"anyOf": branches}


## The context without empty fields, memories cut to the newest LIST_MAX.
static func compact(v: Variant) -> Variant:
	if v is Array:
		return v.map(func(x): return compact(x))
	if not v is Dictionary:
		return v
	var out := {}
	for k in v:
		var x: Variant = compact(v[k].slice(-LIST_MAX) if k in CUT else v[k])
		if x == null or x is bool and not x or (x is Array or x is Dictionary or x is String) and x.is_empty():
			continue
		out[k] = x
	return out


## A small model reads sentences better than records: rumors, stock and past
## talks become plain statements. Fields that change while the player types
## (NOW: the clock, what is possible given their line) are left out here and
## sent after, so the server's prompt cache keeps everything before them.
static func for_model(context: Dictionary) -> Dictionary:
	var c := context.duplicate(true)
	c["you_know"] = c["rumors"].slice(-LIST_MAX).map(func(r):
		var deed: String = Dialogue.CRIME_WORDS.get(r["crime"], r["crime"])
		return ("You saw %s %s." % [r["who"], deed]) if r["how"] == "saw" else ("%s told you %s was %s." % [r.get("from", "Someone"), r["who"], deed]))
	c.erase("rumors")
	c["sells"] = c["sells"].map(func(r): return "%s (item %s): $%d, accept offers from $%d" % [r["name"], r["item"], r["price"], r["lowest"]])
	c["talks"] = c["talks"].map(func(t): return "Earlier the player %s." % t["gist"])
	for k in NOW:
		c.erase(k)
	return c


## Context fields sent after the cached part.
const NOW := ["time", "can"]


## The cached part of the user message: everything the NPC knows except NOW.
static func known(context: Dictionary) -> String:
	return "CONTEXT: %s\nNOW: " % JSON.stringify(compact(for_model(context)), "", false)


func request_body(context: Dictionary, player_line: String) -> Dictionary:
	var now := {"time": context.get("time", "")}
	if context.has("can"):
		now["can"] = context["can"].keys()
	return {
		"model": model,
		"stream": true,
		"temperature": 0.3,
		"max_tokens": 120,
		"chat_template_kwargs": {"enable_thinking": false},
		"messages": [
			{"role": "system", "content": SYSTEM},
			{"role": "user", "content": "%s%s\nPLAYER: %s" % [known(context), JSON.stringify(now, "", false), player_line]},
		],
		"response_format": {"type": "json_schema", "json_schema": {"name": "npc_reply", "strict": true,
			"schema": reply_schema(context.get("can", {}))}},
	}


## Starts the server reading this NPC's context while the player is still
## typing, so the reply only has to read what is new. The prompt is cut
## exactly where the reply's will go on: Qwen3.5 keeps recurrent state, which
## llama-server can resume only from the end of an earlier prompt, so a
## chat request (whose template closes the turn) would not be reused.
func prefill(context: Dictionary) -> void:
	if Time.get_ticks_msec() < _down_until:
		return
	var messages := [{"role": "system", "content": SYSTEM}, {"role": "user", "content": known(context)}]
	var res := await request("POST", "/apply-template", JSON.stringify({"messages": messages, "chat_template_kwargs": {"enable_thinking": false}}, "", false), 5.0)
	var templated: Variant = _json(res["body"]) if res["code"] == 200 else null
	if not templated is Dictionary or not templated.get("prompt") is String or templated["prompt"].rfind("NOW:") < 0:
		return
	var prompt: String = templated["prompt"].left(templated["prompt"].rfind("NOW:") + 4)
	await request("POST", "/completion", JSON.stringify({"prompt": prompt, "n_predict": 0, "cache_prompt": true}, "", false), timeout)


## The reply object inside a chat completion, or {} when anything is off.
## Thinking blocks and code fences a model may wrap it in are dropped.
static func parse_response(text: String) -> Dictionary:
	var d: Variant = _json(text)
	if not d is Dictionary or not d.get("choices") is Array or d["choices"].is_empty():
		return {}
	var msg: Variant = d["choices"][0].get("message") if d["choices"][0] is Dictionary else null
	if not msg is Dictionary or not msg.get("content") is String:
		return {}
	return parse_content(msg["content"])


## The reply object in a model's message text, or {}.
static func parse_content(text: String) -> Dictionary:
	var content: String = RegEx.create_from_string("(?s)<think>.*?</think>").sub(text, "", true)
	content = content.strip_edges().trim_prefix("```json").trim_prefix("```").trim_suffix("```")
	var r: Variant = _json(content)
	return r if r is Dictionary else {}


## The value of "line" in a reply that is still being generated: the schema
## puts line first, so the NPC can start talking before the action arrives.
static func partial_line(content: String) -> String:
	var m := RegEx.create_from_string("\"line\"\\s*:\\s*\"").search(content)
	if m == null:
		return ""
	var out := ""
	var i := m.get_end()
	while i < content.length():
		var ch := content[i]
		if ch == "\"":
			break
		if ch != "\\":
			out += ch
			i += 1
			continue
		if i + 1 >= content.length():
			break
		var esc := content[i + 1]
		if esc == "u":
			if i + 6 > content.length():
				break
			out += char(content.substr(i + 2, 4).hex_to_int())
			i += 6
			continue
		out += {"n": " ", "t": " ", "r": ""}.get(esc, esc)
		i += 2
	return out


## Server-sent events from a streaming chat completion: the message text
## accumulates as chunks arrive, cut only at line ends so no UTF-8 sequence
## is split.
class SseReader:
	var content := ""
	var events := 0
	var timings := {}
	var _pending := PackedByteArray()

	func feed(chunk: PackedByteArray) -> void:
		_pending.append_array(chunk)
		var end := _pending.rfind(10)
		if end < 0:
			return
		var text := _pending.slice(0, end + 1).get_string_from_utf8()
		_pending = _pending.slice(end + 1)
		for line in text.split("\n", false):
			var data := line.strip_edges()
			if not data.begins_with("data:"):
				continue
			data = data.trim_prefix("data:").strip_edges()
			if data == "[DONE]":
				continue
			var d: Variant = HttpBackend._json(data)
			if not d is Dictionary or not d.get("choices") is Array or d["choices"].is_empty() or not d["choices"][0] is Dictionary:
				continue
			events += 1
			if d.get("timings") is Dictionary:
				timings = d["timings"]
			var delta: Variant = d["choices"][0].get("delta")
			if delta is Dictionary and delta.get("content") is String:
				content += delta["content"]


## Parses without logging an error: a bad reply is expected, not a fault.
static func _json(text: String) -> Variant:
	var j := JSON.new()
	return j.data if j.parse(text) == OK else null


func reply(context: Dictionary, player_line: String) -> Dictionary:
	if Time.get_ticks_msec() < _down_until:
		return await _fall_back(context, player_line, "server down")
	var t0 := Time.get_ticks_msec()
	first_word_ms = -1
	var sse := SseReader.new()
	var on_body := func(chunk: PackedByteArray) -> void:
		var before := partial_line(sse.content)
		sse.feed(chunk)
		var now := partial_line(sse.content)
		if now != before and now.strip_edges() != "":
			if first_word_ms < 0:
				first_word_ms = Time.get_ticks_msec() - t0
			partial.emit(now)
	# Unsorted, so the schema keeps its order and the line streams before the args.
	var res := await request("POST", "/v1/chat/completions", JSON.stringify(request_body(context, player_line), "", false), timeout, on_body)
	last_ms = Time.get_ticks_msec() - t0
	if res["code"] != 200:
		_down_until = Time.get_ticks_msec() + RETRY_MS
		return await _fall_back(context, player_line, "http %d" % res["code"])
	last_timings = sse.timings
	var r := parse_content(sse.content) if sse.events > 0 else parse_response(res["body"])
	if r.is_empty():
		return await _fall_back(context, player_line, "unreadable reply")
	r["source"] = "llm"
	return r


func _fall_back(context: Dictionary, player_line: String, why: String) -> Dictionary:
	var r: Dictionary = await fallback.reply(context, player_line)
	r["source"] = "scripted"
	r["fallback"] = why
	return r


## True when a server answers at base_url.
func probe() -> bool:
	var res := await request("GET", "/v1/models", "", 2.0)
	return res["code"] == 200


## One HTTP/1.1 request polled across frames, so the game keeps running while
## the model thinks: {code, body}; code 0 on failure or timeout. on_body gets
## each chunk of the response body as it arrives.
func request(method: String, path: String, body: String, seconds := TIMEOUT, on_body := Callable()) -> Dictionary:
	var fail := {"code": 0, "body": ""}
	var m := RegEx.create_from_string("^(https?)://([^/:]+)(?::(\\d+))?(.*)$").search(base_url)
	if m == null:
		return fail
	var tls: bool = m.get_string(1) == "https"
	var port := int(m.get_string(3)) if m.get_string(3) != "" else (443 if tls else 80)
	var client := HTTPClient.new()
	if client.connect_to_host(m.get_string(2), port, TLSOptions.client() if tls else null) != OK:
		return fail
	var tree := Engine.get_main_loop() as SceneTree
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	var sent := false
	var out := PackedByteArray()
	while Time.get_ticks_msec() < deadline:
		client.poll()
		match client.get_status():
			HTTPClient.STATUS_CONNECTED:
				if sent:
					return {"code": client.get_response_code(), "body": out.get_string_from_utf8()}
				var headers := ["Content-Type: application/json", "Accept: application/json"]
				var verb := HTTPClient.METHOD_POST if method == "POST" else HTTPClient.METHOD_GET
				if client.request(verb, m.get_string(4) + path, headers, body) != OK:
					return fail
				sent = true
			HTTPClient.STATUS_BODY:
				var chunk := client.read_response_body_chunk()
				out.append_array(chunk)
				if on_body.is_valid() and not chunk.is_empty():
					on_body.call(chunk)
			HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_CANT_CONNECT, \
					HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
				if sent and client.has_response():
					return {"code": client.get_response_code(), "body": out.get_string_from_utf8()}
				return fail
		await tree.process_frame
	client.close()
	return fail
