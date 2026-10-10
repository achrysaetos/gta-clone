# Track: dialogue2 (pass 5)

Conversation that feels alive: replies stream into the bubble, NPCs speak
first, followers stay with you across a save, and the local model is measured
and tuned on 33 staged scenes. Scope was narrowed mid-run by the coordinator:
no new ACTIONS rows (meet_later, ride_along, bribe, threaten, ask_favor are
left to the intent-engine track). None of them had been built.

## What landed

### D2: streaming, measured

- `HttpBackend` asks llama-server for `stream: true` and reads the server-sent
  events as they arrive (`HttpBackend.SseReader`). `partial_line()` pulls the
  `line` value out of the unfinished JSON, and `DialogueBackend.partial` hands
  it to `Talk`, which writes it into the speech bubble and the chat box word
  by word. The action is parsed and validated only when the reply is complete.
- Three causes of the 7 s wait for a first word, each found by measurement
  (scratchpad probes against the live server, `timings` from llama-server):
  1. Godot's `JSON.stringify` sorts keys by default, so the schema put `line`
     last: the model wrote the action and args before a single spoken word.
     Bodies are now stringified unsorted.
  2. Every turn re-read the whole context (about 800 tokens). `Talk.open`
     now calls `backend.prefill(context)`: the server reads the NPC's context
     while the player types, and the reply only reads the clock, the
     available actions and the line (median 44 prompt tokens, from 809).
     Qwen3.5 is a hybrid model with recurrent state; llama-server can resume
     it only from the end of an earlier prompt. A prefill sent as a chat
     request ends in the template's closing tokens and was never reused
     (cache_n stayed at the system prompt), so the prefill goes through
     `/apply-template` and `/completion`, cut exactly at `NOW:`, where the
     reply's prompt goes on.
  3. Fields that change while the player types (`time`, `can`) moved out of
     the cached context into a trailing `NOW:` object, and talk gists lost
     their seconds-ago counter, so the prefix stays byte-identical.
- The schema is now one branch per action the world allows right now
  (`Dialogue.available`, below), action first, then the line, then the
  arguments, all required.

### Dialogue.available: validation projected onto the schema

`Dialogue.available(brain, player, line)` runs every action's precondition
over candidate arguments taken from the world (stock, pockets, fence offers,
jobs, crimes, memories) and returns `action -> {arg: [values]}`. `Talk` puts
it in the context as `can`; `HttpBackend.reply_schema(can)` turns it into an
`anyOf` with one branch per action, `const` action, its own args required and
string args enumerated. The model can no longer propose a stranger's silence,
a follow it may not do, or an item that is not on the shelf. Validation is
unchanged and still has the last word (prices stay free).

Also tightened: `_can_sell` refuses a price above the one the player named
("I'll give you $5" can no longer become an $18 sale).

### D6: NPCs speak first

`Openers` (`src/sim/dialogue/openers.gd`) is a table of rows read off the same
context a backend sees, so an opener can only say what the NPC knows:

| row | when | example (from the tests) |
|---|---|---|
| grief | a family member or partner died in the last 48 h (Life.deaths) | "Lena is dead. Ruth did it, and nobody's doing a thing." |
| witness | it saw the player commit a crime in the last 10 min | "Hey! I saw you smashing things up. I'm calling it in." |
| friend | opinion >= Dialogue.FRIENDLY; uses the name the player gave and the last talk gist | "Hey, Sam! Last time you said ..." |
| vendor | it sells something the player can afford; quotes halfway between list and floor | "Medkit, just $21 for you today!" |

`Talk` scans every 0.5 s for the nearest NPC within 6 m who can see the
player and can talk. Rate limits: one opener per 20 s overall, one per NPC
per 180 s, and an NPC with nothing to say is not asked again for 3 s. A chat
opened within 30 s starts with the opener in the transcript and passes it to
the backend as `you_said_first`. The player's name is learned in conversation
("my name is Sam", "call me Sam"), kept per NPC in `NpcBrain.player_name` and
saved. Openers are scripted lines, not model calls (see follow-ups).

### D4: FOLLOW persists

`NpcBrain.save_state` keeps the id of whom it follows and the car it rides
in; `load_state` restores both and re-enters FOLLOW.

## Live evaluation

