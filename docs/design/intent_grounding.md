# Intent engine grounding: a traced model of Faultline as it stands

Read-only trace of `/Users/lecktang/Documents/gta-clone` on branch `milestone-1` (HEAD f54a4df).
Every claim cites `file:line`. "Inferred" marks a claim drawn from reading code, not from running it.

Physics runs at Godot's default 60 Hz. `project.godot` sets no `physics_ticks_per_second`.
The day is `World.DAY_SECONDS = 900` real seconds (src/world/world.gd:6), so one game hour is 37.5 s.

---

## 1. Verbs (`src/sim/verbs.gd`, docs/tracks/verbs.md)

### Data shape

- `Verbs.ROWS` is an ordered Array of 32 Dictionaries (src/sim/verbs.gd:8-42). Row order is priority: E and G take the first enabled row with that key (verbs.gd:7).
- Row schema (docs/tracks/verbs.md:128-130):
  `{id, key, label, target: {prop: bool}, held: {prop: bool} | absent, actor: {prop: bool}, require: {prop: reason}, crime, noise, duration, effect}`.
  - `target`/`held`/`actor` clauses compare `bool(props.get(k,false)) == want` (verbs.gd:108-112). `actor` defaults to `{"hidden": false}` (verbs.gd:71).
  - `require` keeps the option listed but disabled with a reason string (verbs.gd:119-123).
  - `crime` names a `Law.CRIMES` key (verbs.gd:142-144). `noise` is an `Events.noise` radius (verbs.gd:147-148). `duration` sets `actor.busy` after the effect (verbs.gd:146; verbs.md:86 notes it holds the actor after, not before).
  - `effect` is a static method name on `Verbs`, called by `Callable(Verbs, r["effect"])` (verbs.gd:145).
- Properties are flat Dictionaries answered by the target: `verb_props(actor) -> Dictionary` (verbs.gd:79-81). Examples: Humanoid (src/actors/humanoid.gd:217-222: `self`, `carrying`, `hidden`, `person`, `searchable`), Pickup (src/world/pickup.gd:80-89: `item`, `owned`, `price`, `affordable`, `for_sale`). Held items answer via `Items.def(id)` plus `item: true` (verbs.gd:100-105).
- Cars do not answer `verb_props`. `props_of` adapts `Car.interact_options` into a `drivable` prop (verbs.gd:82-86). Backlog verbs-2 (verbs.md:93).

### API and tick path

- `Verbs.options(actor, target) -> Array[{verb, key, label, enabled, reason, crime, target, held}]` (verbs.gd:64-76). One option per matching held thing (carried prop first, then distinct pocket ids, verbs.gd:90-97).
- `Verbs.perform(actor, verb, target, held=null) -> bool` re-derives options and runs the first enabled match (verbs.gd:129-134).
- `Verbs.run(actor, opt)` order: `Law.commit` first so the victim perceives the act, then the effect, then `busy`, then `Events.noise` (verbs.gd:138-148). The victim faction comes from `target.owner_faction` or `target.faction` (verbs.gd:143).
- There is no per-tick cost. Verbs are static and run only on demand. `options` is O(rows × held things) per call (verbs.gd:70-75).
- `actor` is typed `Humanoid`. Nothing in `options`/`perform`/`run` assumes the player. Effects gate toasts on `actor == Game.player` (verbs.gd:211-212, 227-228, 254-255).

### How effects reach other systems

Effects call the owning system directly, not through Events. Crime and noise are the only bus traffic.
- Law: `Game.world.law.commit` (verbs.gd:144). Economy: `deposit` (verbs.gd:186). Career: `wear`, `sleep` (verbs.gd:326, 331).
- World objects: `Door.set_open/locked` (verbs.gd:155-172), `Pickup.take` (verbs.gd:192), `Destructible.place/launch/shove/take_damage/ignite/soak` (verbs.gd:177-338), `Elevator.ride` (verbs.gd:341-346).
- Bodies: `Humanoid.carry`, `set_inside`, `sitting`, `heal`, `hunger`, `inventory`, `stolen` (verbs.gd:202-292).
- NpcBrain, from inside a verb: `_give` calls `receiver.get_node("Brain")._hold_against(...)` and decides that a hungry receiver eats (verbs.gd:219-226). verbs.md:80-83 flags this as a brain decision living in the verb.

### Callers today

- Player: `PlayerController` lists `Verbs.options` for its focus and itself and runs one (src/actors/player_controller.gd:65-67, 96, 100, 105, 165).
- NPCs: only two call sites, both `steal`. The shoplifter is at src/actors/npc_brain.gd:636 and the greedy wallet-finder at npc_brain.gd:1508.
- Destructible ejects a hidden occupant through `Verbs.run(..., "leave")` (src/world/destructible.gd:357).

### Extension points

- Add a row. Add a prop key to a target's `verb_props` or to `Destructible.KINDS`/`Items.DEFS` (verbs.md:105-125).
- Backlog: verbs-3 makes Talk a verb row and moves the give/eat decision into NpcBrain. verbs-5 has NPCs use verbs beyond shoplifting (verbs.md:94-96).

