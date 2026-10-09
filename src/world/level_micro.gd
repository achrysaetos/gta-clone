class_name LevelMicro
## The first micro-neighborhood as data: one main street, a cross street,
## an enterable corner shop and a security post. Positions are meters,
## X east, Z south. WorldBuilder turns this into nodes.

const ROAD_Z := Vector2(-5.0, 5.0)
const CROSS_X := Vector2(26.0, 36.0)
const SIDEWALK := 4.0
const CURB := 0.12
const EXTENT := Rect2(-46, -44, 100, 88)
## Ground, roads and filler blocks continue out to here so edges never show void.
const OUTER := Rect2(-150, -150, 300, 300)

## The corner shop asset is centered here and turned to face the street (+Z).
## Its door ends up at the west end of the front wall, the window to the east.
## Traffic lane centers sit this far from a street's center line (right-hand traffic).
const LANE := 1.8

const SHOP_CENTER :=Vector3(-10.5, 0, -13.5)
const SHOP := Rect2(-15.5, -17.5, 10, 8)


static func data() -> Dictionary:
	var shop_xf := Transform3D(Basis(Vector3.UP, PI), SHOP_CENTER)
	var meta := AssetMeta.get_asset("corner_shop")
	var win: Vector3 = shop_xf * AssetMeta.vec(meta["window_center_godot"])
	var counter := Vector3(-15.0, 0.05, -13.2)
	return {
		"buildings": [
			{"kind": "apartment_a", "pos": Vector3(-30, 0, -20), "rot": 0.0, "size": Vector3(14, 12, 14)},
			{"kind": "office_c", "pos": Vector3(6, 0, -21), "rot": 0.0, "size": Vector3(16, 18, 16)},
			{"kind": "apartment_b", "pos": Vector3(46, 0, -20), "rot": 0.0, "size": Vector3(14, 9, 14)},
			{"kind": "apartment_b", "pos": Vector3(-26, 0, 21), "rot": PI, "size": Vector3(14, 9, 14)},
			{"kind": "apartment_a", "pos": Vector3(-8, 0, 21), "rot": PI, "size": Vector3(14, 12, 14)},
			{"kind": "office_c", "pos": Vector3(12, 0, 22), "rot": PI, "size": Vector3(16, 15, 16)},
			{"kind": "apartment_a", "pos": Vector3(48, 0, 21), "rot": PI, "size": Vector3(14, 12, 14)},
		],
		"props": [
			{"kind": "lamp_post", "pos": Vector3(-22, CURB, -5.6), "rot": PI},
			{"kind": "lamp_post", "pos": Vector3(-4, CURB, -5.6), "rot": PI},
			{"kind": "lamp_post", "pos": Vector3(14, CURB, -5.6), "rot": PI},
			{"kind": "lamp_post", "pos": Vector3(-14, CURB, 5.6), "rot": 0.0},
			{"kind": "lamp_post", "pos": Vector3(4, CURB, 5.6), "rot": 0.0},
			{"kind": "lamp_post", "pos": Vector3(22, CURB, 5.6), "rot": 0.0},
			{"kind": "lamp_post", "pos": Vector3(42, CURB, -5.6), "rot": PI},
			{"kind": "hydrant", "pos": Vector3(-1, CURB, -5.7), "rot": 0.0},
			{"kind": "hydrant", "pos": Vector3(18, CURB, 5.7), "rot": 0.0},
			{"kind": "trash_bin", "pos": Vector3(-5.6, CURB, -8.2), "rot": 0.0, "owner": "shop"},
			{"kind": "trash_bin", "pos": Vector3(9, CURB, 6.2), "rot": 0.0},
			{"kind": "newspaper_box", "pos": Vector3(-3.8, CURB, -7.8), "rot": 0.0},
			{"kind": "bench", "pos": Vector3(0, CURB, 7.6), "rot": PI},
			{"kind": "bench", "pos": Vector3(-20, CURB, -7.8), "rot": 0.0},
			{"kind": "bench", "pos": Vector3(14, CURB, 7.6), "rot": PI},
			{"kind": "bench", "pos": Vector3(37.9, CURB, -18), "rot": -PI / 2},
			{"kind": "traffic_cone", "pos": Vector3(27, 0, -30.5), "rot": 0.0},
			{"kind": "traffic_cone", "pos": Vector3(25, CURB, -32.6), "rot": 0.0},
			{"kind": "traffic_cone", "pos": Vector3(23, CURB, -34.7), "rot": 0.0},
			{"kind": "window", "pos": win - Vector3(0, meta["window_size"][1] / 2.0, 0), "rot": 0.0, "owner": "shop"},
		],
		"decor": [
			{"kind": "street_tree", "pos": Vector3(-10, CURB, 7.4)},
			{"kind": "street_tree", "pos": Vector3(10, CURB, -7.4)},
			{"kind": "street_tree", "pos": Vector3(-28, CURB, 7.4)},
			{"kind": "street_tree", "pos": Vector3(18, CURB, 7.4)},
			{"kind": "dumpster", "pos": Vector3(-3.2, CURB, -17.0), "rot": PI / 2},
			{"kind": "barrier", "pos": Vector3(37.5, 0, -14.0), "rot": PI / 2},
			{"kind": "shelf", "pos": Vector3(-10.0, 0.05, -16.95), "rot": PI},
			{"kind": "shelf", "pos": Vector3(-10.0, 0.05, -13.6), "rot": PI},
			{"kind": "fridge", "pos": Vector3(-6.6, 0.05, -17.05), "rot": PI},
			{"kind": "counter", "pos": Vector3(-14.2, 0.05, -13.2), "rot": -PI / 2},
		],
		"pickups": [
			{"id": "pickup_soda_1", "item": "soda", "pos": Vector3(-10.6, 1.2, -16.6), "owner": "shop"},
			{"id": "pickup_chips_1", "item": "chips", "pos": Vector3(-9.4, 1.2, -16.6), "owner": "shop"},
			{"id": "pickup_medkit_1", "item": "medkit", "pos": Vector3(-10.0, 1.2, -13.2), "owner": "shop"},
			{"id": "pickup_watch_1", "item": "watch", "pos": Vector3(-14.2, 1.12, -12.5), "owner": "shop"},
			{"id": "pickup_cash_1", "item": "cash", "pos": Vector3(-14.2, 1.12, -13.9), "owner": "shop"},
			{"id": "pickup_soda_2", "item": "soda", "pos": Vector3(-6.6, 1.2, -16.45), "owner": "shop"},
			{"id": "pickup_lighter_1", "item": "lighter", "pos": Vector3(-9.2, 1.2, -13.2), "owner": "shop"},
		],
		"npcs": [
			{"id": "npc_shopkeeper", "name": "Marta", "role": "shopkeeper", "faction": "shop", "pos": counter, "armed": false,
				"palette": {"skin": Color("c58c6a"), "shirt": Color("c2463a"), "pants": Color("2e3440"), "shoes": Color("1c1c1c"), "hair": Color("2a1d17")},
				"routine": [
					{"pos": counter, "wait_min": 6.0, "wait_max": 12.0, "face": Vector3(-10.0, 0, -12.0)},
					{"pos": Vector3(-10.0, 0.05, -15.6), "wait_min": 2.0, "wait_max": 4.0, "face": Vector3(-10.0, 0, -17.5)},
					{"pos": Vector3(-6.6, 0.05, -15.8), "wait_min": 1.5, "wait_max": 3.0, "face": Vector3(-6.6, 0, -17.5)},
				]},
			{"id": "npc_guard", "name": "Officer Diaz", "role": "guard", "faction": "security", "pos": Vector3(6, CURB, 7.0), "armed": true,
				"palette": {"skin": Color("8d5a3c"), "shirt": Color("2b3a55"), "pants": Color("1d2333"), "shoes": Color("111111"), "hair": Color("111111")},
				"routine": [
					{"pos": Vector3(6, CURB, 7.0), "wait_min": 4.0, "wait_max": 8.0, "face": Vector3(6, 0, 0)},
					{"pos": Vector3(20, CURB, 7.0), "wait_min": 1.0, "wait_max": 2.0},
					{"pos": Vector3(-14, CURB, 7.0), "wait_min": 1.0, "wait_max": 2.0},
				]},
			{"id": "npc_ped_1", "name": "Jonah", "role": "pedestrian", "faction": "civilian", "pos": Vector3(-24, CURB, -7.0), "armed": false,
				"palette": {"skin": Color("e0b48f"), "shirt": Color("e8b83a"), "pants": Color("3a4a5c"), "shoes": Color("6b4a30"), "hair": Color("8a6a3a")},
				"routine": [
					{"pos": Vector3(-24, CURB, -7.0), "wait_min": 0.0, "wait_max": 1.0},
					{"pos": Vector3(-20, CURB, -7.4), "wait_min": 5.0, "wait_max": 9.0},
					{"pos": Vector3(20, CURB, -7.0), "wait_min": 0.0, "wait_max": 1.0},
					{"pos": Vector3(20, CURB, 7.0), "wait_min": 0.0, "wait_max": 1.0},
					{"pos": Vector3(-24, CURB, 7.0), "wait_min": 0.0, "wait_max": 1.0},
				]},
			{"id": "npc_ped_2", "name": "Priya", "role": "pedestrian", "faction": "civilian", "pos": Vector3(30, CURB, 8.0), "armed": false,
				"palette": {"skin": Color("a8735a"), "shirt": Color("5a8a6a"), "pants": Color("ddd6c8"), "shoes": Color("eeeeee"), "hair": Color("1a1310")},
				"routine": [
					{"pos": Vector3(38, CURB, 7.0), "wait_min": 0.0, "wait_max": 1.0},
					{"pos": Vector3(38, CURB, -20.0), "wait_min": 2.0, "wait_max": 4.0},
					{"pos": Vector3(38, CURB, 7.0), "wait_min": 0.0, "wait_max": 1.0},
					{"pos": Vector3(-2, CURB, 7.6), "wait_min": 6.0, "wait_max": 10.0},
				]},
		],
		"cars": [
			{"id": "car_player", "pos": Vector3(-1.5, 0.5, 4.0), "rot": -PI / 2, "paint": Color("3f7f86"), "owner": "player"},
			{"id": "car_civ_1", "pos": Vector3(8, 0.5, -4.0), "rot": PI / 2, "paint": Color("c2463a"), "owner": "civilian"},
		],
		"lanes": _lanes(),
		"traffic": [
			{"id": "car_traffic_1", "model": "hatch", "lane": "east_entry>east_in", "at": 55.0, "paint": Color("d8c9a3"), "owner": "civilian",
				"driver": {"id": "npc_driver_1", "name": "Ruth", "palette": {"skin": Color("e3b28e"), "shirt": Color("4a6fa5"), "pants": Color("2c2c34"), "shoes": Color("3a2a1e"), "hair": Color("b9a27a")}}},
			{"id": "car_traffic_2", "model": "van", "lane": "west_entry>west_in", "at": 45.0, "paint": Color("2f4a3a"), "owner": "civilian",
				"driver": {"id": "npc_driver_2", "name": "Tomas", "palette": {"skin": Color("9b6646"), "shirt": Color("d0d0c8"), "pants": Color("3b3f4a"), "shoes": Color("1c1c1c"), "hair": Color("1a1310")}}},
			{"id": "car_traffic_3", "model": "sedan", "lane": "north_entry>north_in", "at": 65.0, "paint": Color("6d6f74"), "owner": "civilian",
				"driver": {"id": "npc_driver_3", "name": "Ines", "palette": {"skin": Color("c58c6a"), "shirt": Color("8a3b5c"), "pants": Color("23262e"), "shoes": Color("5a3d2b"), "hair": Color("3b2416")}}},
			{"id": "car_traffic_4", "model": "hatch", "lane": "south_entry>south_in", "at": 75.0, "paint": Color("b5652b"), "owner": "civilian",
				"driver": {"id": "npc_driver_4", "name": "Kofi", "palette": {"skin": Color("6e4630"), "shirt": Color("e0c34a"), "pants": Color("2e3a4c"), "shoes": Color("eeeeee"), "hair": Color("111111")}}},
		],
		## Patrol cars: each comes out once the wanted level reaches `stars`.
		"police": [
			{"id": "car_police_1", "stars": 2, "paint": Color("1d2333"),
				"officer": {"id": "npc_officer_1", "name": "Officer Reyes", "palette": {"skin": Color("b98563"), "shirt": Color("2b3a55"), "pants": Color("1d2333"), "shoes": Color("111111"), "hair": Color("1a1310")}}},
			{"id": "car_police_2", "stars": 3, "paint": Color("1d2333"),
				"officer": {"id": "npc_officer_2", "name": "Officer Park", "palette": {"skin": Color("e0b48f"), "shirt": Color("2b3a55"), "pants": Color("1d2333"), "shoes": Color("111111"), "hair": Color("3b2416")}}},
		],
		"player": {"pos": Vector3(-6.5, CURB, -6.5), "rot": PI, "money": 20, "armed": true},
		"lots": [
			{"kind": "parking", "rect": Rect2(10, -46, 15, 16)},
			{"kind": "plaza", "rect": Rect2(-17, -19, 13, 10)},
			{"kind": "plaza", "rect": Rect2(-6, -19, 4, 10)},
		],
		"residents": 24,
		## Named places schedules refer to. Doors sit 0.6 m off building faces.
		"places": {
			"home_apt_nw": {"pos": Vector3(-30, 0, -12.4), "inside": true},
			"home_apt_sw": {"pos": Vector3(-26, 0, 13.4), "inside": true},
			"home_apt_s": {"pos": Vector3(-8, 0, 13.4), "inside": true},
			"home_apt_se": {"pos": Vector3(48, 0, 13.4), "inside": true},
			"home_apt_ne": {"pos": Vector3(46, 0, -12.4), "inside": true},
			"work_office_n": {"pos": Vector3(6, 0, -12.4), "inside": true},
			"work_office_s": {"pos": Vector3(12, 0, 13.4), "inside": true},
			"shop": {"pos": Vector3(-12.6, 0.05, -13.6), "inside": false},
			## Benches: "pos" is where people walk up to; they sit at seat + axis * offset.
			"bench_main_s": {"pos": Vector3(0, CURB, 7.0), "seat": Vector3(0, CURB, 7.55), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(0, 0, 0), "seats": 2},
			"bench_main_n": {"pos": Vector3(-20, CURB, -7.3), "seat": Vector3(-20, CURB, -7.85), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(-20, 0, 0), "seats": 2},
			"bench_east_s": {"pos": Vector3(14, CURB, 7.0), "seat": Vector3(14, CURB, 7.55), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(14, 0, 0), "seats": 2},
			"bench_cross_e": {"pos": Vector3(37.3, CURB, -18), "seat": Vector3(37.85, CURB, -18), "axis": Vector3.BACK, "inside": false, "face": Vector3(31, 0, -18), "seats": 2},
		},
		## Sidewalk points strollers wander between.
		"stroll": [Vector3(-36, CURB, -7), Vector3(-18, CURB, -7), Vector3(-2, CURB, -7), Vector3(18, CURB, -7), Vector3(38, CURB, -7),
			Vector3(-36, CURB, 7), Vector3(-14, CURB, 7), Vector3(8, CURB, 7), Vector3(24, CURB, 7), Vector3(38, CURB, 7),
			Vector3(38, CURB, -24), Vector3(24, CURB, -24), Vector3(38, CURB, 24), Vector3(24, CURB, 24)],
		## Pedestrian crossings. A road spans `road` along `axis`; walkers cross at `at`.
		"crossings": [
			{"axis": "z", "road": ROAD_Z, "at": 24.0},
			{"axis": "z", "road": ROAD_Z, "at": -24.0},
			{"axis": "x", "road": CROSS_X, "at": -12.0},
			{"axis": "x", "road": CROSS_X, "at": 12.0},
		],
		"spawn_points": {"hospital": Vector3(44, CURB, 7.0), "release": Vector3(4, CURB, 7.5)},
	}


