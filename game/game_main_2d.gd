class_name GameMain2D
extends Node
## Дирижёр игры (корень game.tscn и sandbox.tscn). Связывает уровень, героя, врагов и HUD:
## кто что услышит, когда игрок умер, взял лут, отдохнул. Сам бой живёт в player/ и
## enemies/, картинка и камера — в узле ViewportClip (pixel_screen_2d.gd), дуэль с Тенью —
## в узле ShadowDuel (shadow_duel_2d.gd).

const PROJECTILE_SCENE := preload("res://combat/projectile.tscn")
const SOUL_SOLDIER_SCENE := preload("res://combat/soul_soldier.tscn")
const MAX_SUMMON_CHARGES := 2
const MOB_PROJECTILE_SPEED := 350.0
const PLAYER_PROJECTILE_SPEED := 240.0
const HIT_STOP_TIME_SCALE := 0.05

@onready var screen: PixelScreen2D = $ViewportClip
@onready var arena: Arena2D = $ViewportClip/SubViewport/Level
@onready var hud: Hud2D = $Hud2D
@onready var duel: ShadowDuel2D = $ShadowDuel
@onready var _music: MusicLayers2D = $MusicLayers2D

# Герой и враги расставлены в сцене уровня, здесь только ссылки на них.
var player: Player2D
var mobs: Array[EnemyMob2D] = []
var boss: EnemyKnight2D = null  # На уровне может и не быть босса.
# Нет строгого типа Array[SoulSoldier2D], чтобы удалённый страж никогда не сломал цикл в Godot 4.
var summons: Array = []
var summon_charges_remaining: int = MAX_SUMMON_CHARGES

var _squad_director: SquadDirector2D = SquadDirector2D.new()
# Обычная скорость игры. Остановка при ударе возвращается к ней (песочница замедляет бой).
var _base_time_scale: float = 1.0
var _hit_stop_timer: float = 0.0
var _hud_ready_for_hints: bool = false

# Снимок для проверки: `-- --screenshot=путь.png [--test-open-pause]`.
var _screenshot_path: String = ""
var _screenshot_frames: int = 0
var _test_open_pause: bool = false


func _ready() -> void:
	InputBindings2D.ensure_initialized()
	# Фокус камеры снимаем после того, как игрок и враги сдвинулись в этом тике.
	process_physics_priority = 1000
	_parse_cli_args()
	player = arena.get_player_node()
	mobs = arena.get_mob_nodes()
	boss = arena.get_boss_node()
	duel.setup()
	_connect_enemies()
	_connect_player()
	_connect_hud()
	full_reset_world()
	_hud_ready_for_hints = true
	_sync_mouse_cursor_mode()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _parse_cli_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_screenshot_path = arg.substr("--screenshot=".length())
		elif arg == "--test-open-pause":
			_test_open_pause = true


# ================================================================ связи

func _connect_enemies() -> void:
	if boss != null:
		boss.player_ref = player
		boss.boss_engaged.connect(hud.notify_combat_activity.bind(3.5))
		boss.boss_died.connect(_on_boss_died)
	for mob in mobs:
		_connect_mob(mob)


func _connect_mob(mob: EnemyMob2D) -> void:
	mob.player_ref = player
	mob.arena_ref = arena
	mob.squad_director = _squad_director
	_squad_director.register_mob(mob)
	mob.mob_alerted.connect(hud.notify_combat_activity.bind(3.5))
	mob.mob_died.connect(_on_mob_died)
	mob.projectile_fired.connect(func(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float) -> void:
		spawn_projectile(tag, origin, dir, MOB_PROJECTILE_SPEED, dmg, pos_dmg, false, Color.WHITE, mob)
	)


