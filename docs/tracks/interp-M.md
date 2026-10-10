# Track interp-M: World Interpreter, language (Phases 1 and 2)

Base: milestone-1 at a9f22c5. Contract: [docs/design/interpreter.md](../design/interpreter.md), module map rows for track M, Phase 1 unit M1 and Phase 2 unit M2. Requests to track K: [interp-requests-m.md](interp-requests-m.md).

## What a player gets

Press Enter anywhere on foot and type what you want to do. The game reads the words, shows a plan card, and either does it at once (a phrasing it already knows) or waits for Enter (a reading the model made). The card offers other readings on 1 and 2 and "just do it" as a deed on the last number; Esc drops it. While the box is open the game's key bindings are off, so typing "t" or "j" does not open a chat or the journal.

Tracks K and W are merged here (milestone-1 at 6d21568), so a typed plan really runs and the world answers: the player walks its steps, pays for what it buys, the letter shows up at the door, the recipient warms to the writer when she gets home and reads it, a rumor spreads by gossip, and an intent nothing matches is still done as a tagged deed (measured by `tests/test_intent_world.gd`).

## What landed

| Piece | File | What it does |
|---|---|---|
| Backends | `src/sim/mind/llama_model.gd`, `scripted_model.gd`, `model_tape.gd` | `LlamaModel` asks llama-server with a strict `json_schema`, temperature 0, thinking off, at least 60 output tokens. `ScriptedModel` answers from rules `{job, has, answer}` matched on the player's line, else from word overlap, and logs every task. `ModelTape` records or replays answers keyed by job, system text and the player's line (not the scene card, so W can replay in a differently staged world), with the round-trip time per answer. |
| Splitter | `splitter.gd` | Cuts on "and then", "then", "; " and ", and" before a verb; a bare "and" only before a verb whose clause does not point back ("slip it under her door" stays with the letter). |
| Linker | `linker.gd` | Names through `Store.resolve_alias`, then people's names (the store aliases people by persist id), ranking an exact alias or name first; "my", "her/his/their" (last person named), "X's", and possessed nouns: home (`Store.home_of`), its door, or an owned thing whose alias is the noun. |
| SceneCard | `scene_card.gd` | Up to 24 entities: the actor, what the words mention, their homes, doors and owners, the partner, then what is near. Handles are `$self`, `@<name>` for people, `@<owner>_home` and `@<owner>_door` for private homes, else `@<alias>`. Adds `kinds`, `tags`, `names` and `mentions` beside `handles` and `lines`. |
| Lexicon | `lexicon.gd` | Seeds skeletons from every non-deed macro row's `triggers`; learns one from each confirmed route. A slot captures a mention the card resolved, or a word that is a tag or claim. Values the words did not carry stay fixed in the entry. Saves and loads per save (wiring is request M4). |
| Schema | `schema.gd`, `bm25.gd` | ROUTE enum over the catalog plus "none"; BIND one property per bindable param (Ent and Place as enums of card handles of the right kind and tags); TAG, PROSE, PERSUADE; `route_bind` (one anyOf call, for the R7 experiment). Claims are offered as "is closing", categories are named in the model's own words and mapped by `category_of`. `Bm25` ranks rows for the shortlist and alternatives. |
| Intent | `intent.gd` | `interpret` runs Splitter, Lexicon, ROUTE, BIND, the Deed floor (ROUTE's deed, else the first verb's row in `DEED_VERBS`), TAG, dry run, card; lexicon hits submit at once, model readings wait. `confirm(outcome, pick)` and `dismiss` finish them; a confirmed route teaches the Lexicon. Multi-clause plans and fault remedies chain: the next call is submitted when the previous run ends well. Kernel calls sit in one block (`_build`, `_dry_run`, `_submit`, `_explain`, `body_intent`, `report_ready`). |
| UI | `src/ui/intent_box.gd`, `src/ui/plan_card.gd`, `src/actors/player_controller.gd`, `src/core/game.gd` | Enter (action `intent`) opens the box when nothing else holds the keyboard. The card shows the plan in words from the macro's steps, the keys, and "Doing" once it runs; it times out 6 s after. The controller freezes the body while the box or a waiting card is up, keeps a card's number key from also switching weapons, and reports a player run's GO step ready when the body is within 1.6 m. |
| Eval | `tools/eval_intents/` | `main.gd` launches `run.gd` (the eval) or `record.gd` (S1 and S3 tapes) as nodes once autoloads exist. `utterances.json`: 150 in-catalog and 30 out-of-catalog utterances written and labeled by a separate agent (Sonnet) that did not see the prompts or code. `catalog.json`: the 24 planned Phase 3 and 4 rows used as eval catalog beside the 2 seed rows and 12 deeds. |
| Tests | `tests/test_intent_tiers.gd` (12), `tests/test_intent_card.gd` (5), `tests/test_intent_world.gd` (3), `tests/kit_intent.gd`, `tests/fixtures/model/` | See below. |

