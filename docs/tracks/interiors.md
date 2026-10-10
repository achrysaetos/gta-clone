# Track interiors (pass 4)

## Design

Every building can be entered. A seeded generator turns a footprint polygon,
a floor count and a use into an `InteriorPlan`. A builder turns a plan into
nodes when the player comes near and frees them when the player leaves. What
the player changes is kept as a diff against the plan, so the plan itself is
never stored.

### Data shape: InteriorPlan

The plan is plain data in the building's local frame: meters, X along the
longest footprint edge, Z across it, the street door on whichever side the
caller hints. Floors share their layout dictionaries by reference, so a
40-floor tower costs three layouts, not forty.

```
plan = {
  "cell": 1.5,                    # grid pitch, meters
  "origin": Vector2,              # local x,z of cell (0,0)'s min corner
  "nx": int, "nz": int,
  "mask": PackedByteArray,        # 1 where a cell lies wholly inside the footprint
  "entrance": {"cell": Vector2i, "out": Vector2i},   # street door on the cell edge facing `out`
  "core": {"cells": [Vector2i], "front": [Vector2i], "up": Vector2i, "right": Vector2i,
           "origin": Vector2i, "elevator": Vector2i or null, "elevator_front": Vector2i},
  "levels": [float],              # slab elevation per floor, plus the roof
  "floors": [ {"level": int, "elev": float, "height": float, "template": String,
               "rooms": [ {"id": int, "type": String, "cells": [Vector2i]} ],
               "room_of": PackedInt32Array,          # cell -> room id, -1 outside, -2 core
               "doors": [ {"a": room, "b": room, "ca": Vector2i, "cb": Vector2i} ],
               "furniture": [ {"key": String, "kind": String, "room": int,
                               "pos": Vector2, "rot": float, "size": Vector2} ] } ],
}
```

A room's polygon is its set of grid cells: a rectilinear polygon stored
exactly, which makes adjacency, shared walls and reachability set lookups.
Footprints that are triangles or L-shapes rasterize to the cells that lie
wholly inside them; only the largest connected patch is kept.

- **Core.** One stair core (2 x 4 cells) in the same cells on every floor:
  flight A rises from the front-left cell row to a landing at the back,
  flight B returns to the front-right and arrives one floor up. Buildings of
  `ELEVATOR_MIN_FLOORS` or more add an elevator cell beside it. The cells in
  front of the core are circulation on every floor.
- **Circulation.** Room 0 on every floor: the row in front of the core run
  out to the walls, plus, on the ground floor, the shortest path from the
  street door. Open-plan templates merge most rooms into it.
- **Rooms.** The cells left over split into regions by seeded binary
  partition until each fits the template's room size. Leftover slivers join
  a neighbor.
- **Doors.** A breadth-first tree over room adjacency from the circulation
  room puts one door per tree edge, on the middle of the shared wall. Every
  room is therefore reachable from the street door by construction; the
  validator checks it anyway.
- **Furniture.** Rows come from the template's furniture list per room type.
  Each piece backs onto a wall, never covers a door cell, an access cell or
  the street door cell, and is only kept if the room's door and access
  cells stay connected through free cells.

### Templates (data rows)

`InteriorGen.TEMPLATES` holds one row per floor kind. `main` is the
circulation room's type; `merge` makes the floor open-plan (all but the
program rooms join the circulation); `room` is the largest room in cells;
`program` names the room types handed out (open plans: the kept back rooms;
otherwise cycled).

| template | main | merge | program | furniture (by room type) |
|---|---|---|---|---|
| walkup | hall | no | living, bedroom, kitchen, bedroom, bath | bed, wardrobe, sofa, desk, fridge, counter, shelf |
| apartment_tower | hall | no | living, bedroom, kitchen, bath | as walkup |
| office | open_office | yes | meeting, office, office | desk, chair, shelf |
| retail | sales_floor | yes | storage, office | shelf, counter, crates |
| restaurant | dining | yes | kitchen, restroom | desk (table), chair, fridge, counter |
| hotel | corridor | no | guest_room | bed, wardrobe, chair |
| lobby | lobby | no | living, bedroom, kitchen, bath | mailboxes, sofa, planter + apartment rooms |

`InteriorGen.USES` maps a building use to its floor templates
(`walkup`: lobby, then walkup; `tower`: lobby, apartment_tower; `office`:
retail, office; `hotel`: lobby, hotel; `mixed`: restaurant, walkup), and
`InteriorGen.use_for(landuse, floors, bldgclass)` maps NYC land-use codes.

Furniture kinds are `Destructible.KINDS` rows with verb properties: beds
and wardrobes hide you, sofas and beds seat you, fridges, shelves, desks,
counters, crates and mailboxes are containers, desks and counters can be
climbed, chairs wedge doors.

### Persistence: seed + diff

