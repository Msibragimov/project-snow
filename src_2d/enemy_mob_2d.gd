@tool
class_name EnemyMob2D
extends EnemyBase2D

signal mob_died(mob: EnemyMob2D, gold_reward: int, world_pos: Vector2)
signal mob_alerted
signal projectile_fired(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float)

@export_enum("footman", "crossbow", "stalker") var archetype: String = "footman":
	set(value):
		if archetype == value:
			return
		archetype = value
		if is_node_ready():
			_apply_archetype_visuals_and_defaults()

var _evade_dir: Vector2 = Vector2.ZERO
var _active_windup_dur: float = 0.45
var _move_speed: float = 58.0
var _attack_range: float = 42.0
var _damage: float = 18.0
var _posture_dmg: float = 20.0
var _status_id: String = ""
var _status_amt: float = 0.0


func _ready() -> void:
	_rng.randomize()
	_ensure_base_nodes(7.0)
	_apply_archetype_visuals_and_defaults()
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	add_to_group("enemy")
	add_to_group("enemy_mob")
	spawn_pos = global_position
	reset_enemy(spawn_pos)


func setup_archetype(p_archetype: String, p_spawn_pos: Vector2) -> void:
	archetype = p_archetype
	spawn_pos = p_spawn_pos
	global_position = p_spawn_pos
	_apply_archetype_visuals_and_defaults()
	if not Engine.is_editor_hint():
		reset_enemy(p_spawn_pos)


func _apply_archetype_visuals_and_defaults() -> void:
	var prev_rig := get_node_or_null("VisualRig")
	if prev_rig != null:
		prev_rig.free()
	if rig != null and is_instance_valid(rig):
		rig.free()

	rig = SpriteRig2D.new()
	rig.name = "VisualRig"

	match archetype:
		"crossbow":
			max_hp = 65.0
			max_posture = 62.0
			gold_reward = 30
			_move_speed = 48.0
			_attack_range = 175.0
			_damage = 20.0
			_posture_dmg = 18.0
			_windup_duration = 0.72
			_status_id = ""
			_status_amt = 0.0
			rig.setup("enemy_crossbow", true, "crossbow", "")
		"stalker":
			max_hp = 75.0
			max_posture = 68.0
			gold_reward = 35
			_move_speed = 76.0
			_attack_range = 40.0
			_damage = 16.0
			_posture_dmg = 18.0
			_windup_duration = 0.38
			_status_id = "bleed"
			_status_amt = 42.0
			rig.setup("enemy_stalker", true, "stalker_dagger", "")
		_:
			max_hp = 85.0
			max_posture = 80.0
			gold_reward = 25
			_move_speed = 58.0
			_attack_range = 42.0
			_damage = 18.0
			_posture_dmg = 22.0
			_windup_duration = 0.46
			_status_id = ""
			_status_amt = 0.0
			rig.setup("enemy_footman", true, "footman_sword", "footman_shield")

	add_child(rig)
	rig.set_pose("idle", Vector2(-0.5, 0.5).normalized(), 0.0, 0.0, 0.0)


func reset_enemy(p_spawn_pos: Vector2 = Vector2.INF) -> void:
	var target_pos := spawn_pos if p_spawn_pos == Vector2.INF else p_spawn_pos
	_attack_cooldown = 0.65
	_evade_dir = Vector2.ZERO
	_active_windup_dur = _windup_duration
	set_physics_process(true)
	_reset_common_state(target_pos, Vector2(-0.5, 0.5).normalized())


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
			AIState.EVADE:
				_process_evade(delta)
			AIState.WINDUP:
				_process_windup(delta)
			AIState.ATTACK_ACTIVE:
				_process_attack_active(delta)
			AIState.RECOVERY:
				_process_recovery(delta)

	move_and_slide()


func _process_idle_patrol(delta: float) -> void:
	_patrol_angle += delta * 0.45
	var radius := 0.8 if archetype == "stalker" else 1.2
	var offset := IsoMath.grid_to_iso(cos(_patrol_angle) * radius, sin(_patrol_angle) * radius)
	var patrol_target := _patrol_origin + offset
	var to_p := patrol_target - global_position
	if to_p.length() > 4.0 and archetype != "stalker":
		var dir := IsoMath.iso_dir_normalized(to_p)
		velocity = IsoMath.iso_move_velocity(dir, 22.0)
		_facing = dir
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	else:
		velocity = Vector2.ZERO
		rig.set_pose("idle", _facing, -1.0, 0.0, delta)

	if _can_see_player():
		is_alerted = true
		_state = AIState.CHASE
		emit_signal("mob_alerted")


