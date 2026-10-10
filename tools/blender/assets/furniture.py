"""Furnishings for the diner, laundromat and apartment lobby, plus park and
alley dressing. Fronts face Blender +Y (Godot -Z): the side you sit on, load
or walk up to."""
import math

from mathutils import Matrix

from lib.mesh import MeshBuilder, collider
from assets.props import foliage_crown


def booth():
    w, d, h, seat = 1.4, 0.6, 1.1, 0.46
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, 0.36), "Trim", 0.01)
    mb.box((-w / 2, -d / 2 + 0.08, 0.36), (w / 2, d / 2, seat), "AccentRed", 0.04)
    mb.box((-w / 2, -d / 2, 0.36), (w / 2, -d / 2 + 0.14, h), "AccentRed", 0.04)
    mb.box((-w / 2, -d / 2 - 0.02, h - 0.06), (w / 2, -d / 2 + 0.16, h), "Metal", 0.01)
    for i in range(3):
        x = -w / 2 + (i + 0.5) * w / 3
        mb.box((x - 0.012, -d / 2 + 0.12, 0.5), (x + 0.012, -d / 2 + 0.15, h - 0.1), "BrickDark", 0.0)
    mb.finish("Booth")
    # Only the backrest collides: a sitter is placed over the seat and must be
    # able to stand up and walk off without starting inside a collider.
    collider("Back", (-w / 2, -d / 2, 0), (w / 2, -d / 2 + 0.14, h))
    return {"seat_height": seat, "front": "-Z (Godot)"}


def diner_table():
    w, d, h = 1.1, 0.7, 0.76
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), 0.28, 0.04, "Metal", seg=12)
    mb.cyl((0, 0, 0.04), 0.05, h - 0.08, "Metal", seg=8)
    mb.box((-w / 2, -d / 2, h - 0.05), (w / 2, d / 2, h), "GoodsWhite", 0.01)
    mb.box((-w / 2 - 0.01, -d / 2 - 0.01, h - 0.06), (w / 2 + 0.01, d / 2 + 0.01, h - 0.03), "Metal", 0.0)
    mb.box((-0.06, -0.04, h), (0.06, 0.04, h + 0.1), "Metal", 0.005)                # napkins
    mb.cyl((0.14, 0.0, h), 0.03, 0.16, "AccentRed", seg=8)                         # ketchup
    mb.cyl((0.22, 0.0, h), 0.03, 0.16, "SignYellow", seg=8)                        # mustard
    mb.box((-0.38, -0.2, h), (-0.12, 0.05, h + 0.012), "GoodsWhite", 0.0)          # plate
    mb.finish("DinerTable")
    # No collider: diners stand up from booth seats beside it and must walk out.
    return {}


def stool():
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), 0.2, 0.03, "Metal", seg=10)
    mb.cyl((0, 0, 0.03), 0.04, 0.66, "Metal", seg=8)
    mb.cyl((0, 0, 0.3), 0.16, 0.025, "Metal", seg=10)                              # foot ring
    mb.cyl((0, 0, 0.69), 0.2, 0.09, "AccentRed", seg=12, bevel=0.02)
    mb.finish("Stool")
    collider("Stool", (-0.18, -0.18, 0), (0.18, 0.18, 0.78))
    return {}


def washer():
    w, d, h = 0.7, 0.7, 0.92
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, h), "Appliance", 0.03)
    mb.box((-w / 2 + 0.03, d / 2 - 0.02, h - 0.17), (w / 2 - 0.03, d / 2 + 0.01, h - 0.03), "PaintedMetal", 0.01)
    mb.box((0.12, d / 2, h - 0.13), (0.26, d / 2 + 0.02, h - 0.07), "GoodsGreen", 0.0)     # display
    mb.box((-0.26, d / 2, h - 0.13), (-0.2, d / 2 + 0.03, h - 0.07), "Metal", 0.0)        # coin slot
    mb.cyl((0, d / 2 - 0.02, 0.4), 0.24, 0.05, "Metal", seg=16, axis="Y")
    mb.cyl((0, d / 2 + 0.02, 0.4), 0.18, 0.02, "WindowDark", seg=16, axis="Y")
    mb.cyl((-0.02, d / 2 + 0.035, 0.36), 0.12, 0.01, "GoodsWhite", seg=10, axis="Y")     # laundry behind the glass
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, 0.05), "Trim", 0.0)
    mb.finish("Washer")
    collider("Washer", (-w / 2, -d / 2, 0), (w / 2, d / 2, h))
    return {}


