"""Shop furniture and pickups. Fronts face Blender +Y (Godot -Z)."""
import random

from lib.mesh import MeshBuilder, collider

GOODS = ("AccentRed", "GoodsBlue", "GoodsGreen", "GoodsWhite", "SignYellow")


def shelf():
    w, d, h = 2.0, 0.5, 1.6
    rng = random.Random(11)
    mb = MeshBuilder()
    for sx in (-1, 1):
        mb.box((sx * w / 2, -d / 2, 0), (sx * (w / 2 - 0.05), d / 2, h), "PaintedMetal", 0.015)
    mb.box((-w / 2 + 0.05, -d / 2, 0.1), (w / 2 - 0.05, -d / 2 + 0.03, h - 0.02), "PaintedMetal", 0.0)
    mb.box((-w / 2 + 0.05, -d / 2, 0), (w / 2 - 0.05, d / 2 - 0.02, 0.1), "Trim", 0.01)   # kick plate
    levels = (0.1, 0.62, 1.12)
    for z in levels:
        mb.box((-w / 2 + 0.05, -d / 2 + 0.03, z), (w / 2 - 0.05, d / 2, z + 0.03), "PaintedMetal", 0.008)
        mb.box((-w / 2 + 0.05, d / 2 - 0.01, z - 0.04), (w / 2 - 0.05, d / 2 + 0.01, z + 0.04),
               "SignYellow", 0.0)                                                     # price strip
        x = -w / 2 + 0.1
        while True:
            bw = rng.uniform(0.14, 0.3)
            if x + bw > w / 2 - 0.08:
                break
            bh = rng.uniform(0.18, 0.38)
            bd = rng.uniform(0.25, 0.4)
            mat = rng.choice(GOODS)
            mb.box((x, d / 2 - 0.05 - bd, z + 0.03), (x + bw, d / 2 - 0.05, z + 0.03 + bh), mat, 0.012)
            x += bw + rng.uniform(0.01, 0.04)
    mb.box((-w / 2, -d / 2, h - 0.03), (w / 2, d / 2, h), "PaintedMetal", 0.01)
    mb.finish("Shelf")
    collider("Shelf", (-w / 2, -d / 2, 0), (w / 2, d / 2, h))
    return {"size": [w, h, d], "front": "-Z (Godot)"}


def counter():
    w, d, h = 2.4, 0.7, 1.0
    mb = MeshBuilder()
    mb.box((-w / 2 + 0.03, -d / 2 + 0.03, 0), (w / 2 - 0.03, d / 2 - 0.03, h - 0.05), "Wood", 0.02)
    mb.box((-w / 2 + 0.03, d / 2 - 0.05, 0.12), (w / 2 - 0.03, d / 2 - 0.01, h - 0.12), "Teal", 0.01)
    mb.box((-w / 2 + 0.03, d / 2 - 0.05, 0), (w / 2 - 0.03, d / 2 - 0.01, 0.1), "Trim", 0.01)
    mb.box((-w / 2, -d / 2, h - 0.05), (w / 2, d / 2, h), "ConcreteDark", 0.015)
    mb.box((-1.0, -0.2, h), (-0.4, 0.25, h + 0.02), "Trim", 0.005)                   # mat
    mb.finish("Counter")
    reg = MeshBuilder()
    rx, ry, rz = 0.55, -0.05, h
    reg.box((rx - 0.2, ry - 0.2, rz), (rx + 0.2, ry + 0.2, rz + 0.1), "Trim", 0.015)   # drawer
    reg.tbox((rx, ry + 0.02, rz + 0.1), (0.36, 0.26), (0.32, 0.18), 0.07, "Appliance", 0.015)
    reg.box((rx - 0.13, ry - 0.2, rz + 0.17), (rx + 0.13, ry - 0.17, rz + 0.33), "Trim", 0.01)  # screen
    reg.box((rx - 0.1, ry - 0.2, rz + 0.19), (rx + 0.1, ry - 0.21, rz + 0.31), "GoodsGreen", 0.0)
    reg.finish("Register")
    collider("Counter", (-w / 2, -d / 2, 0), (w / 2, d / 2, h))
    return {"size": [w, h, d], "customer_side": "-Z (Godot)", "register_screen_faces": "+Z (Godot, cashier)"}


