class_name NycFacade
## Builds one imported building as a facade mesh from its PLUTO row: era and
## use pick the style (masonry with cornices and fire escapes, or a glass
## curtain wall), tall interwar towers step back, the ground floor gets shops
## or a lobby on the faces that front a sidewalk, and roofs get bulkheads and
## water towers. Landmarks override the style by BIN.

## Facade styles, first match wins. walls: palette colors (detail classes, so
## the shader adds brick, stone or concrete); window: glazing share of a floor;
## piers: punched-window bay width (0 = ribbon); mullions: curtain-wall
## spacing; setbacks: 1916-zoning wedding cake above the street wall.
const STYLES := [
	{"until": 1899, "walls": ["9a5a46", "7a4638"], "window": 0.5, "piers": 2.4, "cornice": 0.6, "walkup": true},
	{"until": 1915, "walls": ["d6cdbd", "c9b79a", "9a5a46"], "window": 0.52, "piers": 2.8, "cornice": 0.9, "walkup": true},
	{"until": 1939, "walls": ["c9b79a", "d6cdbd", "9a5a46"], "window": 0.52, "piers": 2.8, "cornice": 0.5, "walkup": true, "setbacks": true},
	{"until": 1959, "walls": ["b8b0a2", "9a5a46"], "window": 0.48, "piers": 3.0, "cornice": 0.0},
	{"until": 9999, "walls": ["4f5d66", "5d6a70"], "window": 0.72, "piers": 0.0, "cornice": 0.0, "mullions": 1.6},
]
## A pre-war building this short is a walk-up: fire escapes on its street
## faces, a water tower on the roof from 6 floors.
const WALKUP_FLOORS := Vector2i(4, 7)
const WATER_TOWER_FLOORS := Vector2i(6, 24)
## Street wall height and tier insets for setback towers.
const STREET_WALL := 40.0
const SETBACK_MIN_HEIGHT := 60.0
const SETBACK_INSETS := [[0.72, 3.0], [1.0, 6.0]]

## Hand-tuned from public reference photos and published heights.
## top: published height to the tip, which the crown asset is stretched to.
const LANDMARKS := {
	"bin1016278": {"name": "Flatiron Building", "wall": "d6cdbd", "rusticate": 4, "cornice": 1.8},
	"bin1016741": {"name": "Met Life Tower", "wall": "d6cdbd", "crown": "metlife_crown", "top": 213.4,
		"clock": {"at": 0.56, "radius": 4.0}, "cornice": 1.0},
	"bin1016880": {"name": "New York Life Building", "wall": "c9b79a", "crown": "nylife_crown", "top": 187.5,
		"tiers": [[55.0, 0.0], [100.0, 9.0]], "tower": 34.0, "cornice": 0.8},
	# The one-storey food kiosk inside the park, under an invented name.
	"bin1016740": {"name": "park kiosk", "wall": "3e5b4b", "shop": "Parkside Griddle", "cornice": 0.0},
}

## Ground floor by PLUTO land use: shops along street faces, and the lobby
## kind at the building's door (the importer's place on its nearest street).
const USES := {
	1: {"shops": false, "lobby": "home"}, 2: {"shops": false, "lobby": "home"}, 3: {"shops": false, "lobby": "home"},
	4: {"shops": true, "lobby": "home"}, 5: {"shops": true, "lobby": "office"}, 6: {"shops": true, "lobby": ""},
	8: {"shops": false, "lobby": "civic"},
}
## Fictional businesses: a surname or place word and a trade, chosen by land
## use. None is a real business at this address.
const TRADES := {
	4: ["Deli", "Cleaners", "Pharmacy", "Bakery", "Wine & Spirits", "Florist", "Hardware", "Laundromat", "Nails", "Cafe"],
	5: ["Bistro", "Coffee", "Optical", "Shoes", "Books", "Noodle Bar", "Tailors", "Savings Bank", "Electronics", "Trattoria"],
	6: ["Supply Co.", "Printing", "Lighting"],
}
const OWNERS := ["Halloran", "Petrakis", "Okafor", "Lindqvist", "Marchetti", "Varga", "Castellano", "Brennan",
	"Abernathy", "Kowalczyk", "Delacroix", "Nakamura", "Ferreira", "Oyelaran", "Szabo", "Whitcombe", "Iannucci",
	"Mendel", "Rourke", "Quintero", "Gramercy Row", "Twenty-Third", "Madison Corner", "Old Ladies' Mile"]
