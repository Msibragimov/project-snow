class_name EnemyBase2D
extends CharacterBody2D

## Что случилось в бою. Слушает узел "Fx": он решает, какие искры и звуки дать.
signal combat_event(event: StringName, data: Dictionary)

enum AIState {
	IDLE_PATROL,
	CHASE,
	STRAFE,
	GUARD,
	EVADE,
	WINDUP,
	ATTACK_ACTIVE,
	RECOVERY,
	STAGGER,
	STUNNED,
	POSTURE_BROKEN,
	DEAD
}

@export var max_hp: float = 85.0
@export var max_posture: float = 80.0
@export var max_stun: float = 100.0
@export var gold_reward: int = 25

var hp: float = 85.0
var posture: float = 0.0
var stun_buildup: float = 0.0
var is_alerted: bool = false
var killed_by_execution: bool = false

@onready var rig: SpriteRig2D = $Rig
var player_ref: Node2D
# Храним как Variant, чтобы освобождённый страж никогда не вызвал ошибку типа Node2D в Godot 4.
var aggro_target: Variant = null
var spawn_pos: Vector2 = Vector2.ZERO

@onready var _col_shape: CollisionShape2D = $CollisionShape2D
var _facing: Vector2 = Vector2(-0.5, 0.5).normalized()
var _state: int = AIState.IDLE_PATROL
var _state_timer: float = 0.0
var _posture_decay_delay: float = 0.0
var _stun_decay_delay: float = 0.0
var _attack_cooldown: float = 0.65
var _strafe_dir: float = 1.0
var _did_hit_this_swing: bool = false
var _windup_duration: float = 0.45
var _patrol_origin: Vector2 = Vector2.ZERO
var _patrol_angle: float = 0.0
var _guard_hits: int = 0
var _pressure_reset_timer: float = 0.0
var _def_cooldown: float = 0.0
var _rng := RandomNumberGenerator.new()

# Колебание (универсально для всех классов): 3 идеальных парирования подряд
# ломают волю врага — нет гиперброни, потеря Стойки ×2. Цифры — на плейтест.
const WAVER_DURATION: float = 6.0
const WAVER_POSTURE_MULT: float = 2.0
var waver_timer: float = 0.0
var exposed_timer: float = 0.0  # Промахнулся по идеально уклонившемуся герою и открыт.
var _waver_fx_timer: float = 0.0

# Статусы на враге (RULES.md → «Статусы»): шкала 0..100 копится от ударов,
# оружия, навыков и предметов; при заполнении — эффект. Оглушение живёт отдельно (stun_buildup).
#  bleed  — разовый урон 16% max HP (не больше 40)
#  frost  — 4с: скорость ×0.55, урон по Стойке ×1.3
#  poison — 6с: урон 3% max HP/с (не больше 4/с)
#  burn   — 4с: 5 урона/с, Стойка не восстанавливается
const STATUS_IDS: Array[String] = ["bleed", "frost", "poison", "burn"]
const STATUS_DECAY_PER_SEC: float = 10.0
const STATUS_COLORS: Dictionary = {
	"bleed": Color(0.86, 0.16, 0.16),
	"frost": Color(0.55, 0.88, 1.0),
	"poison": Color(0.50, 0.86, 0.34),
	"burn": Color(1.0, 0.52, 0.18),
}
@export var status_resist: float = 1.0
var status_build: Dictionary = {}
var status_timers: Dictionary = {}
var _status_decay_delay: float = 0.0
# Дым (Дымовая Завеса / шашка): враг не видит игрока, пока таймер идёт или пока его не ударят.
var blind_timer: float = 0.0
# Проклятый Серп (Некромант): снижение защиты (-10% => входящий урон ×1.10) и минутное отравление (10% макс. ОЗ за 60с).
var defense_shred_pct: float = 0.0
var defense_shred_timer: float = 0.0
var cursed_poison_timer: float = 0.0
var cursed_poison_dps: float = 0.0

# Тренировка: песочница заменяет решения врага простым заданием. В игре всегда NONE.
# Замах, удар, оглушение и урон при этом остаются настоящими.
enum Drill { NONE, STAND, GUARD, ATTACK }
const DRILL_PAUSE_SEC: float = 1.0
const DRILL_CALM_DISTANCE: float = 130.0
var drill_mode: Drill = Drill.NONE
var drill_attack: int = 0  # Какой удар повторять: MobAttackKind или AttackKind врага.
var _drill_wait: float = 0.0