## Directed traffic lanes. Main street runs east-west through z = 0, the cross
## street north-south through x = 31. Cars wait at junction nodes until the
## intersection is free; at an exit node a car leaves the map and re-enters at
## an entry node. A radius makes an edge a turn (6 m right, 7 m left).
static func _lanes() -> Dictionary:
	var mid := (CROSS_X.x + CROSS_X.y) / 2.0
	var west := CROSS_X.x - 6.0
	var east := CROSS_X.y + 6.0
	var north := ROAD_Z.x - 6.0
	var south := ROAD_Z.y + 6.0
	var far := OUTER.end.x - 5.0
	return {
		"nodes": {
			"east_entry": {"pos": Vector3(-far, 0, LANE), "dir": Vector3.RIGHT, "entry": true},
			"east_in": {"pos": Vector3(west, 0, LANE), "dir": Vector3.RIGHT, "junction": "cross"},
			"east_out": {"pos": Vector3(east, 0, LANE), "dir": Vector3.RIGHT},
			"east_exit": {"pos": Vector3(far, 0, LANE), "dir": Vector3.RIGHT, "exit": true},
			"west_entry": {"pos": Vector3(far, 0, -LANE), "dir": Vector3.LEFT, "entry": true},
			"west_in": {"pos": Vector3(east, 0, -LANE), "dir": Vector3.LEFT, "junction": "cross"},
			"west_out": {"pos": Vector3(west, 0, -LANE), "dir": Vector3.LEFT},
			"west_exit": {"pos": Vector3(-far, 0, -LANE), "dir": Vector3.LEFT, "exit": true},
			"south_entry": {"pos": Vector3(mid - LANE, 0, -far), "dir": Vector3.BACK, "entry": true},
			"south_in": {"pos": Vector3(mid - LANE, 0, north), "dir": Vector3.BACK, "junction": "cross"},
			"south_out": {"pos": Vector3(mid - LANE, 0, south), "dir": Vector3.BACK},
			"south_exit": {"pos": Vector3(mid - LANE, 0, far), "dir": Vector3.BACK, "exit": true},
			"north_entry": {"pos": Vector3(mid + LANE, 0, far), "dir": Vector3.FORWARD, "entry": true},
			"north_in": {"pos": Vector3(mid + LANE, 0, south), "dir": Vector3.FORWARD, "junction": "cross"},
			"north_out": {"pos": Vector3(mid + LANE, 0, north), "dir": Vector3.FORWARD},
			"north_exit": {"pos": Vector3(mid + LANE, 0, -far), "dir": Vector3.FORWARD, "exit": true},
		},
		"edges": [
			{"from": "east_entry", "to": "east_in"}, {"from": "east_out", "to": "east_exit"},
			{"from": "east_in", "to": "east_out"},
			{"from": "east_in", "to": "south_out", "radius": 6.0},
			{"from": "east_in", "to": "north_out", "radius": 7.0},
			{"from": "west_entry", "to": "west_in"}, {"from": "west_out", "to": "west_exit"},
			{"from": "west_in", "to": "west_out"},
			{"from": "west_in", "to": "north_out", "radius": 6.0},
			{"from": "west_in", "to": "south_out", "radius": 7.0},
			{"from": "south_entry", "to": "south_in"}, {"from": "south_out", "to": "south_exit"},
			{"from": "south_in", "to": "south_out"},
			{"from": "south_in", "to": "west_out", "radius": 6.0},
			{"from": "south_in", "to": "east_out", "radius": 7.0},
			{"from": "north_entry", "to": "north_in"}, {"from": "north_out", "to": "north_exit"},
			{"from": "north_in", "to": "north_out"},
			{"from": "north_in", "to": "east_out", "radius": 6.0},
			{"from": "north_in", "to": "west_out", "radius": 7.0},
		],
	}