## Awning and sign-band colors (sRGB).
const AWNINGS := ["2f5a48", "7a2e2e", "22305a", "8a6a4a", "3e4246", "b5652b", "5c3a5e", "c2463a"]
const SHOP_WIDTH := 7.0
const LOBBY_WIDTH := 3.4
const FRONT_PROBES := [1.2, 2.5, 4.0, 6.0]
const GROUND_FLOOR := 4.4
const ROOF := "6e6c69"
const BASE := "4a4540"
const METAL := "3e4246"
const CANOPY := {"home": "22305a", "office": "3e4246", "civic": "8f897e"}

var material: ShaderMaterial
## Rows the builder batches: water towers on roofs.
var roof_decor := []
var _seed := 0
var _curbs: Array = []
var _lots: Array = []
var _footprints: Array = []


func _init(data: Dictionary, material_: ShaderMaterial, seed_: int) -> void:
	material = material_
	_seed = seed_
	for blk in data["blocks"]:
		_curbs.append(_bounded(blk["curb"]))
		for lot in blk["lots"]:
			_lots.append(_bounded(lot))
	for t in data["towers"]:
		_footprints.append(_bounded(t["footprint"]))


## [bounds, polygon], so point tests skip polygons whose box misses.
static func _bounded(poly: PackedVector2Array) -> Array:
	var box := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		box = box.expand(q)
	return [box, poly]


static func _hit(polys: Array, p: Vector2) -> bool:
	for e in polys:
		if (e[0] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, e[1]):
			return true
	return false


## True where the sidewalk is: inside a curb ring, outside every lot and
## building. A wall whose outside is sidewalk fronts the street.
func on_sidewalk(p: Vector2) -> bool:
	return _hit(_curbs, p) and not _hit(_lots, p) and not _hit(_footprints, p)


## True if the wall at mid facing n fronts a street: walking out from it
## reaches sidewalk before any other building. Footprints sit up to a few
## meters inside their lot line, so it probes out that far.
func fronts_street(mid: Vector2, n: Vector2) -> bool:
	for d in FRONT_PROBES:
		var p: Vector2 = mid + n * d
		if _hit(_footprints, p):
			return false
		if on_sidewalk(p):
			return true
	return false


## Street-fronting edges of a ring, grouped into straight runs (a facade
## traced in short segments is one shopfront): edge index -> {first, a, b, n}.
func street_runs(ring: PackedVector2Array, sign: float, all_fronts := false) -> Dictionary:
	var count := ring.size()
	var fronts := []
	for i in count:
		var a := ring[i]
		var b := ring[(i + 1) % count]
		var n := Vector2(b.y - a.y, a.x - b.x).normalized() * sign
		fronts.append(a.distance_to(b) > 0.5 and (all_fronts or fronts_street((a + b) / 2, n)))
	var start := 0
	while start < count and fronts[start] and fronts[(start - 1 + count) % count] and _collinear(ring, (start - 1 + count) % count, start):
		start += 1
	var out := {}
	var run := []
	for k in count + 1:
		var i := (start + k) % count
		var joins: bool = k < count and fronts[i] and not run.is_empty() and _collinear(ring, run[0], i)
		if not joins and not run.is_empty():
			var a := ring[run[0]]
			var b := ring[(run[-1] + 1) % count]
			if a.distance_to(b) > 2.5:
				var n := Vector2(b.y - a.y, a.x - b.x).normalized() * sign
				for j in run.size():
					out[run[j]] = {"first": j == 0, "a": a, "b": b, "n": n}
			run = []
		if k < count and fronts[i] and (run.is_empty() or joins):
			run.append(i)
	return out


