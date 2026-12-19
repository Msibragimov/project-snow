@tool
class_name Player2D
extends CharacterBody2D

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
signal player_projectile_requested(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float, tint: Color)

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
const MAX_FOCUS: float = 100.0

const WALK_SPEED: float = 82.0
const SPRINT_SPEED: float = 130.0
const STEALTH_SPEED: float = 48.0
const BLOCK_SPEED: float = 44.0
const ROLL_SPEED: float = 165.0
const PARRY_WINDOW_BASE: float = 0.22
const PARRY_SPAM_RESET_SEC: float = 0.85
const FRONTAL_ASSIST_HALF_ANGLE_DEG: float = 24.0
const MOUSE_FLICK_THRESHOLD_PX: float = 26.0
const TARGET_SWITCH_COOLDOWN_SEC: float = 0.20
const COUNTER_WINDOW: float = 0.65
const GUARD_COUNTER_WINDOW: float = 0.45
const INPUT_BUFFER_WINDOW: float = 0.16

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
var lock_on_target: Node2D = null
# Память Тени (ShadowMemory2D): сюда пишутся привычки игрока. Назначает Prototype2DMain.
var habit_memory: ShadowMemory2D = null

# Колебание: N идеальных парирований подряд по одному врагу ломают его волю.
const WAVER_PARRIES_NEEDED: int = 3
const WAVER_CHAIN_TIMEOUT: float = 8.0
var _waver_chain_target: Node2D = null
var _waver_chain_count: int = 0
var _waver_chain_timer: float = 0.0

# Защитный стиль (DefenseProfiles2D): заряды Рывка, перекат, окно парирования, цена блока.
# В MVP Воин = «knight». Для плейтеста в debug-сборке стиль переключается клавишей F7.
@export var defense_style: String = DefenseProfiles2D.DEFAULT_STYLE
var _defense: Dictionary = {}
# Сила текущей контратаки (множитель урона и Стойки) по профилю защиты.
var _counter_power: float = 1.0

var q_skills: Array[Dictionary] = []
var e_skills: Array[Dictionary] = []
var q_skill_index: int = 0
var e_skill_index: int = 0

var current_weapon: WeaponDb2D.WeaponDef
var rig: SpriteRig2D
var sfx: SfxSynth
var torch_light: PointLight2D

var _facing: Vector2 = Vector2(0.0, 1.0)
var _state: int = State.LOCOMOTION
var _state_timer: float = 0.0
var _parry_window_timer: float = 0.0
var _parry_spam_count: int = 0
var _parry_spam_reset_timer: float = 0.0
var _lock_acquired_this_press: bool = false
var _lock_switched_this_hold: bool = false
var _mouse_flick_accum: Vector2 = Vector2.ZERO
var _target_switch_cd: float = 0.0
var _counter_window_timer: float = 0.0
var _counter_kind: String = ""
var _counter_target: Node2D = null
var _block_counter_timer: float = 0.0
var _iframe_timer: float = 0.0
var _perfect_dodge_triggered_this_roll: bool = false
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
var _is_counter_attack: bool = false
var _is_ultimate_attack: bool = false
var _current_attack_360: bool = false
var _current_ult_pattern: String = ""
var _current_lunge_override: float = -1.0
var _counter_focus_awarded_this_swing: bool = false
var _hit_targets: Array[Node] = []
var _roll_dir: Vector2 = Vector2(0.0, 1.0)
var _step_sfx_timer: float = 0.0
var _torch_time: float = 0.0
var _current_hyperarmor: bool = false
var _ult_hint_cooldown: float = 0.0

var _active_belt_item: Dictionary = {}
var _item_cast_duration: float = 1.3
var _item_committed: bool = false

var _buffered_action: String = ""
var _buffer_timer: float = 0.0
var _ui_input_lock_timer: float = 0.0
var _wait_attack_release: bool = false


func _ready() -> void:
	set_defense_style(defense_style)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 2
	collision_mask = 1 | 4

	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var shape := CircleShape2D.new()
		shape.radius = 7.0
		col.shape = shape
		col.position = Vector2(0.0, -2.0)
		add_child(col)

	var prev_rig := get_node_or_null("WarriorRig")
	if prev_rig != null:
		prev_rig.free()
	rig = SpriteRig2D.new()
	rig.name = "WarriorRig"
	rig.setup("hero_warrior", false)
	add_child(rig)

	torch_light = get_node_or_null("TorchLight") as PointLight2D
	if torch_light == null:
		torch_light = PointLight2D.new()
		torch_light.name = "TorchLight"
		torch_light.texture = AssetCache2D.get_texture("res://assets/sprites_2d/light_radial_dither.png")
		torch_light.texture_scale = 2.15
		torch_light.color = Color(1.0, 0.70, 0.36, 1.0)
		torch_light.energy = 1.25
		torch_light.position = Vector2(0.0, -16.0)
		torch_light.shadow_enabled = true
		torch_light.shadow_filter = PointLight2D.SHADOW_FILTER_NONE
		add_child(torch_light)

	equip_weapon("north_sword", true)
	rig.set_pose("idle", Vector2(1.0, -0.5).normalized(), 0.0, 0.0, 0.0)

	if Engine.is_editor_hint():
		set_physics_process(false)
		set_process_unhandled_input(false)
		return

	add_to_group("player")
	_init_skills()


func _init_skills() -> void:
	q_skills = [
		{
			"id": "earth_cleave",
			"name": "Рассечение Земли",
			"icon": "skill_earth",
			"vfx": "skill_earth",
			"cost": 22.0,
			"tint": Color(1.0, 0.78, 0.32, 1.0),
			"atk": CombatTypes.AttackData.new("earth_cleave", 42.0, 44.0, 0.095, 84.0, true, false, false, false, 0.24, 0.16, 0.30, 84.0),
			"stun": 65.0,
			"reach": 60.0,
			"hyperarmor": true,
			"projectile": false,
		},
		{
			"id": "iron_rush",
			"name": "Железный Натиск",
			"icon": "skill_rush",
			"vfx": "slash_sword",
			"cost": 18.0,
			"tint": Color(0.84, 0.90, 1.0, 1.0),
			"atk": CombatTypes.AttackData.new("iron_rush", 28.0, 28.0, 0.075, 76.0, true, false, false, false, 0.14, 0.18, 0.24, 155.0),
			"stun": 28.0,
			"reach": 54.0,
			"hyperarmor": true,
			"projectile": false,
		},
	]
	e_skills = [
		{
			"id": "ash_spark",
			"name": "Искра Пепла",
			"icon": "skill_ember",
			"vfx": "skill_ember",
			"cost": 16.0,
			"tint": Color(1.0, 0.50, 0.20, 1.0),
			"atk": CombatTypes.AttackData.new("ash_spark", 32.0, 18.0, 0.060, 44.0, false, false, false, false, 0.18, 0.16, 0.24, 24.0),
			"stun": 10.0,
			"reach": 88.0,
			"hyperarmor": false,
			"projectile": true,
		},
		{
			"id": "frost_spike",
			"name": "Морозный Шип",
			"icon": "skill_frost",
			"vfx": "skill_frost",
			"cost": 20.0,
			"tint": Color(0.55, 0.88, 1.0, 1.0),
			"atk": CombatTypes.AttackData.new("frost_spike", 28.0, 22.0, 0.065, 48.0, true, false, false, false, 0.22, 0.16, 0.28, 18.0),
			"stun": 18.0,
			"reach": 84.0,
			"hyperarmor": false,
			"projectile": true,
		},
	]


