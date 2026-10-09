"""Ground kit. Roads run along Blender Y (Godot Z). Base of every tile at 0."""
from lib.mesh import MeshBuilder, collider

ROAD_TOP = 0.02
LINE = 0.01
CURB_H = 0.15
WALK_TOP = ROAD_TOP + CURB_H


def _road(mb, half=4.0, edges=True):
    mb.box((-half, -half, 0), (half, half, ROAD_TOP), "Asphalt", 0.0)
    if edges:
        for sx in (-1, 1):
            x0, x1 = sorted((sx * 3.55, sx * 3.67))
            mb.box((x0, -half, ROAD_TOP), (x1, half, ROAD_TOP + LINE), "LaneWhite", 0.0)


def road_tile():
    mb = MeshBuilder()
    _road(mb)
    for y0 in (-3.0, 1.0):
        mb.box((-0.07, y0, ROAD_TOP), (0.07, y0 + 2.0, ROAD_TOP + LINE), "SignYellow", 0.0)
    mb.finish("Road")
    collider("Road", (-4, -4, 0), (4, 4, ROAD_TOP))
    return {"size": [8, 8], "surface_y": ROAD_TOP, "lanes_along": "Z (Godot)"}


def crosswalk_tile():
    mb = MeshBuilder()
    _road(mb)
    for i in range(7):
        x = -3.0 + i * 1.0
        mb.box((x - 0.25, -1.5, ROAD_TOP), (x + 0.25, 1.5, ROAD_TOP + LINE), "LaneWhite", 0.0)
    # stop lines, one per approach lane
    mb.box((-3.55, -2.4, ROAD_TOP), (0.0, -2.1, ROAD_TOP + LINE), "LaneWhite", 0.0)
    mb.box((0.0, 2.1, ROAD_TOP), (3.55, 2.4, ROAD_TOP + LINE), "LaneWhite", 0.0)
    mb.finish("Crosswalk")
    collider("Road", (-4, -4, 0), (4, 4, ROAD_TOP))
    return {"size": [8, 8], "surface_y": ROAD_TOP, "stripes_along": "Z (Godot)"}


def sidewalk_tile():
    mb = MeshBuilder()
    curb = 0.25
    # curb stone on the -X edge (faces the road); top flush with the paving
    mb.box((-2.0, -2.0, 0), (-2.0 + curb, 2.0, WALK_TOP), "Concrete", 0.03)
    # 2x2 paving slabs; their bevels draw the joints
    x0 = -2.0 + curb
    for i in range(2):
        for j in range(2):
            xa = x0 + i * (4.0 - curb) / 2
            mb.box((xa, -2.0 + j * 2.0, 0), (xa + (4.0 - curb) / 2, j * 2.0, WALK_TOP - 0.005), "Pavement", 0.025)
    mb.finish("Sidewalk")
    collider("Sidewalk", (-2, -2, 0), (2, 2, WALK_TOP))
    return {"size": [4, 4], "surface_y": round(WALK_TOP, 3), "curb_edge": "-X (Godot)",
            "curb_height_above_road": CURB_H}
