class_name MobFx2D
extends EnemyFx2D
## Замахи и взмахи пехотинца, арбалетчика и ассасина. У каждого свой звук замаха:
## игрок учится реагировать на слух.

const WINDUP_SOUNDS := {
	"footman": "windup_footman",
	"crossbow": "windup_crossbow",
	"stalker": "windup_stalker",
}


func _on_combat_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"windup_started":
			if bool(data["perilous"]):
				rig.spawn_perilous_warning(float(data["duration"]))
				sound("perilous_tell", 0.02, -2.0)
			else:
				sound(WINDUP_SOUNDS[data["archetype"]], 0.05, -3.0)
		&"attack_released":
			_attack_released(str(data["archetype"]), int(data["kind"]), data["facing"])
		&"evaded":
			rig.spawn_hit_burst(Color(0.75, 0.85, 0.95), 6)
		&"guard_riposte":
			rig.spawn_parry_sparks()
			rig.spawn_shockwave_ring(Color(1.0, 0.48, 0.24), 38.0, 0.25)
		_:
			super(event, data)


func _attack_released(archetype: String, kind: int, facing: Vector2) -> void:
	match kind:
		EnemyMob2D.MobAttackKind.SHIELD_BASH:
			rig.spawn_shockwave_ring(Color(1.0, 0.78, 0.30), 32.0, 0.22)
			sound("block_thud", 0.06, -1.0)
			return
		EnemyMob2D.MobAttackKind.KICK:
			rig.spawn_hit_burst(Color(0.95, 0.82, 0.48), 8)
			sound("swing_kick", 0.08, -3.0)
			return
		EnemyMob2D.MobAttackKind.RIPOSTE_CRIT:
			rig.play_slash("slash_sword", facing, Color(1.0, 0.38, 0.22, 1.0))
			sound("heavy_swing", 0.06, -1.0)
			return
	match archetype:
		"crossbow":
			sound("bolt_release", 0.06, -3.0)
		"stalker":
			rig.play_slash("vfx_bleed", facing, Color(0.95, 0.28, 0.32, 1.0))
			sound("swing_dagger", 0.08, -2.0)
		_:
			rig.play_slash("slash_sword", facing, Color(0.86, 0.92, 1.0, 1.0))
			sound("sword_swing", 0.08, -3.0)
