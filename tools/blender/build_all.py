"""Regenerate every GLB in assets/generated.

  blender -b --factory-startup -P tools/blender/build_all.py [-- name ...]
"""
import json
import random
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))

from lib.bake import bake_scene  # noqa: E402
from lib.mesh import export_glb, reset_scene  # noqa: E402
from registry import SPECS  # noqa: E402

OUT = HERE.parent.parent / "assets" / "generated"


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    OUT.mkdir(parents=True, exist_ok=True)
    meta_path = OUT / "asset_meta.json"
    meta = json.loads(meta_path.read_text()) if meta_path.exists() and argv else {}
    for spec in SPECS:
        if argv and spec.name not in argv:
            continue
        reset_scene()
        random.seed(spec.name)
        info = spec.build() or {}
        if spec.bake:
            bake_scene()
        export_glb(OUT / f"{spec.name}.glb")
        meta[spec.name] = info
        print(f"[build] {spec.name}")
    meta_path.write_text(json.dumps(dict(sorted(meta.items())), indent=2) + "\n")


main()
