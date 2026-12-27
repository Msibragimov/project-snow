class_name ResourceCores2D
extends RefCounted

# Значения по умолчанию; реальные берутся из профиля стиля (DefenseProfiles2D).
const MAX_DODGE_CHARGES: int = 1
const DODGE_RECHARGE_BASE_SEC: float = 2.2
# Сколько ячеек Рывка максимум рисует HUD (у Тени 3).
const DODGE_PIP_CAP: int = 3
const KILL_HP_CORE_RATIO: float = 0.10
const EXECUTION_HP_CORE_RATIO: float = 0.30
const FLOW_POSTURE_MULT: float = 1.15

const STATUS_DECAY_PER_SEC: float = 12.0
const FOCUS_BREAK_COOLDOWN_SEC: float = 6.0
const FOCUS_DEPLETED_CLEAR_THRESHOLD: float = 14.0

var max_hp: float = 100.0
# Ниже этого ОЗ не падает. В игре 0, бессмертие в песочнице — 1.
var hp_floor: float = 0.0
var hp: float = 100.0:
	set(value):
		hp = maxf(hp_floor, value)
var hp_core_capacity_mult: float = 2.0
var hp_core: float = 200.0
var hp_core_gold: float = 0.0

var max_focus: float = 100.0
var focus: float = 100.0
var focus_core: float = 0.0
var focus_core_gold: float = 0.0
var focus_break_cooldown: float = 0.0
var is_focus_depleted: bool = false

var max_dodge_charges: int = MAX_DODGE_CHARGES
var dodge_charges: int = MAX_DODGE_CHARGES
var dodge_recharge_timer: float = 0.0
var weight_dodge_cd_mult: float = 1.0
var profile_max_dodge_charges: int = MAX_DODGE_CHARGES
var dodge_recharge_base: float = DODGE_RECHARGE_BASE_SEC
# Штраф за спам перекатов: стаки удлиняют перезарядку, гаснут после паузы.
var dodge_spam_stacks: int = 0
# Полная длина текущей перезарядки (для заполнения ячейки в HUD).
var _dodge_recharge_total: float = DODGE_RECHARGE_BASE_SEC
var _dodge_spam_timer: float = 0.0

var active_meal_id: String = ""
var meal_buff_timer: float = 0.0

var hp_hot_remaining: float = 0.0
var hp_hot_rate: float = 10.0
var hp_hot_uses_core: bool = true

var stun_buildup: float = 0.0
var frost_buildup: float = 0.0
var frost_active_timer: float = 0.0
var bleed_buildup: float = 0.0
var bleed_active_timer: float = 0.0
var poison_buildup: float = 0.0
var poison_active_timer: float = 0.0
# Горение (5-й статус): 5с по 4 ОЗ/с, каждый перекат сбивает пламя на 2с.
var burn_buildup: float = 0.0
var burn_active_timer: float = 0.0

var frost_resist_timer: float = 0.0
var antidote_immune_timer: float = 0.0
var oil_buff_timer: float = 0.0
# Смазки клинка: удары копят статус (Морозная соль → Обморожение, Ядовитое масло → Яд).
var frost_salt_timer: float = 0.0
var poison_oil_timer: float = 0.0
var candy_buff_timer: float = 0.0

# Progression & Economy
var gold: int = 40
# true, когда надета Реликвия (навыки E доступны). Источник правды — equipped_relic.
var relic_unlocked: bool = false
# Найденные Реликвии (id Души) и надетая сейчас (ClassLoadouts2D.RELICS).
var relics_owned: Array[String] = []
var equipped_relic: String = ""
# Опыт с врагов: каждый новый уровень даёт 1 очко навыка (как в Sekiro).
var xp: int = 0
var xp_level: int = 0
var skill_points: int = 0
var learned_nodes: Array[String] = []
# Надетые навыки: Q — из своего древа, E — из древа Реликвии (id из SkillDb2D).
var equipped_q: String = ""
var equipped_e: String = ""
var stash: Dictionary = {}

const QUICK_SLOT_COUNT: int = 4
const DEFAULT_QUICK_SLOTS: Array[String] = ["bandage", "north_candy", "ash_resin", "antidote"]

var belt_items: Array[Dictionary] = []
var quick_slots: Array[String] = []
var belt_index: int = 0

var _focus_cast_pause_timer: float = 0.0
var _status_decay_delay: float = 0.0


func _init() -> void:
	_init_belt_items()
	reset_fresh()


