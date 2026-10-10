# Track ai2 (pass 2): police, traffic and residents together

Branch `worktree-agent-a86e5375ac2a3c9ee`, based on milestone-1 at ce1343f. It has milestone-1 (866466d) and ui2 (0c362e5) merged in, on the coordinator's instruction. Every fix below has a regression test that failed before the fix (measured, unless marked otherwise).

## What landed

**Patrol cars no longer deadlock behind yielding traffic (4.6g, 4.3.6).** A traffic car yielding to a siren now rolls at 4 m/s until it is 1.5 m right of its lane center, then stops at the curb. Before, it stopped in the lane. A patrol car that finds a slow car (under 4 m/s) on its route now passes it on the left. It edges over 1.2 m for a car at the curb, or moves 3.6 m into the oncoming lane for a stalled car. The shift follows a ramp of 0.5 m sideways per meter driven, and the route probe checks that ramp, so the car never commits to a pass it cannot make.
- `test_responding_unit_gets_past_a_yielding_car` reproduces the measured case: van car_traffic_2 at x=97.5 on the east road, unit from x=108. Before the fix it was still stuck after 12 s, with the van stopped in its lane for 11.1 s. After the fix the unit passes in 2.3 s. Reverting either `traffic_driver.gd` or `police_driver.gd` alone fails it.
- `test_responding_unit_passes_a_stalled_car` uses a driverless car in the lane. The unit passes in 4.6 s and does not move the car. It fails with the old `police_driver.gd`. A first version that shifted over time rather than over distance rammed the stalled car 13 m down the road.

**Patrol cars take part in junction claims (4.3.8).** `PoliceDriver` holds a `claim` and joins the `junction_user` group with traffic. `TrafficDriver.junction_free` is now static and checks every junction user. With the siren on, a unit claims the junction it is approaching. A traffic car that holds the claim but can still stop gives it up. Without the siren, the unit stops short of the junction until the junction is free.
- `test_returning_unit_waits_for_a_held_junction` and `test_siren_unit_takes_the_junction` both failed before the fix because the two cars shared the intersection. Both pass after.

**2-star arrests (4.3.1).** Security shoots at 3 stars or more (`LETHAL_STARS`), or at a suspect it heard fire within the last 30 s (`SHOT_MEMORY`). Otherwise it arrests.
- `test_two_stars_busts_a_stopped_driver`: before the fix there were 3 shots, the car dropped to 74 health, and there was no arrest within 45 s. After the fix the result is BUSTED with no shots fired.
- `test_two_stars_suspect_who_fires_draws_fire` fails if the heard-fire rule is removed.

**Explosions (4.3.2, 4.3.11).** An `explosion` noise sends non-guards running from the blast point, not from whoever caused it, for 4 s (`BLAST_FEAR`). A body within the blast radius plus 1 m is left alone by its brain for 0.6 s (`KNOCK_TIME`). Traffic drivers now panic at explosions as well as gunshots.
- `test_pedestrian_flees_a_distant_explosion`: before the fix the pedestrian 21 m away stayed in ROUTINE.
- `test_blast_push_survives_the_flee_brain`: the bomber stands behind the bystander. Before the fix the bystander was pulled from 5.0 m to 2.4 m from the blast. After the fix the closest it gets is 5.1 m, and it is 11.2 m away at 1.5 s.

**Errands (4.4b, 4.4c).** A meal row now goes to the nearest food place, but only when the resident can reach it within the row. The estimate is distance × 1.4 / walking speed, plus 6 s to buy. Otherwise the resident strolls instead. The hunger errand goes to the nearest food place with an open vendor. `_buy_food(place)` pays that place's vendor.
- `test_hungry_resident_pays_the_vendor_where_it_eats`: before the fix the resident walked to the shop and paid the shop. After the fix the resident pays the diner, which is the nearer place.
- `test_lunch_goes_to_the_food_place_within_reach` failed before the fix: the resident went to its assigned shop.

**Walking pace (4.2c).** NPCs walk at 1.4 m/s (`NpcBrain.WALK_SPEED`; the brain scales `move_dir`). On the road they walk at the full 1.9 m/s, so a crossing clears within its walk phase. `test_residents_walk_at_a_natural_pace` measured a median of 1.90 m/s before and 1.40 m/s after. The footstep and foot-slip tests still pass.

**Navmesh margin and corner posts (4.4a).** I deleted `_corner_posts` from `world_builder.gd`, and `path_desired_distance` went from 0.6 to 0.3. `test_no_resident_stays_stuck_outdoors` passes. Without the posts and with 0.6 it fails: Yara is stuck at (-35.9, -26.3). Raising `agent_radius` to 0.4 was worse. It jammed walkers in the diner aisle, on the road and at the lobby, and three population tests failed. `agent_radius` therefore stays at 0.3.

