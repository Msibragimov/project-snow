class_name EnemyKnight2D
extends CharacterBody2D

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
	STUNNED,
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
const MAX_STUN: float = 100.0

var hp: float = MAX_HP
var posture: float = 0.0
var stun_buildup: float = 0.0
var is_alerted: bool = false

var rig: SpriteRig2D
var sfx: SfxSynth
var player_ref: Node2D

var _facing: Vector2 = Vector2(0.0, 1.0)
var _state: int = AIState.IDLE_PATROL
var _state_timer: float = 0.0
var _posture_decay_delay: float = 0.0
var _stun_decay_delay: float = 0.0
var _attack_kind: int = AttackKind.WIDE_CLEAVE
var _attack_cooldown: float = 0.7
var _strafe_dir: float = 1.0
var _did_hit_this_swing: bool = false
var _windup_duration: float = 0.56
var _patrol_origin: Vector2 = Vector2.ZERO
var _patrol_angle: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("enemy")
	collision_layer = 4
	collision_mask = 1 | 2

	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 9.0
	col.shape = shape
	col.position = Vector2(0.0, -2.0)
	add_child(col)

	rig = SpriteRig2D.new()
	rig.name = "AshKnightRig"
	rig.setup("enemy_ash_knight", true)
	add_child(rig)


