class_name Processes
## Repetition lives here, never in programs. A live process is a store entity
## with a `proc` component; due ones run from a min-heap by next_at, offset by
## hash(id) so they never align.
##
## Process := {id, every_min, guard: Pred, body: {macro, args}, subject: Ent}
## e.g. tend shift_roster presence gossip business_books patrol grow

## id -> Process row
const ROWS := {}