## True if edge j runs on in edge i's direction (within 12 degrees).
static func _collinear(ring: PackedVector2Array, i: int, j: int) -> bool:
	var n := ring.size()
	var di := (ring[(i + 1) % n] - ring[i]).normalized()
	var dj := (ring[(j + 1) % n] - ring[j]).normalized()
	return di.dot(dj) > 0.978


static func style_of(t: Dictionary) -> Dictionary:
	var year: int = t["year"] if t["year"] > 0 else 1925
	return STYLES.filter(func(s): return year <= s["until"])[0]


static func walkup(t: Dictionary) -> bool:
	return style_of(t).get("walkup", false) and t["floors"] >= WALKUP_FLOORS.x and t["floors"] <= WALKUP_FLOORS.y and t["landuse"] in [2, 3, 4]


static func shop_name(t: Dictionary, k: int) -> String:
	var trades: Array = TRADES.get(t["landuse"], TRADES[5])
	var owner := absi(hash("%s/%d/owner" % [t["id"], k]))
	var trade := absi(hash("%s/%d/trade" % [t["id"], k]))
	return "%s %s" % [OWNERS[owner % OWNERS.size()], trades[trade % trades.size()]]


## The building's tiers: [ring, y0, y1] from the ground up.
func tiers(t: Dictionary) -> Array:
	var ring: PackedVector2Array = t["footprint"]
	var h: float = t["height"]
	var lm: Dictionary = LANDMARKS.get(t["id"], {})
	var steps := []
	if lm.has("tiers"):
		for s in lm["tiers"]:
			steps.append([minf(s[0], h), s[1]])
	elif style_of(t).get("setbacks", false) and h > SETBACK_MIN_HEIGHT:
		steps.append([STREET_WALL, 0.0])
		for s in SETBACK_INSETS:
			steps.append([h * s[0], s[1]])
	else:
		steps.append([h, 0.0])
	var out := []
	var y0 := 0.0
	for s in steps:
		var r := _inset(ring, s[1])
		if r.size() < 3 or s[0] <= y0 + 0.5:
			continue
		out.append([r, y0, s[0]])
		y0 = s[0]
	if lm.has("tower") and y0 < h:
		var c := NycBuilder.centroid(ring)
		var half: float = lm["tower"] / 2.0
		out.append([PackedVector2Array([c + Vector2(-half, -half), c + Vector2(half, -half), c + Vector2(half, half), c + Vector2(-half, half)]), y0, h])
	elif y0 < h - 0.5:
		out[-1][2] = h
	return out


static func _inset(ring: PackedVector2Array, by: float) -> PackedVector2Array:
	if by <= 0.0:
		return ring
	var best := PackedVector2Array()
	for p: PackedVector2Array in Geometry2D.offset_polygon(ring, -by, Geometry2D.JOIN_MITER):
		if absf(area(p)) > absf(area(best)):
			best = p
	return best if absf(area(best)) > 60.0 else PackedVector2Array()


static func area(r: PackedVector2Array) -> float:
	var a := 0.0
	for i in r.size():
		a += r[i].cross(r[(i + 1) % r.size()])
	return a / 2.0


