"""
Stage 1 — Generate and assemble the base 48x48 unarmed hero (S/E/N/W) via PixelLab v3.
Two explicit modes so cleanup/palette/socket tweaking never re-spends credits:
  1. --mode generate : Calls POST /v2/create-character-v3 via pixellab_guard (stage1 cap <= 6.0),
                       polls job, downloads character JSON + ZIP into tools/_staging/hero_stage1_raw/.
  2. --mode assemble : Reads raw S/E/N frames (W = flip_h of E for SpriteRig2D symmetry),
                       aligns feet baseline to y=42, remaps to project_snow_32.hex,
                       builds tools/_staging/hero_base_48.aseprite (+ raw variant),
                       and renders gate1_hero_base_preview.png into the artifact directory.
"""

from __future__ import annotations

import argparse
import io
import json
import sys
import zipfile
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageFont

TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import pixellab_guard  # noqa: E402
from palette_outline import load_hex, remap  # noqa: E402
from reexport_from_aseprite import COL_BEHIND, COL_HAND_L, COL_HAND_R, run_aseprite  # noqa: E402

BUILD_LUA = TOOLS_DIR / "aseprite_lua" / "build_aseprite.lua"
STAGING_DIR = TOOLS_DIR / "_staging"
RAW_DIR = STAGING_DIR / "hero_stage1_raw"
EXTRACTED_DIR = RAW_DIR / "extracted"
CLEAN_DIR = STAGING_DIR / "hero_base_48_frames"
PALETTE_PATH = ROOT / "assets" / "palettes" / "project_snow_32.hex"
REF_KNIGHT_PATH = ROOT / "_refs" / "canon_knight_prime.png"
ISO_TILES_PATH = ROOT / "assets" / "sprites_2d" / "iso_tiles.png"
ISO_TILES_JSON = ROOT / "assets" / "sprites_2d" / "iso_tiles.json"
ARTIFACT_DIR = Path(r"C:\Users\Onigiri\.gemini\antigravity\brain\b0cfde5c-7954-42a6-ac67-8e5acaefcf49")
PREVIEW_OUT = ARTIFACT_DIR / "gate1_hero_base_preview.png"

OUT_ASE_CLEAN = STAGING_DIR / "hero_base_48.aseprite"
OUT_ASE_RAW = STAGING_DIR / "hero_base_48_raw.aseprite"

CANVAS = 48
FOOT_BASELINE_Y = 42  # inclusive bottom opaque pixel row (matches hero_warrior.png & SpriteRig2D FOOT_MARGIN=6)
ALPHA_THRESH = 128

HERO_PROMPT = (
    "semi-chibi dark fantasy knight in cold dark gunmetal steel plate armor, "
    "closed winged visor iron helmet, dark crimson burgundy neck scarf and narrow front waist tabard "
    "and dark burgundy cape, empty unarmed closed gauntlets at sides, empty hands, "
    "upright combat-ready idle posture, compact sturdy 48px RPG proportions, crisp dark pixel art"
)


def measure_bbox(im: Image.Image, alpha_thresh: int = ALPHA_THRESH) -> Optional[Tuple[int, int, int, int]]:
    arr = np.asarray(im.convert("RGBA"))
    ys, xs = np.where(arr[:, :, 3] >= alpha_thresh)
    if len(xs) == 0:
        return None
    return (int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max()))


