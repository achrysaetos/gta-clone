class_name Materials
## Named surface materials. Builders ask for a surface by name; this table
## says which CC0 texture set, tint and tiling it uses. One material per name
## is shared by every mesh that asks for it.

const TEX := "res://assets/third_party/ambientcg/"
const PALETTE_SHADER := preload("res://src/world/shaders/palette.gdshader")
const GROUND_SHADER := preload("res://src/world/shaders/ground.gdshader")
const PALETTE_PATH := "res://assets/generated/palette_material.tres"

## tex: ambientCG id. tile: meters per repeat. tint multiplies the photo color.
## normal: normal-map strength. paint: marking color drawn over the texture. joints: paving joint spacing.
## porosity: how much water darkens it. puddles: share of puddle-prone area.
## saturation: 1 keeps the photo's colour, 0 greys it.
## overlay: a second ambientCG set laid in noise patches over overlay_share of the area.
const SURFACES := {
	"asphalt": {"tex": "Asphalt025C", "tile": 3.5, "tint": Color(0.95, 0.95, 1.0), "puddles": 1.0},
	"parking": {"tex": "Asphalt025C", "tile": 3.0, "tint": Color(1.08, 1.05, 1.02), "puddles": 1.0},
	"road_paint": {"tex": "Asphalt025C", "tile": 3.5, "paint": Color("e4e0d4"), "porosity": 0.5},
	"sidewalk": {"tex": "Concrete034", "tile": 5.0, "tint": Color(0.86, 0.83, 0.78), "normal": 0.15, "joints": 1.5, "puddles": 0.4},
	"curb": {"tex": "Concrete034", "tile": 4.0, "tint": Color(0.95, 0.93, 0.88), "normal": 0.3},
	"lot": {"tex": "Ground085", "tile": 4.0, "tint": Color(0.9, 0.88, 0.85), "saturation": 0.4, "puddles": 0.6, "overlay": "Grass004", "overlay_share": 0.45, "overlay_tint": Color(0.8, 0.84, 0.66)},
	"plaza": {"tex": "PavingStones128", "tile": 4.0, "tint": Color(0.9, 0.88, 0.84), "normal": 0.5, "puddles": 0.3},
	"paving": {"tex": "Concrete034", "tile": 4.0, "tint": Color(0.92, 0.89, 0.84), "normal": 0.2, "joints": 0.9, "puddles": 0.4},
	"grass": {"tex": "Grass004", "tile": 2.5, "tint": Color(0.92, 0.95, 0.85), "normal": 0.6, "porosity": 0.5, "puddles": 0.15},
	"path": {"tex": "Ground085", "tile": 3.0, "tint": Color(1.12, 1.06, 0.95), "normal": 0.6, "puddles": 0.5},
	"alley": {"tex": "Asphalt025C", "tile": 3.0, "tint": Color(0.8, 0.79, 0.78), "puddles": 1.0},
}

## Palette names (tools/blender/lib/palette.py) whose surfaces get a detail texture.
## tex: ambientCG id, tile: meters per repeat (bricks read at about 10 cm per course).
const DETAIL_CLASSES := {
	"brick": {"colors": ["9a5a46", "7a4638"], "tex": "Bricks085", "tile": 2.4},
	"plaster": {"colors": ["d6cdbd", "c9b79a"], "tex": "Plaster001", "tile": 3.0},
	"concrete": {"colors": ["b8b0a2", "8f897e", "9a948a"], "tex": "Concrete034", "tile": 5.0},
	"foliage": {"colors": ["5f7d45", "4b6638"], "tex": "Grass004", "tile": 1.6},
}
const WINDOW_COLOR := "3b4a55"
const SIGN_COLOR := "e8b83a"
## Share of upper-floor panes lit at night; storefront glazing is lit more often.
const WINDOW_SHARE := 0.38
const STOREFRONT_SHARE := 0.8

static var _cache := {}
static var _noise: NoiseTexture2D


static func surface(name_: String) -> ShaderMaterial:
	if _cache.has(name_):
		return _cache[name_]
	var s: Dictionary = SURFACES[name_]
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	var base: String = TEX + s["tex"] + "/" + s["tex"] + "_1K-JPG_"
	m.set_shader_parameter("albedo_tex", load(base + "Color.jpg"))
	m.set_shader_parameter("normal_tex", load(base + "NormalGL.jpg"))
	m.set_shader_parameter("rough_tex", load(base + "Roughness.jpg"))
	m.set_shader_parameter("macro_noise", noise())
	m.set_shader_parameter("tile", s["tile"])
	m.set_shader_parameter("normal_strength", s.get("normal", 1.0))
	m.set_shader_parameter("tint", s.get("tint", Color.WHITE))
	m.set_shader_parameter("paint_color", s.get("paint", Color(0, 0, 0, 0)))
	m.set_shader_parameter("joint_spacing", s.get("joints", 0.0))
	m.set_shader_parameter("porosity", s.get("porosity", 1.0))
	m.set_shader_parameter("puddles", s.get("puddles", 0.0))
	m.set_shader_parameter("saturation", s.get("saturation", 1.0))
	if s.has("overlay"):
		m.set_shader_parameter("overlay_tex", load(TEX + s["overlay"] + "/" + s["overlay"] + "_1K-JPG_Color.jpg"))
		m.set_shader_parameter("overlay_share", s["overlay_share"])
		m.set_shader_parameter("overlay_tint", s.get("overlay_tint", Color.WHITE))
	_cache[name_] = m
	return m


