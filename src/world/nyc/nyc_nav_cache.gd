class_name NycNavCache
extends Resource
## Navmesh tiles baked offline for one NYC level (tools/import_nyc/bake_nav.sh).
## `key` fingerprints the static geometry they were baked from; a level
## whose geometry no longer matches bakes at load instead.

@export var key := ""
@export var tiles: Array[NavigationMesh] = []