func _event(event: StringName, data: Dictionary = {}) -> void:
	combat_event.emit(event, data)


func is_dead() -> bool:
	return _state == AIState.DEAD


func is_posture_broken() -> bool:
	return _state == AIState.POSTURE_BROKEN


func is_stunned() -> bool:
	return _state == AIState.STUNNED


func is_guarding() -> bool:
	return _state == AIState.GUARD


func is_wavering() -> bool:
	return waver_timer > 0.0 and _state != AIState.DEAD


func is_exposed() -> bool:
	return exposed_timer > 0.0 and _state != AIState.DEAD


## Умеет ли враг прямо сейчас увернуться от контратаки. Такого уклонение не открывает.
func can_slip_counter() -> bool:
	return false


## Герой идеально уклонился от удара: враг открыт, не защищается, контратака его сбивает.
## Возвращает false, если враг остаётся при своей защите.
func expose(duration: float) -> bool:
	if _state == AIState.DEAD or can_slip_counter():
		return false
	exposed_timer = maxf(exposed_timer, duration)
	_def_cooldown = maxf(_def_cooldown, duration)
	return true


func apply_waver(duration: float = WAVER_DURATION) -> void:
	if _state == AIState.DEAD:
		return
	waver_timer = maxf(waver_timer, duration)
	_waver_fx_timer = 0.0
	_event(&"waver_started")


## Множитель урона по Стойке (Колебание ×2, Обморожение ×1.3).
func waver_posture_mult() -> float:
	var m := WAVER_POSTURE_MULT if is_wavering() else 1.0
	if has_status("frost"):
		m *= 1.3
	return m


func apply_smoke_blind(duration: float) -> void:
	if _state == AIState.DEAD:
		return
	blind_timer = maxf(blind_timer, duration)
	is_alerted = false
	aggro_target = null
	if _state == AIState.CHASE or _state == AIState.STRAFE or _state == AIState.GUARD or _state == AIState.RECOVERY:
		_state = AIState.IDLE_PATROL
	_event(&"smoke_blinded")


func _is_target_alive(t: Variant) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if not (t is Node2D):
		return false
	var node := t as Node2D
	if not node.is_inside_tree() or node.is_queued_for_deletion():
		return false
	if node is Player2D:
		return int(node.get("_state")) != Player2D.State.DEAD
	if node.has_method("is_dead"):
		return not bool(node.call("is_dead"))
	return true


func _get_valid_aggro() -> Node2D:
	if _is_target_alive(aggro_target):
		return aggro_target as Node2D
	aggro_target = null
	return null


## Сбрасывает агр, если указанный узел погиб или был отозван.
func clear_aggro_if(node: Variant) -> void:
	if aggro_target == null or not is_instance_valid(aggro_target) or aggro_target == node:
		aggro_target = null


## Призванный страж ударил этого врага: враг переагривается на него (манекена с player_ref == null не будит).
func on_hit_by_summon(summon: Variant) -> void:
	if _state == AIState.DEAD or drill_mode != Drill.NONE:
		return
	if player_ref == null or not is_instance_valid(player_ref):
		return
	if _is_target_alive(summon):
		aggro_target = summon
		is_alerted = true
		if _state == AIState.IDLE_PATROL:
			_state = AIState.CHASE


## Активная цель боя: игрок или ближайший живой призванный воин (с небольшим гистерезисом).
func get_combat_target(max_dist: float = 280.0) -> Node2D:
	if player_ref == null or not is_instance_valid(player_ref):
		aggro_target = null
		return null
	var cur_aggro := _get_valid_aggro()
	var best: Node2D = null
	var best_score: float = max_dist
	if _is_target_alive(player_ref):
		var d_pl := IsoMath.iso_distance(global_position, player_ref.global_position)
		var sc_pl := d_pl - (18.0 if cur_aggro == player_ref else 0.0)
		if d_pl <= max_dist and sc_pl < best_score:
			best_score = sc_pl
			best = player_ref
	if is_inside_tree():
		for s in get_tree().get_nodes_in_group("player_summon"):
			if not _is_target_alive(s):
				continue
			var summon := s as Node2D
			if summon.has_method("is_emerging") and bool(summon.call("is_emerging")):
				continue
			var d_s := IsoMath.iso_distance(global_position, summon.global_position)
			var sc_s := d_s - (18.0 if cur_aggro == summon else 0.0)
			if d_s <= max_dist and sc_s < best_score:
				best_score = sc_s
				best = summon
	aggro_target = best
	return best


