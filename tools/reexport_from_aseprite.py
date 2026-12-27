"""
Re-exports all .aseprite files in assets/aseprite/ via Aseprite CLI + Lua,
parses hand socket markers from the exported sockets spritesheet into JSON,
and generates matching 2D Normal Maps (*_n.png) + dithered radial light texture.
"""

from __future__ import annotations

import argparse
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ASEPRITE_EXE = Path(r"C:\My Programm Files\aseprite_build\aseprite\build\bin\aseprite.exe")
EXPORT_LUA = ROOT / "tools" / "aseprite_lua" / "export_aseprite.lua"
ASEPRITE_DIR = ROOT / "assets" / "aseprite"
SPRITES_OUT = ROOT / "assets" / "sprites_2d"

# Socket colors (RGB)
COL_HAND_R = (255, 0, 255)
COL_HAND_L = (0, 255, 255)
COL_BEHIND = (255, 255, 0)


def run_aseprite(args: List[str]) -> None:
    cmd = [str(ASEPRITE_EXE), "--batch", *args]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(
            f"Aseprite failed (exit {res.returncode}):\nCMD: {' '.join(cmd)}\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"
        )


def parse_sockets_sheet(
    sockets_png: Path, frame_w: int, frame_h: int, frame_count: int, cols: int
) -> List[Dict[str, object]]:
    img = Image.open(sockets_png).convert("RGBA")
    arr = np.array(img)
    out: List[Dict[str, object]] = []

    for idx in range(frame_count):
        col_i = idx % cols
        row_i = idx // cols
        x0 = col_i * frame_w
        y0 = row_i * frame_h
        tile = arr[y0:y0 + frame_h, x0:x0 + frame_w]

        alpha_mask = tile[:, :, 3] > 128
        rgb = tile[:, :, :3]

        hand_r: Optional[List[int]] = None
        hand_l: Optional[List[int]] = None
        behind = False

        r_mask = alpha_mask & (rgb[:, :, 0] > 220) & (rgb[:, :, 1] < 40) & (rgb[:, :, 2] > 220)
        ys, xs = np.where(r_mask)
        if len(xs) > 0:
            hand_r = [int(round(float(xs.mean()))), int(round(float(ys.mean())))]

        l_mask = alpha_mask & (rgb[:, :, 0] < 40) & (rgb[:, :, 1] > 220) & (rgb[:, :, 2] > 220)
        ys, xs = np.where(l_mask)
        if len(xs) > 0:
            hand_l = [int(round(float(xs.mean()))), int(round(float(ys.mean())))]

        b_mask = alpha_mask & (rgb[:, :, 0] > 220) & (rgb[:, :, 1] > 220) & (rgb[:, :, 2] < 40)
        if np.any(b_mask):
            behind = True

        out.append({
            "hand_r": hand_r,
            "hand_l": hand_l,
            "behind": behind,
        })
    return out


