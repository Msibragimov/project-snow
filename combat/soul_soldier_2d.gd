class_name SoulSoldier2D
extends CharacterBody2D
## Призванный страж Посоха Маленькой Души: бело-синий пехотинец, поднимается из земли,
## ходит рядом с игроком (чуть быстрее героя) и защищает его, а при фокусе (Caps Lock / Lock-On)
## переключается на атаку выбранной цели. Враги агрятся на него и могут убить.

signal soldier_died(soldier: SoulSoldier2D)

enum State { EMERGING, FOLLOW, CHASE, WINDUP, ATTACK_ACTIVE, RECOVERY, STAGGER }

# Быстрый реестр живых стражей: враги, снаряды и HUD читают его без ежекадровых аллокаций get_nodes_in_group().
static var active_summons: Array[SoulSoldier2D] = []


static func get_active_summons() -> Array[SoulSoldier2D]:
	if active_summons.is_empty():
		return active_summons
	var i := active_summons.size() - 1
	while i >= 0:
		var s := active_summons[i]
		if s == null or not is_instance_valid(s) or s.is_queued_for_deletion() or s._dead:
			active_summons.remove_at(i)
		i -= 1
	return active_summons

const SOUL_TINT := Color(0.76, 0.92, 1.38, 0.92)
const PLACEHOLDER_TINT := Color(0.74, 0.90, 1.0, 1.0)
const EMERGE_DURATION := 0.55
# Игрок: WALK_SPEED = 82, SPRINT_SPEED = 130 → стражи двигаются чуть быстрее самого игрока.
const FOLLOW_SPEED := 142.0
const COMBAT_SPEED := 138.0
const GUARD_ENGAGE_RADIUS := 155.0
const GUARD_LEASH_RADIUS := 220.0
const TELEPORT_DIST := 340.0
const ATTACK_RANGE := 40.0
const WINDUP_DURATION := 0.34
const ACTIVE_DURATION := 0.14
const RECOVERY_DURATION := 0.28

@export var max_hp: float = 50.0
@export var damage: float = 12.0
@export var posture_damage: float = 14.0

var hp: float = 50.0
var player_ref: Player2D = null
var arena_ref: Arena2D = null
var slot_index: int = 0

@onready var rig: SpriteRig2D = $Rig

var _facing: Vector2 = Vector2(1.0, 0.5).normalized()
var _state: int = State.EMERGING
var _state_timer: float = EMERGE_DURATION
var _attack_cooldown: float = 0.25
var _hurt_invuln: float = 0.0
var _did_hit_this_swing: bool = false
var _dead: bool = false
# Храним цель как Variant, чтобы удалённый из сцены враг не вызывал ошибку типа Node2D.
var _target: Variant = null
var _rise_fx: Node2D = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	hp = max_hp
	_dead = false
	add_to_group("player_summon")
	if not active_summons.has(self):
		active_summons.append(self)
	_build_rise_fx()
	apply_soul_visuals()
	start_emerge()


func _exit_tree() -> void:
	active_summons.erase(self)


func _build_rise_fx() -> void:
	_rise_fx = Node2D.new()
	_rise_fx.name = "RiseFx"
	_rise_fx.z_index = -1
	_rise_fx.draw.connect(_draw_rise_fx)
	add_child(PixelGroup2D.wrap(_rise_fx, true))


func start_emerge() -> void:
	_state = State.EMERGING
	_state_timer = EMERGE_DURATION
	velocity = Vector2.ZERO
	if player_ref != null and is_instance_valid(player_ref):
		_facing = player_ref._facing
	_update_emerge_transform(0.0)
	if _has_valid_rig():
		rig.set_pose("idle", _facing, -1.0, 0.0, 0.0)
	_spawn_emerge_vfx()
	SfxSynth.play_sound("bonfire_rest", 0.12, -7.0)
	if _rise_fx != null and is_instance_valid(_rise_fx):
		_rise_fx.visible = true
		_rise_fx.queue_redraw()


