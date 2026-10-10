"""Build the skinned characters from the Quaternius CC0 packs.

  blender -b --factory-startup --python-exit-code 1 -P tools/blender/characters/build_characters.py -- <src>

<src> holds the unpacked downloads listed in assets/third_party/quaternius_characters/SOURCE.txt:
  UAL1_Standard.glb and UAL1_Standard_RM.glb (Universal Animation Library) and the
  Universal Base Characters "Godot - UE" body files plus the "Rigged to Head Bone" glTF hairstyles.

Each sex becomes one GLB with one skeleton, the clips in CLIPS, and one mesh per
body build (BUILDS). Every mesh carries all hairstyles, two hats and a skirt;
the shader collapses the ones a person does not wear.
Vertex color red is the region / 16, so a single shader recolors each NPC from
instance uniforms. Green is how far down the limb (or skirt) a vertex sits,
blue the bind-pose height. UV2 is the bind-pose position across (x) and through
(y, front < 0.5) the body, for garments drawn by the shader (jacket fronts, aprons, vests).
"""
import json
import math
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
## The free pack has only superhero proportions. Each build reshapes that mesh:
## limbs scale their girth about the bone, the trunk scales across (x) and
## front/back (y) about the spine by a profile over height / head height.
## Profile rows: (height fraction, across, front, back).
BUILDS = {
    "male": {
        "regular": {"limbs": {"upperarm": 0.74, "lowerarm": 0.84, "thigh": 0.9, "calf": 0.92},
                    "trunk": [(0.55, 1.0, 1.0, 1.0), (0.64, 1.02, 1.04, 1.0), (0.71, 1.04, 1.1, 1.0),
                              (0.78, 0.95, 0.94, 0.96), (0.85, 0.86, 0.84, 0.92), (0.91, 0.82, 0.86, 0.88),
                              (0.96, 0.9, 0.95, 0.95), (1.0, 1.0, 1.0, 1.0)]},
        "heavy": {"limbs": {"upperarm": 0.9, "lowerarm": 0.92, "thigh": 1.12, "calf": 1.04},
                  "trunk": [(0.52, 1.02, 1.0, 1.0), (0.58, 1.16, 1.15, 1.2), (0.64, 1.3, 1.7, 1.15),
                            (0.71, 1.34, 2.0, 1.08), (0.78, 1.2, 1.6, 1.02), (0.85, 1.0, 1.15, 0.98),
                            (0.91, 0.9, 0.95, 0.94), (0.96, 0.95, 1.0, 1.0), (1.0, 1.0, 1.0, 1.0)]},
        "athletic": None,
    },
    "female": {
        "regular": {"limbs": {"upperarm": 0.8, "lowerarm": 0.88, "thigh": 0.96, "calf": 0.94},
                    "trunk": [(0.55, 1.0, 1.0, 1.0), (0.64, 1.02, 1.0, 1.0), (0.71, 1.04, 1.06, 1.0),
                              (0.78, 0.96, 0.96, 0.97), (0.85, 0.9, 0.95, 0.94), (0.91, 0.86, 0.9, 0.9),
                              (0.96, 0.92, 0.95, 0.95), (1.0, 1.0, 1.0, 1.0)]},
        "heavy": {"limbs": {"upperarm": 1.0, "lowerarm": 0.98, "thigh": 1.16, "calf": 1.06},
                  "trunk": [(0.5, 1.04, 1.0, 1.04), (0.56, 1.2, 1.1, 1.25), (0.63, 1.26, 1.5, 1.15),
                            (0.7, 1.26, 1.7, 1.06), (0.78, 1.12, 1.3, 1.0), (0.85, 1.0, 1.05, 0.98),
                            (0.91, 0.92, 0.95, 0.95), (0.96, 0.96, 1.0, 1.0), (1.0, 1.0, 1.0, 1.0)]},
        "athletic": None,
    },
}
HAIRS = ["Hair_Buzzed", "Hair_SimpleParted", "Hair_Long", "Hair_Buns", "Hair_BuzzedFemale", "Hair_Beard"]
HATS = ["cap", "chef"]
CLIPS = ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Sitting_Idle_Loop", "Driving_Loop",
         "Pistol_Idle_Loop", "Pistol_Aim_Neutral", "Pistol_Aim_Up", "Pistol_Aim_Down", "Pistol_Shoot",
         "Hit_Chest", "Death01", "Punch_Jab", "Punch_Cross", "Sword_Attack"]
LOCOMOTION = ["Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop"]
## Poses the library lacks, authored from Idle by pointing arm bones (world
## directions, Z up, facing -Y, +X is the body's left; mirrored for the right).
POSES = {
    "Surrender_Loop": {"upperarm": (0.95, 0.05, 0.3), "lowerarm": (0.1, -0.05, 1.0), "hand": (0.05, 0.0, 1.0)},
    "Cuffed_Loop": {"upperarm": (0.22, 0.3, -0.92), "lowerarm": (-0.45, 0.6, -0.65), "hand": (-0.6, 0.4, -0.7)},
}
POSE_FRAMES = 10

