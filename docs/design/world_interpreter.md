# World Interpreter

The World Interpreter turns what the player does or says into changes to one world store, and lets the world react. The design contract is [interpreter.md](interpreter.md), the judged synthesis of [candidate A](candidate_A.md), [candidate B](candidate_B.md) and [candidate C](candidate_C.md) over the [intent grounding](intent_grounding.md). This page tells a maintainer where things live and how to extend them.

## Status

Phase 0 froze the types, signatures and row tables. Track K's Phase 1 and 2 units (K1, K2) have landed:

- `Store` holds the world, and `Interp` is its only writer. `Interp.of()` seeds the store from the live world on first use: people, named places with their doors and keepers, and the notebooks Marta sells.
- Every op runs. `go` and `act` park a run in BODY until the body arrives. `ask` refuses until `Consent` lands in Phase 3.
- `Interp.dry_run` checks a plan on an `Overlay`. A `missing_input` fault carries a `buy_offer` remedy that names the nearest seller.
- Runs, the store diff and learned macros save and load. A run in BODY resumes at the same step.
- Seed macros are `deliver_note`, `spread_claim`, `buy_offer` and the 12 deeds.

The deviations from the contract are listed in [interpreter.md](interpreter.md) under "Implementation reconciliation". `tests/test_ir_scaffold.gd`, `tests/test_ir_properties.gd` and `tests/test_ir_body.gd` cover the kernel.

## Driving a run

- A caller builds a program with `Macros.instantiate(IR.call_of(id, args))` or `IR.Program.parse(raw, scope)`, checks it with `Interp.of().dry_run(actor, program)`, and starts it with `submit(actor, program, origin)`.
- A body reads `body_intent(run_id)` each frame. `GO` gives a position to walk to; `ACT` gives a target in reach. The interpreter notices arrival by distance, or the body calls `report_ready(run_id)`.
- `run(run_id)` returns the run while it is live and for the last 64 finished runs. Its `fault.explain(store)` gives the reason in world terms.
- Senses read `store.journal_since(cursor)`, and `Events.world_changed` carries each frame's deltas.

## Where things live

| Path | Owner | What it holds |
|---|---|---|
| `src/sim/world/` | Track K | `IR` runtime types, `Ontology` rows, the 21 `Ops` rows, `Pred` forms, `Faults` rows, `Store`, `Overlay`, `Interp`, `Macros` with `macros_seed.gd`, `Rehearsal` |
| `src/sim/mind/` | Track M | `Intent`, `Splitter`, `Linker`, `Lexicon`, `SceneCard`, `Schema`, `Abstraction`, `Consent`, `ModelBackend` and its four backends |
| `src/sim/agency/` | Track W | `Senses`, `Reactions`, `Agendas`, `Processes`, `Leads` |

## Rules that tools enforce

- **Single writer.** Only `src/sim/world/interp.gd` may call `apply(` on a Store or an Overlay. `tools/check.sh` fails otherwise.
- **Writer classes.** Every component field names its writer: `describe`, `op:<name>`, `rule` or `sensor`. The scaffold test rejects any other writer, and any `op:<name>` that names no op.
- **Closed vocabularies.** Category parents form a tree. Category tags are in `Ontology.TAGS`. Every boolean prop that `Verbs.ROWS` matches is a tag. Every op fault is in `Faults.DEFS`, and every `crime_if` value is a `Law.CRIMES` key.
- **Macros type-check by shape.** Each seed macro step names a real op, supplies its required args, and refers only to declared params (`?name`) or to slots that earlier steps bound (`#name`).

## Changing a frozen row or signature

Rows in `ontology.gd`, `ops.gd`, `faults.gd` and `macros_seed.gd` have one writer, track K. Tracks M and W ask for changes in their own request files:

- [interp-requests-m.md](../tracks/interp-requests-m.md)
- [interp-requests-w.md](../tracks/interp-requests-w.md)

Track K answers in its next unit and appends a row to `docs/decisions.tsv`. New test helpers go in per-track kits (`tests/kit_ir.gd`, `kit_intent.gd`, `kit_world.gd`). `tests/harness.gd` is frozen.
