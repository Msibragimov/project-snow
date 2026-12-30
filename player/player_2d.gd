class_name Player2D
extends CharacterBody2D
## Герой: управление и бой. Автомат состояний — enum State, каждое состояние обслуживает
## своя функция _process_…, выбор — в _physics_process. Входящий удар: receive_enemy_attack().
## Рядом, отдельными узлами сцены player.tscn: Targeting (захват цели), Loadout (навыки и
## оружие), Fx (искры и звуки), Rig (спрайт). ОЗ, ОК, Рывки, пояс — resource_cores_2d.gd.

## Что случилось в бою. Слушает узел "Fx": он решает, какие искры и звуки дать.
signal combat_event(event: StringName, data: Dictionary)
signal hit_stop_requested(duration: float, shake_amount: float)
# Направленный «толчок» камеры (в пикселях мира), отдельно от тряски.
signal camera_kick_requested(direction: Vector2, strength: float)
signal player_died
signal combat_activity
signal weapon_changed(weapon_def: WeaponDb2D.WeaponDef)
signal hot_interrupted
signal toast_requested(text: String, tint: Color)
signal belt_changed
signal skills_changed
signal player_projectile_requested(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float, tint: Color, statuses: Array)
signal summon_soldiers_requested(count: int, force_resummon: bool)
signal summons_clear_requested(reset_charges: bool)
signal summon_support_requested(heal_pct: float, refund_charges: int, reason: String)
signal focus_command_issued(target: Node2D)

enum State {
	LOCOMOTION,
	ROLL,
	CHARGING_HEAVY,
	ATTACK_WINDUP,
	ATTACK_ACTIVE,
	ATTACK_RECOVERY,
	USING_ITEM,
	STAGGER,
	PARRY_STUNNED,
	DEAD
}

const MAX_HP: float = 100.0

const WALK_SPEED: float = 82.0
const SPRINT_SPEED: float = 130.0
const DEATH_ANIM_TIME: float = 1.1  # падение проигрывается до входа в дуэль (ASTRAL_ENTER_DELAY 1.3)
var _death_anim_t: float = 0.0
const STEALTH_SPEED: float = 48.0
const BLOCK_SPEED: float = 44.0
const ROLL_SPEED: float = 165.0
const PARRY_SPAM_RESET_SEC: float = 0.85
const COUNTER_WINDOW: float = 0.65
const GUARD_COUNTER_WINDOW: float = 0.45
const INPUT_BUFFER_WINDOW: float = 0.16
const STUN_DURATION: float = 0.9
const BLOCKED_STATUS_MULT: float = 0.35

var cores: ResourceCores2D = ResourceCores2D.new()

var hp: float:
	get:
		return cores.hp
	set(value):
		cores.hp = value

var focus: float:
	get:
		return cores.focus
	set(value):
		cores.focus = value

var is_stealth: bool = false
var is_blocking: bool = false
var empowered_strike: bool = false
var in_combat: bool = false
var in_ice_water: bool = false
var is_resting: bool = false
# Пустой Сосуд: Душа у Тени после проигранной дуэли. Навыки Q недоступны до Медитации.
var soul_in_shadow: bool = false
var lock_on_target: Node2D:
	get:
		return targeting.target
	set(value):
		targeting.target = value

# Память Тени (ShadowMemory2D): сюда пишутся привычки игрока. Назначает GameMain2D.
var habit_memory: ShadowMemory2D = null

# Колебание: N идеальных парирований подряд по одному врагу ломают его волю.
const WAVER_PARRIES_NEEDED: int = 3
const WAVER_CHAIN_TIMEOUT: float = 8.0
var _waver_chain_target: Node2D = null
var _waver_chain_count: int = 0
var _waver_chain_timer: float = 0.0

# Защитный стиль (DefenseProfiles2D): заряды Рывка, перекат, окно парирования, цена блока.
# Стиль меняется целиком через меню класса (C) → apply_class_style().
@export var defense_style: String = DefenseProfiles2D.DEFAULT_STYLE
var _defense: Dictionary = {}
# Сила текущей контратаки (множитель урона и Стойки) по профилю защиты.
var _counter_power: float = 1.0

var current_weapon: WeaponDb2D.WeaponDef
@onready var rig: SpriteRig2D = $Rig
@onready var targeting: PlayerTargeting2D = $Targeting
@onready var loadout: PlayerLoadout2D = $Loadout
@onready var torch_light: PointLight2D = $TorchLight

var _facing: Vector2 = Vector2(0.0, 1.0)
var _state: int = State.LOCOMOTION
var _state_timer: float = 0.0
var _parry_window_timer: float = 0.0
var _parry_spam_count: int = 0
var _parry_spam_reset_timer: float = 0.0
var _counter_window_timer: float = 0.0
var _counter_kind: String = ""
var _counter_target: Node2D = null
var _block_counter_timer: float = 0.0
var _iframe_timer: float = 0.0
var _dodge_recorded_this_roll: bool = false
# Рывок нажат в белый контур: ждём, уйдёт ли герой от этого удара (или снаряда).
var _dodge_threat: EnemyBase2D = null
var _dodge_bolt: Projectile2D = null
var _dodge_threat_struck: bool = false
var _dodge_from: Vector2 = Vector2.ZERO
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _attack_hold_time: float = 0.0
var _attack_btn_down: bool = false
var _current_attack: CombatTypes.AttackData = null
var _current_skill_reach: float = 0.0
var _current_skill_stun: float = 0.0
var _current_skill_tint: Color = Color.WHITE
var _current_skill_vfx: String = ""
var _current_skill_projectile: bool = false
var _is_skill_attack: bool = false
# Навык, которым идёт текущая атака (SkillDb2D): статусы, веер снарядов и т.п.
var _current_skill: Dictionary = {}
# Текущая атака — снаряд(ы) без ближнего удара (навык-снаряд или посох).
var _projectile_attack: bool = false
# Клятва Стража: блок без урона, ×2 Потока за парирование.
var oath_timer: float = 0.0
# Поза Клятвы Стража (визуал, прерывается движением/блоком). < 0 — не играет.
var _oath_pose_t: float = -1.0
const OATH_POSE_TIME := 1.3
var _is_counter_attack: bool = false
var _current_attack_360: bool = false
var _current_lunge_override: float = -1.0
var _counter_focus_awarded_this_swing: bool = false
var _hit_targets: Array[Node] = []
var _roll_dir: Vector2 = Vector2(0.0, 1.0)
var _step_sfx_timer: float = 0.0
var _torch_time: float = 0.0
var _current_hyperarmor: bool = false
var _ult_hint_cooldown: float = 0.0
var _perfect_parry_frame: int = -1

var _active_belt_item: Dictionary = {}
var _item_cast_duration: float = 1.3
var _item_committed: bool = false

var _buffered_action: String = ""
var _buffer_timer: float = 0.0
var _ui_input_lock_timer: float = 0.0
var _wait_attack_release: bool = false


func _ready() -> void:
	set_defense_style(defense_style)
	equip_weapon("north_sword", true)
	rig.set_pose("idle", Vector2(1.0, -0.5).normalized(), 0.0, 0.0, 0.0)
	add_to_group("player")
	apply_class_style(defense_style, true)


## Сменить Стиль целиком — защита, оружие 1/2, навыки Q, цвет героя.
func apply_class_style(style_id: String, silent: bool = false) -> void:
	interrupt_action()
	set_defense_style(style_id)
	loadout.apply_style()
	if defense_style != "necromancer":
		summons_clear_requested.emit(true)
	if rig != null:
		rig.set_class_tint(ClassLoadouts2D.get_style(defense_style).get("hero_tint", Color.WHITE))
	equip_weapon(loadout.weapon_ids[0], silent)
	emit_signal("skills_changed")


## Бросить удар, предмет или стан и встать в спокойную стойку.
func interrupt_action() -> void:
	if _state != State.LOCOMOTION and _state != State.DEAD:
		_end_attack_flags()
		_active_belt_item = {}
		_state = State.LOCOMOTION


## Идеальное парирование было в этом кадре (Отражение снарядов работает у всех Стилей Мага).
func just_perfect_parried() -> bool:
	return _perfect_parry_frame == Engine.get_physics_frames()


func is_counter_ready() -> bool:
	return _counter_window_timer > 0.0 and _state != State.DEAD


func get_item_cast_progress() -> float:
	if _state != State.USING_ITEM:
		return 0.0
	return clampf(1.0 - (_state_timer / maxf(_item_cast_duration, 0.01)), 0.0, 1.0)


func is_winding_up_attack() -> bool:
	return _state == State.CHARGING_HEAVY or _state == State.ATTACK_WINDUP


func is_using_item() -> bool:
	return _state == State.USING_ITEM


func is_parry_stunned() -> bool:
	return _state == State.PARRY_STUNNED


func equip_weapon(weapon_id: String, silent: bool = false) -> void:
	current_weapon = WeaponDb2D.get_weapon(weapon_id)
	_combo_step = 0
	_combo_reset_timer = 0.0
	empowered_strike = false
	if rig != null:
		rig.equip_weapon(current_weapon.sprite_tag, current_weapon.offhand_tag)
		rig.set_empowered_glow(false)
	if not silent:
		_event(&"weapon_equipped")
	emit_signal("weapon_changed", current_weapon)


## Оружие меняют только в спокойной стойке, не посреди удара или оглушения.
func can_change_weapon() -> bool:
	return _state == State.LOCOMOTION


func set_defense_style(style_id: String) -> void:
	defense_style = style_id if DefenseProfiles2D.PROFILES.has(style_id) else DefenseProfiles2D.DEFAULT_STYLE
	_defense = DefenseProfiles2D.get_profile(defense_style)
	cores.apply_defense_profile(_defense)


func get_defense_style_name() -> String:
	return str(_defense.get("name", defense_style))


func _cycle_weapon(dir: int) -> void:
	if dir == 0 or loadout.weapon_ids.size() < 2:
		return
	var i := loadout.weapon_ids.find(current_weapon.id if current_weapon != null else "")
	equip_weapon(loadout.weapon_ids[posmod(i + dir, loadout.weapon_ids.size())])


