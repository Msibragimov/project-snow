class_name ResourceCores2D
extends RefCounted

const BONFIRE_CORE_FLOOR_RATIO: float = 0.50
const STAMINA_TO_CORE_DIVISOR: float = 28.0
const TOXICITY_DECAY_PER_SEC: float = 8.5
const STATUS_DECAY_PER_SEC: float = 12.0
const FOCUS_BREAK_COOLDOWN_SEC: float = 6.0
const FOCUS_DEPLETED_CLEAR_THRESHOLD: float = 14.0

var max_hp: float = 100.0
var hp: float = 100.0
var hp_core_capacity_mult: float = 2.0
var hp_core: float = 100.0
var hp_core_gold: float = 0.0

var max_stamina: float = 100.0
var stamina: float = 100.0
var stamina_core: float = 55.0
var stamina_core_gold: float = 0.0

var max_focus: float = 100.0
var focus: float = 100.0
var focus_core: float = 0.0
var focus_core_gold: float = 0.0
var focus_break_cooldown: float = 0.0
var is_focus_depleted: bool = false

var hp_hot_remaining: float = 0.0
var hp_hot_rate: float = 10.0
var hp_hot_uses_core: bool = true

var focus_hot_remaining: float = 0.0
var focus_hot_rate: float = 10.0
var focus_hot_uses_core: bool = true

var toxicity: float = 0.0

var stun_buildup: float = 0.0
var frost_buildup: float = 0.0
var frost_active_timer: float = 0.0
var bleed_buildup: float = 0.0
var bleed_active_timer: float = 0.0
var poison_buildup: float = 0.0
var poison_active_timer: float = 0.0

var frost_resist_timer: float = 0.0
var antidote_immune_timer: float = 0.0
var oil_buff_timer: float = 0.0
var candy_buff_timer: float = 0.0

# Progression & Economy
var gold: int = 40
var meat_count: int = 1
var herb_count: int = 1
var relic_unlocked: bool = false
var stash: Dictionary = {}

const QUICK_SLOT_COUNT: int = 4
const DEFAULT_QUICK_SLOTS: Array[String] = ["bandage", "ration", "focus_salt", "ash_resin"]

var belt_items: Array[Dictionary] = []
var quick_slots: Array[String] = []
var belt_index: int = 0

var _focus_cast_pause_timer: float = 0.0
var _status_decay_delay: float = 0.0
var _stamina_core_accum: float = 0.0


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
			"desc": "Переливает до 45 ОЗ из Ядра ОЗ в шкалу (HoT 4.5с) и останавливает Кровотечение. Обновляется у Костра.",
			"charges": 3,
			"start_charges": 3,
			"max_charges": 3,
			"auto_refill": true,
			"cast_time": 1.3,
			"combat_allowed": true,
			"tint": Color(0.86, 0.34, 0.34),
		},
		{
			"id": "focus_salt",
			"name": "Соль ОК",
			"icon": "item_focus_salt",
			"category": "consumable",
			"desc": "Восполняет шкалу ОК из Ядра ОК (до 45 ед. за 3с) или даёт +25 ОК при пустом Ядре.",
			"charges": 1,
			"start_charges": 1,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 1.2,
			"combat_allowed": true,
			"tint": Color(0.35, 0.72, 0.96),
		},
		{
			"id": "antidote",
			"name": "Антидот",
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
			"id": "ration",
			"name": "Вяленый паёк",
			"icon": "item_ration",
			"category": "consumable",
			"desc": "Только вне боя. Восстанавливает +35% к Ядрам ОЗ и Стамины и +25% к Ядру ОК (до 75%).",
			"charges": 2,
			"start_charges": 2,
			"max_charges": 3,
			"auto_refill": false,
			"cast_time": 2.5,
			"combat_allowed": false,
			"tint": Color(0.92, 0.78, 0.40),
		},
		{
			"id": "north_candy",
			"name": "Северный леденец",
			"icon": "item_north_candy",
			"category": "consumable",
			"desc": "Можно в бою. +30% к Ядру Стамины и +25% к урону и урону по Стойке на 25 сек.",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 3,
			"auto_refill": false,
			"cast_time": 1.0,
			"combat_allowed": true,
			"tint": Color(0.56, 0.92, 1.0),
		},
		{
			"id": "smoked_venison",
			"name": "Копчёная оленина",
			"icon": "meal_venison",
			"category": "consumable",
			"desc": "Только вне боя. Восполняет +65% Ядер ОЗ и Стамины + Золотой буфер ОЗ (+40).",
			"charges": 0,
			"start_charges": 0,
			"max_charges": 2,
			"auto_refill": false,
			"cast_time": 2.6,
			"combat_allowed": false,
			"tint": Color(0.96, 0.72, 0.34),
		},
	]
	quick_slots = DEFAULT_QUICK_SLOTS.duplicate()
	belt_index = 0