func build(nav: Node3D, t: Dictionary, door: Variant) -> StaticBody3D:
	var lm: Dictionary = LANDMARKS.get(t["id"], {})
	var style := style_of(t)
	var pick := absi(hash(t["id"]) ^ _seed)
	var wall_hex: String = lm.get("wall", style["walls"][pick % style["walls"].size()])
	var c := {
		"wall": NycBuilder._lin(wall_hex, 0.85),
		"glass": NycBuilder._lin(Materials.WINDOW_COLOR, 0.12),
		"base": NycBuilder._lin(BASE, 0.9),
		"metal": NycBuilder._lin(METAL, 0.5),
		"roof": NycBuilder._lin(ROOF, 0.9),
	}
	var h: float = t["height"]
	var floors: int = t["floors"] if t["floors"] > 0 else maxi(1, roundi(h / 3.8))
	var ground := minf(GROUND_FLOOR, h)
	var floor_h := maxf((h - ground) / maxi(floors - 1, 1), 2.4)
	var st := NycBuilder._st()
	var faces := PackedVector3Array()
	var body := StaticBody3D.new()
	body.name = t["id"]
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.add_to_group("occluder")
	body.set_meta("height", h)
	var use: Dictionary = {"shops": true, "lobby": ""} if lm.has("shop") else USES.get(t["landuse"], {"shops": false, "lobby": ""})
	var shops := 0
	var along := 0.0
	var all_tiers := tiers(t)
	for ti in all_tiers.size():
		var tier: Array = all_tiers[ti]
		var ring: PackedVector2Array = tier[0]
		var y0: float = tier[1]
		var y1: float = tier[2]
		var sign := NycBuilder._winding(ring)
		var runs := street_runs(ring, sign, lm.has("shop")) if ti == 0 else {}
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var edge := b - a
			var len_ := edge.length()
			var n := Vector2(edge.y, -edge.x).normalized() * sign
			var street := runs.has(i)
			var from := y0
			if ti == 0 and h > 3.6:
				if street:
					var run: Dictionary = runs[i]
					if run["first"]:
						shops += _ground_floor(st, body, t, run["a"], run["b"], run["n"], ground, c, use, door, shops)
				else:
					NycBuilder._quad(st, a, b, 0.0, 0.6, n, c["base"])
					NycBuilder._quad(st, a, b, 0.6, ground, n, c["wall"])
				from = ground
				if lm.has("rusticate"):
					_rusticate(st, a, b, n, ground, ground + floor_h * (lm["rusticate"] - 1), c)
			_windows(st, a, b, n, from, y1, ground, floor_h, style, c, along)
			var cornice: float = lm.get("cornice", style["cornice"])
			if cornice > 0.0 and y1 > 8.0:
				_cornice(st, a, b, n, y1, cornice, c["wall"])
			if street and walkup(t) and len_ > 7.0:
				body.set_meta("fire_escapes", body.get_meta("fire_escapes", 0) + 1)
				_fire_escape(st, (a + b) / 2, edge / len_, n, ground, floor_h, floors, c["metal"])
			faces.append_array(NycBuilder._wall_faces(a, b, y0, y1, n))
			along += len_
		var roof_faces := NycBuilder._polygon(st, ring, y1, c["roof"])
		faces.append_array(roof_faces)
	var top: Array = all_tiers[-1]
	if lm.has("clock"):
		body.set_meta("clocks", _clocks(st, all_tiers[0][0], h * lm["clock"]["at"], lm["clock"]["radius"]))
	elif lm.is_empty():
		_roof_kit(st, t, top[0], top[2], floors, c)
	var mi := MeshInstance3D.new()
	mi.name = "Facade"
	st.set_material(material)
	mi.mesh = st.commit()
	mi.set_instance_shader_parameter("window_seed", (pick % 9973) + 1)
	mi.set_instance_shader_parameter("window_grid", Vector4(ground, floor_h, style["piers"] if style["piers"] > 0.0 else 2.6, -1.0))
	mi.set_instance_shader_parameter("fade_gate", 0.0)
	body.add_child(mi)
	if lm.has("crown"):
		_crown(body, lm, top[0], top[2])
	var cs := CollisionShape3D.new()
	cs.name = "Collision"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	body.set_meta("shops", shops)
	nav.add_child(body)
	return body


