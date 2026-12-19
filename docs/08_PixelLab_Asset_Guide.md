# Project Snow — Гайд по генерации 2D-ассетов в PixelLab v3 и импорту в Godot

> **Назначение документа:** пошаговая инструкция по созданию спрайтов и анимаций в **PixelLab v3** для *Project Snow*, чтобы герой мог менять **броню и оружие без перерисовки всего тела с нуля**, а враги и боссы вписывались в изометрию `2:1` и 2D-освещение (`Normal Maps + PointLight2D`).

---

## 1. Архитектура: как разделять тело, одежду и оружие

Для *Project Snow* используется **гибридная модульная схема**, которая экономит десятки генераций в PixelLab и даёт честную кастомизацию снаряжения:

| Объект | Paperdoll base? | Одежда | Оружие / щит в руках | Размер в PixelLab |
| :--- | :---: | :--- | :--- | :---: |
| **Главный Герой (Сосуд)** | **ВКЛ** | **Отдельные слои** поверх базы *(Лёгкая / Средняя / Тяжёлая)* | **Отдельные спрайты `32×32`** на сокетах рук | **`48 × 48`** |
| **Рядовые враги** (`footman`, `crossbow`, `stalker`) | **ВЫКЛ** *(целиком)* | Встроена в спрайт врага | Лучше **пустые руки** *(движок крепит `weapons.png`)* | **`48 × 48`** |
| **NPC-Торговец** (`npc_merchant`) | **ВЫКЛ** *(целиком)* | Встроенный плащ / балахон | Без оружия | **`48 × 48`** |
| **Босс Рыцарь Пепла** (`enemy_ash_knight`) | **ВЫКЛ** *(целиком)* | Встроенные латы и обгоревший плащ | Пустые руки *(двигающаяся алебарда/топор на сокете)* | **`64 × 64`** |

### Почему именно так?
1. **Тело + Одежда через `Paperdoll base`:** PixelLab при включённой галочке **Paperdoll base** создаёт базовую «куклу» (лысый персонаж в простом белье, без волос и доспехов), а затем **на странице этого же персонажа** генерирует любые комплекты одежды (`Outfit / Clothing items`), автоматически подгоняя их под все кадры его анимаций. В движке (`SpriteRig2D.set_paperdoll_layer`) броня просто накладывается поверх тела с идеальным совпадением каждого кадра и вспышек урона!
2. **Оружие отдельно (на сокетах рук):** если рисовать меч прямо внутри кадров тела, придётся заново анимировать 8 направлений под каждый новый клинок, щит, лук и посох. Когда руки пустые, мы меняем лишь лёгкий статичный спрайт `32×32` в сокете `hand_r` / `hand_l`.
3. **Враги без Paperdoll:** врагам не нужно переодеваться у игрока в инвентаре — генерация врага **целиком** с выключенным `Paperdoll base` выглядит монолитнее, быстрее и дешевле по кредитам PixelLab.

---

## 2. Настройки генератора для Главного Героя (экран из твоего скриншота)

Выставь в **PixelLab** точно эти параметры (как на скриншоте, с **включённой** галочкой внизу):

1. **Character Type:** `Humanoid`
2. **Generation Mode:** `v3` *(автоматически даёт 8 ракурсов + совместимость со скелетными анимациями)*
3. **Camera View:** `Low Top-Down` *(идеально ложится на нашу изометрию `2:1` и `FOOT_MARGIN`)*
4. **Sprite Size:** `48 × 48` (`Width: 48px`, `Height: 48px`)
5. **Detail:** `Highly detailed`
6. **Outline:** `Default` *(если нужен более мягкий контур — `Selective outline`, но `Default` лучше читается в темноте Diablo-света)*
7. **Paperdoll base (EXPERIMENTAL):** **ВКЛЮЧИТЬ галочку!**

### Промпт для базового тела Героя (скопируй в *Character Description*)

```text
dark fantasy male warrior base mannequin, pale weathered skin, athletic proportions, plain dark grey loincloth and simple cloth wraps, bald head, empty open hands without weapons or tools, neutral combat-ready idle stance, gritty medieval muted colors, crisp pixel art, diablo 1996 aesthetic
```

> **Важно:** обязательно оставляй в промпте `empty open hands without weapons or tools` и не пиши про плащи/шлемы/броню на этапе базы — их мы сделаем отдельными слоями.

---

## 3. Анимации для Героя (генерируются на странице персонажа)

Наш движок использует 5 ракурсов (`south`, `south-east`, `east`, `north-east`, `north`) и сам зеркалит левые стороны (`sw`, `w`, `nw`). В PixelLab генерируй анимации **для базы с включённым Paperdoll** — и сохраняй/используй такие имена анимаций (импортёр поймёт и стандартные названия PixelLab, и точные имена):

