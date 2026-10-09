class_name AssetMeta
## Measurements written by the Blender pipeline (assets/generated/asset_meta.json).
## Code reads joint offsets, wheel hubs and light positions from here instead of
## copying numbers, so regenerating an asset cannot silently desync the game.

const PATH := "res://assets/generated/asset_meta.json"

static var _data := {}


static func get_asset(name_: String) -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(PATH):
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data.get(name_, {})


static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
