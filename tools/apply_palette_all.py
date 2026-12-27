"""Перекрашивает все спрайты assets/sprites_2d в палитру проекта.
Мир — только первые 18 (приглушённых) цветов, персонажи/предметы/UI — вся палитра.
Контур 1 px — только персонажам и интерактивным предметам. Normal map (_n.png) не трогаем.
Бэкап исходников: _backups/palette_B_before/."""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import palette_outline as po

ROOT = os.path.join(os.path.dirname(__file__), "..")
SPR = os.path.join(ROOT, "assets", "sprites_2d")
pal = po.load_hex(os.path.join(ROOT, "assets", "palettes", "project_snow_32.hex"))
WORLD = {"iso_tiles", "ruin_pillar", "ruin_wall", "snow_pine", "snow_rock"}
SKIP = {"light_radial_dither", "vfx_slashes"}
OUTLINE = {"hero_warrior", "enemy_ash_knight", "enemy_crossbow", "enemy_footman", "enemy_stalker", "npc_merchant",
	"chest", "lever", "brazier", "ash_altar", "fog_gate", "shortcut_gate", "gold_pouch", "loot_drop", "rune_stone"}
darkest = pal[po.srgb_to_oklab(pal)[:, 0].argmin()]
for f in sorted(os.listdir(SPR)):
	name, ext = os.path.splitext(f)
	if ext != ".png" or name.endswith("_n") or name in SKIP:
		continue
	src = os.path.join(SPR, f)
	a = po.remap(Image.open(src), pal[:18] if name in WORLD else pal)
	if name in OUTLINE:
		solid = a[..., 3] >= 250
		grown = solid.copy()
		grown[1:, :] |= solid[:-1, :]; grown[:-1, :] |= solid[1:, :]
		grown[:, 1:] |= solid[:, :-1]; grown[:, :-1] |= solid[:, 1:]
		edge = grown & ~solid & (a[..., 3] < 250)
		a[edge, :3] = darkest
		a[edge, 3] = 255
	Image.fromarray(a.astype(np.uint8), "RGBA").save(src)
	print("ok", f)
