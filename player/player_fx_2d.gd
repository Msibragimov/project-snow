class_name PlayerFx2D
extends CombatFx2D
## Отклик на события героя: событие → искры и звук.


func _on_combat_event(event: StringName, data: Dictionary) -> void:
	var tint: Color = data.get("tint", Color.WHITE)
	match event:
		# --- управление ---
		&"weapon_equipped":
			sound("sword_swing", 0.08, -7.0)
		&"action_denied":
			sound("ui_click", 0.04, -6.0)
		&"selection_changed":
			sound("ui_click", 0.05, -8.0)
		&"target_switched":
			sound("ui_click", 0.04, -9.0)
		&"footstep":
			sound("footstep", 0.12, -11.0)
		# --- удар героя ---
		&"attack_released":
			_attack_released(data)
		&"hit_landed":
			_hit_landed(data["outcome"], bool(data["heavy"]))
		&"hit_deflected":
			sound("parry_clang", 0.04, 0.0)
		&"counter_started":
			rig.spawn_shockwave_ring(tint, 34.0, 0.22)
			rig.spawn_hit_burst(tint, 10)
		&"counter_landed":
			rig.spawn_shockwave_ring(tint, 40.0, 0.24)
		&"finisher_leap":
			rig.spawn_hit_burst(Color(1.0, 0.86, 0.50), 10)
		&"essence_absorbed":
			rig.spawn_hit_burst(Color(0.92, 0.24, 0.28), 12 if bool(data["execution"]) else 6)
		# --- защита ---
		&"perfect_parry":
			rig.spawn_deflect_clash(data["toward"])
			sound("parry_clang", 0.05, 1.0)
			sound("parry_spark", 0.06, -3.0)
		&"guard_hit":
			rig.spawn_guard_sparks()
			sound("block_thud", 0.06, -1.0)
		&"perfect_dodge":
			rig.spawn_perfect_dodge_vfx()
			sound("perfect_dodge", 0.04, -1.0)
		&"roll":
			sound("sword_swing", 0.10, -10.0)
		&"blink_started":
			rig.spawn_hit_burst(Color(0.62, 0.86, 1.0), 10)
		&"blink_ended":
			rig.spawn_shockwave_ring(Color(0.62, 0.86, 1.0), 26.0, 0.2)
		# --- герою досталось ---
		&"hurt":
			_hurt(bool(data["crit"]))
		&"parried_by_enemy":
			rig.spawn_parry_sparks()
			rig.spawn_shockwave_ring(Color(1.0, 0.42, 0.22), 38.0, 0.26)
			sound("posture_break", 0.04, -1.0)
		&"focus_broken":
			rig.spawn_hit_burst(Color(0.45, 0.78, 1.0), 14)
			rig.spawn_shockwave_ring(Color(0.45, 0.78, 1.0), 34.0, 0.25)
			sound("posture_break", 0.04, -1.0)
		&"heal_interrupted":
			sound("heal_break", 0.05, -2.0)
		&"status_procced":
			sound("status_proc", 0.04, -2.0)
		# --- навыки, пассивы, предметы ---
		&"focus_core_full":
			rig.spawn_shockwave_ring(tint, 48.0, 0.34)
			rig.spawn_hit_burst(tint, 14)
			sound("focus_ready", 0.03, -1.0)
		&"charged_skill_cast":
			sound("ultimate_cast", 0.03, 0.0)
		&"shadow_step":
			rig.spawn_hit_burst(tint, 10)
		&"oath":
			rig.spawn_shockwave_ring(tint, 40.0, 0.36)
			rig.spawn_hit_burst(tint, 14)
			sound("focus_ready", 0.04, -3.0)
		&"smoke":
			rig.spawn_shockwave_ring(Color(0.66, 0.66, 0.74), float(data["radius"]) * 0.7, 0.5)
			rig.spawn_hit_burst(Color(0.66, 0.66, 0.74), 20)
			sound("sword_swing", 0.10, -6.0)
		&"kick_off":
			rig.spawn_shockwave_ring(Color(0.82, 0.74, 1.0), 30.0, 0.22)
			sound("block_thud", 0.05, -2.0)
		&"shove":
			rig.spawn_shockwave_ring(Color(0.94, 0.88, 0.70), 34.0, 0.22)
			if bool(data["hit"]):
				rig.spawn_guard_sparks()
			sound("block_thud", 0.05, 0.0)
		&"mikiri":
			rig.spawn_deflect_clash(data["toward"])
		&"ice_shattered":
			rig.spawn_hit_burst(Color(0.70, 0.94, 1.0), 16)
		&"detonation":
			rig.spawn_hit_burst(Color(1.0, 0.52, 0.18), 18)
			sound("riposte_boom", 0.05, -2.0)
		&"item_used":
			rig.spawn_hit_burst(tint, 8)
			sound("item_use", 0.06, -3.0)
		&"soul_returned":
			rig.spawn_shockwave_ring(Color(0.74, 0.58, 1.0), 90.0, 0.45)


