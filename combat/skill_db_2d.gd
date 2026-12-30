class_name SkillDb2D
extends RefCounted

# Реестр навыков (Q — навыки Стиля, E — навыки Реликвии). Каждый навык — Dictionary,
# который понимает Player2D._try_start_skill:
#  id, name, desc, icon, vfx, cost (ОК), tint, atk (AttackData), stun, reach,
#  hyperarmor, projectile.
# Необязательные поля механик:
#  type        — "attack" (по умолчанию) или "buff" (без удара: oath / smoke)
#  status      — [id, amount]: статус на враге (bleed / frost / poison / burn)
#  aoe_360     — удар по кругу
#  hp_cost     — цена в ОЗ (Кровавый Вихрь)
#  teleport_behind — прыжок за спину цели (до 140 px), удар засчитывается как удар в спину
#  iframes     — неуязвимость на старте навыка, с
#  spread      — углы снарядов в градусах (веер)
#  guard_break — пробивает блок врага (атака считается тяжёлой)
#  oath / smoke — длительность баффа, с


static func get_skill(id: String) -> Dictionary:
	match id:
		"earth_cleave":
			return {
				"id": "earth_cleave",
				"name": "Рассечение Земли",
				"desc": "Тяжёлый удар в землю с гипербронёй, сильно копит Оглушение",
				"icon": "skill_earth",
				"vfx": "skill_earth",
				"cost": 22.0,
				"tint": Color(1.0, 0.78, 0.32, 1.0),
				"atk": CombatTypes.AttackData.new("earth_cleave", 42.0, 44.0, 0.095, 84.0, true, false, false, false, 0.24, 0.16, 0.30, 84.0),
				"stun": 65.0,
				"reach": 60.0,
				"hyperarmor": true,
				"projectile": false,
			}
		"iron_rush":
			return {
				"id": "iron_rush",
				"name": "Железный Натиск",
				"desc": "Рывок вперёд с гипербронёй",
				"icon": "skill_rush",
				"vfx": "slash_sword",
				"cost": 18.0,
				"tint": Color(0.84, 0.90, 1.0, 1.0),
				"atk": CombatTypes.AttackData.new("iron_rush", 28.0, 28.0, 0.075, 76.0, true, false, false, false, 0.14, 0.18, 0.24, 155.0),
				"stun": 28.0,
				"reach": 54.0,
				"hyperarmor": true,
				"projectile": false,
			}
		"ash_spark":
			return {
				"id": "ash_spark",
				"name": "Искра Пепла",
				"desc": "Огненный снаряд, копит Горение",
				"icon": "skill_ember",
				"vfx": "skill_ember",
				"cost": 16.0,
				"tint": Color(1.0, 0.50, 0.20, 1.0),
				"atk": CombatTypes.AttackData.new("ash_spark", 32.0, 18.0, 0.060, 44.0, false, false, false, false, 0.18, 0.16, 0.24, 24.0),
				"stun": 10.0,
				"reach": 88.0,
				"hyperarmor": false,
				"projectile": true,
				"status": ["burn", 40.0],
			}
		"frost_spike":
			return {
				"id": "frost_spike",
				"name": "Морозный Шип",
				"desc": "Ледяной снаряд, копит Обморожение",
				"icon": "skill_frost",
				"vfx": "skill_frost",
				"cost": 20.0,
				"tint": Color(0.55, 0.88, 1.0, 1.0),
				"atk": CombatTypes.AttackData.new("frost_spike", 28.0, 22.0, 0.065, 48.0, true, false, false, false, 0.22, 0.16, 0.28, 18.0),
				"stun": 18.0,
				"reach": 84.0,
				"hyperarmor": false,
				"projectile": true,
				"status": ["frost", 45.0],
			}
		"venom_dagger":
			return {
				"id": "venom_dagger",
				"name": "Отравленный Кинжал",
				"desc": "Бросок кинжала, копит Яд",
				"icon": "skill_venom_dagger",
				"vfx": "crossbow_bolt",
				"cost": 14.0,
				"tint": Color(0.60, 0.94, 0.46, 1.0),
				"atk": CombatTypes.AttackData.new("venom_dagger", 16.0, 8.0, 0.045, 24.0, false, false, false, false, 0.12, 0.10, 0.18, 10.0),
				"stun": 0.0,
				"reach": 0.0,
				"hyperarmor": false,
				"projectile": true,
				"status": ["poison", 45.0],
			}
		"shield_ram":
			return {
				"id": "shield_ram",
				"name": "Щитовой Таран",
				"desc": "Рывок щитом: пробивает блок, сильно копит Оглушение",
				"icon": "skill_shield_ram",
				"vfx": "slash_axe",
				"cost": 18.0,
				"tint": Color(0.92, 0.90, 0.80, 1.0),
				"atk": CombatTypes.AttackData.new("shield_ram", 20.0, 34.0, 0.090, 96.0, true, false, false, false, 0.14, 0.18, 0.26, 170.0),
				"stun": 55.0,
				"reach": 46.0,
				"hyperarmor": true,
				"projectile": false,
				"guard_break": true,
			}
		"warden_oath":
			return {
				"id": "warden_oath",
				"name": "Клятва Стража",
				"desc": "6с: блок не пропускает урон, парирование даёт ×2 Потока",
				"icon": "skill_warden_oath",
				"vfx": "",
				"cost": 20.0,
				"tint": Color(1.0, 0.90, 0.56, 1.0),
				"type": "buff",
				"oath": 6.0,
			}
		"blood_whirl":
			return {
				"id": "blood_whirl",
				"name": "Кровавый Вихрь",
				"desc": "Удар по кругу с гипербронёй, копит Кровотечение. Цена: 10 ОК и 8 ОЗ",
				"icon": "skill_blood_whirl",
				"vfx": "slash_axe",
				"cost": 10.0,
				"hp_cost": 8.0,
				"tint": Color(0.96, 0.30, 0.28, 1.0),
				"atk": CombatTypes.AttackData.new("blood_whirl", 30.0, 24.0, 0.080, 70.0, true, false, false, false, 0.18, 0.22, 0.30, 30.0),
				"stun": 10.0,
				"reach": 58.0,
				"hyperarmor": true,
				"projectile": false,
				"aoe_360": true,
				"status": ["bleed", 45.0],
			}
		"shadow_step":
			return {
				"id": "shadow_step",
				"name": "Теневой Шаг",
				"desc": "Прыжок за спину цели и удар в спину. Нужна цель в 140 px",
				"icon": "skill_shadow_step",
				"vfx": "slash_sword",
				"cost": 26.0,
				"tint": Color(0.66, 0.56, 1.0, 1.0),
				"atk": CombatTypes.AttackData.new("shadow_step", 34.0, 30.0, 0.100, 50.0, true, true, false, false, 0.08, 0.14, 0.26, 20.0),
				"stun": 0.0,
				"reach": 40.0,
				"hyperarmor": false,
				"projectile": false,
				"teleport_behind": true,
				"iframes": 0.2,
				"status": ["bleed", 25.0],
			}
		"smoke_veil":
			return {
				"id": "smoke_veil",
				"name": "Дымовая Завеса",
				"desc": "Скрытность, враги в 110 px теряют цель на 2.5с (можно ударить в спину)",
				"icon": "skill_smoke_veil",
				"vfx": "",
				"cost": 22.0,
				"tint": Color(0.70, 0.70, 0.78, 1.0),
				"type": "buff",
				"smoke": 2.5,
			}
		"iaido":
			return {
				"id": "iaido",
				"name": "Иайдо",
				"desc": "Рывок-разрез сквозь врагов с неуязвимостью, копит Кровотечение",
				"icon": "skill_iaido",
				"vfx": "slash_sword",
				"cost": 22.0,
				"tint": Color(1.0, 0.88, 0.92, 1.0),
				"atk": CombatTypes.AttackData.new("iaido", 36.0, 30.0, 0.100, 50.0, true, false, false, false, 0.22, 0.18, 0.28, 240.0),
				"stun": 0.0,
				"reach": 50.0,
				"hyperarmor": false,
				"projectile": false,
				"iframes": 0.32,
				"aoe_360": true,
				"status": ["bleed", 35.0],
			}
		"blade_wave":
			return {
				"id": "blade_wave",
				"name": "Волна Клинка",
				"desc": "Дальний разрез-снаряд",
				"icon": "skill_blade_wave",
				"vfx": "slash_sword",
				"cost": 18.0,
				"tint": Color(1.0, 0.92, 0.96, 1.0),
				"atk": CombatTypes.AttackData.new("blade_wave", 26.0, 20.0, 0.060, 40.0, false, false, false, false, 0.18, 0.12, 0.24, 10.0),
				"stun": 0.0,
				"reach": 0.0,
				"hyperarmor": false,
				"projectile": true,
			}
		"frost_ring":
			return {
				"id": "frost_ring",
				"name": "Кольцо Инея",
				"desc": "Взрыв льда вокруг себя: копит Обморожение, отталкивает",
				"icon": "skill_frost_ring",
				"vfx": "skill_frost",
				"cost": 22.0,
				"tint": Color(0.60, 0.92, 1.0, 1.0),
				"atk": CombatTypes.AttackData.new("frost_ring", 18.0, 20.0, 0.070, 90.0, true, false, false, false, 0.22, 0.18, 0.28, 0.0),
				"stun": 0.0,
				"reach": 64.0,
				"hyperarmor": true,
				"projectile": false,
				"aoe_360": true,
				"status": ["frost", 60.0],
			}
		"fire_fan":
			return {
				"id": "fire_fan",
				"name": "Огненный Веер",
				"desc": "Три огненных снаряда веером, копят Горение",
				"icon": "skill_fire_fan",
				"vfx": "skill_ember",
				"cost": 24.0,
				"tint": Color(1.0, 0.56, 0.20, 1.0),
				"atk": CombatTypes.AttackData.new("fire_fan", 20.0, 12.0, 0.055, 36.0, false, false, false, false, 0.22, 0.12, 0.26, 10.0),
				"stun": 0.0,
				"reach": 0.0,
				"hyperarmor": false,
				"projectile": true,
				"spread": [-18.0, 0.0, 18.0],
				"status": ["burn", 30.0],
			}
		"soul_nova":
			return {
				"id": "soul_nova",
				"name": "Волна Душ",
				"desc": "Взрыв душ по кругу: проклинает врагов (-10% защиты и яд 10% ОЗ за 60с) и лечит живых стражей на 25%",
				"icon": "skill_soul_nova",
				"vfx": "skill_frost",
				"cost": 22.0,
				"tint": Color(0.46, 0.78, 1.0, 1.0),
				"atk": CombatTypes.AttackData.new("soul_nova", 22.0, 22.0, 0.070, 76.0, true, false, false, false, 0.22, 0.18, 0.28, 0.0),
				"stun": 14.0,
				"reach": 66.0,
				"hyperarmor": true,
				"projectile": false,
				"aoe_360": true,
				"defense_shred": [0.10, 60.0],
				"cursed_poison": [0.10, 60.0],
				"heal_summons_pct": 0.25,
			}
	return {}