## Возвращает текущую живую цель без лишнего переключения, либо подбирает ближайшую.
func _active_target() -> Node2D:
	var cur := _get_valid_aggro()
	if cur != null:
		return cur
	return get_combat_target(280.0)


## Проверка видимости из патруля: игрок (с учётом стелса) или призванный воин.
func _find_visible_target(base_sight: float, stealth_sight: float, back_stealth_dist: float) -> Node2D:
	if blind_timer > 0.0 or player_ref == null or not is_instance_valid(player_ref):
		return null
	var best: Node2D = null
	var best_dist: float = INF
	if _is_target_alive(player_ref):
		var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
		var player_stealth := bool(player_ref.get("is_stealth"))
		var sight_range := stealth_sight if player_stealth else base_sight
		if dist <= sight_range:
			var to_pl := Vector2(player_ref.global_position.x - global_position.x, (player_ref.global_position.y - global_position.y) * 2.0).normalized()
			var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
			if not player_stealth or fwd.dot(to_pl) >= 0.05 or dist < back_stealth_dist:
				best_dist = dist
				best = player_ref
	if is_inside_tree():
		for s in get_tree().get_nodes_in_group("player_summon"):
			if not _is_target_alive(s):
				continue
			var summon := s as Node2D
			if summon.has_method("is_emerging") and bool(summon.call("is_emerging")):
				continue
			var d_s := IsoMath.iso_distance(global_position, summon.global_position)
			if d_s <= base_sight and d_s < best_dist:
				best_dist = d_s
				best = summon
	return best


const STATUS_NAMES: Dictionary = {"bleed": "КРОВЬ", "frost": "ИНЕЙ", "poison": "ЯД", "burn": "ГОРИТ"}


## Текст для полоски врага: активный статус, иначе самая полная шкала (>10%).
func get_status_display() -> Dictionary:
	for id in STATUS_IDS:
		if has_status(id):
			return {"text": "%s %.0fс" % [STATUS_NAMES[id], float(status_timers[id])], "col": STATUS_COLORS[id]}
	var best := ""
	var best_v := 10.0
	for id in status_build.keys():
		if float(status_build[id]) > best_v:
			best_v = float(status_build[id])
			best = str(id)
	if best != "":
		return {"text": "%s %d%%" % [STATUS_NAMES[best], int(best_v)], "col": STATUS_COLORS[best]}
	if defense_shred_timer > 0.0 or cursed_poison_timer > 0.0:
		var parts: Array[String] = []
		if defense_shred_timer > 0.0:
			parts.append("ЗАЩ -%d%%" % roundi(defense_shred_pct * 100.0))
		if cursed_poison_timer > 0.0:
			parts.append("ЯД %.0fс" % cursed_poison_timer)
		return {"text": " · ".join(parts), "col": Color(0.46, 0.78, 0.96)}
	if blind_timer > 0.0:
		return {"text": "В ДЫМУ", "col": Color(0.74, 0.74, 0.80)}
	return {}


func apply_defense_shred(pct: float, duration: float) -> void:
	if _state == AIState.DEAD or pct <= 0.0 or duration <= 0.0:
		return
	defense_shred_pct = maxf(defense_shred_pct, pct)
	defense_shred_timer = maxf(defense_shred_timer, duration)


func apply_cursed_poison(total_max_hp_pct: float, duration: float) -> void:
	if _state == AIState.DEAD or total_max_hp_pct <= 0.0 or duration <= 0.0:
		return
	cursed_poison_timer = maxf(cursed_poison_timer, duration)
	cursed_poison_dps = maxf(cursed_poison_dps, (max_hp * total_max_hp_pct) / maxf(duration, 0.01))


func damage_taken_mult() -> float:
	return 1.0 + defense_shred_pct if defense_shred_timer > 0.0 else 1.0


func has_status(id: String) -> bool:
	return float(status_timers.get(id, 0.0)) > 0.0


## Множитель скорости движения от статусов (Обморожение).
func status_speed_mult() -> float:
	return 0.55 if has_status("frost") else 1.0


