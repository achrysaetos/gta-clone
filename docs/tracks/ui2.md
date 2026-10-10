# Track ui2 (pass 2)

Branch `worktree-agent-ac828bb732d40513d`, based on `milestone-1` at `ce1343f`. milestone-1 was merged in at `a9d9783` (weapons and characters2) for the coordinator's W1 and W2 additions.

## What landed

**Help card** (`src/ui/hud.gd`). The card is built from `HUD.HELP`, a list of `[label, actions]` rows. Key names come from the primary binding in `Game.ACTIONS`. An action that HELP leaves out still gets a row, labelled with its capitalized name, so the card cannot drift from the bindings. Key clusters print as `WASD`, digit runs as `1-5`, and pairs as `Z / C`. The card lists F melee, 1-5 weapon slots, X next weapon and F7 rain. It is a key-chip grid on a HUD panel. It shows once per launch as a tip. It fades 0.5 s after the first gameplay input, or after 8 s without any. H pins it open and H hides it again.

**Notification feed** (`src/ui/hud.gd`). `HUD.notify(text, kind)` adds a panel row at the top-left with an accent bar per kind (`NOTICE_COLORS`: info, wanted, fail). It keeps at most 4 rows, fades in, and fades out after 3.5 s. `Events.toast` feeds it, which covers pickups, "Game saved", "Game loaded", "You lost them", rain and item use. The HUD also posts "Wanted level N" on `Events.wanted_changed` and a fail row on `player_busted` and on the player's `died`. The large BUSTED and WASTED banner is unchanged.

**Weapon slot** (W1). It reads `Items.weapon(p.weapon)["name"]`. Guns show the upper-cased name over the ammo count, and melee weapons show MELEE over the name ("Fists", "Bat").

**NPC theft** (`src/world/pickup.gd`). `Pickup.take` posts "+ item" only when the taker is the player.

**Camera settings** (4.6d, `src/camera/iso_camera.gd`). `IsoCamera.rotate_step` and the new `zoom_step` read `rotate_step` and `zoom_sensitivity` from `Settings`. The HUD intercept is deleted.

**Legacy Sfx API** (4.6c). Every `play_at` and `play_ui` caller now calls `Sfx.play`, and `play_ui` is deleted. `play_at` stays, because its last caller is `src/actors/npc_brain.gd:459`, which this brief forbids writing (see Deviations).

**Music and rain** (`src/fx/sfx.gd`). Four flat loops are listed in `Sfx.BEDS` and run under everything. `Sfx.bed_targets(hour, wanted, wet)` picks the target gain per bed. The day music plays when the ambience day weight is at least 0.5, the night music otherwise, and the chase music while wanted. Rain gain equals `Weather.wet`. The music rows carry `"fade": 3.0`, so they crossfade over 3 s. Rain follows wetness directly, and wetness already ramps over 8 s. A bed stops when its gain reaches 0. Music is on the Music bus, so the existing Music volume setting applies, and rain is on the Ambience bus. Music also plays under the title, which shows the paused city. Sfx processes while paused.

**4.6i**. `Fx._glow` no longer sets `cast_shadow` on a material. Both meshes that use it already turn shadows off on the instance.

## Tests

- `test_menus:test_help_card_lists_every_action` asserts that every `Game.ACTIONS` key is covered, that every row's keys and label are on the card, and that F melee, `1-5` weapon slots, X and WASD are listed.
- `test_menus:test_help_tip_fades_on_first_input_and_h_toggles_it`. The tip shows, waits, and hides on the first move. H brings the card back, it stays while moving, H hides it, and an ignored tip times out.
- `test_menus:test_notification_feed`. The test covers wanted, saved, no notice for an NPC taking an item, a notice for the player's own pickup, the 4-row cap, and busted. With the `pickup.gd` guard reverted, it fails on "an NPC taking an item posts nothing for the player (["+ Soda"])" (measured).
- `test_menus:test_weapon_slot_names_the_weapon_in_hand`. Starting pistol, then 1 for Fists, 4 for SHOTGUN, and 2 for MELEE and Bat. With the old "PISTOL" literal restored, it fails on "expected SHOTGUN, got PISTOL" (measured).
- `test_audio:test_music_crossfades_with_the_day_and_the_heat` and `test_audio:test_rain_bed_follows_the_wet_streets`. Both fail with `_mix_beds` disabled (measured).
- `test_menus:test_camera_settings_apply` is unchanged. It fails with `iso_camera.gd` reverted and the intercept gone (measured).

## Measured

