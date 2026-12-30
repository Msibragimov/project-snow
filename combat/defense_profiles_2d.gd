class_name DefenseProfiles2D
extends RefCounted

# Защитный стиль каждого из 6 Стилей (3 Души × 2). Источник цифр для Рывка,
# переката и парирования. Цифры стартовые, нужен плейтест (см. docs/RULES.md).
#
# Схема Димы (2026-12-19): 4 защитных действия у всех —
#  блок, парирование (блок в тайминг), перекат, идеальный перекат (перекат в тайминг).
# Окно парирования одинаковое у всех (220 мс). Класс решает, какие «идеальные» версии
# у него полные и сколько у него ресурса:
#  - Тяжёлый (Рыцарь, Берсерк): крепкий блок, полное парирование (контратака + Стойка);
#    перекат 1 заряд — обычный, с неуязвимостью, но без идеального переката и контратаки
#    (после плейтеста Димы: без неуязвимости уворот ощущался «топорно»).
#  - Лёгкий (Тень): 3 заряда, i-frames, идеальный перекат с контратакой и возвратом заряда;
#    блок слабый (больше половины урона проходит), парирование только отбивает:
#    без урона, но враг не теряет Стойку, не шатается и заряд не возвращается.
#  - Средний (Самурай): 2 заряда; и парирование, и идеальный перекат с контратакой, но слабее.
#  - Маги: позже барьер за ОК вместо блока и блинк вместо идеального переката;
#    сейчас — временные средние значения.
#
# Поля:
#  charges            — заряды Рывка
#  recharge_sec       — перезарядка одного заряда (до Веса/Отравления/штрафа за спам)
#  roll_speed         — скорость переката (px/с мира)
#  roll_time          — длительность движения переката, с
#  roll_recovery      — «неуклюжий» хвост после переката (стоит, не атакует), с
#  iframes            — неуязвимость в начале переката, с (0 = нет)
#  perfect_dodge      — есть ли идеальный перекат (контратака + возврат заряда)
#  dodge_counter_mult — сила контратаки после идеального переката (урон и Стойка)
#  parry_counter_mult — сила контратаки после парирования (0 = только отбивает)
#  parry_focus        — Поток за парирование
#  block_chip         — доля урона, проходящая сквозь блок
#  block_focus_mult   — множитель потери ОК при блоке

const DEFAULT_STYLE := "knight"
const PARRY_WINDOW_SEC: float = 0.22

# Штраф за спам: каждый перекат, начатый в течение SPAM_WINDOW_SEC после прошлого,
# добавляет SPAM_ADD_SEC к перезарядке (до SPAM_MAX_STACKS раз). Пауза снимает штраф.
const SPAM_WINDOW_SEC: float = 1.2
const SPAM_ADD_SEC: float = 0.6
const SPAM_MAX_STACKS: int = 3

const PROFILES: Dictionary = {
	"knight": {
		"name": "Рыцарь", "weight": "тяжёлый", "soul": "warrior",
		"charges": 1, "recharge_sec": 2.2,
		"roll_speed": 150.0, "roll_time": 0.28, "roll_recovery": 0.06, "iframes": 0.22,
		"perfect_dodge": false, "dodge_counter_mult": 0.0,
		"parry_counter_mult": 1.0, "parry_focus": 24.0,
		"block_chip": 0.04, "block_focus_mult": 0.75,
	},
	"berserker": {
		"name": "Берсерк", "weight": "тяжёлый", "soul": "warrior",
		"charges": 1, "recharge_sec": 2.0,
		"roll_speed": 155.0, "roll_time": 0.28, "roll_recovery": 0.05, "iframes": 0.22,
		"perfect_dodge": false, "dodge_counter_mult": 0.0,
		"parry_counter_mult": 1.0, "parry_focus": 24.0,
		"block_chip": 0.08, "block_focus_mult": 0.85,
	},
	"shadow": {
		"name": "Тень", "weight": "лёгкий", "soul": "assassin",
		"charges": 3, "recharge_sec": 1.7,
		"roll_speed": 185.0, "roll_time": 0.34, "roll_recovery": 0.0, "iframes": 0.32,
		"perfect_dodge": true, "dodge_counter_mult": 1.0,
		"parry_counter_mult": 0.0, "parry_focus": 4.0,
		"block_chip": 0.55, "block_focus_mult": 1.60,
	},
	"samurai": {
		"name": "Самурай", "weight": "средний", "soul": "assassin",
		"charges": 2, "recharge_sec": 1.8,
		"roll_speed": 168.0, "roll_time": 0.32, "roll_recovery": 0.06, "iframes": 0.26,
		"perfect_dodge": true, "dodge_counter_mult": 0.75,
		"parry_counter_mult": 0.6, "parry_focus": 14.0,
		"block_chip": 0.30, "block_focus_mult": 1.25,
	},
	"sorcerer": {
		"name": "Чародей", "weight": "маг (временно средний)", "soul": "mage",
		"charges": 2, "recharge_sec": 2.0,
		"roll_speed": 160.0, "roll_time": 0.30, "roll_recovery": 0.08, "iframes": 0.24,
		"perfect_dodge": true, "dodge_counter_mult": 0.6,
		"parry_counter_mult": 0.0, "parry_focus": 12.0,
		"block_chip": 0.30, "block_focus_mult": 1.15,
	},
	"pyromancer": {
		"name": "Пиромант", "weight": "маг (временно средний)", "soul": "mage",
		"charges": 2, "recharge_sec": 2.0,
		"roll_speed": 155.0, "roll_time": 0.30, "roll_recovery": 0.08, "iframes": 0.24,
		"perfect_dodge": true, "dodge_counter_mult": 0.6,
		"parry_counter_mult": 0.0, "parry_focus": 12.0,
		"block_chip": 0.30, "block_focus_mult": 1.15,
	},
	"necromancer": {
		"name": "Некромант", "weight": "маг (временно средний)", "soul": "mage",
		"charges": 2, "recharge_sec": 2.0,
		"roll_speed": 156.0, "roll_time": 0.30, "roll_recovery": 0.08, "iframes": 0.24,
		"perfect_dodge": true, "dodge_counter_mult": 0.6,
		"parry_counter_mult": 0.0, "parry_focus": 12.0,
		"block_chip": 0.30, "block_focus_mult": 1.15,
	},
}

const ORDER: Array[String] = ["knight", "berserker", "shadow", "samurai", "sorcerer", "pyromancer", "necromancer"]


static func get_profile(style_id: String) -> Dictionary:
	if PROFILES.has(style_id):
		return PROFILES[style_id]
	return PROFILES[DEFAULT_STYLE]
