# Track destruction (pass 5)

## Design

Walls, doors and storefronts break in panels. A broken panel is a hole
that persists, throws pooled debris, counts as vandalism through Law, and
triggers a background rebake of the navmesh tile it sits in.

### Data shape: panels

A panel is a piece of wall with an id, a material and hit points. Two kinds
of owner hold panels; both join the group `wall_set` and answer the same
four calls, so every damage source works on both.

| call | returns |
|---|---|
| `panels_near(at: Vector3, radius: float) -> Array` | `{"key", "material", "at"}` per unbroken panel whose box lies within `radius` of `at` (world) |
| `break_panel(key: String) -> Array` | breaks it; returns keys that lost support and must break too |
| `owner_faction` | whose property it is (Law's victim) |
| `panel_hp: Dictionary` | key -> hit points left, only for damaged panels |

- **Generated buildings** (`InteriorBuilding`). A panel is one cell edge on
  one floor: key `w<floor>:<cx>,<cy>:<dx>,<dy>` in the canonical form the
  floor builder already walks (inside cell plus outward step for facade
  edges, positive step for edges between rooms). Nothing is stored per
  panel: `_edge_kind` returns "" for a broken edge, so the run merge that
  draws and collides the walls simply splits around the hole. Interior
  edges are drywall; facade edges take the building's `wall_material`
  (brick for the walk-up, concrete for the office). Stair core walls,
  rails and door frames do not break.
- **Shells** (`Building.shell`, the micro diner, laundromat and lobby).
  The hand-placed walls become explicit panel rows in a `PanelWalls` node:
  `{key, material, center, size, boxes}` per panel in the shell's frame.
  Back and side walls are brick panels about 1.5 m wide; each storefront
  column is a drywall sill, a glass pane (with its mullion) and a drywall
  header; lobby partitions are drywall. Trim, awning and sign stay static.

### Materials (rows, `Destruction.MATERIALS`)

| material | hp | bullet | melee | vehicle | explosion | fire |
|---|---|---|---|---|---|---|
| glass | 10 | 1 | 1 | 1 | 1 | 1 |
| drywall | 60 | 0.25 | 1 | 1 | 1 | 0.5 |
| brick | 300 | 0 | 0.35 | 0.25 | 1 | 0.05 |
| concrete | 500 | 0 | 0 | 0 | 1 | 0 |
| door | 80 | 0.15 | 1 | 1 | 1 | 0.5 |

### Damage sources

- **Explosion.** `Events.exploded` reaches every panel within 7 m:
  `900 * (1 - d / 7)`. Concrete breaks inside about 3 m, brick inside 4.6 m,
  drywall inside 6.5 m.
- **Vehicle.** `Car._on_body_entered` hands a wall body the car and its
  pre-impact velocity: `8 * closing speed` to panels within 1.4 m of the
  bumper below 2.2 m. Glass breaks from 1.3 m/s, drywall from 7.5 m/s,
  brick needs 150 m/s (never). A car that broke something keeps half its
  speed, so it drives into the shop.
- **Sledgehammer.** An item with `breaches`; the `breach` verb (G) hits the
  panel or door the player faces for 40 melee: drywall in two blows, brick
  in about 22.
- **Bullets.** Wall bodies have `take_damage`, so `Humanoid._trace_pellet`
  books them like any target; the nearest panel to the hit takes the bullet
  multiplier. Brick and concrete ignore bullets.
- **Fire.** Twice a second, each burning prop weakens panels within 2 m by
  `6 * dt` times the fire multiplier.

### Breaking

`Destruction.damage(owner, key, amount, kind, cause, dir)` subtracts and,
at zero, calls `break_panel`, plays the material's sound and dust, throws
debris, emits `noise`, and emits `prop_broken` through a mark at the panel
carrying the owner's faction, which Law already turns into vandalism.
Witnesses perceive it like any crime.

- **Debris.** A pool of `MAX_DEBRIS` (40) box rigid bodies on no layer (they
  hit the world, nothing hits them), reused oldest first, 5 per panel.
  Rubble boxes on the floor under the hole are part of the rebuilt wall
  mesh, so they persist without nodes.
- **Structural rule.** A generated building's wall panel loses support when
  the three edges under it on the floor below (itself and its two
  neighbors along the wall line) are all gone. It breaks with the same
  cause. No physics collapse; slabs do not break.

### Persistence

- Generated buildings: broken panel keys live in the building's `diff`
  as `{"broken": true}`, so the existing save and leave/re-enter path
  carries them. Partial damage is not saved.
- Shells: `PanelWalls` is a persistent entity `walls_<row id>` with
  `{"broken": [keys]}`.
- Doors: `Door.save_state()` gains `broken`.

Loading rebuilds the affected geometry and queues a navmesh rebake.

### Navigation

A break marks its position dirty. Once per physics frame the dirty points
pick the navigation regions to rebake: the NYC `NavTile` regions whose
bake box holds a point, or the micro level's single region (micro has one
tile). Source geometry is parsed on the main thread, the bake runs on a
worker (`bake_from_source_geometry_data_async`), and the region swaps its
mesh when it lands. `Destruction.nav_pending` counts bakes in flight.