func _spawn_emerge_vfx() -> void:
	var ring := ShockwaveRing2D.new()
	ring.ring_color = Color(0.72, 0.90, 1.0)
	ring.max_radius = 34.0
	ring.duration = 0.38
	ring.position = Vector2(0.0, -4.0)
	ring.z_index = 5
	add_child(PixelGroup2D.wrap(ring))

	var burst := PixelBurst2D.new()
	burst.position = Vector2(0.0, -6.0)
	burst.amount = 16
	burst.lifetime = 0.36
	burst.direction = Vector2(0.0, -1.0)
	burst.spread = 70.0
	burst.initial_velocity_min = 34.0
	burst.initial_velocity_max = 72.0
	burst.gravity = Vector2(0.0, 90.0)
	burst.scale_amount_min = 1.5
	burst.scale_amount_max = 2.5
	burst.color = Color(0.80, 0.94, 1.0)
	add_child(burst)


func _has_valid_rig() -> bool:
	return rig != null and is_instance_valid(rig)


func apply_soul_visuals() -> void:
	if not _has_valid_rig():
		return
	if rig is PlaceholderRig2D:
		(rig as PlaceholderRig2D).is_ally_body = true
		rig.set_class_tint(PLACEHOLDER_TINT)
		rig.modulate = Color(1.0, 1.0, 1.0, 0.95)
	else:
		rig.weapon_tint = SOUL_TINT
		rig.set_class_tint(SOUL_TINT)
		rig.modulate = Color(0.88, 0.96, 1.18, 0.92)
	if _state == State.EMERGING:
		_update_emerge_transform(clampf(1.0 - (_state_timer / EMERGE_DURATION), 0.0, 1.0))
	else:
		rig.scale = Vector2.ONE
		rig.position = Vector2.ZERO


func command_focus_target(new_target: Variant) -> void:
	if _dead or is_queued_for_deletion():
		return
	if _state == State.EMERGING:
		_target = new_target
		return
	_target = new_target
	if _is_enemy_alive(new_target):
		if _state == State.FOLLOW:
			_state = State.CHASE
		if _has_valid_rig():
			rig.spawn_shockwave_ring(Color(0.70, 0.90, 1.0), 22.0, 0.22)
	elif _state == State.CHASE:
		_state = State.FOLLOW


func is_dead() -> bool:
	return _dead or hp <= 0.0


func is_emerging() -> bool:
	return _state == State.EMERGING


func is_winding_up_attack() -> bool:
	return not _dead and _state == State.WINDUP


## Лечит стража на долю от max_hp (Волна Душ / Жатва Душ). Возвращает восстановленное ОЗ.
func heal_pct(pct: float) -> float:
	if _dead or is_queued_for_deletion() or pct <= 0.0:
		return 0.0
	var before := hp
	hp = minf(max_hp, hp + max_hp * pct)
	var gained := hp - before
	if gained > 0.1 and _has_valid_rig():
		rig.spawn_shockwave_ring(Color(0.58, 0.88, 1.0), 26.0, 0.24)
	return gained


## Тихое снятие стража (отдых у Костра, смена класса, рестарт, смерть игрока) без тоста гибели.
func dismiss_silently() -> void:
	if _dead:
		return
	_dead = true
	hp = 0.0
	_target = null
	visible = false
	set_physics_process(false)
	set_process(false)
	if is_in_group("player_summon"):
		remove_from_group("player_summon")
	active_summons.erase(self)
	_clear_enemy_aggro_refs()
	queue_free()