## Window bands from `from` to `to`; each band's UV is (meters along the
## perimeter, floor) so the palette shader lights panes per bay at night.
func _windows(st: SurfaceTool, a: Vector2, b: Vector2, n: Vector2, from: float, to: float, ground: float, floor_h: float, style: Dictionary, c: Dictionary, along: float) -> void:
	var len_ := a.distance_to(b)
	var wall: Color = c["wall"]
	var y := ground + floor_h * maxf(floorf((from - ground) / floor_h), 0.0)
	var wall_from := from
	if len_ > 1.2:
		while y < to - 0.05:
			var top := minf(y + floor_h, to)
			if top - y > 2.0 and y >= from - 0.01:
				var margin: float = (top - y) * (1.0 - style["window"]) * 0.5
				NycBuilder._quad(st, a, b, wall_from, y + margin, n, wall)
				var fl := floorf((y - ground) / floor_h)
				NycBuilder._quad(st, a, b, y + margin, top - margin, n, c["glass"], Vector2(along, fl), Vector2(along + len_, fl))
				wall_from = top - margin
			y = top
	NycBuilder._quad(st, a, b, wall_from, to, n, wall)
	var d := (b - a) / maxf(len_, 0.001)
	if style["piers"] > 0.0 and to > from + 1.0 and len_ > style["piers"]:
		var bays := int(len_ / style["piers"])
		for k in range(1, bays):
			var p := a + (b - a) * (float(k) / bays)
			NycBuilder._quad(st, p - d * 0.45 + n * 0.12, p + d * 0.45 + n * 0.12, from, to - 0.2, n, wall)
	elif style.has("mullions") and len_ > style["mullions"]:
		var bays := int(len_ / style["mullions"])
		var mullion := NycBuilder._lin("9aa0a4", 0.4)
		for k in range(1, bays):
			var p := a + (b - a) * (float(k) / bays)
			NycBuilder._quad(st, p - d * 0.06 + n * 0.08, p + d * 0.06 + n * 0.08, from, to, n, mullion)


func _cornice(st: SurfaceTool, a: Vector2, b: Vector2, n: Vector2, y: float, depth: float, col: Color) -> void:
	var d := (b - a).normalized() * depth
	var a2 := a + n * depth - d
	var b2 := b + n * depth + d
	NycBuilder._quad(st, a2, b2, y - 0.9 - depth * 0.4, y - 0.15, n, col)
	NycBuilder._flat(st, [Vector3(a.x, y - 0.15, a.y), Vector3(b.x, y - 0.15, b.y), Vector3(b2.x, y - 0.15, b2.y), Vector3(a2.x, y - 0.15, a2.y)], Vector3.UP, col)


## Rusticated base: alternating proud and recessed stone courses.
func _rusticate(st: SurfaceTool, a: Vector2, b: Vector2, n: Vector2, y0: float, y1: float, c: Dictionary) -> void:
	var y := y0
	var groove := NycBuilder._lin("a89f8f", 0.9)
	while y < y1:
		NycBuilder._quad(st, a + n * 0.14, b + n * 0.14, y, y + 0.08, n, groove)
		y += 0.9


## A street face's ground floor: shop bays under awnings with signs, and the
## lobby where the importer put the building's door. Returns shops made.
func _ground_floor(st: SurfaceTool, body: Node3D, t: Dictionary, a: Vector2, b: Vector2, n: Vector2, ground: float, c: Dictionary, use: Dictionary, door: Variant, first: int) -> int:
	var lm: Dictionary = LANDMARKS.get(t["id"], {})
	var len_ := a.distance_to(b)
	var d := (b - a) / len_
	var spans := [[0.0, len_]]
	var lobby: String = use["lobby"]
	if door != null and lobby != "" and Geometry2D.get_closest_point_to_segment(door, a, b).distance_to(door) < 1.5:
		# Shops keep the rest of the frontage; the lobby takes a door bay.
		var lw := minf(LOBBY_WIDTH if use["shops"] else SHOP_WIDTH, len_)
		var at := clampf((door - a).dot(d) - lw / 2, 0.0, len_ - lw)
		# On a narrow front the door bay moves to the nearer end so a shop fits.
		if use["shops"] and len_ < 2.0 * SHOP_WIDTH:
			at = 0.0 if at < (len_ - lw) / 2 else len_ - lw
		_lobby(st, body, t, a + d * at, a + d * (at + lw), n, ground, c, lobby)
		spans = [[0.0, at], [at + lw, len_]]
	var made := 0
	for span in spans:
		var span_len: float = span[1] - span[0]
		if span_len < 0.05:
			continue
		var units := maxi(1, roundi(span_len / SHOP_WIDTH))
		var w := span_len / units
		for k in units:
			var u0: Vector2 = a + d * (span[0] + w * k)
			var u1 := u0 + d * w
			if use["shops"] and w > 3.0 and (lm.has("shop") or fronts_street((u0 + u1) / 2, n)):
				_shop(st, body, lm.get("shop", shop_name(t, first + made)), u0, u1, n, ground, c, absi(hash(t["id"]) + first + made))
				made += 1
			else:
				var mid := (u0 + u1) / 2
				NycBuilder._quad(st, u0, u1, 0.0, 0.6, n, c["base"])
				NycBuilder._quad(st, u0, u1, 0.6, ground, n, c["wall"])
				if w > 2.4:
					NycBuilder._quad(st, mid - d * 0.8 + n * 0.02, mid + d * 0.8 + n * 0.02, 1.0, 2.6, n, c["glass"], Vector2(0, -1), Vector2(1, -1))
	return made


