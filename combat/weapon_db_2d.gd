class_name WeaponDb2D
extends RefCounted
## Все оружия: удары серии, тяжёлый, контратаки, статусы, зоны поражения.



class WeaponDef:
	var id: String = "north_sword"
	var soul_id: String = "warrior"
	var display_name: String = "Северный Меч"
	var short_tag: String = "МЕЧ"
	var passive_name: String = "Закалённая Сталь"
	var passive_desc: String = "Дефлект: возврат Рывка, +32 ОК и +30% Стойке след. удару"
	var sprite_tag: String = "north_sword"
	# Иконка в ui_icons (плейсхолдер, пока тред графики не нарисовал свою).
	var icon_tag: String = "weapon_north_sword"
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
	var counter_focus_gain: float = 16.0
	var counter_stun: float = 24.0
	var counter_tint: Color = Color(0.75, 0.95, 1.0, 1.0)
	var parry_bonus_focus: float = 0.0
	var parry_empower_posture_mult: float = 1.0
	var stun_buildup_light: float = 0.0
	var stun_buildup_heavy: float = 0.0
	var hyperarmor_on_heavy: bool = false
	var hyperarmor_on_finisher: bool = false
	# --- Механики оружия (2026-12-19, 2 оружия на Стиль) ---
	# Статус, который копят удары: обычные — status_light, тяжёлые и контратаки — status_heavy.
	var status_id: String = ""
	var status_light: float = 0.0
	var status_heavy: float = 0.0
	# Посохи: серия и тяжёлый удар — снаряды (без ближнего удара).
	var ranged: bool = false
	var projectile_tag: String = ""
	var projectile_tint: Color = Color.WHITE
	# Тесаки Берсерка: урон × (1 + bonus × доля потерянных ОЗ).
	var low_hp_damage_bonus: float = 0.0
	# Множитель контратак оружия (сверх профиля защиты). Катана > 1.
	var counter_mult: float = 1.0
	# Удар в спину / казнь сильнее (Кинжалы).
	var backstab_mult: float = 1.0
	# Рунный Клинок: последний удар серии — рунный взрыв по кругу.
	var finisher_aoe: bool = false
	# Посох Маленькой Души: при применении поднимает до N союзных солдат из земли.
	var summon_count: int = 0
	# Проклятый Серп: снижает защиту цели (входящий урон × (1 + pct)) и вешает долгое отравление (% max HP за duration).
	var defense_shred_pct: float = 0.0
	var defense_shred_duration: float = 0.0
	var slow_poison_max_hp_pct: float = 0.0
	var slow_poison_duration: float = 0.0


const WEAPON_IDS: Array[String] = [
	"north_sword", "warden_mace",
	"ash_greataxe", "twin_cleavers",
	"twin_daggers", "viper_sickle",
	"katana", "naginata",
	"frost_staff", "rune_blade",
	"cinder_gauntlet", "ember_staff",
	"small_soul_staff", "cursed_sickle",
]

# Пока у оружия нет своего спрайта в weapons.json, SpriteRig2D рисует плейсхолдер.
# Тред графики добавит теги с этими id — и замена пропадёт сама.
const SPRITE_PLACEHOLDERS: Dictionary = {
	"warden_mace": "footman_sword",
	"twin_cleavers": "footman_sword",
	"twin_daggers": "stalker_dagger",
	"viper_sickle": "stalker_dagger",
	"katana": "north_sword",
	"naginata": "enemy_greataxe",
	"frost_staff": "crossbow",
	"rune_blade": "north_sword",
	"cinder_gauntlet": "stalker_dagger",
	"ember_staff": "crossbow",
	"small_soul_staff": "crossbow",
	"cursed_sickle": "stalker_dagger",
	"warden_shield": "north_shield",
}


static func has_weapon(id: String) -> bool:
	return WEAPON_IDS.has(id)


static func get_weapon(id: String) -> WeaponDef:
	match id:
		"ash_greataxe":
			return _make_ash_greataxe()
		"warden_mace":
			return _make_warden_mace()
		"twin_cleavers":
			return _make_twin_cleavers()
		"twin_daggers":
			return _make_twin_daggers()
		"viper_sickle":
			return _make_viper_sickle()
		"katana":
			return _make_katana()
		"naginata":
			return _make_naginata()
		"frost_staff":
			return _make_frost_staff()
		"rune_blade":
			return _make_rune_blade()
		"cinder_gauntlet":
			return _make_cinder_gauntlet()
		"ember_staff":
			return _make_ember_staff()
		"small_soul_staff":
			return _make_small_soul_staff()
		"cursed_sickle":
			return _make_cursed_sickle()
	return _make_north_sword()