### Hooks outside `src/world/destruction`

- `interior_building.gd`: broken edges, rubble, holes in the outer
  collision and a hole patch on the facade it hides behind.
- `building.gd`: shell walls through `PanelWalls`.
- `door.gd`: hp, broken state.
- `car.gd`: one call in `_on_body_entered`.
- `verbs.gd`: the `breach` row; `items.gd`: the sledgehammer;
  `level_micro.gd`: a sledgehammer pickup.
- `fx.gd`: `Fx.dust`.
- The `Destruction` node attaches itself under the world the first time a
  wall owner is ready, so `world.gd` is untouched.

## Report

Status: done. Branch `worktree-agent-a41733c4648e21de1` on milestone-1
68ebe32, code in ce254a7, milestone-1 4af4104 merged in. No assets
downloaded.

### What landed

- `src/world/destruction/destruction.gd`: materials table, damage
  sources, breaking (sound, dust, debris, noise, crime), fire weakening,
  debris pool, background navmesh rebake.
- `src/world/destruction/panel_walls.gd`: explicit panel rows for shells,
  persistent as `walls_<row id>`.
- `src/world/destruction/wall_body.gd`: wall collision that forwards
  bullets and rams; `breach_focus.gd`: the sledgehammer's target.
- `interior_building.gd`: broken edges, rubble, holes in the outer
  collision, facade hole patches, structural rule, panel API, rebuild.
- `building.gd`: shell walls as panels (brick piers and walls, drywall
  sills and headers, glass panes, drywall lobby partitions).
- `door.gd`: hp and a persistent broken state.
- `car.gd`: one deferred call into the wall it hit.
- `verbs.gd`: `breach` row (G with a sledgehammer); `items.gd`:
  `sledgehammer`; `level_micro.gd`: `pickup_sledgehammer_1` on the
  sidewalk west of the walk-up; `interiors.gd`: `wall_material` and
  `owner` on the two micro rows; `fx.gd`: `Fx.dust`.

### Acceptance (tests/test_destruction.gd, 10 tests)

