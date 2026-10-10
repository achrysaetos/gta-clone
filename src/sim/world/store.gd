class_name Store
extends RefCounted
## The world's canonical facts: int entity ids with component rows. Interp is
## the only caller of apply() (tools/check.sh enforces it); everyone else reads.
## Embodied positions stay on their nodes and are mirrored at perception
## cadence, never saved.

## The world itself: actor for processes and storyteller programs, and the
## account that make's cash inputs flow into, so cash is conserved.
const WORLD := 0
const CELL := 8.0
const JOURNAL_MAX := 2048
## An embodied person counts as inside a place within this radius of it.
const PLACE_RADIUS := 6.0
## Watch-key indices past the component columns.
const KEY_CONTENTS := 60
const KEY_RETIRED := 61
const KEY_EDGE := 64

var _next_eid := 1
## component -> {eid: row}
var cols: Dictionary = {}
## container eid -> contained eids (reverse index of `at`)
var _contents: Dictionary = {}
## edge kind -> {src: {dst: float}}, and the reverse
var _out: Dictionary = {}
var _in: Dictionary = {}
## lowercased alias token -> eids
var _alias: Dictionary = {}
## 8 m cell -> eids with a position
var _grid: Dictionary = {}
## origin key -> eid: "node:<persist_id>", "seed:<id>", "made:<run>:<pc>"
var _origin: Dictionary = {}
## Ring of applied IR.Delta with a rising seq; Senses read it by cursor.
var journal: Array[IR.Delta] = []
var journal_seq := 0
## run_id << 16 | pc -> true, so re-applying a step after load is a no-op
var _applied: Dictionary = {}

var _kind: Dictionary = {}            ## eid -> kind
var _origin_of: Dictionary = {}       ## eid -> origin key
var _pos: Dictionary = {}             ## eid -> Vector3 for entities with their own place in the world
var _live: Dictionary = {}            ## eid -> persist_id for embodied entities (positions read from the node)
var _retired: Dictionary = {}
var _edge_meta: Dictionary = {}       ## kind -> {src: {dst: {src, since}}}
var _seed_rows: Dictionary = {}       ## eid -> {comp: row} as seeded, for diff saves
var _seed_edges: Dictionary = {}
var _clock_min := -1.0                ## fixed clock for worlds without a Game.world


func _init() -> void:
	for c in Ontology.COMPONENTS:
		cols[c] = {}
	for k in Ontology.EDGES:
		_out[k] = {}
		_in[k] = {}
		_edge_meta[k] = {}
	_kind[WORLD] = &"group"
	_origin[&"world"] = WORLD
	_origin_of[WORLD] = &"world"
	_put(WORLD, &"name", {"text": "the city", "aliases": PackedStringArray()})
	_put(WORLD, &"qty", {"cash": 0, "units": 0})


## The origin key of whatever the step stamped `stamp` minted.
static func made(stamp: int) -> String:
	return "made:%d:%d" % [stamp >> 16, stamp & 0xffff]


static var _key_index: Dictionary = {}


static func key_of(e: int, comp: StringName) -> int:
	if _key_index.is_empty():
		var comps := Ontology.COMPONENTS.keys()
		for i in comps.size():
			_key_index[comps[i]] = i
		for i in Ontology.EDGES.size():
			_key_index[Ontology.EDGES[i]] = KEY_EDGE + i
		_key_index[&"contents"] = KEY_CONTENTS
		_key_index[&"retired"] = KEY_RETIRED
	return (e << 8) | int(_key_index.get(comp, KEY_EDGE))


# --- reads ---------------------------------------------------------------

func get_c(e: int, comp: StringName) -> Dictionary:
	return cols.get(comp, {}).get(e, {})


func has_c(e: int, comp: StringName) -> bool:
	return cols.get(comp, {}).has(e)


## eid -> row, read-only.
func with_c(comp: StringName) -> Dictionary:
	return cols.get(comp, {})


func exists(e: int) -> bool:
	return _kind.has(e)


func kind_of(e: int) -> StringName:
	return _kind.get(e, &"")


func origin_of(e: int) -> String:
	return _origin_of.get(e, "")


func eid_for(origin: String) -> int:
	return _origin.get(origin, -1)


func contents(container: int) -> PackedInt64Array:
	var out := PackedInt64Array(_contents.get(container, {}).keys())
	out.sort()
	return out