## Входящий удар от врага или вражеского снаряда (единый интерфейс с Player2D).
func receive_enemy_attack(
	amount: float,
	_posture_dmg: float,
	knock_dir: Vector2,
	_status_id: String = "",
	_status_amt: float = 0.0,
	attacker: Node2D = null,
	attack_flags: Dictionary = {}
) -> String:
	if _dead or hp <= 0.0 or is_queued_for_deletion():
		return "dead"
	if _state == State.EMERGING or _hurt_invuln > 0.0:
		return "dodged"
	_hurt_invuln = 0.22

	var perilous := bool(attack_flags.get("perilous", false))
	var blocked := not perilous and _state != State.WINDUP and _state != State.ATTACK_ACTIVE and _state != State.STAGGER and _rng.randf() < 0.30
	if blocked:
		hp = maxf(0.0, hp - amount * 0.30)
		if _has_valid_rig():
			rig.spawn_guard_sparks()
		SfxSynth.play_sound("block_thud", 0.08, -6.0)
		velocity = IsoMath.screen_dir_to_iso_velocity(knock_dir, 45.0)
		if hp <= 0.0:
			_dissolve()
			return "killed"
		return "blocked"

	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		_dissolve()
		return "killed"

	if _has_valid_rig():
		rig.trigger_hit_flash(0.14)
		rig.spawn_hit_burst(Color(0.72, 0.90, 1.0), 10)
	SfxSynth.play_sound("hit_flesh", 0.10, -7.0)
	var push_dir := knock_dir
	if push_dir.length_squared() < 0.001 and attacker != null and is_instance_valid(attacker):
		push_dir = IsoMath.iso_dir_normalized(global_position - attacker.global_position)
	velocity = IsoMath.screen_dir_to_iso_velocity(push_dir, float(attack_flags.get("knockback_speed", 85.0)))
	# При сильном ударе (пробой/крит) страж ненадолго шатается; иначе в ответ переагривается на обидчика.
	if perilous or bool(attack_flags.get("is_crit", false)):
		_state = State.STAGGER
		_state_timer = float(attack_flags.get("custom_stun_dur", 0.38))
	elif _get_focus_target() == null and _is_enemy_alive(attacker):
		_target = attacker
		if _state == State.FOLLOW:
			_state = State.CHASE
	return "hit"


func _physics_process(delta: float) -> void:
	if _dead or is_queued_for_deletion():
		return
	if player_ref == null or not is_instance_valid(player_ref) or player_ref._state == Player2D.State.DEAD:
		dismiss_silently()
		return

	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_hurt_invuln = maxf(0.0, _hurt_invuln - delta)

	if _state == State.EMERGING:
		_process_emerging(delta)
		return

	if hp <= 0.0:
		_dissolve()
		return

	# Если игрок сильно ушёл (телепорт между площадками) — перепрыгиваем к нему в проходимую точку.
	if IsoMath.iso_distance(global_position, player_ref.global_position) > TELEPORT_DIST and _get_focus_target() == null:
		global_position = _safe_teleport_pos()
		velocity = Vector2.ZERO
		reset_physics_interpolation()
		if _has_valid_rig():
			rig.spawn_hit_burst(Color(0.74, 0.92, 1.0), 10)

	match _state:
		State.FOLLOW:
			_process_follow(delta)
		State.CHASE:
			_process_chase(delta)
		State.WINDUP:
			_process_windup(delta)
		State.ATTACK_ACTIVE:
			_process_attack_active(delta)
		State.RECOVERY:
			_process_recovery(delta)
		State.STAGGER:
			_process_stagger(delta)

	if _dead:
		return

	_apply_ally_separation(delta)
	move_and_slide()


func _process_emerging(delta: float) -> void:
	_state_timer -= delta
	var t := clampf(1.0 - (_state_timer / EMERGE_DURATION), 0.0, 1.0)
	_update_emerge_transform(t)
	if _has_valid_rig():
		rig.set_pose("idle", _facing, -1.0, 0.0, delta)
	if _rise_fx != null and is_instance_valid(_rise_fx):
		_rise_fx.queue_redraw()
	if _state_timer <= 0.0:
		_update_emerge_transform(1.0)
		if _rise_fx != null and is_instance_valid(_rise_fx):
			# Удаляем узел, чтобы родительская обёртка PixelGroup2D (CanvasGroup) тоже освободилась.
			_rise_fx.queue_free()
		_rise_fx = null
		_state = State.FOLLOW


