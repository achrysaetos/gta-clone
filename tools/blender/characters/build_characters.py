"""Build the skinned characters from the Quaternius CC0 packs.

  blender -b --factory-startup --python-exit-code 1 -P tools/blender/characters/build_characters.py -- <src>

<src> holds the unpacked downloads listed in assets/third_party/quaternius_characters/SOURCE.txt:
  UAL1_Standard.glb and UAL1_Standard_RM.glb (Universal Animation Library) and the
  Universal Base Characters "Godot - UE" body files plus the "Rigged to Head Bone" glTF hairstyles.

Each body becomes one GLB with one mesh, one material and the clips in CLIPS.
Regions (skin, shirt, pants, shoes, hair N, ...) go into vertex color red as
region / 16 so a single shader recolors each NPC from instance uniforms.
Vertex color green is how far down the limb a vertex sits (0 at the shoulder or
hip, 1 at the wrist or ankle), so sleeve and trouser length are uniforms too.
"""
import json
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent.parent
OUT = ROOT / "assets" / "third_party" / "quaternius_characters"

BODIES = {
    "male": {"file": "Superhero_Male_FullBody.gltf", "skin": "T_Superhero_Male_Dark.png"},
    "female": {"file": "Superhero_Female_FullBody.gltf", "skin": "T_Superhero_Female_Dark_BaseColor.png"},
}
HAIRS = ["Hair_Buzzed", "Hair_SimpleParted", "Hair_Long", "Hair_Buns", "Hair_BuzzedFemale", "Hair_Beard"]
CLIPS = ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Sitting_Idle_Loop", "Driving_Loop",
         "Pistol_Idle_Loop", "Pistol_Aim_Neutral", "Pistol_Shoot", "Hit_Chest", "Death01"]
LOCOMOTION = ["Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop"]

REGION = {"skin": 0, "shirt": 1, "pants": 2, "shoes": 3, "trunk": 4, "brows": 6, "eyes": 7, "hair": 8}
## Region by the bone that moves a vertex most. Trunk is split into skin, shirt
## and pants per pixel by bind-pose height (vertex color blue), so hem and collar
## are straight lines rather than triangle edges.
BONE_REGION = {
    "pelvis": "trunk", "spine": "trunk", "clavicle": "trunk", "neck": "trunk",
    "upperarm": "shirt", "lowerarm": "shirt", "thigh": "pants", "calf": "pants",
    "foot": "shoes", "ball": "shoes",
}
LIMBS = ("upperarm", "lowerarm", "thigh", "calf")
HEIGHT_SCALE = 0.5
DECIMATE = {"body": 0.45, "hair": 0.5}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    return [o for o in bpy.data.objects if o not in before]


def drop(objs):
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)


def bone_head(arm, name):
    return arm.matrix_world @ arm.data.bones[name].head_local


def region_of(bone):
    b = bone.lower()
    for prefix, reg in BONE_REGION.items():
        if b.startswith(prefix):
            return reg
    return "skin"


def limb_fraction(arm, co, bone):
    """0 at the limb root (shoulder/hip), 1 at its end (wrist/ankle)."""
    side = bone[-1]
    if bone.startswith(("upperarm", "lowerarm")):
        a, b = bone_head(arm, f"upperarm_{side}"), bone_head(arm, f"hand_{side}")
    else:
        a, b = bone_head(arm, f"thigh_{side}"), bone_head(arm, f"foot_{side}")
    d = b - a
    return max(0.0, min(1.0, (co - a).dot(d) / d.length_squared))


def paint(mesh_obj, arm, fixed_region=None):
    me = mesh_obj.data
    names = {g.index: g.name for g in mesh_obj.vertex_groups}
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    world = mesh_obj.matrix_world
    for v in me.vertices:
        co = world @ v.co
        r, frac = fixed_region, 0.0
        if fixed_region is None:
            best = max(v.groups, key=lambda g: g.weight, default=None)
            bone = names[best.group] if best else "Head"
            r = REGION[region_of(bone)]
            if bone.startswith(LIMBS):
                frac = limb_fraction(arm, co, bone)
        attr.data[v.index].color = (r / 16.0, frac, co.z * HEIGHT_SCALE, 1.0)


