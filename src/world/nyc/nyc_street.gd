class_name NycStreet
## Street furniture and Madison Square Park dressing for the imported NYC
## level, placed by rules over the imported streets, junctions and blocks:
## lamps along every curb, signals at junction corners, hydrants, bins, bus
## shelters on bus routes, newsstands and subway stairs at the real stations,
## bike racks on side streets, and the park's fountain, monuments and dog
## run. Street trees get a near and a far mesh per cell (NycView swaps).

const LAMP_EVERY := 26.0
## Furniture stays this far from a junction center, except at corners.
const JUNCTION_CLEAR := 13.0
const CURB_SET := 0.7
## Curbside furniture needs this much sidewalk behind it, so it never pinches
## the walkway shut (the Flatiron's tip is a few meters wide).
const WALKWAY := 2.2
## Streets as junction names spell them ("23 ST"), served by bus routes.
const BUS_ROUTES := ["23 ST", "5 AVE", "MADISON AVE"]
## Subway stations in the area: stairs at two corners of each junction.
const SUBWAY := [["23 ST", "BROADWAY"], ["23 ST", "PARK AVE S"], ["23 ST", "AVE OF THE AMERICAS"],
	["28 ST", "BROADWAY"], ["28 ST", "PARK AVE S"]]
const NEWSSTANDS := [["23 ST", "5 AVE"], ["23 ST", "MADISON AVE"], ["26 ST", "BROADWAY"]]
## Madison Square Park, positions as fractions of the park's bounds from its
## north-west corner, following the real layout. The food kiosk is an
## imported building (NycFacade.LANDMARKS).
const PARK := [
	{"kind": "fountain", "at": Vector2(0.48, 0.55), "name": ""},
	{"kind": "statue_standing", "at": Vector2(0.12, 0.08), "name": "Admiral Farragut", "face": Vector2(-1, 0)},
	{"kind": "statue_seated", "at": Vector2(0.14, 0.93), "name": "William H. Seward", "face": Vector2(0, 1)},
	{"kind": "statue_standing", "at": Vector2(0.86, 0.1), "name": "Chester A. Arthur", "face": Vector2(1, 0)},
	{"kind": "statue_standing", "at": Vector2(0.86, 0.92), "name": "Roscoe Conkling", "face": Vector2(0, 1)},
]
const DOG_RUN := {"at": Vector2(0.84, 0.5), "size": Vector2(14.0, 26.0)}
## Trees and furniture batch per cell this size, so cells off screen are
## culled whole; one level-wide batch drew every lamp in every shadow pass.
const CELL := 96.0

## Furniture rows (kind, pos, rot), batched per kind and CELL.
var decor := []
## Lamp positions and the direction their arms point.
var lamps := []
## [{"center": Vector2, "near": [nodes], "far": [nodes]}] for NycView.
var tree_cells := []
var park := Rect2()
var _data: Dictionary
var _facade: NycFacade
var _junctions := {}


func _init(data: Dictionary, facade: NycFacade) -> void:
	_data = data
	_facade = facade
	for j in data["junctions"]:
		_junctions["%s|%s" % j["streets"]] = Vector2(j["center"][0], j["center"][1])
	_curbs()
	_corners()
	_stations()
	_park()
	decor.append_array(facade.roof_decor)


static func street(name_: String) -> String:
	return name_.trim_prefix("E ").trim_prefix("W ").strip_edges()


func _put(kind: String, p: Vector2, dir: Vector2, extra := {}) -> void:
	var row := {"kind": kind, "pos": Vector3(p.x, NycLevel.CURB, p.y), "rot": atan2(-dir.x, -dir.y)}
	row.merge(extra)
	decor.append(row)


func _clear_of_junctions(p: Vector2) -> bool:
	return _junctions.values().all(func(c): return p.distance_to(c) > JUNCTION_CLEAR)