static func _atk(n: String, dmg: float, pos: float, hs: float, kb: float, heavy: bool, wu: float, act: float, rec: float, lunge: float) -> CombatTypes.AttackData:
	return CombatTypes.AttackData.new(n, dmg, pos, hs, kb, heavy, false, false, false, wu, act, rec, lunge)


static func _base(id: String, soul: String, name: String, tag: String, passive: String, desc: String) -> WeaponDef:
	var w := WeaponDef.new()
	w.id = id
	w.soul_id = soul
	w.display_name = name
	w.short_tag = tag
	w.passive_name = passive
	w.passive_desc = desc
	w.sprite_tag = id
	w.icon_tag = "weapon_" + id
	w.has_offhand_shield = false
	w.offhand_tag = ""
	return w


# ---------- Рыцарь ----------
static func _make_warden_mace() -> WeaponDef:
	var w := _base("warden_mace", "warrior", "Булава Стража", "БУЛАВА", "Дробящий удар",
		"2-й и 3-й удары тяжёлые: пробивают блок врага (Стойка ×1.45), копят Оглушение")
	w.has_offhand_shield = true
	w.offhand_tag = "warden_shield"
	w.slash_tag = "slash_axe"
	w.slash_tint = Color(0.92, 0.88, 0.74, 1.0)
	w.reach_px = 40.0
	w.combo_attacks = [
		_atk("mace_1", 18.0, 14.0, 0.055, 44.0, false, 0.18, 0.13, 0.22, 40.0),
		_atk("mace_2", 22.0, 22.0, 0.070, 58.0, true, 0.22, 0.14, 0.26, 46.0),
		_atk("mace_3", 30.0, 30.0, 0.090, 74.0, true, 0.26, 0.15, 0.32, 56.0),
	]
	w.heavy_attack = _atk("mace_heavy", 36.0, 40.0, 0.095, 86.0, true, 0.30, 0.16, 0.34, 66.0)
	w.dash_attack = _atk("mace_dash", 26.0, 22.0, 0.070, 60.0, true, 0.18, 0.14, 0.26, 104.0)
	w.guard_counter = _atk("mace_guard_counter", 28.0, 32.0, 0.080, 70.0, true, 0.15, 0.15, 0.26, 62.0)
	w.dodge_counter_name = "Удар Стража"
	w.parry_counter_name = "Колокол"
	w.dodge_counter = _atk("mace_dodge_counter", 30.0, 38.0, 0.090, 72.0, true, 0.09, 0.14, 0.22, 170.0)
	w.parry_counter = _atk("mace_parry_counter", 34.0, 48.0, 0.105, 80.0, true, 0.10, 0.15, 0.24, 120.0)
	w.counter_reach_px = 54.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 40.0
	w.counter_tint = Color(1.0, 0.92, 0.66, 1.0)
	w.parry_bonus_focus = 4.0
	w.stun_buildup_light = 12.0
	w.stun_buildup_heavy = 34.0
	return w


# ---------- Берсерк ----------
static func _make_twin_cleavers() -> WeaponDef:
	var w := _base("twin_cleavers", "warrior", "Парные Тесаки", "ТЕСАКИ", "Жажда Крови",
		"Быстрая серия, копит Кровотечение. Чем меньше ОЗ, тем больше урон (до +60%)")
	w.slash_tag = "slash_axe"
	w.slash_tint = Color(1.0, 0.56, 0.50, 1.0)
	w.reach_px = 38.0
	w.combo_attacks = [
		_atk("cleaver_1", 12.0, 8.0, 0.040, 30.0, false, 0.11, 0.11, 0.15, 46.0),
		_atk("cleaver_2", 12.0, 8.0, 0.040, 30.0, false, 0.10, 0.11, 0.15, 46.0),
		_atk("cleaver_3", 14.0, 10.0, 0.045, 36.0, false, 0.10, 0.11, 0.17, 50.0),
		_atk("cleaver_4", 22.0, 18.0, 0.070, 58.0, true, 0.16, 0.13, 0.28, 62.0),
	]
	w.heavy_attack = _atk("cleaver_heavy", 34.0, 30.0, 0.085, 74.0, true, 0.26, 0.15, 0.32, 70.0)
	w.dash_attack = _atk("cleaver_dash", 24.0, 16.0, 0.060, 54.0, false, 0.14, 0.14, 0.24, 122.0)
	w.guard_counter = _atk("cleaver_guard_counter", 26.0, 24.0, 0.070, 60.0, true, 0.13, 0.15, 0.24, 66.0)
	w.dodge_counter_name = "Кровавый Перехват"
	w.parry_counter_name = "Разделка"
	w.dodge_counter = _atk("cleaver_dodge_counter", 28.0, 30.0, 0.085, 64.0, true, 0.08, 0.14, 0.20, 186.0)
	w.parry_counter = _atk("cleaver_parry_counter", 34.0, 38.0, 0.095, 70.0, true, 0.09, 0.14, 0.22, 134.0)
	w.counter_reach_px = 54.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 18.0
	w.counter_tint = Color(1.0, 0.46, 0.40, 1.0)
	w.status_id = "bleed"
	w.status_light = 12.0
	w.status_heavy = 30.0
	w.low_hp_damage_bonus = 0.6
	w.hyperarmor_on_finisher = true
	return w