func _init_belt_items() -> void:
	belt_items = [
		{
			"id": "bandage",
			"name": "Перевязка",
			"icon": "item_bandage",
			"category": "consumable",
			"desc": "Бесконечна. Переливает до 45 ОЗ из Ядра ОЗ в шкалу (HoT 4.5с) и останавливает Кровотечение. Предел лечения — только запас Ядра ОЗ.",
			# Бесконечная: заряд не тратится (RULES.md — единственный ограничитель лечения = Ядро ОЗ).
			"infinite": true,
			"charges": 1,
			"start_charges": 1,
			"max_charges": 1,
			"auto_refill": true,
			"cast_time": 1.3,
			"combat_allowed": true,
			"tint": Color(0.86, 0.34, 0.34),
		},
		{
			"id": "north_candy",
			"name": "Северный леденец",
			"icon": "item_north_candy",
			"category": "consumable",
			"desc": "Можно в бою. +25% к урону и урону по Стойке на 25 сек.",
			"charges": 1,
			"start_charges": 1,
			"max_charges": 3,
			"auto_refill": false,
			"cast_time": 1.0,
			"combat_allowed": true,
			"tint": Color(0.56, 0.92, 1.0),
		},
		{
			"id": "ash_resin",
			"name": "Смола Пепла",
			"icon": "item_ash_resin",
			"category": "consumable",
			"desc": "Покрывает клинок пламенем на 30 сек: +20% к урону базовых атак.",
			"charges": 1,
			"start_charges": 1,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 1.4,
			"combat_allowed": true,
			"tint": Color(0.98, 0.56, 0.22),
		},
		{
			"id": "antidote",
			"name": "Северный антидот",
			"icon": "item_antidote",
			"category": "consumable",
			"desc": "Мгновенно снимает Яд и Обморожение и даёт иммунитет к ним на 15 сек.",
			"charges": 1,
			"start_charges": 1,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 1.1,
			"combat_allowed": true,
			"tint": Color(0.42, 0.85, 0.48),
		},
		{
			"id": "ration",
			"name": "Вяленый паёк",
			"icon": "item_ration",
			"category": "consumable",
			"desc": "Только вне боя. Золотое Ядро ОК на 150с: +25% к набору ОК и заряда Ультимейта (не лечит, заменяет другую еду).",
			"charges": 1,
			"start_charges": 1,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 2.2,
			"combat_allowed": false,
			"tint": Color(0.92, 0.78, 0.40),
		},
		{
			"id": "smoked_venison",
			"name": "Копчёная оленина",
			"icon": "meal_venison",
			"category": "consumable",
			"desc": "Только вне боя. Золотое Ядро ОЗ на 180с: -15% входящего урона, +40% резист морозу и ×1.35 скорость Перевязки (не лечит).",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 2.4,
			"combat_allowed": false,
			"tint": Color(0.96, 0.72, 0.34),
		},
		{
			"id": "throwing_knives",
			"name": "Метательные ножи",
			"icon": "item_throwing_knives",
			"category": "consumable",
			"desc": "Можно в бою. Бросок трёх ножей веером: копят Кровотечение.",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 4,
			"auto_refill": false,
			"cast_time": 0.5,
			"combat_allowed": true,
			"tint": Color(0.88, 0.88, 0.94),
		},
		{
			"id": "fire_flask",
			"name": "Огненная склянка",
			"icon": "item_fire_flask",
			"category": "consumable",
			"desc": "Можно в бою. Бросок склянки: сильно копит Горение (враг горит 4с, Стойка не восстанавливается).",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 3,
			"auto_refill": false,
			"cast_time": 0.7,
			"combat_allowed": true,
			"tint": Color(1.0, 0.50, 0.18),
		},
		{
			"id": "frost_salt",
			"name": "Морозная соль",
			"icon": "item_frost_salt",
			"category": "consumable",
			"desc": "Можно в бою. 30с удары оружием копят Обморожение (замедление, Стойка ×1.3).",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 1.2,
			"combat_allowed": true,
			"tint": Color(0.60, 0.90, 1.0),
		},
		{
			"id": "poison_oil",
			"name": "Ядовитое масло",
			"icon": "item_poison_oil",
			"category": "consumable",
			"desc": "Можно в бою. 30с удары оружием копят Яд.",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 1.2,
			"combat_allowed": true,
			"tint": Color(0.52, 0.88, 0.36),
		},
		{
			"id": "smoke_bomb",
			"name": "Дымовая шашка",
			"icon": "item_smoke_bomb",
			"category": "consumable",
			"desc": "Можно в бою. Скрытность, враги рядом теряют цель на 3с — можно зайти в спину.",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 3,
			"auto_refill": false,
			"cast_time": 0.4,
			"combat_allowed": true,
			"tint": Color(0.70, 0.70, 0.78),
		},
		{
			"id": "fish_stew",
			"name": "Рыбная похлёбка",
			"icon": "meal_stew",
			"category": "consumable",
			"desc": "Только вне боя. 180с: заряды Рывка восстанавливаются на 15% быстрее (не лечит, заменяет другую еду).",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 2.2,
			"combat_allowed": false,
			"tint": Color(0.84, 0.78, 0.62),
		},
	]
	quick_slots = DEFAULT_QUICK_SLOTS.duplicate()
	belt_index = 0


