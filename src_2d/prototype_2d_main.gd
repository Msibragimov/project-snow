class_name Prototype2DMain
extends Node

const RES_HIGH := Vector2i(480, 270)
const RES_LOW := Vector2i(320, 180)
const MVP_LEVEL_SCENE := preload("res://scenes/world/mvp_level.tscn")
const HUD_SCENE_PATH := "res://scenes/ui/hud_2d.tscn"
## Уровень запуска. Пусто или "mvp" — старый MvpLevel из сцены; иначе путь к сцене уровня.
## Командная строка перекрывает: `-- --level=mvp` или `-- --level=res://...tscn`.
@export_file("*.tscn") var level_scene_path: String = ""

var _current_res: Vector2i = RES_HIGH
var _viewport_clip: Control
var _sub_viewport: SubViewport
var _display_rect: TextureRect

var _arena: Arena2D
var _camera: Camera2D
var _player: Player2D
var _enemy: EnemyKnight2D
var _mobs: Array[EnemyMob2D] = []
var _squad_director: SquadDirector2D = SquadDirector2D.new()
var _sfx: SfxSynth
var _music: MusicLayers2D
# Направленный толчок камеры (пиксели мира), затухает пружиной.
var _cam_kick: Vector2 = Vector2.ZERO
var _hud: Hud2D

var _raw_cam_pos: Vector2 = Vector2.ZERO
# Точка фокуса камеры на двух последних тиках физики: камера в _process берёт
# промежуточное значение, совпадающее с тем, где интерполяция физики рисует игрока.
var _focus_prev: Vector2 = Vector2.ZERO
var _focus_curr: Vector2 = Vector2.ZERO
var _focus_valid: bool = false
# Целочисленный масштаб «пиксель мира → пиксели экрана» (вычисляется в _layout_display_rect).
var _pixel_scale: int = 1
var _subpixel_offset: Vector2 = Vector2.ZERO
var _shake_amount: float = 0.0
var _shake_timer: float = 0.0
var _hit_stop_timer: float = 0.0
var _boss_fight_active: bool = false
var _rng := RandomNumberGenerator.new()

var _screenshot_path: String = ""
var _screenshot_frames: int = 0
var _test_open_pause: bool = false


var _hud_ready_for_hints: bool = false

# --- Смерть → дуэль с Тенью в астрале (RULES.md «Костёр и смерть») ---
const ASTRAL_ORIGIN := Vector2(0.0, -6000.0)
const ASTRAL_ENTER_DELAY := 1.3
const ASTRAL_EXIT_DELAY := 1.5
const ASTRAL_MODULATE := Color(0.78, 0.72, 0.96, 1.0)
var _shadow_memory: ShadowMemory2D = ShadowMemory2D.new()
var _astral: AstralArena2D = null
var _shadow: ShadowDuelist2D = null
var _duel_active: bool = false
var _duel_origin: String = ""  # "death" — смерть в мире, "meditation" — Медитация у Костра
var _duel_return_pos: Vector2 = Vector2.ZERO
var _duel_gold: int = 0
var _duel_belt_snapshot: Dictionary = {}
var _duel_pending: String = ""  # "start" / "win" / "lose"
var _duel_pending_timer: float = 0.0
var _twilight: CanvasModulate = null
var _twilight_base: Color = Color.WHITE


func _ready() -> void:
	InputBindings2D.ensure_initialized()
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Фокус камеры снимаем после того, как игрок и враги сдвинулись в этом тике.
	process_physics_priority = 1000
	_parse_cli_args()
	_build_render_pipeline()
	_build_world_and_entities()
	_build_hud()
	_full_reset_world()
	_hud_ready_for_hints = true
	_sync_mouse_cursor_mode()


