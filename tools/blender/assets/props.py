"""Breakable street props and their broken variants."""
import math

import bmesh
from mathutils import Matrix, Vector, noise

from lib.mesh import MeshBuilder, collider

POLE_R = 0.09
LAMP_H = 4.5
ARM = 1.1


def _lamp_head(mb, matrix=None):
    """Head geometry around a local origin at the arm tip, opening facing -Z."""
    mb.tbox((0, 0.15, -0.12), (0.34, 0.6), (0.24, 0.48), 0.16, "DarkMetal", 0.02, matrix=matrix)
    return mb


def lamp_post():
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), 0.2, 0.08, "ConcreteDark", seg=8, smooth=False)
    mb.cyl((0, 0, 0.08), 0.13, 0.6, "DarkMetal", seg=8, r_top=0.1)
    mb.cyl((0, 0, 0.68), POLE_R, LAMP_H - 0.68 - 0.1, "DarkMetal", seg=8, r_top=0.06)
    # arm toward +Y (Godot -Z) with a short kink, then the head
    top = LAMP_H - 0.12
    mb.prism([(0.0, top - 0.25), (0.25, top - 0.02), (ARM, top + 0.02), (ARM, top + 0.1),
              (0.2, top + 0.08), (-0.05, top - 0.12)], -0.04, 0.04, "DarkMetal", 0.01)
    hx = Matrix.Translation((0, ARM - 0.05, top))
    _lamp_head(mb, hx)
    mb.box((-0.11, ARM - 0.05, top - 0.13), (0.11, ARM + 0.37, top - 0.1), "LampGlow", 0.0)
    mb.cyl((0, 0, LAMP_H - 0.1), 0.06, 0.1, "DarkMetal", seg=8, r_top=0.02, smooth=False)
    mb.finish("LampPost")
    collider("Pole", (-0.2, -0.2, 0), (0.2, 0.2, LAMP_H))
    return {"origin": "pole base", "arm_toward": "-Z (Godot)",
            "light_pos_godot": [0.0, round(top - 0.15, 3), -round(ARM + 0.16, 3)]}


def lamp_post_broken():
    """Snapped at the sleeve; the pole lies on the ground toward +Y (Godot -Z),
    slightly bent mid-way. Total length ~4.5 m from the origin."""
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), 0.2, 0.08, "ConcreteDark", seg=8, smooth=False)
    mb.cyl((0, 0, 0.08), 0.13, 0.45, "DarkMetal", seg=8, r_top=0.11)
    mb.cyl((0, 0, 0.53), 0.085, 0.06, "Trim", seg=6, r_top=0.05, smooth=False)       # jagged stub
    # lying pole: two segments meeting at a bend
    seg1 = 2.0
    mb.cyl((0, 0.25, POLE_R), POLE_R, seg1, "DarkMetal", seg=8, axis="Y")
    bend = Matrix.Translation((0, 0.25 + seg1, POLE_R)) @ Matrix.Rotation(math.radians(14), 4, "Z")
    mb.cyl((0, 0, 0), POLE_R * 0.95, 1.65, "DarkMetal", seg=8, axis="Y", matrix=bend)
    # arm + head now lying on its side at the far end
    tip = bend @ Matrix.Translation((0, 1.65, 0))
    side = tip @ Matrix.Rotation(math.radians(-90), 4, "Y")
    mb.box((0, -0.04, -0.04), (0.06, 0.6, 0.04), "DarkMetal", 0.01, matrix=tip)
    _lamp_head(mb, tip @ Matrix.Translation((0.12, 0.45, 0.12)) @ Matrix.Rotation(math.radians(80), 4, "Y"))
    mb.finish("LampPostBroken")
    end = tip @ Matrix.Translation((0, 0.9, 0))
    collider("Stump", (-0.2, -0.2, 0), (0.2, 0.2, 0.6))
    collider("Pole", (-0.35, 0.2, 0), (0.6, end.translation.y, 0.3))
    return {"origin": "stump base", "lies_toward": "-Z (Godot)", "length": round(end.translation.y, 2)}