---

## 2. NPC behavior (`src/actors/npc_brain.gd`, `src/sim/population.gd`, `src/actors/humanoid.gd`)

### Body intents (what a brain may set)

`Humanoid` "has no will: a controller ... sets move_dir/gait/aim each tick" (humanoid.gd:3-4).
- Intent fields are `move_dir`, `gait` (WALK/RUN/SPRINT), `aiming`, and `aim_point` (humanoid.gd:46-49). Brains also set `sitting`, `restrained`, and `rotation.y` (npc_brain.gd:166, 171, 696, 1225).
- Actions are `fire_at(point)` (humanoid.gd:253), `swing()` (humanoid.gd:337), `carry`, `reload`, `select_weapon`, `enter_vehicle/exit_vehicle`, `set_inside`, and `add_item` (humanoid.gd:227, 431, 395, 522-530, 514, 502).
- `busy` freezes movement while a verb's duration runs (humanoid.gd:62-63, 165-166). NpcBrain never reads `busy`. It keeps writing `move_dir`, and the body ignores it (inferred).
- The body consumes intents in `Humanoid._physics_process` (humanoid.gd:140-186). It skips everything when `inside` (humanoid.gd:147-148).

### State enum

`State { ROUTINE, REPORT, FLEE, COWER, RESPOND, PURSUE, SEARCH, DEAD, SURRENDER, DETAINED, TALK, FOLLOW, AWAY, CONFRONT }` (npc_brain.gd:8).
- `_enter(s)` resets timers, aim, restraint, the talk partner, `_hits_left`, and sitting, then sets gait and speech per state (npc_brain.gd:161-188).
- `AWAY` has no tick branch in the match. It is driven from `_tick_inside -> _tick_away` (npc_brain.gd:509-511, 536-548).

### Roles as rows

`ROLES` maps role to `{reports, flees, cower, report_time, standing_hit, wanders?, shoplifts?, reaction?, burst?, burst_rest?}` (npc_brain.gd:53-64). The roles are shopkeeper, pedestrian, resident, guard, driver, fence, crew, and landlord. Speech lines are rows in `LINES` (npc_brain.gd:66-78).
- Role still branches in code. `role == "guard"` appears at npc_brain.gd:153, 264, 301, 306, 312, 316, and 323. `role in ["resident","pedestrian"]` appears at 335. `role == "pedestrian"` and `role == "shopkeeper"` appear at 338, 346, and 350. These are the leftovers of "roles differ only by data" (npc_brain.gd:3-4).

### Per-tick decision path and throttling

`_physics_process` runs every physics frame for every brain (npc_brain.gd:191-220):
1. DEAD returns. `_riding` runs `_tick_ride`. `body.inside` runs `_tick_inside`, which advances hunger and needs and checks whether the schedule moves it out (npc_brain.gd:509-522). A knocked body zeroes `move_dir`.
2. Perception is throttled. `_perceive_t` counts down by `PERCEIVE_INTERVAL = 0.2` s (npc_brain.gd:13, 204-207). Every brain starts at `_perceive_t = 0.0` (npc_brain.gd:111) and is never staggered, so brains perceive on the same frames, every 12th frame (inferred spike shape).
3. The state tick dispatches with `match state` (npc_brain.gd:208-220). It is not throttled.

Brains are built at world build. There are 8 authored NPCs plus `residents: 24` generated (src/world/level_micro.gd:341; src/world/world_builder.gd:108-127), plus traffic drivers (src/world/traffic.gd:30-33) and police units (src/sim/dispatch.gd:34-36). NYC uses 16 residents (src/world/nyc/nyc_level.gd:14).

### Perception

- Event-driven input comes from `Events.crime_committed -> _on_crime` and `Events.noise -> _on_noise`. `Law.arrested -> _on_arrested` is wired at npc_brain.gd:155-158.
- `can_see` checks range 24 m, a FOV dot unless within 4 m, and one sight ray (npc_brain.gd:225-236). `can_see_actor` is false for an `inside` body and sees through the actor's own car (npc_brain.gd:239-245).
- `_on_crime` sees the crime, remembers it, and emits `crime_witnessed`. It holds a grievance on the actor when the crime is against its faction or violent. A guard pursues. Others decide to report or not, modified by traits (`reports_all`) and loyalty `Life.strength >= LOYAL_AT`. Then a brave witness confronts, others flee or cower, or they REPORT (npc_brain.gd:248-283).
- `_perceive` (every 0.2 s): a guard runs `_look_for_suspects` against `Law.suspects()` (npc_brain.gd:322-325, 361-378). Others check surrender, vendetta, and `_maybe_chat`. A shopkeeper locks the faction doors against a hostile player. A pedestrian flees a hostile player within 8 m. A shopkeeper builds trespass and commits `trespass` itself after 5 s (npc_brain.gd:326-356).
- Only the player is evaluated for hostility in `_perceive` (`var player := Game.player`, npc_brain.gd:332-337). NPC-vs-NPC hostility arrives only through crimes and vendetta.
- Memory is `memory: [{kind, subject, pos, time, severity, strength?, from?, by?}]`, capped at 32 (npc_brain.gd:89, 465-468). Gossip (`_maybe_chat`) scans group `npc` for same-faction idle neighbors and retells at `RUMOR_DECAY` (npc_brain.gd:419-456). That is O(N) per perceiving resident, so O(N²) per 0.2 s worst case (inferred).
- Regard: `_hold_against` writes `opinions[actor]` for `Factions.INDIVIDUAL` members and faction standing otherwise (npc_brain.gd:403-407). `hostile_to` ORs both (npc_brain.gd:410-411).

