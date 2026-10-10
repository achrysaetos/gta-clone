"""Weapon and ammo pickups. Guns and the bat lie with the barrel (or barrel end)
toward Blender +Y (Godot -Z), origin on the ground under their middle, so a
pickup spinning about its origin stays in place."""
from lib.mesh import MeshBuilder


def shotgun():
    mb = MeshBuilder()
    z = 0.05
    mb.cyl((0.0, -0.06, z + 0.02), 0.014, 0.52, "GunMetal", seg=10, axis="Y")          # barrel
    mb.cyl((0.0, -0.02, z - 0.008), 0.012, 0.40, "GunMetal", seg=8, axis="Y")          # magazine tube
    mb.cbox((0.0, 0.12, z), (0.05, 0.11, 0.05), "Wood", 0.008)                         # pump
    mb.cbox((0.0, -0.13, z + 0.005), (0.045, 0.16, 0.06), "GunMetal", 0.006)            # receiver
    mb.prism([(-0.21, 0.035), (-0.21, -0.01), (-0.45, -0.045), (-0.47, 0.0), (-0.45, 0.035)],
             -0.022, 0.022, "Wood", 0.008)                                              # stock
    mb.finish("Shotgun")
    return {"origin": "ground center"}


def smg():
    mb = MeshBuilder()
    z = 0.06
    mb.cbox((0.0, 0.0, z), (0.045, 0.24, 0.06), "GunMetal", 0.006)                     # body
    mb.cyl((0.0, 0.12, z + 0.01), 0.011, 0.12, "DarkMetal", seg=8, axis="Y")            # barrel
    mb.cbox((0.0, 0.04, z - 0.075), (0.03, 0.04, 0.11), "GunGrip", 0.004)               # magazine
    mb.prism([(-0.05, -0.03), (-0.02, -0.03), (-0.035, -0.10), (-0.065, -0.10)],
             -0.016, 0.016, "GunGrip", 0.004)                                           # grip
    mb.cbox((0.0, -0.17, z + 0.005), (0.02, 0.12, 0.02), "DarkMetal", 0.003)            # folded stock
    mb.finish("SMG")
    return {"origin": "ground center"}


def bat():
    mb = MeshBuilder()
    z = 0.04
    mb.cyl((0.0, -0.40, z), 0.016, 0.30, "Wood", seg=10, axis="Y", r_top=0.022)          # handle
    mb.cyl((0.0, -0.10, z), 0.022, 0.48, "Wood", seg=10, axis="Y", r_top=0.036)          # barrel
    mb.cyl((0.0, -0.42, z), 0.024, 0.03, "Trim", seg=10, axis="Y")                       # knob
    mb.cyl((0.0, -0.38, z), 0.018, 0.12, "GunGrip", seg=10, axis="Y")                    # tape
    mb.finish("Bat")
    return {"origin": "ground center"}


def ammo_box():
    w, d, h = 0.20, 0.13, 0.10
    mb = MeshBuilder()
    mb.box((-w / 2, -d / 2, 0), (w / 2, d / 2, h), "DarkMetal", 0.01)
    mb.box((-w / 2 - 0.004, -d / 2 - 0.004, h - 0.02), (w / 2 + 0.004, d / 2 + 0.004, h), "PaintedMetal", 0.004)
    mb.box((-0.04, -0.012, h), (0.04, 0.012, h + 0.015), "Metal", 0.004)                 # handle
    mb.box((-0.06, -d / 2 - 0.006, 0.03), (0.06, -d / 2, 0.06), "SignYellow", 0.0)      # label
    mb.finish("AmmoBox")
    return {"origin": "ground center"}
