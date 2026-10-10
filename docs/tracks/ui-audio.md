# Track ui-audio (backlog 4.6)

Branch `worktree-agent-abde975cbe237bed9`, based on `milestone-1` at `bceddf8`.

## What landed

**HUD** (`src/ui/hud.gd`, `minimap.gd`, `wanted_stars.gd`). Laid out for 1600x900 and scaled by the project's `canvas_items` stretch.

- A round radar sits bottom-left. It is drawn from level data. Lane-graph edges become roads, `buildings` become footprints plus the shop rect, and `places` become blips (shop `$`, interior doors). Live blips show cars, and pursuers while wanted. A pursuer is any NPC whose brain is `engaged()`, or any node in the `pursuer` group. Pursuers off the edge are pinned to the rim. The radar turns with the camera, so up on the radar is up on screen. Roads and blocks are drawn once in meters and moved by a transform. Blips redraw at 30 Hz.
- Wanted stars are drawn polygons. Stars gained pop in white, then settle to gold. Stars lost blink red. Empty slots stay faint. At zero the row is hidden.
- Cash counts toward the real amount and shows a `+$n` or `-$n` delta.
- The health bar has a lagging damage segment and turns red and pulses below 30%.
- A weapon/vehicle slot sits bottom-right (PISTOL ammo, UNARMED, KM/H). The inventory line sits above it.
- Prompts show as key chips (`[E] Drive`). Disabled options are dimmed and show their reason.
- The help card now lists Esc pause.

**Menus** (`src/ui/front.gd`, `front.tscn`, `menu.gd`, `pause.gd`, `settings.gd`, `ui_theme.gd`).

- `run/main_scene` is now `src/ui/front.tscn`. The title shows over the real city, paused behind a gradient. Its rows are Continue (enabled when a quicksave exists), New game (instant, the world is already built), Settings and Quit.
- The `pause` action (Esc, P, appended to `Game.ACTIONS`) freezes the tree. The pause rows are Resume, Save game, Load game, Settings and Quit to title. Quit to title rebuilds the world from its seed and pauses again. Running `scenes/main.tscn` directly still works. Its Quit to title switches to the front scene.
- `Menu` is a page stack built from rows `{label, press, enabled}`. The settings page is generated from `Settings.ROWS`. Pages are driven by `ui_up`, `ui_down`, `ui_left`, `ui_right`, `ui_accept` and `ui_cancel`, or by the mouse.
- `Settings.ROWS` holds master, music and effects volume (driving the buses of the same name), fullscreen, camera rotate step (45 or 90 degrees) and zoom sensitivity (0.25x to 2x). Values persist to `user://settings.cfg`. `Sfx` loads them at startup.

**Audio** (`src/fx/sfx.gd`). See "Cue table" below. Buses are created at startup: Music and SFX send to Master, and UI and Ambience send to SFX. The effects slider covers all three. Master carries an `AudioEffectHardLimiter` with a -0.5 dB ceiling. Gunfire within 60% of its noise radius of an outdoor NPC plays a crowd panic, at most once every 4 s.

## Cue table (for other tracks)

```gdscript
Sfx.play("gunshot", pos)               # one-shot at a point; pos = null plays flat (UI)
var p := Sfx.attach("siren", car)       # looping player parented to a body; keep it to set pitch_scale or stop()
```

A new sound is a row in `Sfx.CUES`, not a branch. Its keys are:

- `files` lists basenames in `assets/third_party/audio/`, and one is picked at random per play.
- `surfaces` maps a surface name to a file list (footsteps).
- `layers` lists files mixed in sync as one loop (ambience).
- `bus`, `db` and `pitch` (a random spread) set the mix.
- `loop` marks the stream as looping.
- `range` is the audible distance in meters.
- `voices` caps simultaneous plays.

Current cues are gunshot, impact, glass, crash, pickup, coins, cash (register), door, door_close, hurt, click, step (concrete, wood, grass), crowd_panic, engine (loop), skid (loop), siren (loop), city (day, night and crowd murmur layers), alert, relief, ui_move, ui_click and ui_back.

- **Surfaces.** `Sfx.surface_at(pos)` first uses a collider's `surface` meta (set `body.set_meta("surface", "grass")` on park ground). Failing that, a point inside any `Building.interior` is wood. Anything else is concrete.
- **Routing.** A player another system builds from `Sfx.stream(name)` and leaves on the Master bus is moved to the cue's bus when it enters the tree. This covers the world's Ambience and the car engine.
- **Legacy API.** `play_at(name, pos, db, pitch)` and `play_ui(name, db)` remain as one-line forwards to `play()`. Their callers live in files outside this track's scope.

## Tests

