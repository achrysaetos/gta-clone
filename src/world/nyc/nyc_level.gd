class_name NycLevel
## The Flatiron box imported from NYC open data (tools/import_nyc) as level
## data in LevelMicro.data() shape. Imported geometry comes under its own
## keys: "towers" (footprint polygons with heights) and "blocks" (curb rings
## with the lots inside them). Positions are meters on the Manhattan grid:
## X grid east, Z grid south, origin at the center of Madison Square Park.

## World.level -> imported area (tools/import_nyc AREAS).
const AREAS := {"nyc": "res://assets/nyc/flatiron.json", "nyc_full": "res://assets/nyc/madison_square.json"}
const CURB := 0.15
## Ground and roads continue this far past the imported box.
const MARGIN := 120.0
const TRAFFIC := 12
## Residents per level, and how many of the buildings nearest the park get
## generated homes (InteriorGen uses walkup and tower) and workplaces (office)
## that residents live and work in. Every resident also eats, sits in the park
## and strolls the corners.
const LIFE := {
	"nyc": {"residents": 32, "homes": 10, "works": 6},
	"nyc_full": {"residents": 64, "homes": 12, "works": 8},
}
## A lived-in building needs room for a stair core and rooms (m2).
const LIVED_MIN_AREA := 150.0
## The park's food kiosk (the Parkside Griddle).
const KIOSK := "bin1016740"

static var _raw := {}


static func raw(level := "nyc") -> Dictionary:
	if not _raw.has(level):
		_raw[level] = JSON.parse_string(FileAccess.get_file_as_string(AREAS[level]))
	return _raw[level]


static func v2(p: Array) -> Vector2:
	return Vector2(p[0], p[1])


static func v3(p: Array, y := 0.0) -> Vector3:
	return Vector3(p[0], y, p[1])


