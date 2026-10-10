class_name ScriptedModel
extends ModelBackend
## Deterministic answers from rules over the task, for tests and for play
## without a server. A rule {job, has, answer} answers a task of that job
## whose player line contains `has`; the first match wins. Without a match the
## answer comes from word overlap with the player's line, so the game still
## routes, binds and tags something sensible offline.

var rules: Array = []
## Every task asked, in order, so tests can count model calls by job.
var requests: Array[Task] = []


func _init(p_rules: Array = []) -> void:
	rules = p_rules


func asked(job: Task.Job) -> int:
	return requests.filter(func(t: Task): return t.job == job).size()


func complete(task: Task) -> Dictionary:
	requests.append(task)
	var line := task.user.substr(task.user.rfind("PLAYER:") + 7) if task.user.contains("PLAYER:") else task.user
	for r in rules:
		if r["job"] == task.job and (r.get("has", "") == "" or line.contains(r["has"])):
			return r["answer"].duplicate(true)
	var said := _words(line)
	var props: Dictionary = task.schema.get("properties", {})
	match task.job:
		Task.Job.ROUTE:
			return {"pick": _best_option(task.user, said, props["pick"]["enum"])}
		Task.Job.BIND:
			var out := {}
			for p in props:
				out[p] = _best_value(props[p], said)
			return out
		Task.Job.TAG:
			var tags: Array = props["tags"]["items"]["enum"].filter(func(t): return said.has(t))
			return {"tags": tags.slice(0, 3), "intensity": 1}
		Task.Job.PROSE:
			return {"text": "I wanted you to know: %s." % " ".join(said.keys())}
		Task.Job.PERSUADE:
			return {"grade": 1}
	return {}


static func _words(text: String) -> Dictionary:
	var out := {}
	for w in text.to_lower().replace("@", " ").replace("_", " ").split(" ", false):
		var t := w.strip_edges().trim_suffix(".").trim_suffix(",").trim_suffix("?").trim_suffix("!")
		if t.length() > 2:
			out[t] = true
	return out


## The option whose OPTIONS line shares the most words with the player's line.
func _best_option(user: String, said: Dictionary, ids: Array) -> String:
	var best := "none"
	var best_n := 0
	for line in user.split("\n"):
		var id := line.get_slice(" - ", 0).strip_edges()
		if not id in ids:
			continue
		var n := 0
		for w in _words(line.replace(id, "")):
			n += 1 if said.has(w) else 0
		if n > best_n:
			best_n = n
			best = id
	return best


func _best_value(spec: Dictionary, said: Dictionary) -> Variant:
	if spec.has("enum"):
		for v in spec["enum"]:
			for w in _words(str(v)):
				if said.has(w):
					return v
		return spec["enum"][0]
	if spec.get("type") == "integer":
		return spec.get("minimum", 0)
	return ""