| Нужное действие в игре | Какие пресеты/имена в PixelLab распознаются автоматически | Рекомендуемая длина |
| :--- | :--- | :--- |
| **Стойка (Idle)** | `rotations`, `idle`, `breathing-idle`, `fight-stance` | 1–4 кадра |
| **Ходьба / Бег** | `walk`, `walking`, `walking-4-frames`, `walking-6-frames`, `run` | 4–6 кадров |
| **Замах (`windup_cleave`)** | `windup`, `windup-cleave` *(или кастом-промпт)* | 3–4 кадра |
| **Удар (`attack`)** | `attack`, `slash`, `sword-slash`, `cross-punch`, `lead-jab` | 4–6 кадров |
| **Блок / Парирование** | `block`, `guard`, `shield-block` | 2–3 кадра |
| **Перекат / Рывок** | `dodge`, `roll`, `dash` | 4–6 кадров |
| **Получение урона (`stagger`)** | `stagger`, `hit`, `taking-punch` | 2–3 кадра |
| **Смерть (`death`)** | `death`, `falling-back-death` | 5–6 кадров |
| **Медитация у Костра (`meditate`)** | `meditate`, `sit` *(опционально, иначе движок покажет `idle`)* | 2–4 кадра |

> **Совет по экономии генераций на MVP:** минимум для живой замены героя — это **`idle` (`rotations` / `breathing-idle`) + `walk` + `attack` + `dodge` + `death`**. Для недостающих поз (`block`, `stagger`, `meditate`) `SpriteRig2D` автоматически делает безопасный fallback на `idle` и двигает/наклоняет спрайт оружия сам!

---

## 4. Модульная броня (Outfit Items на странице Paperdoll-героя)

Когда база героя готова, на его странице перейди в раздел **Outfit / Wearables** и сгенерируй **3 стартовых комплекта веса** (по 1 на лёгкий, средний и тяжёлый вес). PixelLab автоматически нанесёт предмет поверх всех кадров твоей базы!

* **1. Лёгкая броня Разведчика (`armor_light` — вес ~4.0 кг):**
```text
tattered dark olive leather tunic, weathered brown hooded cloak with fur collar trim, leather bracers and boots, rugged dark medieval ranger outfit, muted earthy colors, crisp pixel art
```

* **2. Средняя броня Воина (`armor_medium` — вес ~9.5 кг):**
```text
weathered iron chainmail hauberk over dark gambeson, scarred steel shoulder pauldrons, dark wool tabard with silver frost trim, leather belt and iron greaves, gritty dark fantasy knight armor, crisp pixel art
```

* **3. Тяжёлая броня Рыцаря Пепла (`armor_heavy` — вес ~16.5 кг):**
```text
heavy blackened plate armor with battered frost-covered steel breastplate, thick layered shoulder guards, horned soot-darkened iron helmet, heavy iron gauntlets and greaves, imposing dark souls style armor, crisp pixel art
```

---

## 5. Промпты для Врагов, Торговца и Босса (`Paperdoll base` = ВЫКЛ)

Для этих персонажей создавай **нового Character** с **выключенной** галочкой `Paperdoll base`, `Humanoid`, `v3`, `Low Top-Down`, `Highly detailed`, `Default` outline:

* **1. Пехотинец (`enemy_footman`, `48 × 48`):**
```text
cursed undead northern footman soldier in rusted iron helmet and torn blue-grey gambeson, pale decayed skin, empty hands ready for sword and shield, dark fantasy gothic pixel art, diablo 1996 style
```
*Обязательные анимации:* `idle`, `walk`, `windup-cleave`, `attack`, `block` (у него есть щит и стойка блока!), `stagger`, `death`.

* **2. Арбалетчик (`enemy_crossbow`, `48 × 48`):**
```text
grim mercenary crossbowman wearing a dark brown pointed hood, studded leather vest and shoulder cape, empty hands holding aim stance, weathered medieval dark fantasy pixel art
```
*Обязательные анимации:* `idle`, `walk`, `windup-aim`, `attack`, `death`.

* **3. Сталкер (`enemy_stalker`, `48 × 48`):**
```text
agile frost-bitten assassin stalker in dark grey cloth wraps, tattered scarf covering lower face, crouched shadowy silhouette, empty hands for daggers, cold desaturated palette, crisp pixel art
```
*Обязательные анимации:* `idle`, `walk`, `attack`, `dodge`, `death`.

* **4. Торговец у Костра (`npc_merchant`, `48 × 48`):**
```text
old travelling northern merchant in thick layered fur-lined winter coat, heavy travel backpack slung over shoulders, warm lantern pouch at belt, hood down showing grey beard, tired calm stance, dark fantasy pixel art
```
*Обязательные анимации:* только `idle` (`rotations` или `breathing-idle`).

* **5. Босс: Рыцарь Пепла (`enemy_ash_knight`, `64 × 64`):**
```text
towering ash knight boss in scorched blackened iron plate armor, glowing faint ember cracks in chestplate, ragged burnt dark crimson cloak, closed visor heavy helm with frost rime, empty two-handed grip stance, intimidating dark souls boss, crisp pixel art
```
*Обязательные анимации:* `idle`, `walk`, `windup-cleave`, `windup-slam`, `attack`, `block`, `kneel` (слом Стойки для казни), `death`.

