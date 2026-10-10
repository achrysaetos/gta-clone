class_name WorldBuilder
## Instantiates level data into nodes under the world. Static geometry goes
## under the navigation region so the navmesh bakes from it.

const GEN := "res://assets/generated/"

static var _mats := {}


static func mat(hex: String, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var key := "%s/%s/%s" % [hex, rough, metal]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = rough
		m.metallic = metal
		_mats[key] = m
	return _mats[key]


static func glb(name_: String) -> Node3D:
	var path := GEN + name_ + ".glb"
	if ResourceLoader.exists(path):
		return (load(path) as PackedScene).instantiate()
	return null


## Box with collision on the WORLD layer.
static func solid(parent: Node, center: Vector3, size: Vector3, material: Material, visible_mesh := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if visible_mesh:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		bm.material = material
		mi.mesh = bm
		body.add_child(mi)
	parent.add_child(body)
	body.position = center
	return body


static func quad(parent: Node, center: Vector3, size: Vector2, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	pm.material = material
	mi.mesh = pm
	mi.position = center
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func build(world: Node3D, nav: NavigationRegion3D, data: Dictionary, rng: RandomNumberGenerator) -> void:
	var marks := _ground(nav)
	_shop(world, nav)
	var homes := {"shop": AABB(Vector3(LevelMicro.SHOP.position.x, -1, LevelMicro.SHOP.position.y), Vector3(LevelMicro.SHOP.size.x, 5, LevelMicro.SHOP.size.y))}
	var contents := {}
	var claimed: Array = data["lots"].duplicate()
	for row in data["interiors"]:
		var bld := _interior(world, nav, row, rng.seed)
		homes[row["id"]] = bld.interior
		contents[row["id"]] = bld.contents
		claimed.append({"kind": "interior", "rect": Rect2(bld.interior.position.x, bld.interior.position.z, bld.interior.size.x, bld.interior.size.z)})
	for f in data["furnishings"]:
		_furnish(contents[f["in"]], f)
	for b in data["buildings"]:
		_backdrop(nav, b, rng)
		var fp: Array = AssetMeta.get_asset(b["kind"]).get("footprint", [b["size"].x, b["size"].z])
		_corner_posts(nav, b["pos"], Vector2(fp[0], fp[1]) / 2, b["rot"])
	_corner_posts(nav, Vector3(LevelMicro.SHOP.get_center().x, 0, LevelMicro.SHOP.get_center().y), LevelMicro.SHOP.size / 2, 0.0)
	var filled := _filler(nav, data["buildings"], claimed, rng)
	_frontage(nav, data["buildings"], claimed + filled, rng.seed)
	_surfaces(nav, marks + _lot_surfaces(data["lots"]))
	_decor_batched(nav, data["decor"].filter(func(d): return not d.get("wall", false)))
	for d in data["decor"].filter(func(d): return d.get("wall", false)):
		_mount(nav, data["buildings"], d)
	for i in data["props"].size():
		var p: Dictionary = data["props"][i]
		var prop := Destructible.new()
		prop.persist_id = "prop_%s_%d" % [p["kind"], i]
		prop.kind = p["kind"]
		prop.owner_faction = p.get("owner", "")
		prop.position = p["pos"]
		prop.rotation.y = p["rot"]
		prop.add_to_group("nav_source")
		world.add_child(prop)
	for p in data["pickups"]:
		var pk := Pickup.new()
		pk.persist_id = p["id"]
		pk.item_id = p["item"]
		pk.owner_faction = p["owner"]
		pk.position = p["pos"]
		world.add_child(pk)
	for c in data["cars"]:
		var car := Car.new()
		car.persist_id = c["id"]
		car.paint = c["paint"]
		car.owner_faction = c["owner"]
		car.position = c["pos"]
		car.rotation.y = c["rot"]
		world.add_child(car)
	var npcs: Array = data["npcs"] + Population.generate(rng, data["places"], data["residents"])
	for n in npcs:
		var h := Humanoid.new()
		h.persist_id = n["id"]
		h.display_name = n["name"]
		h.faction = n["faction"]
		h.palette = n["palette"]
		h.armed = n["armed"]
		h.money = rng.randi_range(5, 40)
		h.position = n["pos"]
		h.add_to_group("npc")
		if n["role"] == "shopkeeper":
			h.add_to_group("vendor")
			h.set_meta("home", homes[n.get("home", "shop")])
		var brain := NpcBrain.new()
		brain.name = "Brain"
		brain.setup(n["role"], n["routine"], hash(n["id"]) ^ rng.seed, n.get("schedule", []), data["places"], data["stroll"], data["crossings"])
		h.add_child(brain)
		world.add_child(h)
		brain.settle_into_schedule()
	Traffic.build(world, data, rng.seed)


## Returns the road markings as surface rows for _surfaces.
static func _ground(nav: Node) -> Array:
	var ext := LevelMicro.OUTER
	var lot := solid(nav, Vector3(ext.get_center().x, -0.5, ext.get_center().y), Vector3(ext.size.x, 1.0, ext.size.y), Materials.surface("lot"))
	lot.name = "Ground"
	var asphalt := Materials.surface("asphalt")
	var rz := LevelMicro.ROAD_Z
	var cx := LevelMicro.CROSS_X
	quad(nav, Vector3(ext.get_center().x, 0.005, (rz.x + rz.y) / 2), Vector2(ext.size.x, rz.y - rz.x), asphalt)
	quad(nav, Vector3((cx.x + cx.y) / 2, 0.004, ext.get_center().y), Vector2(cx.y - cx.x, ext.size.y), asphalt)
	var marks := []
	var x := ext.position.x + 2.0
	while x < ext.end.x:
		if x < cx.x - 1.0 or x > cx.y + 1.0:
			marks.append(["road_paint", Vector3(x, 0.01, 0), Vector3(2.2, 0.004, 0.16)])
		x += 4.5
	var z := ext.position.y + 2.0
	while z < ext.end.y:
		if z < rz.x - 1.0 or z > rz.y + 1.0:
			marks.append(["road_paint", Vector3((cx.x + cx.y) / 2, 0.01, z), Vector3(0.16, 0.004, 2.2)])
		z += 4.5
	for c in LevelMicro.data()["crossings"]:
		for i in 6:
			var t: float = c["road"].x + 1.0 + i * 1.6
			if c["axis"] == "z":
				marks.append(["road_paint", Vector3(c["at"], 0.011, t), Vector3(2.6, 0.004, 0.8)])
			else:
				marks.append(["road_paint", Vector3(t, 0.011, c["at"]), Vector3(0.8, 0.004, 2.6)])
	var walk := Materials.surface("sidewalk")
	var curb := Materials.surface("curb")
	var h := LevelMicro.CURB
	var w := LevelMicro.SIDEWALK
	# Sidewalk slabs, split around the cross street so the road stays clear.
	for zs in [rz.x - w / 2, rz.y + w / 2]:
		for seg in [Vector2(ext.position.x, cx.x), Vector2(cx.y, ext.end.x)]:
			solid(nav, Vector3((seg.x + seg.y) / 2, h / 2, zs), Vector3(seg.y - seg.x, h, w), walk)
			var edge: float = rz.x if zs < 0 else rz.y
			quad(nav, Vector3((seg.x + seg.y) / 2, h + 0.002, edge + (-0.12 if zs < 0 else 0.12)), Vector2(seg.y - seg.x, 0.24), curb)
	for xs in [cx.x - w / 2, cx.y + w / 2]:
		for seg in [Vector2(ext.position.y, rz.x - w), Vector2(rz.y + w, ext.end.y)]:
			solid(nav, Vector3(xs, h / 2, (seg.x + seg.y) / 2), Vector3(w, h, seg.y - seg.x), walk)
	return marks


## The corner shop asset faces -Z; the level turns it to face the street.
static func _shop(world: Node3D, nav: Node) -> void:
	var c := LevelMicro.SHOP_CENTER
	var shop := glb("corner_shop")
	shop.name = "CornerShop"
	shop.position = c
	shop.rotation.y = PI
	nav.add_child(shop)
	# The breakable Destructible window replaces the static pane.
	shop.get_node("Window").free()
	shop.get_node("Sign").material_override = Materials.palette(true)
	var door := Door.new()
	door.persist_id = "door_shop"
	door.owner_faction = "shop"
	door.position = shop.transform * AssetMeta.vec(AssetMeta.get_asset("corner_shop")["door_hinge_godot"])
	door.rotation.y = PI
	world.add_child(door)
	var interior_light := OmniLight3D.new()
	interior_light.light_color = Color(1.0, 0.93, 0.8)
	interior_light.light_energy = 1.2
	interior_light.omni_range = 9.0
	interior_light.position = c + Vector3(0, 3.2, 0)
	nav.add_child(interior_light)
	var bld := Building.new()
	var r := LevelMicro.SHOP
	bld.interior = AABB(Vector3(r.position.x, -1, r.position.y), Vector3(r.size.x, 5, r.size.y))
	bld.roof = shop.get_node("Roof")
	var basis := shop.basis
	bld.add_side(basis * Vector3.FORWARD, [shop.get_node("WallFront"), shop.get_node("Awning"), shop.get_node("Sign")])
	bld.add_side(basis * Vector3.BACK, [shop.get_node("WallBack")])
	bld.add_side(basis * Vector3.LEFT, [shop.get_node("WallLeft")])
	bld.add_side(basis * Vector3.RIGHT, [shop.get_node("WallRight")])
	shop.add_child(bld)


static func _interior(world: Node3D, nav: Node, row: Dictionary, seed_value: int) -> Building:
	var shell := Building.shell(row)
	nav.add_child(shell)
	Materials.light_windows([shell.get_node("WallFront")], Building.windows(row), Materials.window_seed(seed_value, row["pos"]))
	var door := Door.new()
	door.persist_id = "door_" + row["id"]
	door.owner_faction = row.get("owner", "")
	door.transform = Building.door_transform(row)
	world.add_child(door)
	return shell.get_node("Cutaway")


## Furniture GLBs keep their own colliders, which join the navmesh because
## the interior's contents node sits under the navigation region.
static func _furnish(contents: Node3D, f: Dictionary) -> void:
	var node := glb(f["kind"])
	node.transform = contents.global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, f["rot"]), f["pos"])
	contents.add_child(node)


static func _backdrop(nav: Node, b: Dictionary, rng: RandomNumberGenerator) -> void:
	var node := glb(b["kind"])
	var size: Vector3 = b["size"]
	if node:
		node.position = b["pos"]
		node.rotation.y = b["rot"]
		node.add_to_group("occluder")
		nav.add_child(node)
		Materials.light_windows(node.find_children("*", "MeshInstance3D", true, false), AssetMeta.get_asset(b["kind"]).get("windows", {}), Materials.window_seed(rng.seed, b["pos"]))
		return
	var tones := ["9a5a46", "b8b0a2", "7d8a8f", "a39176", "8a6f5e"]
	var body := solid(nav, b["pos"] + Vector3(0, size.y / 2, 0), size, mat(tones[rng.randi() % tones.size()]))
	body.add_to_group("occluder")
	var win := mat("2d3a44", 0.15, 0.2)
	var floors := int(size.y / 3.0)
	for f in range(1, floors):
		for side in [-1, 1]:
			var strip := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(size.x * 0.86, 1.3, 0.05)
			bm.material = win
			strip.mesh = bm
			strip.position = Vector3(0, -size.y / 2 + f * 3.0 + 0.4, side * (size.z / 2 + 0.01))
			body.add_child(strip)
			var strip2 := MeshInstance3D.new()
			var bm2 := BoxMesh.new()
			bm2.size = Vector3(0.05, 1.3, size.z * 0.86)
			bm2.material = win
			strip2.mesh = bm2
			strip2.position = Vector3(side * (size.x / 2 + 0.01), -size.y / 2 + f * 3.0 + 0.4, 0)
			body.add_child(strip2)


## Rings the playable blocks with backdrop buildings so the city reads as
## continuing past the edge. Cells overlapping roads or authored buildings stay empty.
static func _filler(nav: Node, authored: Array, lots: Array, rng: RandomNumberGenerator) -> Array:
	var placed := []
	var cell := 18.0
	var rz := LevelMicro.ROAD_Z
	var cx := LevelMicro.CROSS_X
	var w := LevelMicro.SIDEWALK
	var kinds := ["apartment_a", "apartment_b", "office_c"]
	var x := LevelMicro.OUTER.position.x + cell / 2
	while x < LevelMicro.OUTER.end.x:
		var z := LevelMicro.OUTER.position.y + cell / 2
		while z < LevelMicro.OUTER.end.y:
			var rect := Rect2(x - cell / 2, z - cell / 2, cell, cell)
			var on_road := rect.intersects(Rect2(-1000, rz.x - w - 1, 2000, rz.y - rz.x + 2 * w + 2)) \
				or rect.intersects(Rect2(cx.x - w - 1, -1000, cx.y - cx.x + 2 * w + 2, 2000))
			var clash := false
			for lot in lots:
				clash = clash or rect.intersects(lot["rect"])
			for b in authored:
				var bs: Vector3 = b["size"]
				clash = clash or rect.intersects(Rect2(b["pos"].x - bs.x / 2, b["pos"].z - bs.z / 2, bs.x, bs.z))
			if not on_road and not clash and rng.randf() < 0.85:
				var size := Vector3(rng.randf_range(12, 15), rng.randf_range(9, 20), rng.randf_range(12, 15))
				_backdrop(nav, {"kind": kinds[rng.randi() % kinds.size()], "pos": Vector3(x, 0, z), "rot": rng.randi_range(0, 3) * PI / 2, "size": size}, rng)
				placed.append({"kind": "filler", "rect": rect})
			z += cell
		x += cell
	return placed


## Static dressing, batched: every instance of a kind draws through one
## MultiMesh per mesh node, so dressing density costs draw calls per kind,
## not per prop. Each instance keeps the GLB's own colliders for the navmesh.
static func _decor_batched(nav: Node3D, rows: Array) -> void:
	var by_kind := {}
	for d in rows:
		if not by_kind.has(d["kind"]):
			by_kind[d["kind"]] = []
		by_kind[d["kind"]].append(Transform3D(Basis(Vector3.UP, d.get("rot", 0.0)), d["pos"]))
	for kind in by_kind:
		var proto := glb(kind)
		var xfs: Array = by_kind[kind]
		for mi: MeshInstance3D in proto.find_children("*", "MeshInstance3D", true, false):
			var local := _relative_to(proto, mi)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mi.mesh
			mm.instance_count = xfs.size()
			for i in xfs.size():
				mm.set_instance_transform(i, xfs[i] * local)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Decor_%s_%s" % [kind, mi.name]
			mmi.multimesh = mm
			nav.add_child(mmi)
		for body: StaticBody3D in proto.find_children("*", "StaticBody3D", true, false):
			var local := _relative_to(proto, body)
			for xf in xfs:
				var copy := StaticBody3D.new()
				copy.collision_layer = Layers.WORLD
				copy.collision_mask = 0
				for shape: CollisionShape3D in body.get_children():
					var cs := CollisionShape3D.new()
					cs.shape = shape.shape
					cs.transform = shape.transform
					copy.add_child(cs)
				copy.transform = xf * local
				nav.add_child(copy)
		proto.free()


## Fixtures on an authored building's wall (fire escapes, service doors) ride
## on the building node, so they hide with it when it occludes the player.
static func _mount(nav: Node3D, buildings: Array, d: Dictionary) -> void:
	var parent: Node3D = nav
	for b in buildings:
		var bs: Vector3 = b["size"]
		var rect := Rect2(b["pos"].x - bs.x / 2, b["pos"].z - bs.z / 2, bs.x, bs.z).grow(0.5)
		if rect.has_point(Vector2(d["pos"].x, d["pos"].z)):
			for n in nav.get_children():
				if n.is_in_group("occluder") and n.position.is_equal_approx(b["pos"]):
					parent = n
	var node := glb(d["kind"])
	node.transform = parent.global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, d.get("rot", 0.0)), d["pos"])
	parent.add_child(node)


