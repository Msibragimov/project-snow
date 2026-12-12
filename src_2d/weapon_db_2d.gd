class_name WeaponDb2D
extends RefCounted

# Architecture registry for all 3 Main Souls (used by Warrior in current 2D MVP
# and ready for Assassin / Mage soul switching in upcoming vertical slice milestones).
const SOUL_COUNTER_ARCHETYPES: Dictionary = {
	"warrior": {
		"display_name": "Душа Воина",
		"dodge_counter_role": "Рывок-перехват с пробитием Стойки и гипербронёй",
		"parry_counter_role": "Сокрушительный ответный удар по Стойке",
		"base_ultimate_id": "ult_steel_sunder",
		"base_ultimate_name": "Раскол Стали",
	},
	"assassin": {
		"display_name": "Душа Убийцы",
		"dodge_counter_role": "Теневой выпад за спину с накоплением Кровотечения/Яда",
		"parry_counter_role": "Перехват выпада (Микири) с мгновенным проколом Стойки",
		"base_ultimate_id": "ult_phantom_sever",
		"base_ultimate_name": "Призрачный Разрез",
	},
	"mage": {
		"display_name": "Душа Мага",
		"dodge_counter_role": "Рунный импульс-отскок со стихийной вспышкой",
		"parry_counter_role": "Зеркальный отбой с возвратом энергии в Стойку врага",
		"base_ultimate_id": "ult_astral_collapse",
		"base_ultimate_name": "Астральный Коллапс",
	},
}


class WeaponDef:
	var id: String = "north_sword"
	var soul_id: String = "warrior"
	var display_name: String = "Северный Меч"
	var short_tag: String = "МЕЧ"
	var passive_name: String = "Закалённая Сталь"
	var passive_desc: String = "Парирование: +22 стамины и +30% урона Стойке"
	var sprite_tag: String = "north_sword"
	var has_offhand_shield: bool = true
	var offhand_tag: String = "north_shield"
	var slash_tag: String = "slash_sword"
	var slash_tint: Color = Color(0.85, 0.94, 1.0, 1.0)
	var reach_px: float = 42.0
	var combo_attacks: Array[CombatTypes.AttackData] = []
	var heavy_attack: CombatTypes.AttackData
	var dash_attack: CombatTypes.AttackData
	var guard_counter: CombatTypes.AttackData
	var dodge_counter: CombatTypes.AttackData
	var parry_counter: CombatTypes.AttackData
	var dodge_counter_name: String = "Стремительный Перехват"
	var parry_counter_name: String = "Железный Ответ"
	var counter_reach_px: float = 56.0
	var counter_stamina: float = 0.0
	var counter_focus_gain: float = 16.0
	var counter_stun: float = 24.0
	var counter_tint: Color = Color(0.75, 0.95, 1.0, 1.0)
	var combo_stamina: Array[float] = []
	var heavy_stamina: float = 22.0
	var dash_stamina: float = 16.0
	var guard_counter_stamina: float = 16.0
	var parry_stamina_gain: float = 0.0
	var parry_empower_posture_mult: float = 1.0
	var stun_buildup_light: float = 0.0
	var stun_buildup_heavy: float = 0.0
	var hyperarmor_on_heavy: bool = false
	var hyperarmor_on_finisher: bool = false


static func get_weapon(id: String) -> WeaponDef:
	if id == "ash_greataxe":
		return _make_ash_greataxe()
	return _make_north_sword()


