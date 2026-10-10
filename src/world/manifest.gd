class_name Manifest
extends Node3D
## Makes store objects visible. Every object with a category that has a look
## and a container with a world node gets a Thing at that node, labelled with
## its name and price. It follows Events.world_changed; it never writes the
## store.

## Things in one container sit on a ring this far apart.
const SPACING := 1.2

var view: Store
var _things: Dictionary = {}         ## eid -> Thing


func _ready() -> void:
	Events.world_changed.connect(_on_world_changed)


func thing_of(e: int) -> Thing:
	return _things.get(e)


func sync_all() -> void:
	for e in view.with_c(&"cat"):
		_sync(e)


func _on_world_changed(deltas: Array) -> void:
	var touched := {}
	for d: IR.Delta in deltas:
		touched[d.e] = true
		if d.kind == IR.Delta.Kind.MOVE:
			for row in [d.before, d.after]:
				if row is Dictionary and row.has("in"):
					for e in view.contents(row["in"]):
						touched[e] = true
	for e in touched:
		_sync(e)


func _sync(e: int) -> void:
	var at := _anchor(e)
	var look := _look(e)
	var t: Thing = _things.get(e)
	if at == null or look == &"":
		if t:
			_things.erase(e)
			t.queue_free()
		return
	if t == null or t.look != look:
		if t:
			t.queue_free()
		t = Thing.new()
		t.setup(e, look)
		add_child(t)
		_things[e] = t
	var container: int = view.get_c(e, &"at")["in"]
	var siblings := Array(view.contents(container)).filter(func(s): return _look(s) != &"")
	var i := siblings.find(e)
	t.global_position = at.global_position + (Vector3.ZERO if i <= 0 else Vector3(SPACING, 0, 0).rotated(Vector3.UP, i * 2.4))
	t.set_label(_label(e))


## The world node of the container, or null when the object is carried or
## the container has no node.
func _anchor(e: int) -> Node3D:
	if not view.has_c(e, &"at"):
		return null
	var node := view.node_of(view.get_c(e, &"at")["in"]) as Node3D
	if node == null or node is Humanoid:
		return null
	return node


func _look(e: int) -> StringName:
	if not view.has_c(e, &"cat"):
		return &""
	return Ontology.CATEGORIES.get(view.get_c(e, &"cat")["is"], {}).get("mesh", &"")


func _label(e: int) -> String:
	var text: String = view.get_c(e, &"name").get("text", "") if view.has_c(e, &"name") else ""
	if view.has_c(e, &"offer"):
		text += " $%d" % view.get_c(e, &"offer")["price"]
	return text.strip_edges()
