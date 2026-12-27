class_name EnemyFx2D
extends CombatFx2D
## Общий отклик врагов: урон, блок, слом Стойки, статусы, Колебание.
## Замахи и взмахи у каждого свои: mob_fx_2d.gd, knight_fx_2d.gd, shadow_fx_2d.gd.


func _on_combat_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"damaged":
			rig.trigger_hit_flash(0.11)
			if bool(data["guard_crushed"]):
				rig.spawn_parry_sparks()
			rig.spawn_hit_burst(Color(0.84, 0.22, 0.18), 10)
		&"guard_hit", &"posture_broken":
			rig.spawn_parry_sparks()
		&"stun_procced":
			rig.spawn_hit_burst(Color(0.98, 0.80, 0.28), 12 if bool(data["blocked"]) else 14)
		&"status_procced":
			var tint: Color = data["tint"]
			rig.spawn_hit_burst(tint, 14)
			rig.spawn_shockwave_ring(tint, 30.0, 0.26)
			sound("status_proc", 0.04, -2.0)
		&"waver_started":
			rig.spawn_shockwave_ring(Color(1.0, 0.82, 0.32), 56.0, 0.40)
			rig.spawn_hit_burst(Color(1.0, 0.86, 0.40), 16)
			sound("focus_ready", 0.03, -2.0)
		&"waver_pulse":
			rig.spawn_shockwave_ring(Color(1.0, 0.80, 0.30, 0.75), 26.0, 0.30)
		&"smoke_blinded":
			rig.spawn_hit_burst(Color(0.66, 0.66, 0.74), 8)
		&"passive_stagger":
			rig.spawn_hit_burst(Color(1.0, 0.90, 0.60), 8)
		&"astral_shockwave":
			rig.spawn_hit_burst(Color(0.72, 0.58, 1.0), 10)
