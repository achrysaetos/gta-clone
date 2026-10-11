# MVP release pass

Base: milestone-1 at 4c97ddd. Goal: a trustworthy, playable milestone-1. Player guide: [docs/PLAY.md](../PLAY.md).

## Test integrity

- `tests/run.gd` installs a `Logger` (`OS.add_logger`). Every engine or script error logged during a test fails that test and is named in its failure, with the GDScript location from the backtrace. Repeats fold into a count. `h.expect_error(fragment)` lets a test provoke an error on purpose; an expected error that never comes also fails.
- `tools/check.sh` also runs `tools/parse_all.gd`, which compiles every script under `src/`, `scenes/`, `tests/` and `tools/` with autoloads present (183 scripts).
- Proof (measured): a deliberate test file with a crash after an await, a `push_error`, an expected error and an unmet expectation gave FAIL, FAIL, PASS, FAIL, each naming its error. A broken `tools/` script failed `check.sh`. Both files were removed.

Failures the stricter runner exposed (full suite at 4c97ddd plus the runner, load 3.7 to 2.7):

| Test | Error | Root cause and fix |
|---|---|---|
| `test_world:test_every_door_leads_into_an_interior_and_back_out` | `SCRIPT ERROR: Trying to assign invalid previously freed instance` at test_world.gd:55 | The door group snapshot held an enterable building's floor door. Those doors exist only while the player is within 12 m and are freed when the player walks away, so the loop aborted on the freed door and never walked the doors after it. The test now walks the level's persistent doors (non-empty `persist_id`). Fails under the strict runner with the old line, passes with the fix (measured). |

No other test logged an error.

## Live tour

`tools/tour/main.gd` plays the game from the title scene (New game button) against whatever model answers, takes shots and prints timings:

```sh
godot --path . -s tools/tour/main.gd -- --shots evidence/tour [--only title,letter,rumor,deed,talk,phone,sledgehammer,extras]
```

It found these defects. Each fix has a test that fails without it (mutants in scratchpad `mvp/mutate.py`, measured):

| Defect (measured live) | Fix | Test |
|---|---|---|
| A player always got the scripted model: nothing set `FAULTLINE_LLM_URL` or the project setting | `LlamaModel.configured_url()`: env, then setting, then `http://127.0.0.1:8080`; `off` disables; `tools/test.sh` sets `off` | tour: backends `llama_model.gd` and `http_backend.gd` |
| TAG put object tags on deeds and filled a third slot with a repeat or an opposite: (kind, cruel, cruel), (readable, valuable, sincere) | TAG offers tone tags only, at most 2; `Intent.tones` drops repeats and tags opposite to the first | `test_intent_tiers:test_a_deed_reads_one_way` |
| Enter on a model plan changed nothing on screen for 5 to 6 s while PROSE wrote; the card could time out mid-write; Esc fell through to pause | `PlanCard.busy`: "Working on it...", keys held, no timeout | `test_intent_card:test_the_card_says_it_is_working_while_the_model_writes` (two mutants) |
| `buy a notebook from Marta` faulted no_consent: the price was a model guess | `buy_offer.price` has `offer_of: item`; Intent fills it from the offer and BIND does not ask | `test_intent_world:test_a_typed_purchase_pays_the_asking_price` |
| The start-of-play help card covered the player and called Enter "Intent" | Three pairs per row (ends at 316 px, centre 450); rows Say what you do, Talk, Journal | `test_menus:test_help_card_lists_every_action` |
| A finished plan card stayed under the chat box when T opened a conversation | `PlayerController.clear_card()`, called by `Talk.open` | `test_intent_card:test_talking_clears_a_card_that_waits_on_nothing` (failed before the fix worked) |

TAG experiment (scratchpad `mvp/tagexp/`, 10 deeds, live model, measured): with the old enum, 6 of 10 answers had object tags. Tone tags with 3 slots: 6 of 10 had a repeat or an opposite in a later slot. Tone tags with 2 slots: 4 of 10 had an opposite second tag (help: kind, cruel). The first tag was sensible in 8 of 10 in every variant, so `tones` keeps the first tag's sign.

## Numbers (measured, load 2.4 to 3.2, no other agents)

- Suite: `LIMIT=3000 tools/test.sh` 328/328 at bcc28bb, about 6 minutes. Hook runs green at e2e651a and bcc28bb.
- Gates: see [QUALITY_GATES.md](../QUALITY_GATES.md). Rendered p95 14.40 ms driving, 13.13 ms crowd, 15.31 ms busy world; draw calls 412; video memory 265 MB; headless p95 1.86, 2.53, 2.46 ms.
- Live model in the tour: card latency for model-read intents 7.5 to 22.8 s, median 11.1 s (11 intents). PROSE after Enter 5.2 to 6.3 s. Conversation first word 13.3 to 13.9 s, full reply about 17 s.
- `godot --path .` and `godot --path . scenes/nyc.tscn` each ran 900 frames with no error output.
- Windowed: `test_showcase` 6/6, `test_intent_card` 7/7. `test_controls:test_mouse_aim_points_where_the_cursor_is` fails windowed; track M measured the same failure with and without its controller at its base. This pass changed only the plan-card paths of the controller (inferred unrelated, not rerun at base).

## Shots

`docs/evidence/mvp_*.png`, all read: intent box with the letter typed; plan card with the paper remedy; letter at Ana's door (camera turned with Z twice); rumor among the group; juggling deed card; Marta's reply streaming; phone map; sledgehammer hole; Flatiron.

## Open (backlog rows)

| Row | Why | Evidence |
|---|---|---|
| Speech bubbles of people talking at once overlap | `mvp_rumor.png`: two gossip lines drawn over each other | measured (shot) |
| Apartment backdrops have no door and the default camera cuts the building away at its front, so a delivered letter seems to lie on empty ground | tour shots before and after turning the camera | measured (shot) |
| `buy a notebook from Marta` became a deed in a live run after the letter | Likely the Linker bound the notebook the player already carried, which has no offer | inferred |
| TAG's first tag is wrong about 2 times in 10 ("sing a song" read as threatening) | The 4B model under a grammar; consider a valence field or per-deed defaults | measured |
| Conversation first word takes about 14 s | Prompt prefill on the local model; a shorter context or prompt cache would help | measured |
| Rerun `test_controls` windowed at the base to confirm the mouse-aim failure predates this pass | Not rerun here | guess |