# ---------- Тень ----------
static func _make_twin_daggers() -> WeaponDef:
	var w := _base("twin_daggers", "assassin", "Парные Кинжалы", "КИНЖАЛЫ", "Под рёбра",
		"Очень быстрая серия, копит Кровотечение. Удар в спину и казнь ×1.5")
	w.slash_tag = "slash_sword"
	w.slash_tint = Color(0.86, 0.80, 1.0, 1.0)
	w.reach_px = 34.0
	w.combo_attacks = [
		_atk("dagger_1", 10.0, 6.0, 0.035, 24.0, false, 0.09, 0.10, 0.13, 52.0),
		_atk("dagger_2", 10.0, 6.0, 0.035, 24.0, false, 0.08, 0.10, 0.13, 52.0),
		_atk("dagger_3", 11.0, 7.0, 0.035, 26.0, false, 0.08, 0.10, 0.13, 54.0),
		_atk("dagger_4", 18.0, 12.0, 0.060, 44.0, false, 0.12, 0.12, 0.22, 70.0),
	]
	w.heavy_attack = _atk("dagger_heavy", 26.0, 18.0, 0.070, 50.0, true, 0.20, 0.14, 0.26, 130.0)
	w.dash_attack = _atk("dagger_dash", 20.0, 12.0, 0.055, 40.0, false, 0.10, 0.13, 0.20, 150.0)
	w.guard_counter = _atk("dagger_guard_counter", 18.0, 14.0, 0.055, 40.0, false, 0.10, 0.12, 0.20, 70.0)
	w.dodge_counter_name = "Теневой Выпад"
	w.parry_counter_name = "Укол"
	w.dodge_counter = _atk("dagger_dodge_counter", 30.0, 30.0, 0.085, 58.0, true, 0.06, 0.13, 0.18, 200.0)
	w.parry_counter = _atk("dagger_parry_counter", 24.0, 26.0, 0.080, 50.0, true, 0.07, 0.13, 0.20, 140.0)
	w.counter_reach_px = 52.0
	w.counter_focus_gain = 18.0
	w.counter_stun = 10.0
	w.counter_tint = Color(0.76, 0.66, 1.0, 1.0)
	w.status_id = "bleed"
	w.status_light = 10.0
	w.status_heavy = 26.0
	w.backstab_mult = 1.5
	return w


static func _make_viper_sickle() -> WeaponDef:
	var w := _base("viper_sickle", "assassin", "Серп Гадюки", "СЕРП", "Ядовитое жало",
		"Длинная досягаемость, копит Яд. Тяжёлый — подсечка-выпад")
	w.slash_tag = "slash_sword"
	w.slash_tint = Color(0.62, 0.94, 0.48, 1.0)
	w.reach_px = 50.0
	w.combo_attacks = [
		_atk("sickle_1", 14.0, 8.0, 0.040, 30.0, false, 0.13, 0.12, 0.17, 44.0),
		_atk("sickle_2", 15.0, 9.0, 0.040, 32.0, false, 0.12, 0.12, 0.17, 46.0),
		_atk("sickle_3", 22.0, 14.0, 0.060, 46.0, false, 0.16, 0.13, 0.24, 58.0),
	]
	w.heavy_attack = _atk("sickle_heavy", 28.0, 22.0, 0.075, 56.0, true, 0.22, 0.15, 0.28, 120.0)
	w.dash_attack = _atk("sickle_dash", 22.0, 14.0, 0.055, 44.0, false, 0.12, 0.14, 0.22, 140.0)
	w.guard_counter = _atk("sickle_guard_counter", 20.0, 16.0, 0.060, 44.0, false, 0.11, 0.13, 0.22, 64.0)
	w.dodge_counter_name = "Бросок Гадюки"
	w.parry_counter_name = "Жало"
	w.dodge_counter = _atk("sickle_dodge_counter", 28.0, 26.0, 0.080, 56.0, true, 0.07, 0.14, 0.20, 190.0)
	w.parry_counter = _atk("sickle_parry_counter", 24.0, 24.0, 0.080, 50.0, true, 0.08, 0.14, 0.20, 130.0)
	w.counter_reach_px = 60.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 8.0
	w.counter_tint = Color(0.60, 1.0, 0.50, 1.0)
	w.status_id = "poison"
	w.status_light = 14.0
	w.status_heavy = 34.0
	return w


