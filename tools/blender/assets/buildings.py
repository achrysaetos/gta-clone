"""Corner shop (enterable), door leaf, and non-enterable backdrop buildings."""
import random

from lib.mesh import MeshBuilder, collider, empty

# corner shop, Blender coords (front wall faces +Y = Godot -Z)
IN_X, IN_Y, WALL, H = 10.0, 8.0, 0.25, 3.6
OX, OY = IN_X / 2 + WALL, IN_Y / 2 + WALL          # outer half extents 5.25, 4.25
DOOR_X = (2.4, 3.6)
DOOR_H = 2.3
WIN_X, WIN_Z = (-3.5, 0.0), (0.7, 2.5)
FRONT_Y = OY - WALL / 2                            # wall centerline


def _wall_x(mb, x0, x1, z0, z1, y_out, outward):
    """Front/back wall run: brick skin outside, plaster inside."""
    skin = 0.12
    y_mid = y_out - outward * skin
    y_in = y_out - outward * WALL
    mb.box((x0, y_out, z0), (x1, y_mid, z1), "Brick", 0.02)
    mb.box((x0, y_mid, z0), (x1, y_in, z1), "Plaster", 0.01)


def corner_shop():
    # One mesh per side so the game can hide whichever walls face the camera.
    # Left/right are Godot -X/+X; front is Godot -Z (Blender +Y).
    f, pl, ph = 0.08, 0.05, 0.3   # frame width, plinth projection, plinth height
    front, back = MeshBuilder(), MeshBuilder()
    _wall_x(back, -OX, OX, 0, H, -OY, -1)
    back.box((-OX - pl, -OY - pl, 0), (OX + pl, -OY, ph), "ConcreteDark", 0.02)
    runs = [(-OX, WIN_X[0], 0, H), (WIN_X[0], WIN_X[1], 0, WIN_Z[0]), (WIN_X[0], WIN_X[1], WIN_Z[1], H),
            (WIN_X[1], DOOR_X[0], 0, H), (DOOR_X[0], DOOR_X[1], DOOR_H, H), (DOOR_X[1], OX, 0, H)]
    for x0, x1, z0, z1 in runs:
        _wall_x(front, x0, x1, z0, z1, OY, 1)
    front.box((WIN_X[0] - f, OY, WIN_Z[0] - 0.06), (WIN_X[1] + f, OY + 0.12, WIN_Z[0]), "ConcreteDark", 0.02)
    front.box((WIN_X[0] - f, OY, WIN_Z[1]), (WIN_X[1] + f, OY + 0.05, WIN_Z[1] + f), "Trim", 0.01)
    for x in WIN_X:
        front.box((x - f / 2, OY, WIN_Z[0]), (x + f / 2, OY + 0.05, WIN_Z[1]), "Trim", 0.01)
    front.box((DOOR_X[0] - f, OY, DOOR_H), (DOOR_X[1] + f, OY + 0.05, DOOR_H + f), "Trim", 0.01)
    front.box((DOOR_X[0] - f, OY, 0), (DOOR_X[0], OY + 0.05, DOOR_H), "Trim", 0.01)
    front.box((DOOR_X[1], OY, 0), (DOOR_X[1] + f, OY + 0.05, DOOR_H), "Trim", 0.01)
    front.box((-OX - pl, OY, 0), (DOOR_X[0] - f, OY + pl, ph), "ConcreteDark", 0.02)   # plinth stops at door
    front.box((DOOR_X[1] + f, OY, 0), (OX + pl, OY + pl, ph), "ConcreteDark", 0.02)
    for sx, name in ((-1, "WallLeft"), (1, "WallRight")):
        side = MeshBuilder()
        x_out, x_mid, x_in = sx * OX, sx * (OX - 0.12), sx * (OX - WALL)
        side.box((x_out, -OY + WALL, 0), (x_mid, OY - WALL, H), "Brick", 0.02)
        side.box((x_mid, -OY + WALL, 0), (x_in, OY - WALL, H), "Plaster", 0.01)
        side.box((sx * OX, -OY, 0), (sx * (OX + pl), OY, ph), "ConcreteDark", 0.02)
        side.finish(name)
        # corner piers belong to the front/back faces they are flush with
        front.box((sx * (OX + 0.06), OY + 0.06, 0), (sx * (OX - 0.45), OY - 0.3, H), "Concrete", 0.03)
        back.box((sx * (OX + 0.06), -OY - 0.06, 0), (sx * (OX - 0.45), -OY + 0.3, H), "Concrete", 0.03)
    front.finish("WallFront")
    back.finish("WallBack")

    floor = MeshBuilder()
    floor.box((-OX + WALL, -OY + WALL, 0), (OX - WALL, OY - WALL, 0.05), "FloorTile", 0.0)
    floor.box((DOOR_X[0], OY - WALL - 0.01, 0), (DOOR_X[1], OY + 0.35, 0.05), "ConcreteDark", 0.01)
    floor.finish("Floor")

    win = MeshBuilder()
    win.box((WIN_X[0], FRONT_Y - 0.015, WIN_Z[0]), (WIN_X[1], FRONT_Y + 0.015, WIN_Z[1]), "Glass", 0.0)
    win.finish("Window")

    aw = MeshBuilder()
    x0, x1, depth = -4.6, 4.6, 1.0
    top, low = 2.95, 2.72
    aw.prism([(OY, top), (OY + depth, low), (OY + depth, low - 0.06), (OY, top - 0.06)], x0, x1, "Teal", 0.02)
    stripes = 12
    for i in range(stripes):
        if i % 2:
            continue
        sx0 = x0 + (x1 - x0) * i / stripes
        sx1 = x0 + (x1 - x0) * (i + 1) / stripes
        aw.prism([(OY + 0.02, top + 0.01), (OY + depth, low + 0.01), (OY + depth, low - 0.0),
                  (OY + 0.02, top)], sx0, sx1, "Plaster", 0.0)
    aw.box((x0, OY + depth - 0.03, low - 0.22), (x1, OY + depth + 0.02, low), "Teal", 0.01)   # valance
    for sx in (x0, x1):
        aw.box((sx - 0.02, OY, low - 0.05), (sx + 0.02, OY + depth, low), "DarkMetal", 0.0)
    aw.finish("Awning")

    sign = MeshBuilder()
    sign.box((-3.6, OY, 3.0), (3.6, OY + 0.16, 3.55), "SignYellow", 0.03)
    sign.box((-3.6, OY + 0.15, 3.0), (3.6, OY + 0.18, 3.08), "AccentRed", 0.0)
    rng = random.Random(7)
    x = -3.0
    while x < 2.8:   # blocky abstract lettering, readable as "text" from a distance
        w = rng.choice((0.28, 0.32, 0.36))
        sign.box((x, OY + 0.15, 3.15), (x + w, OY + 0.2, 3.46), "AccentRed", 0.01)
        x += w + 0.12
    sign.finish("Sign")

    roof = empty("Roof")
    rs = MeshBuilder()
    rs.box((-OX, -OY, H), (OX, OY, H + 0.18), "RoofMembrane", 0.0)
    rs.finish("RoofSlab", parent=roof)
    par = MeshBuilder()
    p, ph = 0.25, 0.5
    for y0, y1 in ((-OY, -OY + p), (OY - p, OY)):
        par.box((-OX, y0, H + 0.18), (OX, y1, H + ph), "Brick", 0.02)
        par.box((-OX - 0.04, y0 - 0.04, H + ph), (OX + 0.04, y1 + 0.04, H + ph + 0.08), "Concrete", 0.02)
    for sx in (-1, 1):
        par.box((sx * OX, -OY + p, H + 0.18), (sx * (OX - p), OY - p, H + ph), "Brick", 0.02)
        par.box((sx * (OX + 0.04), -OY + p + 0.04, H + ph), (sx * (OX - p - 0.04), OY - p - 0.04, H + ph + 0.08),
                "Concrete", 0.02)
    par.finish("Parapet", parent=roof)
    ac = MeshBuilder()
    ax, ay, az = -2.2, -1.5, H + 0.18
    ac.box((ax - 0.75, ay - 0.55, az), (ax + 0.75, ay + 0.55, az + 0.1), "DarkMetal", 0.01)
    ac.box((ax - 0.7, ay - 0.5, az + 0.1), (ax + 0.7, ay + 0.5, az + 0.95), "Appliance", 0.04)
    ac.cyl((ax + 0.25, ay, az + 0.95), 0.36, 0.03, "Trim", seg=12)
    ac.cyl((ax + 0.25, ay, az + 0.97), 0.08, 0.04, "DarkMetal", seg=8)
    ac.box((ax - 0.62, ay - 0.42, az + 0.95), (ax - 0.25, ay + 0.42, az + 0.98), "DarkMetal", 0.0)
    ac.box((ax - 0.1, ay - 0.6, az + 0.1), (ax + 0.1, -OY + 0.3, az + 0.25), "DarkMetal", 0.01)  # duct
    ac.cbox((2.8, -2.0, az + 0.35), (0.7, 0.7, 0.7), "Metal", 0.03)                       # roof vent
    ac.cbox((2.8, -2.0, az + 0.75), (0.9, 0.9, 0.08), "Metal", 0.02)
    ac.finish("ACUnit", parent=roof)

    collider("Floor", (-OX, -OY, 0), (OX, OY, 0.05))
    collider("WallBack", (-OX, -OY, 0), (OX, -OY + WALL, H))
    collider("WallLeft", (-OX, -OY, 0), (-OX + WALL, OY, H))
    collider("WallRight", (OX - WALL, -OY, 0), (OX, OY, H))
    collider("WallFrontA", (-OX, OY - WALL, 0), (DOOR_X[0], OY, H))
    collider("WallFrontB", (DOOR_X[1], OY - WALL, 0), (OX, OY, H))
    return {
        "front": "-Z (Godot)",
        "interior_godot": {"min": [-IN_X / 2, 0.05, -IN_Y / 2], "max": [IN_X / 2, H, IN_Y / 2]},
        "door_opening_godot": {"x": list(DOOR_X), "z": -FRONT_Y, "height": DOOR_H, "width": 1.2},
        "door_hinge_godot": [DOOR_X[0], 0.0, -FRONT_Y],
        "window_center_godot": [sum(WIN_X) / 2, sum(WIN_Z) / 2, -FRONT_Y],
        "window_size": [WIN_X[1] - WIN_X[0], WIN_Z[1] - WIN_Z[0]],
        "roof_node": "Roof",
    }


