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

## Shop interior box: x range, z range. The front wall is at z = SHOP.end.y,
## facing the street.
const SHOP := Rect2(-16, -18, 11, 8.5)
const SHOP_DOOR_X := -8.2
const SHOP_WINDOW_X := -12.6


static func data() -> Dictionary:
	var front := SHOP.end.y
	var counter := Vector3(-14.2, 0, -14.0)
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
			{"kind": "traffic_cone", "pos": Vector3(24, 0, 3.5), "rot": 0.0},
			{"kind": "traffic_cone", "pos": Vector3(24.6, 0, 1.8), "rot": 0.0},
			{"kind": "traffic_cone", "pos": Vector3(25, 0, 0.2), "rot": 0.0},
			{"kind": "window", "pos": Vector3(SHOP_WINDOW_X, 0.9, front), "rot": 0.0, "owner": "shop"},
		],
		"decor": [
			{"kind": "street_tree", "pos": Vector3(-10, CURB, 7.4)},
			{"kind": "street_tree", "pos": Vector3(10, CURB, -7.4)},
			{"kind": "street_tree", "pos": Vector3(-28, CURB, 7.4)},
			{"kind": "street_tree", "pos": Vector3(18, CURB, 7.4)},
			{"kind": "dumpster", "pos": Vector3(-3.2, CURB, -17.0), "rot": PI / 2},
			{"kind": "barrier", "pos": Vector3(37.5, 0, -14.0), "rot": PI / 2},
			{"kind": "shelf", "pos": Vector3(-9.5, 0.0, -16.6), "rot": 0.0},
			{"kind": "shelf", "pos": Vector3(-9.5, 0.0, -13.4), "rot": PI},
			{"kind": "fridge", "pos": Vector3(-6.0, 0.0, -17.3), "rot": 0.0},
			{"kind": "counter", "pos": Vector3(-14.2, 0.0, -12.6), "rot": PI},
		],
		"pickups": [
			{"id": "pickup_soda_1", "item": "soda", "pos": Vector3(-10.2, 1.15, -16.5), "owner": "shop"},
			{"id": "pickup_chips_1", "item": "chips", "pos": Vector3(-8.8, 1.15, -16.5), "owner": "shop"},
			{"id": "pickup_medkit_1", "item": "medkit", "pos": Vector3(-9.5, 1.15, -13.5), "owner": "shop"},
			{"id": "pickup_watch_1", "item": "watch", "pos": Vector3(-13.4, 1.12, -12.6), "owner": "shop"},
			{"id": "pickup_cash_1", "item": "cash", "pos": Vector3(-15.0, 1.12, -12.6), "owner": "shop"},
			{"id": "pickup_soda_2", "item": "soda", "pos": Vector3(-6.0, 1.15, -16.9), "owner": "shop"},
		],
		"npcs": [
			{"id": "npc_shopkeeper", "name": "Marta", "role": "shopkeeper", "faction": "shop", "pos": counter, "armed": false,
				"palette": {"skin": Color("c58c6a"), "shirt": Color("c2463a"), "pants": Color("2e3440"), "shoes": Color("1c1c1c"), "hair": Color("2a1d17")},
				"routine": [
					{"pos": counter, "wait_min": 6.0, "wait_max": 12.0, "face": Vector3(-14.2, 0, -9.0)},
					{"pos": Vector3(-10.8, 0, -15.0), "wait_min": 2.0, "wait_max": 4.0, "face": Vector3(-10.8, 0, -17)},
					{"pos": Vector3(-6.5, 0, -15.6), "wait_min": 1.5, "wait_max": 3.0, "face": Vector3(-6.0, 0, -17.3)},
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
			{"id": "car_player", "pos": Vector3(-1.5, 0.5, 2.6), "rot": -PI / 2, "paint": Color("3f7f86"), "owner": "player"},
			{"id": "car_civ_1", "pos": Vector3(16, 0.5, -2.6), "rot": PI / 2, "paint": Color("c2463a"), "owner": "civilian"},
		],
		"player": {"pos": Vector3(-6.5, CURB, -6.5), "rot": PI, "money": 20, "armed": true},
		"lots": [
			{"kind": "parking", "rect": Rect2(10, -46, 15, 16)},
			{"kind": "plaza", "rect": Rect2(-17, -19, 13, 10)},
			{"kind": "plaza", "rect": Rect2(-6, -19, 4, 10)},
		],
		"spawn_points": {"hospital": Vector3(44, CURB, 7.0), "release": Vector3(4, CURB, 7.5)},
	}
