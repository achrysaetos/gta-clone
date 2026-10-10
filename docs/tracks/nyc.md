# Track nyc (pass 3): Madison Square Park prototype

Branch `worktree-agent-a5b3dd2b015d4096b`, based on milestone-1 at 0727248. The prototype answers one question: can NYC open data become a playable Faultline level around the Flatiron Building? It can. A rerunnable importer turns five city datasets into level data. The game builds about 3x3 blocks of real streets and buildings from it, and the same importer also builds the full default area (20th to 28th St, 6th Ave to Park Ave S), which loads and drives too. The player can walk and drive there, traffic runs on the imported one-way lanes, and the camera keeps the player in view among towers up to 190 m tall. Each claim below is labeled measured, inferred or guess.

## What landed

**Importer (`tools/import_nyc/`).** `build.sh` runs `import_nyc.py`, which is stdlib Python run with `python3 -I`. It downloads each source once through the unauthenticated Socrata API into `$NYC_CACHE`, outside the repo. It then crops a grid-aligned box and writes level data. Boxes are rows in `AREAS`: `flatiron` (x -230..150 m, z -150..260 m) writes `assets/nyc/flatiron.json` (137 KB), and `madison_square` (the full default area, x -425..257 m, z -300..397 m) writes `assets/nyc/madison_square.json` (470 KB). Two runs with a warm cache produce the same SHAs, aa4e0444 and 7ba58510 (measured). `SOURCES.md` lists each dataset's URL, date and terms, plus the sources I skipped and why. The Flatiron box output contains:
- 106 buildings: footprint polygon, roof height, construction year, floors and land use joined from PLUTO.
- 21 blocks: each is a curb ring plus the lots or lawns inside it, taken from the planimetric sidewalk polygons.
- 13 streets: CSCL centerline polylines with traffic direction, width and lane count.
- A lane graph in the `LevelMicro._lanes()` shape: 141 nodes, 156 edges, 32 filleted turns and 14 junctions.
- 31 crosswalks, 36 sidewalk corners, 196 door places and 86 street trees.

**Frame.** The origin is the centroid of the Madison Square Park curb ring. +X points grid east and +Z points grid south. The grid bearing is measured from the 5th Ave and Madison Ave centerlines: 29.00 degrees (measured). Grid alignment keeps the existing crossing rows (axis x/z) and the 90-degree turn fillets in `LaneGraph` working unchanged. Broadway is the one diagonal street. It gets lanes and junction claims but no turns.

**Level (`src/world/nyc/`).** `NycLevel.data()` returns LevelMicro-shaped data. Imported geometry sits under its own keys, `towers` and `blocks`. `NycBuilder` generates the level at load time:
- Each block is raised to curb height, with sidewalk on top and curb faces around it. A lot inside a ring with no building on it becomes lawn, which is how the park gets its lawns.
- Road paint and zebra crossings follow the data.
- Each building is extruded into one mesh drawn with the existing palette material. Wall colors come from palette detail classes, so the shader adds brick, stone or concrete texture. The class is chosen by era: brick before 1900, stone 1900-1939, concrete 1940-1979, glass curtain after that. Floors come from PLUTO. Every building has a storefront band, window bands per floor, and piers that make the windows read as punched, plus cornices before 1940. No photo textures are used.
- Collision is a trimesh per building plus one trimesh for all blocks.
- The navmesh bakes in 128 m tiles from one parse of the static geometry. A single bake over the full area crashed Godot with signal 11 inside Recast (measured), and the tiles join through the navigation map. The walk test crosses tile edges.

Cars, residents and traffic reuse `Population`, `Traffic` and `Dispatch` as they are. `World.level` selects the level: "micro" by default, "nyc" for the Flatiron box, "nyc_full" for the full area. `scenes/nyc.tscn` boots the Flatiron box.

**Camera among towers (`NycView`, palette shader, `IsoCamera.pitch`).** I built four modes and measured each at three spots next to the tallest towers: Met Life at 24th/Madison, One Madison at 23rd, and E 25th St under the 135 m tower. The test casts 18 rays per spot toward the camera, from a ring around the player at feet and head height. It then sums the height of tower taken out of view.

| Mode | Mean visible | Min visible | Tower-meters out of view (3 spots) |
| --- | --- | --- | --- |
| hide: default rule, whole buildings on the ray are hidden | 1.00 | 1.00 | 550 |
| A, slice: camera-side towers within 45 m cut above 3.2 m | 0.76 | 0.50 | 779 |
| A', fade: walls dither to 20% inside a 9 m cylinder on the player-to-camera ray | 1.00 | 1.00 | 0 |
| B, pitch: camera steepens until the rays clear, then hides the rest | 1.00 | 1.00 | 508 |