def door():
    mb = MeshBuilder()
    w, h, t = 1.2, 2.3, 0.06
    # origin at the hinge edge, bottom; leaf extends along +X, thickness centered on Y=0
    fr = 0.09
    mb.box((0, -t / 2, 0), (fr, t / 2, h), "Teal", 0.01)
    mb.box((w - fr, -t / 2, 0), (w, t / 2, h), "Teal", 0.01)
    mb.box((fr, -t / 2, 0), (w - fr, t / 2, 0.35), "Teal", 0.01)
    mb.box((fr, -t / 2, h - fr), (w - fr, t / 2, h), "Teal", 0.01)
    mb.box((fr, -0.01, 0.35), (w - fr, 0.01, h - fr), "Glass", 0.0)
    for sy in (-1, 1):   # push bars both faces
        y0 = sy * t / 2
        mb.box((0.2, y0, 1.0), (w - 0.15, y0 + sy * 0.05, 1.06), "Metal", 0.01)
        for x in (0.25, w - 0.2):
            mb.box((x - 0.02, y0, 0.99), (x + 0.02, y0 + sy * 0.04, 1.07), "Metal", 0.0)
    mb.finish("Door")
    collider("Door", (0, -t / 2, 0), (w, t / 2, h))
    return {"origin": "hinge edge, bottom", "leaf_extends": "+X (Godot)", "size": [w, h, t]}


