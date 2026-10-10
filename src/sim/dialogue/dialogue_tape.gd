class_name DialogueTape
extends DialogueBackend
## Records a conversation as JSON turns {npc, context, line, reply}, or plays
## one back: replay answers each player line with the recorded reply, in
## order, so a conversation reruns deterministically whatever produced it.
## A line that differs from the tape gets an empty reply (which validates to
## say_only).

var turns: Array = []
var _inner: DialogueBackend = null
var _next := 0


static func recording(inner: DialogueBackend) -> DialogueTape:
	var t := DialogueTape.new()
	t._inner = inner
	inner.partial.connect(t.partial.emit)
	return t


static func replaying(p_turns: Array) -> DialogueTape:
	var t := DialogueTape.new()
	t.turns = p_turns
	return t


static func load_file(path: String) -> DialogueTape:
	var d: Variant = HttpBackend._json(FileAccess.get_file_as_string(path))
	return replaying(d["turns"] if d is Dictionary else [])


func save_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "turns": turns}, "\t"))


func prefill(context: Dictionary) -> void:
	if _inner:
		_inner.prefill(context)


func reply(context: Dictionary, player_line: String) -> Dictionary:
	if _inner:
		var r: Dictionary = await _inner.reply(context, player_line)
		turns.append({"npc": context["npc"]["id"], "context": context, "line": player_line, "reply": r.duplicate(true)})
		return r
	if _next >= turns.size() or turns[_next]["line"] != player_line:
		return {}
	_next += 1
	return turns[_next - 1]["reply"].duplicate(true)