func reset_enemy(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	_patrol_origin = spawn_pos
	velocity = Vector2.ZERO
	hp = MAX_HP
	posture = 0.0
	stun_buildup = 0.0
	is_alerted = false
	_facing = Vector2(-1.0, 0.5).normalized()
	_state = AIState.IDLE_PATROL
	_state_timer = 0.0
	_attack_cooldown = 0.75
	rig.set_pose("idle", _facing, -1.0, 0.0, 0.0)


func is_dead() -> bool:
	return _state == AIState.DEAD


func is_posture_broken() -> bool:
	return _state == AIState.POSTURE_BROKEN


func is_stunned() -> bool:
	return _state == AIState.STUNNED


func can_be_backstabbed(attacker_pos: Vector2) -> bool:
	if _state == AIState.DEAD:
		return false
	var to_attacker := Vector2(attacker_pos.x - global_position.x, (attacker_pos.y - global_position.y) * 2.0).normalized()
	var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
	return fwd.dot(to_attacker) < -0.35 and not is_alerted


func _physics_process(delta: float) -> void:
	if _state == AIState.DEAD:
		velocity = velocity.lerp(Vector2.ZERO, 8.0 * delta)
		move_and_slide()
		rig.set_pose("death", _facing, 1.0, 0.0, delta)
		return

	if _posture_decay_delay > 0.0:
		_posture_decay_delay -= delta
	elif _state != AIState.POSTURE_BROKEN:
		posture = maxf(0.0, posture - 10.0 * delta)

	if _stun_decay_delay > 0.0:
		_stun_decay_delay -= delta
	elif _state != AIState.STUNNED:
		stun_buildup = maxf(0.0, stun_buildup - 12.0 * delta)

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
			velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
			rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = AIState.CHASE
		AIState.STUNNED:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
			rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
			if _state_timer <= 0.0:
				_state = AIState.CHASE
		AIState.POSTURE_BROKEN:
			_state_timer -= delta
			velocity = velocity.lerp(Vector2.ZERO, 12.0 * delta)
			rig.set_pose("kneel", _facing, -1.0, 0.0, delta)
			if _state_timer <= 0.0:
				posture = MAX_POSTURE * 0.40
				_state = AIState.CHASE

	move_and_slide()


func _process_idle_patrol(delta: float) -> void:
	_patrol_angle += delta * 0.50
	var offset := IsoMath.grid_to_iso(cos(_patrol_angle) * 1.4, sin(_patrol_angle) * 1.4)
	var patrol_target := _patrol_origin + offset
	var to_p := patrol_target - global_position
	if to_p.length() > 4.0:
		var dir := IsoMath.iso_dir_normalized(to_p)
		velocity = IsoMath.iso_move_velocity(dir, 26.0)
		_facing = dir
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	else:
		velocity = Vector2.ZERO
		rig.set_pose("idle", _facing, -1.0, 0.0, delta)

	if _can_see_player():
		is_alerted = true
		_state = AIState.CHASE
		emit_signal("boss_engaged")


func _can_see_player() -> bool:
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	if bool(player_ref.get("_state") == Player2D.State.DEAD):
		return false
	var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
	var player_stealth := bool(player_ref.get("is_stealth"))
	var sight_range := 76.0 if player_stealth else 165.0
	if dist > sight_range:
		return false
	var to_pl := Vector2(player_ref.global_position.x - global_position.x, (player_ref.global_position.y - global_position.y) * 2.0).normalized()
	var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
	if player_stealth and fwd.dot(to_pl) < 0.05:
		return dist < 38.0
	return true


func _process_chase(delta: float) -> void:
	if player_ref == null or not is_instance_valid(player_ref) or bool(player_ref.get("_state") == Player2D.State.DEAD):
		_state = AIState.IDLE_PATROL
		return

	var to_pl := player_ref.global_position - global_position
	var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
	_facing = IsoMath.iso_dir_normalized(to_pl)

	if dist > 48.0:
		velocity = IsoMath.iso_move_velocity(_facing, 62.0)
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	elif _attack_cooldown <= 0.0:
		_choose_and_start_attack(dist)
	else:
		_state = AIState.STRAFE
		_state_timer = _rng.randf_range(0.50, 0.90)
		_strafe_dir = 1.0 if _rng.randf() > 0.5 else -1.0


func _process_strafe(delta: float) -> void:
	if player_ref == null or not is_instance_valid(player_ref):
		_state = AIState.IDLE_PATROL
		return
	_state_timer -= delta
	var to_pl := player_ref.global_position - global_position
	var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
	_facing = IsoMath.iso_dir_normalized(to_pl)
	var perp := Vector2(-_facing.y, _facing.x) * _strafe_dir
	velocity = IsoMath.iso_move_velocity(perp, 38.0)
	rig.set_pose("walk", _facing, -1.0, 0.0, delta)

	if _attack_cooldown <= 0.0 and dist <= 56.0:
		_choose_and_start_attack(dist)
	elif _state_timer <= 0.0 or dist > 68.0:
		_state = AIState.CHASE


func _choose_and_start_attack(dist: float) -> void:
	var roll := _rng.randf()
	if dist > 44.0 or roll < 0.30:
		_attack_kind = AttackKind.OVERHEAD_SLAM
		_windup_duration = 0.68
	elif roll < 0.65:
		_attack_kind = AttackKind.WIDE_CLEAVE
		_windup_duration = 0.54
	else:
		_attack_kind = AttackKind.DOUBLE_STEP_1
		_windup_duration = 0.46

	_did_hit_this_swing = false
	_state = AIState.WINDUP
	_state_timer = _windup_duration
	if sfx:
		sfx.play("enemy_windup", 0.07, -3.0)


func _process_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
	if player_ref != null and _state_timer > _windup_duration * 0.42:
		_facing = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)

	var prog := 1.0 - clampf(_state_timer / maxf(_windup_duration, 0.01), 0.0, 1.0)
	var anim_tag := "windup_slam" if _attack_kind == AttackKind.OVERHEAD_SLAM else "windup_cleave"
	rig.set_pose(anim_tag, _facing, prog, 0.0, delta)

	if _state_timer <= 0.0:
		_state = AIState.ATTACK_ACTIVE
		_state_timer = 0.18
		_did_hit_this_swing = false
		rig.play_slash("slash_axe", _facing, Color(1.0, 0.62, 0.36, 1.0))
		if sfx:
			sfx.play("heavy_swing", 0.06, -2.0)


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	var prog := 1.0 - clampf(_state_timer / 0.18, 0.0, 1.0)
	var lunge := 105.0 if _attack_kind == AttackKind.OVERHEAD_SLAM else 72.0
	velocity = IsoMath.iso_move_velocity(_facing, lunge) * (1.0 - prog * 0.6)
	rig.set_pose("attack", _facing, prog, 0.0, delta)

	if not _did_hit_this_swing and player_ref != null and is_instance_valid(player_ref):
		var reach := 54.0 if _attack_kind == AttackKind.OVERHEAD_SLAM else 48.0
		var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
		if dist <= reach:
			var to_pl := Vector2(player_ref.global_position.x - global_position.x, (player_ref.global_position.y - global_position.y) * 2.0).normalized()
			var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
			if dist < 16.0 or fwd.dot(to_pl) >= -0.05:
				_did_hit_this_swing = true
				var dmg := 34.0 if _attack_kind == AttackKind.OVERHEAD_SLAM else 22.0
				var pos_dmg := 38.0 if _attack_kind == AttackKind.OVERHEAD_SLAM else 24.0
				var res: String = player_ref.call("receive_enemy_attack", dmg, pos_dmg, _facing)
				if res == "parried":
					posture = minf(MAX_POSTURE, posture + 36.0)
					_posture_decay_delay = 2.0
					if posture >= MAX_POSTURE:
						_trigger_posture_break()
						return
					_state = AIState.STAGGER
					_state_timer = 0.42
					return

	if _state_timer <= 0.0:
		if _attack_kind == AttackKind.DOUBLE_STEP_1:
			_attack_kind = AttackKind.DOUBLE_STEP_2
			_windup_duration = 0.34
			_state = AIState.WINDUP
			_state_timer = _windup_duration
			if sfx:
				sfx.play("enemy_windup", 0.09, -4.0)
		else:
			_state = AIState.RECOVERY
			_state_timer = 0.72 if _attack_kind == AttackKind.OVERHEAD_SLAM else 0.50
			_attack_cooldown = _rng.randf_range(0.55, 1.05)


