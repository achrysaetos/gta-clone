class_name HttpBackend
extends DialogueBackend
## An OpenAI-compatible chat server (llama.cpp llama-server style) asked for
## a JSON reply constrained by REPLY_SCHEMA. Optional: Talk selects it only
## when a configured URL answers, and any failure returns {} (say_only).

const TIMEOUT := 20.0
const REPLY_SCHEMA := {
	"type": "object",
	"properties": {
		"line": {"type": "string"},
		"action": {"type": "string"},
		"args": {"type": "object"},
	},
	"required": ["line", "action", "args"],
}
const SYSTEM := """You are an NPC in a small city sandbox game. Stay in character as the person described in CONTEXT.
Speak one or two short sentences. Only claim what CONTEXT says you know: your rumors, what you witnessed, what you sell.
Reply with JSON {line, action, args}. action is one of ACTIONS; use say_only unless another action clearly fits.
The game checks every action against the real world and turns impossible ones into say_only.
ACTIONS: %s
CONTEXT: %s"""

var base_url := ""
var model := "local"


func _init(url := "") -> void:
	base_url = url.trim_suffix("/")


func request_body(context: Dictionary, player_line: String) -> Dictionary:
	var actions := {}
	for a in Dialogue.ACTIONS:
		var args := {}
		for k in Dialogue.ACTIONS[a]["args"]:
			args[k] = type_string(Dialogue.ACTIONS[a]["args"][k])
		actions[a] = args
	return {
		"model": model,
		"temperature": 0.7,
		"max_tokens": 160,
		"messages": [
			{"role": "system", "content": SYSTEM % [JSON.stringify(actions), JSON.stringify(context)]},
			{"role": "user", "content": player_line},
		],
		"response_format": {"type": "json_schema", "json_schema": {"name": "npc_reply", "strict": true, "schema": REPLY_SCHEMA}},
	}


## The reply object inside a chat completion, or {} when anything is off.
static func parse_response(text: String) -> Dictionary:
	var d: Variant = _json(text)
	if not d is Dictionary or not d.get("choices") is Array or d["choices"].is_empty():
		return {}
	var msg: Variant = d["choices"][0].get("message") if d["choices"][0] is Dictionary else null
	if not msg is Dictionary or not msg.get("content") is String:
		return {}
	var r: Variant = _json(msg["content"])
	return r if r is Dictionary else {}


## Parses without logging an error: a bad reply is expected, not a fault.
static func _json(text: String) -> Variant:
	var j := JSON.new()
	return j.data if j.parse(text) == OK else null


func reply(context: Dictionary, player_line: String) -> Dictionary:
	var res := await request("POST", "/v1/chat/completions", JSON.stringify(request_body(context, player_line)))
	return parse_response(res["body"]) if res["code"] == 200 else {}


## True when a server answers at base_url.
func probe() -> bool:
	var res := await request("GET", "/v1/models", "", 2.0)
	return res["code"] == 200


## One HTTP/1.1 request polled across frames: {code, body}; code 0 on failure.
func request(method: String, path: String, body: String, timeout := TIMEOUT) -> Dictionary:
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
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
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
	return fail
