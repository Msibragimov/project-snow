class_name Hud2D
extends CanvasLayer

signal restart_requested
signal toggle_resolution_requested

var _hud_root: Control
var _hp_fill: ColorRect
var _stam_fill: ColorRect
var _posture_bg: ColorRect
var _posture_fill: ColorRect
var _buff_label: Label
var _slot1_bg: ColorRect
var _slot2_bg: ColorRect
var _passive_label: Label
var _stealth_badge: Label

var _enemy_bar_root: Control
var _enemy_hp_fill: ColorRect
var _enemy_posture_fill: ColorRect
var _enemy_stun_fill: ColorRect
var _enemy_status_label: Label
var _lock_dot: ColorRect

var _pause_overlay: ColorRect
var _res_btn: Button
var _outcome_overlay: ColorRect
var _outcome_label: Label

var _combat_timer: float = 4.0
var _hud_alpha: float = 1.0
var _is_paused: bool = false
var _match_ended: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build_hud()
	_build_enemy_world_ui()
	_build_pause_menu()
	_build_outcome_banner()


func notify_combat_activity(duration: float = 3.0) -> void:
	_combat_timer = maxf(_combat_timer, duration)


func set_resolution_label(w: int, h: int) -> void:
	if _res_btn != null:
		_res_btn.text = "2D Рендер: %d×%d (F2)" % [w, h]


func set_weapon_info(weapon_def: WeaponDb2D.WeaponDef) -> void:
	if weapon_def == null:
		return
	var is_sword := weapon_def.id == "north_sword"
	_slot1_bg.color = Color(0.18, 0.24, 0.34, 0.94) if is_sword else Color(0.06, 0.07, 0.09, 0.80)
	_slot2_bg.color = Color(0.28, 0.14, 0.10, 0.94) if not is_sword else Color(0.06, 0.07, 0.09, 0.80)
	_passive_label.text = "%s — %s" % [weapon_def.passive_name, weapon_def.passive_desc]
	notify_combat_activity(4.0)


func show_outcome(victory: bool) -> void:
	_match_ended = true
	_outcome_overlay.visible = true
	if victory:
		_outcome_label.text = "СТРАЖ ПОВЕРЖЕН"
		_outcome_label.modulate = Color(0.92, 0.80, 0.42)
	else:
		_outcome_label.text = "СОСУД РАЗБИТ"
		_outcome_label.modulate = Color(0.82, 0.22, 0.22)


func clear_outcome() -> void:
	_match_ended = false
	_outcome_overlay.visible = false
	_combat_timer = 4.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu"):
		_toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart_fight") and (_is_paused or _match_ended):
		if _is_paused:
			_toggle_pause()
		emit_signal("restart_requested")
		get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	_is_paused = not _is_paused
	get_tree().paused = _is_paused
	_pause_overlay.visible = _is_paused