func _shop(st: SurfaceTool, body: Node3D, name_: String, u0: Vector2, u1: Vector2, n: Vector2, ground: float, c: Dictionary, h: int) -> void:
	var d := (u1 - u0).normalized()
	var w := u0.distance_to(u1)
	var awning := NycBuilder._lin(AWNINGS[h % AWNINGS.size()], 0.8)
	var band := NycBuilder._lin(AWNINGS[(h / 7) % AWNINGS.size()], 0.6)
	var door_at := u0 + d * (0.6 if h % 2 == 0 else w - 1.7)
	NycBuilder._quad(st, u0, u1, 0.0, 0.5, n, c["base"])
	NycBuilder._quad(st, u0, door_at, 0.5, 2.9, n, c["glass"], Vector2(0, -1), Vector2(1, -1))
	NycBuilder._quad(st, door_at, door_at + d * 1.1, 0.0, 2.6, n, NycBuilder._lin("25272a", 0.5))
	NycBuilder._quad(st, door_at + d * 1.1, u1, 0.5, 2.9, n, c["glass"], Vector2(0, -1), Vector2(1, -1))
	NycBuilder._quad(st, u0, u1, 2.9, 3.05, n, c["metal"])
	NycBuilder._quad(st, u0 + n * 0.05, u1 + n * 0.05, 3.05, 3.85, n, band)
	NycBuilder._quad(st, u0, u1, 3.85, ground, n, c["wall"])
	NycBuilder._quad(st, u0 + n * 0.1, u0 + n * 0.1 + d * 0.3, 0.0, ground, n, c["wall"])
	# Awning: a sloped canvas from the sign band out over the sidewalk and a
	# valance hanging from its edge.
	var out := 1.3
	var p := [Vector3(u0.x, 2.95, u0.y), Vector3(u1.x, 2.95, u1.y),
		Vector3(u1.x + n.x * out, 2.45, u1.y + n.y * out), Vector3(u0.x + n.x * out, 2.45, u0.y + n.y * out)]
	NycBuilder._flat(st, p, Vector3(n.x, 2.6, n.y).normalized(), awning)
	NycBuilder._quad(st, u0 + n * out, u1 + n * out, 2.2, 2.45, n, awning)
	var label := Label3D.new()
	label.name = "Sign"
	label.text = name_.to_upper()
	label.font_size = 48
	label.outline_size = 0
	label.pixel_size = minf(0.011, (w - 0.8) / maxf(name_.length() * 34.0, 1.0))
	label.modulate = Color(0.97, 0.94, 0.86)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.double_sided = false
	var mid := (u0 + u1) / 2 + n * 0.08
	label.position = Vector3(mid.x, 3.45, mid.y)
	label.rotation.y = atan2(n.x, n.y)
	label.set_meta("shop", name_)
	body.add_child(label)