# ---- backdrop buildings ---------------------------------------------------

def _facade_building(w, d, ground_h, floors, floor_h, wall, cols_x, cols_y, accent, seed,
                     cornice=True, plinth="ConcreteDark"):
    """Recessed-window block: a dark glazed core, full-height piers and per-floor
    spandrel bands standing proud of it, so windows read as real insets."""
    rng = random.Random(seed)
    hx, hy = w / 2, d / 2
    top = ground_h + floors * floor_h
    inset = 0.22
    mb = MeshBuilder()
    mb.box((-hx + inset, -hy + inset, 0), (hx - inset, hy - inset, top), "WindowDark", 0.0)
    # piers (full height above the ground floor) on each facade
    pier = 0.55
    for axis_len, other, cols, along_x in ((w, hy, cols_x, True), (d, hx, cols_y, False)):
        for side in (-1, 1):
            for i in range(cols + 1):
                c = -axis_len / 2 + pier / 2 + i * (axis_len - pier) / cols
                lo = (c - pier / 2, side * other, ground_h)
                hi = (c + pier / 2, side * (other - inset - 0.02), top)
                if not along_x:
                    lo, hi = (lo[1], lo[0], lo[2]), (hi[1], hi[0], hi[2])
                mb.box(lo, hi, wall, 0.03)
    # spandrels per floor, set 6 cm behind the pier faces to avoid coplanar overlap
    for f in range(floors):
        z0 = ground_h + f * floor_h
        band = (z0 - 0.05, z0 + 0.95) if f else (z0 - 0.3, z0 + 0.95)
        for side in (-1, 1):
            mb.box((-hx + 0.06, side * (hy - 0.06), band[0]), (hx - 0.06, side * (hy - inset), band[1]), wall, 0.02)
            mb.box((side * (hx - 0.06), -hy + 0.06, band[0]), (side * (hx - inset), hy - 0.06, band[1]), wall, 0.02)
        # sills under every window
        for axis_len, other, cols, along_x in ((w, hy, cols_x, True), (d, hx, cols_y, False)):
            bay = (axis_len - pier) / cols
            for side in (-1, 1):
                for i in range(cols):
                    c = -axis_len / 2 + pier + i * bay + (bay - pier) / 2
                    lo = (c - (bay - pier) / 2 + 0.05, side * (other - 0.03), z0 + 0.88)
                    hi = (c + (bay - pier) / 2 - 0.05, side * (other - inset), z0 + 0.95)
                    if not along_x:
                        lo, hi = (lo[1], lo[0], lo[2]), (hi[1], hi[0], hi[2])
                    mb.box(lo, hi, "Concrete", 0.0)
    # ground floor: plinth corners + storefront glazing with a canopy on the front (+Y)
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.box((sx * hx, sy * hy, 0), (sx * (hx - 1.0), sy * (hy - 1.0), ground_h), plinth, 0.03)
    mb.box((-hx, -hy, 0), (hx, -hy + 0.5, ground_h), plinth, 0.03)            # solid back
    for sx in (-1, 1):
        mb.box((sx * hx, -hy, 0), (sx * (hx - 0.5), hy - 1.0, ground_h), plinth, 0.03)
    mb.box((-hx + 0.06, hy - 0.06, ground_h - 0.55), (hx - 0.06, hy - inset, ground_h + 0.0), plinth, 0.02)
    shops = 2 if w > 13 else 1
    span = (w - 2.0) / shops
    for s in range(shops):
        x0 = -hx + 1.0 + s * span
        mb.box((x0 + span - 0.15, hy - 0.06, 0), (x0 + span + 0.15, hy - inset, ground_h), plinth, 0.02)
        mb.box((x0 + 0.3, hy - 0.06, 0.0), (x0 + span - 0.3, hy - inset - 0.02, 0.45), plinth, 0.0)
        mb.box((x0 + 0.4, hy, ground_h - 0.75), (x0 + span - 0.4, hy + 1.2, ground_h - 0.6), accent, 0.02)
        mb.box((x0 + 0.4, hy + 1.1, ground_h - 0.95), (x0 + span - 0.4, hy + 1.2, ground_h - 0.6), accent, 0.01)
    if cornice:
        mb.box((-hx - 0.15, -hy - 0.15, top), (hx + 0.15, hy + 0.15, top + 0.3), "Concrete", 0.04)
    # parapet + roof
    mb.box((-hx + 0.3, -hy + 0.3, top), (hx - 0.3, hy - 0.3, top + 0.15), "RoofMembrane", 0.0)
    ptop = top + 0.3 + 0.7
    for sy in (-1, 1):
        mb.box((-hx, sy * hy, top + 0.3), (hx, sy * (hy - 0.3), ptop), wall, 0.03)
    for sx in (-1, 1):
        mb.box((sx * hx, -hy + 0.3, top + 0.3), (sx * (hx - 0.3), hy - 0.3, ptop), wall, 0.03)
    # Window grid in Godot terms (x along width, -z along depth) so night
    # lighting can address each pane without copying these numbers.
    grid = {"ground_h": ground_h, "floor_h": floor_h, "floors": floors, "pier": pier,
            "size": [w, d], "cols": [cols_x, cols_y]}
    return mb, top + 0.15, rng, grid


