# Project Snow — карта для Claude

2D-изометрический (2:1) Souls-like, Godot 4.7, GDScript (отступы табами). Владелец пишет по-русски — отвечать по-русски.
Всё (код, спрайты, звук) пока делает ИИ. Правила и цифры — **`docs/RULES.md`** (единый источник правды, с колонкой «в коде сейчас»). История — `docs/CHANGELOG.md`, это не правила.

## Системы → файлы
- **Точка входа / игровой цикл**: `scenes/prototype_2d.tscn` → `src_2d/prototype_2d_main.gd` (лут, смерть, мешок Золота, связка HUD↔игрок)
- **Уровень/арена**: `src_2d/arena_2d.gd`, `scenes/world/mvp_level.tscn`, тайлсет `assets/tilesets/`
- **Игрок, бой** (атаки, парирование, рывок, контратаки, Lock-On, ульта): `src_2d/player_2d.gd`
- **Ресурсы** (ОЗ/ОК, Ядра, 2 заряда Рывка, статусы, Токсичность, пояс, еда, Торговец, Костёр): `src_2d/resource_cores_2d.gd`
- **Оружие и Души**: `src_2d/weapon_db_2d.gd`; типы урона/атак: `src_2d/core/combat_types.gd`
- **Враги**: база `src_2d/entities/enemy_base_2d.gd`; мобы `src_2d/enemy_mob_2d.gd` (archetype: footman / crossbow / stalker); босс `src_2d/enemy_knight_2d.gd`; групповой ИИ `src_2d/entities/squad_director_2d.gd`; снаряды `src_2d/projectile_2d.gd`
- **Анимация/риг спрайтов**: `src_2d/sprite_rig_2d.gd`; изо-математика `src_2d/iso_math.gd`
- **UI**: HUD `src_2d/hud_2d.gd`; полоски врагов `src_2d/ui/hud_enemy_overlay_2d.gd`; Костёр/Торговец/итог `src_2d/ui/hud_modals_2d.gd`; меню Esc `src_2d/ui/hud_pause_menu_2d.gd`; виджеты `src_2d/ui/hud_widgets_2d.gd`
- **Управление/ребинды**: `src_2d/core/input_bindings_2d.gd`
- **Звук**: процедурный синтез `src_2d/core/sfx_synth.gd`
- **Интерактивы мира** (сундук, рычаг, врата, жаровня): `src_2d/world/`, сцены `scenes/props/`
- **Шейдеры**: `assets/shaders/`

## Ассеты и инструменты (`tools/`, Godot их игнорирует)
- Спрайты: `assets/sprites_2d/<name>.png` + `<name>_n.png` (normal map) + `<name>.json` (кадры/сокеты); исходники `assets/aseprite/`
- **PixelLab**: `tools/pixellab_api_sync.py` (генерация по пресетам, ключ `PIXELLAB_API_KEY`), `tools/import_pixellab.py` (ZIP → спрайт для SpriteRig2D)
- **Aseprite**: `tools/aseprite_pipeline.py` (полный конвейер, `--only-new` бережёт ручные правки), `tools/reexport_from_aseprite.py`, Lua в `tools/aseprite_lua/`
- Сборка сцен: `tools/build_mvp_scenes.gd`

## Документы (`docs/`)
00 обзор ГДД · 01 бой, классы, статусы, экипировка · 02 мир, Костёр, данжи, смерть · 03 мультиплеер · 04 тех-арт и UI · 05 роадмап · 06 арт-спека · 07 спека MVP · 08 гайд PixelLab · `PROJECT_CONTEXT.md` — handoff · `RULES.md` · `CHANGELOG.md`.

## Ключевые правила дизайна (подробно в RULES.md)
- Стамины нет: мобильность = 2 заряда Рывка. Колебание (3 парирования подряд) — у всех классов.
- Ядро ОЗ — единственный ограничитель лечения (Перевязка бесконечна, Токсичности нет). Ядро ОК = Ультимейт. Еда — только бафф.
- Смерть = сразу дуэль с Тенью, которая учится привычкам игрока; без штрафа повторной смерти.
- 3 Души × 2 Стиля, опыт = Пепел, респек бесплатный, броня = 1 комплект.
- Статусы накладывают все; данжи без гачи и случайных наград.

## Соглашения
- Перед изменением файлов кратко сказать, что меняешь. Не коммитить без просьбы.
- Меняешь механику в коде — обнови `docs/RULES.md` и добавь строку в `docs/CHANGELOG.md`.
- Читай только нужные файлы (`player_2d.gd` ~1700 строк): сначала grep.
