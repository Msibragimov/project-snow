class_name Prototype2DMain
extends Node

const RES_HIGH := Vector2i(480, 270)
const RES_LOW := Vector2i(320, 180)
const MVP_LEVEL_SCENE := preload("res://scenes/world/mvp_level.tscn")
const HUD_SCENE_PATH := "res://scenes/ui/hud_2d.tscn"

var _current_res: Vector2i = RES_HIGH
var _viewport_clip: Control
var _sub_viewport: SubViewport
var _display_rect: TextureRect

var _arena: Arena2D
var _camera: Camera2D
var _player: Player2D
var _enemy: EnemyKnight2D
var _mobs: Array[EnemyMob2D] = []
var _sfx: SfxSynth
var _hud: Hud2D

var _raw_cam_pos: Vector2 = Vector2.ZERO
var _subpixel_offset: Vector2 = Vector2.ZERO
var _shake_amount: float = 0.0
var _shake_timer: float = 0.0
var _hit_stop_timer: float = 0.0
var _boss_fight_active: bool = false
var _rng := RandomNumberGenerator.new()

var _screenshot_path: String = ""
var _screenshot_frames: int = 0


var _hud_ready_for_hints: bool = false


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_parse_cli_args()
	_build_render_pipeline()
	_build_world_and_entities()
	_build_hud()
	_full_reset_world()
	_hud_ready_for_hints = true


func _parse_cli_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_screenshot_path = arg.substr("--screenshot=".length())


func _build_render_pipeline() -> void:
	var bg := get_node_or_null("Backdrop") as ColorRect
	if bg == null:
		bg = ColorRect.new()
		bg.name = "Backdrop"
		bg.color = Color(0.02, 0.025, 0.04)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg)

	_viewport_clip = get_node_or_null("ViewportClip") as Control
	if _viewport_clip == null:
		_viewport_clip = Control.new()
		_viewport_clip.name = "ViewportClip"
		_viewport_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
		_viewport_clip.clip_contents = true
		_viewport_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_viewport_clip)

	_sub_viewport = _viewport_clip.get_node_or_null("SubViewport") as SubViewport
	if _sub_viewport == null:
		_sub_viewport = SubViewport.new()
		_sub_viewport.name = "SubViewport"
		_sub_viewport.size = _current_res
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_sub_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		_sub_viewport.snap_2d_transforms_to_pixel = true
		_sub_viewport.snap_2d_vertices_to_pixel = true
		_sub_viewport.physics_object_picking = false
		_viewport_clip.add_child(_sub_viewport)
	else:
		_sub_viewport.size = _current_res

	_display_rect = _viewport_clip.get_node_or_null("DisplayRect") as TextureRect
	if _display_rect == null:
		_display_rect = TextureRect.new()
		_display_rect.name = "DisplayRect"
		_display_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_display_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_display_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_display_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_viewport_clip.add_child(_display_rect)
	_display_rect.texture = _sub_viewport.get_texture()