# ---------- Самурай ----------
static func _make_katana() -> WeaponDef:
	var w := _base("katana", "assassin", "Катана", "КАТАНА", "Путь Клинка",
		"Тяжёлый удар копит Кровотечение. Контратаки ×1.25")
	w.slash_tag = "slash_sword"
	w.slash_tint = Color(1.0, 0.90, 0.94, 1.0)
	w.reach_px = 44.0
	w.combo_attacks = [
		_atk("katana_1", 16.0, 10.0, 0.045, 34.0, false, 0.13, 0.12, 0.17, 46.0),
		_atk("katana_2", 17.0, 11.0, 0.045, 36.0, false, 0.12, 0.12, 0.18, 48.0),
		_atk("katana_3", 24.0, 16.0, 0.065, 52.0, false, 0.20, 0.13, 0.26, 64.0),
	]
	# Задержанный тяжёлый: длинный замах — сбивает ритм врагов, привыкших парировать.
	w.heavy_attack = _atk("katana_heavy", 36.0, 30.0, 0.090, 66.0, true, 0.34, 0.14, 0.28, 96.0)
	w.dash_attack = _atk("katana_dash", 24.0, 16.0, 0.060, 50.0, false, 0.12, 0.14, 0.22, 140.0)
	w.guard_counter = _atk("katana_guard_counter", 24.0, 22.0, 0.065, 56.0, true, 0.12, 0.14, 0.22, 66.0)
	w.dodge_counter_name = "Ветер за Спиной"
	w.parry_counter_name = "Ответ Клинка"
	w.dodge_counter = _atk("katana_dodge_counter", 30.0, 32.0, 0.090, 62.0, true, 0.07, 0.14, 0.20, 190.0)
	w.parry_counter = _atk("katana_parry_counter", 32.0, 38.0, 0.095, 66.0, true, 0.08, 0.14, 0.22, 136.0)
	w.counter_reach_px = 58.0
	w.counter_focus_gain = 18.0
	w.counter_stun = 16.0
	w.counter_tint = Color(1.0, 0.80, 0.90, 1.0)
	w.status_id = "bleed"
	w.status_light = 0.0
	w.status_heavy = 40.0
	w.counter_mult = 1.25
	return w


static func _make_naginata() -> WeaponDef:
	var w := _base("naginata", "assassin", "Нагината", "НАГИНАТА", "Длинная Тень",
		"Самая длинная досягаемость. Выпад с рывка и тяжёлый пробивают блок")
	w.slash_tag = "slash_axe"
	w.slash_tint = Color(0.96, 0.86, 0.76, 1.0)
	w.reach_px = 60.0
	w.combo_attacks = [
		_atk("naginata_1", 15.0, 10.0, 0.045, 38.0, false, 0.16, 0.13, 0.20, 40.0),
		_atk("naginata_2", 18.0, 13.0, 0.050, 42.0, false, 0.16, 0.13, 0.22, 44.0),
		_atk("naginata_3", 26.0, 20.0, 0.070, 60.0, false, 0.22, 0.14, 0.30, 52.0),
	]
	w.heavy_attack = _atk("naginata_heavy", 32.0, 32.0, 0.085, 74.0, true, 0.28, 0.15, 0.32, 70.0)
	w.dash_attack = _atk("naginata_dash", 26.0, 26.0, 0.075, 64.0, true, 0.14, 0.15, 0.26, 150.0)
	w.guard_counter = _atk("naginata_guard_counter", 24.0, 24.0, 0.070, 58.0, true, 0.14, 0.14, 0.24, 60.0)
	w.dodge_counter_name = "Вихрь Древка"
	w.parry_counter_name = "Отвод Древком"
	w.dodge_counter = _atk("naginata_dodge_counter", 28.0, 32.0, 0.085, 66.0, true, 0.08, 0.15, 0.22, 170.0)
	w.parry_counter = _atk("naginata_parry_counter", 30.0, 36.0, 0.090, 70.0, true, 0.09, 0.15, 0.24, 120.0)
	w.counter_reach_px = 70.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 14.0
	w.counter_tint = Color(1.0, 0.86, 0.66, 1.0)
	w.stun_buildup_heavy = 14.0
	return w