A generated building is one persistent entity (`persist_id` `bld_<id>`) that
is never freed. It owns `diff`: furniture key -> the piece's
`save_state()`, or `{"gone": true}` when it was carried out; door key ->
the door's `save_state()`. When a floor's contents unload, each piece's
state is compared to the state it was built with; only differences are kept.
`save_state()` flushes the live floor first, so a save taken indoors holds
everything. Rebuilding applies the diff after building the plan's furniture.

### Streaming

- At world build: the building's outer collision (footprint walls with the
  street-door gap) and the ground floor's slab and walls, so the navmesh
  bakes through the ground floor and residents can walk to their rooms.
- Within `LOAD_RADIUS` of the footprint: visuals for every floor, collision
  for the upper floors and the stairs, built a floor per frame. Within
  `NEAR_RADIUS` or inside, anything left is finished at once.
- Contents (furniture, room doors, elevator call point, lights) exist for
  the player's current floor only. Changing floor by stairs or elevator
  unloads the old floor's contents and loads the new one's.
- Past `UNLOAD_RADIUS`: everything but the always-on part is freed.

While the player is inside, the exterior (the backdrop GLB, or the
generated shell) is hidden, floors other than the player's are hidden, and
the current floor's exterior walls facing the camera are hidden. Interior
partitions are drawn at a cutaway height; their collision is full height.

### API for the NYC builder

`src/world/nyc/*` belongs to the nyclook track, so nothing there calls this
yet. The call is two lines per tower:

```
var spec := Interiors.nyc_spec(tower, base_y)   # a NycLevel "towers" row
spec["exterior"] = facade_node                  # optional: hidden while the player is inside
spec["entrance"] = Vector2(x, z)                # optional: a street-side world point
content.add_child(InteriorBuilding.create(spec))
```

`nyc_spec` sets `skeleton: false`: nothing of the building collides or
exists beyond its facade until the player comes within 26 m, the plan is
generated on a worker thread, and the outer walls with the street door gap
are built with the floors. The NYC builder must then drop its own solid
collider for that tower (the outer walls replace it), or keep it and leave
the tower closed. Full spec keys: `id` (persist id `bld_<id>`), `footprint`
(world X,Z ring), `floors`, `use` (`InteriorGen.USES` key; see
`InteriorGen.use_for(landuse, floors, bldgclass)`), `seed`, `base_y`,
`levels` or `ground_h`/`floor_h`, `entrance`, `exterior`, `facade` (hex
color of the outside wall faces), `skeleton`.
`test_the_flatiron_wedge_is_enterable_through_the_nyc_api` exercises this
path with the Flatiron's wedge footprint, 22 floors, off the main thread.

## Report

Status: done. Branch `worktree-agent-a31d7613256ab433f` on milestone-1
6c7f527, commits 3728589 and e6697ef. No assets downloaded.

### What landed

- `src/world/interiors/interior_gen.gd`: the generator and the plan
  validator. Templates, furniture lists and building uses are data rows.
- `src/world/interiors/interior_building.gd`: plan to nodes, streaming,
  floor slicing and cutaway, stairs, doors, furniture, the diff, and
  `create()` for any footprint.
- `src/world/interiors/elevator.gd`: the call point on each floor of a
  building with an elevator.
- `src/world/interiors/interiors.gd`: the micro rows (the north-west
  walk-up, 4 floors, and the north office, 5 floors with an elevator), the
  hook that swaps their solid GLB collider for a generated building,
  `house()` to point a place at a generated room, and `nyc_spec()`.
- `src/world/destructible.gd`: ten furniture kinds appended to `KINDS`
  (bed, sofa, wardrobe, fridge, shelf, desk, counter, mailboxes, planter,
  crates) with verb properties. Chairs and trash bins reuse existing rows.
- `src/sim/verbs.gd`: two appended rows, `ride_up` (E) and `ride_down` (G).
- `src/world/world.gd`: one line, the micro hook before the navmesh bake.

### Acceptance (tests/test_interiors.gd, 9 tests)

| criterion | test | result |
|---|---|---|
| valid plans for any footprint | test_every_nyc_footprint_gets_a_valid_plan | measured: all 445 distinct NYC footprints (flatiron + madison_square) plan and validate; 4203 floors, 10801 rooms, 29787 furniture rows on ground and top floors; 1 multi-floor footprint too narrow for a stair core falls back to one floor |
| triangles and L-shapes | test_triangles_and_l_shapes_get_stairs_rooms_and_furniture | measured: triangle, L and a 40 x 6 m sliver, every use, six floors each, valid; the sliver gets stairs but no room for an elevator |
| two solid buildings enterable, walk in, up, out, slicing | test_walk_in_up_the_stairs_and_back_out | measured: through input actions, street door to the stairs, up three flights to the top floor, down and out; on each floor only that floor's interior shows, floors below show as facade |
| elevator | test_the_elevator_rides_between_floors_loading_only_the_target | measured: E rides up four times, G down four times; each ride frees the floor left behind and builds the target |
| built on approach, freed on leave | test_built_on_approach_and_freed_on_leave | measured: built at the 26 m radius while walking toward it, floors built a slice per frame, freed past 36 m |
| changes survive | test_changes_survive_leaving_and_save_load | measured: broken, moved, carried-off furniture and a locked door survive leaving and coming back, then save and load |
| residents use generated homes | test_a_resident_walks_home_to_a_generated_room | measured: with `home_apt_nw` pointed at a generated bedroom, a resident walks in through the street door and goes in inside that room |
| no hitch entering and leaving 6 floors | test_entering_and_leaving_six_floors_does_not_hitch | measured, windowed (load average 13 to 17 from other agents): 1259 frames, p50 13.25 ms, p95 15.40 ms, max 25.78 ms, 0 frames over 33 ms, the 17 build, unload and floor-change frames 12.7 to 16.4 ms |
| NYC path | test_the_flatiron_wedge_is_enterable_through_the_nyc_api | measured: Flatiron wedge, 22 floors, planned on a worker thread, elevator to the top |

