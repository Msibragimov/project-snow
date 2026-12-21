@tool
class_name EnemyKnight2D
extends EnemyBase2D

signal boss_died
signal boss_engaged

enum AttackKind {
	WIDE_CLEAVE,
	DOUBLE_STEP_1,
	DOUBLE_STEP_2,
	OVERHEAD_SLAM
}

const MAX_HP: float = 240.0
const MAX_POSTURE: float = 125.0

var _attack_kind: int = AttackKind.WIDE_CLEAVE


func _init() -> void:
	max_hp = MAX_HP
	max_posture = MAX_POSTURE
	gold_reward = 150


func _ready() -> void:
	_rng.randomize()
	_ensure_base_nodes(9.0)

	var prev_rig := get_node_or_null("VisualRig")
	if prev_rig != null:
		prev_rig.free()
	rig = SpriteRig2D.new()
	rig.name = "VisualRig"
	rig.setup("enemy_ash_knight", true)
	add_child(rig)
	rig.set_pose("idle", Vector2(-1.0, 0.5).normalized(), 0.0, 0.0, 0.0)

	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	add_to_group("enemy")
	add_to_group("boss")
	spawn_pos = global_position
	reset_enemy(spawn_pos)


func reset_enemy(p_spawn_pos: Vector2 = Vector2.INF) -> void:
	var target_pos := spawn_pos if p_spawn_pos == Vector2.INF else p_spawn_pos
	_attack_cooldown = 0.75
	_windup_duration = 0.56
	_reset_common_state(target_pos, Vector2(-1.0, 0.5).normalized())


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _state == AIState.DEAD:
		velocity = Vector2.ZERO
		if rig != null:
			rig.set_pose("death", _facing, 1.0, 0.0, delta)
		return

	_tick_common_timers(delta)

	if not _process_disabled_states(delta):
		match _state:
			AIState.IDLE_PATROL:
				_process_idle_patrol(delta)
			AIState.CHASE:
				_process_chase(delta)
			AIState.STRAFE:
				_process_strafe(delta)
			AIState.GUARD:
				_process_guard(delta)
			AIState.WINDUP:
				_process_windup(delta)
			AIState.ATTACK_ACTIVE:
				_process_attack_active(delta)
			AIState.RECOVERY:
				_process_recovery(delta)

	velocity *= status_speed_mult()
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
	if blind_timer > 0.0:
		return false
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	if int(player_ref.get("_state")) == Player2D.State.DEAD:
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
	if player_ref == null or not is_instance_valid(player_ref) or int(player_ref.get("_state")) == Player2D.State.DEAD:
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
	elif _def_cooldown <= 0.0 and dist <= 64.0 and _rng.randf() < 0.015:
		_state = AIState.GUARD
		_state_timer = 0.52
	elif _state_timer <= 0.0 or dist > 68.0:
		_state = AIState.CHASE


func _process_guard(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 9.0 * delta)
	if player_ref != null and is_instance_valid(player_ref):
		_facing = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)
	rig.set_pose("block", _facing, -1.0, -28.0, delta)
	if _state_timer <= 0.0:
		var dist := 999.0
		if player_ref != null and is_instance_valid(player_ref):
			dist = IsoMath.iso_distance(global_position, player_ref.global_position)
		if _attack_cooldown <= 0.0 and dist <= 56.0:
			_choose_and_start_attack(dist)
		else:
			_state = AIState.CHASE


