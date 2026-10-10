class_name ModelBackend
extends RefCounted
## One interface for every language model. complete() returns the parsed JSON
## object, or {} for "no answer"; callers fall to the next tier. Subclasses:
## LlamaModel (llama-server json_schema), ScriptedModel (deterministic rules for
## tests), ModelTape (record and replay), ClaudeModel (only if approved).

## Every schema call gets at least this many output tokens: under a grammar the
## model can spend a small cap on leading whitespace (eval finding).
const MIN_TOKENS := 60


class Task:
	extends RefCounted
	enum Job { ROUTE, BIND, TAG, PROSE, PERSUADE, COMPOSE, REPAIR, REACT }
	var job: Job
	var system: String
	var user: String
	var schema: Dictionary
	var max_tokens := MIN_TOKENS


class Caps:
	extends RefCounted
	var can_compose := false          ## true only for a backend that passed the compose eval at >= 80%
	var can_react := false
	var ctx_tokens := 4096


var caps := Caps.new()


## A coroutine in real backends. {} means no answer.
func complete(_task: Task) -> Dictionary:
	return {}
