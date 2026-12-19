class_name SquadDirector2D
extends RefCounted

## Coordinates melee attack tokens, ranged volley stagger, and flanking sides
## across active EnemyMob2D instances so groups fight tactically without
## swinging on the exact same frame.

const MELEE_GAP_SEC: float = 0.42
const RANGED_GAP_SEC: float = 0.65

var _mobs: Array[Node2D] = []
var _active_melee_attacker: Node2D = null
var _melee_token_timer: float = 0.0
var _melee_gap_timer: float = 0.0
var _ranged_gap_timer: float = 0.0


func clear() -> void:
	_mobs.clear()
	reset()


func reset() -> void:
	_active_melee_attacker = null
	_melee_token_timer = 0.0
	_melee_gap_timer = 0.0
	_ranged_gap_timer = 0.0


func register_mob(mob: Node2D) -> void:
	if mob == null or _mobs.has(mob):
		return
	_mobs.append(mob)


func tick(delta: float) -> void:
	if _melee_gap_timer > 0.0:
		_melee_gap_timer = maxf(0.0, _melee_gap_timer - delta)
	if _ranged_gap_timer > 0.0:
		_ranged_gap_timer = maxf(0.0, _ranged_gap_timer - delta)
	if _melee_token_timer > 0.0:
		_melee_token_timer = maxf(0.0, _melee_token_timer - delta)
		if _melee_token_timer <= 0.0:
			_active_melee_attacker = null

	if _active_melee_attacker != null:
		if not is_instance_valid(_active_melee_attacker) or bool(_active_melee_attacker.call("is_dead")):
			_active_melee_attacker = null
			_melee_token_timer = 0.0


func request_attack_token(mob: Node2D, priority: float = 1.0, hold_dur: float = 1.05, is_ranged: bool = false) -> bool:
	if mob == null or not is_instance_valid(mob) or bool(mob.call("is_dead")):
		return false

	# High-priority reactive counters (enemy parry riposte, evade counter, kick+quickshot, reactive shield bash)
	# always fire immediately without waiting for proactive squad spacing.
	if priority >= 2.0:
		if not is_ranged:
			_active_melee_attacker = mob
			_melee_token_timer = maxf(_melee_token_timer, hold_dur)
		else:
			_ranged_gap_timer = maxf(_ranged_gap_timer, RANGED_GAP_SEC * 0.5)
		return true

	if is_ranged:
		if _ranged_gap_timer > 0.0:
			return false
		_ranged_gap_timer = RANGED_GAP_SEC
		return true

	if _active_melee_attacker != null and _active_melee_attacker != mob:
		if is_instance_valid(_active_melee_attacker) and not bool(_active_melee_attacker.call("is_dead")):
			return false
		_active_melee_attacker = null

	if _active_melee_attacker == null and _melee_gap_timer > 0.0:
		return false

	_active_melee_attacker = mob
	_melee_token_timer = hold_dur
	return true


func release_attack_token(mob: Node2D) -> void:
	if mob == null:
		return
	if _active_melee_attacker == mob:
		_active_melee_attacker = null
		_melee_token_timer = 0.0
		_melee_gap_timer = MELEE_GAP_SEC


func has_other_melee_engaging(mob: Node2D) -> bool:
	return (
		_active_melee_attacker != null
		and _active_melee_attacker != mob
		and is_instance_valid(_active_melee_attacker)
		and not bool(_active_melee_attacker.call("is_dead"))
	)


func get_flank_direction(mob: Node2D, player_pos: Vector2) -> float:
	if mob == null or not is_instance_valid(mob):
		return 1.0
	var to_mob := mob.global_position - player_pos
	var base_ang := atan2(to_mob.y, to_mob.x)
	var cw_score := 0.0
	for other in _mobs:
		if other == mob or not is_instance_valid(other) or bool(other.call("is_dead")):
			continue
		if not bool(other.get("is_alerted")):
			continue
		var d := IsoMath.iso_distance(other.global_position, player_pos)
		if d > 140.0:
			continue
		var o_vec := other.global_position - player_pos
		var diff := wrapf(atan2(o_vec.y, o_vec.x) - base_ang, -PI, PI)
		if diff >= 0.0:
			cw_score += 1.0
		else:
			cw_score -= 1.0
	if absf(cw_score) > 0.1:
		return -1.0 if cw_score > 0.0 else 1.0
	return 1.0 if (mob.get_instance_id() % 2 == 0) else -1.0