## Acceptance (design section 10, track M)

| Item | Status | Evidence |
|---|---|---|
| M1 `test_intent_tiers`: the Lexicon catches a second phrasing | done | `test_a_confirmed_route_teaches_the_lexicon_a_second_phrasing`, `test_a_seed_trigger_is_a_lexicon_hit` (measured) |
| M1: an out-of-scope handle is refused | done, in M | Refused in `Intent.bind_args` before `Macros.build`; K's `Program.parse` also refuses handles that name no entity. `test_a_handle_outside_the_card_is_refused` (measured) |
| M1: tier routing is deterministic | done | `test_tier_routing_is_deterministic`: two runs make the same requests, cards and calls (measured) |
| M1 eval gate: route ≥ 90%, bind slots ≥ 90%, BM25 recall@8 ≥ 95% | 2 of 3 met | Route 95%, bind slots 97%, recall@8 79% (v3, measured). See "Live eval". |
| M1: 150 in-catalog and 30 out-of-catalog utterances, labels by someone other than the catalog author | done | `tools/eval_intents/utterances.json` |
| M2 `test_intent_card`: a model-derived interpretation does not run without confirm; a lexicon hit runs at once | done | `test_a_model_plan_waits_for_enter`, `test_a_lexicon_hit_runs_at_once` (measured) |
| M2: intent box, plan card with confirm and alternatives, PROSE and TAG, Deed floor | done | `test_esc_drops_a_plan_and_a_number_picks_another`, `test_an_unrouted_intent_falls_to_a_deed`, `test_the_live_models_tapes_plan_the_letter_and_the_rumor` (measured) |
| M2: tapes recorded from the real server for S1 and S3 | done | `tests/fixtures/model/s1_letter.json`, `s3_rumor.json`, replayed with 0 misses (measured) |
| M2: windowed `test_controls` and a shot of the card | done, one pre-existing failure | Shots below. `test_controls:test_mouse_aim_points_where_the_cursor_is` fails windowed with and without this branch's controller (measured both ways). |
| Typed S1 letter, S3 rumor and a deed, end to end with K's kernel and W's reactions | done | `test_intent_world.gd`, 3 tests (measured) |

## Shots

- `docs/evidence/interp-M_card_waiting.png`: the letter plan waiting for Enter, with two other readings and "just do it".
- `docs/evidence/interp-M_card_lexicon.png`: a seed trigger running at once ("Doing").
- `docs/evidence/interp-M_letter_card.png`: on the real kernel, the card leads with the remedy ("First: Go to Marta, then trade with Marta.") and explains the fault.
- `docs/evidence/interp-M_letter_done.png`: after Enter, the player at the resident's door with the letter (W's Manifest label "Letter") at the threshold, $20 down to $18.
- `docs/evidence/interp-M_deed_card.png`: an intent nothing routes, offered as a tagged deed.

Every new test was shown to fail with its fix reverted in place: 22 of 22 mutants caught (scratchpad `interp-M/mutate.py`, measured).