func _update_emerge_transform(t: float) -> void:
	if not _has_valid_rig():
		return
	var ease_t := 1.0 - pow(1.0 - t, 2.0)
	rig.scale = Vector2(lerpf(0.68, 1.0, ease_t), lerpf(0.06, 1.0, ease_t))
	rig.position = Vector2(0.0, lerpf(10.0, 0.0, ease_t))
	rig.modulate.a = lerpf(0.18, 0.92, clampf(t * 1.5, 0.0, 1.0))


func _draw_rise_fx() -> void:
	if _state != State.EMERGING or _dead:
		return
	var t := clampf(1.0 - (_state_timer / EMERGE_DURATION), 0.0, 1.0)
	var fade := 1.0 - clampf((t - 0.65) / 0.35, 0.0, 1.0)
	var radius := lerpf(4.0, 15.0, clampf(t * 2.2, 0.0, 1.0))
	var pts := PackedVector2Array()
	for i in 20:
		var ang := TAU * float(i) / 20.0
		pts.append(Vector2(cos(ang) * radius, sin(ang) * radius * 0.5))
	_rise_fx.draw_colored_polygon(pts, Color(0.08, 0.14, 0.28, 0.80 * fade))
	pts.append(pts[0])
	_rise_fx.draw_polyline(pts, Color(0.76, 0.92, 1.0, 0.95 * fade), 2.0)


func _is_enemy_alive(e: Variant) -> bool:
	if e == null or not is_instance_valid(e) or not (e is Node2D):
		return false
	var node := e as Node2D
	if not node.is_inside_tree() or node.is_queued_for_deletion():
		return false
	if node.has_method("is_dead") and bool(node.call("is_dead")):
		return false
	return true


func _valid_target() -> Node2D:
	if _is_enemy_alive(_target):
		return _target as Node2D
	_target = null
	return null


func _get_focus_target() -> Node2D:
	if player_ref == null or not is_instance_valid(player_ref):
		return null
	var locked: Variant = player_ref.lock_on_target
	if _is_enemy_alive(locked):
		return locked as Node2D
	return null


func _pick_target() -> Node2D:
	var focus := _get_focus_target()
	if focus != null:
		return focus
	if not is_inside_tree():
		return null
	# Режим охраны: защищаем игрока от врагов поблизости (манекен трогаем только по фокусу).
	var best: Node2D = null
	var best_dist := INF
	for e in get_tree().get_nodes_in_group("enemy"):
		if not _is_enemy_alive(e):
			continue
		var enemy := e as Node2D
		if enemy.process_mode == Node.PROCESS_MODE_DISABLED or enemy.name.begins_with("Dummy"):
			continue
		var d_player := IsoMath.iso_distance(player_ref.global_position, enemy.global_position)
		var engage_r := 360.0 if enemy.is_in_group("shadow") else GUARD_ENGAGE_RADIUS
		if d_player < engage_r and d_player < best_dist:
			best_dist = d_player
			best = enemy
	return best


func _desired_guard_pos() -> Vector2:
	var fwd := IsoMath.iso_dir_normalized(player_ref._facing)
	var side := IsoMath.iso_side(fwd) * (-1.0 if slot_index == 0 else 1.0)
	var offset := IsoMath.screen_dir_to_iso_velocity(side * 0.88 - fwd * 0.36, 38.0)
	return player_ref.global_position + offset


func _safe_teleport_pos() -> Vector2:
	var preferred := _desired_guard_pos()
	if arena_ref == null or not is_instance_valid(arena_ref) or arena_ref.is_walkable_world(preferred):
		return preferred
	var fwd := IsoMath.iso_dir_normalized(player_ref._facing)
	var side := IsoMath.iso_side(fwd) * (-1.0 if slot_index == 0 else 1.0)
	for d: Vector2 in [side, -side, fwd, -fwd, (fwd + side).normalized(), (fwd - side).normalized()]:
		for dist: float in [32.0, 22.0, 42.0]:
			var cand := player_ref.global_position + IsoMath.screen_dir_to_iso_velocity(d, dist)
			if arena_ref.is_walkable_world(cand):
				return cand
	return player_ref.global_position