func near(pos: Vector3, radius: float) -> PackedInt64Array:
	var out := PackedInt64Array()
	var c0 := cell_of(pos - Vector3(radius, 0, radius))
	var c1 := cell_of(pos + Vector3(radius, 0, radius))
	for x in range(c0.x, c1.x + 1):
		for y in range(c0.y, c1.y + 1):
			for e in _grid.get(Vector2i(x, y), {}):
				var p := pos_of(e)
				if p.is_finite() and Vector2(p.x - pos.x, p.z - pos.z).length() <= radius:
					out.append(e)
	out.sort()
	return out


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## Edge weight from a to b; for `knows` it is the belief's confidence.
func rel(a: int, kind: StringName, b: int) -> float:
	return _out.get(kind, {}).get(a, {}).get(b, 0.0)


## dst -> weight for every edge of `kind` out of a.
func edges(a: int, kind: StringName) -> Dictionary:
	return _out.get(kind, {}).get(a, {})


## src -> weight for every edge of `kind` into b.
func edges_in(b: int, kind: StringName) -> Dictionary:
	return _in.get(kind, {}).get(b, {})


## Provenance of an edge: {src, since} for `knows`.
func edge_meta(a: int, kind: StringName, b: int) -> Dictionary:
	return _edge_meta.get(kind, {}).get(a, {}).get(b, {})


func resolve_alias(text: String) -> PackedInt64Array:
	var key := text.to_lower().strip_edges().trim_prefix("the ")
	if _alias.has(key):
		var exact := PackedInt64Array(_alias[key].keys())
		exact.sort()
		return exact
	var hit: Dictionary = {}
	var first := true
	for tok in key.split(" ", false):
		if tok.length() < 3:
			continue
		var es: Dictionary = _alias.get(tok, {})
		if first:
			hit = es.duplicate()
			first = false
		else:
			for e in hit.keys():
				if not es.has(e):
					hit.erase(e)
	var out := PackedInt64Array(hit.keys())
	out.sort()
	return out


func qty(e: int, key: StringName) -> int:
	return int(get_c(e, &"qty").get(key, 0))


func knows(mind: int, info: int) -> bool:
	return _out[&"knows"].get(mind, {}).has(info)


func eid_of(node: Node) -> int:
	if node == null or not ("persist_id" in node):
		return -1
	return _origin.get("node:" + str(node.persist_id), -1)


func node_of(e: int) -> Node:
	if not _live.has(e):
		return null
	return Game.entity(_live[e])


func label(e: int) -> String:
	if e == WORLD:
		return "the city"
	var t: String = get_c(e, &"name").get("text", "")
	return t if t != "" else "something"


func tagged(e: int, tag: StringName) -> bool:
	return get_c(e, &"tags").get(tag, false)


func cat_is(e: int, cat: StringName) -> bool:
	var c: StringName = get_c(e, &"cat").get("is", &"")
	for _i in 8:
		if c == cat:
			return true
		if c == &"" or not Ontology.CATEGORIES.has(c):
			return false
		c = Ontology.CATEGORIES[c]["parent"]
	return false


## alive dead retired kept broken open; &"" for an entity with no state.
func state_of(e: int) -> StringName:
	if _retired.has(e):
		return &"retired"
	if has_c(e, &"terms"):
		return get_c(e, &"terms").get("state", &"open")
	var n := node_of(e)
	if n != null and "dead" in n:
		return &"dead" if n.dead else &"alive"
	return &"alive" if _kind.get(e) == &"person" else &""


func pos_of(e: int) -> Vector3:
	if _live.has(e):
		var n := node_of(e)
		if n is Node3D and n.is_inside_tree():
			return n.global_position
	if _pos.has(e):
		return _pos[e]
	var c: int = get_c(e, &"at").get("in", -1)
	if c >= 0 and c != e:
		return pos_of(c)
	return Vector3.INF


func distance(a: int, b: int) -> float:
	var pa := pos_of(a)
	var pb := pos_of(b)
	if not pa.is_finite() or not pb.is_finite():
		return INF
	return Vector2(pa.x - pb.x, pa.z - pb.z).length()


## Whether e sits inside c, through any depth of containers. A body counts as
## inside a place while it stands within PLACE_RADIUS of it.
func within(e: int, c: int) -> bool:
	var x := e
	for _i in 16:
		var up: int = get_c(x, &"at").get("in", -1)
		if up < 0:
			break
		if up == c:
			return true
		x = up
	return _kind.get(x) == &"person" and _kind.get(c) == &"place" and x != c and distance(x, c) <= PLACE_RADIUS


## The place a person lives: a place they own, else one they belong to,
## lowest id first.
func home_of(person: int) -> int:
	var best := -1
	for e in cols[&"owner"]:
		if _kind.get(e) == &"place" and cols[&"owner"][e].get("by", -1) == person and (best < 0 or e < best):
			best = e
	if best >= 0:
		return best
	for e in edges(person, &"member"):
		if _kind.get(e) == &"place" and (best < 0 or e < best):
			best = e
	return best