# ---------- Чародей ----------
static func _make_frost_staff() -> WeaponDef:
	var w := _base("frost_staff", "mage", "Посох Инея", "ПОСОХ", "Ледяные болты",
		"ЛКМ — ледяные болты, тяжёлый — тяжёлый болт. Копят Обморожение (замедление, Стойка ×1.3)")
	w.slash_tag = "skill_frost"
	w.slash_tint = Color(0.62, 0.90, 1.0, 1.0)
	w.reach_px = 40.0
	w.ranged = true
	w.projectile_tag = "skill_frost"
	w.projectile_tint = Color(0.58, 0.90, 1.0, 1.0)
	w.combo_attacks = [
		_atk("frost_bolt_1", 12.0, 8.0, 0.035, 20.0, false, 0.16, 0.08, 0.20, 0.0),
		_atk("frost_bolt_2", 12.0, 8.0, 0.035, 20.0, false, 0.14, 0.08, 0.20, 0.0),
		_atk("frost_bolt_3", 16.0, 12.0, 0.045, 26.0, false, 0.18, 0.08, 0.26, 0.0),
	]
	w.heavy_attack = _atk("frost_bolt_heavy", 26.0, 24.0, 0.070, 40.0, true, 0.30, 0.10, 0.30, 0.0)
	w.dash_attack = _atk("staff_dash", 16.0, 12.0, 0.050, 50.0, false, 0.12, 0.13, 0.22, 110.0)
	w.guard_counter = _atk("staff_guard_counter", 16.0, 16.0, 0.055, 56.0, false, 0.12, 0.13, 0.22, 50.0)
	w.dodge_counter_name = "Ледяной Отскок"
	w.parry_counter_name = "Иней на Древке"
	w.dodge_counter = _atk("frost_dodge_counter", 24.0, 26.0, 0.080, 60.0, true, 0.08, 0.14, 0.20, 150.0)
	w.parry_counter = _atk("frost_parry_counter", 24.0, 28.0, 0.080, 60.0, true, 0.09, 0.14, 0.22, 110.0)
	w.counter_reach_px = 54.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 6.0
	w.counter_tint = Color(0.56, 0.92, 1.0, 1.0)
	w.status_id = "frost"
	w.status_light = 18.0
	w.status_heavy = 40.0
	return w


static func _make_rune_blade() -> WeaponDef:
	var w := _base("rune_blade", "mage", "Рунный Клинок", "РУНЫ", "Третья Руна",
		"Ближний бой. 3-й удар серии — рунный взрыв по кругу, копит Обморожение")
	w.slash_tag = "slash_sword"
	w.slash_tint = Color(0.66, 0.86, 1.0, 1.0)
	w.reach_px = 42.0
	w.combo_attacks = [
		_atk("rune_1", 15.0, 10.0, 0.042, 34.0, false, 0.14, 0.12, 0.18, 42.0),
		_atk("rune_2", 16.0, 11.0, 0.045, 36.0, false, 0.13, 0.12, 0.18, 46.0),
		_atk("rune_3", 24.0, 22.0, 0.075, 62.0, true, 0.20, 0.15, 0.30, 30.0),
	]
	w.heavy_attack = _atk("rune_heavy", 30.0, 28.0, 0.080, 66.0, true, 0.26, 0.15, 0.30, 70.0)
	w.dash_attack = _atk("rune_dash", 22.0, 14.0, 0.055, 50.0, false, 0.14, 0.14, 0.22, 116.0)
	w.guard_counter = _atk("rune_guard_counter", 22.0, 20.0, 0.065, 56.0, true, 0.13, 0.14, 0.24, 62.0)
	w.dodge_counter_name = "Рунный Импульс"
	w.parry_counter_name = "Зеркальная Руна"
	w.dodge_counter = _atk("rune_dodge_counter", 26.0, 28.0, 0.085, 62.0, true, 0.08, 0.14, 0.20, 170.0)
	w.parry_counter = _atk("rune_parry_counter", 28.0, 32.0, 0.090, 66.0, true, 0.09, 0.14, 0.22, 124.0)
	w.counter_reach_px = 56.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 10.0
	w.counter_tint = Color(0.60, 0.86, 1.0, 1.0)
	w.status_id = "frost"
	w.status_light = 0.0
	w.status_heavy = 30.0
	w.finisher_aoe = true
	return w


