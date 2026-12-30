class_name PlayerTargeting2D
extends Node
## Выбор цели героя: захват (Lock-On), переключение мышью или движением, мягкая доводка удара.

const LOCK_RANGE: float = 260.0
const FRONTAL_ASSIST_HALF_ANGLE_DEG: float = 24.0
const MOUSE_FLICK_THRESHOLD_PX: float = 26.0
const TARGET_SWITCH_COOLDOWN_SEC: float = 0.20

## Захваченная цель или null.
var target: Node2D = null

@onready var player: Player2D = get_parent() as Player2D

var _lock_acquired_this_press: bool = false
var _lock_switched_this_hold: bool = false
var _mouse_flick_accum: Vector2 = Vector2.ZERO
var _target_switch_cd: float = 0.0


func reset() -> void:
	target = null
	_lock_acquired_this_press = false
	_lock_switched_this_hold = false
	_mouse_flick_accum = Vector2.ZERO
	_target_switch_cd = 0.0


func tick(delta: float) -> void:
	_target_switch_cd = maxf(0.0, _target_switch_cd - delta)
	_mouse_flick_accum = _mouse_flick_accum.lerp(Vector2.ZERO, clampf(delta * 14.0, 0.0, 1.0))


func has_target() -> bool:
	return target != null and is_instance_valid(target) and not bool(target.call("is_dead"))


func nearest_enemy(max_dist: float = LOCK_RANGE, exclude: Node2D = null) -> Node2D:
	var best: Node2D = null
	var best_dist := max_dist
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == exclude:
			continue
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var d := IsoMath.iso_distance(player.global_position, (e as Node2D).global_position)
			if d < best_dist:
				best_dist = d
				best = e as Node2D
	return best


func _best_initial_target(max_dist: float = LOCK_RANGE) -> Node2D:
	var best: Node2D = null
	var best_score: float = 1e9
	var fwd := Vector2(player._facing.x, player._facing.y * 2.0).normalized()
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var d := IsoMath.iso_distance(player.global_position, enemy.global_position)
			if d > max_dist:
				continue
			var to_e := Vector2(enemy.global_position.x - player.global_position.x, (enemy.global_position.y - player.global_position.y) * 2.0).normalized()
			var align_bonus := lerpf(1.35, 0.72, clampf((fwd.dot(to_e) + 1.0) * 0.5, 0.0, 1.0))
			var score := d * align_bonus
			if score < best_score:
				best_score = score
				best = enemy
	return best


func _switch_target(screen_dir: Vector2) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if screen_dir.length_squared() < 0.01:
		return false
	var dir_n := screen_dir.normalized()
	var best: Node2D = null
	var best_score: float = -1.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == target:
			continue
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var cand := e as Node2D
			if IsoMath.iso_distance(player.global_position, cand.global_position) > 280.0:
				continue
			var delta_pos := cand.global_position - target.global_position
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
		target = best
		_mouse_flick_accum = Vector2.ZERO
		player.combat_event.emit(&"target_switched", {})
		return true
	return false


func handle_mouse_motion(relative: Vector2) -> void:
	if get_tree().paused or target == null or not is_instance_valid(target) or _target_switch_cd > 0.0:
		return
	_mouse_flick_accum += relative
	if _mouse_flick_accum.length() >= MOUSE_FLICK_THRESHOLD_PX:
		var flick_dir := _mouse_flick_accum.normalized()
		_mouse_flick_accum = Vector2.ZERO
		if _switch_target(flick_dir):
			_target_switch_cd = TARGET_SWITCH_COOLDOWN_SEC


## Цель умерла — перейти к ближайшей живой.
func validate_target() -> void:
	if target == null:
		return
	if not is_instance_valid(target) or bool(target.call("is_dead")):
		var prev := target
		target = nearest_enemy(LOCK_RANGE, prev)


func handle_input() -> void:
	if Input.is_action_just_pressed("lock_on"):
		_lock_switched_this_hold = false
		if target == null:
			target = _best_initial_target(LOCK_RANGE)
			_lock_acquired_this_press = true
			if target != null:
				player.focus_command_issued.emit(target)
		else:
			_lock_acquired_this_press = false

	if Input.is_action_pressed("lock_on") and target != null and not _lock_acquired_this_press:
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
				if _switch_target(switch_dir):
					player.focus_command_issued.emit(target)
				_lock_switched_this_hold = true
				_target_switch_cd = TARGET_SWITCH_COOLDOWN_SEC

	if Input.is_action_just_released("lock_on"):
		if target != null and not _lock_acquired_this_press and not _lock_switched_this_hold:
			target = null
			player.focus_command_issued.emit(null)
		_lock_acquired_this_press = false
		_lock_switched_this_hold = false


## Фокус по Caps Lock: фиксирует цель (или переключает по направлению WASD / снимает) и командует стражам.
func trigger_focus_capslock() -> void:
	if target == null or not is_instance_valid(target) or bool(target.call("is_dead")):
		target = _best_initial_target(320.0)
		if target == null:
			target = nearest_enemy(440.0)
		if target != null:
			player.combat_event.emit(&"target_switched", {})
		player.focus_command_issued.emit(target)
		return
	var move_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if move_dir.length_squared() > 0.05 and _switch_target(move_dir):
		player.focus_command_issued.emit(target)
		return
	target = null
	player.combat_event.emit(&"target_switched", {})
	player.focus_command_issued.emit(null)


func _frontal_soft_target(base_dir: Vector2, max_dist: float, half_angle_deg: float) -> Node2D:
	var dir_w := Vector2(base_dir.x, base_dir.y * 2.0).normalized()
	if dir_w.length_squared() < 0.001:
		return null
	var min_dot := cos(deg_to_rad(half_angle_deg))
	var best: Node2D = null
	var best_score: float = 1e9
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node2D and is_instance_valid(e) and not bool(e.call("is_dead")):
			var enemy := e as Node2D
			var dist := IsoMath.iso_distance(player.global_position, enemy.global_position)
			if dist > max_dist or dist < 2.0:
				continue
			var to_e := Vector2(enemy.global_position.x - player.global_position.x, (enemy.global_position.y - player.global_position.y) * 2.0).normalized()
			var dot_val := dir_w.dot(to_e)
			if dot_val >= min_dot:
				var score := dist * lerpf(1.25, 0.75, clampf((dot_val - min_dot) / maxf(1.0 - min_dot, 0.01), 0.0, 1.0))
				if score < best_score:
					best_score = score
					best = enemy
	return best


## Куда бить: на захваченную цель, иначе по движению с лёгкой доводкой на врага впереди.
func aim_direction(assist_dist: float = 78.0) -> Vector2:
	if has_target():
		var d := target.global_position - player.global_position
		if d.length_squared() > 1.0:
			return d.normalized()
	var move_in := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var base_dir := move_in.normalized() if move_in.length_squared() > 0.01 else player._facing
	var soft_target := _frontal_soft_target(base_dir, assist_dist, FRONTAL_ASSIST_HALF_ANGLE_DEG)
	if soft_target != null:
		var d_soft := soft_target.global_position - player.global_position
		if d_soft.length_squared() > 1.0:
			return d_soft.normalized()
	return base_dir
