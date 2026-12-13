# Project Snow — Актуальный контекст проекта (Handoff для нового чата)

> **Дата фиксации:** 2026-12-13  
> **Текущий фокус:** **Scene-First архитектура в Godot 4.7, 3-вкладочное меню `Esc` в стиле *Sekiro*, единое Ядро ОК = Ультимейт и 2× Ядро ОЗ без автоперелива.**  
> **Статус проекта:** Чистый 2D-проект (старый 3D-прототип `src/` и `prototype_v0.tscn` удалены). Карта, враги, пропы и HUD переведены на редактируемые `.tscn`-сцены и нативный `TileMapLayer`.

---

## 1. Концепт и техническая база
* **Жанр:** 2D-изометрическая (`2:1`) **Clustered Souls-like Action-RPG** в сеттинге северного тёмного фэнтези (*Dark Souls 1 × Sekiro × Diablo 1996 × RDR2 Ядра*).
* **Движок:** **Godot 4.7** + GDScript (`src_2d/`, `scenes/`, `SubViewport`, нативный `TileMapLayer`, `PointLight2D` + 2D Normal Maps).
* **Режим:** Синглплеер-приоритет (с паузой на `Esc`); кооп/PvP — только пост-релиз (`v1.1+`).
* **Прогрессия (*Sekiro*, без числовых статов):** Тело (Сосуд) закаляется **Бусинами** (HP/Стамина/ОК/Стойкость) и **Воспоминаниями Боссов** (Боевая Мощь); **3 Главные Души** (*Воин, Убийца, Маг*) + **9 Свитков Стилей** дают новые механики, а не «+2% к урону»; **Реликвии** из Физических/Магических данжей открывают первую половину чужой ветки в слот `E`. Весь урон делится только на **Физический** и **Магический**.

---

## 2. Зафиксированные и реализованные механики (`src_2d/`)

### 2.1. Восстановление «Ядро + Шкала» и единое Ядро ОК (Ультимейт)
* **Модель «Топливного резервуара»** ([resource_cores_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/resource_cores_2d.gd)):
  * **HP и Стамина:** внешняя **Шкала** + внутреннее **Ядро**. Объём Ядра ОЗ по умолчанию составляет **`2× max_hp`** (`200 HP` на старте — с заделом под расширение ёмкости в будущем; при прокачке макс. шкалы ёмкость Ядра растёт пропорционально). **Авто-переливания Ядра ОЗ в Шкалу нет** (ни в бою, ни вне боя) — шкала лечится бинтом/перевязкой `[R]` из Ядра или отдыхом у Костра. Ядро Стамины влияет на скорость регена стамины.
  * **Единая Концентрация (Шкала ОК + Ядро ОК = Ультимейт):** идеальные увороты (`+20`), идеальные парирования (`+24`), контратаки (`+16–18`), казни (`+20`) и чистые удары (`+4`) заполняют **Шкалу ОК**, а при `100%` **переливаются в Ядро ОК (`0→100%`)**. Ядро ОК и есть заряд Ультимейта (без отдельного медальона на HUD); само по себе оно не утекает в шкалу. Пропущенные удары, глухой блок и вражеский дефлект **снижают Шкалу ОК** → на `0` ОК вешается **«Растерянность»** (`-28%` реген стамины, `+25%` расход на блок) и **Слом Концентрации** (стан `0.9с`, КД `6с`, без рандома).
  * **Ультимейт (`ПКМ + ЛКМ` при `100%` Ядра ОК):** сбрасывает Ядро ОК в `0%`, **оставляя Шкалу ОК нетронутой** на текущем уровне. До сундука Зоны 2 работает **«Раскол Стали»**, а с Реликвией Мага эволюционирует под активный слот `E`: **«Разлом Горнила»** (Огонь) или **«Ледяной Приговор»** (Лёд).