`tests/dialogue_scenes.gd` now holds 33 staged scenes, each with the player's
line, the validated actions a good reply may carry (`expect`) and, for some, a
word the line must contain (`mention`). Every action in `Dialogue.ACTIONS` is
expected somewhere, and 9 scenes are refusal or no-action cases (lowball,
broke, stranger asks for silence, stranger asked to follow or give, no work,
renting while broke). `tools/dialogue_smoke.sh` runs them against the server
(or `--scripted` for the offline baseline), prints load before and after, and
writes the turns; `--typing 4` waits 4 s between opening the chat and the line,
as a typing player does, so the prefill counts.

Qwen3.5-4B Q4_K_M, llama-server at 127.0.0.1:8080. The machine was shared
with three other tracks the whole time: load average 7.5 to 10.6 during every
run (measured, printed by the script). No idle measurement was possible.

| run | change | valid / llm | proposed actions valid | expectations met | median reply | median first word | median prompt tokens |
|---|---|---|---|---|---|---|---|
| v0 | pass-4 prompt and request, streaming only | 22/33 (67%) | 14/25 | 25/33 (76%) | 8.7 s | 7.1 s | about 800 |
| v1 | unsorted schema (line first), prefill, action enum narrowed | 32/33 | 19/20 | 20/33 | 6.0 s | 2.3 s | 44 |
| v3 | + prompt rewrite, per-action anyOf schema | 33/33 | 22/22 | 22/33 | 7.2 s | 2.1 s | 44 |
| v4 | + action before line | 33/33 (100%) | 22/22 | 30/33 (91%) | 6.2 s | 2.8 s | 44 |
| final | + sell capped at the named offer (the fixture) | 33/33 (100%) | 24/24 | 30/33 (91%) | 5.6 s | 3.0 s | 44 |

The scripted backend meets 25/32 of the same scenes (one did not stage in that
run; fixed since). v2 is not in the table: the first request after the prompt
change re-read the system prompt under load, hit the 20 s in-game timeout and
the backend's 30 s back-off answered the next 15 scenes from the scripted
fallback. The eval now sets a 60 s timeout, since it measures the model.

What the rows show:
- Validation pass rate went from 67% to 100% because impossible actions are
  no longer representable, not because the model got better at rules.
- Line first is the fastest first word but the model talks itself out of the
  right action: a robbed shopkeeper said "I won't do that" and refused instead
  of fleeing. Action first costs about 0.7 s of first word under load and
  raised met expectations from 22 to 30.
- First word stays above the 1.5 s target under load 9 to 10. The probe of a
  fully cached prompt with line first measured 0.75 s at load 7 (scratchpad
  `cache_probe.py`). An idle rerun is needed for the target (follow-up).
- Remaining misses (final): quiet_stranger ("I won't say anything" with
  say_only; she still reports after the talk, so the world outcome is right
  and the line is wrong), saw_nothing (lie proposed with a line that admits
  seeing it), lie (refuse instead of lie; lie has no effect, so the world is
  the same). lowball is fixed: the model refuses, and validation now stops an
  over-charge anyway.

## Tests (tests/test_dialogue.gd, 17)

New tests; each was checked to fail with its fix reverted in place
(scratchpad `dialogue2/mutate.py`, measured):

| test | proves | mutants caught |
|---|---|---|
| a_reply_streams_into_the_bubble | a chunked SSE stream from an in-process server: the bubble shows "Twenty", "Twenty it", ... before the reply ends; the chat box shows them too; first word before the end; the sale runs from the finished JSON; the request asks to stream, offers sell but not attack, line before args | no partial lines; stream false; sorted schema; narrowing off |
| a_vendor_calls_out_a_deal_the_player_can_take | Marta calls out an affordable deal unprompted, between floor and list, in the HUD feed; does not repeat within 22 s; the chat opens on it; taking the deal charges exactly that | repeat allowed; vendor ignores money |
| witnesses_and_friends_speak_first | the witness confronts the player about the vandalism; Jonah waits out the 20 s gap, then greets; after the player says "My name is Sam" he greets "Hey, Sam!" | no rate limit; name not learned |
| a_mourner_mentions_the_death | a resident whose relative Ruth killed (unseen, both at home) names the dead and the killer | grief row off |
| a_follower_keeps_following_after_load | follow, save, load: still FOLLOW, and walks after the player | follow not restored |

Changed: `http_backend_talks_to_an_openai_compatible_server` now also checks
the prefill (`/apply-template` with her context, `/completion` cut at `NOW:`)
and that the reply's prompt starts with what was warmed (mutant: prefill as a
whole chat prompt, caught). `an_invalid_action_degrades_to_talk` gained the
"$5 offer sold at $18" case (mutant caught).

## Measured numbers

