"""
Full Aseprite Asset Pipeline for Project Snow 2D:
  1. Generates layered pixel-art staging frames and manifests (generate_pixel_art.py)
  2. Invokes Aseprite CLI (--batch --script build_aseprite.lua) to assemble real .aseprite files
  3. Re-exports all .aseprite files into PNG spritesheets, hand-socket JSONs, and 2D Normal Maps
"""

from __future__ import annotations

import shutil
from pathlib import Path

from generate_pixel_art import STAGING, generate_all_manifests
from reexport_from_aseprite import ROOT, export_all, run_aseprite

BUILD_LUA = ROOT / "tools" / "aseprite_lua" / "build_aseprite.lua"


def main() -> None:
    if STAGING.exists():
        shutil.rmtree(STAGING)

    manifests = generate_all_manifests()
    print(f"[1/3] Built {len(manifests)} pixel-art manifests")

    for mpath in manifests:
        run_aseprite([
            "--script-param", f"manifest={str(mpath).replace(chr(92), '/')}",
            "--script", str(BUILD_LUA),
        ])
        print(f"[2/3] Built .aseprite from {mpath.name}")

    export_all()
    print("[3/3] Exported spritesheets, socket JSONs, and 2D Normal Maps successfully.")


if __name__ == "__main__":
    main()