def trunk_cuts(arm):
    """Waist and collar heights, scaled like vertex color blue."""
    pelvis = bone_head(arm, "pelvis").z
    spine = bone_head(arm, "spine_02").z
    neck = bone_head(arm, "neck_01").z
    return {"waist": round((pelvis + 0.35 * (spine - pelvis)) * HEIGHT_SCALE, 4),
            "collar": round((neck + 0.01) * HEIGHT_SCALE, 4)}


def remap_uv(mesh_obj, u0, u1):
    me = mesh_obj.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
        return
    for loop in me.uv_layers[0].data:
        u = loop.uv.x % 1.0 if loop.uv.x != 1.0 else 1.0
        loop.uv = (u0 + u * (u1 - u0), loop.uv.y)


def decimate(mesh_obj, ratio):
    mod = mesh_obj.modifiers.new("dec", "DECIMATE")
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = mesh_obj
    # The armature modifier has to stay last and unapplied; decimate goes first.
    while mesh_obj.modifiers[0].name != "dec":
        bpy.ops.object.modifier_move_up(modifier="dec")
    bpy.ops.object.modifier_apply(modifier="dec")


def make_atlas(src, skin_file, name):
    """Grayscale detail atlas: body skin on the left half, hair strands on the right."""
    size = 512
    skin = bpy.data.images.load(str(src / skin_file))
    hair = bpy.data.images.load(str(src / "T_Hair_1_BaseColor.png"))
    skin.scale(size, size)
    hair.scale(size, size)
    sp, hp = list(skin.pixels), list(hair.pixels)
    out = bpy.data.images.new(name, size * 2, size, alpha=False)
    px = [0.0] * (size * 2 * size * 4)
    for y in range(size):
        for x in range(size * 2):
            src_px, sx = (sp, x) if x < size else (hp, x - size)
            i = (y * size + sx) * 4
            lum = 0.2126 * src_px[i] + 0.7152 * src_px[i + 1] + 0.0722 * src_px[i + 2]
            o = (y * size * 2 + x) * 4
            px[o:o + 4] = [lum, lum, lum, 1.0]
    out.pixels = px
    out.file_format = "PNG"
    return out


def material(atlas):
    mat = bpy.data.materials.new("Character")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = atlas
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.8
    return mat


def ground_speeds(src):
    """Speed each locomotion clip covers, from the root-motion export: the in-place
    clips must play at actual_speed / this to keep planted feet still."""
    reset()
    import_gltf(src / "UAL1_Standard_RM.glb")
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    fps = bpy.context.scene.render.fps
    out = {}
    for a in bpy.data.actions:
        name = a.name.split("|")[-1]
        if name not in LOCOMOTION:
            continue
        arm.animation_data.action = a
        f0, f1 = (int(round(x)) for x in a.frame_range)
        ends = []
        for f in (f0, f1):
            bpy.context.scene.frame_set(f)
            ends.append((arm.matrix_world @ arm.pose.bones["root"].matrix).translation.copy())
        d = ends[1] - ends[0]
        out[name] = round(Vector((d.x, d.y)).length / ((f1 - f0) / fps), 3)
    assert len(out) == len(LOCOMOTION), out
    return out