func _connect_player() -> void:
	player.hit_stop_requested.connect(_on_hit_stop_requested)
	player.camera_kick_requested.connect(screen.kick)
	player.player_died.connect(duel.on_player_died)
	player.combat_activity.connect(hud.notify_combat_activity.bind(3.0))
	player.hot_interrupted.connect(hud.trigger_hot_break_flash)
	player.toast_requested.connect(hud.show_toast)
	player.weapon_changed.connect(func(weapon: WeaponDb2D.WeaponDef) -> void:
		hud.set_weapon_info(weapon, not _hud_ready_for_hints)
	)
	player.belt_changed.connect(func() -> void:
		if _hud_ready_for_hints:
			hud.notify_belt_changed(player)
	)
	player.skills_changed.connect(func() -> void:
		if _hud_ready_for_hints:
			hud.notify_skills_changed(player)
	)
	player.player_projectile_requested.connect(func(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float, tint: Color, statuses: Array) -> void:
		var proj := spawn_projectile(tag, origin, dir, PLAYER_PROJECTILE_SPEED, dmg, pos_dmg, true, tint)
		proj.statuses = statuses
	)
	player.summon_soldiers_requested.connect(_on_summon_soldiers_requested)
	player.summons_clear_requested.connect(_on_summons_clear_requested)
	player.summon_support_requested.connect(_on_summon_support_requested)
	player.focus_command_issued.connect(_on_focus_command_issued)


func _connect_hud() -> void:
	hud.set_resolution_label(screen.resolution.x, screen.resolution.y)
	hud.set_weapon_info(player.current_weapon, true)
	hud.restart_requested.connect(_on_restart_requested)
	hud.full_reset_requested.connect(full_reset_world)
	hud.toggle_resolution_requested.connect(_toggle_resolution)
	hud.bonfire_rest_requested.connect(_on_bonfire_rest_requested)
	hud.bonfire_meditate_requested.connect(duel.start_meditation)
	hud.bonfire_closed.connect(func() -> void:
		player.set_resting_pose(false)
		player.lock_combat_input(0.22)
	)
	# Клик, закрывший меню, не должен стать ударом.
	hud.merchant_closed.connect(player.lock_combat_input.bind(0.25))
	hud.pause_opened.connect(player.lock_combat_input.bind(0.25))
	hud.pause_closed.connect(player.lock_combat_input.bind(0.25))
	hud.inventory_use_item_requested.connect(_on_inventory_use_item_requested)
	hud.weapon_equip_requested.connect(_on_weapon_equip_requested)
	hud.merchant_buy_requested.connect(_on_merchant_buy_requested)


# ================================================================ каждый кадр

func _physics_process(_delta: float) -> void:
	if not get_tree().paused:
		screen.track_focus(_camera_focus())
		hud.track_overlay_positions(all_enemies(), summons)


func _process(delta: float) -> void:
	var paused := get_tree().paused
	_sync_mouse_cursor_mode()
	_tick_hit_stop(delta, paused)

	# Замедление от ударов не касается музыки и отсчёта дуэли.
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	var fighting := is_in_combat()
	var max_focus := maxf(player.cores.max_focus, 1.0)
	_music.update_music(real_delta, fighting and not paused, player.cores.focus / max_focus, player.cores.focus_core / max_focus)

	if not paused:
		_squad_director.tick(delta)
		duel.tick(real_delta)

	player.in_combat = fighting
	player.in_ice_water = arena.is_in_ice_water(player.global_position)
	# Сначала обновляем масштаб окна/SubViewport, чтобы _to_screen_grid() в камере
	# сразу использовал актуальный _pixel_scale без лага на 1 кадр при ресайзе или F2.
	var screen_rect := screen.fit_to_window()
	if not paused:
		if player.in_ice_water:
			player.apply_environment_frost(delta)
		screen.update_camera(delta, _camera_focus())

	hud.update_state(
		delta, player, all_enemies(), screen.camera, screen.viewport.size, screen_rect,
		_nearest_interactable(fighting), arena.get_gold_pouch_info()
	)
	if _screenshot_path != "":
		_tick_screenshot()


