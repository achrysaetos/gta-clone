class_name Senses
extends Node
## Per-mind cursors into the store journal. Each frame 1/12 of minds look,
## phased by hash(eid): deltas in the 9 cells around the mind, filtered by
## visibility and hearing, plus a contents diff on entering a place.

const SLICES := 12


func look(_mind: int) -> Array[IR.Stimulus]:
	assert(false, "not implemented")
	return []
