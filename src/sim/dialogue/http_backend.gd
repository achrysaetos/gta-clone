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
Return JSON {line, action, args}: line is what you say aloud, action is at most one of:
say_only {} - just talk. The default.
sell {item, price} - hand over an item listed in sells. price is the agreed price, from lowest to price. Accept any offer in that range.
give {item} - give away an item from your inventory, only to a friend.
refuse {} - turn down what the player asks.
lie {about} - deny knowing about a crime you know of (about is the crime).
follow {} - walk along with the player. stop_following {} - stop.
call_police {} - report everything you witnessed. report {crime} - report one witnessed crime.
stay_quiet {} - agree not to report what you witnessed. Only if you like the player.
attack {} - hit the player. Only if you are hostile.
flee {threatened} - run away. When the player threatens to hurt you, always flee with threatened true.
offer_job {job} - when the player asks for work, propose one job from CONTEXT.jobs, using its pitch.
hire {job} - the player says yes to a job you offered (CONTEXT.my_jobs, state offered).
turn_in {job} - the player is back from a job of yours marked ready: pay them.
buy_stolen {item, price} - a fence buying an item in CONTEXT.buys_stolen, price at most what is listed.
pay_debt {threatened} - hand over what CONTEXT.owes says you owe. threatened true if the player threatened you.
rent {} - a landlord renting the player the apartment for a week (CONTEXT.rent).
The action must match the line: if you agree to sell, keep quiet, follow or flee, use that action.
The game checks every action against the world and ignores impossible ones."""

var base_url := ""
var model := "local"
var fallback: DialogueBackend = ScriptedBackend.new()
## Seconds a reply may take before this turn falls back.
var timeout := TIMEOUT
## Milliseconds the last server round trip took.
var last_ms := 0
var _down_until := 0


func _init(url := "") -> void:
	base_url = url.trim_suffix("/")


## The JSON schema the server constrains its output to: a known action and
## only the argument names actions use.
static func reply_schema() -> Dictionary:
	var arg_props := {}
	for a in Dialogue.ACTIONS:
		for k in Dialogue.ACTIONS[a]["args"]:
			var t: int = Dialogue.ACTIONS[a]["args"][k]
			arg_props[k] = {"type": {TYPE_INT: "integer", TYPE_BOOL: "boolean"}.get(t, "string")}
	arg_props["item"]["enum"] = Items.DEFS.keys()
	arg_props["job"]["enum"] = Jobs.ROWS.keys()
	return {
		"type": "object",
		"properties": {
			"line": {"type": "string", "minLength": 2, "maxLength": 200},
			"action": {"type": "string", "enum": Dialogue.ACTIONS.keys()},
			"args": {"type": "object", "properties": arg_props, "additionalProperties": false},
		},
		"required": ["line", "action", "args"],
		"additionalProperties": false,
	}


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


## A small model reads sentences better than records: rumors and stock
## become plain statements.
static func for_model(context: Dictionary) -> Dictionary:
	var c := context.duplicate(true)
	c["you_know"] = c["rumors"].slice(-LIST_MAX).map(func(r):
		var deed: String = Dialogue.CRIME_WORDS.get(r["crime"], r["crime"])
		return ("You saw %s %s." % [r["who"], deed]) if r["how"] == "saw" else ("%s told you %s was %s." % [r.get("from", "Someone"), r["who"], deed]))
	c.erase("rumors")
	c["sells"] = c["sells"].map(func(r): return "%s (item %s): $%d, accept offers from $%d" % [r["name"], r["item"], r["price"], r["lowest"]])
	return c


func request_body(context: Dictionary, player_line: String) -> Dictionary:
	return {
		"model": model,
		"temperature": 0.3,
		"max_tokens": 120,
		"chat_template_kwargs": {"enable_thinking": false},
		"messages": [
			{"role": "system", "content": SYSTEM},
			{"role": "user", "content": "CONTEXT: %s\nPLAYER: %s" % [JSON.stringify(compact(for_model(context))), player_line]},
		],
		"response_format": {"type": "json_schema", "json_schema": {"name": "npc_reply", "strict": true, "schema": reply_schema()}},
	}


## The reply object inside a chat completion, or {} when anything is off.
## Thinking blocks and code fences a model may wrap it in are dropped.
static func parse_response(text: String) -> Dictionary:
	var d: Variant = _json(text)
	if not d is Dictionary or not d.get("choices") is Array or d["choices"].is_empty():
		return {}
	var msg: Variant = d["choices"][0].get("message") if d["choices"][0] is Dictionary else null
	if not msg is Dictionary or not msg.get("content") is String:
		return {}
	var content: String = RegEx.create_from_string("(?s)<think>.*?</think>").sub(msg["content"], "", true)
	content = content.strip_edges().trim_prefix("```json").trim_prefix("```").trim_suffix("```")
	var r: Variant = _json(content)
	return r if r is Dictionary else {}


## Parses without logging an error: a bad reply is expected, not a fault.
static func _json(text: String) -> Variant:
	var j := JSON.new()
	return j.data if j.parse(text) == OK else null


func reply(context: Dictionary, player_line: String) -> Dictionary:
	if Time.get_ticks_msec() < _down_until:
		return await _fall_back(context, player_line, "server down")
	var t0 := Time.get_ticks_msec()
	var res := await request("POST", "/v1/chat/completions", JSON.stringify(request_body(context, player_line)), timeout)
	last_ms = Time.get_ticks_msec() - t0
	if res["code"] != 200:
		_down_until = Time.get_ticks_msec() + RETRY_MS
		return await _fall_back(context, player_line, "http %d" % res["code"])
	var r := parse_response(res["body"])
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
## the model thinks: {code, body}; code 0 on failure or timeout.
func request(method: String, path: String, body: String, seconds := TIMEOUT) -> Dictionary:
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
				out.append_array(client.read_response_body_chunk())
			HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_CANT_CONNECT, \
					HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
				if sent and client.has_response():
					return {"code": client.get_response_code(), "body": out.get_string_from_utf8()}
				return fail
		await tree.process_frame
	client.close()
	return fail
