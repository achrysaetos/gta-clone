# Generated assets

Blender Python generates every asset in `assets/generated/` in this repo. Nothing is downloaded. The license is CC0 (original work).

## Regenerate

```sh
tools/blender/pipeline.sh                # build all, validate, import, render contact sheets
tools/blender/pipeline.sh wheel shelf    # rebuild only these, then validate/import/render all
```

The pipeline runs these steps:

1. `blender -b --factory-startup -P tools/blender/build_all.py` writes `*.glb` and `asset_meta.json`. The output is byte-identical across runs.
2. `blender -b --factory-startup -P tools/blender/validate.py` writes `validation.json` and exits 1 on any failure.
3. `godot --headless --path . --import` imports the GLBs.
4. `python3 tools/blender/godot_import.py` writes the import settings for baked GLBs (see Material baking), then a second `godot --import` applies them.
5. `godot --path . tools/render_assets.tscn [-- sheet ...]` writes `contact_sheet_*.png` and quits.

Each asset is one `AssetSpec` in `tools/blender/registry.py`. The spec holds the builder, triangle budget, material cap, required nodes, collider count, expected size and origin rule. The validator checks the following against the re-imported GLB:

- Scale and size in meters.
- Min Z is 0 within 1 cm.
- The XY center is at the origin. The collision footprint sets the center when the asset has colliders.
- No rotation or scale on any node.
- Triangle budget and material cap.
- Every material comes from the shared palette.
- Colliders are 8-corner boxes with no material.
- No node names clash once Godot strips `-colonly`.
- Baked assets: each mesh node has at most one `Palette` surface plus its kept surfaces, the kept set equals the spec's `kept`, and `Palette` meshes carry vertex colors.

`asset_meta.json` holds the measured contract numbers below in machine-readable form. Read it rather than copying numbers.

## Material baking (draw calls)

Godot makes one surface, and so one draw call, per material on each mesh. Assets with `bake=True` in the registry collapse their palette materials into one shared material named `Palette` (`tools/blender/lib/bake.py`):

- Per-corner vertex colors (glTF `COLOR_0`, linear) carry the palette base color in RGB and roughness in alpha.
- Metallic is not encoded. Palette is dielectric, and metal colors are darkened by 0.6 x metallic so they still read as metal under sky light.
- `Glass` and emissive materials (`LampGlow`) stay separate surfaces under their own names.
- Each mesh node keeps its own surface, so per-node visibility (corner shop walls, `Roof`) still works.

Baked assets are the corner shop, the three backdrop buildings, all street props, shelf, counter, fridge and the ground tiles. The car, wheel, character, pistol, door and pickups are not baked, because code recolors or replaces their materials by name.

Godot side. Godot's glTF importer leaves `vertex_color_use_as_albedo` off, which would render baked assets white. `godot_import.py` fixes this in each baked GLB's `.import` file:

- It maps `Palette` to the shared external material `assets/generated/palette_material.tres`. That material is a ShaderMaterial (`src/world/shaders/palette.gdshader`) generated from `Materials.build_palette()` by `tools/blender/palette_material.gd`, which `pipeline.sh` runs after the import. Rerun it after changing `Materials.DETAIL_CLASSES`. The shader takes base color from the vertex color, roughness from vertex alpha, and adds world-projected detail textures, night windows (from the `windows` grids in `asset_meta.json`) and foliage wind sway.
- It sets `meshes/generate_lods=false`. Import-time LOD simplification of one merged surface erased detail that per-material surfaces kept, such as storefront canopy shading.

Game code that loads the GLB as a `PackedScene` needs nothing else. Code that builds meshes from the GLB at runtime (GLTFDocument) must use `Materials.palette()` for any surface named `Palette`.

Textures live in `assets/third_party/ambientcg/` (CC0, listed in its `SOURCE.txt`), 1K JPG, VRAM-compressed with mipmaps. `NormalGL` maps import as normal maps, which Godot stores as two-channel BC5: shaders rebuild z from red and green (`src/world/shaders/projection.gdshaderinc`).