### Schedules, errands, and story errands

- `Population.generate` makes rows `{id, name, role: "resident", faction: "civilian", pos, routine: [], schedule: [{at, do, place}], archetype, palette}` from `ARCHETYPES` templates (src/sim/population.gd:16-23, 26-48). `Population.current(schedule, hour)` picks the row (population.gd:58-63).
- `_entry()` is the single place the schedule is bent (npc_brain.gd:1327-1335). In priority order, `story` gives `{do:"story"}`, then tired or mourning gives home, then `_meet` gives sit at the meeting bench, else the scheduled row.
- `_tick_schedule` (npc_brain.gd:644-716) resets per-row scratch on a row or key change (650-658). Story errands win (659-661). A meal row picks a reachable food place (662-665). A hunger errand overrides stroll or sit (666-674). The shoplift sub-plan runs `_loot` (675-677). Then it strolls, or walks to `places[place]` and does `home/work` (set_inside), `sit` (seat assignment), or `shop` (dwell 2 s, then buy or steal, leave at 6 s).
- Story errands are `story = {do, until, ...}`, written by the Storyteller (src/sim/life/storyteller.gd:230, 262, 284, 308-309). They are dispatched in `_tick_story` to `perform`, `protest`, `fetch`, and `argue` (npc_brain.gd:1445-1462, 1470-1544). They are not saved (npc_brain.gd:103).
- `_meet` is a two-sided plan, written into both brains by `_plan_meet` (npc_brain.gd:1358-1378). It is also not saved.
- Needs: `sleep` and `lonely` rise per game hour, `_needs_sleep` uses hysteresis, and lonely triggers `_plan_meet` every `MEET_RETRY` s (npc_brain.gd:1338-1353). Hunger lives on the body (humanoid.gd:56) and rises in `_get_hungry` (npc_brain.gd:551-552).
- Vendors: closing time runs `_close_up` (door closed and locked directly, then inside and AWAY). Opening runs `_tick_away` (npc_brain.gd:526-548), gated by `Economy.HOURS` (src/sim/economy.gd:9).

### TALK, FOLLOW, CONFRONT

- TALK: `can_talk` (ROUTINE, REPORT, or FOLLOW, on foot, outside) gates it. `begin_talk` enters TALK and keeps `_pending_crimes`. `_tick_talk` faces the partner and ends past 5 m. `end_talk` returns to REPORT, FOLLOW, or ROUTINE (npc_brain.gd:935-969). Gists go to `talks` (8 kept) (npc_brain.gd:972-975).
- FOLLOW: `follow(actor)` sets `_following`, which takes effect at `end_talk`. `_tick_follow` keeps a 2.2 m gap and boards the leader's car within 4 m into `_riding` (npc_brain.gd:995-1036). Not saved (docs/tracks/dialogue.md:207).
- CONFRONT: entered from a brave witness, a vendetta, a mugging, or a brawling argument. `_tick_confront` gives up after a timeout or distance, sprints to 1.2 m, swings, and counts `_hits_left`. A mugging takes all of the victim's money directly, then `flee_from` (npc_brain.gd:1393-1441, 1238-1242).

### Does the brain call Verbs?

Only for `steal` (npc_brain.gd:636, 1508). Everything else writes body or world state directly (see the duplicates below).

### Persistence

`Humanoid.save_state` nests `"brain": Brain.save_state()` (humanoid.gd:546, 579-580). The brain saves state, memory, opinions, inside_place, routine_i, talks, sleep, lonely, mood_rows, mourning_until, and vendetta (npc_brain.gd:1547-1550). Load forces ROUTINE unless DEAD (npc_brain.gd:1564-1565). Lost on load: `story`, `_meet`, `_following`, `_pending_crimes`, `_case`, `_errand`, and `_loot`.

### Special cases that duplicate what verbs could express

