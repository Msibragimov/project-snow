class_name PlayerVessel
extends CharacterBody3D

signal hit_stop_requested(duration: float, shake_amount: float)
signal player_died
signal combat_activity

enum State {
	LOCOMOTION,
	ROLL,
	ATTACK_WINDUP,
	ATTACK_ACTIVE,
	ATTACK_RECOVERY,
	CHARGING_HEAVY,
	PLUNGE_FALL,
	PLUNGE_LAND,
	STAGGER,
	DEAD
}

const MAX_HP: float = 100.0
const MAX_STAMINA: float = 100.0
const MAX_POSTURE: float = 100.0
const GRAVITY: float = 24.0
const WALK_SPEED: float = 4.6
const SPRINT_SPEED: float = 7.4
const STEALTH_SPEED: float = 2.6
const BLOCK_SPEED: float = 2.4
const ROLL_SPEED: float = 9.4
const PARRY_WINDOW: float = 0.16
const GUARD_COUNTER_WINDOW: float = 0.45

var hp: float = MAX_HP
var stamina: float = MAX_STAMINA
var posture: float = 0.0
var is_stealth: bool = false
var is_blocking: bool = false
var lock_on_target: Node3D = null

var rig: HumanoidRig
var sfx: SfxSynth
var camera_rig: PixelCameraRig
var weapon_hitbox: Area3D
var weapon_shape: CollisionShape3D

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
var _roll_dir: Vector3 = Vector3.FORWARD
var _fall_start_y: float = 0.0
var _was_on_floor: bool = true
var _step_sfx_timer: float = 0.0


func _ready() -> void:
	add_to_group("player")
	floor_max_angle = deg_to_rad(46.0)
	collision_layer = 2
	collision_mask = 1 | 4

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.80
	col.shape = cap
	col.position = Vector3(0.0, 0.90, 0.0)
	add_child(col)

	rig = HumanoidRig.new()
	rig.name = "KnightRig"
	rig.is_enemy = false
	add_child(rig)

	weapon_hitbox = Area3D.new()
	weapon_hitbox.name = "WeaponHitbox"
	weapon_hitbox.collision_layer = 0
	weapon_hitbox.collision_mask = 4
	weapon_hitbox.monitoring = false
	weapon_hitbox.position = Vector3(0.0, 1.05, -1.15)
	weapon_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.05
	weapon_shape.shape = sphere
	weapon_hitbox.add_child(weapon_shape)
	add_child(weapon_hitbox)

	_fall_start_y = global_position.y


func reset_vessel(spawn_pos: Vector3) -> void:
	global_position = spawn_pos
	velocity = Vector3.ZERO
	hp = MAX_HP
	stamina = MAX_STAMINA
	posture = 0.0
	is_stealth = false
	is_blocking = false
	lock_on_target = null
	_state = State.LOCOMOTION
	_state_timer = 0.0
	_parry_window_timer = 0.0
	_guard_counter_timer = 0.0
	_iframe_timer = 0.0
	_combo_step = 0
	_buffered_attack = false
	_attack_btn_down = false
	_attack_hold_time = 0.0
	_was_on_floor = true
	_fall_start_y = spawn_pos.y
	weapon_hitbox.monitoring = false
	rig.set_anim("idle")


