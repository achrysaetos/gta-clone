# Track life (pass 4)

Residents whose lives continue without the player. Everything here is data in
`src/sim/life/` that scales or redirects behavior the brain already has; no
event is a cutscene.

## Design

### Where it lives

`Life` (`src/sim/life/life.gd`, persist_id `life`) is a child of `Economy`,
the way `Career` is, so the world builder stays untouched. It owns the
relationship table, the trait lookup and the death log, and listens to
`Events.died` and `Events.damaged`. `Storyteller`
(`src/sim/life/storyteller.gd`, persist_id `storyteller`) is its child.
Per-person state (needs, mood contributors, vendetta) lives on the `NpcBrain`
and saves with it.

### RELATIONSHIP rows

One row per unordered pair, key `"a|b"` with ids sorted:
`{kind, strength}`, strength in [-100, 100].

| kind | seeded when | start strength | grief on death (mood) | hate for the killer |
|---|---|---|---|---|
| family | same home place | 70 | -60 for a day | x4 |
| partner | first two residents (by id) of a home | 85 | -70 for a day | x5 |
| friend | same bench in their schedules | 45 | -35 for a day | x2.5 |
| coworker | same work place | 25 | -15 for a day | x1.5 |
| rival | one seeded coworker pair per world | -40 | none (mood +10) | x0 |

Changes: a resident who sees someone hurt a person they relate to (positive
strength) loses regard for the attacker scaled by that strength, and the
attacker becomes their rival if both are residents. A resident who steps in
for a victim (brave confront) becomes their friend (+20). Residents who sit
together on a bench strengthen the tie (+2 per sitting) and form a friend row
if none existed. A domestic argument costs the pair 15.

### TRAITS table

Each resident gets one or two traits from a hash of its id and the world
seed. A trait is a row of multipliers and flags over weights the brain
already uses.

| trait | effect |
|---|---|
| brave | confronts the attacker of a violent crime instead of fleeing (CONFRONT state: close in and swing) |
| timid | flees from any crime it sees, including theft; reports after 2x the delay |
| greedy | shoplifts when hungry even with money; mugs in storyteller events; keeps a found wallet |
| kind | no behavior of its own yet: a found wallet goes back unless the finder is greedy, so kind only rules greedy out (OPPOSED) |
| gossip | chats every 2 s instead of 8 s, at 2x range, and retold rumors keep 0.8 instead of 0.5 |
| hothead | a domestic argument becomes a brawl; seeks revenge on the killer of family or partner |
| lawful | reports every crime it sees, even by friends and even types its role ignores; never stays quiet in dialogue |

Without lawful, a resident does not report a crime by someone it relates to
with strength >= 40 (loyalty).

### MOOD

`NpcBrain.mood()` in [-100, 100] = sum of live contributors:
- needs: hunger above 65, sleep debt above 70, loneliness above 60 each cost
  up to -20;
