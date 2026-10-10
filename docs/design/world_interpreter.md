# World Interpreter

The World Interpreter turns what the player does or says into changes to one world store, and lets the world react. The design contract is [interpreter.md](interpreter.md), the judged synthesis of [candidate A](candidate_A.md), [candidate B](candidate_B.md) and [candidate C](candidate_C.md) over the [intent grounding](intent_grounding.md). This page tells a maintainer where things live and how to extend them.

## Status

Phase 0 has landed. Types, signatures and row tables are frozen. Function bodies are stubs that fail an assertion, except these:

- `Interp` is registered under `Economy` with persist id `interp`. It saves `{}` and ticks only when it has runs, so it never reaches a stub during play.
- `ModelBackend.complete` returns `{}`, which means "no answer".
- `IR.Outcome.ok()` and `Interp.of()` work.

`tests/test_ir_scaffold.gd` checks the row tables and the registration without calling a stub.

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
