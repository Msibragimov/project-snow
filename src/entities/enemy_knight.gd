class_name EnemyKnight
extends CharacterBody3D

signal boss_died
signal boss_engaged

enum AIState {
	IDLE_PATROL,
	CHASE,
	STRAFE,
	WINDUP,
	ATTACK_ACTIVE,
	RECOVERY,
	STAGGER,
	POSTURE_BROKEN,
	DEAD
}

enum AttackKind {
	WIDE_CLEAVE,
	DOUBLE_STEP_1,
	DOUBLE_STEP_2,
	OVERHEAD_SLAM
}

const MAX_HP: float = 240.0
const MAX_POSTURE: float = 100.0
const GRAVITY: float = 24.0

var hp: float = MAX_HP
var posture: float = 0.0
var is_alerted: bool = false

var rig: HumanoidRig
var sfx: SfxSynth
var player_ref: Node3D

var _state: int = AIState.IDLE_PATROL
var _state_timer: float = 0.0
var _posture_decay_delay: float = 0.0
var _attack_kind: int = AttackKind.WIDE_CLEAVE
var _attack_cooldown: float = 0.7
var _strafe_dir: float = 1.0
var _did_hit_this_swing: bool = false
var _windup_duration: float = 0.58
var _patrol_origin: Vector3 = Vector3.ZERO
var _patrol_angle: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("enemy")
	collision_layer = 4
	collision_mask = 1 | 2

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.52
	cap.height = 2.05
	col.shape = cap
	col.position = Vector3(0.0, 1.02, 0.0)
	add_child(col)

	rig = HumanoidRig.new()
	rig.name = "EnemyRig"
	rig.is_enemy = true
	add_child(rig)


func reset_enemy(spawn_pos: Vector3) -> void:
	global_position = spawn_pos
	_patrol_origin = spawn_pos
	velocity = Vector3.ZERO
	hp = MAX_HP
	posture = 0.0
	is_alerted = false
	_state = AIState.IDLE_PATROL
	_state_timer = 0.0
	_attack_cooldown = 0.75
	rotation.y = deg_to_rad(25.0)
	rig.set_anim("idle")


func is_dead() -> bool:
	return _state == AIState.DEAD


func is_posture_broken() -> bool:
	return _state == AIState.POSTURE_BROKEN


func can_be_backstabbed(attacker_pos: Vector3) -> bool:
	if _state == AIState.DEAD:
		return false
	var to_attacker := attacker_pos - global_position
	to_attacker.y = 0.0
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	# Attacker is behind the enemy and enemy has not spotted them yet (or is staggered)
	var is_behind := fwd.normalized().dot(to_attacker.normalized()) < -0.35
	return is_behind and not is_alerted


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if _state == AIState.DEAD:
		velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
		move_and_slide()
		rig.set_anim("death")
		return

	if _posture_decay_delay > 0.0:
		_posture_decay_delay -= delta
	elif _state != AIState.POSTURE_BROKEN:
		posture = maxf(0.0, posture - 10.0 * delta)

	if _attack_cooldown > 0.0:
		_attack_cooldown -= delta

	match _state:
		AIState.IDLE_PATROL:
			_process_idle_patrol(delta)
		AIState.CHASE:
			_process_chase(delta)
		AIState.STRAFE:
			_process_strafe(delta)
		AIState.WINDUP:
			_process_windup(delta)
		AIState.ATTACK_ACTIVE:
			_process_attack_active(delta)
		AIState.RECOVERY:
			_process_recovery(delta)
		AIState.STAGGER:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
			rig.set_anim("stagger")
			if _state_timer <= 0.0:
				_state = AIState.CHASE
		AIState.POSTURE_BROKEN:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, 12.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 12.0 * delta)
			rig.set_anim("posture_broken_kneel")
			if _state_timer <= 0.0:
				posture = MAX_POSTURE * 0.40
				_state = AIState.CHASE

	move_and_slide()


func _process_idle_patrol(delta: float) -> void:
	_patrol_angle += delta * 0.45
	var patrol_target := _patrol_origin + Vector3(cos(_patrol_angle) * 2.2, 0.0, sin(_patrol_angle) * 2.2)
	var to_p := patrol_target - global_position
	to_p.y = 0.0
	if to_p.length() > 0.25:
		var dir := to_p.normalized()
		velocity.x = dir.x * 1.4
		velocity.z = dir.z * 1.4
		_face_towards(patrol_target, delta, 4.0)
		rig.set_anim("walk")
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		rig.set_anim("idle")

	if _can_see_player():
		is_alerted = true
		_state = AIState.CHASE
		emit_signal("boss_engaged")


