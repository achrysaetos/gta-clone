"""Madison Square street furniture, park dressing and landmark crowns.

Proportions come from public reference photos and published dimensions (Met
Life Tower crown above its clock stage, New York Life's gilded pyramid, the
city's standard signal mast and subway stair railings). Crowns are built for a
square base of CROWN_BASE meters; the level scales them to the real footprint."""
import math

from mathutils import Matrix

from lib.mesh import MeshBuilder, collider
from assets.props import foliage_crown

CROWN_BASE = 24.0


def traffic_signal():
    """Corner pole with a mast arm over the street toward +Y (Godot -Z) and a
    pedestrian head facing +X."""
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), 0.22, 0.25, "ConcreteDark", seg=8, smooth=False)
    mb.cyl((0, 0, 0.25), 0.12, 5.6, "DarkMetal", seg=8, r_top=0.09)
    mb.box((-0.05, 0.0, 5.3), (0.05, 4.2, 5.42), "DarkMetal", 0.01)
    for y in (2.4, 4.0):
        mb.box((-0.17, y - 0.15, 4.1), (0.17, y + 0.15, 5.3), "Trim", 0.02)
        for i, lens in enumerate(("AccentRed", "SignYellow", "GoodsGreen")):
            mb.cyl((0, y + 0.15, 5.05 - i * 0.37), 0.11, 0.04, lens, seg=10, axis="Y")
    mb.box((0.1, -0.15, 2.5), (0.42, 0.15, 2.95), "Trim", 0.02)
    mb.box((0.42, -0.11, 2.55), (0.44, 0.11, 2.9), "ConeOrange", 0.0)
    mb.box((-0.3, -0.03, 3.3), (0.3, 0.03, 3.6), "GoodsGreen", 0.0)            # street name blade
    mb.finish("TrafficSignal")
    collider("Pole", (-0.22, -0.22, 0), (0.22, 0.22, 3.0))
    return {"arm_toward": "-Z (Godot)", "arm_length": 4.2}


def subway_entrance():
    """Open stair with green railings on three sides; the open end (+Y, Godot
    -Z) is the way down. Two lamp globes flank it."""
    w, d = 1.9, 5.2
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0.0), (w / 2, d / 2, 0.02), "Trim", 0.0)
    for i in range(9):
        y = d / 2 - 0.35 - i * 0.55
        mb.box((-w / 2 + 0.1, y - 0.04, 0.02), (w / 2 - 0.1, y + 0.04, 0.035), "ConcreteDark", 0.0)
    rail = "BinGreen"
    for sx in (-1, 1):
        x = sx * (w / 2 + 0.05)
        mb.box((x - 0.04, -d / 2, 0.98), (x + 0.04, d / 2, 1.06), rail, 0.01)
        mb.box((x - 0.05, -d / 2, 0.0), (x + 0.05, d / 2, 0.12), "Concrete", 0.01)
        for k in range(12):
            y = -d / 2 + k * d / 11
            mb.box((x - 0.02, y - 0.02, 0.12), (x + 0.02, y + 0.02, 0.98), rail, 0.0)
        mb.cyl((x, d / 2, 0.0), 0.07, 2.4, rail, seg=8)
        mb.sphere((x, d / 2, 2.55), 0.2, "LampGlow", subdiv=1)
    mb.box((-w / 2, -d / 2 - 0.05, 0.98), (w / 2, -d / 2 + 0.03, 1.06), rail, 0.01)
    for k in range(6):
        x = -w / 2 + k * w / 5
        mb.box((x - 0.02, -d / 2 - 0.04, 0.0), (x + 0.02, -d / 2 + 0.02, 0.98), rail, 0.0)
    mb.box((-0.5, d / 2 - 0.05, 2.0), (0.5, d / 2 + 0.02, 2.35), "GoodsGreen", 0.0)   # station sign
    mb.box((-w / 2 - 0.05, d / 2 - 0.05, 2.0), (w / 2 + 0.05, d / 2 - 0.0, 2.05), rail, 0.0)
    mb.finish("SubwayEntrance")
    collider("Rails", (-w / 2 - 0.1, -d / 2 - 0.05, 0), (w / 2 + 0.1, d / 2, 1.1))
    return {"open_end": "-Z (Godot)", "size": [w, d]}


