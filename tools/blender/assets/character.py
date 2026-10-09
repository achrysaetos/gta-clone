"""Character parts for a code-built rig. Each part is a top-level object with
its origin at its joint pivot, modeled hanging down (rest pose). The file
places every part at its assembled position so the GLB previews as a figure."""
from mathutils import Vector

from lib.mesh import MeshBuilder

# name: (parent, offset from parent pivot in Godot coords: x right, y up, -z forward)
JOINTS = {
    "Hips": ("", (0.0, 0.95, 0.0)),
    "Torso": ("Hips", (0.0, 0.07, 0.0)),
    "Head": ("Torso", (0.0, 0.53, 0.0)),
    "UpperArm_L": ("Torso", (-0.22, 0.45, 0.0)),
    "LowerArm_L": ("UpperArm_L", (0.0, -0.30, 0.0)),
    "UpperArm_R": ("Torso", (0.22, 0.45, 0.0)),
    "LowerArm_R": ("UpperArm_R", (0.0, -0.30, 0.0)),
    "UpperLeg_L": ("Hips", (-0.10, -0.07, 0.0)),
    "LowerLeg_L": ("UpperLeg_L", (0.0, -0.44, 0.0)),
    "UpperLeg_R": ("Hips", (0.10, -0.07, 0.0)),
    "LowerLeg_R": ("UpperLeg_R", (0.0, -0.44, 0.0)),
}


def _godot_to_blender(p):
    x, y, z = p
    return Vector((x, -z, y))


def _world(name):
    parent, off = JOINTS[name]
    return _godot_to_blender(off) + (_world(parent) if parent else Vector())


def _hips(mb):
    mb.tbox((0, 0, -0.10), (0.30, 0.19), (0.32, 0.20), 0.18, "Pants", 0.03)


def _torso(mb):
    mb.tbox((0, 0, -0.02), (0.31, 0.19), (0.40, 0.23), 0.38, "Shirt", 0.035)
    mb.tbox((0, 0, 0.36), (0.40, 0.23), (0.30, 0.18), 0.14, "Shirt", 0.035)
    mb.cyl((0, 0.0, 0.46), 0.055, 0.08, "Skin", seg=8)


def _head(mb):
    mb.cyl((0, 0, 0.0), 0.05, 0.07, "Skin", seg=8)
    mb.cbox((0, 0.005, 0.135), (0.18, 0.20, 0.19), "Skin", 0.045)
    mb.cbox((0, 0.115, 0.115), (0.035, 0.04, 0.05), "Skin", 0.01)          # nose
    for sx in (-1, 1):
        mb.cbox((sx * 0.095, -0.005, 0.12), (0.025, 0.05, 0.06), "Skin", 0.008)  # ears
    mb.cbox((0, -0.015, 0.205), (0.195, 0.215, 0.07), "Hair", 0.03)       # cap
    mb.cbox((0, -0.085, 0.15), (0.195, 0.06, 0.12), "Hair", 0.02)         # back


def _upper_arm(mb):
    mb.tbox((0, 0, -0.17), (0.115, 0.115), (0.13, 0.13), 0.22, "Shirt", 0.03)
    mb.tbox((0, 0, -0.30), (0.08, 0.085), (0.095, 0.095), 0.14, "Skin", 0.02)


def _lower_arm(mb):
    mb.tbox((0, 0, -0.21), (0.07, 0.075), (0.085, 0.09), 0.22, "Skin", 0.02)
    mb.cbox((0, 0.005, -0.245), (0.06, 0.095, 0.085), "Skin", 0.02)       # hand


def _upper_leg(mb):
    mb.tbox((0, 0, -0.45), (0.13, 0.14), (0.16, 0.18), 0.48, "Pants", 0.03)


def _lower_leg(mb):
    mb.tbox((0, 0, -0.37), (0.105, 0.115), (0.13, 0.14), 0.39, "Pants", 0.03)
    mb.tbox((0, 0.045, -0.44), (0.12, 0.25), (0.11, 0.22), 0.08, "Shoes", 0.025, top_shift=(0, -0.01))


PARTS = {
    "Hips": _hips, "Torso": _torso, "Head": _head,
    "UpperArm_L": _upper_arm, "UpperArm_R": _upper_arm,
    "LowerArm_L": _lower_arm, "LowerArm_R": _lower_arm,
    "UpperLeg_L": _upper_leg, "UpperLeg_R": _upper_leg,
    "LowerLeg_L": _lower_leg, "LowerLeg_R": _lower_leg,
}


def character_parts():
    for name, fn in PARTS.items():
        mb = MeshBuilder()
        fn(mb)
        mb.finish(name, location=_world(name))
    return {
        "joints": {n: {"parent": p, "offset": list(o)} for n, (p, o) in JOINTS.items()},
        "pivot_world_godot": {n: [round(c, 3) + 0.0 for c in (w.x, w.z, -w.y)]
                              for n, w in ((n, _world(n)) for n in JOINTS)},
        "height": 1.78, "front": "-Z (Godot)", "left": "-X (Godot)",
    }


def pistol():
    mb = MeshBuilder()
    # origin at the grip where the hand closes; barrel toward Blender +Y (Godot -Z)
    mb.cbox((0, 0.05, 0.055), (0.032, 0.20, 0.04), "GunMetal", 0.006)      # slide
    mb.cbox((0, 0.04, 0.022), (0.028, 0.17, 0.03), "GunGrip", 0.005)      # frame
    mb.cyl((0, 0.15, 0.058), 0.007, 0.006, "Trim", seg=8, axis="Y")       # muzzle
    mb.prism([(-0.035, 0.012), (0.012, 0.012), (-0.008, -0.095), (-0.05, -0.095)],
             -0.015, 0.015, "GunGrip", 0.006)
    mb.prism([(0.012, 0.008), (0.045, 0.008), (0.045, -0.004), (0.02, -0.03), (0.008, -0.03)],
             -0.006, 0.006, "GunMetal", 0.002)                            # trigger guard
    mb.finish("Pistol")
    return {"origin": "grip", "muzzle_godot": [0.0, 0.058, -0.153]}
