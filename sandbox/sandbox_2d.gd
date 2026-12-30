class_name Sandbox2D
extends GameMain2D
## Сцена механик: та же игра (бой, ИИ, HUD, дуэль с Тенью), но на пустой площадке
## и с фигурами вместо спрайтов. Запуск: открыть sandbox/sandbox.tscn и нажать F6.
## F1 — панель тестов (sandbox_panel.tscn), F3 — фигуры или спрайты, F4 — скорость,
## F9 — остановить бой, F10 — следующий кадр, F11 — начать заново.
## Врагов и героя двигай в sandbox/sandbox_level.tscn, цифры меняй в сценах врагов, в Инспекторе.

const HERO_HEIGHT := 30.0
const BOSS_HEIGHT := 42.0
const SPAWN_DISTANCE := 85.0
const SPAWN_GAP := 26.0  # Не ставить врага вплотную к другому.

@export var use_placeholders: bool = true

# Кто → его спрайтовая графика, снятая на время показа фигур.
var _stored_rigs: Dictionary = {}
var _dummies: Array[EnemyMob2D] = []
# Враги из сцены уровня. Когда их «убрали», узлы ждут здесь вне сцены.
var _level_enemies: Array[Node2D] = []
var _extra_knights: Array[EnemyKnight2D] = []  # Вызванные Рыцари: boss — только тот, что в сцене.
var _frozen: bool = false  # F9: бой стоит, F10 двигает его на один тик.
var _stepping: bool = false

@onready var _hint: Label = $SandboxHint/Label
@onready var _panel: SandboxPanel2D = $SandboxPanel
@onready var _watch: SandboxWatch2D = $SandboxWatch


func _ready() -> void:
	super()
	for mob in mobs:
		if mob.name.begins_with("Dummy"):
			mob.player_ref = null  # Манекен: игрока не видит и не бьёт.
			_dummies.append(mob)
	_level_enemies = all_enemies()
	_connect_panel()
	duel.shadow_spawned.connect(func(_shadow: ShadowDuelist2D) -> void: _apply_graphics())
	duel.shadow_leaving.connect(_on_shadow_leaving)
	_apply_graphics()


func _connect_panel() -> void:
	_panel.spawn_requested.connect(spawn_enemy)
	_panel.clear_requested.connect(clear_enemies)
	_panel.restart_requested.connect(restart)
	_panel.drill_changed.connect(_apply_drill)
	_panel.speed_changed.connect(_on_speed_changed)
	_panel.close_requested.connect(_toggle_panel)
	_panel.hero_hp_requested.connect(func(part: float) -> void:
		player.cores.hp = player.cores.max_hp * part
		_watch.forget(player)
	)
	_panel.status_requested.connect(_on_status_requested)
	_panel.shadow_requested.connect(_on_shadow_requested)
	_panel.zone_requested.connect(_go_to_zone)
	_panel.view_changed.connect(_apply_view)
	_panel.class_page.requested.connect(_on_class_requested)
	_apply_view()
	# Меню игры при закрытии снимает паузу, а остановленный бой должен стоять дальше.
	hud.pause_closed.connect(func() -> void: get_tree().paused = _frozen)


func _exit_tree() -> void:
	super()
	for enemy in _level_enemies:
		if is_instance_valid(enemy) and enemy.get_parent() == null:
			enemy.free()
	for rig_v: Variant in _stored_rigs.values():
		if is_instance_valid(rig_v) and (rig_v as Node).get_parent() == null:
			(rig_v as Node).free()
	_stored_rigs.clear()


func _process(delta: float) -> void:
	_apply_hero_cheats()
	if (_frozen and not _stepping) or _panel.is_open:
		get_tree().paused = true
	super(delta)
	for d in _dummies:
		if d.is_inside_tree():
			_tick_dummy(d)
	_refresh_hint()


func _physics_process(delta: float) -> void:
	super(delta)
	if not get_tree().paused:
		_watch.tick(delta, player, _watched_enemies())
	# Этот узел считается последним в тике: все уже походили, снова стоп.
	if _stepping:
		_stepping = false
		get_tree().paused = _frozen


