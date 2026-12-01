class_name Player2D
extends CharacterBody2D

signal hit_stop_requested(duration: float, shake_amount: float)
signal player_died
signal combat_activity
signal weapon_changed(weapon_def: WeaponDb2D.WeaponDef)

enum State {
	LOCOMOTION,
	ROLL,
	CHARGING_HEAVY,
	ATTACK_WINDUP,
	ATTACK_ACTIVE,
	ATTACK_RECOVERY,
	STAGGER,
	DEAD
}

const MAX_HP: float = 100.0
const MAX_STAMINA: float = 100.0
const MAX_POSTURE: float = 100.0

const WALK_SPEED: float = 82.0
const SPRINT_SPEED: float = 130.0
const STEALTH_SPEED: float = 48.0
const BLOCK_SPEED: float = 44.0
const ROLL_SPEED: float = 165.0
const PARRY_WINDOW: float = 0.16
const GUARD_COUNTER_WINDOW: float = 0.45

var hp: float = MAX_HP
var stamina: float = MAX_STAMINA
var posture: float = 0.0
var is_stealth: bool = false
var is_blocking: bool = false
var empowered_strike: bool = false
var lock_on_target: Node2D = null

var current_weapon: WeaponDb2D.WeaponDef
var rig: SpriteRig2D
var sfx: SfxSynth
var torch_light: PointLight2D

var aim_screen_pos: Vector2 = Vector2.ZERO
var _facing: Vector2 = Vector2(0.0, 1.0)
var _state: int = State.LOCOMOTION
var _state_timer: float = 0.0
var _stamina_regen_delay: float = 0.0
var _posture_decay_delay: float = 0.0
var _parry_window_timer: float = 0.0
var _guard_counter_timer: float = 0.0
var _iframe_timer: float = 0.0
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _buffered_attack: bool = false
var _attack_hold_time: float = 0.0
var _attack_btn_down: bool = false
var _current_attack: CombatTypes.AttackData = null
var _hit_targets: Array[Node] = []
var _roll_dir: Vector2 = Vector2(0.0, 1.0)
var _step_sfx_timer: float = 0.0
var _torch_time: float = 0.0
var _current_hyperarmor: bool = false


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4

	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 7.0
	col.shape = shape
	col.position = Vector2(0.0, -2.0)
	add_child(col)

	rig = SpriteRig2D.new()
	rig.name = "WarriorRig"
	rig.setup("hero_warrior", false)
	add_child(rig)

	torch_light = PointLight2D.new()
	torch_light.name = "TorchLight"
	torch_light.texture = load("res://assets/sprites_2d/light_radial_dither.png") as Texture2D
	torch_light.texture_scale = 2.15
	torch_light.color = Color(1.0, 0.70, 0.36, 1.0)
	torch_light.energy = 1.25
	torch_light.position = Vector2(0.0, -16.0)
	torch_light.shadow_enabled = true
	torch_light.shadow_filter = PointLight2D.SHADOW_FILTER_NONE
	add_child(torch_light)

	equip_weapon("north_sword", true)


func equip_weapon(weapon_id: String, silent: bool = false) -> void:
	current_weapon = WeaponDb2D.get_weapon(weapon_id)
	_combo_step = 0
	_combo_reset_timer = 0.0
	_buffered_attack = false
	empowered_strike = false
	if rig != null:
		rig.equip_weapon(current_weapon.sprite_tag, current_weapon.offhand_tag)
		rig.set_empowered_glow(false)
	if not silent and sfx != null:
		sfx.play("sword_swing", 0.08, -7.0)
	emit_signal("weapon_changed", current_weapon)