func _tick_hit_stop(delta: float, paused: bool) -> void:
	if paused:
		if _hit_stop_timer > 0.0:
			_end_hit_stop()
	elif _hit_stop_timer > 0.0:
		_hit_stop_timer -= delta / maxf(Engine.time_scale, 0.001) * _base_time_scale
		if _hit_stop_timer <= 0.0:
			Engine.time_scale = _base_time_scale


func _end_hit_stop() -> void:
	Engine.time_scale = _base_time_scale
	_hit_stop_timer = 0.0


func _on_hit_stop_requested(duration: float, shake_amount: float) -> void:
	_hit_stop_timer = maxf(_hit_stop_timer, duration)
	Engine.time_scale = HIT_STOP_TIME_SCALE * _base_time_scale
	screen.shake(shake_amount)


func _camera_focus() -> Vector2:
	var focus := player.global_position + PixelScreen2D.LOOK_OFFSET
	var target := player.lock_on_target
	if target != null and is_instance_valid(target) and not bool(target.call("is_dead")):
		focus = focus.lerp(target.global_position + PixelScreen2D.LOOK_OFFSET, 0.32)
	elif _screenshot_path != "":
		focus = focus.lerp(arena.altar_world_pos + PixelScreen2D.LOOK_OFFSET, 0.35)
	return focus


func all_enemies() -> Array[Node2D]:
	var out: Array[Node2D] = []
	out.append_array(mobs)
	if boss != null:
		out.append(boss)
	if duel.shadow != null:
		out.append(duel.shadow)
	return out


func _nearest_interactable(fighting: bool) -> Dictionary:
	return arena.get_nearest_interactable(player.global_position, fighting, boss != null and not boss.is_dead())


func is_in_combat() -> bool:
	if _is_player_dead():
		return false
	if duel.is_active:
		return true
	if boss != null and boss.is_alerted and not boss.is_dead():
		return true
	for mob in mobs:
		if mob.is_alerted and not mob.is_dead():
			return true
	return false


func _is_player_dead() -> bool:
	return player._state == Player2D.State.DEAD


func _sync_mouse_cursor_mode() -> void:
	if DisplayServer.get_name() == "headless" or _screenshot_path != "":
		return
	var desired := Input.MOUSE_MODE_VISIBLE if _wants_cursor() else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != desired:
		Input.mouse_mode = desired


func _wants_cursor() -> bool:
	return hud.is_menu_open() or get_tree().paused or _is_player_dead()


func _toggle_resolution() -> void:
	screen.toggle_resolution()
	hud.set_resolution_label(screen.resolution.x, screen.resolution.y)


func _tick_screenshot() -> void:
	_screenshot_frames += 1
	if _test_open_pause and _screenshot_frames == 10 and not hud.is_menu_open():
		hud._toggle_pause()
	if _screenshot_frames >= 24:
		get_viewport().get_texture().get_image().save_png(_screenshot_path)
		_screenshot_path = ""
		get_tree().quit()


# ================================================================ снаряды

func spawn_projectile(
	tag: String,
	origin: Vector2,
	dir: Vector2,
	speed: float,
	dmg: float,
	pos_dmg: float,
	from_player: bool,
	tint: Color,
	shooter: Node2D = null
) -> Projectile2D:
	var proj := PROJECTILE_SCENE.instantiate() as Projectile2D
	arena.y_sort_root.add_child(proj)
	proj.setup(tag, origin, dir, speed, dmg, pos_dmg, from_player, arena, player, tint, shooter)
	return proj


func _clear_projectiles() -> void:
	for p in get_tree().get_nodes_in_group("projectile"):
		p.queue_free()


# ================================================================ призыв (Некромант)

