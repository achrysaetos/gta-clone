class_name StoreSeed
## The store's baseline, rebuilt from the live world on every build and load:
## people, named places with their doors and keepers, and the goods for sale
## that remedies point at. Order is sorted by persist id, so the same seed
## gives the same eids.

## Goods a keeper's place sells: place id -> rows. A row is a stock of
## `count` things of `cat` at `price` each.
const STOCK := {
	"shop": [{"name": "Notebook", "cat": &"paper", "tags": [&"readable", &"flat"], "units": 5, "price": 2, "count": 3, "aliases": ["paper", "notepad"]}],
}
## Place id -> who keeps it, by persist id. Shops are kept by their vendor.
const KEEPERS := {"shop": "npc_shopkeeper", "diner": "npc_cook"}


static func build(store: Store, tree: SceneTree) -> void:
	var people: Array = tree.get_nodes_in_group("npc").filter(func(n): return n is Humanoid)
	people.append(Game.player)
	people.sort_custom(func(a, b): return a.persist_id < b.persist_id)
	var places: Dictionary = {}
	var signs := {}
	for n in people:
		var brain: Node = n.get_node_or_null("Brain")
		if brain != null and not brain.places.is_empty():
			places = brain.places
			break
	if Game.world.level == "micro":
		for row in LevelMicro.data()["interiors"]:
			signs[row["id"]] = row["sign"]
	var pid_to_eid := {}
	for n in people:
		var brain: Node = n.get_node_or_null("Brain")
		var words := PackedStringArray([n.persist_id])
		if n == Game.player:
			words = PackedStringArray(["me", "myself", "player"])
		var e := store.seed_entity("node:" + n.persist_id, &"person", {
			&"name": {"text": n.display_name, "aliases": words},
			&"qty": {"cash": n.money, "units": 0},
			&"mind": {"traits": PackedStringArray(brain.traits if brain != null else []), "goal_run": -1},
			&"tags": {&"person": true},
			&"body": {"node": n.persist_id},
		}, Vector3.INF, n.persist_id)
		store.place_at(e, n.global_position)
		pid_to_eid[n.persist_id] = e
	var homes := _homes(people)
	var doors := {}
	for id in Game.entities():
		var d: Node = Game.entity(id)
		if d is Door:
			doors[String(id).trim_prefix("door_")] = d
	var ids := places.keys()
	ids.sort()
	for id in ids:
		var row: Dictionary = places[id]
		var keeper: int = pid_to_eid.get(KEEPERS.get(id, ""), -1)
		var residents: Array = homes.get(id, [])
		if keeper < 0 and not residents.is_empty():
			keeper = pid_to_eid.get(residents[0], -1)
		var label := _place_name(id, signs, residents, people)
		var hours: Dictionary = Economy.HOURS.get(id, {})
		var e := store.seed_entity("seed:place:" + id, &"place", {
			&"name": {"text": label, "aliases": PackedStringArray([id, String(id).replace("_", " ")])},
			&"place": {"public": not row.get("inside", false), "claimed_by": -1,
				"hours": Vector2(hours.get("open", 0.0), hours.get("close", 24.0)), "door": -1, "status": &"open"},
			&"owner": {"by": keeper},
		}, row["pos"])
		for r in residents:
			if pid_to_eid.has(r):
				store.seed_edge(pid_to_eid[r], &"member", e, 1.0)
		var door: int
		if doors.has(id):
			var node: Door = doors[id]
			door = store.seed_entity("node:" + node.persist_id, &"object", {
				&"name": {"text": "%s door" % label, "aliases": PackedStringArray([node.persist_id])},
				&"tags": {&"door": true}, &"at": {"in": e, "how": &"placed"}}, Vector3.INF, node.persist_id)
			store.place_at(door, node.global_position)
		else:
			door = store.seed_entity("seed:door:" + id, &"object", {
				&"name": {"text": "%s door" % label, "aliases": PackedStringArray()},
				&"tags": {&"door": true}, &"at": {"in": e, "how": &"placed"}}, row["pos"])
		var p := store.get_c(e, &"place").duplicate()
		p["door"] = door
		store.cols[&"place"][e] = p
		store._seed_rows[e][&"place"] = p.duplicate()
		for s in STOCK.get(id, []):
			for i in s["count"]:
				var tags := {}
				for t in s["tags"]:
					tags[t] = true
				var item := store.seed_entity("seed:stock:%s:%d" % [id, i], &"object", {
					&"name": {"text": s["name"], "aliases": PackedStringArray(s["aliases"])},
					&"cat": {"is": s["cat"]}, &"tags": tags, &"at": {"in": e, "how": &"placed"},
					&"owner": {"by": e}, &"qty": {"cash": 0, "units": s["units"]},
					&"offer": {"what": -1, "price": s["price"], "unit": &"each"}})
				var offer := store.get_c(item, &"offer").duplicate()
				offer["what"] = item
				store.cols[&"offer"][item] = offer
				store._seed_rows[item][&"offer"] = offer.duplicate()


## place id -> resident persist ids, from each schedule's home rows.
static func _homes(people: Array) -> Dictionary:
	var out := {}
	for n in people:
		var brain: Node = n.get_node_or_null("Brain")
		if brain == null:
			continue
		for r in brain.schedule:
			if r.get("do") == "home":
				var place: String = r["place"]
				if not out.has(place):
					out[place] = []
				if n.persist_id not in out[place]:
					out[place].append(n.persist_id)
				break
	for k in out:
		out[k].sort()
	return out


static func _place_name(id: String, signs: Dictionary, residents: Array, people: Array) -> String:
	if signs.has(id):
		return _title(String(signs[id]))
	if not residents.is_empty():
		for n in people:
			if n.persist_id == residents[0]:
				return "%s's home" % n.display_name
	return _title(id.replace("_", " "))


static func _title(t: String) -> String:
	var words := t.to_lower().split(" ", false)
	for i in words.size():
		words[i] = words[i].substr(0, 1).to_upper() + words[i].substr(1)
	return " ".join(words)
