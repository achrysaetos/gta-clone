import math

from lib.mesh import MeshBuilder

WHEEL_R = 0.36
WHEEL_W = 0.24
HUB_Y = (1.34, -1.30)  # front, rear axle (Blender Y, front = +Y)
HUB_X = 0.78
HALF_W = 0.925
BODY_BOTTOM = 0.22


def _arch(yh, r=0.43, steps=7):
    pts = [(yh - r, BODY_BOTTOM)]
    for i in range(steps):
        a = math.pi * (1 - i / (steps - 1))
        pts.append((yh + r * math.cos(a), WHEEL_R + r * math.sin(a)))
    pts.append((yh + r, BODY_BOTTOM))
    return pts


def car_sedan():
    yf, yr = HUB_Y
    side = ([(-2.20, 0.34), (-2.12, BODY_BOTTOM)] + _arch(yr) + _arch(yf) +
            [(2.12, BODY_BOTTOM), (2.21, 0.36), (2.21, 0.62), (2.02, 0.79),
             (0.98, 0.90), (-1.42, 0.93), (-2.10, 0.92), (-2.22, 0.74)])
    mb = MeshBuilder()
    mb.prism(side, -HALF_W, HALF_W, "CarPaint", bevel=0.04)
    # floor pan fills the arches between the wheels so wells read as pockets
    mb.box((-0.62, -1.9, BODY_BOTTOM + 0.02), (0.62, 1.9, 0.8), "Trim", bevel=0.0)
    # greenhouse: glass block with a painted roof cap and pillars
    cabin = [(1.00, 0.88), (0.12, 1.36), (-0.86, 1.36), (-1.48, 0.90)]
    mb.prism(cabin, -0.80, 0.80, "Glass", bevel=0.03)
    roof = [(0.16, 1.34), (0.06, 1.45), (-0.80, 1.45), (-0.90, 1.34)]
    mb.prism(roof, -0.79, 0.79, "CarPaint", bevel=0.03)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 0.70, sx * 0.815))
        mb.prism([(1.02, 0.88), (0.94, 0.88), (0.06, 1.38), (0.14, 1.38)], x0, x1, "CarPaint", 0.01)
        mb.prism([(-1.40, 0.90), (-1.50, 0.90), (-0.92, 1.38), (-0.82, 1.38)], x0, x1, "CarPaint", 0.01)
        mb.prism([(-0.30, 0.90), (-0.40, 0.90), (-0.40, 1.38), (-0.30, 1.38)], x0, x1, "CarPaint", 0.01)
        # lights
        mb.box((sx * 0.86, 2.08, 0.55), (sx * 0.52, 2.235, 0.68),
               "Headlight", 0.015)
        mb.box((sx * 0.88, -2.245, 0.66), (sx * 0.50, -2.10, 0.80),
               "Taillight", 0.015)
        # rocker strip, mirror
        mb.box((sx * 0.94, -0.84, 0.24), (sx * 0.90, 0.88, 0.36),
               "Trim", 0.01)
        mb.box((sx * 1.02, 0.78, 0.92), (sx * 0.80, 0.92, 1.04),
               "CarPaint", 0.015)
    mb.box((-0.44, 2.10, 0.52), (0.44, 2.235, 0.66), "Trim", 0.01)  # grille
    mb.box((-0.90, 2.08, 0.26), (0.90, 2.26, 0.42), "Trim", 0.03)   # front bumper
    mb.box((-0.90, -2.27, 0.28), (0.90, -2.08, 0.46), "Trim", 0.03)  # rear bumper
    mb.finish("Body")
    hubs = {f"{fr}_{lr}": [sx * HUB_X, WHEEL_R, -y]
            for fr, y in (("Front", yf), ("Rear", yr)) for lr, sx in (("Left", -1), ("Right", 1))}
    return {"wheel_radius": WHEEL_R, "wheel_width": WHEEL_W, "wheel_hubs_godot": hubs,
            "front": "-Z (Godot)"}


def wheel():
    mb = MeshBuilder()
    h = WHEEL_W / 2
    mb.cyl((-h, 0, 0), WHEEL_R, WHEEL_W, "Tire", seg=18, axis="X", bevel=0.04)
    mb.cyl((-h - 0.006, 0, 0), 0.22, WHEEL_W + 0.012, "Hub", seg=12, axis="X", bevel=0.015)
    mb.cyl((-h - 0.02, 0, 0), 0.07, WHEEL_W + 0.04, "DarkMetal", seg=8, axis="X", bevel=0.01)
    for i in range(5):
        a = i * 2 * math.pi / 5
        y, z = 0.14 * math.cos(a), 0.14 * math.sin(a)
        mb.cbox((0, y, z), (WHEEL_W + 0.024, 0.06, 0.06), "DarkMetal", bevel=0.0)
    mb.finish("Wheel")
    return {"radius": WHEEL_R, "width": WHEEL_W, "axle": "X"}
