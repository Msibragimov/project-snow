class_name SkillTrees2D
extends RefCounted

# Древа навыков Душ (как в Sekiro: «Изучить навык» у Костра).
# У каждой Души одно древо на оба её Стиля. Узлы:
#  id, name, kind ("active" — навык, "passive" — механика боя), skill (id из SkillDb2D),
#  passive (id механики), tier (1–4), cost (очки навыка), style ("" = оба Стиля), relic (доступен через Реликвию), desc.
# Правила:
#  - Древо своей Души всегда при себе: все активные навыки и все пассивы.
#  - Узел ступени N требует любой изученный узел ступени N-1 этого древа.
#  - Q — один активный навык своего древа. При полном Ядре ОК он бьёт в заряженной форме (= Ультимейт).
#  - Пассивы — новые механики боя (не цифры), работают всегда, только у своей Души: они и задают стиль боя.
#  - Древо чужой Души открывает её Реликвия: только навыки с relic = true (обычные, без заряженной формы), без пассивов.
#  - Очки навыка: 1 за каждый новый уровень опыта (опыт — с врагов).
#  - Узлы с cost 0 — стартовые, изучены сразу.

const TREES: Dictionary = {
	"warrior": {
		"name": "Древо Воина",
		"nodes": [
			{"id": "w_iron_rush", "name": "Железный Натиск", "kind": "active", "skill": "iron_rush", "tier": 1, "cost": 0, "style": "", "relic": true},
			{"id": "w_leap_finisher", "name": "Казнь с Разбега", "kind": "passive", "passive": "leap_finisher", "tier": 1, "cost": 1, "style": "",
				"desc": "Добить сломленного врага или ударить в спину можно издалека (до 110 px): герой сам прыгает к цели"},
			{"id": "w_earth_cleave", "name": "Рассечение Земли", "kind": "active", "skill": "earth_cleave", "tier": 2, "cost": 2, "style": "", "relic": true},
			{"id": "w_shove", "name": "Толчок Плечом", "kind": "passive", "passive": "shove", "tier": 2, "cost": 2, "style": "",
				"desc": "Рывок с зажатым блоком — толчок: враг перед тобой отлетает и прерывает замах. Тратит заряд Рывка"},
			{"id": "w_shield_ram", "name": "Щитовой Таран", "kind": "active", "skill": "shield_ram", "tier": 3, "cost": 3, "style": "knight"},
			{"id": "w_blood_whirl", "name": "Кровавый Вихрь", "kind": "active", "skill": "blood_whirl", "tier": 3, "cost": 3, "style": "berserker"},
			{"id": "w_warden_oath", "name": "Клятва Стража", "kind": "active", "skill": "warden_oath", "tier": 4, "cost": 3, "style": "knight"},
			{"id": "w_deflect_cancel", "name": "Перехват", "kind": "passive", "passive": "deflect_cancel", "tier": 4, "cost": 3, "style": "knight",
				"desc": "Блок во время своего удара обрывает его и сразу ставит парирование"},
			{"id": "w_revenge", "name": "Ответ Ярости", "kind": "passive", "passive": "revenge", "tier": 4, "cost": 3, "style": "berserker",
				"desc": "Пропустил удар — сразу жми ЛКМ: контрудар с гипербронёй по обидчику"},
		],
	},
	"assassin": {
		"name": "Древо Убийцы",
		"nodes": [
			{"id": "a_venom_dagger", "name": "Отравленный Кинжал", "kind": "active", "skill": "venom_dagger", "tier": 1, "cost": 0, "style": "", "relic": true},
			{"id": "a_kick_off", "name": "Отскок", "kind": "passive", "passive": "kick_off", "tier": 1, "cost": 1, "style": "",
				"desc": "После идеального уворота жми Рывок ещё раз: оттолкнись от врага ногой — он шатается, ты отпрыгиваешь (без заряда)"},
			{"id": "a_smoke_veil", "name": "Дымовая Завеса", "kind": "active", "skill": "smoke_veil", "tier": 2, "cost": 2, "style": "", "relic": true},
			{"id": "a_mikiri", "name": "Микири", "kind": "passive", "passive": "mikiri", "tier": 2, "cost": 2, "style": "",
				"desc": "Рывок НАВСТРЕЧУ опасной (красной) атаке в последний миг — наступи на оружие: враг теряет Стойку и открыт для контратаки"},
			{"id": "a_shadow_step", "name": "Теневой Шаг", "kind": "active", "skill": "shadow_step", "tier": 3, "cost": 3, "style": "shadow"},
			{"id": "a_iaido", "name": "Иайдо", "kind": "active", "skill": "iaido", "tier": 3, "cost": 3, "style": "samurai"},
			{"id": "a_silent_kill", "name": "Бесшумное Убийство", "kind": "passive", "passive": "silent_kill", "tier": 4, "cost": 3, "style": "shadow",
				"desc": "Удар в спину по врагу, который тебя не видит, убивает обычного врага сразу"},
			{"id": "a_blade_wave", "name": "Волна Клинка", "kind": "active", "skill": "blade_wave", "tier": 4, "cost": 3, "style": "samurai"},
			{"id": "a_roll_slash", "name": "Выпад из Переката", "kind": "passive", "passive": "roll_slash", "tier": 4, "cost": 3, "style": "samurai",
				"desc": "ЛКМ во время переката — сразу выпад-разрез вперёд, не дожидаясь конца переката"},
		],
	},
	"mage": {
		"name": "Древо Мага",
		"nodes": [
			{"id": "m_frost_spike", "name": "Морозный Шип", "kind": "active", "skill": "frost_spike", "tier": 1, "cost": 0, "style": "", "relic": true},
			{"id": "m_blink", "name": "Скачок", "kind": "passive", "passive": "blink", "tier": 1, "cost": 1, "style": "",
				"desc": "Рывок — мгновенный скачок-телепорт сквозь врагов и снаряды"},
			{"id": "m_ash_spark", "name": "Искра Пепла", "kind": "active", "skill": "ash_spark", "tier": 2, "cost": 2, "style": "", "relic": true},
			{"id": "m_reflect", "name": "Отражение", "kind": "passive", "passive": "reflect", "tier": 2, "cost": 2, "style": "",
				"desc": "Парированный снаряд летит обратно в стрелка"},
			{"id": "m_frost_ring", "name": "Кольцо Инея", "kind": "active", "skill": "frost_ring", "tier": 3, "cost": 3, "style": "sorcerer"},
			{"id": "m_fire_fan", "name": "Огненный Веер", "kind": "active", "skill": "fire_fan", "tier": 3, "cost": 3, "style": "pyromancer"},
			{"id": "m_soul_nova", "name": "Волна Душ", "kind": "active", "skill": "soul_nova", "tier": 3, "cost": 3, "style": "necromancer"},
			{"id": "m_shatter", "name": "Хрупкий Лёд", "kind": "passive", "passive": "shatter", "tier": 4, "cost": 3, "style": "sorcerer",
				"desc": "Тяжёлый удар, контратака или навык по обмороженному врагу раскалывает лёд: Обморожение снимается, враг теряет много Стойки"},
			{"id": "m_detonate", "name": "Детонация", "kind": "passive", "passive": "detonate", "tier": 4, "cost": 3, "style": "pyromancer",
				"desc": "Горящий враг, убитый тобой, взрывается и поджигает соседей"},
			{"id": "m_soul_harvest", "name": "Жатва Душ", "kind": "passive", "passive": "soul_harvest", "tier": 4, "cost": 3, "style": "necromancer",
				"desc": "Гибель врага возвращает +1 заряд призыва стражей и лечит живых стражей на 25% ОЗ"},
		],
	},
}


