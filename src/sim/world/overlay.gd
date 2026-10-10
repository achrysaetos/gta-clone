class_name Overlay
extends Store
## A throwaway view over a Store for dry runs: applies land here and are
## thrown away with the overlay. It snapshots the base's rows and indices at
## creation (a deep copy, measured in test_ir_properties) rather than copying
## on write, so every read is the plain Store read.

var base: Store
## Where a dry-run `go` left each body, so later reach checks see it arrive.
var _sim_pos: Dictionary = {}


func _init(of: Store) -> void:
	base = of
	_next_eid = of._next_eid
	cols = of.cols.duplicate(true)
	_contents = of._contents.duplicate(true)
	_out = of._out.duplicate(true)
	_in = of._in.duplicate(true)
	_alias = of._alias.duplicate(true)
	_grid = of._grid.duplicate(true)
	_origin = of._origin.duplicate()
	_applied = of._applied.duplicate()
	_kind = of._kind.duplicate()
	_origin_of = of._origin_of.duplicate()
	_pos = of._pos.duplicate()
	_live = of._live
	_retired = of._retired.duplicate()
	_edge_meta = of._edge_meta.duplicate(true)
	_seed_rows = of._seed_rows
	_clock_min = of._clock_min
	journal_seq = of.journal_seq


func pos_of(e: int) -> Vector3:
	if _sim_pos.has(e):
		return _sim_pos[e]
	return super.pos_of(e)


func now_min() -> float:
	return base.now_min()


## The dry run's body arrived at `pos`.
func simulate_at(e: int, pos: Vector3) -> void:
	_sim_pos[e] = pos
