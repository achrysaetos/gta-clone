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
const RESIDENTS := 16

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
	return {
		"extent": extent,
		"outer": extent.grow(MARGIN),
		"frame": src["frame"],
		"source_counts": src["source_counts"],
		"towers": towers,
		"blocks": blocks,
		"roads": src["roads"],
		"junctions": src["junctions"],
		"buildings": [], "interiors": [], "furnishings": [], "props": [], "pickups": [], "lots": [], "npcs": [],
		"decor": [],
		"street_trees": trees,
		"doors": doors,
		"lanes": lanes,
		"crossings": crossings,
		"places": places,
		"stroll": stroll,
		"residents": RESIDENTS,
		"cars": [{"id": "car_player", "pos": _curbside(lanes, "5ave_f0", tip.y + 15.0), "rot": PI, "paint": Color("3f7f86"), "owner": "player"}],
		"traffic": _traffic(lanes),
		"police": LevelMicro.data()["police"],
		"player": {"pos": start, "rot": 0.0, "money": 20, "armed": true},
		"spawn_points": {"hospital": start, "release": start},
	}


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