func _on_summon_soldiers_requested(max_count: int, _force_resummon: bool) -> void:
	if duel.is_transitioning():
		return
	_prune_summons()
	var cap := mini(max_count, MAX_SUMMON_CHARGES)
	var room := cap - _active_area_summons_count()
	if room <= 0:
		return
	if summon_charges_remaining <= 0:
		SfxSynth.play_sound("ui_click", 0.04, -5.0)
		hud.show_toast("Души иссякли (0/%d) — отдохни у Костра" % MAX_SUMMON_CHARGES, Color(0.95, 0.72, 0.35), 2.6)
		return
	var to_spawn := mini(room, summon_charges_remaining)
	var used_slots: Array[int] = []
	for s in summons:
		if s is SoulSoldier2D and is_instance_valid(s) and (s as Node).process_mode != Node.PROCESS_MODE_DISABLED:
			used_slots.append((s as SoulSoldier2D).slot_index)
	var spawned := 0
	for slot in range(cap):
		if spawned >= to_spawn:
			break
		if used_slots.has(slot):
			continue
		var soldier := SOUL_SOLDIER_SCENE.instantiate() as SoulSoldier2D
		soldier.player_ref = player
		soldier.arena_ref = arena
		soldier.slot_index = slot
		soldier.position = arena.y_sort_root.to_local(_summon_spot_near_hero(slot))
		arena.y_sort_root.add_child(soldier)
		soldier.soldier_died.connect(_on_summon_died)
		summons.append(soldier)
		duel.track_summon(soldier)
		_on_summon_spawned(soldier)
		spawned += 1
	summon_charges_remaining = maxi(0, summon_charges_remaining - spawned)
	if spawned > 0:
		hud.show_toast("Подняты стражи душ (%d/%d)" % [_active_area_summons_count(), MAX_SUMMON_CHARGES], Color(0.74, 0.92, 1.0), 2.2)


func _active_area_summons_count() -> int:
	var count := 0
	for s in summons:
		if s is SoulSoldier2D and is_instance_valid(s) and (s as Node).process_mode != Node.PROCESS_MODE_DISABLED:
			count += 1
	return count


func _summon_spot_near_hero(slot: int) -> Vector2:
	var fwd := IsoMath.iso_dir_normalized(player._facing)
	var side := IsoMath.iso_side(fwd) * (-1.0 if slot == 0 else 1.0)
	var dirs: Array[Vector2] = [
		(fwd * 0.45 + side * 0.95).normalized(),
		side,
		-side,
		fwd,
		-fwd,
	]
	for d in dirs:
		for dist: float in [34.0, 24.0, 44.0]:
			var cand := player.global_position + IsoMath.screen_dir_to_iso_velocity(d, dist)
			if arena.is_walkable_world(cand):
				return cand
	return player.global_position


func teleport_summons_to_hero(unfreeze: bool = false) -> void:
	_prune_summons()
	for s in summons:
		if s is SoulSoldier2D and is_instance_valid(s):
			var soldier := s as SoulSoldier2D
			if unfreeze:
				soldier.process_mode = Node.PROCESS_MODE_INHERIT
			if soldier.process_mode == Node.PROCESS_MODE_DISABLED:
				continue
			soldier.global_position = _summon_spot_near_hero(soldier.slot_index)
			soldier.velocity = Vector2.ZERO
			soldier.reset_physics_interpolation()


func dismiss_summon_list(list: Array) -> void:
	for s in list:
		summons.erase(s)
		if s != null and is_instance_valid(s):
			if s.has_method("dismiss_silently"):
				s.call("dismiss_silently")
			elif s is Node:
				(s as Node).queue_free()
	_prune_summons()


func _on_summon_spawned(_soldier: SoulSoldier2D) -> void:
	pass


func _on_summon_died(soldier: SoulSoldier2D) -> void:
	summons.erase(soldier)
	_prune_summons()
	if player == null or not is_instance_valid(player) or _is_player_dead():
		return
	if summons.is_empty() and summon_charges_remaining <= 0:
		hud.show_toast("Все стражи пали — отдохни у Костра, чтобы поднять новых", Color(0.74, 0.90, 1.0), 3.0)
	else:
		hud.show_toast("Страж пал (%d в строю)" % summons.size(), Color(0.74, 0.90, 1.0), 2.0)