func _physics_process(delta: float) -> void:
	if _state == State.DEAD:
		velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		move_and_slide()
		rig.set_anim("death")
		return

	_update_timers(delta)
	_handle_lock_on_input()

	var move_input := _get_iso_move_vector()
	var on_floor := is_on_floor()

	# Fall tracking & Plunge Attack trigger
	if not on_floor:
		if _was_on_floor:
			_fall_start_y = global_position.y
		else:
			_fall_start_y = maxf(_fall_start_y, global_position.y)
		velocity.y -= GRAVITY * delta
	else:
		if not _was_on_floor:
			var fall_dist := _fall_start_y - global_position.y
			if _state == State.PLUNGE_FALL:
				_execute_plunge_land()
			elif fall_dist > 5.5:
				var fall_dmg := (fall_dist - 5.5) * 14.0
				hp = maxf(0.0, hp - fall_dmg)
				rig.trigger_hit_flash(0.14)
				rig.emit_dust_burst()
				emit_signal("combat_activity")
				if sfx:
					sfx.play("hit_impact", 0.05, 0.0)
				if hp <= 0.0:
					_die()
		_fall_start_y = global_position.y
	_was_on_floor = on_floor

	match _state:
		State.LOCOMOTION:
			_process_locomotion(delta, move_input, on_floor)
		State.ROLL:
			_state_timer -= delta
			velocity.x = _roll_dir.x * ROLL_SPEED
			velocity.z = _roll_dir.z * ROLL_SPEED
			rig.set_anim("roll", 1.0 - clampf(_state_timer / 0.34, 0.0, 1.0))
			if _state_timer <= 0.0:
				_state = State.LOCOMOTION
		State.CHARGING_HEAVY:
			_process_charging_heavy(delta, move_input)
		State.ATTACK_WINDUP:
			_process_attack_windup(delta)
		State.ATTACK_ACTIVE:
			_process_attack_active(delta)
		State.ATTACK_RECOVERY:
			_process_attack_recovery(delta, move_input)
		State.PLUNGE_FALL:
			velocity.x = move_input.x * 3.5
			velocity.z = move_input.z * 3.5
			velocity.y -= GRAVITY * 0.65 * delta
			rig.set_anim("plunge_fall")
		State.PLUNGE_LAND:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, 14.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 14.0 * delta)
			rig.set_anim("plunge_land")
			if _state_timer <= 0.0:
				_state = State.LOCOMOTION
		State.STAGGER:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
			rig.set_anim("stagger")
			if _state_timer <= 0.0:
				_state = State.LOCOMOTION

	move_and_slide()

	if lock_on_target != null and not _is_target_valid(lock_on_target):
		lock_on_target = null


func _update_timers(delta: float) -> void:
	if _stamina_regen_delay > 0.0:
		_stamina_regen_delay -= delta
	else:
		var regen_mult := 0.38 if is_blocking else 1.0
		stamina = minf(MAX_STAMINA, stamina + 34.0 * regen_mult * delta)

	if _posture_decay_delay > 0.0:
		_posture_decay_delay -= delta
	else:
		posture = maxf(0.0, posture - 18.0 * delta)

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