func _choose_and_start_attack(dist: float) -> void:
	var roll := _rng.randf()
	if dist > 44.0 or roll < 0.30:
		_attack_kind = AttackKind.OVERHEAD_SLAM
		_windup_duration = 0.74
	elif roll < 0.65:
		_attack_kind = AttackKind.WIDE_CLEAVE
		_windup_duration = 0.58
	else:
		_attack_kind = AttackKind.DOUBLE_STEP_1
		_windup_duration = 0.52

	_did_hit_this_swing = false
	_state = AIState.WINDUP
	_state_timer = _windup_duration
	if rig != null and _attack_kind == AttackKind.OVERHEAD_SLAM:
		rig.spawn_perilous_warning(_windup_duration)
	if sfx:
		if _attack_kind == AttackKind.OVERHEAD_SLAM:
			sfx.play("perilous_tell", 0.02, -1.0)
		sfx.play("windup_knight", 0.04, -2.0)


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
				var res: String = player_ref.call("receive_enemy_attack", dmg, pos_dmg, _facing, "", 0.0, self)
				if res == "parried":
					posture = minf(max_posture, posture + 28.0 * waver_posture_mult())
					_posture_decay_delay = 2.0
					if posture >= max_posture:
						_trigger_posture_break(2.8)
						return
					_state = AIState.STAGGER
					_state_timer = 0.42
					return

	if _state_timer <= 0.0:
		if _attack_kind == AttackKind.DOUBLE_STEP_1:
			_attack_kind = AttackKind.DOUBLE_STEP_2
			_windup_duration = 0.44
			_state = AIState.WINDUP
			_state_timer = _windup_duration
			if sfx:
				sfx.play("windup_knight", 0.06, -4.0)
		else:
			_state = AIState.RECOVERY
			_state_timer = 0.72 if _attack_kind == AttackKind.OVERHEAD_SLAM else 0.50
			_attack_cooldown = _rng.randf_range(0.55, 1.05)


func _process_recovery(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 9.0 * delta)
	var rec_dur := 0.72 if _attack_kind == AttackKind.OVERHEAD_SLAM else 0.50
	var prog := 1.0 - clampf(_state_timer / rec_dur, 0.0, 1.0)
	rig.set_pose("recovery", _facing, prog, 0.0, delta)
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

	var was_alerted := is_alerted
	is_alerted = true

	var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
	var to_atk := Vector2(-push_dir.x, -push_dir.y * 2.0).normalized()
	var hit_from_front := fwd.dot(to_atk) >= -0.15
	# Колебание снимает гиперброню.
	var in_hyperarmor := (_state == AIState.WINDUP or _state == AIState.ATTACK_ACTIVE) and not is_wavering()

	var can_guard_hit := (
		was_alerted
		and hit_from_front
		and not in_hyperarmor
		and not is_wavering()
		and not atk.is_riposte
		and not atk.is_backstab
		and _state != AIState.POSTURE_BROKEN
		and _state != AIState.STUNNED
		and _state != AIState.RECOVERY
	)

	var guard_crushed := false
	if can_guard_hit and (_state == AIState.GUARD or _def_cooldown <= 0.0):
		if atk.is_heavy:
			if _state == AIState.GUARD:
				guard_crushed = true
				_guard_hits = 0
				_def_cooldown = 1.3
		elif _state == AIState.GUARD or _rng.randf() < 0.65 or _state == AIState.STAGGER:
			_state = AIState.GUARD
			_state_timer = 0.58
			_guard_hits += 1
			_pressure_reset_timer = 2.0

			if _guard_hits >= 3:
				_guard_hits = 0
				_def_cooldown = 1.6
				posture = minf(max_posture, posture + posture_dmg * 0.20)
				_posture_decay_delay = 2.2
				velocity = Vector2.ZERO
				rig.spawn_parry_sparks()
				if posture >= max_posture:
					_trigger_posture_break(2.8)
					return {"broken": true, "stun_procced": false, "deflected": true}
				_attack_kind = AttackKind.WIDE_CLEAVE
				_windup_duration = 0.46
				_did_hit_this_swing = false
				_state = AIState.WINDUP
				_state_timer = _windup_duration
				if sfx:
					sfx.play("windup_knight", 0.05, -2.0)
				return {"broken": false, "stun_procced": false, "deflected": true}

			return _apply_frontal_guard_block(damage, posture_dmg, stun_add, push_dir, atk, 2.2, 1.40)

	var allow_stag := (atk.is_heavy or guard_crushed or is_wavering()) and not in_hyperarmor
	return _apply_direct_damage_and_statuses(
		damage, posture_dmg, stun_add, push_dir, atk,
		guard_crushed, 2.2, 1.40, allow_stag,
		0.46 if guard_crushed else 0.28
	)


func _die() -> void:
	_disable_corpse_physics()
	emit_signal("boss_died")