def bus_shelter():
    L, D, H = 4.2, 1.5, 2.6
    mb = MeshBuilder()
    mb.box((-L / 2, -D / 2, H - 0.12), (L / 2, D / 2 + 0.2, H), "DarkMetal", 0.02)
    for x in (-L / 2, L / 2):
        for y in (-D / 2, D / 2):
            mb.box((x - 0.05, y - 0.05, 0), (x + 0.05, y + 0.05, H - 0.1), "DarkMetal", 0.0)
    mb.box((-L / 2, -D / 2 - 0.02, 0.15), (L / 2, -D / 2 + 0.02, H - 0.2), "Glass", 0.0)
    mb.box((-L / 2 - 0.02, -D / 2, 0.15), (-L / 2 + 0.02, D / 2 - 0.3, H - 0.2), "Glass", 0.0)
    mb.box((L / 2 - 0.08, -D / 2, 0.15), (L / 2 + 0.08, D / 2 - 0.3, H - 0.2), "GoodsWhite", 0.0)   # ad panel
    mb.box((-L / 2 + 0.3, -D / 2 + 0.05, 0.45), (0.6, -D / 2 + 0.45, 0.52), "Metal", 0.01)          # bench
    mb.box((-0.1, D / 2 + 0.1, H), (0.1, D / 2 + 0.2, H + 0.6), "DarkMetal", 0.0)
    mb.box((-0.3, D / 2 + 0.12, H + 0.25), (0.3, D / 2 + 0.18, H + 0.6), "GoodsBlue", 0.0)        # route sign
    mb.finish("BusShelter")
    collider("Back", (-L / 2, -D / 2 - 0.05, 0), (L / 2, -D / 2 + 0.05, H))
    return {"open_side": "-Z (Godot)"}


def bike_rack():
    mb = MeshBuilder()
    for i in range(5):
        x = -1.6 + i * 0.8
        for y in (-0.35, 0.35):
            mb.cyl((x, y, 0), 0.03, 0.82, "Metal", seg=6)
        mb.cyl((x, -0.35, 0.82), 0.03, 0.7, "Metal", seg=6, axis="Y")
    mb.finish("BikeRack")
    return {}


def newsstand():
    L, D, H = 3.0, 1.7, 2.5
    mb = MeshBuilder()
    mb.box((-L / 2, -D / 2, 0), (L / 2, D / 2, H), "DumpsterGreen", 0.03)
    mb.box((-L / 2 - 0.1, D / 2, H - 0.1), (L / 2 + 0.1, D / 2 + 0.7, H), "DumpsterGreen", 0.02)
    mb.box((-L / 2 + 0.2, D / 2 - 0.02, 0.9), (L / 2 - 0.2, D / 2 + 0.02, 2.1), "Trim", 0.0)
    for i, c in enumerate(("GoodsBlue", "AccentRed", "SignYellow", "GoodsWhite", "GoodsGreen", "AccentRed")):
        x = -L / 2 + 0.3 + i * 0.42
        mb.box((x, D / 2, 1.0 + (i % 2) * 0.5), (x + 0.36, D / 2 + 0.06, 1.4 + (i % 2) * 0.5), c, 0.0)
    mb.box((-L / 2 + 0.2, D / 2 - 0.05, 2.15), (L / 2 - 0.2, D / 2 + 0.03, 2.38), "SignYellow", 0.0)
    mb.finish("Newsstand")
    collider("Stand", (-L / 2, -D / 2, 0), (L / 2, D / 2, H))
    return {"front": "-Z (Godot)"}


