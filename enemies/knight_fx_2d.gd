class_name KnightFx2D
extends EnemyFx2D
## Замахи и взмахи Рыцаря Пепла (босс).


func _on_combat_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"windup_started":
			if bool(data["slam"]):
				rig.spawn_perilous_warning(float(data["duration"]))
				sound("perilous_tell", 0.02, -1.0)
			sound("windup_knight", 0.04, -2.0)
		&"combo_continued":
			sound("windup_knight", 0.06, -4.0)
		&"counter_windup":
			sound("windup_knight", 0.05, -2.0)
		&"attack_released":
			rig.play_slash("slash_axe", data["facing"], Color(1.0, 0.62, 0.36, 1.0))
			sound("heavy_swing", 0.06, -2.0)
		_:
			super(event, data)