## Along both curbs of every road: lamps, a hydrant every third lamp, bus
## shelters on bus routes and a bike rack mid-block on side streets.
func _curbs() -> void:
	for road in _data["roads"]:
		var name_ := street(road["name"])
		var bus := name_ in BUS_ROUTES
		for seg in road["segments"]:
			var a := NycLevel.v2(seg["a"])
			var b := NycLevel.v2(seg["b"])
			var len_ := a.distance_to(b)
			var d := (b - a) / len_
			var half: float = seg["width"] / 2.0
			for side: float in [-1.0, 1.0]:
				var out: Vector2 = Vector2(-d.y, d.x) * side
				var s := LAMP_EVERY * 0.5
				var k := 0
				while s < len_:
					var p := a + d * s + out * (half + CURB_SET)
					if _clear_of_junctions(p) and _facade.on_sidewalk(p) and _facade.on_sidewalk(p + out * WALKWAY):
						lamps.append({"pos": p, "dir": -out})
						_put("lamp_post", p, -out)
						if k % 3 == 1 and _facade.on_sidewalk(p - d * 3.0):
							_put("hydrant", p - d * 3.0, -out)
						k += 1
					s += LAMP_EVERY
				if len_ < 50.0:
					continue
				var shelter := a + d * len_ * 0.42 + out * (half + 2.0)
				# Only where the sidewalk leaves a walkway behind the shelter.
				if bus and _fits(shelter, d, 2.3, 0.9) and _fits(shelter + out * 2.4, d, 2.3, 0.9):
					_put("bus_shelter", shelter, -out)
				var rack := a + d * len_ * 0.62 + out * (half + 1.2)
				if name_.ends_with(" ST") and side > 0.0 and _fits(rack, d, 1.8, 0.5):
					_put("bike_rack", rack, Vector2(d.y, -d.x), {"rot": atan2(-d.y, d.x)})


## True if a w x h (half extents) box along d around p is all sidewalk.
func _fits(p: Vector2, d: Vector2, hw: float, hd: float) -> bool:
	var o := Vector2(-d.y, d.x)
	for c in [p, p + d * hw + o * hd, p + d * hw - o * hd, p - d * hw + o * hd, p - d * hw - o * hd]:
		if not _facade.on_sidewalk(c):
			return false
	return true


## The sidewalk corners around each junction: a signal on two diagonal
## corners, a trash bin on the other two.
func _corners() -> void:
	var corners := []
	for c in _data["stroll"]:
		corners.append(Vector2(c.x, c.z))
	for center: Vector2 in _junctions.values():
		var near := corners.filter(func(c): return c.distance_to(center) < 16.0)
		if near.is_empty():
			continue
		near.sort_custom(func(p, q): return (p - center).angle() < (q - center).angle())
		for i in near.size():
			var c: Vector2 = near[i]
			var back: Vector2 = c + (c - center).normalized() * 0.8
			if not _facade.on_sidewalk(back) or not _facade.on_sidewalk(back + (c - center).normalized() * WALKWAY):
				continue
			if i % 2 == 0:
				_put("traffic_signal", back, center - back)
			else:
				_put("trash_bin", back, center - back)


func _junction(streets: Array) -> Variant:
	var key := "%s|%s" % streets
	if _junctions.has(key):
		return _junctions[key]
	key = "%s|%s" % [streets[1], streets[0]]
	return _junctions.get(key)


## Subway stairs along 23rd or 28th St at two corners of each station's
## junction; newsstands at busy corners.
func _stations() -> void:
	for row in SUBWAY:
		var center: Variant = _junction(row)
		if center == null:
			continue
		var made := 0
		for side in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1)]:
			if made < 2 and _station_stair(center, side):
				made += 1
	for row in NEWSSTANDS:
		var center: Variant = _junction(row)
		if center == null:
			continue
		for side in [Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1)]:
			var p: Vector2 = center + Vector2(side.x * 11.0, side.y * 11.5)
			if _fits(p, Vector2.RIGHT, 1.6, 1.0):
				_put("newsstand", p, Vector2(0, -side.y))
				break


