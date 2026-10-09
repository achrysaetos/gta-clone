# Track: gameplay (backlog 4.5)

Branch `worktree-agent-aba0db46cc93397a2`, from `milestone-1` at `bceddf8`.

## What landed

**2.11, no crossing creep.** Cars no longer creep through people on the stripes. A walker whose way is blocked by a stopped car walks around it: behind the car unless the front is much shorter (`BEHIND_BIAS`), using a corner it keeps until it reaches it, and its navigation agent re-paths once it is 1 m off its path. Only the car at the head of a queue may claim a junction. Without that rule, a car waiting behind another could take the claim and gridlock the box once crossing waits got longer. `tests/test_crossing.gd:test_no_crossing_deadlock_at_lunch` runs 120 s of lunchtime traffic and walkers.

**2.10, occupants.** A shot that enters a car can hit the seated driver (player or NPC). It hits when the shot's line passes within 0.4 m of the occupant's chest and inside the cabin (`Humanoid._occupant_in_line`). The car takes its damage as before. A driver who dies releases the pedal, so the car rolls to a stop with the body in the seat. Traffic drivers have the role flag `wanders`, so a driver who bails out strolls the sidewalks (level stroll points and crossings) instead of standing still. Tests are in `tests/test_occupants.gd`.

**3.2, NPC crime and per-suspect law.** `Law` keeps one case per suspect id: stars, last known position, unseen time and reported crime ids, plus a settled-below watermark per suspect. `Law.wanted` is now derived from the player's case, so the HUD reads it unchanged. Guards work one case (`NpcBrain._case`), take dispatches per suspect, report every suspect they see, and call `Law.arrest`. That closes the case and emits `Law.arrested`, plus `Events.player_busted` when the suspect is the player. Residents have the role flag `shoplifts`. When one is hungry and broke at an open shop, it walks to food on the shelf, steals it through `Pickup.interact` (a normal `theft` crime), and eats it. A wanted NPC surrenders when the officer chasing it is within 4 m and in view, is detained for 6 s after the arrest, then goes back to its routine. Cases persist through save and load, and guards are re-dispatched after load. Tests are in `tests/test_npc_crime.gd`.

**Combat feel.**
- `Fx.muzzle` draws an elongated glow plus the light.
- `Fx.tracer` is now a visible streak, not a 1 px line.
- `Fx.impact(pos, normal, surface)` takes its look from a `SURFACES` table: flesh spray, metal sparks with a small flash, stone sparks with a dust puff. Particles fade out.
- `Fx.blood` puts a decal on the ground under someone shot. Stains are capped at 24 and fade after 30 s.
- Shake is tuned through `Humanoid.SHAKE`: fire 0.1, punch 0.18, being hit 0.18 to 0.45 scaled by damage. Being hit used to cause no shake.
- A hit staggers the body (0.3 s at 35 % pace).
- Fists. The new action `melee` (F) punches, and so does `fire` while unarmed. The punch reaches 1.4 m within the facing arc, does 14 damage, knocks back 3.5 m/s and makes a `scuffle` noise.
- The new crime row `brawl` (1 star). `Law.HARM` maps the hit kind (`Humanoid.last_hit_kind`: `weapon` or `melee`) to the crime, so a punch is a brawl and not a 2-star assault. `brawl` is in `NpcBrain.VIOLENT`, so bystanders flee and report it.

For the rig (characters track), `Humanoid` now emits `hurt(amount, dir, kind)` and `attacked(kind)` (`gun` or `melee`). The existing `rig.flinch()` call stays, so nothing depends on rig internals. A punch animation should hook `attacked("melee")`. A detained NPC has `restrained = true`, which a cuffed pose can read.

## Shots (docs/evidence)

- `gameplay_npc_arrest.png`: the guard arrests the shoplifting resident at the shop door ("You're coming with me."). The player has no stars.
- `gameplay_fx_metal_sparks.png`: tracer, muzzle glow and sparks on a car door.
- `gameplay_fx_flesh_tracer.png`: tracer and blood spray on a pedestrian.
- `gameplay_blood_and_witness.png`: a blood stain on the sidewalk after a hit. The witness shouts and the guard responds.

## Measured

- Full suite: 74 tests. The gameplay tests all pass. `test_perf:test_frame_budget_while_driving` failed during this session under machine load average 9 to 13, which six agents share. A/B runs of `bceddf8` against this branch, alternated under the same load, gave base p95 5.8 / 5.8 / 7.8 ms against branch p95 5.6 / 7.5 / 9.5 ms. An earlier round gave base 11.6 / 14.1 / 7.4 ms against branch 4.7 / 5.2 / 7.7 ms. The difference is within noise, and both sides miss the 4.0 ms gate under that load. The gate was not loosened.
- Crossing deadlock test, longest stop per car: 6.4 / 5.6 / 4.1 / 9.7 s with every fix. With one fix reverted at a time:
  - no walker detour: 69 / 105 / 100 / 98 s, and a walker pinned for 68 s
  - no queue-head claim rule: 75 / 38 / 73 / 67 s
  - default `path_max_distance`: 6 / 28 / 25 / 23 s
- Every new test was run with its fix reverted in place, and it failed:
  - occupant: `the guard's shots reach the player through the car (hp 100)`, and the single-shot window test
  - pedal: car still at 26.3 m/s
  - wanders: the driver walked 0.8 m in 15 s
  - player-only law: no case, no arrest
  - no `shoplifts`: no theft
  - `HARM`: the punch logged as `assault`, wanted reached 2
  - blood: 0 stains
  - hurt shake: trauma 0.00
  - brawl not violent: the bystander did not run
  - stagger: 3.3 to 3.3 m/s

## Deviations

- `src/actors/traffic_driver.gd` is owned by the vehicles track. Exact edits:
  - removed `CREEP_SPEED` (old line 18)
  - removed `on_crossing()` and its doc comment (old lines 246-252)
  - removed the creep clamp in `_target_speed` (old lines 189-190)
  - removed the creeping branch in `_probe` (old lines 257, 273-274); the probe mask is always `VEHICLE | PROP | ACTOR` (old line 260)
  - outside the creep function, in `_target_speed` (old line 183): the junction claim also needs `obstacle >= remaining`, so only the queue head claims. Without it the deadlock test still fails (see above).
- `tests/harness.gd` is not in this brief's list. `_hazard_ahead` now also brakes for traffic cars ahead. With the creep gone, `test_chain`'s escape car rammed a turning traffic car and pinned it.
- `src/core/game.gd`: appended the `melee` action (F). The HUD help card (ui-audio track) does not list it yet.
- A windowed run of `test_npc_crime` failed once after save/load ("case survives save and load") during a 214 s run under heavy load. A second windowed run and every headless run passed. The cause is not found.

## Follow-ups

| id | item | owner | acceptance |
|----|------|-------|------------|
| 4.5a | `Pickup.take` toasts "+ Soda" to the player when an NPC steals | world | an NPC theft shows no player toast |
| 4.5b | Punch and cuffed poses from `Humanoid.attacked("melee")` and `restrained` | characters | the punch reads in a windowed shot |
| 4.5c | Help card lists F punch | ui-audio | the card shows the melee binding |
| 4.5d | Find the windowed-only failure of `test_npc_crime` after load | gameplay | 5 windowed runs pass |
| 4.5e | Guards could hand a lesser case to a second officer, and an NPC suspect could flee rather than walk on unaware | gameplay | a fleeing shoplifter is caught or escapes by sight |
| 4.5f | The perf gate is unusable while six agents share the machine | coordinator | the gate runs on an idle machine or measures CPU time |