def bed():
    w, d = 1.5, 2.1
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, 0.3), "Wood", 0.02)
    mb.box((-w / 2 + 0.04, -d / 2 + 0.04, 0.3), (w / 2 - 0.04, d / 2 - 0.04, 0.5), "GoodsWhite", 0.05)
    mb.box((-w / 2 + 0.02, -d / 2 + 0.02, 0.36), (w / 2 - 0.02, d / 2 * 0.35, 0.54), "GoodsBlue", 0.05)  # blanket
    mb.box((-w / 2, d / 2 - 0.08, 0), (w / 2, d / 2, 1.0), "Wood", 0.03)                               # headboard
    for sx in (-1, 1):
        mb.box((sx * 0.36 - 0.28, d / 2 - 0.5, 0.5), (sx * 0.36 + 0.28, d / 2 - 0.12, 0.64), "MedWhite", 0.06)
    mb.finish("Bed")
    collider("Bed", (-w / 2, -d / 2, 0), (w / 2, d / 2, 0.55))
    return {"head": "-Z (Godot)"}


def sofa():
    w, d, h = 2.0, 0.85, 0.85
    mb = MeshBuilder()
    mb.box((-w / 2 + 0.18, -d / 2 + 0.2, 0.08), (w / 2 - 0.18, d / 2, 0.45), "Teal", 0.06)
    mb.box((-w / 2, -d / 2, 0.08), (w / 2, -d / 2 + 0.22, h), "Teal", 0.06)
    for sx in (-1, 1):
        mb.box((sx * (w / 2 - 0.18), -d / 2, 0.08), (sx * w / 2, d / 2, 0.62), "Teal", 0.06)
        mb.box((sx * (w / 2 - 0.08) - 0.03, -d / 2 + 0.05, 0), (sx * (w / 2 - 0.08) + 0.03, -d / 2 + 0.11, 0.08), "Trim", 0.0)
        mb.box((sx * (w / 2 - 0.08) - 0.03, d / 2 - 0.11, 0), (sx * (w / 2 - 0.08) + 0.03, d / 2 - 0.05, 0.08), "Trim", 0.0)
    for sx in (-1, 1):
        mb.box((sx * 0.41 - 0.4, -d / 2 + 0.24, 0.45), (sx * 0.41 + 0.4, d / 2 - 0.02, 0.55), "Teal", 0.05)
    mb.finish("Sofa")
    collider("Back", (-w / 2, -d / 2, 0), (w / 2, -d / 2 + 0.22, h))   # backrest only, like the booth
    return {}


def planter():
    w, d, h = 1.6, 0.6, 0.45
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, h), "ConcreteDark", 0.03)
    mb.box((-w / 2 + 0.06, -d / 2 + 0.06, h - 0.02), (w / 2 - 0.06, d / 2 - 0.06, h + 0.005), "Soil", 0.0)
    for i, (x, r) in enumerate(((-0.52, 0.3), (-0.12, 0.36), (0.3, 0.32), (0.6, 0.24))):
        mb.sphere((x, 0.02 * (-1) ** i, h + r * 0.55), r, "FoliageDark" if i % 2 else "Foliage", subdiv=1, scale=(1, 0.85, 0.9))
    mb.finish("Planter")
    collider("Planter", (-w / 2, -d / 2, 0), (w / 2, d / 2, h))
    return {}


def hedge():
    w, d, h = 2.0, 0.8, 1.0
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, h * 0.8), "FoliageDark", 0.12)
    for i in range(4):
        x = -w / 2 + 0.25 + i * (w - 0.5) / 3
        mb.sphere((x, 0, h * 0.78), 0.34, "Foliage" if i % 2 else "FoliageDark", subdiv=1, scale=(1.1, 1.0, 0.65))
    mb.finish("Hedge")
    collider("Hedge", (-w / 2, -d / 2, 0), (w / 2, d / 2, h))
    return {}


