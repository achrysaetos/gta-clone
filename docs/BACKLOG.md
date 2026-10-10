# Backlog

Status: `done`, `doing`, `todo`. Priority order within each phase. Each item names its acceptance check.

## Phase 0. Pipeline

| # | Item | Status | Acceptance |
| --- | --- | --- | --- |
| 0.1 | Environment preflight (Godot 4.7.2, MCP, Blender 5.2.2, git) | done | decisions.tsv rows 1-3 |
| 0.2 | Headless gameplay harness with input simulation | done | tools/test.sh green |
| 0.3 | Blender -> GLB pipeline with validation and contact sheets | done | pipeline.sh, 31/31, byte-identical |
| 0.4 | Windowed screenshot capture for visual review | done | --shots writes PNGs |
| 0.5 | Session recovery proven by a fresh agent resuming from repo state | done | context-free agent landed 1.8 green (commit d8ed765) |

## Phase 1. First deliverable (micro-neighborhood)

| # | Item | Status | Acceptance |
| --- | --- | --- | --- |
| 1.1 | Controllable animated character, ortho camera with zoom and rotation | done | test_smoke, showcase shots |
| 1.2 | Drivable car with arcade tuning | done | test_vehicle |
| 1.3 | Enterable shop with cutaway, door, buy and steal | done | test_chain |
| 1.4 | Autonomous NPCs: shopkeeper, guard, pedestrians | done | test_chain |
| 1.5 | Theft -> witness -> report -> pursuit -> escape -> persistence | done | test_chain |
| 1.6 | Combat: hitscan pistol, damage, props break, 2-star response | done | test_combat_feedback |
| 1.7 | Save/load (F5/F9) | done | test_persistence |
| 1.8 | Guard firefight fairness: guard shoots at 2+ stars, player can be WASTED and respawns; player can down the guard | done | new test: both outcomes reachable, respawn restores control |
| 1.9 | Use corner_shop.glb and door.glb art instead of code boxes for the shop | done | commit 89be5e7, test_chain green |
| 1.10 | Footsteps, ambient city bed, wanted stingers | done | test_audio |
| 1.12 | Occluder hiding also reveals NPCs engaged with the player (the guard is hidden behind the south office block during firefights) | done | test_showcase asserts a pursuing guard is visible; firefight shots show him |

| 1.11 | Draw calls: palette-baked buildings and props (169 -> 78 surfaces in the kit) | done, partial | 1385 -> 812 measured; characters (17 surfaces x ~30) are the next lever (1.14) |
| 1.14 | Character draw calls: bake character parts to vertex colors with per-NPC tint via instance uniforms | done (4.2) | draw calls < 400 in test_perf |
| 1.13 | Review leftovers: one kill counts as discharge + assault + murder so each witness takes three standing hits; NPC auto-close can shut the door on a player standing in it; damaging an owned car is no crime | done | a test per case |

## Phase 2. Living neighborhood

| # | Item | Status | Acceptance |
| --- | --- | --- | --- |
| 2.1 | Daily schedules driven by the clock (home, work, shop, bench, stroll); indoors = not simulated | done | test_population (commute, day vs night, seats, save/load) |
| 2.2 | 24 seeded residents plus authored NPCs | done | test_perf: p95 12.9 ms rendered with the crowd |
| 2.3 | NPC drivers and a traffic lane graph | done | test_traffic: 60 s on lanes, stop and resume, carjack reported, save/load on lanes |
| 2.4 | Police vehicle response at 2+ stars | done (4.3) | a patrol car arrives and pursues |
| 2.5 | Inventory HUD, Q uses the right healing item, searching bodies (a witnessed crime) | done | test_inventory |
| 2.6 | More enterable interiors | done (4.4) | |

| 2.7 | Hunger, wages and the shop till: residents buy food, the register holds the till, no shopkeeper means no food | done | test_economy |
| 2.8 | Walkers cross roads at crossings (data), routing through nested crossings | done | test_walkers_cross_at_crossings |

| 2.10 | Seated occupants (player or NPC) cannot be shot; bailed-out drivers stand idle and never return to a car | done (4.5) | a shot through a window can hit the driver; a bailed driver resumes a routine |
| 2.11 | A car on a crossing creeps through at 2 m/s, shoving people (no injury below 4 m/s closing). Replace with walkers that avoid parked cars | done (4.5) | no crossing deadlock with the creep rule removed |
| 2.9 | Investigate: an idle NPC turned ~90° in 3 frames in a test | done | not a game bug: the test cleared the routine mid-walk, and the body acted on the previous frame's walk intent for one frame (0.63 m/s = one frame at 38 m/s²) and turned. Two earlier explanations (teleport velocity, separation shove) were wrong. The test now clears intent too |