## Round posts on the outer corners of a footprint, so walkers rounding a
## building slide off the corner instead of jamming on it.
static func _corner_posts(nav: Node3D, center: Vector3, half: Vector2, rot: float) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var corner := center + Basis(Vector3.UP, rot) * Vector3(sx * half.x, 0, sz * half.y)
			Building.post(nav, corner + Vector3.UP * 2.0, 4.0, 0.2)


static func _relative_to(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != root:
		xf = n.transform * xf
		n = n.get_parent()
	return xf


## The 18 m filler grid skips every cell that touches the main street's
## sidewalks, which leaves a 14 m strip beside them empty past the authored
## blocks. Frontage fills it with apartments facing the street, from its own
## generator so the population drawn after the build stays the same.
static func _frontage(nav: Node, authored: Array, claimed: Array, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x5eed
	var kinds := ["apartment_a", "apartment_b"]
	var ext := LevelMicro.EXTENT
	var outer := LevelMicro.OUTER
	var setback := LevelMicro.ROAD_Z.y + LevelMicro.SIDEWALK + 1.0 + 7.0
	var x := outer.position.x + 8.0
	while x < outer.end.x:
		if x < ext.position.x - 7.0 or x > ext.end.x + 7.0:
			for side in [-1.0, 1.0]:
				var p := Vector3(x, 0, side * setback)
				var rect := Rect2(p.x - 7, p.z - 7, 14, 14)
				var clash := false
				for lot in claimed:
					clash = clash or rect.intersects(lot["rect"])
				for bld in authored:
					var bs: Vector3 = bld["size"]
					clash = clash or rect.intersects(Rect2(bld["pos"].x - bs.x / 2, bld["pos"].z - bs.z / 2, bs.x, bs.z))
				if not clash:
					_backdrop(nav, {"kind": kinds[rng.randi() % kinds.size()], "pos": p, "rot": 0.0 if side > 0 else PI, "size": Vector3(14, 12, 14)}, rng)
		x += 16.0


## Flat ground surfaces, batched into one mesh per Materials surface, so
## lots and markings cost draw calls per material, not per rectangle.
## rows: [surface name, center, size].
static func _surfaces(nav: Node3D, rows: Array) -> void:
	var by_surface := {}
	for r in rows:
		if not by_surface.has(r[0]):
			by_surface[r[0]] = []
		by_surface[r[0]].append([r[1], r[2], Color.WHITE])
	for name_ in by_surface:
		var mi := Building.boxes_mesh(nav, "Surface_" + name_, by_surface[name_], Materials.surface(name_))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A lot row's kind names its Materials surface; "layer" stacks overlapping lots.
static func _lot_surfaces(lots: Array) -> Array:
	var rows := []
	for lot in lots:
		var r: Rect2 = lot["rect"]
		var y: float = 0.004 + lot.get("layer", 0) * 0.002
		rows.append([lot["kind"], Vector3(r.get_center().x, y, r.get_center().y), Vector3(r.size.x, 0.004, r.size.y)])
		if lot["kind"] == "parking":
			var x := r.position.x + 1.0
			while x <= r.end.x - 1.0:
				for z in [r.position.y + 3.0, r.end.y - 3.0]:
					rows.append(["road_paint", Vector3(x, y + 0.004, z), Vector3(0.12, 0.004, 5.0)])
				x += 2.6
	return rows