def _pedestal(mb, w, h):
    mb.box((-w / 2 - 0.2, -w / 2 - 0.2, 0), (w / 2 + 0.2, w / 2 + 0.2, 0.3), "ConcreteDark", 0.02)
    mb.box((-w / 2, -w / 2, 0.3), (w / 2, w / 2, h - 0.2), "ConcreteDark", 0.03)
    mb.box((-w / 2 - 0.1, -w / 2 - 0.1, h - 0.2), (w / 2 + 0.1, w / 2 + 0.1, h), "ConcreteDark", 0.02)


def statue_standing():
    """A standing admiral in bronze on a granite pedestal, facing +Y (Godot -Z)."""
    mb = MeshBuilder()
    h = 2.6
    _pedestal(mb, 1.6, h)
    bronze = "PaintedMetal"
    mb.tbox((0, 0, h), (0.7, 0.45), (0.5, 0.35), 1.15, bronze, 0.05)                 # coat
    mb.tbox((0, 0, h + 1.15), (0.5, 0.35), (0.62, 0.38), 0.7, bronze, 0.05)          # chest
    mb.sphere((0, 0.02, h + 2.05), 0.16, bronze, subdiv=1)
    mb.cyl((0, 0, h + 2.17), 0.2, 0.06, bronze, seg=8)                               # cap brim
    mb.tbox((0.38, 0.05, h + 1.05), (0.14, 0.14), (0.12, 0.12), 0.75, bronze, 0.02)
    mb.box((-0.5, 0.0, h + 1.2), (-0.36, 0.5, h + 1.34), bronze, 0.02)               # arm with glass
    mb.finish("StatueStanding")
    collider("Pedestal", (-1.0, -1.0, 0), (1.0, 1.0, h))
    return {"front": "-Z (Godot)"}


def statue_seated():
    """A statesman seated in a chair on a granite pedestal, facing +Y (Godot -Z)."""
    mb = MeshBuilder()
    h = 2.4
    _pedestal(mb, 1.8, h)
    bronze = "PaintedMetal"
    mb.box((-0.55, -0.55, h), (0.55, 0.35, h + 0.65), bronze, 0.05)                 # chair
    mb.box((-0.55, -0.6, h + 0.65), (0.55, -0.4, h + 1.7), bronze, 0.05)            # backrest
    mb.box((-0.36, -0.35, h + 0.65), (0.36, 0.45, h + 0.95), bronze, 0.05)          # lap
    mb.box((-0.3, 0.3, h), (0.3, 0.5, h + 0.95), bronze, 0.03)                      # shins
    mb.tbox((0, -0.2, h + 0.9), (0.62, 0.4), (0.5, 0.32), 0.75, bronze, 0.05)        # torso
    mb.sphere((0, -0.15, h + 1.82), 0.16, bronze, subdiv=1)
    mb.finish("StatueSeated")
    collider("Pedestal", (-1.1, -1.1, 0), (1.1, 1.1, h))
    return {"front": "-Z (Godot)"}


def water_tower():
    """Rooftop timber tank on a steel stand; origin on the roof under its center."""
    r, legs = 2.0, 2.6
    mb = MeshBuilder()
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.box((sx * 1.3 - 0.08, sy * 1.3 - 0.08, 0), (sx * 1.3 + 0.08, sy * 1.3 + 0.08, legs), "DarkMetal", 0.0)
    mb.box((-1.5, -1.5, legs - 0.15), (1.5, 1.5, legs), "DarkMetal", 0.0)
    mb.cyl((0, 0, legs), r, 4.2, "Wood", seg=14)
    for z in (legs + 0.6, legs + 1.9, legs + 3.2):
        mb.cyl((0, 0, z), r + 0.04, 0.08, "DarkMetal", seg=14, smooth=False)
    mb.cyl((0, 0, legs + 4.2), r + 0.12, 1.5, "Bark", seg=14, r_top=0.15, smooth=False)
    mb.finish("WaterTower")
    return {"height": legs + 5.7}


