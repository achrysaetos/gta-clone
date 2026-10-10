extends Node
## Records the live model's answers for the design scenarios S1 (letter) and
## S3 (rumor) on the staged scene, confirmed as a player would, into tapes
## that tests and track W's scenario tests replay.
##   godot --headless --path . -s tools/eval_intents/main.gd -- record

const SCENES := {
	"s1_letter": "write a love letter to Priya and slip it under her door",
	"s3_rumor": "start a rumor the diner is closing",
}


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := IntentKit.store()
	var me := Node3D.new()
	add_child(me)
	view.bind_node("self", me)
	for name in SCENES:
		var tape := ModelTape.recording(LlamaModel.new())
		var it := IntentKit.intent(tape, view)
		var out: IR.Outcome = await it.interpret(view.eid("self"), SCENES[name])
		await it.confirm(out)
		var path := "res://tests/fixtures/model/%s.json" % name
		tape.save_file(path)
		var call: IR.MacroCall = it.submitted[0]["call"] if not it.submitted.is_empty() else null
		print("%s: %s %s -> %s %s" % [name, out.source, " / ".join(out.card), call.id if call else "nothing", call.args if call else ""])
		for e in tape.entries:
			print("   %s %d ms %s" % [e["job"], e["ms"], JSON.stringify(e["answer"])])
	get_tree().quit(0)
