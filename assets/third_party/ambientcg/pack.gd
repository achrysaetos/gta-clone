extends SceneTree
## Copies the maps the game uses out of unzipped ambientCG 1K-JPG downloads and
## bakes decal color + opacity into RGBA PNGs (Godot decals read alpha from albedo).
##   godot --headless -s assets/third_party/ambientcg/pack.gd -- <download dir>
## <download dir> holds one folder per asset id, each the unzipped <id>_1K-JPG.zip.

const OUT := "res://assets/third_party/ambientcg/"
## id: maps copied as-is.
const SURFACES := {
	"Asphalt025C": ["Color", "NormalGL", "Roughness"],
	"Concrete034": ["Color", "NormalGL", "Roughness"],
	"Ground085": ["Color", "NormalGL", "Roughness"],
	"PavingStones128": ["Color", "NormalGL", "Roughness"],
	"Grass004": ["Color", "NormalGL", "Roughness"],
	"Bricks085": ["Color", "NormalGL"],
	"Plaster001": ["Color", "NormalGL"],
}
## name: [id, source rect in the 1024 atlas, output width].
const DECALS := {
	"damage_a": ["AsphaltDamageSet001", Rect2i(0, 0, 1024, 256), 512],
	"damage_b": ["AsphaltDamageSet001", Rect2i(0, 272, 1024, 240), 512],
	"damage_c": ["AsphaltDamageSet001", Rect2i(0, 520, 1024, 216), 512],
	"damage_d": ["AsphaltDamageSet001", Rect2i(0, 768, 512, 256), 256],
	"damage_e": ["AsphaltDamageSet001", Rect2i(512, 768, 512, 256), 256],
	"manhole": ["ManholeCover009", Rect2i(0, 0, 1024, 1024), 256],
}


func _init() -> void:
	var src: String = OS.get_cmdline_user_args()[0]
	var out := ProjectSettings.globalize_path(OUT)
	for id in SURFACES:
		for m in SURFACES[id]:
			var f := "%s_1K-JPG_%s.jpg" % [id, m]
			DirAccess.make_dir_recursive_absolute(out + id)
			DirAccess.copy_absolute("%s/%s/%s" % [src, id, f], "%s%s/%s" % [out, id, f])
	DirAccess.make_dir_recursive_absolute(out + "decals")
	for name_ in DECALS:
		var d: Array = DECALS[name_]
		var base := "%s/%s/%s_1K-JPG_" % [src, d[0], d[0]]
		var color := Image.load_from_file(base + "Color.jpg").get_region(d[1])
		var alpha := Image.load_from_file(base + "Opacity.jpg").get_region(d[1])
		color.convert(Image.FORMAT_RGBA8)
		for y in color.get_height():
			for x in color.get_width():
				var c := color.get_pixel(x, y)
				c.a = alpha.get_pixel(x, y).r
				color.set_pixel(x, y, c)
		var w: int = d[2]
		color.resize(w, int(w * float(d[1].size.y) / d[1].size.x), Image.INTERPOLATE_LANCZOS)
		color.save_png("%sdecals/%s.png" % [out, name_])
	quit()