- `tests/test_menus.gd` holds 9 tests. They cover the pause menu (focus, ui_down, ui_accept saves and resumes, ui_cancel resumes, and the world stays frozen while paused), the settings page (ui_left changes the master volume and its bus, accept cycles the rotate step, the file persists and reloads, and ui_cancel pops), camera settings applied to rotate and zoom, the title flow (paused title, focus skips the disabled Continue, New game, then Quit to title gives a fresh world), wanted stars and pursuer blips, the money count-up and delta, key-chip prompts, a HUD cost gate, and windowed-only resolution checks at 1280x720 and 2560x1440.
- `tests/test_audio.gd` gains 6 tests. Every cue plays flat and positional on its bus, loops loop, Master is limited and bus sends are correct. Players built by other systems land on cue buses. Footsteps are concrete on the street and wood in the shop. Ambience shifts from day to night. Gunfire panics the crowd once, rate-limited. An attached siren loops on the car.
- Each new behavior test was shown to fail when the code it guards was disabled (measured). Surface lookup forced to concrete failed the footstep test. With bus routing removed, the routing test failed. Removing the HUD camera intercept failed the camera settings test. When star polling was removed, the wanted test failed.

## Measured

- HUD per-frame cost (`test_hud_frame_cost`, headless, under load): HUD `_process` 0.023-0.030 ms, radar blips 0.027-0.030 ms, ambience mix 0.002 ms.
- `test_perf` driving gate: the machine's load average was 7-10 during this run, with six agents. Paired runs against an export of `bceddf8` showed the baseline itself failing the 4 ms p95 gate in 5 of 14 runs (p95 3.79-10.26 ms). An A/B with the HUD's per-frame work disabled matched the baseline. That is why the radar was split into static and live layers. After the split, 6 paired runs gave branch p50 median 3.45 ms against base 3.38 ms, which is within noise. The gate needs a quiet machine to re-measure. Label: measured, but noisy.
- Committed binaries: audio 1.1 MB, fonts about 0.3 MB, evidence shots 3.9 MB.

## Shots

- `docs/evidence/ui-audio_title.png` shows the title over the paused city.
- `docs/evidence/ui-audio_settings.png` shows the pause settings page.
- `docs/evidence/ui-audio_hud_1280x720.png` and `ui-audio_hud_2560x1440.png` show the HUD with a star, radar, pursuer blip and cash delta at both ends of the target range.

## Assets

All are recorded per file in `assets/third_party/audio/SOURCE.txt` and `assets/third_party/fonts/SOURCE.txt`.

- Kenney Impact Sounds, Interface Sounds and RPG Audio (CC0) supply footsteps, impacts, glass, UI, pickup, doors and coins.
- OpenGameArt pages marked CC0 supply the rest. Gunshots by kurt, crash-collision by qubodup, racing-car-engine-sound-loops by domasx2, supertuxkart-sound-effects by Scribe (skid), purchasing-sound-effect by Spring Spring (register), sirens-and-alarm-noise by aquinn, background-voices by pauliuw, female-high-pitched-scream-sfx by WuxiaScrub, man-hurt-sounds by Aharabada, high-traffic-road-sounds by IgnasD, park-ambiences by Thimras, and crickets-ambient-noise-loopable by Wolfgang_.
- Fonts are Kenney Future (CC0, wordmark only) and Barlow Condensed Bold and SemiBold (SIL OFL 1.1, Google Fonts repository).
- The audio was encoded with ffmpeg's native vorbis encoder, which writes stereo only, so files are stereo with identical channels.

## Deviations

- Camera settings are applied by the HUD intercepting `zoom_in`, `zoom_out` and `cam_rotate_*` before `IsoCamera` sees them. `iso_camera.gd` is in no track's scope.
- The skid cue exists but nothing plays it yet. Tires are in `car.gd` (vehicles track).
- `door_close` and `coins` cues exist, but their natural callers (`door.gd`, `pickup.gd`) belong to the world track.
- Music: the bus and volume setting exist, but no music track was sourced.
- The title backdrop is the paused city, not an animated attract mode.
- Several sources had to be shaped and were not checked by ear. The skid slice, the crowd murmur clip, and the alert and relief stingers (layered from Kenney UI hits) were chosen from spectrograms and source descriptions. The siren loop seam may not line up with its pitch cycle. All need a listening pass.

## Follow-up backlog rows

| id | track | item | acceptance |
|---|---|---|---|
| 4.6a | vehicles | Play `Sfx.attach("skid", car)` while tires slide and `Sfx.attach("siren", car)` on police cars; add police cars to the `pursuer` group for radar blips | skid audible on handbrake turns; police blips on radar at 2+ stars |
| 4.6b | world | Use `door_close` when a door shuts and `coins` for cash pickups; set `surface` meta ("grass") on park ground | test_audio footstep check extended to grass |
| 4.6c | any | Migrate `play_at` and `play_ui` callers to `Sfx.play` and delete the forwards | no `play_at`/`play_ui` left in src |
| 4.6d | camera owner | Move rotate step and zoom sensitivity into `IsoCamera` and delete the HUD intercept | test_camera_settings_apply still green |
| 4.6e | ui-audio | Listening pass on skid, siren seam, crowd murmur and stingers; source a CC0 music bed for the Music bus | cues judged by ear; music plays on the title |
| 4.6f | gates | Re-measure test_perf on a quiet machine against bceddf8 | branch p95 within 4 ms with the HUD on |

