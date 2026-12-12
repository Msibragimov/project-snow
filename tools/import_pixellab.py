"""
Imports PixelLab v3 character / Paperdoll / animation exports (ZIP archive or extracted folder)
into assets/sprites_2d/<name>.png, <name>_n.png, and <name>.json compatible with SpriteRig2D.

Usage examples:
  python tools/import_pixellab.py path/to/hero_base.zip --name hero_north --size 48
  python tools/import_pixellab.py path/to/hero_iron_armor.zip --name armor_iron --size 48 --paperdoll-layer
  python tools/import_pixellab.py path/to/ash_knight.zip --name enemy_ash_knight --size 64
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
import tempfile
import zipfile
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from PIL import Image

TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parent
DEFAULT_OUT_DIR = ROOT / "assets" / "sprites_2d"

if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

from reexport_from_aseprite import generate_normal_map  # noqa: E402

# IsoMath.dir_to_8way uses 5 canonical directions and mirrors sw/w/nw via flip_h.
DIR_MAP: Dict[str, str] = {
    "south": "s",
    "s": "s",
    "south-east": "se",
    "southeast": "se",
    "south_east": "se",
    "se": "se",
    "east": "e",
    "e": "e",
    "north-east": "ne",
    "northeast": "ne",
    "north_east": "ne",
    "ne": "ne",
    "north": "n",
    "n": "n",
}

DIR_ORDER: List[str] = ["s", "se", "e", "ne", "n"]

POSE_ALIASES: Dict[str, str] = {
    "rotations": "idle",
    "idle": "idle",
    "breathing-idle": "idle",
    "breathing_idle": "idle",
    "fight-stance": "idle",
    "fight_stance": "idle",
    "combat-idle": "idle",
    "combat_idle": "idle",
    "walk": "walk",
    "walking": "walk",
    "walking-4-frames": "walk",
    "walking-6-frames": "walk",
    "run": "walk",
    "running": "walk",
    "attack": "attack",
    "slash": "attack",
    "sword-slash": "attack",
    "cross-punch": "attack",
    "lead-jab": "attack",
    "windup": "windup_cleave",
    "windup-cleave": "windup_cleave",
    "windup_cleave": "windup_cleave",
    "windup-slam": "windup_slam",
    "windup_slam": "windup_slam",
    "windup-aim": "windup_aim",
    "windup_aim": "windup_aim",
    "block": "block",
    "guard": "block",
    "shield-block": "block",
    "parry": "block",
    "dodge": "dodge",
    "roll": "dodge",
    "dash": "dodge",
    "stagger": "stagger",
    "hit": "stagger",
    "hurt": "stagger",
    "taking-punch": "stagger",
    "death": "death",
    "falling-back-death": "death",
    "falling_back_death": "death",
    "kneel": "kneel",
    "crouch": "kneel",
    "meditate": "meditate",
    "sit": "meditate",
    "use-item": "use_item",
    "use_item": "use_item",
    "drink": "use_item",
}

POSE_ORDER: List[str] = [
    "idle",
    "walk",
    "attack",
    "windup_cleave",
    "windup_slam",
    "windup_aim",
    "block",
    "dodge",
    "stagger",
    "kneel",
    "meditate",
    "use_item",
    "death",
]


def parse_size(raw: str) -> Tuple[int, int]:
    cleaned = raw.lower().strip()
    if "x" in cleaned:
        w_s, h_s = cleaned.split("x", 1)
        return int(w_s), int(h_s)
    val = int(cleaned)
    return val, val


def natural_sort_key(path: Path) -> List[object]:
    parts = re.split(r"(\d+)", path.stem.lower())
    return [int(p) if p.isdigit() else p for p in parts]


def map_pose_name(raw_pose: str, custom_map: Dict[str, str]) -> str:
    key = raw_pose.strip().lower()
    if key in custom_map:
        return custom_map[key]
    if key in POSE_ALIASES:
        return POSE_ALIASES[key]
    return key.replace("-", "_")


def default_socket_for(pose: str, d_code: str, fw: int, fh: int) -> Dict[str, object]:
    """Provides reasonable hand sockets anchored to bottom-center SpriteRig2D space."""
    cx = fw // 2
    cy = int(round(fh * 0.56))
    dx = max(4, int(round(fw * 0.16)))
    dy = max(2, int(round(fh * 0.08)))

    if d_code == "s":
        hr, hl = [cx - dx, cy + dy], [cx + dx, cy + dy]
    elif d_code == "se":
        hr, hl = [cx - dx // 2, cy + dy], [cx + dx, cy]
    elif d_code == "e":
        hr, hl = [cx + dx // 2, cy + dy // 2], [cx + dx, cy - dy // 2]
    elif d_code == "ne":
        hr, hl = [cx + dx, cy], [cx - dx // 2, cy - dy]
    else:  # "n"
        hr, hl = [cx + dx, cy - dy], [cx - dx, cy - dy]

    if pose == "block":
        hr[1] -= 2
        hl[1] -= 3

    return {
        "hand_r": hr,
        "hand_l": hl,
        "behind": d_code in ("n", "ne"),
    }


def collect_frames_from_dir(
    root_dir: Path, custom_map: Dict[str, str]
) -> Dict[Tuple[str, str], List[Path]]:
    """
    Scans a PixelLab export directory for rotations and animations:
      - rotations/<direction>.png
      - animations/<anim_name>/<direction>/*.png
      - <anim_name>/<direction>/*.png
    Returns mapping {(pose_name, dir_code): [sorted frame Paths]}.
    """
    collected: Dict[Tuple[str, str], List[Path]] = {}
    pngs = sorted(root_dir.rglob("*.png"), key=natural_sort_key)
    for png in pngs:
        if png.name.endswith("_n.png"):
            continue
        rel = png.relative_to(root_dir)
        parts = [p.lower() for p in rel.parts]

        # Pattern A: rotations/south.png or .../rotations/south-east.png
        if "rotations" in parts:
            rot_idx = parts.index("rotations")
            if rot_idx + 1 < len(parts):
                dir_stem = Path(parts[-1]).stem
                d_code = DIR_MAP.get(dir_stem)
                if d_code:
                    # Store under a fallback key so animated idle overrides static rotations if present
                    key = ("__rotations__", d_code)
                    collected.setdefault(key, []).append(png)
            continue

        # Pattern B: animations/<anim>/<direction>/<frame>.png or <anim>/<direction>/<frame>.png
        start_idx = parts.index("animations") + 1 if "animations" in parts else 0
        rem = parts[start_idx:]
        if len(rem) >= 3:
            raw_pose = rem[0]
            dir_dir = rem[1]
            d_code = DIR_MAP.get(dir_dir)
            if d_code:
                pose = map_pose_name(raw_pose, custom_map)
                collected.setdefault((pose, d_code), []).append(png)
                continue

        # Pattern C: flat file <pose>_<dir>_<idx>.png or <pose>_<dir>.png
        stem = png.stem.lower()
        m = re.match(r"^(.+?)_(south-east|north-east|south|east|north|se|ne|s|e|n)(?:_(\d+))?$", stem)
        if m:
            raw_pose, raw_dir = m.group(1), m.group(2)
            d_code = DIR_MAP.get(raw_dir)
            if d_code:
                pose = map_pose_name(raw_pose, custom_map)
                collected.setdefault((pose, d_code), []).append(png)

    # Promote static rotations to "idle" for any direction that lacks an animated idle
    for d_code in DIR_ORDER:
        rot_frames = collected.pop(("__rotations__", d_code), None)
        if rot_frames and ("idle", d_code) not in collected:
            collected[("idle", d_code)] = rot_frames[:1]

    for k in list(collected.keys()):
        collected[k] = sorted(collected[k], key=natural_sort_key)

    return collected


def fit_frame_to_canvas(src: Image.Image, target_w: int, target_h: int) -> Image.Image:
    """Places a PixelLab frame centered on a target RGBA canvas, cropping safely if oversized."""
    rgba = src.convert("RGBA")
    sw, sh = rgba.size
    if sw == target_w and sh == target_h:
        return rgba

    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    # Anchor horizontally centered, vertically slightly bottom-aligned so feet stay consistent
    dx = (target_w - sw) // 2
    dy = (target_h - sh) // 2

    src_x0 = max(0, -dx)
    src_y0 = max(0, -dy)
    dst_x0 = max(0, dx)
    dst_y0 = max(0, dy)
    copy_w = min(sw - src_x0, target_w - dst_x0)
    copy_h = min(sh - src_y0, target_h - dst_y0)

    if copy_w > 0 and copy_h > 0:
        crop = rgba.crop((src_x0, src_y0, src_x0 + copy_w, src_y0 + copy_h))
        canvas.paste(crop, (dst_x0, dst_y0))
    return canvas


def build_spritesheet(
    collected: Dict[Tuple[str, str], List[Path]],
    out_dir: Path,
    name: str,
    frame_w: int,
    frame_h: int,
    cols: int,
    fps: float,
    is_paperdoll_layer: bool,
    copy_sockets_json: Optional[Path] = None,
) -> Tuple[Path, Path, Path]:
    if not collected:
        raise RuntimeError("No matching PixelLab PNG frames were found (expected rotations/ or animations/<pose>/<dir>/).")

    ordered_poses = [p for p in POSE_ORDER if any(pose == p for pose, _ in collected.keys())]
    extra_poses = sorted({pose for pose, _ in collected.keys() if pose not in ordered_poses})
    all_poses = ordered_poses + extra_poses

    frames: List[Image.Image] = []
    tags: Dict[str, Dict[str, int]] = {}
    sockets: List[Dict[str, object]] = []
    durations_ms: List[int] = []
    frame_dur_ms = max(40, int(round(1000.0 / max(1.0, fps))))

    donor_meta: Dict[str, object] = {}
    if copy_sockets_json and copy_sockets_json.exists():
        donor_meta = json.loads(copy_sockets_json.read_text(encoding="utf-8"))

    for pose in all_poses:
        for d_code in DIR_ORDER:
            paths = collected.get((pose, d_code))
            if not paths:
                continue
            full_tag = f"{pose}_{d_code}"
            f_from = len(frames)
            donor_tag = donor_meta.get("tags", {}).get(full_tag) if donor_meta else None
            donor_sockets = donor_meta.get("sockets", []) if donor_meta else []

            for local_idx, p in enumerate(paths):
                with Image.open(p) as im:
                    frames.append(fit_frame_to_canvas(im, frame_w, frame_h))
                durations_ms.append(frame_dur_ms)
                if is_paperdoll_layer:
                    sockets.append({"hand_r": None, "hand_l": None, "behind": False})
                elif donor_tag and isinstance(donor_tag, dict):
                    df = int(donor_tag.get("from", 0))
                    dt = int(donor_tag.get("to", df))
                    d_len = max(1, dt - df + 1)
                    d_idx = df + (local_idx % d_len)
                    if d_idx < len(donor_sockets):
                        sockets.append(donor_sockets[d_idx])
                    else:
                        sockets.append(default_socket_for(pose, d_code, frame_w, frame_h))
                else:
                    sockets.append(default_socket_for(pose, d_code, frame_w, frame_h))

            f_to = len(frames) - 1
            tags[full_tag] = {"from": f_from, "to": f_to}

    frame_count = len(frames)
    if frame_count == 0:
        raise RuntimeError("No frames built after filtering directions.")

    cols = max(1, min(cols, frame_count))
    rows = int(math.ceil(frame_count / float(cols)))
    sheet = Image.new("RGBA", (cols * frame_w, rows * frame_h), (0, 0, 0, 0))
    for idx, tile in enumerate(frames):
        col_i = idx % cols
        row_i = idx // cols
        sheet.paste(tile, (col_i * frame_w, row_i * frame_h))

    out_dir.mkdir(parents=True, exist_ok=True)
    out_png = out_dir / f"{name}.png"
    out_norm = out_dir / f"{name}_n.png"
    out_json = out_dir / f"{name}.json"

    sheet.save(out_png)
    generate_normal_map(
        diffuse_png=out_png,
        out_normal_png=out_norm,
        frame_w=frame_w,
        frame_h=frame_h,
        frame_count=frame_count,
        cols=cols,
        is_ground_tile=False,
    )

    payload = {
        "name": name,
        "frame_w": frame_w,
        "frame_h": frame_h,
        "frames": frame_count,
        "cols": cols,
        "durations_ms": durations_ms,
        "tags": tags,
        "sockets": sockets,
        "has_normal": True,
        "paperdoll_layer": is_paperdoll_layer,
    }
    out_json.write_text(json.dumps(payload, indent=2), encoding="utf-8")
    return out_png, out_norm, out_json


def main() -> int:
    parser = argparse.ArgumentParser(description="Import PixelLab v3 character/armor export into Godot sprites_2d format.")
    parser.add_argument("input_path", type=Path, help="Path to PixelLab .zip archive or extracted directory.")
    parser.add_argument("--name", required=True, help="Output asset base name (e.g. hero_north, armor_iron, enemy_ash_knight).")
    parser.add_argument("--size", default="48", help="Frame size WxH or square int (e.g. 48 or 64 or 48x48). Default: 48.")
    parser.add_argument("--cols", type=int, default=17, help="Spritesheet columns. Default: 17.")
    parser.add_argument("--fps", type=float, default=8.0, help="Animation FPS (translated to durations_ms). Default: 8.0.")
    parser.add_argument("--paperdoll-layer", action="store_true", help="Mark as modular Paperdoll overlay (omits weapon sockets).")
    parser.add_argument("--copy-sockets-from", type=Path, default=None, help="Optional existing .json to reuse hand sockets per tag.")
    parser.add_argument("--pose-map", action="append", default=[], help="Custom pose mapping src=dst (can repeat).")
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help=f"Destination directory. Default: {DEFAULT_OUT_DIR}")

    args = parser.parse_args()
    fw, fh = parse_size(args.size)

    custom_map: Dict[str, str] = {}
    for item in args.pose_map:
        if "=" not in item:
            raise ValueError(f"Invalid --pose-map '{item}'; expected src=dst")
        src, dst = item.split("=", 1)
        custom_map[src.strip().lower()] = dst.strip().lower()

    inp: Path = args.input_path
    if not inp.exists():
        raise FileNotFoundError(f"Input path does not exist: {inp}")

    if inp.is_file() and inp.suffix.lower() == ".zip":
        with tempfile.TemporaryDirectory() as tmp_dir:
            with zipfile.ZipFile(inp, "r") as zf:
                zf.extractall(tmp_dir)
            collected = collect_frames_from_dir(Path(tmp_dir), custom_map)
            out_png, out_norm, out_json = build_spritesheet(
                collected=collected,
                out_dir=args.out_dir,
                name=args.name,
                frame_w=fw,
                frame_h=fh,
                cols=args.cols,
                fps=args.fps,
                is_paperdoll_layer=args.paperdoll_layer,
                copy_sockets_json=args.copy_sockets_from,
            )
    elif inp.is_dir():
        collected = collect_frames_from_dir(inp, custom_map)
        out_png, out_norm, out_json = build_spritesheet(
            collected=collected,
            out_dir=args.out_dir,
            name=args.name,
            frame_w=fw,
            frame_h=fh,
            cols=args.cols,
            fps=args.fps,
            is_paperdoll_layer=args.paperdoll_layer,
            copy_sockets_json=args.copy_sockets_from,
        )
    else:
        raise ValueError(f"Input must be a .zip file or directory: {inp}")

    meta = json.loads(out_json.read_text(encoding="utf-8"))
    print(
        f"Imported PixelLab asset '{args.name}': {meta['frames']} frames "
        f"({fw}x{fh}), tags={len(meta['tags'])}, paperdoll={args.paperdoll_layer}\n"
        f"  diffuse: {out_png}\n"
        f"  normal:  {out_norm}\n"
        f"  meta:    {out_json}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
