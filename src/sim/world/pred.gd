class_name Pred
extends RefCounted
## A pure predicate over a store view, shared by step guards, goals, waits,
## commitment terms, reaction rules and agenda options. Every Pred derives a
## watch set of (eid, component) keys at parse, so commitments and waits
## re-evaluate only when something they read changed.

## Form -> argument count; -1 means an array of Preds.
##   has [Ent, Ent]                 holds or contains, transitively
##   at [Ent, Place]
##   near [Ent, Ent, meters]
##   qty [Ent, QtyKey, cmp, Int]
##   rel [Ent, edge, Ent, cmp, float]
##   knows [Ent, Ent(info)]
##   is [Ent, "comp.field", cmp, value]
##   tagged [Ent, Tag]
##   cat_is [Ent, Cat]              matches up the category parent chain
##   clock [cmp, hour]
##   after minutes
##   state [Ent, name]              alive dead detained retired kept broken
##   not Pred
const FORMS := {
	&"has": 2, &"at": 2, &"near": 3, &"qty": 4, &"rel": 5, &"knows": 2, &"is": 4, &"tagged": 2,
	&"cat_is": 2, &"clock": 2, &"after": 1, &"state": 2, &"all": -1, &"any": -1, &"not": 1,
}
const CMPS := [&"==", &"!=", &"<", &"<=", &">", &">="]

var ast: Dictionary
var watch: PackedInt64Array       ## eid << 8 | component index
var clock := false


## Pred | IR.Fault. `scope` maps handles to eids, as in IR.Program.parse.
static func parse(_raw: Variant, _scope: Dictionary) -> Variant:
	assert(false, "not implemented")
	return null


func eval(_view: Store, _slots: Dictionary) -> bool:
	assert(false, "not implemented")
	return false