func _process_locomotion(delta: float, move_input: Vector3, on_floor: bool) -> void:
	if Input.is_action_just_pressed("stealth_toggle"):
		is_stealth = not is_stealth

	# Block & Parry (RMB)
	if Input.is_action_just_pressed("block_parry") and on_floor:
		is_blocking = true
		_parry_window_timer = PARRY_WINDOW
		is_stealth = false
		emit_signal("combat_activity")
	elif Input.is_action_pressed("block_parry") and on_floor:
		is_blocking = true
	else:
		is_blocking = false

	# Dodge Roll (Space)
	if Input.is_action_just_pressed("dodge") and on_floor and stamina >= 18.0:
		_start_roll(move_input)
		return

	# Plunge Attack while falling from ledge
	if not on_floor and (_fall_start_y - global_position.y) > 0.45 and Input.is_action_just_pressed("attack_primary"):
		_state = State.PLUNGE_FALL
		is_stealth = false
		emit_signal("combat_activity")
		if sfx:
			sfx.play("heavy_swing", 0.06, -2.0)
		return

	# Attack input handling (Distinguish short tap, Sprint Dash Attack, Guard Counter, Backstab, Riposte, Heavy Hold)
	var sprint := Input.is_action_pressed("sprint") and move_input.length() > 0.1 and not is_blocking and not is_stealth and stamina > 4.0

	if Input.is_action_just_pressed("attack_primary") and on_floor:
		emit_signal("combat_activity")
		# Check Riposte or Backstab first
		if _try_special_executes():
			return
		# Guard Counter (RMB + LKM or right after deflect/block)
		if (is_blocking or _guard_counter_timer > 0.0) and stamina >= 16.0:
			_guard_counter_timer = 0.0
			_start_attack(_make_guard_counter(), "guard_counter")
			return
		# Dash Attack (Shift + LKM while sprinting)
		if sprint and stamina >= 16.0:
			_start_attack(_make_dash_attack(), "dash_attack")
			return
		# Begin hold check (short tap -> light combo, >= 0.24s -> heavy charge)
		_attack_btn_down = true
		_attack_hold_time = 0.0

	if _attack_btn_down:
		if Input.is_action_pressed("attack_primary"):
			_attack_hold_time += delta
			if _attack_hold_time >= 0.24 and stamina >= 22.0:
				_state = State.CHARGING_HEAVY
				is_stealth = false
				return
		else:
			_attack_btn_down = false
			if stamina >= 12.0:
				_start_next_light_combo()
				return

	# Movement & facing
	var speed := WALK_SPEED
	if is_blocking:
		speed = BLOCK_SPEED
	elif is_stealth:
		speed = STEALTH_SPEED
	elif sprint:
		speed = SPRINT_SPEED
		stamina = maxf(0.0, stamina - 16.0 * delta)
		_stamina_regen_delay = 0.35
		emit_signal("combat_activity")

	if move_input.length() > 0.05:
		velocity.x = lerpf(velocity.x, move_input.x * speed, 14.0 * delta)
		velocity.z = lerpf(velocity.z, move_input.z * speed, 14.0 * delta)

		_step_sfx_timer -= delta
		if _step_sfx_timer <= 0.0 and on_floor:
			_step_sfx_timer = 0.26 if sprint else (0.50 if is_stealth else 0.38)
			if sfx and not is_stealth:
				sfx.play("footstep", 0.14, -10.0)
	else:
		velocity.x = lerpf(velocity.x, 0.0, 14.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 14.0 * delta)

	# Facing rule: WASD direction normally, or locked enemy when Tab lock-on is active
	if lock_on_target != null:
		_face_towards(lock_on_target.global_position, delta, 16.0)
	elif move_input.length() > 0.05:
		_face_towards(global_position + move_input, delta, 14.0)

	# Pose selection
	if is_blocking:
		rig.set_anim("parry" if _parry_window_timer > 0.0 else "block")
	elif is_stealth:
		rig.set_anim("crouch", 1.0 if move_input.length() > 0.1 else 0.0)
	elif move_input.length() > 0.1:
		rig.set_anim("run" if sprint else "walk")
	else:
		rig.set_anim("idle")


func _process_charging_heavy(delta: float, move_input: Vector3) -> void:
	velocity.x = lerpf(velocity.x, 0.0, 12.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 12.0 * delta)
	if lock_on_target != null:
		_face_towards(lock_on_target.global_position, delta, 14.0)
	elif move_input.length() > 0.05:
		_face_towards(global_position + move_input, delta, 8.0)

	_attack_hold_time += delta
	rig.set_anim("heavy_charge")
	if not Input.is_action_pressed("attack_primary") or _attack_hold_time >= 0.85:
		_attack_btn_down = false
		_start_attack(_make_heavy_attack(), "heavy_release")