def _hydrant_base(mb):
    mb.cyl((0, 0, 0), 0.2, 0.06, "HydrantRed", seg=10, bevel=0.01)
    mb.cyl((0, 0, 0.06), 0.14, 0.08, "HydrantRed", seg=10)
    for i in range(6):
        a = i * math.pi / 3
        mb.cyl((0.17 * math.cos(a), 0.17 * math.sin(a), 0.06), 0.018, 0.02, "Metal", seg=6)


def hydrant():
    mb = MeshBuilder()
    _hydrant_base(mb)
    mb.cyl((0, 0, 0.14), 0.12, 0.42, "HydrantRed", seg=10)
    mb.cyl((0, 0, 0.56), 0.15, 0.05, "HydrantRed", seg=10, bevel=0.01)
    mb.cyl((0, 0, 0.61), 0.12, 0.12, "HydrantRed", seg=10, r_top=0.05)
    mb.cyl((0, 0, 0.71), 0.035, 0.06, "Metal", seg=5, smooth=False)                   # nut
    for nozzle, cap in ((0.10, 0.18), (-0.18, -0.21)):                              # side nozzles
        mb.cyl((nozzle, 0, 0.4), 0.05, 0.08, "HydrantRed", seg=8, axis="X")
        mb.cyl((cap, 0, 0.4), 0.06, 0.03, "Metal", seg=6, axis="X", smooth=False)
    mb.cyl((0, 0.1, 0.36), 0.065, 0.1, "HydrantRed", seg=8, axis="Y")                 # pumper nozzle, front
    mb.cyl((0, 0.2, 0.36), 0.075, 0.04, "Metal", seg=6, axis="Y", smooth=False)
    mb.finish("Hydrant")
    collider("Hydrant", (-0.22, -0.2, 0), (0.22, 0.24, 0.77))
    return {}


def hydrant_broken():
    mb = MeshBuilder()
    _hydrant_base(mb)
    mb.cyl((0, 0, 0.14), 0.12, 0.06, "HydrantRed", seg=10)
    mb.cyl((0, 0, 0.2), 0.07, 0.05, "DarkMetal", seg=8)                               # exposed pipe
    for i in range(5):   # torn jagged rim
        a = i * 2 * math.pi / 5
        mb.tbox((0.1 * math.cos(a), 0.1 * math.sin(a), 0.2), (0.05, 0.05), (0.01, 0.01), 0.07 + 0.02 * (i % 2),
                "HydrantRed", 0.0)
    mb.finish("HydrantBroken")
    collider("Hydrant", (-0.2, -0.2, 0), (0.2, 0.2, 0.25))
    return {"spray_origin_godot": [0.0, 0.25, 0.0]}


def trash_bin():
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), 0.26, 0.06, "DarkMetal", seg=12)
    mb.cyl((0, 0, 0.06), 0.28, 0.72, "BinGreen", seg=12, r_top=0.3)
    for z in (0.2, 0.62):
        mb.cyl((0, 0, z), 0.295 + (z - 0.06) * 0.03, 0.04, "DarkMetal", seg=12)
    mb.cyl((0, 0, 0.78), 0.32, 0.06, "BinGreen", seg=12, bevel=0.015)
    mb.cyl((0, 0, 0.84), 0.3, 0.2, "BinGreen", seg=12, r_top=0.12, smooth=True)
    mb.box((-0.14, 0.18, 0.86), (0.14, 0.31, 0.96), "Trim", 0.01)                     # slot, front
    mb.finish("TrashBin")
    collider("Bin", (-0.32, -0.32, 0), (0.32, 0.32, 1.04))
    return {}


