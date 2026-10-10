class_name WorldKit
extends RefCounted
## Track W test helpers. FixtureStore is a Store whose reads work over rows a
## test writes directly, so agency and manifest code can be driven before the
## kernel's Store is live. It never stands in for Interp: tests that need runs
## use the real one.


class FixtureStore:
	extends Store
	var nodes: Dictionary = {}       ## eid -> Node

	func put(e: int, comp: StringName, row: Dictionary) -> void:
		if not cols.has(comp):
			cols[comp] = {}
		var old: Dictionary = cols[comp].get(e, {})
		cols[comp][e] = row
		if comp == &"at":
			if old.has("in"):
				_contents[old["in"]].erase(e)
			if not _contents.has(row["in"]):
				_contents[row["in"]] = []
			_contents[row["in"]].append(e)
		_next_eid = maxi(_next_eid, e + 1)

	func get_c(e: int, comp: StringName) -> Dictionary:
		return cols.get(comp, {}).get(e, {})

	func has_c(e: int, comp: StringName) -> bool:
		return cols.get(comp, {}).has(e)

	func with_c(comp: StringName) -> Dictionary:
		return cols.get(comp, {})

	func contents(container: int) -> PackedInt64Array:
		return PackedInt64Array(_contents.get(container, []))

	func node_of(e: int) -> Node:
		return nodes.get(e)


## A delta as the kernel would journal it.
static func delta(kind: IR.Delta.Kind, e: int, comp: StringName, before: Variant = null, after: Variant = null) -> IR.Delta:
	var d := IR.Delta.new()
	d.kind = kind
	d.e = e
	d.comp = comp
	d.before = before
	d.after = after
	return d