| site | what it does by hand | verb that already exists or is missing |
|---|---|---|
| npc_brain.gd:598-607 `_buy_food` | money -=, `economy.deposit`, sfx, `_eat` with no pickup | `buy` + `eat` (verbs.gd:16, 33) for an abstract meal; needs a "buy meal" row |
| npc_brain.gd:636-641 | steals through Verbs, then hand-erases inventory and calls `_eat` | `eat` row `_consume` (verbs.gd:33, 231-237) |
| npc_brain.gd:1510 `_tick_fetch` | `wallet.take(owner)` gives a found wallet to the owner | `take` then `give` (verbs.gd:17, 20) |
| npc_brain.gd:1435-1441 | mugging moves all money directly; no robbery crime, only the brawl from damage | missing `rob` row with `crime` |
| npc_brain.gd:1483-1491 | busker tips move $1 per listener | missing `pay`/`tip` row (dialogue D5 bribes, dialogue.md:217) |
| npc_brain.gd:526-531, 541-543 | vendor closes and locks or unlocks the door directly | `close`, `lock`, `unlock` rows (verbs.gd:14-15, 11) |
| npc_brain.gd:691-700, 1472-1478 | sits by setting `sitting` and position | `sit` row (verbs.gd:25); verbs-5 |
| npc_brain.gd:686-690 | enters home or work by `set_inside(true)` | missing `enter` row |
| npc_brain.gd:338-341 | shopkeeper locks the faction doors against the player | `lock` row (needs `key_side`) |
| npc_brain.gd:356 | shopkeeper commits `trespass` itself | a crime the law could derive |
| npc_brain.gd:1040-1044 `strike` | `body.swing()` directly | no `attack` row; `break` uses swing semantics (verbs.gd:315-318) |
| verbs.gd:219-226 | the give verb decides that the receiver eats and raises regard | decision belongs in the brain (verbs.md:80-83) |

---

## 3. Dialogue (`src/sim/dialogue/*`, docs/tracks/dialogue.md)

### One turn

`Talk.say(line)` (src/sim/dialogue/talk.gd:76-97) runs `dialogue.context(brain, player)`, then `await backend.reply(context, line)`, then `dialogue.validate(raw, ...)`, then `dialogue.execute(reply, ...)`. It passes the returned gist to `brain.remember_talk`, then shows the bubble, HUD, and chat, and emits `Talk.replied`. If execution ended the talk, it calls `close()`.
- `Talk` is an autoload (project.godot:24). It polls the `talk` action (T) (talk.gd:30-34) and opens the nearest NPC within `TALK_RANGE` that `can_talk` (talk.gd:38-50). It pauses the player controller while open (talk.gd:62-66).
- It selects the backend at `_ready`. `FAULTLINE_LLM_URL` or the `faultline/dialogue/llm_url` setting picks HttpBackend if `probe()` answers, else ScriptedBackend (talk.gd:9, 16-27).

### Context builder

`Dialogue.context` returns `{npc, player, jobs, my_jobs, owes, buys_stolen, rent, time, place, sells, rumors, witnessed, talks, following, life}` (src/sim/dialogue/dialogue.gd:61-88). `life` adds traits, mood, feeling, because, tired, lonely, close_to, deaths, and storyteller headlines (dialogue.gd:92-107).
- Drift: the doc's context lists `"actions": [names whose precondition holds now]` (docs/tracks/dialogue.md:48). `context()` emits no such key (dialogue.gd:67-88). The model sees every action in the schema enum (http_backend.gd:66) without knowing which hold.
- `Dialogue.opinion` is the regard number. It reads personal opinions or faction standing, plus `Career.regard_bonus` for the player (dialogue.gd:54-58).

### ACTIONS rows

`ACTIONS: name -> {args: {arg: Variant.Type}, check: method name | "", run: method name | "", gist?}` (dialogue.gd:20-42). There are 18 rows: say_only, sell, give, refuse, lie, follow, stop_following, call_police, report, stay_quiet, attack, flee, offer_job, hire, turn_in, buy_stolen, pay_debt, rent.
- Exactly one action per turn.

### Validation boundary

`validate` is the only parser of backend output (dialogue.gd:248-273). It requires a Dictionary, a non-empty String line clipped to 240 chars, a known action, an args Dictionary, typed args with integral floats coerced to int (dialogue.gd:277-280), and a passing `check`. Any failure becomes `{line, action: "say_only", args: {}, degraded: reason}` (dialogue.gd:283-284).
- `_can_sell` requires the player's own line to name the item (`_asked_for`, dialogue.gd:301-318). This grounds model actions in player language.

### Execution

`execute` calls `run(args, brain, player)` and returns its gist, or the row's fixed gist, or `said "<line>"` (dialogue.gd:294-298). Effects reach systems directly. Effects that duplicate verbs:
- `_sell` takes money, deposits, and calls `Pickup.take(player)` (dialogue.gd:321-331). That is the `buy` verb at a haggled price.
- `_give` and `_buy_stolen` move inventory by hand (dialogue.gd:338-341, 455-463). That is the `give` verb in the other direction, without the regard change.
- `_rent` takes money, deposits, and calls `career.rent()` (dialogue.gd:488-494).
- `_attack` calls `brain.strike` (dialogue.gd:402-404). `_flee(threatened)` commits `assault` for the player (dialogue.gd:409-416).
- `_stay_quiet` drops held crimes (dialogue.gd:392-395). The promise is not recorded anywhere except the gist.

