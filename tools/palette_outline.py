#!/usr/bin/env python3
"""Перекраска PNG в общую палитру проекта + контур 1 px.

Примеры:
  python tools/palette_outline.py hero.png hero_pal.png --palette palettes/A_ash_ice.hex --outline
  python tools/palette_outline.py tiles.png tiles_pal.png --palette palettes/A_ash_ice.hex --world 18

--world N   использовать только первые N цветов палитры (приглушённый мир);
            без флага доступна вся палитра (персонажи, эффекты).
--outline   обвести непрозрачные пиксели снаружи самым тёмным цветом палитры
            (только персонажи и интерактивные предметы, по стиль-гайду).
--alpha T   пиксели с альфой ниже T станут прозрачными, остальные непрозрачными (по умолчанию 128).

Цвет подбирается по ближайшему в OKLab, поэтому оттенки сохраняются лучше, чем по RGB.
"""
import argparse

import numpy as np
from PIL import Image


def load_hex(path):
	cols = []
	with open(path, encoding="utf8") as f:
		for line in f:
			s = line.strip().lstrip("#")
			if len(s) == 6:
				cols.append([int(s[i:i + 2], 16) for i in (0, 2, 4)])
	return np.array(cols, dtype=np.uint8)


def srgb_to_oklab(rgb):
	c = rgb.astype(np.float32) / 255.0
	c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
	m1 = np.array([[0.4122214708, 0.5363325363, 0.0514459929],
		[0.2119034982, 0.6806995451, 0.1073969566],
		[0.0883024619, 0.2817188376, 0.6299787005]], dtype=np.float32)
	m2 = np.array([[0.2104542553, 0.7936177850, -0.0040720468],
		[1.9779984951, -2.4285922050, 0.4505937099],
		[0.0259040371, 0.7827717662, -0.8086757660]], dtype=np.float32)
	lms = np.cbrt(c @ m1.T)
	return lms @ m2.T


def remap(img, pal):
	a = np.asarray(img.convert("RGBA"))
	rgb = a[..., :3].reshape(-1, 3)
	uniq, inv = np.unique(rgb, axis=0, return_inverse=True)
	d = ((srgb_to_oklab(uniq)[:, None, :] - srgb_to_oklab(pal)[None, :, :]) ** 2).sum(-1)
	out = pal[d.argmin(1)][inv.reshape(-1)].reshape(a.shape[0], a.shape[1], 3)
	return np.dstack([out, a[..., 3]])


def add_outline(a, color):
	solid = a[..., 3] > 0
	grown = solid.copy()
	grown[1:, :] |= solid[:-1, :]
	grown[:-1, :] |= solid[1:, :]
	grown[:, 1:] |= solid[:, :-1]
	grown[:, :-1] |= solid[:, 1:]
	edge = grown & ~solid
	a = a.copy()
	a[edge, :3] = color
	a[edge, 3] = 255
	return a


def main():
	ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	ap.add_argument("src")
	ap.add_argument("dst")
	ap.add_argument("--palette", required=True)
	ap.add_argument("--world", type=int, default=0)
	ap.add_argument("--outline", action="store_true")
	ap.add_argument("--alpha", type=int, default=128)
	args = ap.parse_args()

	pal = load_hex(args.palette)
	use = pal[:args.world] if args.world else pal
	a = remap(Image.open(args.src), use)
	a[..., 3] = np.where(a[..., 3] >= args.alpha, 255, 0)
	if args.outline:
		darkest = pal[srgb_to_oklab(pal)[:, 0].argmin()]
		a = add_outline(a, darkest)
	Image.fromarray(a.astype(np.uint8), "RGBA").save(args.dst)


if __name__ == "__main__":
	main()
