"""Import settings for baked GLBs (those with a "Palette" material):
- point Palette at the shared external material with vertex color as albedo.
  Godot's glTF importer leaves vertex_color_use_as_albedo off, so without
  this baked assets render white.
- turn off import-time LOD generation. Simplifying one merged surface erases
  detail that per-material surfaces kept (storefront canopies lost their shading).

  python3 tools/blender/godot_import.py    # after a first `godot --import`

Idempotent: rewrites only the _subresources line of each *.glb.import.
Run `godot --headless --path . --import` again afterwards to apply."""
import json
import struct
from pathlib import Path

GEN = Path(__file__).resolve().parents[2] / "assets" / "generated"
EXTERNAL = "res://assets/generated/palette_material.tres"
BAKED = {"materials": {"Palette": {"use_external/enabled": True, "use_external/fallback_path": EXTERNAL,
                                    "use_external/path": EXTERNAL}}}
KEY = "_subresources="


def glb_materials(path):
    data = path.read_bytes()
    n = struct.unpack("<I", data[12:16])[0]
    return {m.get("name") for m in json.loads(data[20:20 + n]).get("materials", [])}


def subresources_span(text):
    """(start, end) of the _subresources value; Godot writes it multi-line."""
    start = text.index("\n" + KEY) + 1 + len(KEY)
    depth = 0
    for i in range(start, len(text)):
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        if depth == 0:
            return start, i + 1
    raise ValueError("unbalanced _subresources")


def main():
    changed = 0
    for glb in sorted(GEN.glob("*.glb")):
        imp = glb.with_name(glb.name + ".import")
        if not imp.exists():
            raise SystemExit(f"{imp.name} missing: run godot --import first")
        want = BAKED if "Palette" in glb_materials(glb) else {}
        text = imp.read_text()
        a, b = subresources_span(text)
        new = text if json.loads(text[a:b]) == want else text[:a] + json.dumps(want) + text[b:]
        lods = "false" if want else "true"
        new = "\n".join(f"meshes/generate_lods={lods}" if ln.startswith("meshes/generate_lods=") else ln
                        for ln in new.split("\n"))
        if new != text:
            imp.write_text(new)
            changed += 1
    print(f"[godot_import] {changed} import files updated")


main()