All numbers are measured, from `test_camera_keeps_the_player_in_view_among_towers`. The chosen mode is A', fade, which is now `NycView.mode`.
- Pure height slicing loses. Stumps 3.2 m tall still hide the player's feet beside a wall, and the cut edges look jagged in the shots.
- Adaptive pitch needed -80 degrees at all three spots and still hid the tower. Next to towers this tall, no pitch short of straight down clears them.
- The fade keeps the player visible and leaves every tower on screen.
- Shots in `docs/evidence/`: `nyc_cam_metlife_hide.png` shows the default rule leaving an empty lot where Met Life stands, and `nyc_cam_metlife_fade.png` shows the tower kept with a see-through hole at the player. `nyc_cam_one_madison_slice.png` shows the slice artifacts. `nyc_flatiron.png` shows the Flatiron tip, the player on the sidewalk and the parked car on 5th Ave.

The default level is unchanged. The slice and fade are off unless a material turns them on, World keeps hiding occluders, and the camera pitch stays at -40. `test_showcase` and `test_controls` pass windowed, and I looked at `view_overview` (measured).

**Tests (`tests/test_nyc.gd`, 8 tests).** All tests pass headless and windowed (measured).
- `test_building_count_matches_the_source`: 106 built against 106 source footprints in the box, from the importer's count of feature codes 2100 and 5100.
- `test_flatiron_is_a_triangle_at_broadway_fifth_and_23rd`: the footprint has exactly three long sides, and it fills 0.96 of the triangle their lines form. The tip points at 23rd St between the 5th Ave and Broadway junctions, and the building stands between the two streets. Its built roof is within 2 m of the source height_roof, 300.29 ft = 91.53 m.
- `test_one_way_avenues_follow_the_centerline`: 5th Ave runs south only and Madison Ave north only. Broadway south of 24th St runs south only, and 23rd St is two-way.
- `test_walk_and_drive_the_imported_streets`: the player walks down the 5th Ave sidewalk past the Flatiron, gets into the parked car and drives south on 5th Ave.
- `test_traffic_drives_the_imported_lanes`: 9 traffic cars covered 121 to 597 m each in 25 s, never entered a building footprint and stayed upright.
- `test_frame_budget_in_the_box`: frame cost while driving and at maximum zoom over the towers.
- `test_camera_keeps_the_player_in_view_among_towers`: the comparison in the table above.
- `test_full_default_area_builds_and_drives`: the full area builds all 445 imported footprints, and the player walks to the car and drives. The test records frame cost.

## Measured numbers

**Default suite.** 166 passed, 0 failed. That is 158 at base plus the 8 NYC tests.

**Windowed performance.** Load average was 4.5 to 5.3, with six agents sharing the machine. Under the same load, the default level's `test_perf` measured rendered p95 16.67 ms, 398 draw calls and 256 MB video memory.

| Scene | Rendered p50 | Rendered p95 | Draw calls max | Primitives max | Video memory | Static memory |
| --- | --- | --- | --- | --- | --- | --- |
| Driving down 5th Ave, zoom 34 | 13.73 ms | 17.71 ms | 159 | 442,957 | 260 MB | 127 MB |
| One Madison, max zoom 42 | 14.32 ms | 15.97 ms | 195 | 488,484 | 260 MB | 127 MB |
| Full area, driving at zoom 34 (load 5.3 to 6.4) | 17.69 ms | 39.05 ms | 183 | 1,372,134 | 271 MB | 151 MB |

Street trees dominate the primitive count. With the 86 trees removed, the box drive drops from 427,077 to 95,117 primitives (measured). Each tree is a 1,500-triangle GLB drawn in the main pass and the shadow passes. The full area has 298 trees. Merging the facade wall bands cut the facade share by only about 4% (measured: 442,957 to 427,077).

**Headless (simulation only).** Driving p95 was 7.53 to 8.47 ms, against 2.59 ms for the default level in the same run. I traced the excess.
- With no traffic, p95 drops to 1.08 ms. With traffic but no crossings, it drops to 2.30 ms.
- The cause is `TrafficDriver._red_crossing_ahead`. Every frame, each car probes every crossing along its whole reach in 1 m steps. That costs cars × crossings × reach, and the box has 31 crossings against the default level's 4. `traffic_driver.gd` is outside this track's scope, so this is follow-up N3.

**Build time.** Including the navmesh bake, the Flatiron box builds in about 2.0 s headless and 2.8 to 3.5 s windowed under load. The full area builds in 5.2 s headless and 6.1 to 6.7 s windowed (measured, test notes).

**Full area headless.** Driving p95 is 25.04 ms at p50 2.25 ms. It has 86 crossings, and the crossing scan (N3) grows linearly with them, as predicted from the box (measured).

**Committed data.** 607 KB of JSON (both areas) plus 4 evidence PNGs (6.4 MB). No third-party assets were downloaded.

## Scaling to the full default area