def bench():
    L = 1.8
    mb = MeshBuilder()
    for sx in (-1, 1):   # cast frames
        x0, x1 = sorted((sx * 0.78, sx * 0.85))
        mb.box((x0, -0.26, 0), (x1, -0.2, 0.42), "DarkMetal", 0.01)
        mb.box((x0, 0.18, 0), (x1, 0.24, 0.42), "DarkMetal", 0.01)
        mb.box((x0, -0.27, 0.38), (x1, 0.26, 0.44), "DarkMetal", 0.01)
        mb.prism([(-0.27, 0.42), (-0.21, 0.42), (-0.17, 0.86), (-0.23, 0.86)], x0, x1, "DarkMetal", 0.01)
        mb.box((x0, -0.05, 0.62), (x1, 0.28, 0.67), "DarkMetal", 0.01)                # armrest
        mb.box((x0, 0.2, 0.44), (x1, 0.25, 0.65), "DarkMetal", 0.01)
    for i in range(3):   # seat slats, front (+Y) to back
        y = 0.2 - i * 0.16
        mb.box((-L / 2, y - 0.12, 0.44), (L / 2, y + 0.02, 0.49), "Wood", 0.015)
    for z in (0.58, 0.74):
        y = -0.2 - (z - 0.42) * 0.09
        mb.box((-L / 2, y - 0.05, z), (L / 2, y, z + 0.12), "Wood", 0.015)
    mb.finish("Bench")
    collider("Seat", (-L / 2, -0.28, 0), (L / 2, 0.28, 0.5))
    collider("Back", (-L / 2, -0.3, 0.5), (L / 2, -0.2, 0.88))
    return {"front": "-Z (Godot)"}


def traffic_cone():
    mb = MeshBuilder()
    mb.box((-0.19, -0.19, 0), (0.19, 0.19, 0.04), "Rubber", 0.012)
    mb.cyl((0, 0, 0.04), 0.15, 0.66, "ConeOrange", seg=12, r_top=0.03)
    mb.cyl((0, 0, 0.38), 0.093, 0.1, "LaneWhite", seg=12, r_top=0.08, matrix=Matrix.Scale(1.04, 4))
    mb.finish("TrafficCone")
    collider("Cone", (-0.19, -0.19, 0), (0.19, 0.19, 0.7))
    return {}


def foliage_crown(mb, clusters, seed):
    """A soft, lumpy crown: smooth-shaded icospheres pushed in and out by noise,
    so the silhouette reads as leaf clumps instead of facets. clusters are
    (center, radius, material, scale)."""
    for i, (c, r, mat, s) in enumerate(clusters):
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=2, radius=r)
        off = Vector((seed * 7.13 + i * 3.31, seed * 1.71 + i * 0.57, i * 5.93))
        for v in tmp.verts:
            n = v.co.normalized()
            lump = noise.noise(n * 2.1 + off) * 0.24 + noise.noise(n * 4.7 + off) * 0.08
            v.co = n * r * (1.0 + lump)
        bmesh.ops.transform(tmp, matrix=Matrix.Translation(c) @ Matrix.Diagonal((*s, 1)), verts=tmp.verts)
        for f in tmp.faces:
            f.smooth = True
        mb._merge_keep_smooth(tmp, mat, None)


def street_tree():
    mb = MeshBuilder()
    g = 0.6
    for sx in (-1, 1):   # planter curb
        mb.box((sx * g, -g - 0.08, 0), (sx * (g + 0.08), g + 0.08, 0.1), "Concrete", 0.015)
        mb.box((-g, sx * g, 0), (g, sx * (g + 0.08), 0.1), "Concrete", 0.015)
    mb.box((-g, -g, 0), (g, g, 0.03), "Soil", 0.0)
    for i in range(5):   # grate bars
        x = -g + 0.12 + i * (2 * g - 0.24) / 4
        mb.box((x - 0.03, -g, 0.03), (x + 0.03, g, 0.06), "DarkMetal", 0.0)
    mb.cyl((0, 0, 0.03), 0.13, 2.6, "Bark", seg=7, r_top=0.08)
    mb.cyl((0, 0, 2.2), 0.06, 1.1, "Bark", seg=6, r_top=0.03, matrix=Matrix.Translation((0, 0, 0)) @
           Matrix.Rotation(math.radians(25), 4, "X"))
    foliage_crown(mb, [((0, 0, 3.75), 1.5, "Foliage", (1, 1, 0.85)), ((0.95, 0.45, 3.25), 1.05, "FoliageDark", (1, 1, 0.85)),
                       ((-0.9, -0.5, 3.35), 1.1, "FoliageDark", (1, 1, 0.85)), ((-0.2, 0.75, 4.55), 0.95, "Foliage", (1, 1, 0.85)),
                       ((0.55, -0.7, 4.3), 0.85, "Foliage", (1, 1, 0.9)), ((-0.6, 0.3, 2.85), 0.8, "FoliageDark", (1, 1, 0.8))], seed=1)
    mb.finish("StreetTree")
    collider("Trunk", (-0.15, -0.15, 0), (0.15, 0.15, 2.6))
    return {}


