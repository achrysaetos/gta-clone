# Track: vehicles (backlog 4.3)

Covers backlog 2.4 (police vehicle response) and 3.4 (car fires). Branch `worktree-agent-a404f01edf481b2f9`, based on `bceddf8`.

## What landed

**Car models.** The city now has four models: sedan, hatchback, van and police cruiser. All four come from the Blender pipeline (`tools/blender/assets/vehicles.py`), so they match the house style and needed no download. Each model is one row in `Car.MODELS` (asset, mass, engine force, top speed). Wheel hubs, headlight and taillight positions, collision boxes and the cruiser's light-bar lamps are read from `asset_meta.json`. Traffic rows in `level_micro.gd` pick a model with a `model` key. The parked cars in `data["cars"]` are built by `world_builder.gd`, which is outside this track's scope, so they stay sedans.

**Visible damage.** Below 60 health a car smokes, and below 30 the smoke turns dark and heavy. Paint darkens and loses its sheen as health drops. A hit with a speed change of 10 m/s or more knocks off the bumper on that end. Bumpers are now separate GLB nodes (`BumperFront`, `BumperRear`), and lost parts persist.

**Lights.** At night the headlights switch on as two spot lights plus an emissive lens. They are on only while someone is in the driver's seat. Brake lights glow when the car brakes against its motion or the handbrake is on at speed. The night rule is the one World uses for street lights.

**Car fire (3.4).** At zero health a car becomes a wreck and starts burning from the engine bay. The burning car heats nearby flammables through the existing fire system (`heat`, `IGNITE_HEAT`) and scares people with a `fire` noise. After `CarFire.FUSE` (7 s) it explodes. The blast does falloff damage and push to people, damages and pushes other cars (which can start a chain), adds heat to flammables, strips both bumpers and leaves a scorch decal. It then emits an `explosion` noise and the new `Events.exploded(vehicle, position, cause)`. When someone shot the wreck up, the explosion is committed as `arson` against that person, so witnesses see it through the usual crime events. The husk keeps burning for 25 s more. Fire time, exploded state and the scorch position persist.

**Police (2.4).** `Dispatch` (`src/sim/dispatch.gd`) builds patrol units from a new `police` key in level data. Each row names the stars that bring that unit out, so 2 stars sends one car and 3 stars sends two. Each unit is a police cruiser plus an armed officer. The officer is a guard-role `NpcBrain` with faction `security`, so arrest and pursuit on foot use the existing guard behavior. `PoliceDriver` (`src/actors/police_driver.gd`) drives the car. It has four modes.

- `PARKED`: the unit waits off the map, hidden, frozen and not processed.
- `RESPOND`: the car enters at the lane entry nearest the last known position that the player cannot see. It follows the lane graph (Dijkstra over the directed lanes) with the siren on. Within 28 m of a suspect in sight it drives straight at them. It stops 7 m short at 2 stars and rams at 3 or more. A car that runs out of lanes at an exit comes back in at another entry, as traffic does.
- `ON_FOOT`: next to a stopped suspect, the officer gets out and the brain takes over. Once the call clears or the suspect drives off, the officer walks back to the car and gets in.
- `RETURN`: when the wanted level clears, the car drives to the nearest reachable exit and parks.

The crew spots the suspect over the car roof out to 45 m and reports through `Law.suspect_seen`. Losing the police therefore follows Law's own search timer. Traffic now pulls toward the curb and stops when a siren comes up behind it (`TrafficDriver.yielding()`). Unit mode persists, and the car and officer persist as before.

**Siren.** The cruiser's light bar alternates red and blue lamps (emissive material plus an OmniLight each). The siren is a synthesized two-tone wail on an `AudioStreamPlayer3D` (`CarFx.siren_stream()`).

## Tests

| Test | Proves |
| --- | --- |
| `test_car_fire: test_shot_up_car_burns_explodes_and_ignites_a_bin` | Gunfire wrecks the car, it burns, it explodes 7.0 s after the wreck, a bystander is hurt and thrown back, a car 5.5 m away is damaged, a bin 2.8 m away catches, the arson is witnessed, and husk, scorch and lost parts survive save/load. |
| `test_car_fire: test_damage_shows_smoke_dents_and_lost_bumper` | Ramming a parked car by input loses the front bumper only, then the car smokes and its paint darkens. |
| `test_vehicle: test_headlights_at_night_and_brake_lights` | No headlights at midday, headlights at 22:00, and brake lights only while braking. |
| `test_vehicle: test_city_has_several_car_models` | At least 3 models drive the city, and every car's wheels sit on its model's AssetMeta hubs. |
| `test_police: test_patrol_car_answers_two_stars_and_chases` | 2 stars sends unit 1 only. It enters off screen with light bar and siren, comes within 35 m in 6.0 s, and is 5.3 m behind after a 134 m getaway. |
| `test_police: test_losing_the_police_clears_wanted_and_they_leave` | Hidden behind a building, the player loses the wanted level in 16.9 s, and the unit drives off and parks. |
| `test_police: test_officer_gets_out_at_a_stopped_car` | The officer dismounts at a stopped suspect and engages. After the call clears, he walks back and gets in, and the unit leaves. |
| `test_police: test_police_survive_save_and_load` | A responding unit keeps its mode, position and officer across save/load. The parked unit stays parked, and the responding unit still reaches the player. |
| `test_police: test_three_stars_brings_a_second_car_that_rams` | 3 stars sends both units, and one rams the suspect's car. The test fails with ramming disabled (`RAM_STARS = 99`). |