func _can_see_player() -> bool:
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	if int(player_ref.get("_state")) == Player2D.State.DEAD:
		return false
	var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
	var player_stealth := bool(player_ref.get("is_stealth"))
	var base_range := 190.0 if archetype == "crossbow" else 145.0
	var sight_range := 66.0 if player_stealth else base_range
	if dist > sight_range:
		return false
	var to_pl := Vector2(player_ref.global_position.x - global_position.x, (player_ref.global_position.y - global_position.y) * 2.0).normalized()
	var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
	if player_stealth and fwd.dot(to_pl) < 0.05:
		return dist < 34.0
	return true


func _process_chase(delta: float) -> void:
	if player_ref == null or not is_instance_valid(player_ref) or int(player_ref.get("_state")) == Player2D.State.DEAD:
		is_alerted = false
		_state = AIState.IDLE_PATROL
		return

	var to_pl := player_ref.global_position - global_position
	var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
	_facing = IsoMath.iso_dir_normalized(to_pl)

	if dist > 260.0:
		is_alerted = false
		_state = AIState.IDLE_PATROL
		return

	if archetype == "crossbow" and dist < 55.0 and _def_cooldown <= 0.0:
		_def_cooldown = 2.6
		_evade_dir = -_facing
		_state = AIState.EVADE
		_state_timer = 0.24
		_attack_cooldown = minf(_attack_cooldown, 0.15)
		return

	if archetype == "crossbow" and dist < 72.0:
		velocity = IsoMath.iso_move_velocity(-_facing, _move_speed * 0.85)
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
		if _attack_cooldown <= 0.0:
			_start_windup()
		return

	if dist > _attack_range:
		velocity = IsoMath.iso_move_velocity(_facing, _move_speed)
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	elif _attack_cooldown <= 0.0:
		_start_windup()
	else:
		_state = AIState.STRAFE
		_state_timer = _rng.randf_range(0.45, 0.80)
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
	velocity = IsoMath.iso_move_velocity(perp, 34.0)
	rig.set_pose("walk", _facing, -1.0, 0.0, delta)

	if _attack_cooldown <= 0.0 and dist <= _attack_range + 10.0:
		_start_windup()
	elif archetype == "footman" and _def_cooldown <= 0.0 and dist <= _attack_range + 18.0 and _rng.randf() < 0.015:
		_state = AIState.GUARD
		_state_timer = 0.55
	elif _state_timer <= 0.0 or dist > _attack_range + 24.0:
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
		if _attack_cooldown <= 0.0 and dist <= _attack_range + 10.0:
			_start_windup()
		else:
			_state = AIState.CHASE


func _process_evade(delta: float) -> void:
	_state_timer -= delta
	velocity = IsoMath.iso_move_velocity(_evade_dir, 145.0)
	if player_ref != null and is_instance_valid(player_ref):
		_facing = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)
	rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	if _state_timer <= 0.0:
		var dist := 999.0
		if player_ref != null and is_instance_valid(player_ref):
			dist = IsoMath.iso_distance(global_position, player_ref.global_position)
		if archetype == "stalker" and dist <= 72.0:
			_start_windup(0.24)
		elif archetype == "crossbow" and _attack_cooldown <= 0.0:
			_start_windup()
		else:
			_state = AIState.CHASE


func _start_windup(custom_dur: float = -1.0) -> void:
	_did_hit_this_swing = false
	_state = AIState.WINDUP
	_active_windup_dur = custom_dur if custom_dur > 0.0 else _windup_duration
	_state_timer = _active_windup_dur
	if sfx != null:
		sfx.play("enemy_windup", 0.07, -4.0)