# Заряженная форма навыка Души (= Ультимейт). Срабатывает сама, когда Ядро ОК полное:
# навык Q бьёт вдвое сильнее, ярче и с особым усилением; тратит Ядро вместо ОК.
# Навыки Реликвии (E) заряженной формы не имеют.
# Поля: name — имя заряженной формы, desc, и переопределения полей навыка
# (lunge — скорость рывка, spread, aoe_360, reach, status, smoke, oath, iframes, hp_cost...).
const CHARGED: Dictionary = {
	"iron_rush": {"name": "Стальной Таран", "desc": "Длинный рывок, в конце — волна по кругу", "lunge": 250.0, "aoe_360": true, "reach": 78.0},
	"earth_cleave": {"name": "Раскол Земли", "desc": "Удар раскалывает землю по кругу, огромное Оглушение", "aoe_360": true, "reach": 92.0, "stun": 120.0},
	"shield_ram": {"name": "Таран Крепости", "desc": "Рывок щитом сквозь толпу, сбивает всех на пути", "lunge": 260.0, "aoe_360": true, "reach": 70.0},
	"blood_whirl": {"name": "Багровый Смерч", "desc": "Широкий вихрь без цены в ОЗ, сильное Кровотечение", "hp_cost": 0.0, "reach": 90.0},
	"warden_oath": {"name": "Нерушимая Клятва", "desc": "12с: блок без урона и ×2 Потока, при касте отталкивает врагов", "oath": 12.0, "shockwave": true},
	"venom_dagger": {"name": "Ядовитый Веер", "desc": "Пять кинжалов веером", "spread": [-24.0, -12.0, 0.0, 12.0, 24.0]},
	"smoke_veil": {"name": "Пепельная Буря", "desc": "Большое облако на 5с: все враги вокруг теряют цель", "smoke": 5.0, "smoke_radius": 190.0},
	"shadow_step": {"name": "Танец Теней", "desc": "Шаг за спину с неуязвимостью и казнящим ударом", "iframes": 0.45},
	"iaido": {"name": "Тысяча Разрезов", "desc": "Очень длинный рывок-разрез сквозь всех врагов", "lunge": 380.0, "reach": 72.0, "iframes": 0.5},
	"blade_wave": {"name": "Буря Клинков", "desc": "Три волны клинка веером", "spread": [-16.0, 0.0, 16.0]},
	"frost_spike": {"name": "Ледяной Приговор", "desc": "Пять ледяных шипов веером", "spread": [-20.0, -10.0, 0.0, 10.0, 20.0]},
	"ash_spark": {"name": "Огненный Коллапс", "desc": "Восемь искр во все стороны", "spread": [0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]},
	"frost_ring": {"name": "Вечная Зима", "desc": "Огромное кольцо льда, мгновенное Обморожение", "reach": 120.0},
	"fire_fan": {"name": "Огненная Стена", "desc": "Семь снарядов широким веером", "spread": [-36.0, -24.0, -12.0, 0.0, 12.0, 24.0, 36.0]},
	"soul_nova": {"name": "Гнев Павших", "desc": "Огромная волна душ, полностью лечит живых стражей и возвращает +1 заряд призыва", "reach": 112.0, "heal_summons_pct": 1.0, "refund_summon_charges": 1},
}