## Shots

- `docs/evidence/vehicles_car_fire_blast.png`: the fireball and debris. The bin catches and the neighbouring car is pushed.
- `docs/evidence/vehicles_car_fire_aftermath.png`: the burnt husk and the bin, both burning, at dusk.
- `docs/evidence/vehicles_police_dismount.png`: the cruiser with its light bar lit, and the officer out and engaging the stopped player car.
- `docs/evidence/vehicles_police_ram.png`: two cruisers at 3 stars, sirens lit, ramming the player's car.

## Measured numbers

All numbers were measured on an M1 shared with five other agents, at a load average of 6 to 12.

Headless `test_perf` p95 is above the 4.0 ms gate for both this branch and the base `bceddf8` under this load. The table shows interleaved A/B runs (ms), taken after parked units stopped processing.

| Run | Base p50 | Base p95 | Branch p50 | Branch p95 |
| --- | --- | --- | --- | --- |
| 1 | 2.24 | 4.21 | 2.36 | 4.20 |
| 2 | 2.27 | 4.55 | 3.13 | 5.36 |
| 3 | 3.42 | 6.25 | 3.84 | 6.42 |

The difference is within run-to-run noise. Before parked units stopped processing, the branch measured 0.3 to 1.3 ms higher at p50. That gap is why parked units now get `process_mode = DISABLED`.

Windowed `test_perf` draw calls rose from 812 (base) to 822 (branch), under the 1000 gate. Rendered p95 was 18.2 ms on base and 19.1 to 23.6 ms on the branch, both over 16.6 ms under this load.

The new GLBs have 1036 to 1380 triangles each. The civilian cars have 7 surfaces and the cruiser has 12. All four pass validation.

## Deviations from the brief

- **No CC0 pack was downloaded.** The models are generated in the existing Blender pipeline instead, for style consistency. The binaries added total about 0.3 MB.
- **Officers at 2 stars shoot rather than arrest.** The guard role fires at 2+ stars when armed and close, so a dismounted officer shoots the player's car. Bullets hit the car, which can be wrecked and explode. A stopped driver is arrested only at 1 star, through the existing guard path. Changing this needs `npc_brain.gd` (follow-up 4.3.1).
- **Police spotting lives in `PoliceDriver`, not the brain.** The guard brain sees 24 m from the seat, which is too short from a moving car. The crew reports through `Law.suspect_seen`, so Law's rules are unchanged.
- **The night rule is duplicated.** `Car._night()` copies World's street-light rule, because `world.gd` is outside this scope (follow-up 4.3.3).
- **Commits waited on the perf gate.** The pre-commit hook runs the full suite. Under the shared load, `test_perf`'s 4.0 ms headless p95 fails on the base commit too.

## Follow-up backlog rows

| # | Item | Owner | Acceptance |
| --- | --- | --- | --- |
| 4.3.1 | Guards and officers arrest a stopped driver at 2 stars instead of shooting the car (they now wreck it, and it explodes) | gameplay (npc_brain.gd) | an officer at a stopped 2-star suspect's car produces BUSTED, not WASTED |
| 4.3.2 | NPCs flee an `explosion` noise (the brain reacts only to `gunshot` and `fire`) | gameplay (npc_brain.gd) | a pedestrian 20 m from a car explosion flees |
| 4.3.3 | World exposes `is_night()`, shared by Car and street lights | world (world.gd) | one definition of night |
| 4.3.4 | Parked `data["cars"]` rows take a `model` key | world (world_builder.gd) | parked cars vary |
| 4.3.5 | Vehicle contact sheet shows hatch, van and police | look (tools/render_assets.gd) | contact_sheet_vehicles has 4 models |
| 4.3.6 | Police overtake a stalled, non-yielding car by using the oncoming lane | vehicles | a patrol car passes a car stalled in its lane |
| 4.3.7 | The headless perf gate is unreliable on a shared machine: run it serially or against a load-normalized baseline | coordinator | the gate passes on an idle machine and fails on a real regression |
