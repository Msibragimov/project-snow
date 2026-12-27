![Project Snow](docs/banner.png)

**🇬🇧 English** · [🇷🇺 Русский](README.ru.md)

# Project Snow

**A northern dark-fantasy isometric Souls-like Action-RPG built in Godot 4.7**, combining *Sekiro*-inspired parry/counter combat, a `2×` reserve Core/Scale resource loop, 2D normal-mapped pixel lighting, and a custom **Aseprite CLI + Lua** asset pipeline.

![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478CBF?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-Scene--First-2C3E50)
![Aseprite](https://img.shields.io/badge/Pipeline-Aseprite_CLI_%2B_Lua-7D929E)
![Lighting](https://img.shields.io/badge/Lighting-2D_Normal_Maps-D9A441)
![License](https://img.shields.io/badge/Code-MIT-3B7A57)
![Assets](https://img.shields.io/badge/Art-All_Rights_Reserved-793457)

![Project Snow gameplay preview](docs/gameplay.gif)

---

## Highlights — What Makes It Unique

1. **Scene-First 2:1 Isometric World (`480×270` / `320×180`)**
   Built on Godot's native `TileMapLayer` with an isometric `TileSet` and **16 inspector-editable `@tool` / `@export` `.tscn` prefabs** (enemies, Ash Bonfire, wandering merchant, chests, levers, rune stones, fog gates). Toggle pixel scale live with `F2`.
2. **2D Normal-Mapped Pixel Lighting**
   Every world and character sprite pairs diffuse pixel art with a generated `*_n.png` normal map (`CanvasTexture` + `PointLight2D` + `LightOccluder2D`) so braziers, torches, and sparks cast directional relief across pixel armor and ruins.
3. **Automated Aseprite CLI + Lua Asset Pipeline (`tools/`)**
   Programmatically assembles multi-layer `.aseprite` sources (including `ui_icons.aseprite` and `ui_hud_frames.aseprite`), exports packed spritesheets, parses weapon/hand socket coordinates into JSON, and generates 2D normal maps.
4. **Sekiro × Souls Combat & Core/Scale Resource Loop**
   - **Perfect Dodge & 220 ms Parry Counter**: Dodging within the last 220 ms before a strike lands (through it or out of its zone) or landing a 220 ms parry opens a `0.65s` window where `LMB` cancels recovery into a zero-stamina, hyper-armored dash counter-strike.
   - **Unified Focus Core (`RMB + LMB`)**: Perfect evasions, parries, and counters fill the Focus bar and overflow into the **Focus Core** ultimate charge without draining the base Focus bar on activation.
   - **2× HP Core + 4-Slot Belt (`[R]`)**: The HP Core stores `2× max_hp` reserve with no auto-refill — heal intentionally via equipped belt consumables or rest at the Ash Bonfire (restores scales to `100%`, cores to at least `50%`, and resets the zone).
   - **Dual Loadout & Stealth**: Swap mid-combat between *Northern Sword + Shield* and *Ash Greataxe*, or crouch (`Ctrl`) for backstabs.

---

## Architecture

```mermaid
flowchart LR
  subgraph Pipeline["Asset Pipeline (tools/)"]
    ASE["Multi-layer .aseprite sources"] --> LUA["Aseprite CLI + Lua exporter"]
    LUA --> PNG["Spritesheets + *_n.png Normal Maps + JSON sockets"]
  end
  subgraph Runtime["Godot 4.7 Runtime "]
    MAIN["GameMain2D (SubViewport 480x270 / 320x180)"] --> LVL["Level (TileMapLayer + YSortRoot)"]
    LVL --> PLY["Player2D + SpriteRig2D + ResourceCores2D"]
    LVL --> ENM["EnemyBase2D + Arena2D + WorldInteractable2D"]
    MAIN --> HUD["Hud2D (Sekiro Esc Menu + 4-Slot Belt)"]
    CORE["AssetCache2D + WeaponDb2D + SfxSynth"] -.-> PLY
    CORE -.-> ENM
  end
  PNG --> CORE
```

---

## Controls (2D MVP)

| Input | Action |
| :--- | :--- |
| `W A S D` | 8-directional movement across 2:1 isometric terrain |
| `Shift` / `Shift + LMB` | Sprint / Dash attack |
| `Space` | Dodge roll (i-frames; a last-moment dodge is a **Perfect Dodge**, except for Knight and Berserker) |
| `Ctrl` / `Ctrl + LMB` | Stealth crouch / Backstab from behind |
| `Tab` | Lock-on with auto-target switching on enemy death |
| `Shift + Scroll` / `1` / `2` | Swap weapons (**Northern Sword + Shield** / **Ash Greataxe**) |
| `Q` / `Scroll Up` | Main Soul skill (`Q`) & cycle skill |
| `E` / `Scroll Down` | Sub-class Relic skill (`E`) & cycle skill |
| `Z` `X` / `←` `→` & `R` | Select 1 of 4 belt slots and use consumable (`R`) |
| `F` | Interact (Ash Bonfire, Merchant, chest, lever, runes, fog gate, loot) |
| `LMB` (tap / hold) | Light combo / Charged heavy / Execute / **Dash Counter** after perfect defense |
| `RMB` (tap / hold) | **Perfect Parry (220 ms)** / Guard |
| `Q` at `100%` Focus Core | **Ultimate**: charged form of the Soul skill |
| `F2` / `Esc` / `Backspace` | Toggle pixel resolution (`480×270` ↔ `320×180`) / *Sekiro*-style Menu / Respawn at Bonfire |

---

## Getting Started

### Requirements
- **Godot 4.7+** (Forward+ renderer)
- *(Optional, only to rebuild/re-export sprites)* **Python 3.10+** (`pillow`, `numpy`) and **Aseprite 1.3+**

### Run & Edit Levels
1. Clone the repository and open `project.godot` in **Godot 4.7+**.
2. Press **`F5`** to launch `game/game.tscn`.
3. For manual level design, open **`world/levels/mvp_level.tscn`**:
   - Paint ground, `ruin_border` walls, and `ice_water` / `frozen_ice` directly on `GroundLayer`.
   - Drag enemy, bonfire, chest, rune, and prop scenes from `enemies/` and `world/props/` into `YSortRoot` and tweak parameters in the Inspector.

### Sprite Pipeline (`tools/`)
```bash
# Re-export PNGs, normal maps, and JSON sockets after editing .aseprite sources
python tools/reexport_from_aseprite.py

# Regenerate base .aseprite sources from scratch
python tools/aseprite_pipeline.py
```

---

## Repository Structure

```text
project-snow/
├── game/        # Main scene (F5): wiring, pixel screen & camera, Shadow duel flow
├── sandbox/     # Mechanics sandbox (F6): same game, flat floor, figures instead of sprites
├── player/      # Hero: combat, targeting, loadout, resources, FX
├── enemies/     # Enemy base, one scene per enemy, squad AI
├── combat/      # Weapon, skill and defence data; projectiles
├── world/       # Levels, interactables, astral arena
├── ui/          # HUD & menus
├── visuals/     # Sprite rig and effects
├── audio/       # Procedural SFX and music
├── core/        # Isometric math, input bindings
├── assets/      # .aseprite sources, exported PNG + normal maps + JSON, tilesets
├── tools/       # Aseprite / PixelLab pipeline (ignored by Godot)
└── docs/        # Design docs; start with ARCHITECTURE.md (in Russian)
```

---

## License

- **Source code** (`.gd`, `.py`, `.lua`, `.gdshader`, scenes/tooling): [MIT License](LICENSE)
- **Art, sprites, normal maps, `.aseprite` sources & lore**: [All Rights Reserved](ASSETS_LICENSE.md)

Built by **Muhammadsaid Ibragimov (Onigiri)** · [Portfolio](https://msibragimov.github.io)