### Backends

- `DialogueBackend.reply(context, line) -> Dictionary`, possibly a coroutine. The base returns `{}` (src/sim/dialogue/dialogue_backend.gd:3-10).
- `ScriptedBackend` checks ordered `INTENTS` keyword rows and calls `_<intent>(context, said)` (src/sim/dialogue/scripted_backend.gd:7-42). It is deterministic and grounded only in the context (scripted_backend.gd:3-5).
- `HttpBackend` sends an OpenAI-compatible chat call with `response_format` built from `ACTIONS`. `item` and `job` are enums (src/sim/dialogue/http_backend.gd:54-71, 101-112). It falls back to scripted on timeout, transport failure, or an unreadable reply (http_backend.gd:136-156). The timeout is 20 s, with a 30 s backoff (http_backend.gd:8-10). Measured latency is a median of 6.2 s under load (dialogue.md:215).
- `DialogueTape.recording(inner)` and `replaying(turns)` answer lines in order. A mismatched line gets `{}`, which validates to say_only (src/sim/dialogue/dialogue_tape.gd:1-44). Tests use the scripted backend and tapes (tests/test_dialogue.gd:9, 134, 188, 225-231). The suite never contacts a real server (dialogue.md:107-108).

### Follow-ups relevant here

D1 is a threat crime row plus `Law.withdraw`. D4 persists FOLLOW. D5 adds bribes and `pay`. D6 adds NPC-initiated lines (docs/tracks/dialogue.md:211-218).

---

## 4. Goals (`src/sim/jobs/*`, docs/tracks/goals.md)

### Data shapes

- `Jobs.ROWS: id -> {title, giver: npc id, pitch, needs: {street_min, street_max, civic_min, opinion_min}, start: {give: [item], follow}, steps: [{text, check, ...args}], turn_in: {take, cut}, reward: {money, street, civic}, fail: [{check, ...}], limit: game hours, crime?, debtor?, debt?}` (src/sim/jobs/jobs.gd:6-45). There are six rows: delivery, errand, fetch, debt, getaway, and heist.
- `Career` (persist_id `career`) holds `rep {street, civic}`, `jobs: {id: {state: offered|active|done|failed, giver, step, since, collected, threatened}}`, `outfits`, and `rent_until` (src/sim/jobs/career.gd:18-24). It is a child of Economy (src/sim/economy.gd:19-21).
- `Goods` holds dealer stock, fence rates, the apartment row, and `dress` (src/sim/jobs/goods.gd:7-41).

### Steps as predicates

- `Career._check(c, j, player)` is a `match` over the predicate vocabulary: `npc_has`, `given_elsewhere`, `dead`, `detained`, `in_container`, `stolen_from`, `taken`, `collected`, `npc_near`, `inside`, `unlocked_closed`, `secured`, `away` (career.gd:197-240). An unknown check asserts (career.gd:239).
- Steps latch in order. Only `steps[j.step]` is checked each frame (career.gd:185-189). Fail predicates and the time `limit` are checked first (career.gd:174-184).
- A job changes state only through dialogue (`offer`, `hire`, `turn_in`) or this per-frame check (docs/tracks/goals.md:27-28). Being busted fails crime jobs (career.gd:262-265).

### Tick cost

`Career._physics_process` runs every frame over `active()` jobs (career.gd:167-189). Some checks scan groups (`given_elsewhere` scans `humanoid`, career.gd:203-206; `_prop_near` scans `nav_source`, career.gd:247-252). Cost is small while few jobs are active (inferred).

### Reputation

`add_rep` clamps and toasts (career.gd:38-43). `regard_bonus(role)` adds `rep[axis] * 0.5` to the regard of an NPC with that role (career.gd:15-16, 48-49). Reported player crimes cost civic `3 × stars` once per crime id (career.gd:255-259).

### Duplicates of verbs

`turn_in` moves items and money by hand (career.gd:114-124). It raises the giver's regard through `giver._hold_against` (career.gd:126), the same private call verbs use (verbs.gd:226).

### Extension points

Add a row. Add a `_check` case for a new predicate. Job givers are NPC ids, and `Jobs.offered_by(npc_id)` filters rows (jobs.gd:52-53).

---

## 5. Life (`src/sim/life/*`, docs/tracks/life.md)

### Data shapes

- `Life` (persist_id `life`, child of Economy, src/sim/economy.gd:22-24) has `relations: {"a|b": {kind, strength}}`, with ids sorted in the key (src/sim/life/life.gd:37-39, 56-57). `deaths: [{who, name, killer, time}]` (life.gd:41).
- `KINDS` gives strength, grief, and hate per relation kind (life.gd:10-16). `TRAITS` maps a trait to the behavior keys brains read through `NpcBrain.trait_value` (life.gd:20-28; npc_brain.gd:1280-1284). `OPPOSED` lists excluded trait pairs (life.gd:29).
- Seeding is deterministic. Traits come from `hash(persist_id + str(seed))` (life.gd:148-155). Ties come from shared schedule places, with home over work over bench, plus one seeded rival (life.gd:108-145). Seeding is deferred to after build, and load sets `_seeded` (life.gd:53, 210).
- Per-person state lives on the brain: `traits`, `sleep`, `lonely`, `mood_rows: [{why, amount, until}]`, `mourning_until`, `vendetta` (npc_brain.gd:93-102). Mood is the sum of live rows plus need penalties (npc_brain.gd:1287-1310).

