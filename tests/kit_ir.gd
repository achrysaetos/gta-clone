class_name KitIR
## Track K's test helpers: a small fixture world in a standalone Store, a
## detached Interp over it, a generator of random well-typed programs, and the
## invariant checks the property tests assert after every step.

## Ops the generator draws from: every non-body op whose effect needs no
## other track (ask waits on Consent, start on Processes rows).
const GEN_OPS := [&"make", &"set", &"tag", &"move", &"own", &"consume", &"transfer", &"trade", &"relate", &"claim", &"inform", &"say", &"require", &"commit"]


## Four people (three in arm's reach of each other, one across town), two
## places with doors, and goods: some held, some for sale, some edible.
static func fixture(seed_value: int) -> Store:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var s := Store.new()
	s._clock_min = 600.0
	var people := []
	for i in 4:
		var pos := Vector3(i * 1.0, 0, 0) if i < 3 else Vector3(60, 0, 0)
		people.append(s.seed_entity("seed:p%d" % i, &"person", {
			&"name": {"text": ["Ana", "Ben", "Cy", "Dee"][i], "aliases": PackedStringArray()},
			&"qty": {"cash": rng.randi_range(5, 80), "units": 0}, &"mind": {"traits": PackedStringArray(), "goal_run": -1},
			&"tags": {&"person": true}}, pos))
	var places := []
	for i in 2:
		var p := s.seed_entity("seed:place%d" % i, &"place", {
			&"name": {"text": ["Cafe", "Flat"][i], "aliases": PackedStringArray()},
			&"place": {"public": i == 0, "claimed_by": -1, "hours": Vector2(0, 24), "door": -1, "status": &"open"},
			&"owner": {"by": people[i]}}, Vector3(2, 0, 1 + i))
		places.append(p)
	var cats := [&"paper", &"food", &"drink", &"tool", &"container", &"ingredient"]
	for i in 8:
		var cat: StringName = cats[i % cats.size()]
		var holder: int = people[i % 3] if i % 2 == 0 else places[i % 2]
		var tags := {}
		for t in Ontology.CATEGORIES[cat]["tags"]:
			tags[t] = true
		var comps := {&"name": {"text": "%s %d" % [cat, i], "aliases": PackedStringArray()}, &"cat": {"is": cat}, &"tags": tags,
			&"at": {"in": holder, "how": &"held" if i % 2 == 0 else &"placed"}, &"owner": {"by": people[i % 3]},
			&"qty": {"cash": 0, "units": rng.randi_range(1, 6)}}
		if i % 3 == 0:
			comps[&"offer"] = {"what": -1, "price": rng.randi_range(1, 9), "unit": &"each"}
		var e := s.seed_entity("seed:thing%d" % i, &"object", comps)
		if comps.has(&"offer"):
			s.cols[&"offer"][e] = {"what": e, "price": comps[&"offer"]["price"], "unit": &"each"}
	return s


## Detached interpreters live outside the tree; release() frees them.
static var _made: Array[Interp] = []


static func detached(store: Store) -> Interp:
	var i := Interp.new()
	_made.append(i)
	i.store = store
	i._seeded = true
	return i


## Walks the player through a run's body steps until it ends. true when it
## finished with its goal met.
static func follow(h: GameHarness, interp: Interp, id: int, timeout := 60.0) -> bool:
	var frames := int(timeout * 60)
	while frames > 0:
		var r := interp.run(id)
		if r == null or r.state == IR.Run.State.DONE or r.state == IR.Run.State.FAILED:
			break
		var b := interp.body_intent(id)
		if b.kind != IR.BodyIntent.Kind.IDLE and b.pos.is_finite():
			await h.walk_to(b.pos, 20.0, 1.2)
			frames -= 1200
		await h.step()
		frames -= 1
	var end := interp.run(id)
	return end != null and end.state == IR.Run.State.DONE


static func release() -> void:
	for i in _made:
		i.free()
	_made.clear()