def street_tree_lo():
    """Low-detail street tree for distant blocks: same outline and colors as
    street_tree at about a tenth of the triangles."""
    mb = MeshBuilder()
    mb.box((-0.6, -0.6, 0), (0.6, 0.6, 0.03), "Soil", 0.0)
    mb.cyl((0, 0, 0.03), 0.13, 2.8, "Bark", seg=5, r_top=0.08, smooth=False)
    for c, rad, mat in (((0, 0, 3.75), 1.6, "Foliage"), ((0.9, 0.4, 3.3), 1.1, "FoliageDark"),
                        ((-0.8, -0.5, 3.4), 1.15, "FoliageDark"), ((-0.1, 0.6, 4.5), 1.0, "Foliage")):
        mb.sphere(c, rad, mat, subdiv=1, scale=(1, 1, 0.85))
    mb.finish("StreetTreeLo")
    return {}


def metlife_crown():
    """Met Life Tower above its main cornice: loggia stage, white pyramid, gilded
    lantern. Base CROWN_BASE square at z 0."""
    b = CROWN_BASE / 2
    mb = MeshBuilder()
    mb.box((-b - 0.6, -b - 0.6, 0), (b + 0.6, b + 0.6, 1.0), "Plaster", 0.05)
    mb.box((-b + 0.8, -b + 0.8, 1.0), (b - 0.8, b - 0.8, 7.0), "WindowDark", 0.0)
    for k in range(7):
        t = -b + 0.8 + k * (2 * b - 1.6) / 6
        for (x0, y0, x1, y1) in ((t - 0.5, -b, t + 0.5, -b + 1.0), (t - 0.5, b - 1.0, t + 0.5, b),
                                 (-b, t - 0.5, -b + 1.0, t + 0.5), (b - 1.0, t - 0.5, b, t + 0.5)):
            mb.box((x0, y0, 1.0), (x1, y1, 7.0), "Plaster", 0.03)                        # loggia columns
    mb.box((-b - 0.4, -b - 0.4, 7.0), (b + 0.4, b + 0.4, 8.0), "Plaster", 0.05)
    mb.tbox((0, 0, 8.0), (2 * b - 1.0, 2 * b - 1.0), (2.6, 2.6), 15.0, "Plaster", 0.05)
    mb.box((-1.6, -1.6, 23.0), (1.6, 1.6, 25.5), "Gold", 0.03)
    mb.cyl((0, 0, 25.5), 1.2, 2.5, "Gold", seg=8, r_top=0.2)
    mb.cyl((0, 0, 28.0), 0.08, 2.5, "Gold", seg=6)
    mb.finish("MetlifeCrown")
    return {"base": CROWN_BASE, "height": 30.5}


def nylife_crown():
    """New York Life Building's gilded pyramid on its square top stage."""
    b = CROWN_BASE / 2
    mb = MeshBuilder()
    mb.box((-b, -b, 0), (b, b, 6.0), "Concrete", 0.05)
    for k in range(6):
        t = -b + 2.0 + k * (2 * b - 4.0) / 5
        for (x0, y0, x1, y1) in ((t - 0.7, -b - 0.05, t + 0.7, -b + 0.1), (t - 0.7, b - 0.1, t + 0.7, b + 0.05),
                                 (-b - 0.05, t - 0.7, -b + 0.1, t + 0.7), (b - 0.1, t - 0.7, b + 0.05, t + 0.7)):
            mb.box((x0, y0, 1.2), (x1, y1, 5.0), "WindowDark", 0.0)
    mb.box((-b - 0.5, -b - 0.5, 6.0), (b + 0.5, b + 0.5, 6.8), "Concrete", 0.05)
    mb.tbox((0, 0, 6.8), (2 * b - 1.0, 2 * b - 1.0), (2.0, 2.0), 17.0, "Gold", 0.05)
    mb.box((-1.3, -1.3, 23.8), (1.3, 1.3, 26.6), "Gold", 0.03)
    mb.cyl((0, 0, 26.6), 0.9, 2.2, "Gold", seg=8, r_top=0.1)
    mb.finish("NylifeCrown")
    return {"base": CROWN_BASE, "height": 28.8}
