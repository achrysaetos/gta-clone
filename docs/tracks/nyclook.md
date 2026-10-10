# Track nyclook (pass 4): make the Madison Square box read as Manhattan

Branch `worktree-agent-aa9d105dbee5a75fd`, based on milestone-1 at 6c7f527. At base, the imported buildings were flat extrusions with uniform window grids, and the streets had no furniture. Now the area reads as the Flatiron district at the game camera. Shops with awnings and fictional signs line the street faces, and lobbies sit at the buildings' doors. Facades follow era and use. The three landmarks stand at their published heights. The park has its paths, fountain, monuments, dog run and kiosk. Street furniture is placed by rule, and the towers light up at night. Each claim is labeled measured, inferred or guess.

## What landed

**Facades by era and use (`src/world/nyc/nyc_facade.gd`).** `NycFacade` replaces the old `NycBuilder.tower()`. It builds each building from its PLUTO row, and its tables are data rows.
- `STYLES` picks the wall by year built:
  - Brick walk-ups before 1900.
  - Stone and brick from 1900 to 1939, with cornices.
  - Masonry from 1940 to 1959.
  - Glass curtain walls with mullions from 1960, with no cornice.
- Pre-war walk-ups are 4 to 7 floors with land use 2, 3 or 4. They get fire escapes on their street faces: platforms, railings and stairs in the facade mesh. Measured: 23 walk-ups in the box, 19 of them with fire escapes.
- Interwar towers (1916 to 1939, over 60 m) step back under the 1916-zoning heuristic: a 40 m street wall, then insets of 3 m and 6 m (N7 heuristic). The test checks every such tower in the box.
- Roofs get an elevator bulkhead from 6 floors up. Pre-war roofs of 6 to 24 floors get a water tower on about 60% of buildings. Measured: 33 water towers in the box, each on a pre-1940 roof.

**Ground floors.** A wall fronts the street when walking out from it reaches sidewalk before any other building. The check probes 1.2 to 6 m, because footprints sit inside their lot lines.
- Collinear segments merge into one straight run. The lobby takes a door bay at the importer's door place, on the side facing the nearest street. The rest of the run becomes shop bays: a bulkhead, glazing, a door, a sign band, an awning and a valance.
- `USES` maps land use to shops and a lobby kind:
  - Residential lobbies have a stone surround, a canopy on posts out to the curb, and the building's name if it has one.
  - Office lobbies have tall glazing and a short steel canopy.
  - Civic lobbies have a stone surround and a slab canopy.
- Shop names come from `OWNERS` x `TRADES`, picked by land use. They are invented, and the test checks them against real businesses near the park.
- Measured in the box: 287 shop signs on 81 of 90 mixed-use and commercial buildings. The other 9 have frontages under 6.5 m, where the door bay leaves no room for a shop. Lobbies: 53 office, 46 residential, 4 civic.

**Landmarks.** `LANDMARKS` rows are keyed by BIN.
- Flatiron Building: limestone, a rusticated base for 4 floors, a 1.8 m crown cornice, and no roof clutter.
- Met Life Tower: four clock faces at 56% of its height on the long sides. Its crown is the Blender asset `metlife_crown`: a loggia stage, a white pyramid and a gilded lantern. The asset is stretched over the footprint up to the published 213.4 m tip. Measured: tip within 1.5 m of 213.4 m.
- New York Life Building: explicit tiers (55 m, then 100 m inset 9 m, then a 34 m square tower). It is topped with the Blender `nylife_crown` gold pyramid at the published 187.5 m. Measured in `nyc_full`, the only area that contains it.
- The park's food kiosk (bin1016740, a 5 m one-storey building in the footprints) gets shop fronts on every face under the invented name "Parkside Griddle".

**Street furniture and the park (`src/world/nyc/nyc_street.gd`).** Placement follows rules over the imported roads, junctions, corners and blocks:
- Lamps every 26 m on both curbs.
- A hydrant at every third lamp.
- A signal and a bin on alternate corners of each junction.
- Bus shelters on 23rd St, 5th Ave and Madison Ave curbs.
- Bike racks mid-block on side streets.
- Newsstands at three corners.
- Subway stairs at two corners of each station junction: 23rd/Broadway and 23rd/Park Ave S are tested, and 23rd/6th Ave, 28th/Broadway and 28th/Park Ave S are rows too.