static func has_charged(id: String) -> bool:
	return CHARGED.has(id)


## Заряженная форма: урон, Стойка и статус ×2, ярче цвет, плюс переопределения из CHARGED.
static func get_charged(id: String) -> Dictionary:
	var base := get_skill(id)
	if base.is_empty() or not CHARGED.has(id):
		return base
	var ch: Dictionary = CHARGED[id]
	var sk := base.duplicate(true)
	sk["charged"] = true
	sk["base_name"] = str(base.get("name", ""))
	sk["tint"] = (base.get("tint", Color.WHITE) as Color).lerp(Color.WHITE, 0.35)
	sk["stun"] = float(base.get("stun", 0.0)) * 2.0
	if base.has("status"):
		var st: Array = base["status"]
		sk["status"] = [str(st[0]), float(st[1]) * 2.0]
	if base.has("atk"):
		var a: CombatTypes.AttackData = base["atk"]
		sk["atk"] = CombatTypes.AttackData.new(a.name + "_charged", a.damage * 2.0, a.posture_damage * 2.0, a.hit_stop + 0.03, a.knockback * 1.5, true, a.is_backstab, a.is_plunge, a.is_riposte, a.windup_time, a.active_time, a.recovery_time, float(ch.get("lunge", a.lunge_speed)))
	for k in ch.keys():
		if k != "lunge":
			sk[k] = ch[k]
	sk["hyperarmor"] = true
	return sk


static func get_skills(ids: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in ids:
		var sk := get_skill(str(id))
		if not sk.is_empty():
			out.append(sk)
	return out