| Mutant (fix reverted in place) | Test that failed |
|---|---|
| lexicon hit waits like a model plan | `test_a_lexicon_hit_runs_at_once` |
| model plan runs without confirm | `test_a_model_plan_waits_for_enter` |
| lexicon learns nothing | `test_a_confirmed_route_teaches_the_lexicon_a_second_phrasing` |
| seed triggers not seeded | `test_a_seed_trigger_is_a_lexicon_hit` |
| deed triggers seeded into the Lexicon | `test_a_deed_trigger_does_not_preempt_route` |
| bind accepts any handle | `test_a_handle_outside_the_card_is_refused` |
| ROUTE "none" does not fall to a deed | `test_an_unrouted_intent_falls_to_a_deed` |
| claims offered bare | `test_bind_offers_values_the_way_the_model_says_them` |
| categories offered as an enum | same |
| box does not lift key bindings | `test_typing_does_not_press_game_keys` |
| card number also switches weapon | `test_esc_drops_a_plan_and_a_number_picks_another` |
| card ignores Esc | same |
| arrival reported at any distance | `test_a_run_that_sends_the_player_somewhere_advances_on_arrival` |
| arrival never reported | same |
| splitter cuts before a back-reference | `test_the_splitter_keeps_shared_objects_and_cuts_sequences` |
| linker drops pronoun possessives | `test_the_linker_resolves_names_possessives_and_pronouns` |
| linker takes the first alias hit | `test_a_typed_rumor_spreads_by_gossip` |
| linker n-grams may end on a skip word | same |
| scene card names doors before homes | `test_the_scene_card_names_what_the_words_reach` |
| tape key not stable across runs | `test_a_tape_replays_what_it_recorded` |
| remedy not offered | `test_a_typed_letter_buys_paper_first_then_reaches_the_door` |
| remedy chain never continues | same |

The runner counts a test that hits a GDScript runtime error as passing (seen after the K merge, when `kit_intent.gd` stopped compiling and the intent tests still printed PASS). Every row above was read as a FAIL line with the named check, not as an exit code alone.

## Suite and perf (measured)

| Commit | Command | Result |
|---|---|---|
| b8cd0e4 (M1, M2) | pre-commit, `LIMIT=3000 tools/test.sh` | 294/294; `test_perf` p95 2.78 ms |
| 04e83da (bind fixes) | same | 295/296; only `test_perf` at load 6, p95 4.57 ms (allowed) |
| 06cb57c (merge K) | same | 307/308; only `test_perf` at load 4, p95 4.54 ms (allowed) |
| f54b444 (merge W, head) | same | **325/325**, load 2.6 to 3.1 after; `test_perf` driving p95 1.87 ms, packed crowd p95 2.62 ms, busy world p95 2.45 ms |

Two commit attempts between 06cb57c and 1963158 were refused by wall-clock gates outside `test_perf.gd` (see follow-ups); the same code passed on retry.

## Live eval

Qwen3.5-4B Q4_K_M on llama-server at 127.0.0.1:8080, the game's own prompts and schemas, the staged scene in `tests/fixtures/model/scene.json`, catalog of 38 rows for v0 and v1 (2 seed, 24 planned, 12 deeds) and 39 for v2 and v3 (K added `buy_offer`); ROUTE sees every row because the catalog is under 40. Command: `godot --headless --path . -s tools/eval_intents/main.gd -- run [--every 2 --no-ooc] --out tools/eval_intents/results/<name>.json`.

| Run | Set | Route | Bind slots (labeled, given the right macro) | Card offers the label | BM25 recall@8 | Out-of-catalog card acceptable | Lexicon hits | Median ROUTE / BIND | Load |
|---|---|---|---|---|---|---|---|---|---|
| v0: first prompts | all 150 + 30 | 134/150 (89%) | 165/211 (78%), scoring bugs inflate misses: whole numbers vs `50.0` labels, Int slots shown as handles | not scored | 114/150 (76%) | 16/30 | 1 | 8.0 s / 6.1 s | 4.4 to 5.1 |
| v1: claims as "is closing", categories in words, param docs | every 2nd in-catalog (75) | 70/75 (93%) | 100/103 (97%) | 71/75 | 58/75 | not run | 1 | 12.2 s / 10.6 s (two evals and the suite at once) | 5.1 to 5.9 |
| `--floor-deeds` (deeds only under "none"), v1 code | every 3rd (50 + 10) | 44/50 (88%) | 62/74 (84%) | 46/50 | 41/50 | 6/10, the model never answered "none" | 1 | 11.6 s / 12.9 s (contended) | 4.9 to 5.7 |
| v2: after the K merge, deed triggers in the Lexicon | every 2nd (75 + 15) | 60/75 (80%) | 100/103 | 60/75 | 59/75 | 7/15 | 14 (13 wrong: deeds preempting ROUTE) | 7.5 s / 5.2 s | 3.2 to 4.3 |
| **v3: deed triggers kept out of the Lexicon (head)** | every 2nd (75 + 15) | **71/75 (95%)** | **100/103 (97%)** | **72/75 (96%)** | **59/75 (79%)** | **8/15** | 1 | **7.1 s / 5.0 s** | 2.8 to 6.1 |

