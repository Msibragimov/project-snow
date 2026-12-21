class_name ClassLoadouts2D
extends RefCounted

# Комплект каждого из 6 Стилей (3 Души × 2): оружие на клавиши 1/2 (навыки — в SkillTrees2D),
# цвет-плейсхолдер героя (пока спрайт общий) и короткое описание для меню класса (C).
# Защитные цифры живут в DefenseProfiles2D; здесь только «что в руках».

const SOULS: Array[Dictionary] = [
	{"id": "warrior", "name": "Душа Воина", "tint": Color(0.96, 0.72, 0.42, 1.0), "styles": ["knight", "berserker"]},
	{"id": "assassin", "name": "Душа Убийцы", "tint": Color(0.70, 0.62, 0.96, 1.0), "styles": ["shadow", "samurai"]},
	{"id": "mage", "name": "Душа Мага", "tint": Color(0.56, 0.84, 1.0, 1.0), "styles": ["sorcerer", "pyromancer"]},
]

const STYLES: Dictionary = {
	"knight": {
		"soul": "warrior",
		"tagline": "Щит и тайминг. Крепкий блок, полное парирование.",
		"hero_tint": Color(1.0, 1.0, 1.0, 1.0),
		"weapons": ["north_sword", "warden_mace"],
	},
	"berserker": {
		"soul": "warrior",
		"tagline": "Гиперброня и ярость. Чем меньше ОЗ, тем страшнее.",
		"hero_tint": Color(1.12, 0.86, 0.80, 1.0),
		"weapons": ["ash_greataxe", "twin_cleavers"],
	},
	"shadow": {
		"soul": "assassin",
		"tagline": "Три переката, идеальный уворот, удары в спину.",
		"hero_tint": Color(0.80, 0.78, 1.0, 1.0),
		"weapons": ["twin_daggers", "viper_sickle"],
	},
	"samurai": {
		"soul": "assassin",
		"tagline": "И парирование, и уворот — но оба слабее. Задержанные удары.",
		"hero_tint": Color(1.06, 0.90, 0.96, 1.0),
		"weapons": ["katana", "naginata"],
	},
	"sorcerer": {
		"soul": "mage",
		"tagline": "Лёд на дистанции: замедляет и ломает Стойку.",
		"hero_tint": Color(0.82, 0.96, 1.12, 1.0),
		"weapons": ["frost_staff", "rune_blade"],
	},
	"pyromancer": {
		"soul": "mage",
		"tagline": "Огонь вблизи и веером. Горение по площади.",
		"hero_tint": Color(1.14, 0.90, 0.74, 1.0),
		"weapons": ["cinder_gauntlet", "ember_staff"],
	},
}


# Реликвии (E): у каждой Души своя. Надетая Реликвия открывает в древе этой Души
# часть обычных навыков (узлы relic = true), без заряженной формы и без пассивов. Надеть можно только
# Реликвию чужой Души — так любой класс берёт базовые приёмы другого, не меняя свой.
const RELICS: Dictionary = {
	"warrior": {"name": "Реликвия Воина", "tint": Color(0.96, 0.72, 0.42, 1.0)},
	"assassin": {"name": "Реликвия Убийцы", "tint": Color(0.70, 0.62, 0.96, 1.0)},
	"mage": {"name": "Реликвия Мага", "tint": Color(0.56, 0.84, 1.0, 1.0)},
}


static func get_relic(soul_id: String) -> Dictionary:
	return RELICS.get(soul_id, {})


static func get_style_soul(style_id: String) -> String:
	return str(get_style(style_id).get("soul", "warrior"))


static func get_style(style_id: String) -> Dictionary:
	if STYLES.has(style_id):
		return STYLES[style_id]
	return STYLES[DefenseProfiles2D.DEFAULT_STYLE]


static func get_soul(soul_id: String) -> Dictionary:
	for s in SOULS:
		if str(s.get("id", "")) == soul_id:
			return s
	return SOULS[0]


static func get_weapon_ids(style_id: String) -> Array[String]:
	var out: Array[String] = []
	for wid in get_style(style_id).get("weapons", []):
		if WeaponDb2D.has_weapon(str(wid)):
			out.append(str(wid))
	if out.is_empty():
		out.append("north_sword")
	return out


## Названия навыков, которые даёт Реликвия (узлы relic = true).
static func get_relic_skill_names(soul_id: String) -> Array[String]:
	var out: Array[String] = []
	for n in SkillTrees2D.get_nodes(soul_id):
		if SkillTrees2D.is_relic_node(n):
			out.append(str(n.get("name", "")))
	return out


## Активные навыки древа, доступные Стилю (для меню класса).
static func get_style_skill_names(style_id: String) -> Array[String]:
	var out: Array[String] = []
	var soul := get_style_soul(style_id)
	for n in SkillTrees2D.get_nodes(soul):
		var st := str(n.get("style", ""))
		if str(n.get("kind", "")) == "active" and (st == "" or st == style_id):
			out.append(str(n.get("name", "")))
	return out
