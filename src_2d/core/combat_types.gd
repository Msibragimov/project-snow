class_name CombatTypes
extends RefCounted


class AttackData:
	var name: String = "light_1"
	var damage: float = 16.0
	var posture_damage: float = 18.0
	var hit_stop: float = 0.045
	var knockback: float = 3.5
	var is_heavy: bool = false
	var is_backstab: bool = false
	var is_plunge: bool = false
	var is_riposte: bool = false
	var windup_time: float = 0.16
	var active_time: float = 0.14
	var recovery_time: float = 0.22
	var lunge_speed: float = 4.0

	func _init(
		p_name: String = "light_1",
		p_damage: float = 16.0,
		p_posture: float = 18.0,
		p_hit_stop: float = 0.045,
		p_knockback: float = 3.5,
		p_heavy: bool = false,
		p_backstab: bool = false,
		p_plunge: bool = false,
		p_riposte: bool = false,
		p_windup: float = 0.16,
		p_active: float = 0.14,
		p_recovery: float = 0.22,
		p_lunge: float = 4.0
	) -> void:
		name = p_name
		damage = p_damage
		posture_damage = p_posture
		hit_stop = p_hit_stop
		knockback = p_knockback
		is_heavy = p_heavy
		is_backstab = p_backstab
		is_plunge = p_plunge
		is_riposte = p_riposte
		windup_time = p_windup
		active_time = p_active
		recovery_time = p_recovery
		lunge_speed = p_lunge


class CommandState:
	var move_dir: Vector2 = Vector2.ZERO
	var sprint: bool = false
	var stealth_toggle: bool = false
	var block_held: bool = false
	var attack_pressed: bool = false
	var attack_released: bool = false
	var attack_held_time: float = 0.0
	var dodge_pressed: bool = false
	var lock_on_pressed: bool = false
	var target_switch_dir: Vector2 = Vector2.ZERO
	var use_item_pressed: bool = false
	var skill_q_pressed: bool = false
	var skill_e_pressed: bool = false

	func clear_edges() -> void:
		stealth_toggle = false
		attack_pressed = false
		attack_released = false
		dodge_pressed = false
		lock_on_pressed = false
		target_switch_dir = Vector2.ZERO
		use_item_pressed = false
		skill_q_pressed = false
		skill_e_pressed = false