* **Контратака (Sekiro / NieR: Automata):** идеальный уворот (удар/болт прошёл сквозь i-frames) или идеальное парирование открывают окно `0.65с` → **`ЛКМ`** мгновенно отменяет хвост переката и делает рывок-доводку к врагу с гипербронёй (`0` стамины).
* **Пояс быстрого доступа (4 слота) и меню `Esc` в стиле *Sekiro*:** в HUD под блоком `Q | Оружие | E` вынесены **4 настраиваемые ячейки** (`Z`/`X` и `←`/`→` — листать, `R` — применить). По нажатию `Esc` открывается 3-вкладочное меню (**Персонаж** / **Инвентарь** / **Настройки**): в «Персонаже» отображаются все статы, навыки и 4 ячейки с пикером; в «Инвентаре» — категории предметов с описаниями, привязкой в пояс и кнопкой «Использовать» (закрывает паузу и запускает живую анимацию в мире). У Торговца продаются готовые к бою/привалу расходники, включая **«Северный леденец»** и **«Копчёную оленину»**.
* **Костёр Пепла:** пока оставлена только кнопка **«Отдохнуть»** (обновляет карту, респавнит мобов, восстанавливает все Шкалы до `100%` и поднимает все три Ядра минимум до **`50%`**). Запланированы на следующие этапы: **Закалка Сосуда (Бусины) и Боевая Мощь (Воспоминания)**, **Крафт у костра (как в RDR)** и **Перемотка времени (сутки)**.

---

## 3. Scene-First архитектура и ручной левелдизайн в Godot
* **Главная сцена:** [prototype_2d.tscn](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/scenes/prototype_2d.tscn) — включает `SubViewport` с [mvp_level.tscn](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/scenes/world/mvp_level.tscn) и [hud_2d.tscn](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/scenes/ui/hud_2d.tscn).
* **Редактирование карты:** открой [mvp_level.tscn](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/scenes/world/mvp_level.tscn) в Godot Editor:
  * **Земля, стены и лёд:** рисуются кистью на `GroundLayer` (`TileMapLayer` + [iso_ground_tileset.tres](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/assets/tilesets/iso_ground_tileset.tres)). Тайл `ruin_border` автоматически имеет физическую коллизию (блокирует и персонажей, и снаряды), а `ice_water`/`frozen_ice` — custom data `ice_water = true` (автоматически накладывает Обморожение).
  * **Префабы с `@tool` и `@export`:** перетаскивай из `scenes/entities/` (`player.tscn`, `enemy_mob.tscn`, `enemy_ash_knight.tscn`) и `scenes/props/` (`ash_altar.tscn`, `npc_merchant.tscn`, `relic_chest.tscn`, `shortcut_gate.tscn`, `shortcut_lever.tscn`, `boss_fog_gate.tscn`, `brazier.tscn`, `rune_stone.tscn`, `loot_drop.tscn`, `ruin_pillar.tscn`, `snow_rock.tscn`, `ruin_wall.tscn`, `snow_pine.tscn`) внутрь `YSortRoot` и правь параметры прямо в Инспекторе (`archetype`, `max_hp`, `rune_text`, `loot_*`). `Prototype2DMain` и `Arena2D` подхватят их автоматически без правки кода.
* **Минималистичный HUD и Aseprite:** иконки в [ui_icons.aseprite](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/assets/aseprite/ui_icons.aseprite) (34 тега) и кованые готические рамки в [ui_hud_frames.aseprite](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/assets/aseprite/ui_hud_frames.aseprite) (6 тегов). Можно править в Aseprite и экспортировать через `python tools/reexport_from_aseprite.py`.

---

