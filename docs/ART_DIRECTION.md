# Art direction

The game camera is orthographic at pitch -40° and yaw 45°, with an ortho size of 18 to 40 m. Players see silhouettes and top surfaces. Details under about 5 cm are invisible, so spend triangles on shape, not on surface detail.

## Style

- Grounded, semi-realistic, stylized. Low-poly but not toy-like.
- Chunky, readable forms. Edges get a small applied bevel (2 to 4 cm, one segment) so they catch the sun.
- Shapes come from the palette; surface comes from photo textures. Every asset keeps its palette hue. CC0 ambientCG textures add only luminance and normal detail on top, projected in world space so neighbouring meshes continue one texture (see Textured surfaces). Use metallic only for real metal.
- Flat shading on boxy forms. Smooth shading on cylinder sides and on foliage crowns.
- Real-world scale in meters. Pickups are the exception at about 1.3x real size.

## Palette

All assets share one material set by name, defined in `tools/blender/lib/palette.py`. Godot can override materials by name on unbaked assets, for example `CarPaint`, `Shirt` or `Glass`. Backdrop buildings, props, furniture and ground tiles bake the palette into vertex colors under one `Palette` material for draw-call cost. They look the same but cannot be recolored per material. See `docs/ASSETS.md`.

| Role | Material | Color |
| --- | --- | --- |
| Warm concrete | `Concrete` | #b8b0a2 |
| Asphalt | `Asphalt` | #3a3c40 |
| Brick | `Brick` | #9a5a46 |
| Teal accent | `Teal` | #3f7f86 |
| Signage yellow | `SignYellow` | #e8b83a |
| Red accent | `AccentRed` | #c2463a |
| Glass | `Glass` | #8fa6b1 (opaque in the GLB; Godot makes it transparent) |

- Backdrop architecture stays muted: concrete, brick, stucco, plaster, and dark window recesses (`WindowDark`).
- Saturated color is reserved for interactables and important objects: pickups, the shop sign, the hydrant and the traffic cone. Backdrop awnings use `Teal` or `CanvasMuted`, never `AccentRed`.
- Emissive is used on `LampGlow`, on lit windows at night (a seeded share of `WindowDark` panes), on the shop `SignYellow`, and on fire. Lit shops also throw a warm light on the sidewalk, because the awning hides their glazing from the camera.

## Textured surfaces

Two shaders carry the look, both in `src/world/shaders/`:

- `ground.gdshader` draws every ground surface from one row in `Materials.SURFACES` (`src/world/materials.gd`): the ambientCG set, tile size, tint, saturation, normal strength, paving joints, painted markings, a second texture laid in noise patches (weeds on lots), porosity and puddle share. A second rotated sample and a macro noise hide tiling.
- `palette.gdshader` is the shared `Palette` material of every baked GLB. Palette colors listed in `Materials.DETAIL_CLASSES` pick up a detail texture: bricks, plaster, concrete and foliage (Grass004 read as leaves). Foliage crowns lean in the wind, harder in rain.
- `projection.gdshaderinc` holds the world-space projection both use. Normal maps import as two-channel BC5, so the shader rebuilds z and reads green in the OpenGL convention. A shader that reads a normal map's blue channel gets zero and renders crumpled foil.

Light and weather come from tables in `src/world/world.gd`: `GRADE` (sky, horizon, fog and ambient by hour), `OVERCAST` and `RAIN_LIGHT` (what rain does to sun, shadows, sky light and saturation). Wetness is a shader global that darkens and glosses outdoor ground and walls and fills puddles.

Fire (`Fx.fire`, rows in `Fx.FIRE`) is a glowing bed, shader-drawn flame tongues, embers, a dark smoke column and a flickering light. Burnt-out props keep their wreck under a char overlay and a scorch mark.

## Readability rules

- Judge an asset in `assets/generated/contact_sheet_game_view.png` at true scale, not only in its auto-framed tile.
- Give tops something to read: roof clutter, hair caps, lids, crosswalk bars.
- Recess windows behind piers and spandrels instead of painting them flat, so facades read at 40 m.
- Never let two faces overlap in the same plane. Offset by at least 2 cm.