func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _parse_cli_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_screenshot_path = arg.substr("--screenshot=".length())
		elif arg == "--test-open-pause":
			_test_open_pause = true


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
	_viewport_clip.process_mode = Node.PROCESS_MODE_PAUSABLE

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
	_sub_viewport.process_mode = Node.PROCESS_MODE_PAUSABLE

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
	_music = MusicLayers2D.new()
	_music.name = "MusicLayers2D"
	add_child(_music)

	var want_level := level_scene_path
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			want_level = arg.substr(8)
	if want_level != "" and want_level != "mvp" and ResourceLoader.exists(want_level):
		var old_level := _sub_viewport.get_node_or_null("MvpLevel")
		if old_level != null:
			_sub_viewport.remove_child(old_level)
			old_level.free()
		_arena = (load(want_level) as PackedScene).instantiate() as Arena2D
		_arena.name = "MvpLevel"
		_sub_viewport.add_child(_arena)
	_arena = _sub_viewport.get_node_or_null("MvpLevel") as Arena2D
	if _arena == null:
		_arena = MVP_LEVEL_SCENE.instantiate() as Arena2D
		_arena.name = "MvpLevel"
		_sub_viewport.add_child(_arena)
	_arena.process_mode = Node.PROCESS_MODE_PAUSABLE

	_camera = _sub_viewport.get_node_or_null("IsoPixelCamera2D") as Camera2D
	if _camera == null:
		_camera = Camera2D.new()
		_camera.name = "IsoPixelCamera2D"
		_camera.enabled = true
		_camera.ignore_rotation = true
		_sub_viewport.add_child(_camera)
	# Камера двигается в _process по уже интерполированному фокусу, поэтому
	# собственная интерполяция физики ей не нужна (иначе она отставала бы на тик).
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.position_smoothing_enabled = false

	# Discover entities placed visually in scenes/world/mvp_level.tscn!
	_player = _arena.get_player_node()
	if _player == null:
		var pl_scene := load("res://scenes/entities/player.tscn") as PackedScene
		_player = pl_scene.instantiate() as Player2D
		_arena.y_sort_root.add_child(_player)
	_player.sfx = _sfx
	_shadow_memory.load_from_disk()
	_player.habit_memory = _shadow_memory
	_twilight = _arena.get_node_or_null("TwilightModulate") as CanvasModulate
	if _twilight != null:
		_twilight_base = _twilight.color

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
	_squad_director.clear()
	for mob in _mobs:
		mob.sfx = _sfx
		mob.player_ref = _player
		mob.arena_ref = _arena
		mob.squad_director = _squad_director
		_squad_director.register_mob(mob)
		mob.mob_alerted.connect(func() -> void:
			if _hud != null:
				_hud.notify_combat_activity(3.5)
		)
		mob.mob_died.connect(_on_mob_died)
		mob.projectile_fired.connect(func(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float) -> void:
			_spawn_projectile(tag, origin, dir, 350.0, dmg, pos_dmg, false, Color.WHITE, mob)
		)

	_player.hit_stop_requested.connect(_on_hit_stop_requested)
	_player.camera_kick_requested.connect(_on_camera_kick_requested)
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
	_player.player_projectile_requested.connect(func(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float, tint: Color, statuses: Array) -> void:
		var proj := _spawn_projectile(tag, origin, dir, 240.0, dmg, pos_dmg, true, tint)
		if proj != null:
			proj.statuses = statuses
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
			_player.lock_combat_input(0.25)
	)
	_hud.pause_opened.connect(func() -> void:
		if _player != null:
			_player.lock_combat_input(0.25)
	)
	_hud.pause_closed.connect(func() -> void:
		if _player != null:
			_player.lock_combat_input(0.25)
	)
	_hud.inventory_use_item_requested.connect(_on_inventory_use_item_requested)
	_hud.weapon_equip_requested.connect(func(weapon_id: String) -> void:
		if _player != null:
			_player.equip_weapon(weapon_id)
	)
	_hud.merchant_buy_requested.connect(_on_merchant_buy_requested)
	_hud.class_style_selected.connect(_on_class_style_selected)
	_hud.class_relic_selected.connect(_on_class_relic_selected)
	_hud.bonfire_meditate_requested.connect(_on_bonfire_meditate_requested)


func _on_class_style_selected(style_id: String) -> void:
	if _player == null:
		return
	_player.apply_class_style(style_id)
	if _hud != null:
		var prof := DefenseProfiles2D.get_profile(_player.defense_style)
		var soul := ClassLoadouts2D.get_soul(str(prof.get("soul", "warrior")))
		_hud.show_toast("%s — %s" % [str(soul.get("name", "")), str(prof.get("name", ""))], soul.get("tint", Color.WHITE))


