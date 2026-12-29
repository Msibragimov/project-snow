![Project Snow](docs/banner.png)

**🇬🇧 English** · [🇷🇺 Русский](README.ru.md)

# Project Snow

**A northern dark-fantasy 2:1 isometric Souls-like Action-RPG built in Godot 4.7**, combining *Sekiro*-inspired parry/counter and perfect-dodge combat, a stamina-free Dodge Charge + Core/Scale resource loop, an adaptive **Shadow Duel** resurrection system, and a **dedicated Mechanics Sandbox** cleanly decoupled from the pixel-art layer.

![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478CBF?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-Scene--First-2C3E50)
![Sandbox](https://img.shields.io/badge/Workflow-Mechanics_Sandbox-3B7A57)
![Architecture](https://img.shields.io/badge/Architecture-Event--Driven_FX-D9A441)
![Pipeline](https://img.shields.io/badge/Art-Aseprite_CLI_%2B_Normal_Maps-7D929E)
![License](https://img.shields.io/badge/Code-MIT-3B7A57)
![Assets](https://img.shields.io/badge/Art-All_Rights_Reserved-793457)

![Project Snow Mechanics Sandbox — Parry, Perfect Dodge & Counter Gameplay](docs/sandbox_gameplay.gif)
*Live capture from `sandbox/sandbox.tscn`: Knight landing a 220 ms Perfect Parry + Dash Counter, followed by Shadow executing a Perfect Dodge against a red guard-breaking Shield Bash — with ground telegraph zones, parry waves, dodge ghost, exposed outline, floating numbers, combat log, and timing windows.*

---

## Core Philosophy — Mechanics Decoupled from Art

Project Snow strictly separates **gameplay mechanics** from **graphics and audio**:

- **Mechanics Sandbox (`sandbox/sandbox.tscn`, default `F5`)**: The exact same game (combat, AI, HUD, Shadow Duel) running on a flat isometric grid with geometric placeholder figures (`PlaceholderRig2D`), ground-projected hit zones, and an in-game **`F1` Test Panel**. Team members can jump in, tune timings, or prototype new weapons, skills, and enemies immediately — without waiting for sprites or animations.
- **Live Visual Swap (`F3`)**: Combat logic never spawns particles or plays sounds directly. It only sets poses and emits `combat_event` signals, while `Fx` and `Rig` nodes handle visuals and audio. Press **`F3`** at any time in the sandbox to toggle between readable combat figures and pixel-art sprites.
- **Full Game Vertical Slice (`game/game.tscn`)**: Combines the same combat core with normal-mapped 2D pixel art, isometric `TileMapLayer` ruins, dynamic torch/brazier lighting, and procedural audio.

---

## Mechanics Sandbox (`F5` / `F1` Panel)

The sandbox is designed for rapid combat iteration, frame-by-frame analysis, and playtesting across all classes, weapons, skills, and enemy movesets.

| Perfect Parry & Counter Window | Perfect Dodge, Ghost Trail & Exposed Outline |
| :---: | :---: |
| ![Perfect Parry in Sandbox](docs/sandbox_parry.png) | ![Perfect Dodge in Sandbox](docs/sandbox_dodge.png) |
| *White parry shockwave, posture stagger, active Parry/Counter bars, and combat log.* | *Green dodge ghost & trail, `+1` dodge refund, enemy `MISS`, and white Exposed outline.* |

### Reading the Sandbox Ground Telegraphs
Every attack has a single, unambiguous ground-projected zone (`PlaceholderRig2D`):
- **Yellow Zone**: Blockable attack (holding guard absorbs it).
- **Red Zone (`BREAK`)**: Perilous attack that breaks through guard — **parry** or **dodge** it.
- **Fill Progress**: Reaches the outer edge at the exact frame of impact (accounts for enemy forward lunge).
- **White Outline**: Appears during the final **`220 ms`** before impact — press **Block (`RMB`)** for a **Perfect Parry** or **Dodge (`Space`)** for a **Perfect Dodge**.
- **White Shockwave**: Expanding ring emitted by whoever deflected the strike (`PARRY!` / `DEFLECTED!`).
- **Green Ghost & Trail + White Enemy Outline**: Successful Perfect Dodge; the melee attacker is **Exposed** for `0.65s` (no guard, and your counter interrupts even hyperarmor).

### The 4-Tab Test Panel (`F1`)

![Sandbox F1 Test Panel](docs/sandbox_panel.png)

| Tab | Capabilities |
| :--- | :--- |
| **Hero** | Immortality (`HP >= 1`), infinite Focus / Focus Core / Dodge Charges / Belt, instant HP presets (`100%` / `50%` / `10%`), apply or clear any of the 5 status effects. |
| **Class & Skills** | Live-swap between all **3 Souls × 6 Styles**, switch weapons, toggle any skill tree node for free, equip `Q` Soul skills & cross-soul Relic `E` skills, grant `+5` skill points. |
| **Enemies** | Spawn *Footman*, *Crossbowman*, *Stalker*, or *Ash Knight*; pick specific attacks to drill; switch AI mode (**Fight / Stand / Guard / Repeat Attack**); apply statuses to all enemies; launch risk-free **Shadow Duels** in any class style; clear arena. |
| **Fight** | Time scale (`100% / 50% / 25%`), toggle floating **Damage / Posture / Focus numbers**, **Combat Log**, and **Hero Timing Windows** (Parry, i-frames, Counter), and teleport between test arenas (**Empty**, **Cover**, **Corridor**, **Ice Water**). |

---

## Combat Mechanics & Core Concepts

### 1. Stamina-Free Mobility & Four Defensive Actions
There is **no stamina bar** — attacks, sprinting, blocking, and parrying are free. Instead, mobility is governed by **1–3 regenerating Dodge Charges** (scaling with weight; spamming dodges within `1.2s` adds `+0.6s` cooldown per stack, up to 3 stacks).

Every class shares the same **4 defensive tools** and the same **`220 ms`** precision window (which narrows on spam: `×0.68`, then `×0.36`), while your Style determines which defensive path unlocks full rewards:
- **Perfect Parry (`RMB`)**: Heavy/balanced styles inflict heavy **Posture** damage (`+28`), build Focus, refund `+1` Dodge Charge, and open a `0.65s` **Dash Counter** (`LMB`). Light styles cleanly deflect incoming damage without staggering the foe.
- **Waver (`3×` Consecutive Parries)**: Landing 3 perfect parries in a row against the same enemy breaks their will for `6s` — stripping hyperarmor, doubling Posture damage (`×2`), and disabling their guard/evade.
- **Perilous (Red) Attacks**: Guard-breaking moves (e.g. Footman Shield Bash, Crossbowman Kick, Shadow Guard Break). Guard fails against them, but **both Perfect Parry and Dodge work** (and Assassin's *Mikiri* passive lets you dash straight into them to shatter Posture).
- **Perfect Dodge (`Space`)**: Dodging inside the final `220 ms` white-outline window (either through the attack or cleanly out of its zone) refunds `+1` Dodge Charge, opens a `0.65s` counter window, and leaves melee attackers **Exposed** (white outline: no guard, counter breaks hyperarmor). *Stalker* remains an exception and can slip away from counters when their evade is off cooldown.

### 2. Core / Scale Resource Loop
- **HP & `2×` HP Core**: No passive health regeneration. Your **Bandage (`R`)** has infinite uses and heals over time (`45 HP / 4.5s`, cures Bleed, interrupted on hit) by drawing from your **`2× max_hp` HP Core** reserve. Refill the HP Core via kills (`+10%`), executions/backstabs (`+30%`), or resting at an **Ash Bonfire**.
- **Focus Scale & Focus Core (Ultimate)**: Parries, counters, and executions build **Focus**; blocking and taking hits drain it (`0` Focus triggers a `0.9s` Concentration Break stun). Overflowing Focus fills the **Focus Core**. At **`100%` Focus Core**, you gain `+15%` Posture damage and pressing **`Q`** automatically unleashes the **Charged Ultimate** form of your equipped Soul Skill (`2×` damage/posture/status, hyperarmor, enhanced area) — no extra ultimate hotkey needed.
- **Belt vs. Pack & Food**: In combat, only the **4 equipped belt slots** are usable. Out-of-combat **Food** grants long-duration **Golden Core** buffs (damage mitigation, faster Focus gain, or faster Dodge recharge).

### 3. Souls, Styles & Playable Classes (3 Souls × 2 Styles)
Skill trees live in `combat/skill_trees_2d.gd` (4 tiers per Soul). **Passives are mechanics, not stat sticks** — they define how each Soul plays.

| Soul | Style | Weight | Dodges | Perfect Dodge | Parry Counter | Signature Weapons (`1` / `2`) | Signature Passives |
| :--- | :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| **Warrior** | **Knight** | Heavy | `1` | — | `×1.0` | Northern Sword + Shield *(5-hit custom hitboxes)* / Warden Mace | *Executing Lunge*, *Shoulder Shove*, **Intercept** *(parry-cancel attacks)* |
| **Warrior** | **Berserker** | Heavy | `1` | — | `×1.0` | Ash Greataxe *(hyperarmor)* / Twin Cleavers *(low-HP scaling)* | *Executing Lunge*, *Shoulder Shove*, **Fury Retaliation** *(counter out of stagger)* |
| **Assassin** | **Shadow** | Light | `3` | `×1.0` | Deflect only | Twin Daggers *(Bleed, `1.5×` backstab)* / Viper Sickle *(Poison)* | *Vault Kick-Off*, *Mikiri*, **Silent Kill** *(stealth one-shot)* |
| **Assassin** | **Samurai** | Medium | `2` | `×0.75` | `×0.6` | Katana *(Bleed heavy, `1.25×` counter)* / Naginata *(long guard-break)* | *Vault Kick-Off*, *Mikiri*, **Roll Slash** *(instant lunge out of roll)* |
| **Mage** | **Sorcerer** | Medium* | `2` | `×0.6` | Deflect only | Frost Staff *(ranged bolts)* / Rune Blade *(3rd-hit AoE burst)* | *Blink*, *Projectile Reflect*, **Shatter Ice** *(burst Frostbitten Posture)* |
| **Mage** | **Pyromancer** | Medium* | `2` | `×0.6` | Deflect only | Cinder Gauntlet *(fast Burn)* / Ember Staff *(ranged fireballs)* | *Blink*, *Projectile Reflect*, **Detonation** *(burning kills explode)* |

*\*Mage styles currently use medium defensive profiles while dedicated Focus-barrier and blink-counter mechanics are in development. Cross-soul **Relics (`E`)** are still in the code but have been cut from the design and will be removed.*

### 4. Status Effects, Adaptive Shadow Duel & Tactical Enemies
- **5 Universal Status Effects**: *Bleed* (burst HP), *Frostbite* (slow + `+30%` Posture taken), *Poison* (DoT + slower dodge recharge), *Burn* (DoT + halts Posture recovery; rolling cuts duration), and *Stun* (`0.9s`). Buildup `0–100`, with `35%` bleeding through guard.
- **Death → Adaptive Shadow Duel**: Upon death, you enter an Astral Arena to fight your **Shadow** (`enemies/shadow_duelist_2d.gd` + `shadow_memory_2d.gd`). It mirrors your class style and learns your habits across duels — parrying 3rd-hit LMB spam, mixing delayed strikes against parry spammers, punishing guard turtles, and catching predictable dodge directions. Win to resurrect on the spot with full HP/Focus and an AoE stagger; lose to respawn at the Bonfire as an *Empty Vessel* and rematch via Meditation.
- **Enemy Roster & Squad Director**: *Footman* (reactive shield, 3-hit riposte, Shield Bash), *Crossbowman* (fast bolts, Kick → Quick Shot), *Stalker* (agile flanker that evades counters), and *Ash Knight* (boss) — coordinated by `SquadDirector2D` using attack tokens and flanking slots.

---

## Full Game Visuals & Asset Pipeline (`game/game.tscn`)

While mechanics are prototyped in the Sandbox, the full game scene (`game/game.tscn`, loading `world/levels/mvp_level.tscn`) pairs the exact same combat systems with **2D normal-mapped pixel art** (`CanvasTexture` + `PointLight2D` + `LightOccluder2D`), **integer pixel-perfect scaling (`480×270` / `320×180`)**, layered dynamic combat music (`audio/music_layers_2d.gd`), and an automated **Aseprite CLI + Lua / PixelLab** asset pipeline (`tools/`).

![Project Snow full pixel-art vertical slice preview](docs/gameplay.gif)
*Full game scene (`game/game.tscn`) with normal-mapped pixel lighting, `TileMapLayer` snow ruins, and procedural SFX/music.*

---

## Architecture

### Modular Scene-First Layout & Event-Driven Flow

```mermaid
flowchart LR
  subgraph Entry["Entry Scenes"]
    SBX["sandbox/sandbox.tscn (F5) — Sandbox2D, Panel, Watch"]
    GAME["game/game.tscn — GameMain2D, PixelScreen, ShadowDuel"]
  end

  subgraph World["World & Entities (SubViewport)"]
    LVL["Level (Arena2D / SandboxLevel2D) + YSortRoot"]
    PLY["Player2D (Targeting, Loadout, ResourceCores2D)"]
    ENM["EnemyBase2D (Footman, Crossbow, Stalker, AshKnight, Shadow)"]
    SQD["SquadDirector2D (Attack Tokens & Flanking)"]
  end

  subgraph Data["Combat Data (combat/)"]
    DB["WeaponDb, SkillDb, SkillTrees, ClassLoadouts, DefenseProfiles"]
  end

  subgraph Presentation["Decoupled Presentation"]
    RIG["SpriteRig2D / PlaceholderRig2D (swapped live via F3)"]
    FX["*_fx_2d.gd + CombatFx2D (listens to combat_event)"]
    AUD["SfxSynth + MusicLayers2D"]
    HUD["Hud2D (Sekiro Esc Menu + Belt)"]
  end

  SBX --> LVL
  GAME --> LVL
  LVL --> PLY
  LVL --> ENM
  SQD -.-> ENM
  DB -.-> PLY
  DB -.-> ENM
  PLY -- "set_pose()" --> RIG
  ENM -- "set_pose()" --> RIG
  PLY -- "combat_event" --> FX
  ENM -- "combat_event" --> FX
  FX --> AUD
  SBX --> HUD
  GAME --> HUD
```

### The Golden Rule: Combat Never Touches Art or Sound
Combat scripts (`player_2d.gd`, `enemy_*.gd`) only announce *what happened*:
```gdscript
_event(&"perfect_parry", {"toward": to_attacker})
```
Dedicated `Fx` nodes (`player/player_fx_2d.gd`, `enemies/*_fx_2d.gd`) listen to `combat_event` and trigger sparks, shockwaves, camera kicks, and procedural SFX. That is why the sandbox can swap sprites for geometric figures on the fly (`F3`) and why `SandboxWatch2D` can log hits and timing windows without combat code ever knowing it exists.

### Contributor Quick-Reference ("Where Do I Edit X?")
| Goal | Where to look |
| :--- | :--- |
| Tune enemy HP, posture, speed, or damage | Inspector properties on its scene in `enemies/` (`footman.tscn`, `crossbow.tscn`, `stalker.tscn`, `ash_knight.tscn`) |
| Add a new mob using existing AI | Create a new inherited scene from `enemies/enemy_mob.tscn` |
| Add new enemy AI behavior | `enemies/enemy_mob_2d.gd` (`archetype` branch) and base class `enemies/enemy_base_2d.gd` |
| Add or tune weapons & custom hit zones | `combat/weapon_db_2d.gd` and `combat/combat_types.gd` |
| Add skills, charged ultimates, or passives | `combat/skill_db_2d.gd` and `combat/skill_trees_2d.gd` |
| Tune dodge charges, i-frames, parry, or block per style | `combat/defense_profiles_2d.gd` and `combat/class_loadouts_2d.gd` |
| Add particles, screen effects, or new SFX | `audio/sfx_synth.gd` and the entity's `*_fx_2d.gd` listener |
| Change default controls or add rebindable inputs | `project.godot` and `core/input_bindings_2d.gd` |
| Add a new enemy/attack to the Sandbox `F1` panel | `ENEMIES` dict in `sandbox/sandbox_panel_2d.gd` + matching row in `sandbox/sandbox_panel.tscn` |

---

## Controls

### Combat & Exploration
*(All combat bindings can be customized in-game via `Esc` → Controls with dual Keyboard / Mouse slots.)*

| Input | Action |
| :--- | :--- |
| `W A S D` | 8-directional movement across 2:1 isometric space |
| `Shift` / `Shift + LMB` | Sprint / Dash attack |
| `Space` | Dodge roll (i-frames; dodging inside the `220 ms` white outline triggers **Perfect Dodge** on light/medium styles) |
| `Ctrl` / `Ctrl + LMB` | Toggle stealth crouch / Backstab from behind |
| `Tab` / `MMB` | Lock-on (auto-switches target on enemy death) |
| `LMB` (tap / hold) | Light combo / Charged heavy / Execution / **Dash Counter** after perfect parry or dodge |
| `RMB` (tap / hold) | **Perfect Parry (`220 ms`)** / Guard |
| `1` / `2` / `Shift + Scroll` | Swap equipped weapons for the active Style |
| `Q` / `Scroll Up` | Cast Main Soul skill (`Q`) / cycle learned Soul skills *(casts **Charged Ultimate** automatically at `100%` Focus Core)* |
| `E` / `Scroll Down` | Cast Relic skill (`E`) / cycle Relic skills |
| `Z` `X` / `←` `→` & `R` | Select 1 of 4 belt slots and use consumable (`R`, includes infinite Bandage) |
| `F` | Interact (Ash Bonfire, Merchant, chest, lever, rune stone, fog gate, gold pouch) |
| `Esc` | *Sekiro*-style Pause / Equipment / Controls Menu |
| `Backspace` | Quick respawn at Ash Bonfire |
| `F2` | Toggle pixel resolution (`480×270` ↔ `320×180`) |

### Mechanics Sandbox Hotkeys (`sandbox/sandbox.tscn`)

| Input | Action |
| :--- | :--- |
| `F1` | Open / close the 4-tab **Sandbox Test Panel** (Hero · Class & Skills · Enemies · Fight) |
| `F3` | Toggle **Placeholder Figures** ↔ **Pixel-Art Sprites** live |
| `F4` | Cycle simulation speed: `100%` → `50%` → `25%` |
| `F9` | Freeze / resume combat simulation |
| `F10` | Freeze and step forward by **1 physics tick (`1/60s`)** |
| `F11` | Restart sandbox arena (keeps your selected Style, skills, and panel settings) |

---

## Getting Started

### Requirements
- **Godot 4.7+** (Forward+ renderer)
- *(Optional — only needed to regenerate/re-export sprites)* **Python 3.10+** (`pillow`, `numpy`) and **Aseprite 1.3+**

### Running the Project
1. Clone the repository and open `project.godot` in **Godot 4.7+**.
2. Press **`F5`** to launch the **Mechanics Sandbox** (`sandbox/sandbox.tscn`):
   - Press **`F1`** to switch classes, spawn enemies, pick attack drills, or enable timing overlays.
   - Open `sandbox/sandbox_level.tscn` to move, duplicate, or add enemies, dummies, and obstacle blocks directly in the editor.
3. To play or edit the **Full Game Vertical Slice**:
   - Open `game/game.tscn` and press **`F6`** (Run Current Scene).
   - Open `world/levels/mvp_level.tscn` to edit isometric `TileMapLayer` terrain or drag prefabs from `enemies/` and `world/props/` into `YSortRoot`.

### Sprite Pipeline (`tools/`)
```bash
# Re-export PNGs, normal maps, and JSON sockets after editing .aseprite sources
python tools/reexport_from_aseprite.py

# Regenerate base .aseprite sources from scratch (use --only-new to keep manual edits)
python tools/aseprite_pipeline.py
```

---

## Repository Structure

```text
project-snow/
├── sandbox/     # Mechanics Sandbox (default F5): placeholder rigs, F1 test panel, combat watch, arenas
├── game/        # Full game scene (game.tscn): wiring, pixel-perfect camera/screen, Shadow Duel flow
├── player/      # Hero combat state machine, targeting, loadout, HP/Focus cores, player FX
├── enemies/     # EnemyBase2D, inspector-driven enemy .tscn scenes, Ash Knight boss, Shadow Duelist, Squad AI
├── combat/      # Weapons, skills, skill trees, class loadouts, defense profiles, hit zones, projectiles
├── world/       # Levels (mvp_level.tscn), interactable props, gold pouch, Astral Arena
├── ui/          # HUD, Sekiro-style pause menu, skill tree window, enemy overlays
├── visuals/     # SpriteRig2D, normal-mapped effects, shockwaves, pixel bursts, perilous rune
├── audio/       # Procedural SFX synthesizer & dynamic layered combat music
├── core/        # 2:1 isometric math helpers & dual-column input binding persistence
├── assets/      # .aseprite sources, exported spritesheets + *_n.png normal maps + JSON sockets, palettes, tilesets
├── tools/       # Aseprite CLI + Lua & PixelLab scripts (ignored by Godot via .gdignore)
└── docs/        # Design docs & specs — see ARCHITECTURE.md & RULES.md (in Russian)
```

---

## License

- **Source code** (`.gd`, `.py`, `.lua`, scenes & tooling): [MIT License](LICENSE)
- **Art, sprites, normal maps, `.aseprite` sources & lore**: [All Rights Reserved](ASSETS_LICENSE.md)

Built by **Muhammadsaid Ibragimov (Onigiri)** · [Portfolio](https://msibragimov.github.io)
