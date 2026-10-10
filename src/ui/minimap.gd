class_name Minimap
extends Control
## Round radar drawn from level data: lanes become roads, building footprints
## blocks, places become blips. It turns with the camera so up on the map is
## up on screen. Pursuers and blips past the rim are pinned to the edge. The
## parent masks drawing to the disc (clip_children).

const METERS := 46.0
const ROAD_WIDTH := 8.6
## Blip kinds drawn from level places and live actors.
const BLIPS := {
	"shop": {"color": Color("e8b83a"), "radius": 6.0, "glyph": "$"},
	"interior": {"color": Color("7fb3d5"), "radius": 4.0},
	"pursuer": {"color": Color("d4483b"), "radius": 5.0},
	"car": {"color": Color(0.85, 0.85, 0.85, 0.7), "radius": 2.5},
}

var _roads: Array = []
var _blocks: Array = []
## Sidewalk blocks (curb rings) of imported levels, drawn under the buildings.
var _curbs: Array = []
## The level the radar shows; it follows World.level across rebuilds.
var _level := "micro"
var _mesh: ArrayMesh
const ROAD_COLOR := Color(0.62, 0.6, 0.55, 0.9)
const CURB_COLOR := Color(0.2, 0.21, 0.22, 0.95)
const BLOCK_COLOR := Color(0.32, 0.33, 0.35, 0.95)
var _places: Array = []
var _cars: Array = []
var _cars_t := -100000
var _redraw_t := 0.0
## Roads and blocks are drawn once in world meters; each frame only moves this
## layer. Blips and the arrow redraw on _live.
var _static := Node2D.new()
var _live := Node2D.new()
## A 30 Hz radar reads as smooth and halves its cost.
const REDRAW_EVERY := 1.0 / 30.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_static)
	add_child(_live)
	_static.draw.connect(_draw_static)
	_live.draw.connect(_draw_live)
	load_level(LevelMicro.data())


func load_level(data: Dictionary) -> void:
	_roads.clear()
	var nodes: Dictionary = data["lanes"]["nodes"]
	for e in data["lanes"]["edges"]:
		_roads.append([nodes[e["from"]]["pos"], nodes[e["to"]]["pos"]])
	_blocks.clear()
	_curbs.clear()
	for blk in data.get("blocks", []):
		_curbs.append(blk["curb"])
	for t in data.get("towers", []):
		_blocks.append(Array(t["footprint"]).map(func(p): return Vector3(p.x, 0, p.y)))
	for b in data["buildings"]:
		var half := Vector2(b["size"].x, b["size"].z) / 2.0
		var corners := []
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(b["pos"] + Vector3(c.x * half.x, 0, c.y * half.y).rotated(Vector3.UP, b["rot"]))
		_blocks.append(corners)
	var shop := LevelMicro.SHOP
	if not data.has("towers"):
		_blocks.append([Vector3(shop.position.x, 0, shop.position.y), Vector3(shop.end.x, 0, shop.position.y),
			Vector3(shop.end.x, 0, shop.end.y), Vector3(shop.position.x, 0, shop.end.y)])
	_places.clear()
	for id in data["places"]:
		var p: Dictionary = data["places"][id]
		if id == "shop":
			_places.append({"kind": "shop", "pos": p["pos"]})
		# Imported levels mark a door on every building for residents; they
		# are not interiors the player can enter.
		elif p.get("inside", false) and not data.has("towers"):
			_places.append({"kind": "interior", "pos": p["pos"]})
	_build_mesh()
	_static.queue_redraw()


func _process(delta: float) -> void:
	if Game.world and Game.world.level != _level:
		_level = Game.world.level
		load_level(NycLevel.data(_level) if NycLevel.AREAS.has(_level) else LevelMicro.data())
	_redraw_t -= delta
	if _redraw_t > 0.0:
		return
	_redraw_t = REDRAW_EVERY
	var view := _view()
	_static.visible = not view.is_empty()
	if view:
		_static.transform = view["xf"]
	_live.queue_redraw()


## World meters (x, z) to radar pixels, turned so camera-forward is up.
func _view() -> Dictionary:
	var p: Node3D = Game.player
	var cam: Camera3D = Game.world.camera if Game.world else null
	if p == null or cam == null:
		return {}
	var look := -cam.global_basis.z
	var yaw := atan2(-look.x, -look.z)
	var origin := Vector2(p.global_position.x, p.global_position.z)
	var s := size.x / 2.0 / METERS
	return {"yaw": yaw, "xf": Transform2D(yaw, Vector2(s, s), 0.0, size / 2.0) * Transform2D(0.0, -origin)}


