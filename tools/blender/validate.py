"""Re-import every exported GLB and check it against its AssetSpec.

  blender -b --factory-startup -P tools/blender/validate.py

Writes assets/generated/validation.json; exits 1 if any asset fails.
"""
import json
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))

from lib.bake import PALETTE_MAT, is_kept  # noqa: E402
from lib.palette import PALETTE  # noqa: E402
from registry import SPECS  # noqa: E402

OUT = HERE.parent.parent / "assets" / "generated"
EPS = 0.01


def is_collider(obj):
    return obj.name.endswith("-colonly")


def check(spec):
    errors = []
    path = OUT / f"{spec.name}.glb"
    if not path.exists():
        return {"ok": False, "errors": ["missing GLB"]}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    bpy.context.view_layer.update()
    objs = list(bpy.context.scene.objects)

    for o in objs:
        rot = o.rotation_quaternion if o.rotation_mode == "QUATERNION" else o.rotation_euler.to_quaternion()
        if any(abs(s - 1) > 1e-4 for s in o.scale):
            errors.append(f"{o.name}: unapplied/negative scale {tuple(round(s, 3) for s in o.scale)}")
        if rot.angle > 1e-4:
            errors.append(f"{o.name}: unapplied rotation")

    names = {o.name for o in objs}
    for n in spec.nodes:
        if n not in names:
            errors.append(f"missing node '{n}'")

    visual = [o for o in objs if o.type == "MESH" and not is_collider(o)]
    cols = [o for o in objs if o.type == "MESH" and is_collider(o)]
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    tris = 0
    mats = set()
    for o in visual:
        me = o.data
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        mats.update(m.name for m in me.materials if m)
        for v in me.vertices:
            w = o.matrix_world @ v.co
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))

    if tris > spec.tris:
        errors.append(f"triangles {tris} > budget {spec.tris}")
    if len(mats) > spec.mats:
        errors.append(f"materials {len(mats)} > {spec.mats}")
    unknown = sorted(m for m in mats if m not in PALETTE and m != PALETTE_MAT)
    if unknown:
        errors.append(f"materials not in shared palette: {unknown}")
    surfaces = {o.name: [m.name for m in o.data.materials if m] for o in visual}
    for name, ms in surfaces.items():
        if spec.bake:
            loose = [m for m in ms if m != PALETTE_MAT and not is_kept(m)]
            if loose or ms.count(PALETTE_MAT) > 1:
                errors.append(f"{name}: baked mesh must be 1 Palette surface + Glass/emissive, got {ms}")
            if PALETTE_MAT in ms and not bpy.data.objects[name].data.color_attributes:
                errors.append(f"{name}: Palette surface without vertex colors")
        elif PALETTE_MAT in ms:
            errors.append(f"{name}: Palette material on an unbaked asset")
    if spec.bake and mats - {PALETTE_MAT} != set(spec.kept):
        errors.append(f"kept materials {sorted(mats - {PALETTE_MAT})} != expected {sorted(spec.kept)}")
    if not (spec.colliders[0] <= len(cols) <= spec.colliders[1]):
        errors.append(f"collider count {len(cols)} not in {spec.colliders}")
    for c in cols:
        corners = {tuple(round(x, 4) for x in v.co) for v in c.data.vertices}
        if len(corners) != 8:
            errors.append(f"{c.name}: collider is not a simple box ({len(corners)} corners)")
        if c.data.materials and any(c.data.materials):
            errors.append(f"{c.name}: collider has materials")
    godot_names = [o.name.removesuffix("-colonly") for o in objs]
    clashes = sorted({n for n in godot_names if godot_names.count(n) > 1})
    if clashes:
        errors.append(f"node names clash in Godot after suffix stripping: {clashes}")
    size = hi - lo
    size.z = hi.z - min(lo.z, 0.0)  # height above ground for assets that float (car body)
    if spec.min_z is not None and abs(lo.z - spec.min_z) > EPS:
        errors.append(f"min Z {lo.z:.3f} != {spec.min_z}")
    if spec.center_xy:
        # the collision footprint defines the base when present (awnings may overhang)
        if cols:
            pts = [c.matrix_world @ v.co for c in cols for v in c.data.vertices]
            xs, ys = [p.x for p in pts], [p.y for p in pts]
            cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
        else:
            cx, cy = (lo.x + hi.x) / 2, (lo.y + hi.y) / 2
        if abs(cx) > 0.05 or abs(cy) > 0.05:
            errors.append(f"XY not centered on origin (center {cx:.3f}, {cy:.3f})")
    if spec.size:
        for axis, want, got in zip("xyz", spec.size, size):
            if abs(want - got) > spec.size_tol * max(want, 0.2):
                errors.append(f"size {axis} {got:.2f} m, expected ~{want}")
    return {
        "ok": not errors, "errors": errors, "tris": tris, "tri_budget": spec.tris,
        "materials": sorted(mats), "colliders": len(cols),
        "surfaces": sum(len(v) for v in surfaces.values()),
        "bbox_min": [round(c, 3) for c in lo], "bbox_max": [round(c, 3) for c in hi],
        "size": [round(c, 3) for c in size], "notes": spec.notes,
    }


def main():
    report = {s.name: check(s) for s in SPECS}
    (OUT / "validation.json").write_text(json.dumps(report, indent=2) + "\n")
    failed = [n for n, r in report.items() if not r["ok"]]
    for n, r in report.items():
        status = "OK  " if r["ok"] else "FAIL"
        print(f"[validate] {status} {n:22s} tris={r.get('tris', '-'):>5} surf={r.get('surfaces', '-'):>3} "
              f"size={r.get('size')}")
        for e in r["errors"]:
            print(f"           - {e}")
    print(f"[validate] {len(report) - len(failed)}/{len(report)} passed")
    sys.exit(1 if failed else 0)


main()
