# Track nycsys (pass 5): Manhattan as the playable game

Branch `worktree-agent-a3537cb8ba47e5175`, based on milestone-1 at 68ebe32, with milestone-1 at 4af4104 merged in (polishA, including the N3 crossing index). Every imported tower can now be entered. Residents live and work in generated rooms, three jobs run with NYC givers, the navmesh is baked offline, and the camera fade no longer cuts hard edges. The perf gates could not be shown on this machine, so `scenes/nyc.tscn` still boots the Flatiron box (N1 not flipped). Each claim is labeled measured, inferred or guess.

## What landed

**Every tower is enterable (I2).** `NycInteriors` (`src/world/nyc/nyc_interiors.gd`) creates one `InteriorBuilding` per tower through `Interiors.nyc_spec`. Each building gets the tower's PLUTO floors and its use from `InteriorGen.use_for`, the facade as its exterior, and the importer's door as its entrance. That is 106 of 106 towers in the box (measured).
- A tower keeps its facade collider until its interior loads. The generated outer walls, with the street door, then stand in for it.
- Buildings sleep until the player, on foot, comes within 5 m of a door. One building loads at a time, and never while the player is in a vehicle.
- Why the sleep rule: `InteriorBuilding` finishes every floor at once within its 7 m `NEAR_RADIUS`, and a sidewalk is always that close to a facade. Letting every tower in range stream in cost a lot (A/B at load 5 to 6, measured):

| Box, headless | Driving p95 | Max frame on a teleport | Objects |
| --- | --- | --- | --- |
| No interiors | 8.8 ms | 6 ms | 5.5 k |
| Every tower streams in range | 12.7 ms | 1.8 s | 45 k |
| With the sleep rule | 11.5 ms | 15 ms | 5.6 k |

- The Met Life tower costs 18 ms to plan and 291 ms to build in full, in 52 jobs with the worst at 6 ms (measured, load 8).

**One populate helper (N5/L7).** `WorldBuilder.populate(world, data, rng, homes)` places pickups, cars, NPCs and traffic for both builders. NycBuilder's copy of the NPC loop is deleted. `WorldBuilder.relative_to` is public, so `NycStreet` no longer calls a private function.

**Residents live and work in generated rooms.**
- `NycLevel.LIFE` sets the counts per level. The box has 32 residents, 10 homes and 6 workplaces. The full area has 64 residents, 12 homes and 8 workplaces.
- Homes and workplaces are the buildings of the right use nearest the park, at least 150 m2. Homes are InteriorGen `walkup` or `tower`; workplaces are `office`.
- Those buildings are skeleton interiors: they are planned at build and their ground floor collides, so the navmesh runs through their street doors. `NycInteriors.attach` runs their plans on worker threads. Planning was about 75% of their build cost (measured).
- Each `home_` and `work_` place points at a ground-floor bedroom or living room, or at an office or open-office room. Every resident in the box lands in a room of the right type (measured, `rooms off: []`).
- Schedules use NYC places: homes, workplaces, `food_` storefronts by land use, the park kiosk (`food_kiosk`), the park benches and street corners. All are asserted.
- `test_a_resident_walks_in_from_the_street_to_its_room` shows a resident walking from the sidewalk through the street door into a home room (measured).

**Crowd LOD (`NycCrowd`).** Residents farther than 90 m, or indoors, have their processing disabled. A resident indoors wakes when its schedule row changes and walks out. A resident coming back within 75 m after its schedule moved on is settled where the schedule puts it.
- At 12:30 in the box, 28 of 32 residents sleep: 24 far and 6 indoors (measured).
- In the full area, 16 against 64 residents measured p95 11.4 against 10.6 ms. That is within the noise, so resident count is not the cost (measured A/B at load 9 to 10).

**NYC jobs (goals-5).** Three rows are appended to `Jobs.ROWS`, and their givers are `NycLevel.GIVERS` rows:
- `nyc_delivery`: Rosa at the Parkside Griddle kiosk sends the takeout to Theo on the 5th Ave side of the park. The test walks across the park on the navmesh.
- `nyc_fetch`: Lou by the park benches wants the gold watch on a newsstand shelf (owner `newsstand`). The test steals it with G.
- `nyc_getaway`: Dee at the Flatiron's tip rides with you down 5th Ave past 22nd St.

All three are hired and turned in through the chat box, with steps done through input actions (measured).

**Offline navmesh (N11/L5).** `tools/import_nyc/bake_nav.sh` builds each NYC level and saves its tiles to `assets/nyc/<level>_nav.res`: 235 KB for the box and 680 KB for the full area. `NycBuilder.bake_tiles` fingerprints the parsed static geometry (SHA-256 of the vertices and indices plus the bake settings). It loads the saved tiles when the fingerprint matches, and otherwise bakes and prints how to refresh. Parsing and hashing take about 40 ms for the full area (measured). `test_nyc_levels_load_their_saved_navmesh` fails when a bake goes stale.

**Fade.** Coordinator review: `nyclook_storefront.png` had a hard vertical edge. Root cause: the cone widened 0.05 m per meter toward the camera. With the camera reaching 240 m back, the dithered ring covered the whole screen at zoom 15, and every tower silhouette inside it read as an edge. Three changes fix it:
- The fade is a cylinder (`FADE_SPREAD` 0, radius 4 m).
- Nothing is kept on the axis (`fade_floor` 0).
- Only towers hit by rays from an actor to the camera fade. A new `instance uniform fade_gate` in the palette shader is ramped by `NycView` over 0.2 s.

