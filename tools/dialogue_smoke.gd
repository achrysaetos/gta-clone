extends SceneTree
## Live run of DialogueScenes against a local OpenAI-compatible server. Not
## part of tools/test.sh; run it through tools/dialogue_smoke.sh. Prints each
## reply with its latency and whether its action survived validation, and
## writes tests/fixtures/dialogue_live.json, which test_dialogue replays.

const OUT := "res://tests/fixtures/dialogue_live.json"


func _initialize() -> void:
	_run.call_deferred()


## Classes load at run time: a -s main script that names them at compile time
## loads them before the autoloads exist.
func _run() -> void:
	var Http: GDScript = load("res://src/sim/dialogue/http_backend.gd")
	var Tape: GDScript = load("res://src/sim/dialogue/dialogue_tape.gd")
	var Scenes: GDScript = load("res://tests/dialogue_scenes.gd")
	var args := OS.get_cmdline_user_args()
	var url: String = args[0] if args.size() > 0 else "http://127.0.0.1:8080"
	var talk: Node = root.get_node("Talk")
	var http: Variant = Http.new(url)
	if not await http.probe():
		print("dialogue_smoke: no server answers at " + url)
		quit(2)
		return
	var turns := []
	for scene in Scenes.SCENES:
		var h: Variant = load("res://tests/harness.gd").new(self)
		await h.boot()
		var npc: Node = await Scenes.stage(h, scene[0])
		var tape: Variant = Tape.recording(http)
		talk.backend = tape
		talk.open(npc.get_node("Brain"))
		var reply: Dictionary = await talk.say(scene[1])
		talk.close()
		var t: Dictionary = tape.turns[0]
		t.merge({"scene": scene[0], "ms": http.last_ms, "source": t["reply"].get("source", ""),
			"said": reply["line"], "validated": reply["action"], "degraded": reply.get("degraded", "")})
		turns.append(t)
		print("%-12s %5d ms  %-8s proposed %-14s -> %-14s %s" % [scene[0], t["ms"], t["source"], str(t["reply"].get("action")), t["validated"], t["said"]])
		if t["degraded"] != "":
			print("             degraded: " + t["degraded"])
		await h.teardown()
	talk.backend = load("res://src/sim/dialogue/scripted_backend.gd").new()
	var ms: Array = turns.map(func(t): return t["ms"])
	ms.sort()
	var llm := turns.filter(func(t): return t["source"] == "llm")
	var valid := llm.filter(func(t): return t["degraded"] == "")
	var summary := {"url": url, "turns": turns.size(), "llm_replies": llm.size(), "actions_valid": valid.size(),
		"ms_min": ms[0], "ms_median": ms[ms.size() / 2], "ms_max": ms[-1], "recorded": Time.get_datetime_string_from_system(true)}
	print("\n" + JSON.stringify(summary))
	DirAccess.make_dir_recursive_absolute("res://tests/fixtures")
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "summary": summary, "turns": turns}, "\t"))
	f.close()
	quit(0)