func _attack_released(data: Dictionary) -> void:
	var weapon: WeaponDb2D.WeaponDef = data["weapon"]
	var skill_tint: Color = data["skill_tint"]
	var is_counter := bool(data["counter"])
	var slash_tint := weapon.slash_tint
	var slash_tag := weapon.slash_tag
	if bool(data["charged"]):
		# Заряженный навык Души (= Ультимейт): ярче и громче обычного.
		rig.spawn_shockwave_ring(skill_tint, 78.0, 0.34)
		rig.spawn_hit_burst(skill_tint, 20)
	if is_counter:
		slash_tint = weapon.counter_tint
		rig.spawn_hit_burst(slash_tint, 12)
		sound("counter_strike", 0.05, -2.0)
	elif bool(data["skill"]):
		slash_tint = skill_tint
		if str(data["skill_vfx"]) != "":
			slash_tag = str(data["skill_vfx"])
		rig.spawn_hit_burst(skill_tint, 10)
	elif bool(data["oiled"]):
		slash_tint = Color(1.0, 0.54, 0.22, 1.0)
	elif bool(data["empowered"]):
		slash_tint = Color(1.0, 0.90, 0.45, 1.0)
	if float(data["ring_radius"]) > 0.0:
		rig.spawn_shockwave_ring(slash_tint, float(data["ring_radius"]), 0.28)
	if not bool(data["slash_in_sheet"]):
		rig.play_slash(slash_tag, data["facing"], slash_tint)
	if not is_counter:
		sound("heavy_swing" if bool(data["heavy"]) else "sword_swing", 0.08, -4.0)


func _hit_landed(outcome: StringName, heavy: bool) -> void:
	match outcome:
		&"broken":
			sound("posture_break", 0.03, 0.0)
		&"guard_crushed":
			sound("posture_break", 0.05, -2.0)
		&"blocked":
			sound("parry_clang", 0.12, -5.0)
		&"stunned":
			sound("posture_break", 0.06, -1.0)
		&"execution":
			sound("riposte_boom", 0.04, 0.0)
		&"counter":
			sound("counter_strike", 0.04, 0.0)
		_:
			sound("hit_flesh_heavy" if heavy else "hit_flesh", 0.08, -1.0)


func _hurt(crit: bool) -> void:
	rig.trigger_hit_flash(0.16 if crit else 0.14)
	if crit:
		rig.spawn_hit_burst(Color(0.92, 0.18, 0.18), 16)
		rig.spawn_shockwave_ring(Color(1.0, 0.32, 0.24), 44.0, 0.28)
		sound("riposte_boom", 0.04, 0.0)
	else:
		rig.spawn_hit_burst(Color(0.76, 0.16, 0.18), 10)
		sound("player_hurt", 0.06, -1.0)