## Lowest eid matching every key: kind, cat (up the parent chain), at_in,
## owner, tag, name (alias), origin.
func find_one(query: Dictionary) -> int:
	if query.has("origin"):
		return _origin.get(query["origin"], -1)
	var pool: Array
	if query.has("name"):
		pool = Array(resolve_alias(query["name"]))
	elif query.has("at_in"):
		pool = Array(contents(query["at_in"]))
	elif query.has("cat"):
		pool = cols[&"cat"].keys()
	else:
		pool = _kind.keys()
	pool.sort()
	for e in pool:
		if query.has("kind") and _kind.get(e) != StringName(query["kind"]):
			continue
		if query.has("cat") and not cat_is(e, query["cat"]):
			continue
		if query.has("at_in") and not within(e, query["at_in"]):
			continue
		if query.has("owner") and get_c(e, &"owner").get("by", -1) != query["owner"]:
			continue
		if query.has("tag") and not tagged(e, query["tag"]):
			continue
		if _retired.has(e):
			continue
		return e
	return -1


## Game minutes since day 0 began.
func now_min() -> float:
	if _clock_min >= 0.0 or Game.world == null:
		return maxf(_clock_min, 0.0)
	return Economy.abs_hour() * 60.0


## Deltas applied after seq `cursor`, oldest first, and the seq to resume from.
func journal_since(cursor: int) -> Array[IR.Delta]:
	var first := journal_seq - journal.size()
	var out: Array[IR.Delta] = []
	for i in range(maxi(cursor - first, 0), journal.size()):
		out.append(journal[i])
	return out


# --- the single mutation entry point -------------------------------------

## Applies one step's deltas atomically. false when `stamp` was already applied.
func apply(stamp: int, deltas: Array[IR.Delta]) -> bool:
	if _applied.has(stamp):
		return false
	_applied[stamp] = true
	for d in deltas:
		_do(d)
		journal.append(d)
		journal_seq += 1
	if journal.size() > JOURNAL_MAX + JOURNAL_MAX / 4:
		journal = journal.slice(journal.size() - JOURNAL_MAX)
	return true


func _do(d: IR.Delta) -> void:
	match d.kind:
		IR.Delta.Kind.MINT:
			_mint(d.e, d.after["kind"], d.after["origin"], d.after["comps"])
		IR.Delta.Kind.SET, IR.Delta.Kind.MOVE, IR.Delta.Kind.OWN, IR.Delta.Kind.QTY:
			_put(d.e, d.comp, d.after)
		IR.Delta.Kind.EDGE:
			_edge(d.e, d.comp, d.after["b"], d.after.get("w"), d.after.get("meta", {}))
		IR.Delta.Kind.KNOW:
			_edge(d.e, &"knows", d.after["info"], d.after["conf"], {"src": d.after["src"], "since": d.after["since"]})
		IR.Delta.Kind.RETIRE:
			_put(d.e, &"at", null)
			_retired[d.e] = true


func _mint(e: int, kind: StringName, origin: String, comps: Dictionary) -> void:
	_kind[e] = kind
	_origin[origin] = e
	_origin_of[e] = origin
	_next_eid = maxi(_next_eid, e + 1)
	for c in comps:
		_put(e, c, comps[c])


func _put(e: int, comp: StringName, row: Variant) -> void:
	var col: Dictionary = cols[comp]
	var old: Variant = col.get(e)
	if comp == &"name" and old != null and row != null and old.get("text") == row.get("text") and old.get("aliases") == row.get("aliases"):
		col[e] = row
		return
	if old != null:
		_unindex(e, comp, old)
	if row == null:
		col.erase(e)
	else:
		col[e] = row
		_index(e, comp, row)


func _index(e: int, comp: StringName, row: Dictionary) -> void:
	match comp:
		&"at":
			var c: int = row.get("in", -1)
			if c >= 0:
				if not _contents.has(c):
					_contents[c] = {}
				_contents[c][e] = true
		&"name":
			for tok in _alias_tokens(row):
				if not _alias.has(tok):
					_alias[tok] = {}
				_alias[tok][e] = true


func _unindex(e: int, comp: StringName, row: Dictionary) -> void:
	match comp:
		&"at":
			var c: int = row.get("in", -1)
			if _contents.has(c):
				_contents[c].erase(e)
				if _contents[c].is_empty():
					_contents.erase(c)
		&"name":
			for tok in _alias_tokens(row):
				if _alias.has(tok):
					_alias[tok].erase(e)
					if _alias[tok].is_empty():
						_alias.erase(tok)


