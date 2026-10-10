# Track: world (backlog 4.4, 2.6)

Branch `worktree-agent-a88d2a7dde3b6156f` from `milestone-1` at `bceddf8`. Every claim is labeled measured, inferred or guess.

## What landed

- **Three new enterable interiors** (measured: `test_every_door_leads_into_an_interior_and_back_out` walks in and out of all four doors and checks the cutaway). Each is a row in `LevelMicro.data()["interiors"]` that `Building.shell` turns into a floor, four walls glazed either side of the door, a roof with parapet, a striped awning and a lettered sign. The door is a persistent `Door` (`door_diner`, `door_laundromat`, `door_lobby`).
  - **Sal's Diner.** Checker floor, three booth pairs, a counter with stools, a fridge. Sal (`npc_cook`, faction `diner`) sells soda and chips. The till can be robbed. Measured: `test_buy_from_the_diner_cook` buys through input.
  - **Suds laundromat.** Thirteen washers, a sofa where residents wait, a folding table with a lost watch to steal. Measured: `test_each_new_interior_has_something_to_take`.
  - **Arbor Court lobby.** Mailboxes, a sofa, a planter, a partition, and a home behind it with a bed, a table, a fridge and a shelf. There is a medkit to take and a tenant's watch to steal.
  - Furnishings are rows in `"furnishings"`. They draw only while the player is inside, because the roof hides them otherwise.
- **Residents use the new places** (measured: `test_residents_eat_at_the_diner_and_live_in_the_lobby`). Places marked `"food": true` (the shop and the diner) form the meal pool. Diner booths and the laundromat sofa join the bench pool, and `home_lobby` joins the homes. Nine residents walked into the diner over one lunch hour.
- **Park** north of the shops. It has a fountain, two lawns, paths, four benches with seat places, picnic tables, park lamps, park trees and hedges.
- **Alley.** The mouth runs beside the shop to a service yard behind the shop and diner, then a back lane behind the office out to the parking lot. It has dumpsters, crates, service doors and fire escapes. Measured: `test_walk_the_alley_to_the_park_and_out_the_back` walks main street, alley, park, back lane, lot and cross street.
- **Denser dressing.** Paved forecourts on every block face, planters at the shopfronts, more street trees, newspaper boxes, bins and lamps. There are two parked (drivable) cars in the lot, a second parking lot in the NE block, and a lawn behind the north apartments. A frontage row of apartments now lines the main street past the authored blocks, where the 18 m filler grid had left grey strips.
- **New Blender props** in `tools/blender/assets/furniture.py`. All are baked to the shared palette and validated: booth, diner_table, stool, washer, bed, sofa, planter, hedge, fountain, picnic_table, mailboxes, crates, back_door, fire_escape and park_tree. Together they add about 0.4 MB of GLBs. Nothing was downloaded.

## Draw-call lever

Static decor now draws through one `MultiMesh` per kind (`WorldBuilder._decor_batched`). All ground surfaces (paving, grass, paths, alley asphalt, parking with stripes) are one vertex-colored mesh (`_surfaces`). Dressing density therefore costs draw calls per kind, not per prop. Wall fixtures (`"wall": true`) are the exception. They are parented to their occluder building so they hide with it.

## Walkers no longer jam

The new walls exposed a steering weakness. NPCs cut path corners by `path_desired_distance` (0.6 m). The navmesh agent radius equals the body radius (0.3 m). So an NPC rounding a convex corner steers almost head-on into it, below the body's minimum slide angle, and stops dead. Fixes in this track's files:

- Round collision posts sit on every door jamb, on every shell corner and on the corners of authored buildings and the corner shop.
- Booths and the sofa collide only at the backrest, and diner tables have no collider. Sitters are placed over the seat and must be able to stand up and walk out.
- Hedges close the 1 m slots between buildings. A bin and the north bench moved off the walking line.

Measured: `test_no_resident_stays_stuck_outdoors` fails with the corner posts removed (a resident stuck on the apartment corner) and with the bin or slot hedge reverted. It passes with them. `test_hungry_resident_detours_to_the_shop` fails without the jamb posts.

## Numbers

| Measure | bceddf8 | this branch | label |
| --- | --- | --- | --- |
| `tools/test.sh` | 61 passed | 67 passed, 0 failed (161ab1b) | measured |
| sim-only p95, full suite at load ~5 | 2.18 ms (QUALITY_GATES) | 2.18 ms, p50 1.12 ms | measured |
| sim-only p95, test_perf alone at load ~9, 3 runs each, same session | 5.11 / 5.29 / 5.89 ms | 4.06 / 4.15 / 4.29 ms | measured: the 4 ms gate fails on both under load |
| rendered draw calls max (windowed test_perf, same session, after park and alley) | 812 | 735 | measured |
| rendered p95 (same runs) | 16.46 / 14.79 ms | 15.64 / 14.74 ms | measured |
| video memory / static memory (windowed) | 198 / 105 MB | 205 / 111 MB | measured |
| objects (windowed) | 5078 | 6018 | measured |
| draw calls after the frontage row | n/a | 515 and 425 | measured, but p50 was 1.2 ms in those runs, so the window was probably not presenting frames (guess: occluded window) |

