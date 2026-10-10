# Track: dialogue (pass 3, "say anything" part 2)

The player walks up to an NPC, presses T, types anything, and gets an
in-character reply. The reply can carry at most one action from a fixed table.
The simulation validates the action against the NPC's real state and executes
it through existing systems (Economy, Law, Pickup, NpcBrain). A backend never
touches the world directly.

## Design

### One turn

```
player line
  -> Dialogue.context(brain, player)       what this NPC knows, as plain data
  -> backend.reply(context, line)          {line, action, args}   (may be async)
  -> Dialogue.validate(raw, brain, player) unparseable or failed precondition -> say_only
  -> Dialogue.execute(reply, brain, player) effect through an existing system
  -> brain.remember_talk(gist)             persisted in NpcBrain.talks
  -> speech bubble + HUD feed + chat log
```

`Talk` (autoload, `src/sim/dialogue/talk.gd`) owns the session and the backend.
It polls the `talk` action (T) like PlayerController polls its actions, so
tests drive it with `h.tap("talk")`. `ChatBox` (`src/ui/chat_box.gd`) is only a
view: a transcript and a LineEdit.

While a conversation is open the NPC is in `NpcBrain.State.TALK`: it stops,
faces the player, and holds any crimes it was about to report. Perception keeps
running, so a crime in front of it breaks the conversation like it breaks any
routine. On close it goes back to REPORT if it still holds crimes, to FOLLOW if
it agreed to follow, else ROUTINE. The player's controller is paused while the
chat box has focus so typed letters do not walk the player.

### Context sent to the backend

```
{
  "npc":    {id, name, role, faction, mood, doing, hunger, money, inventory: [item]},
  "player": {id, name, opinion, hostile, wanted, money, armed, weapon},
  "time":   "16:30",
  "place":  nearest named place id, or "street",
  "sells":  [{item, name, price, lowest, stock}],      vendors only, from shelf pickups they own
  "rumors": [{how: "saw"|"heard", crime, who, who_id, from, ago_s}],   NpcBrain.memory
  "witnessed": [{id, crime, who_id}],                  crimes held for reporting right now
  "talks":  [{gist, ago_s}],                           NpcBrain.talks, newest last
  "following": bool,
  "actions": [names whose precondition holds now]
}
```

`mood` is the brain state (calm, wary when the player is disliked, scared,
reporting). `opinion` is the NPC's personal regard for individual-minded
factions and the faction standing otherwise, the same number `hostile_to` uses.

### Actions

Every row lives in `Dialogue.ACTIONS`. Args are typed; a missing or mistyped
arg fails validation. Thresholds are constants on `Dialogue`.

| name | args | precondition | effect (existing system) | crime |
|---|---|---|---|---|
| say_only | {} | always | none | no |
| sell | {item: String, price: int} | the player's line names the item; NPC is a vendor with an untaken shelf pickup of `item`; `price >= lowest` (list price x HAGGLE_FLOOR, better with good opinion); player can pay; NPC not hostile | player.money -= price, Economy.deposit(faction, price), Pickup.take(player) | no |
| give | {item: String} | item in NPC inventory; opinion >= FRIENDLY | moves the item: NPC inventory -> player.add_item | no |
| refuse | {} | always | none | no |
| lie | {about: String} | NPC has a memory whose crime or subject is `about` | none; the gist records the lie | no |
| follow | {} | opinion >= FRIENDLY; role is resident or pedestrian | brain enters FOLLOW after the talk | no |
| stop_following | {} | NPC is following | brain returns to ROUTINE | no |
| call_police | {} | NPC holds witnessed crimes | Events.crime_reported for each now | no |
| report | {crime: String} | NPC holds a witnessed crime of that type | Events.crime_reported for that crime | no |
| stay_quiet | {} | NPC holds witnessed crimes; opinion >= QUIET_MIN | drops the held crimes; Law never hears of them | no |
| attack | {} | opinion <= Factions.HOSTILE; NPC not restrained | brain ends the talk, faces the player, Humanoid.swing() | the NPC's hit is a brawl through Law._on_damaged |
| flee | {threatened: bool} | always | threatened: Law.commit(player, "assault", ...) and every NPC who sees it reacts through perception; else brain.flee_from(player) | assault by the player when threatened |

`stay_quiet` is an addition to the brief's list: withdrawing a report needs an
action whose precondition is the opinion threshold. `hire` (optional) is not
built.