What the rows decide (all measured on these sets; 75 utterances give roughly ±5 points):
- **Gate route ≥ 90%: met** at v3 (95%). **Gate bind ≥ 90%: met** (97%). **Gate recall@8 ≥ 95%: not met** (79%). R3 stays open; with 38 rows ROUTE sees the whole catalog, so recall does not touch play until the catalog passes 40.
- R1 is retired again on an independent label set, at a 38-row catalog.
- R6: an out-of-catalog card offers an acceptable reading about half the time (8/15 v3, 16/30 v0). The plan is always a deed, so the world still answers; the deed is often the wrong one ("feed the pigeons" as perform).
- Deeds stay in ROUTE: keeping them only under "none" lowered route accuracy and the model never abstained.
- R7 (latency): ROUTE plus BIND is about 12 s at the median on a moderately loaded machine, plus PROSE (5 to 6 s, measured in the S1 tape) for a letter. The merged one-call experiment is built (`--merged`) but was not run live.

Results: `tools/eval_intents/results/live_v0.json`, `live_v1_half.json`, `live_floor_third.json`, `live_v2_half.json`, `live_v3_half.json`.

## Integration (what K and W must land for the end-to-end slice)

Tracks K (97e4d3f) and W (6d21568) landed during this run and are merged here. In the real game, measured by `tests/test_intent_world.gd` (3 tests, windowed shots read):

- **S3 rumor, typed.** "tell Jonah that the diner is closing" is a seed-trigger lexicon hit and runs at once. The player walks to Jonah, Jonah's `knows` edge holds the claim (the engine marks it false), and W's gossip takes it from 2 believers to 5 in the group.
- **S1 letter, typed.** "write a love letter to Ana and slip it under her door" (a resident who is out; Priya has no home in the micro level, K's deviation 4) routes and binds through a scripted model. The dry run faults `missing_input` with K's `buy_offer` remedy, and the card reads "First: Go to Marta, then trade with Marta." over the letter plan. Enter runs both in a chain: the player pays $2, a romantic letter with PROSE's text lies inside her home (W's Manifest shows it at the door), her regard stays 0 while she is out, and turns positive once she is home.
- **Deed floor, typed.** "juggle three oranges" with ROUTE answering "none" shows "Just do it: juggle three oranges (funny, strange)"; Enter runs `deed_perform` and `Events.deed` fires with TAG's tags.

W's own scenario tests stage programs directly; they can also replay `tests/fixtures/model/s1_letter.json` and `s3_rumor.json` through `ModelTape.load_file`.