func _can_see_player() -> bool:
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	var to_pl := player_ref.global_position - global_position
	var flat := Vector3(to_pl.x, 0.0, to_pl.z)
	var dist := flat.length()
	var player_stealth: bool = bool(player_ref.get("is_stealth"))
	var max_sight := 4.5 if player_stealth else 11.0
	if dist > max_sight:
		return false
	# Always notice if player touches close behind (unless stealth)
	if dist < (1.2 if player_stealth else 2.2):
		return true
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	# 110-degree vision cone (~cos 55 deg = 0.57)
	return fwd.normalized().dot(flat.normalized()) > 0.45


func _process_chase(delta: float) -> void:
	if player_ref == null:
		return
	var to_pl := player_ref.global_position - global_position
	to_pl.y = 0.0
	var dist := to_pl.length()
	_face_towards(player_ref.global_position, delta, 7.5)

	if dist <= 2.35 and _attack_cooldown <= 0.0:
		_choose_and_start_attack()
		return
	if dist <= 3.1 and _attack_cooldown > 0.0:
		_state = AIState.STRAFE
		_state_timer = _rng.randf_range(0.6, 1.1)
		_strafe_dir = -1.0 if _rng.randf() < 0.5 else 1.0
		return

	var dir := to_pl.normalized()
	velocity.x = dir.x * 3.85
	velocity.z = dir.z * 3.85
	rig.set_anim("walk")


func _process_strafe(delta: float) -> void:
	if player_ref == null:
		return
	_state_timer -= delta
	_face_towards(player_ref.global_position, delta, 8.0)

	var to_pl := player_ref.global_position - global_position
	to_pl.y = 0.0
	var dist := to_pl.length()
	var right := global_transform.basis.x
	right.y = 0.0
	var move := right.normalized() * _strafe_dir * 2.1
	if dist > 3.6:
		move += to_pl.normalized() * 1.5
	elif dist < 2.0:
		move -= to_pl.normalized() * 1.2
	velocity.x = move.x
	velocity.z = move.z
	rig.set_anim("walk")

	if _attack_cooldown <= 0.0 and dist <= 2.55:
		_choose_and_start_attack()
	elif _state_timer <= 0.0:
		_state = AIState.CHASE


func _choose_and_start_attack() -> void:
	var roll := _rng.randf()
	if roll < 0.38:
		_begin_windup(AttackKind.WIDE_CLEAVE, 0.58)
	elif roll < 0.72:
		_begin_windup(AttackKind.DOUBLE_STEP_1, 0.50)
	else:
		_begin_windup(AttackKind.OVERHEAD_SLAM, 0.85)


func _begin_windup(kind: int, dur: float) -> void:
	_attack_kind = kind
	_state = AIState.WINDUP
	_state_timer = dur
	_windup_duration = dur
	_did_hit_this_swing = false
	if sfx:
		sfx.play("enemy_windup", 0.08, -4.0)


func _process_windup(delta: float) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
	# Track player only in first half of windup so player can sidestep/dodge late
	if player_ref != null and _state_timer > _windup_duration * 0.45:
		_face_towards(player_ref.global_position, delta, 6.0)

	# Pure Dark Souls anticipation poses (NO flashes!)
	if _attack_kind == AttackKind.OVERHEAD_SLAM:
		rig.set_anim("enemy_windup_overhead")
	else:
		rig.set_anim("enemy_windup_cleave")

	if _state_timer <= 0.0:
		_state = AIState.ATTACK_ACTIVE
		_state_timer = 0.22
		var fwd := -global_transform.basis.z
		var lunge := 6.5 if _attack_kind == AttackKind.OVERHEAD_SLAM else 5.2
		velocity.x = fwd.x * lunge
		velocity.z = fwd.z * lunge
		if sfx:
			sfx.play("heavy_swing", 0.08, -2.0)
		var is_overhead := _attack_kind == AttackKind.OVERHEAD_SLAM
		rig.trigger_slash_arc(Color(0.95, 0.35, 0.25), 1.35, 85.0 if is_overhead else 5.0)


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, 9.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 9.0 * delta)

	var p := 1.0 - clampf(_state_timer / 0.22, 0.0, 1.0)
	if _attack_kind == AttackKind.OVERHEAD_SLAM:
		rig.set_anim("enemy_swing_overhead", p)
	else:
		rig.set_anim("enemy_swing_cleave", p)

	if not _did_hit_this_swing and p >= 0.20 and p <= 0.85:
		_check_hit_player()

	if _state_timer <= 0.0:
		if _attack_kind == AttackKind.OVERHEAD_SLAM:
			rig.emit_dust_burst()
		if _attack_kind == AttackKind.DOUBLE_STEP_1:
			_begin_windup(AttackKind.DOUBLE_STEP_2, 0.42)
		else:
			_state = AIState.RECOVERY
			_state_timer = 0.72 if _attack_kind == AttackKind.OVERHEAD_SLAM else 0.52
			_attack_cooldown = _rng.randf_range(0.65, 1.15)