## Полный сброс: герой без нажитого.
func reset_vessel(spawn_pos: Vector2) -> void:
	cores.reset_fresh()
	soul_in_shadow = false
	equip_weapon(current_weapon.id, true)
	_reset_at(spawn_pos)


## Возрождение после смерти или дуэли: золото и вещи остаются.
func respawn_at_bonfire(spawn_pos: Vector2) -> void:
	cores.on_death_reset_cores()
	_reset_at(spawn_pos)


## Победа над Тенью и вход в Медитацию: ОЗ и ОК полные, Ядро ОК и еда остаются.
func restore_with_clarity(spawn_pos: Vector2) -> void:
	cores.rest_at_bonfire()
	_reset_at(spawn_pos)


## Боец в исходной стойке: ни удара, ни цели, ни окон.
func _reset_at(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	reset_physics_interpolation()
	velocity = Vector2.ZERO
	oath_timer = 0.0
	is_stealth = false
	is_blocking = false
	is_resting = false
	empowered_strike = false
	in_combat = false
	in_ice_water = false
	targeting.reset()
	_facing = Vector2(1.0, -0.5).normalized()
	_state = State.LOCOMOTION
	_state_timer = 0.0
	_parry_window_timer = 0.0
	_parry_spam_count = 0
	_parry_spam_reset_timer = 0.0
	_counter_window_timer = 0.0
	_counter_kind = ""
	_counter_target = null
	_block_counter_timer = 0.0
	_iframe_timer = 0.0
	_disarm_perfect_dodge()
	_combo_step = 0
	_attack_btn_down = false
	_attack_hold_time = 0.0
	_current_hyperarmor = false
	_is_skill_attack = false
	_is_counter_attack = false
	_current_attack_360 = false
	_current_lunge_override = -1.0
	_buffered_action = ""
	_buffer_timer = 0.0
	_active_belt_item = {}
	_item_committed = false
	rig.set_empowered_glow(false)
	rig.set_counter_window_glow(false)
	rig.set_ultimate_ready_aura(false)
	rig.set_pose("idle", _facing, -1.0, 0.0, 0.0)
	emit_signal("belt_changed")
	emit_signal("skills_changed")


func set_resting_pose(resting: bool) -> void:
	is_resting = resting
	if rig != null:
		if resting:
			rig.set_pose("meditate", _facing, 0.0, 0.0, 0.0)
		else:
			rig.set_pose("idle", _facing, -1.0, 0.0, 0.0)


func apply_environment_frost(delta: float) -> void:
	if _state == State.DEAD:
		return
	_apply_status("frost", 18.0 * delta)


## Копит статус на герое. true — заполнилось Оглушение (сам стан ставит _start_stun).
func _apply_status(status_id: String, amount: float) -> bool:
	if status_id == "" or cores.add_status(status_id, amount) != "procced":
		return false
	_event(&"status_procced")
	match status_id:
		"bleed":
			emit_signal("toast_requested", "КРОВОТЕЧЕНИЕ! Перевязка [R] остановит кровь", Color(0.95, 0.28, 0.32))
		"frost":
			emit_signal("toast_requested", "ОБМОРОЖЕНИЕ (-25% скорость, +20% физ. урон)", Color(0.45, 0.85, 1.0))
		"poison":
			emit_signal("toast_requested", "ОТРАВЛЕНИЕ! Лечение слабее, Рывок восстанавливается дольше", Color(0.46, 0.90, 0.48))
		"burn":
			emit_signal("toast_requested", "ГОРЕНИЕ! Перекат сбивает пламя", Color(1.0, 0.56, 0.22))
		"stun":
			return true
	return false


## Статус сразу, как от полной шкалы (песочница). Защита от него не спасает.
func force_status(status_id: String) -> void:
	if _apply_status(status_id, 1000.0):
		_start_stun()


func _start_stun() -> void:
	is_blocking = false
	_end_attack_flags()
	_counter_window_timer = 0.0
	_state = State.STAGGER
	_state_timer = STUN_DURATION
	emit_signal("toast_requested", "ОГЛУШЕНИЕ!", Color(1.0, 0.84, 0.36))


func lock_combat_input(duration: float = 0.22) -> void:
	_ui_input_lock_timer = maxf(_ui_input_lock_timer, duration)
	_wait_attack_release = Input.is_action_pressed("attack_primary") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	is_blocking = false
	_attack_btn_down = false
	_attack_hold_time = 0.0
	_buffered_action = ""
	_buffer_timer = 0.0
	if _state == State.CHARGING_HEAVY:
		_state = State.LOCOMOTION


func handle_mouse_wheel(button_index: int, shift_down: bool) -> void:
	if get_tree().paused or _state == State.DEAD or is_resting:
		return
	if shift_down:
		if _state == State.LOCOMOTION:
			_cycle_weapon(1 if button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return
	if loadout.cycle_skill("q" if button_index == MOUSE_BUTTON_WHEEL_UP else "e"):
		_event(&"selection_changed")
		emit_signal("skills_changed")


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	_torch_time += delta
	if torch_light != null:
		torch_light.energy = 1.22 + sin(_torch_time * 9.0) * 0.08 + cos(_torch_time * 15.0) * 0.05

	if _ui_input_lock_timer > 0.0:
		_ui_input_lock_timer = maxf(0.0, _ui_input_lock_timer - delta)
	if _wait_attack_release and not Input.is_action_pressed("attack_primary") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_wait_attack_release = false

	if _state == State.DEAD:
		velocity = velocity.lerp(Vector2.ZERO, 8.0 * delta)
		move_and_slide()
		_death_anim_t += delta
		rig.set_pose("death", _facing, clampf(_death_anim_t / DEATH_ANIM_TIME, 0.0, 1.0), 0.0, delta)
		return

	if is_resting:
		velocity = Vector2.ZERO
		is_blocking = false
		_attack_btn_down = false
		_buffered_action = ""
		_buffer_timer = 0.0
		if rig != null:
			rig.set_pose("meditate", _facing, 0.0, 0.0, delta)
		return

	_update_timers(delta)
	_watch_perfect_dodge()
	targeting.handle_input()
	targeting.validate_target()
	_poll_belt_and_weapon_hotkeys()

	var is_casting_focus := (_state == State.ATTACK_WINDUP or _state == State.ATTACK_ACTIVE) and _is_skill_attack
	var core_tick := cores.tick(delta, in_combat, is_casting_focus)
	if bool(core_tick.get("died", false)):
		_die()
		return

	if rig != null:
		var ch_info := loadout.get_charged_skill()
		rig.set_ultimate_ready_aura(cores.is_ultimate_ready(), ch_info.get("tint", Color(1.0, 0.86, 0.42)))
		rig.set_counter_window_glow(_counter_window_timer > 0.0)

	var move_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	match _state:
		State.LOCOMOTION:
			_process_locomotion(delta, move_input)
		State.ROLL:
			_process_roll(delta, move_input)
		State.CHARGING_HEAVY:
			_process_charging_heavy(delta)
		State.ATTACK_WINDUP:
			_process_attack_windup(delta)
		State.ATTACK_ACTIVE:
			_process_attack_active(delta)
		State.ATTACK_RECOVERY:
			_process_attack_recovery(delta, move_input)
		State.USING_ITEM:
			_process_using_item(delta, move_input)
		State.STAGGER:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
			rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = State.LOCOMOTION
			# Ответ Ярости (Берсерк): контрудар прямо из шатания.
			if _counter_kind == "revenge" and _counter_window_timer > 0.0 and Input.is_action_just_pressed("attack_primary"):
				_start_counter_attack()
		State.PARRY_STUNNED:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
			is_blocking = false
			rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = State.LOCOMOTION

	move_and_slide()
	targeting.validate_target()


func _update_timers(delta: float) -> void:
	if _parry_window_timer > 0.0:
		_parry_window_timer = maxf(0.0, _parry_window_timer - delta)
	if _parry_spam_reset_timer > 0.0:
		_parry_spam_reset_timer = maxf(0.0, _parry_spam_reset_timer - delta)
		if _parry_spam_reset_timer <= 0.0:
			_parry_spam_count = 0
	targeting.tick(delta)
	if _counter_window_timer > 0.0:
		_counter_window_timer = maxf(0.0, _counter_window_timer - delta)
		if _counter_window_timer <= 0.0:
			_counter_kind = ""
			_counter_target = null
	if _block_counter_timer > 0.0:
		_block_counter_timer = maxf(0.0, _block_counter_timer - delta)
	if _iframe_timer > 0.0:
		_iframe_timer = maxf(0.0, _iframe_timer - delta)
	if oath_timer > 0.0:
		oath_timer = maxf(0.0, oath_timer - delta)
	if _ult_hint_cooldown > 0.0:
		_ult_hint_cooldown = maxf(0.0, _ult_hint_cooldown - delta)
	if _waver_chain_timer > 0.0:
		_waver_chain_timer -= delta
		if _waver_chain_timer <= 0.0:
			_reset_waver_chain()
	if _buffer_timer > 0.0:
		_buffer_timer -= delta
		if _buffer_timer <= 0.0:
			_buffered_action = ""
	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_step = 0


func _event(event: StringName, data: Dictionary = {}) -> void:
	combat_event.emit(event, data)


func _set_buffer(action_name: String) -> void:
	_buffered_action = action_name
	_buffer_timer = INPUT_BUFFER_WINDOW


func _consume_buffered_action(move_input: Vector2) -> bool:
	if _buffered_action == "" or _buffer_timer <= 0.0:
		return false
	var act := _buffered_action
	_buffered_action = ""
	_buffer_timer = 0.0

	match act:
		"dodge":
			if cores.can_dodge():
				_start_roll(move_input)
				return true
		"parry":
			_state = State.LOCOMOTION
			_trigger_parry_press()
			is_blocking = true
			emit_signal("combat_activity")
			return true
		"use_belt":
			return _try_start_belt_item()
		"skill_q":
			return _try_start_skill(loadout.get_active_q_skill(), false)
		"skill_e":
			return _try_start_skill(loadout.get_active_e_skill(), true)
		"counter":
			if _counter_window_timer > 0.0:
				_start_counter_attack()
				return true
		"attack":
			if _counter_window_timer > 0.0:
				_start_counter_attack()
				return true
			var idx := _combo_step % current_weapon.combo_attacks.size()
			var atk := current_weapon.combo_attacks[idx]
			var is_finisher := (idx == current_weapon.combo_attacks.size() - 1)
			var ha := current_weapon.hyperarmor_on_finisher and is_finisher
			_combo_step = (idx + 1) % current_weapon.combo_attacks.size()
			_combo_reset_timer = 0.95
			_start_attack(atk, ha)
			return true
	return false


func _poll_belt_and_weapon_hotkeys() -> void:
	if Input.is_action_just_pressed("weapon_1"):
		if _state == State.LOCOMOTION and loadout.weapon_ids.size() >= 1:
			equip_weapon(loadout.weapon_ids[0])
	elif Input.is_action_just_pressed("weapon_2"):
		if _state == State.LOCOMOTION and loadout.weapon_ids.size() >= 2:
			equip_weapon(loadout.weapon_ids[1])
	elif Input.is_action_just_pressed("belt_prev"):
		cores.cycle_belt(-1)
		_event(&"selection_changed")
		emit_signal("belt_changed")
	elif Input.is_action_just_pressed("belt_next"):
		cores.cycle_belt(1)
		_event(&"selection_changed")
		emit_signal("belt_changed")


func _trigger_parry_press() -> void:
	# Окно одинаковое у всех стилей (решение Димы): класс меняет награду, а не тайминг.
	var base: float = DefenseProfiles2D.PARRY_WINDOW_SEC
	var win: float = base
	if _parry_spam_count == 1:
		win = base * 0.68
	elif _parry_spam_count >= 2:
		win = base * 0.36
	_parry_window_timer = win
	_parry_spam_count += 1
	_parry_spam_reset_timer = PARRY_SPAM_RESET_SEC
	if habit_memory != null and in_combat:
		habit_memory.record_parry_press()


func _reset_waver_chain() -> void:
	_waver_chain_target = null
	_waver_chain_count = 0
	_waver_chain_timer = 0.0


## Идеальное парирование по attacker: считаем серию; на 3-м подряд — Колебание.
func _register_waver_parry(attacker: Node2D) -> void:
	if attacker == null or not is_instance_valid(attacker) or not attacker.has_method("apply_waver"):
		return
	if attacker != _waver_chain_target:
		_waver_chain_target = attacker
		_waver_chain_count = 0
	_waver_chain_count += 1
	_waver_chain_timer = WAVER_CHAIN_TIMEOUT
	if _waver_chain_count >= WAVER_PARRIES_NEEDED:
		_reset_waver_chain()
		attacker.call("apply_waver")
		emit_signal("toast_requested", "КОЛЕБАНИЕ! Воля врага сломлена: нет гиперброни, Стойка ×2", Color(1.0, 0.84, 0.36))
	elif _waver_chain_count == WAVER_PARRIES_NEEDED - 1:
		emit_signal("toast_requested", "Ещё одно идеальное парирование — Колебание", Color(1.0, 0.86, 0.50))


## Враг убран со сцены: не держим ссылок на него.
func forget_enemy(enemy: Node2D) -> void:
	if lock_on_target == enemy:
		lock_on_target = null
	if _counter_target == enemy:
		_counter_target = null
	if _waver_chain_target == enemy:
		_reset_waver_chain()
	if _dodge_threat == enemy:
		_disarm_perfect_dodge()


func on_enemy_vanquished(was_execution: bool) -> void:
	var gained := cores.absorb_enemy_essence(was_execution)
	var points := cores.add_xp(40 if was_execution else 25)
	if points > 0:
		emit_signal("toast_requested", "✦ Новый уровень: +%d очко навыка (Костёр → Изучить навык)" % points, Color(0.96, 0.84, 0.44))
	_event(&"essence_absorbed", {"execution": was_execution})
	if was_execution and gained > 0.5:
		emit_signal("toast_requested", "✦ Жатва Сосуда: +%d Ядра ОЗ" % int(round(gained)), Color(0.95, 0.34, 0.38))
	if loadout.has_passive("soul_harvest"):
		summon_support_requested.emit(0.25, 1, "Жатва Душ")


func _award_combat_focus(amount: float) -> void:
	var res := cores.gain_focus_combat(amount)
	if bool(res.get("core_filled_now", false)):
		var ult := loadout.get_charged_skill()
		var tint: Color = ult.get("tint", Color(1.0, 0.86, 0.42))
		_event(&"focus_core_full", {"tint": tint})
		emit_signal("toast_requested", "✦ ЯДРО ОК 100%% — навык [Q] заряжен: %s" % str(ult.get("name", "нет навыка Души")), tint)


func apply_enemy_parry_stun(attacker: Node2D, duration: float = 1.05) -> void:
	if _state == State.DEAD:
		return
	is_blocking = false
	_attack_btn_down = false
	_current_hyperarmor = false
	_is_skill_attack = false
	_is_counter_attack = false
	_counter_window_timer = 0.0
	_counter_kind = ""
	_counter_target = null
	_block_counter_timer = 0.0
	_buffered_action = ""
	_buffer_timer = 0.0
	_active_belt_item = {}
	_state = State.PARRY_STUNNED
	_state_timer = duration
	if attacker != null and is_instance_valid(attacker):
		_facing = IsoMath.iso_dir_normalized(attacker.global_position - global_position)
	# Drain Focus without letting Concentration Break overwrite PARRY_STUNNED duration
	cores.lose_focus_from_defense(18.0)
	rig.set_counter_window_glow(false)
	_event(&"parried_by_enemy")
	emit_signal("hit_stop_requested", 0.09, 3.0)
	emit_signal("toast_requested", "ПАРИРОВАН! Вы открыты для крит-удара!", Color(1.0, 0.44, 0.26))


func _apply_defense_focus_loss(amount: float) -> bool:
	var res := cores.lose_focus_from_defense(amount)
	if bool(res.get("stun_triggered", false)):
		is_blocking = false
		_current_hyperarmor = false
		_is_skill_attack = false
		_is_counter_attack = false
		_counter_window_timer = 0.0
		_state = State.STAGGER
		_state_timer = 0.90
		_event(&"focus_broken")
		emit_signal("hit_stop_requested", 0.10, 3.8)
		emit_signal("toast_requested", "СЛОМ КОНЦЕНТРАЦИИ! Стан (Растерянность при 0 ОК)", Color(0.55, 0.80, 1.0))
		return true
	return false


func _open_counter_window(kind: String, attacker: Node2D) -> void:
	_counter_window_timer = COUNTER_WINDOW
	_counter_kind = kind
	if attacker != null and is_instance_valid(attacker) and not bool(attacker.call("is_dead")):
		_counter_target = attacker
	else:
		_counter_target = targeting.nearest_enemy(150.0)


func _process_locomotion(delta: float, move_input: Vector2) -> void:
	var combat_locked := _ui_input_lock_timer > 0.0 or _wait_attack_release

	if Input.is_action_just_pressed("stealth_toggle"):
		is_stealth = not is_stealth

	if not combat_locked:
		if Input.is_action_just_pressed("block_parry"):
			_trigger_parry_press()
			is_stealth = false
			emit_signal("combat_activity")
		is_blocking = Input.is_action_pressed("block_parry")
		if is_blocking:
			is_stealth = false

		if Input.is_action_just_pressed("dodge") and _try_kick_off():
			return
		if Input.is_action_just_pressed("dodge") and is_blocking and loadout.has_passive("shove") and cores.can_dodge():
			_do_shove()
			return
		if Input.is_action_just_pressed("dodge") and cores.can_dodge():
			_start_roll(move_input)
			return

		if Input.is_action_just_pressed("use_belt"):
			if _try_start_belt_item():
				return

		if Input.is_action_just_pressed("skill_q"):
			if _try_start_skill(loadout.get_active_q_skill(), false):
				return

		if Input.is_action_just_pressed("skill_e"):
			if _try_start_skill(loadout.get_active_e_skill(), true):
				return

		if Input.is_action_just_pressed("attack_primary"):
			is_stealth = false
			if _try_context_finisher():
				return
			# Counter-Attack window (Perfect Dodge or Perfect Parry -> LMB)
			if _counter_window_timer > 0.0:
				_start_counter_attack()
				return
			# С зажатым блоком ЛКМ — только контрудар сразу после принятого в блок удара.
			if Input.is_action_pressed("block_parry"):
				if _block_counter_timer > 0.0:
					_block_counter_timer = 0.0
					_start_attack(current_weapon.guard_counter, false)
				return
			if _block_counter_timer > 0.0:
				_block_counter_timer = 0.0
				_start_attack(current_weapon.guard_counter, false)
				return
			if Input.is_action_pressed("sprint") and move_input.length_squared() > 0.1:
				_start_attack(current_weapon.dash_attack, false)
				return
			_attack_btn_down = true
			_attack_hold_time = 0.0
			_state = State.CHARGING_HEAVY
			return
	else:
		is_blocking = false

	var speed := WALK_SPEED
	if is_blocking:
		speed = BLOCK_SPEED
	elif is_stealth:
		speed = STEALTH_SPEED
	elif Input.is_action_pressed("sprint") and move_input.length_squared() > 0.1:
		speed = SPRINT_SPEED
		is_stealth = false

	speed *= cores.get_move_speed_mult()
	if in_ice_water:
		speed *= 0.82

	var target_vel := IsoMath.iso_move_velocity(move_input, speed)
	velocity = velocity.lerp(target_vel, clampf(delta * 16.0, 0.0, 1.0))

	if targeting.has_target():
		_facing = targeting.aim_direction()
	elif move_input.length_squared() > 0.01:
		_facing = move_input.normalized()
	elif is_blocking:
		_facing = targeting.aim_direction()

	if _oath_pose_t >= 0.0 and (is_blocking or move_input.length_squared() > 0.01):
		_oath_pose_t = -1.0
	if is_blocking:
		rig.set_pose("block", _facing, 0.0, 0.0, delta)
	elif _oath_pose_t >= 0.0:
		_oath_pose_t += delta
		if _oath_pose_t >= OATH_POSE_TIME:
			_oath_pose_t = -1.0
			rig.set_pose("idle", _facing, -1.0, 0.0, delta)
		else:
			rig.set_pose("oath", _facing, _oath_pose_t / OATH_POSE_TIME, 0.0, delta)
	elif move_input.length_squared() > 0.01:
		var sprinting := Input.is_action_pressed("sprint") and not is_blocking and not is_stealth
		var move_pose := "run" if sprinting and rig.has_pose("run", _facing) else "walk"
		rig.set_pose(move_pose, _facing, -1.0, 0.0, delta)
		if not is_stealth:
			_step_sfx_timer -= delta
			if _step_sfx_timer <= 0.0:
				_step_sfx_timer = 0.24 if speed >= SPRINT_SPEED else 0.36
				_event(&"footstep")
	else:
		rig.set_pose("idle", _facing, -1.0, 0.0, delta)


func _start_counter_attack() -> void:
	var is_dodge := (_counter_kind == "dodge")
	var atk := current_weapon.dodge_counter if is_dodge else current_weapon.parry_counter
	var counter_name := current_weapon.dodge_counter_name if is_dodge else current_weapon.parry_counter_name

	var target := _counter_target
	if target == null or not is_instance_valid(target) or bool(target.call("is_dead")):
		target = lock_on_target if targeting.has_target() else targeting.nearest_enemy(150.0)

	var aim := targeting.aim_direction()
	var lunge_override := atk.lunge_speed
	if target != null and is_instance_valid(target) and not bool(target.call("is_dead")):
		var dist := IsoMath.iso_distance(global_position, target.global_position)
		if dist <= 155.0:
			aim = IsoMath.iso_dir_normalized(target.global_position - global_position)
			if dist > 26.0:
				lunge_override = clampf(dist * 3.1, atk.lunge_speed, 248.0)

	_counter_window_timer = 0.0
	_counter_kind = ""
	_counter_target = null
	_block_counter_timer = 0.0
	is_stealth = false
	_is_skill_attack = false
	_is_counter_attack = true
	_current_attack_360 = false
	_current_lunge_override = lunge_override
	_counter_focus_awarded_this_swing = false
	_counter_power = float(_defense.get("dodge_counter_mult" if is_dodge else "parry_counter_mult", 1.0))
	if _counter_power <= 0.0:
		_counter_power = 1.0
	_iframe_timer = maxf(_iframe_timer, 0.15)
	_facing = aim

	_start_attack(atk, true, true)
	_facing = aim
	_event(&"counter_started", {"tint": current_weapon.counter_tint})
	emit_signal("toast_requested", "✦ КОНТРАТАКА: %s" % counter_name, current_weapon.counter_tint)


## Сброс флагов текущего удара (Перехват обрывает удар).
func _end_attack_flags() -> void:
	_current_hyperarmor = false
	_is_skill_attack = false
	_is_counter_attack = false
	_current_attack_360 = false
	_current_lunge_override = -1.0


## Перехват (Рыцарь): блок обрывает свой удар в любой фазе и сразу ставит парирование.
func _try_deflect_cancel() -> bool:
	if not Input.is_action_just_pressed("block_parry") or not loadout.has_passive("deflect_cancel"):
		return false
	_end_attack_flags()
	_attack_btn_down = false
	_state = State.LOCOMOTION
	_trigger_parry_press()
	is_blocking = true
	emit_signal("combat_activity")
	return true


## Пассив-механика сбивает врага: Стойка + шатание (EnemyBase2D.apply_passive_stagger).
func _passive_stagger(enemy: Node2D, posture_add: float, dur: float) -> void:
	if enemy == null or not is_instance_valid(enemy) or bool(enemy.call("is_dead")):
		return
	if enemy.has_method("apply_passive_stagger"):
		enemy.call("apply_passive_stagger", posture_add, dur, global_position)


## Отскок (Убийца): после идеального уворота Рывок ещё раз — оттолкнуться от врага ногой.
func _try_kick_off() -> bool:
	if not loadout.has_passive("kick_off") or _counter_window_timer <= 0.0 or _counter_kind != "dodge":
		return false
	var target := _counter_target
	if target == null or not is_instance_valid(target) or bool(target.call("is_dead")):
		return false
	_passive_stagger(target, 30.0, 0.7)
	_counter_window_timer = 0.0
	_counter_kind = ""
	_counter_target = null
	var away := IsoMath.iso_dir_normalized(global_position - target.global_position)
	_roll_dir = Vector2(away.x, away.y * 2.0).normalized()  # Направление переката — в осях земли.
	_facing = -away
	_dodge_recorded_this_roll = true
	_disarm_perfect_dodge()
	_iframe_timer = maxf(_iframe_timer, 0.3)
	_state = State.ROLL
	_state_timer = float(_defense.get("roll_time", 0.30))
	_event(&"kick_off")
	emit_signal("toast_requested", "Отскок!", Color(0.82, 0.74, 1.0))
	emit_signal("combat_activity")
	return true


## Толчок Плечом (Воин): Рывок с зажатым блоком — враги перед тобой отлетают и сбивают замах.
func _do_shove() -> void:
	if not cores.try_spend_dodge_charge():
		return
	var fwd_w := Vector2(_facing.x, _facing.y * 2.0).normalized()
	var hit_any := false
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Node2D) or not is_instance_valid(e) or bool(e.call("is_dead")):
			continue
		var enemy := e as Node2D
		var dist := IsoMath.iso_distance(global_position, enemy.global_position)
		if dist > 56.0:
			continue
		var to_e := Vector2(enemy.global_position.x - global_position.x, (enemy.global_position.y - global_position.y) * 2.0).normalized()
		if dist < 16.0 or fwd_w.dot(to_e) >= 0.2:
			_passive_stagger(enemy, 22.0, 0.55)
			hit_any = true
	_event(&"shove", {"hit": hit_any})
	lock_combat_input(0.2)
	emit_signal("combat_activity")


## Детонация (Пиромант): взрыв убитого горящего врага поджигает соседей.
func _detonate_at(dead_enemy: Node2D) -> void:
	_event(&"detonation")
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == dead_enemy or not (e is Node2D) or not is_instance_valid(e) or bool(e.call("is_dead")):
			continue
		var enemy := e as Node2D
		if IsoMath.iso_distance(dead_enemy.global_position, enemy.global_position) <= 80.0:
			if enemy.has_method("add_status_buildup"):
				enemy.call("add_status_buildup", "burn", 60.0)
			_passive_stagger(enemy, 18.0, 0.4)
	emit_signal("toast_requested", "Детонация!", Color(1.0, 0.52, 0.18))


func _try_start_belt_item() -> bool:
	var check := cores.can_start_belt_item(in_combat)
	if not bool(check.get("ok", false)):
		emit_signal("toast_requested", str(check.get("reason", "Недоступно")), Color(0.95, 0.72, 0.35))
		_event(&"action_denied")
		return false
	var item: Dictionary = check.get("item", {})
	if habit_memory != null and in_combat and str(item.get("id", "")) == "bandage":
		habit_memory.record_heal(cores.hp / maxf(cores.max_hp, 1.0))
	_active_belt_item = item
	_item_cast_duration = float(item.get("cast_time", 1.3))
	if str(item.get("id", "")) == "bandage":
		_item_cast_duration /= cores.get_bandage_speed_mult()
	_state_timer = _item_cast_duration
	_item_committed = false
	is_blocking = false
	is_stealth = false
	_state = State.USING_ITEM
	return true


func request_use_item_from_inventory(item_id: String) -> bool:
	if _state == State.DEAD or is_resting:
		return false
	if _state != State.LOCOMOTION and _state != State.CHARGING_HEAVY:
		emit_signal("toast_requested", "Нельзя применить предмет прямо сейчас", Color(0.95, 0.72, 0.35))
		return false
	var check := cores.can_start_item_by_id(item_id, in_combat)
	if not bool(check.get("ok", false)):
		emit_signal("toast_requested", str(check.get("reason", "Недоступно")), Color(0.95, 0.72, 0.35))
		_event(&"action_denied")
		return false
	var item: Dictionary = check.get("item", {})
	_active_belt_item = item
	_item_cast_duration = float(item.get("cast_time", 1.3))
	if str(item.get("id", "")) == "bandage":
		_item_cast_duration /= cores.get_bandage_speed_mult()
	_state_timer = _item_cast_duration
	_item_committed = false
	_attack_btn_down = false
	is_blocking = false
	is_stealth = false
	_state = State.USING_ITEM
	return true


func _process_using_item(delta: float, move_input: Vector2) -> void:
	_state_timer -= delta
	if Input.is_action_just_pressed("dodge") and cores.can_dodge():
		_active_belt_item = {}
		_start_roll(move_input)
		return

	var slow_speed := WALK_SPEED * 0.35 * cores.get_move_speed_mult()
	velocity = velocity.lerp(IsoMath.iso_move_velocity(move_input, slow_speed), clampf(delta * 12.0, 0.0, 1.0))
	var prog := get_item_cast_progress()
	rig.set_pose("use_item", _facing, prog, 0.0, delta)
	if not _item_committed and prog >= 0.60:
		_item_committed = true
		var item_id := str(_active_belt_item.get("id", ""))
		var res := cores.commit_belt_item(item_id, in_combat)
		if bool(res.get("ok", false)):
			var tint: Color = _active_belt_item.get("tint", Color.WHITE)
			_event(&"item_used", {"tint": tint})
			emit_signal("belt_changed")
			_apply_item_world_effect(item_id)
			var msg := str(res.get("msg", ""))
			if msg != "":
				emit_signal("toast_requested", msg, tint)

	if _state_timer <= 0.0:
		_active_belt_item = {}
		_state = State.LOCOMOTION


func _try_start_skill(skill: Dictionary, is_relic: bool = false) -> bool:
	if is_relic and not cores.relic_unlocked:
		var msg := "Реликвия не надета: найди Реликвию чужой Души (Мага — в сундуке Зоны 2)"
		if not cores.relics_owned.is_empty():
			msg = "Реликвия не надета (свою Душу надеть нельзя)"
		emit_signal("toast_requested", msg, Color(0.56, 0.84, 0.98))
		_event(&"action_denied")
		return false
	if skill.is_empty():
		return false
	if soul_in_shadow and not is_relic:
		emit_signal("toast_requested", "Пустой Сосуд: Душа у Тени — навыки Q недоступны (Медитация у Костра)", Color(0.70, 0.66, 0.92))
		_event(&"action_denied")
		return false
	# Полное Ядро ОК: навык Души бьёт в заряженной форме (= Ультимейт).
	var charged := not is_relic and loadout.is_charged_ready()
	if charged:
		skill = loadout.get_charged_skill()
	var hp_cost := float(skill.get("hp_cost", 0.0))
	if hp_cost > 0.0 and cores.hp <= hp_cost + 1.0:
		emit_signal("toast_requested", "Слишком мало ОЗ для навыка (%d)" % int(hp_cost), Color(0.96, 0.40, 0.36))
		_event(&"action_denied")
		return false
	var step_target: Node2D = null
	if bool(skill.get("teleport_behind", false)):
		step_target = lock_on_target if targeting.has_target() else targeting.nearest_enemy(140.0)
		if step_target == null or IsoMath.iso_distance(global_position, step_target.global_position) > 140.0:
			emit_signal("toast_requested", "Теневой Шаг: нет цели рядом", Color(0.70, 0.62, 1.0))
			_event(&"action_denied")
			return false
	var cost := float(skill.get("cost", 18.0))
	if charged:
		if not cores.consume_ultimate_core():
			return false
		_event(&"charged_skill_cast")
		emit_signal("toast_requested", "✦ ЗАРЯЖЕННЫЙ НАВЫК: %s" % str(skill.get("name", "")), skill.get("tint", Color.WHITE))
	elif not cores.spend_focus(cost):
		emit_signal("toast_requested", "Недостаточно ОК (%d)" % int(cost), Color(0.45, 0.78, 0.98))
		_event(&"action_denied")
		return false
	if hp_cost > 0.0:
		cores.hp = maxf(1.0, cores.hp - hp_cost)

	if str(skill.get("type", "attack")) == "buff":
		_apply_buff_skill(skill)
		return true

	var atk: CombatTypes.AttackData = skill["atk"]
	if step_target != null:
		var ef: Variant = step_target.get("_facing")
		var back_dir: Vector2 = (ef as Vector2).normalized() if ef is Vector2 else IsoMath.iso_dir_normalized(step_target.global_position - global_position)
		_event(&"shadow_step", {"tint": skill.get("tint", Color.WHITE)})
		global_position = step_target.global_position - back_dir * 16.0
		reset_physics_interpolation()
		_facing = IsoMath.iso_dir_normalized(step_target.global_position - global_position)
	is_stealth = false
	_is_skill_attack = true
	_is_counter_attack = false
	_current_attack_360 = false
	_current_lunge_override = -1.0
	_current_skill_reach = float(skill.get("reach", 58.0))
	_current_skill_stun = float(skill.get("stun", 25.0))
	_current_skill_tint = skill.get("tint", Color.WHITE)
	_current_skill_vfx = str(skill.get("vfx", "slash_sword"))
	_current_skill_projectile = bool(skill.get("projectile", false))
	_current_attack_360 = bool(skill.get("aoe_360", false))
	_current_skill = skill
	_start_attack(atk, bool(skill.get("hyperarmor", false)), true)
	if float(skill.get("iframes", 0.0)) > 0.0:
		_iframe_timer = maxf(_iframe_timer, float(skill.get("iframes", 0.0)))
	if is_relic and _current_skill_projectile and habit_memory != null and in_combat:
		habit_memory.record_ranged_cast()
	return true


## Статусы, которые накладывает текущий удар: [[id, amount], ...].
func _get_hit_statuses() -> Array:
	var out: Array = []
	if _is_skill_attack:
		var st: Array = _current_skill.get("status", [])
		if st.size() >= 2:
			out.append([str(st[0]), float(st[1])])
		for extra in _current_skill.get("statuses", []):
			out.append([str(extra[0]), float(extra[1])])
		return out
	if current_weapon != null and current_weapon.status_id != "" and _current_attack != null:
		var amt := current_weapon.status_heavy if (_current_attack.is_heavy or _is_counter_attack) else current_weapon.status_light
		if amt > 0.0:
			out.append([current_weapon.status_id, amt])
	if cores.frost_salt_timer > 0.0:
		out.append(["frost", 20.0])
	if cores.poison_oil_timer > 0.0:
		out.append(["poison", 20.0])
	return out


## Множитель урона оружия (Тесаки: чем меньше ОЗ, тем больше урон).
func _weapon_damage_mult() -> float:
	if current_weapon == null or current_weapon.low_hp_damage_bonus <= 0.0:
		return 1.0
	var lost := 1.0 - clampf(cores.hp / maxf(cores.max_hp, 1.0), 0.0, 1.0)
	return 1.0 + current_weapon.low_hp_damage_bonus * lost


## Снаряды текущей атаки: навык-снаряд (в т.ч. веер) или посох.
func _emit_attack_projectiles() -> void:
	_facing = targeting.aim_direction(195.0)
	var mult := cores.get_candy_damage_mult()
	var tag := current_weapon.projectile_tag
	var tint := current_weapon.projectile_tint
	var spread: Array = [0.0]
	if _is_skill_attack:
		tag = _current_skill_vfx if _current_skill_vfx != "" else current_weapon.slash_tag
		tint = _current_skill_tint
		spread = _current_skill.get("spread", [0.0])
	else:
		mult *= _weapon_damage_mult()
		if cores.oil_buff_timer > 0.0:
			mult *= 1.20
	var statuses := _get_hit_statuses()
	var base_ang := atan2(_facing.y, _facing.x)
	for deg in spread:
		var a := base_ang + deg_to_rad(float(deg))
		var d := Vector2(cos(a), sin(a)).normalized()
		emit_signal("player_projectile_requested", global_position + d * 8.0, d, tag, _current_attack.damage * mult, _current_attack.posture_damage * mult, tint, statuses)


## Навыки без удара: Клятва Стража, Дымовая Завеса.
func _apply_buff_skill(skill: Dictionary) -> void:
	var tint: Color = skill.get("tint", Color.WHITE)
	if skill.has("oath"):
		oath_timer = float(skill.get("oath", 6.0))
		if rig.has_pose("oath", _facing):
			_oath_pose_t = 0.0
		_event(&"oath", {"tint": tint})
	if skill.has("smoke"):
		_apply_smoke(float(skill.get("smoke", 2.5)), float(skill.get("smoke_radius", 110.0)))
	if bool(skill.get("shockwave", false)):
		for e in get_tree().get_nodes_in_group("enemy"):
			if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")) and IsoMath.iso_distance(global_position, (e as Node2D).global_position) <= 90.0:
				_passive_stagger(e as Node2D, 30.0, 0.6)
	emit_signal("toast_requested", str(skill.get("name", "")), tint)
	emit_signal("combat_activity")
	lock_combat_input(0.15)


## Дым: скрытность, враги рядом теряют цель (и снова открыты для удара в спину).
func _apply_smoke(duration: float, radius: float = 110.0) -> void:
	is_stealth = true
	_event(&"smoke", {"radius": radius})
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node2D and is_instance_valid(e) and e.has_method("apply_smoke_blind"):
			if IsoMath.iso_distance(global_position, (e as Node2D).global_position) <= radius:
				e.call("apply_smoke_blind", duration)


## Предметы, которые действуют в мире (броски, дым). Баффы живут в ResourceCores2D.
func _apply_item_world_effect(item_id: String) -> void:
	var aim := targeting.aim_direction(195.0)
	match item_id:
		"throwing_knives":
			for deg in [-8.0, 0.0, 8.0]:
				var a := atan2(aim.y, aim.x) + deg_to_rad(deg)
				var d := Vector2(cos(a), sin(a))
				emit_signal("player_projectile_requested", global_position + d * 8.0, d, "crossbow_bolt", 10.0, 6.0, Color(0.90, 0.90, 0.96, 1.0), [["bleed", 22.0]])
		"fire_flask":
			emit_signal("player_projectile_requested", global_position + aim * 8.0, aim, "skill_ember", 16.0, 10.0, Color(1.0, 0.46, 0.14, 1.0), [["burn", 70.0]])
		"smoke_bomb":
			_apply_smoke(3.0, 120.0)


func _process_roll(delta: float, move_input: Vector2) -> void:
	_state_timer -= delta
	var roll_time := float(_defense.get("roll_time", 0.30))
	var recovery := float(_defense.get("roll_recovery", 0.0))
	var elapsed := roll_time + recovery - _state_timer
	if elapsed < roll_time:
		velocity = IsoMath.iso_move_velocity(_roll_dir, float(_defense.get("roll_speed", ROLL_SPEED)) * cores.get_move_speed_mult())
	else:
		# «Неуклюжий» хвост тяжёлого переката: герой гасит инерцию и на миг открыт.
		velocity = velocity.lerp(Vector2.ZERO, clampf(18.0 * delta, 0.0, 1.0))
	rig.set_pose("dodge", _facing, clampf(elapsed / roll_time, 0.0, 1.0), 0.0, delta)

	# NieR-style instant Dodge Counter cancel as soon as a Perfect Dodge occurs
	if _counter_window_timer > 0.0 and Input.is_action_just_pressed("attack_primary"):
		_start_counter_attack()
		return
	if Input.is_action_just_pressed("dodge") and _try_kick_off():
		return
	# Выпад из Переката (Самурай): ЛКМ во время переката — сразу выпад.
	if loadout.has_passive("roll_slash") and Input.is_action_just_pressed("attack_primary") and current_weapon != null:
		_iframe_timer = maxf(_iframe_timer, 0.08)
		_start_attack(current_weapon.dash_attack, false)
		return

	if _state_timer <= 0.14:
		if Input.is_action_just_pressed("attack_primary"):
			if _counter_window_timer > 0.0:
				_set_buffer("counter")
			else:
				_set_buffer("attack")
		elif Input.is_action_just_pressed("block_parry"):
			_set_buffer("parry")
		elif Input.is_action_just_pressed("use_belt"):
			_set_buffer("use_belt")
		elif Input.is_action_just_pressed("skill_q"):
			_set_buffer("skill_q")
		elif Input.is_action_just_pressed("skill_e"):
			_set_buffer("skill_e")

	if _state_timer <= 0.0:
		_state = State.LOCOMOTION
		_consume_buffered_action(move_input)


func _process_charging_heavy(delta: float) -> void:
	if _try_deflect_cancel():
		return
	_attack_hold_time += delta
	velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
	_facing = targeting.aim_direction()
	var charge_prog := clampf(_attack_hold_time / 0.34, 0.0, 0.99)
	rig.set_pose("windup", _facing, charge_prog, -20.0 * charge_prog, delta)

	if Input.is_action_just_released("attack_primary") or not Input.is_action_pressed("attack_primary"):
		_attack_btn_down = false
		if _attack_hold_time >= 0.30:
			_start_attack(current_weapon.heavy_attack, current_weapon.hyperarmor_on_heavy)
		else:
			var idx := _combo_step % current_weapon.combo_attacks.size()
			var atk := current_weapon.combo_attacks[idx]
			var is_finisher := (idx == current_weapon.combo_attacks.size() - 1)
			var ha := current_weapon.hyperarmor_on_finisher and is_finisher
			_combo_step = (idx + 1) % current_weapon.combo_attacks.size()
			_combo_reset_timer = 0.95
			_start_attack(atk, ha)


func _start_roll(move_input: Vector2) -> void:
	if not cores.try_spend_dodge_charge():
		return
	is_blocking = false
	is_stealth = false
	_is_skill_attack = false
	_is_counter_attack = false
	_dodge_recorded_this_roll = false
	_arm_perfect_dodge()
	_iframe_timer = float(_defense.get("iframes", 0.28))
	if cores.burn_active_timer > 0.0:
		cores.burn_active_timer = maxf(0.0, cores.burn_active_timer - 2.0)
	_roll_dir = move_input.normalized() if move_input.length_squared() > 0.01 else _facing
	if habit_memory != null and in_combat:
		var ref_enemy: Node2D = lock_on_target if (lock_on_target != null and is_instance_valid(lock_on_target)) else targeting.nearest_enemy(160.0)
		if ref_enemy != null:
			habit_memory.record_roll(_roll_dir, ref_enemy.global_position - global_position)
	_facing = _roll_dir
	_state = State.ROLL
	_state_timer = float(_defense.get("roll_time", 0.30)) + float(_defense.get("roll_recovery", 0.0))
	# Скачок (Маг): рывок — мгновенный телепорт сквозь врагов (стены держат).
	if loadout.has_passive("blink"):
		var old_mask := collision_mask
		collision_mask = collision_mask & ~4
		_event(&"blink_started")
		move_and_collide(IsoMath.iso_move_velocity(_roll_dir, 84.0))
		collision_mask = old_mask
		reset_physics_interpolation()
		_event(&"blink_ended")
		_state_timer = 0.14
	_buffered_action = ""
	emit_signal("combat_activity")
	_event(&"roll")


# ------------------------------------------------------------------ идеальное уклонение
# Условие: Рывок нажат в зоне удара, когда её контур уже белый (то же окно, что у парирования),
# и удар не достал. Прошёл насквозь или выкатился — неважно. Ранний Рывок награды не даёт.

func _arm_perfect_dodge() -> void:
	_disarm_perfect_dodge()
	if not bool(_defense.get("perfect_dodge", true)):
		return
	_dodge_from = global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		var enemy := e as EnemyBase2D
		if enemy != null and enemy.is_strike_imminent() and enemy.threatens(global_position):
			_dodge_threat = enemy
			return
	for p in get_tree().get_nodes_in_group("projectile"):
		var bolt := p as Projectile2D
		if bolt != null and bolt.time_to_hit(global_position) <= DefenseProfiles2D.PARRY_WINDOW_SEC:
			_dodge_bolt = bolt
			return


func _disarm_perfect_dodge() -> void:
	_dodge_threat = null
	_dodge_bolt = null
	_dodge_threat_struck = false


## Выкатился из зоны: награда приходит, как только удар пошёл и уже не достаёт.
func _watch_perfect_dodge() -> void:
	if _dodge_bolt != null:
		if not is_instance_valid(_dodge_bolt) or _dodge_bolt.is_queued_for_deletion():
			_disarm_perfect_dodge()
		elif _dodge_bolt.time_to_hit(_dodge_from) == INF:
			_reward_perfect_dodge(_dodge_bolt.shooter(), false)
	elif _dodge_threat != null:
		if not is_instance_valid(_dodge_threat) or _dodge_threat.is_dead():
			_disarm_perfect_dodge()
		elif _dodge_threat.is_swinging() and _dodge_threat.threatens(global_position):
			_dodge_threat_struck = true
		elif _dodge_threat.is_swinging() or _dodge_threat_struck:
			_reward_perfect_dodge(_dodge_threat, true)
		elif not _dodge_threat.is_strike_imminent():
			_disarm_perfect_dodge()  # Замах сорван: уклоняться было не от чего.


## Награда: заряд Рывка и окно контратаки; ближний враг открыт на то же время.
## Поток и урон по Стойке — только за парирование (RULES.md).
func _reward_perfect_dodge(attacker: Node2D, is_melee: bool) -> void:
	_disarm_perfect_dodge()
	_record_dodge()
	_open_counter_window("dodge", attacker)
	var enemy := attacker as EnemyBase2D
	var exposed := is_melee and enemy != null and enemy.expose(COUNTER_WINDOW)
	var refunded := cores.refund_dodge_charge(1)
	_event(&"perfect_dodge", {"from": _dodge_from, "attacker": enemy, "exposed": exposed, "refunded": refunded})
	emit_signal("hit_stop_requested", 0.045, 0.8)
	emit_signal("combat_activity")


## Тень учится на любом уклонении, не только на идеальном.
func _record_dodge() -> void:
	if habit_memory != null and not _dodge_recorded_this_roll:
		habit_memory.record_defense("dodged")
	_dodge_recorded_this_roll = true


func _wall_between(point: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(global_position, point, 1)
	return not get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _try_context_finisher() -> bool:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var dist := IsoMath.iso_distance(global_position, enemy.global_position)
			var fin_range := 110.0 if loadout.has_passive("leap_finisher") else 46.0
			if dist <= fin_range and (bool(enemy.call("is_posture_broken")) or bool(enemy.call("can_be_backstabbed", global_position))):
				if dist > 40.0:
					if _wall_between(enemy.global_position):
						continue
					# Казнь с Разбега (Воин): прыжок к цели.
					var to_e := IsoMath.iso_dir_normalized(enemy.global_position - global_position)
					var old_mask := collision_mask
					collision_mask = collision_mask & ~4
					move_and_collide(IsoMath.screen_dir_to_iso_velocity(to_e, dist - 26.0))
					collision_mask = old_mask
					reset_physics_interpolation()
					_event(&"finisher_leap")
				if bool(enemy.call("is_posture_broken")):
					var riposte := CombatTypes.AttackData.new("riposte", 72.0, 0.0, 0.14, 70.0, true, false, false, true, 0.14, 0.15, 0.35, 36.0)
					_facing = IsoMath.iso_dir_normalized(enemy.global_position - global_position)
					_start_attack(riposte, true)
					return true
				if bool(enemy.call("can_be_backstabbed", global_position)):
					var backstab := CombatTypes.AttackData.new("backstab", 64.0, 48.0, 0.12, 65.0, true, true, false, false, 0.12, 0.14, 0.32, 34.0)
					_facing = IsoMath.iso_dir_normalized(enemy.global_position - global_position)
					_start_attack(backstab, true)
					return true
	return false


func _start_attack(atk: CombatTypes.AttackData, hyperarmor: bool, keep_special_flags: bool = false) -> void:
	if not keep_special_flags:
		_is_skill_attack = false
		_is_counter_attack = false
		_current_attack_360 = false
		_current_lunge_override = -1.0
		_current_skill = {}
		# Рунный Клинок: последний удар серии — взрыв по кругу.
		if current_weapon != null and current_weapon.finisher_aoe and not current_weapon.combo_attacks.is_empty() and atk == current_weapon.combo_attacks.back():
			_current_attack_360 = true
	if _is_skill_attack:
		_projectile_attack = _current_skill_projectile
	elif _is_counter_attack or current_weapon == null:
		_projectile_attack = false
	else:
		_projectile_attack = current_weapon.ranged and (atk == current_weapon.heavy_attack or current_weapon.combo_attacks.has(atk))
	is_blocking = false
	_current_attack = atk
	_current_hyperarmor = hyperarmor
	_hit_targets.clear()
	_buffered_action = ""
	if not _is_counter_attack:
		_facing = targeting.aim_direction(195.0 if _projectile_attack else 78.0)
	_state = State.ATTACK_WINDUP
	_state_timer = atk.windup_time
	emit_signal("combat_activity")
	if habit_memory != null and in_combat and current_weapon != null and not _is_skill_attack:
		if atk == current_weapon.heavy_attack:
			habit_memory.record_heavy_attack()
		elif current_weapon.combo_attacks.has(atk):
			habit_memory.record_light_attack(Time.get_ticks_msec() / 1000.0)


# Своя анимация удара серии (anim_tag "combo5_N" → поза "windup_cN" и т.д.), если она есть в листе.
func _attack_pose(base: String) -> String:
	if _is_skill_attack:
		var skill_variant := "%s_%s" % [base, str(_current_skill.get("id", ""))]
		return skill_variant if rig.has_pose(skill_variant, _facing) else base
	if _current_attack == null or _current_attack.anim_tag == "":
		return base
	var tag := _current_attack.anim_tag
	var us := tag.rfind("_")
	if us < 0:
		return base
	var variant := "%s_c%s" % [base, tag.substr(us + 1)]
	return variant if rig.has_pose(variant, _facing) else base


func _process_attack_windup(delta: float) -> void:
	if _try_deflect_cancel():
		return
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
	var prog := 1.0 - clampf(_state_timer / maxf(_current_attack.windup_time, 0.01), 0.0, 1.0)
	rig.set_pose(_attack_pose("windup"), _facing, prog, 0.0, delta)
	if _state_timer <= 0.0:
		_state = State.ATTACK_ACTIVE
		_state_timer = _current_attack.active_time
		if _is_skill_attack and bool(_current_skill.get("charged", false)):
			emit_signal("hit_stop_requested", 0.06, 4.2)
		if _projectile_attack:
			_emit_attack_projectiles()
		elif not _is_skill_attack and not _is_counter_attack and current_weapon != null and current_weapon.summon_count > 0:
			summon_soldiers_requested.emit(current_weapon.summon_count, _current_attack.is_heavy)
		if _is_skill_attack:
			var heal_s := float(_current_skill.get("heal_summons_pct", 0.0))
			var refund_s := int(_current_skill.get("refund_summon_charges", 0))
			if heal_s > 0.0 or refund_s > 0:
				summon_support_requested.emit(heal_s, refund_s, str(_current_skill.get("name", "")))
		var ring_radius := 0.0
		if _current_attack_360 and not _projectile_attack:
			ring_radius = maxf(48.0, _current_skill_reach if _is_skill_attack else current_weapon.reach_px + 8.0)
		_event(&"attack_released", {
			"facing": _facing,
			"weapon": current_weapon,
			"heavy": _current_attack.is_heavy,
			"counter": _is_counter_attack,
			"skill": _is_skill_attack,
			"charged": _is_skill_attack and bool(_current_skill.get("charged", false)),
			"skill_tint": _current_skill_tint,
			"skill_vfx": _current_skill_vfx,
			"oiled": cores.oil_buff_timer > 0.0,
			"empowered": empowered_strike,
			"ring_radius": ring_radius,
			# У листа с нарисованным мечом след удара уже в кадрах серии.
			"slash_in_sheet": rig.has_baked_weapon() and _attack_pose("attack") != "attack",
		})


func _process_attack_active(delta: float) -> void:
	if _try_deflect_cancel():
		return
	_state_timer -= delta
	var prog := 1.0 - clampf(_state_timer / maxf(_current_attack.active_time, 0.01), 0.0, 1.0)
	var lunge_spd := _current_lunge_override if _current_lunge_override > 0.0 else _current_attack.lunge_speed
	velocity = IsoMath.screen_dir_to_iso_velocity(_facing, lunge_spd) * (1.0 - prog * 0.65)
	rig.set_pose(_attack_pose("attack"), _facing, prog, 0.0, delta)

	for e in ([] if _projectile_attack else get_tree().get_nodes_in_group("enemy")):
		if e in _hit_targets:
			continue
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var dist := IsoMath.iso_distance(global_position, enemy.global_position)
			var reach := current_weapon.reach_px + (8.0 if _current_attack.is_heavy else 0.0)
			if _is_skill_attack:
				reach = _current_skill_reach
			elif _is_counter_attack:
				reach = current_weapon.counter_reach_px
			var in_zone := false
			if _current_attack_360:
				in_zone = dist <= reach
			else:
				# Своя форма зоны у каждого удара серии (дуга / выпад / круг / клин), см. CombatTypes.zone_contains.
				in_zone = CombatTypes.zone_contains(_current_attack, _facing, enemy.global_position - global_position, reach)
			if in_zone:
				_hit_targets.append(enemy)
				_deliver_hit(enemy)

	if _state_timer <= 0.0:
		_state = State.ATTACK_RECOVERY
		_state_timer = _current_attack.recovery_time


func _deliver_hit(enemy: Node2D) -> void:
	var dmg := _current_attack.damage * cores.get_candy_damage_mult()
	var pos_dmg := _current_attack.posture_damage * cores.get_candy_damage_mult() * cores.get_flow_posture_mult()
	if _is_counter_attack:
		dmg *= _counter_power * current_weapon.counter_mult
		pos_dmg *= _counter_power * current_weapon.counter_mult
	if not _is_skill_attack:
		dmg *= _weapon_damage_mult()
		if _current_attack.is_backstab or _current_attack.is_riposte:
			dmg *= current_weapon.backstab_mult
	# Хрупкий Лёд (Чародей): тяжёлый удар, контратака или навык по обмороженному врагу раскалывает лёд.
	if loadout.has_passive("shatter") and enemy.has_method("has_status") and bool(enemy.call("has_status", "frost")) and (_current_attack.is_heavy or _is_counter_attack or _is_skill_attack):
		pos_dmg += 45.0
		enemy.call("clear_status", "frost")
		_event(&"ice_shattered")
		emit_signal("toast_requested", "Хрупкий Лёд: лёд расколот!", Color(0.70, 0.94, 1.0))
	# Бесшумное Убийство (Тень): удар в спину по ничего не заметившему обычному врагу — насмерть.
	if loadout.has_passive("silent_kill") and _current_attack.is_backstab and not (enemy is EnemyKnight2D):
		dmg = maxf(dmg, float(enemy.get("hp")) + 1.0)
	var was_burning := enemy.has_method("has_status") and bool(enemy.call("has_status", "burn"))
	if cores.oil_buff_timer > 0.0 and not _is_skill_attack:
		dmg *= 1.20
	if empowered_strike:
		pos_dmg *= current_weapon.parry_empower_posture_mult
		empowered_strike = false
		rig.set_empowered_glow(false)

	var stun_add := current_weapon.stun_buildup_heavy if _current_attack.is_heavy else current_weapon.stun_buildup_light
	if _is_skill_attack:
		stun_add = _current_skill_stun
	elif _is_counter_attack:
		stun_add = current_weapon.counter_stun

	var push_dir := IsoMath.iso_dir_normalized(enemy.global_position - global_position)
	var hit_res: Dictionary = enemy.call("receive_attack", dmg, pos_dmg, stun_add, push_dir, _current_attack)
	# Детонация (Пиромант): горящий враг, убитый тобой, взрывается.
	if was_burning and loadout.has_passive("detonate") and bool(enemy.call("is_dead")):
		_detonate_at(enemy)
	var hs := _current_attack.hit_stop
	var shake := 3.0 if _current_attack.is_heavy else 1.5
	if bool(hit_res.get("evaded", false)):
		return
	elif bool(hit_res.get("parried_player", false)):
		_event(&"hit_deflected")
		apply_enemy_parry_stun(enemy, float(hit_res.get("stun_dur", 1.05)))
		return
	elif bool(hit_res.get("deflected", false)):
		hs = 0.09
		shake = 3.2
		_event(&"hit_deflected")
		_apply_defense_focus_loss(18.0)
		emit_signal("hit_stop_requested", hs, shake)
		return

	# Статусы: оружие, навык, смазки. Сквозь блок проходит 35%.
	if enemy.has_method("add_status_buildup"):
		var st_mult := 0.35 if bool(hit_res.get("blocked", false)) else 1.0
		for st in _get_hit_statuses():
			enemy.call("add_status_buildup", str(st[0]), float(st[1]) * st_mult)
	# Проклятый Серп и навыки Некроманта: намеренно срабатывают при любом попадании по хитбоксу (даже в полный блок) —
	# снижают защиту на 10% и вешают отравление на 1 минуту (10% макс. ОЗ).
	if _is_skill_attack:
		var shred: Array = _current_skill.get("defense_shred", [])
		if shred.size() >= 2 and enemy.has_method("apply_defense_shred"):
			enemy.call("apply_defense_shred", float(shred[0]), float(shred[1]))
		var cpoison: Array = _current_skill.get("cursed_poison", [])
		if cpoison.size() >= 2 and enemy.has_method("apply_cursed_poison"):
			enemy.call("apply_cursed_poison", float(cpoison[0]), float(cpoison[1]))
	elif current_weapon != null:
		if current_weapon.defense_shred_pct > 0.0 and enemy.has_method("apply_defense_shred"):
			enemy.call("apply_defense_shred", current_weapon.defense_shred_pct, current_weapon.defense_shred_duration)
		if current_weapon.slow_poison_max_hp_pct > 0.0 and enemy.has_method("apply_cursed_poison"):
			enemy.call("apply_cursed_poison", current_weapon.slow_poison_max_hp_pct, current_weapon.slow_poison_duration)

	# Award combat Focus on successful non-deflected hits
	if _current_attack.is_riposte or _current_attack.is_backstab:
		_award_combat_focus(20.0)
	elif _is_counter_attack and not _counter_focus_awarded_this_swing:
		_counter_focus_awarded_this_swing = true
		_award_combat_focus(current_weapon.counter_focus_gain)
		_event(&"counter_landed", {"tint": current_weapon.counter_tint})
	elif not _is_skill_attack and not bool(hit_res.get("blocked", false)):
		_award_combat_focus(4.0)

	var outcome := &"flesh"
	if bool(hit_res.get("broken", false)):
		hs = 0.13
		shake = 4.5
		outcome = &"broken"
	elif bool(hit_res.get("guard_crushed", false)):
		hs = 0.10
		shake = 3.6
		outcome = &"guard_crushed"
	elif bool(hit_res.get("blocked", false)):
		hs = 0.04
		shake = 1.8
		outcome = &"blocked"
	elif bool(hit_res.get("stun_procced", false)):
		hs = 0.11
		shake = 4.0
		outcome = &"stunned"
	elif _current_attack.is_riposte or _current_attack.is_backstab:
		outcome = &"execution"
	elif _is_counter_attack:
		hs = maxf(hs, 0.095)
		shake = maxf(shake, 3.8)
		outcome = &"counter"
	_event(&"hit_landed", {"outcome": outcome, "heavy": _current_attack.is_heavy})
	emit_signal("hit_stop_requested", hs, shake)
	emit_signal("camera_kick_requested", push_dir, 2.0 if (_current_attack.is_heavy or bool(hit_res.get("broken", false))) else 1.0)


func _process_attack_recovery(delta: float, move_input: Vector2) -> void:
	if _try_deflect_cancel():
		return
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
	var rec_prog := 1.0 - clampf(_state_timer / maxf(_current_attack.recovery_time, 0.01), 0.0, 1.0)
	rig.set_pose(_attack_pose("recovery"), _facing, rec_prog, 0.0, delta)

	if Input.is_action_just_pressed("dodge") and cores.can_dodge():
		_is_skill_attack = false
		_is_counter_attack = false
		_start_roll(move_input)
		return
	if Input.is_action_just_pressed("block_parry"):
		_set_buffer("parry")
	elif Input.is_action_just_pressed("use_belt"):
		_set_buffer("use_belt")
	elif Input.is_action_just_pressed("skill_q"):
		_set_buffer("skill_q")
	elif Input.is_action_just_pressed("skill_e"):
		_set_buffer("skill_e")
	elif Input.is_action_just_pressed("attack_primary"):
		if _counter_window_timer > 0.0:
			_set_buffer("counter")
		else:
			_set_buffer("attack")

	if _state_timer <= 0.0:
		_current_hyperarmor = false
		_is_skill_attack = false
		_is_counter_attack = false
		_current_attack_360 = false
		_current_lunge_override = -1.0
		if not _consume_buffered_action(move_input):
			_state = State.LOCOMOTION


func receive_enemy_attack(
	damage: float,
	posture_dmg: float,
	knock_dir: Vector2,
	status_id: String = "",
	status_amt: float = 0.0,
	attacker: Node2D = null,
	attack_flags: Dictionary = {}
) -> String:
	if _state == State.DEAD:
		return "dead"

	# Красная атака: блок не держит, спасают парирование и перекат.
	var perilous := bool(attack_flags.get("perilous", false))

	if _iframe_timer > 0.0:
		if _state == State.ROLL and bool(_defense.get("perfect_dodge", true)):
			_record_dodge()
		if _dodge_threat != null or _dodge_bolt != null:
			var enemy := attacker as EnemyBase2D
			_reward_perfect_dodge(attacker, enemy != null and enemy.is_swinging())
			# Микири (Убийца): рывок навстречу опасной атаке — наступить на оружие.
			if loadout.has_passive("mikiri") and (perilous or bool(attack_flags.get("is_crit", false))) and attacker != null and is_instance_valid(attacker):
				var to_att := IsoMath.iso_dir_normalized(attacker.global_position - global_position)
				if _roll_dir.normalized().dot(to_att) > 0.35:
					_passive_stagger(attacker, 60.0, 1.0)
					_event(&"mikiri", {"toward": attacker.global_position - global_position})
					emit_signal("toast_requested", "✦ МИКИРИ!", Color(0.82, 0.74, 1.0))
		return "dodged"
	_disarm_perfect_dodge()  # Удар достал: уклонения не вышло.

	emit_signal("combat_activity")
	var to_enemy := Vector2(knock_dir.x, knock_dir.y * 2.0).normalized()
	var fwd_w := Vector2(_facing.x, _facing.y * 2.0).normalized()
	var front_facing := fwd_w.dot(-to_enemy) > -0.15

	# Perfect Parry (Deflect) -> resets spam penalty, refunds 1 Dodge Charge & opens Counter-Attack window
	if is_blocking and _parry_window_timer > 0.0 and front_facing:
		_perfect_parry_frame = Engine.get_physics_frames()
		_parry_spam_count = 0
		_parry_spam_reset_timer = 0.0
		if habit_memory != null:
			habit_memory.record_defense("parried")
		_register_waver_parry(attacker)
		# Контратака после парирования — только у стилей, где оно «полное».
		# У лёгких (Тень) парирование просто отбивает удар.
		var parry_full := float(_defense.get("parry_counter_mult", 1.0)) > 0.0
		if parry_full:
			_open_counter_window("parry", attacker)
		_block_counter_timer = 0.0
		if parry_full:
			cores.refund_dodge_charge(1)
		var bonus_focus := current_weapon.parry_bonus_focus if (current_weapon != null and parry_full) else 0.0
		_award_combat_focus((float(_defense.get("parry_focus", 24.0)) + bonus_focus) * (2.0 if oath_timer > 0.0 else 1.0))
		if parry_full and current_weapon != null and current_weapon.parry_empower_posture_mult > 1.0:
			empowered_strike = true
			rig.set_empowered_glow(true)
		var to_attacker := -knock_dir
		if attacker != null and is_instance_valid(attacker):
			to_attacker = attacker.global_position - global_position
		_event(&"perfect_parry", {"toward": to_attacker})
		if not parry_full:
			# Лёгкий стиль: удар отбит без урона, но враг не сбит с ритма
			# (не теряет Стойку и не шатается) — продолжать серию придётся уворотом.
			emit_signal("hit_stop_requested", 0.05, 1.0)
			emit_signal("camera_kick_requested", to_attacker, 1.0)
			return "blocked"
		# Хитстоп 85 мс (цель 60–90 мс) + толчок камеры к врагу.
		emit_signal("hit_stop_requested", 0.085, 1.6)
		emit_signal("camera_kick_requested", to_attacker, 2.0)
		return "parried"

	var knock_spd := float(attack_flags.get("knockback_speed", 82.0))
	var focus_loss_ov := float(attack_flags.get("focus_loss_override", -1.0))

	# Standard Guard Block -> drains Focus (towards 0 = Concentration Break stun on 6s CD)
	# Любой исход, кроме идеального парирования, обрывает серию Колебания.
	_reset_waver_chain()
	if is_blocking and front_facing and not perilous:
		if habit_memory != null:
			habit_memory.record_defense("blocked")
		_block_counter_timer = GUARD_COUNTER_WINDOW
		var chip := 0.0 if oath_timer > 0.0 else float(_defense.get("block_chip", 0.15))
		cores.hp = maxf(0.0, cores.hp - damage * chip)
		var blocked_stun := _apply_status(status_id, status_amt * BLOCKED_STATUS_MULT)
		velocity = IsoMath.screen_dir_to_iso_velocity(knock_dir, 68.0)
		_event(&"guard_hit")
		emit_signal("hit_stop_requested", 0.045, 1.2)
		emit_signal("camera_kick_requested", knock_dir, 1.0)
		if cores.hp <= 0.0:
			_die()
			return "killed"
		var blk_focus_loss := maxf(14.0, posture_dmg * 0.65)
		var guard_broke := _apply_defense_focus_loss(blk_focus_loss * cores.get_depleted_block_focus_mult() * float(_defense.get("block_focus_mult", 1.0)))
		if blocked_stun and not guard_broke:
			_start_stun()
		return "blocked"

	# Direct Hit -> drains Focus & applies damage/status
	if is_blocking and front_facing:
		is_blocking = false
		emit_signal("toast_requested", "Красная атака пробивает блок: парируй или уходи перекатом", Color(1.0, 0.36, 0.32))
	if habit_memory != null:
		habit_memory.record_defense("hit")
	var is_crit := bool(attack_flags.get("is_crit", false))
	var final_dmg := damage * (0.80 if (_current_hyperarmor and not is_crit) else 1.0) * cores.get_phys_damage_taken_mult()
	cores.hp = maxf(0.0, cores.hp - final_dmg)

	if _state == State.USING_ITEM:
		_active_belt_item = {}
		_state = State.LOCOMOTION

	if cores.interrupt_hot_on_direct_hit():
		_event(&"heal_interrupted")
		emit_signal("hot_interrupted")
		emit_signal("toast_requested", "Лечение сорвано ударом!", Color(0.96, 0.36, 0.34))

	var stunned := _apply_status(status_id, status_amt)

	_event(&"hurt", {"crit": is_crit})
	if is_crit:
		emit_signal("hit_stop_requested", 0.12, 4.4)
		emit_signal("camera_kick_requested", knock_dir, 3.0)
		emit_signal("toast_requested", "КРИТИЧЕСКИЙ УДАР ВРАГА! (-%d ОЗ)" % int(round(final_dmg)), Color(1.0, 0.32, 0.28))
	else:
		emit_signal("hit_stop_requested", 0.07, 2.6)
		emit_signal("camera_kick_requested", knock_dir, 2.0)

	if cores.hp <= 0.0:
		_die()
		return "killed"

	var direct_focus_loss := focus_loss_ov if focus_loss_ov >= 0.0 else maxf(18.0, posture_dmg * 0.95)
	var broke_focus := _apply_defense_focus_loss(direct_focus_loss)
	if stunned and not broke_focus:
		velocity = IsoMath.screen_dir_to_iso_velocity(knock_dir, knock_spd)
		_start_stun()
		return "hit"
	if is_crit:
		velocity = IsoMath.screen_dir_to_iso_velocity(knock_dir, knock_spd)
		if not broke_focus:
			_state = State.STAGGER
			_state_timer = 0.28
		return "hit"

	var custom_stun := float(attack_flags.get("custom_stun_dur", 0.24))
	# Ответ Ярости (Берсерк): после пропущенного удара — окно контрудара с гипербронёй.
	if not broke_focus and loadout.has_passive("revenge") and attacker != null and is_instance_valid(attacker):
		_open_counter_window("revenge", attacker)
		_counter_window_timer = COUNTER_WINDOW + custom_stun
	if not broke_focus and not _current_hyperarmor:
		velocity = IsoMath.screen_dir_to_iso_velocity(knock_dir, knock_spd)
		_state = State.STAGGER
		_state_timer = custom_stun
	return "hit"


func _die() -> void:
	_state = State.DEAD
	_death_anim_t = 0.0
	is_blocking = false
	_current_hyperarmor = false
	_is_skill_attack = false
	_is_counter_attack = false
	_counter_window_timer = 0.0
	_active_belt_item = {}
	cores.hp_hot_remaining = 0.0
	if rig != null:
		rig.set_counter_window_glow(false)
		rig.set_ultimate_ready_aura(false)
	summons_clear_requested.emit(false)
	emit_signal("player_died")
