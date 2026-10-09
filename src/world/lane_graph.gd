class_name LaneGraph
extends RefCounted
## Directed lane graph built from level data. Nodes carry a position and a
## travel direction; an edge with a radius is a 90-degree turn whose arc is
## filleted into the corner where the two lane lines meet. Each edge becomes
## a polyline that drivers follow by arc length.

const ARC_STEPS := 8

## id -> {pos, dir, entry, exit, junction}
var nodes := {}
## [{key, from, to, points, cum, length, radius, junction}]
var edges: Array[Dictionary] = []
var entries: Array[String] = []
var _out := {}
var _by_key := {}


func _init(data: Dictionary) -> void:
	for id in data["nodes"]:
		var n: Dictionary = data["nodes"][id]
		nodes[id] = {"pos": n["pos"], "dir": (n["dir"] as Vector3).normalized(), "exit": n.get("exit", false), "junction": n.get("junction", "")}
		_out[id] = []
		if n.get("entry", false):
			entries.append(id)
	for e in data["edges"]:
		var a: Dictionary = nodes[e["from"]]
		var b: Dictionary = nodes[e["to"]]
		var radius: float = e.get("radius", 0.0)
		var pts := PackedVector3Array([a["pos"]])
		if radius > 0.0:
			pts.append_array(_fillet(a["pos"], a["dir"], b["pos"], b["dir"], radius))
		pts.append(b["pos"])
		var cum := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
		var key := "%s>%s" % [e["from"], e["to"]]
		_by_key[key] = edges.size()
		_out[e["from"]].append(edges.size())
		edges.append({"key": key, "from": e["from"], "to": e["to"], "points": pts, "cum": cum, "length": cum[-1],
			"radius": radius, "junction": a["junction"]})


## Tangent points and arc samples between lane line A (through a, heading da)
## and lane line B (through b, heading db), which meet at a right angle.
static func _fillet(a: Vector3, da: Vector3, b: Vector3, db: Vector3, r: float) -> PackedVector3Array:
	var t := ((b.x - a.x) * db.z - (b.z - a.z) * db.x) / (da.x * db.z - da.z * db.x)
	var corner := a + da * t
	var t0 := corner - da * r
	var center := t0 + db * r
	var v0 := t0 - center
	var sweep := v0.signed_angle_to(corner + db * r - center, Vector3.UP)
	var out := PackedVector3Array()
	for i in ARC_STEPS + 1:
		out.append(center + v0.rotated(Vector3.UP, sweep * i / ARC_STEPS))
	return out


func edge_index(key: String) -> int:
	return _by_key.get(key, -1)


func out_edges(node_id: String) -> Array:
	return _out[node_id]


func length(e: int) -> float:
	return edges[e]["length"]


func point_at(e: int, s: float) -> Vector3:
	var i := _segment(e, s)
	var ed := edges[e]
	var p0: Vector3 = ed["points"][i]
	var p1: Vector3 = ed["points"][i + 1]
	var seg: float = ed["cum"][i + 1] - ed["cum"][i]
	return p0.lerp(p1, clampf((s - ed["cum"][i]) / maxf(seg, 0.001), 0.0, 1.0))


func dir_at(e: int, s: float) -> Vector3:
	var i := _segment(e, s)
	return (edges[e]["points"][i + 1] - edges[e]["points"][i]).normalized()


## Arc length of the point on edge e nearest to pos (ignoring height).
func project(e: int, pos: Vector3) -> float:
	var ed := edges[e]
	var pts: PackedVector3Array = ed["points"]
	var best := INF
	var best_s := 0.0
	var p := Vector2(pos.x, pos.z)
	for i in pts.size() - 1:
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		var ab := b - a
		var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_squared_to(a + ab * u)
		if d < best:
			best = d
			best_s = ed["cum"][i] + u * ab.length()
	return best_s


func _segment(e: int, s: float) -> int:
	var cum: PackedFloat32Array = edges[e]["cum"]
	var i := cum.bsearch(s, true) - 1
	return clampi(i, 0, cum.size() - 2)