Tree crowns (`foliage_crown` in `tools/blender/assets/props.py`) are smooth-shaded icospheres lumped by seeded noise, so they read as leaf clumps at game zoom. Their `Foliage` and `FoliageDark` colors select the foliage detail class and wind sway in the palette shader.

| Asset | Surfaces before | After |
| --- | --- | --- |
| apartment_a | 12 | 1 |
| apartment_b | 11 | 1 |
| office_c | 8 | 1 |
| corner_shop | 30 | 11 (10 Palette nodes, including the 4 walls, plus Window glass) |
| shelf / counter / fridge | 7 / 7 / 8 | 1 / 2 / 2 (Register node; FridgeGlass) |
| lamp_post | 3 | 2 (LampGlow) |
| newspaper_box | 4 | 2 (Glass) |
| other props, tiles | 2 to 6 | 1 |
| total over all 31 GLBs | 169 | 78 |

## Coordinate conventions (verified)

- Blender works in meters, Z up. The glTF export uses +Y up. A Blender point `(x, y, z)` becomes `(x, z, -y)` in Godot.
- **The front of every directional asset faces Godot -Z**, which is Blender +Y. Two checks confirm this. The headlights show in the contact-sheet tile that looks at the -Z face. The wheels placed from `wheel_hubs_godot` sit in the car's wheel arches. Left is Godot -X and right is +X.
- The importer keeps node names. Nodes carry translation only. Materials keep their palette names, except baked surfaces, which are `Palette`.
- Collision follows the pattern `<Name>Col-colonly` and imports as a `StaticBody3D` named `<Name>Col` holding a `ConcavePolygonShape3D` box. The `Col` suffix exists because a body sharing a visual node's name gets renamed `@StaticBody3D@N`. The validator rejects such clashes.
- `Glass` is opaque in the files. Gameplay code should set transparency on it.

## Per-asset contract (Godot coordinates)

| Asset | Origin | Notes |
| --- | --- | --- |
| `car_sedan` | Ground under footprint center | Single `Body` mesh. Materials are `CarPaint` (recolor this), `Glass`, `Trim`, `Headlight` and `Taillight`. The body bottom is at y 0.22. There is no collision. Size is 1.85 W (2.04 with mirrors) x 4.4 L x 1.45 H. |
| `wheel` | Hub center | Radius 0.36 and tire width 0.24 (0.28 across hub caps). The axle is along X. The same mesh works on both sides. |
| `character_parts` | Each part at its joint pivot | Parts sit at their assembled positions. Their node positions are the world pivots in the table below. |
| `pistol` | Grip | The barrel points -Z. The muzzle is at (0, 0.058, -0.153). |
| `corner_shop` | Footprint center, ground | The front is -Z. More detail in the corner shop section below. |
| `door` | Hinge edge, bottom | The leaf is 1.2 x 2.3 x 0.06 and extends +X from the hinge, centered on z = 0. It has `DoorCol`, which code should replace or animate. |
| `apartment_a` / `apartment_b` / `office_c` | Footprint center | Footprints are 12x12, 14x12 and 16x14 m. Heights to the parapet are 14, 10.6 and 18.6 m. Each has one `BuildingCol` box. The storefront canopy is on the -Z face. apartment_b's fire escape is on +X. |
| `shelf` / `counter` / `fridge` | Base center | The shopper side is -Z. `counter` has a `Register` node, and its screen faces the cashier at +Z. `fridge` has a separate `FridgeGlass` with drinks behind it. |
| `soda_can`, `chips_bag`, `cash_bundle`, `watch_box`, `medkit` | Base center | About 1.3x real size. No collision, so code adds an Area3D. |
| `lamp_post` | Pole base | Height 4.5. The arm overhangs -Z by 1.1 m. The light (the `LampGlow` underside) is at (0, 4.23, -1.26). It has `PoleCol`. |
| `lamp_post_broken` | Stump base | The pole lies along -Z and is 4.7 m long. It has `StumpCol` and `PoleCol`. |
| `hydrant` / `hydrant_broken` | Base center | The pumper nozzle faces -Z. The broken stump's spray origin is (0, 0.25, 0). |
| `bench`, `dumpster`, `newspaper_box` | Base center | The front faces -Z. The bench has `SeatCol` and `BackCol`. |
| `trash_bin`, `traffic_cone`, `street_tree`, `barrier` | Base center | The barrier is 2 m long along X. The tree collides at the trunk only. |
| `road_tile` / `crosswalk_tile` | Base center | 8 x 8 m. The surface is at y 0.02 and lines are 1 cm proud. Lanes and crosswalk bars run along Z. |
| `sidewalk_tile` | Base center | 4 x 4 m. The surface is at y 0.17, which is 0.15 above the road. **The curb is on the -X edge.** Rotate 180° for the opposite side of a road. |

