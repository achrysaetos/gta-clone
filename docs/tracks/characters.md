# Track: characters (backlog 4.2, absorbs 1.14)

Status: see the final section. Labels: **measured** (I ran it and read the number or the image), **inferred** (follows from measured facts), **guess**.

## What landed

People in Faultline are now skinned, animated characters instead of the procedural joint rig.

- **Assets.** Quaternius Universal Base Characters (male and female bodies, six hairstyles) and the Quaternius Universal Animation Library. Both are CC0. Both packs use the same 65-bone humanoid rig, so the clips need no retargeting. `tools/blender/characters/build_characters.py` turns the downloads into `assets/third_party/quaternius_characters/character_{male,female}.glb`. Each GLB has one skinned mesh, one material and 11 clips. The script also writes `character_meta.json` with clip lengths, clip ground speeds, region ids and waist and collar heights. `AssetMeta` reads that file next to `asset_meta.json`.
- **One draw call per person.** Each body is a single surface with a single shared `ShaderMaterial` (`assets/characters/character.gdshader`). Vertex color carries the body region (skin, trunk, sleeve, trouser, shoes, brows, eyes, hairstyle N), the position along the limb, and the bind-pose height. Instance uniforms carry skin, shirt, pants, shoes and hair colors, plus the hairstyle, sleeve length, trouser length and beard. Unused hairstyles collapse to a point in the vertex shader. The waistband and collar are cut per pixel by height, so hems are straight lines.
- **Appearance.** `HumanoidRig.look_for(palette)` hashes the palette into body, hairstyle, beard, sleeve length and trouser length. The look depends only on the palette, which the world rebuilds from its seed, so it survives save and load with nothing saved. A palette may override with `body` or `hair_style` keys.
- **Animation state machine.** An `AnimationTree` built in code is shared by every character, with per-character parameters. Locomotion is idle, walk, run (Jog_Fwd) and sprint, cross-faded by body speed bands. Each gait plays at body speed divided by the clip's own ground speed, measured from the root-motion export, so planted feet stay planted. An upper-body Blend2 adds the pistol aim pose. An upper-body OneShot plays the hit reaction. A Transition node holds the full-body states `move`, `seated`, `driving` and `dead`. `rig.state()` reports `idle`, `walk`, `run`, `sprint`, `seated`, `driving` or `dead`, read back from the tree.
- **Cost control.** The tree advances only when the body ticks it, so people inside buildings cost nothing. NPCs advance at 30 Hz, and at 15 Hz beyond 24 m from the player. The player advances at 60 Hz. Tree parameters are written only when they change.
- **Footsteps.** `footstep` fires once per foot contact of the playing gait. The push-off counts as the first contact, and `test_audio` stays green.
- **Drivers are visible.** `Humanoid.enter_vehicle` no longer hides the rig. The driving pose drops 0.38 m under `Car.seat_transform()` so the head stays under the sedan roof.

Public surface kept for callers outside this track: `build`, `footstep`, `gun`, `flinch`, `die`, `revive`, `visible`. `animate` changed signature to `animate(delta, speed, aiming, armed, pose)`. Its only caller is `humanoid.gd`.

## Tests

`tests/test_characters.gd`:

- `test_animation_state_follows_intent`: the state is idle at rest, run while running, sprint while sprinting, idle after stopping, seated when sitting, driving in a car, dead when dead, and still dead when movement is held.
- `test_aim_and_hit_layers`: the aim layer is on while aiming armed and off otherwise, the pistol shows only when armed, and the hit OneShot fires when hurt.
- `test_planted_feet_do_not_skate`: horizontal travel of the planted foot is under 20% of body travel at run and at sprint. Measured slip is run 17% and sprint 9%. With the rate fix reverted (rate pinned to 1) run slip is 36% and the test fails, which shows it detects the defect. It also caught the model facing backwards during development, at 217% slip.
- `test_people_look_different_and_stay_that_way`: every person is one surface, residents show at least 6 distinct looks (24 measured among 32 people), and looks are identical after save and load.
- `test_poses_close_up` (windowed only): renders aim, run, seated, driving, hit, dead, default zoom and overview shots, and asserts draw calls under 600 at overview zoom.

## Measured numbers

