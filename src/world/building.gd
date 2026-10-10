class_name Building
extends Node
## Keeps an interior readable from the overhead camera: while the followed
## actor is inside, the roof and every wall facing the camera are hidden.
## Furnishings under `contents` only draw while the actor is inside; the roof
## hides them otherwise. Visibility only; collision is untouched.

const PALETTE_MAT := "res://assets/generated/palette_material.tres"
const WALL := 0.2
const DOOR_GAP := 1.4
const STOOP := 0.45

var interior: AABB
var roof: Node3D
var contents: Node3D
## Each entry: {"normal": outward Vector3, "nodes": Array[Node3D]}
var sides: Array = []


func add_side(normal: Vector3, nodes: Array) -> void:
	sides.append({"normal": normal, "nodes": nodes})


func _process(_delta: float) -> void:
	var p: Node3D = Game.player
	if p == null or roof == null:
		return
	var inside := interior.has_point(p.global_position + Vector3.UP * 0.5)
	roof.visible = not inside
	if contents:
		contents.visible = inside
	var to_cam: Vector3 = Game.world.camera.global_basis.z
	to_cam.y = 0
	to_cam = to_cam.normalized()
	for side in sides:
		var show: bool = not inside or side["normal"].dot(to_cam) < 0.2
		for n in side["nodes"]:
			n.visible = show


## World-space footprint of a LevelMicro "interiors" row, 5 m tall.
static func footprint(row: Dictionary) -> AABB:
	var s: Vector3 = row["size"]
	var xf := Transform3D(Basis(Vector3.UP, row["rot"]), row["pos"])
	var box := xf * AABB(Vector3(-s.x / 2, -1, -s.z / 2), Vector3(s.x, 5, s.z))
	return box


