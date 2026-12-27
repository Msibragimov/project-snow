class_name ShadowFx2D
extends EnemyFx2D
## Замахи, взмахи и гибель Тени. Разметка удара на земле — shadow_telegraph_2d.gd.

const Move := ShadowDuelist2D.Move


func _on_combat_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"windup_started":
			_windup_started(int(data["move"]), float(data["duration"]), bool(data["followup"]))
		&"attack_released":
			_attack_released(int(data["move"]), data["facing"], data["tint"])
		&"deflected":
			rig.spawn_deflect_clash(data["toward"])
		&"evaded":
			rig.spawn_perfect_dodge_vfx()
		&"died":
			rig.spawn_shockwave_ring(Color(0.70, 0.48, 1.0), 64.0, 0.5)
			rig.spawn_hit_burst(Color(0.70, 0.48, 1.0), 24)
		_:
			super(event, data)


func _windup_started(move: int, duration: float, followup: bool) -> void:
	match move:
		Move.GUARD_BREAK, Move.RIPOSTE:
			rig.spawn_perilous_warning(duration)
			sound("perilous_tell", 0.02, -2.0)
		Move.HEAVY:
			sound("windup_knight", 0.03, -3.0)
		Move.LUNGE, Move.CATCH:
			sound("windup_stalker", 0.04, -4.0)
		Move.FIREBALL:
			sound("windup_crossbow", 0.04, -4.0)
		_:
			if not followup:
				sound("windup_footman", 0.06, -5.0)


func _attack_released(move: int, facing: Vector2, tint: Color) -> void:
	if move == Move.FIREBALL:
		sound("heavy_swing", 0.08, -5.0)
		return
	rig.play_slash("slash_sword", facing, tint)
	sound("heavy_swing" if (move == Move.HEAVY or move == Move.GUARD_BREAK) else "sword_swing", 0.08, -3.0)