## A random program the parser accepts: handles name fixture entities as
## "@<eid>" or earlier slots as "#s<k>".
static func program(rng: RandomNumberGenerator, s: Store, steps: int) -> Dictionary:
	var ents := s._kind.keys().filter(func(e): return e != Store.WORLD)
	var people := ents.filter(func(e): return s.kind_of(e) == &"person")
	var out := []
	var slots := []
	for k in steps:
		var op: StringName = GEN_OPS[rng.randi() % GEN_OPS.size()]
		var any := func() -> String:
			if not slots.is_empty() and rng.randf() < 0.3:
				return "#" + slots[rng.randi() % slots.size()]
			return "@%d" % ents[rng.randi() % ents.size()]
		var who := func() -> String: return "@%d" % people[rng.randi() % people.size()]
		var step := {"op": op}
		match op:
			&"make":
				step.merge({"cat": Ontology.CATEGORIES.keys()[rng.randi() % 15], "name": "thing", "qty": rng.randi_range(1, 4)})
			&"set":
				step.merge({"e": any.call(), "comp": &"name", "field": "text", "value": "renamed %d" % k})
			&"tag":
				step.merge({"e": any.call(), "tag": [&"romantic", &"sad", &"valuable", &"atm"][rng.randi() % 4], "on": rng.randi() % 2})
			&"move":
				step.merge({"e": any.call(), "to": any.call(), "how": Ops.HOWS[rng.randi() % 4]})
			&"own":
				step.merge({"e": any.call(), "to": who.call()})
			&"consume":
				step.merge({"e": any.call(), "n": rng.randi_range(1, 3)})
			&"transfer":
				step.merge({"key": &"cash", "n": rng.randi_range(1, 30), "from": [who.call(), "$self"][rng.randi() % 2], "to": who.call()})
			&"trade":
				step.merge({"give": [rng.randi_range(0, 12)], "get": [any.call()], "with": who.call()})
			&"relate":
				step.merge({"a": ["$self", who.call()][rng.randi() % 2], "kind": Ontology.EDGES[rng.randi() % 7], "b": who.call(), "delta": rng.randi_range(-30, 30)})
			&"claim":
				step.merge({"s": any.call(), "p": Ontology.CLAIMS[rng.randi() % Ontology.CLAIMS.size()], "o": who.call()})
			&"inform":
				step.merge({"who": who.call(), "info": any.call()})
			&"say":
				step.merge({"line": "hello"})
			&"require":
				step.merge({"pred": {"qty": ["$self", "cash", ">=", rng.randi_range(0, 40)]}})
			&"commit":
				step.merge({"parties": ["$self"], "pred": {"has": ["$self", any.call()]}, "window": [0, 120],
					"kept": {"macro": "deed_help", "args": {}}, "broken": {"macro": "deed_wait", "args": {}}})
		if rng.randf() < 0.5:
			step["as"] = "s%d" % k
		out.append(step)
		if step.has("as"):
			slots.append(step["as"])
	return {"steps": out}


## "" when the store's invariants hold, else what broke.
static func invariant_error(s: Store, cash0: int) -> String:
	var cash := 0
	for e in s.with_c(&"qty"):
		cash += int(s.get_c(e, &"qty").get("cash", 0))
	if cash != cash0:
		return "cash sum %d != %d" % [cash, cash0]
	for e in s.with_c(&"at"):
		var seen := {e: true}
		var x: int = s.get_c(e, &"at").get("in", -1)
		while x >= 0:
			if seen.has(x):
				return "containment cycle through %d" % e
			seen[x] = true
			x = s.get_c(x, &"at").get("in", -1)
	var contents := {}
	for e in s.with_c(&"at"):
		var c: int = s.get_c(e, &"at").get("in", -1)
		if c >= 0:
			if not contents.has(c):
				contents[c] = {}
			contents[c][e] = true
	if contents != s._contents:
		return "_contents disagrees with the at column"
	var alias := {}
	for e in s.with_c(&"name"):
		for tok in Store._alias_tokens(s.get_c(e, &"name")):
			if not alias.has(tok):
				alias[tok] = {}
			alias[tok][e] = true
	if alias != s._alias:
		return "_alias disagrees with the name column"
	for k in s._out:
		for a in s._out[k]:
			for b in s._out[k][a]:
				if s._in[k].get(b, {}).get(a) != s._out[k][a][b]:
					return "edge %s %d->%d missing from the reverse index" % [k, a, b]
		for b in s._in[k]:
			for a in s._in[k][b]:
				if not s._out[k].get(a, {}).has(b):
					return "reverse edge %s %d->%d has no forward edge" % [k, a, b]
	return ""


static func cash_sum(s: Store) -> int:
	var cash := 0
	for e in s.with_c(&"qty"):
		cash += int(s.get_c(e, &"qty").get("cash", 0))
	return cash


## Everything a load must restore, as one comparable value.
static func image(s: Store) -> Array:
	var edges := {}
	for k in s._out:
		for a in s._out[k]:
			if not s._out[k][a].is_empty():
				edges["%s:%d" % [k, a]] = s._out[k][a]
	var retired := s._retired.keys()
	retired.sort()
	return [s.cols, edges, s._contents, s._alias, retired, s._next_eid].duplicate(true)