static func ring(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(v2(p))
	return out


static func data(level := "nyc") -> Dictionary:
	var src := raw(level)
	var box: Dictionary = src["box"]
	var extent := Rect2(box["x0"], box["z0"], box["x1"] - box["x0"], box["z1"] - box["z0"])
	var towers := []
	for b in src["buildings"]:
		towers.append({"id": b["id"], "name": b["name"], "footprint": ring(b["footprint"]), "height": b["height"],
			"year": int(b["year"]), "floors": int(b["floors"]), "landuse": int(b["landuse"])})
	var blocks := []
	for b in src["blocks"]:
		blocks.append({"curb": ring(b["curb"]), "lots": b["lots"].map(ring)})
	var lanes := {"nodes": {}, "edges": src["lanes"]["edges"]}
	for id in src["lanes"]["nodes"]:
		var n: Dictionary = src["lanes"]["nodes"][id]
		var row := {"pos": v3(n["pos"]), "dir": v3(n["dir"])}
		for k in ["entry", "exit", "junction"]:
			if n.has(k):
				row[k] = n[k]
		lanes["nodes"][id] = row
	var crossings := []
	for c in src["crossings"]:
		crossings.append({"axis": c["axis"], "road": v2(c["road"]), "at": c["at"]})
	var places := {}
	for id in src["places"]:
		var p: Dictionary = src["places"][id]
		places[id] = {"pos": v3(p["pos"], CURB), "inside": p["inside"], "food": p.get("food", false)}
	if places.has("work_" + KIOSK):
		places["food_kiosk"] = {"pos": places["work_" + KIOSK]["pos"], "inside": false, "food": true}
	var stroll := []
	for c in src["corners"]:
		stroll.append(v3(c, CURB))
	# Park benches for scheduled sitters: the lawns' nearest path edge.
	for i in 4:
		var pos := Vector3(-40.0 + 26.0 * i, CURB, 8.0)
		places["bench_park_%d" % i] = {"pos": pos, "seat": pos + Vector3(0, 0, 0.6), "axis": Vector3.RIGHT, "inside": false, "face": pos + Vector3.BACK, "seats": 2}
	var trees := []
	for t in src["trees"]:
		trees.append({"pos": v3(t["pos"], CURB), "rot": float(int(t["id"]) % 628) / 100.0})
	# Each building's door, from the importer's home or work place on the
	# side facing its nearest street.
	var doors := {}
	for id: String in src["places"]:
		if id.begins_with("home_") or id.begins_with("work_"):
			doors[id.substr(5)] = v2(src["places"][id]["pos"])
	var flatiron: Dictionary = towers.filter(func(t): return t["name"] == "Flatiron Building")[0]
	var tip := Vector2(0, INF)
	for p in flatiron["footprint"]:
		if p.y < tip.y:
			tip = p
	var start := Vector3(tip.x, CURB, tip.y - 2.5)
	var lived := lived_in(towers, places, LIFE[level])
	for id: String in places.keys():
		if (id.begins_with("home_") or id.begins_with("work_")) and lived.get(id.substr(5)) != id.left(4):
			places.erase(id)
	return {
		"extent": extent,
		"outer": extent.grow(MARGIN),
		"frame": src["frame"],
		"source_counts": src["source_counts"],
		"towers": towers,
		"blocks": blocks,
		"roads": src["roads"],
		"junctions": src["junctions"],
		"buildings": [], "interiors": [], "furnishings": [], "props": [], "pickups": [], "lots": [], "npcs": _givers(places, start),
		"decor": [],
		"street_trees": trees,
		"doors": doors,
		"lanes": lanes,
		"crossings": crossings,
		"places": places,
		"stroll": stroll,
		"residents": LIFE[level]["residents"],
		"lived_in": lived,
		"cars": [{"id": "car_player", "pos": _curbside(lanes, "5ave_f0", tip.y + 15.0), "rot": PI, "paint": Color("3f7f86"), "owner": "player"}],
		"traffic": _traffic(lanes),
		"police": LevelMicro.data()["police"],
		"player": {"pos": start, "rot": 0.0, "money": 20, "armed": true},
		"spawn_points": {"hospital": start, "release": start},
	}


## Where the NYC job givers (Jobs rows nyc_*) and the delivery's customer
## stand: the cook at the park kiosk, her customer across the park on the
## 5th Ave side, the fence by the park benches, the driver's crew at the
## Flatiron's tip.
const GIVERS := [
	{"id": "npc_nyc_cook", "name": "Rosa", "role": "pedestrian", "at": "kiosk", "offset": Vector3(1.2, 0, 1.2),
		"palette": {"skin": Color("c58c6a"), "shirt": Color("ece8de"), "pants": Color("2e3440"), "shoes": Color("1c1c1c"), "hair": Color("1a1310")}},
	{"id": "npc_nyc_customer", "name": "Theo", "role": "pedestrian", "at": "park_west", "offset": Vector3.ZERO,
		"palette": {"skin": Color("e0b48f"), "shirt": Color("4a6fa5"), "pants": Color("ddd6c8"), "shoes": Color("eeeeee"), "hair": Color("8a6a3a")}},
	{"id": "npc_nyc_fence", "name": "Lou", "role": "fence", "at": "benches", "offset": Vector3(0, 0, 4.0),
		"palette": {"skin": Color("8d5a3c"), "shirt": Color("3a3d42"), "pants": Color("23262e"), "shoes": Color("111111"), "hair": Color("1a1310")}},
	{"id": "npc_nyc_crew", "name": "Dee", "role": "crew", "at": "start", "offset": Vector3(-1.6, 0, 0),
		"palette": {"skin": Color("f1c8a5"), "shirt": Color("7a2e3a"), "pants": Color("2e3440"), "shoes": Color("eeeeee"), "hair": Color("b7a58a")}},
]
## The park's west lawn, across from the kiosk.
const PARK_WEST := Vector3(-58.0, CURB, 62.0)


static func _givers(places: Dictionary, start: Vector3) -> Array:
	var anchors := {"kiosk": places["food_kiosk"]["pos"] if places.has("food_kiosk") else start, "park_west": PARK_WEST,
		"benches": places["bench_park_1"]["pos"], "start": start}
	var out := []
	for g in GIVERS:
		var pos: Vector3 = anchors[g["at"]] + g["offset"]
		out.append({"id": g["id"], "name": g["name"], "role": g["role"], "faction": "civilian", "pos": pos, "armed": false, "palette": g["palette"],
			"routine": [{"pos": pos, "wait_min": 20.0, "wait_max": 40.0}]})
	return out


## Tower id -> "home" or "work" for the buildings residents live and work
## in: the nearest to the park of each kind, up to the level's counts.
static func lived_in(towers: Array, places: Dictionary, life: Dictionary) -> Dictionary:
	var by_park := towers.duplicate()
	by_park.sort_custom(func(a, b): return NycBuilder.centroid(a["footprint"]).length() < NycBuilder.centroid(b["footprint"]).length())
	var out := {}
	var count := {"home": 0, "work": 0}
	for t in by_park:
		var use := InteriorGen.use_for(t["landuse"], maxi(t["floors"], 1))
		var kind := "home" if use in ["walkup", "tower"] else "work" if use == "office" else ""
		if kind == "" or not places.has(kind + "_" + t["id"]) or count[kind] >= life[kind + "s"] or absf(NycFacade.area(t["footprint"])) < LIVED_MIN_AREA:
			continue
		out[t["id"]] = kind
		count[kind] += 1
	return out


## A parked spot beside the left-hand lane of a one-way avenue, level with z.
static func _curbside(lanes: Dictionary, lane: String, z: float) -> Vector3:
	var n: Dictionary = lanes["nodes"][lane + "_0"]
	var d: Vector3 = n["dir"]
	return n["pos"] + d * (z - n["pos"].z) / d.z - d.cross(Vector3.UP) * 3.6 + Vector3.UP * 0.5


## One car on each entry lane, the rest spread down the longest lanes.
static func _traffic(lanes: Dictionary) -> Array:
	var starts := []
	for e in lanes["edges"]:
		if not e.has("radius") and lanes["nodes"][e["from"]].get("entry", false):
			var len_: float = (lanes["nodes"][e["to"]]["pos"] - lanes["nodes"][e["from"]]["pos"]).length()
			if len_ > 16.0:
				starts.append({"lane": "%s>%s" % [e["from"], e["to"]], "at": len_ * 0.5})
	starts.sort_custom(func(a, b): return a["lane"] < b["lane"])
	var models := ["sedan", "hatch", "van", "sedan", "hatch"]
	var paints := ["d8c9a3", "2f4a3a", "6d6f74", "b5652b", "e9e4d8", "8a3b5c", "1d1f24", "c2463a", "4a6fa5", "e0c34a", "5a8a6a", "9aa38f"]
	var out := []
	for i in mini(TRAFFIC, starts.size()):
		var rng := RandomNumberGenerator.new()
		rng.seed = i * 7919 + 13
		out.append({"id": "car_nyc_%02d" % i, "model": models[i % models.size()], "lane": starts[i]["lane"], "at": starts[i]["at"],
			"paint": Color(paints[i % paints.size()]), "owner": "civilian",
			"driver": {"id": "npc_nyc_driver_%02d" % i, "name": Population.FIRST[(i * 7) % Population.FIRST.size()],
				"palette": {"skin": Color(Population.SKIN[rng.randi() % Population.SKIN.size()]), "shirt": Color(Population.SHIRT[rng.randi() % Population.SHIRT.size()]),
					"pants": Color(Population.PANTS[rng.randi() % Population.PANTS.size()]), "shoes": Color("222222"), "hair": Color(Population.HAIR[rng.randi() % Population.HAIR.size()])}}})
	return out
