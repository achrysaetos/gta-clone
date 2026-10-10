class_name NycBuilder
## Builds the imported NYC box (NycLevel.data()) into nodes: ground and road
## paint, raised blocks from the curb rings, buildings (NycFacade), street
## furniture and the park (NycStreet), then the same cars, residents and traffic WorldBuilder
## makes for the default level. Meshes are built at load from the level data,
## so the JSON stays the single source.

const DASH := Vector2(3.0, 0.15)
const DASH_EVERY := 9.0
## Markings stay this far from a junction center.
const JUNCTION_CLEAR := 13.0
## Navmesh tile size. One bake over the full default area (680 x 700 m at
## 0.15 m cells) crashes Recast; tiles of this size bake and join.
const NAV_TILE := 128.0
const NAV_MARGIN := 1.2
## Where a newsstand's goods sit, in its own frame.
const NEWSSTAND_SHELF := Vector3(0, 1.0, -0.9)
## Lawns and lots sit this far above the sidewalk.
const LOT_LIFT := 0.004
## Saved navmesh bakes (tools/import_nyc/bake_nav.sh).
const NAV_CACHE := "res://assets/nyc/%s_nav.res"

## Level -> the NycNavCache the last build loaded or baked, for the bake tool.
static var baked := {}

var _seed := 0
var _material: ShaderMaterial


static func build(world: Node3D, nav: NavigationRegion3D, data: Dictionary, rng: RandomNumberGenerator) -> void:
	var b := NycBuilder.new()
	b._seed = rng.seed
	b._material = Materials.palette().duplicate()
	b._ground(nav, data)
	b._blocks(nav, data)
	b._markings(nav, data)
	var facade := NycFacade.new(data, b._material, b._seed)
	var interiors := NycInteriors.new()
	interiors.name = "NycInteriors"
	var lived: Dictionary = data["lived_in"]
	for t in data["towers"]:
		var door: Variant = data["doors"].get(t["id"])
		interiors.add(t, facade.build(nav, t, door), door, lived.has(t["id"]))
	interiors.attach(world)
	for id in lived:
		data["places"][lived[id] + "_" + id]["pos"] = NycInteriors.room(interiors.building(id), lived[id])
	world.add_child(interiors)
	var street := NycStreet.new(data, facade)
	street.build(nav, b._material)
	var view := NycView.new()
	view.name = "NycView"
	view.material = b._material
	view.trees = street.tree_cells
	view.decor = street.decor
	view.signs = nav.find_children("*", "Label3D", true, false)
	world.add_child(view)
	var stand: Dictionary = street.decor.filter(func(d): return d["kind"] == "newsstand")[0]
	data["pickups"].append({"id": "pickup_nyc_watch", "item": "watch", "owner": "newsstand",
		"pos": stand["pos"] + Basis(Vector3.UP, stand.get("rot", 0.0)) * NEWSSTAND_SHELF})
	var crowd := NycCrowd.new()
	crowd.name = "NycCrowd"
	world.add_child(crowd)
	WorldBuilder.populate(world, data, rng)


## Navmesh tiles for the level's static geometry: the saved bake when its
## fingerprint matches the geometry just built, else a bake now. Each tile is
## its own region; the bake border keeps tile edges aligned so the navigation
## map joins them.
static func bake_tiles(nav: NavigationRegion3D, extent: Rect2, level: String) -> void:
	var template := nav.navigation_mesh
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(template, source, nav)
	var key := _fingerprint(template, source)
	var path := NAV_CACHE % level
	var cache: NycNavCache = load(path) if ResourceLoader.exists(path) else null
	if cache == null or cache.key != key:
		print("NycBuilder: no saved navmesh matches %s; baking it now (tools/import_nyc/bake_nav.sh saves one)" % level)
		cache = NycNavCache.new()
		cache.key = key
		cache.tiles = _bake(template, source, extent)
	baked[level] = cache
	for nm in cache.tiles:
		var region := NavigationRegion3D.new()
		region.name = "NavTile"
		region.navigation_mesh = nm
		nav.get_parent().add_child(region)