## Seamless value noise shared by every surface for variation and puddles.
static func noise() -> NoiseTexture2D:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.02
		fn.fractal_octaves = 3
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = fn
	return _noise


## The shared material every baked GLB imports; `sign` is a copy whose
## SignYellow glows at night.
static func palette(sign := false) -> ShaderMaterial:
	var key := "palette_sign" if sign else "palette"
	if not _cache.has(key):
		var m: ShaderMaterial = load(PALETTE_PATH)
		if sign:
			m = m.duplicate()
			m.set_shader_parameter("sign_emits", true)
		_cache[key] = m
	return _cache[key]


## Builds the palette material from these tables; tools/blender/palette_material.gd
## saves it to PALETTE_PATH.
static func build_palette() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = "Palette"
	m.shader = PALETTE_SHADER
	for cls in DETAIL_CLASSES:
		var d: Dictionary = DETAIL_CLASSES[cls]
		var base: String = TEX + d["tex"] + "/" + d["tex"] + "_1K-JPG_"
		m.set_shader_parameter(cls + "_albedo", load(base + "Color.jpg"))
		m.set_shader_parameter(cls + "_normal", load(base + "NormalGL.jpg"))
		m.set_shader_parameter(cls + "_tile", d["tile"])
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(base + "Color.jpg"))
		img.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		var avg := img.get_pixel(0, 0).srgb_to_linear()
		m.set_shader_parameter(cls + "_avg", Vector3(avg.r, avg.g, avg.b))
		var cols := PackedVector3Array()
		for i in 4:
			cols.append(_linear(d["colors"][i]) if i < d["colors"].size() else Vector3(-1, -1, -1))
		m.set_shader_parameter(cls + "_colors", cols)
	m.set_shader_parameter("window_color", _linear(WINDOW_COLOR))
	m.set_shader_parameter("sign_color", _linear(SIGN_COLOR))
	m.set_shader_parameter("upper_share", WINDOW_SHARE)
	m.set_shader_parameter("storefront_share", STOREFRONT_SHARE)
	m.set_shader_parameter("sign_emits", false)
	return m


## Baked vertex colors are linear (see docs/ASSETS.md).
static func _linear(hex: String) -> Vector3:
	var c := Color(hex).srgb_to_linear()
	return Vector3(c.r, c.g, c.b)


## Gives building meshes a window seed and grid so their panes light at night.
## grid is an asset_meta "windows" entry (an empty one leaves the panes dark).
static func light_windows(meshes: Array, grid: Dictionary, seed_value: int) -> void:
	if grid.is_empty():
		return
	for mi: MeshInstance3D in meshes:
		mi.set_instance_shader_parameter("window_seed", seed_value)
		mi.set_instance_shader_parameter("window_grid", Vector4(grid["ground_h"], grid["floor_h"], grid["pier"], grid["floors"]))
		mi.set_instance_shader_parameter("window_bays", Vector4(grid["size"][0], grid["size"][1], grid["cols"][0], grid["cols"][1]))


## Stable per-building seed: the world seed and where the building stands.
static func window_seed(world_seed: int, pos: Vector3) -> int:
	return (_pcg(world_seed & 0xffffffff) ^ _pcg(int(roundf(pos.x)) * 73856093 ^ int(roundf(pos.z)) * 19349663)) & 0x7fffffff | 1


## CPU mirror of the shader's lit test for one pane (floor -1 is the storefront).
static func window_lit(seed_value: int, face: int, bay: int, floor_: int) -> bool:
	var h := _pcg(seed_value ^ _pcg(face + 4 * bay + 64 * (floor_ + 1)))
	var share := STOREFRONT_SHARE if floor_ < 0 else WINDOW_SHARE
	return float(h & 65535) / 65535.0 < share


static func _pcg(v: int) -> int:
	var state := ((v & 0xffffffff) * 747796405 + 2891336453) & 0xffffffff
	var word := (((state >> ((state >> 28) + 4)) ^ state) * 277803737) & 0xffffffff
	return ((word >> 22) ^ word) & 0xffffffff
