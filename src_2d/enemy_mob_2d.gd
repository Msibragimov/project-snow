@tool
class_name EnemyMob2D
extends EnemyBase2D

signal mob_died(mob: EnemyMob2D, gold_reward: int, world_pos: Vector2)
signal mob_alerted
signal projectile_fired(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float)

enum MobAttackKind {
	NORMAL,
	SHIELD_BASH,
	RIPOSTE_CRIT,
	KICK,
	QUICK_SHOT
}

@export_enum("footman", "crossbow", "stalker") var archetype: String = "footman":
	set(value):
		if archetype == value:
			return
		archetype = value
		if is_node_ready():
			_apply_archetype_visuals_and_defaults()

var squad_director: SquadDirector2D = null
var arena_ref: Arena2D = null

var _evade_dir: Vector2 = Vector2.ZERO
var _active_windup_dur: float = 0.45
var _move_speed: float = 58.0
var _attack_range: float = 42.0
var _damage: float = 18.0
var _posture_dmg: float = 20.0
var _status_id: String = ""
var _status_amt: float = 0.0

var _mob_attack_kind: int = MobAttackKind.NORMAL
var _bash_cooldown: float = 0.0
var _kick_cooldown: float = 0.0
var _close_pressure_time: float = 0.0
var _reactive_guard_cd: float = 0.0
var _pending_quick_shot: bool = false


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
	reset_physics_interpolation()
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
			_windup_duration = 0.62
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
			_windup_duration = 0.46
			_status_id = "bleed"
			_status_amt = 42.0
			rig.setup("enemy_stalker", true, "stalker_dagger", "")
		_:
			max_hp = 85.0
			max_posture = 85.0
			gold_reward = 25
			_move_speed = 62.0
			_attack_range = 42.0
			_damage = 18.0
			_posture_dmg = 22.0
			_windup_duration = 0.48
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
	_mob_attack_kind = MobAttackKind.NORMAL
	_bash_cooldown = 0.0
	_kick_cooldown = 0.0
	_close_pressure_time = 0.0
	_reactive_guard_cd = 0.0
	_pending_quick_shot = false
	_release_squad_token()
	set_physics_process(true)
	_reset_common_state(target_pos, Vector2(-0.5, 0.5).normalized())


func _release_squad_token() -> void:
	if squad_director != null:
		squad_director.release_attack_token(self)


func _request_squad_token(priority: float = 1.0, hold_dur: float = 1.05, is_ranged: bool = false) -> bool:
	if squad_director == null:
		return true
	return squad_director.request_attack_token(self, priority, hold_dur, is_ranged)


func _get_flank_dir() -> float:
	if squad_director != null and player_ref != null and is_instance_valid(player_ref):
		return squad_director.get_flank_direction(self, player_ref.global_position)
	return 1.0 if _rng.randf() > 0.5 else -1.0


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _state == AIState.DEAD:
		velocity = Vector2.ZERO
		_release_squad_token()
		if rig != null:
			rig.set_pose("death", _facing, 1.0, 0.0, delta)
		return

	_tick_common_timers(delta)
	if _bash_cooldown > 0.0:
		_bash_cooldown = maxf(0.0, _bash_cooldown - delta)
	if _kick_cooldown > 0.0:
		_kick_cooldown = maxf(0.0, _kick_cooldown - delta)
	if _reactive_guard_cd > 0.0:
		_reactive_guard_cd = maxf(0.0, _reactive_guard_cd - delta)

	if archetype == "crossbow":
		var pressing := false
		if is_alerted and player_ref != null and is_instance_valid(player_ref) and int(player_ref.get("_state")) != Player2D.State.DEAD:
			var d_press := IsoMath.iso_distance(global_position, player_ref.global_position)
			if d_press < 52.0:
				pressing = true
		if pressing:
			_close_pressure_time += delta
		else:
			_close_pressure_time = maxf(0.0, _close_pressure_time - 1.4 * delta)

	if _process_disabled_states(delta):
		_release_squad_token()
	else:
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

	velocity *= status_speed_mult()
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
	if blind_timer > 0.0:
		return false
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


func _should_footman_reactive_guard(dist: float) -> bool:
	if archetype != "footman" or _reactive_guard_cd > 0.0 or _def_cooldown > 0.0:
		return false
	if dist > 68.0 or player_ref == null or not is_instance_valid(player_ref):
		return false
	if not bool(player_ref.call("is_winding_up_attack")):
		return false
	var to_pl := Vector2(player_ref.global_position.x - global_position.x, (player_ref.global_position.y - global_position.y) * 2.0).normalized()
	var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
	return fwd.dot(to_pl) >= 0.0


