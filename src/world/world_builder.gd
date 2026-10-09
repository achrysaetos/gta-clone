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
	_ground(nav)
	_shop(world, nav)
	for b in data["buildings"]:
		_backdrop(nav, b, rng)
	for lot in data["lots"]:
		_lot(nav, lot)
	_filler(nav, data["buildings"], data["lots"], rng)
	for d in data["decor"]:
		_decor(nav, d)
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
			h.set_meta("home", AABB(Vector3(LevelMicro.SHOP.position.x, -1, LevelMicro.SHOP.position.y), Vector3(LevelMicro.SHOP.size.x, 5, LevelMicro.SHOP.size.y)))
		var brain := NpcBrain.new()
		brain.name = "Brain"
		brain.setup(n["role"], n["routine"], hash(n["id"]) ^ rng.seed, n.get("schedule", []), data["places"], data["stroll"], data["crossings"])
		h.add_child(brain)
		world.add_child(h)
		brain.settle_into_schedule()
	Traffic.build(world, data, rng.seed)


static func _ground(nav: Node) -> void:
	var ext := LevelMicro.OUTER
	var lot := solid(nav, Vector3(ext.get_center().x, -0.5, ext.get_center().y), Vector3(ext.size.x, 1.0, ext.size.y), Materials.surface("lot"))
	lot.name = "Ground"
	var asphalt := Materials.surface("asphalt")
	var rz := LevelMicro.ROAD_Z
	var cx := LevelMicro.CROSS_X
	quad(nav, Vector3(ext.get_center().x, 0.005, (rz.x + rz.y) / 2), Vector2(ext.size.x, rz.y - rz.x), asphalt)
	quad(nav, Vector3((cx.x + cx.y) / 2, 0.004, ext.get_center().y), Vector2(cx.y - cx.x, ext.size.y), asphalt)
	var line := Materials.surface("road_paint")
	var x := ext.position.x + 2.0
	while x < ext.end.x:
		if x < cx.x - 1.0 or x > cx.y + 1.0:
			quad(nav, Vector3(x, 0.012, 0), Vector2(2.2, 0.16), line)
		x += 4.5
	var z := ext.position.y + 2.0
	while z < ext.end.y:
		if z < rz.x - 1.0 or z > rz.y + 1.0:
			quad(nav, Vector3((cx.x + cx.y) / 2, 0.012, z), Vector2(0.16, 2.2), line)
		z += 4.5
	for c in LevelMicro.data()["crossings"]:
		for i in 6:
			var t: float = c["road"].x + 1.0 + i * 1.6
			if c["axis"] == "z":
				quad(nav, Vector3(c["at"], 0.013, t), Vector2(2.6, 0.8), line)
			else:
				quad(nav, Vector3(t, 0.013, c["at"]), Vector2(0.8, 2.6), line)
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


static func _backdrop(nav: Node, b: Dictionary, rng: RandomNumberGenerator) -> void:
	var node := glb(b["kind"])
	var size: Vector3 = b["size"]
	if node:
		node.position = b["pos"]
		node.rotation.y = b["rot"]
		node.add_to_group("occluder")
		nav.add_child(node)
		Materials.light_windows(node, b["kind"], Materials.window_seed(rng.seed, b["pos"]))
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
static func _filler(nav: Node, authored: Array, lots: Array, rng: RandomNumberGenerator) -> void:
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
			z += cell
		x += cell


static func _lot(nav: Node, lot: Dictionary) -> void:
	var r: Rect2 = lot["rect"]
	quad(nav, Vector3(r.get_center().x, 0.006, r.get_center().y), r.size, Materials.surface(lot["kind"] if Materials.SURFACES.has(lot["kind"]) else "lot"))
	if lot["kind"] != "parking":
		return
	var line := Materials.surface("road_paint")
	var x := r.position.x + 1.0
	while x <= r.end.x - 1.0:
		quad(nav, Vector3(x, 0.012, r.position.y + 3.0), Vector2(0.12, 5.0), line)
		quad(nav, Vector3(x, 0.012, r.end.y - 3.0), Vector2(0.12, 5.0), line)
		x += 2.6


static func _decor(nav: Node, d: Dictionary) -> void:
	var node := glb(d["kind"])
	var size: Vector3 = {"street_tree": Vector3(0.6, 4.0, 0.6), "dumpster": Vector3(2.0, 1.4, 1.2), "barrier": Vector3(2.0, 0.8, 0.6),
		"shelf": Vector3(2.0, 1.6, 0.5), "fridge": Vector3(1.2, 2.0, 0.8), "counter": Vector3(2.4, 1.0, 0.7)}[d["kind"]]
	if node:
		node.position = d["pos"]
		node.rotation.y = d.get("rot", 0.0)
		nav.add_child(node)
		if node.find_children("*", "StaticBody3D", true, false).is_empty():
			solid(nav, d["pos"] + Vector3(0, size.y / 2, 0), size, null, false).rotation.y = d.get("rot", 0.0)
		return
	var colors := {"street_tree": "4f6b3a", "dumpster": "3f6b4f", "barrier": "b8b0a2", "shelf": "c9c2b0", "fridge": "dfe6ea", "counter": "7a5236"}
	var s := solid(nav, d["pos"] + Vector3(0, size.y / 2, 0), size, mat(colors[d["kind"]]))
	s.rotation.y = d.get("rot", 0.0)