REGION = {"skin": 0, "shirt": 1, "pants": 2, "shoes": 3, "trunk": 4, "skirt": 5, "brows": 6, "eyes": 7, "hair": 8}
## Hats follow the hairstyles: region hair + len(HAIRS) + index.
## Region by the bone that moves a vertex most. Trunk is split into skin, shirt
## and pants per pixel by bind-pose height (vertex color blue), so hem and collar
## are straight lines rather than triangle edges.
BONE_REGION = {
    "pelvis": "trunk", "spine": "trunk", "clavicle": "trunk", "neck": "trunk",
    "upperarm": "shirt", "lowerarm": "shirt", "thigh": "pants", "calf": "pants",
    "foot": "shoes", "ball": "shoes",
}
LIMBS = ("upperarm", "lowerarm", "thigh", "calf")
LIMB_END = {"upperarm": "lowerarm", "lowerarm": "hand", "thigh": "calf", "calf": "foot"}
HEIGHT_SCALE = 0.5
DECIMATE = {"body": 0.45, "hair": 0.5}
## Foot height above its lowest point (m) that still counts as on the ground.
CONTACT_EPS = 0.02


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


def profile(rows, h):
    if h <= rows[0][0]:
        return rows[0][1:]
    for a, b in zip(rows, rows[1:]):
        if h <= b[0]:
            f = (h - a[0]) / (b[0] - a[0])
            return tuple(x + (y - x) * f for x, y in zip(a[1:], b[1:]))
    return rows[-1][1:]


