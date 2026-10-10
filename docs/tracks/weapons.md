# Track weapons (pass 2)

Branch `worktree-agent-aa7116ab41ea3ba89`, based on `milestone-1` at `ce1343f`. Every claim is labeled measured, inferred or guess.

## What landed

**Weapon table** (`src/core/items.gd`). `Items.WEAPONS` has five rows. Each row has a name, a slot (its number key), a kind (`melee` or `gun`), damage, interval, noise radius, knockback and the `Law.HARM` key a hit counts as. Guns also have pellets, mag, spare, reload, range, spread and gunshot pitch.

| weapon | slot | feel | numbers |
|---|---|---|---|
| fists | 1 | short jab, counts as a brawl | 14 dmg, 0.45 s, reach 1.4 m |
| bat | 2 | long reach, heavy shove, counts as assault | 34 dmg, 0.7 s, reach 2.1 m, knockback 7 m/s |
| pistol | 3 | accurate, about 6 rounds a second while held (unchanged) | 34 dmg, 0.17 s, mag 12 |
| shotgun | 4 | 8 pellets, wide spread, short range, one hard knockback | 8 x 12 dmg, 0.9 s, mag 6, range 22 m, spread 0.09 |
| smg | 5 | 13 rounds a second, loose spread | 17 dmg, 0.075 s, mag 30, spread 0.045 |

`Items.DEFS` gains item rows for the bat, the three guns and three ammo boxes. Taking a weapon item arms the taker. Taking an ammo item adds rounds to that weapon's reserve, even if the weapon is not carried yet.

**Humanoid** (`src/actors/humanoid.gd`, weapon handling only). The body carries `weapon` (in hand), `weapons` (carried, slot order), and `rounds` and `reserves` per weapon. `armed`, `ammo` and `reserve` are now derived properties of the weapon in hand, so `npc_brain.gd`, `hud.gd`, `world.gd`, `dispatch.gd` and `world_builder.gd` work unchanged. Setting `armed = true` puts a gun in hand (a pistol if none is carried). Setting `armed = false` takes every gun away, as an arrest does, and keeps the bat. `fire_at` casts one ray per pellet. Pellets that hit one body add up to one blow: one `take_damage`, one stagger, one knockback. `punch()` became `swing()`, which uses the melee weapon in hand (fists while a gun is in hand). New: `give_weapon`, `select_weapon`, `select_slot`, `cycle_weapon`, and `SWITCH_TIME` (0.25 s before a newly selected weapon can attack). Save state stores `weapon`, `weapons`, `rounds` and `reserves` in place of `armed`, `ammo` and `reserve`.

**Controls** (`src/actors/player_controller.gd`, `Game.ACTIONS` appended). Keys 1 to 5 select the carried weapon in that slot. X cycles through carried weapons. A switch toasts the weapon name. The mouse wheel stays on zoom, because `iso_camera.gd` and `hud.gd` own it.

**Level pickups** (`src/world/level_micro.gd`, appended rows only). A bat and pistol ammo lie on the west sidewalks. A shotgun with shells sits on the north sidewalk by the laundromat, and an SMG with ammo sits east of the cross street. All are free to take (no owner).

**Meshes** (`tools/blender/assets/weapons.py`, registry rows). Procedural shotgun, SMG, bat and ammo box, built by the existing Blender pipeline and validated. They are about 200 triangles each. The pistol pickup reuses the existing `pistol.glb`. I ran only the build, validate and import steps. I did not run the contact-sheet render, so the shared contact sheet PNGs are untouched.

**Harness** (`tests/harness.gd`). `shot()` now calls `RenderingServer.force_draw(false)`, reads the root viewport back synchronously, and encodes the PNG on a `WorkerThreadPool` task that `teardown()` joins.

## Harness stall: root cause and fix

The old `shot()` awaited `process_frame` and then `RenderingServer.frame_post_draw`. Two faults follow from that:

1. Physics kept ticking while the test waited. Measured: every shot advanced `Game.sim_time` by one tick (0.0167 s). `test_weapons.gd:test_shot_costs_no_simulation_time` fails on the old harness (`expected 0.15, got 0.1667`) and passes on the new one.
2. `frame_post_draw` arrives only after the main loop draws and presents a frame. Godot 4.7 has no window-occlusion handling (inferred: the selector `windowDidChangeOcclusionState` does not appear in the binary's strings). So the wait is bounded by how fast macOS lets a covered window present, which earlier tracks measured at 30 s to 3 min per shot. That presentation throttling is inferred. I could not reproduce a covered window here: the game window opens on a secondary display, and covering it with a borderless in-process window did not slow frames.

The new `shot()` draws without presenting and never awaits a frame. A shot can therefore no longer depend on the window being visible, and it costs zero physics frames by construction.

| measure | before | after | label |
|---|---|---|---|
| sim time per shot | 0.0167 s (1 tick) | 0.000 s | measured |
| wall time per shot (visible window) | 520 to 1000 ms | 27 to 30 ms | measured |
| of which `save_png` on the main thread | 590 to 750 ms | 0 (worker thread) | measured |
| `WINDOWED=1 tools/test.sh test_showcase --shots`, visible window, total | 30.2 s | 31.8 s | measured at load 7 to 8 (noise) |
| same with the window covered | 30 s to 3 min per shot (earlier tracks) | not measured | could not cover the window |

The first version of the worker-thread save passed `img.save_png.bind(path)`. A bound method Callable does not keep its RefCounted object alive, so most images were freed before they were written. Measured: only 1 of 5 shots was saved. The task is now a lambda that captures the image, and the harness test asserts the file exists.

## Tests

`tests/test_weapons.gd` (7 tests, driven through input actions):

- `test_shot_costs_no_simulation_time`: windowed only. Zero sim time, zero physics frames, under 1 s, file written.
- `test_number_keys_and_cycle_select_carried_weapons`: keys 1 to 5 select slots; X wraps; disarming keeps the bat; an empty slot's key does nothing.
- `test_shotgun_blast_is_eight_pellets_that_spread`: one shell per blast; at 1.5 m exactly 8 x 12 damage lands as one blow; at 8 m some but not all pellets hit (measured 4 of 8).
- `test_pistol_fires_one_round_per_shot`: one 34-damage blow.
- `test_smg_empties_rounds_far_faster_than_the_pistol_when_held`: holding fire for 1 s fires 4 to 7 pistol rounds and 12 or more SMG rounds (measured 6 and 12).
- `test_bat_reaches_and_hits_harder_than_fists`: at 1.75 m fists miss and the bat lands 34.
- `test_level_pickups_arm_the_player_and_top_up_ammo`: walk to the level shotgun, press interact, it is in hand loaded 6/18; shells top the reserve up to 30.

No existing test was changed.

## Commands and results

| command | result | label |
|---|---|---|
| `tools/check.sh` | no script errors | measured |
| `tools/test.sh` (baseline at ce1343f) | 119/120; only `test_perf:test_frame_budget_while_driving` (p95 5.17 ms, load 5.1) | measured |
| `tools/test.sh` (this branch, pre-commit hook of 8ea6d05) | 126/127; only `test_perf:test_frame_budget_while_driving` (p95 4.93 ms, load 8) | measured |
| `WINDOWED=1 tools/test.sh test_weapons --shots evidence/shots` | 7/7 | measured |
| `WINDOWED=1 tools/test.sh test_showcase --shots evidence/shots` | 6/6, 32.3 s total | measured, visible window, load 8 to 9 |
| headless `test_perf` | sim p50 3.05 / p95 4.93 ms (gate 4.0), static mem 122 MB, objects 5539 | measured at load 8; rerun idle |
| `WINDOWED=1 tools/test.sh test_perf` | rendered p50 15.03 / p95 18.96 ms (gate 16.6), draw calls 408 (base 387), video mem 260 MB | measured at load 8.5; rerun idle. The +21 draw calls are inferred to be the six new pickups (mesh plus ring each) |

## Shots

- `docs/evidence/weapons_shotgun.png`: point-blank shotgun blast at a pedestrian (blood, knockback, wanted stars).
- `docs/evidence/weapons_pickups.png`: SMG and ammo box on the sidewalk, with pickup rings.
- `docs/evidence/weapons_bat.png`: bat swing landing at 1.75 m.

What the shots also show: the HUD slot reads `PISTOL` for every gun and `UNARMED / Fists` with the bat in hand. The hand mesh is the pistol for every gun, and nothing is shown for the bat. Both are outside this track's scope (see follow-ups).

## Deviations

- `tools/blender/registry.py` (rows appended) and `assets/generated/asset_meta.json` / `validation.json` (regenerated entries for the four new assets) are outside the literal SCOPE list. The brief allows "weapon assets under tools/blender/", and the pipeline needs registry rows to build them.
- The mouse wheel does not switch weapons; X cycles instead. The wheel is bound to zoom in files this track does not own.
- The pistol stays hold-to-fire rather than semi-automatic. Five existing tests outside this scope hold fire with the pistol.
- Guards and police still carry pistols. A per-role weapon needs either a `weapon` key read by `world_builder.gd` or by `dispatch.gd`. Both are outside this scope.
- `Humanoid.GUN` remains as an alias of the pistol row, because `tests/test_showcase.gd` (outside scope) reads `Humanoid.GUN["mag"]`.
- Saves written before this branch do not load (the `armed`, `ammo` and `reserve` keys are gone). Quicksaves are per-session test artifacts, so I did not add a migration.

## Follow-ups

| id | owner | row | done when |
|---|---|---|---|
| W1 | ui2 | HUD weapon slot reads `Items.weapon(p.weapon)["name"]` and shows ammo whenever `p.armed`; show the bat as a melee slot, not `UNARMED` | the slot reads SHOTGUN 6 / 18 with a shotgun and BAT with a bat |
| W2 | ui2 | Help card lists `1-5 weapon` and `X next weapon` | help card shows both |
| W3 | characters2 | Rig shows the mesh of the weapon in hand (`Items.DEFS[body.weapon]["mesh"]`: `shotgun.glb`, `smg.glb`, `bat.glb` exist) and a two-handed hold for long guns and the bat | a windowed shot of each weapon in hand |
| W4 | ai2 or world | Role or row data gives a guard or police officer a different weapon (`weapon` key read where `armed` is set today) | a police unit fires a shotgun in test_police |
| W5 | weapons | Mouse wheel cycles weapons while aiming (RMB held) and zooms otherwise | needs iso_camera/hud to skip zoom while `aim` is held |
| W6 | harness | Reproduce a covered window and time `WINDOWED=1 tools/test.sh test_showcase` before/after (old harness at `ce1343f`) | before/after times with the window fully covered |
