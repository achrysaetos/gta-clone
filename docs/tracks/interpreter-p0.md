# Track interpreter-p0: World Interpreter Phase 0 scaffold

Base: milestone-1 at 4af4104. Contract: [docs/design/interpreter.md](../design/interpreter.md) section 9. Maintainer guide: [docs/design/world_interpreter.md](../design/world_interpreter.md).

## What landed

Tracks K, M and W can now code against frozen types, signatures and row tables. Game behavior is unchanged.

- **Design record.** `docs/design/` holds the synthesis as `interpreter.md`, candidates A, B and C, and the intent grounding.
- **Types.** `src/sim/world/ir.gd` (`class_name IR`) has the inner classes Step, ArgRef, Program, Run, Fault, Delta, MacroCall, BodyIntent, Outcome and Stimulus. Their fields are frozen. Their `to_dict`/`from_dict` bodies are stubs.
- **Real row tables.**
  - `Ontology` has 8 kinds, 15 components with a writer class on every field, 8 edge kinds, 17 categories with parents, 16 generic meshes, 69 tags and 40 claims.
  - `Ops.DEFS` has all 21 ops, each with family, typed args, a body flag, minutes, `crime_if` and the faults it can raise.
  - `Faults.DEFS` has 23 codes with templates and remedies.
  - `Pred.FORMS` has the 15 predicate forms.
  - `Agendas.TERMS` has the 11 scoring terms with `because` templates.
  - `macros_seed.gd` has `deliver_note` and `spread_claim`.
- **Stubs.** Every other public function in `src/sim/world`, `src/sim/mind` and `src/sim/agency` fails `assert(false, "not implemented")` and returns a typed placeholder. `ModelBackend.complete` returns `{}` instead.
- **Interp.** It is built as a child of `Economy` and registers as `interp`. It saves `{}` and loads as a no-op. `_physics_process` returns at once while it has no runs. `Interp.of()` works.
- **Events.** Four signals were added: `world_changed`, `run_ended`, `commitment_settled` and `deed`.
- **Single-writer lint.** `tools/check.sh` fails when `.apply(` is called on a receiver named like a store or overlay outside `src/sim/world/interp.gd`.
- **Request files.** `docs/tracks/interp-requests-m.md` and `docs/tracks/interp-requests-w.md`.
- **Test.** `tests/test_ir_scaffold.gd` has 9 tests and calls no stub.

## Verification (measured)

All numbers are measured on the shared M1 at load averages of 8.5 to 10, with four other tracks running.

| Check | Command | Result |
|---|---|---|
| Baseline at 4af4104 | `LIMIT=3000 tools/test.sh` | 236/238. Only `test_menus:test_hud_frame_cost` and `test_perf:test_frame_budget_while_driving` (p95 13.33 ms) failed. The default `LIMIT=600` watchdog killed the first attempt at 161 tests. |
| Parse and lint | `tools/check.sh` | Clean. A probe file calling `Interp.of().store.apply(0, [])` made it exit 1 with the lint message. |
| Full suite with the scaffold | `LIMIT=3000 tools/test.sh` | 246/247. Only `test_perf:test_frame_budget_while_driving` failed, with p95 5.62 ms (p50 3.85 ms) at load 10. `test_hud_frame_cost` passed (HUD 0.105 ms). |
| Stub calls during the suite | grep the suite log for `not implemented` | 0 hits. |
| Scaffold test | `tools/test.sh test_ir_scaffold` | 9/9. |
| Mutation proof | `scratchpad/interpreter-p0/mutate.py` | 16 of 16 corrupted rows turned their test red, each for the stated reason (see below). |

Each data check failed on a corrupted row and passed after the file was restored:

| # | Corruption | Test that failed |
|---|---|---|
| 0 | `make.cat` type `Kat` | op rows are typed |
| 1 | `say` row loses `minutes` | op rows are typed |
| 2 | `at.how` writer `op:teleport` | component writers |
| 3 | `terms.acc` writer `model` | component writers |
| 4 | `item` parent `paper` (cycle) | category tree |
| 5 | `picks_locks` dropped from TAGS | tags cover verb props |
| 6 | `own` crime_if `grand_theft` | crimes and faults |
| 7 | fault `no_route` renamed | crimes and faults |
| 8 | step op `walk` | seed macros |
| 9 | slot `#gossip` never bound | seed macros |
| 10 | param `?mood` undeclared | seed macros |
| 11 | goal `at` with one arg | seed macros |
| 12 | persist id `interpreter` | interp registered |
| 13 | `save_state` returns a key | interp registered |
| 14 | `deed` signal loses `cell` | signals exist |
| 15 | `senses.gd` names `IR.Stimulos` | scripts parse |

The suite log shows one `SCRIPT ERROR: previously freed instance` in `test_world:test_every_door_leads_into_an_interior_and_back_out`. The baseline log has the same error, so it is pre-existing.

## Deviations from the synthesis

Where the synthesis was ambiguous, I chose the reading with the smaller public surface.

