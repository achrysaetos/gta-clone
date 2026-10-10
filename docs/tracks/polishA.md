# Track polishA (pass 3b)

Status: partial. Every ACCEPTANCE item landed except 4.2l (rifle off-hand), which is parked with a measured reason. The two coordinator additions also landed: N3 (crossing scan) and goals-1 (patrol cars recognize outfits). milestone-1 was merged twice (6c7f527 and a5d4377).

## What landed

1. **Car fires use `Fx.fire`.** `CarFire` builds `Fx.fire` over the engine bay (`ENGINE_FIRE`) and over the whole husk after the blast (`BIG_FIRE`). `CarFx.flames` is deleted. `test_shot_up_car_burns_explodes_and_ignites_a_bin` now checks for shader flame tongues and smoke, and windowed, the flame-pixel share over the wreck. Without the change the check fails (measured). The windowed flame share is 0.117 (measured). Shot: `docs/evidence/polishA_car_fire_burning.png`.
2. **Junction queue for siren-less units (4.7b).** A patrol unit without its siren records when it reached the stop line (`PoliceDriver.waiting`, `waiting_since`). Only the head of the lane queues, within `STOP_LINE_QUEUE` (4 m). `TrafficDriver.junction_free` serves a waiting unit before traffic that arrives later. Traffic among itself is still first come, first served. `test_returning_unit_gets_through_a_busy_junction`: without the queue, 2 cross cars go first and the unit enters at 10.0 s. With it, only the car already at the line goes first and the unit enters at 7.3 s; walkers on the crossing hold that car (measured).
3. **N3: per-edge crossing index.** The lane graph carries `edge_crossings` metadata: for each edge, [crossing, s_in, s_out], sorted by arc length and built once per graph. A car checks the bands on its own edge and the next one. Past the known route it samples a straight tail, and only against crossings whose band rectangle meets that tail. `test_car_stops_at_a_red_crossing` covers bands on the current edge and on the next edge. It passes on both the old and the new scan, and it fails when crossings never stop cars (measured).
4. **goals-1.** `PoliceDriver._respond` re-acquires a suspect only when `Law.recognizes` them or the unit already had them in sight. It passes the body to `suspect_seen` so the description updates. This is the same rule as `NpcBrain._look_for_suspects`. `test_patrol_car_passes_a_suspect_in_other_clothes`: without the change the unit took the hooded player for the suspect in 184 of 418 in-view frames. With it, 0 (measured).
5. **Handling.**
   - **Skid marks.** `SkidMarks` is one node per world holding a ring of 96 pooled decals. Each rear wheel lays a mark every 0.45 m while sliding. A mark holds for 6 s, then fades over 4 s.
   - **Weight transfer.** The `Car.LEAN` row pitches and rolls the visual body from measured acceleration, capped at 0.06 rad.
   - **Handbrake yaw and speed-sensitive steering already existed.** The rear grip drops to 0.4x, and the steering lock falls to 0.22x at 22 m/s. Both are now tested.
   - **Measured numbers.** Peak yaw rate is 1.47 rad/s plain and 3.49 rad/s with the handbrake. Full lock is 0.55 rad at rest and 0.23 rad at 15.9 m/s. Pitch is +0.035 rad under throttle and -0.049 rad under the brakes. Roll in a left turn is -0.057 rad.
   - **Pool and draw calls.** After five handbrake turns, 96 marks are pooled and all fade after HOLD + FADE. Windowed draw calls peak at 132 during those turns (measured).
   - **Fail without the fix.** The lean and steer test fails with the lean removed and with a constant steer limit. The handbrake test fails with the rear grip drop removed (measured).
   - Shot: `docs/evidence/polishA_skid_marks.png`. The marks read faintly on dark asphalt.