| What | Before (HEAD bceddf8) | After |
| --- | --- | --- |
| Draw calls, crowd at overview zoom (test_poses_close_up) | n/a | 286 (measured) |
| Draw calls, test_perf windowed max | 812 (measured) | 320 (measured, 2 runs each) |
| test_perf rendered p95, interleaved windowed A/B at load 9-11 | 44.56, 20.85 ms | 19.50, 21.36 ms (measured; both miss the 16.6 ms gate at this load) |
| Rig `animate` cost per frame, 33 bodies, headless | n/a | 0.30 ms, of which tree advance 0.13 ms (measured, instrumented run) |
| test_perf sim-only, interleaved A/B, mean of 3 | p50 1.67, p95 3.03 ms | p50 1.69, p95 3.02 ms (measured) |
| Characters on disk | 1 procedural GLB | 3.6 MB committed (2 GLBs, 2 detail PNGs, meta) |
| Triangles per person | about 1.5k (guess from the part kit) | 12.5k male, 13.1k female, all six hairstyles included |

The test_perf 4 ms sim gate flakes on this machine while six tracks run at once (load average 7 to 11). HEAD's own rig failed the same gate in a full run at that load (p95 5.76 ms, measured). In isolated interleaved runs, old and new are within noise of each other.

## Shots

`docs/evidence/characters_run_close.png`, `characters_seated_close.png`, `characters_dead_close.png`, `characters_default_zoom.png`, `characters_midday_street.png` (test_showcase midday view: walkers, bench sitters, outfit variety).

Windowed runs: `test_characters` 5/5, `test_showcase` 6/6, `test_controls` passed (measured). One showcase run spent 404 s in `test_buildings_never_hide_the_player`. A rerun took 1.9 s and headless takes 0.9 s, so I did not chase it (cause unknown; a stalled background window is a guess).

## Deviations from the brief

- `src/core/asset_meta.gd` now also reads `assets/third_party/quaternius_characters/character_meta.json`. The pipeline's `asset_meta.json` is regenerated wholesale by `build_all.py`, so writing character rows into it would be lost on the next run by any track.
- `src/actors/humanoid.gd`: the three `rig.animate` calls changed to the new signature, `_prev_vel` (used only for the old rig's lean) is gone, and the rig is no longer hidden in vehicles.
- Only Superhero proportions exist in the free Standard pack, so every body is muscular. Regular and Teen bodies are in the paid Source version, which I did not buy.
- The walk clip covers 0.975 m/s and NPCs walk at 1.9 m/s, so walking plays at 1.95x. It is foot-locked, but the cadence is brisk (inferred from the numbers; it looks hurried in motion, guess).
- The 4 ms sim and 16.6 ms rendered gates could not be shown green on this machine during the parallel pass, because HEAD fails them too at the same load. Rerun `tools/test.sh test_perf` and `WINDOWED=1 tools/test.sh test_perf` on an idle machine before merging.

## Follow-up backlog rows

| id | track | item | done when |
| --- | --- | --- | --- |
| 4.2a | assets | Remove `character_parts` from `tools/blender/registry.py` and the contact sheet; the game no longer loads it | pipeline builds without it, contact sheet updated |
| 4.2b | vehicles | Size `Car.seat_transform()` for a visible driver, then drop `HumanoidRig.STATE_DROP["driving"]` | driver's head under the roof in every car model with no drop |
| 4.2c | gameplay | NPC walk speed (1.9 m/s) against the walk clip (0.975 m/s) plays walks at 1.95x; consider 1.3-1.5 m/s | walking cadence looks natural in a close shot |
| 4.2d | characters | Aim pitch from `Pistol_Aim_Up` and `Pistol_Aim_Down` (in UAL, not exported yet) and a turn-in-place clip | aiming at a balcony tilts the arms |
| 4.2e | characters | Regular-proportion bodies (paid Source pack or another CC0 source) for body-type variety | at least two builds per sex |
| 4.2f | characters | Footstep timing from measured contact frames instead of half-cycle phase | footstep sound lands on the visible contact |

## Status

Done, apart from proving the frame-time gates on an idle machine. Everything in ACCEPTANCE is implemented and tested. The p95 gates fail at this machine load for HEAD and for this branch alike (measured).