func get_active_q_skill() -> Dictionary:
	if q_skills.is_empty():
		return {}
	q_skill_index = clampi(q_skill_index, 0, q_skills.size() - 1)
	return q_skills[q_skill_index]


func get_active_e_skill() -> Dictionary:
	if e_skills.is_empty():
		return {}
	e_skill_index = clampi(e_skill_index, 0, e_skills.size() - 1)
	return e_skills[e_skill_index]


func get_active_ultimate() -> Dictionary:
	if not cores.relic_unlocked:
		return {
			"id": "ult_steel_sunder",
			"name": "Раскол Стали",
			"subtitle": "Душа Воина",
			"vfx": "skill_earth",
			"tint": Color(1.0, 0.86, 0.42, 1.0),
			"atk": CombatTypes.AttackData.new("ult_steel_sunder", 54.0, 52.0, 0.12, 105.0, true, false, false, false, 0.18, 0.20, 0.28, 170.0),
			"reach": 82.0,
			"stun": 80.0,
			"aoe_360": true,
			"pattern": "steel_wave",
		}
	var e_sk := get_active_e_skill()
	if str(e_sk.get("id", "")) == "frost_spike":
		return {
			"id": "ult_frost_verdict",
			"name": "Ледяной Приговор",
			"subtitle": "Воин × Чародей",
			"vfx": "skill_frost",
			"tint": Color(0.46, 0.88, 1.0, 1.0),
			"atk": CombatTypes.AttackData.new("ult_frost_verdict", 46.0, 56.0, 0.12, 92.0, true, false, false, false, 0.16, 0.20, 0.26, 188.0),
			"reach": 84.0,
			"stun": 90.0,
			"aoe_360": true,
			"pattern": "frost_ring",
		}
	return {
		"id": "ult_cinder_rift",
		"name": "Разлом Горнила",
		"subtitle": "Воин × Пиромант",
		"vfx": "skill_ember",
		"tint": Color(1.0, 0.48, 0.16, 1.0),
		"atk": CombatTypes.AttackData.new("ult_cinder_rift", 48.0, 48.0, 0.12, 96.0, true, false, false, false, 0.18, 0.20, 0.28, 150.0),
		"reach": 76.0,
		"stun": 65.0,
		"aoe_360": true,
		"pattern": "ember_fan",
	}


func is_counter_ready() -> bool:
	return _counter_window_timer > 0.0 and _state != State.DEAD


func get_counter_prompt_name() -> String:
	if current_weapon == null:
		return "Контратака"
	return current_weapon.dodge_counter_name if _counter_kind == "dodge" else current_weapon.parry_counter_name


func get_item_cast_progress() -> float:
	if _state != State.USING_ITEM:
		return 0.0
	return clampf(1.0 - (_state_timer / maxf(_item_cast_duration, 0.01)), 0.0, 1.0)


func is_winding_up_attack() -> bool:
	return _state == State.CHARGING_HEAVY or _state == State.ATTACK_WINDUP


func is_using_item() -> bool:
	return _state == State.USING_ITEM


func is_heavy_or_skill_attack() -> bool:
	if _state != State.ATTACK_WINDUP and _state != State.ATTACK_ACTIVE:
		return false
	if _is_skill_attack or _is_ultimate_attack or _is_counter_attack:
		return true
	return _current_attack != null and _current_attack.is_heavy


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
	if not silent and sfx != null:
		sfx.play("sword_swing", 0.08, -7.0)
	emit_signal("weapon_changed", current_weapon)


func set_defense_style(style_id: String) -> void:
	defense_style = style_id if DefenseProfiles2D.PROFILES.has(style_id) else DefenseProfiles2D.DEFAULT_STYLE
	_defense = DefenseProfiles2D.get_profile(defense_style)
	cores.apply_defense_profile(_defense)


func get_defense_style_name() -> String:
	return str(_defense.get("name", defense_style))


func _cycle_weapon(dir: int) -> void:
	var next_id := "ash_greataxe" if current_weapon != null and current_weapon.id == "north_sword" else "north_sword"
	if dir != 0:
		equip_weapon(next_id)