func reset_vessel(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	velocity = Vector2.ZERO
	hp = MAX_HP
	stamina = MAX_STAMINA
	posture = 0.0
	is_stealth = false
	is_blocking = false
	empowered_strike = false
	lock_on_target = null
	_facing = Vector2(1.0, -0.5).normalized()
	_state = State.LOCOMOTION
	_state_timer = 0.0
	_parry_window_timer = 0.0
	_guard_counter_timer = 0.0
	_iframe_timer = 0.0
	_combo_step = 0
	_buffered_attack = false
	_attack_btn_down = false
	_attack_hold_time = 0.0
	_current_hyperarmor = false
	equip_weapon(current_weapon.id if current_weapon != null else "north_sword", true)
	rig.set_pose("idle", _facing, -1.0, 0.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if _state == State.DEAD:
		return
	if event.is_action_pressed("weapon_1"):
		if _state == State.LOCOMOTION:
			equip_weapon("north_sword")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("weapon_2"):
		if _state == State.LOCOMOTION:
			equip_weapon("ash_greataxe")
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_torch_time += delta
	if torch_light != null:
		torch_light.energy = 1.22 + sin(_torch_time * 9.0) * 0.08 + cos(_torch_time * 15.0) * 0.05

	if _state == State.DEAD:
		velocity = velocity.lerp(Vector2.ZERO, 8.0 * delta)
		move_and_slide()
		rig.set_pose("death", _facing, 1.0, 0.0, delta)
		return

	_update_timers(delta)
	_handle_lock_on_input()

	var move_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	match _state:
		State.LOCOMOTION:
			_process_locomotion(delta, move_input)
		State.ROLL:
			_state_timer -= delta
			velocity = IsoMath.iso_move_velocity(_roll_dir, ROLL_SPEED)
			rig.set_pose("dodge", _facing, 1.0 - clampf(_state_timer / 0.30, 0.0, 1.0), 0.0, delta)
			if _state_timer <= 0.0:
				_state = State.LOCOMOTION
		State.CHARGING_HEAVY:
			_process_charging_heavy(delta)
		State.ATTACK_WINDUP:
			_process_attack_windup(delta)
		State.ATTACK_ACTIVE:
			_process_attack_active(delta)
		State.ATTACK_RECOVERY:
			_process_attack_recovery(delta, move_input)
		State.STAGGER:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
			rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = State.LOCOMOTION

	move_and_slide()
	if lock_on_target != null and not is_instance_valid(lock_on_target):
		lock_on_target = null


func _update_timers(delta: float) -> void:
	if _stamina_regen_delay > 0.0:
		_stamina_regen_delay -= delta
	else:
		var regen_rate := 12.0 if is_blocking else 32.0
		stamina = minf(MAX_STAMINA, stamina + regen_rate * delta)

	if _posture_decay_delay > 0.0:
		_posture_decay_delay -= delta
	else:
		posture = maxf(0.0, posture - 14.0 * delta)

	if _parry_window_timer > 0.0:
		_parry_window_timer -= delta
	if _guard_counter_timer > 0.0:
		_guard_counter_timer -= delta
	if _iframe_timer > 0.0:
		_iframe_timer -= delta
	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_step = 0


func _handle_lock_on_input() -> void:
	if Input.is_action_just_pressed("lock_on"):
		if lock_on_target != null:
			lock_on_target = null
		else:
			var best: Node2D = null
			var best_dist := 240.0
			for e in get_tree().get_nodes_in_group("enemy"):
				if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
					var d := IsoMath.iso_distance(global_position, (e as Node2D).global_position)
					if d < best_dist:
						best_dist = d
						best = e as Node2D
			lock_on_target = best


func _get_aim_direction() -> Vector2:
	if lock_on_target != null and is_instance_valid(lock_on_target):
		var d := lock_on_target.global_position - global_position
		if d.length_squared() > 1.0:
			return IsoMath.iso_dir_normalized(d)
	var to_mouse := aim_screen_pos - (global_position + Vector2(0.0, -14.0))
	if to_mouse.length_squared() > 9.0:
		return IsoMath.iso_dir_normalized(to_mouse)
	return _facing


func _process_locomotion(delta: float, move_input: Vector2) -> void:
	if Input.is_action_just_pressed("stealth_toggle"):
		is_stealth = not is_stealth

	if Input.is_action_just_pressed("block_parry"):
		_parry_window_timer = PARRY_WINDOW
		is_stealth = false
		emit_signal("combat_activity")
	is_blocking = Input.is_action_pressed("block_parry") and stamina > 4.0
	if is_blocking:
		is_stealth = false

	if Input.is_action_just_pressed("dodge") and stamina >= 16.0:
		_start_roll(move_input)
		return

	if Input.is_action_just_pressed("attack_primary"):
		is_stealth = false
		if _try_context_finisher():
			return
		if is_blocking or _guard_counter_timer > 0.0:
			_start_attack(current_weapon.guard_counter, current_weapon.guard_counter_stamina, false)
			_guard_counter_timer = 0.0
			return
		if Input.is_action_pressed("sprint") and move_input.length_squared() > 0.1:
			_start_attack(current_weapon.dash_attack, current_weapon.dash_stamina, false)
			return
		_attack_btn_down = true
		_attack_hold_time = 0.0
		_state = State.CHARGING_HEAVY
		return

	var speed := WALK_SPEED
	if is_blocking:
		speed = BLOCK_SPEED
	elif is_stealth:
		speed = STEALTH_SPEED
	elif Input.is_action_pressed("sprint") and move_input.length_squared() > 0.1 and stamina > 4.0:
		speed = SPRINT_SPEED
		is_stealth = false
		stamina = maxf(0.0, stamina - 14.0 * delta)
		_stamina_regen_delay = 0.35

	var target_vel := IsoMath.iso_move_velocity(move_input, speed)
	velocity = velocity.lerp(target_vel, clampf(delta * 16.0, 0.0, 1.0))

	if is_blocking or (lock_on_target != null and is_instance_valid(lock_on_target)):
		_facing = _get_aim_direction()
	elif move_input.length_squared() > 0.01:
		_facing = move_input.normalized()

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


func _process_charging_heavy(delta: float) -> void:
	_attack_hold_time += delta
	velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
	_facing = _get_aim_direction()
	var charge_prog := clampf(_attack_hold_time / 0.34, 0.0, 0.99)
	rig.set_pose("windup", _facing, charge_prog, -20.0 * charge_prog, delta)

	if Input.is_action_just_released("attack_primary") or not Input.is_action_pressed("attack_primary"):
		_attack_btn_down = false
		if _attack_hold_time >= 0.30:
			_start_attack(current_weapon.heavy_attack, current_weapon.heavy_stamina, current_weapon.hyperarmor_on_heavy)
		else:
			var idx := _combo_step % current_weapon.combo_attacks.size()
			var atk := current_weapon.combo_attacks[idx]
			var cost := current_weapon.combo_stamina[idx]
			var is_finisher := (idx == current_weapon.combo_attacks.size() - 1)
			var ha := current_weapon.hyperarmor_on_finisher and is_finisher
			_combo_step = (idx + 1) % current_weapon.combo_attacks.size()
			_combo_reset_timer = 0.95
			_start_attack(atk, cost, ha)


func _start_roll(move_input: Vector2) -> void:
	is_blocking = false
	is_stealth = false
	stamina = maxf(0.0, stamina - 16.0)
	_stamina_regen_delay = 0.42
	_iframe_timer = 0.28
	_roll_dir = move_input.normalized() if move_input.length_squared() > 0.01 else _facing
	_facing = _roll_dir
	_state = State.ROLL
	_state_timer = 0.30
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
					var backstab := CombatTypes.AttackData.new("backstab", 64.0, 58.0, 0.12, 65.0, true, true, false, false, 0.12, 0.14, 0.32, 34.0)
					_facing = IsoMath.iso_dir_normalized(enemy.global_position - global_position)
					_start_attack(backstab, 0.0, true)
					return true
	return false


func _start_attack(atk: CombatTypes.AttackData, stam_cost: float, hyperarmor: bool) -> void:
	if stam_cost > 0.0 and stamina < 4.0:
		_state = State.LOCOMOTION
		return
	stamina = maxf(0.0, stamina - stam_cost)
	_stamina_regen_delay = 0.50
	is_blocking = false
	_current_attack = atk
	_current_hyperarmor = hyperarmor
	_hit_targets.clear()
	_buffered_attack = false
	_facing = _get_aim_direction()
	_state = State.ATTACK_WINDUP
	_state_timer = atk.windup_time
	emit_signal("combat_activity")


func _process_attack_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
	var prog := 1.0 - clampf(_state_timer / maxf(_current_attack.windup_time, 0.01), 0.0, 1.0)
	rig.set_pose("windup", _facing, prog, 0.0, delta)
	if _state_timer <= 0.0:
		_state = State.ATTACK_ACTIVE
		_state_timer = _current_attack.active_time
		var slash_tint := current_weapon.slash_tint
		if empowered_strike:
			slash_tint = Color(1.0, 0.90, 0.45, 1.0)
		rig.play_slash(current_weapon.slash_tag, _facing, slash_tint)
		if sfx:
			sfx.play("heavy_swing" if _current_attack.is_heavy else "sword_swing", 0.08, -4.0)


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	var prog := 1.0 - clampf(_state_timer / maxf(_current_attack.active_time, 0.01), 0.0, 1.0)
	velocity = IsoMath.iso_move_velocity(_facing, _current_attack.lunge_speed) * (1.0 - prog * 0.65)
	rig.set_pose("attack", _facing, prog, 0.0, delta)

	# 2:1 Iso melee reach + forward arc check
	for e in get_tree().get_nodes_in_group("enemy"):
		if e in _hit_targets:
			continue
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var dist := IsoMath.iso_distance(global_position, enemy.global_position)
			var reach := current_weapon.reach_px + (8.0 if _current_attack.is_heavy else 0.0)
			if dist <= reach:
				var to_e := Vector2(enemy.global_position.x - global_position.x, (enemy.global_position.y - global_position.y) * 2.0)
				var fwd_w := Vector2(_facing.x, _facing.y * 2.0).normalized()
				if dist < 16.0 or fwd_w.dot(to_e.normalized()) >= -0.15:
					_hit_targets.append(enemy)
					_deliver_hit(enemy)

	if _state_timer <= 0.0:
		_state = State.ATTACK_RECOVERY
		_state_timer = _current_attack.recovery_time


func _deliver_hit(enemy: Node2D) -> void:
	var dmg := _current_attack.damage
	var pos_dmg := _current_attack.posture_damage
	if empowered_strike:
		pos_dmg *= current_weapon.parry_empower_posture_mult
		empowered_strike = false
		rig.set_empowered_glow(false)

	var stun_add := current_weapon.stun_buildup_heavy if _current_attack.is_heavy else current_weapon.stun_buildup_light
	var push_dir := IsoMath.iso_dir_normalized(enemy.global_position - global_position)
	var hit_res: Dictionary = enemy.call("receive_attack", dmg, pos_dmg, stun_add, push_dir, _current_attack)
	var hs := _current_attack.hit_stop
	var shake := 3.0 if _current_attack.is_heavy else 1.5
	if bool(hit_res.get("broken", false)):
		hs = 0.13
		shake = 4.5
		if sfx:
			sfx.play("posture_break", 0.03, 0.0)
	elif bool(hit_res.get("stun_procced", false)):
		hs = 0.11
		shake = 4.0
		if sfx:
			sfx.play("posture_break", 0.06, -1.0)
	elif _current_attack.is_riposte or _current_attack.is_backstab:
		if sfx:
			sfx.play("riposte_boom", 0.04, 0.0)
	else:
		if sfx:
			sfx.play("hit_impact", 0.08, -2.0)
	emit_signal("hit_stop_requested", hs, shake)


func _process_attack_recovery(delta: float, move_input: Vector2) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
	rig.set_pose("attack", _facing, 1.0, 0.0, delta)

	if Input.is_action_just_pressed("dodge") and stamina >= 16.0:
		_start_roll(move_input)
		return
	if Input.is_action_just_pressed("block_parry"):
		_state = State.LOCOMOTION
		_parry_window_timer = PARRY_WINDOW
		is_blocking = true
		return
	if Input.is_action_just_pressed("attack_primary"):
		_buffered_attack = true

	if _state_timer <= 0.0:
		_current_hyperarmor = false
		if _buffered_attack and stamina > 4.0:
			var idx := _combo_step % current_weapon.combo_attacks.size()
			var atk := current_weapon.combo_attacks[idx]
			var cost := current_weapon.combo_stamina[idx]
			var is_finisher := (idx == current_weapon.combo_attacks.size() - 1)
			var ha := current_weapon.hyperarmor_on_finisher and is_finisher
			_combo_step = (idx + 1) % current_weapon.combo_attacks.size()
			_combo_reset_timer = 0.95
			_start_attack(atk, cost, ha)
		else:
			_state = State.LOCOMOTION


func receive_enemy_attack(damage: float, posture_dmg: float, knock_dir: Vector2) -> String:
	if _state == State.DEAD:
		return "dead"
	if _iframe_timer > 0.0:
		return "dodged"

	emit_signal("combat_activity")
	var to_enemy := Vector2(knock_dir.x, knock_dir.y * 2.0).normalized()
	var fwd_w := Vector2(_facing.x, _facing.y * 2.0).normalized()
	var front_facing := fwd_w.dot(-to_enemy) > -0.15

	# Perfect Parry
	if is_blocking and _parry_window_timer > 0.0 and front_facing:
		_guard_counter_timer = GUARD_COUNTER_WINDOW
		if current_weapon.parry_stamina_gain > 0.0:
			stamina = minf(MAX_STAMINA, stamina + current_weapon.parry_stamina_gain)
			empowered_strike = true
			rig.set_empowered_glow(true)
		rig.spawn_parry_sparks()
		if sfx:
			sfx.play("parry_clang", 0.04, 1.0)
		emit_signal("hit_stop_requested", 0.11, 3.5)
		return "parried"

	# Guard Block
	if is_blocking and front_facing and stamina >= 10.0:
		stamina = maxf(0.0, stamina - 20.0)
		_stamina_regen_delay = 0.55
		posture = minf(MAX_POSTURE, posture + posture_dmg * 0.55)
		_posture_decay_delay = 1.4
		_guard_counter_timer = GUARD_COUNTER_WINDOW
		hp = maxf(0.0, hp - damage * 0.15)
		velocity = IsoMath.iso_move_velocity(knock_dir, 68.0)
		if sfx:
			sfx.play("block_thud", 0.06, -1.0)
		emit_signal("hit_stop_requested", 0.055, 2.0)
		if hp <= 0.0:
			_die()
		return "blocked"

	# Direct Hit (Hyperarmor reduces stagger & damage slightly)
	var final_dmg := damage * (0.80 if _current_hyperarmor else 1.0)
	hp = maxf(0.0, hp - final_dmg)
	posture = minf(MAX_POSTURE, posture + posture_dmg)
	_posture_decay_delay = 1.6
	rig.trigger_hit_flash(0.14)
	rig.spawn_hit_burst(Color(0.76, 0.16, 0.18), 10)
	if sfx:
		sfx.play("hit_impact", 0.06, 0.0)
	emit_signal("hit_stop_requested", 0.075, 3.2)

	if hp <= 0.0:
		_die()
		return "killed"

	if not _current_hyperarmor:
		velocity = IsoMath.iso_move_velocity(knock_dir, 82.0)
		_state = State.STAGGER
		_state_timer = 0.24
	return "hit"


func _die() -> void:
	_state = State.DEAD
	is_blocking = false
	_current_hyperarmor = false
	emit_signal("player_died")
