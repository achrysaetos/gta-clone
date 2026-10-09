import math

from lib.mesh import MeshBuilder

WHEEL_R = 0.36
WHEEL_W = 0.24
HUB_Y = (1.34, -1.30)  # sedan front, rear axle (Blender Y, front = +Y)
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


def _godot(x, y, z):
    return [round(x, 4), round(z, 4), round(-y, 4)]


def _bumpers(front_y, rear_y, half_w, front_z=(0.26, 0.42), rear_z=(0.28, 0.46)):
    """Bumpers are their own nodes so the game can knock them off a damaged car."""
    mb = MeshBuilder()
    mb.box((-half_w + 0.025, front_y - 0.18, front_z[0]), (half_w - 0.025, front_y, front_z[1]), "Trim", 0.03)
    mb.finish("BumperFront")
    mb = MeshBuilder()
    mb.box((-half_w + 0.025, rear_y, rear_z[0]), (half_w - 0.025, rear_y + 0.19, rear_z[1]), "Trim", 0.03)
    mb.finish("BumperRear")


def _meta(hub_y, hub_x, size, head, tail, boxes, extra=None):
    """boxes: collision boxes as (center, size) in Godot axes, hand-fit to the shell."""
    yf, yr = hub_y
    hubs = {f"{fr}_{lr}": [sx * hub_x, WHEEL_R, -y]
            for fr, y in (("Front", yf), ("Rear", yr)) for lr, sx in (("Left", -1), ("Right", 1))}
    out = {"wheel_radius": WHEEL_R, "wheel_width": WHEEL_W, "wheel_hubs_godot": hubs, "front": "-Z (Godot)",
           "size_godot": [size[0], size[2], size[1]],
           "headlights_godot": [_godot(sx * head[0], head[1], head[2]) for sx in (-1, 1)],
           "taillights_godot": [_godot(sx * tail[0], tail[1], tail[2]) for sx in (-1, 1)],
           "collision_godot": [{"center": list(c), "size": list(sz)} for c, sz in boxes]}
    out.update(extra or {})
    return out


SEDAN_BOXES = [((0, 0.75, 0), (1.8, 0.8, 4.3)), ((0, 1.4, 0.2), (1.6, 0.5, 2.2))]


def _sedan_body(mb):
    yf, yr = HUB_Y
    side = ([(-2.20, 0.34), (-2.12, BODY_BOTTOM)] + _arch(yr) + _arch(yf) +
            [(2.12, BODY_BOTTOM), (2.21, 0.36), (2.21, 0.62), (2.02, 0.79),
             (0.98, 0.90), (-1.42, 0.93), (-2.10, 0.92), (-2.22, 0.74)])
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
        mb.box((sx * 0.86, 2.08, 0.55), (sx * 0.52, 2.235, 0.68), "Headlight", 0.015)
        mb.box((sx * 0.88, -2.245, 0.66), (sx * 0.50, -2.10, 0.80), "Taillight", 0.015)
        mb.box((sx * 0.94, -0.84, 0.24), (sx * 0.90, 0.88, 0.36), "Trim", 0.01)
        mb.box((sx * 1.02, 0.78, 0.92), (sx * 0.80, 0.92, 1.04), "CarPaint", 0.015)
    mb.box((-0.44, 2.10, 0.52), (0.44, 2.235, 0.66), "Trim", 0.01)  # grille


def car_sedan():
    mb = MeshBuilder()
    _sedan_body(mb)
    mb.finish("Body")
    _bumpers(2.26, -2.27, 0.925)
    return _meta(HUB_Y, HUB_X, (1.85, 4.4, 1.45), (0.69, 2.24, 0.615), (0.69, -2.25, 0.73), SEDAN_BOXES)


def car_police():
    """Sedan shell with a roof light bar, push bar and white door panels."""
    mb = MeshBuilder()
    _sedan_body(mb)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 0.925, sx * 0.94))
        mb.box((x0, -0.95, 0.42), (x1, 0.92, 0.84), "Appliance", 0.0)
    mb.box((-0.5, 2.24, 0.30), (0.5, 2.36, 0.70), "DarkMetal", 0.02)  # push bar
    mb.finish("Body")
    _bumpers(2.26, -2.27, 0.925)
    bar = MeshBuilder()
    bar.box((-0.62, -0.42, 1.45), (0.62, -0.18, 1.50), "Trim", 0.01)
    bar.box((-0.60, -0.40, 1.50), (-0.04, -0.20, 1.62), "AccentRed", 0.02)
    bar.box((0.04, -0.40, 1.50), (0.60, -0.20, 1.62), "GoodsBlue", 0.02)
    bar.finish("LightBar")
    return _meta(HUB_Y, HUB_X, (1.88, 4.62, 1.62), (0.69, 2.24, 0.615), (0.69, -2.25, 0.73), SEDAN_BOXES, {
        "siren_red_godot": _godot(-0.32, -0.30, 1.56), "siren_blue_godot": _godot(0.32, -0.30, 1.56)})


HATCH_HUB_Y = (1.18, -1.14)