def _water_tank(mb, x, y, z):
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.box((x + sx * 0.9, y + sy * 0.9, z), (x + sx * 0.75, y + sy * 0.75, z + 1.5), "DarkMetal", 0.0)
    mb.box((x - 1.0, y - 1.0, z + 1.5), (x + 1.0, y + 1.0, z + 1.6), "DarkMetal", 0.0)
    mb.cyl((x, y, z + 1.6), 1.1, 2.0, "Wood", seg=10, bevel=0.03)
    mb.cyl((x, y, z + 3.6), 1.18, 0.7, "DarkMetal", seg=10, r_top=0.12, smooth=False)


def _vent(mb, x, y, z, r=0.25):
    mb.cyl((x, y, z), r, 0.7, "Metal", seg=8)
    mb.cyl((x, y, z + 0.7), r * 1.6, 0.25, "Metal", seg=8, r_top=0.05, smooth=False)


def _ac(mb, x, y, z):
    mb.cbox((x, y, z + 0.45), (1.4, 1.0, 0.9), "Appliance", 0.04)
    mb.cyl((x + 0.3, y, z + 0.9), 0.32, 0.03, "Trim", seg=10)


def _bulkhead(mb, x, y, z, mat):
    mb.box((x - 1.3, y - 1.6, z), (x + 1.3, y + 1.6, z + 2.6), mat, 0.04)
    mb.box((x - 1.45, y - 1.75, z + 2.6), (x + 1.45, y + 1.75, z + 2.75), "Concrete", 0.03)
    mb.box((x - 0.5, y + 1.6, z), (x + 0.5, y + 1.66, z + 2.1), "PaintedMetal", 0.01)


