# Project Snow — Актуальный контекст проекта (Handoff для нового чата)

> **Дата фиксации:** 2026-12-16  
> **Текущий фокус:** **Этап 1 — Боёвка *Sekiro × Hades* без стамины (2 заряда Рывка), 2 Боевых Ядра Сосуда (вампиризм Казней + бафф-еда), кинематика Сакураи, бескурсорный Lock-On и модульный HUD.**  
> **Статус проекта:** Чистый 2D-проект. Боевое ядро, управление, анимационный риг и UI переработаны по принципам Чистого Кода.

---

## 1. Концепт и техническая база
* **Жанр:** 2D-изометрическая (`2:1`) **Clustered Souls-like Action-RPG** в сеттинге северного тёмного фэнтези (*Dark Souls 1 × Sekiro × Diablo 1996 × RDR2 Ядра*).
* **Движок:** **Godot 4.7** + GDScript (`src_2d/`, `scenes/`, `SubViewport`, нативный `TileMapLayer`, `PointLight2D` + 2D Normal Maps).
* **Режим:** Синглплеер-приоритет (с паузой на `Esc`); кооп/PvP — только пост-релиз (`v1.1+`).
* **Прогрессия (*Sekiro*, без числовых статов):** Тело (Сосуд) закаляется **Бусинами** (HP/ОК/Стойкость) и **Воспоминаниями Боссов** (Боевая Мощь); **3 Главные Души** (*Воин, Убийца, Маг*) + **6 Стилей (по 2 на Душу)** дают новые механики, а не «+2% к урону»; **Реликвии** из Физических/Магических данжей открывают первую половину чужой ветки в слот `E`. Весь урон делится только на **Физический** и **Магический**.

---

## 2. Зафиксированные и реализованные механики (`src_2d/`)

### 2.1. Бой без стамины (2 Заряда Рывка) и «2 Боевых Ядра Сосуда»
* **Отказ от Стамины (*Sekiro × Hades*):** базовые атаки, спринт и парирование не тратят выносливость. Мобильность регулируется **2 зарядами Рывка** (`КД 0.85с` за заряд), причём Идеальный уворот и Идеальное парирование мгновенно возвращают `1` заряд.
* **Модель «2 Боевых Ядра Сосуда»** ([resource_cores_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/resource_cores_2d.gd)):
  * **Ядро ОЗ (`2× max_hp`):** питает бесконечную Перевязку (единственный ограничитель лечения) `[R]` и пополняется отдыхом у Костра (`100%`) или **вампиризмом в бою** (`+30%` за Казнь/Бэкстаб, `+10%` за обычное убийство).
  * **Единая Концентрация (Шкала ОК + Ядро ОК = «Поток Души» и Ультимейт):** идеальные увороты (`+20`), дефлекты (`+24–32`), контратаки (`+16–18`), казни (`+20`) и чистые удары (`+4`) заполняют **Шкалу ОК**, а при `100%` переливаются в **Ядро ОК (`0→100%`)**. Полное Ядро ОК даёт **`+15%` к урону по Стойке врагов**, пока игрок не разрядит **Ультимейт (`ПКМ + ЛКМ`)**. Глухой блок и пропущенные удары снижают Шкалу ОК вплоть до Слома Концентрации на `0` ОК (стан `0.9с`, КД `6с`).
  * **Еда как не-стакающийся бафф Золотых Ядер (без хила ОЗ):** *Копчёная оленина* зажигает **Золотое Ядро ОЗ** (`-15%` входящего урона, `-40%` накопления мороза, `×1.35` скорость Перевязки); *Вяленый паёк* зажигает **Золотое Ядро ОК** (`+25%` прироста ОК в бою).
* **Бескурсорный контроль *Sekiro* и 2-колоночные ребинды:** в бою курсор скрыт (`MOUSE_MODE_CAPTURED`); захват цели на **`СКМ / Tab`**, смена цели **рывком мыши** или **`СКМ/Tab + WASD`**, мягкая фронтальная доводка `±24°` без Lock-On. В `Esc → Настройки` добавлена 2-колоночная таблица переназначения (`Клавиатура | Мышь`) в [input_bindings_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/core/input_bindings_2d.gd).
* **Читаемость ударов по Масахиро Сакураи:** 3-фазная нелинейная кинематика в [sprite_rig_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/sprite_rig_2d.gd), честные замахи врагов (`≥ 0.46с`), адаптивное окно парирования (`220 мс` при чистом нажатии) и руна предупреждения `PerilousRune2D` только для пробивающих атак (`SHIELD_BASH`, `KICK`, `OVERHEAD_SLAM`).
* **Костёр Пепла:** кнопка **«Отдохнуть»** восстанавливает ОЗ, ОК, Ядро ОЗ и заряды Рывка на `100%`, обновляет карту и пояс. На Этап 2 запланированы: `SaveManager`, **Закалка Сосуда (Бусины) и Боевая Мощь (Воспоминания)**, **3 комплекта Брони/Веса**, **2-я фаза Босса + Отражение Битвы** и **Главное меню**.