func _should_footman_shield_bash(dist: float, from_guard: bool) -> bool:
	if archetype != "footman" or _bash_cooldown > 0.0 or dist > 52.0:
		return false
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	if bool(player_ref.call("is_parry_stunned")):
		return false
	var pl_blocking := bool(player_ref.get("is_blocking"))
	var pl_using_item := bool(player_ref.call("is_using_item"))
	if pl_blocking or pl_using_item or dist < 34.0:
		return true
	return from_guard and _rng.randf() < 0.35


func _has_space_behind(dist_check: float = 36.0) -> bool:
	var back_dir := -_facing
	if back_dir.length_squared() < 0.0001:
		back_dir = Vector2(0.0, 1.0)
	var target_pos := global_position + IsoMath.iso_move_velocity(back_dir, dist_check)
	var space := get_world_2d().direct_space_state
	if space != null:
		var ray := PhysicsRayQueryParameters2D.create(global_position, target_pos, 1)
		ray.collide_with_bodies = true
		ray.collide_with_areas = false
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			return false
	if arena_ref != null and arena_ref.has_method("is_walkable_world"):
		return arena_ref.is_walkable_world(target_pos)
	return true


func _try_start_footman_attack(dist: float, from_guard: bool = false) -> bool:
	if _should_footman_shield_bash(dist, from_guard):
		_bash_cooldown = 4.0
		_request_squad_token(2.0, 0.90, false)
		_start_windup(0.50, MobAttackKind.SHIELD_BASH)
		return true
	if _attack_cooldown > 0.0 or dist > _attack_range + 10.0:
		return false
	if not _request_squad_token(1.0, 0.95, false):
		return false
	_start_windup(-1.0, MobAttackKind.NORMAL)
	return true


func _process_chase(delta: float) -> void:
	if player_ref == null or not is_instance_valid(player_ref) or int(player_ref.get("_state")) == Player2D.State.DEAD:
		is_alerted = false
		_release_squad_token()
		_state = AIState.IDLE_PATROL
		return

	var to_pl := player_ref.global_position - global_position
	var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
	_facing = IsoMath.iso_dir_normalized(to_pl)

	if dist > 260.0:
		is_alerted = false
		_release_squad_token()
		_state = AIState.IDLE_PATROL
		return

	if _should_footman_reactive_guard(dist):
		_reactive_guard_cd = 0.40
		_state = AIState.GUARD
		_state_timer = 0.62
		return

	if archetype == "crossbow":
		if dist < 60.0:
			var want_kick := (
				_kick_cooldown <= 0.0
				and dist < 48.0
				and (_close_pressure_time >= 0.70 or _def_cooldown > 0.0 or not _has_space_behind(36.0))
			)
			if want_kick:
				_kick_cooldown = 3.2
				_close_pressure_time = 0.0
				_pending_quick_shot = true
				_request_squad_token(2.0, 0.90, false)
				_start_windup(0.45, MobAttackKind.KICK)
				return
			if _def_cooldown <= 0.0 and _has_space_behind(36.0):
				_def_cooldown = 2.4
				_evade_dir = -_facing
				_state = AIState.EVADE
				_state_timer = 0.24
				_attack_cooldown = minf(_attack_cooldown, 0.15)
				return
		if dist < 72.0:
			velocity = IsoMath.iso_move_velocity(-_facing, _move_speed * 0.85)
			rig.set_pose("walk", _facing, -1.0, 0.0, delta)
			if _attack_cooldown <= 0.0 and _request_squad_token(1.0, 0.70, true):
				_start_windup(-1.0, MobAttackKind.NORMAL)
			return

	if dist > _attack_range:
		velocity = IsoMath.iso_move_velocity(_facing, _move_speed)
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
		return

	if archetype == "footman":
		if _try_start_footman_attack(dist, false):
			return
	elif archetype == "crossbow":
		if _attack_cooldown <= 0.0 and _request_squad_token(1.0, 0.70, true):
			_start_windup(-1.0, MobAttackKind.NORMAL)
			return
	elif _attack_cooldown <= 0.0 and _request_squad_token(1.0, 0.90, false):
		_start_windup(-1.0, MobAttackKind.NORMAL)
		return

	_state = AIState.STRAFE
	_state_timer = _rng.randf_range(0.45, 0.80)
	_strafe_dir = _get_flank_dir()