func _station_stair(center: Vector2, side: Vector2) -> bool:
	for reach in [14.0, 18.0, 22.0]:
		for inset in [9.0, 10.5, 12.0]:
			var p: Vector2 = center + Vector2(side.x * reach, side.y * inset)
			if _fits(p, Vector2.RIGHT, 2.8, 1.15):
				_put("subway_entrance", p, Vector2(-side.x, 0))
				return true
	return false


## The park block is the curb ring with the most lawns in it.
func _park() -> void:
	var best: Dictionary = {}
	for blk in _data["blocks"]:
		if best.is_empty() or blk["lots"].size() > best["lots"].size():
			best = blk
	if best.is_empty() or best["lots"].size() < 3:
		return
	var ring: PackedVector2Array = best["curb"]
	park = Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		park = park.expand(p)
	for item in PARK:
		var p := _clear_spot(park.position + park.size * item["at"], 3.5, best["lots"])
		_put(item["kind"], p, item.get("face", Vector2(0, 1)), {"name": item["name"]})
	for id in _data["places"]:
		if id.begins_with("bench_park_"):
			var b: Dictionary = _data["places"][id]
			var face: Vector3 = b["face"] - b["pos"]
			_put("bench", Vector2(b["pos"].x, b["pos"].z), Vector2(face.x, face.z))


## The nearest point to p, spiralling out, whose r-circle stays off the lawns.
static func _clear_spot(p: Vector2, r: float, lawns: Array) -> Vector2:
	for step in 90:
		var q := p + Vector2.from_angle(step * 2.4) * step * 0.6
		var clear := true
		for k in 8:
			var c := q + Vector2.from_angle(k * TAU / 8) * r
			if lawns.any(func(l): return Geometry2D.is_point_in_polygon(c, l)):
				clear = false
				break
		if clear:
			return q
	return p


func build(nav: Node3D, material: ShaderMaterial) -> void:
	_furniture(nav, material)
	_lights(nav)
	_trees(nav, material)
	_dog_run(nav)


## Each kind's GLB meshes as one MultiMesh per cell, plus its colliders.
## Rooftop water towers take the towers' material so they fade with them.
func _furniture(nav: Node3D, material: ShaderMaterial) -> void:
	var groups := {}
	for row in decor:
		var key := [row["kind"], floori(row["pos"].x / CELL), floori(row["pos"].z / CELL)]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(Transform3D(Basis(Vector3.UP, row["rot"]), row["pos"]))
	var bodies := {}
	for key in groups:
		var kind: String = key[0]
		var xfs: Array = groups[key]
		for mmi in batch(nav, kind, xfs, "Decor_" + kind):
			if kind == "water_tower":
				mmi.material_override = material
		if not bodies.has(kind):
			var proto := WorldBuilder.glb(kind)
			bodies[kind] = []
			for body: StaticBody3D in proto.find_children("*", "StaticBody3D", true, false):
				bodies[kind].append([WorldBuilder._relative_to(proto, body), body.get_children().map(func(cs): return [cs.shape, cs.transform])])
			proto.free()
		for b in bodies[kind]:
			for xf in xfs:
				var copy := StaticBody3D.new()
				copy.collision_layer = Layers.WORLD
				copy.collision_mask = 0
				for shape in b[1]:
					var cs := CollisionShape3D.new()
					cs.shape = shape[0]
					cs.transform = shape[1]
					copy.add_child(cs)
				copy.transform = xf * b[0]
				nav.add_child(copy)