func _process_follow(delta: float) -> void:
	var next_t := _pick_target()
	if next_t != null:
		_target = next_t
		_state = State.CHASE
		_process_chase(delta)
		return

	var goal := _desired_guard_pos()
	var dist := IsoMath.iso_distance(global_position, goal)
	if dist > 8.0:
		var dir := IsoMath.iso_dir_normalized(goal - global_position)
		_facing = dir
		var spd := FOLLOW_SPEED if dist > 22.0 else lerpf(88.0, FOLLOW_SPEED, clampf((dist - 8.0) / 14.0, 0.0, 1.0))
		velocity = velocity.lerp(IsoMath.screen_dir_to_iso_velocity(dir, spd), clampf(delta * 12.0, 0.0, 1.0))
		if _has_valid_rig():
			rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	else:
		_facing = player_ref._facing
		velocity = velocity.lerp(Vector2.ZERO, clampf(delta * 14.0, 0.0, 1.0))
		if _has_valid_rig():
			rig.set_pose("idle", _facing, -1.0, 0.0, delta)


func _process_chase(delta: float) -> void:
	var focus := _get_focus_target()
	var tgt: Node2D = null
	if focus != null:
		_target = focus
		tgt = focus
	else:
		tgt = _valid_target()
		if tgt == null:
			tgt = _pick_target()
			_target = tgt
		elif not tgt.is_in_group("shadow") and IsoMath.iso_distance(player_ref.global_position, tgt.global_position) > GUARD_LEASH_RADIUS:
			_target = null
			tgt = null

	if tgt == null:
		_state = State.FOLLOW
		return

	var to_target := tgt.global_position - global_position
	var dist := IsoMath.iso_distance(global_position, tgt.global_position)
	_facing = IsoMath.iso_dir_normalized(to_target)

	if dist <= ATTACK_RANGE and _attack_cooldown <= 0.0:
		_state = State.WINDUP
		_state_timer = WINDUP_DURATION
		_did_hit_this_swing = false
		return

	if dist > ATTACK_RANGE * 0.78:
		var flank := IsoMath.iso_side(_facing) * (-0.28 if slot_index == 0 else 0.28)
		var move_dir := (_facing + flank).normalized()
		velocity = velocity.lerp(IsoMath.screen_dir_to_iso_velocity(move_dir, COMBAT_SPEED), clampf(delta * 12.0, 0.0, 1.0))
		if _has_valid_rig():
			rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	else:
		velocity = velocity.lerp(Vector2.ZERO, clampf(delta * 12.0, 0.0, 1.0))
		if _has_valid_rig():
			rig.set_pose("idle", _facing, -1.0, 0.0, delta)