**Doors.** A walker within 1.3 m of an indoor place's door now steps in (`DOOR_REACH`). At 1.4 m/s, Ana stalled at the office stoop 1.1 m from the door point, which failed `test_worker_commutes_from_home_to_work`. Removing the rule fails that test again.

**Crosswalk with a car on it (4.4i, first half).** A walker at the curb does not step out while a car stands on the band. Before the fix, `test_walker_waits_for_a_car_on_the_crossing` had the walker step out to z=-3.4 and detour on the road. After the fix it waits, then crosses on the band at x=-24.0.

**3-star units entered at the same spot (4.6j).** This is the root cause of the leak the coordinator and ui2 reported. It is not leaked state. Dispatch deploys both 3-star units in the same frame. The physics query in `_clear_at` does not see a car that was moved in that frame, so both units entered at (-144.5, 1.8) and climbed onto each other. Whether the ram then happened depended on how the physics settled, and that varied with whatever ran earlier in the suite. `_clear_at` now also checks other units' positions directly. The ram test asserts that the units enter at different entries. With the fix reverted, that assertion fails even when the test runs alone, on both this branch and the merged tree. With the fix, the merged tree with ui2 passed 157/157, and 158/158 after the last commit.

**Removed `Sfx.play_at` (4.6c2).** Its last caller, the cash sound in `npc_brain.gd`, now calls `Sfx.play`.

## Tests changed (standing order 7)
- `test_occupants:test_guard_can_shoot_a_player_sitting_in_a_car` now stages 3 stars, because 2 stars now means an arrest.
- `test_economy:test_hungry_resident_detours_to_the_shop` now checks that the resident paid the shop or the diner, because the errand goes to the nearest food place.
- `test_economy:test_lunch_rush_fills_the_till` now counts the shop and diner tills together. The total went from 80 to 110 (measured). That is 10 purchases, against 9 before this track.
- `population.gd`: the worker lunch row runs 12.0 to 12.9 h (was 12.0 to 12.6), and the bench row runs to 13.3 h. At 1.4 m/s the shorter row left only 5 lunches. These are times only, so the seed draws do not change.

## Measured numbers
- `tools/check.sh`: no script errors.
- `tools/test.sh`, merged tree at the last commit: 158 passed, 0 failed.
- `tools/test.sh test_perf` at load 3.3: sim-only frame p50 1.37 ms, p95 2.65 ms, max 3.50 ms, under the 4.0 ms gate. During the work, at loads of 6 to 9, p95 ran from 4.3 to 7.1 ms. The hook let those runs through. Rendered frame time was not measured by this track.
- `WINDOWED=1 tools/test.sh test_police --shots evidence/shots`: 12 passed, 0 failed.

## Shots
- `docs/evidence/ai2_busted_at_two_stars.png` shows the officer at the 2-star driver's door with "You're coming with me." and the BUSTED banner, with no shots fired.
- `docs/evidence/ai2_three_star_ram.png` shows a 3-star unit with its light bar lit, nosed into the player's car.
- I tried a shot of the patrol car passing the van at x=90, but a filler building hid the road, so there is no visual proof of the pass. The pass is proved only by the test numbers.

## Deviations
- Walk speed is set in `npc_brain.gd` by scaling `move_dir`, and `Humanoid.SPEED` is unchanged. `humanoid.gd` is not on this track's write list, and the player never walks.
- Errands map a food place to its vendor by name: the vendor's faction equals the place id ("shop", "diner"). Adding a `"vendor"` field to the place rows needs an edit to `level_micro.gd`, which is outside scope.
- 4.4i is only half done. A walker who is already on the road when a car arrives still detours around it on the road. The existing route then aims back at the far end of the band, but no test covers the return to the band.
- The junction tests disable the other traffic. In a busy junction, a unit without its siren can be starved, because claims are first come, first served (inferred from one run where the unit waited behind four cars).

## Follow-up backlog rows

| id | owner | item | acceptance |
|---|---|---|---|
| 4.7a | ai | A walker caught on the road by a car on the band returns to the band and finishes on it | a walker that starts across and meets a stopped car reaches the far curb within 2 m of the band |
| 4.7b | ai | Non-siren junction claims have no queue, so a returning unit can be starved at a busy junction | a returning unit at the stop line gets the junction within 10 s with all four traffic cars running |
| 4.7c | characters | Move the 1.4 m/s walk into `Humanoid.SPEED[WALK]` and drop the brain-side scaling | NPC walk speed comes from one constant |
| 4.7d | world | Food place rows name their vendor (`"vendor": "shop"`) instead of relying on faction == place id | the brain reads the vendor from the place row |
| 4.7e | world/ai | The office stoop holds slow walkers 1.1 m short of the door point; `DOOR_REACH` hides it | a walker reaches the door point at 1.4 m/s without the reach rule |