func reset_fresh() -> void:
	hp = max_hp
	focus = max_focus

	hp_core = get_core_max("hp")
	focus_core = 0.0
	hp_core_gold = 0.0
	focus_core_gold = 0.0
	focus_break_cooldown = 0.0
	is_focus_depleted = false

	max_dodge_charges = profile_max_dodge_charges
	dodge_charges = max_dodge_charges
	dodge_recharge_timer = 0.0
	dodge_spam_stacks = 0
	_dodge_spam_timer = 0.0

	hp_hot_remaining = 0.0
	_focus_cast_pause_timer = 0.0
	_status_decay_delay = 0.0

	gold = 40
	relic_unlocked = false
	relics_owned.clear()
	equipped_relic = ""
	xp = 0
	xp_level = 0
	skill_points = 0
	learned_nodes = SkillTrees2D.get_start_nodes()
	equipped_q = ""
	equipped_e = ""
	stash = {
		"north_candy": 0,
		"ash_resin": 0,
		"antidote": 0,
		"ration": 0,
		"smoked_venison": 0,
		"throwing_knives": 0,
		"fire_flask": 0,
		"frost_salt": 0,
		"poison_oil": 0,
		"smoke_bomb": 0,
		"fish_stew": 0,
	}

	clear_statuses_and_buffs(true)
	quick_slots = DEFAULT_QUICK_SLOTS.duplicate()
	belt_index = 0
	for item in belt_items:
		item["charges"] = int(item.get("start_charges", 0))


func clear_statuses_and_buffs(clear_oil_and_food: bool = false) -> void:
	stun_buildup = 0.0
	frost_buildup = 0.0
	frost_active_timer = 0.0
	bleed_buildup = 0.0
	bleed_active_timer = 0.0
	poison_buildup = 0.0
	poison_active_timer = 0.0
	burn_buildup = 0.0
	burn_active_timer = 0.0
	hp_hot_remaining = 0.0
	if clear_oil_and_food:
		frost_resist_timer = 0.0
		antidote_immune_timer = 0.0
		oil_buff_timer = 0.0
		frost_salt_timer = 0.0
		poison_oil_timer = 0.0
		candy_buff_timer = 0.0
		active_meal_id = ""
		meal_buff_timer = 0.0
		hp_core_gold = 0.0
		focus_core_gold = 0.0


func get_core_max(kind: String) -> float:
	match kind:
		"hp":
			return max_hp * hp_core_capacity_mult
		"focus":
			return max_focus
	return 100.0


func get_core_value(kind: String) -> float:
	match kind:
		"hp":
			return hp_core
		"focus":
			return focus_core
	return 0.0


func get_core_gold(kind: String) -> float:
	match kind:
		"hp":
			return 1.0 if is_hp_gold_active() else 0.0
		"focus":
			return 1.0 if is_focus_gold_active() else 0.0
	return 0.0


func get_core_ratio(kind: String) -> float:
	return clampf(get_core_value(kind) / maxf(get_core_max(kind), 1.0), 0.0, 1.0)