Validation is the boundary: `Dialogue.validate` is the only place that parses
backend output. Anything that is not a Dictionary with a non-empty String line,
a known action name, args matching the schema and a holding precondition
becomes `{line, action: "say_only", args: {}, degraded: reason}`. A missing line
gets a role default.

### Backends

`DialogueBackend.reply(context, player_line) -> {line, action, args}`.

- `ScriptedBackend` (default and offline fallback): ordered intent rows
  (threat, keep quiet, buy/haggle, who did you see, follow, stop, police, give,
  greet), each a list of keywords. Replies are grounded only in the context.
- `HttpBackend`: OpenAI-compatible `/v1/chat/completions` (llama.cpp
  `llama-server`) with a JSON-schema `response_format` built from
  `Dialogue.ACTIONS` (action is an enum, `item` an enum of `Items.DEFS`
  ids), `chat_template_kwargs.enable_thinking = false`, and any leaked
  `<think>` block or code fence stripped before parsing. The fixed
  instructions go in the system message so the server's prompt cache reuses
  them; the user message carries a compacted context (empty fields dropped,
  rumors and talks cut to 3, rumors and stock phrased as sentences for a 4B
  model). The request is polled across frames, so the game keeps running; the
  chat box shows "thinking..." and the NPC a "..." bubble. A timeout (20 s),
  a dead server or an unreadable reply answers that turn with the scripted
  backend; after a transport failure the server is skipped for 30 s. `Talk`
  selects it only when `FAULTLINE_LLM_URL` (env) or
  `faultline/dialogue/llm_url` (project setting) is set and `GET /v1/models`
  answers. The suite never contacts a real server: the transport test answers
  from an in-process TCPServer.
- `DialogueTape`: records turns `{context, line, reply}` to JSON, and replays
  them in order as a backend, so a recorded conversation reruns
  deterministically.

### Conversation memory

`NpcBrain.talks`: up to 8 `{gist, time}` rows, saved with the brain. The gist
comes from the executed action ("bought Medkit for $20", "threatened me",
"asked me to keep quiet about the theft"), so it is deterministic for any
backend. The scripted greeting and the context refer to the latest gist.

## Report

Status: done against the brief and the coordinator's live-model update.
Branch `worktree-agent-ac23fe8074cb167c6`, based on milestone-1 at 0727248.

### What landed

- T (`talk`, appended to `Game.ACTIONS`) opens a chat with the nearest NPC
  within 3 m who can talk. The NPC enters `NpcBrain.State.TALK`: it stops,
  faces the player, holds any crime it was about to report, and resumes its
  routine (or REPORT, or FOLLOW) when the chat closes. The player's
  controller is paused and its interact prompt cleared while the chat box has
  focus, so typed letters do not walk the player. Esc or an empty Enter
  leaves without opening the pause menu.
- Replies show in a wrapping speech bubble, the HUD feed and the chat log.
- `Dialogue` builds the context, validates every backend proposal at one
  boundary, and executes the action through Economy, Law, Pickup and
  NpcBrain. `stay_quiet` is an added row (see Deviations).
- Backends: `ScriptedBackend` (default, tests, offline fallback),
  `HttpBackend` (llama-server, live), `DialogueTape` (record and replay).
- `NpcBrain.talks` keeps the last 8 conversation gists and saves with the
  brain; the scripted greeting and the model context bring them up.
- `tools/dialogue_smoke.sh` runs five staged scenes (`tests/dialogue_scenes.gd`)
  against the live server and writes `tests/fixtures/dialogue_live.json`;
  `test_recorded_model_replies_replay` replays it in the suite with no server.

### Tests (tests/test_dialogue.gd, 12)

Each was checked to fail under a mutation of the code it guards (scratchpad
`dialogue/mutate.py`: charge list price, keep held crimes, drop the opinion
threshold, skip preconditions, run the routine while talking, drop `talks`
from the save, drop the rumor source, drop the named-item sale guard, drop
the HTTP fallback). Measured.

