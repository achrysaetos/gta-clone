extends SceneTree
## Plays the MVP tour the way a player would: the title scene, New game, then
## typed intents and a conversation against whatever model server answers.
## Starts the tour as a node once the autoloads exist (a -s script compiles
## before them, so it names no game class itself).
##   godot --path . -s tools/tour/main.gd -- [--shots DIR] [--only NAME,...]


func _initialize() -> void:
	(func(): root.add_child(load("res://tools/tour/tour.gd").new())).call_deferred()