- events: rows `{why, amount, until}` appended by Life (grief, a witnessed
  crime against a friend, being mugged, a performer's tune, a protest);
- relationships: grief rows come from them.

Dialogue gets the number, a word (grieving, miserable, low, ok, good) and the
top contributors as reasons.

### NEEDS

Hunger exists (body.hunger). Added on the brain, saved with it:
- sleep (debt 0..100): +100 per 16 h awake, -100 per 8 h inside at home. Over
  80 while the schedule says stroll, sit or shop: go home and stay in until
  the debt is under 20.
- social (loneliness 0..100): +4 per hour; -60 per hour sitting within 1.6 m
  of the friend met, -25 per chat (residents with nothing to tell chat only
  once loneliness passes 30). Over 60 while the schedule says stroll
  or sit: pick the strongest friend or family member who is outdoors and free,
  and both go to the free park bench nearest the friend and sit together.

### Death ripples

On `Events.died` of a resident, Life records `{who, killer, hour, day}` in its
death log. For every related resident: a grief mood row for a day, a
`mourning_until` one day ahead (work and stroll rows become home rows for
that day, meals stay), regard of the killer drops by `standing_hit x hate`
from the table above, and a hothead family member or partner takes a
vendetta: on seeing the killer it enters CONFRONT. The death enters the
brain's memory (`kind: "death"`), which gossip spreads like any rumor and
dialogue context lists as `mourning` and `deaths`.

### STORYTELLER

A tension value in [0, 100]. Every game hour (a beat):
- quiet hour (no violent crime anywhere): tension += 6;
- each violent crime since the last beat (from anyone, player included):
  tension -= 8 (the neighborhood is already shaken);
- with probability tension / 100 it fires one EVENT row whose `min_tension`
  <= tension, whose cooldown has passed and whose precondition holds,
  weighted by `weight`; tension then drops by the row's `intensity`.

| event | min tension | intensity | cooldown h | violent | runs through | state change checked |
|---|---|---|---|---|---|---|
| street_performer | 0 | 5 | 10 | no | a resident on the street sits at the bench nearest them (within 30 m) and plays; people within 8 m tip $1 and gain mood | performer sat down and played |
| lost_wallet | 0 | 5 | 16 | no | the owner's cash goes into an Economy account named after them and drops as an owned cash Pickup (the till mechanism); the nearest resident within 30 m walks to it: greedy steals it (verb steal, a theft crime), anyone else hands it back (+20 tie, owner mood +15) | wallet taken |
| protest | 20 | 10 | 48 | no | the 4 free residents nearest the park (all within 45 m) walk to the fountain and chant for an hour | 3+ of them at the park |
| domestic_argument | 25 | 15 | 24 | if hothead | a family or partner pair on the street within 30 m meets and argues for 6 s; tie -15, both moods -15; a hothead then lands one blow (Law brawl) | tie strength down |
| mugging | 40 | 30 | 24 | yes | a greedy resident sprints at a resident within 15 m, swings (Law brawl), takes their cash and runs | victim money down, or the mugger's blow is on the books (a victim can get away) |
| house_fire | 45 | 30 | 48 | yes | the flammable prop nearest a home door ignites (Destructible fire); no crime, nobody set it | prop burning |
| old_age | 30 | 25 | 168 | no | a retiree dies (Humanoid.die, no killer); ripples as above | body dead |

"Free" residents for errands are on the street, in ROUTINE, on a stroll or
sit row (not at a meal: the diner locks people in at closing) and 25 m or more
from any fire. These rules came from the week test: errands that sent people
across the map or out of a locked diner did not finish.

The storyteller sleeps under the test runner (`tests/run.gd`) so other
suites keep a scripted neighborhood; `test_storyteller` wakes it.

Not built: `new_resident` (spawning a persistent resident needs the world
builder and a respawn-on-load path) and `car_crash` (vehicles scope). Old age
is capped at once per game week so the population does not drain fast.

Each fired event appends `{id, hour, day, tension_before, tension_after,
who, check}` to the log; the journal shows the last few as a neighborhood feed.

## Report

Status: done against ACCEPTANCE except new_resident and car_crash events
(not required: 7 distinct events fire in the week test, 5 needed).

### What landed

- `src/sim/life/life.gd`: relationship rows seeded at world build from shared
  homes, workplaces and benches (one rival pair per seed), traits from a hash
  of id and seed, harm-seen and death ripples, death log. Persisted
  (`life` entity); traits are rebuilt from the seed.
- `src/sim/life/storyteller.gd`: tension, 7 EVENT rows, log, headlines.
  Persisted (`storyteller` entity; the log keeps ids and times).
- `NpcBrain`: traits read through `trait_value`; CONFRONT state (brave
  witness, hothead revenge, mugging); loyalty (no report on someone tied >= 40
  unless lawful); gossip cadence, reach and rumor strength; greedy shoplifting
  with money; sleep and loneliness needs; mood rows; mourning; story errands
  (perform, protest, fetch, argue). New fields save with the brain.
- `Dialogue.context` gains `life`: traits, mood number, feeling word, top
  reasons, tiredness, loneliness, four closest ties (with dead flag), the last
  three deaths (killer, hours ago, what they were to me) and three headlines.
  `_mood` says "grieving" while mourning.
- Journal page: "Around the neighborhood" with the last four headlines.
- goals-2: `Pickup.verb_props` never marks a till `for_sale`
  (`src/world/pickup.gd`, one line, outside SCOPE because that is where the
  bug lives).

### Tests

- `tests/test_life.gd` (10): till regression (failed before the fix: E paid
  the player $60 and emptied the till), seeded ties and persistence, friend
  hurt -> rival, brave confronts vs timid flees, gossip tells 3 vs 1 in 6 s
  with 0.8 vs 0.5 strength, lawful reports a relative while a loyal relative
  keeps quiet, death ripple (mood -80, mourning, regard -100 vs a stranger's
  0, hothead vendetta lands a blow, dialogue lists the death, mourner stays
  home through a work hour), tired resident goes home at 14:00 and sleeps,
  lonely friends sit on one park bench and the tie grows.
- `tests/test_storyteller.gd` (2): a week with the player idle (168 beats,
  about 17 s headless): 7 distinct events, each verified done, none inside
  its cooldown, tension rises every quiet hour and falls after violence, each
  event spends tension, the journal shows the latest headline. The second
  test checks the storyteller sleeps under the runner.
- Mutations (measured): disabling loyalty fails "the loyal one kept quiet";
  disabling brave confront fails all three confront checks.

### Evidence

- `docs/evidence/life_journal_news.png`: journal with the neighborhood feed.
- `docs/evidence/life_house_fire.png`: a bench burning by the NW apartments
  (help card still up in the first seconds of the run).
- `docs/evidence/life_mugging.png`: crowd scattering after a mugging.
- `docs/evidence/life_park_bench.png`: the lonely resident on the park bench.

### Perf

Headless `test_perf` p95, alternating base (a5d4377) and this branch at load
5.6 to 6.9 (measured): base 4.00, 4.12, 4.04, 4.11, 3.95, 4.41 ms; life 4.36,
3.98, 4.44, 4.02, 4.38, 4.49 ms. Means 4.11 vs 4.28 ms: up to about 0.2 ms
(inferred, within the noise of a loaded machine). Both exceed the 4.0 ms gate
under this load; the coordinator's idle rerun decides.

### Deviations

- `Life` hangs off `Economy` (like `Career`) so the world builder is untouched.
- The storyteller detects the test runner by the SceneTree script path.
- `src/world/pickup.gd` edited for goals-2 (one line).
- Brave CONFRONT sprints: at run speed a witness never caught a fleeing mugger.

### Follow-ups

| id | area | item | status |
|---|---|---|---|
| life-1 | law | A brave witness's blows are brawls the law books against the hero; Law has no notion of defending someone | todo |
| life-2 | life | new_resident event: spawn a persistent resident from a Population row and respawn it on load | todo |
| life-3 | vehicles | car_crash event through traffic (needs a TrafficDriver hook) | todo |
| life-4 | life | kind trait has no behavior of its own (give food to a hungry friend) | todo |
| life-5 | brain | Flee lines say "He's got a gun!" for any violent crime, including a mugging with fists | todo |
| life-6 | economy | Residents at the diner at closing are locked in and walk into the door (seen in the week test) | todo |
