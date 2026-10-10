extends SceneTree
## Compiles every script under src/, scenes/, tests/ and tools/ with autoloads
## present. A headless import parses only what it imports, so a broken test kit
## or tool script slips past it. Prints "ERROR: <path> does not compile" for
## each failure; tools/check.sh fails on any ERROR line.
##   godot --headless --path . -s tools/parse_all.gd

const ROOTS := ["res://src", "res://scenes", "res://tests", "res://tools"]


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var paths: Array[String] = []
	for root in ROOTS:
		_collect(root, paths)
	for p in paths:
		var script := load(p) as GDScript
		if script == null or not script.can_instantiate():
			printerr("ERROR: %s does not compile" % p)
	print("parse_all: %d scripts" % paths.size())
	quit()


func _collect(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_collect(dir + "/" + d, out)
