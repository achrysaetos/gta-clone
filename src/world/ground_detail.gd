class_name GroundDetail
## Seeded ground decals: manholes, asphalt damage, oil stains, tire wear on the
## lanes and grime on sidewalks. Placement is a pure function of the level data
## and seed, so a rebuild from a save puts every decal back where it was.

const DIR := "res://assets/third_party/ambientcg/decals/"
const DAMAGE := ["damage_a", "damage_b", "damage_c", "damage_d", "damage_e"]
## Only marks near the playable blocks; the far filler ring stays clean.
const REACH := 70.0

static var _stain: Texture2D


## every: spacing along a road (m). per_100m: count per 100 m of road.
## size: decal footprint (m), length along the road first.
const KINDS := {
	"manhole": {"every": 22.0, "size": Vector2(0.9, 0.9)},
	"damage": {"per_100m": 7.0, "size": Vector2(4.0, 1.2)},
	"oil": {"per_100m": 10.0, "size": Vector2(1.4, 1.0)},
	"wear": {"every": 12.0, "size": Vector2(9.0, 0.55)},
	"grime": {"per_100m": 9.0, "size": Vector2(1.6, 1.6)},
}


static func scatter(parent: Node3D, data: Dictionary, seed_value: int) -> void:
	var root := Node3D.new()
	root.name = "GroundDetail"
	parent.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value ^ 0x5eed)
	var rz := LevelMicro.ROAD_Z
	var cx := LevelMicro.CROSS_X
	var mid_x := (cx.x + cx.y) / 2.0
	# Each road: start, end, direction of travel and the lateral axis.
	var roads := [
		{"from": Vector3(-REACH, 0, 0), "to": Vector3(REACH, 0, 0), "dir": Vector3.RIGHT, "side": Vector3.BACK},
		{"from": Vector3(mid_x, 0, -REACH), "to": Vector3(mid_x, 0, REACH), "dir": Vector3.BACK, "side": Vector3.RIGHT},
	]
	var crossings: Array = data["crossings"]
	for r in roads:
		var length: float = (r["to"] - r["from"]).length()
		var along := func(t: float, lateral: float) -> Vector3:
			return r["from"] + r["dir"] * t + r["side"] * lateral
		var t := rng.randf_range(4.0, 12.0)
		while t < length:
			var p: Vector3 = along.call(t, rng.randf_range(-0.6, 0.6))
			if _clear_of(p, crossings, rz, cx, r["dir"]):
				_decal(root, load(DIR + "manhole.png"), p, KINDS["manhole"]["size"], rng.randf() * TAU, 1.0)
			t += KINDS["manhole"]["every"] * rng.randf_range(0.7, 1.3)
		for i in int(length / 100.0 * KINDS["damage"]["per_100m"]):
			var p: Vector3 = along.call(rng.randf_range(0, length), rng.randf_range(-3.5, 3.5))
			var s: Vector2 = KINDS["damage"]["size"] * rng.randf_range(0.6, 1.3)
			var yaw: float = atan2(-r["dir"].z, r["dir"].x) + rng.randf_range(-0.4, 0.4) + (PI if rng.randf() < 0.5 else 0.0)
			_decal(root, load(DIR + DAMAGE[rng.randi() % DAMAGE.size()] + ".png"), p, s, yaw, rng.randf_range(0.55, 0.85), Color(0.45, 0.45, 0.47))
		for i in int(length / 100.0 * KINDS["oil"]["per_100m"]):
			var lane := LevelMicro.LANE * (1 if rng.randf() < 0.5 else -1)
			var p: Vector3 = along.call(rng.randf_range(0, length), lane + rng.randf_range(-0.3, 0.3))
			_decal(root, stain(), p, KINDS["oil"]["size"] * rng.randf_range(0.6, 1.4), rng.randf() * TAU, rng.randf_range(0.35, 0.6), Color(0.12, 0.11, 0.1))
		# Tire wear: faint dark bands under each lane's wheel paths.
		var w := KINDS["wear"]
		t = 0.0
		while t < length:
			for lane in [-LevelMicro.LANE, LevelMicro.LANE]:
				for wheel in [-0.78, 0.78]:
					var p: Vector3 = along.call(t + rng.randf_range(-1.0, 1.0), lane + wheel + rng.randf_range(-0.1, 0.1))
					var yaw: float = atan2(-r["dir"].z, r["dir"].x)
					_decal(root, stain(), p, w["size"] * Vector2(rng.randf_range(0.8, 1.2), 1.0), yaw, rng.randf_range(0.12, 0.22), Color(0.08, 0.08, 0.08))
			t += w["every"]
	# Sidewalk grime along both main-street sidewalks.
	for zs in [rz.x - LevelMicro.SIDEWALK / 2, rz.y + LevelMicro.SIDEWALK / 2]:
		for i in int(2.0 * REACH / 100.0 * KINDS["grime"]["per_100m"]):
			var p := Vector3(rng.randf_range(-REACH, REACH), LevelMicro.CURB, zs + rng.randf_range(-1.5, 1.5))
			_decal(root, stain(), p, KINDS["grime"]["size"] * rng.randf_range(0.5, 1.2), rng.randf() * TAU, rng.randf_range(0.2, 0.35), Color(0.25, 0.22, 0.18))
	for lot in data["lots"]:
		if lot["kind"] != "parking":
			continue
		var rect: Rect2 = lot["rect"]
		for i in 6:
			var p := Vector3(rng.randf_range(rect.position.x + 1, rect.end.x - 1), 0, rng.randf_range(rect.position.y + 1, rect.end.y - 1))
			_decal(root, stain(), p, KINDS["oil"]["size"] * rng.randf_range(0.8, 1.6), rng.randf() * TAU, rng.randf_range(0.4, 0.65), Color(0.1, 0.09, 0.08))


static func _clear_of(p: Vector3, crossings: Array, rz: Vector2, cx: Vector2, dir: Vector3) -> bool:
	var in_junction := p.x > cx.x - 1 and p.x < cx.y + 1 and p.z > rz.x - 1 and p.z < rz.y + 1
	if in_junction:
		return false
	for c in crossings:
		var on_axis: float = p.x if c["axis"] == "z" else p.z
		if absf(on_axis - c["at"]) < 2.5:
			return false
	return true


static func _decal(root: Node3D, tex: Texture2D, p: Vector3, size: Vector2, yaw: float, alpha: float, modulate := Color.WHITE) -> void:
	var d := Decal.new()
	d.texture_albedo = tex
	d.size = Vector3(size.x, 0.4, size.y)
	d.modulate = Color(modulate, alpha)
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.distance_fade_enabled = false
	d.position = Vector3(p.x, p.y + 0.05, p.z)
	d.rotation.y = yaw
	root.add_child(d)


## Soft irregular blot generated once: radial falloff broken up by noise.
static func stain() -> Texture2D:
	if _stain:
		return _stain
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.06
	n.fractal_octaves = 4
	var size := 128
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var v := Vector2(x, y) / (size - 1) * 2.0 - Vector2.ONE
			var r := v.length() + n.get_noise_2d(x, y) * 0.45
			var a := clampf(1.0 - smoothstep(0.35, 0.95, r), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	_stain = ImageTexture.create_from_image(img)
	return _stain
