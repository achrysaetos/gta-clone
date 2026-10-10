class_name ModelTape
extends ModelBackend
## Records another backend's answers keyed by task, or replays a recording.
## Tapes live under tests/fixtures/model/. The key is the job, the system text
## and the player's words, not the scene card: a replay in a world staged a
## little differently still finds its answer, and a handle the new card lacks
## is refused where every answer is checked.

var entries: Array = []               ## {key, job, user, answer, ms}
## Replayed tasks that had no recorded answer.
var misses := 0
var _inner: ModelBackend = null
var _by_key := {}


static func recording(inner: ModelBackend) -> ModelTape:
	var t := ModelTape.new()
	t._inner = inner
	t.caps = inner.caps
	return t


static func replaying(p_entries: Array) -> ModelTape:
	var t := ModelTape.new()
	t.entries = p_entries
	for e in p_entries:
		t._by_key[e["key"]] = e["answer"]
	return t


static func load_file(path: String) -> ModelTape:
	var d: Variant = HttpBackend._json(FileAccess.get_file_as_string(path))
	return replaying(d["entries"] if d is Dictionary else [])


func save_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "entries": entries}, "\t", false))


static func key(task: Task) -> String:
	var said := task.user.substr(task.user.rfind("PLAYER:")) if task.user.contains("PLAYER:") else task.user
	return "%s|%s|%s" % [Task.Job.keys()[task.job], task.system.md5_text(), said.strip_edges()]


func complete(task: Task) -> Dictionary:
	var k := key(task)
	if _inner:
		var t0 := Time.get_ticks_msec()
		var a: Dictionary = await _inner.complete(task)
		entries.append({"key": k, "job": Task.Job.keys()[task.job], "user": task.user, "answer": a.duplicate(true), "ms": Time.get_ticks_msec() - t0})
		return a
	if not _by_key.has(k):
		misses += 1
		return {}
	return _by_key[k].duplicate(true)
