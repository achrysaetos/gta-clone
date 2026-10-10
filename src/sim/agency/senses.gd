class_name Senses
extends Node
## Per-mind cursors into the store journal. Each frame 1/12 of minds look,
## phased by eid: deltas in the 9 cells around the mind, plus what is in a
## place on entering it. Senses never writes the store.

const SLICES := 12
## Delta kind -> the stimulus a mind feels; anything else it merely saw.
const STIMULUS := {
	IR.Delta.Kind.MOVE: &"new_thing_here", IR.Delta.Kind.KNOW: &"learned", IR.Delta.Kind.OWN: &"received",
	IR.Delta.Kind.SAID: &"asked", IR.Delta.Kind.DEED: &"saw_act",
}

var view: Store
var _cursor: Dictionary = {}      ## mind -> journal seq read up to
var _in_place: Dictionary = {}    ## mind -> place eid it stood in at its last look
var _places: Array = []           ## [place eid, position]


func look(mind: int) -> Array[IR.Stimulus]:
	var out: Array[IR.Stimulus] = []
	for d in sense(mind):
		var s := IR.Stimulus.new()
		s.kind = STIMULUS.get(d.kind, &"saw_act")
		s.subject = d.e
		s.other = d.by
		s.salience = 1.0 if d.e == mind else 0.5
		out.append(s)
	return out


## The deltas this mind perceived since it last looked, oldest first. Its own
## learning (KNOW on itself) is always perceived; other deltas only within the
## 9 cells around it. Entering a place adds a MOVE for each thing in it, with
## `by` -1 (it did not see who put it there); rules skip what the mind already
## took in, so nothing here needs saving.
func sense(mind: int) -> Array[IR.Delta]:
	var out: Array[IR.Delta] = []
	var here := view.pos_of(mind)
	if not here.is_finite():
		return out
	var cell := Store.cell_of(here)
	var from: int = _cursor.get(mind, view.journal_seq)
	for d in view.journal_since(from):
		if d.kind == IR.Delta.Kind.KNOW:
			if d.e == mind:
				out.append(d)
		elif d.by != mind and absi(d.cell.x - cell.x) <= 1 and absi(d.cell.y - cell.y) <= 1:
			out.append(d)
	_cursor[mind] = view.journal_seq
	var place := _place_of(mind)
	if place != _in_place.get(mind, -1):
		_in_place[mind] = place
		if place >= 0:
			out.append_array(_arrivals(place))
	return out


## The place a body stands in, by Store.within's radius rule. Places do not
## move, so their positions are read once.
func _place_of(mind: int) -> int:
	if _places.is_empty():
		for p in view.with_c(&"place"):
			_places.append([p, view.pos_of(p)])
	var at := view.pos_of(mind)
	for row in _places:
		var d: Vector3 = row[1] - at
		if Vector2(d.x, d.z).length_squared() <= Store.PLACE_RADIUS * Store.PLACE_RADIUS:
			return row[0]
	return -1


func _arrivals(place: int) -> Array[IR.Delta]:
	var out: Array[IR.Delta] = []
	for e in view.contents(place):
		if view.kind_of(e) == &"object":
			var d := IR.Delta.new()
			d.kind = IR.Delta.Kind.MOVE
			d.e = e
			d.comp = &"at"
			d.after = view.get_c(e, &"at")
			d.by = -1
			d.cell = Store.cell_of(view.pos_of(place))
			out.append(d)
	return out