# ================================================================ клавиши и панель

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null:
		return
	if key.pressed and not key.echo:
		match key.physical_keycode:
			KEY_F1:
				_toggle_panel()
			KEY_ESCAPE when _panel.is_open:
				_toggle_panel()
			KEY_F3:
				use_placeholders = not use_placeholders
				_apply_graphics()
			KEY_F4:
				_panel.next_speed()
			KEY_F9:
				_toggle_frozen()
			KEY_F10:
				_step_one_tick()
			KEY_F11:
				if not hud.is_menu_open():
					restart()
			_:
				if _panel.is_open:
					get_viewport().set_input_as_handled()
				return
		get_viewport().set_input_as_handled()
	elif _panel.is_open:
		get_viewport().set_input_as_handled()


func _toggle_panel() -> void:
	if not _panel.is_open and hud.is_any_modal_open():
		return
	_panel.set_open(not _panel.is_open)
	if _panel.is_open:
		_panel.class_page.refresh(player)
	get_tree().paused = _panel.is_open or _frozen
	player.lock_combat_input(0.25)


func _toggle_frozen() -> void:
	if _panel.is_open or hud.is_menu_open():
		return
	_frozen = not _frozen
	_stepping = false
	get_tree().paused = _frozen


## Первое нажатие останавливает бой, дальше — по одному тику (1/60 с).
func _step_one_tick() -> void:
	if _panel.is_open or hud.is_menu_open():
		return
	if not _frozen:
		_toggle_frozen()
		return
	_stepping = true
	get_tree().paused = false


func _wants_cursor() -> bool:
	if _panel != null and _panel.is_open:
		return true
	if _frozen:
		return hud.is_menu_open() or _is_player_dead()
	return super()


func _on_speed_changed(value: float) -> void:
	_base_time_scale = value
	_end_hit_stop()


func _refresh_hint() -> void:
	var line := "F1 — панель тестов     F3 — %s" % ("спрайты" if use_placeholders else "фигуры")
	var active: Array[String] = []
	if _frozen:
		active.append("СТОП: F10 — следующий кадр, F9 — дальше")
	if _panel.speed < 1.0:
		active.append("скорость %d%%" % int(_panel.speed * 100.0))
	if _panel.immortal.button_pressed:
		active.append("бессмертие")
	match _panel.drill_mode:
		EnemyBase2D.Drill.STAND:
			active.append("враги стоят")
		EnemyBase2D.Drill.GUARD:
			active.append("враги в защите")
		EnemyBase2D.Drill.ATTACK:
			active.append("враги повторяют удар")
	_hint.text = line if active.is_empty() else line + "\n" + " · ".join(active)


# ================================================================ герой

func _apply_hero_cheats() -> void:
	var cores := player.cores
	cores.hp_floor = 1.0 if _panel.immortal.button_pressed else 0.0
	if _panel.endless_focus.button_pressed:
		cores.focus = cores.max_focus
		cores.is_focus_depleted = false
	if _panel.endless_core.button_pressed:
		cores.focus_core = cores.max_focus
	if _panel.endless_dodge.button_pressed:
		cores.refund_dodge_charge(cores.max_dodge_charges)
	if _panel.endless_belt.button_pressed:
		for item in cores.belt_items:
			item["charges"] = int(item.get("max_charges", 1))


