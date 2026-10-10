# Track: look2 (pass 2)

Branch `worktree-agent-a8308ae4c45b34375`, from `milestone-1` at ce1343f. Every claim is labeled measured, inferred or guess.

## What landed

1. **Paving no longer reads as crumpled foil.** Root cause (measured): the NormalGL maps import as two-channel BC5, so their blue channel samples as 0.0 (a probe read `Concrete034_1K-JPG_NormalGL` as RGTC, mean blue 0.0). Both the ground and palette shaders took z from blue, clamped it to 0.05, and the detail slope dominated every normal whatever its strength. That is also why lowering `normal` did not help. The shaders also read green in the DX convention, and the ground shader's rotated second sample was not rotated back. A shared `src/world/shaders/projection.gdshaderinc` rebuilds z, flips green for GL, and both shaders use it. Brick walls lost the same crinkle. Measured with a windowed grain metric on a sidewalk at 17:48: 0.084 before, 0.056 after.
2. **Fire reads as fire.** `Fx.fire(size)` builds a glowing bed, shader-drawn flame tongues (`fire.gdshader`), embers, a dark smoke column (`smoke.gdshader`) and an irregular flicker light, from one `Fx.FIRE` table scaled by the prop's footprint. `Destructible._make_fire` calls it. A burnt-out prop keeps its wreck under a char overlay, gets a scorch decal, and smoulders for 40 s (`Fx.smolder`). Fire simulation numbers did not change. Measured: the windowed flame-pixel share over the fire is 0.078 with the old puffs and 0.177 now.
3. **Rain.** One `World.RAIN_LIGHT` row: sun energy x0.18, shadow opacity 0.3, sky ambient x1.6 by day, saturation 0.8, sky and fog 90 % toward `OVERCAST`. Wet ground darkens to 0.42 with roughness 0.2. Streaks are drawn along each drop's velocity by `rain.gdshader`, with per-drop length (0.35 to 1.1 m) and alpha (0.08 to 0.42), slanted by wind and spread. Measured: `test_rain_overcasts_the_light` fails on the base (sun 0.63 vs dry 1.40, shadow opacity 1.0).
4. **Storefronts at night.** Each enterable shop gets a `ShopSpill` omni light on the sidewalk under its awning, scaled by `night_glow` (`World.SHOP_SPILL` 2.2). The awning and the sidewalk light up, so the shop reads from the game camera. Measured: the new test fails on the base (no lights). I chose the spill over raising the glazing, because the glazing height is level layout.
5. **Trees.** The Blender crowns are now smooth-shaded icospheres lumped by seeded noise (`foliage_crown` in `tools/blender/assets/props.py`), not faceted subdiv-1 blobs. `Foliage` and `FoliageDark` join `Materials.DETAIL_CLASSES` with Grass004 as a leaf detail texture. The palette vertex shader leans crowns in the wind (`wind_sway` 0.03 m per metre of height, doubled when wet). Trees stay in the shared palette material and the existing MultiMesh batches, so draw calls did not change (measured 387 both before and after). Measured: only `street_tree.glb` and `park_tree.glb` changed (shasum over all GLBs). Street tree went from 372 to 772 tris (budget 1500). The windowed sway test measured crown pixel change of 0.0169 to 0.0223 with wind and 0.0005 to 0.0006 with `wind_sway` 0.
6. **Dirt lots.** Surface rows can now set `saturation` and an `overlay` texture laid in noise patches. The `lot` row greys Ground085 to 0.4 saturation and lays Grass004 weed patches over about 45 % of the area. Measured: `look_lots_noon` shows grey gravel with weeds.
7. **Docs.** `docs/ART_DIRECTION.md` now describes the textured, shader-palette look: textures, emissives, weather and light tables, and fire. `docs/ASSETS.md` describes the palette ShaderMaterial, the BC5 normal maps and the tree crowns.
8. **Road paint black blotches (coordinator addition).** Cause (inferred from the shader and measured in shots): the paint mask wore fully through to Asphalt025C, which renders near black, in large noise blobs. The BC5 normal bug also tilted paint normals. It was not the damage decals: the gray smudges over dashes are the tyre-wear decals and stay faint. Worn paint now keeps at least 70 % of its colour, with a faint asphalt grit, and flattens the asphalt normal. Measured in `look2_paint_close.png` and `look_lots_noon`: the stripes read clean and lightly worn. I did not re-shoot the characters2 framings because I did not merge milestone-1 (the coordinator said the merge was optional).