func reset_vessel(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	reset_physics_interpolation()
	velocity = Vector2.ZERO
	cores.reset_fresh()
	is_stealth = false
	is_blocking = false
	empowered_strike = false
	in_combat = false
	soul_in_shadow = false
	lock_on_target = null
	_facing = Vector2(1.0, -0.5).normalized()
	_state = State.LOCOMOTION
	_state_timer = 0.0
	_parry_window_timer = 0.0
	_parry_spam_count = 0
	_parry_spam_reset_timer = 0.0
	_lock_acquired_this_press = false
	_lock_switched_this_hold = false
	_mouse_flick_accum = Vector2.ZERO
	_target_switch_cd = 0.0
	_counter_window_timer = 0.0
	_counter_kind = ""
	_counter_target = null
	_block_counter_timer = 0.0
	_iframe_timer = 0.0
	_perfect_dodge_triggered_this_roll = false
	_combo_step = 0
	_attack_btn_down = false
	_attack_hold_time = 0.0
	_current_hyperarmor = false
	_is_skill_attack = false
	_is_counter_attack = false
	_is_ultimate_attack = false
	_current_attack_360 = false
	_current_ult_pattern = ""
	_current_lunge_override = -1.0
	_buffered_action = ""
	_buffer_timer = 0.0
	_active_belt_item = {}
	_item_committed = false
	equip_weapon(current_weapon.id if current_weapon != null else "north_sword", true)
	rig.set_counter_window_glow(false)
	rig.set_ultimate_ready_aura(false)
	rig.set_pose("idle", _facing, -1.0, 0.0, 0.0)
	emit_signal("belt_changed")
	emit_signal("skills_changed")


func respawn_at_bonfire(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	reset_physics_interpolation()
	velocity = Vector2.ZERO
	cores.on_death_reset_cores()
	is_stealth = false
	is_blocking = false
	is_resting = false
	empowered_strike = false
	in_combat = false
	in_ice_water = false
	lock_on_target = null
	_facing = Vector2(1.0, -0.5).normalized()
	_state = State.LOCOMOTION
	_state_timer = 0.0
	_parry_window_timer = 0.0
	_parry_spam_count = 0
	_parry_spam_reset_timer = 0.0
	_lock_acquired_this_press = false
	_lock_switched_this_hold = false
	_mouse_flick_accum = Vector2.ZERO
	_target_switch_cd = 0.0
	_counter_window_timer = 0.0
	_counter_kind = ""
	_counter_target = null
	_block_counter_timer = 0.0
	_iframe_timer = 0.0
	_perfect_dodge_triggered_this_roll = false
	_combo_step = 0
	_attack_btn_down = false
	_attack_hold_time = 0.0
	_current_hyperarmor = false
	_is_skill_attack = false
	_is_counter_attack = false
	_is_ultimate_attack = false
	_current_attack_360 = false
	_current_ult_pattern = ""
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
	var res := cores.add_status("frost", 18.0 * delta)
	if res == "procced":
		if sfx:
			sfx.play("status_proc", 0.04, -2.0)
		emit_signal("toast_requested", "ОБМОРОЖЕНИЕ (-25% скорость, +20% физ. урон)", Color(0.45, 0.85, 1.0))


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
	if Engine.is_editor_hint() or get_tree().paused or _state == State.DEAD or is_resting:
		return
	if shift_down:
		if _state == State.LOCOMOTION:
			_cycle_weapon(1 if button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return
	if button_index == MOUSE_BUTTON_WHEEL_UP and not q_skills.is_empty():
		q_skill_index = (q_skill_index + 1) % q_skills.size()
		if sfx:
			sfx.play("ui_click", 0.05, -8.0)
		emit_signal("skills_changed")
	elif button_index == MOUSE_BUTTON_WHEEL_DOWN and not e_skills.is_empty():
		e_skill_index = (e_skill_index + 1) % e_skills.size()
		if sfx:
			sfx.play("ui_click", 0.05, -8.0)
		emit_signal("skills_changed")


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or get_tree().paused:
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
		rig.set_pose("death", _facing, 1.0, 0.0, delta)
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
	_handle_lock_on_input(delta)
	_validate_or_retarget_lock_on()
	_poll_belt_and_weapon_hotkeys()

	var is_casting_focus := (_state == State.ATTACK_WINDUP or _state == State.ATTACK_ACTIVE) and (_is_skill_attack or _is_ultimate_attack)
	var core_tick := cores.tick(delta, in_combat, is_casting_focus)
	if bool(core_tick.get("died", false)):
		_die()
		return
	_handle_core_tick_events(core_tick.get("events", []))

	if rig != null:
		var ult_info := get_active_ultimate()
		rig.set_ultimate_ready_aura(cores.is_ultimate_ready(), ult_info.get("tint", Color(1.0, 0.86, 0.42)))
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
		State.PARRY_STUNNED:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
			is_blocking = false
			rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = State.LOCOMOTION

	move_and_slide()
	_validate_or_retarget_lock_on()


func _update_timers(delta: float) -> void:
	if _parry_window_timer > 0.0:
		_parry_window_timer = maxf(0.0, _parry_window_timer - delta)
	if _parry_spam_reset_timer > 0.0:
		_parry_spam_reset_timer = maxf(0.0, _parry_spam_reset_timer - delta)
		if _parry_spam_reset_timer <= 0.0:
			_parry_spam_count = 0
	if _target_switch_cd > 0.0:
		_target_switch_cd = maxf(0.0, _target_switch_cd - delta)
	_mouse_flick_accum = _mouse_flick_accum.lerp(Vector2.ZERO, clampf(delta * 14.0, 0.0, 1.0))
	if _counter_window_timer > 0.0:
		_counter_window_timer = maxf(0.0, _counter_window_timer - delta)
		if _counter_window_timer <= 0.0:
			_counter_kind = ""
			_counter_target = null
	if _block_counter_timer > 0.0:
		_block_counter_timer = maxf(0.0, _block_counter_timer - delta)
	if _iframe_timer > 0.0:
		_iframe_timer = maxf(0.0, _iframe_timer - delta)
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
			return _try_start_skill(get_active_q_skill(), false)
		"skill_e":
			return _try_start_skill(get_active_e_skill(), true)
		"ultimate":
			return _try_start_ultimate()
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
			_start_attack(atk, 0.0, ha)
			return true
	return false


func _find_nearest_living_enemy(max_dist: float = 260.0, exclude: Node2D = null) -> Node2D:
	var best: Node2D = null
	var best_dist := max_dist
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == exclude:
			continue
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var d := IsoMath.iso_distance(global_position, (e as Node2D).global_position)
			if d < best_dist:
				best_dist = d
				best = e as Node2D
	return best


func _find_best_initial_lock_target(max_dist: float = 260.0) -> Node2D:
	var best: Node2D = null
	var best_score: float = 1e9
	var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var d := IsoMath.iso_distance(global_position, enemy.global_position)
			if d > max_dist:
				continue
			var to_e := Vector2(enemy.global_position.x - global_position.x, (enemy.global_position.y - global_position.y) * 2.0).normalized()
			var align_bonus := lerpf(1.35, 0.72, clampf((fwd.dot(to_e) + 1.0) * 0.5, 0.0, 1.0))
			var score := d * align_bonus
			if score < best_score:
				best_score = score
				best = enemy
	return best


func _switch_lock_target_in_direction(screen_dir: Vector2) -> bool:
	if lock_on_target == null or not is_instance_valid(lock_on_target):
		return false
	if screen_dir.length_squared() < 0.01:
		return false
	var dir_n := screen_dir.normalized()
	var best: Node2D = null
	var best_score: float = -1.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == lock_on_target:
			continue
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var cand := e as Node2D
			if IsoMath.iso_distance(global_position, cand.global_position) > 280.0:
				continue
			var delta_pos := cand.global_position - lock_on_target.global_position
			var dist := delta_pos.length()
			if dist < 2.0:
				continue
			var dot_val := delta_pos.normalized().dot(dir_n)
			if dot_val >= 0.25:
				var score := dot_val / maxf(dist * 0.015, 0.5)
				if score > best_score:
					best_score = score
					best = cand
	if best != null:
		lock_on_target = best
		_mouse_flick_accum = Vector2.ZERO
		if sfx != null:
			sfx.play("ui_click", 0.04, -9.0)
		return true
	return false


func handle_locked_mouse_motion(relative: Vector2) -> void:
	if get_tree().paused or lock_on_target == null or not is_instance_valid(lock_on_target) or _target_switch_cd > 0.0:
		return
	_mouse_flick_accum += relative
	if _mouse_flick_accum.length() >= MOUSE_FLICK_THRESHOLD_PX:
		var flick_dir := _mouse_flick_accum.normalized()
		_mouse_flick_accum = Vector2.ZERO
		if _switch_lock_target_in_direction(flick_dir):
			_target_switch_cd = TARGET_SWITCH_COOLDOWN_SEC


func _validate_or_retarget_lock_on() -> void:
	if lock_on_target == null:
		return
	if not is_instance_valid(lock_on_target) or bool(lock_on_target.call("is_dead")):
		var prev := lock_on_target
		lock_on_target = _find_nearest_living_enemy(260.0, prev)


func _handle_lock_on_input(_delta: float) -> void:
	if Input.is_action_just_pressed("lock_on"):
		_lock_switched_this_hold = false
		if lock_on_target == null:
			lock_on_target = _find_best_initial_lock_target(260.0)
			_lock_acquired_this_press = true
		else:
			_lock_acquired_this_press = false

	if Input.is_action_pressed("lock_on") and lock_on_target != null and not _lock_acquired_this_press:
		if _target_switch_cd <= 0.0:
			var switch_dir := Vector2.ZERO
			if Input.is_action_just_pressed("move_left"):
				switch_dir.x -= 1.0
			if Input.is_action_just_pressed("move_right"):
				switch_dir.x += 1.0
			if Input.is_action_just_pressed("move_up"):
				switch_dir.y -= 1.0
			if Input.is_action_just_pressed("move_down"):
				switch_dir.y += 1.0
			if switch_dir.length_squared() > 0.01:
				_switch_lock_target_in_direction(switch_dir)
				_lock_switched_this_hold = true
				_target_switch_cd = TARGET_SWITCH_COOLDOWN_SEC

	if Input.is_action_just_released("lock_on"):
		if lock_on_target != null and not _lock_acquired_this_press and not _lock_switched_this_hold:
			lock_on_target = null
		_lock_acquired_this_press = false
		_lock_switched_this_hold = false


func _poll_belt_and_weapon_hotkeys() -> void:
	if Input.is_action_just_pressed("weapon_1"):
		if _state == State.LOCOMOTION:
			equip_weapon("north_sword")
	elif Input.is_action_just_pressed("weapon_2"):
		if _state == State.LOCOMOTION:
			equip_weapon("ash_greataxe")
	elif Input.is_action_just_pressed("belt_prev"):
		cores.cycle_belt(-1)
		if sfx:
			sfx.play("ui_click", 0.05, -8.0)
		emit_signal("belt_changed")
	elif Input.is_action_just_pressed("belt_next"):
		cores.cycle_belt(1)
		if sfx:
			sfx.play("ui_click", 0.05, -8.0)
		emit_signal("belt_changed")


func _find_frontal_soft_target(base_dir: Vector2, max_dist: float, half_angle_deg: float) -> Node2D:
	var dir_w := Vector2(base_dir.x, base_dir.y * 2.0).normalized()
	if dir_w.length_squared() < 0.001:
		return null
	var min_dot := cos(deg_to_rad(half_angle_deg))
	var best: Node2D = null
	var best_score: float = 1e9
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var dist := IsoMath.iso_distance(global_position, enemy.global_position)
			if dist > max_dist or dist < 2.0:
				continue
			var to_e := Vector2(enemy.global_position.x - global_position.x, (enemy.global_position.y - global_position.y) * 2.0).normalized()
			var dot_val := dir_w.dot(to_e)
			if dot_val >= min_dot:
				var score := dist * lerpf(1.25, 0.75, clampf((dot_val - min_dot) / maxf(1.0 - min_dot, 0.01), 0.0, 1.0))
				if score < best_score:
					best_score = score
					best = enemy
	return best


func _get_aim_direction(assist_dist: float = 78.0) -> Vector2:
	if lock_on_target != null and is_instance_valid(lock_on_target) and not bool(lock_on_target.call("is_dead")):
		var d := lock_on_target.global_position - global_position
		if d.length_squared() > 1.0:
			return d.normalized()
	var move_in := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var base_dir := move_in.normalized() if move_in.length_squared() > 0.01 else _facing
	var soft_target := _find_frontal_soft_target(base_dir, assist_dist, FRONTAL_ASSIST_HALF_ANGLE_DEG)
	if soft_target != null:
		var d_soft := soft_target.global_position - global_position
		if d_soft.length_squared() > 1.0:
			return d_soft.normalized()
	return base_dir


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


func on_enemy_vanquished(was_execution: bool) -> void:
	var gained := cores.absorb_enemy_essence(was_execution)
	if rig != null:
		rig.spawn_hit_burst(Color(0.92, 0.24, 0.28), 12 if was_execution else 6)
	if was_execution and gained > 0.5:
		emit_signal("toast_requested", "✦ Жатва Сосуда: +%d Ядра ОЗ" % int(round(gained)), Color(0.95, 0.34, 0.38))


func _award_combat_focus(amount: float) -> void:
	var res := cores.gain_focus_combat(amount)
	if bool(res.get("core_filled_now", false)):
		var ult := get_active_ultimate()
		var tint: Color = ult.get("tint", Color(1.0, 0.86, 0.42))
		if rig != null:
			rig.spawn_shockwave_ring(tint, 48.0, 0.34)
			rig.spawn_hit_burst(tint, 14)
		if sfx != null:
			sfx.play("focus_ready", 0.03, -1.0)
		emit_signal("toast_requested", "✦ ЯДРО ОК 100%% — %s ГОТОВ [ПКМ + ЛКМ]" % str(ult.get("name", "Ультимейт")), tint)


func _handle_core_tick_events(events: Array) -> void:
	for ev in events:
		match str(ev):
			_:
				pass


func apply_enemy_parry_stun(attacker: Node2D, duration: float = 1.05) -> void:
	if _state == State.DEAD:
		return
	is_blocking = false
	_attack_btn_down = false
	_current_hyperarmor = false
	_is_skill_attack = false
	_is_counter_attack = false
	_is_ultimate_attack = false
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
	if rig != null:
		rig.set_counter_window_glow(false)
		rig.spawn_parry_sparks()
		rig.spawn_shockwave_ring(Color(1.0, 0.42, 0.22), 38.0, 0.26)
	if sfx != null:
		sfx.play("posture_break", 0.04, -1.0)
	emit_signal("hit_stop_requested", 0.09, 3.0)
	emit_signal("toast_requested", "ПАРИРОВАН! Вы открыты для крит-удара!", Color(1.0, 0.44, 0.26))


func _apply_defense_focus_loss(amount: float) -> bool:
	var res := cores.lose_focus_from_defense(amount)
	if bool(res.get("stun_triggered", false)):
		is_blocking = false
		_current_hyperarmor = false
		_is_skill_attack = false
		_is_counter_attack = false
		_is_ultimate_attack = false
		_counter_window_timer = 0.0
		_state = State.STAGGER
		_state_timer = 0.90
		if rig != null:
			rig.spawn_hit_burst(Color(0.45, 0.78, 1.0), 14)
			rig.spawn_shockwave_ring(Color(0.45, 0.78, 1.0), 34.0, 0.25)
		if sfx != null:
			sfx.play("posture_break", 0.04, -1.0)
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
		_counter_target = _find_nearest_living_enemy(150.0)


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

		if Input.is_action_just_pressed("dodge") and cores.can_dodge():
			_start_roll(move_input)
			return

		if Input.is_action_just_pressed("use_belt"):
			if _try_start_belt_item():
				return

		if Input.is_action_just_pressed("skill_q"):
			if _try_start_skill(get_active_q_skill(), false):
				return

		if Input.is_action_just_pressed("skill_e"):
			if _try_start_skill(get_active_e_skill(), true):
				return

		if Input.is_action_just_pressed("attack_primary"):
			is_stealth = false
			# Sekiro Combat Art / Ultimate input: Hold RMB + Press LMB when Focus Core is 100%
			if Input.is_action_pressed("block_parry") and cores.is_ultimate_ready():
				if _try_start_ultimate():
					return
			if _try_context_finisher():
				return
			# Counter-Attack window (Perfect Dodge or Perfect Parry -> LMB)
			if _counter_window_timer > 0.0:
				_start_counter_attack()
				return
			# Holding RMB when Ultimate is not ready: allow Guard Counter only right after blocking a hit
			if Input.is_action_pressed("block_parry"):
				if _block_counter_timer > 0.0:
					_block_counter_timer = 0.0
					_start_attack(current_weapon.guard_counter, 0.0, false)
					return
				if _ult_hint_cooldown <= 0.0:
					_ult_hint_cooldown = 1.2
					var pct := int(round(cores.get_core_ratio("focus") * 100.0))
					emit_signal("toast_requested", "Ультимейт [ПКМ+ЛКМ]: Ядро ОК %d%% / 100%%" % pct, Color(0.56, 0.84, 0.98))
					if sfx:
						sfx.play("ui_click", 0.04, -6.0)
				return
			if _block_counter_timer > 0.0:
				_block_counter_timer = 0.0
				_start_attack(current_weapon.guard_counter, 0.0, false)
				return
			if Input.is_action_pressed("sprint") and move_input.length_squared() > 0.1:
				_start_attack(current_weapon.dash_attack, 0.0, false)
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

	if lock_on_target != null and is_instance_valid(lock_on_target) and not bool(lock_on_target.call("is_dead")):
		_facing = _get_aim_direction()
	elif move_input.length_squared() > 0.01:
		_facing = move_input.normalized()
	elif is_blocking:
		_facing = _get_aim_direction()

	if is_blocking:
		rig.set_pose("block", _facing, 0.0, 0.0, delta)
	elif move_input.length_squared() > 0.01:
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
		if not is_stealth:
			_step_sfx_timer -= delta
			if _step_sfx_timer <= 0.0:
				_step_sfx_timer = 0.24 if speed >= SPRINT_SPEED else 0.36
				if sfx:
					sfx.play("footstep", 0.12, -11.0)
	else:
		rig.set_pose("idle", _facing, -1.0, 0.0, delta)


func _start_counter_attack() -> void:
	var is_dodge := (_counter_kind == "dodge")
	var atk := current_weapon.dodge_counter if is_dodge else current_weapon.parry_counter
	var counter_name := current_weapon.dodge_counter_name if is_dodge else current_weapon.parry_counter_name

	var target := _counter_target
	if target == null or not is_instance_valid(target) or bool(target.call("is_dead")):
		target = lock_on_target if (lock_on_target != null and is_instance_valid(lock_on_target) and not bool(lock_on_target.call("is_dead"))) else _find_nearest_living_enemy(150.0)

	var aim := _get_aim_direction()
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
	_is_ultimate_attack = false
	_is_counter_attack = true
	_current_attack_360 = false
	_current_ult_pattern = ""
	_current_lunge_override = lunge_override
	_counter_focus_awarded_this_swing = false
	_counter_power = float(_defense.get("dodge_counter_mult" if is_dodge else "parry_counter_mult", 1.0))
	if _counter_power <= 0.0:
		_counter_power = 1.0
	_iframe_timer = maxf(_iframe_timer, 0.15)
	_facing = aim

	_start_attack(atk, 0.0, true, true)
	_facing = aim
	if rig != null:
		rig.spawn_shockwave_ring(current_weapon.counter_tint, 34.0, 0.22)
		rig.spawn_hit_burst(current_weapon.counter_tint, 10)
	emit_signal("toast_requested", "✦ КОНТРАТАКА: %s" % counter_name, current_weapon.counter_tint)


func _try_start_ultimate() -> bool:
	if not cores.consume_ultimate_core():
		return false
	var ult := get_active_ultimate()
	var atk: CombatTypes.AttackData = ult["atk"]
	is_stealth = false
	is_blocking = false
	_counter_window_timer = 0.0
	_counter_kind = ""
	_counter_target = null
	_block_counter_timer = 0.0
	_is_skill_attack = false
	_is_counter_attack = false
	_is_ultimate_attack = true
	_current_skill_reach = float(ult.get("reach", 80.0))
	_current_skill_stun = float(ult.get("stun", 75.0))
	_current_skill_tint = ult.get("tint", Color(1.0, 0.86, 0.42))
	_current_skill_vfx = str(ult.get("vfx", "skill_earth"))
	_current_skill_projectile = false
	_current_attack_360 = bool(ult.get("aoe_360", true))
	_current_ult_pattern = str(ult.get("pattern", "steel_wave"))
	_current_lunge_override = -1.0
	_iframe_timer = maxf(_iframe_timer, 0.24)

	_start_attack(atk, 0.0, true, true)
	if rig != null:
		rig.spawn_shockwave_ring(_current_skill_tint, 52.0, 0.30)
		rig.spawn_hit_burst(_current_skill_tint, 14)
	if sfx != null:
		sfx.play("ultimate_cast", 0.03, 0.0)
	emit_signal("hit_stop_requested", 0.075, 3.6)
	emit_signal("toast_requested", "✦ УЛЬТИМЕЙТ: %s (%s)" % [str(ult.get("name", "")), str(ult.get("subtitle", ""))], _current_skill_tint)
	return true


func _try_start_belt_item() -> bool:
	var check := cores.can_start_belt_item(in_combat)
	if not bool(check.get("ok", false)):
		emit_signal("toast_requested", str(check.get("reason", "Недоступно")), Color(0.95, 0.72, 0.35))
		if sfx:
			sfx.play("ui_click", 0.04, -6.0)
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
		if sfx:
			sfx.play("ui_click", 0.04, -6.0)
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
			if sfx:
				sfx.play("item_use", 0.06, -3.0)
			var tint: Color = _active_belt_item.get("tint", Color.WHITE)
			rig.spawn_hit_burst(tint, 8)
			emit_signal("belt_changed")
			var msg := str(res.get("msg", ""))
			if msg != "":
				emit_signal("toast_requested", msg, tint)

	if _state_timer <= 0.0:
		_active_belt_item = {}
		_state = State.LOCOMOTION


func _try_start_skill(skill: Dictionary, is_relic: bool = false) -> bool:
	if is_relic and not cores.relic_unlocked:
		emit_signal("toast_requested", "Реликвия Мага не найдена (сундук в руинах Зоны 2)", Color(0.56, 0.84, 0.98))
		if sfx:
			sfx.play("ui_click", 0.04, -6.0)
		return false
	if skill.is_empty():
		return false
	if soul_in_shadow and not is_relic:
		emit_signal("toast_requested", "Пустой Сосуд: Душа у Тени — навыки Q недоступны (Медитация у Костра)", Color(0.70, 0.66, 0.92))
		if sfx:
			sfx.play("ui_click", 0.04, -6.0)
		return false
	var cost := float(skill.get("cost", 18.0))
	if not cores.spend_focus(cost):
		emit_signal("toast_requested", "Недостаточно ОК (%d)" % int(cost), Color(0.45, 0.78, 0.98))
		if sfx:
			sfx.play("ui_click", 0.04, -6.0)
		return false

	var atk: CombatTypes.AttackData = skill["atk"]
	is_stealth = false
	_is_skill_attack = true
	_is_counter_attack = false
	_is_ultimate_attack = false
	_current_attack_360 = false
	_current_ult_pattern = ""
	_current_lunge_override = -1.0
	_current_skill_reach = float(skill.get("reach", 58.0))
	_current_skill_stun = float(skill.get("stun", 25.0))
	_current_skill_tint = skill.get("tint", Color.WHITE)
	_current_skill_vfx = str(skill.get("vfx", "slash_sword"))
	_current_skill_projectile = bool(skill.get("projectile", false))
	_start_attack(atk, 0.0, bool(skill.get("hyperarmor", false)), true)
	if is_relic and _current_skill_projectile and habit_memory != null and in_combat:
		habit_memory.record_ranged_cast()
	return true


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

	if _state_timer <= 0.14:
		if Input.is_action_just_pressed("attack_primary"):
			if Input.is_action_pressed("block_parry") and cores.is_ultimate_ready():
				_set_buffer("ultimate")
			elif _counter_window_timer > 0.0:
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
	_attack_hold_time += delta
	velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
	_facing = _get_aim_direction()
	var charge_prog := clampf(_attack_hold_time / 0.34, 0.0, 0.99)
	rig.set_pose("windup", _facing, charge_prog, -20.0 * charge_prog, delta)

	if Input.is_action_just_released("attack_primary") or not Input.is_action_pressed("attack_primary"):
		_attack_btn_down = false
		if _attack_hold_time >= 0.30:
			_start_attack(current_weapon.heavy_attack, 0.0, current_weapon.hyperarmor_on_heavy)
		else:
			var idx := _combo_step % current_weapon.combo_attacks.size()
			var atk := current_weapon.combo_attacks[idx]
			var is_finisher := (idx == current_weapon.combo_attacks.size() - 1)
			var ha := current_weapon.hyperarmor_on_finisher and is_finisher
			_combo_step = (idx + 1) % current_weapon.combo_attacks.size()
			_combo_reset_timer = 0.95
			_start_attack(atk, 0.0, ha)


func _start_roll(move_input: Vector2) -> void:
	if not cores.try_spend_dodge_charge():
		return
	is_blocking = false
	is_stealth = false
	_is_skill_attack = false
	_is_counter_attack = false
	_is_ultimate_attack = false
	_perfect_dodge_triggered_this_roll = false
	_iframe_timer = float(_defense.get("iframes", 0.28))
	_roll_dir = move_input.normalized() if move_input.length_squared() > 0.01 else _facing
	if habit_memory != null and in_combat:
		var ref_enemy: Node2D = lock_on_target if (lock_on_target != null and is_instance_valid(lock_on_target)) else _find_nearest_living_enemy(160.0)
		if ref_enemy != null:
			habit_memory.record_roll(_roll_dir, ref_enemy.global_position - global_position)
	_facing = _roll_dir
	_state = State.ROLL
	_state_timer = float(_defense.get("roll_time", 0.30)) + float(_defense.get("roll_recovery", 0.0))
	_buffered_action = ""
	emit_signal("combat_activity")
	if sfx:
		sfx.play("sword_swing", 0.10, -10.0)


func _try_context_finisher() -> bool:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var dist := IsoMath.iso_distance(global_position, enemy.global_position)
			if dist <= 46.0:
				if bool(enemy.call("is_posture_broken")):
					var riposte := CombatTypes.AttackData.new("riposte", 72.0, 0.0, 0.14, 70.0, true, false, false, true, 0.14, 0.15, 0.35, 36.0)
					_facing = IsoMath.iso_dir_normalized(enemy.global_position - global_position)
					_start_attack(riposte, 0.0, true)
					return true
				if bool(enemy.call("can_be_backstabbed", global_position)):
					var backstab := CombatTypes.AttackData.new("backstab", 64.0, 48.0, 0.12, 65.0, true, true, false, false, 0.12, 0.14, 0.32, 34.0)
					_facing = IsoMath.iso_dir_normalized(enemy.global_position - global_position)
					_start_attack(backstab, 0.0, true)
					return true
	return false


func _start_attack(atk: CombatTypes.AttackData, _stam_cost: float, hyperarmor: bool, keep_special_flags: bool = false) -> void:
	if not keep_special_flags:
		_is_skill_attack = false
		_is_counter_attack = false
		_is_ultimate_attack = false
		_current_attack_360 = false
		_current_ult_pattern = ""
		_current_lunge_override = -1.0
	is_blocking = false
	_current_attack = atk
	_current_hyperarmor = hyperarmor
	_hit_targets.clear()
	_buffered_action = ""
	if not _is_counter_attack:
		_facing = _get_aim_direction(195.0 if _current_skill_projectile else 78.0)
	_state = State.ATTACK_WINDUP
	_state_timer = atk.windup_time
	emit_signal("combat_activity")
	if habit_memory != null and in_combat and current_weapon != null and not _is_skill_attack and not _is_ultimate_attack:
		if atk == current_weapon.heavy_attack:
			habit_memory.record_heavy_attack()
		elif current_weapon.combo_attacks.has(atk):
			habit_memory.record_light_attack(Time.get_ticks_msec() / 1000.0)


func _emit_ultimate_projectiles() -> void:
	var base_ang := atan2(_facing.y, _facing.x)
	var candy_mult := cores.get_candy_damage_mult()
	match _current_ult_pattern:
		"ember_fan":
			var offsets_deg := [-36.0, -18.0, 0.0, 18.0, 36.0]
			for deg in offsets_deg:
				var a := base_ang + deg_to_rad(deg)
				var d := Vector2(cos(a), sin(a)).normalized()
				emit_signal("player_projectile_requested", global_position + d * 14.0, d, "skill_ember", 22.0 * candy_mult, 16.0 * candy_mult, Color(1.0, 0.48, 0.18, 1.0))
		"frost_ring":
			for i in range(6):
				var a := base_ang + (float(i) / 6.0) * TAU
				var d := Vector2(cos(a), sin(a)).normalized()
				emit_signal("player_projectile_requested", global_position + d * 12.0, d, "skill_frost", 18.0 * candy_mult, 18.0 * candy_mult, Color(0.50, 0.90, 1.0, 1.0))
		_:
			# Pure Warrior shockwave: extra burst ring for impact feel
			if rig != null:
				rig.spawn_shockwave_ring(Color(1.0, 0.92, 0.56, 1.0), 84.0, 0.36)


func _process_attack_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
	var prog := 1.0 - clampf(_state_timer / maxf(_current_attack.windup_time, 0.01), 0.0, 1.0)
	rig.set_pose("windup", _facing, prog, 0.0, delta)
	if _state_timer <= 0.0:
		_state = State.ATTACK_ACTIVE
		_state_timer = _current_attack.active_time
		var slash_tint := current_weapon.slash_tint
		var slash_tag := current_weapon.slash_tag
		if _is_ultimate_attack:
			slash_tint = _current_skill_tint
			slash_tag = _current_skill_vfx
			rig.spawn_shockwave_ring(_current_skill_tint, 78.0, 0.34)
			rig.spawn_hit_burst(_current_skill_tint, 20)
			_emit_ultimate_projectiles()
			emit_signal("hit_stop_requested", 0.06, 4.2)
		elif _is_counter_attack:
			slash_tint = current_weapon.counter_tint
			slash_tag = current_weapon.slash_tag
			rig.spawn_hit_burst(current_weapon.counter_tint, 12)
			if sfx:
				sfx.play("counter_strike", 0.05, -2.0)
		elif _is_skill_attack:
			slash_tint = _current_skill_tint
			slash_tag = _current_skill_vfx if _current_skill_vfx != "" else current_weapon.slash_tag
			rig.spawn_hit_burst(_current_skill_tint, 10)
			if _current_skill_projectile:
				_facing = _get_aim_direction(195.0)
				var candy_mult := cores.get_candy_damage_mult()
				emit_signal("player_projectile_requested", global_position + _facing * 8.0, _facing, slash_tag, _current_attack.damage * candy_mult, _current_attack.posture_damage * candy_mult, _current_skill_tint)
		elif cores.oil_buff_timer > 0.0:
			slash_tint = Color(1.0, 0.54, 0.22, 1.0)
		elif empowered_strike:
			slash_tint = Color(1.0, 0.90, 0.45, 1.0)
		rig.play_slash(slash_tag, _facing, slash_tint)
		if sfx and not _is_counter_attack and not _is_ultimate_attack:
			sfx.play("heavy_swing" if _current_attack.is_heavy else "sword_swing", 0.08, -4.0)


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	var prog := 1.0 - clampf(_state_timer / maxf(_current_attack.active_time, 0.01), 0.0, 1.0)
	var lunge_spd := _current_lunge_override if _current_lunge_override > 0.0 else _current_attack.lunge_speed
	velocity = IsoMath.screen_dir_to_iso_velocity(_facing, lunge_spd) * (1.0 - prog * 0.65)
	rig.set_pose("attack", _facing, prog, 0.0, delta)

	for e in get_tree().get_nodes_in_group("enemy"):
		if e in _hit_targets:
			continue
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var dist := IsoMath.iso_distance(global_position, enemy.global_position)
			var reach := current_weapon.reach_px + (8.0 if _current_attack.is_heavy else 0.0)
			if _is_ultimate_attack or _is_skill_attack:
				reach = _current_skill_reach
			elif _is_counter_attack:
				reach = current_weapon.counter_reach_px
			if dist <= reach:
				var in_arc := _current_attack_360 or dist < 16.0
				if not in_arc:
					var to_e := Vector2(enemy.global_position.x - global_position.x, (enemy.global_position.y - global_position.y) * 2.0)
					var fwd_w := Vector2(_facing.x, _facing.y * 2.0).normalized()
					in_arc = fwd_w.dot(to_e.normalized()) >= -0.15
				if in_arc:
					_hit_targets.append(enemy)
					_deliver_hit(enemy)

	if _state_timer <= 0.0:
		_state = State.ATTACK_RECOVERY
		_state_timer = _current_attack.recovery_time


func _deliver_hit(enemy: Node2D) -> void:
	var dmg := _current_attack.damage * cores.get_candy_damage_mult()
	var pos_dmg := _current_attack.posture_damage * cores.get_candy_damage_mult() * cores.get_flow_posture_mult()
	if _is_counter_attack:
		dmg *= _counter_power
		pos_dmg *= _counter_power
	if cores.oil_buff_timer > 0.0 and not _is_skill_attack and not _is_ultimate_attack:
		dmg *= 1.20
	if empowered_strike:
		pos_dmg *= current_weapon.parry_empower_posture_mult
		empowered_strike = false
		rig.set_empowered_glow(false)

	var stun_add := current_weapon.stun_buildup_heavy if _current_attack.is_heavy else current_weapon.stun_buildup_light
	if _is_ultimate_attack or _is_skill_attack:
		stun_add = _current_skill_stun
	elif _is_counter_attack:
		stun_add = current_weapon.counter_stun

	var push_dir := IsoMath.iso_dir_normalized(enemy.global_position - global_position)
	var hit_res: Dictionary = enemy.call("receive_attack", dmg, pos_dmg, stun_add, push_dir, _current_attack)
	var hs := _current_attack.hit_stop
	var shake := 3.0 if _current_attack.is_heavy else 1.5
	if bool(hit_res.get("evaded", false)):
		return
	elif bool(hit_res.get("parried_player", false)):
		if sfx:
			sfx.play("parry_clang", 0.04, 0.0)
		apply_enemy_parry_stun(enemy, float(hit_res.get("stun_dur", 1.05)))
		return
	elif bool(hit_res.get("deflected", false)):
		hs = 0.09
		shake = 3.2
		if sfx:
			sfx.play("parry_clang", 0.04, 0.0)
		_apply_defense_focus_loss(18.0)
		emit_signal("hit_stop_requested", hs, shake)
		return

	# Award combat Focus on successful non-deflected hits
	if _current_attack.is_riposte or _current_attack.is_backstab:
		_award_combat_focus(20.0)
	elif _is_counter_attack and not _counter_focus_awarded_this_swing:
		_counter_focus_awarded_this_swing = true
		_award_combat_focus(current_weapon.counter_focus_gain)
		rig.spawn_shockwave_ring(current_weapon.counter_tint, 40.0, 0.24)
	elif not _is_skill_attack and not _is_ultimate_attack and not bool(hit_res.get("blocked", false)):
		_award_combat_focus(4.0)

	if bool(hit_res.get("broken", false)):
		hs = 0.13
		shake = 4.5
		if sfx:
			sfx.play("posture_break", 0.03, 0.0)
	elif bool(hit_res.get("guard_crushed", false)):
		hs = 0.10
		shake = 3.6
		if sfx:
			sfx.play("posture_break", 0.05, -2.0)
	elif bool(hit_res.get("blocked", false)):
		hs = 0.04
		shake = 1.8
		if sfx:
			sfx.play("parry_clang", 0.12, -5.0)
	elif bool(hit_res.get("stun_procced", false)):
		hs = 0.11
		shake = 4.0
		if sfx:
			sfx.play("posture_break", 0.06, -1.0)
	elif _current_attack.is_riposte or _current_attack.is_backstab or _is_ultimate_attack:
		if sfx:
			sfx.play("riposte_boom", 0.04, 0.0)
	elif _is_counter_attack:
		hs = maxf(hs, 0.095)
		shake = maxf(shake, 3.8)
		if sfx:
			sfx.play("counter_strike", 0.04, 0.0)
	else:
		if sfx:
			sfx.play("hit_flesh_heavy" if _current_attack.is_heavy else "hit_flesh", 0.08, -1.0)
	emit_signal("hit_stop_requested", hs, shake)
	emit_signal("camera_kick_requested", push_dir, 2.0 if (_current_attack.is_heavy or bool(hit_res.get("broken", false))) else 1.0)


func _process_attack_recovery(delta: float, move_input: Vector2) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
	var rec_prog := 1.0 - clampf(_state_timer / maxf(_current_attack.recovery_time, 0.01), 0.0, 1.0)
	rig.set_pose("recovery", _facing, rec_prog, 0.0, delta)

	if Input.is_action_just_pressed("dodge") and cores.can_dodge():
		_is_skill_attack = false
		_is_counter_attack = false
		_is_ultimate_attack = false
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
		if Input.is_action_pressed("block_parry") and cores.is_ultimate_ready():
			_set_buffer("ultimate")
		elif _counter_window_timer > 0.0:
			_set_buffer("counter")
		else:
			_set_buffer("attack")

	if _state_timer <= 0.0:
		_current_hyperarmor = false
		_is_skill_attack = false
		_is_counter_attack = false
		_is_ultimate_attack = false
		_current_attack_360 = false
		_current_ult_pattern = ""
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

	# Perfect Dodge (NieR: Automata style) when an enemy strike/bolt passes through roll i-frames
	if _iframe_timer > 0.0:
		if _state == State.ROLL and not _perfect_dodge_triggered_this_roll and bool(_defense.get("perfect_dodge", true)):
			_perfect_dodge_triggered_this_roll = true
			# Идеальный уворот даёт только позицию и окно контратаки (+заряд Рывка).
			# Поток и урон по Стойке — награда за парирование (RULES.md).
			_open_counter_window("dodge", attacker)
			cores.refund_dodge_charge(1)
			if rig != null:
				rig.spawn_perfect_dodge_vfx()
			if sfx != null:
				sfx.play("perfect_dodge", 0.04, -1.0)
			emit_signal("hit_stop_requested", 0.045, 0.8)
			emit_signal("combat_activity")
			if habit_memory != null:
				habit_memory.record_defense("dodged")
		return "dodged"

	emit_signal("combat_activity")
	var to_enemy := Vector2(knock_dir.x, knock_dir.y * 2.0).normalized()
	var fwd_w := Vector2(_facing.x, _facing.y * 2.0).normalized()
	var front_facing := fwd_w.dot(-to_enemy) > -0.15

	# Perfect Parry (Deflect) -> resets spam penalty, refunds 1 Dodge Charge & opens Counter-Attack window
	if is_blocking and _parry_window_timer > 0.0 and front_facing:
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
		_award_combat_focus(float(_defense.get("parry_focus", 24.0)) + bonus_focus)
		if parry_full and current_weapon != null and current_weapon.parry_empower_posture_mult > 1.0:
			empowered_strike = true
			rig.set_empowered_glow(true)
		var to_attacker := -knock_dir
		if attacker != null and is_instance_valid(attacker):
			to_attacker = attacker.global_position - global_position
		rig.spawn_deflect_clash(to_attacker)
		if sfx:
			sfx.play("parry_clang", 0.05, 1.0)
			sfx.play("parry_spark", 0.06, -3.0)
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
	if is_blocking and front_facing:
		if habit_memory != null:
			habit_memory.record_defense("blocked")
		_block_counter_timer = GUARD_COUNTER_WINDOW
		cores.hp = maxf(0.0, cores.hp - damage * float(_defense.get("block_chip", 0.15)))
		var block_push := knock_spd * 0.85 if bool(attack_flags.get("guard_break_push", false)) else 68.0
		velocity = IsoMath.iso_move_velocity(knock_dir, block_push)
		rig.spawn_guard_sparks()
		if sfx:
			sfx.play("block_thud", 0.06, -1.0)
		emit_signal("hit_stop_requested", 0.045, 1.2)
		emit_signal("camera_kick_requested", knock_dir, 1.0)
		if cores.hp <= 0.0:
			_die()
			return "killed"
		var blk_focus_loss := maxf(14.0, focus_loss_ov) if focus_loss_ov >= 0.0 else maxf(14.0, posture_dmg * 0.65)
		_apply_defense_focus_loss(blk_focus_loss * cores.get_depleted_block_focus_mult() * float(_defense.get("block_focus_mult", 1.0)))
		return "blocked"

	# Direct Hit -> drains Focus & applies damage/status
	if habit_memory != null:
		habit_memory.record_defense("hit")
	var is_crit := bool(attack_flags.get("is_crit", false))
	var final_dmg := damage * (0.80 if (_current_hyperarmor and not is_crit) else 1.0) * cores.get_phys_damage_taken_mult()
	cores.hp = maxf(0.0, cores.hp - final_dmg)

	if _state == State.USING_ITEM:
		_active_belt_item = {}
		_state = State.LOCOMOTION

	if cores.interrupt_hot_on_direct_hit():
		if sfx:
			sfx.play("heal_break", 0.05, -2.0)
		emit_signal("hot_interrupted")
		emit_signal("toast_requested", "Лечение сорвано ударом!", Color(0.96, 0.36, 0.34))

	if status_id != "" and status_amt > 0.0:
		var st_res := cores.add_status(status_id, status_amt)
		if st_res == "procced":
			if sfx:
				sfx.play("status_proc", 0.04, -2.0)
			if status_id == "bleed":
				emit_signal("toast_requested", "КРОВОТЕЧЕНИЕ! Перевязка [R] остановит кровь", Color(0.95, 0.28, 0.32))
			elif status_id == "frost":
				emit_signal("toast_requested", "ОБМОРОЖЕНИЕ (-25% скорость, +20% физ. урон)", Color(0.45, 0.85, 1.0))
	elif damage >= 30.0 and not is_crit:
		var proc_res := cores.add_status("frost", 36.0)
		if proc_res == "procced":
			if sfx:
				sfx.play("status_proc", 0.04, -2.0)
			emit_signal("toast_requested", "ОБМОРОЖЕНИЕ (-25% скорость, +20% физ. урон)", Color(0.45, 0.85, 1.0))

	rig.trigger_hit_flash(0.16 if is_crit else 0.14)
	rig.spawn_hit_burst(Color(0.92, 0.18, 0.18) if is_crit else Color(0.76, 0.16, 0.18), 16 if is_crit else 10)
	if is_crit:
		rig.spawn_shockwave_ring(Color(1.0, 0.32, 0.24), 44.0, 0.28)
		if sfx:
			sfx.play("riposte_boom", 0.04, 0.0)
		emit_signal("hit_stop_requested", 0.12, 4.4)
		emit_signal("camera_kick_requested", knock_dir, 3.0)
		emit_signal("toast_requested", "КРИТИЧЕСКИЙ УДАР ВРАГА! (-%d ОЗ)" % int(round(final_dmg)), Color(1.0, 0.32, 0.28))
	else:
		if sfx:
			sfx.play("player_hurt", 0.06, -1.0)
		emit_signal("hit_stop_requested", 0.07, 2.6)
		emit_signal("camera_kick_requested", knock_dir, 2.0)

	if cores.hp <= 0.0:
		_die()
		return "killed"

	var direct_focus_loss := focus_loss_ov if focus_loss_ov >= 0.0 else maxf(18.0, posture_dmg * 0.95)
	var broke_focus := _apply_defense_focus_loss(direct_focus_loss)
	if is_crit:
		velocity = IsoMath.iso_move_velocity(knock_dir, knock_spd)
		if not broke_focus:
			_state = State.STAGGER
			_state_timer = 0.28
		return "hit"

	var custom_stun := float(attack_flags.get("custom_stun_dur", 0.24))
	if not broke_focus and not _current_hyperarmor:
		velocity = IsoMath.iso_move_velocity(knock_dir, knock_spd)
		_state = State.STAGGER
		_state_timer = custom_stun
	return "hit"


func _die() -> void:
	_state = State.DEAD
	is_blocking = false
	_current_hyperarmor = false
	_is_skill_attack = false
	_is_counter_attack = false
	_is_ultimate_attack = false
	_counter_window_timer = 0.0
	_active_belt_item = {}
	cores.hp_hot_remaining = 0.0
	if rig != null:
		rig.set_counter_window_glow(false)
		rig.set_ultimate_ready_aura(false)
	emit_signal("player_died")