def apartment_a():
    w, d = 12.0, 12.0
    mb, rz, rng, grid = _facade_building(w, d, 4.0, 3, 3.0, "Brick", 4, 4, "Teal", seed=1)
    _water_tank(mb, -2.5, -2.0, rz)
    _bulkhead(mb, 2.8, -2.6, rz, "Brick")
    _vent(mb, 3.5, 3.0, rz)
    _vent(mb, -4.0, 3.5, rz, 0.18)
    _ac(mb, 0.5, 3.2, rz)
    mb.finish("Building")
    collider("Building", (-w / 2, -d / 2, 0), (w / 2, d / 2, 14.0))
    return {"footprint": [w, d], "height": 14.0, "windows": grid}


def apartment_b():
    w, d = 14.0, 12.0
    mb, rz, rng, grid = _facade_building(w, d, 3.6, 2, 3.0, "Stucco", 5, 4, "CanvasMuted", seed=2,
                                   plinth="BrickDark")
    # fire escape on the +X side
    hx = w / 2
    for f in range(2):
        z = 3.6 + f * 3.0 + 0.0
        mb.box((hx, -2.6, z), (hx + 1.1, 2.6, z + 0.08), "DarkMetal", 0.0)
        mb.box((hx + 1.05, -2.6, z + 0.85), (hx + 1.1, 2.6, z + 0.9), "PaintedMetal", 0.0)   # rail
        for y in (-2.55, 0.0, 2.55):
            mb.box((hx + 1.05, y - 0.03, z + 0.08), (hx + 1.1, y + 0.03, z + 0.85), "PaintedMetal", 0.0)
        y0, y1 = (-2.0, 1.6) if f == 0 else (1.6, -2.0)
        mb.prism([(y0, z + 0.08), (y0 + 0.2 * (1 if y1 > y0 else -1), z + 0.08), (y1, z + 2.95),
                  (y1 - 0.2 * (1 if y1 > y0 else -1), z + 2.95)], hx + 0.3, hx + 0.8, "PaintedMetal", 0.0)
    _ac(mb, -3.5, -2.5, rz)
    _ac(mb, -1.5, -2.5, rz)
    _vent(mb, 4.0, 3.0, rz)
    _vent(mb, 2.5, 3.5, rz, 0.18)
    _bulkhead(mb, 3.0, -2.2, rz, "Stucco")
    mb.finish("Building")
    collider("Building", (-w / 2, -d / 2, 0), (w / 2, d / 2, 10.6))
    return {"footprint": [w, d], "height": 10.6, "windows": grid}


def office_c():
    w, d = 16.0, 14.0
    mb, rz, rng, grid = _facade_building(w, d, 4.5, 4, 3.4, "Concrete", 6, 5, "Teal", seed=3,
                                   cornice=False, plinth="ConcreteDark")
    # mechanical penthouse + roof equipment
    mb.box((-3.5, -2.5, rz), (2.5, 2.5, rz + 3.0), "ConcreteDark", 0.04)
    mb.box((-3.7, -2.7, rz + 3.0), (2.7, 2.7, rz + 3.15), "Concrete", 0.03)
    for i in range(3):
        _ac(mb, 4.8, -3.5 + i * 2.2, rz)
    _vent(mb, -5.5, 4.5, rz)
    _vent(mb, -5.5, -4.5, rz)
    _vent(mb, -1.0, 4.5, rz, 0.2)
    mb.finish("Building")
    collider("Building", (-w / 2, -d / 2, 0), (w / 2, d / 2, 18.6))
    return {"footprint": [w, d], "height": 18.6, "windows": grid}