func update_state(
	delta: float,
	player: Player2D,
	enemy: EnemyKnight2D,
	cam: Camera2D,
	viewport_size: Vector2i,
	screen_rect: Rect2
) -> void:
	if player == null:
		return

	if _combat_timer > 0.0:
		_combat_timer = maxf(0.0, _combat_timer - delta)

	var hp := player.hp
	var stam := player.stamina
	var pos := player.posture
	var is_stealth := player.is_stealth
	var is_blocking := player.is_blocking
	var locked_target := player.lock_on_target
	var enemy_alerted := enemy != null and enemy.is_alerted and not enemy.is_dead()

	var active_need := _combat_timer > 0.0 or hp < Player2D.MAX_HP - 0.5 or stam < Player2D.MAX_STAMINA - 1.5 or pos > 1.0 or is_stealth or is_blocking or locked_target != null or enemy_alerted
	var target_alpha := 1.0 if active_need else 0.35
	_hud_alpha = lerpf(_hud_alpha, target_alpha, clampf(delta * (8.0 if target_alpha > 0.5 else 2.2), 0.0, 1.0))
	_hud_root.modulate.a = _hud_alpha

	_hp_fill.size.x = 180.0 * clampf(hp / Player2D.MAX_HP, 0.0, 1.0)
	_stam_fill.size.x = 154.0 * clampf(stam / Player2D.MAX_STAMINA, 0.0, 1.0)

	_posture_bg.visible = pos > 1.0
	_posture_fill.size.x = 140.0 * clampf(pos / Player2D.MAX_POSTURE, 0.0, 1.0)

	_stealth_badge.visible = is_stealth
	_buff_label.visible = player.empowered_strike

	if enemy != null and cam != null and not enemy.is_dead():
		var show_bar := enemy_alerted or enemy.hp < EnemyKnight2D.MAX_HP - 0.5 or enemy.posture > 1.0 or enemy.stun_buildup > 1.0
		_enemy_bar_root.visible = show_bar
		if show_bar:
			var top_vp := cam.get_canvas_transform() * (enemy.global_position + Vector2(0.0, -48.0))
			var sx := screen_rect.position.x + (top_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
			var sy := screen_rect.position.y + (top_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
			_enemy_bar_root.position = Vector2(sx - 60.0, sy - 20.0)
			_enemy_hp_fill.size.x = 116.0 * clampf(enemy.hp / EnemyKnight2D.MAX_HP, 0.0, 1.0)
			_enemy_posture_fill.size.x = 116.0 * clampf(enemy.posture / EnemyKnight2D.MAX_POSTURE, 0.0, 1.0)
			_enemy_stun_fill.size.x = 116.0 * clampf(enemy.stun_buildup / EnemyKnight2D.MAX_STUN, 0.0, 1.0)
			_enemy_stun_fill.visible = enemy.stun_buildup > 1.0

			if enemy.is_posture_broken():
				_enemy_status_label.text = "КАЗНЬ [ЛКМ]"
				_enemy_status_label.modulate = Color(0.98, 0.82, 0.32)
				_enemy_status_label.visible = true
			elif enemy.is_stunned():
				_enemy_status_label.text = "ОГЛУШЁН"
				_enemy_status_label.modulate = Color(1.0, 0.65, 0.25)
				_enemy_status_label.visible = true
			else:
				_enemy_status_label.visible = false

		if locked_target == enemy:
			var chest_vp := cam.get_canvas_transform() * (enemy.global_position + Vector2(0.0, -22.0))
			var cx := screen_rect.position.x + (chest_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
			var cy := screen_rect.position.y + (chest_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
			_lock_dot.visible = true
			_lock_dot.position = Vector2(cx - 3.0, cy - 3.0)
		else:
			_lock_dot.visible = false
	else:
		_enemy_bar_root.visible = false
		_lock_dot.visible = false


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0.05, 0.05, 0.07, 0.88)
	hp_bg.position = Vector2(22.0, 20.0)
	hp_bg.size = Vector2(184.0, 10.0)
	_hud_root.add_child(hp_bg)

	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.70, 0.15, 0.17, 1.0)
	_hp_fill.position = Vector2(2.0, 2.0)
	_hp_fill.size = Vector2(180.0, 6.0)
	hp_bg.add_child(_hp_fill)

	var stam_bg := ColorRect.new()
	stam_bg.color = Color(0.05, 0.05, 0.07, 0.88)
	stam_bg.position = Vector2(22.0, 34.0)
	stam_bg.size = Vector2(158.0, 8.0)
	_hud_root.add_child(stam_bg)

	_stam_fill = ColorRect.new()
	_stam_fill.color = Color(0.24, 0.58, 0.32, 1.0)
	_stam_fill.position = Vector2(2.0, 2.0)
	_stam_fill.size = Vector2(154.0, 4.0)
	stam_bg.add_child(_stam_fill)

	_buff_label = Label.new()
	_buff_label.text = "✦ УСИЛЕННЫЙ УДАР (+40% СТОЙКЕ)"
	_buff_label.position = Vector2(22.0, 48.0)
	_buff_label.add_theme_font_size_override("font_size", 11)
	_buff_label.modulate = Color(0.98, 0.84, 0.36)
	_buff_label.visible = false
	_hud_root.add_child(_buff_label)

	# Bottom-Center: Player Posture
	_posture_bg = ColorRect.new()
	_posture_bg.color = Color(0.06, 0.06, 0.08, 0.85)
	_posture_bg.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_posture_bg.position = Vector2(-72.0, -34.0)
	_posture_bg.size = Vector2(144.0, 7.0)
	_posture_bg.visible = false
	_hud_root.add_child(_posture_bg)

	_posture_fill = ColorRect.new()
	_posture_fill.color = Color(0.88, 0.70, 0.24, 1.0)
	_posture_fill.position = Vector2(2.0, 2.0)
	_posture_fill.size = Vector2(0.0, 3.0)
	_posture_bg.add_child(_posture_fill)

	# Bottom-Left: Weapon Slots [1] & [2] + Passive Description
	_slot1_bg = ColorRect.new()
	_slot1_bg.color = Color(0.18, 0.24, 0.34, 0.94)
	_slot1_bg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_slot1_bg.position = Vector2(22.0, -68.0)
	_slot1_bg.size = Vector2(82.0, 32.0)
	_hud_root.add_child(_slot1_bg)

	var l1 := Label.new()
	l1.text = "[1] МЕЧ+ЩИТ"
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l1.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l1.set_anchors_preset(Control.PRESET_FULL_RECT)
	l1.add_theme_font_size_override("font_size", 11)
	_slot1_bg.add_child(l1)

	_slot2_bg = ColorRect.new()
	_slot2_bg.color = Color(0.06, 0.07, 0.09, 0.80)
	_slot2_bg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_slot2_bg.position = Vector2(110.0, -68.0)
	_slot2_bg.size = Vector2(82.0, 32.0)
	_hud_root.add_child(_slot2_bg)

	var l2 := Label.new()
	l2.text = "[2] СЕКИРА"
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l2.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l2.set_anchors_preset(Control.PRESET_FULL_RECT)
	l2.add_theme_font_size_override("font_size", 11)
	_slot2_bg.add_child(l2)

	_passive_label = Label.new()
	_passive_label.text = "Закалённая Сталь"
	_passive_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_passive_label.position = Vector2(22.0, -32.0)
	_passive_label.add_theme_font_size_override("font_size", 11)
	_passive_label.modulate = Color(0.76, 0.80, 0.88)
	_hud_root.add_child(_passive_label)

	_stealth_badge = Label.new()
	_stealth_badge.text = "СТЕЛС"
	_stealth_badge.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_stealth_badge.position = Vector2(202.0, -60.0)
	_stealth_badge.add_theme_font_size_override("font_size", 11)
	_stealth_badge.modulate = Color(0.55, 0.72, 0.90)
	_stealth_badge.visible = false
	_hud_root.add_child(_stealth_badge)


func _build_enemy_world_ui() -> void:
	_enemy_bar_root = Control.new()
	_enemy_bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enemy_bar_root.visible = false
	add_child(_enemy_bar_root)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.07, 0.88)
	bg.size = Vector2(120.0, 16.0)
	_enemy_bar_root.add_child(bg)

	_enemy_hp_fill = ColorRect.new()
	_enemy_hp_fill.color = Color(0.72, 0.16, 0.18, 1.0)
	_enemy_hp_fill.position = Vector2(2.0, 2.0)
	_enemy_hp_fill.size = Vector2(116.0, 5.0)
	bg.add_child(_enemy_hp_fill)

	_enemy_posture_fill = ColorRect.new()
	_enemy_posture_fill.color = Color(0.92, 0.74, 0.26, 1.0)
	_enemy_posture_fill.position = Vector2(2.0, 8.0)
	_enemy_posture_fill.size = Vector2(0.0, 3.0)
	bg.add_child(_enemy_posture_fill)

	_enemy_stun_fill = ColorRect.new()
	_enemy_stun_fill.color = Color(1.0, 0.56, 0.22, 1.0)
	_enemy_stun_fill.position = Vector2(2.0, 12.0)
	_enemy_stun_fill.size = Vector2(0.0, 2.0)
	_enemy_stun_fill.visible = false
	bg.add_child(_enemy_stun_fill)

	_enemy_status_label = Label.new()
	_enemy_status_label.text = "КАЗНЬ [ЛКМ]"
	_enemy_status_label.position = Vector2(12.0, -18.0)
	_enemy_status_label.add_theme_font_size_override("font_size", 11)
	_enemy_status_label.visible = false
	_enemy_bar_root.add_child(_enemy_status_label)

	_lock_dot = ColorRect.new()
	_lock_dot.color = Color(0.96, 0.96, 0.98, 0.95)
	_lock_dot.size = Vector2(6.0, 6.0)
	_lock_dot.visible = false
	_lock_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lock_dot)