## Меню C (только для разработки): Реликвия выдаётся и надевается сразу.
func _on_class_relic_selected(soul_id: String) -> void:
	if _player == null:
		return
	if soul_id != "" and not _player.cores.relics_owned.has(soul_id):
		_player.cores.relics_owned.append(soul_id)
	if _player.equip_relic(soul_id) and _hud != null:
		var rel := ClassLoadouts2D.get_relic(soul_id)
		_hud.show_toast(("Надета: %s" % str(rel.get("name", ""))) if soul_id != "" else "Реликвия снята", rel.get("tint", Color(0.8, 0.8, 0.86)))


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
) -> Projectile2D:
	var proj := Projectile2D.new()
	proj.add_to_group("projectile")
	_arena.y_sort_root.add_child(proj)
	proj.setup(tag, origin, dir, speed, dmg, pos_dmg, from_player, _arena, _player, _sfx, tint, shooter)
	return proj


func _clear_projectiles() -> void:
	for p in get_tree().get_nodes_in_group("projectile"):
		if is_instance_valid(p):
			p.queue_free()


func _is_in_combat() -> bool:
	if _player == null or _player._state == Player2D.State.DEAD:
		return false
	if _duel_active:
		return true
	if _enemy != null and _enemy.is_alerted and not _enemy.is_dead():
		return true
	for m in _mobs:
		if is_instance_valid(m) and m.is_alerted and not m.is_dead():
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not get_tree().paused and _player != null and _player._state != Player2D.State.DEAD and not _player.is_resting:
			if _hud == null or not _hud.is_any_modal_open():
				_player.handle_locked_mouse_motion((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if not get_tree().paused and _player != null and _player._state != Player2D.State.DEAD and not _player.is_resting:
				if _hud == null or not _hud.is_any_modal_open():
					var shift_down := mb.shift_pressed or Input.is_action_pressed("sprint")
					_player.handle_mouse_wheel(mb.button_index, shift_down)
					get_viewport().set_input_as_handled()
					return
	# F7 — старая клавиша плейтеста стилей: теперь открывает меню Души и Стиля (основная клавиша C).
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).physical_keycode == KEY_F7:
		if _player != null and _hud != null and not _hud.is_any_modal_open():
			_hud.open_class_menu(_player)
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
			_player.on_loot_gained()
			if _sfx != null:
				_sfx.play("item_use", 0.04, -1.0)
			_hud.show_toast("Сундук открыт: " + loot_str, Color(0.56, 0.88, 1.0), 4.0)
		"fog_gate":
			if in_c:
				_hud.show_toast("Сначала оторвись от преследования", Color(0.95, 0.72, 0.35))
			else:
				_player.global_position = _arena.boss_entry_inside_pos
				_player.reset_physics_interpolation()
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
			_player.on_loot_gained()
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
	_squad_director.reset()
	if _sfx != null:
		_sfx.play("bonfire_rest", 0.04, -2.0)
	_respawn_enemies()
	_hud.clear_outcome()
	_hud.refresh_bonfire_menu(_player)
	_hud.show_toast("Отдых завершён: ОЗ, ОК и Ядро ОЗ 100%, заряды Рывка и пояс обновлены", Color(1.0, 0.78, 0.36))


func _sync_mouse_cursor_mode() -> void:
	if DisplayServer.get_name() == "headless" or _screenshot_path != "":
		return
	var player_dead := _player != null and _player._state == Player2D.State.DEAD
	var menu_open: bool = (_hud != null and _hud.is_menu_open()) or get_tree().paused or player_dead
	var desired := Input.MOUSE_MODE_VISIBLE if menu_open else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != desired:
		Input.mouse_mode = desired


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


func _physics_process(_delta: float) -> void:
	if get_tree().paused or _player == null:
		return
	var f := _compute_camera_focus()
	if not _focus_valid:
		_focus_prev = f
		_focus_valid = true
	else:
		_focus_prev = _focus_curr
	_focus_curr = f


func _compute_camera_focus() -> Vector2:
	var focus := _player.global_position + Vector2(0.0, -14.0)
	if _player.lock_on_target != null and is_instance_valid(_player.lock_on_target) and not bool(_player.lock_on_target.call("is_dead")):
		focus = focus.lerp(_player.lock_on_target.global_position + Vector2(0.0, -14.0), 0.32)
	elif _screenshot_path != "" and _arena != null:
		focus = focus.lerp(_arena.altar_world_pos + Vector2(0.0, -14.0), 0.35)
	return focus


func _reset_cam_focus_history() -> void:
	_focus_valid = false
	if _player != null:
		_focus_curr = _compute_camera_focus()
		_focus_prev = _focus_curr


func _process(delta: float) -> void:
	_sync_mouse_cursor_mode()
	if get_tree().paused:
		if Engine.time_scale < 0.99:
			Engine.time_scale = 1.0
			_hit_stop_timer = 0.0
	elif _hit_stop_timer > 0.0:
		_hit_stop_timer -= delta / maxf(Engine.time_scale, 0.001)
		if _hit_stop_timer <= 0.0:
			Engine.time_scale = 1.0

	var screen_rect := _layout_display_rect()
	var in_c := _is_in_combat()
	if _music != null and _player != null:
		var mf := maxf(_player.cores.max_focus, 1.0)
		_music.update_music(delta / maxf(Engine.time_scale, 0.001), in_c and not get_tree().paused, _player.cores.focus / mf, _player.cores.focus_core / mf)

	if not get_tree().paused:
		_squad_director.tick(delta)
		_tick_duel_pending(delta / maxf(Engine.time_scale, 0.001))

	if _player != null:
		_player.in_combat = in_c
		var in_ice := _arena != null and _arena.is_in_ice_water(_player.global_position)
		_player.in_ice_water = in_ice
		if not get_tree().paused and in_ice:
			_player.apply_environment_frost(delta)

	if not get_tree().paused and _player != null and _camera != null:
		var focus := _compute_camera_focus()
		if _focus_valid:
			focus = _focus_prev.lerp(_focus_curr, Engine.get_physics_interpolation_fraction())
		_update_camera_snapped(focus, delta)

	if _hud != null:
		var enemies_list: Array[Node2D] = []
		for m in _mobs:
			if is_instance_valid(m):
				enemies_list.append(m)
		if _enemy != null and is_instance_valid(_enemy):
			enemies_list.append(_enemy)
		if _shadow != null and is_instance_valid(_shadow):
			enemies_list.append(_shadow)

		var nearest := _arena.get_nearest_interactable(_player.global_position, in_c, _enemy != null and not _enemy.is_dead()) if (_player != null and _arena != null) else {}
		var pouch := _arena.get_gold_pouch_info() if _arena != null else {}
		_hud.update_state(delta, _player, enemies_list, _camera, _sub_viewport.size, screen_rect, nearest, pouch)

	if _screenshot_path != "":
		_screenshot_frames += 1
		if _test_open_pause and _screenshot_frames == 10 and _hud != null and not _hud.is_menu_open():
			_hud._toggle_pause()
		if _screenshot_frames >= 24:
			var img := get_viewport().get_texture().get_image()
			img.save_png(_screenshot_path)
			_screenshot_path = ""
			get_tree().quit()


func _update_camera_snapped(target_pos: Vector2, delta: float) -> void:
	# Экспоненциальное сглаживание, не зависящее от FPS (раньше lerp(delta*9)
	# вёл себя по-разному на 60 и 144 Гц).
	_raw_cam_pos = _raw_cam_pos.lerp(target_pos, 1.0 - exp(-9.0 * delta))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer <= 0.0:
			_shake_amount = 0.0

	# Тряска: короткая, затухающая квадратично и в ~2 раза мягче прежней
	# (раньше до ±4 px мира каждый кадр — это само по себе «рябило» в глазах).
	var shake_vec := Vector2.ZERO
	if _shake_amount > 0.01 and _shake_timer > 0.0:
		var k := _shake_timer / 0.14
		var amp := _shake_amount * 0.45 * k * k
		shake_vec = Vector2(_rng.randf_range(-amp, amp), _rng.randf_range(-amp, amp))

	# Толчок по направлению удара: во время хитстопа delta мала, поэтому кадр
	# удара «замирает» со сдвигом, а потом камера мягко возвращается.
	_cam_kick = _cam_kick.lerp(Vector2.ZERO, 1.0 - exp(-16.0 * delta))

	var desired := _raw_cam_pos + shake_vec + _cam_kick
	var snapped := desired.round()
	_camera.global_position = snapped
	_subpixel_offset = snapped - desired


# Пиксель-перфект вывод: один пиксель мира = ровно N пикселей экрана (N целое).
# Раньше масштаб был дробным (на 1280×720 — 2.67), и «толстые/тонкие» пиксели
# ползли по картинке при каждом сдвиге камеры: это и было размытие при ходьбе.
# Теперь N выбирается так, чтобы видимая область была ближе всего к _current_res
# (480×270), а SubViewport подгоняется под окно (+2 пикселя запаса на субпиксельный сдвиг).
func _layout_display_rect() -> Rect2:
	var logical := get_viewport().get_visible_rect().size
	var real := Vector2(get_window().size)
	if logical.x < 1.0 or real.x < 1.0:
		return Rect2(_display_rect.position, _display_rect.size)
	# canvas_items-стретч корня: логические единицы UI → реальные пиксели окна.
	var ui_scale := real.x / logical.x

	var n := maxi(1, roundi(minf(real.x / float(_current_res.x), real.y / float(_current_res.y))))
	_pixel_scale = n
	var vp_size := Vector2i(ceili(real.x / float(n)) + 2, ceili(real.y / float(n)) + 2)
	if _sub_viewport.size != vp_size:
		_sub_viewport.size = vp_size

	var tex_real := Vector2(vp_size * n)
	var base_real := ((real - tex_real) * 0.5).floor()
	# Субпиксельный остаток камеры — только целыми экранными пикселями:
	# движение остаётся плавным (шаг 1/N пикселя мира), а сетка пикселей ровной.
	var off_real := (_subpixel_offset * float(n)).round()
	_display_rect.position = (base_real + off_real) / ui_scale
	_display_rect.size = tex_real / ui_scale
	return Rect2(_display_rect.position, _display_rect.size)


func _toggle_resolution() -> void:
	_current_res = RES_LOW if _current_res == RES_HIGH else RES_HIGH
	# Размер SubViewport пересчитает _layout_display_rect под целочисленный масштаб.
	if _hud != null:
		_hud.set_resolution_label(_current_res.x, _current_res.y)


func _on_restart_requested() -> void:
	# Во время дуэли Backspace = сдаться (как поражение от Тени).
	if _duel_active or _duel_pending != "":
		_finish_duel(_duel_pending == "win")
		return
	_respawn_after_death()


func _respawn_after_death() -> void:
	Engine.time_scale = 1.0
	_hit_stop_timer = 0.0
	_boss_fight_active = false
	_clear_projectiles()
	_squad_director.reset()
	if _hud != null and _hud.is_bonfire_open():
		_hud.close_bonfire_menu()
	if _hud != null and _hud.is_merchant_open():
		_hud.close_merchant_menu()
	_player.respawn_at_bonfire(_arena.player_spawn_pos)
	_respawn_enemies()
	_raw_cam_pos = _arena.player_spawn_pos + Vector2(0.0, -14.0)
	_camera.global_position = _raw_cam_pos.round()
	_subpixel_offset = Vector2.ZERO
	_reset_cam_focus_history()
	_hud.clear_outcome()


func _full_reset_world() -> void:
	_abort_duel()
	Engine.time_scale = 1.0
	_hit_stop_timer = 0.0
	_boss_fight_active = false
	_clear_projectiles()
	_squad_director.reset()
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
	_reset_cam_focus_history()
	_hud.clear_outcome()


func _on_hit_stop_requested(duration: float, shake_amount: float) -> void:
	_hit_stop_timer = maxf(_hit_stop_timer, duration)
	Engine.time_scale = 0.05
	_shake_amount = maxf(_shake_amount, shake_amount)
	_shake_timer = maxf(_shake_timer, 0.14)


func _on_camera_kick_requested(direction: Vector2, strength: float) -> void:
	if direction.length_squared() < 0.0001:
		return
	var d := direction.normalized()
	_cam_kick = (_cam_kick + d * strength).limit_length(4.0)


func _on_mob_died(mob: EnemyMob2D, gold_reward: int, _world_pos: Vector2) -> void:
	if _player != null:
		_player.cores.gold += gold_reward
		var was_exec := mob != null and mob.killed_by_execution
		_player.on_enemy_vanquished(was_exec)
	if _hud != null:
		_hud.show_toast("+%d Золота" % gold_reward, Color(0.98, 0.84, 0.38), 1.8)


func _on_boss_died() -> void:
	_boss_fight_active = false
	_arena.clear_fog_gate()
	if _player != null:
		_player.cores.gold += _enemy.gold_reward if _enemy != null else 150
		var was_exec := _enemy != null and _enemy.killed_by_execution
		_player.on_enemy_vanquished(was_exec)
	_hud.show_outcome(true)


func _on_player_died() -> void:
	_boss_fight_active = false
	if _duel_active:
		# Пал в астрале — Тень победила.
		_duel_pending = "lose"
		_duel_pending_timer = ASTRAL_EXIT_DELAY
		return
	if _duel_pending != "":
		return
	# Смерть в мире = сразу дуэль с Тенью. Золото «держим» до исхода дуэли:
	# победа — остаётся при игроке, поражение — падает мешком на месте смерти.
	_duel_origin = "death"
	_duel_return_pos = _player.global_position
	_duel_gold = _player.cores.gold
	_player.cores.gold = 0
	_duel_pending = "start"
	_duel_pending_timer = ASTRAL_ENTER_DELAY
	if _hud != null:
		_hud.show_toast("Сосуд пал... Тень забирает твою Душу", Color(0.72, 0.58, 1.0), 2.0)


# ============================================================ Дуэль с Тенью

func _tick_duel_pending(real_delta: float) -> void:
	if _duel_pending == "":
		return
	_duel_pending_timer -= real_delta
	if _duel_pending_timer > 0.0:
		return
	var action := _duel_pending
	_duel_pending = ""
	match action:
		"start":
			_start_duel()
		"win":
			_finish_duel(true)
		"lose":
			_finish_duel(false)


func _start_duel() -> void:
	Engine.time_scale = 1.0
	_hit_stop_timer = 0.0
	_clear_projectiles()
	_squad_director.reset()
	_set_world_frozen(true)
	if _hud != null:
		_hud.clear_outcome()
		if _hud.is_bonfire_open():
			_hud.close_bonfire_menu()

	_shadow_memory.decay()
	_shadow_memory.duels += 1
	var profile := _shadow_memory.get_profile()
	# Тень бьётся стилем класса игрока.
	profile["style"] = _player.defense_style

	_astral = AstralArena2D.new()
	_astral.name = "AstralArena"
	_astral.position = ASTRAL_ORIGIN
	_arena.add_child(_astral)
	_arena.astral_zone = _astral

	# Ресурсы как при смерти (Ядро ОЗ 100%, Ядро ОК 0, баффы сгорают), ОЗ полные.
	_player.respawn_at_bonfire(ASTRAL_ORIGIN + Vector2(-70.0, 30.0))
	_player.set_resting_pose(false)
	_player.lock_combat_input(0.6)
	# Расходники, потраченные в астрале, вернутся (снимок после сброса).
	_duel_belt_snapshot = _snapshot_belt()

	_shadow = ShadowDuelist2D.new()
	_shadow.name = "Shadow"
	_shadow.profile = profile
	_shadow.sfx = _sfx
	_shadow.player_ref = _player
	_shadow.memory = _shadow_memory
	_shadow.position = ASTRAL_ORIGIN + Vector2(70.0, -30.0)
	_arena.y_sort_root.add_child(_shadow)
	_shadow.shadow_defeated.connect(_on_shadow_defeated)
	var shadow_ref := _shadow
	_shadow.projectile_requested.connect(func(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float, tint: Color) -> void:
		_spawn_projectile(tag, origin, dir, 230.0, dmg, pos_dmg, false, tint, shadow_ref)
	)
	_shadow.shadow_taunt.connect(func(text: String) -> void:
		if _hud != null:
			_hud.show_toast(text, Color(0.76, 0.62, 1.0), 3.0)
	)
	_astral.track(_player)
	_astral.track(_shadow)
	_player.lock_on_target = _shadow

	if _twilight != null:
		_twilight.color = ASTRAL_MODULATE
	_snap_camera_to(_player.global_position)
	_duel_active = true
	if _sfx != null:
		_sfx.play("ultimate_cast", 0.03, -4.0)
	if _hud != null:
		var head := "АСТРАЛ — верни Душу у Тени. " if _duel_origin == "death" else "МЕДИТАЦИЯ — Тень ждёт. "
		var style_name := str(DefenseProfiles2D.get_profile(_player.defense_style).get("name", ""))
		_hud.show_toast(head + "Стиль: %s. " % style_name + ShadowMemory2D.describe_profile(profile), Color(0.80, 0.68, 1.0), 5.5)


func _on_shadow_defeated() -> void:
	if not _duel_active:
		return
	_duel_pending = "win"
	_duel_pending_timer = ASTRAL_EXIT_DELAY
	if _hud != null:
		_hud.show_toast("Тень рассеялась — Душа возвращается", Color(1.0, 0.86, 0.46), 2.0)


func _teardown_astral() -> void:
	_duel_active = false
	_duel_pending = ""
	if _shadow != null and is_instance_valid(_shadow):
		_shadow.queue_free()
	_shadow = null
	if _astral != null and is_instance_valid(_astral):
		_astral.untrack_all()
		_astral.queue_free()
	_astral = null
	_arena.astral_zone = null
	if _player != null:
		_player.lock_on_target = null
	if _twilight != null:
		_twilight.color = _twilight_base
	_set_world_frozen(false)
	_shadow_memory.save_to_disk()


func _finish_duel(won: bool) -> void:
	if not _duel_active and _duel_pending == "":
		return
	var was_started := _duel_active or _astral != null
	_teardown_astral()
	if not was_started:
		# Сдался ещё до входа в астрал — поражение без дуэли, пояс добирается как обычно.
		_duel_belt_snapshot = {}

	if won:
		_player.soul_in_shadow = false
		if _duel_origin == "death":
			# Возвращение на место смерти: Ясность Духа — ОЗ и ОК полные, враги рядом ошеломлены.
			_player.respawn_at_bonfire(_duel_return_pos)
			_player.cores.gold += _duel_gold
			_player.lock_combat_input(0.35)
			for m in _mobs:
				if is_instance_valid(m) and not m.is_dead() and IsoMath.iso_distance(m.global_position, _duel_return_pos) < 120.0:
					m.astral_shockwave(_duel_return_pos)
			if _enemy != null and is_instance_valid(_enemy) and not _enemy.is_dead() and IsoMath.iso_distance(_enemy.global_position, _duel_return_pos) < 120.0:
				_enemy.astral_shockwave(_duel_return_pos)
			if _player.rig != null:
				_player.rig.spawn_shockwave_ring(Color(0.74, 0.58, 1.0), 90.0, 0.45)
		else:
			_player.respawn_at_bonfire(_arena.player_spawn_pos)
		_restore_belt(_duel_belt_snapshot)
		_snap_camera_to(_player.global_position)
		if _sfx != null:
			_sfx.play("focus_ready", 0.03, -1.0)
		if _hud != null:
			_hud.show_toast("Душа возвращена! Ясность Духа: ОЗ и ОК 100%", Color(1.0, 0.86, 0.46), 3.5)
	else:
		if _duel_origin == "death":
			if _duel_gold > 0:
				_arena.spawn_gold_pouch(_duel_return_pos, _duel_gold)
			else:
				_arena.clear_gold_pouch()
		_respawn_after_death()
		_player.soul_in_shadow = true
		_restore_belt(_duel_belt_snapshot)
		if _hud != null:
			_hud.show_toast("Пустой Сосуд: Душа осталась у Тени. Медитация у Костра — бросить вызов снова (без штрафа)", Color(0.72, 0.62, 0.95), 5.0)
	_duel_gold = 0


## Сброс мира во время дуэли (Esc → Полный сброс): просто убираем астрал.
func _abort_duel() -> void:
	if _duel_active or _duel_pending != "" or _astral != null:
		_teardown_astral()
	_duel_gold = 0


func _on_bonfire_meditate_requested() -> void:
	if _player == null or not _player.soul_in_shadow or _duel_active or _duel_pending != "":
		return
	if _hud != null and _hud.is_bonfire_open():
		_hud.close_bonfire_menu()
	_duel_origin = "meditation"
	_duel_return_pos = _arena.player_spawn_pos
	_duel_gold = 0
	_duel_pending = "start"
	_duel_pending_timer = 0.6


func _set_world_frozen(frozen: bool) -> void:
	var mode := Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	for m in _mobs:
		if is_instance_valid(m):
			m.process_mode = mode
	if _enemy != null and is_instance_valid(_enemy):
		_enemy.process_mode = mode


func _snapshot_belt() -> Dictionary:
	var charges: Array = []
	for it in _player.cores.belt_items:
		charges.append(int(it.get("charges", 0)))
	return {"charges": charges, "stash": _player.cores.stash.duplicate()}


func _restore_belt(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	var charges: Array = snap.get("charges", [])
	for i in range(mini(charges.size(), _player.cores.belt_items.size())):
		_player.cores.belt_items[i]["charges"] = int(charges[i])
	_player.cores.stash = (snap.get("stash", {}) as Dictionary).duplicate()
	_player.emit_signal("belt_changed")


func _snap_camera_to(world_pos: Vector2) -> void:
	_raw_cam_pos = world_pos + Vector2(0.0, -14.0)
	_camera.global_position = _raw_cam_pos.round()
	_subpixel_offset = Vector2.ZERO
	_reset_cam_focus_history()
