# Art direction

The game camera is orthographic at pitch -40° and yaw 45°, with an ortho size of 18 to 40 m. Players see silhouettes and top surfaces. Details under about 5 cm are invisible, so spend triangles on shape, not on surface detail.

## Style

- Grounded, semi-realistic, stylized. Low-poly but not toy-like.
- Chunky, readable forms. Edges get a small applied bevel (2 to 4 cm, one segment) so they catch the sun.
- Flat PBR materials with base color and roughness only. Use metallic only for real metal. No textures.
- Flat shading on boxy forms. Smooth shading only on cylinder sides.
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
- Emissive is used only on `LampGlow`.

## Readability rules

- Judge an asset in `assets/generated/contact_sheet_game_view.png` at true scale, not only in its auto-framed tile.
- Give tops something to read: roof clutter, hair caps, lids, crosswalk bars.
- Recess windows behind piers and spandrels instead of painting them flat, so facades read at 40 m.
- Never let two faces overlap in the same plane. Offset by at least 2 cm.