func _process_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	var tgt := _valid_target()
	if tgt != null:
		_facing = IsoMath.iso_dir_normalized(tgt.global_position - global_position)
	var prog := 1.0 - clampf(_state_timer / WINDUP_DURATION, 0.0, 1.0)
	if _has_valid_rig():
		rig.set_pose("windup_cleave", _facing, prog, 0.0, delta)
	if _state_timer <= 0.0:
		_state = State.ATTACK_ACTIVE
		_state_timer = ACTIVE_DURATION
		_did_hit_this_swing = false
		if _has_valid_rig():
			rig.play_slash("slash_sword", _facing, Color(0.74, 0.92, 1.0))
		SfxSynth.play_sound("sword_swing", 0.10, -8.0)


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	var prog := 1.0 - clampf(_state_timer / ACTIVE_DURATION, 0.0, 1.0)
	velocity = IsoMath.screen_dir_to_iso_velocity(_facing, 64.0) * (1.0 - prog * 0.6)
	if _has_valid_rig():
		rig.set_pose("attack", _facing, prog, 0.0, delta)

	var tgt := _valid_target()
	if not _did_hit_this_swing and tgt != null:
		var dist := IsoMath.iso_distance(global_position, tgt.global_position)
		if dist <= ATTACK_RANGE + 8.0:
			_did_hit_this_swing = true
			var push_dir := IsoMath.iso_dir_normalized(tgt.global_position - global_position)
			var atk := CombatTypes.AttackData.new(
				"soul_soldier_slash", damage, posture_damage, 0.035, 36.0,
				false, false, false, false, WINDUP_DURATION, ACTIVE_DURATION, RECOVERY_DURATION, 64.0
			)
			var res: Variant = tgt.call("receive_attack", damage, posture_damage, 4.0, push_dir, atk)
			if is_instance_valid(tgt) and tgt.has_method("on_hit_by_summon"):
				tgt.call("on_hit_by_summon", self)
			var r: Dictionary = res if res is Dictionary else {}
			if bool(r.get("parried_player", false)) or bool(r.get("deflected", false)):
				SfxSynth.play_sound("parry_clang", 0.08, -7.0)
				_state = State.STAGGER
				_state_timer = 0.45
				return
			elif bool(r.get("blocked", false)):
				SfxSynth.play_sound("block_thud", 0.08, -8.0)
			elif not bool(r.get("evaded", false)):
				SfxSynth.play_sound("hit_flesh", 0.10, -7.0)

	if _state_timer <= 0.0:
		_state = State.RECOVERY
		_state_timer = RECOVERY_DURATION
		_attack_cooldown = _rng.randf_range(0.55, 0.80)


func _process_recovery(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	var prog := 1.0 - clampf(_state_timer / RECOVERY_DURATION, 0.0, 1.0)
	if _has_valid_rig():
		rig.set_pose("recovery", _facing, prog, 0.0, delta)
	if _state_timer <= 0.0:
		_state = State.CHASE if _valid_target() != null else State.FOLLOW


func _process_stagger(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	if _has_valid_rig():
		rig.set_pose("stagger", _facing, 0.0, 0.0, delta)
	if _state_timer <= 0.0:
		_state = State.CHASE if _valid_target() != null else State.FOLLOW


func _apply_ally_separation(delta: float) -> void:
	for other in SoulSoldier2D.get_active_summons():
		if other == self or other.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		var other_pos := other.global_position
		var iso_dist := IsoMath.iso_distance(global_position, other_pos)
		if iso_dist < 22.0:
			var push_dir: Vector2
			if iso_dist > 0.1:
				push_dir = IsoMath.iso_dir_normalized(global_position - other_pos)
			else:
				push_dir = Vector2(-1.0 if slot_index == 0 else 1.0, 0.0)
			velocity += IsoMath.screen_dir_to_iso_velocity(push_dir, (22.0 - iso_dist) * 36.0 * delta)


func _clear_enemy_aggro_refs() -> void:
	if not is_inside_tree():
		return
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != null and is_instance_valid(e) and e.has_method("clear_aggro_if"):
			e.call("clear_aggro_if", self)


func _dissolve() -> void:
	if _dead:
		return
	_dead = true
	hp = 0.0
	_target = null
	visible = false
	set_physics_process(false)
	set_process(false)
	if is_in_group("player_summon"):
		remove_from_group("player_summon")
	active_summons.erase(self)
	_clear_enemy_aggro_refs()
	if is_inside_tree() and get_parent() != null:
		var burst := PixelBurst2D.new()
		burst.position = position + Vector2(0.0, -14.0)
		burst.amount = 18
		burst.lifetime = 0.38
		burst.direction = Vector2(0.0, -1.0)
		burst.spread = 180.0
		burst.initial_velocity_min = 30.0
		burst.initial_velocity_max = 72.0
		burst.gravity = Vector2(0.0, 40.0)
		burst.color = Color(0.74, 0.92, 1.0)
		get_parent().add_child(burst)
	SfxSynth.play_sound("posture_break", 0.10, -8.0)
	soldier_died.emit(self)
	queue_free()