| criterion | test | result |
|---|---|---|
| sledgehammer opens a hole between two rooms | test_a_sledgehammer_opens_a_hole_between_two_rooms | measured: G with the sledgehammer, two blows on drywall, a ray passes, the player walks through on the rebaked navmesh |
| car at speed breaks glass and drywall | test_a_car_rammed_into_a_shopfront_breaks_glass_and_drywall | measured: driven by input at 11.8 m/s into the diner; 3 columns of glass and sill broke, brick piers held, the nose ended inside |
| slow car does not | test_a_slow_car_only_dents_the_shopfront | measured |
| car explosion blows a hole | test_a_car_explosion_blows_a_hole_in_a_brick_wall | measured: brick facade of the walk-up open where the car stood, the facade 7 m away stands; the structural rule took the floors above a 3-wide breach (4 floors) |
| glass from bullets, brick not | test_bullets_shatter_glass_but_not_brick | measured: pistol by input; brick took 0 damage |
| holes persist | test_holes_persist_across_leaving_and_save_load | measured: wall hole and diner pane survive unload/reload and save/load, navmesh rebakes after load |
| NPC uses a new hole; guard follows | test_the_navmesh_reroutes_through_a_new_hole_and_a_guard_follows | measured: path outside to room 11.5 m before the rebake, 5.2 m after; the pursuing guard entered through the breach, not the street door |
| breaching is a witnessed crime | test_breaching_is_a_witnessed_crime | measured: one sledgehammer blow on the diner glass; the cook saw vandalism and reports |
| fire weakens | test_fire_weakens_drywall_but_not_brick | measured: a burning bench took a partition from 60 to 47.6 hp in 4 s |
| debris and perf | test_debris_is_pooled_and_ten_breaches_stay_cheap | measured: 40 debris bodies (cap 40) after 10 breaches; windowed worst frame 24.4 ms, 0 frames over 33 ms, draw calls max 585; navmesh parse 3.3 to 5.5 ms on the main thread |

Planted defects (measured): no navmesh rebake fails the guard test (the
guard came in by the street door); no `prop_broken` emission fails the
crime test; no wall rebuild on load fails the persistence test.

### Commands and results (machine shared, load 7 to 8)

| command | result |
|---|---|
| `tools/test.sh` before any change | 217 passed, 1 failed: test_perf headless p95 5.62 ms (load) |
| `tools/check.sh` | no script errors |
| `tools/test.sh` with the track | 226 passed, 1 failed: test_perf headless p95 4.23 ms against 4.0 (load 8) |
| `tools/test.sh test_destruction` | 10 passed |
| `WINDOWED=1 tools/test.sh test_destruction --shots evidence/shots` | 9 passed (before the fire test was added); 0 frames over 33 ms |
| `WINDOWED=1 tools/test.sh test_controls` / `test_showcase` | 1 passed / 6 passed |
| pre-commit runs of ce254a7 (load 7 to 8) | first: test_menus `test_hud_frame_cost` red (0.07 ms alone, passes 2/2 rerun); second: the nav test red once (map not yet synced; passes 3/3 alone, now polls up to 1 s); third: only test_perf red, allowed by the load rule |

### Shots

- `docs/evidence/destruction_blast_hole.png`: the burnt car beside the
  walk-up, dark breaches up the brick facade.
- `docs/evidence/destruction_car_in_diner.png`: the car driven into the
  diner storefront.
- `docs/evidence/destruction_guard_through_breach.png`: the guard
  entering the walk-up through the breach.

### Deviations

- The micro level has one navmesh region, so "the affected tile" is the
  whole micro map, rebaked on a worker; the parse (3 to 6 ms) stays on
  the main thread. NYC tiles rebake per tile, untested; the NYC parse
  covers the whole level and may hitch (guess).
- The corner shop is a GLB built in `world_builder.gd` (out of scope);
  its walls are not panels. Its window was already a Destructible.
- Slabs do not break; generated buildings' facade windows are drawn on
  the wall and do not shatter separately.
- Shell owners default to the row id (`diner`, `laundromat`, `lobby`).
- Facade hole patches are axis-aligned in the building frame, right for
  rectangular footprints only.
- Melee weapons (bat, fists) do not hit walls: `Humanoid.swing` targets
  people only (src/actors out of scope). The sledgehammer is a tool used
  through the verb.

### Follow-ups

| id | phase | item | why |
|---|---|---|---|
| D1 | destruction | tile the micro navmesh (or parse only the dirty tile's sources) | parse is whole-level on the main thread |
| D2 | destruction | measure a breach in NYC with tiles | NYC parse cost unknown |
| D3 | destruction | corner shop walls as panels (world_builder.gd) | only micro shop left solid |
| D4 | destruction | bat swings hit walls (Humanoid.swing) | actors scope |
| D5 | destruction | slab panels and window glass on generated facades | brief items left out |
| D6 | destruction | save partial panel damage | only broken panels persist |
