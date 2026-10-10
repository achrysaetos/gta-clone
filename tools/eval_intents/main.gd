extends SceneTree
## Starts one eval tool as a node once the autoloads exist (a -s script
## compiles before them, so it names no game class itself).
##   godot --headless --path . -s tools/eval_intents/main.gd -- run|record [args]


func _initialize() -> void:
	var which := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "run"
	(func(): root.add_child(load("res://tools/eval_intents/%s.gd" % which).new())).call_deferred()