func _on_class_requested(action: String, id: String) -> void:
	var cores := player.cores
	match action:
		"style":
			player.apply_class_style(id)
		"weapon":
			player.interrupt_action()
			player.equip_weapon(id)
		"equip_q":
			player.loadout.equip_skill("q", id)
		"equip_e":
			player.loadout.equip_skill("e", id)
		"relic":
			if id != "" and not cores.relics_owned.has(id):
				cores.relics_owned.append(id)
			player.loadout.equip_relic(id)
		"points":
			cores.skill_points += 5
		"node":
			if cores.learned_nodes.has(id):
				cores.learned_nodes.erase(id)
			else:
				cores.learned_nodes.append(id)
		"reset":
			cores.learned_nodes = SkillTrees2D.get_start_nodes()
		"learn_all":
			for soul_id: String in SkillTrees2D.TREES:
				for node: Dictionary in SkillTrees2D.get_nodes(soul_id):
					if not cores.learned_nodes.has(str(node["id"])):
						cores.learned_nodes.append(str(node["id"]))
	if action in ["node", "reset", "learn_all"]:
		player.loadout.rebuild_skills()
		player.skills_changed.emit()
	_panel.class_page.refresh(player)


func _on_status_requested(on_hero: bool, status_id: String) -> void:
	if on_hero:
		if status_id == "clear":
			player.cores.clear_statuses_and_buffs()
		elif not _is_player_dead():
			player.force_status(status_id)
		return
	for enemy in _watched_enemies():
		if status_id == "clear":
			(enemy as EnemyBase2D).clear_statuses()
		else:
			(enemy as EnemyBase2D).force_status(status_id)


func _apply_view() -> void:
	_watch.show_numbers = _panel.show_numbers.button_pressed
	_watch.set_log_shown(_panel.show_log.button_pressed)
	_watch.set_windows_shown(_panel.show_windows.button_pressed)


func _go_to_zone(zone_name: String) -> void:
	if duel.is_busy() or _is_player_dead():
		hud.show_toast("Сначала закончи дуэль с Тенью", Color(0.95, 0.72, 0.35))
		return
	player.interrupt_action()
	player.targeting.reset()
	player.velocity = Vector2.ZERO
	player.global_position = (arena as SandboxLevel2D).zone_position(zone_name)
	player.reset_physics_interpolation()
	screen.snap_camera_to(player.global_position)
	_toggle_panel()


## Пробная дуэль: стиль Тени на выбор, после боя герой там же и ничего не потерял.
func _on_shadow_requested(style_id: String) -> void:
	if duel.is_busy() or _is_player_dead():
		hud.show_toast("Дуэль уже идёт", Color(0.95, 0.72, 0.35))
		return
	_toggle_panel()
	duel.start_training(style_id if style_id != "" else player.defense_style)


# ================================================================ враги

## Враги мира, а в астрале — одна Тень.
func _watched_enemies() -> Array[Node2D]:
	if duel.shadow != null:
		return [duel.shadow]
	return all_enemies()


func all_enemies() -> Array[Node2D]:
	var out := super()
	out.append_array(_extra_knights)
	return out


func is_in_combat() -> bool:
	if super():
		return true
	return not _is_player_dead() and _extra_knights.any(func(k: EnemyKnight2D) -> bool: return k.is_alerted and not k.is_dead())


func set_world_frozen(frozen: bool) -> void:
	super(frozen)
	for knight in _extra_knights:
		knight.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT


func respawn_enemies(revive_boss: bool = false) -> void:
	super(revive_boss)
	for knight in _extra_knights:
		knight.reset_enemy()


## Новый враг перед героем.
func spawn_enemy(enemy_id: String) -> void:
	if duel.is_busy():
		hud.show_toast("Во время дуэли с Тенью врагов вызвать нельзя", Color(0.95, 0.72, 0.35))
		return
	var enemy := (SandboxPanel2D.ENEMIES[enemy_id]["scene"] as PackedScene).instantiate() as Node2D
	enemy.position = arena.y_sort_root.to_local(_free_spot_near_hero())
	arena.y_sort_root.add_child(enemy)
	if enemy is EnemyMob2D:
		mobs.append(enemy as EnemyMob2D)
		_connect_mob(enemy as EnemyMob2D)
	else:
		var knight := enemy as EnemyKnight2D
		_extra_knights.append(knight)
		knight.player_ref = player
		knight.boss_engaged.connect(hud.notify_combat_activity.bind(3.5))
		knight.boss_died.connect(_on_extra_knight_died.bind(knight))
	_apply_graphics()
	_apply_drill()


