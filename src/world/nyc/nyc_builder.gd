class_name NycBuilder
## Builds the imported NYC box (NycLevel.data()) into nodes: ground and road
## paint, raised blocks from the curb rings, extruded towers with generated
## facades, trees, then the same cars, residents and traffic WorldBuilder
## makes for the default level. Meshes are built at load from the level data,
## so the JSON stays the single source.

## Facade looks by era: wall palette colors (each a Materials detail class, so
## the palette shader adds brick, stone or concrete), and the window band as a
## share of the floor height. "piers": vertical piers every N m read as punched
## windows; 0 leaves ribbon glazing.
const ERAS := [
	{"until": 1899, "walls": ["9a5a46", "7a4638"], "window": 0.5, "piers": 2.4, "cornice": true},
	{"until": 1939, "walls": ["d6cdbd", "c9b79a", "9a5a46"], "window": 0.52, "piers": 2.8, "cornice": true},
	{"until": 1979, "walls": ["b8b0a2", "9a948a"], "window": 0.45, "piers": 3.2, "cornice": false},
	{"until": 9999, "walls": ["8f897e"], "window": 0.78, "piers": 0.0, "cornice": false},
]
const ROOF := "6e6c69"
const BASE := "4a4540"
const GROUND_FLOOR := 4.4
const DASH := Vector2(3.0, 0.15)
const DASH_EVERY := 9.0
## Markings stay this far from a junction center.
const JUNCTION_CLEAR := 13.0
## Navmesh tile size. One bake over the full default area (680 x 700 m at
## 0.15 m cells) crashes Recast; tiles of this size bake and join.
const NAV_TILE := 128.0
const NAV_MARGIN := 1.2

var _seed := 0
var _material: ShaderMaterial


static func build(world: Node3D, nav: NavigationRegion3D, data: Dictionary, rng: RandomNumberGenerator) -> void:
	var b := NycBuilder.new()
	b._seed = rng.seed
	b._material = Materials.palette().duplicate()
	b._ground(nav, data)
	b._blocks(nav, data)
	b._markings(nav, data)
	for t in data["towers"]:
		b.tower(nav, t)
	WorldBuilder._decor_batched(nav, data["decor"])
	var view := NycView.new()
	view.name = "NycView"
	view.material = b._material
	world.add_child(view)
	_populate(world, data, rng)


## Bakes the navmesh in NAV_TILE tiles from one parse of the static geometry.
## Each tile is its own region; the bake border keeps tile edges aligned so
## the navigation map joins them.
static func bake_tiles(nav: NavigationRegion3D, extent: Rect2) -> void:
	var template := nav.navigation_mesh
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(template, source, nav)
	var x := extent.position.x
	while x < extent.end.x:
		var z := extent.position.y
		while z < extent.end.y:
			var tile := AABB(Vector3(x, -2, z), Vector3(minf(NAV_TILE, extent.end.x - x), 8, minf(NAV_TILE, extent.end.y - z)))
			var nm: NavigationMesh = template.duplicate()
			nm.filter_baking_aabb = tile.grow(NAV_MARGIN)
			nm.border_size = NAV_MARGIN
			NavigationServer3D.bake_from_source_geometry_data(nm, source)
			var region := NavigationRegion3D.new()
			region.name = "NavTile"
			region.navigation_mesh = nm
			nav.get_parent().add_child(region)
			z += NAV_TILE
		x += NAV_TILE


func _ground(nav: Node3D, data: Dictionary) -> void:
	var outer: Rect2 = data["outer"]
	var g := WorldBuilder.solid(nav, Vector3(outer.get_center().x, -0.5, outer.get_center().y), Vector3(outer.size.x, 1.0, outer.size.y), Materials.surface("asphalt"))
	g.name = "Ground"


## Each block is its curb ring raised to curb height: sidewalk on top, curb
## faces around. Lots inside a ring with no building on them are lawns.
func _blocks(nav: Node3D, data: Dictionary) -> void:
	var top := _st()
	var sides := _st()
	var lawn := _st()
	var paving := _st()
	var faces := PackedVector3Array()
	var centers: Array[Vector2] = []
	for t in data["towers"]:
		centers.append(_centroid(t["footprint"]))
	var y := NycLevel.CURB
	for blk in data["blocks"]:
		var curb: PackedVector2Array = blk["curb"]
		faces.append_array(_polygon(top, curb, y, Color.WHITE))
		faces.append_array(_walls(sides, curb, 0.0, y, Color.WHITE))
		for lot: PackedVector2Array in blk["lots"]:
			var built := centers.any(func(c): return Geometry2D.is_point_in_polygon(c, lot))
			_polygon(paving if built else lawn, lot, y + 0.004, Color.WHITE)
	_commit(nav, "Sidewalks", top, Materials.surface("sidewalk"))
	_commit(nav, "Curbs", sides, Materials.surface("curb"))
	_commit(nav, "Lawns", lawn, Materials.surface("grass"))
	_commit(nav, "Lots", paving, Materials.surface("paving"))
	_static_body(nav, "BlockCollision", faces)


