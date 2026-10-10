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