func reset_fresh() -> void:
	hp = max_hp
	stamina = max_stamina
	focus = max_focus

	hp_core = get_core_max("hp") * BONFIRE_CORE_FLOOR_RATIO
	stamina_core = get_core_max("stamina") * BONFIRE_CORE_FLOOR_RATIO
	focus_core = 0.0
	hp_core_gold = 0.0
	stamina_core_gold = 0.0
	focus_core_gold = 0.0
	focus_break_cooldown = 0.0
	is_focus_depleted = false

	hp_hot_remaining = 0.0
	focus_hot_remaining = 0.0
	toxicity = 0.0
	_focus_cast_pause_timer = 0.0
	_status_decay_delay = 0.0
	_stamina_core_accum = 0.0

	gold = 40
	meat_count = 1
	herb_count = 1
	relic_unlocked = false
	stash = {
		"focus_salt": 0,
		"antidote": 0,
		"ash_resin": 0,
		"ration": 0,
		"north_candy": 0,
		"smoked_venison": 0,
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
	toxicity = 0.0
	hp_hot_remaining = 0.0
	focus_hot_remaining = 0.0
	if clear_oil_and_food:
		frost_resist_timer = 0.0
		antidote_immune_timer = 0.0
		oil_buff_timer = 0.0
		candy_buff_timer = 0.0


func get_core_max(kind: String) -> float:
	match kind:
		"hp":
			return max_hp * hp_core_capacity_mult
		"stamina":
			return max_stamina
		"focus":
			return max_focus
	return 100.0


func get_core_value(kind: String) -> float:
	match kind:
		"hp":
			return hp_core
		"stamina":
			return stamina_core
		"focus":
			return focus_core
	return 0.0


func get_core_gold(kind: String) -> float:
	match kind:
		"hp":
			return hp_core_gold
		"stamina":
			return stamina_core_gold
		"focus":
			return focus_core_gold
	return 0.0


func get_core_ratio(kind: String) -> float:
	return clampf(get_core_value(kind) / maxf(get_core_max(kind), 1.0), 0.0, 1.0)


func drain_core(kind: String, amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var rem := amount
	var gold_used := 0.0
	var core_used := 0.0
	match kind:
		"hp":
			if hp_core_gold > 0.0:
				gold_used = minf(rem, hp_core_gold)
				hp_core_gold -= gold_used
				rem -= gold_used
			if rem > 0.0 and hp_core > 0.0:
				core_used = minf(rem, hp_core)
				hp_core -= core_used
			return gold_used + core_used
		"stamina":
			if stamina_core_gold > 0.0:
				gold_used = minf(rem, stamina_core_gold)
				stamina_core_gold -= gold_used
				rem -= gold_used
			if rem > 0.0 and stamina_core > 0.0:
				core_used = minf(rem, stamina_core)
				stamina_core -= core_used
			return gold_used + core_used
		"focus":
			if focus_core_gold > 0.0:
				gold_used = minf(rem, focus_core_gold)
				focus_core_gold -= gold_used
				rem -= gold_used
			if rem > 0.0 and focus_core > 0.0:
				core_used = minf(rem, focus_core)
				focus_core -= core_used
			return gold_used + core_used
	return 0.0


func spend_stamina(amount: float) -> void:
	if amount <= 0.0:
		return
	stamina = maxf(0.0, stamina - amount)
	var mult := 1.40 if frost_active_timer > 0.0 else 1.0
	_stamina_core_accum += (amount * mult) / STAMINA_TO_CORE_DIVISOR
	if _stamina_core_accum >= 0.25:
		drain_core("stamina", _stamina_core_accum)
		_stamina_core_accum = 0.0


func spend_focus(amount: float) -> bool:
	if focus < amount:
		return false
	focus = maxf(0.0, focus - amount)
	_focus_cast_pause_timer = 3.0
	if focus <= 0.05:
		is_focus_depleted = true
	return true


func gain_focus(amount: float) -> void:
	if amount <= 0.0:
		return
	focus = minf(max_focus, focus + amount)
	if is_focus_depleted and focus >= FOCUS_DEPLETED_CLEAR_THRESHOLD:
		is_focus_depleted = false


func gain_focus_combat(amount: float) -> Dictionary:
	if amount <= 0.0:
		return {"overflow": 0.0, "core_filled_now": false}
	var was_ready := is_ultimate_ready()
	var eff := amount * (1.20 if focus_core_gold > 0.1 else 1.0)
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


func get_candy_damage_mult() -> float:
	return 1.25 if candy_buff_timer > 0.0 else 1.0


func get_block_stamina_mult() -> float:
	return 1.25 if is_focus_depleted else 1.0


func get_stamina_regen_rate(is_blocking: bool) -> float:
	var core_ratio := get_core_ratio("stamina")
	var core_mult := lerpf(0.50, 1.0, core_ratio)
	var base := 12.0 if is_blocking else 32.0
	var poison_mult := 0.60 if poison_active_timer > 0.0 else 1.0
	var depleted_mult := 0.72 if is_focus_depleted else 1.0
	return base * core_mult * poison_mult * depleted_mult


func get_stamina_regen_delay_mult() -> float:
	var core_ratio := get_core_ratio("stamina")
	return lerpf(1.35, 1.0, core_ratio)


func get_move_speed_mult() -> float:
	return 0.75 if frost_active_timer > 0.0 else 1.0


func get_phys_damage_taken_mult() -> float:
	return 1.20 if frost_active_timer > 0.0 else 1.0


func tick(delta: float, in_combat: bool, is_casting_focus: bool) -> Dictionary:
	var events: Array[String] = []
	var died := false

	if _focus_cast_pause_timer > 0.0:
		_focus_cast_pause_timer = maxf(0.0, _focus_cast_pause_timer - delta)
	if focus_break_cooldown > 0.0:
		focus_break_cooldown = maxf(0.0, focus_break_cooldown - delta)

	if toxicity > 0.0:
		toxicity = maxf(0.0, toxicity - TOXICITY_DECAY_PER_SEC * delta)

	if frost_resist_timer > 0.0:
		frost_resist_timer = maxf(0.0, frost_resist_timer - delta)
	if antidote_immune_timer > 0.0:
		antidote_immune_timer = maxf(0.0, antidote_immune_timer - delta)
	if oil_buff_timer > 0.0:
		oil_buff_timer = maxf(0.0, oil_buff_timer - delta)
	if candy_buff_timer > 0.0:
		candy_buff_timer = maxf(0.0, candy_buff_timer - delta)

	if frost_active_timer > 0.0:
		frost_active_timer = maxf(0.0, frost_active_timer - delta)
	if bleed_active_timer > 0.0:
		bleed_active_timer = maxf(0.0, bleed_active_timer - delta)
		hp = maxf(0.0, hp - 1.5 * delta)
	if poison_active_timer > 0.0:
		poison_active_timer = maxf(0.0, poison_active_timer - delta)
		hp = maxf(0.0, hp - 3.0 * delta)

	if _status_decay_delay > 0.0:
		_status_decay_delay -= delta
	else:
		stun_buildup = maxf(0.0, stun_buildup - STATUS_DECAY_PER_SEC * delta)
		frost_buildup = maxf(0.0, frost_buildup - STATUS_DECAY_PER_SEC * delta)
		bleed_buildup = maxf(0.0, bleed_buildup - STATUS_DECAY_PER_SEC * delta)
		poison_buildup = maxf(0.0, poison_buildup - STATUS_DECAY_PER_SEC * delta)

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

	if focus_hot_remaining > 0.0 and hp > 0.0:
		var need_f := maxf(0.0, max_focus - focus)
		if need_f <= 0.05:
			focus_hot_remaining = 0.0
		else:
			var step_f := minf(focus_hot_remaining, focus_hot_rate * delta)
			var gained_f := step_f
			if focus_hot_uses_core:
				gained_f = drain_core("focus", minf(step_f, need_f))
				if gained_f <= 0.001:
					focus_hot_remaining = 0.0
			focus = minf(max_focus, focus + gained_f)
			focus_hot_remaining = maxf(0.0, focus_hot_remaining - step_f)

	if not in_combat and hp > 0.0:
		if focus < max_focus and focus_hot_remaining <= 0.0:
			focus = minf(max_focus, focus + 2.5 * delta)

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
	if focus_hot_remaining > 0.1:
		focus_hot_remaining = 0.0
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
		# Sekiro-style swap if item is already equipped in another quick slot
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
	var total := int(item.get("charges", 0)) + int(stash.get(item_id, 0))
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
		return {"ok": false, "msg": "", "toxicity_procced": false}
	var charges := int(target_item.get("charges", 0))
	var stored := int(stash.get(item_id, 0))
	if charges <= 0 and stored <= 0:
		return {"ok": false, "msg": "Нет зарядов", "toxicity_procced": false}
	if in_combat and not bool(target_item.get("combat_allowed", true)):
		return {"ok": false, "msg": "Нельзя есть в бою", "toxicity_procced": false}

	if charges > 0:
		target_item["charges"] = charges - 1
	else:
		stash[item_id] = stored - 1
	var msg := ""
	var tox_proc := false

	match item_id:
		"bandage":
			bleed_active_timer = 0.0
			bleed_buildup = 0.0
			var avail := hp_core + hp_core_gold
			if avail > 1.0:
				hp_hot_remaining = minf(45.0, avail)
				hp_hot_uses_core = true
				hp_hot_rate = hp_hot_remaining / 4.5
				msg = "Перевязка: HoT +%.0f HP" % hp_hot_remaining
			else:
				hp_hot_remaining = 45.0 * 0.25
				hp_hot_uses_core = false
				hp_hot_rate = hp_hot_remaining / 4.5
				msg = "Ядро пусто — слабый адреналин (+11 HP)"
			tox_proc = _add_toxicity(25.0)
		"focus_salt":
			var avail_f := focus_core + focus_core_gold
			if avail_f > 1.0:
				focus_hot_remaining = minf(45.0, avail_f)
				focus_hot_uses_core = true
				focus_hot_rate = focus_hot_remaining / 3.0
				msg = "Соль ОК: +%.0f ОК из Ядра" % focus_hot_remaining
			else:
				focus_hot_remaining = 25.0
				focus_hot_uses_core = false
				focus_hot_rate = focus_hot_remaining / 3.0
				msg = "Соль ОК: прилив ясности (+25 ОК)"
			tox_proc = _add_toxicity(35.0)
		"antidote":
			poison_active_timer = 0.0
			poison_buildup = 0.0
			frost_active_timer = 0.0
			frost_buildup = 0.0
			antidote_immune_timer = 15.0
			msg = "Антидот: статусы сняты (иммунитет 15с)"
			tox_proc = _add_toxicity(35.0)
		"ash_resin":
			oil_buff_timer = 30.0
			msg = "Смола Пепла: клинок воспламенён (30с)"
		"ration":
			var max_hp_c := get_core_max("hp")
			var max_st_c := get_core_max("stamina")
			var max_fo_c := get_core_max("focus")
			hp_core = minf(max_hp_c, hp_core + max_hp_c * 0.35)
			stamina_core = minf(max_st_c, stamina_core + max_st_c * 0.35)
			if focus_core < max_fo_c * 0.75:
				focus_core = minf(max_fo_c * 0.75, focus_core + max_fo_c * 0.25)
			msg = "Вяленый паёк: Ядра ОЗ/Стам +35%, Ядро ОК (до 75%)"
		"north_candy":
			var max_st := get_core_max("stamina")
			stamina_core = minf(max_st, stamina_core + max_st * 0.30)
			candy_buff_timer = 25.0
			msg = "Северный леденец: Ядро Стам +30%, +25% урона/стойки (25с)"
		"smoked_venison":
			var max_hpc := get_core_max("hp")
			var max_stc := get_core_max("stamina")
			hp_core = minf(max_hpc, hp_core + max_hpc * 0.65)
			stamina_core = minf(max_stc, stamina_core + max_stc * 0.65)
			hp_core_gold = maxf(hp_core_gold, 40.0)
			msg = "Копчёная оленина: Ядра ОЗ/Стам +65% + Золотой буфер ОЗ"

	return {"ok": true, "msg": msg, "toxicity_procced": tox_proc}


func _add_toxicity(amount: float) -> bool:
	toxicity = minf(120.0, toxicity + amount)
	if toxicity >= 100.0:
		toxicity = 35.0
		poison_active_timer = 12.0
		poison_buildup = 0.0
		return true
	return false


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
	stamina = max_stamina
	focus = max_focus
	is_focus_depleted = false
	focus_break_cooldown = 0.0

	hp_core = maxf(hp_core, get_core_max("hp") * BONFIRE_CORE_FLOOR_RATIO)
	stamina_core = maxf(stamina_core, get_core_max("stamina") * BONFIRE_CORE_FLOOR_RATIO)
	focus_core = maxf(focus_core, get_core_max("focus") * BONFIRE_CORE_FLOOR_RATIO)
	_refill_belt_from_stash()


func add_loot(rewards: Dictionary) -> String:
	var parts: Array[String] = []
	var g := int(rewards.get("gold", 0))
	if g > 0:
		gold += g
		parts.append("+%d Золота" % g)
	var m := int(rewards.get("meat", 0))
	if m > 0:
		meat_count += m
		parts.append("Оленина ×%d" % m)
	var hb := int(rewards.get("herb", 0))
	if hb > 0:
		herb_count += hb
		parts.append("Травы ×%d" % hb)
	if bool(rewards.get("relic", false)):
		relic_unlocked = true
		parts.append("Реликвия Мага [E]")

	for item in belt_items:
		var iid := str(item.get("id", ""))
		var amt := int(rewards.get(iid, 0))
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


func get_merchant_catalog() -> Array[Dictionary]:
	return [
		{"id": "north_candy", "name": "Северный леденец", "price": 30, "icon": "item_north_candy", "desc": "Можно в бою: +30% Ядро Стам, +25% урона/стойки (25с)"},
		{"id": "smoked_venison", "name": "Копчёная оленина", "price": 35, "icon": "meal_venison", "desc": "Вне боя: +65% Ядра ОЗ/Стам + Золотой буфер ОЗ"},
		{"id": "ration", "name": "Вяленый паёк", "price": 25, "icon": "item_ration", "desc": "Вне боя: +35% к Ядрам ОЗ/Стам и +25% Ядро ОК"},
		{"id": "focus_salt", "name": "Соль Концентрации", "price": 30, "icon": "item_focus_salt", "desc": "Восстанавливает шкалу ОК из Ядра ОК"},
		{"id": "antidote", "name": "Северный антидот", "price": 25, "icon": "item_antidote", "desc": "Снимает Яд и Обморожение (+иммунитет 15с)"},
		{"id": "ash_resin", "name": "Смола Пепла", "price": 30, "icon": "item_ash_resin", "desc": "+20% урона клинку на 30с"},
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
	hp_core_gold = 0.0
	stamina_core_gold = 0.0
	focus_core_gold = 0.0
	hp_core = get_core_max("hp") * BONFIRE_CORE_FLOOR_RATIO
	stamina_core = get_core_max("stamina") * BONFIRE_CORE_FLOOR_RATIO
	focus_core = 0.0
	focus_break_cooldown = 0.0
	is_focus_depleted = false
	hp = max_hp
	stamina = max_stamina
	focus = max_focus
	_refill_belt_from_stash()