func _markings(nav: Node3D, data: Dictionary) -> void:
	var st := _st()
	var centers := []
	for j in data["junctions"]:
		centers.append(Vector2(j["center"][0], j["center"][1]))
	for road in data["roads"]:
		for seg in road["segments"]:
			var a := NycLevel.v2(seg["a"])
			var b := NycLevel.v2(seg["b"])
			var d := (b - a).normalized()
			var s := 1.5
			while s < a.distance_to(b):
				var c := a + d * (s + DASH.x / 2)
				if centers.all(func(j): return c.distance_to(j) > JUNCTION_CLEAR):
					_flat_quad(st, c, d, DASH, 0.012)
				s += DASH_EVERY
	for c in data["crossings"]:
		var t: float = c["road"].x + 1.0
		while t < c["road"].y - 0.5:
			if c["axis"] == "z":
				_flat_quad(st, Vector2(c["at"], t), Vector2.RIGHT, Vector2(2.6, 0.8), 0.013)
			else:
				_flat_quad(st, Vector2(t, c["at"]), Vector2.DOWN, Vector2(2.6, 0.8), 0.013)
			t += 1.6
	var mi := _commit(nav, "RoadPaint", st, Materials.surface("road_paint"))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## One imported building: a static body in the "occluder" group holding a
## single facade mesh and a trimesh collider of its extruded footprint.
func tower(nav: Node3D, t: Dictionary) -> StaticBody3D:
	var ring: PackedVector2Array = t["footprint"]
	var h: float = t["height"]
	var era: Dictionary = ERAS.filter(func(e): return t["year"] <= e["until"])[0] if t["year"] > 0 else ERAS[1]
	var pick := absi(hash(t["id"]) ^ _seed)
	var wall := _lin(era["walls"][pick % era["walls"].size()], 0.85)
	var glass := _lin(Materials.WINDOW_COLOR, 0.12)
	var base := _lin(BASE, 0.9)
	var floors: int = t["floors"] if t["floors"] > 0 else maxi(1, roundi(h / 3.8))
	var ground := minf(GROUND_FLOOR, h)
	var floor_h := (h - ground) / maxi(floors - 1, 1)
	var st := _st()
	var faces := PackedVector3Array()
	var sign := _winding(ring)
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var edge := b - a
		var n := Vector2(edge.y, -edge.x).normalized() * sign
		var len_ := edge.length()
		# Ground floor: plinth, shopfront glass, fascia.
		if h > 3.6:
			_quad(st, a, b, 0.0, 0.6, n, base)
			_quad(st, a, b, 0.6, minf(3.4, ground - 0.2), n, glass if len_ > 2.0 else wall)
			_quad(st, a, b, minf(3.4, ground - 0.2), ground, n, wall)
		else:
			_quad(st, a, b, 0.0, h, n, wall)
		# Wall between one floor's window head and the next one's sill is a
		# single quad; a short edge (a rounded corner) is one quad top to bottom.
		var y := ground
		var wall_from := ground
		while y < h - 0.05:
			var top := minf(y + floor_h, h)
			if len_ > 1.2 and top - y > 2.0:
				var sill: float = y + (top - y) * (1.0 - era["window"]) * 0.5
				var head: float = top - (top - y) * (1.0 - era["window"]) * 0.5
				_quad(st, a, b, wall_from, sill, n, wall)
				_quad(st, a, b, sill, head, n, glass)
				wall_from = head
			y = top
		_quad(st, a, b, wall_from, h, n, wall)
		# Piers proud of the glazing turn ribbon windows into punched ones.
		if era["piers"] > 0.0 and h > ground + 1.0 and len_ > era["piers"]:
			var bays := int(len_ / era["piers"])
			for k in range(1, bays):
				var c := a + edge * (float(k) / bays)
				var w := edge.normalized() * 0.45
				_quad(st, c - w + n * 0.12, c + w + n * 0.12, ground, h - 0.2, n, wall)
		if era["cornice"] and h > 8.0:
			_quad(st, a + n * 0.35, b + n * 0.35, h - 0.9, h - 0.2, n, wall)
		faces.append_array(_wall_faces(a, b, 0.0, h, n))
	var roof := _lin(ROOF, 0.9)
	faces.append_array(_polygon(st, ring, h, roof))
	var body := StaticBody3D.new()
	body.name = t["id"]
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.add_to_group("occluder")
	body.set_meta("height", h)
	var mi := MeshInstance3D.new()
	mi.name = "Facade"
	st.set_material(_material)
	mi.mesh = st.commit()
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	nav.add_child(body)
	return body


