class_name Manifest
extends Node3D
## Makes store objects visible. Every made object whose category has a look
## and that stands in the world (not carried by a person) gets a Thing at its
## store position, labelled with its name and price. Seeded objects stand for
## things the level already shows. It follows Events.world_changed and never
## writes the store.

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
	var look := _look(e)
	var t: Thing = _things.get(e)
	var container: int = view.get_c(e, &"at").get("in", -1)
	var pos := view.pos_of(e)
	if look == &"" or not pos.is_finite() or view.kind_of(container) == &"person" or not view.origin_of(e).begins_with("made:") \
			or view.state_of(e) == &"retired":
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
	var siblings := Array(view.contents(container)).filter(func(s): return _things.has(s) or s == e)
	var i := siblings.find(e)
	t.global_position = pos + (Vector3.ZERO if i <= 0 else Vector3(SPACING, 0, 0).rotated(Vector3.UP, i * 2.4))
	t.set_label(_label(e))


func _look(e: int) -> StringName:
	if not view.has_c(e, &"cat"):
		return &""
	return Ontology.CATEGORIES.get(view.get_c(e, &"cat")["is"], {}).get("mesh", &"")


func _label(e: int) -> String:
	var text := view.label(e)
	if view.has_c(e, &"offer"):
		text += " $%d" % view.get_c(e, &"offer")["price"]
	return text
