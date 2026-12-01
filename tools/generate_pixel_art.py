"""
Procedural pixel-art generator for Project Snow 2D Vertical Slice.
Synthesizes crisp, dark-fantasy pixel art frames into tools/_staging/ manifests
which aseprite_pipeline.py then assembles into layered .aseprite source files.
"""

from __future__ import annotations

import math
import os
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

# Enemy (Ash Knight) palette
ENEMY_IRON_DK = (38, 36, 46, 255)
ENEMY_IRON_MD = (64, 62, 76, 255)
ENEMY_IRON_HI = (102, 102, 122, 255)
ENEMY_CAPE_DK = (48, 24, 28, 255)
ENEMY_CAPE_MD = (78, 36, 38, 255)
ENEMY_EMBER = (255, 136, 42, 255)
ENEMY_EMBER_HI = (255, 214, 104, 255)
ENEMY_HORN = (158, 150, 138, 255)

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
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """
    Renders one humanoid frame (shadow, body, sockets) for a given direction & pose.
    Foot anchor is at (canvas_w // 2, canvas_h - 6).
    """
    shadow = new_canvas(canvas_w, canvas_h)
    body = new_canvas(canvas_w, canvas_h)
    sockets = new_canvas(canvas_w, canvas_h)

    ax = canvas_w // 2
    ay = canvas_h - 6

    if is_enemy:
        steel_dk, steel_md, steel_hi = ENEMY_IRON_DK, ENEMY_IRON_MD, ENEMY_IRON_HI
        cloak_dk, cloak_md, cloak_hi = ENEMY_CAPE_DK, ENEMY_CAPE_MD, ENEMY_EMBER
        trim_col = ENEMY_HORN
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
        # Tucked forward warrior roll
        bob_y = 2 if sub_idx == 1 else 1
        torso_drop = 4 if sub_idx == 1 else 2
        lean_x = 3 if dir_name in ("e", "se", "ne") else 0
    elif pose == "block":
        torso_drop = 1
        arm_l_off = (2, -3)
        arm_r_off = (-1, -1)
    elif pose in ("windup", "windup_cleave", "windup_slam"):
        # Exaggerated Dark Souls anticipation frame!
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
            # Fallen silhouette on snow
            fill_ellipse(body, ax, ay - 2, int(10 * scale), int(4 * scale), steel_dk)
            fill_ellipse(body, ax - 2, ay - 3, int(6 * scale), int(3 * scale), cloak_md)
            fill_rect(body, ax + 4, ay - 5, int(5 * scale), int(4 * scale), steel_md)
            body = add_outline(body)
            return shadow, body, sockets

    # Direction vectors for placing front/back parts & hands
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
    if pose == "kneel":
        fill_rect(body, cx - int(4 * s), ay - int(5 * s), int(4 * s), int(4 * s), steel_dk)
        fill_rect(body, cx + int(1 * s), ay - int(4 * s), int(4 * s), int(3 * s), HERO_LEATHER_DK)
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

    # --- Cloak (drawn behind body when facing south/east, over back when facing north) ---
    torso_w = int(round((9 if not facing_side else 8) * s))
    torso_h = int(round(10 * s))
    torso_y = hip_y - torso_h + 1

    if not facing_back:
        # Cloak peeks from behind shoulders
        cloak_x = cx - torso_w // 2 - (2 if dx > 0 else 0)
        fill_rect(body, cloak_x, torso_y + 1, torso_w + 1, torso_h + 3, cloak_dk)
        if dx > 0:
            fill_rect(body, cloak_x - 2, torso_y + 3, 3, torso_h, cloak_md)

    # --- Torso Armor ---
    tx = cx - torso_w // 2
    fill_rect(body, tx, torso_y, torso_w, torso_h, steel_dk)
    fill_rect(body, tx + 1, torso_y + 1, max(2, torso_w - 2), max(2, torso_h - 3), steel_md)
    # Specular highlight strip on chest / shoulder
    fill_rect(body, tx + (torso_w // 2 if dx >= 0 else 1), torso_y + 1, max(1, torso_w // 3), max(2, torso_h // 2), steel_hi)
    # Leather belt
    fill_rect(body, tx, torso_y + torso_h - 2, torso_w, 2, HERO_LEATHER_MD)

    if facing_back:
        # Cloak & fur mantle dominate the back view
        fill_rect(body, tx - 1, torso_y + 2, torso_w + 2, torso_h + 3, cloak_md)
        fill_rect(body, tx + 1, torso_y + 3, max(2, torso_w - 3), torso_h, cloak_dk)
        fill_rect(body, tx - 1, torso_y, torso_w + 2, 3, HERO_FUR_MD if not is_enemy else steel_dk)
        put_px(body, tx + 1, torso_y, trim_col)
        put_px(body, tx + torso_w - 2, torso_y, trim_col)
    else:
        # Fur collar / tabard detail
        fill_rect(body, tx, torso_y, torso_w, 2, HERO_FUR_MD if not is_enemy else steel_hi)
        if not is_enemy:
            fill_rect(body, cx - 1, torso_y + 2, 2, torso_h - 2, cloak_md)
        else:
            # Glowing ember core crack on Ash Knight chest
            put_px(body, cx, torso_y + 4, ENEMY_EMBER)
            put_px(body, cx + (1 if dx > 0 else 0), torso_y + 5, ENEMY_EMBER_HI)

    # Shoulder pauldrons
    fill_rect(body, tx - 2, torso_y, 3, 4, steel_hi)
    fill_rect(body, tx + torso_w - 1, torso_y, 3, 4, steel_md)

    # --- Helmet / Head ---
    head_r_x = int(round(4.0 * s))
    head_r_y = int(round(4.0 * s))
    head_cy = torso_y - head_r_y + 1
    fill_ellipse(body, cx, head_cy, head_r_x, head_r_y, steel_dk)
    fill_ellipse(body, cx + (1 if dx > 0 else 0), head_cy - 1, max(1.5, head_r_x - 1.2), max(1.5, head_r_y - 1.2), steel_md)
    put_px(body, cx, head_cy - head_r_y + 1, steel_hi)

    if is_enemy:
        # Horned helm + glowing ember visor
        put_px(body, cx - head_r_x, head_cy - 2, trim_col)
        put_px(body, cx - head_r_x - 1, head_cy - 4, trim_col)
        put_px(body, cx + head_r_x, head_cy - 2, trim_col)
        put_px(body, cx + head_r_x + 1, head_cy - 4, trim_col)
        if not facing_back:
            vx = cx + (1 if dx > 0 else -1)
            fill_rect(body, vx, head_cy, 3 if dir_name == "s" else 2, 1, ENEMY_EMBER)
            put_px(body, vx, head_cy, ENEMY_EMBER_HI)
    else:
        # Northern knight hood / visor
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
    else:  # "n"
        hr_x = cx + torso_w // 2 + 2 + arm_r_off[0]
        hr_y = shoulder_y + 2 + arm_r_off[1]
        hl_x = cx - torso_w // 2 - 2 + arm_l_off[0]
        hl_y = shoulder_y + 2 + arm_l_off[1]

    # Draw gauntleted arms reaching toward sockets
    draw_line(body, cx + (torso_w // 2 if dx >= 0 else -torso_w // 2), shoulder_y, hr_x, hr_y, steel_md, 2)
    put_px(body, hr_x, hr_y, steel_hi)
    if not facing_back:
        draw_line(body, cx - torso_w // 2, shoulder_y, hl_x, hl_y, steel_dk, 2)
        put_px(body, hl_x, hl_y, steel_md)

    body = add_outline(body)

    # Mark exact socket pixels on the 'sockets' layer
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
) -> Path:
    """
    tag_specs: list of (pose_name, count, duration_ms)
    Creates 5 directional sets of every tag: <pose>_<dir>.
    """
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    tags_manifest: List[Tuple[str, int, int]] = []
    frame_idx = 1

    asset_dir = STAGING / asset_name
    for d in DIRS:
        for pose_name, count, dur_ms in tag_specs:
            t_start = frame_idx
            for sub in range(count):
                sh, bd, sk = _draw_humanoid_frame(w, h, d, pose_name, sub, scale, is_enemy)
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


def generate_weapons_asset() -> Path:
    """Generates 32x32 weapons sheet with #ff00ff grip pivot marker on sockets layer."""
    w, h = 32, 32
    asset_dir = STAGING / "weapons"
    frames_manifest: List[Tuple[int, Dict[str, str]]] = []
    tags_manifest: List[Tuple[str, int, int]] = []

    def make_sword() -> Tuple[np.ndarray, np.ndarray]:
        img = new_canvas(w, h)
        sk = new_canvas(w, h)
        gx, gy = 16, 24
        # Pommel & grip
        fill_rect(img, gx - 1, gy + 1, 2, 3, HERO_LEATHER_MD)
        put_px(img, gx, gy + 4, (206, 178, 96, 255))
        # Crossguard
        fill_rect(img, gx - 4, gy - 1, 8, 2, (166, 176, 194, 255))
        # Blade (vertical pointing up)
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
        # Kite/heater shield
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
        # Heavy wooden/iron haft
        fill_rect(img, gx - 1, 5, 2, 24, HERO_LEATHER_DK)
        put_px(img, gx, 28, HERO_STEEL_MD)
        # Massive double-bearded axe head with glowing ember edge
        fill_rect(img, gx - 7, 6, 6, 9, ENEMY_IRON_MD)
        fill_rect(img, gx + 1, 7, 5, 7, ENEMY_IRON_DK)
        fill_rect(img, gx - 8, 5, 2, 11, HERO_STEEL_HI)
        # Ember rune glow along cutting edge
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

    specs = [
        ("north_sword", make_sword),
        ("north_shield", make_shield),
        ("ash_greataxe", make_ash_greataxe),
        ("enemy_greataxe", make_enemy_greataxe),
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
    """48x48 frame-by-frame pixel slash arcs and parry sparks."""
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
                    # Wrap-safe check around [-pi, pi]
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

    # Greataxe slash (4f wide fiery cleave)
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

    # Parry sparks (4f golden starburst)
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

    out_ase = ROOT / "assets" / "aseprite" / "vfx_slashes.aseprite"
    return write_manifest("vfx_slashes", w, h, ["vfx"], frames_manifest, tags_manifest, out_ase)


def generate_iso_tiles() -> Path:
    """Pixel-perfect 32x16 2:1 seamless isometric ground tiles."""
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

    def make_snow(variant: int, ashy: bool = False) -> np.ndarray:
        img = new_canvas(w, h)
        base = np.array([154, 166, 184, 255] if ashy else [196, 210, 228, 255], dtype=np.uint8)
        mid = np.array([124, 136, 154, 255] if ashy else [166, 184, 208, 255], dtype=np.uint8)
        hi = np.array([186, 196, 212, 255] if ashy else [224, 236, 248, 255], dtype=np.uint8)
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
            # Scattered charcoal ash specks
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
            # Frost dusted edges
            for x in range(8, 24, 2):
                if mask[4, x]:
                    img[4, x] = (170, 188, 212, 255)
        return img

    tile_specs = [
        ("snow_a", make_snow(0, False)),
        ("snow_b", make_snow(1, False)),
        ("ash_snow", make_snow(2, True)),
        ("stone_slab", make_stone(False, False)),
        ("stone_cracked", make_stone(True, False)),
        ("ruin_border", make_stone(False, True)),
    ]
    for idx, (tname, im) in enumerate(tile_specs, start=1):
        p = save_png(im, asset_dir / f"{tname}.png")
        frames_manifest.append((1000, {"tile": p}))
        tags_manifest.append((tname, idx, idx))

    out_ase = ROOT / "assets" / "aseprite" / "iso_tiles.aseprite"
    return write_manifest("iso_tiles", w, h, ["tile"], frames_manifest, tags_manifest, out_ase)


def generate_props() -> List[Path]:
    """Generates individual .aseprite prop files (ash_altar, brazier, ruin_pillar, ruin_wall, snow_pine)."""
    manifests: List[Path] = []

    # 1. Ash Altar (48x56, 4 frames flickering sacred flame)
    w, h = 48, 56
    adir = STAGING / "ash_altar"
    frames = []
    for f in range(4):
        sh = new_canvas(w, h)
        bd = new_canvas(w, h)
        fill_ellipse(sh, 24, 48, 17, 7, SHADOW_RGBA)
        # Octagonal stone basin & pedestal
        fill_ellipse(bd, 24, 44, 14, 6, (58, 62, 76, 255))
        fill_rect(bd, 14, 30, 20, 14, (74, 80, 96, 255))
        fill_ellipse(bd, 24, 28, 15, 6, (94, 102, 120, 255))
        fill_ellipse(bd, 24, 28, 11, 4, (32, 26, 28, 255))
        # Glowing coal bed & flickering flame
        fill_ellipse(bd, 24, 28, 8, 3, (220, 86, 28, 255))
        sway = [0, 1, 0, -1][f]
        fh = [11, 13, 10, 12][f]
        draw_line(bd, 24, 28, 24 + sway, 28 - fh, (255, 138, 42, 255), 3)
        draw_line(bd, 24, 27, 24 + sway, 28 - fh + 3, (255, 224, 118, 255), 2)
        draw_line(bd, 20, 28, 19 - sway, 28 - fh + 5, (238, 96, 32, 255), 2)
        draw_line(bd, 28, 28, 29 + sway, 28 - fh + 6, (238, 96, 32, 255), 2)
        put_px(bd, 23 + sway, 28 - fh - 2, (255, 236, 156, 255))
        # Runic ember slits on pedestal
        put_px(bd, 20, 36, ENEMY_EMBER)
        put_px(bd, 24, 38, ENEMY_EMBER_HI)
        put_px(bd, 28, 36, ENEMY_EMBER)
        bd = add_outline(bd)
        frames.append((130, {
            "shadow": save_png(sh, adir / f"sh_{f}.png"),
            "body": save_png(bd, adir / f"bd_{f}.png"),
        }))
    manifests.append(write_manifest("ash_altar", w, h, ["shadow", "body"], frames, [("burn", 1, 4)], ROOT / "assets" / "aseprite" / "ash_altar.aseprite"))

    # 2. Brazier (24x36, 4 frames)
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
    # Broken top & snow cap
    fill_rect(bd, 7, 49, 18, 7, (62, 68, 82, 255))
    fill_rect(bd, 9, 12, 10, 4, (206, 220, 238, 255))
    fill_rect(bd, 10, 15, 6, 2, (166, 184, 208, 255))
    draw_line(bd, 14, 24, 18, 32, (36, 38, 50, 255))
    bd = add_outline(bd)
    manifests.append(write_manifest("ruin_pillar", w, h, ["shadow", "body"], [(1000, {
        "shadow": save_png(sh, pdir / "sh_0.png"),
        "body": save_png(bd, pdir / "bd_0.png"),
    })], [("idle", 1, 1)], ROOT / "assets" / "aseprite" / "ruin_pillar.aseprite"))

    # 4. Ruin Wall (48x52, 1f isometric slanted wall block)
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
                col = (204, 218, 236, 255)  # Snow drift on wall top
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
    # 3 tiered pine boughs with snow highlights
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

    return manifests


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
        ("stagger", 1, 220),
        ("death", 2, 280),
    ]
    manifests.append(generate_character_asset("hero_warrior", 48, 48, 1.0, False, hero_tags))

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
    manifests.append(generate_character_asset("enemy_ash_knight", 64, 64, 1.25, True, enemy_tags))
    manifests.append(generate_weapons_asset())
    manifests.append(generate_vfx_slashes())
    manifests.append(generate_iso_tiles())
    manifests.extend(generate_props())
    return manifests


if __name__ == "__main__":
    out = generate_all_manifests()
    print(f"Generated {len(out)} Aseprite build manifests in {STAGING}")