func _on_summons_clear_requested(reset_charges: bool = true) -> void:
	clear_summons()
	if reset_charges:
		summon_charges_remaining = MAX_SUMMON_CHARGES


func _on_summon_support_requested(heal_pct: float, refund_charges: int, reason: String) -> void:
	_prune_summons()
	var prev_charges := summon_charges_remaining
	if refund_charges > 0:
		summon_charges_remaining = mini(MAX_SUMMON_CHARGES, summon_charges_remaining + refund_charges)
	var gained_charges := summon_charges_remaining - prev_charges
	var healed_count := 0
	if heal_pct > 0.0:
		for s in summons:
			if s is SoulSoldier2D and is_instance_valid(s) and (s as SoulSoldier2D).heal_pct(heal_pct) > 0.1:
				healed_count += 1
	if gained_charges > 0 or healed_count > 0:
		var parts: Array[String] = []
		if gained_charges > 0:
			parts.append("+%d заряд душ (%d/%d)" % [gained_charges, summon_charges_remaining, MAX_SUMMON_CHARGES])
		if healed_count > 0:
			parts.append("стражи исцелены")
		var prefix := (reason + ": ") if reason != "" else ""
		hud.show_toast("✦ " + prefix + ", ".join(parts), Color(0.64, 0.90, 1.0), 2.4)


func _prune_summons() -> void:
	var alive: Array = []
	for s in summons:
		if s != null and is_instance_valid(s) and s is Node and not (s as Node).is_queued_for_deletion() and not bool(s.call("is_dead")):
			alive.append(s)
	summons = alive


func clear_summons() -> void:
	var to_clear := summons.duplicate()
	summons.clear()
	for s in to_clear:
		if s != null and is_instance_valid(s):
			if s.has_method("dismiss_silently"):
				s.call("dismiss_silently")
			elif s is Node:
				(s as Node).queue_free()


func _on_focus_command_issued(target: Node2D) -> void:
	_prune_summons()
	if summons.is_empty():
		return
	for s in summons:
		if s != null and is_instance_valid(s) and s.has_method("command_focus_target"):
			s.call("command_focus_target", target)
	if target != null:
		hud.show_toast("Стражи переключились на цель", Color(0.74, 0.92, 1.0), 1.8)
	else:
		hud.show_toast("Стражи вернулись к охране", Color(0.74, 0.92, 1.0), 1.6)