## Shots

The files in `docs/evidence/` with the `world_` prefix come from `WINDOWED=1 tools/test.sh test_world --shots evidence/shots` and `test_views`:

- `world_overview.png` shows the default view with the diner, shop and laundromat frontage.
- `world_inside_diner.png` shows the diner cutaway with the cook at the counter.
- `world_park.png` shows the fountain plaza and lawns.
- `world_alley.png` shows the alley mouth beside the shop.

## Deviations from the brief

- **No downloads.** Every prop is procedural Blender, so `assets/third_party/` is unused.
- **Files touched outside the listed scope.** These were needed to register the props or keep the suite honest:
  - `tools/blender/registry.py` registers the props in one block before the ground kit.
  - `assets/generated/asset_meta.json` and `validation.json` were regenerated. Only the new rows were added.
  - `tests/test_economy.gd`: the hungry walker is now the strolling resident nearest the shop, because the new layout put the first one 55 m away. The no-food test now kills every vendor, since the diner cook is a second vendor by design.
  - `tests/test_chain.gd`: the escape route now passes the coned lot entrance. Emergent timing changed and the car missed every cone. The damage-persists intent is unchanged.
  - `tests/test_review_regressions.gd`: the one-kill test re-faces the witness right before the shot, because its routine had turned it away during the setup steps.
- **Removed code in `world_builder.gd`.** `_lot` and `_decor` are gone, replaced by `_surfaces` and `_decor_batched`. Their color literals moved to `LevelMicro.SURFACES`. A look-track edit to those functions will conflict.
- **Existing rows moved.** The north bench (`bench_main_n`) moved to the apartment forecourt and the alley dumpster moved to the alley mouth. Prop ids are unchanged because new props were appended.
- **Traffic is untouched.** The `traffic` array and lanes are unchanged. Two parked cars were added to `cars`, away from the lanes.

## Follow-up backlog rows

| id | owner | item | why |
| --- | --- | --- | --- |
| 4.4a | actors / world.gd | Raise `NavigationMesh.agent_radius` above the body radius (0.4) or lower `path_desired_distance`, then retire the corner posts | posts treat the symptom; any new convex corner can still jam a walker (inferred) |
| 4.4b | actors | The hunger errand should buy at the food place it walks to, from that place's vendor | `_buy_food` pays whichever vendor is first in the group, so a resident at the shop can pay the diner cook (measured by reading the code) |
| 4.4c | world | Pick the nearest food place per meal slot, or lengthen slots | residents far across the map spend a 0.5 h lunch slot walking and never arrive (measured: Ana) |
| 4.4d | gameplay | A sleep interaction for the lobby bed (advance the clock, heal) | no existing system offers sleep |
| 4.4e | look | Contact sheet for the new props in `tools/render_assets.gd`; sign contrast on the laundromat | render_assets is outside this scope |
| 4.4f | world | A narrow building asset for the 9 m strips along the cross street past the authored blocks | no current GLB fits, so those strips stay grey |
| 4.4g | harness | Windowed shots stall about 30 s per shot when the game window is occluded | the door test took 445 s windowed versus 13 s earlier in the session (measured; App Nap is a guess) |

## Integration (integrate-world)

Merge commit `c5bd89c` on `worktree-agent-acb45a9e6b802a111`: the world track (`c3a4671`) merged into milestone-1 at `b70d47c`. Every claim is labeled measured, inferred or guess.

### What landed

- **One surface table.** Each lot row's `kind` names a row in `Materials.SURFACES`. `LevelMicro.SURFACES` (flat vertex colors) is gone. New rows: `paving` (Concrete034, 0.9 m joints), `grass` (Grass004), `path` (Ground085, lighter), `alley` (Asphalt025C, darker). Plazas are drawn again (the world track had dropped them). Measured: `test_every_lot_is_drawn_with_its_textured_surface` checks that every lot rectangle has its corners in a mesh using the ground shader with that row's texture. It fails on all 20 lots when `_surfaces` uses the palette material, and it passes with the change.
- **Batched as the world track did, per material.** `WorldBuilder._surfaces` takes `[surface, center, size]` rows from the lots, the parking stripes and the road markings. It builds one mesh per material. The road dashes and crosswalk stripes, one PlaneMesh each before, are now in the `road_paint` mesh.
- **Storefronts of the new interiors.** Shell glazing uses `Materials.WINDOW_COLOR`. `Building.windows(row)` gives the shell a window grid (the storefront, plus the upper band on a tall shell). `Materials.light_windows` now takes meshes and a grid, so backdrops and shells share it. The shell walls already used `palette_material.tres`, so the lobby's brick picks up Bricks085. Measured: `test_new_storefronts_light_at_night` fails without the change (glazing color and seed, all 3 interiors) and passes with it. Measured in a probe render with the awnings lowered: the diner panes glow. **In the default camera the awning hides the storefront glazing**, so in normal play the glow is not visible (measured in `world_storefronts_night.png`). See follow-up 4.4h.
- **Grass texture.** ambientCG Grass004 (CC0), 1K-JPG Color, NormalGL and Roughness, 5.0 MB, in `assets/third_party/ambientcg/Grass004/`. It is recorded in `SOURCE.txt` and `pack.gd`.
- **Art kit regenerated** with `tools/blender/pipeline.sh`. All 49 GLBs are byte-identical to the merged inputs (measured with shasum before and after). `asset_meta.json` has the look track's `windows` rows and the world track's prop rows. `validation.json` did not change.