# ---------- Пиромант ----------
static func _make_cinder_gauntlet() -> WeaponDef:
	var w := _base("cinder_gauntlet", "mage", "Перчатка Горнила", "ПЕРЧАТКА", "Кулак Пламени",
		"Короткие огненные удары, копят Горение (5 урона/с, Стойка врага не восстанавливается)")
	w.slash_tag = "skill_ember"
	w.slash_tint = Color(1.0, 0.56, 0.24, 1.0)
	w.reach_px = 32.0
	w.combo_attacks = [
		_atk("cinder_1", 11.0, 9.0, 0.040, 30.0, false, 0.10, 0.10, 0.14, 54.0),
		_atk("cinder_2", 11.0, 9.0, 0.040, 30.0, false, 0.09, 0.10, 0.14, 54.0),
		_atk("cinder_3", 13.0, 11.0, 0.045, 34.0, false, 0.10, 0.10, 0.16, 58.0),
		_atk("cinder_4", 20.0, 20.0, 0.070, 60.0, true, 0.16, 0.13, 0.26, 70.0),
	]
	w.heavy_attack = _atk("cinder_heavy", 30.0, 30.0, 0.085, 78.0, true, 0.24, 0.14, 0.30, 90.0)
	w.dash_attack = _atk("cinder_dash", 20.0, 16.0, 0.055, 50.0, false, 0.12, 0.13, 0.20, 140.0)
	w.guard_counter = _atk("cinder_guard_counter", 22.0, 22.0, 0.065, 56.0, true, 0.11, 0.13, 0.22, 66.0)
	w.dodge_counter_name = "Вспышка Углей"
	w.parry_counter_name = "Ожог"
	w.dodge_counter = _atk("cinder_dodge_counter", 26.0, 28.0, 0.085, 62.0, true, 0.07, 0.13, 0.20, 180.0)
	w.parry_counter = _atk("cinder_parry_counter", 26.0, 30.0, 0.085, 62.0, true, 0.08, 0.13, 0.22, 130.0)
	w.counter_reach_px = 50.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 8.0
	w.counter_tint = Color(1.0, 0.60, 0.26, 1.0)
	w.status_id = "burn"
	w.status_light = 14.0
	w.status_heavy = 34.0
	return w


static func _make_ember_staff() -> WeaponDef:
	var w := _base("ember_staff", "mage", "Посох Углей", "ПОСОХ", "Угли",
		"ЛКМ — огненные снаряды, тяжёлый — большой огненный шар. Копят Горение")
	w.slash_tag = "skill_ember"
	w.slash_tint = Color(1.0, 0.52, 0.20, 1.0)
	w.reach_px = 40.0
	w.ranged = true
	w.projectile_tag = "skill_ember"
	w.projectile_tint = Color(1.0, 0.50, 0.18, 1.0)
	w.combo_attacks = [
		_atk("ember_bolt_1", 13.0, 7.0, 0.035, 20.0, false, 0.16, 0.08, 0.20, 0.0),
		_atk("ember_bolt_2", 13.0, 7.0, 0.035, 20.0, false, 0.14, 0.08, 0.20, 0.0),
		_atk("ember_bolt_3", 18.0, 10.0, 0.045, 26.0, false, 0.18, 0.08, 0.26, 0.0),
	]
	w.heavy_attack = _atk("ember_bolt_heavy", 30.0, 18.0, 0.070, 40.0, true, 0.32, 0.10, 0.30, 0.0)
	w.dash_attack = _atk("staff_dash", 16.0, 12.0, 0.050, 50.0, false, 0.12, 0.13, 0.22, 110.0)
	w.guard_counter = _atk("staff_guard_counter", 16.0, 16.0, 0.055, 56.0, false, 0.12, 0.13, 0.22, 50.0)
	w.dodge_counter_name = "Огненный Отскок"
	w.parry_counter_name = "Жар Древка"
	w.dodge_counter = _atk("ember_dodge_counter", 24.0, 24.0, 0.080, 60.0, true, 0.08, 0.14, 0.20, 150.0)
	w.parry_counter = _atk("ember_parry_counter", 24.0, 26.0, 0.080, 60.0, true, 0.09, 0.14, 0.22, 110.0)
	w.counter_reach_px = 54.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 6.0
	w.counter_tint = Color(1.0, 0.56, 0.22, 1.0)
	w.status_id = "burn"
	w.status_light = 16.0
	w.status_heavy = 40.0
	return w


# ---------- Некромант ----------
static func _make_small_soul_staff() -> WeaponDef:
	var w := _base("small_soul_staff", "mage", "Посох Маленькой Души", "ПОСОХ ДУШ", "Зов Павших",
		"ЛКМ — поднимает из земли до 2 бело-синих стражей (обновляются отдыхом у Костра). Caps Lock — атака по цели")
	w.slash_tag = "skill_frost"
	w.slash_tint = Color(0.68, 0.88, 1.0, 1.0)
	w.reach_px = 42.0
	w.combo_attacks = [
		_atk("soul_staff_1", 12.0, 10.0, 0.040, 34.0, false, 0.16, 0.12, 0.20, 20.0),
		_atk("soul_staff_2", 14.0, 12.0, 0.045, 38.0, false, 0.15, 0.12, 0.22, 24.0),
	]
	w.heavy_attack = _atk("soul_staff_heavy", 18.0, 18.0, 0.060, 48.0, true, 0.24, 0.14, 0.24, 16.0)
	w.dash_attack = _atk("soul_staff_dash", 16.0, 14.0, 0.050, 46.0, false, 0.14, 0.13, 0.22, 105.0)
	w.guard_counter = _atk("soul_staff_guard_counter", 18.0, 18.0, 0.055, 52.0, false, 0.12, 0.13, 0.22, 52.0)
	w.dodge_counter_name = "Душевный Отпор"
	w.parry_counter_name = "Отклик Праха"
	w.dodge_counter = _atk("soul_staff_dodge_counter", 22.0, 24.0, 0.075, 58.0, true, 0.08, 0.14, 0.20, 150.0)
	w.parry_counter = _atk("soul_staff_parry_counter", 22.0, 26.0, 0.075, 58.0, true, 0.09, 0.14, 0.22, 110.0)
	w.counter_reach_px = 54.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 8.0
	w.counter_tint = Color(0.64, 0.86, 1.0, 1.0)
	w.summon_count = 2
	return w