def car_hatch():
    """Short two-box hatchback: steep tailgate, tall glasshouse."""
    yf, yr = HATCH_HUB_Y
    side = ([(-1.86, 0.36), (-1.80, BODY_BOTTOM)] + _arch(yr) + _arch(yf) +
            [(1.82, BODY_BOTTOM), (1.92, 0.36), (1.92, 0.60), (1.74, 0.80),
             (0.86, 0.92), (-1.80, 0.96), (-1.90, 0.80)])
    mb = MeshBuilder()
    mb.prism(side, -0.86, 0.86, "CarPaint", bevel=0.04)
    mb.box((-0.58, -1.6, BODY_BOTTOM + 0.02), (0.58, 1.6, 0.8), "Trim", bevel=0.0)
    cabin = [(0.90, 0.90), (0.02, 1.42), (-1.62, 1.42), (-1.84, 0.94)]
    mb.prism(cabin, -0.78, 0.78, "Glass", bevel=0.03)
    roof = [(0.06, 1.40), (-0.02, 1.50), (-1.60, 1.50), (-1.66, 1.40)]
    mb.prism(roof, -0.77, 0.77, "CarPaint", bevel=0.03)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 0.68, sx * 0.795))
        mb.prism([(0.92, 0.90), (0.84, 0.90), (-0.02, 1.42), (0.06, 1.42)], x0, x1, "CarPaint", 0.01)
        mb.prism([(-1.70, 0.94), (-1.86, 0.94), (-1.66, 1.42), (-1.52, 1.42)], x0, x1, "CarPaint", 0.01)
        mb.prism([(-0.55, 0.92), (-0.65, 0.92), (-0.65, 1.42), (-0.55, 1.42)], x0, x1, "CarPaint", 0.01)
        mb.box((sx * 0.80, 1.80, 0.54), (sx * 0.50, 1.95, 0.68), "Headlight", 0.015)
        mb.box((sx * 0.84, -1.93, 0.74), (sx * 0.62, -1.80, 1.02), "Taillight", 0.015)
        mb.box((sx * 0.88, -0.70, 0.24), (sx * 0.84, 0.72, 0.36), "Trim", 0.01)
        mb.box((sx * 0.96, 0.68, 0.94), (sx * 0.76, 0.80, 1.05), "CarPaint", 0.015)
    mb.box((-0.38, 1.84, 0.50), (0.38, 1.95, 0.62), "Trim", 0.01)
    mb.finish("Body")
    _bumpers(1.97, -1.93, 0.86)
    return _meta(HATCH_HUB_Y, 0.74, (1.72, 3.94, 1.50), (0.65, 1.96, 0.61), (0.73, -1.94, 0.88),
                 [((0, 0.75, 0), (1.68, 0.8, 3.8)), ((0, 1.32, 0.45), (1.5, 0.36, 2.6))])


VAN_HUB_Y = (1.68, -1.58)


def car_van():
    """Panel van: blunt nose, tall cargo box, cab windows only."""
    yf, yr = VAN_HUB_Y
    side = ([(-2.44, 0.30), (-2.40, BODY_BOTTOM)] + _arch(yr) + _arch(yf) +
            [(2.40, BODY_BOTTOM), (2.48, 0.38), (2.48, 0.80), (2.30, 1.02), (1.50, 1.10), (-2.46, 1.10)])
    mb = MeshBuilder()
    mb.prism(side, -0.98, 0.98, "CarPaint", bevel=0.04)
    mb.box((-0.62, -2.1, BODY_BOTTOM + 0.02), (0.62, 2.1, 0.8), "Trim", bevel=0.0)
    shell = [(0.90, 1.08), (0.90, 2.12), (-2.44, 2.12), (-2.46, 1.08)]
    mb.prism(shell, -0.97, 0.97, "CarPaint", bevel=0.05)
    wind = [(1.56, 1.08), (0.96, 1.98), (0.86, 1.98), (0.86, 1.08)]
    mb.prism(wind, -0.90, 0.90, "Glass", bevel=0.03)
    mb.box((-0.90, 0.80, 1.96), (0.90, 1.02, 2.06), "CarPaint", 0.02)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 0.96, sx * 0.99))
        mb.box((x0, 0.34, 1.26), (x1, 0.86, 1.86), "Glass", 0.01)
        mb.box((sx * 0.86, 2.36, 0.60), (sx * 0.54, 2.50, 0.76), "Headlight", 0.015)
        mb.box((sx * 0.96, -2.48, 0.50), (sx * 0.80, -2.42, 1.00), "Taillight", 0.01)
        mb.box((sx * 1.00, -1.10, 0.24), (sx * 0.96, 1.20, 0.38), "Trim", 0.01)
        mb.box((sx * 1.10, 1.30, 1.36), (sx * 0.96, 1.42, 1.62), "Trim", 0.015)
    mb.box((-0.46, 2.40, 0.50), (0.46, 2.50, 0.80), "Trim", 0.01)
    mb.box((-0.02, -2.47, 0.34), (0.02, -2.45, 2.04), "Trim", 0.0)  # rear door seam
    mb.finish("Body")
    _bumpers(2.52, -2.50, 0.98, front_z=(0.26, 0.46), rear_z=(0.26, 0.44))
    return _meta(VAN_HUB_Y, 0.82, (2.0, 5.06, 2.12), (0.70, 2.51, 0.68), (0.88, -2.49, 0.75),
                 [((0, 0.7, 0), (1.94, 0.8, 4.9)), ((0, 1.6, 0.44), (1.9, 1.0, 4.0))])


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