def build(src, key, spec, ual_actions, speeds):
    objs = import_gltf(src / spec["file"])
    arm = next(o for o in objs if o.type == "ARMATURE")
    meshes = [o for o in objs if o.type == "MESH" and o.parent == arm]
    drop([o for o in objs if o.type == "MESH" and o.parent is None])
    parts = []
    for o in meshes:
        n = o.name.lower()
        if "eyebrow" in n:
            paint(o, arm, REGION["brows"])
            remap_uv(o, 0.0, 0.01)
        elif "eye" in n:
            paint(o, arm, REGION["eyes"])
            remap_uv(o, 0.0, 0.01)
        else:
            decimate(o, DECIMATE["body"])
            paint(o, arm)
            remap_uv(o, 0.0, 0.5)
        parts.append(o)
    head = bone_head(arm, "Head")
    for i, hair in enumerate(HAIRS):
        hobjs = import_gltf(src / f"{hair}.gltf")
        harm = next(o for o in hobjs if o.type == "ARMATURE")
        mesh = next(o for o in hobjs if o.type == "MESH" and o.parent == harm)
        offset = head - bone_head(harm, "Head")
        mw = mesh.matrix_world.copy()
        mesh.parent = None
        mesh.matrix_world = Matrix.Translation(offset) @ mw
        bpy.context.view_layer.objects.active = mesh
        for o in bpy.context.selected_objects:
            o.select_set(False)
        mesh.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        for m in mesh.modifiers:
            if m.type == "ARMATURE":
                m.object = arm
        mesh.parent = arm
        decimate(mesh, DECIMATE["hair"])
        paint(mesh, arm, REGION["hair"] + i)
        remap_uv(mesh, 0.5, 1.0)
        drop([o for o in hobjs if o is not mesh])
        parts.append(mesh)

    atlas = make_atlas(src, spec["skin"], f"character_{key}_detail")
    mat = material(atlas)
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(mat)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in parts:
        o.select_set(True)
    body = max(parts, key=lambda o: len(o.data.vertices))
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name = "Body"
    body.data.name = f"character_{key}"
    for uv in list(body.data.uv_layers)[1:]:
        body.data.uv_layers.remove(uv)
    for ca in list(body.data.color_attributes):
        if ca.name != "Col":
            body.data.color_attributes.remove(ca)
    body.data.color_attributes.active_color = body.data.color_attributes["Col"]
    body.data.color_attributes.render_color_index = body.data.color_attributes.find("Col")

    arm.animation_data_create()
    meta = {"clips": {}}
    for name in CLIPS:
        act = ual_actions[name].copy()
        act.name = name
        act.use_fake_user = True
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, int(act.frame_range[0]), act)
        # Godot strips a trailing _Loop from the name and loops the clip.
        clip = {"length": round((act.frame_range[1] - act.frame_range[0]) / bpy.context.scene.render.fps, 3)}
        if name in speeds:
            clip["speed"] = speeds[name]
        meta["clips"][name.removesuffix("_Loop")] = clip
    arm.animation_data.action = None
    bpy.context.scene.frame_set(0)

    me = body.data
    me.calc_loop_triangles()
    meta["tris"] = len(me.loop_triangles)
    meta["height"] = round(max((body.matrix_world @ v.co).z for v in me.vertices), 3)
    meta["hairs"] = HAIRS
    meta["regions"] = REGION
    meta.update(trunk_cuts(arm))

    path = OUT / f"character_{key}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", export_yup=True, export_apply=False,
        export_materials="EXPORT", export_image_format="AUTO", export_cameras=False, export_lights=False,
        export_extras=False, export_animations=True, export_animation_mode="NLA_TRACKS",
        export_skins=True, export_morph=False, export_tangents=False, export_vertex_color="ACTIVE",
        export_all_vertex_colors=False, use_selection=False, export_def_bones=True,
        export_force_sampling=True, export_optimize_animation_size=True)
    print(f"[characters] {key}: {meta['tris']} tris -> {path.name}")
    return meta


def load_ual(src):
    reset()
    import_gltf(src / "UAL1_Standard.glb")
    acts = {}
    for a in bpy.data.actions:
        base = a.name.split("|")[-1]
        if base in CLIPS:
            a.use_fake_user = True
            acts[base] = a
    missing = [c for c in CLIPS if c not in acts]
    assert not missing, f"UAL is missing {missing}"
    path = src / "ual_actions.blend"
    bpy.data.libraries.write(str(path), set(acts.values()), fake_user=True)
    return path


def main():
    src = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    OUT.mkdir(parents=True, exist_ok=True)
    speeds = ground_speeds(src)
    lib = load_ual(src)
    meta = {}
    for key, spec in BODIES.items():
        reset()
        with bpy.data.libraries.load(str(lib)) as (data_from, data_to):
            data_to.actions = list(data_from.actions)
        meta[key] = build(src, key, spec, {a.name.split("|")[-1]: a for a in data_to.actions}, speeds)
    (OUT / "character_meta.json").write_text(json.dumps({"character": meta}, indent=2, sort_keys=True) + "\n")


main()