## Вызванный Рыцарь — обычный враг: награда есть, экрана победы нет.
func _on_extra_knight_died(knight: EnemyKnight2D) -> void:
	player.cores.gold += knight.gold_reward
	player.on_enemy_vanquished(knight.killed_by_execution)


## Ближайшее свободное место: сначала перед героем, потом по сторонам и дальше.
func _free_spot_near_hero() -> Vector2:
	for distance: float in [SPAWN_DISTANCE, SPAWN_DISTANCE + 35.0, SPAWN_DISTANCE - 35.0]:
		for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
			var spot := player.global_position + IsoMath.screen_dir_to_iso_velocity(player._facing.rotated(turn), distance)
			if arena.is_walkable_world(spot) and all_enemies().all(func(e: Node2D) -> bool:
				return bool(e.call("is_dead")) or IsoMath.iso_distance(e.global_position, spot) > SPAWN_GAP
			):
				return spot
	return player.global_position + IsoMath.screen_dir_to_iso_velocity(player._facing, SPAWN_DISTANCE)


## Пустая площадка: вызванных удаляем, врагов из сцены уровня откладываем.
func clear_enemies() -> void:
	if duel.is_busy():
		hud.show_toast("Сначала закончи дуэль с Тенью", Color(0.95, 0.72, 0.35))
		return
	_remove_all_enemies()


func _remove_all_enemies() -> void:
	stop_fight()
	for enemy in all_enemies():
		player.forget_enemy(enemy)
		if enemy is EnemyMob2D:
			_squad_director.unregister_mob(enemy)
		arena.y_sort_root.remove_child(enemy)
		if not _level_enemies.has(enemy):
			_free_stored_rig(enemy)
			enemy.queue_free()
	mobs.clear()
	_extra_knights.clear()
	boss = null


## Враги как в сцене уровня, герой на старте. Стиль, навыки и настройки панели остаются.
func restart() -> void:
	duel.abort()
	_restore_level_enemies()
	respawn_after_death()
	respawn_enemies(true)


func full_reset_world() -> void:
	duel.abort()
	_restore_level_enemies()
	super()


func _restore_level_enemies() -> void:
	if _level_enemies.is_empty():
		return  # Самый первый запуск: враги уже стоят в сцене.
	_remove_all_enemies()
	for enemy in _level_enemies:
		arena.y_sort_root.add_child(enemy)
		if enemy is EnemyMob2D:
			mobs.append(enemy as EnemyMob2D)
			_squad_director.register_mob(enemy)
		else:
			boss = enemy as EnemyKnight2D
	_apply_graphics()
	_apply_drill()


## Раздать врагам задание с панели. Манекены героя не видят, их задание не касается.
func _apply_drill() -> void:
	for enemy in all_enemies():
		var id := ""
		if enemy is EnemyKnight2D:
			id = "AshKnight"
		elif enemy is EnemyMob2D:
			id = (enemy as EnemyMob2D).archetype.capitalize()
		else:
			continue  # Тень дерётся по-своему.
		(enemy as EnemyBase2D).drill_attack = _panel.selected_attack(id)
		(enemy as EnemyBase2D).drill_mode = _panel.drill_mode


# ================================================================ фигуры вместо спрайтов

## Тень удаляется вместе с фигурой, её снятый спрайт освобождаем сами.
func _on_shadow_leaving(shadow: ShadowDuelist2D) -> void:
	_free_stored_rig(shadow)


func _free_stored_rig(actor: Variant) -> void:
	if actor == null or not _stored_rigs.has(actor):
		return
	var stored: Variant = _stored_rigs[actor]
	_stored_rigs.erase(actor)
	if stored != null and is_instance_valid(stored):
		var n := stored as Node
		if n.get_parent() == null:
			n.free()
		else:
			n.queue_free()


func _prune_stored_rigs() -> void:
	var stale: Array = []
	for key: Variant in _stored_rigs.keys():
		if key == null or not is_instance_valid(key):
			stale.append(key)
	for key in stale:
		_free_stored_rig(key)


