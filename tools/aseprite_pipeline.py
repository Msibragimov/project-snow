"""
Full Aseprite Asset Pipeline for Project Snow 2D:
  1. Generates layered pixel-art staging frames and manifests (generate_pixel_art.py)
  2. Invokes Aseprite CLI (--batch --script build_aseprite.lua) to assemble real .aseprite files
  3. Re-exports all .aseprite files into PNG spritesheets, hand-socket JSONs, and 2D Normal Maps

Pass --only-new to skip rebuilding .aseprite files that already exist on disk (protects manual edits).
"""

from __future__ import annotations

import argparse
import shutil
from pathlib import Path

from generate_pixel_art import STAGING, generate_all_manifests
from reexport_from_aseprite import ROOT, export_all, run_aseprite

BUILD_LUA = ROOT / "tools" / "aseprite_lua" / "build_aseprite.lua"


def _manifest_output_path(mpath: Path) -> Path | None:
    for line in mpath.read_text(encoding="utf-8").splitlines():
        if line.startswith("OUT|"):
            return Path(line.split("|", 1)[1].strip())
    return None


def main() -> None:
    parser = argparse.ArgumentParser(description="Build .aseprite files and export 2D spritesheets.")
    parser.add_argument(
        "--only-new",
        action="store_true",
        help="Skip rebuilding .aseprite files that already exist on disk.",
    )
    args = parser.parse_args()

    if STAGING.exists():
        shutil.rmtree(STAGING)

    manifests = generate_all_manifests()
    print(f"[1/3] Built {len(manifests)} pixel-art manifests")

    built_count = 0
    skipped_count = 0
    for mpath in manifests:
        out_ase = _manifest_output_path(mpath)
        if args.only_new and out_ase is not None and out_ase.exists():
            skipped_count += 1
            print(f"[2/3] Skipped existing {out_ase.name} (--only-new)")
            continue
        run_aseprite([
            "--script-param", f"manifest={str(mpath).replace(chr(92), '/')}",
            "--script", str(BUILD_LUA),
        ])
        built_count += 1
        print(f"[2/3] Built .aseprite from {mpath.name}")

    export_all()
    print(
        f"[3/3] Built {built_count}, skipped {skipped_count}; exported spritesheets, socket JSONs, and 2D Normal Maps."
    )


if __name__ == "__main__":
    main()