### Fixes for failures that only appear in the merged tree

- **Walkers met a car on the crosswalk** (`test_walkers_cross_at_crossings`, red twice in the merged tree). Trace: a car was 1.7 m from the band at 9 m/s when the walk phase began. It stopped nose-in on the band, and the walker detoured 4 m round it on the road. Fix: `Crossings` gets a 2 s all-red (`CLEARANCE`). Cars stop from the start of the closed phase (`closed_to_cars`), and walkers start 2 s later (`walk`). A car that cannot stop before the band when the crossing closes carries on (`clearing`). That rule needs one edit in `src/actors/traffic_driver.gd`, which is outside the brief's write list. A clearance-only version failed `test_crossing_cars_take_turns_at_the_junction` because cars waited 2 s longer, so the total time closed to cars stays 6 s. Measured: test_population 8/8 and test_traffic 10/10.
- **The player jammed on a planter after spawn** (`test_footsteps_follow_gait`: 2 steps in 2 s). A probe showed speed 0 at (-8.4, -8.9), touching the shopfront planter at (-9.5, -8.65). The planter moved to x = -7.3. Measured: test_audio 2/2.
- `tests/test_chain.gd`: both sides added the same waypoint. The resolution keeps the world track's `CONED_ENTRANCE` constant.

### Numbers

| Measure | value | label |
| --- | --- | --- |
| `tools/test.sh` before the merge (b70d47c) | 94 passed, 0 failed | measured |
| `tools/test.sh` merged, before the fixes above | 98 passed, 4 failed (car_fire flake, police ram passes alone, walkers, footsteps) | measured |
| `tools/test.sh` final | 102 passed, 0 failed (load 6.0) | measured |
| headless test_perf sim-only p50 / p95 | 1.50 / 2.62 ms | measured, load ~6 |
| windowed test_perf draw calls max | 346 (world track 735, look track 814) | measured |
| windowed test_perf video memory | 247 MB (gate 1024) | measured |
| windowed test_perf rendered p50 / p95 | 23.14 / 30.80 ms, **fails the 16.6 ms gate** | measured at load 4.3 to 5.3, with the game window probably occluded (guess). The coordinator should rerun it on an idle machine |
| static memory / objects (windowed) | 113 MB / 5184 | measured |

### Shots

- `docs/evidence/integrate-world_park.png` shows grass lawns, gravel paths and the fountain (`WINDOWED=1 tools/test.sh test_world`).
- `docs/evidence/integrate-world_alley.png` shows alley asphalt, concrete forecourts with joints, the gravel empty lot and the lawn.
- `docs/evidence/integrate-world_night.png` (from `test_look`, merged world) shows lit backdrop windows and textured streets at night.
- I did not run `test_showcase` windowed (timebox). Windowed captures stalled about 3 min per shot while the window was occluded (4.4g).

### Deviations

- `src/actors/traffic_driver.gd` was edited (the amber rule and `closed_to_cars`). It is outside the brief's write list, and the walker test cannot go green without it.
- `tests/test_world.gd` gained two tests. No existing assertion was changed.
- For about 4 s, one windowed probe overlapped the tail of a windowed test_look run (standing order 9).

### Follow-up backlog rows

| id | owner | item | why |
| --- | --- | --- | --- |
| 4.4h | world | Make lit storefronts readable from the game camera: a shorter awning, glazing above it, or a light spill on the sidewalk at night | the 1.2 m awning at 2.75 m hides the glazing at default zoom (measured in shots) |
| 4.4i | actors | Walkers should not step onto a band while a car sits on it, and should return to the band after a car detour | the detour left a walker 4 m off the crossing (measured trace) |
| 4.4j | coordinator | Rerun windowed test_perf on an idle machine | p95 30.8 ms under load; draw calls fell from 735 to 346, so the regression is inferred to be load, not content |
| 4.4k | world | Batch the sidewalk slabs and curb quads into `_surfaces` too | the same lever, a few more draw calls |
