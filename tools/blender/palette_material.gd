extends SceneTree
## Writes assets/generated/palette_material.tres from Materials.build_palette().
##   godot --headless --path . -s tools/blender/palette_material.gd


func _init() -> void:
	var err := ResourceSaver.save(Materials.build_palette(), Materials.PALETTE_PATH)
	print("[palette_material] ", error_string(err))
	quit(0 if err == OK else 1)