def align_to_48_canvas(im: Image.Image, baseline_y: int = FOOT_BASELINE_Y) -> Image.Image:
    rgba = im.convert("RGBA")
    arr = np.array(rgba, dtype=np.uint8)
    # Binarize alpha cleanly
    arr[:, :, 3] = np.where(arr[:, :, 3] >= ALPHA_THRESH, 255, 0)
    # Clear RGB of fully transparent pixels
    trans = arr[:, :, 3] == 0
    arr[trans, :3] = 0

    ys, xs = np.where(arr[:, :, 3] > 0)
    if len(xs) == 0:
        return Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))

    x0, x1 = int(xs.min()), int(xs.max())
    y0, y1 = int(ys.min()), int(ys.max())
    crop = Image.fromarray(arr[y0:y1 + 1, x0:x1 + 1], "RGBA")
    cw, ch = crop.size

    # If the model returned a canvas larger than 48 with a slightly taller figure, warn instead of silently blurring
    if ch > CANVAS or cw > CANVAS:
        print(f"[WARN] Cropped figure {cw}x{ch} exceeds {CANVAS}x{CANVAS}; nearest-fitting height to 38px.")
        scale = min(38.0 / ch, 40.0 / cw)
        nw = max(1, int(round(cw * scale)))
        nh = max(1, int(round(ch * scale)))
        crop = crop.resize((nw, nh), Image.Resampling.NEAREST)
        cw, ch = crop.size

    dst_x = int(round((CANVAS - cw) * 0.5))
    dst_y = baseline_y - ch + 1
    out = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    out.alpha_composite(crop, dest=(max(0, min(CANVAS - cw, dst_x)), max(0, min(CANVAS - ch, dst_y))))
    return out


def remap_to_palette(im: Image.Image) -> Image.Image:
    pal = load_hex(str(PALETTE_PATH))
    arr = remap(im, pal)
    arr[:, :, 3] = np.where(arr[:, :, 3] >= ALPHA_THRESH, 255, 0)
    arr[arr[:, :, 3] == 0, :3] = 0
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def find_hand_socket_estimates(im: Image.Image, direction: str) -> Tuple[Tuple[int, int], Tuple[int, int], bool]:
    bbox = measure_bbox(im)
    if bbox is None:
        return (29, 30), (19, 30), (direction == "n")
    x0, y0, x1, y1 = bbox
    h = y1 - y0 + 1
    w = x1 - x0 + 1
    cx = (x0 + x1) * 0.5
    hand_y = int(round(y0 + h * 0.62))
    if direction == "s":
        hand_r = (int(round(x0 + w * 0.24)), hand_y)
        hand_l = (int(round(x1 - w * 0.24)), hand_y)
        behind = False
    elif direction == "e":
        hand_r = (int(round(cx + w * 0.22)), hand_y)
        hand_l = (int(round(cx - w * 0.08)), hand_y)
        behind = False
    elif direction == "w":
        hand_r = (int(round(cx - w * 0.22)), hand_y)
        hand_l = (int(round(cx + w * 0.08)), hand_y)
        behind = False
    else:  # "n"
        hand_r = (int(round(x1 - w * 0.24)), hand_y)
        hand_l = (int(round(x0 + w * 0.24)), hand_y)
        behind = True
    return hand_r, hand_l, behind


def make_socket_layer(hand_r: Tuple[int, int], hand_l: Tuple[int, int], behind: bool) -> Image.Image:
    im = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    px = im.load()
    rx, ry = max(0, min(CANVAS - 1, hand_r[0])), max(0, min(CANVAS - 1, hand_r[1]))
    lx, ly = max(0, min(CANVAS - 1, hand_l[0])), max(0, min(CANVAS - 1, hand_l[1]))
    px[rx, ry] = (*COL_HAND_R, 255)
    px[lx, ly] = (*COL_HAND_L, 255)
    if behind:
        bx, by = 24, 2
        px[bx, by] = (*COL_BEHIND, 255)
    return im


