"""
Procedural pixel-art generator for Project Snow 2D MVP.
Synthesizes crisp, dark-fantasy pixel art frames into tools/_staging/ manifests
which aseprite_pipeline.py then assembles into layered .aseprite source files.
"""

from __future__ import annotations

import math
from pathlib import Path
from typing import Dict, List, Tuple

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
STAGING = ROOT / "tools" / "_staging"

# Cohesive Dark Fantasy Northern Palette (RGBA)
OUTLINE = (20, 18, 29, 255)
SHADOW_RGBA = (10, 10, 18, 120)

# Hero (Warrior / Vessel) palette
HERO_STEEL_DK = (76, 88, 108, 255)
HERO_STEEL_MD = (118, 134, 158, 255)
HERO_STEEL_HI = (176, 194, 218, 255)
HERO_CLOAK_DK = (82, 28, 34, 255)
HERO_CLOAK_MD = (128, 42, 48, 255)
HERO_CLOAK_HI = (172, 66, 68, 255)
HERO_LEATHER_DK = (54, 42, 36, 255)
HERO_LEATHER_MD = (86, 66, 54, 255)
HERO_FUR_MD = (146, 152, 162, 255)
HERO_FUR_HI = (196, 204, 214, 255)
HERO_VISOR = (22, 22, 32, 255)

# Enemy (Ash Knight Boss) palette
ENEMY_IRON_DK = (38, 36, 46, 255)
ENEMY_IRON_MD = (64, 62, 76, 255)
ENEMY_IRON_HI = (102, 102, 122, 255)
ENEMY_CAPE_DK = (48, 24, 28, 255)
ENEMY_CAPE_MD = (78, 36, 38, 255)
ENEMY_EMBER = (255, 136, 42, 255)
ENEMY_EMBER_HI = (255, 214, 104, 255)
ENEMY_HORN = (158, 150, 138, 255)

# Additional MVP archetypes palettes
FOOTMAN_MAIL_DK = (56, 64, 80, 255)
FOOTMAN_MAIL_MD = (88, 100, 122, 255)
FOOTMAN_MAIL_HI = (138, 154, 178, 255)
FOOTMAN_CAPE_DK = (36, 44, 64, 255)
FOOTMAN_CAPE_MD = (54, 66, 94, 255)

XBOW_TUNIC_DK = (62, 46, 36, 255)
XBOW_TUNIC_MD = (96, 70, 52, 255)
XBOW_TUNIC_HI = (128, 96, 72, 255)
XBOW_HOOD_DK = (52, 58, 66, 255)
XBOW_HOOD_MD = (84, 92, 104, 255)

STALKER_DARK = (30, 30, 42, 255)
STALKER_MID = (48, 50, 66, 255)
STALKER_HI = (78, 82, 102, 255)
STALKER_SCARF_DK = (96, 24, 34, 255)
STALKER_SCARF_MD = (154, 38, 48, 255)

MERCHANT_FUR_DK = (76, 62, 52, 255)
MERCHANT_FUR_MD = (118, 98, 82, 255)
MERCHANT_FUR_HI = (164, 144, 122, 255)
MERCHANT_PACK = (92, 68, 44, 255)

GOLD_DK = (166, 122, 32, 255)
GOLD_MD = (224, 176, 52, 255)
GOLD_HI = (255, 232, 128, 255)

# Socket marker colors (parsed from 'sockets' layer)
SOCK_HAND_R = (255, 0, 255, 255)   # #ff00ff
SOCK_HAND_L = (0, 255, 255, 255)   # #00ffff
SOCK_BEHIND = (255, 255, 0, 255)   # #ffff00 at (0, 0)

DIRS = ["s", "se", "e", "ne", "n"]


def new_canvas(w: int, h: int) -> np.ndarray:
    return np.zeros((h, w, 4), dtype=np.uint8)


def put_px(img: np.ndarray, x: int, y: int, col: Tuple[int, int, int, int]) -> None:
    h, w, _ = img.shape
    if 0 <= x < w and 0 <= y < h and col[3] > 0:
        img[y, x] = col


def fill_rect(img: np.ndarray, x0: int, y0: int, w: int, h: int, col: Tuple[int, int, int, int]) -> None:
    ih, iw, _ = img.shape
    x1 = max(0, min(iw, x0 + w))
    y1 = max(0, min(ih, y0 + h))
    sx = max(0, x0)
    sy = max(0, y0)
    if sx < x1 and sy < y1:
        img[sy:y1, sx:x1] = col


def fill_ellipse(img: np.ndarray, cx: float, cy: float, rx: float, ry: float, col: Tuple[int, int, int, int]) -> None:
    ih, iw, _ = img.shape
    for y in range(max(0, int(cy - ry - 1)), min(ih, int(cy + ry + 2))):
        for x in range(max(0, int(cx - rx - 1)), min(iw, int(cx + rx + 2))):
            nx = (x - cx) / max(rx, 0.1)
            ny = (y - cy) / max(ry, 0.1)
            if nx * nx + ny * ny <= 1.0:
                img[y, x] = col


def draw_line(img: np.ndarray, x0: int, y0: int, x1: int, y1: int, col: Tuple[int, int, int, int], thickness: int = 1) -> None:
    steps = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(steps + 1):
        t = i / steps
        x = int(round(x0 + (x1 - x0) * t))
        y = int(round(y0 + (y1 - y0) * t))
        put_px(img, x, y, col)
        if thickness > 1:
            put_px(img, x + 1, y, col)
            put_px(img, x, y + 1, col)


def add_outline(img: np.ndarray, outline_col: Tuple[int, int, int, int] = OUTLINE) -> np.ndarray:
    h, w, _ = img.shape
    alpha = img[:, :, 3] > 0
    out = img.copy()
    for dy, dx in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
        shifted = np.zeros_like(alpha)
        sy0 = max(0, -dy)
        sy1 = min(h, h - dy)
        sx0 = max(0, -dx)
        sx1 = min(w, w - dx)
        shifted[sy0 + dy:sy1 + dy, sx0 + dx:sx1 + dx] = alpha[sy0:sy1, sx0:sx1]
        border = shifted & (~alpha) & (out[:, :, 3] == 0)
        out[border] = outline_col
    return out


def save_png(img: np.ndarray, path: Path) -> str:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(img, "RGBA").save(path)
    return str(path).replace("\\", "/")


def write_manifest(
    name: str,
    w: int,
    h: int,
    layers: List[str],
    frames: List[Tuple[int, Dict[str, str]]],
    tags: List[Tuple[str, int, int]],
    output_ase: Path,
) -> Path:
    mpath = STAGING / f"{name}_manifest.txt"
    lines = [
        f"SIZE|{w}|{h}",
        f"OUT|{str(output_ase).replace(chr(92), '/')}",
        "LAYERS|" + "|".join(layers),
    ]
    for idx, (dur_ms, cel_map) in enumerate(frames, start=1):
        lines.append(f"FRAME|{idx}|{dur_ms}")
        for lname, img_path in cel_map.items():
            lines.append(f"CEL|{idx}|{lname}|{img_path}")
    for tname, tfrom, tto in tags:
        lines.append(f"TAG|{tname}|{tfrom}|{tto}")
    mpath.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return mpath