- `tools/test.sh`: 141 passed, 0 failed on the merged branch before the HUD commit (load about 5). The pre-commit hook passed the HUD commit with the full suite.
- `tools/test.sh test_perf` at load 4.3: sim-only frame p50 1.78 ms, p95 3.01 ms, max 3.26 ms, static memory 128 MB. Earlier runs at load 7-9 failed the 4 ms p95 gate (5.36 to 6.72 ms), and that includes the unchanged base before any edit.
- HUD frame cost (`test_hud_frame_cost`): HUD 0.027 ms, radar blips 0.025 ms, Sfx `_process` (ambience and beds) 0.009 ms, up from 0.002 ms.
- 4.6i: `tools/test.sh test_firefight` logged "remapped parameter not found" 46 times before and 0 times after.
- `WINDOWED=1 tools/test.sh test_menus --shots evidence/shots`: 14 passed, 0 failed. `WINDOWED=1 tools/test.sh test_showcase --shots evidence/showcase`: 6 passed, 0 failed, and no showcase shot shows the card.
- Committed binaries: audio 6.85 MB and evidence shots 5.5 MB.

## Shots

- `docs/evidence/ui2_help_card.png` shows the generated card with chips, including F, 1-5, X and F7.
- `docs/evidence/ui2_notices.png` shows the feed with wanted (gold bar), Game saved, + Chips and Busted (red bar) over the BUSTED banner.
- `docs/evidence/ui2_showcase_no_card.png` is the midday showcase shot with the top of the screen clear.

## Assets

All four are CC0 by the license field on each OpenGameArt page, which I checked by fetching the page. Each is recorded in `assets/third_party/audio/SOURCE.txt`.

- `music_day.ogg` is "Busy but Calm Street" by SkyleTheFrench, https://opengameart.org/content/busy-but-calm-street, 1.96 MB.
- `music_night.ogg` is "Contemplation" by Joth, https://opengameart.org/content/contemplation-0, 1.27 MB.
- `music_chase.ogg` is "Chase!" by Wolfgang_, https://opengameart.org/content/chase, 2.38 MB.
- `rain_loop.ogg` is "Rain (loopable)" by Ylmir, https://opengameart.org/content/rain-loopable, 1.08 MB.

The music files were trimmed to at most 118 s with a 2 s fade-out and re-encoded with ffmpeg's native vorbis encoder. None of them was judged by ear.

## Deviations

- `Sfx.play_at` is not deleted. Its one caller is `npc_brain.gd:459`, which is ai2's file and is on this brief's must-not-write list. The forward carries a comment that names it. Follow-up 4.6c2 below.
- The help card shows once per launch, not once per install. "First-run" is held in a static, not persisted.
- `test_music_crossfades_with_the_day_and_the_heat` stages 1 star, not 2. A version that held a 2-star police response for about 3 s made `test_police:test_three_stars_brings_a_second_car_that_rams` fail later in the full suite (3 of 3 runs). That test passes alone (4 of 4), and the suite passes without my test (2 of 2). Bisecting showed the 2-star response window is the trigger. Making the rig tick phase constant did not change it. The root cause is not found, and it is outside this scope. Follow-up 4.6j.
- `WINDOWED=1 tools/test.sh test_controls` fails `test_mouse_aim_points_where_the_cursor_is` with aim errors of 1.7 to 30 m. It passed 1 of 4 runs on this branch and 1 of 4 runs with milestone-1's `iso_camera.gd` swapped in. I infer that real cursor motion on a shared desktop overwrites the injected motion event, because `PlayerController._input` takes every motion event. My changes are not the cause.
- Nothing was judged by ear: music levels (-6, -4 and -6 dB), the rain level (-3 dB), the loop points after the fade-outs, and the 4.6e listening pass on skid, siren and stingers.

## Follow-up backlog rows

| id | track | item | acceptance |
|---|---|---|---|
| 4.6c2 | ai | Change `npc_brain.gd:459` to `Sfx.play("cash", body.global_position, -8.0)` and delete `Sfx.play_at` | no `play_at` left in src |
| 4.6j | police/ai | A 2-star response held for ~3 s in an earlier test makes `test_three_stars_brings_a_second_car_that_rams` fail later in the suite. Some state outlives the world teardown | the ram test passes after a test that holds 2 stars for 3 s |
| 4.6k | controls | `test_mouse_aim_points_where_the_cursor_is` is flaky windowed on a shared desktop (real cursor motion) | ignore or filter real motion during the test; 5 of 5 windowed passes |
| 4.6l | ui-audio | Listening pass on music levels, the loop seams after the 2 s fade-outs, and the rain level against the city bed | judged by ear |
| 4.6m | ui | Notification kinds for toasts raised through `Events.toast` (item, save) need a kind on the signal; `events.gd` is outside this scope | item and save rows get their own accent |
