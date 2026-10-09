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

## Ground surface colors by lot kind (WorldBuilder._surfaces). Lots of other
## kinds (parking, plaza) only keep the filler city out.
const SURFACES := {"paving": "c4bcae", "grass": "6f8a4a", "path": "d2c8b4", "alley": "55575b", "parking": "44464a", "stripe": "d9d2bf"}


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
		## Enterable one-room shells (Building.shell). Front faces local -Z; "door"
		## is the door's local X. rot PI turns a north-side shop to face the street.
		"interiors": [
			{"id": "diner", "sign": "SAL'S DINER", "pos": Vector3(-19.35, 0, -15.05), "rot": PI, "size": Vector3(6.5, 4.2, 11.5), "door": -2.0,
				"wall": "c9d6d3", "trim": "c2463a", "awning": "c2463a", "awning2": "ece8de", "sign_bg": "25272a", "sign_fg": "ff6a55",
				"floor": "ece8de", "floor2": "25272a", "light": Color(1.0, 0.9, 0.78)},
			{"id": "laundromat", "sign": "SUDS", "pos": Vector3(18.3, 0, -15.05), "rot": PI, "size": Vector3(6.6, 4.0, 11.5), "door": 1.9,
				"wall": "9fb7c9", "trim": "2f5f9a", "awning": "3c6ea8", "awning2": "ece8de", "sign_bg": "ece8de", "sign_fg": "2f5f9a",
				"floor": "dfe6ea", "floor2": "b8c4cc", "light": Color(0.92, 0.96, 1.0)},
			{"id": "lobby", "sign": "ARBOR COURT", "pos": Vector3(-41.9, 0, -15.05), "rot": PI, "size": Vector3(7.0, 7.0, 11.5), "door": 0.0,
				"wall": "9a5a46", "trim": "d6cdbd", "awning": "2e3a4c", "sign_bg": "25272a", "sign_fg": "e0b44a", "floor": "8a6a4a",
				"partitions": [[Vector3(-1.975, 1.4, 0.55), Vector3(2.65, 2.8, 0.12)], [Vector3(1.975, 1.4, 0.55), Vector3(2.65, 2.8, 0.12)]]},
		],
		## Furniture inside an interior, world coordinates. Drawn only while the player is inside.
		"furnishings": [
			{"in": "diner", "kind": "booth", "pos": Vector3(-21.65, 0.1, -11.0), "rot": 0.0},
			{"in": "diner", "kind": "diner_table", "pos": Vector3(-21.65, 0.1, -11.85), "rot": 0.0},
			{"in": "diner", "kind": "booth", "pos": Vector3(-21.65, 0.1, -12.7), "rot": PI},
			{"in": "diner", "kind": "booth", "pos": Vector3(-21.65, 0.1, -13.9), "rot": 0.0},
			{"in": "diner", "kind": "diner_table", "pos": Vector3(-21.65, 0.1, -14.75), "rot": 0.0},
			{"in": "diner", "kind": "booth", "pos": Vector3(-21.65, 0.1, -15.6), "rot": PI},
			{"in": "diner", "kind": "booth", "pos": Vector3(-21.65, 0.1, -16.8), "rot": 0.0},
			{"in": "diner", "kind": "diner_table", "pos": Vector3(-21.65, 0.1, -17.65), "rot": 0.0},
			{"in": "diner", "kind": "booth", "pos": Vector3(-21.65, 0.1, -18.5), "rot": PI},
			{"in": "diner", "kind": "counter", "pos": Vector3(-18.6, 0.1, -19.4), "rot": PI},
			{"in": "diner", "kind": "stool", "pos": Vector3(-19.4, 0.1, -18.55), "rot": 0.0},
			{"in": "diner", "kind": "stool", "pos": Vector3(-18.6, 0.1, -18.55), "rot": 0.0},
			{"in": "diner", "kind": "stool", "pos": Vector3(-17.8, 0.1, -18.55), "rot": 0.0},
			{"in": "diner", "kind": "fridge", "pos": Vector3(-16.75, 0.1, -16.6), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -11.0), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -11.8), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -12.6), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -13.4), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -14.2), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -15.0), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -15.8), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -16.6), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(21.05, 0.1, -17.4), "rot": PI / 2},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(17.0, 0.1, -20.25), "rot": PI},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(17.8, 0.1, -20.25), "rot": PI},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(18.6, 0.1, -20.25), "rot": PI},
			{"in": "laundromat", "kind": "washer", "pos": Vector3(19.4, 0.1, -20.25), "rot": PI},
			{"in": "laundromat", "kind": "diner_table", "pos": Vector3(18.4, 0.1, -15.5), "rot": PI / 2},
			{"in": "laundromat", "kind": "sofa", "pos": Vector3(15.68, 0.1, -13.2), "rot": -PI / 2},
			{"in": "laundromat", "kind": "planter", "pos": Vector3(15.55, 0.1, -10.4), "rot": -PI / 2},
			{"in": "lobby", "kind": "mailboxes", "pos": Vector3(-45.0, 0.1, -12.2), "rot": -PI / 2},
			{"in": "lobby", "kind": "sofa", "pos": Vector3(-39.03, 0.1, -12.6), "rot": PI / 2},
			{"in": "lobby", "kind": "planter", "pos": Vector3(-44.85, 0.1, -14.6), "rot": -PI / 2},
			{"in": "lobby", "kind": "bed", "pos": Vector3(-44.3, 0.1, -19.5), "rot": 0.0},
			{"in": "lobby", "kind": "diner_table", "pos": Vector3(-41.0, 0.1, -18.4), "rot": 0.0},
			{"in": "lobby", "kind": "stool", "pos": Vector3(-41.0, 0.1, -17.6), "rot": 0.0},
			{"in": "lobby", "kind": "fridge", "pos": Vector3(-39.2, 0.1, -20.15), "rot": PI},
			{"in": "lobby", "kind": "shelf", "pos": Vector3(-38.85, 0.1, -17.4), "rot": PI / 2},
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
			{"kind": "bench", "pos": Vector3(-34.5, 0, -11.6), "rot": 0.0},
			{"kind": "bench", "pos": Vector3(14, CURB, 7.6), "rot": PI},
			{"kind": "bench", "pos": Vector3(37.9, CURB, -18), "rot": -PI / 2},
			{"kind": "traffic_cone", "pos": Vector3(27, 0, -30.5), "rot": 0.0},
			{"kind": "traffic_cone", "pos": Vector3(25, CURB, -32.6), "rot": 0.0},
			{"kind": "traffic_cone", "pos": Vector3(23, CURB, -34.7), "rot": 0.0},
			{"kind": "window", "pos": win - Vector3(0, meta["window_size"][1] / 2.0, 0), "rot": 0.0, "owner": "shop"},
			# park: benches round the fountain, lamps along the paths
			{"kind": "bench", "pos": Vector3(-16.8, 0, -30.6), "rot": 0.0},
			{"kind": "bench", "pos": Vector3(-12.2, 0, -30.6), "rot": 0.0},
			{"kind": "bench", "pos": Vector3(-16.8, 0, -24.4), "rot": PI},
			{"kind": "bench", "pos": Vector3(-12.2, 0, -24.4), "rot": PI},
			{"kind": "lamp_post", "pos": Vector3(-16.2, 0, -22.6), "rot": -PI / 2},
			{"kind": "lamp_post", "pos": Vector3(-20.5, 0, -29.2), "rot": 0.0},
			{"kind": "lamp_post", "pos": Vector3(-8.5, 0, -29.2), "rot": 0.0},
			{"kind": "lamp_post", "pos": Vector3(-12.8, 0, -38.5), "rot": PI / 2},
			{"kind": "trash_bin", "pos": Vector3(-13.0, 0, -22.4), "rot": 0.0},
			{"kind": "trash_bin", "pos": Vector3(-19.8, 0, -36.0), "rot": 0.0},
			# alley
			{"kind": "trash_bin", "pos": Vector3(-2.6, 0, -20.6), "rot": 0.0},
			{"kind": "trash_bin", "pos": Vector3(-12.6, 0, -18.1), "rot": 0.0},
			{"kind": "trash_bin", "pos": Vector3(10.6, 0, -33.4), "rot": 0.0},
			{"kind": "lamp_post", "pos": Vector3(-2.6, 0, -25.0), "rot": PI / 2},
			# main street
			{"kind": "newspaper_box", "pos": Vector3(-23.6, CURB, -8.5), "rot": 0.0},
			{"kind": "trash_bin", "pos": Vector3(14.6, CURB, -8.5), "rot": 0.0},
			{"kind": "newspaper_box", "pos": Vector3(-6.8, CURB, 8.4), "rot": PI},
			{"kind": "trash_bin", "pos": Vector3(-24.0, CURB, 8.6), "rot": 0.0},
			{"kind": "lamp_post", "pos": Vector3(-32, CURB, 5.6), "rot": 0.0},
			{"kind": "lamp_post", "pos": Vector3(-40, CURB, -5.6), "rot": PI},
		],
		"decor": [
			{"kind": "street_tree", "pos": Vector3(-10, CURB, 7.4)},
			{"kind": "street_tree", "pos": Vector3(10, CURB, -7.4)},
			{"kind": "street_tree", "pos": Vector3(-28, CURB, 7.4)},
			{"kind": "street_tree", "pos": Vector3(18, CURB, 7.4)},
			{"kind": "dumpster", "pos": Vector3(-3.2, 0, -12.0), "rot": PI / 2},
			{"kind": "barrier", "pos": Vector3(37.5, 0, -14.0), "rot": PI / 2},
			{"kind": "shelf", "pos": Vector3(-10.0, 0.05, -16.95), "rot": PI},
			{"kind": "shelf", "pos": Vector3(-10.0, 0.05, -13.6), "rot": PI},
			{"kind": "fridge", "pos": Vector3(-6.6, 0.05, -17.05), "rot": PI},
			{"kind": "counter", "pos": Vector3(-14.2, 0.05, -13.2), "rot": -PI / 2},
			# park
			{"kind": "fountain", "pos": Vector3(-14.5, 0, -27.5)},
			{"kind": "park_tree", "pos": Vector3(-20.0, 0, -23.5), "rot": 0.4},
			{"kind": "park_tree", "pos": Vector3(-9.0, 0, -23.8), "rot": 1.9},
			{"kind": "park_tree", "pos": Vector3(-20.5, 0, -32.5), "rot": 2.8},
			{"kind": "park_tree", "pos": Vector3(-9.2, 0, -32.2), "rot": 1.1},
			{"kind": "park_tree", "pos": Vector3(-34.0, 0, -35.5), "rot": 0.2},
			{"kind": "park_tree", "pos": Vector3(-27.0, 0, -39.5), "rot": 2.2},
			{"kind": "park_tree", "pos": Vector3(-21.0, 0, -40.0), "rot": 1.4},
			{"kind": "park_tree", "pos": Vector3(-6.0, 0, -39.0), "rot": 0.7},
			{"kind": "park_tree", "pos": Vector3(1.5, 0, -35.5), "rot": 2.5},
			{"kind": "park_tree", "pos": Vector3(7.0, 0, -40.0), "rot": 0.1},
			{"kind": "park_tree", "pos": Vector3(-39.0, 0, -40.5), "rot": 1.7},
			{"kind": "hedge", "pos": Vector3(-21.4, 0, -21.9)},
			{"kind": "hedge", "pos": Vector3(-18.4, 0, -21.9)},
			{"kind": "hedge", "pos": Vector3(-10.6, 0, -21.9)},
			{"kind": "hedge", "pos": Vector3(-7.6, 0, -21.9)},
			{"kind": "hedge", "pos": Vector3(-6.9, 0, -25.0), "rot": PI / 2},
			{"kind": "hedge", "pos": Vector3(-6.9, 0, -32.0), "rot": PI / 2},
			{"kind": "picnic_table", "pos": Vector3(-30.0, 0, -40.2), "rot": 0.3},
			{"kind": "picnic_table", "pos": Vector3(-1.5, 0, -39.5), "rot": -0.2},
			{"kind": "picnic_table", "pos": Vector3(-24.5, 0, -35.3), "rot": 1.2},
			{"kind": "picnic_table", "pos": Vector3(-36.5, 0, -29.0), "rot": 0.5},
			{"kind": "park_tree", "pos": Vector3(-40.0, 0, -31.0), "rot": 0.9},
			{"kind": "park_tree", "pos": Vector3(-32.0, 0, -31.5), "rot": 2.1},
			{"kind": "park_tree", "pos": Vector3(-27.0, 0, -29.5), "rot": 0.3},
			# alley: service yard behind the shop and diner, the lane behind the office
			{"kind": "dumpster", "pos": Vector3(-9.6, 0, -20.85), "rot": 0.0},
			{"kind": "dumpster", "pos": Vector3(7.5, 0, -29.6), "rot": 0.0},
			{"kind": "crates", "pos": Vector3(-14.9, 0, -18.4), "rot": 0.2},
			{"kind": "crates", "pos": Vector3(-5.9, 0, -24.0), "rot": -0.3},
			{"kind": "crates", "pos": Vector3(3.5, 0, -29.4), "rot": 0.1},
			{"kind": "back_door", "pos": Vector3(-19.0, 0, -20.8)},
			{"kind": "back_door", "pos": Vector3(-8.0, 0, -17.5)},
			{"kind": "back_door", "pos": Vector3(18.5, 0, -20.8)},
			{"kind": "back_door", "pos": Vector3(1.5, 0, -28.6), "wall": true},
			{"kind": "back_door", "pos": Vector3(-2.0, 0, -18.0), "rot": PI / 2, "wall": true},
			{"kind": "fire_escape", "pos": Vector3(-2.0, 0, -22.8), "rot": PI / 2, "wall": true},
			{"kind": "fire_escape", "pos": Vector3(9.5, 0, -28.6), "wall": true},
			{"kind": "fire_escape", "pos": Vector3(-23.85, 0, -24.2), "rot": -PI / 2, "wall": true},
			# hedges close the slots between buildings too narrow to walk through
			{"kind": "hedge", "pos": Vector3(-23.2, 0, -14.5), "rot": PI / 2},
			{"kind": "hedge", "pos": Vector3(14.5, 0, -14.5), "rot": PI / 2},
			# street dressing: planters at the shopfronts, trees on the forecourts
			{"kind": "planter", "pos": Vector3(-21.0, CURB, -8.65)},
			{"kind": "planter", "pos": Vector3(-9.5, CURB, -8.65)},
			{"kind": "planter", "pos": Vector3(20.2, CURB, -8.65)},
			{"kind": "planter", "pos": Vector3(-44.4, CURB, -8.65)},
			{"kind": "planter", "pos": Vector3(-39.2, 0, 11.0), "rot": PI / 2},
			{"kind": "planter", "pos": Vector3(1.5, 0, 11.0), "rot": PI / 2},
			{"kind": "planter", "pos": Vector3(-17.0, 0, 11.0), "rot": PI / 2},
			{"kind": "street_tree", "pos": Vector3(-34.0, 0, 11.6)},
			{"kind": "street_tree", "pos": Vector3(-20.0, 0, 11.6)},
			{"kind": "street_tree", "pos": Vector3(2.0, 0, 13.0)},
			{"kind": "street_tree", "pos": Vector3(43.0, 0, 11.6)},
			{"kind": "street_tree", "pos": Vector3(42.5, 0, -11.6)},
			{"kind": "street_tree", "pos": Vector3(-26.0, 0, -11.4)},
			{"kind": "street_tree", "pos": Vector3(0.5, 0, -11.2)},
			{"kind": "street_tree", "pos": Vector3(-36, CURB, 7.4)},
			{"kind": "street_tree", "pos": Vector3(-36, CURB, -7.4)},
		],
		"pickups": [
			{"id": "pickup_soda_1", "item": "soda", "pos": Vector3(-10.6, 1.2, -16.6), "owner": "shop"},
			{"id": "pickup_chips_1", "item": "chips", "pos": Vector3(-9.4, 1.2, -16.6), "owner": "shop"},
			{"id": "pickup_medkit_1", "item": "medkit", "pos": Vector3(-10.0, 1.2, -13.2), "owner": "shop"},
			{"id": "pickup_watch_1", "item": "watch", "pos": Vector3(-14.2, 1.12, -12.5), "owner": "shop"},
			{"id": "pickup_cash_1", "item": "cash", "pos": Vector3(-14.2, 1.12, -13.9), "owner": "shop"},
			{"id": "pickup_soda_2", "item": "soda", "pos": Vector3(-6.6, 1.2, -16.45), "owner": "shop"},
			{"id": "pickup_lighter_1", "item": "lighter", "pos": Vector3(-9.2, 1.2, -13.2), "owner": "shop"},
			{"id": "pickup_diner_soda", "item": "soda", "pos": Vector3(-18.0, 1.17, -19.25), "owner": "diner"},
			{"id": "pickup_diner_chips", "item": "chips", "pos": Vector3(-17.6, 1.17, -19.25), "owner": "diner"},
			{"id": "pickup_diner_till", "item": "cash", "pos": Vector3(-19.7, 1.17, -19.5), "owner": "diner"},
			{"id": "pickup_diner_soda_2", "item": "soda", "pos": Vector3(-17.3, 1.2, -16.6), "owner": "diner"},
			{"id": "pickup_laundry_watch", "item": "watch", "pos": Vector3(18.4, 0.95, -15.5), "owner": "laundromat"},
			{"id": "pickup_laundry_lighter", "item": "lighter", "pos": Vector3(21.05, 1.12, -14.2), "owner": ""},
			{"id": "pickup_home_watch", "item": "watch", "pos": Vector3(-41.0, 0.95, -18.4), "owner": "tenants"},
			{"id": "pickup_home_medkit", "item": "medkit", "pos": Vector3(-39.2, 1.2, -19.6), "owner": ""},
		],
		"npcs": [
			{"id": "npc_shopkeeper", "name": "Marta", "role": "shopkeeper", "faction": "shop", "pos": counter, "armed": false,
				"palette": {"skin": Color("c58c6a"), "shirt": Color("c2463a"), "pants": Color("2e3440"), "shoes": Color("1c1c1c"), "hair": Color("2a1d17")},
				"routine": [
					{"pos": counter, "wait_min": 6.0, "wait_max": 12.0, "face": Vector3(-10.0, 0, -12.0)},
					{"pos": Vector3(-10.0, 0.05, -15.6), "wait_min": 2.0, "wait_max": 4.0, "face": Vector3(-10.0, 0, -17.5)},
					{"pos": Vector3(-6.6, 0.05, -15.8), "wait_min": 1.5, "wait_max": 3.0, "face": Vector3(-6.6, 0, -17.5)},
				]},
			{"id": "npc_cook", "name": "Sal", "role": "shopkeeper", "faction": "diner", "home": "diner", "pos": Vector3(-18.6, 0.1, -20.15), "armed": false,
				"palette": {"skin": Color("a8735a"), "shirt": Color("ece8de"), "pants": Color("2e3440"), "shoes": Color("1c1c1c"), "hair": Color("3b2a1e")},
				"routine": [
					{"pos": Vector3(-18.6, 0.1, -20.15), "wait_min": 6.0, "wait_max": 12.0, "face": Vector3(-18.6, 0, -17.0)},
					{"pos": Vector3(-17.0, 0.1, -20.1), "wait_min": 2.0, "wait_max": 4.0, "face": Vector3(-16.0, 0, -20.1)},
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
			{"id": "car_parked_1", "pos": Vector3(12.3, 0.5, -43.0), "rot": PI, "paint": Color("e9e4d8"), "owner": "civilian"},
			{"id": "car_parked_2", "pos": Vector3(14.9, 0.5, -43.0), "rot": PI, "paint": Color("2f4a5c"), "owner": "civilian"},
		],
		"lanes": _lanes(),
		"traffic": [
			{"id": "car_traffic_1", "lane": "east_entry>east_in", "at": 55.0, "paint": Color("d8c9a3"), "owner": "civilian",
				"driver": {"id": "npc_driver_1", "name": "Ruth", "palette": {"skin": Color("e3b28e"), "shirt": Color("4a6fa5"), "pants": Color("2c2c34"), "shoes": Color("3a2a1e"), "hair": Color("b9a27a")}}},
			{"id": "car_traffic_2", "lane": "west_entry>west_in", "at": 45.0, "paint": Color("2f4a3a"), "owner": "civilian",
				"driver": {"id": "npc_driver_2", "name": "Tomas", "palette": {"skin": Color("9b6646"), "shirt": Color("d0d0c8"), "pants": Color("3b3f4a"), "shoes": Color("1c1c1c"), "hair": Color("1a1310")}}},
			{"id": "car_traffic_3", "lane": "north_entry>north_in", "at": 65.0, "paint": Color("6d6f74"), "owner": "civilian",
				"driver": {"id": "npc_driver_3", "name": "Ines", "palette": {"skin": Color("c58c6a"), "shirt": Color("8a3b5c"), "pants": Color("23262e"), "shoes": Color("5a3d2b"), "hair": Color("3b2416")}}},
			{"id": "car_traffic_4", "lane": "south_entry>south_in", "at": 75.0, "paint": Color("b5652b"), "owner": "civilian",
				"driver": {"id": "npc_driver_4", "name": "Kofi", "palette": {"skin": Color("6e4630"), "shirt": Color("e0c34a"), "pants": Color("2e3a4c"), "shoes": Color("eeeeee"), "hair": Color("111111")}}},
		],
		"player": {"pos": Vector3(-6.5, CURB, -6.5), "rot": PI, "money": 20, "armed": true},
		"lots": [
			{"kind": "parking", "rect": Rect2(10, -46, 15, 16)},
			{"kind": "plaza", "rect": Rect2(-17, -19, 13, 10)},
			{"kind": "plaza", "rect": Rect2(-6, -19, 4, 10)},
			{"kind": "paving", "rect": Rect2(-46, -13.3, 68, 4.3)},
			{"kind": "paving", "rect": Rect2(-46, 9, 68, 5)},
			{"kind": "paving", "rect": Rect2(40, -13.3, 16, 4.3)},
			{"kind": "paving", "rect": Rect2(40, 9, 16, 5)},
			{"kind": "paving", "rect": Rect2(-46, -21.5, 22.15, 8.2)},
			{"kind": "grass", "rect": Rect2(-42, -34, 18.15, 12.5)},
			{"kind": "parking", "rect": Rect2(41, -44, 13, 16)},
			{"kind": "grass", "rect": Rect2(-42, -42, 52, 8), "layer": 1},
			{"kind": "grass", "rect": Rect2(-23.85, -34, 17.35, 12.5), "layer": 1},
			{"kind": "path", "rect": Rect2(-23.85, -28.5, 17.35, 2), "layer": 2},
			{"kind": "path", "rect": Rect2(-15.5, -42, 2, 20.5), "layer": 2},
			{"kind": "path", "rect": Rect2(-18, -31, 7, 7), "layer": 2},
			{"kind": "path", "rect": Rect2(-42, -38.5, 52, 1.8), "layer": 2},
			{"kind": "alley", "rect": Rect2(-5.5, -21.5, 3.5, 12.5), "layer": 1},
			{"kind": "alley", "rect": Rect2(-16.1, -21.5, 14.1, 4), "layer": 1},
			{"kind": "alley", "rect": Rect2(-6.5, -34, 4.5, 12.5), "layer": 1},
			{"kind": "alley", "rect": Rect2(-6.5, -34, 28.5, 5.4), "layer": 1},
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
			"home_lobby": {"pos": Vector3(-41.9, 0.1, -13.5), "inside": true},
			## "food": a place residents go to buy a meal.
			"shop": {"pos": Vector3(-12.6, 0.05, -13.6), "inside": false, "food": true},
			"diner": {"pos": Vector3(-18.2, 0.1, -17.7), "inside": false, "food": true},
			"bench_diner_1": {"pos": Vector3(-20.4, 0.1, -11.2), "seat": Vector3(-21.65, 0.1, -11.16), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(-21.65, 0, -12.0), "seats": 2},
			"bench_diner_2": {"pos": Vector3(-20.4, 0.1, -14.1), "seat": Vector3(-21.65, 0.1, -14.06), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(-21.65, 0, -14.9), "seats": 2},
			"bench_laundromat": {"pos": Vector3(16.7, 0.1, -13.2), "seat": Vector3(15.8, 0.1, -13.2), "axis": Vector3.BACK, "inside": false, "face": Vector3(21.0, 0, -13.2), "seats": 2},
			## Benches: "pos" is where people walk up to; they sit at seat + axis * offset.
			"bench_main_s": {"pos": Vector3(0, CURB, 7.0), "seat": Vector3(0, CURB, 7.55), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(0, 0, 0), "seats": 2},
			"bench_main_n": {"pos": Vector3(-34.5, 0, -10.95), "seat": Vector3(-34.5, 0, -11.65), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(-34.5, 0, 0), "seats": 2},
			"bench_east_s": {"pos": Vector3(14, CURB, 7.0), "seat": Vector3(14, CURB, 7.55), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(14, 0, 0), "seats": 2},
			"bench_cross_e": {"pos": Vector3(37.3, CURB, -18), "seat": Vector3(37.85, CURB, -18), "axis": Vector3.BACK, "inside": false, "face": Vector3(31, 0, -18), "seats": 2},
			"bench_park_nw": {"pos": Vector3(-16.8, 0, -29.95), "seat": Vector3(-16.8, 0, -30.65), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(-16.8, 0, -27.5), "seats": 2},
			"bench_park_ne": {"pos": Vector3(-12.2, 0, -29.95), "seat": Vector3(-12.2, 0, -30.65), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(-12.2, 0, -27.5), "seats": 2},
			"bench_park_sw": {"pos": Vector3(-16.8, 0, -25.05), "seat": Vector3(-16.8, 0, -24.35), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(-16.8, 0, -27.5), "seats": 2},
			"bench_park_se": {"pos": Vector3(-12.2, 0, -25.05), "seat": Vector3(-12.2, 0, -24.35), "axis": Vector3.RIGHT, "inside": false, "face": Vector3(-12.2, 0, -27.5), "seats": 2},
		},
		## Sidewalk points strollers wander between.
		"stroll": [Vector3(-36, CURB, -7), Vector3(-18, CURB, -7), Vector3(-2, CURB, -7), Vector3(18, CURB, -7), Vector3(38, CURB, -7),
			Vector3(-36, CURB, 7), Vector3(-14, CURB, 7), Vector3(8, CURB, 7), Vector3(24, CURB, 7), Vector3(38, CURB, 7),
			Vector3(38, CURB, -24), Vector3(24, CURB, -24), Vector3(38, CURB, 24), Vector3(24, CURB, 24),
			Vector3(-14.5, 0, -22.8), Vector3(-21, 0, -27.5), Vector3(-8.5, 0, -27.5), Vector3(-14.5, 0, -37.6),
			Vector3(-32, 0, -37.6), Vector3(4, 0, -37.6), Vector3(-4, 0, -31.5), Vector3(2, 0, -31.5)],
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