# ================================================================ управление миром

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _can_control_player():
			player.targeting.handle_mouse_motion((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _can_control_player():
			player.handle_mouse_wheel(mb.button_index, mb.shift_pressed or Input.is_action_pressed("sprint"))
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventKey:
		var kb := event as InputEventKey
		if kb.pressed and not kb.echo and (kb.physical_keycode == KEY_CAPSLOCK or kb.keycode == KEY_CAPSLOCK) and _can_control_player():
			player.targeting.trigger_focus_capslock()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_pixel_res"):
		_toggle_resolution()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		if _try_interact():
			get_viewport().set_input_as_handled()


func _can_control_player() -> bool:
	return not get_tree().paused and not _is_player_dead() and not player.is_resting and not hud.is_any_modal_open()


## Клавиша взаимодействия: закрывает открытое меню или трогает ближайший предмет.
func _try_interact() -> bool:
	if hud.is_bonfire_open():
		hud.close_bonfire_menu()
		return true
	if hud.is_merchant_open():
		hud.close_merchant_menu()
		return true
	if get_tree().paused or _is_player_dead():
		return false
	var fighting := is_in_combat()
	var nearest := _nearest_interactable(fighting)
	if nearest.is_empty():
		return false
	_execute_interact(nearest, fighting)
	return true


func _execute_interact(nearest: Dictionary, fighting: bool) -> void:
	var kind := str(nearest.get("kind", ""))
	var wi_node: WorldInteractable2D = nearest.get("node", null) as WorldInteractable2D
	match kind:
		"bonfire":
			if fighting:
				hud.show_toast("Нельзя отдыхать у костра в бою", Color(0.95, 0.72, 0.35))
			else:
				_open_bonfire()
		"merchant":
			if fighting:
				hud.show_toast("Торговец не станет говорить во время боя", Color(0.95, 0.72, 0.35))
			else:
				player.lock_combat_input(0.22)
				hud.open_merchant_menu(player)
		"lever":
			arena.open_shortcut()
			SfxSynth.play_sound("bonfire_rest", 0.05, -2.0)
			hud.show_toast("Решётка-шорткат к Святилищу открыта!", Color(0.98, 0.84, 0.38), 3.4)
		"shortcut_gate":
			SfxSynth.play_sound("block_thud", 0.05, -4.0)
			hud.show_toast("Решётка заперта. Открывается с другой стороны.", Color(0.84, 0.84, 0.90))
		"chest":
			arena.open_chest(wi_node)
			var rewards: Dictionary = nearest.get("data", {})
			if rewards.is_empty():
				rewards = {"relic": true, "ash_resin": 2, "gold": 45}
			var loot_str := player.cores.add_loot(rewards)
			player.loadout.on_loot_gained()
			SfxSynth.play_sound("item_use", 0.04, -1.0)
			hud.show_toast("Сундук открыт: " + loot_str, Color(0.56, 0.88, 1.0), 4.0)
		"fog_gate":
			if fighting:
				hud.show_toast("Сначала оторвись от преследования", Color(0.95, 0.72, 0.35))
			else:
				player.global_position = arena.boss_entry_inside_pos
				player.reset_physics_interpolation()
				arena.set_fog_gate_locked(true)
				teleport_summons_to_hero()
				SfxSynth.play_sound("bonfire_rest", 0.05, -4.0)
				hud.show_toast("Двор Вечного Пепла — Страж Пепла", Color(0.96, 0.72, 0.36))
		"rune_stone":
			SfxSynth.play_sound("ui_click", 0.04, -5.0)
			var data_dict: Dictionary = nearest.get("data", {})
			hud.show_toast(str(data_dict.get("text", "")), Color(0.96, 0.88, 0.62), 4.8)
		"loot_drop":
			arena.collect_loot_node(str(nearest.get("id", "")), wi_node)
			var rewards_l: Dictionary = nearest.get("data", {})
			var got_str := player.cores.add_loot(rewards_l)
			player.loadout.on_loot_gained()
			SfxSynth.play_sound("item_use", 0.05, -2.0)
			hud.show_toast("Подобрано: " + got_str, Color(0.76, 0.92, 1.0), 3.2)
		"gold_pouch":
			var pdata: Dictionary = nearest.get("data", {})
			var amt := int(pdata.get("amount", 0))
			player.cores.gold += amt
			arena.clear_gold_pouch()
			SfxSynth.play_sound("item_use", 0.05, -1.0)
			hud.show_toast("Возвращено Золото: +%d" % amt, Color(1.0, 0.86, 0.36), 3.2)


func _open_bonfire() -> void:
	player.lock_combat_input(0.22)
	player.set_resting_pose(true)
	hud.open_bonfire_menu(player)


func _on_bonfire_rest_requested() -> void:
	player.cores.rest_at_bonfire()
	_clear_projectiles()
	clear_summons()
	summon_charges_remaining = MAX_SUMMON_CHARGES
	_squad_director.reset()
	SfxSynth.play_sound("bonfire_rest", 0.04, -2.0)
	respawn_enemies()
	hud.clear_outcome()
	hud.refresh_bonfire_menu(player)
	if player.defense_style == "necromancer":
		hud.show_toast("Отдых завершён: ОЗ, ОК, Ядро ОЗ 100%%, стражи душ (%d/%d) и пояс обновлены" % [summon_charges_remaining, MAX_SUMMON_CHARGES], Color(0.74, 0.92, 1.0))
	else:
		hud.show_toast("Отдых завершён: ОЗ, ОК и Ядро ОЗ 100%, заряды Рывка и пояс обновлены", Color(1.0, 0.78, 0.36))


# ================================================================ меню

func _on_inventory_use_item_requested(item_id: String) -> void:
	player.lock_combat_input(0.18)
	player.request_use_item_from_inventory(item_id)


func _on_weapon_equip_requested(weapon_id: String) -> void:
	if player.can_change_weapon():
		player.equip_weapon(weapon_id)
	else:
		hud.show_toast("Оружие не сменить посреди удара", Color(0.95, 0.72, 0.35))


func _on_merchant_buy_requested(item_id: String) -> void:
	var res := player.cores.buy_merchant_item(item_id)
	if bool(res.get("ok", false)):
		SfxSynth.play_sound("item_use", 0.05, -3.0)
		hud.refresh_merchant_menu(player)
		hud.show_toast(str(res.get("msg", "")), Color(0.98, 0.84, 0.38))
	else:
		SfxSynth.play_sound("ui_click", 0.04, -5.0)
		hud.show_toast(str(res.get("msg", "")), Color(0.95, 0.42, 0.38))


# ================================================================ смерть и возрождение

func _on_mob_died(mob: EnemyMob2D, gold_reward: int, _world_pos: Vector2) -> void:
	player.cores.gold += gold_reward
	player.on_enemy_vanquished(mob.killed_by_execution)
	hud.show_toast("+%d Золота" % gold_reward, Color(0.98, 0.84, 0.38), 1.8)


func _on_boss_died() -> void:
	arena.clear_fog_gate()
	player.cores.gold += boss.gold_reward
	player.on_enemy_vanquished(boss.killed_by_execution)
	hud.show_victory()


func _on_restart_requested() -> void:
	if duel.is_busy():
		duel.surrender()
	else:
		respawn_after_death()


## Прервать всё, что летит и тикает: дальше перенос героя или сброс.
func stop_fight() -> void:
	_end_hit_stop()
	_clear_projectiles()
	_squad_director.reset()


func respawn_after_death() -> void:
	stop_fight()
	clear_summons()
	summon_charges_remaining = MAX_SUMMON_CHARGES
	_close_world_menus()
	player.respawn_at_bonfire(arena.player_spawn_pos)
	respawn_enemies()
	screen.snap_camera_to(arena.player_spawn_pos)
	hud.clear_outcome()


## Всё с начала: предметы на местах, босс жив, герой без нажитого.
func full_reset_world() -> void:
	duel.abort()
	stop_fight()
	clear_summons()
	summon_charges_remaining = MAX_SUMMON_CHARGES
	_close_world_menus()
	arena.reset_full_world()
	player.reset_vessel(arena.player_spawn_pos)
	respawn_enemies(true)
	screen.snap_camera_to(arena.player_spawn_pos)
	hud.clear_outcome()


## Убитый босс возвращается только при полном сбросе.
func respawn_enemies(revive_boss: bool = false) -> void:
	for mob in mobs:
		mob.reset_enemy()
	if boss != null and (revive_boss or not boss.is_dead()):
		boss.reset_enemy()
		arena.set_fog_gate_locked(true)


func set_world_frozen(frozen: bool) -> void:
	var mode := Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	for mob in mobs:
		mob.process_mode = mode
	if boss != null:
		boss.process_mode = mode
	_prune_summons()
	for s in summons:
		if s is Node and is_instance_valid(s):
			(s as Node).process_mode = mode


func _close_world_menus() -> void:
	if hud.is_bonfire_open():
		hud.close_bonfire_menu()
	if hud.is_merchant_open():
		hud.close_merchant_menu()