func _build_world_and_entities() -> void:
	_sfx = get_node_or_null("SfxSynth") as SfxSynth
	if _sfx == null:
		_sfx = SfxSynth.new()
		_sfx.name = "SfxSynth"
		add_child(_sfx)

	_arena = _sub_viewport.get_node_or_null("MvpLevel") as Arena2D
	if _arena == null:
		_arena = MVP_LEVEL_SCENE.instantiate() as Arena2D
		_arena.name = "MvpLevel"
		_sub_viewport.add_child(_arena)

	_camera = _sub_viewport.get_node_or_null("IsoPixelCamera2D") as Camera2D
	if _camera == null:
		_camera = Camera2D.new()
		_camera.name = "IsoPixelCamera2D"
		_camera.enabled = true
		_camera.ignore_rotation = true
		_sub_viewport.add_child(_camera)

	# Discover entities placed visually in scenes/world/mvp_level.tscn!
	_player = _arena.get_player_node()
	if _player == null:
		var pl_scene := load("res://scenes/entities/player.tscn") as PackedScene
		_player = pl_scene.instantiate() as Player2D
		_arena.y_sort_root.add_child(_player)
	_player.sfx = _sfx

	_enemy = _arena.get_boss_node()
	if _enemy != null:
		_enemy.sfx = _sfx
		_enemy.player_ref = _player
		_enemy.boss_engaged.connect(func() -> void:
			if _hud != null:
				_hud.notify_combat_activity(3.5)
		)
		_enemy.boss_died.connect(_on_boss_died)

	_mobs = _arena.get_mob_nodes()
	for mob in _mobs:
		mob.sfx = _sfx
		mob.player_ref = _player
		mob.mob_alerted.connect(func() -> void:
			if _hud != null:
				_hud.notify_combat_activity(3.5)
		)
		mob.mob_died.connect(_on_mob_died)
		mob.projectile_fired.connect(func(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float) -> void:
			_spawn_projectile(tag, origin, dir, 210.0, dmg, pos_dmg, false, Color.WHITE, mob)
		)

	_player.hit_stop_requested.connect(_on_hit_stop_requested)
	_player.player_died.connect(_on_player_died)
	_player.combat_activity.connect(func() -> void:
		if _hud != null:
			_hud.notify_combat_activity(3.0)
	)
	_player.weapon_changed.connect(func(w: WeaponDb2D.WeaponDef) -> void:
		if _hud != null:
			_hud.set_weapon_info(w, not _hud_ready_for_hints)
	)
	_player.hot_interrupted.connect(func() -> void:
		if _hud != null:
			_hud.trigger_hot_break_flash()
	)
	_player.toast_requested.connect(func(msg: String, tint: Color) -> void:
		if _hud != null:
			_hud.show_toast(msg, tint)
	)
	_player.belt_changed.connect(func() -> void:
		if _hud != null and _hud_ready_for_hints:
			_hud.notify_belt_changed(_player)
	)
	_player.skills_changed.connect(func() -> void:
		if _hud != null and _hud_ready_for_hints:
			_hud.notify_skills_changed(_player)
	)
	_player.player_projectile_requested.connect(func(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float, tint: Color) -> void:
		_spawn_projectile(tag, origin, dir, 240.0, dmg, pos_dmg, true, tint)
	)


func _build_hud() -> void:
	_hud = get_node_or_null("Hud2D") as Hud2D
	if _hud == null:
		if ResourceLoader.exists(HUD_SCENE_PATH):
			var hud_ps := load(HUD_SCENE_PATH) as PackedScene
			_hud = hud_ps.instantiate() as Hud2D
		else:
			_hud = Hud2D.new()
		_hud.name = "Hud2D"
		add_child(_hud)

	_hud.set_resolution_label(_current_res.x, _current_res.y)
	_hud.set_weapon_info(_player.current_weapon, true)
	_hud.restart_requested.connect(_on_restart_requested)
	_hud.full_reset_requested.connect(_full_reset_world)
	_hud.toggle_resolution_requested.connect(_toggle_resolution)
	_hud.bonfire_rest_requested.connect(_on_bonfire_rest_requested)
	_hud.bonfire_closed.connect(func() -> void:
		if _player != null:
			_player.set_resting_pose(false)
			_player.lock_combat_input(0.22)
	)
	_hud.merchant_closed.connect(func() -> void:
		if _player != null:
			_player.lock_combat_input(0.22)
	)
	_hud.pause_closed.connect(func() -> void:
		if _player != null:
			_player.lock_combat_input(0.18)
	)
	_hud.inventory_use_item_requested.connect(_on_inventory_use_item_requested)
	_hud.weapon_equip_requested.connect(func(weapon_id: String) -> void:
		if _player != null:
			_player.equip_weapon(weapon_id)
	)
	_hud.merchant_buy_requested.connect(_on_merchant_buy_requested)


func _spawn_projectile(
	tag: String,
	origin: Vector2,
	dir: Vector2,
	speed: float,
	dmg: float,
	pos_dmg: float,
	from_player: bool,
	tint: Color,
	shooter: Node2D = null
) -> void:
	var proj := Projectile2D.new()
	proj.add_to_group("projectile")
	_arena.y_sort_root.add_child(proj)
	proj.setup(tag, origin, dir, speed, dmg, pos_dmg, from_player, _arena, _player, _sfx, tint, shooter)


func _clear_projectiles() -> void:
	for p in get_tree().get_nodes_in_group("projectile"):
		if is_instance_valid(p):
			p.queue_free()


