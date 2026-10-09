class_name AssetMeta
## Measurements written by the Blender pipeline (assets/generated/asset_meta.json).
## Code reads joint offsets, wheel hubs and light positions from here instead of
## copying numbers, so regenerating an asset cannot silently desync the game.

const PATH := "res://assets/generated/asset_meta.json"
## Written by tools/blender/characters/build_characters.py, a separate pipeline.
const CHARACTER_PATH := "res://assets/third_party/quaternius_characters/character_meta.json"

static var _data := {}


static func get_asset(name_: String) -> Dictionary:
	if _data.is_empty():
		for path in [PATH, CHARACTER_PATH]:
			if FileAccess.file_exists(path):
				_data.merge(JSON.parse_string(FileAccess.get_file_as_string(path)))
	return _data.get(name_, {})


static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
