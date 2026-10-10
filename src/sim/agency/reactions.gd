class_name Reactions
## Reaction and world rules keyed by delta. Rows only; every rule submits a
## program through Interp, so the single writer holds.
##
## Rule    := {id, scope: "mind" | "world", on: Trigger, when: Pred, do: Do, w: float, cooldown_h?: float}
## Trigger := {delta: IR.Delta.Kind name, comp?, cat_is?, tag?, claim?}
## Do      := {macro, args} | [Step] (1 to 3 steps, no go or act)
## Bindings: $self (the perceiving mind, "mind" scope only), ?subject (delta.e),
##           ?other (delta.by), ?info, ?place
##
## "mind" rules run for each mind whose Senses perceived the delta; "world"
## rules run once per delta. Categories match up the Ontology parent chain.

## A perceived delta at or above this salience with no matching rule queues a
## REACT task when the backend allows, else the default appraisal for its tags.
const NOVEL_AT := 0.7

const RULES := []


## The highest-w enabled rule for this delta, ties by row order, or {}.
## mind is Store.WORLD for world rules.
static func choose(_mind: int, _delta: IR.Delta, _view: Store) -> Dictionary:
	assert(false, "not implemented")
	return {}