func _build_pause_menu() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.color = Color(0.03, 0.04, 0.06, 0.78)
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.position = Vector2(-170.0, -170.0)
	vbox.custom_minimum_size = Vector2(340.0, 340.0)
	vbox.add_theme_constant_override("separation", 10)
	_pause_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "ПАУЗА (2D)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(0.88, 0.90, 0.94)
	vbox.add_child(title)

	var btn_resume := Button.new()
	btn_resume.text = "Продолжить (Esc)"
	btn_resume.pressed.connect(_toggle_pause)
	vbox.add_child(btn_resume)

	var btn_restart := Button.new()
	btn_restart.text = "Перезапустить бой (R)"
	btn_restart.pressed.connect(func() -> void:
		_toggle_pause()
		emit_signal("restart_requested")
	)
	vbox.add_child(btn_restart)

	_res_btn = Button.new()
	_res_btn.text = "2D Рендер: 480×270 (F2)"
	_res_btn.pressed.connect(func() -> void: emit_signal("toggle_resolution_requested"))
	vbox.add_child(_res_btn)

	var btn_quit := Button.new()
	btn_quit.text = "Выход"
	btn_quit.pressed.connect(func() -> void: get_tree().quit())
	vbox.add_child(btn_quit)

	var controls := Label.new()
	controls.text = "WASD — ход | Shift — бег | Tab — Lock-on | 1 / 2 — Меч / Секира\nЛКМ — комбо / Удерж. ЛКМ — тяжёлый удар / Казнь\nПКМ — парирование (160ms) и блок | ПКМ+ЛКМ — контратака\nПробел — перекат | Ctrl — стелс / бэкстаб"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_theme_font_size_override("font_size", 11)
	controls.modulate = Color(0.68, 0.72, 0.78)
	vbox.add_child(controls)


func _build_outcome_banner() -> void:
	_outcome_overlay = ColorRect.new()
	_outcome_overlay.color = Color(0.02, 0.02, 0.04, 0.52)
	_outcome_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outcome_overlay.visible = false
	_outcome_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_outcome_overlay)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-180.0, -45.0)
	box.custom_minimum_size = Vector2(360.0, 90.0)
	_outcome_overlay.add_child(box)

	_outcome_label = Label.new()
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_label.add_theme_font_size_override("font_size", 28)
	box.add_child(_outcome_label)

	var hint := Label.new()
	hint.text = "Нажмите [R] для нового боя"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(0.78, 0.80, 0.85)
	box.add_child(hint)