### Car wheel hubs

The wheel radius is 0.36. Place `wheel.glb` at each hub with no rotation.

| Wheel | x | y | z |
| --- | --- | --- | --- |
| Front_Left | -0.78 | 0.36 | -1.34 |
| Front_Right | 0.78 | 0.36 | -1.34 |
| Rear_Left | -0.78 | 0.36 | 1.30 |
| Rear_Right | 0.78 | 0.36 | 1.30 |

### Character rig

Each part's origin is its joint, and the part hangs down in rest pose. The character faces -Z and stands 1.78 m tall with its feet at y 0. Recolor the `Skin`, `Shirt`, `Pants`, `Shoes` and `Hair` materials per NPC. The offset is the joint position relative to the parent joint.

| Part | Parent | Offset (x, y, z) | World pivot y |
| --- | --- | --- | --- |
| Hips | (root) | 0, 0.95, 0 | 0.95 |
| Torso | Hips | 0, 0.07, 0 | 1.02 |
| Head | Torso | 0, 0.53, 0 | 1.55 |
| UpperArm_L | Torso | -0.22, 0.45, 0 | 1.47 |
| LowerArm_L | UpperArm_L | 0, -0.30, 0 | 1.17 |
| UpperArm_R | Torso | 0.22, 0.45, 0 | 1.47 |
| LowerArm_R | UpperArm_R | 0, -0.30, 0 | 1.17 |
| UpperLeg_L | Hips | -0.10, -0.07, 0 | 0.88 |
| LowerLeg_L | UpperLeg_L | 0, -0.44, 0 | 0.44 |
| UpperLeg_R | Hips | 0.10, -0.07, 0 | 0.88 |
| LowerLeg_R | UpperLeg_R | 0, -0.44, 0 | 0.44 |

`tools/render_assets.gd` (`_rig_character`) builds this hierarchy from `asset_meta.json` and poses it. The posed tiles in `contact_sheet_vehicles.png` show the limbs staying attached.

### Corner shop

- The interior runs from (-5, 0.05, -4) to (5, 3.6, 4). Walls are 0.25 thick and the outer footprint is 10.5 x 8.5. The awning projects 1.0 m past the front.
- The door opening is x 2.4 to 3.6, 2.3 high, in the front wall at z = -4.125, which is the wall centerline. **The door hinge is at (2.4, 0, -4.125).** Place `door.glb` there with no rotation to close the opening. A negative Y rotation swings the door inward.
- The `Window` (`Glass`, 3.5 x 1.8) is centered at (-1.75, 1.6, -4.125).
- The `Roof` node holds `RoofSlab`, `Parapet` and `ACUnit`. Hide it to show the interior.
- The walls are four mesh nodes so the camera-facing ones can be hidden. `WallFront` is the -Z wall with the openings, frames, front plinth and front corner piers. `WallBack` is +Z and includes the back corner piers. `WallLeft` is -X and `WallRight` is +X.
- `Floor`, `Window`, `Sign` and `Awning` are separate nodes. `Awning` and `Sign` float if `WallFront` is hidden without them.
- Collision is `FloorCol`, `WallBackCol`, `WallLeftCol`, `WallRightCol`, `WallFrontACol` (x up to 2.4) and `WallFrontBCol` (x from 3.6). The door gap is open.