def _draw_humanoid_frame(
    canvas_w: int,
    canvas_h: int,
    dir_name: str,
    pose: str,
    sub_idx: int,
    scale: float,
    is_enemy: bool,
    archetype: str = "",
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """
    Renders one humanoid frame (shadow, body, sockets) for a given direction, pose & archetype.
    Foot anchor is at (canvas_w // 2, canvas_h - 6).
    """
    if not archetype:
        archetype = "ash_knight" if is_enemy else "hero"

    shadow = new_canvas(canvas_w, canvas_h)
    body = new_canvas(canvas_w, canvas_h)
    sockets = new_canvas(canvas_w, canvas_h)

    ax = canvas_w // 2
    ay = canvas_h - 6

    if archetype == "ash_knight":
        steel_dk, steel_md, steel_hi = ENEMY_IRON_DK, ENEMY_IRON_MD, ENEMY_IRON_HI
        cloak_dk, cloak_md, cloak_hi = ENEMY_CAPE_DK, ENEMY_CAPE_MD, ENEMY_EMBER
        trim_col = ENEMY_HORN
    elif archetype == "footman":
        steel_dk, steel_md, steel_hi = FOOTMAN_MAIL_DK, FOOTMAN_MAIL_MD, FOOTMAN_MAIL_HI
        cloak_dk, cloak_md, cloak_hi = FOOTMAN_CAPE_DK, FOOTMAN_CAPE_MD, FOOTMAN_MAIL_HI
        trim_col = HERO_FUR_MD
    elif archetype == "crossbow":
        steel_dk, steel_md, steel_hi = XBOW_TUNIC_DK, XBOW_TUNIC_MD, XBOW_TUNIC_HI
        cloak_dk, cloak_md, cloak_hi = XBOW_HOOD_DK, XBOW_HOOD_MD, HERO_FUR_MD
        trim_col = HERO_FUR_HI
    elif archetype == "stalker":
        steel_dk, steel_md, steel_hi = STALKER_DARK, STALKER_MID, STALKER_HI
        cloak_dk, cloak_md, cloak_hi = STALKER_SCARF_DK, STALKER_SCARF_MD, HERO_CLOAK_HI
        trim_col = STALKER_SCARF_MD
    elif archetype == "merchant":
        steel_dk, steel_md, steel_hi = MERCHANT_FUR_DK, MERCHANT_FUR_MD, MERCHANT_FUR_HI
        cloak_dk, cloak_md, cloak_hi = HERO_LEATHER_DK, MERCHANT_PACK, GOLD_MD
        trim_col = HERO_FUR_HI
    else:
        steel_dk, steel_md, steel_hi = HERO_STEEL_DK, HERO_STEEL_MD, HERO_STEEL_HI
        cloak_dk, cloak_md, cloak_hi = HERO_CLOAK_DK, HERO_CLOAK_MD, HERO_CLOAK_HI
        trim_col = HERO_FUR_HI

    # Ground contact shadow
    if pose == "death" and sub_idx == 1:
        fill_ellipse(shadow, ax, ay + 1, int(11 * scale), int(4 * scale), SHADOW_RGBA)
    else:
        fill_ellipse(shadow, ax, ay + 1, int(8 * scale), int(3 * scale), SHADOW_RGBA)

    # Pose offsets
    bob_y = 0
    lean_x = 0
    torso_drop = 0
    stride = 0
    arm_r_off = (0, 0)
    arm_l_off = (0, 0)

    if pose == "idle":
        bob_y = -1 if sub_idx == 1 else 0
    elif pose == "walk":
        cycle = [(-2, -1), (0, 0), (2, -1), (0, 0)]
        stride, bob_y = cycle[sub_idx % 4]
    elif pose == "dodge":
        bob_y = 2 if sub_idx == 1 else 1
        torso_drop = 4 if sub_idx == 1 else 2
        lean_x = 3 if dir_name in ("e", "se", "ne") else 0
    elif pose == "block":
        torso_drop = 1
        arm_l_off = (2, -3)
        arm_r_off = (-1, -1)
    elif pose == "use_item":
        torso_drop = 2
        bob_y = 1 if sub_idx == 1 else 0
        arm_r_off = (-2, -4 if sub_idx == 1 else -2)
        arm_l_off = (1, -2)
    elif pose == "meditate":
        torso_drop = 7
        bob_y = 1 if sub_idx == 1 else 0
        arm_r_off = (-1, 3)
        arm_l_off = (1, 3)
    elif pose == "windup_aim":
        torso_drop = 1
        lean_x = 1 if dir_name in ("e", "se", "ne") else 0
        arm_r_off = (4, -3 if sub_idx == 1 else -2)
        arm_l_off = (3, -3)
    elif pose in ("windup", "windup_cleave", "windup_slam"):
        if pose == "windup_slam":
            bob_y = -2 if sub_idx == 1 else -1
            lean_x = -2 if dir_name in ("e", "se", "ne") else 0
            arm_r_off = (-2, -10 if sub_idx == 1 else -7)
            arm_l_off = (-1, -8 if sub_idx == 1 else -5)
        else:
            torso_drop = 1
            lean_x = -3 if dir_name in ("e", "se", "ne") else 0
            arm_r_off = (-4, -6 if sub_idx == 1 else -4)
            arm_l_off = (-2, -2)
    elif pose == "attack":
        torso_drop = 2
        lean_x = 4 if dir_name in ("e", "se", "ne") else 0
        arm_r_off = (6, -1 if sub_idx == 0 else 2)
        arm_l_off = (2, 1)
    elif pose == "stagger":
        lean_x = -3
        bob_y = -1
        arm_r_off = (-3, -3)
    elif pose == "kneel":
        torso_drop = 6
        bob_y = 1 if sub_idx == 1 else 0
        arm_r_off = (1, 4)
        arm_l_off = (-1, 3)
    elif pose == "death":
        if sub_idx == 0:
            torso_drop = 7
            lean_x = -3
        else:
            fill_ellipse(body, ax, ay - 2, int(10 * scale), int(4 * scale), steel_dk)
            fill_ellipse(body, ax - 2, ay - 3, int(6 * scale), int(3 * scale), cloak_md)
            fill_rect(body, ax + 4, ay - 5, int(5 * scale), int(4 * scale), steel_md)
            body = add_outline(body)
            return shadow, body, sockets

    dir_vec = {
        "s": (0, 1),
        "se": (1, 1),
        "e": (1, 0),
        "ne": (1, -1),
        "n": (0, -1),
    }[dir_name]
    dx, dy = dir_vec
    facing_back = dir_name in ("n", "ne")
    facing_side = dir_name in ("e", "se", "ne")

    s = scale
    cx = ax + lean_x
    cy = ay + bob_y + torso_drop

    # --- Legs & Boots ---
    leg_h = max(4, int(round(7 * s)))
    leg_w = max(2, int(round(3 * s)))
    hip_y = cy - leg_h
    if pose in ("kneel", "meditate"):
        fill_rect(body, cx - int(5 * s), ay - int(5 * s), int(4 * s), int(4 * s), steel_dk)
        fill_rect(body, cx + int(1 * s), ay - int(5 * s), int(4 * s), int(4 * s), HERO_LEATHER_DK)
    elif pose == "dodge" and sub_idx == 1:
        fill_ellipse(body, cx, cy - int(5 * s), int(7 * s), int(6 * s), cloak_md)
        fill_ellipse(body, cx + 1, cy - int(6 * s), int(5 * s), int(4 * s), steel_md)
    else:
        if dir_name in ("s", "n"):
            l_leg_y = hip_y + (stride if stride > 0 else 0)
            r_leg_y = hip_y + (-stride if stride < 0 else 0)
            fill_rect(body, cx - int(4 * s), l_leg_y, leg_w, leg_h - abs(stride // 2), HERO_LEATHER_DK)
            fill_rect(body, cx + int(1 * s), r_leg_y, leg_w, leg_h - abs(stride // 2), steel_dk)
            put_px(body, cx - int(3 * s), ay - 1, steel_md)
            put_px(body, cx + int(2 * s), ay - 1, steel_md)
        else:
            spread = stride * 2
            fill_rect(body, cx - int(2 * s) - spread // 2, hip_y, leg_w, leg_h, HERO_LEATHER_DK)
            fill_rect(body, cx + int(1 * s) + spread // 2, hip_y, leg_w, leg_h, steel_dk)
            put_px(body, cx + int(2 * s) + spread // 2, ay - 1, steel_md)

    # --- Cloak / Pack ---
    torso_w = int(round((8 if archetype == "stalker" else (9 if not facing_side else 8)) * s))
    torso_h = int(round(10 * s))
    torso_y = hip_y - torso_h + 1

    if not facing_back:
        cloak_x = cx - torso_w // 2 - (2 if dx > 0 else 0)
        fill_rect(body, cloak_x, torso_y + 1, torso_w + 1, torso_h + 3, cloak_dk)
        if dx > 0:
            fill_rect(body, cloak_x - 2, torso_y + 3, 3, torso_h, cloak_md)
        if archetype == "merchant":
            fill_rect(body, cloak_x - 3, torso_y + 2, 4, 7, MERCHANT_PACK)

    # --- Torso Armor / Coat ---
    tx = cx - torso_w // 2
    fill_rect(body, tx, torso_y, torso_w, torso_h, steel_dk)
    fill_rect(body, tx + 1, torso_y + 1, max(2, torso_w - 2), max(2, torso_h - 3), steel_md)
    fill_rect(body, tx + (torso_w // 2 if dx >= 0 else 1), torso_y + 1, max(1, torso_w // 3), max(2, torso_h // 2), steel_hi)
    fill_rect(body, tx, torso_y + torso_h - 2, torso_w, 2, HERO_LEATHER_MD)

    if facing_back:
        fill_rect(body, tx - 1, torso_y + 2, torso_w + 2, torso_h + 3, cloak_md)
        fill_rect(body, tx + 1, torso_y + 3, max(2, torso_w - 3), torso_h, cloak_dk)
        fill_rect(body, tx - 1, torso_y, torso_w + 2, 3, HERO_FUR_MD if archetype != "ash_knight" else steel_dk)
        put_px(body, tx + 1, torso_y, trim_col)
        put_px(body, tx + torso_w - 2, torso_y, trim_col)
    else:
        collar_col = HERO_FUR_MD
        if archetype == "ash_knight":
            collar_col = steel_hi
        elif archetype == "stalker":
            collar_col = STALKER_SCARF_MD
        fill_rect(body, tx, torso_y, torso_w, 2, collar_col)
        if archetype == "hero":
            fill_rect(body, cx - 1, torso_y + 2, 2, torso_h - 2, cloak_md)
        elif archetype == "ash_knight":
            put_px(body, cx, torso_y + 4, ENEMY_EMBER)
            put_px(body, cx + (1 if dx > 0 else 0), torso_y + 5, ENEMY_EMBER_HI)
        elif archetype == "crossbow":
            draw_line(body, tx, torso_y + 1, tx + torso_w - 1, torso_y + torso_h - 2, HERO_LEATHER_DK)
        elif archetype == "stalker":
            fill_rect(body, cx - 1, torso_y + 1, 3, 4, STALKER_SCARF_MD)

    # Shoulder pauldrons
    if archetype in ("hero", "ash_knight", "footman"):
        fill_rect(body, tx - 2, torso_y, 3, 4, steel_hi)
        fill_rect(body, tx + torso_w - 1, torso_y, 3, 4, steel_md)

    # --- Helmet / Hood / Head ---
    head_r_x = int(round(4.0 * s))
    head_r_y = int(round(4.0 * s))
    head_cy = torso_y - head_r_y + 1
    head_dk = cloak_dk if archetype in ("crossbow", "stalker") else steel_dk
    head_md = cloak_md if archetype in ("crossbow", "stalker") else steel_md
    fill_ellipse(body, cx, head_cy, head_r_x, head_r_y, head_dk)
    fill_ellipse(body, cx + (1 if dx > 0 else 0), head_cy - 1, max(1.5, head_r_x - 1.2), max(1.5, head_r_y - 1.2), head_md)
    put_px(body, cx, head_cy - head_r_y + 1, steel_hi)

    if archetype == "ash_knight":
        put_px(body, cx - head_r_x, head_cy - 2, trim_col)
        put_px(body, cx - head_r_x - 1, head_cy - 4, trim_col)
        put_px(body, cx + head_r_x, head_cy - 2, trim_col)
        put_px(body, cx + head_r_x + 1, head_cy - 4, trim_col)
        if not facing_back:
            vx = cx + (1 if dx > 0 else -1)
            fill_rect(body, vx, head_cy, 3 if dir_name == "s" else 2, 1, ENEMY_EMBER)
            put_px(body, vx, head_cy, ENEMY_EMBER_HI)
    elif archetype == "stalker":
        # Pointed assassin hood + crimson eye slit
        put_px(body, cx, head_cy - head_r_y - 1, STALKER_DARK)
        if not facing_back:
            vx = cx - 1 if dir_name == "s" else cx + 1
            fill_rect(body, vx, head_cy, 2, 1, HERO_VISOR)
            put_px(body, vx, head_cy, (235, 90, 90, 255))
    elif archetype == "crossbow":
        fill_rect(body, cx - 3, head_cy - head_r_y, 6, 2, HERO_FUR_MD)
        if not facing_back:
            vx = cx - 1 if dir_name == "s" else cx + 1
            fill_rect(body, vx, head_cy, 2, 1, HERO_VISOR)
    elif archetype == "footman":
        # Kettle helm brim
        fill_rect(body, cx - head_r_x - 1, head_cy - 1, head_r_x * 2 + 2, 2, FOOTMAN_MAIL_HI)
        if not facing_back:
            vx = cx - 1 if dir_name == "s" else cx + 1
            fill_rect(body, vx, head_cy + 1, 2, 1, HERO_VISOR)
    elif archetype == "merchant":
        # Fur hood + beard
        fill_rect(body, cx - 4, head_cy - 4, 8, 2, MERCHANT_FUR_HI)
        if not facing_back:
            fill_rect(body, cx - 2, head_cy + 1, 4, 3, HERO_FUR_HI)
            put_px(body, cx - 1, head_cy, HERO_VISOR)
            put_px(body, cx + 1, head_cy, HERO_VISOR)
    else:
        if not facing_back:
            vx = cx - 1 if dir_name == "s" else cx + 1
            fill_rect(body, vx, head_cy, 3 if dir_name == "s" else 2, 1, HERO_VISOR)
            put_px(body, cx, head_cy - head_r_y, cloak_hi)
        else:
            fill_rect(body, cx - 2, head_cy - 1, 4, 3, cloak_dk)

    # --- Arms & Hand Socket Positions ---
    shoulder_y = torso_y + 2
    if dir_name == "s":
        hr_x = cx - torso_w // 2 - 2 + arm_r_off[0]
        hr_y = shoulder_y + 4 + arm_r_off[1]
        hl_x = cx + torso_w // 2 + 2 + arm_l_off[0]
        hl_y = shoulder_y + 4 + arm_l_off[1]
    elif dir_name == "se":
        hr_x = cx + torso_w // 2 + 1 + arm_r_off[0]
        hr_y = shoulder_y + 4 + arm_r_off[1]
        hl_x = cx - torso_w // 2 - 1 + arm_l_off[0]
        hl_y = shoulder_y + 3 + arm_l_off[1]
    elif dir_name == "e":
        hr_x = cx + torso_w // 2 + 3 + arm_r_off[0]
        hr_y = shoulder_y + 3 + arm_r_off[1]
        hl_x = cx + 1 + arm_l_off[0]
        hl_y = shoulder_y + 4 + arm_l_off[1]
    elif dir_name == "ne":
        hr_x = cx + torso_w // 2 + 2 + arm_r_off[0]
        hr_y = shoulder_y + 1 + arm_r_off[1]
        hl_x = cx - torso_w // 2 + arm_l_off[0]
        hl_y = shoulder_y + 2 + arm_l_off[1]
    else:
        hr_x = cx + torso_w // 2 + 2 + arm_r_off[0]
        hr_y = shoulder_y + 2 + arm_r_off[1]
        hl_x = cx - torso_w // 2 - 2 + arm_l_off[0]
        hl_y = shoulder_y + 2 + arm_l_off[1]

    draw_line(body, cx + (torso_w // 2 if dx >= 0 else -torso_w // 2), shoulder_y, hr_x, hr_y, steel_md, 2)
    put_px(body, hr_x, hr_y, steel_hi)
    if not facing_back:
        draw_line(body, cx - torso_w // 2, shoulder_y, hl_x, hl_y, steel_dk, 2)
        put_px(body, hl_x, hl_y, steel_md)

    # Merchant warm lantern in left hand
    if archetype == "merchant":
        lx, ly = hl_x + 1, hl_y + 1
        draw_line(body, hl_x, hl_y, lx, ly + 2, HERO_STEEL_DK)
        fill_rect(body, lx - 2, ly + 2, 4, 5, (44, 44, 56, 255))
        fill_rect(body, lx - 1, ly + 3, 2, 3, ENEMY_EMBER_HI if sub_idx % 2 == 0 else ENEMY_EMBER)

    body = add_outline(body)

    if archetype != "merchant":
        put_px(sockets, hr_x, hr_y, SOCK_HAND_R)
        put_px(sockets, hl_x, hl_y, SOCK_HAND_L)
        if facing_back and pose not in ("windup_slam",):
            put_px(sockets, 0, 0, SOCK_BEHIND)

    return shadow, body, sockets


def generate_character_asset(
    asset_name: str,
    w: int,
    h: int,
    scale: float,
    is_enemy: bool,
    tag_specs: List[Tuple[str, int, int]],
    archetype: str = "",
) -> Path:
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    tags_manifest: List[Tuple[str, int, int]] = []
    frame_idx = 1

    asset_dir = STAGING / asset_name
    for d in DIRS:
        for pose_name, count, dur_ms in tag_specs:
            t_start = frame_idx
            for sub in range(count):
                sh, bd, sk = _draw_humanoid_frame(w, h, d, pose_name, sub, scale, is_enemy, archetype)
                f_prefix = f"{d}_{pose_name}_{sub}"
                p_sh = save_png(sh, asset_dir / f"{f_prefix}_shadow.png")
                p_bd = save_png(bd, asset_dir / f"{f_prefix}_body.png")
                p_sk = save_png(sk, asset_dir / f"{f_prefix}_sockets.png")
                frames_manifest.append((dur_ms, {"shadow": p_sh, "body": p_bd, "sockets": p_sk}))
                frame_idx += 1
            tags_manifest.append((f"{pose_name}_{d}", t_start, frame_idx - 1))

    out_ase = ROOT / "assets" / "aseprite" / f"{asset_name}.aseprite"
    out_ase.parent.mkdir(parents=True, exist_ok=True)
    return write_manifest(
        asset_name,
        w,
        h,
        ["shadow", "body", "sockets"],
        frames_manifest,
        tags_manifest,
        out_ase,
    )


def generate_merchant_asset() -> Path:
    w, h = 48, 48
    asset_dir = STAGING / "npc_merchant"
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    for sub in range(4):
        sh, bd, _ = _draw_humanoid_frame(w, h, "se", "idle", sub % 2, 0.98, False, "merchant")
        p_sh = save_png(sh, asset_dir / f"sh_{sub}.png")
        p_bd = save_png(bd, asset_dir / f"bd_{sub}.png")
        frames_manifest.append((260, {"shadow": p_sh, "body": p_bd}))
    out_ase = ROOT / "assets" / "aseprite" / "npc_merchant.aseprite"
    return write_manifest("npc_merchant", w, h, ["shadow", "body"], frames_manifest, [("idle", 1, 4)], out_ase)


def generate_weapons_asset() -> Path:
    """Generates 32x32 weapons sheet with #ff00ff / #00ffff grip pivot markers on sockets layer."""
    w, h = 32, 32
    asset_dir = STAGING / "weapons"
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    tags_manifest: List[Tuple[str, int, int]] = []

    def make_sword() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        gx, gy = 16, 24
        fill_rect(img, gx - 1, gy + 1, 2, 3, HERO_LEATHER_MD)
        put_px(img, gx, gy + 4, (206, 178, 96, 255))
        fill_rect(img, gx - 4, gy - 1, 8, 2, (166, 176, 194, 255))
        fill_rect(img, gx - 1, 6, 2, gy - 7, HERO_STEEL_HI)
        fill_rect(img, gx, 6, 1, gy - 7, (228, 238, 252, 255))
        put_px(img, gx, 4, (228, 238, 252, 255))
        put_px(img, gx - 1, 5, HERO_STEEL_HI)
        img = add_outline(img)
        put_px(sk, gx, gy, SOCK_HAND_R)
        return img, sk

    def make_shield() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        cx, cy = 16, 16
        fill_rect(img, cx - 5, cy - 6, 10, 8, HERO_STEEL_DK)
        fill_rect(img, cx - 4, cy + 2, 8, 3, HERO_STEEL_DK)
        fill_rect(img, cx - 2, cy + 5, 4, 2, HERO_STEEL_DK)
        fill_rect(img, cx - 4, cy - 5, 8, 7, HERO_CLOAK_MD)
        fill_rect(img, cx - 1, cy - 5, 2, 10, HERO_STEEL_HI)
        fill_rect(img, cx - 4, cy - 2, 8, 2, HERO_STEEL_HI)
        img = add_outline(img)
        put_px(sk, cx, cy, SOCK_HAND_L)
        return img, sk

    def make_ash_greataxe() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        gx, gy = 16, 25
        fill_rect(img, gx - 1, 5, 2, 24, HERO_LEATHER_DK)
        put_px(img, gx, 28, HERO_STEEL_MD)
        fill_rect(img, gx - 7, 6, 6, 9, ENEMY_IRON_MD)
        fill_rect(img, gx + 1, 7, 5, 7, ENEMY_IRON_DK)
        fill_rect(img, gx - 8, 5, 2, 11, HERO_STEEL_HI)
        fill_rect(img, gx - 8, 7, 1, 7, ENEMY_EMBER)
        put_px(img, gx - 8, 10, ENEMY_EMBER_HI)
        put_px(img, gx - 5, 10, ENEMY_EMBER)
        img = add_outline(img)
        put_px(sk, gx, gy, SOCK_HAND_R)
        return img, sk

    def make_enemy_greataxe() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        gx, gy = 16, 26
        fill_rect(img, gx - 1, 3, 2, 26, ENEMY_IRON_DK)
        fill_rect(img, gx - 8, 4, 7, 11, ENEMY_IRON_MD)
        fill_rect(img, gx - 9, 3, 2, 13, ENEMY_IRON_HI)
        fill_rect(img, gx - 9, 6, 1, 7, ENEMY_EMBER)
        put_px(img, gx - 6, 9, ENEMY_EMBER_HI)
        img = add_outline(img)
        put_px(sk, gx, gy, SOCK_HAND_R)
        return img, sk

    def make_footman_sword() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        gx, gy = 16, 24
        fill_rect(img, gx - 1, gy + 1, 2, 3, HERO_LEATHER_DK)
        fill_rect(img, gx - 3, gy - 1, 6, 2, FOOTMAN_MAIL_HI)
        fill_rect(img, gx - 1, 8, 2, gy - 9, FOOTMAN_MAIL_MD)
        fill_rect(img, gx, 8, 1, gy - 9, FOOTMAN_MAIL_HI)
        put_px(img, gx, 7, HERO_STEEL_HI)
        img = add_outline(img)
        put_px(sk, gx, gy, SOCK_HAND_R)
        return img, sk

    def make_footman_shield() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        cx, cy = 16, 16
        fill_ellipse(img, cx, cy, 5.5, 5.5, FOOTMAN_MAIL_DK)
        fill_ellipse(img, cx, cy, 4.2, 4.2, HERO_LEATHER_MD)
        fill_ellipse(img, cx, cy, 1.8, 1.8, FOOTMAN_MAIL_HI)
        img = add_outline(img)
        put_px(sk, cx, cy, SOCK_HAND_L)
        return img, sk

    def make_crossbow() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        gx, gy = 16, 21
        # Stock + prod bow arms + bolt tip
        fill_rect(img, gx - 1, 11, 2, 13, HERO_LEATHER_MD)
        draw_line(img, gx - 7, 15, gx, 11, FOOTMAN_MAIL_HI, 2)
        draw_line(img, gx + 7, 15, gx, 11, FOOTMAN_MAIL_HI, 2)
        draw_line(img, gx - 7, 16, gx + 7, 16, HERO_FUR_HI, 1)
        fill_rect(img, gx, 7, 1, 6, HERO_STEEL_HI)
        img = add_outline(img)
        put_px(sk, gx, gy, SOCK_HAND_R)
        return img, sk

    def make_stalker_dagger() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        gx, gy = 16, 23
        fill_rect(img, gx - 1, gy + 1, 2, 3, STALKER_DARK)
        fill_rect(img, gx - 2, gy - 1, 5, 1, STALKER_HI)
        draw_line(img, gx, gy - 2, gx - 2, 11, STALKER_HI, 2)
        put_px(img, gx - 2, 10, (220, 56, 62, 255))
        put_px(img, gx - 1, 12, (190, 42, 48, 255))
        img = add_outline(img)
        put_px(sk, gx, gy, SOCK_HAND_R)
        return img, sk

    specs = [
        ("north_sword", make_sword),
        ("north_shield", make_shield),
        ("ash_greataxe", make_ash_greataxe),
        ("enemy_greataxe", make_enemy_greataxe),
        ("footman_sword", make_footman_sword),
        ("footman_shield", make_footman_shield),
        ("crossbow", make_crossbow),
        ("stalker_dagger", make_stalker_dagger),
    ]
    for idx, (tname, fn) in enumerate(specs, start=1):
        im, sk = fn()
        p_im = save_png(im, asset_dir / f"{tname}.png")
        p_sk = save_png(sk, asset_dir / f"{tname}_sockets.png")
        frames_manifest.append((1000, {"weapon": p_im, "sockets": p_sk}))
        tags_manifest.append((tname, idx, idx))

    out_ase = ROOT / "assets" / "aseprite" / "weapons.aseprite"
    return write_manifest("weapons", w, h, ["weapon", "sockets"], frames_manifest, tags_manifest, out_ase)


def generate_vfx_slashes() -> Path:
    """48x48 frame-by-frame pixel slash arcs, parry sparks, Q/E skill VFX, crossbow bolt, bleed."""
    w, h = 48, 48
    asset_dir = STAGING / "vfx_slashes"
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    tags_manifest: List[Tuple[str, int, int]] = []
    fidx = 1

    def draw_arc(radius: float, a0: float, a1: float, thick: float, c_core, c_edge) -> np.ndarray:
        img = new_canvas(w, h)
        cx, cy = w / 2.0, h / 2.0
        for y in range(h):
            for x in range(w):
                dx = x - cx
                dy = y - cy
                dist = math.hypot(dx, dy)
                if abs(dist - radius) <= thick:
                    ang = math.atan2(dy, dx)
                    in_arc = False
                    for shift in (-2 * math.pi, 0.0, 2 * math.pi):
                        if a0 <= ang + shift <= a1:
                            in_arc = True
                            break
                    if in_arc:
                        col = c_core if abs(dist - radius) <= thick * 0.45 else c_edge
                        put_px(img, x, y, col)
        return img

    # Sword slash (4f)
    t_start = fidx
    sword_arcs = [
        (16.0, -1.2, 0.4, 2.2),
        (17.0, -0.7, 1.1, 2.6),
        (18.0, 0.2, 1.4, 1.6),
        (18.5, 0.7, 1.5, 0.9),
    ]
    for sub, (rad, a0, a1, th) in enumerate(sword_arcs):
        im = draw_arc(rad, a0, a1, th, (235, 245, 255, 255), (125, 175, 235, 210))
        p = save_png(im, asset_dir / f"sword_{sub}.png")
        frames_manifest.append((55, {"vfx": p}))
        fidx += 1
    tags_manifest.append(("slash_sword", t_start, fidx - 1))

    # Greataxe slash (4f)
    t_start = fidx
    axe_arcs = [
        (19.0, -1.5, 0.6, 3.0),
        (20.0, -1.1, 1.4, 3.6),
        (21.0, -0.2, 1.7, 2.2),
        (21.5, 0.6, 1.8, 1.1),
    ]
    for sub, (rad, a0, a1, th) in enumerate(axe_arcs):
        im = draw_arc(rad, a0, a1, th, (255, 235, 150, 255), (240, 110, 42, 225))
        p = save_png(im, asset_dir / f"axe_{sub}.png")
        frames_manifest.append((65, {"vfx": p}))
        fidx += 1
    tags_manifest.append(("slash_axe", t_start, fidx - 1))

    # Parry sparks (4f)
    t_start = fidx
    for sub in range(4):
        im = new_canvas(w, h)
        cx, cy = w // 2, h // 2
        reach = 5 + sub * 4
        for ang_deg in range(0, 360, 45):
            rad = math.radians(ang_deg + sub * 12)
            r0 = max(1, reach - 5)
            for r in range(r0, reach + 1):
                px = int(round(cx + math.cos(rad) * r))
                py = int(round(cy + math.sin(rad) * r))
                col = (255, 248, 200, 255) if r == reach else (255, 185, 58, 230)
                put_px(im, px, py, col)
        if sub < 2:
            fill_ellipse(im, cx, cy, 4 - sub, 4 - sub, (255, 248, 215, 255))
        p = save_png(im, asset_dir / f"parry_{sub}.png")
        frames_manifest.append((55, {"vfx": p}))
        fidx += 1
    tags_manifest.append(("parry_sparks", t_start, fidx - 1))

    # Q Skill: Earth Cleave shockwave (4f)
    t_start = fidx
    for sub in range(4):
        im = draw_arc(10.0 + sub * 4.5, -1.2, 1.2, 3.2 - sub * 0.5, (255, 232, 142, 255), (186, 116, 48, 220))
        fill_ellipse(im, 24 + sub * 3, 24, 5 - sub, 3, (230, 175, 82, 200))
        p = save_png(im, asset_dir / f"earth_{sub}.png")
        frames_manifest.append((60, {"vfx": p}))
        fidx += 1
    tags_manifest.append(("skill_earth", t_start, fidx - 1))

    # E Skill: Ash Spark fire projectile / burst (4f)
    t_start = fidx
    for sub in range(4):
        im = new_canvas(w, h)
        cx, cy = 24, 24
        r = 6 - (sub % 2)
        fill_ellipse(im, cx, cy, r + 2, r, (240, 86, 28, 235))
        fill_ellipse(im, cx + 1, cy, r - 1, max(2, r - 2), (255, 224, 112, 255))
        draw_line(im, cx - 10 - sub * 2, cy, cx - 4, cy, (255, 128, 42, 200), 2)
        p = save_png(im, asset_dir / f"ember_{sub}.png")
        frames_manifest.append((65, {"vfx": p}))
        fidx += 1
    tags_manifest.append(("skill_ember", t_start, fidx - 1))

    # E Skill: Frost Spike ice lance / shards (4f)
    t_start = fidx
    for sub in range(4):
        im = new_canvas(w, h)
        cx, cy = 24, 24
        draw_line(im, cx - 9, cy, cx + 8 + sub * 2, cy, (125, 210, 255, 240), 3)
        draw_line(im, cx - 5, cy - 4, cx + 4, cy, (225, 248, 255, 255), 1)
        draw_line(im, cx - 5, cy + 4, cx + 4, cy, (185, 235, 255, 255), 1)
        p = save_png(im, asset_dir / f"frost_{sub}.png")
        frames_manifest.append((65, {"vfx": p}))
        fidx += 1
    tags_manifest.append(("skill_frost", t_start, fidx - 1))

    # Crossbow Bolt (2f)
    t_start = fidx
    for sub in range(2):
        im = new_canvas(w, h)
        draw_line(im, 14, 24, 32, 24, (196, 210, 228, 255), 2)
        fill_rect(im, 31, 23, 4, 2, (255, 235, 175, 255))
        put_px(im, 13 - sub, 23, (172, 66, 68, 240))
        put_px(im, 13 - sub, 25, (172, 66, 68, 240))
        p = save_png(im, asset_dir / f"bolt_{sub}.png")
        frames_manifest.append((70, {"vfx": p}))
        fidx += 1
    tags_manifest.append(("crossbow_bolt", t_start, fidx - 1))

    # Stalker Bleed Cross-Slash (3f)
    t_start = fidx
    for sub in range(3):
        im = new_canvas(w, h)
        span = 8 + sub * 4
        draw_line(im, 24 - span, 24 - span // 2, 24 + span, 24 + span // 2, (225, 36, 48, 245), 2)
        draw_line(im, 24 - span, 24 + span // 2, 24 + span, 24 - span // 2, (255, 128, 128, 255), 1)
        p = save_png(im, asset_dir / f"bleed_{sub}.png")
        frames_manifest.append((60, {"vfx": p}))
        fidx += 1
    tags_manifest.append(("vfx_bleed", t_start, fidx - 1))

    out_ase = ROOT / "assets" / "aseprite" / "vfx_slashes.aseprite"
    return write_manifest("vfx_slashes", w, h, ["vfx"], frames_manifest, tags_manifest, out_ase)


def generate_iso_tiles() -> Path:
    """Pixel-perfect 32x16 2:1 seamless isometric ground tiles (10 tags)."""
    w, h = 32, 16
    asset_dir = STAGING / "iso_tiles"
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    tags_manifest: List[Tuple[str, int, int]] = []

    def diamond_mask() -> np.ndarray:
        m = np.zeros((h, w), dtype=bool)
        for y in range(h):
            for x in range(w):
                dx = abs(x - 15.5)
                dy = abs(y - 7.5)
                if dx + 2.0 * dy < 16.0:
                    m[y, x] = True
        return m

    mask = diamond_mask()
    rng = np.random.default_rng(2026)

    def make_snow(variant: int, ashy: bool = False, path_style: bool = False) -> np.ndarray:
        img = new_canvas(w, h)
        if path_style:
            base = np.array([124, 130, 146, 255], dtype=np.uint8)
            mid = np.array([92, 96, 112, 255], dtype=np.uint8)
            hi = np.array([174, 190, 212, 255], dtype=np.uint8)
        elif ashy:
            base = np.array([154, 166, 184, 255], dtype=np.uint8)
            mid = np.array([124, 136, 154, 255], dtype=np.uint8)
            hi = np.array([186, 196, 212, 255], dtype=np.uint8)
        else:
            base = np.array([196, 210, 228, 255], dtype=np.uint8)
            mid = np.array([166, 184, 208, 255], dtype=np.uint8)
            hi = np.array([224, 236, 248, 255], dtype=np.uint8)
        for y in range(h):
            for x in range(w):
                if not mask[y, x]:
                    continue
                n = (math.sin((x + variant * 7) * 0.45) + math.cos((y + variant * 3) * 0.8)) * 0.5
                if n > 0.35:
                    img[y, x] = hi
                elif n < -0.35 or ((x + y) % 4 == 0 and rng.random() < 0.25):
                    img[y, x] = mid
                else:
                    img[y, x] = base
        if ashy:
            for _ in range(10):
                px, py = int(rng.integers(4, 28)), int(rng.integers(3, 13))
                if mask[py, px]:
                    img[py, px] = (54, 52, 64, 255)
        return img

    def make_stone(cracked: bool = False, border: bool = False) -> np.ndarray:
        img = new_canvas(w, h)
        base = (72, 78, 94, 255) if not border else (56, 60, 74, 255)
        dark = (46, 50, 64, 255)
        hi = (98, 108, 128, 255)
        for y in range(h):
            for x in range(w):
                if not mask[y, x]:
                    continue
                dx = abs(x - 15.5)
                dy = abs(y - 7.5)
                edge_dist = 16.0 - (dx + 2.0 * dy)
                if edge_dist < 1.8:
                    img[y, x] = dark if y > 7 else hi
                elif (x + y * 2) % 7 == 0:
                    img[y, x] = hi
                elif rng.random() < 0.14:
                    img[y, x] = dark
                else:
                    img[y, x] = base
        if cracked:
            draw_line(img, 10, 6, 16, 8, (32, 34, 46, 255))
            draw_line(img, 16, 8, 21, 10, (32, 34, 46, 255))
            draw_line(img, 16, 8, 14, 12, (32, 34, 46, 255))
        if border:
            for x in range(8, 24, 2):
                if mask[4, x]:
                    img[4, x] = (170, 188, 212, 255)
        return img

    def make_ice_water() -> np.ndarray:
        img = new_canvas(w, h)
        for y in range(h):
            for x in range(w):
                if not mask[y, x]:
                    continue
                wave = math.sin(x * 0.55 + y * 0.9)
                if wave > 0.65:
                    img[y, x] = (118, 162, 206, 255)
                elif wave < -0.4:
                    img[y, x] = (34, 54, 84, 255)
                else:
                    img[y, x] = (52, 82, 122, 255)
        return img

    def make_frozen_ice() -> np.ndarray:
        img = new_canvas(w, h)
        for y in range(h):
            for x in range(w):
                if not mask[y, x]:
                    continue
                if (x + y) % 8 == 0:
                    img[y, x] = (204, 234, 252, 255)
                else:
                    img[y, x] = (132, 186, 224, 255)
        draw_line(img, 8, 7, 17, 9, (92, 142, 186, 255))
        draw_line(img, 17, 9, 22, 6, (92, 142, 186, 255))
        return img

    def make_wood_bridge() -> np.ndarray:
        img = new_canvas(w, h)
        for y in range(h):
            for x in range(w):
                if not mask[y, x]:
                    continue
                plank = (x // 4) % 2 == 0
                if x % 4 == 0:
                    img[y, x] = (38, 28, 22, 255)
                elif plank:
                    img[y, x] = (96, 68, 48, 255)
                else:
                    img[y, x] = (82, 58, 40, 255)
                if y <= 2 or y >= 13:
                    if rng.random() < 0.35:
                        img[y, x] = (198, 214, 232, 255)
        return img

    tile_specs = [
        ("snow_a", make_snow(0, False, False)),
        ("snow_b", make_snow(1, False, False)),
        ("ash_snow", make_snow(2, True, False)),
        ("stone_slab", make_stone(False, False)),
        ("stone_cracked", make_stone(True, False)),
        ("ruin_border", make_stone(False, True)),
        ("ice_water", make_ice_water()),
        ("frozen_ice", make_frozen_ice()),
        ("wood_bridge", make_wood_bridge()),
        ("snow_path", make_snow(3, False, True)),
    ]
    for idx, (tname, im) in enumerate(tile_specs, start=1):
        p = save_png(im, asset_dir / f"{tname}.png")
        frames_manifest.append((1000, {"tile": p}))
        tags_manifest.append((tname, idx, idx))

    out_ase = ROOT / "assets" / "aseprite" / "iso_tiles.aseprite"
    return write_manifest("iso_tiles", w, h, ["tile"], frames_manifest, tags_manifest, out_ase)


def generate_props() -> List[Path]:
    """Generates individual .aseprite prop files (5 existing + 8 new MVP cluster props)."""
    manifests: List[Path] = []

    # 1. Ash Altar (48x56, 4f)
    w, h = 48, 56
    adir = STAGING / "ash_altar"
    frames = []
    for f in range(4):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 24, 48, 17, 7, SHADOW_RGBA)
        fill_ellipse(bd, 24, 44, 14, 6, (58, 62, 76, 255))
        fill_rect(bd, 14, 30, 20, 14, (74, 80, 96, 255))
        fill_ellipse(bd, 24, 28, 15, 6, (94, 102, 120, 255))
        fill_ellipse(bd, 24, 28, 11, 4, (32, 26, 28, 255))
        fill_ellipse(bd, 24, 28, 8, 3, (220, 86, 28, 255))
        sway = [0, 1, 0, -1][f]
        fh = [11, 13, 10, 12][f]
        draw_line(bd, 24, 28, 24 + sway, 28 - fh, (255, 138, 42, 255), 3)
        draw_line(bd, 24, 27, 24 + sway, 28 - fh + 3, (255, 224, 118, 255), 2)
        draw_line(bd, 20, 28, 19 - sway, 28 - fh + 5, (238, 96, 32, 255), 2)
        draw_line(bd, 28, 28, 29 + sway, 28 - fh + 6, (238, 96, 32, 255), 2)
        put_px(bd, 23 + sway, 28 - fh - 2, (255, 236, 156, 255))
        put_px(bd, 20, 36, ENEMY_EMBER)
        put_px(bd, 24, 38, ENEMY_EMBER_HI)
        put_px(bd, 28, 36, ENEMY_EMBER)
        bd = add_outline(bd)
        frames.append((130, {
            "shadow": save_png(sh, adir / f"sh_{f}.png"),
            "body": save_png(bd, adir / f"bd_{f}.png"),
        }))
    manifests.append(write_manifest("ash_altar", w, h, ["shadow", "body"], frames, [("burn", 1, 4)], ROOT / "assets" / "aseprite" / "ash_altar.aseprite"))

    # 2. Brazier (24x36, 4f)
    w, h = 24, 36
    bdir = STAGING / "brazier"
    frames = []
    for f in range(4):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 12, 31, 7, 3, SHADOW_RGBA)
        fill_rect(bd, 9, 20, 6, 11, (48, 50, 62, 255))
        fill_ellipse(bd, 12, 18, 7, 3, (74, 78, 94, 255))
        sway = [0, -1, 1, 0][f]
        draw_line(bd, 12, 17, 12 + sway, 9 - (f % 2), (255, 132, 38, 255), 3)
        draw_line(bd, 12, 17, 12 + sway, 12, (255, 224, 110, 255), 2)
        bd = add_outline(bd)
        frames.append((120, {
            "shadow": save_png(sh, bdir / f"sh_{f}.png"),
            "body": save_png(bd, bdir / f"bd_{f}.png"),
        }))
    manifests.append(write_manifest("brazier", w, h, ["shadow", "body"], frames, [("burn", 1, 4)], ROOT / "assets" / "aseprite" / "brazier.aseprite"))

    # 3. Ruin Pillar (32x64, 1f)
    w, h = 32, 64
    pdir = STAGING / "ruin_pillar"
    sh = new_canvas(w, h)
    bd = new_canvas(w, h)
    fill_ellipse(sh, 16, 56, 11, 5, SHADOW_RGBA)
    fill_rect(bd, 9, 14, 14, 42, (74, 80, 96, 255))
    fill_rect(bd, 9, 14, 5, 42, (96, 104, 124, 255))
    fill_rect(bd, 19, 14, 4, 42, (52, 56, 70, 255))
    fill_rect(bd, 7, 49, 18, 7, (62, 68, 82, 255))
    fill_rect(bd, 9, 12, 10, 4, (206, 220, 238, 255))
    fill_rect(bd, 10, 15, 6, 2, (166, 184, 208, 255))
    draw_line(bd, 14, 24, 18, 32, (36, 38, 50, 255))
    bd = add_outline(bd)
    manifests.append(write_manifest("ruin_pillar", w, h, ["shadow", "body"], [(1000, {
        "shadow": save_png(sh, pdir / "sh_0.png"),
        "body": save_png(bd, pdir / "bd_0.png"),
    })], [("idle", 1, 1)], ROOT / "assets" / "aseprite" / "ruin_pillar.aseprite"))

    # 4. Ruin Wall (48x52, 1f)
    w, h = 48, 52
    wdir = STAGING / "ruin_wall"
    sh = new_canvas(w, h)
    bd = new_canvas(w, h)
    fill_ellipse(sh, 24, 43, 18, 7, SHADOW_RGBA)
    for x in range(8, 40):
        y_bot = 43 - abs(x - 24) // 2
        y_top = y_bot - 22 - (3 if (x // 6) % 2 == 0 else 0)
        for y in range(y_top, y_bot + 1):
            col = (94, 102, 120, 255) if x < 24 else (62, 66, 82, 255)
            if y < y_top + 3:
                col = (204, 218, 236, 255)
            elif (x + y * 2) % 9 == 0:
                col = (46, 50, 62, 255)
            put_px(bd, x, y, col)
    bd = add_outline(bd)
    manifests.append(write_manifest("ruin_wall", w, h, ["shadow", "body"], [(1000, {
        "shadow": save_png(sh, wdir / "sh_0.png"),
        "body": save_png(bd, wdir / "bd_0.png"),
    })], [("idle", 1, 1)], ROOT / "assets" / "aseprite" / "ruin_wall.aseprite"))

    # 5. Snow Pine (48x64, 1f)
    w, h = 48, 64
    tdir = STAGING / "snow_pine"
    sh = new_canvas(w, h)
    bd = new_canvas(w, h)
    fill_ellipse(sh, 24, 57, 14, 5, SHADOW_RGBA)
    fill_rect(bd, 21, 43, 6, 14, (64, 44, 34, 255))
    tiers = [(24, 14, 8, 12), (24, 24, 12, 14), (24, 36, 16, 15)]
    for cx, ty, rx, th in tiers:
        for dy in range(th):
            hw = max(1, int(rx * (dy + 2) / (th + 1)))
            for x in range(cx - hw, cx + hw + 1):
                if dy < 3:
                    col = (214, 228, 244, 255) if x <= cx + 2 else (164, 184, 208, 255)
                elif x < cx:
                    col = (44, 72, 62, 255)
                else:
                    col = (28, 48, 44, 255)
                put_px(bd, x, ty + dy, col)
    bd = add_outline(bd)
    manifests.append(write_manifest("snow_pine", w, h, ["shadow", "body"], [(1000, {
        "shadow": save_png(sh, tdir / "sh_0.png"),
        "body": save_png(bd, tdir / "bd_0.png"),
    })], [("idle", 1, 1)], ROOT / "assets" / "aseprite" / "snow_pine.aseprite"))

    # 6. Shortcut Gate (64x64, closed / open)
    w, h = 64, 64
    gdir = STAGING / "shortcut_gate"
    gate_frames = []
    for is_open in (False, True):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 32, 56, 24, 7, SHADOW_RGBA)
        # Left & right stone gateposts + lintel
        fill_rect(bd, 6, 12, 10, 44, (74, 80, 96, 255))
        fill_rect(bd, 48, 12, 10, 44, (60, 66, 80, 255))
        fill_rect(bd, 6, 8, 52, 8, (88, 96, 114, 255))
        fill_rect(bd, 8, 7, 48, 3, (206, 220, 238, 255))
        # Iron portcullis bars
        bar_bottom = 22 if is_open else 54
        for bx in range(18, 47, 5):
            fill_rect(bd, bx, 16, 2, bar_bottom - 16, (52, 56, 68, 255))
            put_px(bd, bx, bar_bottom, (142, 152, 172, 255))
        fill_rect(bd, 16, bar_bottom - 6, 32, 2, (82, 88, 104, 255))
        if not is_open:
            fill_rect(bd, 16, 32, 32, 2, (82, 88, 104, 255))
        bd = add_outline(bd)
        tag_s = "open" if is_open else "closed"
        gate_frames.append((1000, {
            "shadow": save_png(sh, gdir / f"sh_{tag_s}.png"),
            "body": save_png(bd, gdir / f"bd_{tag_s}.png"),
        }))
    manifests.append(write_manifest("shortcut_gate", w, h, ["shadow", "body"], gate_frames, [("closed", 1, 1), ("open", 2, 2)], ROOT / "assets" / "aseprite" / "shortcut_gate.aseprite"))

    # 7. Lever (24x32, off / on)
    w, h = 24, 32
    ldir = STAGING / "lever"
    lever_frames = []
    for is_on in (False, True):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 12, 27, 7, 3, SHADOW_RGBA)
        fill_rect(bd, 7, 20, 10, 7, (74, 80, 96, 255))
        fill_rect(bd, 8, 19, 8, 2, (108, 118, 138, 255))
        hx = 18 if is_on else 6
        draw_line(bd, 12, 20, hx, 10, (124, 134, 154, 255), 2)
        fill_ellipse(bd, hx, 10, 2, 2, GOLD_MD if is_on else HERO_CLOAK_MD)
        bd = add_outline(bd)
        tag_s = "on" if is_on else "off"
        lever_frames.append((1000, {
            "shadow": save_png(sh, ldir / f"sh_{tag_s}.png"),
            "body": save_png(bd, ldir / f"bd_{tag_s}.png"),
        }))
    manifests.append(write_manifest("lever", w, h, ["shadow", "body"], lever_frames, [("off", 1, 1), ("on", 2, 2)], ROOT / "assets" / "aseprite" / "lever.aseprite"))

    # 8. Chest (36x36, closed 2f / open 1f)
    w, h = 36, 36
    cdir = STAGING / "chest"
    chest_frames = []
    for sub in range(3):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 18, 29, 12, 5, SHADOW_RGBA)
        fill_rect(bd, 9, 18, 18, 11, (86, 62, 42, 255))
        fill_rect(bd, 9, 18, 2, 11, HERO_STEEL_MD)
        fill_rect(bd, 25, 18, 2, 11, HERO_STEEL_MD)
        if sub < 2:
            # Closed lid with iron bands & gold lock
            fill_rect(bd, 8, 13, 20, 6, (108, 76, 52, 255))
            fill_rect(bd, 9, 13, 2, 6, HERO_STEEL_HI)
            fill_rect(bd, 25, 13, 2, 6, HERO_STEEL_HI)
            fill_rect(bd, 16, 17, 4, 4, GOLD_MD)
            if sub == 1:
                put_px(bd, 18, 18, GOLD_HI)
        else:
            # Open lid tilted back + empty dark interior
            fill_rect(bd, 10, 18, 16, 4, (24, 20, 26, 255))
            fill_rect(bd, 8, 8, 20, 6, (76, 54, 38, 255))
            fill_rect(bd, 9, 8, 2, 6, HERO_STEEL_MD)
            fill_rect(bd, 25, 8, 2, 6, HERO_STEEL_MD)
        bd = add_outline(bd)
        chest_frames.append((360 if sub < 2 else 1000, {
            "shadow": save_png(sh, cdir / f"sh_{sub}.png"),
            "body": save_png(bd, cdir / f"bd_{sub}.png"),
        }))
    manifests.append(write_manifest("chest", w, h, ["shadow", "body"], chest_frames, [("closed", 1, 2), ("open", 3, 3)], ROOT / "assets" / "aseprite" / "chest.aseprite"))

    # 9. Fog Gate (64x68, swirl 4f)
    w, h = 64, 68
    fdir = STAGING / "fog_gate"
    fog_frames = []
    for f in range(4):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 32, 60, 25, 7, SHADOW_RGBA)
        fill_rect(bd, 6, 10, 9, 50, (62, 68, 82, 255))
        fill_rect(bd, 49, 10, 9, 50, (52, 56, 70, 255))
        fill_rect(bd, 6, 6, 52, 7, (84, 90, 108, 255))
        # Swirling mist veil inside doorway
        for y in range(14, 58):
            for x in range(16, 48):
                w1 = math.sin((y * 0.25) + f * 1.57 + x * 0.14)
                w2 = math.cos((x * 0.22) - f * 1.57)
                val = w1 + w2
                if val > 0.65:
                    put_px(bd, x, y, (208, 218, 232, 235))
                elif val > -0.25:
                    put_px(bd, x, y, (132, 144, 166, 215))
                else:
                    put_px(bd, x, y, (78, 86, 104, 195))
        bd = add_outline(bd)
        fog_frames.append((130, {
            "shadow": save_png(sh, fdir / f"sh_{f}.png"),
            "body": save_png(bd, fdir / f"bd_{f}.png"),
        }))
    manifests.append(write_manifest("fog_gate", w, h, ["shadow", "body"], fog_frames, [("swirl", 1, 4)], ROOT / "assets" / "aseprite" / "fog_gate.aseprite"))

    # 10. Rune Stone (28x24, glow 4f)
    w, h = 28, 24
    rdir = STAGING / "rune_stone"
    rune_frames = []
    for f in range(4):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 14, 15, 11, 5, SHADOW_RGBA)
        fill_ellipse(bd, 14, 13, 10, 5, (64, 70, 86, 255))
        fill_ellipse(bd, 14, 12, 8, 3, (88, 96, 114, 255))
        rcol = (255, 224, 116, 255) if f in (1, 2) else (228, 134, 48, 255)
        draw_line(bd, 10, 12, 14, 10, rcol)
        draw_line(bd, 14, 10, 18, 12, rcol)
        draw_line(bd, 14, 10, 14, 14, rcol)
        bd = add_outline(bd)
        rune_frames.append((240, {
            "shadow": save_png(sh, rdir / f"sh_{f}.png"),
            "body": save_png(bd, rdir / f"bd_{f}.png"),
        }))
    manifests.append(write_manifest("rune_stone", w, h, ["shadow", "body"], rune_frames, [("glow", 1, 4)], ROOT / "assets" / "aseprite" / "rune_stone.aseprite"))

    # 11. Gold Pouch (24x24, gleam 4f)
    w, h = 24, 24
    gpdir = STAGING / "gold_pouch"
    gp_frames = []
    for f in range(4):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 12, 18, 7, 3, SHADOW_RGBA)
        fill_ellipse(bd, 12, 15, 5, 4, HERO_LEATHER_MD)
        fill_rect(bd, 10, 9, 4, 3, HERO_LEATHER_DK)
        fill_rect(bd, 10, 11, 4, 1, GOLD_MD)
        fill_rect(bd, 14, 16, 4, 2, GOLD_MD)
        put_px(bd, 15, 16, GOLD_HI)
        if f in (1, 2):
            put_px(bd, 12, 6 - (f - 1), GOLD_HI)
            put_px(bd, 16, 10, GOLD_HI)
        bd = add_outline(bd)
        gp_frames.append((200, {
            "shadow": save_png(sh, gpdir / f"sh_{f}.png"),
            "body": save_png(bd, gpdir / f"bd_{f}.png"),
        }))
    manifests.append(write_manifest("gold_pouch", w, h, ["shadow", "body"], gp_frames, [("gleam", 1, 4)], ROOT / "assets" / "aseprite" / "gold_pouch.aseprite"))

    # 12. Loot Drop Soul Wisp (24x28, pulse 4f)
    w, h = 24, 28
    lddir = STAGING / "loot_drop"
    ld_frames = []
    for f in range(4):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 12, 22, 6, 2, SHADOW_RGBA)
        bob = [0, -1, -2, -1][f]
        fill_ellipse(bd, 12, 16 + bob, 4, 5, (148, 212, 255, 220))
        fill_ellipse(bd, 12, 16 + bob, 2, 3, (238, 248, 255, 255))
        put_px(bd, 12, 9 + bob, (210, 238, 255, 220))
        bd = add_outline(bd, (60, 110, 160, 200))
        ld_frames.append((170, {
            "shadow": save_png(sh, lddir / f"sh_{f}.png"),
            "body": save_png(bd, lddir / f"bd_{f}.png"),
        }))
    manifests.append(write_manifest("loot_drop", w, h, ["shadow", "body"], ld_frames, [("pulse", 1, 4)], ROOT / "assets" / "aseprite" / "loot_drop.aseprite"))

    # 13. Snow Rock (40x32, rock_a / rock_b)
    w, h = 40, 32
    srdir = STAGING / "snow_rock"
    sr_frames = []
    for variant in (0, 1):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 20, 25, 14, 5, SHADOW_RGBA)
        rx = 12 if variant == 0 else 10
        ry = 8 if variant == 0 else 10
        fill_ellipse(bd, 20, 20, rx, ry, (66, 72, 86, 255))
        fill_ellipse(bd, 18, 18, rx - 3, ry - 3, (92, 100, 118, 255))
        # Snow cap on top
        fill_ellipse(bd, 19, 14, rx - 4, 3, (210, 224, 242, 255))
        bd = add_outline(bd)
        tname = "rock_a" if variant == 0 else "rock_b"
        sr_frames.append((1000, {
            "shadow": save_png(sh, srdir / f"sh_{tname}.png"),
            "body": save_png(bd, srdir / f"bd_{tname}.png"),
        }))
    manifests.append(write_manifest("snow_rock", w, h, ["shadow", "body"], sr_frames, [("rock_a", 1, 1), ("rock_b", 2, 2)], ROOT / "assets" / "aseprite" / "snow_rock.aseprite"))

    return manifests


def generate_ui_icons() -> Path:
    """25 crisp 16x16 pixel UI icons for HUD cores, belt items, meals, statuses & skills."""
    w, h = 16, 16
    idir = STAGING / "ui_icons"
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    tags_manifest: List[Tuple[str, int, int]] = []

    def from_mask(rows: List[str], palette: Dict[str, Tuple[int, int, int, int]]) -> np.ndarray:
        im = new_canvas(w, h)
        for ry, line in enumerate(rows):
            for rx, ch in enumerate(line):
                if ch in palette:
                    put_px(im, rx, ry, palette[ch])
        return im

    def icon_heart() -> np.ndarray:
        rows = [
            "................",
            "................",
            "...333....333...",
            "..31113..31123..",
            ".31111133112223.",
            ".31111111122223.",
            ".31111111122223.",
            "..311111122223..",
            "...3111122223...",
            "....31112223....",
            ".....311223.....",
            "......3123......",
            ".......33.......",
            "................",
            "................",
            "................",
        ]
        return from_mask(rows, {"1": (212, 46, 52, 255), "2": (156, 28, 34, 255), "3": OUTLINE})

    def icon_spark() -> np.ndarray:
        rows = [
            "................",
            ".......333......",
            "......3113......",
            ".....31123......",
            "....31123.......",
            "...31111133.....",
            "..311112223.....",
            "...3331123......",
            ".....31123......",
            "....31123.......",
            "...31123........",
            "...3123.........",
            "....33..........",
            "................",
            "................",
            "................",
        ]
        return from_mask(rows, {"1": (74, 212, 108, 255), "2": (44, 148, 72, 255), "3": OUTLINE})

    def icon_eye() -> np.ndarray:
        rows = [
            "................",
            "................",
            "................",
            ".....333333.....",
            "...3311111133...",
            "..311132231113..",
            ".31113244231113.",
            ".31113244231113.",
            "..311132231113..",
            "...3311111133...",
            ".....333333.....",
            "................",
            "................",
            "................",
            "................",
            "................",
        ]
        return from_mask(rows, {"1": (76, 178, 245, 255), "2": (36, 98, 176, 255), "3": OUTLINE, "4": (235, 248, 255, 255)})

    def icon_vessel(broken: bool) -> np.ndarray:
        im = new_canvas(w, h)
        fill_rect(im, 6, 2, 4, 2, HERO_STEEL_MD)
        fill_ellipse(im, 8, 9, 4.5, 5.0, HERO_STEEL_DK if broken else (88, 76, 48, 255))
        fill_ellipse(im, 8, 9, 3.0, 3.5, (52, 54, 66, 255) if broken else GOLD_MD)
        if broken:
            draw_line(im, 6, 5, 10, 12, OUTLINE)
            draw_line(im, 10, 6, 7, 13, (25, 25, 32, 255))
        else:
            put_px(im, 7, 8, GOLD_HI)
        return add_outline(im)

    def icon_bandage() -> np.ndarray:
        im = new_canvas(w, h)
        fill_ellipse(im, 8, 8, 5.0, 5.0, (224, 214, 198, 255))
        fill_ellipse(im, 8, 8, 2.2, 2.2, (162, 148, 132, 255))
        fill_rect(im, 7, 5, 2, 6, HERO_CLOAK_MD)
        fill_rect(im, 5, 7, 6, 2, HERO_CLOAK_MD)
        return add_outline(im)

    def icon_focus_salt() -> np.ndarray:
        im = new_canvas(w, h)
        fill_rect(im, 6, 2, 4, 3, HERO_LEATHER_MD)
        fill_rect(im, 5, 5, 6, 8, (64, 162, 232, 255))
        fill_rect(im, 6, 6, 2, 6, (168, 226, 255, 255))
        return add_outline(im)

    def icon_antidote() -> np.ndarray:
        im = new_canvas(w, h)
        fill_rect(im, 6, 2, 4, 3, HERO_LEATHER_MD)
        fill_ellipse(im, 8, 10, 4.5, 4.5, (72, 186, 88, 255))
        fill_rect(im, 6, 7, 2, 3, (162, 242, 156, 255))
        return add_outline(im)

    def icon_ash_resin() -> np.ndarray:
        im = new_canvas(w, h)
        fill_ellipse(im, 8, 10, 4.5, 4.0, (78, 58, 42, 255))
        fill_ellipse(im, 8, 6, 3.0, 3.0, ENEMY_EMBER)
        put_px(im, 8, 5, ENEMY_EMBER_HI)
        return add_outline(im)

    def icon_ration() -> np.ndarray:
        im = new_canvas(w, h)
        fill_rect(im, 3, 5, 10, 6, (136, 84, 52, 255))
        fill_rect(im, 4, 6, 8, 2, (176, 118, 76, 255))
        fill_rect(im, 7, 4, 2, 8, (210, 194, 152, 255))
        return add_outline(im)

    def icon_venison() -> np.ndarray:
        im = new_canvas(w, h)
        fill_ellipse(im, 7, 8, 4.5, 3.5, (158, 64, 48, 255))
        fill_rect(im, 10, 7, 4, 2, (226, 218, 198, 255))
        put_px(im, 6, 7, (216, 124, 86, 255))
        return add_outline(im)

    def icon_stew() -> np.ndarray:
        im = new_canvas(w, h)
        fill_ellipse(im, 8, 10, 5.5, 3.5, HERO_STEEL_DK)
        fill_ellipse(im, 8, 8, 4.5, 2.0, (198, 118, 48, 255))
        put_px(im, 6, 4, HERO_FUR_HI)
        put_px(im, 10, 3, HERO_FUR_HI)
        return add_outline(im)

    def icon_meat() -> np.ndarray:
        im = new_canvas(w, h)
        fill_ellipse(im, 8, 8, 5.0, 4.0, (168, 46, 52, 255))
        fill_ellipse(im, 7, 7, 2.0, 1.5, (224, 148, 148, 255))
        return add_outline(im)

    def icon_herb() -> np.ndarray:
        im = new_canvas(w, h)
        draw_line(im, 8, 13, 8, 5, (58, 142, 68, 255))
        fill_ellipse(im, 5, 8, 2.5, 1.5, (92, 194, 98, 255))
        fill_ellipse(im, 11, 7, 2.5, 1.5, (92, 194, 98, 255))
        fill_ellipse(im, 8, 4, 2.0, 2.0, (138, 228, 142, 255))
        return add_outline(im)

    def icon_status(col: Tuple[int, int, int, int], pattern: str) -> np.ndarray:
        im = new_canvas(w, h)
        if pattern == "stun":
            draw_line(im, 3, 8, 12, 8, col, 2)
            draw_line(im, 8, 3, 8, 12, col, 2)
        elif pattern == "frost":
            draw_line(im, 3, 8, 12, 8, col)
            draw_line(im, 8, 3, 8, 12, col)
            draw_line(im, 4, 4, 11, 11, col)
            draw_line(im, 11, 4, 4, 11, col)
        elif pattern == "bleed":
            fill_ellipse(im, 8, 10, 3.5, 4.0, col)
            fill_rect(im, 7, 4, 2, 4, col)
        elif pattern == "poison":
            fill_ellipse(im, 8, 8, 4.0, 4.0, col)
            put_px(im, 6, 7, OUTLINE)
            put_px(im, 10, 7, OUTLINE)
        else:  # toxicity
            fill_rect(im, 5, 4, 6, 8, col)
            put_px(im, 6, 6, OUTLINE)
            put_px(im, 9, 6, OUTLINE)
        return add_outline(im)

    def icon_skill(kind: str) -> np.ndarray:
        im = new_canvas(w, h)
        if kind == "earth":
            draw_line(im, 3, 12, 12, 4, GOLD_MD, 2)
            fill_rect(im, 3, 11, 10, 2, ENEMY_EMBER)
        elif kind == "rush":
            draw_line(im, 2, 8, 12, 8, HERO_STEEL_HI, 2)
            draw_line(im, 9, 4, 13, 8, HERO_STEEL_HI)
            draw_line(im, 9, 12, 13, 8, HERO_STEEL_HI)
        elif kind == "ember":
            fill_ellipse(im, 8, 9, 4.0, 4.5, ENEMY_EMBER)
            fill_ellipse(im, 8, 9, 2.0, 2.5, ENEMY_EMBER_HI)
        else:  # frost
            draw_line(im, 3, 12, 13, 3, (128, 212, 255, 255), 2)
            put_px(im, 12, 4, (230, 248, 255, 255))
        return add_outline(im)

    def icon_gold() -> np.ndarray:
        im = new_canvas(w, h)
        fill_ellipse(im, 8, 8, 5.0, 5.0, GOLD_MD)
        fill_ellipse(im, 7, 7, 3.0, 3.0, GOLD_HI)
        fill_rect(im, 7, 6, 2, 4, GOLD_DK)
        return add_outline(im)

    def icon_relic() -> np.ndarray:
        im = new_canvas(w, h)
        fill_ellipse(im, 8, 8, 4.5, 5.0, (78, 168, 238, 255))
        fill_ellipse(im, 8, 8, 2.0, 2.5, (218, 244, 255, 255))
        fill_rect(im, 7, 2, 2, 2, GOLD_MD)
        fill_rect(im, 7, 12, 2, 2, GOLD_MD)
        return add_outline(im)

    def icon_weapon_sword() -> np.ndarray:
        im = new_canvas(w, h)
        # Diagonal northern steel longsword + crossguard + gold pommel
        draw_line(im, 4, 12, 13, 3, HERO_STEEL_MD, 2)
        draw_line(im, 5, 11, 13, 3, HERO_STEEL_HI, 1)
        put_px(im, 13, 2, (238, 246, 255, 255))
        draw_line(im, 3, 9, 7, 13, GOLD_MD, 2)
        draw_line(im, 3, 9, 6, 12, GOLD_HI, 1)
        draw_line(im, 2, 13, 4, 11, HERO_LEATHER_MD, 1)
        put_px(im, 2, 14, GOLD_HI)
        # Small heater shield silhouette behind lower-right
        fill_rect(im, 9, 9, 5, 4, HERO_STEEL_DK)
        fill_rect(im, 10, 10, 3, 2, HERO_CLOAK_MD)
        put_px(im, 11, 13, HERO_STEEL_DK)
        put_px(im, 11, 11, GOLD_HI)
        return add_outline(im)

    def icon_weapon_axe() -> np.ndarray:
        im = new_canvas(w, h)
        # Diagonal haft
        draw_line(im, 3, 13, 12, 4, HERO_LEATHER_MD, 2)
        draw_line(im, 3, 12, 11, 4, HERO_LEATHER_DK, 1)
        put_px(im, 2, 14, GOLD_MD)
        # Heavy double-bitted ash greataxe head with ember edge
        fill_ellipse(im, 11, 6, 4.0, 3.0, ENEMY_IRON_MD)
        fill_ellipse(im, 10, 5, 3.0, 2.2, HERO_STEEL_MD)
        draw_line(im, 13, 3, 14, 7, ENEMY_EMBER, 1)
        draw_line(im, 8, 2, 12, 2, ENEMY_EMBER_HI, 1)
        put_px(im, 11, 5, HERO_STEEL_HI)
        return add_outline(im)

    def icon_ult(kind: str) -> np.ndarray:
        im = new_canvas(w, h)
        if kind == "steel":
            # Radiant golden shockwave & cleaving blade
            fill_ellipse(im, 8, 9, 5.5, 4.5, GOLD_DK)
            fill_ellipse(im, 8, 9, 3.5, 2.8, GOLD_MD)
            draw_line(im, 3, 13, 13, 3, HERO_STEEL_HI, 2)
            draw_line(im, 4, 12, 13, 3, (255, 248, 212, 255), 1)
            put_px(im, 3, 5, GOLD_HI)
            put_px(im, 12, 12, GOLD_HI)
        elif kind == "cinder":
            # Cinder Rift: blazing flame vortex + ember slash
            fill_ellipse(im, 8, 9, 5.5, 5.0, (198, 54, 24, 255))
            fill_ellipse(im, 8, 9, 3.8, 3.6, ENEMY_EMBER)
            fill_ellipse(im, 8, 8, 2.0, 2.2, ENEMY_EMBER_HI)
            draw_line(im, 3, 12, 13, 3, GOLD_HI, 1)
            put_px(im, 5, 4, ENEMY_EMBER_HI)
            put_px(im, 12, 11, ENEMY_EMBER)
        else:  # frost
            # Frost Verdict: crystalline 6-point frost star + runeblade
            draw_line(im, 8, 2, 8, 14, (98, 198, 255, 255), 2)
            draw_line(im, 2, 8, 14, 8, (98, 198, 255, 255), 2)
            draw_line(im, 4, 4, 12, 12, (164, 228, 255, 255), 1)
            draw_line(im, 12, 4, 4, 12, (164, 228, 255, 255), 1)
            fill_ellipse(im, 8, 8, 2.2, 2.2, (238, 252, 255, 255))
        return add_outline(im)

    def icon_status_dazed() -> np.ndarray:
        im = new_canvas(w, h)
        # Cracked focus diamond (Focus Depleted / Растерянность)
        fill_ellipse(im, 8, 8, 4.5, 5.5, (158, 62, 112, 255))
        fill_ellipse(im, 8, 8, 2.8, 3.8, (224, 96, 136, 255))
        draw_line(im, 7, 3, 9, 7, OUTLINE, 1)
        draw_line(im, 9, 7, 6, 12, OUTLINE, 1)
        put_px(im, 6, 6, (255, 200, 218, 255))
        return add_outline(im)

    def icon_stealth() -> np.ndarray:
        im = new_canvas(w, h)
        fill_ellipse(im, 8, 8, 6.0, 3.2, HERO_STEEL_DK)
        fill_ellipse(im, 8, 8, 4.2, 2.2, (124, 168, 212, 255))
        fill_rect(im, 7, 6, 2, 4, OUTLINE)
        put_px(im, 7, 7, (220, 240, 255, 255))
        draw_line(im, 3, 5, 13, 5, HERO_STEEL_HI, 1)
        return add_outline(im)

    def icon_counter() -> np.ndarray:
        im = new_canvas(w, h)
        # Crossed parry flash / steel counter burst
        draw_line(im, 3, 12, 12, 3, (128, 234, 255, 255), 2)
        draw_line(im, 4, 4, 12, 12, GOLD_HI, 1)
        fill_ellipse(im, 8, 8, 2.4, 2.4, (245, 252, 255, 255))
        put_px(im, 8, 2, GOLD_HI)
        put_px(im, 8, 13, GOLD_HI)
        return add_outline(im)

    def icon_lock() -> np.ndarray:
        im = new_canvas(w, h)
        # Wrought-iron padlock
        draw_line(im, 5, 7, 5, 4, HERO_STEEL_MD, 1)
        draw_line(im, 10, 7, 10, 4, HERO_STEEL_MD, 1)
        draw_line(im, 6, 3, 9, 3, HERO_STEEL_HI, 1)
        fill_rect(im, 4, 7, 8, 6, ENEMY_IRON_MD)
        fill_rect(im, 5, 8, 6, 4, ENEMY_IRON_HI)
        fill_rect(im, 7, 9, 2, 2, OUTLINE)
        return add_outline(im)

    def icon_north_candy() -> np.ndarray:
        im = new_canvas(w, h)
        # Crystalline northern candy/lozenge wrapped in parchment tails
        draw_line(im, 2, 11, 4, 9, (198, 214, 232, 255), 2)
        draw_line(im, 11, 4, 13, 2, (198, 214, 232, 255), 2)
        fill_ellipse(im, 8, 8, 4.0, 4.0, (74, 186, 238, 255))
        fill_ellipse(im, 7, 7, 2.2, 2.2, (186, 242, 255, 255))
        draw_line(im, 6, 10, 10, 6, (245, 252, 255, 255), 1)
        return add_outline(im)

    specs = [
        ("core_hp", icon_heart()),
        ("core_stamina", icon_spark()),
        ("core_focus", icon_eye()),
        ("vessel_full", icon_vessel(False)),
        ("vessel_broken", icon_vessel(True)),
        ("item_bandage", icon_bandage()),
        ("item_focus_salt", icon_focus_salt()),
        ("item_antidote", icon_antidote()),
        ("item_ash_resin", icon_ash_resin()),
        ("item_ration", icon_ration()),
        ("meal_venison", icon_venison()),
        ("meal_stew", icon_stew()),
        ("ing_meat", icon_meat()),
        ("ing_herb", icon_herb()),
        ("status_stun", icon_status((248, 202, 68, 255), "stun")),
        ("status_frost", icon_status((112, 208, 255, 255), "frost")),
        ("status_bleed", icon_status((222, 42, 54, 255), "bleed")),
        ("status_poison", icon_status((88, 208, 92, 255), "poison")),
        ("status_toxicity", icon_status((164, 98, 214, 255), "tox")),
        ("skill_earth", icon_skill("earth")),
        ("skill_rush", icon_skill("rush")),
        ("skill_ember", icon_skill("ember")),
        ("skill_frost", icon_skill("frost")),
        ("icon_gold", icon_gold()),
        ("icon_relic", icon_relic()),
        ("weapon_north_sword", icon_weapon_sword()),
        ("weapon_ash_greataxe", icon_weapon_axe()),
        ("ult_steel_sunder", icon_ult("steel")),
        ("ult_cinder_rift", icon_ult("cinder")),
        ("ult_frost_verdict", icon_ult("frost")),
        ("status_dazed", icon_status_dazed()),
        ("icon_stealth", icon_stealth()),
        ("icon_counter", icon_counter()),
        ("icon_lock", icon_lock()),
        ("item_north_candy", icon_north_candy()),
    ]
    for idx, (tname, im) in enumerate(specs, start=1):
        p = save_png(im, idir / f"{tname}.png")
        frames_manifest.append((1000, {"icon": p}))
        tags_manifest.append((tname, idx, idx))

    out_ase = ROOT / "assets" / "aseprite" / "ui_icons.aseprite"
    return write_manifest("ui_icons", w, h, ["icon"], frames_manifest, tags_manifest, out_ase)


def generate_ui_hud_frames() -> Path:
    """Gothic dark-iron & tarnished-gold pixel-art HUD frames (64x64 cells, editable in Aseprite)."""
    w, h = 64, 64
    fdir = STAGING / "ui_hud_frames"
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    tags_manifest: List[Tuple[str, int, int]] = []

    BG_DARK = (14, 15, 22, 228)
    BG_INNER = (22, 24, 34, 215)
    IRON_DK = (40, 42, 54, 255)
    IRON_MD = (78, 82, 98, 255)
    IRON_HI = (126, 134, 152, 255)
    TRIM_DK = (120, 92, 38, 255)
    TRIM_MD = (188, 148, 62, 255)
    TRIM_HI = (242, 208, 114, 255)

    def draw_ornate_box(bw: int, bh: int, gold_border: bool = False, crown: bool = False) -> np.ndarray:
        im = new_canvas(w, h)
        x0 = (w - bw) // 2
        y0 = (h - bh) // 2
        x1 = x0 + bw - 1
        y1 = y0 + bh - 1

        # Outer shadow border + smoked glass interior
        fill_rect(im, x0, y0, bw, bh, OUTLINE)
        fill_rect(im, x0 + 1, y0 + 1, bw - 2, bh - 2, TRIM_DK if gold_border else IRON_DK)
        fill_rect(im, x0 + 2, y0 + 2, bw - 4, bh - 4, TRIM_MD if gold_border else IRON_MD)
        fill_rect(im, x0 + 3, y0 + 3, bw - 6, bh - 6, BG_DARK)
        fill_rect(im, x0 + 4, y0 + 4, bw - 8, bh - 8, BG_INNER)

        # Subtle top specular highlight & bottom dark bevel
        draw_line(im, x0 + 3, y0 + 2, x1 - 3, y0 + 2, TRIM_HI if gold_border else IRON_HI, 1)
        draw_line(im, x0 + 3, y1 - 2, x1 - 3, y1 - 2, TRIM_DK if gold_border else IRON_DK, 1)

        # Corner rivets / gothic filigree studs
        rivet_col = TRIM_HI if gold_border else TRIM_MD
        for cx, cy in [(x0 + 2, y0 + 2), (x1 - 2, y0 + 2), (x0 + 2, y1 - 2), (x1 - 2, y1 - 2)]:
            fill_rect(im, cx - 1, cy - 1, 3, 3, TRIM_DK if gold_border else IRON_DK)
            put_px(im, cx, cy, rivet_col)

        # Optional top/bottom gothic diamond accent for main Weapon card
        if crown:
            mid_x = (x0 + x1) // 2
            for dx, dy in [(0, -1), (-1, 0), (0, 0), (1, 0), (0, 1)]:
                put_px(im, mid_x + dx, y0 + 1 + dy, TRIM_MD)
                put_px(im, mid_x + dx, y1 - 1 + dy, TRIM_MD)
            put_px(im, mid_x, y0 + 1, TRIM_HI)
            put_px(im, mid_x, y1 - 1, TRIM_HI)
        return im

    def draw_ult_medallion(ready: bool = False) -> np.ndarray:
        im = new_canvas(w, h)
        cx, cy = 32, 32
        fill_ellipse(im, cx, cy, 26.0, 26.0, OUTLINE)
        fill_ellipse(im, cx, cy, 24.5, 24.5, TRIM_DK if ready else IRON_DK)
        fill_ellipse(im, cx, cy, 23.0, 23.0, TRIM_HI if ready else IRON_MD)
        fill_ellipse(im, cx, cy, 21.0, 21.0, TRIM_DK if ready else IRON_DK)
        fill_ellipse(im, cx, cy, 19.5, 19.5, BG_DARK)
        fill_ellipse(im, cx, cy, 17.5, 17.5, BG_INNER)
        # Cardinal gothic studs (N, S, E, W)
        stud = TRIM_HI if ready else TRIM_MD
        for px, py in [(cx, cy - 23), (cx, cy + 23), (cx - 23, cy), (cx + 23, cy)]:
            fill_rect(im, px - 1, py - 1, 3, 3, OUTLINE)
            put_px(im, px, py, stud)
            put_px(im, px - 1, py, TRIM_MD if ready else IRON_HI)
            put_px(im, px + 1, py, TRIM_MD if ready else IRON_HI)
        return im

    frame_specs = [
        ("slot_weapon", draw_ornate_box(42, 62, gold_border=False, crown=True)),
        ("slot_skill", draw_ornate_box(36, 46, gold_border=False, crown=False)),
        ("slot_item", draw_ornate_box(32, 32, gold_border=False, crown=False)),
        ("slot_item_active", draw_ornate_box(32, 32, gold_border=True, crown=False)),
        ("ult_ring", draw_ult_medallion(ready=False)),
        ("ult_ring_ready", draw_ult_medallion(ready=True)),
    ]
    for idx, (tname, im) in enumerate(frame_specs, start=1):
        p = save_png(im, fdir / f"{tname}.png")
        frames_manifest.append((1000, {"frame": p}))
        tags_manifest.append((tname, idx, idx))

    out_ase = ROOT / "assets" / "aseprite" / "ui_hud_frames.aseprite"
    return write_manifest("ui_hud_frames", w, h, ["frame"], frames_manifest, tags_manifest, out_ase)


def generate_all_manifests() -> List[Path]:
    STAGING.mkdir(parents=True, exist_ok=True)
    manifests: List[Path] = []

    hero_tags = [
        ("idle", 2, 340),
        ("walk", 4, 130),
        ("dodge", 3, 95),
        ("block", 1, 200),
        ("windup", 2, 110),
        ("attack", 2, 85),
        ("use_item", 2, 180),
        ("meditate", 2, 420),
        ("stagger", 1, 220),
        ("death", 2, 280),
    ]
    manifests.append(generate_character_asset("hero_warrior", 48, 48, 1.0, False, hero_tags, "hero"))

    enemy_tags = [
        ("idle", 2, 360),
        ("walk", 4, 160),
        ("windup_cleave", 2, 240),
        ("windup_slam", 2, 280),
        ("attack", 2, 95),
        ("stagger", 1, 240),
        ("kneel", 2, 300),
        ("death", 2, 300),
    ]
    manifests.append(generate_character_asset("enemy_ash_knight", 64, 64, 1.25, True, enemy_tags, "ash_knight"))

    melee_mob_tags = [
        ("idle", 2, 340),
        ("walk", 4, 145),
        ("windup_cleave", 2, 200),
        ("attack", 2, 85),
        ("stagger", 1, 220),
        ("kneel", 2, 280),
        ("death", 2, 280),
    ]
    manifests.append(generate_character_asset("enemy_footman", 48, 48, 0.98, True, melee_mob_tags, "footman"))
    manifests.append(generate_character_asset("enemy_stalker", 48, 48, 0.92, True, melee_mob_tags, "stalker"))

    crossbow_tags = [
        ("idle", 2, 350),
        ("walk", 4, 150),
        ("windup_aim", 2, 280),
        ("attack", 2, 100),
        ("stagger", 1, 220),
        ("kneel", 2, 280),
        ("death", 2, 280),
    ]
    manifests.append(generate_character_asset("enemy_crossbow", 48, 48, 0.95, True, crossbow_tags, "crossbow"))

    manifests.append(generate_merchant_asset())
    manifests.append(generate_weapons_asset())
    manifests.append(generate_vfx_slashes())
    manifests.append(generate_iso_tiles())
    manifests.extend(generate_props())
    manifests.append(generate_ui_icons())
    manifests.append(generate_ui_hud_frames())
    return manifests


if __name__ == "__main__":
    out = generate_all_manifests()
    print(f"Generated {len(out)} Aseprite build manifests in {STAGING}")