## Live blips this frame as {kind, pos}. Anything in the "pursuer" group
## (police cars, say) shows as a pursuer while the player is wanted.
func live_blips() -> Array:
	var out := []
	if Game.world == null:
		return out
	if Game.world.law.wanted > 0:
		for n in get_tree().get_nodes_in_group("npc"):
			# Parked patrol officers are hidden off the map yet still answer the call.
			if n.visible and not n.dead and n.has_node("Brain") and n.get_node("Brain").engaged():
				out.append({"kind": "pursuer", "pos": n.global_position})
		for n in get_tree().get_nodes_in_group("pursuer"):
			out.append({"kind": "pursuer", "pos": n.global_position})
	# Scanning every interactable for cars is the costly part; once a second
	# is enough to catch cars that spawn.
	var now := Time.get_ticks_msec()
	if now - _cars_t > 1000:
		_cars_t = now
		_cars = get_tree().get_nodes_in_group("interactable").filter(func(c): return c is Car)
	for c in _cars:
		if is_instance_valid(c) and not (Game.player and c == Game.player.vehicle):
			out.append({"kind": "car", "pos": c.global_position})
	return out


func _draw() -> void:
	draw_circle(size / 2.0, size.x / 2.0, Color(0.09, 0.1, 0.11, 0.86))


func _draw_static() -> void:
	if _mesh:
		_static.draw_mesh(_mesh, null)


## Roads, sidewalk blocks and buildings as one mesh in world meters, so the
## static layer is one draw call however many streets a level has.
func _build_mesh() -> void:
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var add_poly := func(poly: PackedVector2Array, col: Color) -> void:
		var idx := Geometry2D.triangulate_polygon(poly)
		for i in idx:
			verts.append(poly[i])
			colors.append(col)
	var add_roads := func() -> void:
		for seg in _roads:
			var a := Vector2(seg[0].x, seg[0].z)
			var b := Vector2(seg[1].x, seg[1].z)
			var side := (b - a).orthogonal().normalized() * ROAD_WIDTH / 2.0
			for p in [a - side, b - side, b + side, a - side, b + side, a + side]:
				verts.append(p)
				colors.append(ROAD_COLOR)
	# Imported levels draw roads under the sidewalk blocks, so curbs and the
	# park read; the default level draws them over its building blocks.
	if not _curbs.is_empty():
		add_roads.call()
	for c in _curbs:
		add_poly.call(c, CURB_COLOR)
	for b in _blocks:
		add_poly.call(PackedVector2Array(b.map(func(c): return Vector2(c.x, c.z))), BLOCK_COLOR)
	if _curbs.is_empty():
		add_roads.call()
	_mesh = null
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _draw_live() -> void:
	var view := _view()
	if view.is_empty():
		return
	var xf: Transform2D = view["xf"]
	var r := size.x / 2.0
	var center := size / 2.0
	var font := UiTheme.font(true)
	for place in _places:
		_blip(xf * Vector2(place["pos"].x, place["pos"].z), place["kind"], center, r, font)
	for b in live_blips():
		_blip(xf * Vector2(b["pos"].x, b["pos"].z), b["kind"], center, r, font)
	_live.draw_arc(center, r - 1.5, 0, TAU, 64, Color(0, 0, 0, 0.7), 3.0, true)
	var fwd: Vector3 = -Game.player.global_basis.z
	var heading := Vector2(fwd.x, fwd.z).rotated(view["yaw"]).angle()
	var arrow := PackedVector2Array([Vector2(9, 0), Vector2(-6, -6), Vector2(-3, 0), Vector2(-6, 6)])
	var at := Transform2D(heading, center)
	_live.draw_colored_polygon(at * arrow, Color.WHITE)
	_live.draw_polyline(at * PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color(0, 0, 0, 0.8), 1.5, true)


func _blip(at: Vector2, kind: String, center: Vector2, r: float, font: Font) -> void:
	var spec: Dictionary = BLIPS[kind]
	var rel := at - center
	var pinned: bool = rel.length() > r - spec["radius"] - 3.0
	if pinned:
		if kind == "car":
			return
		at = center + rel.normalized() * (r - spec["radius"] - 3.0)
	_live.draw_circle(at, spec["radius"] + 1.5, Color(0, 0, 0, 0.75))
	_live.draw_circle(at, spec["radius"], spec["color"])
	if spec.has("glyph"):
		_live.draw_string(font, at + Vector2(-4, 4.5), spec["glyph"], HORIZONTAL_ALIGNMENT_CENTER, 8, 12, Color(0.1, 0.08, 0.02))