## Копит статус; true — шкала заполнилась и эффект сработал.
func add_status_buildup(id: String, amount: float) -> bool:
	if _state == AIState.DEAD or amount <= 0.0 or not STATUS_IDS.has(id):
		return false
	_status_decay_delay = 2.5
	var v := float(status_build.get(id, 0.0)) + amount * status_resist
	if v < 100.0:
		status_build[id] = v
		return false
	status_build[id] = 0.0
	_event(&"status_procced", {"tint": STATUS_COLORS.get(id, Color.WHITE)})
	match id:
		"bleed":
			hp = maxf(0.0, hp - minf(40.0, max_hp * 0.16))
			if hp <= 0.0:
				_die()
		"frost":
			status_timers[id] = 4.0
		"poison":
			status_timers[id] = 6.0
		"burn":
			status_timers[id] = 4.0
	return true


## Статус сразу, как от полной шкалы (песочница).
func force_status(id: String) -> void:
	if id != "stun":
		add_status_buildup(id, 100.0 / maxf(status_resist, 0.01))
	elif _state != AIState.DEAD and _state != AIState.POSTURE_BROKEN:
		_state = AIState.STUNNED
		_state_timer = 1.6
		_event(&"stun_procced", {"blocked": false})


func clear_statuses() -> void:
	status_build.clear()
	status_timers.clear()
	stun_buildup = 0.0
	defense_shred_pct = 0.0
	defense_shred_timer = 0.0
	cursed_poison_timer = 0.0
	cursed_poison_dps = 0.0
	if _state == AIState.STUNNED:
		_state = AIState.CHASE


func _tick_statuses(delta: float) -> void:
	if blind_timer > 0.0:
		blind_timer = maxf(0.0, blind_timer - delta)
	if defense_shred_timer > 0.0:
		defense_shred_timer = maxf(0.0, defense_shred_timer - delta)
		if defense_shred_timer <= 0.0:
			defense_shred_pct = 0.0
	if cursed_poison_timer > 0.0:
		cursed_poison_timer = maxf(0.0, cursed_poison_timer - delta)
		if cursed_poison_dps > 0.0 and hp > 0.0:
			hp = maxf(0.0, hp - cursed_poison_dps * delta)
			if hp <= 0.0:
				_die()
				return
		if cursed_poison_timer <= 0.0:
			cursed_poison_dps = 0.0
	for id in STATUS_IDS:
		var t := float(status_timers.get(id, 0.0))
		if t <= 0.0:
			continue
		status_timers[id] = maxf(0.0, t - delta)
		var dps := 0.0
		if id == "poison":
			dps = minf(4.0, max_hp * 0.03)
		elif id == "burn":
			dps = 5.0
		if dps > 0.0 and hp > 0.0:
			hp = maxf(0.0, hp - dps * delta)
			if hp <= 0.0:
				_die()
				return
	if _status_decay_delay > 0.0:
		_status_decay_delay -= delta
	else:
		for id in status_build.keys():
			status_build[id] = maxf(0.0, float(status_build[id]) - STATUS_DECAY_PER_SEC * delta)


# ------------------------------------------------------------------ чем и куда бьёт

## Дальность, рывок и «пробивает ли блок» для текущего удара. Их берёт и сам удар, и
## разметка зоны (get_attack_view), поэтому картинка не расходится с боем.
func _attack_reach() -> float:
	return 0.0


func _attack_lunge() -> float:
	return 0.0


func _attack_active_time() -> float:
	return 0.18


func _attack_is_perilous() -> bool:
	return false


func _attack_is_ranged() -> bool:
	return false


## Сколько ударов в серии осталось, считая этот.
func _attack_hits_left() -> int:
	return 1


func _windup_progress() -> float:
	return 1.0 - clampf(_state_timer / maxf(_windup_duration, 0.01), 0.0, 1.0)


## Всё, что нужно нарисовать про удар. Пусто — враг сейчас не бьёт. На бой не влияет.
func get_attack_view() -> Dictionary:
	if _state != AIState.WINDUP and _state != AIState.ATTACK_ACTIVE:
		return {}
	var active := _state == AIState.ATTACK_ACTIVE
	var total := _attack_active_time()
	var done := 1.0 - clampf(_state_timer / total, 0.0, 1.0) if active else 0.0
	# Рывок за удар слабеет с 100% до 40%: это путь, который врагу осталось проехать.
	var path := _attack_lunge() * total * ((1.0 - done) - 0.3 * (1.0 - done * done))
	return {
		"active": active,
		"progress": 1.0 if active else _windup_progress(),
		"time_left": 0.0 if active else maxf(0.0, _state_timer),
		"reach": _attack_reach(),
		"lunge": IsoMath.screen_dir_to_iso_velocity(_facing, path),
		"perilous": _attack_is_perilous(),
		"ranged": _attack_is_ranged(),
		"hits_left": _attack_hits_left(),
	}