## Builds an enterable one-room shell from a LevelMicro "interiors" row, front
## toward local -Z like every asset: floor, four walls with the front split
## around the door gap and glazed either side, roof with parapet, awning and
## sign. Visuals are vertex-colored boxes merged into one mesh per cutaway
## group; collision is plain boxes on the WORLD layer. The door itself is a
## persistent Door the caller adds outside the navmesh.
static func shell(row: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = row["id"].to_pascal_case()
	root.position = row["pos"]
	root.rotation.y = row["rot"]
	var s: Vector3 = row["size"]
	var w := s.x
	var h := s.y
	var d := s.z
	var wall := _lin(row["wall"])
	var trim := _lin(row["trim"])
	var base := wall.darkened(0.35)
	var glass := _lin(Materials.WINDOW_COLOR)

	var floor_boxes := []
	if row.has("floor2"):
		var tile := 0.6
		var nx := int(ceil(w / tile))
		var nz := int(ceil(d / tile))
		for i in nx:
			for k in nz:
				var x0 := -w / 2 + i * tile
				var z0 := -d / 2 + k * tile
				var size := Vector3(minf(tile, w / 2 - x0), 0.1, minf(tile, d / 2 - z0))
				floor_boxes.append([Vector3(x0 + size.x / 2, 0.05, z0 + size.z / 2), size, _lin(row["floor"] if (i + k) % 2 == 0 else row["floor2"])])
	else:
		floor_boxes.append([Vector3(0, 0.05, 0), Vector3(w, 0.1, d), _lin(row["floor"])])
	boxes_mesh(root, "Floor", floor_boxes)
	WorldBuilder.solid(root, Vector3(0, 0.05, 0), Vector3(w, 0.1, d), null, false)

	var back := []
	var bc := Vector3(0, h / 2, d / 2 - WALL / 2)
	back.append([bc, Vector3(w, h, WALL), wall])
	_trim(back, bc, Vector3(w, h, WALL), Vector3.BACK, trim, base)
	var left := []
	var lc := Vector3(-w / 2 + WALL / 2, h / 2, 0)
	left.append([lc, Vector3(WALL, h, d - 2 * WALL), wall])
	_trim(left, lc, Vector3(WALL, h, d - 2 * WALL), Vector3.LEFT, trim, base)
	var right := []
	var rc := Vector3(w / 2 - WALL / 2, h / 2, 0)
	right.append([rc, Vector3(WALL, h, d - 2 * WALL), wall])
	_trim(right, rc, Vector3(WALL, h, d - 2 * WALL), Vector3.RIGHT, trim, base)
	for c in [[bc, Vector3(w, h, WALL)], [lc, Vector3(WALL, h, d)], [rc, Vector3(WALL, h, d)]]:
		WorldBuilder.solid(root, c[0], c[1], null, false)

	var front := []
	var fz := -d / 2 + WALL / 2
	var door: float = row["door"]
	var door_top := 2.45
	for span in [Vector2(-w / 2, door - DOOR_GAP / 2), Vector2(door + DOOR_GAP / 2, w / 2)]:
		var a: float = span.x
		var b: float = span.y
		if b - a < 0.05:
			continue
		WorldBuilder.solid(root, Vector3((a + b) / 2, h / 2, fz), Vector3(b - a, h, WALL), null, false)
		if b - a < 1.4:
			front.append([Vector3((a + b) / 2, h / 2, fz), Vector3(b - a, h, WALL), wall])
			continue
		var post := 0.3
		for p in [Vector2(a, a + post), Vector2(b - post, b)]:
			front.append([Vector3((p.x + p.y) / 2, h / 2, fz), Vector3(post, h, WALL), wall])
		var inner := Vector2(a + post, b - post)
		var cx := (inner.x + inner.y) / 2
		var span_w := inner.y - inner.x
		front.append([Vector3(cx, 0.45, fz), Vector3(span_w, 0.9, WALL), wall])
		if h > 5.5:
			front.append([Vector3(cx, 3.3, fz), Vector3(span_w, 1.4, WALL), wall])
			front.append([Vector3(cx, 4.7, fz + 0.04), Vector3(span_w, 1.4, 0.06), glass])
			front.append([Vector3(cx, (5.4 + h) / 2, fz), Vector3(span_w, h - 5.4, WALL), wall])
			front.append([Vector3(cx, 4.03, fz - 0.06), Vector3(span_w + 0.1, 0.06, 0.16), trim])
		else:
			front.append([Vector3(cx, (2.6 + h) / 2, fz), Vector3(span_w, h - 2.6, WALL), wall])
		front.append([Vector3(cx, 1.75, fz + 0.04), Vector3(span_w, 1.7, 0.06), glass])
		front.append([Vector3(cx, 0.93, fz - 0.06), Vector3(span_w + 0.1, 0.06, 0.16), trim])
		var mullions := int(span_w / 1.6)
		for i in range(1, mullions + 1):
			front.append([Vector3(inner.x + span_w * i / (mullions + 1), 1.75, fz - 0.02), Vector3(0.06, 1.7, 0.1), trim])
	front.append([Vector3(door, (door_top + h) / 2, fz), Vector3(DOOR_GAP, h - door_top, WALL), wall])
	WorldBuilder.solid(root, Vector3(door, (door_top + h) / 2, fz), Vector3(DOOR_GAP, h - door_top, WALL), null, false)
	front.append([Vector3(door, door_top + 0.04, fz - 0.06), Vector3(DOOR_GAP + 0.16, 0.08, 0.14), trim])
	# A stoop bridges the strip between the facade and the sidewalk, so the
	# doorway has no pit for walkers to catch on.
	for jx in [door - DOOR_GAP / 2, door + DOOR_GAP / 2]:
		for jz in [-d / 2, -d / 2 + WALL]:
			post(root, Vector3(jx, h / 2, jz), h)
	for cx in [-w / 2, w / 2]:
		for cz in [-d / 2, d / 2]:
			post(root, Vector3(cx, h / 2, cz), h, 0.2)
	var stoop := Vector3(DOOR_GAP + 1.2, 0.1, STOOP)
	boxes_mesh(root, "Stoop", [[Vector3(door, 0.05, -d / 2 - STOOP / 2), stoop, _lin("cfc8ba")]])
	WorldBuilder.solid(root, Vector3(door, 0.05, -d / 2 - STOOP / 2), stoop, null, false)
	_trim(front, Vector3(0, h / 2, fz), Vector3(w, h, WALL), Vector3.FORWARD, trim, base)

	var awning_y := 2.75
	var awn_w := w - 0.6
	var stripes := int(awn_w / 0.5)
	for i in stripes:
		var x0 := -awn_w / 2 + i * awn_w / stripes
		var col := _lin(row["awning"] if i % 2 == 0 else row.get("awning2", row["awning"]))
		front.append([Vector3(x0 + awn_w / stripes / 2, awning_y, -d / 2 - 0.6), Vector3(awn_w / stripes, 0.08, 1.2), col])
		front.append([Vector3(x0 + awn_w / stripes / 2, awning_y - 0.15, -d / 2 - 1.18), Vector3(awn_w / stripes, 0.3, 0.04), col])
	var sign_w := minf(w * 0.75, 0.42 * row["sign"].length() + 0.8)
	var sign_y := (awning_y + 0.2 + h - 0.3) / 2
	front.append([Vector3(0, sign_y, -d / 2 - 0.06), Vector3(sign_w, minf(0.8, h - 0.5 - awning_y - 0.2), 0.12), _lin(row["sign_bg"])])
	# The awning hides the lit glazing from the overhead camera, so at night
	# the shop shows itself by the light it throws on the sidewalk.
	var spill := OmniLight3D.new()
	spill.name = "ShopSpill"
	spill.add_to_group("shop_light")
	spill.light_color = Color(row.get("light", Color(1.0, 0.9, 0.75)))
	spill.light_energy = 0.0
	spill.omni_range = maxf(4.5, w * 0.6)
	spill.omni_attenuation = 1.4
	spill.shadow_enabled = false
	spill.position = Vector3(0, 1.4, -d / 2 - 0.9)
	root.add_child(spill)
	var front_mesh := boxes_mesh(root, "WallFront", front)
	var label := Label3D.new()
	label.name = "SignText"
	label.text = row["sign"]
	label.font_size = 96
	label.pixel_size = 0.0055
	label.outline_size = 0
	label.modulate = Color(row["sign_fg"])
	label.double_sided = false
	label.position = Vector3(0, sign_y, -d / 2 - 0.13)
	label.rotation.y = PI
	front_mesh.add_child(label)

	var roof_boxes := [[Vector3(0, h + 0.1, 0), Vector3(w, 0.2, d), _lin("6e6c69")]]
	for c in [[Vector3(0, h + 0.4, -d / 2 + 0.1), Vector3(w, 0.6, 0.2)], [Vector3(0, h + 0.4, d / 2 - 0.1), Vector3(w, 0.6, 0.2)],
			[Vector3(-w / 2 + 0.1, h + 0.4, 0), Vector3(0.2, 0.6, d)], [Vector3(w / 2 - 0.1, h + 0.4, 0), Vector3(0.2, 0.6, d)]]:
		roof_boxes.append([c[0], c[1], trim])
	roof_boxes.append([Vector3(w * 0.15, h + 0.6, d * 0.2), Vector3(1.2, 0.8, 0.9), _lin("cfcac0")])
	roof_boxes.append([Vector3(-w * 0.2, h + 0.35, -d * 0.15), Vector3(0.7, 0.3, 0.7), _lin("8f897e")])
	var roof_mesh := boxes_mesh(root, "Roof", roof_boxes)
	var back_mesh := boxes_mesh(root, "WallBack", back)
	var left_mesh := boxes_mesh(root, "WallLeft", left)
	var right_mesh := boxes_mesh(root, "WallRight", right)

	var bld := Building.new()
	bld.name = "Cutaway"
	bld.interior = footprint(row)
	bld.roof = roof_mesh
	bld.contents = Node3D.new()
	bld.contents.name = "Contents"
	bld.contents.visible = false
	root.add_child(bld.contents)
	var light := OmniLight3D.new()
	light.light_color = Color(row.get("light", Color(1.0, 0.93, 0.8)))
	light.light_energy = 1.3
	light.omni_range = maxf(w, d) * 0.75
	light.position = Vector3(0, h - 0.6, 0)
	bld.contents.add_child(light)
	var partitions := []
	for p in row.get("partitions", []):
		partitions.append([p[0], p[1], wall.lightened(0.25)])
		WorldBuilder.solid(root, p[0], p[1], null, false)
	if not partitions.is_empty():
		boxes_mesh(bld.contents, "Partitions", partitions)
	bld.add_side(root.basis * Vector3.FORWARD, [front_mesh])
	bld.add_side(root.basis * Vector3.BACK, [back_mesh])
	bld.add_side(root.basis * Vector3.LEFT, [left_mesh])
	bld.add_side(root.basis * Vector3.RIGHT, [right_mesh])
	root.add_child(bld)
	return root


## Window grid (asset_meta "windows" format) over the shell's glazing: the
## storefront below the awning, and on a tall shell the upper band as one floor.
static func windows(row: Dictionary) -> Dictionary:
	var s: Vector3 = row["size"]
	return {"ground_h": 2.6, "floor_h": s.y - 2.6, "pier": 0.0, "floors": 1, "size": [s.x, s.z], "cols": [3, 1]}


## Local transform of the door hinge for a row (leaf along +X, outside -Z).
static func door_transform(row: Dictionary) -> Transform3D:
	var local := Vector3(row["door"] - 1.2 / 2, 0.0, -row["size"].z / 2)
	var xf := Transform3D(Basis(Vector3.UP, row["rot"]), row["pos"])
	return xf * Transform3D(Basis.IDENTITY, local)


## A cornice at the top and a darker plinth at the base, proud of the wall face.
static func _trim(boxes: Array, c: Vector3, size: Vector3, out: Vector3, trim: Color, base: Color) -> void:
	var flat := Vector3(size.x + 0.1, 0.0, size.z + 0.1)
	boxes.append([Vector3(c.x, size.y - 0.15, c.z) + out * 0.05, flat + Vector3(0, 0.3, 0), trim])
	boxes.append([Vector3(c.x, 0.2, c.z) + out * 0.02, Vector3(size.x, 0.4, size.z) + out.abs() * 0.04, base])


## A round collision post: a walker steering almost straight into a square
## corner stops dead (below the body's minimum slide angle); a post deflects it.
static func post(parent: Node3D, center: Vector3, height: float, radius := 0.12) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	shape.shape = cyl
	body.add_child(shape)
	body.position = center
	parent.add_child(body)


static func _lin(hex) -> Color:
	return Color(hex).srgb_to_linear()


## One mesh from axis-aligned boxes [center, size, linear color], drawn with
## the shared vertex-color palette material.
static func boxes_mesh(parent: Node3D, name_: String, boxes: Array, material: Material = null) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in boxes:
		_box(st, b[0], b[1], b[2])
	st.set_material(material if material else load(PALETTE_MAT))
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = st.commit()
	parent.add_child(mi)
	return mi


const _FACES := [
	[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
	[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
	[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
]


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var half := s / 2
	for f in _FACES:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o := c + n * half
		var du := u * half
		var dv := v * half
		var quad := [o - du - dv, o - du + dv, o + du + dv, o + du - dv]
		st.set_color(col)
		st.set_normal(n)
		for i in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(quad[i])
