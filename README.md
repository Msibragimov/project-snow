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
   - **Perfect Dodge & 160 ms Parry Counter**: Passing through an attack with dodge i-frames or landing a 160 ms parry opens a `0.65s` window where `LMB` cancels recovery into a zero-stamina, hyper-armored dash counter-strike.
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
  subgraph Runtime["Godot 4.7 Runtime (scenes/ & src_2d/)"]
    MAIN["Prototype2DMain (SubViewport 480x270 / 320x180)"] --> LVL["MvpLevel (TileMapLayer + YSortRoot)"]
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
| `Space` | Dodge roll (i-frames; evading through a hit triggers **Perfect Dodge**) |
| `Ctrl` / `Ctrl + LMB` | Stealth crouch / Backstab from behind |
| `Tab` | Lock-on with auto-target switching on enemy death |
| `Shift + Scroll` / `1` / `2` | Swap weapons (**Northern Sword + Shield** / **Ash Greataxe**) |
| `Q` / `Scroll Up` | Main Soul skill (`Q`) & cycle skill |
| `E` / `Scroll Down` | Sub-class Relic skill (`E`) & cycle skill |
| `Z` `X` / `←` `→` & `R` | Select 1 of 4 belt slots and use consumable (`R`) |
| `F` | Interact (Ash Bonfire, Merchant, chest, lever, runes, fog gate, loot) |
| `LMB` (tap / hold) | Light combo / Charged heavy / Execute / **Dash Counter** after perfect defense |
| `RMB` (tap / hold) | **Perfect Parry (160 ms)** / Guard |
| `RMB + LMB` | **Ultimate** at `100%` Focus Core |
| `F2` / `Esc` / `Backspace` | Toggle pixel resolution (`480×270` ↔ `320×180`) / *Sekiro*-style Menu / Respawn at Bonfire |

---

## Getting Started

### Requirements
- **Godot 4.7+** (Forward+ renderer)
- *(Optional, only to rebuild/re-export sprites)* **Python 3.10+** (`pillow`, `numpy`) and **Aseprite 1.3+**

### Run & Edit Levels
1. Clone the repository and open `project.godot` in **Godot 4.7+**.
2. Press **`F5`** to launch `scenes/prototype_2d.tscn`.
3. For manual level design, open **`scenes/world/mvp_level.tscn`**:
   - Paint ground, `ruin_border` walls, and `ice_water` / `frozen_ice` directly on `GroundLayer`.
   - Drag enemy, bonfire, chest, rune, and prop `@tool` prefabs from `scenes/entities/` and `scenes/props/` into `YSortRoot` and tweak parameters in the Inspector.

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
├── scenes/
│   ├── prototype_2d.tscn     # Main entry scene (SubViewport + MvpLevel + Hud2D)
│   ├── world/mvp_level.tscn  # Editable 4-zone isometric level (TileMapLayer + prefabs)
│   ├── ui/hud_2d.tscn        # Minimalist HUD & Sekiro-style Esc menu
│   ├── entities/             # @tool + @export player, mob & boss prefabs
│   └── props/                # Interactables, braziers, lighting & decor prefabs
├── src_2d/
│   ├── core/                 # AssetCache2D, CombatTypes, SfxSynth
│   ├── entities/             # Shared EnemyBase2D & enemy controllers
│   └── world/                # WorldInteractable2D, Brazier2D
├── assets/
│   ├── aseprite/             # Multi-layer .aseprite sources (sprites, icons, HUD frames)
│   ├── sprites_2d/           # Exported PNGs, Normal Maps (*_n.png) & JSON socket metadata
│   └── tilesets/             # Native isometric TileSet (iso_ground_tileset.tres)
├── tools/                    # Aseprite CLI + Lua pipeline & Godot scene generators
└── docs/                     # Modular GDD & PROJECT_CONTEXT.md (in Russian)
```

---

## License

- **Source code** (`.gd`, `.py`, `.lua`, `.gdshader`, scenes/tooling): [MIT License](LICENSE)
- **Art, sprites, normal maps, `.aseprite` sources & lore**: [All Rights Reserved](ASSETS_LICENSE.md)

Built by **Muhammadsaid Ibragimov (Onigiri)** · [Portfolio](https://msibragimov.github.io)