def build_aseprite_from_frames(
    out_ase: Path,
    frame_dir: Path,
    frames: List[Tuple[str, Image.Image, Image.Image]],
) -> None:
    frame_dir.mkdir(parents=True, exist_ok=True)
    lines = [
        f"SIZE|{CANVAS}|{CANVAS}",
        f"OUT|{str(out_ase).replace(chr(92), '/')}",
        "LAYERS|Body|Sockets",
    ]
    for idx, (tag_name, body_im, sock_im) in enumerate(frames, start=1):
        bpath = frame_dir / f"{tag_name}_body.png"
        spath = frame_dir / f"{tag_name}_sockets.png"
        body_im.save(bpath)
        sock_im.save(spath)
        lines.append(f"FRAME|{idx}|340")
        lines.append(f"CEL|{idx}|Body|{str(bpath).replace(chr(92), '/')}")
        lines.append(f"CEL|{idx}|Sockets|{str(spath).replace(chr(92), '/')}")
        lines.append(f"TAG|{tag_name}|{idx}|{idx}")

    manifest_path = frame_dir / "manifest.txt"
    manifest_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    run_aseprite([
        "--script-param", f"manifest={str(manifest_path).replace(chr(92), '/')}",
        "--script", str(BUILD_LUA),
    ])
    print(f"[OK] Built {out_ase}")


