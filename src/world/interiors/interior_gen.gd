class_name InteriorGen
## Turns a footprint, a floor count and a use into an InteriorPlan: floors of
## rooms on a cell grid, doors, one stair core (plus an elevator when tall)
## and furniture rows. Pure data, same seed same plan. The shape is
## documented in docs/tracks/interiors.md.

const CELL := 1.5
const WALL := 0.15
## Gap kept between a footprint edge and the grid, so walls sit inside the facade.
const INSET := 0.2
const ELEVATOR_MIN_FLOORS := 5
## Stair core in cells: two flights side by side, three cells of run and a landing.
const CORE_ALONG := 4
const RUN_CELLS := 3
const OUTSIDE := -1
const CORE := -2
## Rooms smaller than this join a neighbor.
const MIN_ROOM := 3
const MIN_SIDE := 2
## Clearance between a wall face and the furniture backed onto it.
const BACK_GAP := 0.04

## One row per floor kind. main: the circulation room's type; merge: open
## plan (everything but the program rooms joins the circulation); room:
## largest room in cells; program: room types handed out (open plans keep
## that many back rooms, otherwise they cycle).
const TEMPLATES := {
	"walkup": {"main": "hall", "merge": false, "room": 9, "program": ["living", "bedroom", "kitchen", "bedroom", "bath"]},
	"apartment_tower": {"main": "hall", "merge": false, "room": 9, "program": ["living", "bedroom", "kitchen", "bath"]},
	"office": {"main": "open_office", "merge": true, "room": 6, "program": ["meeting", "office", "office"]},
	"retail": {"main": "sales_floor", "merge": true, "room": 6, "program": ["storage", "office"]},
	"restaurant": {"main": "dining", "merge": true, "room": 6, "program": ["kitchen", "restroom"]},
	"hotel": {"main": "corridor", "merge": false, "room": 6, "program": ["guest_room"]},
	"lobby": {"main": "lobby", "merge": false, "room": 9, "program": ["living", "bedroom", "kitchen", "bath"]},
}
## Furniture tried per room type, in order; each piece backs onto a wall.
## Open-plan rooms repeat the list once per OPEN_REPEAT cells.
const FURNITURE := {
	"hall": ["planter"],
	"corridor": ["planter"],
	"lobby": ["mailboxes", "sofa", "planter"],
	"living": ["sofa", "desk", "chair", "shelf"],
	"bedroom": ["bed", "wardrobe", "chair"],
	"kitchen": ["fridge", "counter", "trash_bin"],
	"bath": ["trash_bin"],
	"open_office": ["desk", "chair", "desk", "chair", "shelf"],
	"meeting": ["desk", "chair", "chair"],
	"office": ["desk", "chair", "shelf"],
	"sales_floor": ["shelf", "shelf", "counter"],
	"storage": ["crates", "shelf", "crates"],
	"dining": ["desk", "chair", "desk", "chair"],
	"restroom": ["trash_bin"],
	"guest_room": ["bed", "wardrobe", "chair"],
}
const OPEN_REPEAT := 14
const MAX_PIECES := 16
## Building use -> [ground floor template, upper floor template].
const USES := {
	"walkup": ["lobby", "walkup"],
	"tower": ["lobby", "apartment_tower"],
	"office": ["retail", "office"],
	"hotel": ["lobby", "hotel"],
	"mixed": ["restaurant", "walkup"],
}
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## NYC PLUTO land use (1-11) and building class -> a USES key.
static func use_for(landuse: int, floors: int, bldgclass := "") -> String:
	if bldgclass.begins_with("H"):
		return "hotel"
	match landuse:
		1, 2:
			return "walkup" if floors < ELEVATOR_MIN_FLOORS else "tower"
		3:
			return "tower"
		4:
			return "mixed" if floors < ELEVATOR_MIN_FLOORS else "tower"
	return "office"