## A light under every lamp head, switched by World with the other street
## lights at night.
func _lights(nav: Node3D) -> void:
	var lp := AssetMeta.vec(AssetMeta.get_asset("lamp_post").get("light_pos_godot", [0.0, 4.2, -1.2]))
	for l in lamps:
		var holder := Node3D.new()
		holder.name = "StreetLight"
		holder.transform = Transform3D(Basis(Vector3.UP, atan2(-l["dir"].x, -l["dir"].y)), Vector3(l["pos"].x, NycLevel.CURB, l["pos"].y))
		var light := OmniLight3D.new()
		light.name = "Light"
		light.position = lp + Vector3.DOWN * 0.3
		light.light_color = Color(1.0, 0.82, 0.55)
		light.omni_range = 13.0
		light.light_energy = 0.0
		light.shadow_enabled = false
		holder.add_child(light)
		holder.add_to_group("street_light")
		nav.add_child(holder)


## Trees per CELL cell as two batches: the full street_tree near the
## player, street_tree_lo farther out. Trunks collide in both. Crowns take the
## towers' material so they fade over the player too.
func _trees(nav: Node3D, material: ShaderMaterial) -> void:
	var cells := {}
	for t in _data["street_trees"]:
		var key := Vector2i(floori(t["pos"].x / CELL), floori(t["pos"].z / CELL))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(Transform3D(Basis(Vector3.UP, t["rot"]), t["pos"]))
	var trunk := BoxShape3D.new()
	trunk.size = Vector3(0.3, 2.6, 0.3)
	for key in cells:
		var xfs: Array = cells[key]
		var cell := {"center": (Vector2(key) + Vector2(0.5, 0.5)) * CELL,
			"near": batch(nav, "street_tree", xfs, "Trees_near"), "far": batch(nav, "street_tree_lo", xfs, "Trees_far")}
		for n in cell["near"] + cell["far"]:
			n.material_override = material
		for n in cell["near"]:
			n.visible = false
		tree_cells.append(cell)
		for xf in xfs:
			var body := StaticBody3D.new()
			body.collision_layer = Layers.WORLD
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			cs.shape = trunk
			cs.position.y = 1.3
			body.add_child(cs)
			body.transform = xf
			nav.add_child(body)


## One MultiMeshInstance per mesh in the GLB, no collision.
static func batch(parent: Node3D, kind: String, xfs: Array, name_: String) -> Array:
	var out := []
	var proto := WorldBuilder.glb(kind)
	for mi: MeshInstance3D in proto.find_children("*", "MeshInstance3D", true, false):
		var local := WorldBuilder._relative_to(proto, mi)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mi.mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i] * local)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = name_
		mmi.multimesh = mm
		parent.add_child(mmi)
		out.append(mmi)
	proto.free()
	return out


## Fenced gravel run on the park's east side.
func _dog_run(nav: Node3D) -> void:
	if park.size == Vector2.ZERO:
		return
	var c: Vector2 = park.position + park.size * DOG_RUN["at"]
	var h: Vector2 = DOG_RUN["size"] / 2
	var ring := PackedVector2Array([c + Vector2(-h.x, -h.y), c + Vector2(h.x, -h.y), c + Vector2(h.x, h.y), c + Vector2(-h.x, h.y)])
	var st := NycBuilder._st()
	var y := NycLevel.CURB + 0.03
	NycBuilder._polygon(st, ring, y, NycBuilder._lin("a89f8f", 0.95))
	var fence := NycBuilder._lin("25272a", 0.5)
	var sign := NycBuilder._winding(ring)
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		var n := Vector2(b.y - a.y, a.x - b.x).normalized() * sign
		NycBuilder._quad(st, a, b, y + 1.1, y + 1.18, n, fence)
		NycBuilder._quad(st, a, b, y + 0.05, y + 0.12, n, fence)
		var posts := int(a.distance_to(b) / 2.0)
		for k in posts + 1:
			var p := a.lerp(b, float(k) / posts)
			var d := (b - a).normalized() * 0.04
			NycBuilder._quad(st, p - d, p + d, y, y + 1.2, n, fence)
			NycBuilder._quad(st, p + d, p - d, y, y + 1.2, -n, fence)
	var mi := NycBuilder._commit(nav, "DogRun", st, Materials.palette())
	mi.set_meta("rect", Rect2(c - h, h * 2))
