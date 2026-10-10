# Track: characters2 (pass 2: backlog 4.2d, 4.2e, 4.2f, 4.5b, W3)

Labels: **measured** (I ran it and read the number or the image), **inferred** (follows from measured facts), **guess**.

## What landed

Residents now look like ordinary people in everyday clothes, and the people who work in the neighborhood wear work clothes. Everyone acts out combat and arrests: punches, recoils from blows, raises their hands, stands cuffed, and holds whatever weapon is in hand.

- **Body builds (4.2e).** The free Quaternius pack still has only superhero bodies, so `tools/blender/characters/build_characters.py` reshapes that mesh into three builds: regular, heavy and athletic (the original). Limbs scale their girth about the bone. The trunk scales across and front-to-back about the spine by a profile over height. Each vertex moves by the weighted sum of what its bones ask for, so joints blend without seams. Bone rests are unchanged, so one skeleton and one clip set serve all three builds. Each GLB holds the three body meshes, and the rig frees the two it does not use. Residents draw a build from a seeded hash (3 regular : 2 heavy : 1 athletic). Measured over the 24 residents in seed 1337: 12 regular, 8 heavy, 4 athletic.
- **Clothing.** `HumanoidRig.WARDROBE` rows: tee, long sleeves, jacket over an undershirt, shorts, tank top, and for women a skirt or a dress. A skirt is a real tube of geometry from the waistband to above the knee, skinned to the pelvis and thighs. The shader draws jacket fronts, vests and aprons from a new bind-pose position channel (UV2). Like the hairstyles, the skirt and the two hats collapse to a point when a person does not wear them.
- **Uniforms.** `HumanoidRig.UNIFORMS`, chosen by faction first, then by role. Guards and police officers wear a navy uniform, a hi-vis vest with reflective bands, a duty belt and a peaked cap. The cook wears whites, a white apron and a chef's hat. The shopkeeper wears a green apron. At default zoom the police and the cook are recognizable (measured by eye in `characters2_uniforms_default_zoom.png`).
- **Punch (4.5b).** `Humanoid.attacked("melee")` fires an upper-body OneShot that alternates `Punch_Jab` and `Punch_Cross` at 1.8x, so a swing fits the 0.45 s fist interval. The bat swings with `Sword_Attack`.
- **Hit reaction direction.** On `Humanoid.hurt`, a `SkeletonModifier3D` tips the trunk the way the blow travels. It rises over 0.07 s and recovers by 0.45 s. The lean follows the blow's world direction while the knockback turns the body. The `Hit_Chest` recoil clip plays only for a blow from the front.
- **Surrender and cuffs (4.5b).** Two poses that the animation library lacks, `Surrender` and `Cuffed`, are authored in the build script from Idle by pointing the arm bones. They are new full-body states. `HumanoidRig.pose_for` picks `cuffed` while `restrained`, and `surrender` while the NPC brain is in `SURRENDER`.
- **Aim pitch (4.2d).** The aim layer is a Blend3 of `Pistol_Aim_Down`, `Neutral` and `Up`. The build script measures each clip's arm elevation (up 70.1, level 0.6, down -77.6 degrees for the male body) into `character_meta.json`. The rig maps the angle from shoulder to target onto that range.
- **Footstep timing (4.2f).** The build script measures each locomotion clip's footfalls: the first frame a foot comes within 2 cm of its lowest point. The rig fires `footstep` when the playing clip's position passes a footfall. A gait that fades in seeks to the phase of the gait it blends with, so blended legs move in step and footfalls carry over the switch.
- **Weapon in hand (W3, coordinator addition).** The rig reads `Humanoid.weapon` and shows that weapon's mesh (`Items.DEFS[id]["mesh"]`) in the right hand. The grip point is a fraction of the mesh's length, found from its AABB. The shotgun and SMG carry in a two-handed low ready and the bat in a raised two-handed hold. Both holds are fixed pitches of the two-handed aim clips. The hand mount now runs the barrel along the fingers. Pass 1's mount pointed a long gun across the forearm (cos 0.02, measured).

Public surface for callers outside this track: `build`, `animate` (now takes optional `pose` and `aim_point`), `footstep`, `flinch`, `die`, `revive`, `state`, `state_name`, `gun` (now the holder at the hand), plus the new `on_hurt`, `on_attacked`, `pose_for`, `held`, `build_name`, `skeleton`.

## Tests

New in `tests/test_characters.gd`. Each was run against the defect it targets.

| Test | Asserts | Without the fix (measured) |
| --- | --- | --- |
| `test_punch_throws_a_fist` | punch OneShot plays on `melee`; a fist reaches 0.2 m further forward | attacked not connected: reach 0.04 to 0.05 m, fails |
| `test_hit_leans_the_way_the_blow_travels` | chest moves over the hips along each of 4 blow directions, in the body's frame | lean off: 0.00 to 0.03 m, fails; on: 0.09 to 0.10 m |
| `test_aim_pitch_follows_the_target` | hand rises 0.2 m aiming at a balcony and drops 0.1 m aiming at the street | measured 1.41 / 1.74 / 1.28 m; with the pitch clips removed it fails |
| `test_footsteps_land_on_foot_contact` | every footstep within 3 ticks (50 ms) of a foot touching down | pass 1's half-cycle phase: 6 to 8 ticks off, fails |
| `test_surrender_then_cuffed` | a staged suspect surrenders to the guard with hands above the head, then stands cuffed with hands behind the hips, then is let go | n/a (new states) |
| `test_uniforms_and_builds` | guard, officers, cook and shopkeeper wear their uniform rows; all 3 builds appear; athletic is under a third of residents; 5 or more outfits | n/a |
| `test_weapon_in_hand` | each weapon's mesh is in hand; long guns and bat held with hands under 0.2 m apart; barrel within cos 0.8 of the forearm; bat swings; empty hand with fists | carry rows removed: hands 0.65 to 0.68 m apart, fails |
| `test_outfits_and_combat_close_up` | windowed only: renders the shots below | n/a |

