class_name Interiors
## Which backdrop buildings of the micro level are enterable, as rows, and the
## hook that swaps their solid collider for a generated interior.

## building: the LevelMicro "buildings" row's position. entrance: world x,z
## the street door faces. facade: color of the outside wall faces.
## wall_material: what the facade breaks like (Destruction.MATERIALS);
## owner: whose walls they are (Law's victim when they break).
const MICRO := [
	{"id": "apt_nw", "building": Vector3(-30, 0, -20), "use": "walkup", "facade": "8c4a38", "entrance": Vector2(-30, -13),
		"wall_material": "brick", "owner": "tenants"},
	{"id": "office_n", "building": Vector3(6, 0, -21), "use": "office", "facade": "c9c3b6", "entrance": Vector2(6, -13),
		"wall_material": "concrete", "owner": "civilian"},
]


## After WorldBuilder.build and before the navmesh bake.
static func build_micro(content: Node3D, nav: Node3D, data: Dictionary) -> void:
	for row in MICRO:
		var b: Dictionary = data["buildings"].filter(func(x): return x["pos"].is_equal_approx(row["building"]))[0]
		var glb: Node3D = null
		for n in nav.get_children():
			if n.is_in_group("occluder") and n.position.is_equal_approx(b["pos"]):
				glb = n
		for body in glb.find_children("*", "StaticBody3D", true, false):
			body.free()
		var meta := AssetMeta.get_asset(b["kind"])
		var win: Dictionary = meta["windows"]
		var levels := PackedFloat32Array([InteriorBuilding.GROUND_TOP, win["ground_h"]])
		for i in int(win["floors"]):
			levels.append(levels[-1] + win["floor_h"])
		var bld := InteriorBuilding.create({"id": row["id"], "footprint": footprint(b["pos"], b["rot"], meta["footprint"]),
			"floors": levels.size() - 1, "levels": levels, "use": row["use"], "seed": hash(row["id"]) ^ Game.world.world_seed,
			"entrance": row["entrance"], "exterior": glb, "facade": row["facade"], "wall_material": row["wall_material"], "owner": row["owner"]})
		content.add_child(bld)


## Points a place at a ground-floor bedroom or living room of a generated
## building, so whoever goes there walks in and stays in that room.
static func house(places: Dictionary, place: String, bld: InteriorBuilding) -> void:
	var rooms: Array = bld.plan["floors"][0]["rooms"]
	var home: Dictionary = rooms.filter(func(r): return r["type"] in ["bedroom", "living"])[0]
	places[place]["pos"] = bld.room_point(0, home["id"])


## World ring of a rectangle footprint [w, d] turned by yaw about pos.
static func footprint(pos: Vector3, yaw: float, size: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var l := Vector3(c.x * size[0] * 0.5, 0, c.y * size[1] * 0.5)
		var w := Basis(Vector3.UP, yaw) * l + pos
		out.append(Vector2(w.x, w.z))
	return out


## InteriorBuilding.create spec for a NycLevel "towers" row. The NYC
## builder passes its own facade as "exterior" and may move "entrance" to
## the street side; without a skeleton nothing collides until approach.
static func nyc_spec(tower: Dictionary, base_y := 0.0) -> Dictionary:
	var floors := maxi(int(tower["floors"]), 1)
	var ring: PackedVector2Array = tower["footprint"]
	var longest := 0
	for i in ring.size():
		if ring[i].distance_to(ring[(i + 1) % ring.size()]) > ring[longest].distance_to(ring[(longest + 1) % ring.size()]):
			longest = i
	return {"id": tower["id"], "footprint": ring, "floors": floors, "use": InteriorGen.use_for(int(tower["landuse"]), floors),
		"seed": hash(tower["id"]), "base_y": base_y, "ground_h": 4.0,
		"floor_h": clampf((float(tower["height"]) - 4.0) / maxf(floors - 1, 1), 2.8, 4.2),
		"entrance": (ring[longest] + ring[(longest + 1) % ring.size()]) * 0.5, "exterior": null, "skeleton": false}


## The generated building with this id, or null.
static func building(id: String) -> InteriorBuilding:
	return Game.entity("bld_" + id) as InteriorBuilding