## Достанет ли текущий удар эту точку, с учётом рывка врага. Дальний бой — у снаряда.
func threatens(point: Vector2) -> bool:
	var view := get_attack_view()
	if view.is_empty() or bool(view["ranged"]) or (bool(view["active"]) and _did_hit_this_swing):
		return false
	var lunge: Vector2 = view["lunge"]
	var path := Vector2(lunge.x, lunge.y * 2.0)
	var offset := point - global_position
	offset.y *= 2.0
	var from := Geometry2D.get_closest_point_to_segment(offset, Vector2.ZERO, path)
	var gap := offset - from
	var in_front := gap.length() < 16.0 or Vector2(_facing.x, _facing.y * 2.0).normalized().dot(gap.normalized()) >= -0.05
	return gap.length() <= float(view["reach"]) and in_front


## Идёт ли ближний удар. Нужен, чтобы отличить клинок от снаряда того же врага.
func is_swinging() -> bool:
	return _state == AIState.ATTACK_ACTIVE and not _attack_is_ranged()


## Белый контур зоны: до удара осталось не больше окна парирования.
func is_strike_imminent() -> bool:
	return is_swinging() or (_state == AIState.WINDUP and float(get_attack_view()["time_left"]) <= DefenseProfiles2D.PARRY_WINDOW_SEC)


func can_be_backstabbed(attacker_pos: Vector2) -> bool:
	if _state == AIState.DEAD:
		return false
	var to_attacker := Vector2(attacker_pos.x - global_position.x, (attacker_pos.y - global_position.y) * 2.0).normalized()
	var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
	return fwd.dot(to_attacker) < -0.35 and not is_alerted


func _posture_decay_rate() -> float:
	var hp_ratio := hp / maxf(max_hp, 1.0)
	if hp_ratio > 0.70:
		return 10.0 * 1.65
	elif hp_ratio >= 0.35:
		return 10.0
	return 10.0 * 0.35


func _tick_common_timers(delta: float) -> void:
	_tick_statuses(delta)
	if _state == AIState.DEAD:
		return
	if _posture_decay_delay > 0.0:
		_posture_decay_delay -= delta
	elif _state != AIState.POSTURE_BROKEN and not has_status("burn"):
		posture = maxf(0.0, posture - _posture_decay_rate() * delta)

	if _stun_decay_delay > 0.0:
		_stun_decay_delay -= delta
	elif _state != AIState.STUNNED:
		stun_buildup = maxf(0.0, stun_buildup - 12.0 * delta)

	if _attack_cooldown > 0.0:
		_attack_cooldown -= delta
	if _def_cooldown > 0.0:
		_def_cooldown -= delta
	if _pressure_reset_timer > 0.0:
		_pressure_reset_timer -= delta
		if _pressure_reset_timer <= 0.0:
			_guard_hits = 0
	exposed_timer = maxf(0.0, exposed_timer - delta)
	if waver_timer > 0.0:
		waver_timer = maxf(0.0, waver_timer - delta)
		_waver_fx_timer -= delta
		if _waver_fx_timer <= 0.0:
			_waver_fx_timer = 0.55
			_event(&"waver_pulse")


func _process_disabled_states(delta: float) -> bool:
	match _state:
		AIState.STAGGER:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
			rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = AIState.CHASE
			return true
		AIState.STUNNED:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
			rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = AIState.CHASE
			return true
		AIState.POSTURE_BROKEN:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
			rig.set_pose("kneel", _facing, -1.0, 0.0, delta)
			if _state_timer <= 0.0:
				posture = max_posture * 0.40
				_state = AIState.CHASE
			return true
	return false


