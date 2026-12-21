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

	# --- Зона поражения (2026-12-20). Все размеры — на земле (изо 2:1 развёрнуто: y×2). ---
	# "" = старая зона (полукруг на reach оружия); "arc" — дуга; "line" — выпад-полоса;
	# "circle" — круг вокруг героя; "wedge" — узкий клин + круг удара на конце.
	var zone_shape: String = ""
	var zone_reach: float = 0.0       # 0 = reach_px оружия
	var zone_arc_deg: float = 140.0   # arc / wedge
	var zone_width: float = 14.0      # line
	var impact_radius: float = 0.0    # wedge: круг удара на дальнем конце
	# Тег анимации серии (combo5_1..5), по нему SpriteRig2D берёт свой набор кадров.
	var anim_tag: String = ""

	func with_zone(shape: String, reach: float, arc_deg: float = 140.0, width: float = 14.0, impact: float = 0.0, tag: String = "") -> AttackData:
		zone_shape = shape
		zone_reach = reach
		zone_arc_deg = arc_deg
		zone_width = width
		impact_radius = impact
		anim_tag = tag
		return self


# Попадает ли цель в зону удара. fwd — направление взгляда в экранных координатах,
# offset — (цель − герой) в мировых координатах; base_reach — дальность, если у удара её нет.
# Цель считается кругом радиуса target_r (её «тело»), чтобы края зоны не были пиксельно жёсткими.
static func zone_contains(atk: AttackData, fwd: Vector2, offset: Vector2, base_reach: float, target_r: float = 6.0) -> bool:
	var g := Vector2(offset.x, offset.y * 2.0)
	var f := Vector2(fwd.x, fwd.y * 2.0)
	f = f.normalized() if f.length() > 0.001 else Vector2.RIGHT
	var dist := g.length()
	var reach := atk.zone_reach if atk.zone_reach > 0.0 else base_reach
	match atk.zone_shape:
		"circle":
			return dist <= reach + target_r
		"line":
			var along := g.dot(f)
			var across := absf(g.cross(f))
			return along >= -target_r and along <= reach + target_r and across <= atk.zone_width * 0.5 + target_r
		"arc", "wedge":
			if dist < 16.0:
				return true
			var hit := false
			if dist <= reach + target_r:
				var ang := rad_to_deg(absf(f.angle_to(g)))
				# Край дуги расширяем на угловой размер тела цели.
				var slack := rad_to_deg(atan2(target_r, maxf(dist, 1.0)))
				hit = ang <= atk.zone_arc_deg * 0.5 + slack
			if not hit and atk.impact_radius > 0.0:
				hit = (g - f * reach).length() <= atk.impact_radius + target_r
			return hit
	# Старая зона: полукруг с небольшим заходом за спину.
	if dist > base_reach:
		return false
	return dist < 16.0 or f.dot(g.normalized()) >= -0.15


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