## Phase 3. Emergent simulation

| # | Item | Status | Acceptance |
| --- | --- | --- | --- |
| 3.1 | Civilians hold personal opinions; grievances scale with severity, one incident counts once; idle neighbors pass stories on at half strength | done | test_rumors, test_one_kill_is_one_grievance |
| 3.2 | NPC crime: a starving resident with no money shoplifts (needs Law to track suspects other than the player) | done (4.5) | hungry broke resident steals; shopkeeper reports; guard pursues that resident, not the player |
| 3.3 | Fire: flammable props burn, spread heat, burn out to wreckage, hurt and scare people; lighter + arson crime | done | test_fire |
| 3.4 | Fire on cars (wrecked car burns, explodes, ignites neighbors) and buildings (shop interior) | todo | a wrecked car fire spreads to a bin; shop fire closes the shop |

## Later

Vehicle explosions, power and infrastructure (street lights already depend on intact lamp posts), factions with territory, reputation beyond standing, rumor propagation between NPC memories, simulation LOD and streaming.

## Phase 4. Production pass (parallel tracks)

Each track runs in its own worktree and writes its report to `docs/tracks/<track>.md`. Only the coordinator edits this file.

| # | Track | Item | Status | Acceptance |
| --- | --- | --- | --- | --- |
| 4.1 | look | PBR materials from CC0 textures, sky and lighting grade, lit windows at night, rain, decals | done | merged 0781568; docs/tracks/look.md |
| 4.2 | characters | Rigged, skinned CC0 characters with an animation state machine replacing the joint rig; absorbs 1.14 | done | merged ca8de4a; 812 -> 387 draw calls measured on the merged build |
| 4.3 | vehicles | Police cars at 2+ stars (2.4), car fire and explosion (3.4 cars), damage visuals, lights, more car models | done | merged 8890b47 + integration b70d47c; test_police, test_car_fire |
| 4.4 | world | More interiors (2.6), a second block with a park and alley, denser props | done | merged via integration e4b7fc4; test_world |
| 4.5 | gameplay | NPC crime with multi-suspect Law (3.2), 2.10, 2.11, combat feel (VFX, hit reactions, a melee weapon) | done | merged 2bbfde6; test_npc_crime, test_occupants, test_crossing, test_melee |
| 4.6 | ui-audio | HUD redesign with minimap and wanted display, title and pause menus, settings, CC0 audio | done | merged via integration 73e67a1; test_menus, test_audio |

Pass 1 closed on the merged build e4b7fc4 (measured, load ~4): 120/120 tests; headless sim p95 1.96 ms (gate 4.0); windowed rendered p95 13.36 ms (gate 16.6), draw calls 387 (was 812), video memory 266 MB. Shots: docs/evidence/pass1_*.png.

## Phase 5. Production pass 2

| # | Track | Item | Status | Evidence |
| --- | --- | --- | --- | --- |
| 5.1 | look2 | Normal-map decode fix (foil sidewalks), fire VFX, rain overcast and wet ground, storefront light, stylized trees with wind, gravel lots, road paint | done | docs/tracks/look2.md, look2_*.png |
| 5.2 | ai2 | Patrol cars pass yielding/stalled cars and take junction claims; 2-star arrests; explosion flight; errands pay the right vendor; 1.4 m/s walk; corner posts removed; police spawn overlap (test-order failure) fixed | done | docs/tracks/ai2.md, ai2_*.png |
| 5.3 | characters2 | Three builds, clothing, role uniforms, punch/bat/hit-direction/cuffed/surrender, aim pitch, measured footstep timing, held weapon meshes | done | docs/tracks/characters2.md |
| 5.4 | ui2 | Generated help card that auto-hides, weapon names, notification feed, camera settings in IsoCamera, CC0 music and rain loop | done | docs/tracks/ui2.md |
| 5.5 | weapons | Weapon table (fists, bat, pistol, shotgun, SMG), slots, pickups; harness shots cost zero sim time and never wait on the window | done | docs/tracks/weapons.md |

Pass 2 closed on 5932748 (measured, load ~3.5): 158/158 tests; windowed rendered p95 14.47 ms (gate 16.6), draw calls 398, video memory 256 MB. Open follow-ups are in each track report (4.7a-e, 4.6k-m, 4.2g-l, W4-W6, car fires on Fx.fire).