6. **Characters (built by a delegate, reviewed and merged).**
   - **4.2h.** Surrender and cuffed are now `OVERLAYS` rows held over locomotion from `spine_02` up. Led 1.9 m, the left foot swings 0.78 m while the hands stay behind the back or raised (measured). Shots: `polishA_cuffed_walk.png`, `polishA_surrender_walk.png`.
   - **4.2i.** Every gun shot kicks the chest back through a `RECOIL` row on the `HitLean` modifier. Three shots give three kicks that lift the gun hand 0.05 to 0.07 m (measured).
   - **Reload.** The library has no reload clip, so reload is an overlay that lowers the gun with `Pistol_Aim_Down`. The gun hand drops from 1.42 to 0.92 m (measured).
   - **4.2j.** Turning in place uses a stepping fallback: the feet step round once the body is more than 60 degrees off them at rest. A 100-degree turn at rest steps. A 40-degree turn, or a turn while moving, does not (measured).
   - **Fail without the fix.** Each test failed before its fix (delegate's report, measured there).

## Numbers

- **Headless NYC driving p95 before N3.** Box 10.39 ms, nyc_full 22.23 ms, at load 7.7 (measured).
- **After N3.** Box 3.28 and 3.54 ms. nyc_full 4.54, 4.87 and 5.84 ms. These runs were at load 6 to 8, so nyc_full is still over the 4 ms gate (measured).
- **Index build.** 4 ms for the micro level and 110 ms for nyc_full (701 edges, 86 crossings), once per level (measured).
- **test_perf `test_frame_budget_while_driving` at load 7 to 8.** p95 was 2.97, 4.04, 4.18 and 4.75 ms across runs, so it is noisy around the 4 ms gate. The pre-commit hook allowed it under load. It needs an idle rerun (measured, cause inferred to be load).
- **Suite.** 205/205 at 57b9365 (measured). Each merge passed the pre-merge hook.

## Deviations

- **Narrower queue.** The first queue served every waiter, traffic included, in arrival order. That broke `test_chain`: the player's car sat behind a main-street car that queued third, and walkers on the sidewalk then boxed it in through the harness hazard check (measured with the full suite). The queue that landed covers only patrol units, which is what 4.7b asks for.
- **Nothing new was built for the existing handling.** The handbrake yaw increase and speed-sensitive steering were already in `car.gd`. I added tests and left the tuning alone.
- **Crash props and dents were not done.** "A crash that throws loose props and dents" was not built beyond the existing bumper and panel damage. The timebox went to N3 and goals-1.
- **4.2l was not done.** With the pistol aim holds, the left wrist would have to reach 0.62 to 0.99 m to the fore-end. The arm is 0.495 m long (measured by the delegate). Godot 4.7.2's `TwoBoneIK3D` did not move the arm. A custom two-bone modifier hit its targets with no error (measured). The gun asset has no fore-end marker in AssetMeta, and `weapons.py` is out of scope. The fix is a shouldered long-gun hold. That changes two assertions in `test_weapon_in_hand`: the barrel along the forearm, and the hands closer than 0.2 m.
- **Private reads.** The rig reads `Humanoid._reloading`, a private field, because `humanoid.gd` was out of scope.
- **Debug staging in the junction test.** The test sets `obstacle = 0.0` after teleporting cars. A car whose probe is stale (INF) claims a junction on its first frame even when another car is in front of it. That can deadlock the lane (measured in staging). See the follow-up table.

## Follow-up backlog rows

| id | track | item | done when |
| --- | --- | --- | --- |
| P1 | characters | 4.2l: shouldered long-gun hold with two-arm IK and a fore-end marker in AssetMeta (`weapons.py`); update the two `test_weapon_in_hand` hold assertions on purpose | the left palm sits within 5 cm of the shotgun pump, shot |
| P2 | ai | `TrafficDriver.load_state` (and any teleport) leaves `obstacle = INF`, so a car behind another can claim a junction before its first probe and deadlock the lane | a loaded save with two cars queued at a stop line never deadlocks |
| P3 | ai | Opposing straight-through movements share nothing, but one claim locks the whole junction; a conflict table would raise throughput | 4 cars through a junction measurably faster with no shared-box contact |
| P4 | vehicles | Crash throws loose props and dents panels beyond the bumper (brief item not done) | a 15 m/s hit into a bench throws it and a door panel shows a dent, shot |
| P5 | vehicles | Skid marks read faintly on dark asphalt; tune the decal color, or use normal and roughness | marks visible at default zoom in day and night shots |
| P6 | characters | The 4.2j turn step also fires after a teleport or load at rest; check windowed that it looks harmless | shot after a quickload shows no stray step |
| P7 | perf | nyc_full headless p95 4.5 to 5.8 ms after N3 (load 6 to 8); profile what remains (`_pedestrian_ahead` scans every humanoid per probe) | nyc_full driving p95 under 4 ms idle |

## Integration

Merged into milestone-1 at f54a4df (after life, pass 4).

- **Symptom.** `test_nyc.gd:test_walk_and_drive_the_imported_streets` failed with "walked down the 5th Ave sidewalk past the Flatiron". The run alone failed every time (5 of 5). The whole `test_nyc` file sometimes passed. Each parent passed alone (measured).
- **What the player hit.** `walk_to` got an empty nav path (`path=[]`). The player then steered in a straight line into the Flatiron's collider (`bin1016278`, contact normal -Z) and stopped at (-69.0, 144.5) (measured from slide collisions).
- **Which file.** With the base `traffic_driver.gd` swapped into the merge, the test passed. Swapping in the base `humanoid_rig.gd` or `car.gd` did not help (measured).
- **Root cause.** `_boot` waited a fixed 30 physics frames after `World.rebuild`. Godot 4.7 merges new nav regions into the map on a worker thread (`navigation/world/map_use_async_iterations` is true), which takes about 50 ms of wall time, not a number of frames. With the base driver, headless frames cost 1 to 2 ms, so the iteration that holds the NYC tiles landed at boot frame 29 to 31. That is a margin of 1 frame or less. The N3 crossing index made steady frames about 1 ms, and the one-time index build takes about 15 ms in frame 1. The iteration then landed at frame 38, after the walk had started (measured: per-frame map iteration ids and frame times, base against merge). The race was already in the test. polishA made the frames cheap enough to lose it.
- **Fix.** `tests/test_nyc.gd` `_boot` now waits, for at most 600 frames, until the map resolves the player's position to one of the new NavigationRegion3D RIDs. Waiting for the next iteration id is not enough: an iteration still in flight from the micro level lands first (ids before=2, after 30 frames=3, NYC=4; measured). No assertion changed. `traffic_driver.gd` is unchanged.
- **Regression.** I put the old `_boot` back with everything else from the merge, and the test failed ("walked down the 5th Ave sidewalk past the Flatiron"). I restored the fix and it passed. The fixed test also passes with the base `traffic_driver.gd` (measured).
- **Gates.** `tools/check.sh` is clean. `test_nyc` passed 3 runs in a row, 17/17 each. The full suite passed 238/238 at load 1.2 to 3.5, including test_perf (`test_frame_budget_while_driving` sim-only p95 2.11 ms, p50 1.49 ms, max 2.75 ms) (measured).
- **Already on the base.** `test_world.gd:55` (`test_every_door_leads_into_an_interior_and_back_out`) prints "SCRIPT ERROR: Trying to assign invalid previously freed instance" and still passes. It does this at f54a4df too (measured), so this merge did not cause it.
- **Watchdog.** The first full run at load 7.5 hit `tools/test.sh`'s 600 s alarm (exit 142) before test_traffic. I reran it with `LIMIT=1800`.