func _process_strafe(delta: float) -> void:
	if player_ref == null or not is_instance_valid(player_ref):
		_release_squad_token()
		_state = AIState.IDLE_PATROL
		return
	_state_timer -= delta
	var to_pl := player_ref.global_position - global_position
	var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
	_facing = IsoMath.iso_dir_normalized(to_pl)

	if _should_footman_reactive_guard(dist):
		_reactive_guard_cd = 0.40
		_state = AIState.GUARD
		_state_timer = 0.62
		return

	var perp := Vector2(-_facing.y, _facing.x) * _strafe_dir
	velocity = IsoMath.iso_move_velocity(perp, 34.0)
	rig.set_pose("walk", _facing, -1.0, 0.0, delta)

	if archetype == "footman":
		if _try_start_footman_attack(dist, false):
			return
		if _def_cooldown <= 0.0 and dist <= _attack_range + 18.0 and _rng.randf() < 0.015:
			_state = AIState.GUARD
			_state_timer = 0.55
			return
	elif archetype == "crossbow":
		if _attack_cooldown <= 0.0 and dist <= _attack_range + 10.0 and _request_squad_token(1.0, 0.70, true):
			_start_windup(-1.0, MobAttackKind.NORMAL)
			return
	else:
		if _attack_cooldown <= 0.0 and dist <= _attack_range + 10.0 and _request_squad_token(1.0, 0.90, false):
			_start_windup(-1.0, MobAttackKind.NORMAL)
			return

	if _state_timer <= 0.0 or dist > _attack_range + 24.0:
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
		if archetype == "footman":
			if _try_start_footman_attack(dist, true):
				return
		elif _attack_cooldown <= 0.0 and dist <= _attack_range + 10.0 and _request_squad_token(1.0, 0.90, false):
			_start_windup(-1.0, MobAttackKind.NORMAL)
			return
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
			_request_squad_token(2.0, 0.60, false)
			_start_windup(0.38, MobAttackKind.NORMAL)
		elif archetype == "crossbow" and _attack_cooldown <= 0.0:
			_request_squad_token(2.0, 0.60, true)
			_start_windup(-1.0, MobAttackKind.NORMAL)
		else:
			_state = AIState.CHASE


func _start_windup(custom_dur: float = -1.0, kind: int = MobAttackKind.NORMAL) -> void:
	_did_hit_this_swing = false
	_mob_attack_kind = kind
	_state = AIState.WINDUP
	_active_windup_dur = custom_dur if custom_dur > 0.0 else _windup_duration
	_state_timer = _active_windup_dur
	var perilous := kind == MobAttackKind.SHIELD_BASH or kind == MobAttackKind.KICK
	if rig != null and perilous:
		rig.spawn_perilous_warning(_active_windup_dur)
	if sfx != null:
		# У каждого архетипа свой узнаваемый звук замаха: игрок учится реагировать на слух.
		if perilous:
			sfx.play("perilous_tell", 0.02, -2.0)
		else:
			sfx.play(_windup_sfx_name(), 0.05, -3.0)


func _windup_sfx_name() -> String:
	match archetype:
		"crossbow":
			return "windup_crossbow"
		"stalker":
			return "windup_stalker"
		_:
			return "windup_footman"


