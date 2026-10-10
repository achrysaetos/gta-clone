class_name Crowd
## A spatial hash of every humanoid, rebuilt at most once per physics frame on
## first use. Replaces whole-group scans for "who is near me" (separation,
## gossip), which were O(N) per body and so O(N^2) per frame.

const CELL := 2.0
## Bodies that move after the grid was built this frame stay within this of
## their binned position.
const SLACK := 0.5

static var _frame := -1
static var _tree: SceneTree
static var _cells: Dictionary = {}     ## Vector2i -> Array[Humanoid]


## Humanoids whose binned cell lies within `radius` of pos on the ground
## plane. A superset: callers still test their exact distance.
static func near(tree: SceneTree, pos: Vector3, radius: float) -> Array:
	var frame := Engine.get_physics_frames()
	if frame != _frame or tree != _tree:
		_rebuild(tree)
		_frame = frame
		_tree = tree
	var r := radius + SLACK
	var lo := _cell(pos - Vector3(r, 0, r))
	var hi := _cell(pos + Vector3(r, 0, r))
	var out := []
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for h in _cells.get(Vector2i(x, y), []):
				if is_instance_valid(h):
					out.append(h)
	return out


static func _rebuild(tree: SceneTree) -> void:
	_cells.clear()
	for h in tree.get_nodes_in_group("humanoid"):
		var c := _cell(h.global_position)
		if not _cells.has(c):
			_cells[c] = []
		_cells[c].append(h)


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))