## footprint: local ring (x, z). levels: slab elevations, one per floor plus
## the roof. entrance: local point the street door should be nearest.
static func plan(footprint: PackedVector2Array, levels: PackedFloat32Array, use: String, seed_value: int, entrance: Vector2) -> Dictionary:
	var p := {"cell": CELL, "use": use, "seed": seed_value}
	_raster(p, footprint)
	var floors := levels.size() - 1
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	p["core"] = _place_core(p, floors >= ELEVATOR_MIN_FLOORS, rng) if floors > 1 else {}
	if p["core"].is_empty():
		floors = mini(floors, 1)
	p["entrance"] = _entrance(p, entrance)
	p["levels"] = levels.slice(0, floors + 1)
	var templates: Array = USES[use]
	var ground := _layout(p, templates[0], true, seed_value)
	var upper := _layout(p, templates[1], false, seed_value ^ 0x51a1) if floors > 1 else {}
	p["floors"] = []
	for i in floors:
		var f: Dictionary = (ground if i == 0 else upper).duplicate(false)
		f["level"] = i
		f["elev"] = levels[i]
		f["height"] = levels[i + 1] - levels[i]
		p["floors"].append(f)
	return p


static func idx(p: Dictionary, c: Vector2i) -> int:
	return c.x + c.y * p["nx"]


