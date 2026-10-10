class_name LlamaModel
extends ModelBackend
## llama-server at 127.0.0.1:8080 with a json_schema response format
## (Qwen3.5-4B, approved 2026-10-09). Routes, binds, tags, writes prose and
## grades persuasion; never composes.

const URL := "http://127.0.0.1:8080"
const TIMEOUT := 30.0
## After a transport failure, skip the server for this long.
const RETRY_MS := 30000

var http: HttpBackend
## Milliseconds the last round trip took; llama-server's timings for it.
var last_ms := 0
var last_timings := {}
var _down_until := 0


## The server the game asks: FAULTLINE_LLM_URL, else the project setting
## faultline/dialogue/llm_url, else URL. "off" in either means none. Callers
## probe it and keep their scripted backend when it does not answer.
static func configured_url() -> String:
	var url := OS.get_environment("FAULTLINE_LLM_URL")
	if url == "":
		url = ProjectSettings.get_setting("faultline/dialogue/llm_url", URL)
	return "" if url == "off" else url


func _init(url := URL) -> void:
	http = HttpBackend.new(url)


static func request_body(task: Task) -> Dictionary:
	return {
		"model": "local",
		"temperature": 0,
		"max_tokens": maxi(task.max_tokens, MIN_TOKENS),
		"chat_template_kwargs": {"enable_thinking": false},
		"messages": [{"role": "system", "content": task.system}, {"role": "user", "content": task.user}],
		"response_format": {"type": "json_schema", "json_schema": {"name": "out", "strict": true, "schema": task.schema}},
	}


func complete(task: Task) -> Dictionary:
	if Time.get_ticks_msec() < _down_until:
		return {}
	var t0 := Time.get_ticks_msec()
	# Unsorted, so properties keep the order the schema gives them.
	var res := await http.request("POST", "/v1/chat/completions", JSON.stringify(request_body(task), "", false), TIMEOUT)
	last_ms = Time.get_ticks_msec() - t0
	if res["code"] != 200:
		_down_until = Time.get_ticks_msec() + RETRY_MS
		return {}
	var d: Variant = HttpBackend._json(res["body"])
	last_timings = d.get("timings", {}) if d is Dictionary else {}
	return HttpBackend.parse_response(res["body"])


func probe() -> bool:
	return await http.probe()