func _process_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
	if player_ref != null and is_instance_valid(player_ref) and _state_timer > _active_windup_dur * 0.35:
		_facing = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)

	var prog := 1.0 - clampf(_state_timer / maxf(_active_windup_dur, 0.01), 0.0, 1.0)
	match _mob_attack_kind:
		MobAttackKind.SHIELD_BASH:
			rig.set_pose("block", _facing, -1.0, -34.0 * prog, delta)
		MobAttackKind.KICK:
			rig.set_pose("windup_cleave", _facing, prog * 0.85, -18.0 * prog, delta)
		MobAttackKind.QUICK_SHOT:
			rig.set_pose("windup_aim", _facing, prog, 0.0, delta)
		_:
			var anim_tag := "windup_aim" if archetype == "crossbow" else "windup_cleave"
			rig.set_pose(anim_tag, _facing, prog, 0.0, delta)

	if _state_timer <= 0.0:
		_state = AIState.ATTACK_ACTIVE
		_state_timer = 0.16
		_did_hit_this_swing = false
		if _mob_attack_kind == MobAttackKind.QUICK_SHOT or (_mob_attack_kind == MobAttackKind.NORMAL and archetype == "crossbow"):
			emit_signal("projectile_fired", global_position + _facing * 12.0, _facing, "crossbow_bolt", _damage, _posture_dmg)
			if sfx != null:
				sfx.play("bolt_release", 0.06, -3.0)
		elif _mob_attack_kind == MobAttackKind.SHIELD_BASH:
			rig.spawn_shockwave_ring(Color(1.0, 0.78, 0.30), 32.0, 0.22)
			if sfx != null:
				sfx.play("block_thud", 0.06, -1.0)
		elif _mob_attack_kind == MobAttackKind.KICK:
			rig.spawn_hit_burst(Color(0.95, 0.82, 0.48), 8)
			if sfx != null:
				sfx.play("swing_kick", 0.08, -3.0)
		elif _mob_attack_kind == MobAttackKind.RIPOSTE_CRIT:
			rig.play_slash("slash_sword", _facing, Color(1.0, 0.38, 0.22, 1.0))
			if sfx != null:
				sfx.play("heavy_swing", 0.06, -1.0)
		elif archetype == "stalker":
			rig.play_slash("vfx_bleed", _facing, Color(0.95, 0.28, 0.32, 1.0))
			if sfx != null:
				sfx.play("swing_dagger", 0.08, -2.0)
		else:
			rig.play_slash("slash_sword", _facing, Color(0.86, 0.92, 1.0, 1.0))
			if sfx != null:
				sfx.play("sword_swing", 0.08, -3.0)


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	var prog := 1.0 - clampf(_state_timer / 0.16, 0.0, 1.0)
	var lunge := 0.0
	match _mob_attack_kind:
		MobAttackKind.SHIELD_BASH:
			lunge = 110.0
		MobAttackKind.RIPOSTE_CRIT:
			lunge = 95.0
		MobAttackKind.KICK:
			lunge = 95.0
		MobAttackKind.QUICK_SHOT:
			lunge = 0.0
		_:
			lunge = 0.0 if archetype == "crossbow" else (115.0 if archetype == "stalker" else 68.0)

	velocity = IsoMath.iso_move_velocity(_facing, lunge) * (1.0 - prog * 0.6)
	if _mob_attack_kind == MobAttackKind.SHIELD_BASH:
		rig.set_pose("block", _facing, -1.0, 18.0, delta)
	else:
		rig.set_pose("attack", _facing, prog, 0.0, delta)

	var is_melee_swing := (_mob_attack_kind != MobAttackKind.QUICK_SHOT) and (archetype != "crossbow" or _mob_attack_kind == MobAttackKind.KICK)
	if is_melee_swing and not _did_hit_this_swing and player_ref != null and is_instance_valid(player_ref):
		var reach := _attack_range + 6.0
		var atk_dmg := _damage
		var atk_pos := _posture_dmg
		var atk_status := _status_id
		var atk_status_amt := _status_amt
		var atk_flags: Dictionary = {}

		match _mob_attack_kind:
			MobAttackKind.SHIELD_BASH:
				reach = 44.0
				atk_dmg = 12.0
				atk_pos = 28.0
				atk_status = ""
				atk_status_amt = 0.0
				atk_flags = {
					"custom_stun_dur": 0.60,
					"knockback_speed": 130.0,
					"focus_loss_override": 28.0,
					"guard_break_push": true,
				}
			MobAttackKind.RIPOSTE_CRIT:
				reach = 52.0
				atk_dmg = 40.0
				atk_pos = 32.0
				atk_status = ""
				atk_status_amt = 0.0
				atk_flags = {
					"is_crit": true,
					"knockback_speed": 115.0,
				}
			MobAttackKind.KICK:
				reach = 42.0
				atk_dmg = 8.0
				atk_pos = 16.0
				atk_status = ""
				atk_status_amt = 0.0
				atk_flags = {
					"custom_stun_dur": 0.45,
					"knockback_speed": 155.0,
					"guard_break_push": true,
				}

		var dist := IsoMath.iso_distance(global_position, player_ref.global_position)
		if dist <= reach:
			var to_pl := Vector2(player_ref.global_position.x - global_position.x, (player_ref.global_position.y - global_position.y) * 2.0).normalized()
			var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
			if dist < 16.0 or fwd.dot(to_pl) >= -0.05:
				_did_hit_this_swing = true
				var res: String = str(player_ref.call("receive_enemy_attack", atk_dmg, atk_pos, _facing, atk_status, atk_status_amt, self, atk_flags))
				if res == "parried":
					var parry_pos := 28.0
					var parry_stag := 0.45
					if _mob_attack_kind == MobAttackKind.SHIELD_BASH:
						parry_pos = 32.0
						parry_stag = 0.50
					elif _mob_attack_kind == MobAttackKind.KICK:
						_pending_quick_shot = false
						parry_pos = 30.0
						parry_stag = 0.55
					posture = minf(max_posture, posture + parry_pos * waver_posture_mult())
					_posture_decay_delay = 2.0
					_release_squad_token()
					if posture >= max_posture:
						_trigger_posture_break(2.6)
						return
					_state = AIState.STAGGER
					_state_timer = parry_stag
					return

	if _state_timer <= 0.0:
		if _mob_attack_kind == MobAttackKind.KICK and _pending_quick_shot:
			_pending_quick_shot = false
			if player_ref != null and is_instance_valid(player_ref):
				_facing = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)
			_request_squad_token(2.0, 0.60, true)
			_start_windup(0.44, MobAttackKind.QUICK_SHOT)
			return

		_release_squad_token()
		_state = AIState.RECOVERY
		match archetype:
			"crossbow":
				_state_timer = 0.48
				_attack_cooldown = _rng.randf_range(0.55, 0.90)
			"footman":
				_state_timer = 0.34
				_attack_cooldown = _rng.randf_range(0.48, 0.85)
			_:
				_state_timer = 0.46
				_attack_cooldown = _rng.randf_range(0.70, 1.25)
		_mob_attack_kind = MobAttackKind.NORMAL