func _process_attack_windup(delta: float) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
	if lock_on_target != null:
		_face_towards(lock_on_target.global_position, delta, 14.0)

	if Input.is_action_just_pressed("attack_primary") and not _current_attack.is_heavy:
		_buffered_attack = true

	var anim_name := _get_attack_anim(_current_attack.name)
	rig.set_anim(anim_name, 0.15)
	if _state_timer <= 0.0:
		_state = State.ATTACK_ACTIVE
		_state_timer = _current_attack.active_time
		_hit_targets.clear()
		weapon_hitbox.monitoring = true
		var fwd := -global_transform.basis.z
		velocity.x = fwd.x * _current_attack.lunge_speed
		velocity.z = fwd.z * _current_attack.lunge_speed
		if sfx:
			sfx.play("heavy_swing" if _current_attack.is_heavy else "sword_swing", 0.08, -3.0)
		var arc_col := Color(1.0, 0.85, 0.45) if _current_attack.is_heavy else Color(0.82, 0.90, 1.0)
		rig.trigger_slash_arc(arc_col, 1.15 if _current_attack.is_heavy else 0.95, 12.0 if _combo_step == 1 else -12.0)


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)

	if Input.is_action_just_pressed("attack_primary"):
		_buffered_attack = true

	var p := 1.0 - clampf(_state_timer / maxf(_current_attack.active_time, 0.01), 0.0, 1.0)
	rig.set_anim(_get_attack_anim(_current_attack.name), 0.2 + p * 0.8)
	_scan_weapon_hits()

	if _state_timer <= 0.0:
		weapon_hitbox.monitoring = false
		_state = State.ATTACK_RECOVERY
		_state_timer = _current_attack.recovery_time


func _process_attack_recovery(delta: float, move_input: Vector3) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, 12.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 12.0 * delta)

	if Input.is_action_just_pressed("dodge") and stamina >= 18.0:
		_buffered_attack = false
		_start_roll(move_input)
		return
	if Input.is_action_just_pressed("block_parry"):
		_buffered_attack = false
		_state = State.LOCOMOTION
		is_blocking = true
		_parry_window_timer = PARRY_WINDOW
		return
	if Input.is_action_just_pressed("attack_primary"):
		_buffered_attack = true

	if _buffered_attack and _state_timer < 0.12 and stamina >= 12.0 and not _current_attack.is_heavy:
		_buffered_attack = false
		_start_next_light_combo()
		return

	if _state_timer <= 0.0:
		_state = State.LOCOMOTION


func _scan_weapon_hits() -> void:
	for body in weapon_hitbox.get_overlapping_bodies():
		if body in _hit_targets:
			continue
		if body.is_in_group("enemy") and body.has_method("receive_hit"):
			_hit_targets.append(body)
			var killed_or_hit: bool = body.receive_hit(_current_attack, global_position)
			if killed_or_hit:
				emit_signal("hit_stop_requested", _current_attack.hit_stop, 0.14 if _current_attack.is_heavy else 0.06)
				if sfx:
					sfx.play("riposte_boom" if (_current_attack.is_riposte or _current_attack.is_backstab) else "hit_impact", 0.07, -1.5)


func _execute_plunge_land() -> void:
	_state = State.PLUNGE_LAND
	_state_timer = 0.28
	rig.emit_dust_burst()
	if sfx:
		sfx.play("riposte_boom", 0.06, -2.0)

	var plunge_data := CombatTypes.AttackData.new("plunge", 55.0, 65.0, 0.10, 6.0, true, false, true, false, 0.0, 0.1, 0.25, 0.0)
	var hit_any := false
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node3D and enemy.has_method("receive_hit"):
			var d := global_position.distance_to((enemy as Node3D).global_position)
			if d <= 2.6:
				if enemy.receive_hit(plunge_data, global_position):
					hit_any = true
	emit_signal("hit_stop_requested", 0.10 if hit_any else 0.03, 0.22 if hit_any else 0.12)