## Integration

Merged by integrate-ui onto milestone-1 at b70d47c (merge commit 991dd0f). The only textual conflict was `src/core/game.gd` ACTIONS, resolved by keeping both `melee` and `pause`.

### Semantic failures and their root causes

- `test_audio:test_footsteps_follow_the_ground` failed with 0 shop footsteps. The test steered the player left from the shop spawn, into a shelf 1 m away. The old rig counted footsteps from the intended speed, so it kept stepping while pressed against the shelf. The characters rig counts from real velocity and goes quiet. The rig is right and the staging was wrong. The test now runs down the open aisle (-Z) and hears 2 wood steps (measured).
- `test_menus:test_hud_shows_wanted_and_pursuers` failed on "no pursuer blips once the heat is off". The police port made `Law.wanted` a read-only per-suspect getter, so `law.wanted = 0` did nothing. The test now calls `law.clear()`. No assertion changed.
- `test_car_fire` flaked (measured: 3 of 8 and 2 of 14 runs failed on "and throws them back" and "someone witnessed the arson"). Instrumented runs showed identical wreck time and car pose but different bystander positions after the blast. Weapon spread used the global `randf`, which Godot seeds randomly at startup. Each `Humanoid` now has its own RNG seeded from `hash(persist_id) ^ world_seed`. After the fix, 10 instrumented runs printed bit-identical traces and 10 clean runs passed (measured). `tests/test_firefight.gd:test_the_same_shots_land_in_the_same_places` fails without the fix.

### Also landed

- The radar skips hidden bodies. Law sends every security member after a suspect, including officers parked hidden off the map, so a pursuer blip sat at the garage. Pursuer blips at 2 stars went from 3 to 2 (measured). The new `test_responding_patrol_car_is_a_pursuer_blip` covers it and fails without the fix.
- Police cars were not added to a `pursuer` group. Their officers' brains are already `engaged()` while responding, so the radar shows the patrol car without it (measured: the new test passes with no group change).
- Cars play the skid cue past 3 m/s of sideways slip or on a moving handbrake (`test_tires_skid_only_when_sliding`, fails without the wiring). Police sirens play the CC0 siren cue. The synthesized `CarFx.siren_stream` is deleted. Neither was judged by ear.

### Measured

- `tools/test.sh`: 112 passed, 0 failed at load 4-5 before the last commits. The commit hooks saw only `test_perf:test_frame_budget_while_driving` fail at load 4-7. One full-suite run printed sim-only frame p50 2.15 ms, p95 3.60 ms, max 4.51 ms. The coordinator should rerun test_perf on an idle machine.
- HUD frame cost: HUD 0.020 ms, radar blips 0.027 ms, ambience mix 0.001 ms per frame.

- `WINDOWED=1 tools/test.sh test_menus --shots evidence/shots`: 10 passed, 0 failed. A first windowed attempt stalled in `test_title_new_game_and_quit_to_title` until the 600 s alarm while another agent's windowed Godot was open. The rerun on a free screen passed (inferred cause: occluded window stops frame_post_draw).
- `for i in $(seq 10); do tools/test.sh test_car_fire; done`: 10 of 10 passed.

### Shots

- `docs/evidence/integrate-ui_hud_wanted_radar.png`. Two stars, "Security! Freeze!", and red pursuer blips on the radar beside blue car blips.
- `docs/evidence/integrate-ui_police_pursuit.png`. The camera follows the responding patrol car at the central junction with its light bar lit. It was 82 m from the player after 10 s, held up at the junction beside a van (see 4.6g).

### Follow-up backlog rows

| id | track | item | acceptance |
|---|---|---|---|
| 4.6g | vehicles/police | A patrol car that comes up behind a traffic car in its lane deadlocks. The traffic car yields to the siren by stopping in the lane, the patrol car stops behind it, backs out after 3 s, and returns. Seen with car_traffic_2 at x=97.5 on the east road, the patrol car shuttling between x=104 and x=111 for 20 s with the suspect on foot near (6, -1). | a responding unit gets past a yielding car within 5 s |
| 4.6h | ui-audio | Listening pass on the skid threshold (3 m/s) and the CC0 siren seam now that both play in game | judged by ear |
| 4.6i | fx | `Fx._glow` sets `cast_shadow` on a material, which logs "SpatialMaterial remapped parameter not found" for every tracer and muzzle flash | no warning per shot |
