class_name WeaponDb2D
extends RefCounted


class WeaponDef:
	var id: String = "north_sword"
	var display_name: String = "Северный Меч"
	var short_tag: String = "МЕЧ"
	var passive_name: String = "Закалённая Сталь"
	var passive_desc: String = "Парирование: +22 стамины и +40% урона Стойке"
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
	w.display_name = "Северный Меч"
	w.short_tag = "МЕЧ"
	w.passive_name = "Закалённая Сталь"
	w.passive_desc = "Парирование: +22 стам. и след. удар +40% по Стойке"
	w.sprite_tag = "north_sword"
	w.has_offhand_shield = true
	w.offhand_tag = "north_shield"
	w.slash_tag = "slash_sword"
	w.slash_tint = Color(0.86, 0.95, 1.0, 1.0)
	w.reach_px = 42.0

	w.combo_attacks = [
		CombatTypes.AttackData.new("sword_1", 16.0, 18.0, 0.042, 34.0, false, false, false, false, 0.14, 0.12, 0.18, 42.0),
		CombatTypes.AttackData.new("sword_2", 18.0, 20.0, 0.046, 38.0, false, false, false, false, 0.13, 0.12, 0.19, 48.0),
		CombatTypes.AttackData.new("sword_3", 26.0, 30.0, 0.068, 56.0, false, false, false, false, 0.18, 0.14, 0.28, 62.0),
	]
	w.combo_stamina = [12.0, 12.0, 16.0]
	w.heavy_attack = CombatTypes.AttackData.new("sword_heavy", 32.0, 40.0, 0.075, 68.0, true, false, false, false, 0.25, 0.15, 0.30, 74.0)
	w.dash_attack = CombatTypes.AttackData.new("sword_dash", 24.0, 26.0, 0.055, 52.0, false, false, false, false, 0.15, 0.14, 0.24, 110.0)
	w.guard_counter = CombatTypes.AttackData.new("sword_counter", 30.0, 44.0, 0.082, 66.0, true, false, false, false, 0.13, 0.15, 0.25, 68.0)

	w.parry_stamina_gain = 22.0
	w.parry_empower_posture_mult = 1.40
	w.stun_buildup_light = 0.0
	w.stun_buildup_heavy = 15.0
	return w


static func _make_ash_greataxe() -> WeaponDef:
	var w := WeaponDef.new()
	w.id = "ash_greataxe"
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
		CombatTypes.AttackData.new("axe_1", 26.0, 32.0, 0.068, 52.0, false, false, false, false, 0.26, 0.15, 0.26, 48.0),
		CombatTypes.AttackData.new("axe_2", 34.0, 44.0, 0.088, 76.0, true, false, false, false, 0.28, 0.16, 0.34, 62.0),
	]
	w.combo_stamina = [20.0, 24.0]
	w.heavy_attack = CombatTypes.AttackData.new("axe_heavy", 46.0, 62.0, 0.105, 92.0, true, false, false, false, 0.36, 0.18, 0.38, 72.0)
	w.dash_attack = CombatTypes.AttackData.new("axe_dash", 32.0, 40.0, 0.075, 68.0, true, false, false, false, 0.22, 0.16, 0.30, 118.0)
	w.guard_counter = CombatTypes.AttackData.new("axe_counter", 42.0, 58.0, 0.095, 84.0, true, false, false, false, 0.20, 0.16, 0.32, 64.0)

	w.heavy_stamina = 30.0
	w.dash_stamina = 24.0
	w.guard_counter_stamina = 24.0
	w.stun_buildup_light = 22.0
	w.stun_buildup_heavy = 58.0
	w.hyperarmor_on_heavy = true
	w.hyperarmor_on_finisher = true
	return w