### Event path

- `Events.damaged -> Life._on_damaged`. A tied witness who sees the attack holds it against the attacker, gets a mood row, and the attacker becomes a rival (life.gd:165-177).
- `Events.died -> Life._on_died`. It logs the death, then for each tie adds grief mood, a `death` memory, and mourning for CLOSE kinds. It holds the killer accountable at `standing_hit × murder severity × hate`, sets a vendetta for partner or family with the `avenges` trait, and calls `storyteller.note_violence()` (life.gd:182-202).
- Life writes into brains through underscore-private methods and fields: `_hold_against` and `_cfg` (life.gd:174, 199).

### Storyteller

- Persist_id `storyteller`. `tension` rises 6 per quiet game hour and drops 8 per violent act (src/sim/life/storyteller.gd:9-11, 92-107). On each beat, with probability `tension/100`, it fires one weighted eligible `EVENTS` row (storyteller.gd:103-104, 110-138).
- Row shape: `{min_tension, intensity, cooldown (game h), violent, weight}`, plus methods `_pre_<id>`, `_run_<id>`, and `_done_<id>` resolved by name (storyteller.gd:19-29, 118, 144, 157). `_pre_` returns a context or null. `_run_` mostly writes `brain.story` errands (storyteller.gd:228-231, 250-263, 280-286, 303-310) or pokes systems (`brain.mug` 327-330, `prop.ignite` 356-358, `body.die` 370-375). `_done_` is a world-state predicate (storyteller.gd:234-379).
- Tick cost: `_physics_process` does an integer compare per frame and a full beat once per game hour, every 37.5 s (storyteller.gd:76-88). `_free_residents` filters all residents and scans `flammable` per eligible check (storyteller.gd:190-195).
- Determinism: the rng is seeded `world_seed ^ 0x5eed` (storyteller.gd:56). It is asleep under the test runner (storyteller.gd:57-58). Tests wake it explicitly (tests/test_storyteller.gd:10).
- Persistence: tension, last_fired, beat, and the log with `data` emptied (storyteller.gd:382-394). Live errands do not survive a load because `story` is unsaved.

### Follow-ups

life-1: Law has no notion of defending someone. life-4: the `kind` trait has no behavior (docs/tracks/life.md:200-203).

---

## 6. Law, Events, Game, persistence, perf

### Events bus (`src/core/events.gd`)

Signals (events.gd:5-18): `crime_committed(crime)`, `crime_witnessed(witness, crime)`, `crime_reported(reporter, crime)`, `noise(pos, radius, kind, source)`, `damaged(target, amount, source, pos)`, `died(entity, killer)`, `prop_broken(prop, cause)`, `wanted_changed(level)`, `player_busted()`, `toast(text)`, `exploded(vehicle, pos, cause)`. There is no signal for verbs performed, talk turns, job state, relationship changes, or storyteller events. `Talk.replied` and `Career.changed` are local signals (talk.gd:6; career.gd:7).

### Law (`src/sim/law.gd`)

- `CRIMES: type -> [stars, severity]` (law.gd:9-21). `HARM` maps hit kind to crime (law.gd:23).
- `commit(actor, type, at, victim_faction)` builds `{id, type, actor, actor_id, position, stars, severity, victim_faction, time, outfit}` and emits `crime_committed`. Security is exempt (law.gd:57-67, 75-76).
- Law derives crimes from the bus: a gunshot noise becomes discharge, damage becomes assault, assault_officer, or brawl, a death becomes murder, and a broken owned prop becomes vandalism (law.gd:79-97).
- Reports open or raise a per-suspect case `{stars, last_known, unseen, reported, outfit}` and `dispatch` every security brain (law.gd:101-119). Cases decay by `unseen` time and close (law.gd:156-167). `arrest` and `close` call `stand_down` on guards (law.gd:171-190).
- Persisted with `_next_crime` and `_settled_below`. `after_load` re-dispatches (law.gd:193-219).

### Game and SaveSystem

- `Game` holds `world`, `player`, `sim_time` (advanced in `_physics_process` while a world exists), and the `_entities` registry. `register` asserts a unique `persist_id` and auto-erases on `tree_exiting` (src/core/game.gd:38-73).
- `SaveSystem.snapshot` calls `save_state()` on every registered entity, plus seed and sim_time. JSON is written with `Vector3` as arrays (src/core/save_system.gd:15-34, 70-75). `load_slot` rebuilds the world from the seed, then `apply` calls `load_state` by id, then `world.after_load()` (save_system.gd:48-67). Unknown ids warn and are skipped (save_system.gd:63-65).
- "Persistent entities are never freed during play; they change state instead" (save_system.gd:4-5; CLAUDE.md Conventions). `set_hour` calls `settle_into_schedule` on every NPC (src/world/world.gd:203-206).