Each acceptance test was checked against a planted defect (measured):
dropping a third of the doors fails both plan tests (444 of 445 NYC plans
invalid); disabling the diff recording fails the persistence test on all
five properties; showing every floor's interior fails the slicing checks.

### Commands and results (all measured on a machine shared with other agents)

| command | result |
|---|---|
| `tools/test.sh` before any change | 188 passed, 0 failed |
| `tools/check.sh` | no script errors |
| `tools/test.sh test_interiors` | 9 passed, 0 failed; the plan property test takes 6.9 to 8.1 s (threaded) |
| `tools/test.sh` (pre-commit run of e6697ef, load 8) | 196 passed, 1 failed: `test_frame_budget_while_driving` headless p95 4.99 ms against the 4.0 ms gate |
| `test_frame_budget_while_driving` headless, same load, hook on vs off | p95 4.66 / 5.15 ms with interiors, 4.92 / 5.36 ms with the micro hook commented out: the gate fails under load either way |
| `WINDOWED=1 tools/test.sh test_perf`, hook on vs off | p95 18.60 ms and 22.69 ms with, 19.31 ms without; draw calls 409 with, 405 without; video memory 257 MB both |
| `WINDOWED=1 tools/test.sh test_controls` | 1 passed |
| `WINDOWED=1 tools/test.sh test_showcase` | 6 passed |
| `WINDOWED=1 tools/test.sh test_entering_and_leaving --shots evidence/shots` | 0 frames over 33 ms, p95 15.40 ms |

The coordinator should rerun `test_perf` idle; the A/B above says the
interiors add no measurable frame cost while passing by (guess, given the
noise: under 0.5 ms headless).

### Shots

- `docs/evidence/interiors_walkup_first_floor.png`: the walk-up's first
  floor, rooms, doors, stairs, the ground floor below as facade.
- `docs/evidence/interiors_walkup_top_floor.png`: the top floor with the
  stairwell rail.
- `docs/evidence/interiors_office_elevator.png`: an office floor, the
  elevator prompt (E up to floor 4, G down to 2).
- `docs/evidence/interiors_l_tower_top.png`: the L-shaped six-floor tower
  from the perf test, top floor.

### Deviations

- `src/sim/verbs.gd` is read-only for this track. The brief asks for an
  elevator verb row, and rows only live there, so two rows and two
  one-line effects are appended. Nothing existing changed.
- Room polygons are cell sets on a 1.5 m grid, not free polygons. They are
  exact rectilinear polygons; diagonal footprint edges become a stepped
  interior wall a little inside the facade (visible in the Flatiron).
- Residents do not live in generated rooms by default. Pointing
  `home_apt_nw` at a generated room broke `test_worker_commutes_from_home_to_work`:
  the worker Ana starts her day inside the building, arrives at
  `work_office_n` after nine coworkers have gone in, and the hidden
  coworkers still push her away. Root cause (measured by a one-line
  experiment, reverted): `Humanoid._separation` does not skip bodies with
  `inside` set. `src/actors` is out of scope, so the default stays as it
  was and the resident test points the place itself with
  `Interiors.house`. Follow-up I1.
- The micro office has five floors (its GLB's window grid), so the
  six-floor perf test uses an L-shaped tower placed through `create()` on
  the empty parking lot east of the cross street.

### Follow-ups

| id | phase | item | why |
|---|---|---|---|
| I1 | interiors | `Humanoid._separation` skips bodies with `inside`; then `Interiors.house` the micro homes by default | hidden NPCs push live ones away from the door they hid at |
| I2 | interiors | NYC builder calls `Interiors.nyc_spec` per tower and drops that tower's solid collider | nyclook owns src/world/nyc |
| I3 | interiors | the plan property test takes about 7 s under load; profile `_split` and `_furnish` (per-call dictionary lookups) | suite time |
| I4 | interiors | NPCs use stairs and elevators (navmesh per floor, or links) | only the ground floor is in the navmesh |
| I5 | interiors | desk, wardrobe, toilet and bathtub models; desks reuse the diner table and wardrobes are plain boxes | look |
| I6 | interiors | a carried piece saved mid-carry comes back at its plan position after load | carried furniture has no persist id |