---

## 3. Scene-First архитектура и ручной левелдизайн в Godot
* **Главная сцена:** [prototype_2d.tscn](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/scenes/prototype_2d.tscn) — включает `SubViewport` с [mvp_level.tscn](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/scenes/world/mvp_level.tscn) и [hud_2d.tscn](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/scenes/ui/hud_2d.tscn).
* **Редактирование карты:** открой [mvp_level.tscn](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/scenes/world/mvp_level.tscn) в Godot Editor:
  * **Земля, стены и лёд:** рисуются кистью на `GroundLayer` (`TileMapLayer` + [iso_ground_tileset.tres](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/assets/tilesets/iso_ground_tileset.tres)). Тайл `ruin_border` автоматически имеет физическую коллизию (блокирует и персонажей, и снаряды), а `ice_water`/`frozen_ice` — custom data `ice_water = true` (автоматически накладывает Обморожение).
  * **Префабы с `@tool` и `@export`:** перетаскивай из `scenes/entities/` (`player.tscn`, `enemy_mob.tscn`, `enemy_ash_knight.tscn`) и `scenes/props/` (`ash_altar.tscn`, `npc_merchant.tscn`, `relic_chest.tscn`, `shortcut_gate.tscn`, `shortcut_lever.tscn`, `boss_fog_gate.tscn`, `brazier.tscn`, `rune_stone.tscn`, `loot_drop.tscn`, `ruin_pillar.tscn`, `snow_rock.tscn`, `ruin_wall.tscn`, `snow_pine.tscn`) внутрь `YSortRoot` и правь параметры прямо в Инспекторе (`archetype`, `max_hp`, `rune_text`, `loot_*`). `Prototype2DMain` и `Arena2D` подхватят их автоматически без правки кода.
* **Минималистичный HUD и Aseprite:** иконки в [ui_icons.aseprite](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/assets/aseprite/ui_icons.aseprite) (34 тега) и кованые готические рамки в [ui_hud_frames.aseprite](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/assets/aseprite/ui_hud_frames.aseprite) (6 тегов). Можно править в Aseprite и экспортировать через `python tools/reexport_from_aseprite.py`.

---

## 4. Карта чистого кода (`src_2d/`)
* `src_2d/core/`: [asset_cache_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/core/asset_cache_2d.gd) (кэш текстур/JSON без чтения диска в бою), [combat_types.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/core/combat_types.gd), [input_bindings_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/core/input_bindings_2d.gd), [sfx_synth.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/core/sfx_synth.gd).
* `src_2d/entities/`: [enemy_base_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/entities/enemy_base_2d.gd) (общая база врагов) ← [enemy_mob_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/enemy_mob_2d.gd), [enemy_knight_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/enemy_knight_2d.gd), [squad_director_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/entities/squad_director_2d.gd) (координация атак и флангов в группе).
* `src_2d/ui/`: [hud_widgets_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/ui/hud_widgets_2d.gd), [hud_enemy_overlay_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/ui/hud_enemy_overlay_2d.gd), [hud_pause_menu_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/ui/hud_pause_menu_2d.gd), [hud_modals_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/ui/hud_modals_2d.gd) ← [hud_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/hud_2d.gd).
* `src_2d/world/`: [world_interactable_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/world/world_interactable_2d.gd), [brazier_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/world/brazier_2d.gd), [arena_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/arena_2d.gd).
* Основные контроллеры: [prototype_2d_main.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/prototype_2d_main.gd), [player_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/player_2d.gd), [resource_cores_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/resource_cores_2d.gd), [weapon_db_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/weapon_db_2d.gd), [projectile_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/projectile_2d.gd), [sprite_rig_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/sprite_rig_2d.gd), [iso_math.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/iso_math.gd).
* Инструменты: [pixellab_api_sync.py](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/tools/pixellab_api_sync.py), [import_pixellab.py](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/tools/import_pixellab.py), [aseprite_pipeline.py](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/tools/aseprite_pipeline.py).

---

## 5. Правила и журнал
* Актуальные правила и цифры: [RULES.md](RULES.md) (единый источник правды).
* История изменений: [CHANGELOG.md](CHANGELOG.md).

---

## 6. Полная документация ГДД (`docs/`)
* [00_GDD_Overview.md](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/docs/00_GDD_Overview.md) — общий обзор.
* [01_Combat_and_Classes.md](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/docs/01_Combat_and_Classes.md) — боёвка, Ядра, *Sekiro* AI врагов, 3 Души × 2 Стиля, 7 Статусов.
* [02_Living_World_and_Death.md](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/docs/02_Living_World_and_Death.md) — кластерный мир, Костёр Пепла, смерть и Тень.
* [07_MVP_Vertical_Slice_Spec.md](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/docs/07_MVP_Vertical_Slice_Spec.md) — спецификация Первого MVP (14 решений, таблицы предметов и карта).
* *(Арты отложены: `06_Art_and_Asset_Spec.md` и `08_PixelLab_Asset_Guide.md` сохранены на будущее.)*
