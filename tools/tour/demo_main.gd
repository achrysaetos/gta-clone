extends SceneTree
## Plays the captioned demo reel (demo.gd) for Movie Maker:
##   godot --path . --write-movie OUT.avi --fixed-fps 30 -s tools/tour/demo_main.gd -- --shots DIR [--only NAME,...]
## tools/tour/edit.py then trims the model waits and encodes the mp4 and GIF.


func _initialize() -> void:
	(func(): root.add_child(load("res://tools/tour/demo.gd").new())).call_deferred()
