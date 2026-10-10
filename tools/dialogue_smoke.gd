extends SceneTree
## Live evaluation of DialogueScenes against a local OpenAI-compatible server.
## Not part of tools/test.sh; run it through tools/dialogue_smoke.sh. For each
## scene it prints the latency, the time to the first streamed word, the
## proposed and validated action, and whether the reply met the scene's
## expectation; then a summary. Writes the turns to --out (by default
## tests/fixtures/dialogue_live.json, which test_dialogue replays).
##   args: [url] [--scripted] [--only a,b] [--out path] [--typing seconds]
## --typing waits between opening the chat and saying the line, as a player
## typing does, so the context prefill (HttpBackend.prefill) can finish.
## SMOKE_BODIES=dir (env) writes each scene's request bodies there, for probing
## the server by hand.

const OUT := "res://tests/fixtures/dialogue_live.json"


func _initialize() -> void:
	_run.call_deferred()


## Classes load at run time: a -s main script that names them at compile time
## loads them before the autoloads exist.
func _run() -> void:
	var Http: GDScript = load("res://src/sim/dialogue/http_backend.gd")
	var Tape: GDScript = load("res://src/sim/dialogue/dialogue_tape.gd")
	var Scenes: GDScript = load("res://tests/dialogue_scenes.gd")
	var Scripted: GDScript = load("res://src/sim/dialogue/scripted_backend.gd")
	var args := OS.get_cmdline_user_args()
	var url := "http://127.0.0.1:8080"
	var out := OUT
	var only := []
	var scripted := false
	var typing := 0.0
	var i := 0
	while i < args.size():
		match args[i]:
			"--scripted":
				scripted = true
			"--only":
				i += 1
				only = Array(args[i].split(","))
			"--out":
				i += 1
				out = args[i]
			"--typing":
				i += 1
				typing = float(args[i])
			_:
				url = args[i]
		i += 1
	var talk: Node = root.get_node("Talk")
	var inner: Variant = Scripted.new() if scripted else Http.new(url)
	if not scripted and not await inner.probe():
		print("dialogue_smoke: no server answers at " + url)
		quit(2)
		return
	if not scripted:
		# The eval measures the model: a loaded machine must not turn a slow
		# reply into the in-game scripted fallback.
		inner.timeout = 60.0
	var turns := []
	for row in Scenes.SCENES:
		if not only.is_empty() and not row["scene"] in only:
			continue
		var h: Variant = load("res://tests/harness.gd").new(self)
		await h.boot()
		var npc: Node = await Scenes.stage(h, row["scene"])
		var tape: Variant = Tape.recording(inner)
		talk.backend = tape
		if npc == null or not talk.open(npc.get_node("Brain")):
			print("%-16s could not open a conversation (%s)" % [row["scene"], "no npc" if npc == null else "state %d, inside %s, vehicle %s" % [npc.get_node("Brain").state, npc.inside, npc.vehicle]])
			await h.teardown()
			continue
		if typing > 0.0:
			await create_timer(typing).timeout
		var reply: Dictionary = await talk.say(row["line"])
		talk.close()
		var t: Dictionary = tape.turns[0]
		var mention: String = Scenes.mention(row["scene"])
		var met: bool = reply["action"] in row["expect"] and (mention == "" or reply["line"].contains(mention))
		t.merge({"scene": row["scene"], "ms": 0 if scripted else inner.last_ms, "first_word_ms": -1 if scripted else inner.first_word_ms,
			"prompt_tokens": -1 if scripted else int(inner.last_timings.get("prompt_n", -1)), "prompt_ms": -1 if scripted else int(inner.last_timings.get("prompt_ms", -1)),
			"source": t["reply"].get("source", "scripted"), "said": reply["line"], "validated": reply["action"],
			"degraded": reply.get("degraded", ""), "expect": row["expect"], "mention": mention, "met": met})
		turns.append(t)
		if not scripted and OS.get_environment("SMOKE_BODIES") != "":
			var bf := FileAccess.open(OS.get_environment("SMOKE_BODIES") + "/" + row["scene"] + ".json", FileAccess.WRITE)
			bf.store_string(JSON.stringify({"reply": inner.request_body(t["context"], row["line"]), "prefill_user": inner.known(t["context"])}))
			bf.close()
		print("%-16s %5d ms  first %5d ms  prompt %4d tok %5d ms  %-8s proposed %-14s -> %-14s %-4s %s" % [row["scene"], t["ms"], t["first_word_ms"], t["prompt_tokens"], t["prompt_ms"], t["source"],
			str(t["reply"].get("action")), t["validated"], "ok" if met else "MISS", t["said"]])
		if t["degraded"] != "":
			print("                 degraded: " + t["degraded"])
		await h.teardown()
	talk.backend = Scripted.new()
	var summary := _summary(turns, url if not scripted else "scripted", typing)
	print("\n" + JSON.stringify(summary))
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 2, "summary": summary, "turns": turns}, "\t"))
	f.close()
	quit(0)


func _median(xs: Array) -> int:
	if xs.is_empty():
		return -1
	var s := xs.duplicate()
	s.sort()
	return s[s.size() / 2]


func _summary(turns: Array, source: String, typing: float) -> Dictionary:
	var llm := turns.filter(func(t): return t["source"] == "llm")
	var proposed := llm.filter(func(t): return t["reply"].get("action", "say_only") != "say_only")
	return {
		"backend": source,
		"scenes": turns.size(),
		"llm_replies": llm.size(),
		"actions_valid": llm.filter(func(t): return t["degraded"] == "").size(),
		"actions_proposed": proposed.size(),
		"proposed_valid": proposed.filter(func(t): return t["degraded"] == "").size(),
		"expectations_met": turns.filter(func(t): return t["met"]).size(),
		"missed": turns.filter(func(t): return not t["met"]).map(func(t): return t["scene"]),
		"ms_median": _median(turns.map(func(t): return t["ms"])),
		"ms_max": turns.map(func(t): return t["ms"]).max() if not turns.is_empty() else -1,
		"prompt_tokens_median": _median(turns.map(func(t): return t["prompt_tokens"])),
		"typing_s": typing,
		"first_word_ms_median": _median(turns.map(func(t): return t["first_word_ms"]).filter(func(x): return x >= 0)),
		"recorded": Time.get_datetime_string_from_system(true),
	}