1. **Separate type classes.** Candidate A's `Step`, `ArgRef`, `Program`, `Run`, `Fault`, `Delta`, `MacroCall`, `BodyIntent`, `Outcome` and `Stimulus` are inner classes of `IR`, as the synthesis requires. `Run.save/restore` became `to_dict/from_dict`, and every IR class has that pair.
2. **No `StoreView`.** `Store` is the read type, and `Overlay` extends `Store`. Every function that takes a view takes a `Store`.
3. **No `Macro` class.** A macro is a row in `macros_seed.gd`: params, goal, steps, triggers and source. `Macros.shortlist` and `Schema.route/react` take and return macro ids. `Macros.learn(id, row)` takes a row. `macros_seed.gd` has no `class_name`, and `Macros.SEED` preloads it.
4. **`Rules.check/effect` from candidate A** live on `Ops`, as the synthesis module map places them.
5. **`Program.parse` scope** is a Dictionary from handle to eid (that is, `SceneCard.handles`). Candidate A never defined its `Scope` type.
6. **`Outcome.card` replaces A's `plan_lines`.** Both held the plan lines. The `source` values now name the tiers: lexicon, route, compose, deed and none.
7. **ArgType set.** `Enum(of)` and `Value` were added to the 9 types. Several args need closed vocabularies: `act.verb`, `relate.kind`, `claim.p`, `move.how`, `set.comp` and `start.proc`. `set.value` takes any field type. An arg spec is `[ArgType, opts]`.
8. **`set.field`** is Text, checked against `comp` at run time, not a per-component enum.
9. **`commit`** gains optional `open` and `reward` args, because `terms.open` and `terms.reward` have writer `op:commit`.
10. **`claim.o` is optional.** A claim such as "the diner is closing" has no object.
11. **Op row keys.** Duration is `minutes`. Each row carries a `faults` list. `crime_if` maps a fault code to a `Law.CRIMES` key: proceeding despite that fault is the crime.
12. **More faults.** `Faults` has 23 codes, not about 12, because the ops raise that many. A remedy is `{}` or `{offers, macro}`. Only `missing_input` has one. Its macro `buy_offer` is not a seed row yet.
13. **Categories.** There are 17. A root `item` was added because G1 names the chain paper < document < item. Group categories (`band`, `business`) have mesh `""`.
14. **Extra consts.** These are small closed lists the rows and tests need: `Ontology.WRITERS/EDGES/MESHES`, `Ops.ARG_TYPES/ENUMS/HOWS/QTY_KEYS/MAX_COMPOSED/MAX_AUTHORED`, `Pred.FORMS/CMPS`, `Store.WORLD/CELL`, `SceneCard.MAX`, `Senses.SLICES`, `Rehearsal.SEEDS` and `ModelBackend.MIN_TOKENS`.
15. **`Store.knows` returns bool**, as in candidate A. A belief's confidence is `rel(mind, &"knows", info)`.
16. **`BodyIntent` fields.** Candidate A showed only `kind`, `pos` and `target` in use. `verb` and `held` were added for ACT.
17. **`Store` is a RefCounted owned by `Interp`**, not a Node with its own persist id. It persists through Interp.
18. **`Interp` builds `Intent` as a child node**, because the module map says Interp owns Store and Intent.
19. **Manifest and Thing are not created.** Step 4's file list does not include them. W1 creates them.
20. **Signature choices with no spec.** `Reactions.choose(mind, delta, view)` returns the rule row, or `{}`. `Processes` has only `ROWS`. `Leads.open_leads(view, near)`. `Splitter.split`. `Linker.link`. `Lexicon.lookup/learn`. `Schema.route/bind/tag/prose/persuade/compose/react`. `Rehearsal.admit`. `ModelBackend.Task.Job` is ROUTE, BIND, TAG, PROSE, PERSUADE, COMPOSE, REPAIR and REACT. The four backend subclasses have empty bodies.
21. **Lint pattern.** The lint matches a receiver whose name contains `store` or `overlay` (case-insensitive) before `.apply(` in `src/` and `tests/`. It misses an alias variable with any other name.
22. **Checks beyond step 9.** The test also checks that every scaffold script parses, that tags cover every `Verbs.ROWS` prop key, and the argument names of the four Events signals.

## Follow-up backlog rows

| Row | Why | Evidence |
|---|---|---|
| `tools/check.sh` misses errors in scripts that nothing loads | A probe that referenced `IR.Nope` passed `check.sh`. The new dirs are covered only by `test_scaffold_scripts_parse`. | measured |
| The pre-commit hook runs `tools/test.sh` with `LIMIT=600` | At load 8 to 10 the suite needs about 25 minutes, so the watchdog kills it and the hook reports red. I committed with `LIMIT=3000` in the environment. | measured |
| `test_menus:test_hud_frame_cost` is a frame-time gate, but the hook does not exempt it under load | It failed in the baseline at load 8.5 and passed later. | measured |
| A `buy_offer` seed macro for the `missing_input` remedy | `Faults.DEFS.missing_input.remedy` names it. It belongs in K2 with the remedy queries. | inferred |
| Rerun `test_perf` on an idle machine | The scaffold adds one no-op `_physics_process`, so the cost should be negligible. | guess |