I measured the full area instead of estimating it. It covers 682 x 697 m, three times the box's area. It holds 445 buildings, 49 blocks, 23 streets, 452 lane nodes, 86 crossings and 298 trees. With the same filter, 44 of its buildings are over 60 m, against 15 in the box (measured).
- **Draw calls barely move:** 183 against 159 to 214 in the box. The camera frames the same area wherever it is (measured).
- **Primitives triple**, from 0.43 M to 1.37 M, because of street trees and their shadows (measured). A tree LOD or impostor is the next win (N10, inferred).
- **Static memory** rises from 127 to 151 MB and **video memory** from 258 to 271 MB (measured).
- **Build time** rises from about 2 s to 5 to 7 s, with the tiled navmesh (measured). Baking the navmesh offline would remove most of it (guess).
- **Simulation time is the blocker:** headless p95 is 25 ms, from the traffic crossing scan. Fixing N3 is required before the full area ships (measured cause, inferred fix).
- **Rendered p95 of 39 ms** includes that 25 ms simulation spike, so rendering alone fits about 17 to 18 ms under this load (inferred from p50 17.7 ms). It needs an idle rerun after N3 (N9).

## Deviations from the brief

- **LION was not used.** It ships only as a file geodatabase or shapefile zip, and there is no GDAL here. One-way directions come from the CSCL centerline (`trafdir`), which the city maintains per segment. The tests therefore check against CSCL, not LION.
- **Broadway is not southbound everywhere.** CSCL segment physicalid 4233 (FT) is a northbound piece from 5th Ave to 25th St. The importer keeps it, and the test asserts southbound only for Broadway south of 24th St.
- **The NYC 3D Building Model was not used.** It is multipatch or CityGML by district, hundreds of MB. Roofs are flat at `height_roof`.
- **Building meshes are generated at load from the JSON, not written as mesh files.** This keeps one source of truth, and the cost was measured at about 2 s.
- **The level is flat.** `ground_elevation` is kept in the data but not applied. The Flatiron's ground sits at 42 ft.
- **Some edits fell outside the files the brief listed.** Each change is off by default:
  - `src/world/world.gd`: the `level` selector and the `hide_occluders` switch. The brief's level-selector item needs it.
  - `src/world/shaders/palette.gdshader`: the slice and fade uniforms. Approach A has to cut the palette material the brief requires for facades.
  - `scenes/nyc.tscn`.
- **NycBuilder repeats about 20 lines of WorldBuilder's NPC loop, and it calls `WorldBuilder._decor_batched` directly.** I left `world_builder.gd` untouched to keep this branch out of other tracks' files. Follow-up N5 covers it.
- **The camera choice is a variant of A.** Brief A is height slicing, and it lost. The fade cuts along the view ray near the player, which the brief's "cut or faded" allows.

## Follow-up backlog rows

| # | Item | Status | Acceptance |
| --- | --- | --- | --- |
| N1 | Make the full default area (`nyc_full`, imported and loading now) the NYC default once N3 and N10 land; add its facts to test_nyc (6th Ave northbound, Park Ave S two-way per CSCL) | todo | test_nyc facts hold on nyc_full; rendered p95 within 16.6 ms idle |
| N2 | Minimap reads the active level: it still draws LevelMicro roads and the corner shop in NYC (`minimap.gd` loads `LevelMicro.data()` in `_ready`) | todo | NYC minimap shows imported lanes and tower footprints |
| N3 | TrafficDriver crossing scan: keep per-lane crossing lists (or a distance early-out) instead of probing every crossing along the full reach each frame | todo | headless p95 in the NYC box within 4 ms with 12 cars and 31 crossings (now 7.5-8.5 ms; 2.3 ms with no crossings) |
| N4 | Night windows on imported towers: the palette window-light grid assumes box buildings; pass per-facade bays or a per-mesh grid | todo | lit panes at night on NYC towers, shot |
| N5 | Extract `WorldBuilder.populate(world, data, rng)` (cars, residents, traffic) and a public decor batcher; NycBuilder calls them | todo | no duplicated NPC loop |
| N6 | Fictional business names and storefronts on imported ground floors (PLUTO land use 4/5), with interiors on a few | todo | signs in place, none a real business name |
| N7 | Ground elevation (`ground_elevation` spans 8.5 to 13.4 m in the box, measured) and roof shapes from the NYC 3D model if a reader is acceptable | deferred | needs a GDAL/CityGML decision |
| N8 | Fade polish: soften the dither ring edge and skip roofs so the hole does not read as a dark disk on flat roofs | todo | shots at the three spots |
| N9 | Idle-machine rerun of the NYC perf numbers (these were measured at load 4.5-6.4) | todo | rendered p95 and draw calls recorded idle |
| N10 | Street tree LOD or impostors, or no shadow casting past a distance: trees are 330k of the box's 427k primitives | todo | full-area drive under 0.6 M primitives |
| N11 | Bake the NYC navmesh tiles offline into assets/nyc instead of at load | todo | full-area build under 2 s |