static func _populate(world: Node3D, data: Dictionary, rng: RandomNumberGenerator) -> void:
	for c in data["cars"]:
		var car := Car.new()
		car.persist_id = c["id"]
		car.paint = c["paint"]
		car.owner_faction = c["owner"]
		car.position = c["pos"]
		car.rotation.y = c["rot"]
		world.add_child(car)
	for n in Population.generate(rng, data["places"], data["residents"]):
		var h := Humanoid.new()
		h.persist_id = n["id"]
		h.display_name = n["name"]
		h.faction = n["faction"]
		h.palette = n["palette"]
		h.armed = n["armed"]
		h.money = rng.randi_range(5, 40)
		h.position = n["pos"]
		h.add_to_group("npc")
		var brain := NpcBrain.new()
		brain.name = "Brain"
		brain.setup(n["role"], n["routine"], hash(n["id"]) ^ rng.seed, n.get("schedule", []), data["places"], data["stroll"], data["crossings"])
		h.add_child(brain)
		world.add_child(h)
		brain.settle_into_schedule()
	Traffic.build(world, data, rng.seed)


static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _commit(parent: Node3D, name_: String, st: SurfaceTool, material: Material) -> MeshInstance3D:
	st.set_material(material)
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = st.commit()
	parent.add_child(mi)
	return mi


static func _static_body(parent: Node3D, name_: String, faces: PackedVector3Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name_
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)
	return body


static func _lin(hex: String, rough: float) -> Color:
	var c := Color(hex).srgb_to_linear()
	c.a = rough
	return c


## +1 when the ring's outward normal of edge e is (e.y, -e.x), else -1.
static func _winding(ring: PackedVector2Array) -> float:
	var a := 0.0
	for i in ring.size():
		var p := ring[i]
		var q := ring[(i + 1) % ring.size()]
		a += p.x * q.y - q.x * p.y
	return 1.0 if a > 0.0 else -1.0


static func _centroid(ring: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in ring:
		c += p
	return c / ring.size()


## Emits a triangle facing `n`, whatever order the points come in.
static func _tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, n: Vector3, col: Color) -> void:
	if (p2 - p0).cross(p1 - p0).dot(n) < 0.0:
		var t := p1
		p1 = p2
		p2 = t
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(p0)
	st.add_vertex(p1)
	st.add_vertex(p2)


## Vertical quad over edge a-b from y0 to y1 facing n (x/z plane normal).
static func _quad(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, n: Vector2, col: Color) -> void:
	if y1 - y0 < 0.01:
		return
	var nn := Vector3(n.x, 0, n.y)
	var p := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
	_tri(st, p[0], p[1], p[2], nn, col)
	_tri(st, p[0], p[2], p[3], nn, col)


static func _wall_faces(a: Vector2, b: Vector2, y0: float, y1: float, n: Vector2) -> PackedVector3Array:
	var p := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
	var nn := Vector3(n.x, 0, n.y)
	var out := PackedVector3Array()
	for tri in [[p[0], p[1], p[2]], [p[0], p[2], p[3]]]:
		if (tri[2] - tri[0]).cross(tri[1] - tri[0]).dot(nn) < 0.0:
			tri = [tri[0], tri[2], tri[1]]
		out.append_array(PackedVector3Array(tri))
	return out


## Upward-facing polygon at height y; returns its triangles for collision.
static func _polygon(st: SurfaceTool, ring: PackedVector2Array, y: float, col: Color) -> PackedVector3Array:
	var out := PackedVector3Array()
	var idx := Geometry2D.triangulate_polygon(ring)
	if idx.is_empty():
		push_warning("NycBuilder: could not triangulate a %d-point ring" % ring.size())
	for i in range(0, idx.size(), 3):
		var p0 := Vector3(ring[idx[i]].x, y, ring[idx[i]].y)
		var p1 := Vector3(ring[idx[i + 1]].x, y, ring[idx[i + 1]].y)
		var p2 := Vector3(ring[idx[i + 2]].x, y, ring[idx[i + 2]].y)
		_tri(st, p0, p1, p2, Vector3.UP, col)
		if (p2 - p0).cross(p1 - p0).dot(Vector3.UP) < 0.0:
			out.append_array(PackedVector3Array([p0, p2, p1]))
		else:
			out.append_array(PackedVector3Array([p0, p1, p2]))
	return out


## Outward curb faces around a ring; returns them for collision.
static func _walls(st: SurfaceTool, ring: PackedVector2Array, y0: float, y1: float, col: Color) -> PackedVector3Array:
	var out := PackedVector3Array()
	var sign := _winding(ring)
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var n := Vector2(b.y - a.y, a.x - b.x).normalized() * sign
		_quad(st, a, b, y0, y1, n, col)
		out.append_array(_wall_faces(a, b, y0, y1, n))
	return out


## Flat paint quad centered at c, `size.x` long along d.
static func _flat_quad(st: SurfaceTool, c: Vector2, d: Vector2, size: Vector2, y: float) -> void:
	var u := d.normalized() * size.x / 2
	var v := Vector2(-d.y, d.x).normalized() * size.y / 2
	var p := [c - u - v, c + u - v, c + u + v, c - u + v]
	var q := p.map(func(x): return Vector3(x.x, y, x.y))
	_tri(st, q[0], q[1], q[2], Vector3.UP, Color.WHITE)
	_tri(st, q[0], q[2], q[3], Vector3.UP, Color.WHITE)
