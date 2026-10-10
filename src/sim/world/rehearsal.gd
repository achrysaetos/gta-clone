class_name Rehearsal
## Admission gate for learned macros: a row is admitted only when it reaches
## its goal in SEEDS seeded overlay dry runs with conservation holding.

const SEEDS := 20


## null when the row passes every seed, else the first Fault.
static func admit(_row: Dictionary, _view: Store) -> IR.Fault:
	assert(false, "not implemented")
	return null