func _is_in_combat() -> bool:
	if _player == null or _player._state == Player2D.State.DEAD:
		return false
	if _enemy != null and _enemy.is_alerted and not _enemy.is_dead():
		return true
	for m in _mobs:
		if is_instance_valid(m) and m.is_alerted and not m.is_dead():
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if not get_tree().paused and _player != null and _player._state != Player2D.State.DEAD and not _player.is_resting:
				if _hud == null or (not _hud.is_bonfire_open() and not _hud.is_merchant_open() and not _hud.is_match_ended()):
					var shift_down := mb.shift_pressed or Input.is_action_pressed("sprint")
					_player.handle_mouse_wheel(mb.button_index, shift_down)
					get_viewport().set_input_as_handled()
					return
	if event.is_action_pressed("toggle_pixel_res"):
		_toggle_resolution()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and _hud != null:
		if _hud.is_bonfire_open():
			_hud.close_bonfire_menu()
			get_viewport().set_input_as_handled()
			return
		if _hud.is_merchant_open():
			_hud.close_merchant_menu()
			get_viewport().set_input_as_handled()
			return
		if not get_tree().paused and not _hud.is_match_ended() and _player != null and _player._state != Player2D.State.DEAD:
			var in_c := _is_in_combat()
			var nearest := _arena.get_nearest_interactable(_player.global_position, in_c, _enemy != null and not _enemy.is_dead())
			if not nearest.is_empty():
				_execute_interact(nearest, in_c)
				get_viewport().set_input_as_handled()


func _execute_interact(nearest: Dictionary, in_c: bool) -> void:
	var kind := str(nearest.get("kind", ""))
	var wi_node: WorldInteractable2D = nearest.get("node", null) as WorldInteractable2D
	match kind:
		"bonfire":
			if in_c:
				_hud.show_toast("Нельзя отдыхать у костра в бою", Color(0.95, 0.72, 0.35))
			else:
				_open_bonfire()
		"merchant":
			if in_c:
				_hud.show_toast("Торговец не станет говорить во время боя", Color(0.95, 0.72, 0.35))
			else:
				_player.lock_combat_input(0.22)
				_hud.open_merchant_menu(_player)
		"lever":
			_arena.open_shortcut()
			if _sfx != null:
				_sfx.play("bonfire_rest", 0.05, -2.0)
			_hud.show_toast("Решётка-шорткат к Святилищу открыта!", Color(0.98, 0.84, 0.38), 3.4)
		"shortcut_gate":
			if _sfx != null:
				_sfx.play("block_thud", 0.05, -4.0)
			_hud.show_toast("Решётка заперта. Открывается с другой стороны.", Color(0.84, 0.84, 0.90))
		"chest":
			_arena.open_chest(wi_node)
			var rewards: Dictionary = nearest.get("data", {})
			if rewards.is_empty():
				rewards = {"relic": true, "ash_resin": 2, "gold": 45}
			var loot_str := _player.cores.add_loot(rewards)
			if _sfx != null:
				_sfx.play("item_use", 0.04, -1.0)
			_hud.show_toast("Сундук открыт: " + loot_str, Color(0.56, 0.88, 1.0), 4.0)
		"fog_gate":
			if in_c:
				_hud.show_toast("Сначала оторвись от преследования", Color(0.95, 0.72, 0.35))
			else:
				_player.global_position = _arena.boss_entry_inside_pos
				_boss_fight_active = true
				_arena.set_fog_gate_locked(true)
				if _sfx != null:
					_sfx.play("bonfire_rest", 0.05, -4.0)
				_hud.show_toast("Двор Вечного Пепла — Страж Пепла", Color(0.96, 0.72, 0.36))
		"rune_stone":
			if _sfx != null:
				_sfx.play("ui_click", 0.04, -5.0)
			var data_dict: Dictionary = nearest.get("data", {})
			_hud.show_toast(str(data_dict.get("text", "")), Color(0.96, 0.88, 0.62), 4.8)
		"loot_drop":
			_arena.collect_loot_node(str(nearest.get("id", "")), wi_node)
			var rewards_l: Dictionary = nearest.get("data", {})
			var got_str := _player.cores.add_loot(rewards_l)
			if _sfx != null:
				_sfx.play("item_use", 0.05, -2.0)
			_hud.show_toast("Подобрано: " + got_str, Color(0.76, 0.92, 1.0), 3.2)
		"gold_pouch":
			var pdata: Dictionary = nearest.get("data", {})
			var amt := int(pdata.get("amount", 0))
			_player.cores.gold += amt
			_arena.clear_gold_pouch()
			if _sfx != null:
				_sfx.play("item_use", 0.05, -1.0)
			_hud.show_toast("Возвращено Золото: +%d" % amt, Color(1.0, 0.86, 0.36), 3.2)


