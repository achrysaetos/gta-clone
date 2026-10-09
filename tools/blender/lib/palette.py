"""Shared material palette. Every asset pulls materials from here by name, so
Godot sees the same material names everywhere and can override them per name."""
import bpy

# name: (sRGB hex, roughness, metallic, emission strength)
PALETTE = {
    # urban base
    "Concrete": ("#b8b0a2", 0.9, 0.0, 0.0),
    "ConcreteDark": ("#8f897e", 0.9, 0.0, 0.0),
    "Asphalt": ("#3a3c40", 0.95, 0.0, 0.0),
    "Brick": ("#9a5a46", 0.85, 0.0, 0.0),
    "BrickDark": ("#7a4638", 0.85, 0.0, 0.0),
    "Plaster": ("#d6cdbd", 0.85, 0.0, 0.0),
    "Stucco": ("#c9b79a", 0.85, 0.0, 0.0),
    "Pavement": ("#9a948a", 0.9, 0.0, 0.0),
    "RoofMembrane": ("#6e6c69", 0.9, 0.0, 0.0),
    "FloorTile": ("#cfc8ba", 0.6, 0.0, 0.0),
    "Teal": ("#3f7f86", 0.6, 0.0, 0.0),
    "CanvasMuted": ("#7d5f50", 0.8, 0.0, 0.0),
    "SignYellow": ("#e8b83a", 0.5, 0.0, 0.0),
    "AccentRed": ("#c2463a", 0.5, 0.0, 0.0),
    "LaneWhite": ("#e4e0d4", 0.8, 0.0, 0.0),
    # glass / light
    "Glass": ("#8fa6b1", 0.3, 0.0, 0.0),
    "WindowDark": ("#3b4a55", 0.35, 0.0, 0.0),
    "LampGlow": ("#ffd98c", 0.4, 0.0, 4.0),
    "Headlight": ("#f6edc4", 0.2, 0.0, 0.0),
    "Taillight": ("#b3261e", 0.3, 0.0, 0.0),
    # metals / plastics
    "Metal": ("#9a9ea3", 0.35, 1.0, 0.0),
    "DarkMetal": ("#3e4246", 0.5, 0.7, 0.0),
    "PaintedMetal": ("#4d5d61", 0.6, 0.3, 0.0),
    "Trim": ("#25272a", 0.6, 0.0, 0.0),
    "Rubber": ("#1f2022", 0.9, 0.0, 0.0),
    "Appliance": ("#e3e2dc", 0.4, 0.0, 0.0),
    # vehicle
    "CarPaint": ("#5e7c8c", 0.35, 0.2, 0.0),
    "Tire": ("#1f2022", 0.9, 0.0, 0.0),
    "Hub": ("#a9adb2", 0.3, 1.0, 0.0),
    # character
    "Skin": ("#c79a7c", 0.7, 0.0, 0.0),
    "Shirt": ("#3f7f86", 0.8, 0.0, 0.0),
    "Pants": ("#3b4254", 0.85, 0.0, 0.0),
    "Shoes": ("#2b2725", 0.7, 0.0, 0.0),
    "Hair": ("#3a2a20", 0.8, 0.0, 0.0),
    # weapon
    "GunMetal": ("#2e3034", 0.4, 0.8, 0.0),
    "GunGrip": ("#1c1c1e", 0.8, 0.0, 0.0),
    # nature
    "Foliage": ("#5f7d45", 0.85, 0.0, 0.0),
    "FoliageDark": ("#4b6638", 0.85, 0.0, 0.0),
    "Bark": ("#5a4636", 0.9, 0.0, 0.0),
    "Soil": ("#4a3e33", 0.95, 0.0, 0.0),
    "Wood": ("#8a6a4a", 0.75, 0.0, 0.0),
    # goods / pickups (saturated accents: interactables)
    "Cardboard": ("#b08a5c", 0.85, 0.0, 0.0),
    "GoodsBlue": ("#3c6ea8", 0.5, 0.0, 0.0),
    "GoodsGreen": ("#5c9a4a", 0.5, 0.0, 0.0),
    "GoodsWhite": ("#ece8de", 0.5, 0.0, 0.0),
    "CashGreen": ("#79a86a", 0.7, 0.0, 0.0),
    "PaperBand": ("#efe6c8", 0.7, 0.0, 0.0),
    "Gold": ("#e0b44a", 0.35, 0.8, 0.0),
    "VelvetNavy": ("#22305a", 0.8, 0.0, 0.0),
    "MedWhite": ("#f2f0ea", 0.5, 0.0, 0.0),
    # street furniture
    "ConeOrange": ("#e0662e", 0.6, 0.0, 0.0),
    "HydrantRed": ("#b8352c", 0.5, 0.2, 0.0),
    "BinGreen": ("#3e5b4b", 0.6, 0.2, 0.0),
    "DumpsterGreen": ("#2f5a48", 0.6, 0.3, 0.0),
    "NewsBlue": ("#2f5f9a", 0.5, 0.2, 0.0),
}


def _srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear(h):
    h = h.lstrip("#")
    return tuple(_srgb_to_linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4))


def material(name):
    """Return the shared material, creating it on first use in this file."""
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    hexcol, rough, metal, emit = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    rgb = hex_to_linear(hexcol)
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    mat.diffuse_color = (*rgb, 1.0)
    return mat