`test_the_fade_is_soft_and_only_on_towers_that_hide_the_player` fails with the old floor and an all-tower fade, and passes with the fix (measured, CLAUDE.md revert procedure). It also finds towers the cone reaches that hide nobody and stay solid. See `docs/evidence/nycsys_storefront_fade.png`: a soft round hole, and the tower edge is the real silhouette with no veil.

## Shots (read and committed)

| File | Shows |
| --- | --- |
| `docs/evidence/nycsys_metlife_lobby.png` | Met Life ground floor after walking in from Madison Ave: stair core, retail floor, elevator prompt. |
| `docs/evidence/nycsys_metlife_high_office.png` | Floor 40 of Met Life after 40 elevator rides: an open-plan floor, the facade below, the prompt for floor 42 or 40. |
| `docs/evidence/nycsys_park_lunch.png` | The park at 13:00: residents on benches and walking the lawn, with the Met Life clock behind. |
| `docs/evidence/nycsys_fifth_ave_traffic.png` | 5th Ave and Broadway at 15:00: two moving cars and one parked. Traffic in the box is 9 to 12 cars, so it reads sparse. |
| `docs/evidence/nycsys_storefront_fade.png` | The coordinator's storefront spot with the new fade. |

## Measured numbers

All numbers were taken on a machine shared with other agents, at load average 8.7 to 13. No idle window opened.

| What | Result | Load |
| --- | --- | --- |
| `tools/test.sh test_nyc` (both files, after the final commit) | 28 of 28 pass (test_nyc 17, test_nyc_life 11) | 7.7 |
| Full suite (pre-commit hook of 46bd284) | only `test_perf:test_frame_budget_while_driving` failed, allowed at load 7 | 7 |
| nyc_full headless driving p95, right after the N3 merge | 6.23 ms (p50 3.83) | 8.7 |
| nyc_full headless driving p95, with residents and jobs | 10.6 to 14.3 ms | 9 to 10 |
| micro `test_frame_budget_while_driving` headless, same session | 8.17 and 8.65 ms against its 4.0 gate | 9 to 10 |
| nyc_full windowed rendered p95 | 54.3 ms, 164 draw calls, 268 k primitives, 303 MB video memory | 11 to 13 |
| micro `test_perf` windowed, same session | 79.4 ms against its 16.6 gate | 11 to 13 |
| Box build (saved navmesh) | 1.85 to 3.8 s | 9 to 10 |
| nyc_full build (saved navmesh) | 3.19 s at load 7.7; 6.0 to 8.2 s at load 9 to 13 (facades 1.5 to 2.2 s, skeleton interiors 2.4 to 3.3 s for 20 buildings) | 7.7 to 13 |

- **Perf gate (< 4 ms headless, < 16.6 ms windowed): not shown.** The unchanged micro level misses its own gates by 2x to 5x under the same load. That says nothing about nyc_full at idle. N1 stays open, and `scenes/nyc.tscn` is unchanged.
- **Build gate (< 4 s): met once, at load 7.7 (3.19 s, measured), and missed at load 9 to 13.** The bake is gone, and parsing plus fingerprinting is 40 ms. The rest is facades and skeleton interiors, which scale with load (inferred: the same box build measured 1.5 and 3.8 s within half an hour).
- **What the N3 merge did:** full-area headless driving p95 went from 25 to 32 ms before the merge to 6.23 ms just after it (measured, at load 7 to 9).

## Deviations

- `src/world/shaders/palette.gdshader` is outside SCOPE. I added `fade_floor` and the `instance uniform fade_gate` to the fade branch only. The micro look is unchanged because the fade stays off unless `slice_on` is set.
- `src/sim/jobs/jobs.gd`: three rows appended, with no logic changes ("append job giver rows").
- `tools/import_nyc/bake_nav.gd` loads game scripts at run time. Under `-s`, scripts that name autoloads fail to compile at parse time.
- Living homes are ground-floor rooms only, because NPCs do not use stairs (interiors I4).
- `test_nyc_life` copies the walking helpers by instancing `tests/test_interiors.gd` instead of duplicating them.

## Needed changes in other tracks' files

| # | Owner | Change | Why |
| --- | --- | --- | --- |
| I7 | interiors | Honor `FRAME_BUDGET_USEC` inside `NEAR_RADIUS`, or build only the player's floor plus or minus one and the rest lazily | Any tower the player walks past is within 7 m, so a full load is a single 0.3 s frame for Met Life. That is why NYC loads only at a door. |
| I8 | interiors | Let a caller hand in a precomputed plan, or make `create()` plan off-thread | `NycInteriors.attach` sets `bld.plan` before `_ready`, relying on `_ensure_plan` skipping a non-empty plan |

## Follow-up backlog rows

| # | Item | Status | Acceptance |
| --- | --- | --- | --- |
| S1 | Idle rerun of nyc_full perf (headless p95 < 4 ms, windowed < 16.6 ms); if met, flip `scenes/nyc.tscn` to nyc_full (N1) | todo | numbers recorded idle |
| S2 | Confirm the nyc_full build idle (3.19 s at load 7.7); facades and skeleton interiors are the remainder | todo | `test_nyc_levels_load_their_saved_navmesh` note under 4000 ms idle |
| S3 | Traffic density on the avenues: 12 cars in the box reads sparse in the 5th Ave shot | todo | shot with steady avenue traffic, p95 within the gate |
| S4 | Residents on upper floors once NPCs use stairs and elevators (I4) | todo | a worker at a desk on floor 10 |
| S5 | Fade on interiors' outer walls while their tower is loaded (they use their own material) | todo | shot beside a loaded tower |