## Единственное место, где механика встречается с графикой: меняем rig, больше ничего.
func _apply_graphics() -> void:
	_prune_summons()
	_prune_stored_rigs()
	var actors: Array[Node2D] = [player]
	actors.append_array(all_enemies())
	for s in summons:
		if s is Node2D and is_instance_valid(s):
			actors.append(s as Node2D)
	for actor in actors:
		if actor == null or not is_instance_valid(actor) or actor.is_queued_for_deletion():
			continue
		if use_placeholders:
			_show_placeholder(actor)
		else:
			_show_sprites(actor)


func _on_summon_spawned(_soldier: SoulSoldier2D) -> void:
	_apply_graphics()


func _on_summon_died(soldier: SoulSoldier2D) -> void:
	_free_stored_rig(soldier)
	super(soldier)


func clear_summons() -> void:
	for s in summons:
		_free_stored_rig(s)
	super()


func dismiss_summon_list(list: Array) -> void:
	for s in list:
		_free_stored_rig(s)
	super(list)


func _show_placeholder(actor: Node2D) -> void:
	var old_v: Variant = actor.get("rig")
	if old_v == null or not is_instance_valid(old_v) or not (old_v is SpriteRig2D) or old_v is PlaceholderRig2D:
		return
	var old := old_v as SpriteRig2D
	var ph := PlaceholderRig2D.new()
	ph.name = "PlaceholderRig"
	ph.body_height = BOSS_HEIGHT if actor is EnemyKnight2D else HERO_HEIGHT
	ph.body_radius = 9.0 if actor is EnemyKnight2D else 7.0
	ph.is_ally_body = actor is SoulSoldier2D
	ph.setup(old.body_asset, not (actor is Player2D) and not (actor is SoulSoldier2D))
	ph.set_class_tint(old.class_tint)
	ph.set_pose("idle", old._facing)
	actor.remove_child(old)
	_stored_rigs[actor] = old
	_show_shadow_telegraph(actor, false)
	actor.add_child(ph)
	actor.set("rig", ph)
	if actor is SoulSoldier2D:
		(actor as SoulSoldier2D).apply_soul_visuals()


func _show_sprites(actor: Node2D) -> void:
	if not _stored_rigs.has(actor):
		return
	var ph_v: Variant = actor.get("rig")
	var old_v: Variant = _stored_rigs[actor]
	_stored_rigs.erase(actor)
	if old_v == null or not is_instance_valid(old_v) or not (old_v is SpriteRig2D):
		return
	var old := old_v as SpriteRig2D
	_show_shadow_telegraph(actor, true)
	actor.add_child(old)
	actor.set("rig", old)
	if ph_v != null and is_instance_valid(ph_v) and ph_v is PlaceholderRig2D:
		var ph := ph_v as PlaceholderRig2D
		# Оружие и класс могли смениться, пока спрайты были сняты.
		if actor is Player2D:
			old.equip_weapon(ph._weapon_tag if ph._weapon_tag != "" else old._weapon_tag, ph._offhand_tag)
			old.set_class_tint(ph.class_tint)
		elif actor is SoulSoldier2D:
			(actor as SoulSoldier2D).apply_soul_visuals()
		old.set_pose("idle", ph._facing)
		if ph.get_parent() == actor:
			actor.remove_child(ph)
		ph.queue_free()


## У Тени в игре своя разметка удара. Рядом с фигурами она была бы второй шкалой.
func _show_shadow_telegraph(actor: Node2D, shown: bool) -> void:
	var telegraph := actor.get_node_or_null("TelegraphPixels") as Node2D
	if telegraph != null:
		telegraph.visible = shown


func _tick_dummy(d: EnemyMob2D) -> void:
	if d.is_dead():
		d.reset_enemy()
	elif d.hp < d.max_hp * 0.35:
		d.hp = d.max_hp
	if IsoMath.iso_distance(d.global_position, player.global_position) > 130.0:
		d.is_alerted = false