def generate_normal_map(
    diffuse_png: Path,
    out_normal_png: Path,
    frame_w: int,
    frame_h: int,
    frame_count: int,
    cols: int,
    is_ground_tile: bool = False,
) -> None:
    """
    Generates a crisp 2D pixel normal map (*_n.png) per frame.
    Uses standard OpenGL / Godot 4 CanvasTexture convention:
      +X right (R > 128), +Y up (G > 128 on top-facing surfaces), +Z toward camera (B > 128).
    """
    img = Image.open(diffuse_png).convert("RGBA")
    arr = np.array(img, dtype=np.float32)
    h_full, w_full, _ = arr.shape
    norm_full = np.zeros((h_full, w_full, 4), dtype=np.uint8)
    norm_full[:, :, 0] = 128
    norm_full[:, :, 1] = 128
    norm_full[:, :, 2] = 255
    norm_full[:, :, 3] = 0

    for idx in range(frame_count):
        col_i = idx % cols
        row_i = idx // cols
        x0 = col_i * frame_w
        y0 = row_i * frame_h
        tile = arr[y0:y0 + frame_h, x0:x0 + frame_w]

        alpha = tile[:, :, 3] > 20.0
        if not np.any(alpha):
            continue

        lum = (0.299 * tile[:, :, 0] + 0.587 * tile[:, :, 1] + 0.114 * tile[:, :, 2]) / 255.0

        if is_ground_tile:
            # Flat isometric ground plane with subtle micro-relief from luminance.
            # Fill outside the diamond mask with mean interior height so tile borders have zero artificial bevel seams.
            mean_lum = float(lum[alpha].mean())
            height = np.where(alpha, lum * 1.0, mean_lum * 1.0)
            strength = 0.65
        else:
            # Compute edge distance inside opaque silhouette for cylindrical/dome volume
            dist = np.zeros((frame_h, frame_w), dtype=np.float32)
            curr = alpha.copy()
            step = 1.0
            while np.any(curr) and step <= 10.0:
                eroded = curr.copy()
                eroded[0, :] = False
                eroded[-1, :] = False
                eroded[:, 0] = False
                eroded[:, -1] = False
                eroded &= np.roll(curr, 1, axis=0)
                eroded &= np.roll(curr, -1, axis=0)
                eroded &= np.roll(curr, 1, axis=1)
                eroded &= np.roll(curr, -1, axis=1)
                ring = curr & (~eroded)
                dist[ring] = step
                curr = eroded
                step += 1.0
            dist[curr] = step

            # Cylindrical horizontal bevel + vertical depth + luminance bump
            height = np.sqrt(np.clip(dist / 6.0, 0.0, 1.0)) * 2.2 + lum * 0.75
            # Slight top-tilted bias so upward light catches shoulders/helmets
            yy = np.linspace(0.5, 0.0, frame_h, dtype=np.float32)[:, None]
            height += yy * 0.4
            strength = 2.0

        if not is_ground_tile:
            height = np.where(alpha, height, 0.0)
        # Central finite differences inside tile
        padded = np.pad(height, 1, mode="edge")
        dx = (padded[1:-1, 2:] - padded[1:-1, :-2]) * 0.5 * strength
        dy = (padded[2:, 1:-1] - padded[:-2, 1:-1]) * 0.5 * strength

        nx = -dx
        ny = dy  # Standard OpenGL normal map: top slope (height increases downward -> dy > 0) -> ny > 0 (G > 128)
        nz = np.ones_like(nx)
        mag = np.sqrt(nx * nx + ny * ny + nz * nz)
        nx /= mag
        ny /= mag
        nz /= mag

        tile_out = np.zeros((frame_h, frame_w, 4), dtype=np.uint8)
        tile_out[:, :, 0] = np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
        tile_out[:, :, 1] = np.clip((ny * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
        tile_out[:, :, 2] = np.clip((nz * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
        tile_out[:, :, 3] = np.where(alpha, 255, 0).astype(np.uint8)

        norm_full[y0:y0 + frame_h, x0:x0 + frame_w] = tile_out

    Image.fromarray(norm_full, "RGBA").save(out_normal_png)


def generate_dithered_light_texture(out_path: Path, size: int = 128) -> None:
    """Generates a stepped + Bayer 4x4 dithered radial light texture for authentic Diablo-1 pixel pools."""
    bayer4 = np.array([
        [0, 8, 2, 10],
        [12, 4, 14, 6],
        [3, 11, 1, 9],
        [15, 7, 13, 5],
    ], dtype=np.float32) / 16.0

    arr = np.zeros((size, size, 4), dtype=np.uint8)
    cx = (size - 1) * 0.5
    cy = (size - 1) * 0.5
    max_r = size * 0.48
    bands = 6.0

    for y in range(size):
        for x in range(size):
            # Slight 2:1 iso squash option? Keep circular so PointLight2D texture_scale can squash if needed
            r = math.hypot(x - cx, y - cy) / max_r
            val = max(0.0, 1.0 - r)
            val = val * val * (3.0 - 2.0 * val)
            # Quantize with subtle Bayer 4x4 dithering between bands
            scaled = val * bands
            base_band = math.floor(scaled)
            frac = scaled - base_band
            thresh = bayer4[y % 4, x % 4]
            q_band = base_band + (1.0 if frac > thresh else 0.0)
            q_val = min(1.0, q_band / bands)
            lum = int(round(q_val * 255.0))
            arr[y, x] = (lum, lum, lum, 255)

    Image.fromarray(arr, "RGBA").save(out_path)


def export_one_aseprite(ase_path: Path) -> None:
    name = ase_path.stem
    out_png = SPRITES_OUT / f"{name}.png"
    out_norm = SPRITES_OUT / f"{name}_n.png"
    out_json = SPRITES_OUT / f"{name}.json"

    with tempfile.TemporaryDirectory() as tmp_dir:
        tmp = Path(tmp_dir)
        sock_png = tmp / f"{name}_sockets.png"
        meta_txt = tmp / f"{name}_meta.txt"

        run_aseprite([
            str(ase_path),
            "--script-param", f"out_png={str(out_png).replace(chr(92), '/')}",
            "--script-param", f"out_sockets_png={str(sock_png).replace(chr(92), '/')}",
            "--script-param", f"out_meta={str(meta_txt).replace(chr(92), '/')}",
            "--script", str(EXPORT_LUA),
        ])

        meta_lines = meta_txt.read_text(encoding="utf-8").splitlines()
        frame_w = 32
        frame_h = 32
        frames = 1
        cols = 1
        has_sockets = False
        durations: List[int] = []
        tags: Dict[str, Dict[str, int]] = {}

        for line in meta_lines:
            if "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k == "FRAME_W":
                frame_w = int(v)
            elif k == "FRAME_H":
                frame_h = int(v)
            elif k == "FRAMES":
                frames = int(v)
            elif k == "COLS":
                cols = int(v)
            elif k == "HAS_SOCKETS":
                has_sockets = (v == "1")
            elif k == "DUR":
                _, ms = v.split("|")
                durations.append(int(ms))
            elif k == "TAG":
                tname, tfrom, tto = v.split("|")
                tags[tname] = {"from": int(tfrom), "to": int(tto)}

        sockets_list: List[Dict[str, object]] = []
        if has_sockets and sock_png.exists():
            sockets_list = parse_sockets_sheet(sock_png, frame_w, frame_h, frames, cols)
        else:
            sockets_list = [{"hand_r": None, "hand_l": None, "behind": False} for _ in range(frames)]

        is_flat = name.startswith("vfx_") or name.startswith("ui_")
        if not is_flat:
            generate_normal_map(
                out_png,
                out_norm,
                frame_w,
                frame_h,
                frames,
                cols,
                is_ground_tile=(name == "iso_tiles"),
            )

        payload = {
            "name": name,
            "frame_w": frame_w,
            "frame_h": frame_h,
            "frames": frames,
            "cols": cols,
            "durations_ms": durations,
            "tags": tags,
            "sockets": sockets_list,
            "has_normal": not is_flat,
        }
        out_json.write_text(json.dumps(payload, indent=2), encoding="utf-8")
        print(f"Exported {name}: {frames} frames ({frame_w}x{frame_h}), tags={len(tags)}, sockets={has_sockets}")


def _print_dry_run(ase_files: List[Path], with_light: bool) -> None:
    print(f"[DRY-RUN] Would export {len(ase_files)} .aseprite file(s) from {ASEPRITE_DIR} -> {SPRITES_OUT}:")
    for ase_path in ase_files:
        stem = ase_path.stem
        is_flat = stem.startswith("vfx_") or stem.startswith("ui_")
        targets = [f"{stem}.png", f"{stem}.json"]
        if not is_flat:
            targets.insert(1, f"{stem}_n.png")
        print(f"  - {ase_path.name} -> {', '.join(targets)}")
    if with_light:
        print(f"  - [light] -> {SPRITES_OUT / 'light_radial_dither.png'}")


def _resolve_only_targets(names: List[str]) -> List[Path]:
    selected: List[Path] = []
    seen: set[str] = set()
    missing: List[str] = []
    for raw in names:
        stem = raw[:-9] if raw.lower().endswith(".aseprite") else raw
        stem = Path(stem).name
        if stem in seen:
            continue
        seen.add(stem)
        candidate = ASEPRITE_DIR / f"{stem}.aseprite"
        if not candidate.exists():
            missing.append(stem)
        else:
            selected.append(candidate)
    if missing:
        raise FileNotFoundError(
            f"Requested .aseprite file(s) not found in {ASEPRITE_DIR}: {', '.join(missing)}"
        )
    return selected


def export_all() -> None:
    SPRITES_OUT.mkdir(parents=True, exist_ok=True)
    ase_files = sorted(ASEPRITE_DIR.glob("*.aseprite"))
    if not ase_files:
        raise FileNotFoundError(f"No .aseprite files found in {ASEPRITE_DIR}")

    for ase_path in ase_files:
        export_one_aseprite(ase_path)

    generate_dithered_light_texture(SPRITES_OUT / "light_radial_dither.png", 128)
    print(f"Generated light_radial_dither.png in {SPRITES_OUT}")


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Safely re-export .aseprite files from assets/aseprite/ into assets/sprites_2d/. "
            "Requires --only or --all; running with no arguments prints help and exits without modifying files."
        )
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--only",
        nargs="+",
        metavar="NAME",
        help="Export only the listed asset stem(s) (e.g. --only hero_warrior weapons).",
    )
    mode.add_argument(
        "--all",
        action="store_true",
        help="Export all .aseprite files in assets/aseprite/ plus light_radial_dither.png.",
    )
    parser.add_argument(
        "--with-light",
        action="store_true",
        help="Also regenerate light_radial_dither.png when using --only.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print what would be exported without running Aseprite or writing files.",
    )
    args = parser.parse_args(argv)

    if not args.all and not args.only:
        parser.print_help()
        return 0

    if args.all:
        ase_files = sorted(ASEPRITE_DIR.glob("*.aseprite"))
        if not ase_files:
            print(f"[ERROR] No .aseprite files found in {ASEPRITE_DIR}", file=sys.stderr)
            return 1
        with_light = True
    else:
        try:
            ase_files = _resolve_only_targets(args.only)
        except FileNotFoundError as exc:
            print(f"[ERROR] {exc}", file=sys.stderr)
            return 1
        with_light = bool(args.with_light)

    if args.dry_run:
        _print_dry_run(ase_files, with_light=with_light)
        return 0

    if args.all:
        export_all()
        return 0

    SPRITES_OUT.mkdir(parents=True, exist_ok=True)
    for ase_path in ase_files:
        export_one_aseprite(ase_path)
    if with_light:
        generate_dithered_light_texture(SPRITES_OUT / "light_radial_dither.png", 128)
        print(f"Generated light_radial_dither.png in {SPRITES_OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