Curbside furniture needs 2.2 m of sidewalk behind it. Without that rule, a lamp and a signal shut the Flatiron's tip, and the walk test failed (measured). The park uses the planimetric lawns and paths that were already imported. It adds a fountain, Farragut and Arthur standing, Seward seated, Conkling standing, and a fenced gravel dog run on the east side. Measured counts in the box: lamp_post 116, traffic_signal 14, hydrant 34, trash_bin 15, bus_shelter 5, newsstand 2, bike_rack 6, subway_entrance 2.

**New Blender assets (`tools/blender/assets/nyc.py`, 11 rows in `registry.py`).** The new assets are traffic_signal, subway_entrance, bus_shelter, bike_rack, newsstand, statue_standing, statue_seated, water_tower, street_tree_lo, metlife_crown and nylife_crown. All 11 validate, with no palette changes. Committed GLBs total 428 KB.

**Night (N4).** Window faces on generated facades carry their cell in UV: meters along the facade, and the floor (-1 for the storefront). A new branch in the palette shader lights them per bay, using the same hash and shares as the micro buildings. It runs only when `window_grid.w < 0`, so the micro look is unchanged. Measured: `view_night` in `test_showcase` is the same, and micro draw calls are 397 against 398 at base. A `StreetLight` with an `OmniLight3D` sits under every lamp in the existing `street_light` group, so World switches it at night. The test checks 116 of 116 on at 22:00.

**Fade (N8) and the camera.**
- The fade is now a cone: 3.6 m at the actor, growing 0.05 m per meter toward the camera, where it was a 9 m cylinder. It ramps smoothly from 12% kept at the axis to solid at the edge.
- The four nearest NPCs within 22 m get 1.6 m cones of their own.
- Tree crowns and water towers use the towers' material, so they fade over the player too.
- `NycView.keep()` mirrors the shader, and `test_fade_keeps_the_player_and_nearby_npcs_readable` asserts it.
- I found that the camera sits 60 m from the player with near = 1 m, so every tower top above about 40 m was clipped (measured in shots). NycView now sets near = -240 m and far = 320 m. An orthographic view can see behind its origin, and the towers are now whole.

**Street tree LOD (N10).** Trees and all furniture batch per 96 m cell, where they were one level-wide MultiMesh per kind. Cells within 70 m of the player draw `street_tree` (772 triangles). Farther cells draw `street_tree_lo` (108 triangles, measured). Signs farther than 55 m are hidden.

**Minimap (N2).** The radar follows `World.level` and loads the NYC streets, curb blocks and footprints. Its static layer is now one baked mesh, where it was one draw call per line and polygon. NYC door places are no longer drawn as interior blips. They were pinned around the rim, and with the per-line draws they had cost about 340 draw calls (measured). The micro radar looks the same in `view_night` (measured).

**Fix: the park was paved over.** The sidewalk ring around the park lists the whole park as its lot. It was drawn as paving at the lawns' height and z-fought them in jagged stripes. A lot that contains another block is now skipped. `test_park_lawns_and_paths_come_from_the_planimetrics` fails without the fix ("19243 m2 would z-fight it") and passes with it (measured, CLAUDE.md revert procedure).

## Shots (read and committed)

| File | Shows |
| --- | --- |
| `docs/evidence/nyclook_flatiron_from_park.png` | Flatiron from the park side. Awnings along 5th Ave and Broadway, water towers and setbacks on the neighbors, signals, subway stairs, newsstand. The camera is pulled back to zoom 115 and fog is off. |
| `docs/evidence/nyclook_metlife_dusk.png` | Met Life at 18:43 over the park, with its loggia, pyramid, gold lantern and clock. Lit towers and streets. Zoom 250, fog off. |
| `docs/evidence/nyclook_23rd_night.png` | 23rd St at 22:30, game zoom. Lit storefronts with signs and awnings, lit windows, street lights, bus shelter. |
| `docs/evidence/nyclook_storefront.png` | Storefront close-up at zoom 15: "QUINTERO TAILORS" and "FERREIRA TRATTORIA" with awnings. The tree over the player and the near wall fade. |
| `docs/evidence/nyclook_park.png` | Park lawns and paths from the planimetrics, fountain, fenced dog run, kiosk, benches. |

## Measured numbers

All windowed numbers were taken under load from the other agents. The load average is noted on each, because no idle window opened during the run.