def dumpster():
    L, D, H = 1.9, 1.1, 1.15
    mb = MeshBuilder()
    mb.tbox((0, 0, 0.12), (L - 0.08, D - 0.15), (L, D), H - 0.12, "DumpsterGreen", 0.03)
    for i in range(2):   # lids, slightly open on one side
        x0 = -L / 2 + i * L / 2
        mb.box((x0 + 0.02, -D / 2 - 0.02, H), (x0 + L / 2 - 0.02, D / 2 + 0.03, H + 0.06 + 0.04 * i), "Rubber", 0.02)
    mb.box((-L / 2 - 0.04, D / 2 - 0.02, H - 0.12), (L / 2 + 0.04, D / 2 + 0.05, H - 0.04), "DarkMetal", 0.01)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * L / 2, sx * (L / 2 + 0.08)))
        mb.box((x0, -0.3, 0.55), (x1, 0.3, 0.75), "DarkMetal", 0.01)                   # fork pockets
        for sy in (-1, 1):
            mb.cyl((sx * (L / 2 - 0.2) - 0.03, sy * (D / 2 - 0.2), 0.06), 0.06, 0.06, "Rubber", seg=8, axis="X")
            mb.box((sx * (L / 2 - 0.2) - 0.05, sy * (D / 2 - 0.2) - 0.05, 0.1),
                   (sx * (L / 2 - 0.2) + 0.05, sy * (D / 2 - 0.2) + 0.05, 0.14), "DarkMetal", 0.0)
    mb.box((-L / 2 + 0.2, D / 2 - 0.03, 0.35), (L / 2 - 0.2, D / 2 + 0.005, 0.5), "SignYellow", 0.0)   # warning band
    mb.finish("Dumpster")
    collider("Dumpster", (-L / 2 - 0.08, -D / 2 - 0.02, 0), (L / 2 + 0.08, D / 2 + 0.05, H + 0.1))
    return {"front": "-Z (Godot)"}


def newspaper_box():
    mb = MeshBuilder()
    mb.box((-0.12, -0.12, 0), (0.12, 0.12, 0.42), "DarkMetal", 0.02)                 # pedestal
    mb.box((-0.25, -0.22, 0.42), (0.25, 0.22, 1.02), "NewsBlue", 0.03)
    mb.prism([(-0.22, 1.02), (0.24, 1.02), (0.24, 1.06), (-0.22, 1.12)], -0.25, 0.25, "NewsBlue", 0.02)
    mb.box((-0.19, 0.22, 0.62), (0.19, 0.235, 0.92), "Glass", 0.0)
    mb.box((-0.2, 0.22, 0.95), (0.2, 0.24, 0.99), "Metal", 0.005)                    # handle
    mb.box((0.1, 0.22, 0.48), (0.2, 0.25, 0.58), "Metal", 0.008)                     # coin box
    mb.finish("NewspaperBox")
    collider("Box", (-0.25, -0.22, 0), (0.25, 0.25, 1.12))
    return {"front": "-Z (Godot)"}


def barrier():
    L = 2.0
    mb = MeshBuilder()
    profile = [(-0.3, 0.0), (0.3, 0.0), (0.3, 0.08), (0.17, 0.33), (0.08, 0.81), (-0.08, 0.81),
               (-0.17, 0.33), (-0.3, 0.08)]
    mb.prism(profile, -L / 2, L / 2, "Concrete", 0.03)
    for sx in (-1, 1):   # lifting slots and pin loops read as detail from above
        mb.box((sx * 0.55 - 0.12, -0.31, 0.0), (sx * 0.55 + 0.12, 0.31, 0.07), "ConcreteDark", 0.0)
    mb.box((-L / 2, -0.302, 0.2), (L / 2, -0.29, 0.28), "SignYellow", 0.0)
    mb.box((-L / 2, 0.29, 0.2), (L / 2, 0.302, 0.28), "SignYellow", 0.0)
    mb.finish("Barrier")
    collider("Barrier", (-L / 2, -0.3, 0), (L / 2, 0.3, 0.81))
    return {"length_axis": "X (Godot)"}