## true — решение за этот тик принято заданием, обычный ИИ пропускается.
func _process_drill(delta: float) -> bool:
	if drill_mode == Drill.NONE or player_ref == null or not is_instance_valid(player_ref):
		return false
	if _state == AIState.WINDUP or _state == AIState.ATTACK_ACTIVE or _state == AIState.RECOVERY:
		return false
	if _state == AIState.EVADE and _state_timer > delta:
		return false

	var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
	velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
	if drill_mode == Drill.STAND or int(player_ref.get("_state")) == Player2D.State.DEAD:
		_state = AIState.IDLE_PATROL
		_def_cooldown = 2.0  # Не блокирует и не уворачивается.
		if dist > DRILL_CALM_DISTANCE:
			is_alerted = false
		rig.set_pose("idle", _facing, -1.0, 0.0, delta)
		return true

	is_alerted = true
	_facing = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)
	_state = AIState.CHASE
	if drill_mode == Drill.GUARD:
		_guard_hits = 0  # Без ответного удара после серии блоков.
		if _can_hold_guard():
			_state = AIState.GUARD
			_state_timer = 0.5
			rig.set_pose("block", _facing, -1.0, -28.0, delta)
		else:
			rig.set_pose("idle", _facing, -1.0, 0.0, delta)
		return true

	_def_cooldown = 2.0
	_drill_wait -= delta
	if dist > _drill_reach():
		velocity = IsoMath.screen_dir_to_iso_velocity(_facing, 62.0)
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	elif _drill_wait <= 0.0:
		_drill_wait = DRILL_PAUSE_SEC
		_start_drill_attack()
	else:
		rig.set_pose("idle", _facing, -1.0, 0.0, delta)
	return true


func _can_hold_guard() -> bool:
	return false


## С какого расстояния бить в тренировке.
func _drill_reach() -> float:
	return 38.0


func _start_drill_attack() -> void:
	pass


func _apply_frontal_guard_block(
	damage: float,
	posture_dmg: float,
	stun_add: float,
	push_dir: Vector2,
	atk: CombatTypes.AttackData,
	posture_delay: float,
	stun_dur: float,
	posture_block_mult: float = 0.70
) -> Dictionary:
	hp = maxf(0.0, hp - damage * damage_taken_mult() * 0.15)
	posture = minf(max_posture, posture + posture_dmg * posture_block_mult * waver_posture_mult())
	_posture_decay_delay = posture_delay
	_event(&"guard_hit")
	velocity = IsoMath.screen_dir_to_iso_velocity(push_dir, atk.knockback * 0.45)

	if hp <= 0.0:
		_die()
		return {"broken": false, "stun_procced": false, "blocked": true}

	var blk_stun := false
	if stun_add > 0.0:
		stun_buildup = minf(max_stun, stun_buildup + stun_add * 0.35)
		_stun_decay_delay = 2.5
		if stun_buildup >= max_stun:
			stun_buildup = 0.0
			blk_stun = true
			posture = minf(max_posture, posture + 25.0)
			_event(&"stun_procced", {"blocked": true})

	if posture >= max_posture:
		_trigger_posture_break()
		return {"broken": true, "stun_procced": blk_stun, "blocked": true}

	if blk_stun:
		_state = AIState.STUNNED
		_state_timer = stun_dur
		return {"broken": false, "stun_procced": true, "blocked": true}

	return {"broken": false, "stun_procced": false, "blocked": true}


func _apply_direct_damage_and_statuses(
	damage: float,
	posture_dmg: float,
	stun_add: float,
	push_dir: Vector2,
	atk: CombatTypes.AttackData,
	guard_crushed: bool,
	posture_delay: float,
	stun_dur: float,
	allow_stagger: bool,
	stagger_dur: float
) -> Dictionary:
	var eff_posture := posture_dmg * (1.45 if guard_crushed else 1.0) * waver_posture_mult()
	var eff_stun := stun_add * (1.25 if guard_crushed else 1.0)

	hp = maxf(0.0, hp - damage * damage_taken_mult())
	posture = minf(max_posture, posture + eff_posture)
	_posture_decay_delay = posture_delay

	_event(&"damaged", {"guard_crushed": guard_crushed})
	velocity = IsoMath.screen_dir_to_iso_velocity(push_dir, atk.knockback)

	if hp <= 0.0:
		killed_by_execution = atk.is_riposte or atk.is_backstab
		_die()
		return {"broken": false, "stun_procced": false, "guard_crushed": guard_crushed}

	if atk.is_riposte or atk.is_backstab:
		posture = 0.0
		_state = AIState.STAGGER
		_state_timer = 0.44
		return {"broken": false, "stun_procced": false, "guard_crushed": guard_crushed}

	var stun_procced := false
	if eff_stun > 0.0:
		stun_buildup = minf(max_stun, stun_buildup + eff_stun)
		_stun_decay_delay = 2.5
		if stun_buildup >= max_stun:
			stun_buildup = 0.0
			stun_procced = true
			posture = minf(max_posture, posture + 25.0)
			_event(&"stun_procced", {"blocked": false})

	if posture >= max_posture:
		_trigger_posture_break()
		return {"broken": true, "stun_procced": stun_procced, "guard_crushed": guard_crushed}

	if stun_procced:
		_did_hit_this_swing = true
		_state = AIState.STUNNED
		_state_timer = stun_dur
		return {"broken": false, "stun_procced": true, "guard_crushed": guard_crushed}

	if allow_stagger and _state != AIState.POSTURE_BROKEN:
		_state = AIState.STAGGER
		_state_timer = stagger_dur
	return {"broken": false, "stun_procced": false, "guard_crushed": guard_crushed}


