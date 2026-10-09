"""Collapse palette materials into one vertex-colored "Palette" material so each
mesh node becomes a single draw surface (plus any kept materials).

Per-corner color attribute "Col" (exported as glTF COLOR_0, linear):
  rgb = palette base color, a = palette roughness.
Metallic is not encoded; the Palette material is dielectric and metals get a
darkened albedo instead.
Glass and emissive materials keep their own surfaces."""
import bpy

from . import palette

PALETTE_MAT = "Palette"
ATTR = "Col"
METAL_DARKEN = 0.6


def is_kept(name):
    """Materials that stay separate: code treats them by name, or they glow."""
    return name == "Glass" or palette.PALETTE[name][3] > 0


def _baked_rgba(name):
    """Palette is dielectric, so metals are darkened to match how they read
    under sky reflections (tuned against the pre-bake contact sheets)."""
    hexcol, rough, metal, _emit = palette.PALETTE[name]
    k = 1.0 - METAL_DARKEN * metal
    return (*(c * k for c in palette.hex_to_linear(hexcol)), rough)


def _palette_material():
    mat = bpy.data.materials.get(PALETTE_MAT)
    if mat:
        return mat
    mat = bpy.data.materials.new(PALETTE_MAT)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    col = nt.nodes.new("ShaderNodeVertexColor")
    col.layer_name = ATTR
    nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.8
    bsdf.inputs["Metallic"].default_value = 0.0
    mat.use_backface_culling = True   # exported as doubleSided=false; baked meshes are closed
    return mat


def bake_scene():
    """Rewrite every visual mesh in the scene: baked faces -> slot 0 "Palette"."""
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or obj.name.endswith("-colonly") or not obj.data.materials:
            continue
        me = obj.data
        old = [m.name for m in me.materials]
        kept = [n for n in old if is_kept(n)]
        baked = [n for n in old if not is_kept(n)]
        new_slots = ([PALETTE_MAT] if baked else []) + kept
        attr = me.color_attributes.new(ATTR, "FLOAT_COLOR", "CORNER")
        slot_of = {n: new_slots.index(PALETTE_MAT if not is_kept(n) else n) for n in old}
        rgba_of = {n: (1.0, 1.0, 1.0, 1.0) if is_kept(n) else _baked_rgba(n) for n in old}
        face_names = [old[p.material_index] for p in me.polygons]
        me.materials.clear()   # also resets every face's material_index, so reassign after
        for n in new_slots:
            me.materials.append(_palette_material() if n == PALETTE_MAT else palette.material(n))
        for poly, name in zip(me.polygons, face_names):
            poly.material_index = slot_of[name]
            for li in poly.loop_indices:
                attr.data[li].color = rgba_of[name]
        me.color_attributes.active_color = attr