def fountain():
    r = 2.2
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), r, 0.55, "Concrete", seg=20, bevel=0.03)
    mb.cyl((0, 0, 0.55), r - 0.04, 0.05, "Plaster", seg=20)
    mb.cyl((0, 0, 0.3), r - 0.25, 0.3, "GoodsBlue", seg=20)                        # water
    mb.cyl((0, 0, 0.3), 0.32, 1.2, "Concrete", seg=10, r_top=0.22)
    mb.cyl((0, 0, 1.45), 0.85, 0.18, "Concrete", seg=14, r_top=1.0)
    mb.cyl((0, 0, 1.58), 0.82, 0.04, "GoodsBlue", seg=14)
    mb.cyl((0, 0, 1.6), 0.1, 0.5, "Concrete", seg=8, r_top=0.06)
    mb.sphere((0, 0, 2.15), 0.13, "Concrete", subdiv=1)
    mb.finish("Fountain")
    s = r * 0.85
    collider("Fountain", (-s, -s, 0), (s, s, 0.6))
    return {"radius": r}


def picnic_table():
    w, d = 1.8, 1.6
    mb = MeshBuilder()
    mb.box((-w / 2, -0.38, 0.72), (w / 2, 0.38, 0.77), "Wood", 0.01)
    for sy in (-1, 1):
        mb.box((-w / 2, sy * 0.62 - 0.16, 0.42), (w / 2, sy * 0.62 + 0.16, 0.46), "Wood", 0.01)
        for sx in (-1, 1):
            mb.prism([(sy * 0.75, 0.0), (sy * 0.69, 0.0), (sy * 0.02, 0.74), (sy * 0.08, 0.74)],
                     sx * 0.7 - 0.04, sx * 0.7 + 0.04, "Wood", 0.0)
    mb.finish("PicnicTable")
    collider("PicnicTable", (-w / 2, -d / 2, 0), (w / 2, d / 2, 0.77))
    return {}


def mailboxes():
    w, d, h = 1.2, 0.4, 1.6
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, h), "PaintedMetal", 0.02)
    for row in range(4):
        for col in range(3):
            x = -w / 2 + 0.08 + col * 0.36
            z = 0.4 + row * 0.28
            mb.box((x, d / 2, z), (x + 0.32, d / 2 + 0.02, z + 0.24), "Metal", 0.005)
            mb.box((x + 0.24, d / 2 + 0.02, z + 0.1), (x + 0.28, d / 2 + 0.035, z + 0.14), "Gold", 0.0)
    mb.finish("Mailboxes")
    collider("Mailboxes", (-w / 2, -d / 2, 0), (w / 2, d / 2, h))
    return {}


def crates():
    w, d = 1.2, 1.0
    mb = MeshBuilder()
    for x in (-0.5, -0.1, 0.3):
        mb.box((x, -d / 2, 0), (x + 0.2, d / 2, 0.12), "Wood", 0.01)
    mb.box((-w / 2, -d / 2, 0.12), (w / 2, d / 2, 0.16), "Wood", 0.005)
    boxes = (((-0.58, -0.48), (0.02, 0.0), 0.5), ((0.04, -0.46), (0.58, 0.04), 0.42),
             ((-0.55, 0.04), (0.0, 0.48), 0.38), ((0.06, 0.08), (0.56, 0.46), 0.5),
             ((-0.45, -0.4), (0.0, 0.0), 0.36))
    z = {0: 0.16, 1: 0.16, 2: 0.16, 3: 0.16, 4: 0.66}
    for i, ((x0, y0), (x1, y1), bh) in enumerate(boxes):
        mb.box((x0, y0, z[i]), (x1, y1, z[i] + bh), "Cardboard", 0.015)
        mb.box((x0 + 0.02, (y0 + y1) / 2 - 0.03, z[i] + bh), (x1 - 0.02, (y0 + y1) / 2 + 0.03, z[i] + bh + 0.004), "PaperBand", 0.0)
    mb.finish("Crates")
    collider("Crates", (-w / 2, -d / 2, 0), (w / 2, d / 2, 1.02))
    return {}


