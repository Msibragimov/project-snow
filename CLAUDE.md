# Project Snow — карта для Claude

2D-изометрический (2:1) Souls-like, Godot 4.7, GDScript (отступы табами). Владелец пишет по-русски — отвечать по-русски.
Всё (код, спрайты, звук) пока делает ИИ. Правила и цифры — **`docs/RULES.md`** (единый источник правды, с колонкой «в коде сейчас»). История — `docs/CHANGELOG.md`, это не правила.

## Системы → файлы
Скрипт лежит рядом со своей сценой. Подробнее — `docs/ARCHITECTURE.md`.
- **Точка входа / игровой цикл**: `game/game.tscn` → `game/game_main_2d.gd` (связка герой↔враги↔HUD, лут, возрождение); экран и камера `game/pixel_screen_2d.gd`; смерть → дуэль с Тенью `game/shadow_duel_2d.gd`
- **Песочница механик** (F6): `sandbox/sandbox.tscn`, площадка `sandbox/sandbox_level.tscn`, фигуры `sandbox/placeholder_rig_2d.gd`, панель тестов F1 `sandbox/sandbox_panel_2d.gd` (вкладка класса `sandbox_class_page_2d.gd`), цифры и журнал боя `sandbox/sandbox_watch_2d.gd`
- **Уровень/арена**: `world/arena_2d.gd`, `world/levels/mvp_level.tscn`, тайлсет `assets/tilesets/`
- **Игрок, бой** (атаки, парирование, рывок, контратаки): `player/player_2d.gd`; Lock-On и доводка `player/player_targeting_2d.gd`; навыки Q/E, пассивы, оружие `player/player_loadout_2d.gd`
- **Ресурсы** (ОЗ/ОК, Ядра, заряды Рывка, статусы, пояс, еда, Торговец, Костёр): `player/resource_cores_2d.gd`
- **Данные боя**: `combat/` — `weapon_db`, `skill_db`, `skill_trees`, `class_loadouts`, `defense_profiles`, `combat_types`; снаряд `combat/projectile_2d.gd`
- **Враги**: база `enemies/enemy_base_2d.gd`; мобы `enemy_mob_2d.gd` (сцены `footman`, `crossbow`, `stalker` — цифры в Инспекторе); босс `enemy_knight_2d.gd`; Тень `shadow_duelist_2d.gd` + `shadow_memory_2d.gd`; групповой ИИ `squad_director_2d.gd`
- **Искры и звуки боя**: узел `Fx` бойца слушает `combat_event` — `visuals/combat_fx_2d.gd` → `player/player_fx_2d.gd`, `enemies/*_fx_2d.gd`
- **Анимация/риг спрайтов**: `visuals/sprite_rig_2d.gd`; изо-математика `core/iso_math.gd`
- **UI**: HUD `ui/hud_2d.gd`; остальное `ui/hud_*_2d.gd`. **Управление/ребинды**: `core/input_bindings_2d.gd`
- **Звук**: `audio/sfx_synth.gd` (`SfxSynth.play_sound(...)`), музыка `audio/music_layers_2d.gd`
- **Интерактивы мира** (сундук, рычаг, врата, жаровня): `world/world_interactable_2d.gd`, сцены `world/props/`

## Ассеты и инструменты (`tools/`, Godot их игнорирует)
- Спрайты: `assets/sprites_2d/<name>.png` + `<name>_n.png` (normal map) + `<name>.json` (кадры/сокеты); исходники `assets/aseprite/`
- **PixelLab**: `tools/pixellab_api_sync.py` (генерация по пресетам, ключ `PIXELLAB_API_KEY`), `tools/import_pixellab.py` (ZIP → спрайт для SpriteRig2D)
- **Aseprite**: `tools/aseprite_pipeline.py` (полный конвейер, `--only-new` бережёт ручные правки), `tools/reexport_from_aseprite.py`, Lua в `tools/aseprite_lua/`
- **Архив** (старые варианты графики, бэкапы, полная копия до уборки): `../project-snow-archive/` — вне проекта, ничего оттуда не удалять

## Документы (`docs/`)
00 обзор ГДД · 01 бой, классы, статусы, экипировка · 02 мир, Костёр, данжи, смерть · 03 мультиплеер · 04 тех-арт и UI · 05 роадмап · 06 арт-спека · 07 спека MVP · 08 гайд PixelLab · **09 классы и стили (созвон 2026-12-30)** · **`NEXT_CALL.md` — дела до следующего созвона и срочные исправления** · `ARCHITECTURE.md` — устройство кода · `PROJECT_CONTEXT.md` — вход в проект · `RULES.md` · `CHANGELOG.md`.

## Ключевые правила дизайна (подробно в RULES.md)
- Стамины нет: мобильность = заряды Рывка (1–3 по Стилю). Колебание (3 парирования подряд) — у всех классов.
- Ядро ОЗ — единственный ограничитель лечения (Перевязка бесконечна, Токсичности нет). Ядро ОК = Ультимейт. Еда — только бафф.
- Смерть = сразу дуэль с Тенью, которая учится привычкам игрока; без штрафа повторной смерти.
- 3 класса = 3 техники боя; стили (не подклассы) добавляют механики, старт без стиля; игра проходится на базе класса. Реликвий нет, у класса один тип оружия (код ещё старый: 6 стилей, `E`, по 2 оружия).
- Опыт = Пепел, респек бесплатный, броня = 1 комплект.
- Статусы накладывают все; данжи без гачи и случайных наград.

## Соглашения
- Перед изменением файлов кратко сказать, что меняешь. Не коммитить без просьбы.
- Бой не зовёт искры и звуки сам: `_event(&"имя", {...})`, ответ — в `*_fx_2d.gd`.
- Меняешь механику в коде — обнови `docs/RULES.md` и добавь строку в `docs/CHANGELOG.md`.
- Читай только нужные файлы (`player_2d.gd` ~1650 строк): сначала grep.