static func get_soul_tree(soul_id: String) -> Dictionary:
	return TREES.get(soul_id, {})


static func get_nodes(soul_id: String) -> Array:
	return get_soul_tree(soul_id).get("nodes", [])


static func get_tree_node(node_id: String) -> Dictionary:
	for soul_id in TREES.keys():
		for n in get_nodes(soul_id):
			if str(n["id"]) == node_id:
				return n
	return {}


static func get_node_soul(node_id: String) -> String:
	for soul_id in TREES.keys():
		for n in get_nodes(soul_id):
			if str(n["id"]) == node_id:
				return str(soul_id)
	return ""


static func get_start_nodes() -> Array[String]:
	var out: Array[String] = []
	for soul_id in TREES.keys():
		for n in get_nodes(soul_id):
			if int(n.get("cost", 0)) == 0:
				out.append(str(n["id"]))
	return out


## Узел доступен Реликвией (обычный навык чужой Души).
static func is_relic_node(node: Dictionary) -> bool:
	return str(node.get("kind", "")) == "active" and bool(node.get("relic", false))


## Узел работает сейчас: своё древо (Стиль подходит) или навык надетой Реликвии.
static func is_node_usable(node: Dictionary, node_soul: String, own_soul: String, style_id: String, equipped_relic: String) -> bool:
	if node_soul == own_soul:
		var st := str(node.get("style", ""))
		return st == "" or st == style_id
	return node_soul == equipped_relic and is_relic_node(node)


## Почему узел нельзя изучить ("" — можно).
static func learn_block_reason(node_id: String, learned: Array, own_soul: String, relics_owned: Array, points: int) -> String:
	var node := get_tree_node(node_id)
	if node.is_empty():
		return "Нет такого навыка"
	if learned.has(node_id):
		return "Изучено"
	var soul := get_node_soul(node_id)
	var tier := int(node.get("tier", 1))
	if soul != own_soul:
		if not relics_owned.has(soul):
			return "Нужна Реликвия этой Души"
		if not is_relic_node(node):
			return "Только для своей Души"
	if tier > 1:
		var has_prev := false
		for n in get_nodes(soul):
			if int(n.get("tier", 1)) == tier - 1 and learned.has(str(n["id"])):
				has_prev = true
				break
		if not has_prev and soul == own_soul:
			return "Сначала изучи навык ступени %d" % (tier - 1)
	if points < int(node.get("cost", 0)):
		return "Мало очков навыка (%d)" % int(node.get("cost", 0))
	return ""
