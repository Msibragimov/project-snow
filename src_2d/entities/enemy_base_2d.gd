@tool
class_name EnemyBase2D
extends CharacterBody2D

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

var rig: SpriteRig2D
var sfx: SfxSynth
var player_ref: Node2D
var spawn_pos: Vector2 = Vector2.ZERO

var _col_shape: CollisionShape2D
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


func _ensure_base_nodes(col_radius: float) -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 4
	collision_mask = 1 | 2
	_col_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _col_shape == null:
		_col_shape = CollisionShape2D.new()
		_col_shape.name = "CollisionShape2D"
		var shape := CircleShape2D.new()
		shape.radius = col_radius
		_col_shape.shape = shape
		_col_shape.position = Vector2(0.0, -2.0)
		add_child(_col_shape)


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


func apply_waver(duration: float = WAVER_DURATION) -> void:
	if _state == AIState.DEAD:
		return
	waver_timer = maxf(waver_timer, duration)
	_waver_fx_timer = 0.0
	if rig != null:
		rig.spawn_shockwave_ring(Color(1.0, 0.82, 0.32), 56.0, 0.40)
		rig.spawn_hit_burst(Color(1.0, 0.86, 0.40), 16)
	if sfx != null:
		sfx.play("focus_ready", 0.03, -2.0)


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
	if _state == AIState.CHASE or _state == AIState.STRAFE or _state == AIState.GUARD or _state == AIState.RECOVERY:
		_state = AIState.IDLE_PATROL
	if rig != null:
		rig.spawn_hit_burst(Color(0.66, 0.66, 0.74), 8)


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
	if blind_timer > 0.0:
		return {"text": "В ДЫМУ", "col": Color(0.74, 0.74, 0.80)}
	return {}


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
	var col: Color = STATUS_COLORS.get(id, Color.WHITE)
	if rig != null:
		rig.spawn_hit_burst(col, 14)
		rig.spawn_shockwave_ring(col, 30.0, 0.26)
	if sfx != null:
		sfx.play("status_proc", 0.04, -2.0)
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


func _tick_statuses(delta: float) -> void:
	if blind_timer > 0.0:
		blind_timer = maxf(0.0, blind_timer - delta)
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
	if waver_timer > 0.0:
		waver_timer = maxf(0.0, waver_timer - delta)
		_waver_fx_timer -= delta
		if _waver_fx_timer <= 0.0 and rig != null:
			_waver_fx_timer = 0.55
			rig.spawn_shockwave_ring(Color(1.0, 0.80, 0.30, 0.75), 26.0, 0.30)


func _process_disabled_states(delta: float) -> bool:
	match _state:
		AIState.STAGGER:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
			if rig != null:
				rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = AIState.CHASE
			return true
		AIState.STUNNED:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
			if rig != null:
				rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = AIState.CHASE
			return true
		AIState.POSTURE_BROKEN:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
			if rig != null:
				rig.set_pose("kneel", _facing, -1.0, 0.0, delta)
			if _state_timer <= 0.0:
				posture = max_posture * 0.40
				_state = AIState.CHASE
			return true
	return false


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
	hp = maxf(0.0, hp - damage * 0.15)
	posture = minf(max_posture, posture + posture_dmg * posture_block_mult * waver_posture_mult())
	_posture_decay_delay = posture_delay
	if rig != null:
		rig.spawn_parry_sparks()
	velocity = IsoMath.iso_move_velocity(push_dir, atk.knockback * 0.45)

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
			if rig != null:
				rig.spawn_hit_burst(Color(0.98, 0.80, 0.28), 12)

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

	hp = maxf(0.0, hp - damage)
	posture = minf(max_posture, posture + eff_posture)
	_posture_decay_delay = posture_delay

	if rig != null:
		rig.trigger_hit_flash(0.11)
		if guard_crushed:
			rig.spawn_parry_sparks()
		rig.spawn_hit_burst(Color(0.84, 0.22, 0.18), 10)
	velocity = IsoMath.iso_move_velocity(push_dir, atk.knockback)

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
			if rig != null:
				rig.spawn_hit_burst(Color(0.98, 0.80, 0.28), 14)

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
	if rig != null:
		rig.spawn_parry_sparks()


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
	killed_by_execution = false
	_facing = start_facing
	_state = AIState.IDLE_PATROL
	_state_timer = 0.0
	_guard_hits = 0
	_pressure_reset_timer = 0.0
	_def_cooldown = 0.0
	waver_timer = 0.0
	status_build.clear()
	status_timers.clear()
	_status_decay_delay = 0.0
	blind_timer = 0.0
	if rig != null:
		rig.set_pose("idle", _facing, -1.0, 0.0, 0.0)


func _disable_corpse_physics() -> void:
	_state = AIState.DEAD
	is_alerted = false
	waver_timer = 0.0
	status_timers.clear()
	status_build.clear()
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
	velocity = IsoMath.iso_move_velocity(push, 130.0)
	if posture >= max_posture:
		_trigger_posture_break(2.6)
		return
	_state = AIState.STAGGER
	_state_timer = stagger_dur
	if rig != null:
		rig.spawn_hit_burst(Color(1.0, 0.90, 0.60), 8)


func clear_status(id: String) -> void:
	status_build.erase(id)
	status_timers.erase(id)


## Волна возвращения из астрала: враги рядом с местом смерти ошеломлены и отброшены.
func astral_shockwave(from_pos: Vector2, stagger_dur: float = 1.2) -> void:
	if _state == AIState.DEAD:
		return
	var push := IsoMath.iso_dir_normalized(global_position - from_pos)
	velocity = IsoMath.iso_move_velocity(push, 150.0)
	_did_hit_this_swing = true
	_state = AIState.STAGGER
	_state_timer = stagger_dur
	if rig != null:
		rig.spawn_hit_burst(Color(0.72, 0.58, 1.0), 10)