func _try_special_executes() -> bool:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not (enemy is Node3D):
			continue
		var e := enemy as Node3D
		var dist := global_position.distance_to(e.global_position)
		if dist > 2.35:
			continue

		# 1. Riposte on posture-broken enemy
		if enemy.has_method("is_posture_broken") and enemy.is_posture_broken():
			_face_towards(e.global_position, 1.0, 100.0)
			var riposte := CombatTypes.AttackData.new("riposte", 75.0, 0.0, 0.12, 5.5, true, false, false, true, 0.14, 0.12, 0.28, 3.0)
			_start_attack(riposte, "riposte")
			return true

		# 2. Stealth Backstab from behind unaware enemy
		if is_stealth and enemy.has_method("can_be_backstabbed") and enemy.can_be_backstabbed(global_position):
			is_stealth = false
			_face_towards(e.global_position, 1.0, 100.0)
			var backstab := CombatTypes.AttackData.new("backstab", 65.0, 70.0, 0.11, 4.5, true, true, false, false, 0.12, 0.12, 0.26, 3.5)
			_start_attack(backstab, "backstab")
			return true
	return false


func receive_enemy_attack(damage: float, posture_dmg: float, attacker: Node3D) -> String:
	if _state == State.DEAD:
		return "ignored"
	if _iframe_timer > 0.0:
		return "dodged"

	emit_signal("combat_activity")

	# Check facing angle for block / parry (generous 150-deg front arc)
	var to_attacker := (attacker.global_position - global_position)
	to_attacker.y = 0.0
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	var facing_attacker := fwd.normalized().dot(to_attacker.normalized()) > 0.22

	# 1. Perfect Parry (Deflect)
	if is_blocking and _parry_window_timer > 0.0 and facing_attacker:
		rig.emit_parry_sparks()
		rig.set_anim("parry")
		_guard_counter_timer = GUARD_COUNTER_WINDOW
		if sfx:
			sfx.play("parry_clang", 0.06, 0.5)
		emit_signal("hit_stop_requested", 0.075, 0.15)
		return "parried"

	# 2. Regular Block
	if is_blocking and facing_attacker and stamina > 0.0:
		var blocked_dmg := damage * 0.15
		hp = maxf(0.0, hp - blocked_dmg)
		stamina = maxf(0.0, stamina - posture_dmg * 0.72)
		posture = minf(MAX_POSTURE, posture + posture_dmg * 0.45)
		_stamina_regen_delay = 0.55
		_posture_decay_delay = 1.6
		_guard_counter_timer = GUARD_COUNTER_WINDOW
		if sfx:
			sfx.play("block_thud", 0.08, -1.0)
		emit_signal("hit_stop_requested", 0.04, 0.08)
		if stamina <= 0.0:
			_state = State.STAGGER
			_state_timer = 0.55
		if hp <= 0.0:
			_die()
		return "blocked"

	# 3. Direct Hit
	is_stealth = false
	hp = maxf(0.0, hp - damage)
	posture = minf(MAX_POSTURE, posture + posture_dmg)
	_posture_decay_delay = 1.8
	rig.trigger_hit_flash(0.14)
	rig.emit_hit_sparks()
	if sfx:
		sfx.play("hit_impact", 0.08, 0.0)
	emit_signal("hit_stop_requested", 0.055, 0.16)

	var push := (global_position - attacker.global_position)
	push.y = 0.0
	if push.length() > 0.01:
		push = push.normalized()
		velocity.x = push.x * 5.0
		velocity.z = push.z * 5.0

	if hp <= 0.0:
		_die()
	else:
		_state = State.STAGGER
		_state_timer = 0.34
		weapon_hitbox.monitoring = false
	return "hit"


func _die() -> void:
	_state = State.DEAD
	weapon_hitbox.monitoring = false
	rig.set_anim("death")
	emit_signal("player_died")


func _start_roll(move_input: Vector3) -> void:
	stamina = maxf(0.0, stamina - 22.0)
	_stamina_regen_delay = 0.55
	is_blocking = false
	is_stealth = false
	_iframe_timer = 0.22
	_state = State.ROLL
	_state_timer = 0.34
	_roll_dir = move_input.normalized() if move_input.length() > 0.1 else (-global_transform.basis.z).normalized()
	_face_towards(global_position + _roll_dir, 1.0, 100.0)
	emit_signal("combat_activity")
	if sfx:
		sfx.play("sword_swing", 0.12, -8.0)


