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
| 1.11 | Draw-call reduction: vertex-color palette for buildings and props in the Blender pipeline (surfaces = materials today, 8-12 per building) | todo, deferred | draw calls < 400 in test_perf; do after measuring 40 NPCs (2.2) |
| 1.12 | Occluder hiding also reveals NPCs engaged with the player (the guard is hidden behind the south office block during firefights) | done | test_showcase asserts a pursuing guard is visible; firefight shots show him |

| 1.13 | Review leftovers: one kill counts as discharge + assault + murder so each witness takes three standing hits; NPC auto-close can shut the door on a player standing in it; damaging an owned car is no crime | done | a test per case |

## Phase 2. Living neighborhood

| # | Item | Status | Acceptance |
| --- | --- | --- | --- |
| 2.1 | Daily schedules driven by the clock (home, work, shop, bench, stroll); indoors = not simulated | done | test_population (commute, day vs night, seats, save/load) |
| 2.2 | 24 seeded residents plus authored NPCs | done | test_perf: p95 12.9 ms rendered with the crowd |
| 2.3 | NPC drivers and a traffic lane graph | todo | cars follow lanes, stop for obstacles |
| 2.4 | Police vehicle response at 2+ stars | todo | a patrol car arrives and pursues |
| 2.5 | Inventory HUD, Q uses the right healing item, searching bodies (a witnessed crime) | done | test_inventory |
| 2.6 | More enterable interiors | todo | |

| 2.7 | Needs layer under schedules (hunger, money, fatigue bend the day; shopping spends cash that the shop keeps) | todo | a hungry resident detours to the shop; the shop's till grows |
| 2.8 | Crosswalk use: strollers cross at crossings, not mid-block | todo | no stroll path crosses the road outside a crosswalk |

| 2.9 | Investigate: an idle NPC turned ~90° in 3 frames in a test | done | not a game bug: the test cleared the routine mid-walk, and the body acted on the previous frame's walk intent for one frame (0.63 m/s = one frame at 38 m/s²) and turned. Two earlier explanations (teleport velocity, separation shove) were wrong. The test now clears intent too |

## Phase 3+. Emergent simulation

Fire and spread, vehicle explosions, power and infrastructure (street lights already depend on intact lamp posts), factions with territory, reputation beyond standing, rumor propagation between NPC memories, simulation LOD and streaming.