def render_iso_floor_patch(width: int, height: int) -> Image.Image:
    patch = Image.new("RGBA", (width, height), (20, 24, 30, 255))
    if not ISO_TILES_PATH.exists():
        return patch
    sheet = Image.open(ISO_TILES_PATH).convert("RGBA")
    tw, th = 32, 16
    if ISO_TILES_JSON.exists():
        meta = json.loads(ISO_TILES_JSON.read_text(encoding="utf-8"))
        tw = int(meta.get("frame_w", 32))
        th = int(meta.get("frame_h", 16))
    tiles = [sheet.crop((i * tw, 0, (i + 1) * tw, th)) for i in range(min(3, sheet.width // tw))]
    if not tiles:
        return patch
    # Isometric staggered diamond grid
    for gy in range(-2, (height // (th // 2)) + 3):
        for gx in range(-2, (width // tw) + 3):
            tile = tiles[(gx * 3 + gy * 5) % len(tiles)]
            px = gx * tw + (tw // 2 if (gy % 2) else 0)
            py = gy * (th // 2)
            patch.alpha_composite(tile, dest=(px, py))
    return patch


def load_font(size: int) -> ImageFont.ImageFont:
    for candidate in ("consola.ttf", "cour.ttf", "arial.ttf"):
        try:
            return ImageFont.truetype(candidate, size=size)
        except OSError:
            continue
    return ImageFont.load_default()


def render_preview_board(
    raw_aligned: Dict[str, Image.Image],
    clean_frames: Dict[str, Image.Image],
    socket_coords: Dict[str, Tuple[Tuple[int, int], Tuple[int, int], bool]],
    out_path: Path,
) -> None:
    dirs = ["s", "e", "n", "w"]
    W, H = 1280, 900
    bg = (22, 24, 30, 255)
    panel = (32, 35, 44, 255)
    border = (70, 76, 92, 255)
    txt_col = (232, 236, 244, 255)
    sub_col = (165, 174, 192, 255)

    canvas = Image.new("RGBA", (W, H), bg)
    draw = ImageDraw.Draw(canvas)
    font_h = load_font(19)
    font_m = load_font(14)
    font_s = load_font(12)

    draw.text((24, 16), "GATE 1 (ВОРОТА 1) — Base 48x48 Unarmed Hero (S / E / N / W)", fill=txt_col, font=font_h)
    budget = pixellab_guard.load_budget()
    draw.text(
        (24, 42),
        f"character_id={budget.get('active_character_id')}   |   "
        f"stage1_spent={budget.get('spent_generations', 0.0):.2f} / {budget.get('sprint_hard_cap', 60.0):.2f}   |   "
        f"remaining={budget.get('last_verified_generations', 0.0):.2f} / 2000   |   W = flip_h(E)",
        fill=sub_col,
        font=font_s,
    )

    # Panel 1: Reference Knight-Prime vs Cleaned 4x
    draw.rounded_rectangle((20, 68, 250, 316), radius=6, fill=panel, outline=border)
    draw.text((32, 76), "Canon Ref: Knight-Prime", fill=txt_col, font=font_m)
    if REF_KNIGHT_PATH.exists():
        ref = Image.open(REF_KNIGHT_PATH).convert("RGBA")
        ref_fit = ref.resize((192, 192), Image.Resampling.NEAREST)
        canvas.alpha_composite(ref_fit, dest=(39, 106))

    draw.rounded_rectangle((268, 68, 1260, 316), radius=6, fill=panel, outline=border)
    draw.text((284, 76), "Cleaned (project_snow_32.hex) — 4x Zoom + 1x Native", fill=txt_col, font=font_m)
    for i, d in enumerate(dirs):
        x = 290 + i * 240
        im = clean_frames[d]
        bbox = measure_bbox(im)
        # Neutral dark checker slot
        slot = Image.new("RGBA", (192, 192), (42, 46, 56, 255))
        slot.alpha_composite(im.resize((192, 192), Image.Resampling.NEAREST), dest=(0, 0))
        canvas.alpha_composite(slot, dest=(x, 102))
        # Native 1x beside label
        canvas.alpha_composite(im, dest=(x + 144, 250))
        b_txt = f"h={bbox[3]-bbox[1]+1}px y={bbox[1]}..{bbox[3]}" if bbox else "empty"
        draw.text((x, 296), f"idle_{d}  [{b_txt}]", fill=sub_col, font=font_s)

    # Panel 2: Raw PixelLab vs Remapped comparison (3x)
    draw.rounded_rectangle((20, 334, 1260, 540), radius=6, fill=panel, outline=border)
    draw.text((32, 342), "Raw PixelLab Output (aligned y=42)  vs  Remapped project_snow_32.hex  — 3x Zoom", fill=txt_col, font=font_m)
    for i, d in enumerate(dirs):
        x0 = 36 + i * 306
        r_im = raw_aligned[d].resize((144, 144), Image.Resampling.NEAREST)
        c_im = clean_frames[d].resize((144, 144), Image.Resampling.NEAREST)
        draw.rectangle((x0, 370, x0 + 144, 514), fill=(46, 48, 56, 255))
        draw.rectangle((x0 + 150, 370, x0 + 294, 514), fill=(46, 48, 56, 255))
        canvas.alpha_composite(r_im, dest=(x0, 370))
        canvas.alpha_composite(c_im, dest=(x0 + 150, 370))
        draw.text((x0 + 4, 518), f"raw_{d}", fill=sub_col, font=font_s)
        draw.text((x0 + 154, 518), f"pal_{d}", fill=sub_col, font=font_s)

    # Panel 3: On iso_tiles snow floor (3x zoom + diagnostic baseline/sockets + 1x native)
    draw.rounded_rectangle((20, 558, 1260, 880), radius=6, fill=panel, outline=border)
    draw.text(
        (32, 566),
        "On Tiled iso_tiles Snow Floor (3x Zoom with y=42 baseline & preliminary sockets: magenta=hand_r, cyan=hand_l, yellow=behind)",
        fill=txt_col,
        font=font_m,
    )
    floor_base_1x = render_iso_floor_patch(48, 48)
    for i, d in enumerate(dirs):
        x = 36 + i * 240
        comp = floor_base_1x.copy()
        comp.alpha_composite(clean_frames[d], dest=(0, 0))
        comp_3x = comp.resize((144, 144), Image.Resampling.NEAREST)
        cdraw = ImageDraw.Draw(comp_3x)
        # 48x48 frame border
        cdraw.rectangle((0, 0, 143, 143), outline=(120, 180, 255, 160), width=1)
        # y=42 baseline (row 42 center)
        by = FOOT_BASELINE_Y * 3 + 2
        cdraw.line((0, by, 143, by), fill=(80, 255, 140, 200), width=1)
        # Socket markers
        hr, hl, behind = socket_coords[d]
        cdraw.rectangle((hr[0] * 3, hr[1] * 3, hr[0] * 3 + 2, hr[1] * 3 + 2), fill=(255, 0, 255, 255))
        cdraw.rectangle((hl[0] * 3, hl[1] * 3, hl[0] * 3 + 2, hl[1] * 3 + 2), fill=(0, 255, 255, 255))
        if behind:
            cdraw.rectangle((24 * 3, 2 * 3, 24 * 3 + 5, 2 * 3 + 5), fill=(255, 255, 0, 255))
        canvas.alpha_composite(comp_3x, dest=(x, 600))
        draw.text((x, 750), f"iso_snow_{d} (3x)", fill=sub_col, font=font_s)

        # Native 1x on snow floor below
        canvas.alpha_composite(comp, dest=(x + 48, 782))
        draw.text((x + 40, 836), "1x native", fill=sub_col, font=font_s)

    # Extra wide 1x lineup strip on the right
    lineup = render_iso_floor_patch(240, 120)
    for i, d in enumerate(dirs):
        lineup.alpha_composite(clean_frames[d], dest=(16 + i * 54, 36))
    draw.text((1008, 598), "Lineup 1x (in-game scale)", fill=txt_col, font=font_s)
    canvas.alpha_composite(lineup, dest=(1004, 620))
    # 2x crop of lineup
    lineup_2x = lineup.resize((240, 120), Image.Resampling.NEAREST)
    draw.text((1008, 754), "Same on dark snow:", fill=sub_col, font=font_s)
    canvas.alpha_composite(lineup_2x.crop((0, 0, 240, 96)), dest=(1004, 774))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)
    print(f"[OK] Saved Gate 1 preview board: {out_path}")


def run_generate(seed: Optional[int] = None) -> int:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    payload: Dict[str, object] = {
        "name": "hero_snow_vessel_base",
        "description": HERO_PROMPT,
        "image_size": {"width": CANVAS, "height": CANVAS},
        "view": "low top-down",
        "template_id": "mannequin",
        "outline": "single color black outline",
        "detail": "medium detail",
        "no_background": True,
        "paperdoll_base": False,
        "enhance_prompt": False,
    }
    if seed is not None:
        payload["seed"] = int(seed)

    print("[Stage 1] Submitting POST /v2/create-character-v3 via pixellab_guard (est. 2.0 gen)...")
    res = pixellab_guard.guarded_post(
        endpoint="/create-character-v3",
        payload=payload,
        estimated_cost=2.0,
        label="stage1_hero_base_48_unarmed",
        stage="stage1",
        poll_job=True,
        poll_interval=6.0,
        poll_timeout=300.0,
    )
    post_resp = res["response"]
    char_id = str(post_resp.get("character_id", ""))
    if not char_id:
        raise RuntimeError(f"Missing character_id in response: {post_resp}")

    print(
        f"[Stage 1] Completed character_id={char_id} | "
        f"before={res['balance_before']['generations']:.2f} "
        f"after={res['balance_after']['generations']:.2f} "
        f"delta={res['delta_generations']:.2f}"
    )

    char_meta = pixellab_guard.api_get_json(f"/characters/{char_id}", timeout=30)
    (RAW_DIR / f"character_{char_id}.json").write_text(
        json.dumps(char_meta, indent=2, ensure_ascii=False), encoding="utf-8"
    )

    zip_bytes = pixellab_guard.api_get_bytes(f"/characters/{char_id}/zip", timeout=90)
    zip_path = RAW_DIR / f"character_{char_id}.zip"
    zip_path.write_bytes(zip_bytes)

    extract_dir = RAW_DIR / "extracted"
    if extract_dir.exists():
        # Archive previous extracted run safely inside RAW_DIR
        prev_idx = 1
        while (RAW_DIR / f"extracted_prev_{prev_idx}").exists():
            prev_idx += 1
        extract_dir.rename(RAW_DIR / f"extracted_prev_{prev_idx}")
    extract_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as zf:
        zf.extractall(extract_dir)

    print(f"[Stage 1] Extracted ZIP ({len(zip_bytes)} bytes) to {extract_dir}")
    for p in sorted((extract_dir / "rotations").glob("*.png")):
        im = Image.open(p)
        print(f"  rotation {p.name:16s} size={im.size} bbox={measure_bbox(im)}")
    return 0


def find_rotations_dir(extract_dir: Path) -> Path:
    direct = extract_dir / "rotations"
    if direct.exists():
        return direct
    for candidate in sorted(extract_dir.rglob("rotations")):
        if candidate.is_dir() and (candidate / "south.png").exists():
            return candidate
    raise FileNotFoundError(f"Missing rotations directory with south.png under: {extract_dir}")


def run_assemble() -> int:
    rot_dir = find_rotations_dir(EXTRACTED_DIR)
    print(f"[Assemble] Using rotations dir: {rot_dir}")

    raw_s = Image.open(rot_dir / "south.png").convert("RGBA")
    raw_e = Image.open(rot_dir / "east.png").convert("RGBA")
    raw_n = Image.open(rot_dir / "north.png").convert("RGBA")
    raw_w_from_e = raw_e.transpose(Image.Transpose.FLIP_LEFT_RIGHT)

    print("[Assemble] Raw rotation sizes & bboxes:")
    for name, im in [("south", raw_s), ("east", raw_e), ("north", raw_n), ("west(raw)", Image.open(rot_dir / "west.png"))]:
        print(f"  {name:10s} size={im.size} bbox={measure_bbox(im)}")

    raw_aligned: Dict[str, Image.Image] = {
        "s": align_to_48_canvas(raw_s),
        "e": align_to_48_canvas(raw_e),
        "n": align_to_48_canvas(raw_n),
        "w": align_to_48_canvas(raw_w_from_e),
    }
    clean_frames: Dict[str, Image.Image] = {
        d: remap_to_palette(im) for d, im in raw_aligned.items()
    }

    print("[Assemble] Cleaned 48x48 bboxes (aligned y=42):")
    for d in ("s", "e", "n", "w"):
        bb = measure_bbox(clean_frames[d])
        h = (bb[3] - bb[1] + 1) if bb else 0
        w = (bb[2] - bb[0] + 1) if bb else 0
        # Count unique RGB colors
        arr = np.asarray(clean_frames[d])
        cols = np.unique(arr[arr[:, :, 3] > 0, :3], axis=0)
        print(f"  idle_{d}: bbox={bb} fig={w}x{h} colors={len(cols)}")

    socket_coords: Dict[str, Tuple[Tuple[int, int], Tuple[int, int], bool]] = {}
    clean_pack: List[Tuple[str, Image.Image, Image.Image]] = []
    raw_pack: List[Tuple[str, Image.Image, Image.Image]] = []
    for d in ("s", "e", "n", "w"):
        hr, hl, behind = find_hand_socket_estimates(clean_frames[d], d)
        socket_coords[d] = (hr, hl, behind)
        sock_im = make_socket_layer(hr, hl, behind)
        clean_pack.append((f"idle_{d}", clean_frames[d], sock_im))
        raw_pack.append((f"idle_{d}", raw_aligned[d], sock_im))

    build_aseprite_from_frames(OUT_ASE_CLEAN, CLEAN_DIR / "clean", clean_pack)
    build_aseprite_from_frames(OUT_ASE_RAW, CLEAN_DIR / "raw", raw_pack)
    render_preview_board(raw_aligned, clean_frames, socket_coords, PREVIEW_OUT)
    return 0


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Stage 1: Build base 48x48 unarmed hero (S/E/N/W).")
    parser.add_argument("--mode", choices=("generate", "assemble"), required=True)
    parser.add_argument("--seed", type=int, default=None, help="Optional reproducible seed for --mode generate.")
    args = parser.parse_args(argv)
    if args.mode == "generate":
        return run_generate(seed=args.seed)
    return run_assemble()


if __name__ == "__main__":
    raise SystemExit(main())