func drain_core(kind: String, amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var used: float = 0.0
	match kind:
		"hp":
			if hp_core > 0.0:
				used = minf(amount, hp_core)
				hp_core -= used
		"focus":
			if focus_core > 0.0:
				used = minf(amount, focus_core)
				focus_core -= used
	return used


func apply_defense_profile(profile: Dictionary) -> void:
	profile_max_dodge_charges = clampi(int(profile.get("charges", MAX_DODGE_CHARGES)), 1, DODGE_PIP_CAP)
	dodge_recharge_base = float(profile.get("recharge_sec", DODGE_RECHARGE_BASE_SEC))
	max_dodge_charges = profile_max_dodge_charges
	dodge_charges = max_dodge_charges
	dodge_recharge_timer = 0.0
	dodge_spam_stacks = 0
	_dodge_spam_timer = 0.0


func get_dodge_recharge_duration() -> float:
	var poison_mult: float = 1.25 if poison_active_timer > 0.0 else 1.0
	var stew_mult: float = 0.85 if (meal_buff_timer > 0.0 and active_meal_id == "fish_stew") else 1.0
	var spam_add := DefenseProfiles2D.SPAM_ADD_SEC * float(dodge_spam_stacks)
	return dodge_recharge_base * weight_dodge_cd_mult * poison_mult * stew_mult + spam_add


func can_dodge() -> bool:
	return dodge_charges > 0


func try_spend_dodge_charge() -> bool:
	if dodge_charges <= 0:
		return false
	# Перекат вскоре после прошлого — стак штрафа (перезарядка дольше).
	if _dodge_spam_timer > 0.0:
		dodge_spam_stacks = mini(DefenseProfiles2D.SPAM_MAX_STACKS, dodge_spam_stacks + 1)
	_dodge_spam_timer = DefenseProfiles2D.SPAM_WINDOW_SEC
	if dodge_charges >= max_dodge_charges:
		dodge_recharge_timer = get_dodge_recharge_duration()
		_dodge_recharge_total = dodge_recharge_timer
	elif dodge_spam_stacks > 0:
		# Идущая перезарядка тоже чувствует новый штраф.
		dodge_recharge_timer += DefenseProfiles2D.SPAM_ADD_SEC
		_dodge_recharge_total += DefenseProfiles2D.SPAM_ADD_SEC
	dodge_charges -= 1
	return true


func refund_dodge_charge(amount: int = 1) -> int:
	if amount <= 0:
		return 0
	var before: int = dodge_charges
	dodge_charges = mini(max_dodge_charges, dodge_charges + amount)
	if dodge_charges >= max_dodge_charges:
		dodge_recharge_timer = 0.0
	return dodge_charges - before


func get_dodge_pip_fill(pip_idx: int) -> float:
	if pip_idx < dodge_charges:
		return 1.0
	if pip_idx == dodge_charges and dodge_charges < max_dodge_charges:
		var dur: float = maxf(_dodge_recharge_total, 0.01)
		return clampf(1.0 - (dodge_recharge_timer / dur), 0.0, 1.0)
	return 0.0


func absorb_enemy_essence(is_execution_or_backstab: bool) -> float:
	var max_c: float = get_core_max("hp")
	var ratio: float = EXECUTION_HP_CORE_RATIO if is_execution_or_backstab else KILL_HP_CORE_RATIO
	var before: float = hp_core
	hp_core = minf(max_c, hp_core + max_c * ratio)
	return hp_core - before


func spend_focus(amount: float) -> bool:
	if focus < amount:
		return false
	focus = maxf(0.0, focus - amount)
	_focus_cast_pause_timer = 3.0
	if focus <= 0.05:
		is_focus_depleted = true
	return true


func gain_focus_combat(amount: float) -> Dictionary:
	if amount <= 0.0:
		return {"overflow": 0.0, "core_filled_now": false}
	var was_ready := is_ultimate_ready()
	var eff := amount * (1.25 if is_focus_gold_active() else 1.0)
	var space := maxf(0.0, max_focus - focus)
	var to_bar := minf(eff, space)
	focus = minf(max_focus, focus + to_bar)
	var overflow := maxf(0.0, eff - to_bar)
	if overflow > 0.0:
		focus_core = minf(max_focus, focus_core + overflow)
	if is_focus_depleted and focus >= FOCUS_DEPLETED_CLEAR_THRESHOLD:
		is_focus_depleted = false
	var now_ready := is_ultimate_ready()
	return {"overflow": overflow, "core_filled_now": (not was_ready and now_ready)}


func lose_focus_from_defense(amount: float) -> Dictionary:
	if amount <= 0.0:
		return {"depleted": is_focus_depleted, "stun_triggered": false}
	focus = maxf(0.0, focus - amount)
	_focus_cast_pause_timer = maxf(_focus_cast_pause_timer, 2.2)
	var stun_triggered := false
	if focus <= 0.05:
		focus = 0.0
		is_focus_depleted = true
		if focus_break_cooldown <= 0.0:
			stun_triggered = true
			focus_break_cooldown = FOCUS_BREAK_COOLDOWN_SEC
	return {"depleted": is_focus_depleted, "stun_triggered": stun_triggered}


func is_ultimate_ready() -> bool:
	return focus_core >= max_focus - 0.5


func consume_ultimate_core() -> bool:
	if not is_ultimate_ready():
		return false
	focus_core = 0.0
	return true


func get_flow_posture_mult() -> float:
	return FLOW_POSTURE_MULT if is_ultimate_ready() else 1.0


func get_depleted_block_focus_mult() -> float:
	return 1.25 if is_focus_depleted else 1.0


func is_hp_gold_active() -> bool:
	return meal_buff_timer > 0.0 and active_meal_id == "smoked_venison"


func is_focus_gold_active() -> bool:
	return meal_buff_timer > 0.0 and active_meal_id == "ration"


func get_bandage_speed_mult() -> float:
	return 1.35 if is_hp_gold_active() else 1.0


func get_candy_damage_mult() -> float:
	return 1.25 if candy_buff_timer > 0.0 else 1.0


func get_move_speed_mult() -> float:
	return 0.75 if frost_active_timer > 0.0 else 1.0


func get_phys_damage_taken_mult() -> float:
	var mult: float = 1.20 if frost_active_timer > 0.0 else 1.0
	if is_hp_gold_active():
		mult *= 0.85
	return mult


func tick(delta: float, in_combat: bool, _is_casting_focus: bool) -> Dictionary:
	var events: Array[String] = []
	var died := false

	if _focus_cast_pause_timer > 0.0:
		_focus_cast_pause_timer = maxf(0.0, _focus_cast_pause_timer - delta)
	if focus_break_cooldown > 0.0:
		focus_break_cooldown = maxf(0.0, focus_break_cooldown - delta)

	if _dodge_spam_timer > 0.0:
		_dodge_spam_timer = maxf(0.0, _dodge_spam_timer - delta)
		if _dodge_spam_timer <= 0.0:
			dodge_spam_stacks = 0

	if dodge_charges < max_dodge_charges:
		dodge_recharge_timer -= delta
		if dodge_recharge_timer <= 0.0:
			dodge_charges = mini(max_dodge_charges, dodge_charges + 1)
			if dodge_charges < max_dodge_charges:
				dodge_recharge_timer = get_dodge_recharge_duration()
				_dodge_recharge_total = dodge_recharge_timer
			else:
				dodge_recharge_timer = 0.0

	if frost_resist_timer > 0.0:
		frost_resist_timer = maxf(0.0, frost_resist_timer - delta)
	if antidote_immune_timer > 0.0:
		antidote_immune_timer = maxf(0.0, antidote_immune_timer - delta)
	if oil_buff_timer > 0.0:
		oil_buff_timer = maxf(0.0, oil_buff_timer - delta)
	if frost_salt_timer > 0.0:
		frost_salt_timer = maxf(0.0, frost_salt_timer - delta)
	if poison_oil_timer > 0.0:
		poison_oil_timer = maxf(0.0, poison_oil_timer - delta)
	if candy_buff_timer > 0.0:
		candy_buff_timer = maxf(0.0, candy_buff_timer - delta)

	if meal_buff_timer > 0.0:
		meal_buff_timer = maxf(0.0, meal_buff_timer - delta)
		if meal_buff_timer <= 0.0:
			active_meal_id = ""
	hp_core_gold = 1.0 if is_hp_gold_active() else 0.0
	focus_core_gold = 1.0 if is_focus_gold_active() else 0.0

	if frost_active_timer > 0.0:
		frost_active_timer = maxf(0.0, frost_active_timer - delta)
	if bleed_active_timer > 0.0:
		bleed_active_timer = maxf(0.0, bleed_active_timer - delta)
		hp = maxf(0.0, hp - 1.5 * delta)
	if poison_active_timer > 0.0:
		poison_active_timer = maxf(0.0, poison_active_timer - delta)
		hp = maxf(0.0, hp - 3.0 * delta)
	if burn_active_timer > 0.0:
		burn_active_timer = maxf(0.0, burn_active_timer - delta)
		hp = maxf(0.0, hp - 4.0 * delta)

	if _status_decay_delay > 0.0:
		_status_decay_delay -= delta
	else:
		stun_buildup = maxf(0.0, stun_buildup - STATUS_DECAY_PER_SEC * delta)
		frost_buildup = maxf(0.0, frost_buildup - STATUS_DECAY_PER_SEC * delta)
		bleed_buildup = maxf(0.0, bleed_buildup - STATUS_DECAY_PER_SEC * delta)
		poison_buildup = maxf(0.0, poison_buildup - STATUS_DECAY_PER_SEC * delta)
		burn_buildup = maxf(0.0, burn_buildup - STATUS_DECAY_PER_SEC * delta)

	if hp_hot_remaining > 0.0 and hp > 0.0:
		var heal_mult := 0.50 if poison_active_timer > 0.0 else 1.0
		var need_hp := maxf(0.0, max_hp - hp)
		if need_hp <= 0.05:
			hp_hot_remaining = 0.0
		else:
			var step := minf(hp_hot_remaining, hp_hot_rate * delta)
			var gained := step
			if hp_hot_uses_core:
				gained = drain_core("hp", minf(step, need_hp / maxf(heal_mult, 0.01)))
				if gained <= 0.001:
					hp_hot_remaining = 0.0
			hp = minf(max_hp, hp + gained * heal_mult)
			hp_hot_remaining = maxf(0.0, hp_hot_remaining - step)

	if not in_combat and hp > 0.0:
		if focus < max_focus:
			focus = minf(max_focus, focus + 3.5 * delta)

	if is_focus_depleted and focus >= FOCUS_DEPLETED_CLEAR_THRESHOLD:
		is_focus_depleted = false

	if hp <= 0.0:
		died = true
		events.append("died_from_status")

	return {"died": died, "events": events}


func interrupt_hot_on_direct_hit() -> bool:
	var broke := false
	if hp_hot_remaining > 0.1:
		hp_hot_remaining = 0.0
		broke = true
	return broke


func add_status(status_id: String, amount: float) -> String:
	if amount <= 0.0:
		return "none"
	_status_decay_delay = 2.5
	match status_id:
		"frost":
			if antidote_immune_timer > 0.0:
				return "immune"
			var res := 0.65 if frost_resist_timer > 0.0 else 1.0
			if is_hp_gold_active():
				res *= 0.60
			frost_buildup += amount * res
			if frost_buildup >= 100.0:
				frost_buildup = 0.0
				frost_active_timer = 8.0
				hp = maxf(0.0, hp - 14.0)
				return "procced"
			return "buildup"
		"bleed":
			bleed_buildup += amount
			if bleed_buildup >= 100.0:
				bleed_buildup = 0.0
				bleed_active_timer = 6.0
				hp = maxf(0.0, hp - max_hp * 0.18)
				return "procced"
			return "buildup"
		"poison":
			if antidote_immune_timer > 0.0:
				return "immune"
			poison_buildup += amount
			if poison_buildup >= 100.0:
				poison_buildup = 0.0
				poison_active_timer = 12.0
				return "procced"
			return "buildup"
		"burn":
			burn_buildup += amount
			if burn_buildup >= 100.0:
				burn_buildup = 0.0
				burn_active_timer = 5.0
				return "procced"
			return "buildup"
		"stun":
			stun_buildup += amount
			if stun_buildup >= 100.0:
				stun_buildup = 0.0
				return "procced"
			return "buildup"
	return "none"


func get_item_by_id(item_id: String) -> Dictionary:
	if item_id == "":
		return {}
	for it in belt_items:
		if str(it.get("id", "")) == item_id:
			return it
	return {}


func get_quick_slot_item(slot_idx: int) -> Dictionary:
	if slot_idx < 0 or slot_idx >= quick_slots.size():
		return {}
	return get_item_by_id(quick_slots[slot_idx])


func set_quick_slot(slot_idx: int, item_id: String) -> void:
	if slot_idx < 0 or slot_idx >= quick_slots.size():
		return
	var prev_id := quick_slots[slot_idx]
	if item_id != "":
		for i in range(quick_slots.size()):
			if i != slot_idx and quick_slots[i] == item_id:
				quick_slots[i] = prev_id
				break
	quick_slots[slot_idx] = item_id


func get_active_belt_item() -> Dictionary:
	if quick_slots.is_empty():
		return {}
	belt_index = clampi(belt_index, 0, quick_slots.size() - 1)
	return get_quick_slot_item(belt_index)


func cycle_belt(dir: int) -> Dictionary:
	if quick_slots.is_empty():
		return {}
	belt_index = posmod(belt_index + dir, quick_slots.size())
	return get_active_belt_item()


func get_item_total_count(item_id: String) -> int:
	var item := get_item_by_id(item_id)
	if item.is_empty():
		return 0
	return int(item.get("charges", 0)) + int(stash.get(item_id, 0))


func can_start_item_by_id(item_id: String, in_combat: bool) -> Dictionary:
	var item := get_item_by_id(item_id)
	if item.is_empty():
		return {"ok": false, "reason": "Пустая ячейка пояса (настрой в Инвентаре Esc)", "item": item}
	# В бою доступно только то, что на поясе: запас из рюкзака ждёт передышки.
	var total := int(item.get("charges", 0)) if in_combat else get_item_total_count(item_id)
	if total <= 0:
		return {"ok": false, "reason": "Нет зарядов: %s" % str(item.get("name", "")), "item": item}
	var combat_allowed := bool(item.get("combat_allowed", true))
	if in_combat and not combat_allowed:
		return {"ok": false, "reason": "Нельзя есть в бою", "item": item}
	return {"ok": true, "reason": "", "item": item}


func can_start_belt_item(in_combat: bool) -> Dictionary:
	var item := get_active_belt_item()
	if item.is_empty():
		return {"ok": false, "reason": "Пустая ячейка пояса (настрой в Инвентаре Esc)", "item": item}
	var charges := int(item.get("charges", 0))
	if charges <= 0:
		return {"ok": false, "reason": "Нет зарядов: %s" % str(item.get("name", "")), "item": item}
	var combat_allowed := bool(item.get("combat_allowed", true))
	if in_combat and not combat_allowed:
		return {"ok": false, "reason": "Нельзя есть в бою", "item": item}
	return {"ok": true, "reason": "", "item": item}


func commit_belt_item(item_id: String, in_combat: bool) -> Dictionary:
	var target_item: Dictionary = {}
	for it in belt_items:
		if str(it.get("id", "")) == item_id:
			target_item = it
			break
	if target_item.is_empty():
		return {"ok": false, "msg": ""}
	var charges := int(target_item.get("charges", 0))
	var stored := int(stash.get(item_id, 0))
	if charges <= 0 and (stored <= 0 or in_combat):
		return {"ok": false, "msg": "Нет зарядов"}
	if in_combat and not bool(target_item.get("combat_allowed", true)):
		return {"ok": false, "msg": "Нельзя есть в бою"}

	if bool(target_item.get("infinite", false)):
		pass
	elif charges > 0:
		target_item["charges"] = charges - 1
	else:
		stash[item_id] = stored - 1
	var msg := ""

	match item_id:
		"bandage":
			bleed_active_timer = 0.0
			bleed_buildup = 0.0
			var dur: float = 4.5 / get_bandage_speed_mult()
			if hp_core > 1.0:
				hp_hot_remaining = minf(45.0, hp_core)
				hp_hot_uses_core = true
				hp_hot_rate = hp_hot_remaining / maxf(dur, 0.1)
				msg = "Перевязка: HoT +%.0f ОЗ" % hp_hot_remaining
			else:
				hp_hot_remaining = 45.0 * 0.25
				hp_hot_uses_core = false
				hp_hot_rate = hp_hot_remaining / maxf(dur, 0.1)
				msg = "Ядро ОЗ пусто — слабый отклик (+11 ОЗ)"
		"antidote":
			poison_active_timer = 0.0
			poison_buildup = 0.0
			frost_active_timer = 0.0
			frost_buildup = 0.0
			antidote_immune_timer = 15.0
			msg = "Антидот: статусы сняты (иммунитет 15с)"
		"ash_resin":
			oil_buff_timer = 30.0
			msg = "Смола Пепла: клинок воспламенён (30с)"
		"north_candy":
			candy_buff_timer = 25.0
			msg = "Северный леденец: +25% урона/стойки (25с)"
		"ration":
			active_meal_id = "ration"
			meal_buff_timer = 150.0
			hp_core_gold = 0.0
			focus_core_gold = 1.0
			msg = "Золотое Ядро ОК (150с): +25% прироста ОК в бою"
		"frost_salt":
			frost_salt_timer = 30.0
			poison_oil_timer = 0.0
			msg = "Морозная соль: удары копят Обморожение (30с)"
		"poison_oil":
			poison_oil_timer = 30.0
			frost_salt_timer = 0.0
			msg = "Ядовитое масло: удары копят Яд (30с)"
		"throwing_knives":
			msg = ""
		"fire_flask":
			msg = ""
		"smoke_bomb":
			msg = "Дымовая шашка: враги потеряли цель"
		"fish_stew":
			active_meal_id = "fish_stew"
			meal_buff_timer = 180.0
			hp_core_gold = 0.0
			focus_core_gold = 0.0
			msg = "Рыбная похлёбка (180с): Рывок восстанавливается на 15% быстрее"
		"smoked_venison":
			active_meal_id = "smoked_venison"
			meal_buff_timer = 180.0
			hp_core_gold = 1.0
			focus_core_gold = 0.0
			msg = "Золотое Ядро ОЗ (180с): -15% урона, резист холоду, быстрая перевязка"

	return {"ok": true, "msg": msg}


func _refill_belt_from_stash() -> void:
	for item in belt_items:
		var iid := str(item.get("id", ""))
		var max_c := int(item.get("max_charges", 1))
		if bool(item.get("auto_refill", false)):
			item["charges"] = max_c
		else:
			var cur_c := int(item.get("charges", 0))
			var stored := int(stash.get(iid, 0))
			if cur_c < max_c and stored > 0:
				var take := mini(max_c - cur_c, stored)
				item["charges"] = cur_c + take
				stash[iid] = stored - take


func rest_at_bonfire() -> void:
	clear_statuses_and_buffs(false)
	hp = max_hp
	focus = max_focus
	is_focus_depleted = false
	focus_break_cooldown = 0.0
	dodge_charges = max_dodge_charges
	dodge_recharge_timer = 0.0
	dodge_spam_stacks = 0
	hp_core = get_core_max("hp")
	_refill_belt_from_stash()


func add_loot(rewards: Dictionary) -> String:
	var parts: Array[String] = []
	var g := int(rewards.get("gold", 0))
	if g > 0:
		gold += g
		parts.append("+%d Золота" % g)
	var relic_v: Variant = rewards.get("relic", false)
	if (relic_v is bool and relic_v) or (relic_v is String and relic_v != ""):
		# Старый формат сундука (relic = true) — Реликвия Мага.
		var soul_id: String = relic_v if relic_v is String else "mage"
		if not relics_owned.has(soul_id):
			relics_owned.append(soul_id)
		parts.append("%s [E]" % str(ClassLoadouts2D.get_relic(soul_id).get("name", "Реликвия")))

	# Backward-compatibility mapping for legacy scene properties
	var mapped: Dictionary = rewards.duplicate()
	if int(mapped.get("meat", 0)) > 0:
		mapped["smoked_venison"] = int(mapped.get("smoked_venison", 0)) + int(mapped.get("meat", 0))
	if int(mapped.get("herb", 0)) > 0:
		mapped["antidote"] = int(mapped.get("antidote", 0)) + int(mapped.get("herb", 0))
	if int(mapped.get("focus_salt", 0)) > 0:
		mapped["north_candy"] = int(mapped.get("north_candy", 0)) + int(mapped.get("focus_salt", 0))

	for item in belt_items:
		var iid := str(item.get("id", ""))
		var amt := int(mapped.get(iid, 0))
		if amt > 0:
			var cur := int(item.get("charges", 0))
			var mx := int(item.get("max_charges", 1))
			var to_belt := mini(amt, maxi(0, mx - cur))
			item["charges"] = cur + to_belt
			var rem := amt - to_belt
			if rem > 0:
				stash[iid] = int(stash.get(iid, 0)) + rem
			parts.append("%s ×%d" % [str(item.get("name", "")), amt])

	return ", ".join(parts)


## Опыт до следующего очка навыка (растёт с каждым уровнем).
func xp_to_next_level() -> int:
	return 100 + 25 * xp_level


## Начислить опыт. Возвращает, сколько очков навыка получено.
func add_xp(amount: int) -> int:
	xp += amount
	var gained := 0
	while xp >= xp_to_next_level():
		xp -= xp_to_next_level()
		xp_level += 1
		skill_points += 1
		gained += 1
	return gained


## Изучить узел древа за очки навыка. Возвращает "" или причину отказа.
func learn_node(node_id: String, own_soul: String) -> String:
	var reason := SkillTrees2D.learn_block_reason(node_id, learned_nodes, own_soul, relics_owned, skill_points)
	if reason != "":
		return reason
	skill_points -= int(SkillTrees2D.get_tree_node(node_id).get("cost", 0))
	learned_nodes.append(node_id)
	return ""


## Надеть Реликвию. Свою Душу надеть нельзя (own_soul). "" — снять.
func equip_relic(soul_id: String, own_soul: String) -> bool:
	if soul_id != "" and (soul_id == own_soul or not relics_owned.has(soul_id) or not ClassLoadouts2D.RELICS.has(soul_id)):
		return false
	equipped_relic = soul_id
	relic_unlocked = equipped_relic != ""
	return true


func get_merchant_catalog() -> Array[Dictionary]:
	return [
		{"id": "north_candy", "name": "Северный леденец", "price": 30, "icon": "item_north_candy", "desc": "В бою: +25% урона и урона по Стойке (25с)"},
		{"id": "ash_resin", "name": "Смола Пепла", "price": 30, "icon": "item_ash_resin", "desc": "В бою: +20% урона клинку на 30с"},
		{"id": "antidote", "name": "Северный антидот", "price": 25, "icon": "item_antidote", "desc": "Снимает Яд и Обморожение (+иммунитет 15с)"},
		{"id": "ration", "name": "Вяленый паёк", "price": 25, "icon": "item_ration", "desc": "Вне боя: Золотое Ядро ОК (+25% набора ОК на 150с)"},
		{"id": "smoked_venison", "name": "Копчёная оленина", "price": 35, "icon": "meal_venison", "desc": "Вне боя: Золотое Ядро ОЗ (-15% урона, рез. мороза, перевязка ×1.35)"},
		{"id": "throwing_knives", "name": "Метательные ножи", "price": 15, "icon": "item_throwing_knives", "desc": "Бросок 3 ножей: копят Кровотечение"},
		{"id": "fire_flask", "name": "Огненная склянка", "price": 25, "icon": "item_fire_flask", "desc": "Бросок: сильно копит Горение"},
		{"id": "frost_salt", "name": "Морозная соль", "price": 30, "icon": "item_frost_salt", "desc": "30с: удары копят Обморожение"},
		{"id": "poison_oil", "name": "Ядовитое масло", "price": 30, "icon": "item_poison_oil", "desc": "30с: удары копят Яд"},
		{"id": "smoke_bomb", "name": "Дымовая шашка", "price": 20, "icon": "item_smoke_bomb", "desc": "Скрытность, враги рядом теряют цель (3с)"},
		{"id": "fish_stew", "name": "Рыбная похлёбка", "price": 25, "icon": "meal_stew", "desc": "Вне боя: Рывок восстанавливается на 15% быстрее (180с)"},
	]


func buy_merchant_item(item_id: String) -> Dictionary:
	var cat := get_merchant_catalog()
	var entry: Dictionary = {}
	for it in cat:
		if str(it["id"]) == item_id:
			entry = it
			break
	if entry.is_empty():
		return {"ok": false, "msg": "Товар не найден"}
	var price := int(entry["price"])
	if gold < price:
		return {"ok": false, "msg": "Не хватает Золота (%d з.)" % price}
	gold -= price
	var loot_dict: Dictionary = {item_id: 1}
	add_loot(loot_dict)
	return {"ok": true, "msg": "Куплено: %s (-%d з.)" % [str(entry["name"]), price]}


func on_death_reset_cores() -> void:
	clear_statuses_and_buffs(true)
	hp_core = get_core_max("hp")
	focus_core = 0.0
	focus_break_cooldown = 0.0
	is_focus_depleted = false
	dodge_charges = max_dodge_charges
	dodge_recharge_timer = 0.0
	hp = max_hp
	focus = max_focus
	_refill_belt_from_stash()