| test | proves |
|---|---|
| t_opens_a_chat_and_the_npc_stops_to_talk | T opens, reply in bubble + feed + log, routine paused (< 0.3 m), player not moved by typing, Esc closes without pausing, NPC walks on (> 1.5 m) |
| haggling_moves_the_real_till_and_price | $5 lowball refused with the real floor ($18); $20 accepted: till +20, player -20 (not list $25), medkit taken off the shelf |
| a_friendly_witness_keeps_quiet | opinion 40 -> 25 after vandalism; asked to keep quiet, no report, Law has no case |
| a_stranger_witness_reports_anyway | opinion 0 -> -15; refuses; reports after the talk; Law opens a case |
| a_lenient_model_cannot_buy_a_strangers_silence | a backend proposing stay_quiet for a stranger is overruled by the threshold |
| a_threat_is_an_assault_others_witness | "Give me your money or else" records assault by the player; the NPC flees; a bystander remembers saw_assault and turns hostile |
| a_resident_names_who_they_heard_about | before the rumor: no names; after hearing it: names Ruth, Jonah as the source, and the deed |
| an_invalid_action_degrades_to_talk | unknown action, bad arg type, failed precondition, missing line, unrequested sale, non-object: all say_only with a reason; no money or items move |
| the_npc_remembers_the_last_conversation | gist "bought Soda for $3" survives save/load and is brought up next time |
| a_recorded_conversation_replays_exactly | record, rebuild the world, replay: same lines, same till and cash deltas |
| http_backend_talks_to_an_openai_compatible_server | in-process TCPServer: probe, schema + context + thinking-off in the request, validated sale runs, think/fence stripping, 0.5 s timeout falls back, dead server skipped |
| recorded_model_replies_replay | the live fixture replays to the same lines and validated actions |

### Measured numbers

- Suite: 170/170 (load 5.3). test_dialogue windowed 12/12; test_controls windowed 1/1.
- test_perf `frame_budget_while_driving`: p95 4.63 ms (load 5.4) and 4.03 ms
  (load 7.4) fail the 4.0 ms gate; it passed in the 170/170 run at load 5.3.
  Talk adds one `Input.is_action_just_pressed` per physics frame when idle.
  Needs the idle rerun.
- Live model (Qwen3.5-4B Q4_K_M, llama-server at 127.0.0.1:8080, final
  prompt, 3 runs x 5 scenes, machine load about 5): 15/15 replies came from
  the model (no fallbacks); 13/15 proposed actions passed validation. The 2
  rejected were `sell` on "What have you got, and how much?", stopped by the
  named-item guard. Latency min 5.1 s, median 6.2 s, mean 6.7 s, max 11.1 s.
  Per scene, all 3 runs chose the same validated action: haggle sell, menu
  say_only, quiet_friend stay_quiet, rumor say_only (naming Jonah and Ruth),
  threat flee.
- Earlier prompt revisions (recorded in decisions.tsv) failed in ways that
  shaped the final one: cutting `sells` to 3 hid the medkit; record-shaped
  rumors were ignored until phrased as sentences; free-text item ids
  ("Medkit") failed until `item` became an enum.

### Shots

- `docs/evidence/dialogue_chat_open.png`: Priya stopped, chat box, bubble, feed.
- `docs/evidence/dialogue_haggle.png`: haggle transcript, bubble over Marta, -$20.

### Deviations

- `stay_quiet` added to ACTIONS: withdrawing a report needs an action whose
  precondition is the opinion threshold. Withdrawal happens before the
  report reaches Law (held crimes are dropped); Law has no withdraw API and
  law.gd is outside this track's scope.
- A threat is recorded as the existing `assault` row (2 stars), not a new
  `threat` row, to stay out of law.gd.
- `hire` (optional) not built.
- Conversation memory is `NpcBrain.talks`, separate from `memory`, so gists
  do not spread as gossip or crowd out crime memories.
- `Talk` is an autoload (project.godot, append-only), since world.gd and the
  player controller are outside scope.
- Following is not saved; a loaded NPC returns to its routine.

### Follow-ups

| id | item | why |
|---|---|---|
| D1 | Law row `threat` (1 star) and `Law.withdraw(reporter, crime_id)` | a threat is not an assault; a report already filed cannot be taken back |
| D2 | Stream tokens into the bubble (`stream: true`) | 5-11 s waits; first words would land in about 1 s |
| D3 | Shorter prompt or a 2B model for idle chatter; keep 4B for actions | median 6.2 s under load |
| D4 | Persist FOLLOW across save/load | followers forget on load |
| D5 | Bribes: `pay(amount)` raising opinion through Economy | "here's $20, keep quiet" is the obvious next haggle |
| D6 | NPC-initiated lines (greeting the player by a remembered gist) | memory is only used when the player speaks first |