Still open with track K (requests in `interp-requests-m.md`, none answered in their table):
- M1 `about` on macro rows. `Intent.ABOUT` covers the seed rows meanwhile.
- M4 `Interp.save_state` carrying `intent.save_state()`. Until then the Lexicon forgets learned skeletons on load (seed triggers come back).
- M5 person aliases. The store aliases people by persist id only; the Linker falls back to names, which works but costs a scan of the name column per mention (off frame).
- M6 `Macros.shortlist` uses trigger-word overlap, not `Bm25`. Intent ranks with its own `shortlist`, so this matters only past 40 rows.
- M8 param docs (`"doc"` in a param's opts). `Intent.DOCS` covers the two seed rows meanwhile.
- M2 and M3 and M7 were settled by K's merge: deeds use `where/tags/what` (Intent adapted), `Store.kind_of` exists, and Ent args are eids.

## Deviations from the brief and the design

1. **Kernel boundary in Intent.** Intent reaches K only through `_build`, `_dry_run`, `_submit`, `_explain`, `body_intent` and `report_ready`. Tests override them in `IntentKit.StagedIntent` with a `FixtureStore`, because K was a stub at a9f22c5. The world tests use the real kernel.
2. **Out-of-scope handles are refused in M.** `Intent.bind_args` refuses any handle the card did not offer, before `Macros.build`. `Program.parse` (K) still refuses `@<eid>` handles that do not exist.
3. **Public additions to M's own classes.** `Intent.confirm/dismiss/world/about/shortlist/runs/save_state/load_state/card_lines/bind_args`, `route_deeds`; `SceneCard.kinds/tags/names/mentions/handle_of`; `Schema.bind(card, row)` takes the row, not the id; `Schema.parse/shown/category_of/gloss/route_bind`; `Lexicon.seed/resolve/normalize/save_state/load_state`; `ModelTape.recording/replaying/load_file/save_file/key/misses`; `ScriptedModel.rules/requests/asked`; `LlamaModel.request_body/probe`. The frozen calls (`Intent.interpret/converse`) keep their signatures.
4. **Deed triggers stay out of the Lexicon, and ROUTE sees deeds.** A deed is the floor, so K's deed triggers ("make {what}") never preempt ROUTE (v2 vs v3). The catalog given to ROUTE includes the 12 deeds plus "none". Measured against the alternative (deeds only under "none", `--floor-deeds`): see the eval table; keeping deeds in ROUTE scored higher on both sets.
5. **Categories are free words.** A `Cat` param is a short string the model writes and `Schema.category_of` maps by a word table; an enum of category names bound "art" for lemonade, cookies and flowers alike (measured, v0).
6. **Claims are offered as "is closing".** Bare claim names made the model start "is" and the grammar finish "is_police" for 6 of 6 rumor predicates (measured, v0 and the probe).
7. **IntentBox lifts every key binding while open.** Godot updates polled actions before the line edit takes the key, so typing "t" opened a chat (measured by the mutant). The box removes and restores the key events of every `Game.ACTIONS` entry.
8. **LlamaModel uses `HttpBackend.request` for transport.** M3 deletes `HttpBackend`; the transport moves into `LlamaModel` then.
9. **`tools/eval_intents/main.gd` launcher.** A `-s` script compiles before autoloads exist, so it loads the eval as a node.
10. **The eval catalog includes 24 planned rows** (`tools/eval_intents/catalog.json`) so ROUTE is measured at a realistic catalog size (38). Only `deliver_note`, `spread_claim`, `buy_offer` and the deeds are playable today.
11. **Not done: R7's merged route+bind as a live measurement.** `Schema.route_bind` and `run.gd --merged` exist, and the scripted dry run works; the live run did not fit the timebox.

## Follow-up backlog rows

| Row | Why | Evidence |
|---|---|---|
| The test runner should fail a test that hits a GDScript runtime error | After the K merge, `kit_intent.gd` did not compile and the intent tests still reported PASS (they ran nothing). | measured |
| `tools/check.sh` should load `tests/` and `tools/` scripts | It missed the kit's compile error; only a test run showed it. | measured |
| K: answer requests M1, M4, M5, M8 (`about`, Lexicon persistence, person aliases, param docs) | See Integration. M4 decides whether learned phrasings survive a save. | inferred |
| BM25 recall@8 is 76-77% against a 95% gate (R3 open) | Misses are lexical gaps ("shadow" for tail, "spot him 15" for lend). Rows need a `words` field of synonyms written from the catalog side, then a rerun on a held-out half. Not on the play path until the catalog passes 40 rows. | measured |
| Offer a second deed on out-of-catalog cards and drop zero-score BM25 alternatives | Out-of-catalog cards offered an acceptable reading 16/30 (v0). Zero-score alternatives were always deliver_note and spread_claim. | measured |
| Run R7 (merged route+bind) live: `main.gd -- run --merged --every 5` | ROUTE plus BIND medians were 8 s and 6 s (load 4.5-5, v0) and 12 s and 11 s under contention (v1); one call might halve that. | measured / guess |
| Rerun the eval on an idle machine for latency | Every eval ran with load 4.4 to 6 and other tracks on the same server. | measured |
| Deed triggers like "make {what}" take any sentence starting with that verb straight to a deed with no confirm | "make a love letter for Priya" would craft, not deliver. K's rows; consider confirming text-slot lexicon hits. | inferred |
| A waypoint for the player's GO steps | The plan card names the place; nothing marks it in the world. | measured (shots) |
| The pre-commit hook blocks on wall-clock gates outside `test_perf.gd` at load just under 4 | `test_ir_properties:test_microbench_steps_and_preds` (Pred evals 10.45 and 16.98 ms) and `test_menus:test_hud_frame_cost` (0.235 ms) each blocked a commit here; alone they pass (9.6 ms at load 4.2 skips the assert; HUD 0.049 ms). | measured |
| `test_controls:test_mouse_aim_points_where_the_cursor_is` fails windowed | Fails with and without this branch's controller at load 5. | measured |