static func _make_cursed_sickle() -> WeaponDef:
	var w := _base("cursed_sickle", "mage", "Проклятый Серп", "СЕРП", "Проклятье Плоти",
		"Урон меча при быстром замахе и ударе. Снижает защиту врага на 10% и травит на 10% макс. ОЗ за 60с")
	w.slash_tag = "slash_sword"
	w.slash_tint = Color(0.32, 0.52, 0.96, 1.0)
	w.reach_px = 44.0
	# Урон на уровне Северного Меча (16/18/22/28, тяжёлый 32), но замах, удар и выход заметно быстрее.
	w.combo_attacks = [
		_atk("cursed_sickle_1", 16.0, 10.0, 0.036, 32.0, false, 0.08, 0.08, 0.12, 48.0),
		_atk("cursed_sickle_2", 18.0, 12.0, 0.038, 36.0, false, 0.08, 0.08, 0.12, 52.0),
		_atk("cursed_sickle_3", 22.0, 14.0, 0.045, 44.0, false, 0.10, 0.09, 0.15, 60.0),
		_atk("cursed_sickle_4", 28.0, 20.0, 0.058, 56.0, false, 0.12, 0.10, 0.19, 66.0),
	]
	w.heavy_attack = _atk("cursed_sickle_heavy", 32.0, 30.0, 0.065, 66.0, true, 0.16, 0.10, 0.20, 82.0)
	w.dash_attack = _atk("cursed_sickle_dash", 24.0, 16.0, 0.048, 50.0, false, 0.09, 0.10, 0.16, 124.0)
	w.guard_counter = _atk("cursed_sickle_guard_counter", 26.0, 24.0, 0.055, 58.0, true, 0.09, 0.10, 0.18, 68.0)
	w.dodge_counter_name = "Жатва Тени"
	w.parry_counter_name = "Проклятый Росчерк"
	w.dodge_counter = _atk("cursed_sickle_dodge_counter", 28.0, 32.0, 0.078, 62.0, true, 0.06, 0.10, 0.16, 185.0)
	w.parry_counter = _atk("cursed_sickle_parry_counter", 32.0, 38.0, 0.085, 68.0, true, 0.07, 0.10, 0.18, 132.0)
	w.counter_reach_px = 56.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 14.0
	w.counter_tint = Color(0.36, 0.58, 1.0, 1.0)
	w.defense_shred_pct = 0.10
	w.defense_shred_duration = 60.0
	w.slow_poison_max_hp_pct = 0.10
	w.slow_poison_duration = 60.0
	return w