static func inside(p: Dictionary, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < p["nx"] and c.y < p["nz"] and p["mask"][idx(p, c)] == 1


## Local center of a cell.
static func center(p: Dictionary, c: Vector2i) -> Vector2:
	return p["origin"] + (Vector2(c) + Vector2(0.5, 0.5)) * CELL


## Midpoint of the edge between a cell and its neighbor in direction d.
static func edge_mid(p: Dictionary, c: Vector2i, d: Vector2i) -> Vector2:
	return center(p, c) + Vector2(d) * CELL * 0.5


## Local frame of a world footprint ring (x, z): origin at its vertex mean,
## X along its longest edge turned by the multiple of 90 degrees nearest
## world X. A node with yaw -frame.get_rotation() at the origin matches it.
static func frame(ring: PackedVector2Array) -> Transform2D:
	var longest := 0.0
	var ang := 0.0
	var mid := Vector2.ZERO
	for i in ring.size():
		var e := ring[(i + 1) % ring.size()] - ring[i]
		mid += ring[i]
		if e.length() > longest:
			longest = e.length()
			ang = e.angle()
	return Transform2D(fposmod(ang + PI / 4, PI / 2) - PI / 4, mid / ring.size())


# --- Grid ---------------------------------------------------------------------

## Cells whose square, grown by INSET, lies inside the footprint; only the
## largest connected patch is kept so every cell can be reached.
static func _raster(p: Dictionary, ring: PackedVector2Array) -> void:
	var lo := ring[0]
	var hi := ring[0]
	for v in ring:
		lo = lo.min(v)
		hi = hi.max(v)
	var nx := maxi(int((hi.x - lo.x - 2.0 * INSET) / CELL), 0)
	var nz := maxi(int((hi.y - lo.y - 2.0 * INSET) / CELL), 0)
	var origin := (lo + hi) * 0.5 - Vector2(nx, nz) * CELL * 0.5
	p["nx"] = nx
	p["nz"] = nz
	p["origin"] = origin
	var mask := PackedByteArray()
	mask.resize(nx * nz)
	for z in nz:
		for x in nx:
			var a := origin + Vector2(x, z) * CELL - Vector2(INSET, INSET)
			var b := a + Vector2(CELL + 2.0 * INSET, CELL + 2.0 * INSET)
			var ok := Geometry2D.is_point_in_polygon(a, ring) and Geometry2D.is_point_in_polygon(b, ring) \
				and Geometry2D.is_point_in_polygon(Vector2(a.x, b.y), ring) and Geometry2D.is_point_in_polygon(Vector2(b.x, a.y), ring)
			if ok:
				var r := Rect2(a, b - a)
				for v in ring:
					if r.has_point(v) and v.x > a.x and v.y > a.y:
						ok = false
						break
			mask[x + z * nx] = 1 if ok else 0
	p["mask"] = mask
	var best: Array[Vector2i] = []
	var seen := {}
	for z in nz:
		for x in nx:
			var c := Vector2i(x, z)
			if mask[x + z * nx] == 1 and not seen.has(c):
				var comp := _flood_free(p, c, {})
				for n in comp:
					seen[n] = true
				if comp.size() > best.size():
					best = comp
	mask.fill(0)
	for c in best:
		mask[idx(p, c)] = 1
	p["mask"] = mask


## Cells connected to `start` through mask cells not in `blocked`.
static func _flood_free(p: Dictionary, start: Vector2i, blocked: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = [start]
	var seen := {start: true}
	var nx: int = p["nx"]
	var nz: int = p["nz"]
	var mask: PackedByteArray = p["mask"]
	var i := 0
	while i < out.size():
		var c := out[i]
		i += 1
		for d in DIRS:
			var n := c + d
			if n.x >= 0 and n.y >= 0 and n.x < nx and n.y < nz and mask[n.x + n.y * nx] == 1 and not seen.has(n) and not blocked.has(n):
				seen[n] = true
				out.append(n)
	return out


## Cells connected to `start` through cells in `allowed`.
static func _flood_in(start: Vector2i, allowed: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = [start]
	var seen := {start: true}
	var i := 0
	while i < out.size():
		var c := out[i]
		i += 1
		for d in DIRS:
			var n := c + d
			if allowed.has(n) and not seen.has(n):
				seen[n] = true
				out.append(n)
	return out


# --- Core and entrance ----------------------------------------------------------

## The stair core nearest the middle that fits with its front row, and its
## elevator cell when asked, without cutting the floor in two.
static func _place_core(p: Dictionary, elevator: bool, rng: RandomNumberGenerator) -> Dictionary:
	var core := _find_core(p, elevator, rng)
	# A floor too narrow for stairs and a lift beside them still gets stairs.
	return _find_core(p, false, rng) if core.is_empty() and elevator else core


static func _find_core(p: Dictionary, elevator: bool, rng: RandomNumberGenerator) -> Dictionary:
	var cells := _mask_cells(p)
	if cells.is_empty():
		return {}
	var mid := Vector2.ZERO
	for c in cells:
		mid += Vector2(c)
	mid /= cells.size()
	var order := cells.duplicate()
	var jitter := rng.randf()
	order.sort_custom(func(x, y): return Vector2(x).distance_squared_to(mid) + jitter * 0.01 * x.x < Vector2(y).distance_squared_to(mid) + jitter * 0.01 * y.x)
	for c in order:
		for up in DIRS:
			var right := Vector2i(up.y, -up.x)
			for side in ([2, -1] if elevator else [0]):
				var core := _core_at(c, up, right, side)
				if not _core_fits(p, core):
					continue
				var blocked := {}
				for k in core["cells"]:
					blocked[k] = true
				var free := cells.filter(func(k): return not blocked.has(k))
				if _flood_free(p, free[0], blocked).size() == free.size():
					return core
	return {}


## Front-left cell `o`, rising along `up`; flight A at o, flight B at o + right.
## elevator_side 2 puts the elevator right of flight B, -1 left of flight A.
static func _core_at(o: Vector2i, up: Vector2i, right: Vector2i, elevator_side: int) -> Dictionary:
	var cells: Array[Vector2i] = []
	for b in CORE_ALONG:
		for a in 2:
			cells.append(o + right * a + up * b)
	var front: Array[Vector2i] = [o - up, o + right - up]
	var core := {"origin": o, "up": up, "right": right, "cells": cells, "front": front, "elevator": null}
	if elevator_side != 0:
		var e := o + right * elevator_side
		core["elevator"] = e
		core["elevator_front"] = e - up
		cells.append(e)
		front.append(e - up)
	return core


static func _core_fits(p: Dictionary, core: Dictionary) -> bool:
	for c in core["cells"] + core["front"]:
		if not inside(p, c):
			return false
	return true


static func _mask_cells(p: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for z in p["nz"]:
		for x in p["nx"]:
			if p["mask"][x + z * p["nx"]] == 1:
				out.append(Vector2i(x, z))
	return out


static func _is_core(p: Dictionary, c: Vector2i) -> bool:
	return not p["core"].is_empty() and c in p["core"]["cells"]


## The outside edge of a non-core cell nearest the hint.
static func _entrance(p: Dictionary, hint: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for c in _mask_cells(p):
		if _is_core(p, c):
			continue
		for d in DIRS:
			if inside(p, c + d):
				continue
			var dist := edge_mid(p, c, d).distance_to(hint)
			if dist < best_d:
				best_d = dist
				best = {"cell": c, "out": d}
	return best


# --- Layout -------------------------------------------------------------------

static func _layout(p: Dictionary, template: String, ground: bool, seed_value: int) -> Dictionary:
	var t: Dictionary = TEMPLATES[template]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ hash(template)
	var n: int = p["nx"] * p["nz"]
	var room_of := PackedInt32Array()
	room_of.resize(n)
	room_of.fill(OUTSIDE)
	var cells := _mask_cells(p)
	for c in cells:
		room_of[idx(p, c)] = CORE if _is_core(p, c) else -3
	var circ := _circulation(p, room_of, ground)
	for c in circ:
		room_of[idx(p, c)] = 0
	var regions: Array = []
	var left := {}
	for c in cells:
		if room_of[idx(p, c)] == -3:
			left[c] = true
	var seen := {}
	for c in left:
		if seen.has(c):
			continue
		var comp := _flood_in(c, left)
		for m in comp:
			seen[m] = true
		regions.append_array(_split(p, comp, t["room"], rng))
	var rooms := [{"id": 0, "type": t["main"], "cells": circ}]
	for r in regions:
		rooms.append({"id": rooms.size(), "type": "", "cells": r})
		for c in r:
			room_of[idx(p, c)] = rooms.size() - 1
	_absorb_slivers(p, rooms, room_of)
	_assign_types(p, rooms, room_of, t)
	var lay := {"template": template, "rooms": rooms, "room_of": room_of}
	lay["doors"] = _doors(p, rooms, room_of)
	lay["clear"] = _clear_cells(p, lay, ground)
	lay["furniture"] = _furnish(p, lay, rng)
	return lay


## Room 0: the row in front of the core run out to the walls, and on the
## ground floor the shortest path from the street door to it.
static func _circulation(p: Dictionary, room_of: PackedInt32Array, ground: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var mark := {}
	var core: Dictionary = p["core"]
	var seeds: Array[Vector2i] = []
	var along := Vector2i(1, 0)
	if core.is_empty():
		seeds.append(p["entrance"]["cell"] if p.has("entrance") and not p["entrance"].is_empty() else _mask_cells(p)[0])
		along = Vector2i(p["entrance"]["out"].y, -p["entrance"]["out"].x) if p.has("entrance") and not p["entrance"].is_empty() else along
	else:
		seeds.assign(core["front"])
		along = core["right"]
	for s in seeds:
		for dir in [along, -along]:
			var c: Vector2i = s
			while inside(p, c) and room_of[idx(p, c)] != CORE:
				if not mark.has(c):
					mark[c] = true
					out.append(c)
				c += dir
	if ground and not p["entrance"].is_empty():
		var path := _path(p, p["entrance"]["cell"], mark, room_of)
		for c in path:
			if not mark.has(c):
				mark[c] = true
				out.append(c)
	return out


## Breadth-first path through non-core cells from `from` to any cell in `goal`.
static func _path(p: Dictionary, from: Vector2i, goal: Dictionary, room_of: PackedInt32Array) -> Array[Vector2i]:
	var prev := {from: from}
	var queue: Array[Vector2i] = [from]
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		if goal.has(c):
			var out: Array[Vector2i] = []
			while c != from:
				out.append(c)
				c = prev[c]
			out.append(from)
			return out
		for d in DIRS:
			var n := c + d
			if inside(p, n) and not prev.has(n) and room_of[idx(p, n)] != CORE:
				prev[n] = c
				queue.append(n)
	return [from]


## Seeded binary partition along the longer side until each part fits.
static func _split(p: Dictionary, cells: Array[Vector2i], max_cells: int, rng: RandomNumberGenerator) -> Array:
	if cells.size() <= max_cells:
		return [cells]
	var lo := cells[0]
	var hi := cells[0]
	for c in cells:
		lo = lo.min(c)
		hi = hi.max(c)
	var span := hi - lo + Vector2i.ONE
	var axis := 0 if span.x >= span.y else 1
	if span[axis] < 2 * MIN_SIDE:
		return [cells]
	var cut := lo[axis] + rng.randi_range(MIN_SIDE, span[axis] - MIN_SIDE)
	var out := []
	for side in 2:
		var part := {}
		for c in cells:
			if (c[axis] < cut) == (side == 0):
				part[c] = true
		var seen := {}
		for c in part:
			if seen.has(c):
				continue
			var comp := _flood_in(c, part)
			for m in comp:
				seen[m] = true
			out.append_array(_split(p, comp, max_cells, rng))
	return out


## Rooms under MIN_ROOM cells join the neighbor they share most wall with,
## another room before the circulation.
static func _absorb_slivers(p: Dictionary, rooms: Array, room_of: PackedInt32Array) -> void:
	for r in rooms:
		if r["id"] == 0 or r["cells"].is_empty() or r["cells"].size() >= MIN_ROOM:
			continue
		var shared := {}
		for c in r["cells"]:
			for d in DIRS:
				if inside(p, c + d):
					var o := room_of[idx(p, c + d)]
					if o >= 0 and o != r["id"]:
						shared[o] = shared.get(o, 0) + (1 if o == 0 else 100)
		if shared.is_empty():
			continue
		var into: int = shared.keys().reduce(func(a, b): return a if shared[a] >= shared[b] else b)
		for c in r["cells"]:
			room_of[idx(p, c)] = into
		rooms[into]["cells"].append_array(r["cells"])
		r["cells"] = []
	_compact(p, rooms, room_of)


## Drops emptied rooms and renumbers so ids equal indices.
static func _compact(p: Dictionary, rooms: Array, room_of: PackedInt32Array) -> void:
	var kept := rooms.filter(func(r): return r["id"] == 0 or not r["cells"].is_empty())
	var remap := {}
	for i in kept.size():
		remap[kept[i]["id"]] = i
		kept[i]["id"] = i
	for i in room_of.size():
		if room_of[i] >= 0:
			room_of[i] = remap[room_of[i]]
	rooms.assign(kept)


## Open plans keep the program's rooms farthest from the circulation's start
## and merge the rest into it; other floors cycle the program by room size.
static func _assign_types(p: Dictionary, rooms: Array, room_of: PackedInt32Array, t: Dictionary) -> void:
	var program: Array = t["program"]
	var others := rooms.slice(1)
	if t["merge"]:
		var start: Vector2 = Vector2(rooms[0]["cells"][0]) if not rooms[0]["cells"].is_empty() else Vector2.ZERO
		others.sort_custom(func(a, b): return Vector2(a["cells"][0]).distance_to(start) > Vector2(b["cells"][0]).distance_to(start))
		for i in mini(program.size(), others.size()):
			others[i]["type"] = program[i]
		var rest := others.slice(program.size())
		# Only regions touching the open floor join it, so it stays one connected room.
		var merged := true
		while merged:
			merged = false
			for r in rest:
				if not r["cells"].is_empty() and _touches(p, r["cells"], room_of, 0):
					for c in r["cells"]:
						room_of[idx(p, c)] = 0
					rooms[0]["cells"].append_array(r["cells"])
					r["cells"] = []
					merged = true
		for i in rest.size():
			rest[i]["type"] = program[i % program.size()]
		_compact(p, rooms, room_of)
		return
	others.sort_custom(func(a, b): return a["cells"].size() > b["cells"].size() or a["cells"].size() == b["cells"].size() and a["id"] < b["id"])
	for i in others.size():
		others[i]["type"] = program[i % program.size()]


static func _touches(p: Dictionary, cells: Array, room_of: PackedInt32Array, rid: int) -> bool:
	for c: Vector2i in cells:
		for d in DIRS:
			if inside(p, c + d) and room_of[idx(p, c + d)] == rid:
				return true
	return false


## One door per edge of a breadth-first tree over room adjacency, rooted at
## the circulation, on the middle of the shared wall. Door side a is the
## parent (nearer the street), b the child.
static func _doors(p: Dictionary, rooms: Array, room_of: PackedInt32Array) -> Array:
	var shared := {}
	for c in _mask_cells(p):
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var n: Vector2i = c + d
			if not inside(p, n):
				continue
			var a := room_of[idx(p, c)]
			var b := room_of[idx(p, n)]
			if a < 0 or b < 0 or a == b:
				continue
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not shared.has(key):
				shared[key] = []
			shared[key].append([c, n] if a < b else [n, c])
	var doors := []
	var reached := {0: true}
	var queue := [0]
	while not queue.is_empty():
		var r: int = queue.pop_front()
		for o in range(rooms.size()):
			if reached.has(o):
				continue
			var key := Vector2i(mini(r, o), maxi(r, o))
			if not shared.has(key):
				continue
			var edges: Array = shared[key]
			var e: Array = edges[edges.size() / 2]
			var ca: Vector2i = e[0] if r < o else e[1]
			var cb: Vector2i = e[1] if r < o else e[0]
			doors.append({"a": r, "b": o, "ca": ca, "cb": cb})
			reached[o] = true
			queue.append(o)
	return doors


## Cells furniture must leave free: both sides of every door, the cells in
## front of the core and elevator, and the street door's cell.
static func _clear_cells(p: Dictionary, lay: Dictionary, ground: bool) -> Dictionary:
	var clear := {}
	for d in lay["doors"]:
		clear[d["ca"]] = true
		clear[d["cb"]] = true
	if not p["core"].is_empty():
		for c in p["core"]["front"]:
			clear[c] = true
	if ground and not p["entrance"].is_empty():
		clear[p["entrance"]["cell"]] = true
	return clear


# --- Furniture ------------------------------------------------------------------

static func _furnish(p: Dictionary, lay: Dictionary, rng: RandomNumberGenerator) -> Array:
	var out := []
	var taken := {}
	var room_of: PackedInt32Array = lay["room_of"]
	for room in lay["rooms"]:
		var kinds: Array = FURNITURE.get(room["type"], [])
		if kinds.is_empty():
			continue
		var list := []
		var repeat: int = 1 + (mini(room["cells"].size() / OPEN_REPEAT, MAX_PIECES / kinds.size()) if room["id"] == 0 else 0)
		for i in repeat:
			list.append_array(kinds)
		var slots := []
		for c: Vector2i in room["cells"]:
			if lay["clear"].has(c):
				continue
			for wall in DIRS:
				if not _in_room(p, room_of, c + wall, room["id"]):
					slots.append([c, wall])
		_shuffle(slots, rng)
		for kind in list:
			var row := _place(p, lay, room, kind, slots, taken, room_of)
			if not row.is_empty():
				row["key"] = str(out.size())
				out.append(row)
	return out


static func _in_room(p: Dictionary, room_of: PackedInt32Array, c: Vector2i, rid: int) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < p["nx"] and c.y < p["nz"] and room_of[c.x + c.y * p["nx"]] == rid


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


static func _span(size: float) -> int:
	return maxi(1, ceili((size + WALL + 0.1) / CELL))


## First wall slot in the room that fits the piece without covering a clear
## cell or cutting the room's clear cells off from each other.
static func _place(p: Dictionary, lay: Dictionary, room: Dictionary, kind: String, slots: Array, taken: Dictionary, room_of: PackedInt32Array) -> Dictionary:
	var size: Vector3 = Destructible.KINDS[kind]["size"]
	var na := _span(size.x)
	var nd := _span(size.z)
	var rid: int = room["id"]
	var clear: Dictionary = lay["clear"]
	for slot in slots:
		var c: Vector2i = slot[0]
		var wall: Vector2i = slot[1]
		if taken.has(c):
			continue
		var along := Vector2i(-wall.y, wall.x)
		var fp: Array[Vector2i] = []
		var ok := true
		for a in na:
			if not ok:
				break
			if _in_room(p, room_of, c + along * a + wall, rid):
				ok = false
			for dd in nd:
				var f := c + along * a - wall * dd
				if not _in_room(p, room_of, f, rid) or clear.has(f) or taken.has(f):
					ok = false
					break
				fp.append(f)
		if not ok:
			continue
		for f in fp:
			taken[f] = true
		if not _ring_free(p, room_of, rid, fp, wall, taken) and not _clear_connected(p, lay, room, taken):
			for f in fp:
				taken.erase(f)
			continue
		var lo := fp[0]
		var hi := fp[0]
		for f in fp:
			lo = lo.min(f)
			hi = hi.max(f)
		var pos := (center(p, lo) + center(p, hi)) * 0.5
		var wall_line := edge_mid(p, c, wall)
		var depth := WALL * 0.5 + BACK_GAP + size.z * 0.5
		if wall.x != 0:
			pos.x = wall_line.x - wall.x * depth
		else:
			pos.y = wall_line.y - wall.y * depth
		var foot := Vector2(size.x, size.z) if wall.x == 0 else Vector2(size.z, size.x)
		return {"kind": kind, "room": rid, "pos": pos, "rot": atan2(float(wall.x), float(wall.y)), "size": foot, "cells": fp}
	return {}


## True when every cell around the footprint, except behind its wall, is
## free floor of the room: a path through the footprint can then go round it,
## so the piece cannot disconnect anything.
static func _ring_free(p: Dictionary, room_of: PackedInt32Array, rid: int, fp: Array[Vector2i], wall: Vector2i, taken: Dictionary) -> bool:
	var lo := fp[0]
	var hi := fp[0]
	for f in fp:
		lo = lo.min(f)
		hi = hi.max(f)
	for z in range(lo.y - 1, hi.y + 2):
		for x in range(lo.x - 1, hi.x + 2):
			var c := Vector2i(x, z)
			if c.x >= lo.x and c.x <= hi.x and c.y >= lo.y and c.y <= hi.y:
				continue
			var beyond := (wall.x > 0 and x > hi.x) or (wall.x < 0 and x < lo.x) or (wall.y > 0 and z > hi.y) or (wall.y < 0 and z < lo.y)
			if beyond:
				continue
			if taken.has(c) or not _in_room(p, room_of, c, rid):
				return false
	return true


## The room's clear cells all connect through cells no furniture covers.
static func _clear_connected(p: Dictionary, lay: Dictionary, room: Dictionary, taken: Dictionary) -> bool:
	var room_of: PackedInt32Array = lay["room_of"]
	var rid: int = room["id"]
	var clear: Dictionary = lay["clear"]
	var targets := 0
	var start := Vector2i(-1, -1)
	for c: Vector2i in room["cells"]:
		if clear.has(c):
			targets += 1
			start = c
	if targets <= 1:
		return true
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var found := 1
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		for d in DIRS:
			var n := c + d
			if not seen.has(n) and not taken.has(n) and _in_room(p, room_of, n, rid):
				seen[n] = true
				queue.append(n)
				if clear.has(n):
					found += 1
					if found == targets:
						return true
	return false


# --- Validation -------------------------------------------------------------------

## Problems with a plan, checked from its geometry: every room reachable from
## the street door through doors and the stairs, doors on walls two rooms
## share, the stair core in the same cells on every floor with its front row
## open, and furniture clear of walls and door cells. Empty when valid.
static func validate(p: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	var floors: Array = p["floors"]
	if floors.is_empty():
		return ["no floors"]
	if p["entrance"].is_empty():
		errs.append("no street door")
		return errs
	var ent: Dictionary = p["entrance"]
	if inside(p, ent["cell"] + ent["out"]):
		errs.append("street door is not on an outside wall")
	if floors.size() > 1 and p["core"].is_empty():
		errs.append("%d floors without stairs" % floors.size())
	for f in floors:
		var room_of: PackedInt32Array = f["room_of"]
		var tag := "floor %d" % f["level"]
		var core_ok: bool = p["core"].is_empty() or f["level"] < 2 or is_same(f["rooms"], floors[1]["rooms"])
		if not core_ok:
			errs.append("%s: upper floor does not share the typical layout" % tag)
		if f["level"] >= 2:
			continue
		if not p["core"].is_empty():
			for c in p["core"]["cells"]:
				if room_of[idx(p, c)] != CORE:
					errs.append("%s: stair cell %s not core" % [tag, c])
			for c in p["core"]["front"]:
				if not inside(p, c) or room_of[idx(p, c)] < 0:
					errs.append("%s: stair front %s not walkable" % [tag, c])
		var start: Vector2i = ent["cell"] if f["level"] == 0 else p["core"]["front"][1]
		var blocked := {}
		for row in f["furniture"]:
			for c in _covered(p, row):
				blocked[c] = true
		if blocked.has(start):
			errs.append("%s: furniture stands on the arrival cell" % tag)
		var reached := {}
		for c in _walk(p, f, start, blocked):
			reached[room_of[idx(p, c)]] = true
		for r in f["rooms"]:
			if not reached.has(r["id"]):
				errs.append("%s: room %d (%s) unreachable" % [tag, r["id"], r["type"]])
		for d in f["doors"]:
			var ca: Vector2i = d["ca"]
			var cb: Vector2i = d["cb"]
			if (ca - cb).length_squared() != 1:
				errs.append("%s: door %s-%s cells not adjacent" % [tag, ca, cb])
			elif room_of[idx(p, ca)] != d["a"] or room_of[idx(p, cb)] != d["b"] or d["a"] == d["b"]:
				errs.append("%s: door %s-%s not on a wall rooms %d and %d share" % [tag, ca, cb, d["a"], d["b"]])
		for row in f["furniture"]:
			errs.append_array(_furniture_errors(p, f, row, tag))
	return errs


## Cells a furniture footprint overlaps, from its rectangle.
static func _covered(p: Dictionary, row: Dictionary) -> Array[Vector2i]:
	var half: Vector2 = row["size"] * 0.5
	var lo: Vector2 = (row["pos"] - half - p["origin"]) / CELL
	var hi: Vector2 = (row["pos"] + half - p["origin"]) / CELL
	var out: Array[Vector2i] = []
	for z in range(floori(lo.y + 0.001), ceili(hi.y - 0.001)):
		for x in range(floori(lo.x + 0.001), ceili(hi.x - 0.001)):
			out.append(Vector2i(x, z))
	return out


static func _furniture_errors(p: Dictionary, f: Dictionary, row: Dictionary, tag: String) -> Array[String]:
	var errs: Array[String] = []
	var room_of: PackedInt32Array = f["room_of"]
	var r := Rect2(row["pos"] - row["size"] * 0.5, row["size"])
	var doors := {}
	for d in f["doors"]:
		doors[d["ca"]] = true
		doors[d["cb"]] = true
	for c in _covered(p, row):
		if not inside(p, c) or room_of[idx(p, c)] != row["room"]:
			errs.append("%s: %s crosses into cell %s outside its room" % [tag, row["kind"], c])
			continue
		if doors.has(c):
			errs.append("%s: %s blocks the door at %s" % [tag, row["kind"], c])
		for d in DIRS:
			if inside(p, c + d) and room_of[idx(p, c + d)] == row["room"]:
				continue
			var line := edge_mid(p, c, d)
			var gap: float = (line.x - (r.end.x if d.x > 0 else r.position.x)) * d.x if d.x != 0 else (line.y - (r.end.y if d.y > 0 else r.position.y)) * d.y
			if gap < WALL * 0.5 - 0.001:
				errs.append("%s: %s overlaps the wall on %s of %s" % [tag, row["kind"], d, c])
	return errs


## Cells of a floor reachable from `start` moving between cells of one room,
## or across a door between two rooms, never through furniture.
static func _walk(p: Dictionary, f: Dictionary, start: Vector2i, blocked: Dictionary) -> Array[Vector2i]:
	var room_of: PackedInt32Array = f["room_of"]
	var door_edges := {}
	for d in f["doors"]:
		door_edges[[d["ca"], d["cb"]]] = true
		door_edges[[d["cb"], d["ca"]]] = true
	var out: Array[Vector2i] = [start]
	var seen := {start: true}
	var i := 0
	while i < out.size():
		var c := out[i]
		i += 1
		for d in DIRS:
			var n := c + d
			if seen.has(n) or not inside(p, n) or blocked.has(n) or room_of[idx(p, n)] < 0:
				continue
			if room_of[idx(p, n)] != room_of[idx(p, c)] and not door_edges.has([c, n]):
				continue
			seen[n] = true
			out.append(n)
	return out