func _open_bonfire() -> void:
	if _player == null or _hud == null:
		return
	_player.lock_combat_input(0.22)
	_player.set_resting_pose(true)
	_hud.open_bonfire_menu(_player)


func _on_bonfire_rest_requested() -> void:
	if _player == null or _hud == null:
		return
	_player.cores.rest_at_bonfire()
	_boss_fight_active = false
	_clear_projectiles()
	if _sfx != null:
		_sfx.play("bonfire_rest", 0.04, -2.0)
	_respawn_enemies()
	_hud.clear_outcome()
	_hud.refresh_bonfire_menu(_player)
	_hud.show_toast("Отдых завершён: Шкалы 100%, все Ядра ≥ 50%, мир обновлён", Color(1.0, 0.78, 0.36))


func _on_inventory_use_item_requested(item_id: String) -> void:
	if _player == null:
		return
	_player.lock_combat_input(0.18)
	_player.request_use_item_from_inventory(item_id)


func _respawn_enemies() -> void:
	for mob in _mobs:
		if is_instance_valid(mob):
			mob.reset_enemy()
	if _enemy != null and is_instance_valid(_enemy) and not _enemy.is_dead():
		_enemy.reset_enemy()
		_arena.set_fog_gate_locked(true)


func _on_merchant_buy_requested(item_id: String) -> void:
	if _player == null or _hud == null:
		return
	var res := _player.cores.buy_merchant_item(item_id)
	if bool(res.get("ok", false)):
		if _sfx != null:
			_sfx.play("item_use", 0.05, -3.0)
		_hud.refresh_merchant_menu(_player)
		_hud.show_toast(str(res.get("msg", "")), Color(0.98, 0.84, 0.38))
	else:
		if _sfx != null:
			_sfx.play("ui_click", 0.04, -5.0)
		_hud.show_toast(str(res.get("msg", "")), Color(0.95, 0.42, 0.38))


func _process(delta: float) -> void:
	if _hit_stop_timer > 0.0:
		_hit_stop_timer -= delta / maxf(Engine.time_scale, 0.001)
		if _hit_stop_timer <= 0.0:
			Engine.time_scale = 1.0

	var screen_rect := _layout_display_rect()
	var in_c := _is_in_combat()

	if _player != null:
		_player.in_combat = in_c
		var in_ice := _arena != null and _arena.is_in_ice_water(_player.global_position)
		_player.in_ice_water = in_ice
		if not get_tree().paused and in_ice:
			_player.apply_environment_frost(delta)

	if not get_tree().paused and _player != null and _camera != null:
		var win_mouse := get_viewport().get_mouse_position()
		var vp_mouse := Vector2(
			((win_mouse.x - screen_rect.position.x) / maxf(screen_rect.size.x, 1.0)) * float(_current_res.x),
			((win_mouse.y - screen_rect.position.y) / maxf(screen_rect.size.y, 1.0)) * float(_current_res.y)
		)
		_player.aim_screen_pos = _camera.get_canvas_transform().affine_inverse() * vp_mouse

		var focus := _player.global_position + Vector2(0.0, -14.0)
		if _player.lock_on_target != null and is_instance_valid(_player.lock_on_target) and not bool(_player.lock_on_target.call("is_dead")):
			focus = focus.lerp(_player.lock_on_target.global_position + Vector2(0.0, -14.0), 0.32)
		elif _screenshot_path != "" and _arena != null:
			focus = focus.lerp(_arena.altar_world_pos + Vector2(0.0, -14.0), 0.35)

		_update_camera_snapped(focus, delta)

	if _hud != null:
		var enemies_list: Array[Node2D] = []
		for m in _mobs:
			if is_instance_valid(m):
				enemies_list.append(m)
		if _enemy != null and is_instance_valid(_enemy):
			enemies_list.append(_enemy)

		var nearest := _arena.get_nearest_interactable(_player.global_position, in_c, _enemy != null and not _enemy.is_dead()) if (_player != null and _arena != null) else {}
		var pouch := _arena.get_gold_pouch_info() if _arena != null else {}
		_hud.update_state(delta, _player, enemies_list, _camera, _current_res, screen_rect, nearest, pouch)

	if _screenshot_path != "":
		_screenshot_frames += 1
		if _screenshot_frames >= 24:
			var img := get_viewport().get_texture().get_image()
			img.save_png(_screenshot_path)
			_screenshot_path = ""
			get_tree().quit()