static func _alias_tokens(row: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var names := PackedStringArray([row.get("text", "")]) + PackedStringArray(row.get("aliases", PackedStringArray()))
	for n in names:
		var full := n.to_lower().strip_edges().trim_prefix("the ")
		if full == "":
			continue
		out.append(full)
		for tok in full.replace("'s", "").replace("'", "").split(" ", false):
			if tok.length() >= 3 and tok != full and tok not in out:
				out.append(tok)
	return out


func _edge(a: int, kind: StringName, b: int, w: Variant, meta: Dictionary) -> void:
	if w == null:
		_out[kind].get(a, {}).erase(b)
		_in[kind].get(b, {}).erase(a)
		_edge_meta[kind].get(a, {}).erase(b)
		return
	if not _out[kind].has(a):
		_out[kind][a] = {}
	if not _in[kind].has(b):
		_in[kind][b] = {}
	_out[kind][a][b] = float(w)
	_in[kind][b][a] = float(w)
	if not meta.is_empty():
		if not _edge_meta[kind].has(a):
			_edge_meta[kind][a] = {}
		_edge_meta[kind][a][b] = meta


# --- seeding and mirrors (Interp only; not journaled) ---------------------

## Adds an entity the world rebuilds from its seed on every load. Its rows
## become the baseline that save_state diffs against.
func seed_entity(origin: String, kind: StringName, comps: Dictionary, pos := Vector3.INF, persist_id := "") -> int:
	if _origin.has(origin):
		return _origin[origin]
	var e := _next_eid
	_mint(e, kind, origin, comps)
	_seed_rows[e] = comps.duplicate(true)
	if persist_id != "":
		_live[e] = persist_id
	if pos.is_finite():
		place_at(e, pos)
	return e


func seed_edge(a: int, kind: StringName, b: int, w: float) -> void:
	_edge(a, kind, b, w, {})
	if not _seed_edges.has(kind):
		_seed_edges[kind] = {}
	_seed_edges[kind][Vector2i(a, b)] = w


## Mirrors a fixed position into the grid (places, seeded props, mirrored bodies).
func place_at(e: int, pos: Vector3) -> void:
	if _pos.has(e):
		var old := cell_of(_pos[e])
		if _grid.has(old):
			_grid[old].erase(e)
	_pos[e] = pos
	var c := cell_of(pos)
	if not _grid.has(c):
		_grid[c] = {}
	_grid[c][e] = true


## Stamps of a finished run no longer guard anything.
func forget_run(run_id: int, upto_pc: int) -> void:
	for pc in upto_pc + 1:
		_applied.erase((run_id << 16) | pc)


# --- persistence ---------------------------------------------------------

## Minted entities in full, seeded entities as diffs against their seed rows.
func save_state() -> Dictionary:
	var made := {}
	var seeded := {}
	for e in _kind:
		if e == WORLD:
			continue
		var rows := {}
		for c in cols:
			if cols[c].has(e):
				rows[c] = cols[c][e]
		if _seed_rows.has(e):
			var diff := {}
			for c in Ontology.COMPONENTS:
				var was: Variant = _seed_rows[e].get(c)
				var now: Variant = rows.get(c)
				if was != now:
					diff[c] = now
			if not diff.is_empty():
				seeded[_origin_of[e]] = diff
		else:
			made[e] = {"kind": _kind[e], "origin": _origin_of[e], "comps": rows}
	var edges := {}
	for k in _out:
		for a in _out[k]:
			for b in _out[k][a]:
				edges[[k, a, b]] = [_out[k][a][b], _edge_meta[k].get(a, {}).get(b, {})]
	return {"next": _next_eid, "made": made, "seeded": seeded, "edges": edges, "retired": _retired.keys(),
		"applied": _applied.keys(), "world": cols[&"qty"][WORLD], "pos": _made_pos()}


func _made_pos() -> Dictionary:
	var out := {}
	for e in _pos:
		if not _seed_rows.has(e) and not _live.has(e):
			out[e] = _pos[e]
	return out


## Applies a save on top of a store rebuilt from the same seed.
func load_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	for e in d["made"]:
		var m: Dictionary = d["made"][e]
		_mint(e, m["kind"], m["origin"], m["comps"])
	for origin in d["seeded"]:
		var e: int = _origin.get(origin, -1)
		if e < 0:
			continue
		for c in d["seeded"][origin]:
			_put(e, c, d["seeded"][origin][c])
	for k in _out:
		for a in _out[k].keys():
			for b in _out[k][a].keys():
				_edge(a, k, b, null, {})
	for key in d["edges"]:
		_edge(key[1], key[0], key[2], d["edges"][key][0], d["edges"][key][1])
	for e in d["retired"]:
		_retired[e] = true
	for s in d["applied"]:
		_applied[s] = true
	cols[&"qty"][WORLD] = d["world"]
	for e in d["pos"]:
		place_at(e, d["pos"][e])
	_next_eid = maxi(_next_eid, d["next"])
