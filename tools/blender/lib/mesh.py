"""Geometry helpers. A MeshBuilder accumulates primitives (each tagged with a
palette material) into one bmesh, then becomes one named object.

Blender convention used by every builder: Z up, meters, asset front faces +Y
(which the glTF exporter turns into Godot -Z)."""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

from . import palette

BEVEL = 0.03


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


class MeshBuilder:
    def __init__(self):
        self.bm = bmesh.new()
        self.mats = []

    def _mat_index(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def _merge(self, tmp, mat, matrix=None, smooth=False, bevel=0.0):
        if bevel > 0:
            bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=bevel, offset_type="OFFSET",
                            segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
        if matrix is not None:
            bmesh.ops.transform(tmp, matrix=matrix, verts=tmp.verts)
        idx = self._mat_index(mat) if mat else 0
        for f in tmp.faces:
            f.material_index = idx
            f.smooth = smooth
        me = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(me)
        tmp.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        return self

    # ---- primitives -------------------------------------------------------
    def box(self, lo, hi, mat, bevel=BEVEL, matrix=None):
        lo, hi = (Vector(map(min, lo, hi)), Vector(map(max, lo, hi)))
        size = hi - lo
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        bmesh.ops.transform(tmp, verts=tmp.verts,
                            matrix=Matrix.Translation((lo + hi) / 2) @ Matrix.Diagonal((*size, 1)))
        bevel = min(bevel, min(size) * 0.3)
        return self._merge(tmp, mat, matrix, bevel=bevel)

    def cbox(self, center, size, mat, bevel=BEVEL, matrix=None):
        c, s = Vector(center), Vector(size) / 2
        return self.box(c - s, c + s, mat, bevel, matrix)

    def tbox(self, base, size_bot, size_top, height, mat, bevel=BEVEL, top_shift=(0, 0), matrix=None):
        """Tapered box: rectangle `size_bot` at base (x, y, z) to `size_top` at z + height."""
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        for v in tmp.verts:
            top = v.co.z > 0
            sx, sy = size_top if top else size_bot
            dx, dy = top_shift if top else (0, 0)
            v.co = Vector((base[0] + v.co.x * sx + dx, base[1] + v.co.y * sy + dy,
                           base[2] + (height if top else 0)))
        bevel = min(bevel, min(*size_bot, *size_top, height) * 0.3)
        return self._merge(tmp, mat, matrix, bevel=bevel)

    def cyl(self, base, radius, height, mat, seg=12, axis="Z", r_top=None, bevel=0.0,
            smooth=True, matrix=None):
        """Cylinder/frustum from `base` along +axis by `height`."""
        tmp = bmesh.new()
        r_top = radius if r_top is None else r_top
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=seg,
                              radius1=radius, radius2=r_top, depth=height)
        bmesh.ops.translate(tmp, verts=tmp.verts, vec=(0, 0, height / 2))
        if bevel > 0:
            bmesh.ops.bevel(tmp, geom=[e for e in tmp.edges if not _is_side_edge(e)],
                            offset=bevel, segments=1, profile=0.5, affect="EDGES",
                            clamp_overlap=True)
        rot = {"Z": Matrix.Identity(4), "X": Matrix.Rotation(math.pi / 2, 4, "Y"),
               "Y": Matrix.Rotation(-math.pi / 2, 4, "X")}[axis]
        m = Matrix.Translation(base) @ rot
        bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts)
        for f in tmp.faces:
            f.smooth = smooth and len(f.verts) == 4
        return self._merge_keep_smooth(tmp, mat, matrix)

    def _merge_keep_smooth(self, tmp, mat, matrix):
        if matrix is not None:
            bmesh.ops.transform(tmp, matrix=matrix, verts=tmp.verts)
        idx = self._mat_index(mat)
        for f in tmp.faces:
            f.material_index = idx
        me = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(me)
        tmp.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        return self

    def sphere(self, center, radius, mat, subdiv=1, scale=(1, 1, 1), smooth=False, matrix=None):
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=radius)
        m = Matrix.Translation(center) @ Matrix.Diagonal((*scale, 1))
        bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts)
        for f in tmp.faces:
            f.smooth = smooth
        return self._merge_keep_smooth(tmp, mat, matrix)

    def prism(self, profile, x0, x1, mat, bevel=BEVEL, matrix=None):
        """Extrude a (Y, Z) polygon along X from x0 to x1."""
        return self._extrude([(x0, y, z) for y, z in profile], (x1 - x0, 0, 0), mat, bevel, matrix)

    def extrude_xy(self, poly, z0, z1, mat, bevel=BEVEL, matrix=None):
        """Extrude an (X, Y) polygon upward from z0 to z1."""
        return self._extrude([(x, y, z0) for x, y in poly], (0, 0, z1 - z0), mat, bevel, matrix)

    def _extrude(self, ring, offset, mat, bevel, matrix):
        # Faces are built explicitly in ring order: bmesh.ops.extrude_face_region
        # emits side faces in a different order each run, which breaks byte-stable GLBs.
        tmp = bmesh.new()
        a = [tmp.verts.new(co) for co in ring]
        b = [tmp.verts.new(Vector(co) + Vector(offset)) for co in ring]
        n = len(ring)
        tmp.faces.new(a)
        tmp.faces.new(list(reversed(b)))
        for i in range(n):
            j = (i + 1) % n
            tmp.faces.new((a[i], b[i], b[j], a[j]))
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        return self._merge(tmp, mat, matrix, bevel=bevel)

    # ---- output -----------------------------------------------------------
    def finish(self, name, parent=None, location=(0, 0, 0)):
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(palette.material(m) if m else None)
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        obj.location = location
        if parent is not None:
            obj.parent = parent
        return obj


def _is_side_edge(e):
    a, b = e.verts
    return abs(a.co.x - b.co.x) < 1e-6 and abs(a.co.y - b.co.y) < 1e-6


def collider(name, lo, hi, parent=None):
    """Unbeveled, material-less box. The -colonly suffix makes Godot build a
    StaticBody3D named `<name>Col` from it and drop the visual mesh. The Col
    suffix keeps body names from clashing with visual nodes (Godot would
    otherwise rename the body to @StaticBody3D@N)."""
    mb = MeshBuilder()
    mb.box(lo, hi, None, bevel=0.0)
    return mb.finish(f"{name}Col-colonly", parent=parent)


def empty(name, parent=None, location=(0, 0, 0)):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = location
    obj.parent = parent
    return obj


def export_glb(path):
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", export_yup=True, export_apply=True,
        export_materials="EXPORT", export_cameras=False, export_lights=False,
        export_extras=False, export_animations=False, export_skins=False,
        export_morph=False, export_tangents=False, use_selection=False)