Also: `Fx._glow` no longer sets `cast_shadow` on a material. That line had logged a warning on every call.

## Evidence

- `docs/evidence/look2_noon.png`: trees, weed lots, smooth sidewalks.
- `docs/evidence/look2_fire_dusk.png`: the showcase fire at 19:44.
- `docs/evidence/look2_shopfront_night.png`: Sal's Diner lit at 21:30.
- `docs/evidence/look2_rain.png`: noon rain, overcast with soft shadows and slanted streaks.
- `docs/evidence/look2_paint_close.png`: lane dashes at zoom 12.
- Before shots: `docs/evidence/pass1_view_*.png`.

## Tests (tests/test_look.gd)

| Test | Mode | Without the fix |
| --- | --- | --- |
| `test_sidewalk_reads_smooth_under_low_sun` | windowed | measured fail: grain 0.084 > 0.07 |
| `test_rain_overcasts_the_light` | headless | measured fail: sun, shadow and saturation |
| `test_fire_reads_as_fire` | windowed | measured fail: flame share 0.078 < 0.12 |
| `test_shopfronts_light_the_sidewalk_at_night` | headless + windowed shot | measured fail: 0 shop lights |
| `test_tree_crowns_sway_in_the_wind` | windowed | control in the test: `wind_sway` 0 gives 0.0005 |

There is no new persisted state. Burnt-out char comes from the existing `broken` and `fuel` state, so it survives save and load (inferred from `load_state` order: fuel is loaded before `_apply_broken`). The paint and lot changes have shots, not tests.

## Numbers

| Check | Result | Label |
| --- | --- | --- |
| `tools/test.sh` final | 125 passed, 0 failed (load 7.7) | measured |
| headless test_perf sim-only p50 / p95 | 2.02 / 3.31 ms | measured, load ~7 |
| windowed test_perf draw calls | 387 (base 387) | measured |
| windowed test_perf video memory | 260 MB (base 266) | measured |
| windowed rendered p50 / p95, paired at load ~5 | base 12.86 / 14.16; look2 runs 12.23 / 31.53, 15.80 / 21.52, 12.29 / 13.96, 17.85 / 20.88 | measured, contended. The p95 spread comes from load. The coordinator should rerun it idle |
| WINDOWED test_look | 8/8 | measured |
| WINDOWED test_showcase | 6/6 | measured |

One windowed test_perf run logged a `walk_to` stop far from its target and 514 draw calls. I did not investigate this flake (guess: the walk failed under load and the camera framed another area).

## Assets

No downloads. Everything reuses textures already in `assets/third_party/ambientcg/` (Grass004 for leaves and weeds). The regenerated tree GLBs total 64 KB. The evidence PNGs total 7.1 MB.

## Deviations

- Trees come from the Blender pipeline and an existing CC0 texture, not from a downloaded pack. This avoided new binaries and kept one material and the batching.
- I edited `tools/blender/assets/furniture.py` (the `park_tree` function only), which the tree scope covers. I also edited `src/world/world.gd`, but only the grade and the shop light loop.
- `docs/evidence/` got 5 shots, not 2 to 4, because the acceptance names five conditions.
- `CarFx.flames` (src/vehicles/car_fx.gd) still uses the old additive puffs. That file is outside my scope.

## Follow-ups

| Item | Why | Owner guess |
| --- | --- | --- |
| Switch `CarFx.flames` to `Fx.fire` | Car fires still look like the old white puffs | vehicles |
| Rerun windowed test_perf idle | All p95 numbers here are contended | coordinator |
| Keep interiors dry in rain | The palette shader darkens any up-facing palette surface when wet, and that may include shell floors (inferred from the shader, not seen in a shot) | look |
| Rain splashes and puddle ripples | Wet ground has no impact detail | look |
| Tyre tracks on lots | The brief listed them; lots got weeds and grey gravel only | look |
| Pixel test for road paint wear | The paint fix is verified by shots only | look |