- `tools/test.sh test_dialogue`: 17/17.
- Full suite, before the shots and the final fixture: 242/243 at load 7.8 to
  9.0. The one failure is the perf gate `test_frame_budget_while_driving`:
  p95 7.67 ms against 4.0 ms (sim-only p50 3.85 ms). The player is in a car
  there, so `Talk.speak_first` returns before any work (inferred from the
  code). Needs the idle rerun.
- `test_recorded_model_replies_replay` now replays 33 scenes: 18.6 s at load
  8 (it took 2.6 s for 5).
- `test_chain.gd:test_theft_witness_pursuit_escape_persist` is flaky here. It
  failed "the escape left the street damaged" 5 times when run alone,
  including on pristine `git archive` copies of milestone-1 4af4104 and
  f54a4df. It passed in the full runs. Not caused by this track (measured on
  the pristine trees).

## Shots

- `docs/evidence/dialogue2_streaming.png`: Marta's reply mid-stream, "Twenty it" in the bubble and in the chat box.
- `docs/evidence/dialogue2_vendor_opener.png`: Marta calls out "Work Jacket, just $38 for you today!" unprompted, in the bubble and the feed.
- `docs/evidence/dialogue2_mourner_opener.png`: at 4 am a mourner tells the player "Dara is dead. Ruth did it, and nobody's doing a thing."

## Deviations

- Scope narrowed by the coordinator: no new ACTIONS rows.
- `Dialogue.available` and the `anyOf` schema were not in the brief; they are
  what raised the validation pass rate, and they are the shape the intent
  engine can reuse.
- The eval's `expect` sets accept more than one action where more than one is
  reasonable (a threatened debtor may pay or flee).
- `tests/dialogue_scenes.gd` turns the storyteller off while staging: random
  muggings made Jonah flee before the threat scene.
- Openers are scripted, not model-written.

## Language as plans: what helps, what blocks

Helps:
- One validation boundary. `Dialogue.validate` (src/sim/dialogue/dialogue.gd)
  is the only parser of backend output; every effect runs through `execute`.
  A plan step can be validated the same way.
- Preconditions are callable predicates per row (`ACTIONS[*].check`), and
  `Dialogue.available` already projects them onto the world. A planner can ask
  "what can this NPC do now, with which arguments" without a model.
- Constrained decoding from world state (`HttpBackend.reply_schema(can)`):
  the model cannot name what the world rules out. The same trick applies to
  plan steps (verbs, targets, places as enums from the world).
- `Dialogue.context` is plain data, and `DialogueTape` records and replays any
  backend; `tests/dialogue_scenes.gd` plus `tools/dialogue_smoke.sh` are an
  eval harness with expectations, ready for plan-level expectations.
- Persistent intent already exists in one place: `NpcBrain._following` (now
  saved). Commitments could follow the same save pattern.

Blocks:
- One action per reply, executed at once (`Dialogue.execute`). There is no
  sequence, no deferred step and no "later" in the schema.
- Effects are hand-written methods on `Dialogue` (`_sell`, `_pay_debt`, ...)
  that reach into Economy, Career and Law directly, not verbs on the verb
  table and not Events; the intent engine will want these as verbs.
- Gists (`NpcBrain.talks`) are free strings: a promise or deal leaves no
  structured record that the world could check or enforce later.
- `_can_sell`'s guards read the player's raw line (`_asked_for`, the named
  price). Language understanding is mixed into a precondition; a plan
  compiler should resolve "the medkit" and "$20" once, before validation.
- Arguments are flat typed scalars; a plan needs references to entities,
  places and times (`Dialogue.ACTIONS[*].args`).
- `Talk` (src/sim/dialogue/talk.gd) owns one conversation with the player.
  NPC-to-NPC talk and NPC-initiated commitments have no session object.

## Follow-ups

| id | item | why |
|---|---|---|
| D2b | Rerun `tools/dialogue_smoke.sh --typing 4` on an idle machine | first word measured only at load 7.5 to 10.6; the 1.5 s target needs idle |
| D7 | Let the model phrase openers (prefilled while the NPC approaches) | openers are scripted lines today |
| D8 | quiet_stranger and saw_nothing: the line promises silence while the action does not | say_only/lie lines can contradict what the NPC then does |
| D9 | A lighter turn for idle chatter (no schema, small max_tokens) | every turn pays for the full action grammar |
| D10 | test_chain escape damage fails on pristine milestone-1 here | needs an owner outside dialogue |
| D11 | `NpcBrain._plan_meet` indexes its own schedule with the friend's row (`schedule[Population.current(them.schedule, ...)]`), out of bounds spam under the live smoke | life track code, seen in the smoke logs |