static func _bake(template: NavigationMesh, source: NavigationMeshSourceGeometryData3D, extent: Rect2) -> Array[NavigationMesh]:
	var out: Array[NavigationMesh] = []
	var x := extent.position.x
	while x < extent.end.x:
		var z := extent.position.y
		while z < extent.end.y:
			var tile := AABB(Vector3(x, -2, z), Vector3(minf(NAV_TILE, extent.end.x - x), 8, minf(NAV_TILE, extent.end.y - z)))
			var nm: NavigationMesh = template.duplicate()
			nm.filter_baking_aabb = tile.grow(NAV_MARGIN)
			nm.border_size = NAV_MARGIN
			NavigationServer3D.bake_from_source_geometry_data(nm, source)
			out.append(nm)
			z += NAV_TILE
		x += NAV_TILE
	return out


static func _fingerprint(template: NavigationMesh, source: NavigationMeshSourceGeometryData3D) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes([template.cell_size, template.cell_height, template.agent_radius, template.agent_height, template.agent_max_climb, NAV_TILE, NAV_MARGIN]))
	ctx.update(source.get_vertices().to_byte_array())
	ctx.update(source.get_indices().to_byte_array())
	return ctx.finish().hex_encode()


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
		centers.append(centroid(t["footprint"]))
	var y := NycLevel.CURB
	for blk in data["blocks"]:
		var curb: PackedVector2Array = blk["curb"]
		faces.append_array(_polygon(top, curb, y, Color.WHITE))
		faces.append_array(_walls(sides, curb, 0.0, y, Color.WHITE))
		for lot: PackedVector2Array in blk["lots"]:
			# The sidewalk ring around the park has the whole park as its
			# lot; the park block draws that ground itself.
			if data["blocks"].any(func(o): return o != blk and _inside(o["curb"], lot)):
				continue
			var built := centers.any(func(c): return Geometry2D.is_point_in_polygon(c, lot))
			_polygon(paving if built else lawn, lot, y + LOT_LIFT, Color.WHITE)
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


## True if every point of ring lies in poly.
static func _inside(ring: PackedVector2Array, poly: PackedVector2Array) -> bool:
	for p in ring:
		if not Geometry2D.is_point_in_polygon(p, poly):
			return false
	return true


static func centroid(ring: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in ring:
		c += p
	return c / ring.size()


## UV of geometry outside any window cell; the palette shader reads UV as
## (meters along the facade, floor) only on window-colored faces.
const NO_CELL := Vector2(0.0, -2.0)


## Emits a triangle facing `n`, whatever order the points come in.
static func _tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, n: Vector3, col: Color, uv0 := NO_CELL, uv1 := NO_CELL, uv2 := NO_CELL) -> void:
	if (p2 - p0).cross(p1 - p0).dot(n) < 0.0:
		var t := p1
		p1 = p2
		p2 = t
		var tu := uv1
		uv1 = uv2
		uv2 = tu
	st.set_color(col)
	st.set_normal(n)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_uv(uv1)
	st.add_vertex(p1)
	st.set_uv(uv2)
	st.add_vertex(p2)


## Vertical quad over edge a-b from y0 to y1 facing n (x/z plane normal).
## uv_a and uv_b are the window cells at a and b.
static func _quad(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, n: Vector2, col: Color, uv_a := NO_CELL, uv_b := NO_CELL) -> void:
	if y1 - y0 < 0.01:
		return
	var nn := Vector3(n.x, 0, n.y)
	var p := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
	_tri(st, p[0], p[1], p[2], nn, col, uv_a, uv_b, uv_b)
	_tri(st, p[0], p[2], p[3], nn, col, uv_a, uv_b, uv_a)


## Any planar quad p0..p3 facing n.
static func _flat(st: SurfaceTool, p: Array, n: Vector3, col: Color) -> void:
	_tri(st, p[0], p[1], p[2], n, col)
	_tri(st, p[0], p[2], p[3], n, col)


## Box standing on base (its bottom center): four walls and a top.
static func _box(st: SurfaceTool, base: Vector3, size: Vector3, wall: Color, top: Color) -> void:
	var hx := size.x / 2
	var hz := size.z / 2
	var c := [Vector2(base.x - hx, base.z - hz), Vector2(base.x + hx, base.z - hz), Vector2(base.x + hx, base.z + hz), Vector2(base.x - hx, base.z + hz)]
	for i in 4:
		var a: Vector2 = c[i]
		var b: Vector2 = c[(i + 1) % 4]
		var mid := (a + b) / 2
		var n := (mid - Vector2(base.x, base.z)).normalized()
		_quad(st, a, b, base.y, base.y + size.y, n, wall)
	var y := base.y + size.y
	_flat(st, c.map(func(p): return Vector3(p.x, y, p.y)), Vector3.UP, top)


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