func _trigger_posture_break(break_dur: float = 2.6) -> void:
	posture = max_posture
	_did_hit_this_swing = true
	_state = AIState.POSTURE_BROKEN
	_state_timer = break_dur
	_event(&"posture_broken")


func _reset_common_state(p_spawn: Vector2, start_facing: Vector2) -> void:
	spawn_pos = p_spawn
	global_position = p_spawn
	reset_physics_interpolation()
	_patrol_origin = p_spawn
	velocity = Vector2.ZERO
	visible = true
	z_index = 0
	collision_layer = 4
	collision_mask = 1 | 2
	if _col_shape != null:
		_col_shape.disabled = false
	hp = max_hp
	posture = 0.0
	stun_buildup = 0.0
	is_alerted = false
	aggro_target = null
	killed_by_execution = false
	_facing = start_facing
	_state = AIState.IDLE_PATROL
	_state_timer = 0.0
	_guard_hits = 0
	_pressure_reset_timer = 0.0
	_def_cooldown = 0.0
	exposed_timer = 0.0
	waver_timer = 0.0
	status_build.clear()
	status_timers.clear()
	_status_decay_delay = 0.0
	blind_timer = 0.0
	defense_shred_pct = 0.0
	defense_shred_timer = 0.0
	cursed_poison_timer = 0.0
	cursed_poison_dps = 0.0
	rig.set_pose("idle", _facing, -1.0, 0.0, 0.0)


func _disable_corpse_physics() -> void:
	_state = AIState.DEAD
	is_alerted = false
	aggro_target = null
	waver_timer = 0.0
	status_timers.clear()
	status_build.clear()
	defense_shred_pct = 0.0
	defense_shred_timer = 0.0
	cursed_poison_timer = 0.0
	cursed_poison_dps = 0.0
	velocity = Vector2.ZERO
	z_index = -1
	collision_layer = 0
	collision_mask = 0
	if _col_shape != null:
		_col_shape.set_deferred("disabled", true)


func _die() -> void:
	_disable_corpse_physics()


## Механики-пассивы героя (Микири, Отскок, Толчок): сбить замах, прибавить Стойку.
func apply_passive_stagger(posture_add: float, stagger_dur: float, from_pos: Vector2) -> void:
	if _state == AIState.DEAD or _state == AIState.POSTURE_BROKEN:
		return
	posture = minf(max_posture, posture + posture_add * waver_posture_mult())
	_posture_decay_delay = 2.0
	_did_hit_this_swing = true
	var push := IsoMath.iso_dir_normalized(global_position - from_pos)
	velocity = IsoMath.screen_dir_to_iso_velocity(push, 130.0)
	if posture >= max_posture:
		_trigger_posture_break(2.6)
		return
	_state = AIState.STAGGER
	_state_timer = stagger_dur
	_event(&"passive_stagger")


func clear_status(id: String) -> void:
	status_build.erase(id)
	status_timers.erase(id)


## Волна возвращения из астрала: враги рядом с местом смерти ошеломлены и отброшены.
func astral_shockwave(from_pos: Vector2, stagger_dur: float = 1.2) -> void:
	if _state == AIState.DEAD:
		return
	var push := IsoMath.iso_dir_normalized(global_position - from_pos)
	velocity = IsoMath.screen_dir_to_iso_velocity(push, 150.0)
	_did_hit_this_swing = true
	_state = AIState.STAGGER
	_state_timer = stagger_dur
	_event(&"astral_shockwave")