| Scene | Rendered p50 | p95 | Draw calls | Primitives | Video mem | Load |
| --- | --- | --- | --- | --- | --- | --- |
| Box, driving 5th Ave (base pass 3) | 13.73 | 17.71 | 159 | 442,957 | 260 MB | 4.5-5.3 |
| Box, driving 5th Ave (now) | 20.90 | 24.15 | 133 | 99,591 | 264 MB | 6-7 |
| Box, driving 5th Ave (now, earlier run) | 15.60 | 18.31 | 133 | 281,279 | 264 MB | 5-7 |
| Box, One Madison zoom 42 (now) | 18.39 | 21.05 | 144 | 117,431 | 264 MB | 6-7 |
| Full area, driving (base) | 17.69 | 39.05 | 183 | 1,372,134 | 271 MB | 5.3-6.4 |
| Full area, driving (now) | 21.39 | 45.19 | 164 | 261,673 | 290 MB | 6-7 |
| Micro `test_perf` windowed, same session | 17.65 | 21.29 | 397 | n/a | 257 MB | 6.5 |

- The NYC box rendered p95 gate (< 16.6 ms) is **not shown**. Under the same load, the unchanged micro level measured 21.29 ms against its 16.67 ms base, so the load alone adds about 4.6 ms (inferred). The box at 18.3 to 24 ms needs an idle rerun (N9). Draw calls in the box fell from 159 to 133, and primitives fell from 443k to 100k (measured).
- Full-area primitives fell from 1.37 M to 0.26 M, which meets N10's under-0.6 M target (measured). Its p95 still carries the 25 ms headless traffic spike (N3, out of scope).
- Headless suite: 196 passed, 1 failed. The failure is `test_perf:test_frame_budget_while_driving`, the micro level sim-only budget, at load 7 to 8: 6.07, 4.62 and 4.74 ms against 4.0 ms. With the base `minimap.gd` swapped back in at the same load, it measured 5.83 ms, so this is load, not this branch (measured). The pre-commit hook allowed it at load 8.
- `test_nyc`: 17 of 17 headless and windowed. That is the 8 tests from pass 3 plus 9 new ones.
- Windowed `test_controls` (1 of 1) and `test_showcase` (6 of 6) pass. I read `view_night`.
- Build time headless: the box takes 2.3 to 2.9 s (base 2.0). The full area takes 7.4 to 9.2 s (base 5.2). Of the full-area build, the navmesh bake is 5.6 s, facades 1.0 s and street placement 0.2 s (measured, one run at load about 7). Baking the navmesh from colliders instead of meshes did not change it (measured), so I reverted that.

## Deviations from the brief

- **Landmark shafts are generated, not modeled in Blender.** The Flatiron's walls, Met Life's clocks and NY Life's tiers come from the imported footprint. The footprint is the source of truth for the collision, the minimap and the tests, so a Blender copy would duplicate it. The crowns (Met Life and NY Life), the statues and all the new street furniture are Blender pipeline assets.
- **The kiosk is the imported building.** The footprints already contain the real one-storey park kiosk, so it gets the invented name instead of a new asset. I removed the `park_kiosk` asset I had built first.
- **Setbacks are a heuristic (N7).** They are not taken from the NYC 3D Building Model; the GDAL/CityGML decision is still open.
- **`world.gd` is untouched.** The camera near/far change lives in `NycView`, inside SCOPE. Overview shots turn depth fog off in the test only.
- **Hydrants, lamps and the other furniture are batched decor, not `Destructible` props.** Cars do not break them, but the cost is one draw call per kind per cell instead of one per prop.
- **Fictional shop names can collide with real businesses elsewhere.** They are surname plus trade combinations, and none of them is a real business near the park (tested against a short list).

## Follow-up backlog rows

| # | Item | Status | Acceptance |
| --- | --- | --- | --- |
| L1 | Idle-machine rerun of the NYC box and full-area windowed perf (N9). All numbers above are at load 5-8. | todo | box rendered p95 < 16.6 ms idle, recorded |
| L2 | Clock faces and residential canopy signs glow at night (sign_emits on the towers' material, or an emissive clock color) | todo | Met Life clocks readable in the 23:00 shot |
| L3 | Narrow frontages (under 6.5 m, 9 buildings in the box) get a shop: a narrower door bay, or a shop with a side door | todo | shops on 90 of 90 mixed-use and commercial buildings |
| L4 | Hydrants and lamps as `Destructible` props near the player only (swap decor for props within about 30 m) | todo | a car knocks a hydrant over in NYC; draw calls stay under 200 |
| L5 | Full-area navmesh bake is 5.6 s at load. Bake tiles offline into assets/nyc (N11). | todo | full-area build under 3 s |
| L6 | Fire escapes on rear and side faces of walk-ups and ladders to the sidewalk; real NYC fire escapes are mostly on the front for old-law tenements | todo | shot |
| L7 | NycBuilder still repeats WorldBuilder's NPC loop (N5) | todo | no duplicated NPC loop |