### Perf budget

- `tests/test_perf.gd:7-36` drives the player car for 240 frames and asserts headless p95 < 4.0 ms (test_perf.gd:35-36). Budgets live in docs/QUALITY_GATES.md:8 ("28 NPCs + 4 traffic cars", last 2.18 ms). That row is stale: the micro level now has 8 authored NPCs plus 24 residents (level_micro.gd:341).
- Recent measurements: verbs track p95 3.69 ms at load about 7 (docs/tracks/verbs.md:59). Life track means were 4.11 ms (base) vs 4.28 ms (life) under load, "both exceed the 4.0 ms gate under this load" (docs/tracks/life.md:183-187). Headroom on a loaded machine is about zero (measured by those tracks, not by me).

---

## 7. Constraints for the intent engine

1. **Determinism in tests.**
   - Every random source is seeded from the world seed and an id: brains use `hash(id) ^ rng.seed` (world_builder.gd:124; npc_brain.gd:137), Population uses the world rng (world_builder.gd:108), traits hash id plus seed (life.gd:150), and the Storyteller uses `seed ^ 0x5eed` (storyteller.gd:56).
   - The Storyteller sleeps under `tests/run.gd` (storyteller.gd:57-58). An intent engine that generates goals must do the same, or be woken per test.
   - Language input must go through a `DialogueBackend`, so tests use ScriptedBackend or DialogueTape (talk.gd:9; dialogue_tape.gd:1-7). The HTTP path is async and nondeterministic (http_backend.gd:136-149). Its output must cross a `validate`-style boundary before touching the world (dialogue.gd:248-273).
   - Iteration order over `get_nodes_in_group` and Dictionaries is the build order. Sorting by `persist_id` is the existing idiom where order matters (life.gd:114).
2. **Persistence pattern.**
   - A new owner is a Node with `persist_id`, `Game.register(self)` in `_ready`, and JSON-safe `save_state/load_state`. Examples: Career, Life, Storyteller (career.gd:18, 29-30; life.gd:37, 46-47; storyteller.gd:38, 54-55).
   - Children of Economy get built on every level without touching the world builder (economy.gd:17-24; life.md:191).
   - Plans that reference nodes must store ids, not node refs. `story.wallet` holds a Pickup ref (storyteller.gd:262) and is exactly why story is unsaved (npc_brain.gd:103).
   - On load, state rebuilds from the seed first, so seeded content must not be saved twice (life.gd:108-112, 209-212).
   - Nothing persistent may be freed.
3. **Perf budget.**
   - Headless p95 < 4 ms with about 0 ms headroom under load (above). Brain ticks run per frame for 30+ brains, perception is unstaggered at 5 Hz (npc_brain.gd:204-207), and gossip is O(N²) (npc_brain.gd:424-441).
   - Planning must be event-triggered or amortized: one brain per frame, or per game hour like the Storyteller (storyteller.gd:76-88). Never scan groups per brain per frame.
   - Dialogue latency is 6 s median (dialogue.md:215). LLM planning cannot sit on any frame path. It must be awaited like `Talk.say` (talk.gd:84).
4. **Events bus.** Systems talk through `Events` (events.gd:2-3). Crimes must go through `Law.commit` so witnesses perceive them (verbs.gd:142-144; law.gd:57-67). An intent engine should emit and consume signals rather than hold references. New signals are additive. Today Life and verbs violate this by calling `brain._hold_against` directly (life.gd:174; verbs.gd:226; career.gd:126).
5. **Bodies have no will.** Only `PlayerController` or `NpcBrain` set intents (humanoid.gd:3-4). The engine decides in the brain layer and acts through `Verbs.perform` plus `_go_to` (npc_brain.gd:1116-1137), never by writing body fields from a system. The Storyteller already breaks this with `body.die` and `set_inside` (storyteller.gd:370-375).
6. **Data-first tables.** Verbs.ROWS, ROLES, Law.CRIMES, Jobs.ROWS, Dialogue.ACTIONS, Life.KINDS/TRAITS, Storyteller.EVENTS, and Population.ARCHETYPES are all rows. Behavior that needs code resolves by method name: verb `effect` (verbs.gd:145), dialogue `check/run` (dialogue.gd:271, 297), Storyteller `_pre_/_run_/_done_` (storyteller.gd:118, 144, 157), and the Career `_check` match (career.gd:198). Intents, commitments, and agendas should be rows of the same kind. "Add a row before adding a branch" (CLAUDE.md Conventions).

---

## 8. Seams where the intent engine attaches

### (1) NPCs acting through verbs