static func _make_north_sword() -> WeaponDef:
	var w := WeaponDef.new()
	w.id = "north_sword"
	w.soul_id = "warrior"
	w.display_name = "Северный Меч"
	w.short_tag = "МЕЧ"
	w.passive_name = "Закалённая Сталь"
	w.passive_desc = "Дефлект: возврат Рывка, +32 ОК и след. удар +30% по Стойке"
	w.sprite_tag = "north_sword"
	w.has_offhand_shield = true
	w.offhand_tag = "north_shield"
	w.slash_tag = "slash_sword"
	w.slash_tint = Color(0.86, 0.95, 1.0, 1.0)
	w.reach_px = 42.0

	# Targeted Sekiro posture rebalance: light spam deals ~42% less posture;
	# heavies, parries, and counters remain the primary posture-breakers.
	# Серия из 5 ударов (2026-12-20), у каждого своя зона поражения и свой набор кадров:
	# 1 косой рубящий — дуга 140°; 2 восходящий — дуга 140°; 3 выпад — полоса 70×14;
	# 4 разворот — круг вокруг героя; 5 рубящий сверху — клин 50° + круг удара на конце.
	w.combo_attacks = [
		CombatTypes.AttackData.new("sword_1", 16.0, 10.0, 0.042, 34.0, false, false, false, false, 0.14, 0.12, 0.18, 42.0).with_zone("arc", 46.0, 140.0, 14.0, 0.0, "combo5_1"),
		CombatTypes.AttackData.new("sword_2", 18.0, 12.0, 0.046, 38.0, false, false, false, false, 0.13, 0.12, 0.19, 48.0).with_zone("arc", 46.0, 140.0, 14.0, 0.0, "combo5_2"),
		CombatTypes.AttackData.new("sword_3", 22.0, 14.0, 0.055, 46.0, false, false, false, false, 0.20, 0.10, 0.22, 70.0).with_zone("line", 70.0, 0.0, 14.0, 0.0, "combo5_3"),
		CombatTypes.AttackData.new("sword_4", 20.0, 12.0, 0.055, 50.0, false, false, false, false, 0.22, 0.16, 0.24, 20.0).with_zone("circle", 40.0, 360.0, 14.0, 0.0, "combo5_4"),
		CombatTypes.AttackData.new("sword_5", 30.0, 22.0, 0.080, 64.0, false, false, false, false, 0.36, 0.12, 0.40, 62.0).with_zone("wedge", 64.0, 50.0, 14.0, 14.0, "combo5_5"),
	]
	w.heavy_attack = CombatTypes.AttackData.new("sword_heavy", 32.0, 32.0, 0.075, 68.0, true, false, false, false, 0.25, 0.15, 0.30, 74.0)
	w.dash_attack = CombatTypes.AttackData.new("sword_dash", 24.0, 16.0, 0.055, 52.0, false, false, false, false, 0.15, 0.14, 0.24, 110.0)
	w.guard_counter = CombatTypes.AttackData.new("sword_guard_counter", 26.0, 26.0, 0.070, 62.0, true, false, false, false, 0.14, 0.15, 0.25, 68.0)

	# Class/Weapon Counters (NieR-style dodge intercept & Sekiro-style parry riposte-slash)
	w.dodge_counter_name = "Стремительный Перехват"
	w.parry_counter_name = "Железный Ответ"
	w.dodge_counter = CombatTypes.AttackData.new("sword_dodge_counter", 28.0, 34.0, 0.088, 66.0, true, false, false, false, 0.08, 0.14, 0.20, 185.0)
	w.parry_counter = CombatTypes.AttackData.new("sword_parry_counter", 32.0, 42.0, 0.098, 72.0, true, false, false, false, 0.09, 0.14, 0.22, 132.0)
	w.counter_reach_px = 56.0
	w.counter_focus_gain = 16.0
	w.counter_stun = 24.0
	w.counter_tint = Color(0.70, 0.96, 1.0, 1.0)

	w.parry_bonus_focus = 8.0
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
	w.icon_tag = "weapon_ash_greataxe"
	w.has_offhand_shield = false
	w.offhand_tag = ""
	w.slash_tag = "slash_axe"
	w.slash_tint = Color(1.0, 0.72, 0.44, 1.0)
	w.reach_px = 52.0

	w.combo_attacks = [
		CombatTypes.AttackData.new("axe_1", 26.0, 18.0, 0.068, 52.0, false, false, false, false, 0.26, 0.15, 0.26, 48.0),
		CombatTypes.AttackData.new("axe_2", 34.0, 25.0, 0.088, 76.0, true, false, false, false, 0.28, 0.16, 0.34, 62.0),
	]
	w.heavy_attack = CombatTypes.AttackData.new("axe_heavy", 46.0, 44.0, 0.105, 92.0, true, false, false, false, 0.36, 0.18, 0.38, 72.0)
	w.dash_attack = CombatTypes.AttackData.new("axe_dash", 32.0, 24.0, 0.075, 68.0, true, false, false, false, 0.22, 0.16, 0.30, 118.0)
	w.guard_counter = CombatTypes.AttackData.new("axe_guard_counter", 38.0, 34.0, 0.085, 80.0, true, false, false, false, 0.20, 0.16, 0.30, 64.0)

	# Heavy Greataxe Counters (sweeping hyperarmor cleave & crushing steel breaker)
	w.dodge_counter_name = "Вихревой Отпор"
	w.parry_counter_name = "Сокрушение Стали"
	w.dodge_counter = CombatTypes.AttackData.new("axe_dodge_counter", 40.0, 44.0, 0.102, 86.0, true, false, false, false, 0.12, 0.16, 0.25, 168.0)
	w.parry_counter = CombatTypes.AttackData.new("axe_parry_counter", 46.0, 52.0, 0.112, 96.0, true, false, false, false, 0.13, 0.16, 0.27, 130.0)
	w.counter_reach_px = 64.0
	w.counter_focus_gain = 18.0
	w.counter_stun = 52.0
	w.counter_tint = Color(1.0, 0.78, 0.36, 1.0)

	w.stun_buildup_light = 22.0
	w.stun_buildup_heavy = 58.0
	w.hyperarmor_on_heavy = true
	w.hyperarmor_on_finisher = true
	return w