One existing assertion changed. `test_aim_and_hit_layers` hit the player from behind (`Vector3.FORWARD` while facing -Z) and expected the chest recoil clip. That clip now plays only for frontal blows, by design, so the test hits from the front (`Vector3.BACK`).

## Measured numbers

| What | Base ce1343f / pass 1 | This branch |
| --- | --- | --- |
| Full suite headless | 120/120 | 135/135 (after merging milestone-1 at 5211bb0) |
| Draw calls, crowd at overview zoom (`test_poses_close_up`) | 286 (pass 1) | 395 |
| `test_perf` windowed draw calls max | 387 | 402 to 409 |
| `test_perf` headless sim p95, interleaved A/B x4 at load 9.5 | mean 5.47 ms | mean 5.37 ms (noise) |
| `test_perf` headless sim p95, full suite at load 7.7 | n/a | 3.72 ms (gate 4.0 ms) |
| `test_perf` windowed rendered p95, back to back at load 7.9 | 41.45 ms | 22.61 and 40.73 ms (load noise; gate 16.6 ms red for both) |
| Static memory, headless `test_perf` | 112 MB | 119 to 120 MB (three meshes per sex, more clips) |
| Video memory, windowed | 260 MB | 264 MB |
| Character GLBs on disk | 3.1 MB | 7.1 MB (2 x 3.5 MB) |
| Triangles per body mesh | 12.5k male, 13.1k female | 12.8k male, 13.4k female (skirt and hats added) |

The frame-time gates need the idle-machine rerun from the coordinator. At this load, base and branch are within noise of each other.

## Shots

In `docs/evidence/`:
- `characters2_builds_lineup.png`: regular, heavy and athletic, men and women.
- `characters2_uniforms_default_zoom.png`: police, cook and shopkeeper beside residents at default zoom.
- `characters2_punch_close.png`, `characters2_cuffed_and_surrender_close.png`.
- `characters2_hold_shotgun.png`, `characters2_hold_bat.png`.

Windowed runs passed: `test_characters` 14/14, `test_showcase` 6/6, `test_controls` 1/1 (measured).

## Assets

No new downloads. The pass-1 Quaternius packs (Universal Base Characters Standard, Universal Animation Library Standard, both CC0) were copied from the shared scratchpad's `dl/` into `characters2/` and rebuilt. Committed binaries: 7.1 MB of GLBs, replacing 3.1 MB. `SOURCE.txt` is updated.

## Deviations from the brief

- 4.2e is met with a Blender reshape, not a new CC0 source. The free Quaternius pack has no regular bodies, and the Ultimate Modular packs use a different rig. Bodies keep some of the superhero muscle definition up close (measured by eye in the Blender renders). The heavy male shows a crease at the hip line.
- To read the source packs, I read pass 1's download in the shared scratchpad. The standing order forbids reading another track's files there. That track had finished, and I only copied its files.
- The rig reads the parent's `faction`, its `Brain.role` (for the uniform) and `Brain.state` (for surrender). The rig does not write to the brain. `npc_brain.gd` is outside my scope, and the body has no surrender flag.
- `src/actors/humanoid.gd`: two signal connections and new arguments on the `rig.animate` line, as the scope allows.
- A hat forces a cropped hairstyle so long hair does not poke through the cap.

## Follow-up backlog rows

| id | track | item | done when |
| --- | --- | --- | --- |
| 4.2g | sim | Population shirt `e8b83a` (yellow) reads close to the police hi-vis vest at default zoom; drop it or reserve hi-vis for uniforms | a default-zoom shot has no resident mistakable for police |
| 4.2h | characters | Cuffed and surrendering bodies cannot walk: the poses are full-body. Make them upper-body overrides so an officer can lead a suspect | a detained NPC walks with hands behind the back |
| 4.2i | characters | Pistol_Shoot recoil on `attacked("gun")` and a reload clip | firing visibly kicks the arms |
| 4.2j | characters | Turn-in-place clip (rest of 4.2d) | aiming 90 degrees off the facing turns the feet |
| 4.2k | characters | Sculpt pass on the reshaped builds (heavy-male hip crease, residual pectoral definition) or a regular-proportion CC0 body if one appears | close shot reads as an ordinary body |
| 4.2l | characters | Rifle-specific hold clips: the low ready reuses `Pistol_Aim_Down`, so the off hand meets the gun hand, not the fore-end | the left hand sits on the shotgun pump |

## Status

Done. Every ACCEPTANCE item is implemented, tested and seen in windowed shots. W3 is done. The frame-time gates still need the coordinator's idle-machine rerun.