func _lobby(st: SurfaceTool, body: Node3D, t: Dictionary, u0: Vector2, u1: Vector2, n: Vector2, ground: float, c: Dictionary, kind: String) -> void:
	var d := (u1 - u0).normalized()
	var mid := (u0 + u1) / 2
	var stone := NycBuilder._lin("d6cdbd" if kind != "office" else "8f897e", 0.7)
	var canopy := NycBuilder._lin(CANOPY[kind], 0.7)
	NycBuilder._quad(st, u0, u1, 0.0, ground, n, stone)
	var half := 1.0 if kind == "home" else 1.8
	var glass_top := 2.8 if kind == "home" else ground - 0.4
	NycBuilder._quad(st, mid - d * half + n * 0.03, mid + d * half + n * 0.03, 0.0, glass_top, n, c["glass"], Vector2(0, -1), Vector2(1, -1))
	NycBuilder._quad(st, mid - d * (half + 0.25) + n * 0.06, mid - d * half + n * 0.06, 0.0, glass_top + 0.3, n, c["metal"])
	NycBuilder._quad(st, mid + d * half + n * 0.06, mid + d * (half + 0.25) + n * 0.06, 0.0, glass_top + 0.3, n, c["metal"])
	# Residential canopies run to the curb on posts; office and civic ones are
	# short flat slabs.
	var out := 3.2 if kind == "home" else 1.4
	var y := glass_top + 0.35
	var cw := half + 0.4
	var corners := [mid - d * cw, mid + d * cw, mid + d * cw + n * out, mid - d * cw + n * out]
	NycBuilder._flat(st, corners.map(func(p): return Vector3(p.x, y + 0.2, p.y)), Vector3.UP, canopy)
	NycBuilder._quad(st, corners[3], corners[2], y, y + 0.2, n, canopy)
	NycBuilder._quad(st, corners[0], corners[3], y, y + 0.2, -d, canopy)
	NycBuilder._quad(st, corners[2], corners[1], y, y + 0.2, d, canopy)
	if kind == "home":
		for p in [corners[2] - d * 0.1, corners[3] + d * 0.1]:
			NycBuilder._quad(st, p - d * 0.05, p + d * 0.05, 0.0, y, n, c["metal"])
	if t["name"] != "" and kind != "office":
		var label := Label3D.new()
		label.name = "LobbySign"
		label.text = t["name"].to_upper()
		label.font_size = 40
		label.outline_size = 0
		label.pixel_size = minf(0.008, cw * 2.0 / maxf(t["name"].length() * 26.0, 1.0))
		label.modulate = Color(0.95, 0.9, 0.7)
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var p := mid + n * (out + 0.02)
		label.position = Vector3(p.x, y + 0.1, p.y)
		label.rotation.y = atan2(n.x, n.y)
		body.add_child(label)
	body.set_meta("lobby", kind)


func _fire_escape(st: SurfaceTool, mid: Vector2, d: Vector2, n: Vector2, ground: float, floor_h: float, floors: int, col: Color) -> void:
	var half := 1.7
	for k in range(1, floors):
		var y := ground + (k - 1) * floor_h
		var p0 := mid - d * half
		var p1 := mid + d * half
		NycBuilder._flat(st, [Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p1.x + n.x, y, p1.y + n.y), Vector3(p0.x + n.x, y, p0.y + n.y)], Vector3.UP, col)
		var rail_lo := y + 0.85
		NycBuilder._quad(st, p0 + n, p1 + n, rail_lo, rail_lo + 0.07, n, col)
		for s in 7:
			var q := p0 + n + d * (s * half * 2.0 / 6.0)
			NycBuilder._quad(st, q - d * 0.025, q + d * 0.025, y, rail_lo, n, col)
		if k < floors - 1:
			var l0 := mid - d * 1.2 + n * 0.55
			var l1 := mid + d * 0.9 + n * 0.55
			NycBuilder._flat(st, [Vector3(l0.x, y, l0.y), Vector3(l0.x - n.x * 0.3, y, l0.y - n.y * 0.3),
				Vector3(l1.x - n.x * 0.3, y + floor_h, l1.y - n.y * 0.3), Vector3(l1.x, y + floor_h, l1.y)], Vector3(n.x, 0.3, n.y).normalized(), col)