func _process_recovery(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 9.0 * delta)
	var rec_dur := 0.48 if archetype == "crossbow" else (0.34 if archetype == "footman" else 0.46)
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

	var not_disabled := (
		not atk.is_riposte
		and not atk.is_backstab
		and _state != AIState.POSTURE_BROKEN
		and _state != AIState.STUNNED
	)

	if not_disabled and _state == AIState.EVADE:
		return {"broken": false, "stun_procced": false, "evaded": true}

	if not_disabled and archetype == "stalker" and was_alerted and _def_cooldown <= 0.0 and _state != AIState.ATTACK_ACTIVE and not is_wavering():
		_def_cooldown = 2.4
		var side := 1.0 if _rng.randf() > 0.5 else -1.0
		var perp := Vector2(-_facing.y, _facing.x) * side
		_evade_dir = (perp - _facing * 0.35).normalized()
		_state = AIState.EVADE
		_state_timer = 0.22
		rig.spawn_hit_burst(Color(0.75, 0.85, 0.95), 6)
		return {"broken": false, "stun_procced": false, "evaded": true}

	# Колебание снимает гиперброню.
	var in_hyperarmor := (archetype == "footman") and (_state == AIState.WINDUP or _state == AIState.ATTACK_ACTIVE) and not is_wavering()
	var guard_crushed := false
	if not_disabled and archetype == "footman" and was_alerted and not in_hyperarmor and not is_wavering() and _state != AIState.RECOVERY:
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
				_state_timer = 0.58
				_guard_hits += 1
				_pressure_reset_timer = 2.2

				if _guard_hits == 2 and rig != null:
					rig.spawn_parry_sparks()

				if _guard_hits >= 3:
					_guard_hits = 0
					_def_cooldown = 1.4
					posture = minf(max_posture, posture + posture_dmg * 0.10)
					_posture_decay_delay = 2.0
					velocity = Vector2.ZERO
					if rig != null:
						rig.spawn_parry_sparks()
						rig.spawn_shockwave_ring(Color(1.0, 0.48, 0.24), 38.0, 0.25)
					if posture >= max_posture:
						_release_squad_token()
						_trigger_posture_break(2.6)
						return {"broken": true, "stun_procced": false, "deflected": true}
					_request_squad_token(2.0, 1.0, false)
					_start_windup(0.45, MobAttackKind.RIPOSTE_CRIT)
					return {"broken": false, "stun_procced": false, "parried_player": true, "stun_dur": 1.05}

				return _apply_frontal_guard_block(damage, posture_dmg, stun_add, push_dir, atk, 2.0, 1.35, 0.22)

	var allow_stag := true
	if archetype == "footman":
		allow_stag = guard_crushed or is_wavering() or (atk.is_heavy and not in_hyperarmor)
	return _apply_direct_damage_and_statuses(
		damage, posture_dmg, stun_add, push_dir, atk,
		guard_crushed, 2.0, 1.35, allow_stag,
		0.44 if guard_crushed else 0.24
	)


func _die() -> void:
	_pending_quick_shot = false
	_release_squad_token()
	_disable_corpse_physics()
	emit_signal("mob_died", self, gold_reward, global_position)
