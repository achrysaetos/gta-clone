# Track: look (backlog 4.1)

Branch `worktree-agent-aba0db46cc93397a2`, from `milestone-1` at bceddf8.

## What landed

**Textured surfaces.** Roads, parking, lane paint, sidewalks, curbs, empty lots and plazas take their material from one table, `Materials.SURFACES` in `src/world/materials.gd`. Each row names a CC0 ambientCG set, tile size, tint, normal strength, paving joints, porosity and puddle share. `src/world/shaders/ground.gdshader` projects the textures in world space along the dominant axis, so neighbouring quads and boxes continue one texture. A second sample, rotated and rescaled, is blended in by low-frequency noise, and a macro brightness noise sits on top, so the tiling does not show at default zoom. Empty lots read as gravelled dirt (Ground085), plazas as stone paving (PavingStones128), parking keeps its asphalt and lines. Lane paint wears through to the asphalt where the noise says so. `WorldBuilder` changed only in material lookups, plus one textured quad per non-parking lot.

**Building walls.** The baked GLBs keep their single `Palette` surface. `assets/generated/palette_material.tres` is now a ShaderMaterial (`src/world/shaders/palette.gdshader`), generated from `Materials.build_palette()` by `tools/blender/palette_material.gd`. `pipeline.sh` runs that script after `godot_import.py`. The shader recognises palette colours in the baked vertex colour and adds a world-projected detail texture: Bricks085 on `Brick`/`BrickDark`, Plaster001 on `Plaster`/`Stucco`, Concrete034 on `Concrete`/`ConcreteDark`/`Pavement`. Hue stays the palette's. Only luminance and normal come from the photo. Roughness now comes from vertex alpha as docs/ASSETS.md intended.

**Night.** A share of `WindowDark` panes glows. Each backdrop building gets an instance seed from the world seed and its position (`Materials.window_seed`). The shader addresses a pane by face, bay and floor from a window grid that the Blender builder now writes to `asset_meta.json` (`windows`), and hashes it with integer PCG. About 38 % of upper panes and 80 % of storefronts are lit, in warm tones with a few cool ones. `Materials.window_lit` mirrors the hash on the CPU for tests. The shop `Sign` uses a copy of the palette whose `SignYellow` emits. Street lights went from energy 2.2 to 2.6. The day cycle grades sky, horizon, fog and ambient from an hour-keyed table (`World.GRADE`): golden at 17:00 to 18:00, red-violet dusk, blue night. Sun and moon colour follow the sun height. Sky changes re-render the radiance map, so the grade updates only when the hour moves by 0.05 h or the wetness by 0.03.

**Weather.** `src/fx/weather.gd` is a persistent entity (`persist_id` `weather`) created with the world content. `raining` is saved and loaded. `wet` soaks in or dries out over 8 s and drives the `wetness` shader global: ground and walls darken, roughness drops, puddles form in noise-picked hollows with flattened normals, and SSR turns on while wet. The world blends an overcast grade by wetness and dims the sun by 55 %. Rain is a 6000-particle streak system that follows the camera target and is hidden when dry. F7 (`toggle_weather`, added to `Game.ACTIONS`) toggles it.

**Ground detail.** `src/world/ground_detail.gd` scatters seeded decals from a `KINDS` table along both streets within 70 m of the centre: ambientCG manhole covers (not in junctions or crosswalks), five crops of AsphaltDamageSet001, procedural oil stains in the lanes and parking lot, faint tyre-wear bands under the wheel paths, and sidewalk grime.

## Evidence

- `docs/evidence/look_noon.png`, `look_dusk.png`, `look_night.png` and `look_night_rain.png`. Same framing (zoom 26, player at (-4, 0, 7.5)), from `WINDOWED=1 tools/test.sh test_look --shots evidence/shots`.
- Before: `docs/evidence/view_midday_street.png`, `view_night.png`.

## Tests

`tests/test_look.gd`:

- `test_rain_toggles_and_persists_across_save_load`: F7 starts rain, wetness ramps, save, toggle off, load restores rain already soaked. The reverse (dry save) also holds. Fails without the fix: with `load_state` not applying `raining`, it reports "rain restored from the save" (measured).
- `test_lit_windows_are_stable_across_save_load`: over 100 panes, a lit share between 0.25 and 0.6, the identical lit set after save/load, and a different set for another world seed. Fails with a non-deterministic seed (`randi()`), measured.
- `test_look_at_noon_dusk_night_and_rain`: `night_glow` is 0 at noon and 1 at night, the shop sign uses the emissive palette, and the shots.

## Measured numbers

All runs on the shared M1 while five other tracks ran Godot and Blender (load average 7 to 12).

| Check | Before (bceddf8) | After | Note |
| --- | --- | --- | --- |
| `tools/test.sh` | 61 passed | 64 passed | headless `test_perf` sim p95 fails intermittently on both trees under load (base 5.19 ms, look 4.16 ms in back-to-back full runs) |
| Draw calls, windowed test_perf | 812 | 814 | +2: the plaza quads. Decals and the hidden rain add none |
| Video memory, windowed test_perf | 198 MB | 224 MB | +26 MB, textures VRAM-compressed with mipmaps |
| Rendered p50 / p95, windowed test_perf, closest-paired runs | 11.35-11.87 / 12.80-13.90 ms | 12.53-13.14 / 14.69-15.02 ms | 5 paired rounds. In 3 rounds the look tree measured 16-18 / 22-24 ms while base held steady. Contention, but under load the look tree is the one that misses 16.6 ms |
| Same, last two paired rounds (load 10-11) | 31.00 / 43.17, 28.00 / 46.04 ms | 15.69 / 19.70, 15.68 / 20.36 ms | base slower here: shows how far contention swings a single run |
| GPU time (Vulkan timestamps, zoom 34, 120 frames), noon / 21:30 | 15.1-15.7 / 16.0-18.5 ms | 16.5-17.0 / 19.6-21.2 ms | about +1.3 ms at noon. Toggling: decals ~0, ground shader ~0.7 ms, palette shader most of the rest |

Inferred: on an idle machine (the baseline in QUALITY_GATES.md is p95 12.0 ms) the look tree should land near p95 13.5 ms, inside the 16.6 ms gate. I could not measure that here; the coordinator should re-run `WINDOWED=1 tools/test.sh test_perf` on a quiet machine and update QUALITY_GATES.md.

## Deviations from the brief

- New files outside the listed scope: `src/world/ground_detail.gd` (decal scattering), `src/world/shaders/*.gdshader`, `assets/third_party/ambientcg/pack.gd` (rebuilds the committed maps from the downloads) and `tools/blender/palette_material.gd`.
- `tools/blender/assets/buildings.py` now returns a `windows` grid from `_facade_building`, so `assets/generated/asset_meta.json` gained `windows` entries for apartment_a, apartment_b and office_c. The GLBs are byte-identical after the rebuild (sha1 checked).
- `project.godot` gained a `[shader_globals]` section (`wetness`, `night_glow`). `src/core/game.gd` gained the `toggle_weather` action (F7).
- `docs/ART_DIRECTION.md` still says "No textures" and "Emissive is used only on LampGlow". This track overturns both, as the brief asks. I did not edit that doc because it is outside this track's scope.

## Follow-ups

| Item | Why | Owner guess |
| --- | --- | --- |
| Re-measure windowed test_perf on an idle machine; update QUALITY_GATES.md | Contended runs could not settle the p95 gate (see table) | coordinator |
| Update ART_DIRECTION.md and ASSETS.md for textures, the palette shader, windows meta and palette_material.gd | Docs still describe untextured flat PBR | coordinator / look |
| Add F7 (rain) to the HUD help card | The key works but is not listed | ui-audio |
| Rain audio bed and wet tyre hiss | Rain is silent | ui-audio |
| Rain splashes and ripples in puddles | Puddles read as dark gloss only | look |
| Windows switching off late at night (seeded by hour) | Lit share is constant all night | look |
| Wall grime decals (ambientCG Leaking set) on backdrop facades | Facades are clean | look |
| Characters and cars do not darken in the wet | Their materials are not baked into Palette | characters / vehicles |