func _process_recovery(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 9.0 * delta)
	rig.set_pose("attack", _facing, 1.0, 0.0, delta)
	if _state_timer <= 0.0:
		_state = AIState.CHASE


func receive_attack(
	damage: float,
	posture_dmg: float,
	stun_add: float,
	push_dir: Vector2,
	atk: CombatTypes.AttackData
) -> Dictionary:
	if _state == AIState.DEAD:
		return {"broken": false, "stun_procced": false}

	is_alerted = true
	hp = maxf(0.0, hp - damage)
	posture = minf(MAX_POSTURE, posture + posture_dmg)
	_posture_decay_delay = 2.2

	rig.trigger_hit_flash(0.11)
	rig.spawn_hit_burst(Color(0.84, 0.22, 0.18), 10)
	velocity = IsoMath.iso_move_velocity(push_dir, atk.knockback)

	if hp <= 0.0:
		_die()
		return {"broken": false, "stun_procced": false}

	if atk.is_riposte:
		posture = 0.0
		_state = AIState.STAGGER
		_state_timer = 0.42
		return {"broken": false, "stun_procced": false}

	var stun_procced := false
	if stun_add > 0.0:
		stun_buildup = minf(MAX_STUN, stun_buildup + stun_add)
		_stun_decay_delay = 2.5
		if stun_buildup >= MAX_STUN:
			stun_buildup = 0.0
			stun_procced = true
			posture = minf(MAX_POSTURE, posture + 25.0)
			rig.spawn_hit_burst(Color(0.98, 0.80, 0.28), 14)

	if posture >= MAX_POSTURE:
		_trigger_posture_break()
		return {"broken": true, "stun_procced": stun_procced}

	if stun_procced:
		_state = AIState.STUNNED
		_state_timer = 1.40
		return {"broken": false, "stun_procced": true}

	if atk.is_heavy and _state != AIState.ATTACK_ACTIVE and _state != AIState.POSTURE_BROKEN:
		_state = AIState.STAGGER
		_state_timer = 0.28
	return {"broken": false, "stun_procced": false}


func _trigger_posture_break() -> void:
	posture = MAX_POSTURE
	_state = AIState.POSTURE_BROKEN
	_state_timer = 2.8
	rig.spawn_parry_sparks()


func _die() -> void:
	_state = AIState.DEAD
	emit_signal("boss_died")