## 4. Карта чистого кода (`src_2d/`)
* `src_2d/core/`: [asset_cache_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/core/asset_cache_2d.gd) (кэш текстур/JSON без чтения диска в бою), [combat_types.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/core/combat_types.gd), [sfx_synth.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/core/sfx_synth.gd).
* `src_2d/entities/`: [enemy_base_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/entities/enemy_base_2d.gd) (общая база врагов) ← [enemy_mob_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/enemy_mob_2d.gd), [enemy_knight_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/enemy_knight_2d.gd).
* `src_2d/world/`: [world_interactable_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/world/world_interactable_2d.gd), [brazier_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/world/brazier_2d.gd), [arena_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/arena_2d.gd).
* Основные контроллеры: [prototype_2d_main.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/prototype_2d_main.gd), [player_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/player_2d.gd), [resource_cores_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/resource_cores_2d.gd), [hud_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/hud_2d.gd), [weapon_db_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/weapon_db_2d.gd), [projectile_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/projectile_2d.gd) (физический raycast стен), [sprite_rig_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/sprite_rig_2d.gd), [iso_math.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/iso_math.gd).

---

## 5. Журнал недавних изменений (2026-12-13)
* **Фикс ввода внутри `SubViewport`:** переключение ячеек пояса (`Z`/`X`, `←`/`→`), смена оружия (`1`/`2`) и колёсико мыши (`Q`/`E`, `Shift+Колесо`) переведены с `Player2D._unhandled_input` на опрос в `_physics_process` + проброс из `Prototype2DMain`.
* **Фикс прицела снарядов (`E` и арбалетчик):** добавлен `IsoMath.screen_dir_to_iso_velocity()` и сегментная проверка попадания в `Projectile2D` — устранено двойное сжатие по оси `Y`, из-за которого файербол уходил ниже цели.
* **Ядро ОЗ (`2× max_hp`) и отмена автоперелива:** ёмкость Ядра ОЗ увеличена до `200 HP` (с параметром `hp_core_capacity_mult` под будущую прокачку), полностью отключено автопереливание ОЗ и пассивная утечка Ядра ОК.
* **Единое Ядро ОК = Ультимейт:** удалён дублирующий нижний медальон Ультимейта, готовность подсвечивается прямо у Ядра ОК (`✦ УЛЬТ [ПКМ+ЛКМ]`), а активация ульта обнуляет только Ядро ОК, не снижая шкалу ОК.
* **Костёр Пепла (только «Отдохнуть» + фикс клика ЛКМ):** убрана готовка, добавлена явная кнопка «Отдохнуть» (шкалы `100%`, все 3 Ядра `≥ 50%`, респаун врагов) и блокировка боевого ввода при отдыхе и закрытии меню. На будущее зафиксированы: Закалка Сосуда (Бусины) и Боевая Мощь (Воспоминания), крафт у костра (как в RDR) и перемотка суток.
* **Меню `Esc` в стиле *Sekiro* и готовые товары Торговца:** реализованы 3 секции (`Персонаж`, `Инвентарь`, `Настройки`), живая анимация применения предметов при выходе из инвентаря, а у Торговца вместо сырых ингредиентов добавлены **«Северный леденец»** (с собственной иконкой `item_north_candy`) и **«Копчёная оленина»**.
* **Следующий запланированный этап:** повышение динамики остальных врагов (`footman`, `crossbow`, босс) по образцу реактивного ИИ Ассасина (`stalker`).

---

## 6. Полная документация ГДД (`docs/`)
* [00_GDD_Overview.md](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/docs/00_GDD_Overview.md) — общий обзор.
* [01_Combat_and_Classes.md](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/docs/01_Combat_and_Classes.md) — боёвка, Ядра, *Sekiro* AI врагов, 3 Души, 9 Свитков, 7 Статусов.
* [02_Living_World_and_Death.md](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/docs/02_Living_World_and_Death.md) — кластерный мир, Костёр Пепла, смерть и Тень.
* [07_MVP_Vertical_Slice_Spec.md](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/docs/07_MVP_Vertical_Slice_Spec.md) — спецификация Первого MVP (14 решений, таблицы предметов и карта).
* *(Арты отложены: `06_Art_and_Asset_Spec.md` и `08_PixelLab_Asset_Guide.md` сохранены на будущее.)*