def fridge():
    w, d, h = 1.2, 0.8, 2.0
    rng = random.Random(5)
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2 - 0.06, h), "Appliance", 0.03)
    mb.box((-w / 2, d / 2 - 0.08, h - 0.3), (w / 2, d / 2 + 0.01, h), "AccentRed", 0.02)   # header
    mb.box((-w / 2, d / 2 - 0.08, 0), (w / 2, d / 2, 0.15), "Trim", 0.01)                # base grille
    for sx in (-1, 0, 1):   # door frames
        mb.box((sx * (w / 2 - 0.03) - 0.03, d / 2 - 0.08, 0.15), (sx * (w / 2 - 0.03) + 0.03, d / 2, h - 0.3),
               "Metal", 0.0)
    mb.box((-w / 2, d / 2 - 0.08, 0.15), (w / 2, d / 2, 0.2), "Metal", 0.0)
    for sx in (-1, 1):
        mb.box((sx * 0.08 - 0.015, d / 2, 0.8), (sx * 0.08 + 0.015, d / 2 + 0.04, 1.3), "Metal", 0.005)
    # drinks inside, visible once Godot makes the glass transparent
    for row in range(4):
        z = 0.25 + row * 0.38
        mb.box((-w / 2 + 0.05, -d / 2 + 0.05, z - 0.02), (w / 2 - 0.05, d / 2 - 0.12, z), "Metal", 0.0)
        x = -w / 2 + 0.08
        while x < w / 2 - 0.15:
            mb.box((x, d / 2 - 0.3, z), (x + 0.08, d / 2 - 0.14, z + 0.2), rng.choice(GOODS[:4]), 0.0)
            x += 0.1
    mb.finish("Fridge")
    gl = MeshBuilder()
    gl.box((-w / 2 + 0.03, d / 2 - 0.05, 0.2), (w / 2 - 0.03, d / 2 - 0.03, h - 0.3), "Glass", 0.0)
    gl.finish("FridgeGlass")
    collider("Fridge", (-w / 2, -d / 2, 0), (w / 2, d / 2, h))
    return {"size": [w, h, d], "front": "-Z (Godot)"}


# ---- pickups: ~1.3x real size so they read at game zoom ------------------

def soda_can():
    r, h = 0.043, 0.16
    mb = MeshBuilder()
    mb.cyl((0, 0, 0), r * 0.85, 0.01, "Metal", seg=12)
    mb.cyl((0, 0, 0.01), r, h - 0.025, "AccentRed", seg=12)
    mb.cyl((0, 0, 0.055), r * 1.005, 0.035, "GoodsWhite", seg=12)
    mb.cyl((0, 0, h - 0.015), r, 0.015, "Metal", seg=12, r_top=r * 0.8)
    mb.finish("SodaCan")
    return {"real_scale": 1.3}


def chips_bag():
    w, d, h = 0.28, 0.09, 0.38
    mb = MeshBuilder()
    mb.tbox((0, 0, 0.03), (w, d * 0.6), (w, d), h * 0.5 - 0.03, "SignYellow", 0.02)
    mb.tbox((0, 0, h * 0.5), (w, d), (w, d * 0.6), h * 0.5 - 0.03, "SignYellow", 0.02)
    mb.box((-w / 2, -0.012, 0), (w / 2, 0.012, 0.035), "SignYellow", 0.005)       # crimps
    mb.box((-w / 2, -0.012, h - 0.035), (w / 2, 0.012, h), "SignYellow", 0.005)
    mb.box((-w / 2 + 0.01, -d / 2 - 0.004, 0.14), (w / 2 - 0.01, d / 2 + 0.004, 0.22), "AccentRed", 0.005)
    mb.finish("ChipsBag")
    return {"real_scale": 1.3}


def cash_bundle():
    mb = MeshBuilder()
    bw, bd, bh = 0.2, 0.086, 0.045
    for (x, y, z) in ((-0.055, 0, 0), (0.055, 0.005, 0), (0.0, 0.0, bh)):
        mb.box((x - bd / 2, y - bw / 2, z), (x + bd / 2, y + bw / 2, z + bh), "CashGreen", 0.006)
        mb.box((x - bd / 2 - 0.002, y - 0.02, z - 0.001), (x + bd / 2 + 0.002, y + 0.02, z + bh + 0.002),
               "PaperBand", 0.0)
    mb.finish("CashBundle")
    return {"real_scale": 1.3}


def watch_box():
    s = 0.13
    mb = MeshBuilder()
    mb.box((-s / 2, -s / 2, 0), (s / 2, s / 2, 0.06), "VelvetNavy", 0.008)
    mb.box((-s / 2 - 0.004, -s / 2 - 0.004, 0.06), (s / 2 + 0.004, s / 2 + 0.004, 0.1), "VelvetNavy", 0.01)
    mb.box((-s / 2 - 0.006, -s / 2 - 0.006, 0.055), (s / 2 + 0.006, s / 2 + 0.006, 0.068), "Gold", 0.002)
    mb.cyl((0, 0, 0.1), 0.028, 0.004, "Gold", seg=12)
    mb.finish("WatchBox")
    return {"real_scale": 1.3}


def medkit():
    w, d, h = 0.32, 0.23, 0.11
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, h), "MedWhite", 0.015)
    mb.box((-w / 2 - 0.003, -d / 2 - 0.003, h * 0.55), (w / 2 + 0.003, d / 2 + 0.003, h * 0.62), "Trim", 0.0)
    mb.box((-0.025, -0.075, h), (0.025, 0.075, h + 0.006), "AccentRed", 0.0)
    mb.box((-0.075, -0.025, h), (0.075, 0.025, h + 0.006), "AccentRed", 0.0)
    for sx in (-1, 1):
        mb.box((sx * 0.07 - 0.012, d / 2, 0.035), (sx * 0.07 + 0.012, d / 2 + 0.02, 0.075), "Trim", 0.0)
    mb.box((-0.08, d / 2 + 0.02, 0.045), (0.08, d / 2 + 0.035, 0.065), "Trim", 0.003)   # handle
    mb.finish("Medkit")
    return {"real_scale": 1.3}