func _process_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
	if player_ref != null and _state_timer > _active_windup_dur * 0.35:
		_facing = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)

	var prog := 1.0 - clampf(_state_timer / maxf(_active_windup_dur, 0.01), 0.0, 1.0)
	var anim_tag := "windup_aim" if archetype == "crossbow" else "windup_cleave"
	rig.set_pose(anim_tag, _facing, prog, 0.0, delta)

	if _state_timer <= 0.0:
		_state = AIState.ATTACK_ACTIVE
		_state_timer = 0.16
		_did_hit_this_swing = false
		if archetype == "crossbow":
			emit_signal("projectile_fired", global_position + _facing * 12.0, _facing, "crossbow_bolt", _damage, _posture_dmg)
			if sfx != null:
				sfx.play("sword_swing", 0.08, -4.0)
		elif archetype == "stalker":
			rig.play_slash("vfx_bleed", _facing, Color(0.95, 0.28, 0.32, 1.0))
			if sfx != null:
				sfx.play("sword_swing", 0.10, -2.0)
		else:
			rig.play_slash("slash_sword", _facing, Color(0.86, 0.92, 1.0, 1.0))
			if sfx != null:
				sfx.play("sword_swing", 0.08, -3.0)


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	var prog := 1.0 - clampf(_state_timer / 0.16, 0.0, 1.0)
	var lunge := 0.0 if archetype == "crossbow" else (115.0 if archetype == "stalker" else 68.0)
	velocity = IsoMath.iso_move_velocity(_facing, lunge) * (1.0 - prog * 0.6)
	rig.set_pose("attack", _facing, prog, 0.0, delta)

	if archetype != "crossbow" and not _did_hit_this_swing and player_ref != null and is_instance_valid(player_ref):
		var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
		if dist <= _attack_range + 6.0:
			var to_pl := Vector2(player_ref.global_position.x - global_position.x, (player_ref.global_position.y - global_position.y) * 2.0).normalized()
			var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
			if dist < 16.0 or fwd.dot(to_pl) >= -0.05:
				_did_hit_this_swing = true
				var res: String = str(player_ref.call("receive_enemy_attack", _damage, _posture_dmg, _facing, _status_id, _status_amt, self))
				if res == "parried":
					posture = minf(max_posture, posture + 28.0)
					_posture_decay_delay = 2.0
					if posture >= max_posture:
						_trigger_posture_break(2.6)
						return
					_state = AIState.STAGGER
					_state_timer = 0.45
					return

	if _state_timer <= 0.0:
		_state = AIState.RECOVERY
		_state_timer = 0.65 if archetype == "crossbow" else 0.46
		_attack_cooldown = _rng.randf_range(0.70, 1.25)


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

	var was_alerted := is_alerted
	is_alerted = true

	var not_disabled := (
		not atk.is_riposte
		and not atk.is_backstab
		and _state != AIState.POSTURE_BROKEN
		and _state != AIState.STUNNED
	)

	if not_disabled and _state == AIState.EVADE:
		return {"broken": false, "stun_procced": false, "evaded": true}

	if not_disabled and archetype == "stalker" and was_alerted and _def_cooldown <= 0.0 and _state != AIState.ATTACK_ACTIVE:
		_def_cooldown = 2.4
		var side := 1.0 if _rng.randf() > 0.5 else -1.0
		var perp := Vector2(-_facing.y, _facing.x) * side
		_evade_dir = (perp - _facing * 0.35).normalized()
		_state = AIState.EVADE
		_state_timer = 0.22
		rig.spawn_hit_burst(Color(0.75, 0.85, 0.95), 6)
		return {"broken": false, "stun_procced": false, "evaded": true}

	var guard_crushed := false
	if not_disabled and archetype == "footman" and was_alerted and _state != AIState.ATTACK_ACTIVE and _state != AIState.RECOVERY:
		var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
		var to_atk := Vector2(-push_dir.x, -push_dir.y * 2.0).normalized()
		var hit_from_front := fwd.dot(to_atk) >= -0.15
		if hit_from_front and (_state == AIState.GUARD or _def_cooldown <= 0.0):
			if atk.is_heavy:
				if _state == AIState.GUARD:
					guard_crushed = true
					_guard_hits = 0
					_def_cooldown = 1.5
			elif _state == AIState.GUARD or _state == AIState.CHASE or _state == AIState.STRAFE or _state == AIState.STAGGER:
				_state = AIState.GUARD
				_state_timer = 0.55
				_guard_hits += 1
				_pressure_reset_timer = 2.0

				if _guard_hits >= 3:
					_guard_hits = 0
					_def_cooldown = 1.8
					posture = minf(max_posture, posture + posture_dmg * 0.20)
					_posture_decay_delay = 2.0
					velocity = Vector2.ZERO
					rig.spawn_parry_sparks()
					if posture >= max_posture:
						_trigger_posture_break(2.6)
						return {"broken": true, "stun_procced": false, "deflected": true}
					_start_windup(0.32)
					return {"broken": false, "stun_procced": false, "deflected": true}

				return _apply_frontal_guard_block(damage, posture_dmg, stun_add, push_dir, atk, 2.0, 1.35)

	return _apply_direct_damage_and_statuses(
		damage, posture_dmg, stun_add, push_dir, atk,
		guard_crushed, 2.0, 1.35, true,
		0.44 if guard_crushed else 0.24
	)


func _die() -> void:
	_disable_corpse_physics()
	emit_signal("mob_died", self, gold_reward, global_position)