## Elevator bulkhead and, on pre-war mid-rises, a water tower.
func _roof_kit(st: SurfaceTool, t: Dictionary, ring: PackedVector2Array, y: float, floors: int, c: Dictionary) -> void:
	var center := NycBuilder.centroid(ring)
	var h := absi(hash(t["id"]))
	if floors >= 6:
		var at := center + Vector2((h % 5) - 2.0, ((h / 5) % 5) - 2.0)
		var size := Vector3(4.5, 3.4, 3.6)
		if _fits(ring, at, maxf(size.x, size.z) * 0.6):
			NycBuilder._box(st, Vector3(at.x, y, at.y), size, c["wall"], c["roof"])
	var year: int = t["year"]
	if year > 0 and year < 1940 and floors >= WATER_TOWER_FLOORS.x and floors <= WATER_TOWER_FLOORS.y and h % 5 < 3:
		var at := center + Vector2(-4.0 if h % 2 == 0 else 4.0, 3.0)
		if not _fits(ring, at, 2.6):
			at = center
		if _fits(ring, at, 2.6):
			roof_decor.append({"kind": "water_tower", "pos": Vector3(at.x, y, at.y), "rot": float(h % 628) / 100.0})


static func _fits(ring: PackedVector2Array, p: Vector2, r: float) -> bool:
	for k in 8:
		if not Geometry2D.is_point_in_polygon(p + Vector2.from_angle(k * TAU / 8) * r, ring):
			return false
	return true


## Four clock faces centered on the footprint's long sides at height y.
func _clocks(st: SurfaceTool, ring: PackedVector2Array, y: float, r: float) -> int:
	var made := 0
	var face := NycBuilder._lin("ece8de", 0.5)
	var hands := NycBuilder._lin("25272a", 0.5)
	var gold := NycBuilder._lin("e0b44a", 0.35)
	var sign := NycBuilder._winding(ring)
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if a.distance_to(b) < r * 2.5:
			continue
		var n := Vector2(b.y - a.y, a.x - b.x).normalized() * sign
		var d := (b - a).normalized()
		var m := (a + b) / 2 + n * 0.2
		var nn := Vector3(n.x, 0, n.y)
		var center := Vector3(m.x, y, m.y)
		var dd := Vector3(d.x, 0, d.y)
		for k in 24:
			var a0 := TAU * k / 24.0
			var a1 := TAU * (k + 1) / 24.0
			var ring_r := r + 0.35
			NycBuilder._tri(st, center, center + (dd * cos(a0) + Vector3.UP * sin(a0)) * ring_r, center + (dd * cos(a1) + Vector3.UP * sin(a1)) * ring_r, nn, gold)
			NycBuilder._tri(st, center + nn * 0.05, center + nn * 0.05 + (dd * cos(a0) + Vector3.UP * sin(a0)) * r, center + nn * 0.05 + (dd * cos(a1) + Vector3.UP * sin(a1)) * r, nn, face)
		var c2 := center + nn * 0.1
		NycBuilder._flat(st, [c2 - dd * 0.15, c2 + dd * 0.15, c2 + dd * 0.15 + Vector3.UP * r * 0.8, c2 - dd * 0.15 + Vector3.UP * r * 0.8], nn, hands)
		NycBuilder._flat(st, [c2 - Vector3.UP * 0.15, c2 + Vector3.UP * 0.15, c2 + Vector3.UP * 0.15 + dd * r * 0.55, c2 - Vector3.UP * 0.15 + dd * r * 0.55], nn, hands)
		made += 1
	return made


## The landmark's crown asset, stretched over the top tier's bounds and up
## to the published tip height.
func _crown(body: StaticBody3D, lm: Dictionary, ring: PackedVector2Array, y: float) -> void:
	var node := WorldBuilder.glb(lm["crown"])
	var meta: Dictionary = AssetMeta.get_asset(lm["crown"])
	var base: float = meta.get("base", 24.0)
	var height: float = meta.get("height", 30.0)
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	node.name = "Crown"
	node.position = Vector3(box.get_center().x, y, box.get_center().y)
	node.scale = Vector3(box.size.x / base, (lm["top"] - y) / height, box.size.y / base)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = material
		mi.set_instance_shader_parameter("fade_gate", 0.0)
	body.add_child(node)