func _update_camera_snapped(target_pos: Vector2, delta: float) -> void:
	_raw_cam_pos = _raw_cam_pos.lerp(target_pos, clampf(delta * 9.0, 0.0, 1.0))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer <= 0.0:
			_shake_amount = 0.0

	var shake_vec := Vector2.ZERO
	if _shake_amount > 0.01:
		shake_vec = Vector2(
			_rng.randf_range(-_shake_amount, _shake_amount),
			_rng.randf_range(-_shake_amount, _shake_amount)
		)

	var desired := _raw_cam_pos + shake_vec
	var snapped := desired.round()
	_camera.global_position = snapped
	_subpixel_offset = snapped - desired


func _layout_display_rect() -> Rect2:
	var win_size := get_viewport().get_visible_rect().size
	var scale_factor := maxf(win_size.x / float(_current_res.x), win_size.y / float(_current_res.y))
	var tex_size := Vector2(_current_res) * scale_factor
	var base_pos := (win_size - tex_size) * 0.5
	_display_rect.position = base_pos + _subpixel_offset * scale_factor
	_display_rect.size = tex_size
	return Rect2(_display_rect.position, _display_rect.size)


func _toggle_resolution() -> void:
	_current_res = RES_LOW if _current_res == RES_HIGH else RES_HIGH
	_sub_viewport.size = _current_res
	if _hud != null:
		_hud.set_resolution_label(_current_res.x, _current_res.y)


func _on_restart_requested() -> void:
	_respawn_after_death()


func _respawn_after_death() -> void:
	Engine.time_scale = 1.0
	_hit_stop_timer = 0.0
	_boss_fight_active = false
	_clear_projectiles()
	if _hud != null and _hud.is_bonfire_open():
		_hud.close_bonfire_menu()
	if _hud != null and _hud.is_merchant_open():
		_hud.close_merchant_menu()
	_player.respawn_at_bonfire(_arena.player_spawn_pos)
	_respawn_enemies()
	_raw_cam_pos = _arena.player_spawn_pos + Vector2(0.0, -14.0)
	_camera.global_position = _raw_cam_pos.round()
	_subpixel_offset = Vector2.ZERO
	_hud.clear_outcome()


func _full_reset_world() -> void:
	Engine.time_scale = 1.0
	_hit_stop_timer = 0.0
	_boss_fight_active = false
	_clear_projectiles()
	if _hud != null and _hud.is_bonfire_open():
		_hud.close_bonfire_menu()
	if _hud != null and _hud.is_merchant_open():
		_hud.close_merchant_menu()
	_arena.reset_full_world()
	_player.reset_vessel(_arena.player_spawn_pos)
	for mob in _mobs:
		if is_instance_valid(mob):
			mob.reset_enemy()
	if _enemy != null and is_instance_valid(_enemy):
		_enemy.reset_enemy()
		_arena.set_fog_gate_locked(true)
	_raw_cam_pos = _arena.player_spawn_pos + Vector2(0.0, -14.0)
	_camera.global_position = _raw_cam_pos.round()
	_subpixel_offset = Vector2.ZERO
	_hud.clear_outcome()


func _on_hit_stop_requested(duration: float, shake_amount: float) -> void:
	_hit_stop_timer = maxf(_hit_stop_timer, duration)
	Engine.time_scale = 0.05
	_shake_amount = maxf(_shake_amount, shake_amount)
	_shake_timer = maxf(_shake_timer, 0.14)


func _on_mob_died(_mob: EnemyMob2D, gold_reward: int, _world_pos: Vector2) -> void:
	if _player != null:
		_player.cores.gold += gold_reward
	if _hud != null:
		_hud.show_toast("+%d Золота" % gold_reward, Color(0.98, 0.84, 0.38), 1.8)


func _on_boss_died() -> void:
	_boss_fight_active = false
	_arena.clear_fog_gate()
	if _player != null:
		_player.cores.gold += _enemy.gold_reward if _enemy != null else 150
	_hud.show_outcome(true)


func _on_player_died() -> void:
	_boss_fight_active = false
	if _player != null and _arena != null:
		if _player.cores.gold > 0:
			_arena.spawn_gold_pouch(_player.global_position, _player.cores.gold)
			_player.cores.gold = 0
		else:
			_arena.clear_gold_pouch()
	_hud.show_outcome(false)