static func _make_north_sword() -> WeaponDef:
	var w := WeaponDef.new()
	w.id = "north_sword"
	w.soul_id = "warrior"
	w.display_name = "Северный Меч"
	w.short_tag = "МЕЧ"
	w.passive_name = "Закалённая Сталь"
	w.passive_desc = "Парирование: +22 стам. и след. удар +30% по Стойке"
	w.sprite_tag = "north_sword"
	w.has_offhand_shield = true
	w.offhand_tag = "north_shield"
	w.slash_tag = "slash_sword"
	w.slash_tint = Color(0.86, 0.95, 1.0, 1.0)
	w.reach_px = 42.0

	# Targeted Sekiro posture rebalance: light spam deals ~42% less posture;
	# heavies, parries, and counters remain the primary posture-breakers.
	w.combo_attacks = [
		CombatTypes.AttackData.new("sword_1", 16.0, 10.0, 0.042, 34.0, false, false, false, false, 0.14, 0.12, 0.18, 42.0),
		CombatTypes.AttackData.new("sword_2", 18.0, 12.0, 0.046, 38.0, false, false, false, false, 0.13, 0.12, 0.19, 48.0),
		CombatTypes.AttackData.new("sword_3", 26.0, 18.0, 0.068, 56.0, false, false, false, false, 0.18, 0.14, 0.28, 62.0),
	]
	w.combo_stamina = [12.0, 12.0, 16.0]
	w.heavy_attack = CombatTypes.AttackData.new("sword_heavy", 32.0, 32.0, 0.075, 68.0, true, false, false, false, 0.25, 0.15, 0.30, 74.0)
	w.dash_attack = CombatTypes.AttackData.new("sword_dash", 24.0, 16.0, 0.055, 52.0, false, false, false, false, 0.15, 0.14, 0.24, 110.0)
	w.guard_counter = CombatTypes.AttackData.new("sword_guard_counter", 26.0, 26.0, 0.070, 62.0, true, false, false, false, 0.14, 0.15, 0.25, 68.0)

	# Class/Weapon Counters (NieR-style dodge intercept & Sekiro-style parry riposte-slash)
	w.dodge_counter_name = "Стремительный Перехват"
	w.parry_counter_name = "Железный Ответ"
	w.dodge_counter = CombatTypes.AttackData.new("sword_dodge_counter", 28.0, 34.0, 0.088, 66.0, true, false, false, false, 0.08, 0.14, 0.20, 185.0)
	w.parry_counter = CombatTypes.AttackData.new("sword_parry_counter", 32.0, 42.0, 0.098, 72.0, true, false, false, false, 0.09, 0.14, 0.22, 132.0)
	w.counter_reach_px = 56.0
	w.counter_stamina = 0.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 24.0
	w.counter_tint = Color(0.70, 0.96, 1.0, 1.0)

	w.parry_stamina_gain = 22.0
	w.parry_empower_posture_mult = 1.30
	w.stun_buildup_light = 0.0
	w.stun_buildup_heavy = 15.0
	return w


static func _make_ash_greataxe() -> WeaponDef:
	var w := WeaponDef.new()
	w.id = "ash_greataxe"
	w.soul_id = "warrior"
	w.display_name = "Секира Пепла"
	w.short_tag = "СЕКИРА"
	w.passive_name = "Сокрушитель Пепла"
	w.passive_desc = "2-й удар и тяжёлый: Гиперброня + накопление Оглушения"
	w.sprite_tag = "ash_greataxe"
	w.has_offhand_shield = false
	w.offhand_tag = ""
	w.slash_tag = "slash_axe"
	w.slash_tint = Color(1.0, 0.72, 0.44, 1.0)
	w.reach_px = 52.0

	w.combo_attacks = [
		CombatTypes.AttackData.new("axe_1", 26.0, 18.0, 0.068, 52.0, false, false, false, false, 0.26, 0.15, 0.26, 48.0),
		CombatTypes.AttackData.new("axe_2", 34.0, 25.0, 0.088, 76.0, true, false, false, false, 0.28, 0.16, 0.34, 62.0),
	]
	w.combo_stamina = [20.0, 24.0]
	w.heavy_attack = CombatTypes.AttackData.new("axe_heavy", 46.0, 44.0, 0.105, 92.0, true, false, false, false, 0.36, 0.18, 0.38, 72.0)
	w.dash_attack = CombatTypes.AttackData.new("axe_dash", 32.0, 24.0, 0.075, 68.0, true, false, false, false, 0.22, 0.16, 0.30, 118.0)
	w.guard_counter = CombatTypes.AttackData.new("axe_guard_counter", 38.0, 34.0, 0.085, 80.0, true, false, false, false, 0.20, 0.16, 0.30, 64.0)

	# Heavy Greataxe Counters (sweeping hyperarmor cleave & crushing steel breaker)
	w.dodge_counter_name = "Вихревой Отпор"
	w.parry_counter_name = "Сокрушение Стали"
	w.dodge_counter = CombatTypes.AttackData.new("axe_dodge_counter", 40.0, 44.0, 0.102, 86.0, true, false, false, false, 0.12, 0.16, 0.25, 168.0)
	w.parry_counter = CombatTypes.AttackData.new("axe_parry_counter", 46.0, 52.0, 0.112, 96.0, true, false, false, false, 0.13, 0.16, 0.27, 130.0)
	w.counter_reach_px = 64.0
	w.counter_stamina = 0.0
	w.counter_focus_gain = 18.0
	w.counter_stun = 52.0
	w.counter_tint = Color(1.0, 0.78, 0.36, 1.0)

	w.heavy_stamina = 30.0
	w.dash_stamina = 24.0
	w.guard_counter_stamina = 24.0
	w.stun_buildup_light = 22.0
	w.stun_buildup_heavy = 58.0
	w.hyperarmor_on_heavy = true
	w.hyperarmor_on_finisher = true
	return w