def back_door():
    """A service door set into a wall: frame, steel leaf, a step and a caged light.
    Visual only; the wall behind it stays solid."""
    mb = MeshBuilder()
    mb.box((-0.65, -0.06, 0), (0.65, 0.04, 2.45), "Trim", 0.01)
    mb.box((-0.55, 0.04, 0.02), (0.55, 0.08, 2.32), "PaintedMetal", 0.01)
    mb.box((0.36, 0.08, 1.0), (0.46, 0.13, 1.06), "Metal", 0.005)
    mb.box((-0.8, -0.06, 0), (0.8, 0.5, 0.16), "ConcreteDark", 0.01)
    mb.box((-0.1, 0.04, 2.6), (0.1, 0.2, 2.78), "DarkMetal", 0.01)
    mb.box((-0.06, 0.12, 2.62), (0.06, 0.22, 2.74), "SignYellow", 0.0)
    mb.finish("BackDoor")
    return {"wall_plane": "z=0.06 behind the origin (Godot)"}


def fire_escape():
    """Three landings with rails and stairs, bolted to a wall at the origin and
    projecting toward the front. Starts above head height, so no collision."""
    w, d = 3.2, 1.2
    mb = MeshBuilder()
    floors = (3.2, 6.2, 9.2)
    for i, z in enumerate(floors):
        mb.box((-w / 2, 0, z - 0.06), (w / 2, d, z), "DarkMetal", 0.0)
        for x in (-w / 2, w / 2 - 0.04):
            mb.box((x, 0, z), (x + 0.04, d, z + 0.95), "DarkMetal", 0.0)
        mb.box((-w / 2, d - 0.04, z + 0.9), (w / 2, d, z + 0.95), "DarkMetal", 0.0)
        mb.box((-w / 2, d - 0.04, z + 0.45), (w / 2, d, z + 0.48), "DarkMetal", 0.0)
        for k in range(9):
            x = -w / 2 + 0.2 + k * (w - 0.4) / 8
            mb.box((x, d - 0.03, z), (x + 0.025, d - 0.005, z + 0.9), "DarkMetal", 0.0)
        if i + 1 < len(floors):
            rise, span = floors[i + 1] - z, w - 1.0
            tilt = Matrix.Translation((-w / 2 + 0.4, 0.1, z)) @ Matrix.Rotation(-math.atan2(rise, span), 4, "Y")
            mb.box((0, 0, -0.04), (math.hypot(rise, span), 0.45, 0.0), "DarkMetal", 0.0, matrix=tilt)
    mb.box((w / 2 - 0.5, d - 0.4, 0.9), (w / 2 - 0.46, d - 0.36, floors[0]), "DarkMetal", 0.0)    # drop ladder
    mb.box((w / 2 - 0.1, d - 0.4, 0.9), (w / 2 - 0.06, d - 0.36, floors[0]), "DarkMetal", 0.0)
    for k in range(8):
        z = 1.0 + k * 0.28
        mb.box((w / 2 - 0.5, d - 0.4, z), (w / 2 - 0.06, d - 0.36, z + 0.03), "DarkMetal", 0.0)
    mb.finish("FireEscape")
    return {"depth": d, "landings": list(floors)}


def park_tree():
    """A broad park tree on grass: no curb or grate, a wider and lower crown
    than the street tree."""
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), 0.2, 2.4, "Bark", seg=7, r_top=0.12)
    mb.cyl((0, 0, 0), 0.45, 0.06, "Soil", seg=10)
    for ang, length in ((20, 1.3), (150, 1.1), (260, 1.2)):
        a = math.radians(ang)
        tilt = Matrix.Translation((0, 0, 1.9)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.radians(40), 4, "X")
        mb.cyl((0, 0, 0), 0.08, length, "Bark", seg=6, r_top=0.04, matrix=tilt)
    foliage_crown(mb, [((0, 0, 3.6), 1.9, "Foliage", (1, 1, 0.75)), ((1.3, 0.6, 3.1), 1.3, "FoliageDark", (1, 1, 0.75)),
                       ((-1.2, -0.7, 3.2), 1.4, "FoliageDark", (1, 1, 0.75)), ((-0.5, 1.2, 3.9), 1.15, "Foliage", (1, 1, 0.8)),
                       ((0.8, -1.1, 3.8), 1.05, "Foliage", (1, 1, 0.8)), ((0.2, 0.1, 4.6), 1.1, "Foliage", (1, 1, 0.8)),
                       ((-1.6, 0.6, 3.0), 0.9, "FoliageDark", (1, 1, 0.75))], seed=2)
    mb.finish("ParkTree")
    collider("Trunk", (-0.2, -0.2, 0), (0.2, 0.2, 2.4))
    return {}