- **Primitive already there.** `Verbs.perform(actor: Humanoid, verb, target, held)` is actor-agnostic and returns whether the act ran (verbs.gd:129-134). `Verbs.options` gives availability plus a reason string for a planner to test preconditions (verbs.gd:64-76).
- **Executor pattern to generalize.** `_tick_shoplift` (npc_brain.gd:626-641) and `_tick_fetch` (npc_brain.gd:1496-1515) both run "`_go_to` the target until within reach, stop, `Verbs.perform`". One "do verb V on target T" step in NpcBrain replaces both and the duplicate list in §2.
- **Hook point.** `_entry()` (npc_brain.gd:1327-1335) and the `story` branch in `_tick_schedule` (npc_brain.gd:659-661) already let an override pre-empt the schedule. An intent queue slots in there.
- **Gaps.** The brain must respect `body.busy` (humanoid.gd:165-166). Rows are missing for enter, attack/strike, rob, pay/tip, talk (verbs-3), and buy meal. Targets are found by group scans (`interactable`, `door`, `nav_source`, `flammable`), which must be cached for cost.

### (2) Commitments as world objects

- **Commitment-shaped state today.**
  - Job instances with ordered step predicates, fail predicates, deadline, and giver (career.gd:20-21, 167-189, 197-240).
  - `_meet`, a two-party appointment written into both brains (npc_brain.gd:1265, 1376-1377).
  - `story` errands with `until` (npc_brain.gd:104).
  - `_following` (npc_brain.gd:932, 1000-1001).
  - `_pending_crimes`, a held intention to report (npc_brain.gd:114, 979-992).
  - `stay_quiet`, a promise recorded only as a gist (dialogue.gd:392-395).
  - Debts (jobs.gd:25-29; career.gd:145-162).
  - Storyteller `_done_` outcome predicates (storyteller.gd:155-157).
  - Of these, only Career jobs persist.
- **Seam.**
  - Lift `Career._check` into a shared predicate table that jobs, storyteller `_done_`, and commitments all use.
  - Put a registered `Commitments` node (persist_id, under Economy like Career and Life) holding `{id, kind, parties: [ids], terms, predicate, deadline, state}`.
  - Have Dialogue actions (`follow`, `stay_quiet`, `pay_debt`, `hire`) create commitment rows instead of private brain fields. Emit a new `Events` signal on kept or broken, so regard (`_hold_against`), mood (`add_mood`), and Life (`nudge`) react.

### (3) Language-to-plan

- **Boundary to reuse.** Backend output is proposed only. `Dialogue.validate` parses, coerces typed args, and runs a `check`, else it degrades to say_only (dialogue.gd:248-284). The HTTP schema is generated from `ACTIONS` (http_backend.gd:54-71), so a new row automatically constrains the model.
- **Seam.**
  - Add an ACTIONS row whose args encode a plan (for example, an ordered list of `{verb, target_id, held}` or a commitment template).
  - `check` validates each step against `Verbs.options` for the NPC actor (verbs.gd:64-76) and the current world.
  - `run` enqueues it on the brain (seam 1) or creates a commitment (seam 2).
  - Plans must be revalidated at execution time, because the world changes between turns.
  - Emit the missing `actions` list in the context (dialogue.md:48 vs dialogue.gd:67-88), plus visible verb targets by id.
  - Keep the `_asked_for` grounding rule (dialogue.gd:313-318).
  - Tests replay through DialogueTape (dialogue_tape.gd:36-44).
- **Constraint.** One action per turn today (dialogue.gd:257-273). A plan is one action with structured args, not several actions.

### (4) NPC agendas and factions with territory

- **What exists.**
  - `Factions` holds only `standing: {faction: {actor: float}}` and `owners: {entity_id: owner}` (src/sim/factions.gd:13-16). There is no territory. Only `civilian` judges individually (factions.gd:10).
  - "Factions with territory" is listed as future scope (docs/BACKLOG.md:64).
  - Spatial data: `places: {id: {pos, inside?, food?, seat?, seats?, face?}}` from the level (npc_brain.gd:85; level_micro.gd:352), interior AABBs (career.gd:33-35), the shopkeeper home AABB meta (npc_brain.gd:391-393; world_builder.gd:121), and business hours (economy.gd:9).
  - The only agenda generator is the global Storyteller (§5). Factions have no goals, and fence and crew are civilians by faction (level_micro.gd:283-289).
- **Seam.**
  - Territory as rows on Factions: faction to place ids or AABBs, persisted in its existing `save_state` (factions.gd:47-53).
  - Agendas as rows shaped like `Storyteller.EVENTS`, keyed per faction or per NPC role, with a `_pre_` that reads territory, standing, and Life ties, and a `_run_` that issues commitments (seam 2) to members.
  - Members execute through verbs (seam 1), and `NpcBrain._entry()` arbitrates schedule vs agenda (npc_brain.gd:1327-1335).
  - Trespass and hostility checks generalize the shopkeeper's `_in_home` trespass timer (npc_brain.gd:350-356) and door lock (npc_brain.gd:338-341) from one hard-coded role to any faction's territory.
  - Run agenda beats on the Storyteller's hourly cadence for cost (storyteller.gd:76-88).