func _start_next_light_combo() -> void:
	_combo_step = (_combo_step % 3) + 1
	_combo_reset_timer = 0.95
	var data: CombatTypes.AttackData
	match _combo_step:
		1:
			data = CombatTypes.AttackData.new("light_1", 16.0, 18.0, 0.045, 3.2, false, false, false, false, 0.13, 0.13, 0.18, 4.2)
		2:
			data = CombatTypes.AttackData.new("light_2", 18.0, 20.0, 0.045, 3.6, false, false, false, false, 0.12, 0.13, 0.18, 4.5)
		_:
			data = CombatTypes.AttackData.new("light_3", 22.0, 26.0, 0.06, 4.4, false, false, false, false, 0.16, 0.15, 0.24, 5.2)
	_start_attack(data, _get_attack_anim(data.name))


func _make_heavy_attack() -> CombatTypes.AttackData:
	return CombatTypes.AttackData.new("heavy", 38.0, 48.0, 0.08, 5.8, true, false, false, false, 0.12, 0.16, 0.28, 6.2)


func _make_dash_attack() -> CombatTypes.AttackData:
	return CombatTypes.AttackData.new("dash", 24.0, 28.0, 0.055, 4.5, false, false, false, false, 0.10, 0.16, 0.22, 8.8)


func _make_guard_counter() -> CombatTypes.AttackData:
	return CombatTypes.AttackData.new("guard_counter", 34.0, 45.0, 0.085, 5.5, true, false, false, false, 0.10, 0.15, 0.24, 6.0)


func _start_attack(data: CombatTypes.AttackData, anim_name: String) -> void:
	var stam_cost := 22.0 if data.is_heavy else 13.0
	if data.is_riposte or data.is_backstab:
		stam_cost = 10.0
	stamina = maxf(0.0, stamina - stam_cost)
	_stamina_regen_delay = 0.55
	is_blocking = false
	is_stealth = false
	_buffered_attack = false
	_current_attack = data
	_state = State.ATTACK_WINDUP
	_state_timer = data.windup_time
	rig.set_anim(anim_name, 0.0)


func _get_attack_anim(atk_name: String) -> String:
	match atk_name:
		"light_1":
			return "attack_1"
		"light_2":
			return "attack_2"
		"light_3":
			return "attack_3"
		"heavy":
			return "heavy_release"
		"dash":
			return "dash_attack"
		"guard_counter":
			return "guard_counter"
		"riposte":
			return "riposte"
		"backstab":
			return "backstab"
		_:
			return "attack_1"


func _handle_lock_on_input() -> void:
	if not Input.is_action_just_pressed("lock_on"):
		return
	if lock_on_target != null:
		lock_on_target = null
		return
	var best: Node3D = null
	var best_dist := 18.0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node3D and _is_target_valid(enemy as Node3D):
			var d := global_position.distance_to((enemy as Node3D).global_position)
			if d < best_dist:
				best_dist = d
				best = enemy as Node3D
	lock_on_target = best


func _is_target_valid(target: Node3D) -> bool:
	if not is_instance_valid(target):
		return false
	if target.has_method("is_dead") and target.is_dead():
		return false
	return global_position.distance_to(target.global_position) <= 22.0


func _get_iso_move_vector() -> Vector3:
	var raw := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if raw.length() < 0.05 or camera_rig == null:
		return Vector3.ZERO
	var fwd := camera_rig.get_iso_forward_xz()
	var right := camera_rig.get_iso_right_xz()
	return (right * raw.x + fwd * (-raw.y)).normalized()


func _face_towards(world_point: Vector3, delta: float, turn_speed: float) -> void:
	var dir := world_point - global_position
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))