---

## 6. Отдельное оружие (`32 × 32`)

Оружие и щиты не требуют 8-направленных анимаций: достаточно **статичного спрайта `32 × 32`** (клинок направлен строго вверх или под 45° вправо, рукоять у нижнего края) в **Objects / Items / Custom** или ручной правки в Aseprite внутри `assets/aseprite/weapons.aseprite`.

Примеры промптов (`32 × 32`, прозрачный фон, `Default` outline):
* **Северный меч:** `medieval northern steel longsword pointing straight up, simple iron crossguard, dark leather grip, crisp dark fantasy 32x32 pixel art weapon icon`
* **Двуручная секира Босса:** `massive blackened iron executioner greataxe pointing up, notched blade with glowing faint ember edge, dark fantasy 32x32 pixel art`
* **Щит:** `battered northern round wooden shield with iron rim and steel boss, muted cold colors, 32x32 pixel art`

---

## 7. Быстрый импорт из PixelLab в проект одной командой

Когда скачаешь `.zip` архив из PixelLab (или распакуешь его в папку), запусти скрипт `tools/import_pixellab.py`. Он сам:
1. Выберет только нужные 5 ракурсов (`south`, `south-east`, `east`, `north-east`, `north`).
2. Аккуратно соберёт единый спрайт-лист в `assets/sprites_2d/<name>.png` с равномерной сеткой кадров.
3. Автоматически сгенерирует карту нормалей `assets/sprites_2d/<name>_n.png` (через тот же алгоритм `generate_normal_map`, что и у Aseprite) для работы объёмного света `PointLight2D`.
4. Создаст `assets/sprites_2d/<name>.json` с тегами `<pose>_<dir>` и сокетами рук.

### Примеры команд (из корня `project-snow`)

```powershell
# 1. Базовое тело Героя (48x48), с сохранением точных сокетов рук из текущего hero_north.json:
python tools/import_pixellab.py "C:\Downloads\hero_base.zip" --name hero_north --size 48 --copy-sockets-from assets/sprites_2d/hero_north.json

# 2. Слой брони (48x48, режим Paperdoll — сокеты оружия не перезаписываются):
python tools/import_pixellab.py "C:\Downloads\armor_medium.zip" --name armor_medium --size 48 --paperdoll-layer

# 3. Рядовой враг (48x48):
python tools/import_pixellab.py "C:\Downloads\footman.zip" --name enemy_footman --size 48 --copy-sockets-from assets/sprites_2d/enemy_footman.json

# 4. Босс Рыцарь Пепла (64x64):
python tools/import_pixellab.py "C:\Downloads\ash_knight.zip" --name enemy_ash_knight --size 64 --copy-sockets-from assets/sprites_2d/enemy_ash_knight.json

# 5. Если в PixelLab нестандартное имя анимации — можно переназначить через --pose-map:
python tools/import_pixellab.py "C:\Downloads\hero.zip" --name hero_north --size 48 --pose-map heavy_swing=attack --pose-map parry_stance=block
```

### Подключение слоя брони в Godot (`SpriteRig2D`)

Движок уже поддерживает модульные Paperdoll-слои в [sprite_rig_2d.gd](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/src_2d/sprite_rig_2d.gd):

```gdscript
# Надеть комплект брони поверх тела Героя (синхронизирует кадры, поворот и hit-flash автоматически):
rig.set_paperdoll_layer("armor", "armor_medium")

# Снять броню (останется базовое тело Paperdoll):
rig.clear_paperdoll_layer("armor")
```

---

## 8. Автоматическая синхронизация через PixelLab API / MCP

В проект добавлен CLI-мост [pixellab_api_sync.py](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/tools/pixellab_api_sync.py), который хранит все промпты и настройки из этого гайда и связывает их с [import_pixellab.py](file:///c:/Users/Onigiri/Downloads/docs/Projects/Godot/project-snow/tools/import_pixellab.py):

```powershell
# Проверить готовность всех пресетов и сокетов без траты кредитов:
python tools/pixellab_api_sync.py --dry-run

# Запросить генерацию через PixelLab API v2 (при заданном PIXELLAB_API_KEY в окружении или .env):
python tools/pixellab_api_sync.py --preset hero_warrior

# Импортировать скачанный архив в проект с сохранением сокетов и Normal Maps (*_n.png):
python tools/pixellab_api_sync.py --import-zip "C:\Downloads\hero_warrior.zip" --name hero_warrior
```

При наличии подписки PixelLab также можно подключить официальный **PixelLab MCP-сервер** (`https://api.pixellab.ai/mcp`) с токеном `PIXELLAB_API_KEY`, чтобы агент запрашивал генерации напрямую и сразу прогонял их через `import_pixellab.py`.
