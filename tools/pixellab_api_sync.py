"""
PixelLab REST API v2 sync & asset manifest runner for Project Snow.
Supports:
  - Listing all configured Project Snow presets (`--list`)
  - Dry-run validation of prompts, sizes and pipeline wiring (`--dry-run`)
  - Requesting character / animation generations via PIXELLAB_API_KEY (`--preset <name|all>`)
  - Importing downloaded PixelLab ZIP archives directly into Godot (`--import-zip ... --name ...`)

Note on MCP integration:
  PixelLab also provides an official MCP server (`https://api.pixellab.ai/mcp`) when you have an
  active PixelLab subscription and API token. Either MCP or this CLI script feeds directly into
  `tools/import_pixellab.py` to generate Godot-ready spritesheets, hand sockets, and *_n.png normal maps.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any, Dict, List

TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parent
IMPORT_SCRIPT = TOOLS_DIR / "import_pixellab.py"
API_BASE = os.environ.get("PIXELLAB_API_BASE", "https://api.pixellab.ai/v2")

CHARACTER_PRESETS: Dict[str, Dict[str, Any]] = {
    "hero_warrior": {
        "kind": "character",
        "size": 48,
        "paperdoll": True,
        "view": "low top-down",
        "outline": "default",
        "detail": "highly detailed",
        "copy_sockets_from": "assets/sprites_2d/hero_warrior.json",
        "animations": ["idle", "walk", "windup_cleave", "attack", "block", "dodge", "stagger", "death"],
        "prompt": (
            "dark fantasy male warrior base mannequin, pale weathered skin, athletic proportions, "
            "plain dark grey loincloth and simple cloth wraps, bald head, empty open hands without weapons or tools, "
            "neutral combat-ready idle stance, gritty medieval muted colors, crisp pixel art, diablo 1996 aesthetic"
        ),
    },
    "armor_light": {
        "kind": "paperdoll_outfit",
        "parent": "hero_warrior",
        "size": 48,
        "paperdoll_layer": True,
        "prompt": (
            "tattered dark olive leather tunic, weathered brown hooded cloak with fur collar trim, "
            "leather bracers and boots, rugged dark medieval ranger outfit, muted earthy colors, crisp pixel art"
        ),
    },
    "armor_medium": {
        "kind": "paperdoll_outfit",
        "parent": "hero_warrior",
        "size": 48,
        "paperdoll_layer": True,
        "prompt": (
            "weathered iron chainmail hauberk over dark gambeson, scarred steel shoulder pauldrons, "
            "dark wool tabard with silver frost trim, leather belt and iron greaves, gritty dark fantasy knight armor, crisp pixel art"
        ),
    },
    "armor_heavy": {
        "kind": "paperdoll_outfit",
        "parent": "hero_warrior",
        "size": 48,
        "paperdoll_layer": True,
        "prompt": (
            "heavy blackened plate armor with battered frost-covered steel breastplate, thick layered shoulder guards, "
            "horned soot-darkened iron helmet, heavy iron gauntlets and greaves, imposing dark souls style armor, crisp pixel art"
        ),
    },
    "enemy_footman": {
        "kind": "character",
        "size": 48,
        "paperdoll": False,
        "view": "low top-down",
        "outline": "default",
        "detail": "highly detailed",
        "copy_sockets_from": "assets/sprites_2d/enemy_footman.json",
        "animations": ["idle", "walk", "windup_cleave", "attack", "block", "stagger", "death"],
        "prompt": (
            "cursed undead northern footman soldier in rusted iron helmet and torn blue-grey gambeson, "
            "pale decayed skin, empty hands ready for sword and shield, dark fantasy gothic pixel art, diablo 1996 style"
        ),
    },
    "enemy_crossbow": {
        "kind": "character",
        "size": 48,
        "paperdoll": False,
        "view": "low top-down",
        "outline": "default",
        "detail": "highly detailed",
        "copy_sockets_from": "assets/sprites_2d/enemy_crossbow.json",
        "animations": ["idle", "walk", "windup_aim", "attack", "death"],
        "prompt": (
            "grim mercenary crossbowman wearing a dark brown pointed hood, studded leather vest and shoulder cape, "
            "empty hands holding aim stance, weathered medieval dark fantasy pixel art"
        ),
    },
    "enemy_stalker": {
        "kind": "character",
        "size": 48,
        "paperdoll": False,
        "view": "low top-down",
        "outline": "default",
        "detail": "highly detailed",
        "copy_sockets_from": "assets/sprites_2d/enemy_stalker.json",
        "animations": ["idle", "walk", "attack", "dodge", "death"],
        "prompt": (
            "agile frost-bitten assassin stalker in dark grey cloth wraps, tattered scarf covering lower face, "
            "crouched shadowy silhouette, empty hands for daggers, cold desaturated palette, crisp pixel art"
        ),
    },
    "npc_merchant": {
        "kind": "character",
        "size": 48,
        "paperdoll": False,
        "view": "low top-down",
        "outline": "default",
        "detail": "highly detailed",
        "copy_sockets_from": "assets/sprites_2d/npc_merchant.json",
        "animations": ["idle"],
        "prompt": (
            "old travelling northern merchant in thick layered fur-lined winter coat, heavy travel backpack slung over shoulders, "
            "warm lantern pouch at belt, hood down showing grey beard, tired calm stance, dark fantasy pixel art"
        ),
    },
    "enemy_ash_knight": {
        "kind": "character",
        "size": 64,
        "paperdoll": False,
        "view": "low top-down",
        "outline": "default",
        "detail": "highly detailed",
        "copy_sockets_from": "assets/sprites_2d/enemy_ash_knight.json",
        "animations": ["idle", "walk", "windup_cleave", "windup_slam", "attack", "block", "kneel", "death"],
        "prompt": (
            "towering ash knight boss in scorched blackened iron plate armor, glowing faint ember cracks in chestplate, "
            "ragged burnt dark crimson cloak, closed visor heavy helm with frost rime, empty two-handed grip stance, "
            "intimidating dark souls boss, crisp pixel art"
        ),
    },
}


if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import pixellab_guard  # noqa: E402


def _load_api_key() -> str:
    return pixellab_guard.load_api_key()


def _validate_manifest() -> List[str]:
    issues: List[str] = []
    if not IMPORT_SCRIPT.exists():
        issues.append(f"Missing importer script: {IMPORT_SCRIPT}")
    for name, cfg in CHARACTER_PRESETS.items():
        size = int(cfg.get("size", 0))
        if size not in (32, 48, 64, 96, 128):
            issues.append(f"[{name}] Unexpected sprite size: {size}")
        if not str(cfg.get("prompt", "")).strip():
            issues.append(f"[{name}] Empty prompt")
        sock_rel = str(cfg.get("copy_sockets_from", ""))
        if sock_rel and not (ROOT / sock_rel).exists():
            issues.append(f"[{name}] Missing socket reference file: {sock_rel}")
    return issues


def _run_importer(zip_path: Path, name: str) -> None:
    if not zip_path.exists():
        raise FileNotFoundError(f"PixelLab archive not found: {zip_path}")
    cfg = CHARACTER_PRESETS.get(name, {})
    size = int(cfg.get("size", 48))
    cmd = [sys.executable, str(IMPORT_SCRIPT), str(zip_path), "--name", name, "--size", str(size)]
    if bool(cfg.get("paperdoll_layer", False)):
        cmd.append("--paperdoll-layer")
    elif cfg.get("copy_sockets_from"):
        sock_path = ROOT / str(cfg["copy_sockets_from"])
        if sock_path.exists():
            cmd.extend(["--copy-sockets-from", str(sock_path)])
    res = subprocess.run(cmd, check=False)
    if res.returncode != 0:
        raise RuntimeError(f"import_pixellab.py exited with code {res.returncode}")


def _request_generation(name: str, api_key: str) -> Dict[str, Any]:
    cfg = CHARACTER_PRESETS[name]
    size = int(cfg["size"])
    est_cost = 1.0 + max(1, (size * size * 8 + 65535) // 65536)
    payload = {
        "name": name,
        "description": cfg["prompt"],
        "image_size": {"width": size, "height": size},
        "view": cfg.get("view", "low top-down"),
        "template_id": "mannequin",
        "outline": cfg.get("outline", "single color black outline"),
        "detail": cfg.get("detail", "medium detail"),
        "no_background": True,
        "paperdoll_base": bool(cfg.get("paperdoll", False)),
        "enhance_prompt": False,
    }
    endpoint = "/create-character-v3"
    pixellab_guard.validate_request(endpoint=endpoint, payload=payload, estimated_cost=est_cost, stage="sprint")
    result = pixellab_guard.guarded_post(
        endpoint=endpoint,
        payload=payload,
        estimated_cost=est_cost,
        label=f"pixellab_api_sync:{name}",
        stage="sprint",
        poll_job=False,
    )
    return result["response"]


def main() -> int:
    parser = argparse.ArgumentParser(description="PixelLab v2 API & Importer sync tool for Project Snow.")
    parser.add_argument("--list", action="store_true", help="List all configured Project Snow presets.")
    parser.add_argument("--dry-run", action="store_true", help="Validate all presets and importer links without API calls.")
    parser.add_argument("--preset", type=str, default="", help="Preset name (or 'all' with --confirm-budget) to submit to PixelLab API v2.")
    parser.add_argument("--confirm-budget", action="store_true", help="Explicit confirmation required for batch --preset all.")
    parser.add_argument("--import-zip", type=str, default="", help="Import an already downloaded PixelLab ZIP archive.")
    parser.add_argument("--name", type=str, default="", help="Target asset name when using --import-zip.")
    args = parser.parse_args()

    if args.list:
        for k, cfg in CHARACTER_PRESETS.items():
            print(f"- {k:18s} | {cfg['kind']:16s} | {cfg['size']}x{cfg['size']} | anims={len(cfg.get('animations', []))}")
        return 0

    issues = _validate_manifest()
    if args.dry_run:
        if issues:
            for iss in issues:
                print(f"[ERROR] {iss}")
            return 1
        print(f"[OK] Validated {len(CHARACTER_PRESETS)} PixelLab presets and importer pipeline ({IMPORT_SCRIPT.name}).")
        return 0

    if issues:
        for iss in issues:
            print(f"[ERROR] {iss}")
        return 1

    if args.import_zip:
        target_name = args.name or Path(args.import_zip).stem
        _run_importer(Path(args.import_zip), target_name)
        return 0

    if args.preset:
        if args.preset == "all" and not args.confirm_budget:
            print("[BLOCKED] Batch --preset all requires explicit --confirm-budget flag to protect credits.")
            return 1
        api_key = _load_api_key()
        if not api_key:
            print("[ERROR] PIXELLAB_API_KEY is not set in environment or .env. Run with --dry-run to verify config.")
            return 1
        targets = list(CHARACTER_PRESETS.keys()) if args.preset == "all" else [args.preset]
        for t in targets:
            if t not in CHARACTER_PRESETS:
                print(f"[ERROR] Unknown preset: {t}")
                return 1
            try:
                resp = _request_generation(t, api_key)
                print(f"[SUBMITTED] {t}: {json.dumps(resp, ensure_ascii=False)}")
            except (urllib.error.HTTPError, RuntimeError, ValueError) as exc:
                print(f"[ERROR] {t}: {exc}")
                return 1
        return 0

    parser.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