func _process_recovery(delta: float) -> void:
	_state_timer -= delta
	velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
	rig.set_anim("idle")
	if _state_timer <= 0.0:
		_state = AIState.CHASE


func _check_hit_player() -> void:
	if player_ref == null or not player_ref.has_method("receive_enemy_attack"):
		return
	var to_pl := player_ref.global_position - global_position
	to_pl.y = 0.0
	var dist := to_pl.length()
	var max_reach := 2.85 if _attack_kind == AttackKind.OVERHEAD_SLAM else 2.65
	if dist > max_reach or absf(player_ref.global_position.y - global_position.y) > 1.8:
		return

	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	var angle_dot := fwd.normalized().dot(to_pl.normalized())
	var needed_dot := 0.55 if _attack_kind == AttackKind.OVERHEAD_SLAM else 0.15
	if angle_dot < needed_dot:
		return

	_did_hit_this_swing = true
	var dmg := 22.0
	var pos_dmg := 28.0
	match _attack_kind:
		AttackKind.DOUBLE_STEP_1:
			dmg = 18.0
			pos_dmg = 22.0
		AttackKind.DOUBLE_STEP_2:
			dmg = 20.0
			pos_dmg = 26.0
		AttackKind.OVERHEAD_SLAM:
			dmg = 34.0
			pos_dmg = 45.0

	var outcome: String = player_ref.receive_enemy_attack(dmg, pos_dmg, self)
	if outcome == "parried":
		# Player deflected! Huge posture damage + stagger on Enemy
		_posture_decay_delay = 2.8
		posture += 48.0
		if posture >= MAX_POSTURE:
			_enter_posture_broken()
		else:
			_state = AIState.STAGGER
			_state_timer = 0.52


func receive_hit(data: CombatTypes.AttackData, attacker_pos: Vector3) -> bool:
	if _state == AIState.DEAD:
		return false

	if not is_alerted:
		is_alerted = true
		emit_signal("boss_engaged")

	hp = maxf(0.0, hp - data.damage)
	_posture_decay_delay = 2.5
	rig.trigger_hit_flash(0.12)
	rig.emit_hit_sparks()

	var push := global_position - attacker_pos
	push.y = 0.0
	if push.length() > 0.01:
		push = push.normalized()
		velocity.x = push.x * data.knockback
		velocity.z = push.z * data.knockback

	if data.is_riposte:
		posture = 0.0
	else:
		posture += data.posture_damage

	if hp <= 0.0:
		_state = AIState.DEAD
		rig.set_anim("death")
		emit_signal("boss_died")
		return true

	if posture >= MAX_POSTURE and not data.is_riposte:
		_enter_posture_broken()
		return true

	# Light stagger on heavy/backstab/plunge/riposte or if not mid-hyperarmor overhead
	if data.is_heavy or data.is_backstab or data.is_plunge or data.is_riposte:
		_state = AIState.STAGGER
		_state_timer = 0.45
	elif _state != AIState.WINDUP and _state != AIState.ATTACK_ACTIVE:
		_state = AIState.STAGGER
		_state_timer = 0.22
	return true


func _enter_posture_broken() -> void:
	posture = MAX_POSTURE
	_state = AIState.POSTURE_BROKEN
	_state_timer = 2.8
	rig.set_anim("posture_broken_kneel")
	if sfx:
		sfx.play("posture_break", 0.04, 0.0)


func _face_towards(world_point: Vector3, delta: float, turn_speed: float) -> void:
	var dir := world_point - global_position
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))
