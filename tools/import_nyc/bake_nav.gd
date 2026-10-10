extends SceneTree
## Builds each NYC level once and saves the navmesh tiles it baked
## (NycBuilder.baked) for World to load. See bake_nav.sh. Game scripts load
## at run time, once the autoloads they name exist.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var builder: GDScript = load("res://src/world/nyc/nyc_builder.gd")
	var areas: Dictionary = load("res://src/world/nyc/nyc_level.gd").AREAS
	for level in areas:
		var world: Node = load("res://src/world/world.gd").new()
		world.level = level
		root.add_child(world)
		await process_frame
		var cache: Resource = builder.baked[level]
		var err := ResourceSaver.save(cache, builder.NAV_CACHE % level)
		print("%s: %d tiles, key %s, %s" % [level, cache.tiles.size(), cache.key.left(12), error_string(err)])
		world.free()
		await process_frame
	quit()