def reshape(obj, arm, spec):
    """Moves each vertex by the weighted sum of what each of its bones asks for,
    so joints blend smoothly between a limb's girth and the trunk's profile."""
    head_z = bone_head(arm, "Head").z
    spine = sorted((bone_head(arm, n) for n in ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head")),
                   key=lambda p: p.z)

    def axis_y(z):
        if z <= spine[0].z:
            return spine[0].y
        for a, b in zip(spine, spine[1:]):
            if z <= b.z:
                return a.y + (b.y - a.y) * (z - a.z) / (b.z - a.z)
        return spine[-1].y

    segs = {}
    for side in "lr":
        for limb, end in LIMB_END.items():
            segs[f"{limb}_{side}"] = (limb, bone_head(arm, f"{limb}_{side}"), bone_head(arm, f"{end}_{side}"))
    names = {g.index: g.name for g in obj.vertex_groups}
    world = obj.matrix_world
    inv = world.inverted()
    for v in obj.data.vertices:
        co = world @ v.co
        d = Vector()
        for g in v.groups:
            bone = names[g.group]
            if bone in segs:
                limb, a, b = segs[bone]
                ab = b - a
                t = max(0.0, min(1.0, (co - a).dot(ab) / ab.length_squared))
                d += g.weight * (spec["limbs"][limb] - 1.0) * (co - (a + ab * t))
            elif region_of(bone) == "trunk":
                sx, sf, sb = profile(spec["trunk"], co.z / head_z)
                ry = co.y - axis_y(co.z)
                d += g.weight * Vector(((sx - 1.0) * co.x, ((sf if ry < 0.0 else sb) - 1.0) * ry, 0.0))
        v.co = inv @ (co + d)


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
    pos = me.uv_layers.new(name="Pos")
    for loop in me.loops:
        co = world @ me.vertices[loop.vertex_index].co
        pos.data[loop.index].uv = (0.5 + 0.5 * co.x, 0.5 + 0.5 * co.y)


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


def skinned(name, bm, arm, weights):
    """A mesh object from bm, parented and skinned to arm. weights(co) -> {bone: w}."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = arm
    groups = {}
    for v in me.vertices:
        for bone, w in weights(v.co).items():
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([v.index], w, "REPLACE")
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    me.uv_layers.new(name="UVMap")
    return obj


def head_box(body, arm):
    names = {g.index: g.name for g in body.vertex_groups}
    pts = [body.matrix_world @ v.co for v in body.data.vertices
           if v.groups and names[max(v.groups, key=lambda g: g.weight).group] == "Head"]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def make_hat(kind, body, arm):
    lo, hi = head_box(body, arm)
    c = (lo + hi) / 2
    r = max(hi.x - lo.x, hi.y - lo.y) / 2 * 1.08
    bm = bmesh.new()
    if kind == "cap":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=r * 1.02, radius2=r * 0.92, depth=0.1,
                              matrix=Matrix.Translation((c.x, c.y, hi.z - 0.03)))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=r * 0.95, radius2=r * 0.95, depth=0.014,
                              matrix=Matrix.Translation((c.x, c.y - r * 0.55, hi.z - 0.075)))
    else:
        bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=r * 1.0, radius2=r * 1.2, depth=0.2,
                              matrix=Matrix.Translation((c.x, c.y, hi.z + 0.05)))
    return skinned("Hat_" + kind, bm, arm, lambda co: {"Head": 1.0})


def make_skirt(body, arm):
    """An open tube from the waistband to just above the knee, wide enough to
    clear the reshaped hips, skinned to the pelvis at the top and the thighs below."""
    pelvis = bone_head(arm, "pelvis")
    knee = bone_head(arm, "calf_l").z
    top = pelvis.z + 0.35 * (bone_head(arm, "spine_02").z - pelvis.z)
    bottom = knee + 0.06
    world = body.matrix_world
    pts = [world @ v.co for v in body.data.vertices]
    rings = 5
    segments = 18
    bm = bmesh.new()
    verts = []
    rx_prev = ry_prev = 0.0
    for i in range(rings):
        t = i / (rings - 1)
        z = top + (bottom - top) * t
        band = [p for p in pts if abs(p.z - z) < 0.03 and abs(p.x) < 0.3]
        rx = max(max(abs(p.x) for p in band) * 1.06, rx_prev) + 0.012 * t
        front = min(p.y for p in band)
        back = max(p.y for p in band)
        ry = max((back - front) / 2 * 1.08, ry_prev) + 0.012 * t
        cy = (front + back) / 2
        rx_prev, ry_prev = rx, ry
        ring = []
        for s in range(segments):
            a = 2 * math.pi * s / segments
            ring.append(bm.verts.new((rx * math.cos(a), cy + ry * math.sin(a), z)))
        verts.append(ring)
    for i in range(rings - 1):
        for s in range(segments):
            a, b = verts[i][s], verts[i][(s + 1) % segments]
            c, d = verts[i + 1][(s + 1) % segments], verts[i + 1][s]
            bm.faces.new((a, d, c, b))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    def weights(co):
        t = (top - co.z) / (top - bottom)
        legs = 0.75 * t
        left = max(0.0, min(1.0, 0.5 + co.x / 0.12))
        w = {"pelvis": 1.0 - legs}
        if legs > 0.0:
            w["thigh_l"] = legs * left
            w["thigh_r"] = legs * (1.0 - left)
        return w

    obj = skinned("Skirt", bm, arm, weights)
    paint(obj, arm, REGION["skirt"])
    col = obj.data.color_attributes["Col"]
    for v in obj.data.vertices:
        r, _, b, a = col.data[v.index].color
        col.data[v.index].color = (r, (top - v.co.z) / (top - bottom), b, a)
    return obj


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


def assign(arm, act):
    arm.animation_data.action = act
    if act.slots and arm.animation_data.action_slot is None:
        arm.animation_data.action_slot = act.slots[0]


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


def measure(arm, acts):
    """Footfalls of each in-place locomotion clip and the arm elevation of the aim poses.
    A footfall is the first frame a foot comes within CONTACT_EPS of its lowest point."""
    out = {"contacts": {}, "aim": {}}
    for name in LOCOMOTION:
        act = acts[name]
        assign(arm, act)
        f0, f1 = (int(round(x)) for x in act.frame_range)
        heights = {"l": [], "r": []}
        for f in range(f0, f1):
            bpy.context.scene.frame_set(f)
            for side in heights:
                heights[side].append((arm.matrix_world @ arm.pose.bones[f"foot_{side}"].head).z)
        steps = []
        for side, zs in heights.items():
            low = min(zs) + CONTACT_EPS
            for i, z in enumerate(zs):
                if z <= low < zs[i - 1]:
                    steps.append({"t": round(i / (f1 - f0), 4), "foot": side})
        out["contacts"][name.removesuffix("_Loop")] = sorted(steps, key=lambda s: s["t"])
    for name in ("Pistol_Aim_Up", "Pistol_Aim_Neutral", "Pistol_Aim_Down"):
        assign(arm, acts[name])
        bpy.context.scene.frame_set(int(acts[name].frame_range[0]))
        d = (arm.matrix_world @ arm.pose.bones["hand_r"].head) - (arm.matrix_world @ arm.pose.bones["upperarm_r"].head)
        out["aim"][name.removeprefix("Pistol_Aim_").lower()] = round(math.degrees(math.atan2(d.z, Vector((d.x, d.y)).length)), 2)
    arm.animation_data.action = None
    return out


def author_poses(arm, idle):
    """Static poses: Idle's first frame with the arms pointed along POSES."""
    acts = {}
    to_arm = arm.matrix_world.inverted().to_3x3()
    for name, dirs in POSES.items():
        assign(arm, idle)
        bpy.context.scene.frame_set(int(idle.frame_range[0]))
        base = {pb.name: (pb.location.copy(), pb.rotation_quaternion.copy(), pb.scale.copy()) for pb in arm.pose.bones}
        act = bpy.data.actions.new(name)
        arm.animation_data.action = act
        for pb in arm.pose.bones:
            pb.location, pb.rotation_quaternion, pb.scale = base[pb.name]
        bpy.context.view_layer.update()
        for side, sign in (("l", 1.0), ("r", -1.0)):
            for part in ("upperarm", "lowerarm", "hand"):
                pb = arm.pose.bones[f"{part}_{side}"]
                x, y, z = dirs[part]
                want = (to_arm @ Vector((x * sign, y, z))).normalized()
                cur = pb.matrix.copy()
                turn = cur.col[1].xyz.normalized().rotation_difference(want)
                pb.matrix = Matrix.Translation(cur.translation) @ (turn.to_matrix() @ cur.to_3x3()).to_4x4()
                bpy.context.view_layer.update()
        for frame in (0, POSE_FRAMES):
            for pb in arm.pose.bones:
                for path in ("location", "rotation_quaternion", "scale"):
                    pb.keyframe_insert(path, frame=frame)
        act.use_fake_user = True
        acts[name] = act
    arm.animation_data.action = None
    return acts


def build_mesh(src, key, build, spec, arm, base_body, extras):
    """One build of the body: a reshaped, decimated copy of base_body joined with
    copies of the eyes, brows, hairstyles, hats and its own skirt."""
    body = base_body.copy()
    body.data = base_body.data.copy()
    bpy.context.scene.collection.objects.link(body)
    if spec:
        reshape(body, arm, spec)
    decimate(body, DECIMATE["body"])
    paint(body, arm)
    remap_uv(body, 0.0, 0.5)
    parts = [body, make_skirt(body, arm)]
    for hat in HATS:
        h = make_hat(hat, body, arm)
        paint(h, arm, REGION["hair"] + len(HAIRS) + HATS.index(hat))
        parts.append(h)
    for e in extras:
        c = e.copy()
        c.data = e.data.copy()
        bpy.context.scene.collection.objects.link(c)
        parts.append(c)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name = f"Body_{build}"
    body.data.name = f"character_{key}_{build}"
    for uv in list(body.data.uv_layers):
        if uv.name not in (body.data.uv_layers[0].name, "Pos"):
            body.data.uv_layers.remove(uv)
    for ca in list(body.data.color_attributes):
        if ca.name != "Col":
            body.data.color_attributes.remove(ca)
    body.data.color_attributes.active_color = body.data.color_attributes["Col"]
    body.data.color_attributes.render_color_index = body.data.color_attributes.find("Col")
    me = body.data
    me.calc_loop_triangles()
    return body, len(me.loop_triangles)


def build(src, key, spec, ual_actions, speeds):
    objs = import_gltf(src / spec["file"])
    arm = next(o for o in objs if o.type == "ARMATURE")
    meshes = [o for o in objs if o.type == "MESH" and o.parent == arm]
    drop([o for o in objs if o.type == "MESH" and o.parent is None])
    base_body = None
    extras = []
    for o in meshes:
        n = o.name.lower()
        if "eyebrow" in n:
            paint(o, arm, REGION["brows"])
            remap_uv(o, 0.0, 0.01)
            extras.append(o)
        elif "eye" in n:
            paint(o, arm, REGION["eyes"])
            remap_uv(o, 0.0, 0.01)
            extras.append(o)
        else:
            base_body = o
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
        extras.append(mesh)

    atlas = make_atlas(src, spec["skin"], f"character_{key}_detail")
    mat = material(atlas)
    meta = {"clips": {}, "builds": {}}
    bodies = []
    for build_name, build_spec in BUILDS[key].items():
        body, tris = build_mesh(src, key, build_name, build_spec, arm, base_body, extras)
        body.data.materials.clear()
        body.data.materials.append(mat)
        bodies.append(body)
        meta["builds"][build_name] = {"tris": tris}
    drop([base_body] + extras)

    arm.animation_data_create()
    authored = author_poses(arm, ual_actions["Idle_Loop"])
    meta.update(measure(arm, ual_actions))
    clips = {**{n: ual_actions[n] for n in CLIPS}, **authored}
    for name, src_act in clips.items():
        act = src_act.copy() if name in ual_actions else src_act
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

    meta["height"] = round(max((bodies[0].matrix_world @ v.co).z for v in bodies[0].data.vertices), 3)
    meta["hairs"] = HAIRS
    meta["hats"] = HATS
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
    print(f"[characters] {key}: {meta['builds']} -> {path.name}")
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
