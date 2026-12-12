class_name Hud2D
extends CanvasLayer

signal restart_requested
signal full_reset_requested
signal toggle_resolution_requested
signal bonfire_meal_requested(meal_id: String)
signal bonfire_closed
signal merchant_buy_requested(item_id: String)


class CoreBadgeControl extends Control:
	var tex: Texture2D
	var region: Rect2 = Rect2(0, 0, 16, 16)
	var ratio: float = 0.55
	var gold: float = 0.0
	var pulse_time: float = 0.0
	var is_focus_ult_core: bool = false
	var ready_tint: Color = Color(1.0, 0.86, 0.42, 1.0)

	func _init(p_tex: Texture2D, p_region: Rect2) -> void:
		tex = p_tex
		region = p_region
		custom_minimum_size = Vector2(22.0, 22.0)
		size = Vector2(22.0, 22.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.055, 0.08, 0.94), true)

		var border_col := Color(0.32, 0.34, 0.42, 0.95)
		if is_focus_ult_core and ratio >= 0.995:
			var pulse := 0.65 + 0.35 * sin(pulse_time * 9.0)
			border_col = Color(ready_tint.r, ready_tint.g, ready_tint.b, pulse)
		elif gold > 0.1:
			border_col = Color(0.95, 0.78, 0.28, 1.0)
		elif not is_focus_ult_core and ratio < 0.20:
			var blink := 0.55 + 0.45 * sin(pulse_time * 8.0)
			border_col = Color(0.92, 0.22, 0.22, blink)
		draw_rect(r, border_col, false, 1.0)

		if tex == null:
			return
		var icon_rect := Rect2(3.0, 3.0, 16.0, 16.0)
		draw_texture_rect_region(tex, icon_rect, region, Color(0.30, 0.32, 0.38, 0.42))

		var cl := clampf(ratio, 0.0, 1.0)
		if cl > 0.01:
			var fill_h := roundf(16.0 * cl)
			var y_off := 16.0 - fill_h
			var dst := Rect2(3.0, 3.0 + y_off, 16.0, fill_h)
			var src := Rect2(region.position.x, region.position.y + y_off, 16.0, fill_h)
			var tint := Color.WHITE
			if is_focus_ult_core and cl >= 0.995:
				tint = ready_tint
			elif gold > 0.1:
				tint = Color(1.0, 0.90, 0.48, 1.0)
			draw_texture_rect_region(tex, dst, src, tint)


class HudSlotControl extends Control:
	var frame_tex: Texture2D
	var frame_region: Rect2 = Rect2(0, 0, 64, 64)
	var icon_tex: Texture2D
	var icon_region: Rect2 = Rect2(0, 0, 16, 16)
	var icon_size: float = 24.0
	var icon_tint: Color = Color.WHITE
	var frame_tint: Color = Color.WHITE
	var overlay_glow: Color = Color(0, 0, 0, 0)

	func _init(p_size: Vector2, p_icon_size: float) -> void:
		custom_minimum_size = p_size
		size = p_size
		icon_size = p_icon_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if frame_tex != null:
			draw_texture_rect_region(frame_tex, Rect2(Vector2.ZERO, size), frame_region, frame_tint)
		if overlay_glow.a > 0.01:
			draw_rect(Rect2(Vector2(6, 6), size - Vector2(12, 12)), overlay_glow, true)
		if icon_tex != null:
			var off := ((size - Vector2(icon_size, icon_size)) * 0.5).round()
			draw_texture_rect_region(icon_tex, Rect2(off, Vector2(icon_size, icon_size)), icon_region, icon_tint)


class UltimateMedallionControl extends Control:
	var frame_tex: Texture2D
	var ring_region: Rect2 = Rect2(0, 0, 64, 64)
	var ring_ready_region: Rect2 = Rect2(0, 0, 64, 64)
	var icon_tex: Texture2D
	var icon_region: Rect2 = Rect2(0, 0, 16, 16)
	var fill_ratio: float = 0.0
	var tint: Color = Color(1.0, 0.86, 0.42, 1.0)
	var pulse_time: float = 0.0

	func _init(p_size: float = 64.0) -> void:
		custom_minimum_size = Vector2(p_size, p_size)
		size = Vector2(p_size, p_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		var ready := fill_ratio >= 0.995
		var cx := size.x * 0.5
		var cy := size.y * 0.5
		var inner_r := size.x * 0.30

		# Base dark medallion frame
		if frame_tex != null:
			var reg := ring_ready_region if ready else ring_region
			var f_tint := Color.WHITE
			if ready:
				var p := 0.88 + 0.12 * sin(pulse_time * 7.5)
				f_tint = Color(p * 1.1, p * 1.06, p * 0.95, 1.0)
			draw_texture_rect_region(frame_tex, Rect2(Vector2.ZERO, size), reg, f_tint)

		# Progress arc ring inside the bezel (clean Souls/Sekiro fill)
		var cl := clampf(fill_ratio, 0.0, 1.0)
		if cl > 0.01:
			var arc_col := Color(tint.r, tint.g, tint.b, 0.95 if ready else 0.78)
			draw_arc(Vector2(cx, cy), inner_r + 2.5, -PI * 0.5, -PI * 0.5 + TAU * cl, 32, arc_col, 3.0, false)
			var fill_alpha := (0.28 + 0.12 * sin(pulse_time * 7.0)) if ready else 0.14
			draw_circle(Vector2(cx, cy), inner_r - 1.0, Color(tint.r, tint.g, tint.b, fill_alpha))

		# Active Ultimate crisp pixel icon
		if icon_tex != null:
			var isz := 24.0
			var off := Vector2(cx - isz * 0.5, cy - isz * 0.5).round()
			var itint := Color.WHITE if ready else Color(0.68, 0.72, 0.78, 0.78)
			draw_texture_rect_region(icon_tex, Rect2(off, Vector2(isz, isz)), icon_region, itint)


class IconSpriteControl extends Control:
	var tex: Texture2D
	var region: Rect2 = Rect2(0, 0, 16, 16)
	var icon_tint: Color = Color.WHITE

	func _init(p_tex: Texture2D, p_region: Rect2, p_size: float = 16.0) -> void:
		tex = p_tex
		region = p_region
		custom_minimum_size = Vector2(p_size, p_size)
		size = Vector2(p_size, p_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if tex != null:
			draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), region, icon_tint)


var _ui_tex: Texture2D
var _frames_tex: Texture2D

var _hud_root: Control
var _hp_badge: CoreBadgeControl
var _stam_badge: CoreBadgeControl
var _focus_badge: CoreBadgeControl

var _hp_fill: ColorRect
var _hp_hot_fill: ColorRect
var _hp_break_flash: ColorRect
var _stam_fill: ColorRect
var _focus_fill: ColorRect
var _focus_hot_fill: ColorRect

var _status_strip: HBoxContainer
var _status_slots: Array[Dictionary] = []

# Bottom-Left Minimalist Souls Cluster (Exact User Mockup)
var _ult_medallion: UltimateMedallionControl
var _ult_key_label: Label
var _slot_q: HudSlotControl
var _slot_q_cost: Label
var _slot_weapon: HudSlotControl
var _slot_e: HudSlotControl
var _slot_e_cost: Label
var _belt_cells: Array[Dictionary] = []
var _belt_cast_bg: ColorRect
var _belt_cast_fill: ColorRect
var _switch_hint_label: Label
var _switch_hint_timer: float = 0.0

# Bottom-Center
var _counter_box: HBoxContainer
var _counter_icon: IconSpriteControl
var _counter_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0

# Bottom-Right (Minimal Gold Counter)
var _gold_label: Label
var _pouch_compass_label: Label

# World Prompt & Enemy Bars
var _interact_prompt: Label
var _enemy_bars_root: Control
var _enemy_bars_pool: Array[Dictionary] = []
var _lock_dot: ColorRect

# Modal Menus
var _pause_overlay: ColorRect
var _res_btn: Button
var _pause_slot_buttons: Array[Button] = []
var _pause_bag_label: Label
var _pause_bag_box: HBoxContainer
var _pause_bag_buttons: Array[Dictionary] = []
var _pause_edit_slot: int = 0
var _last_player: Player2D = null
var _bonfire_overlay: ColorRect
var _bonfire_cores_label: Label
var _bonfire_ing_label: Label
var _merchant_overlay: ColorRect
var _merchant_gold_label: Label
var _merchant_buttons: Array[Dictionary] = []
var _outcome_overlay: ColorRect
var _outcome_label: Label
var _outcome_hint: Label

var _combat_timer: float = 4.0
var _hud_alpha: float = 1.0
var _hot_break_timer: float = 0.0
var _is_paused: bool = false
var _is_bonfire_open: bool = false
var _is_merchant_open: bool = false
var _match_ended: bool = false
var _last_q_id: String = ""
var _last_e_id: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_ui_tex = AssetCache2D.get_texture("res://assets/sprites_2d/ui_icons.png")
	_frames_tex = AssetCache2D.get_texture("res://assets/sprites_2d/ui_hud_frames.png")
	_build_hud()
	_build_enemy_world_ui()
	_build_pause_menu()
	_build_bonfire_menu()
	_build_merchant_menu()
	_build_outcome_banner()


func _icon_rect(tag_name: String) -> Rect2:
	return AssetCache2D.get_tag_region("ui_icons", tag_name)


func _frame_rect(tag_name: String) -> Rect2:
	var base := AssetCache2D.get_tag_region("ui_hud_frames", tag_name)
	match tag_name:
		"slot_weapon":
			return Rect2(base.position + Vector2(11, 1), Vector2(42, 62))
		"slot_skill":
			return Rect2(base.position + Vector2(14, 9), Vector2(36, 46))
		"slot_item", "slot_item_active":
			return Rect2(base.position + Vector2(16, 16), Vector2(32, 32))
		"ult_ring", "ult_ring_ready":
			return Rect2(base.position + Vector2(5, 5), Vector2(54, 54))
	return base


func is_bonfire_open() -> bool:
	return _is_bonfire_open


func is_merchant_open() -> bool:
	return _is_merchant_open


func is_match_ended() -> bool:
	return _match_ended


func notify_combat_activity(duration: float = 3.0) -> void:
	_combat_timer = maxf(_combat_timer, duration)


func trigger_hot_break_flash() -> void:
	_hot_break_timer = 0.45
	notify_combat_activity(3.5)


func _show_switch_hint(text: String, tint: Color = Color(0.94, 0.90, 0.78)) -> void:
	if _switch_hint_label == null:
		return
	_switch_hint_label.text = text
	_switch_hint_label.modulate = tint
	_switch_hint_label.visible = true
	_switch_hint_timer = 1.6
	notify_combat_activity(2.5)


func notify_belt_changed(player: Player2D) -> void:
	if player == null:
		return
	_last_player = player
	var b := player.cores.get_active_belt_item()
	if b.is_empty():
		_show_switch_hint("Пустая ячейка (настрой в Esc)", Color(0.68, 0.72, 0.80))
		return
	var label_txt := str(b.get("name", ""))
	if not bool(b.get("combat_allowed", true)):
		label_txt += " (вне боя)"
	_show_switch_hint(label_txt, b.get("tint", Color(0.94, 0.92, 0.88)))


func notify_skills_changed(player: Player2D) -> void:
	if player == null:
		return
	_last_player = player
	var q_sk := player.get_active_q_skill()
	var e_sk := player.get_active_e_skill()
	var q_id := str(q_sk.get("id", ""))
	var e_id := str(e_sk.get("id", ""))
	if q_id != _last_q_id and _last_q_id != "":
		_show_switch_hint("[Q] %s" % str(q_sk.get("name", "")), Color(0.96, 0.82, 0.44))
	elif e_id != _last_e_id and _last_e_id != "":
		if player.cores.relic_unlocked:
			_show_switch_hint("[E] %s" % str(e_sk.get("name", "")), Color(0.56, 0.86, 1.0))
	_last_q_id = q_id
	_last_e_id = e_id


func show_toast(msg: String, tint: Color = Color(0.92, 0.88, 0.78), duration: float = 2.8) -> void:
	if _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.modulate = tint
	_toast_label.visible = true
	_toast_timer = duration
	notify_combat_activity(2.5)


func set_resolution_label(w: int, h: int) -> void:
	if _res_btn != null:
		_res_btn.text = "2D Рендер: %d×%d (F2)" % [w, h]


func set_weapon_info(weapon_def: WeaponDb2D.WeaponDef, silent: bool = false) -> void:
	if weapon_def == null:
		return
	if _slot_weapon != null:
		var icon_tag := "weapon_ash_greataxe" if weapon_def.id == "ash_greataxe" else "weapon_north_sword"
		_slot_weapon.icon_region = _icon_rect(icon_tag)
		_slot_weapon.queue_redraw()
	if not silent:
		_show_switch_hint(weapon_def.display_name, Color(0.95, 0.90, 0.76))


func open_bonfire_menu(player: Player2D) -> void:
	_is_bonfire_open = true
	_is_merchant_open = false
	_is_paused = false
	_pause_overlay.visible = false
	_merchant_overlay.visible = false
	_bonfire_overlay.visible = true
	get_tree().paused = true
	refresh_bonfire_menu(player)


func close_bonfire_menu() -> void:
	if not _is_bonfire_open:
		return
	_is_bonfire_open = false
	_bonfire_overlay.visible = false
	get_tree().paused = false
	emit_signal("bonfire_closed")


func refresh_bonfire_menu(player: Player2D) -> void:
	if player == null:
		return
	_last_player = player
	var c := player.cores
	if _bonfire_cores_label != null:
		_bonfire_cores_label.text = (
			"Ядро HP: %d%% (+%d зол.)  |  Ядро Стам: %d%% (+%d зол.)  |  Ядро ОК: %d%% (+%d зол.)"
			% [
				int(round(c.get_core_ratio("hp") * 100.0)),
				int(round(c.hp_core_gold)),
				int(round(c.get_core_ratio("stamina") * 100.0)),
				int(round(c.stamina_core_gold)),
				int(round(c.get_core_ratio("focus") * 100.0)),
				int(round(c.focus_core_gold)),
			]
		)
	if _bonfire_ing_label != null:
		_bonfire_ing_label.text = "Припасы: Сырая оленина (%d)  |  Северные травы (%d)" % [c.meat_count, c.herb_count]


func open_merchant_menu(player: Player2D) -> void:
	_is_merchant_open = true
	_is_bonfire_open = false
	_is_paused = false
	_pause_overlay.visible = false
	_bonfire_overlay.visible = false
	_merchant_overlay.visible = true
	get_tree().paused = true
	refresh_merchant_menu(player)


func close_merchant_menu() -> void:
	if not _is_merchant_open:
		return
	_is_merchant_open = false
	_merchant_overlay.visible = false
	get_tree().paused = false


func refresh_merchant_menu(player: Player2D) -> void:
	if player == null:
		return
	_last_player = player
	var c := player.cores
	if _merchant_gold_label != null:
		_merchant_gold_label.text = "Ваше Золото: %d   |   Оленина: %d   |   Травы: %d" % [c.gold, c.meat_count, c.herb_count]
	for entry in _merchant_buttons:
		var btn: Button = entry["btn"]
		var price := int(entry["price"])
		btn.disabled = c.gold < price


func show_outcome(victory: bool) -> void:
	_match_ended = true
	_outcome_overlay.visible = true
	if victory:
		_outcome_label.text = "СТРАЖ ПОВЕРЖЕН"
		_outcome_label.modulate = Color(0.92, 0.80, 0.42)
		_outcome_hint.text = "Нажмите [Backspace] чтобы начать заново (или исследуйте мир)"
	else:
		_outcome_label.text = "ДУША УТРАЧЕНА"
		_outcome_label.modulate = Color(0.82, 0.22, 0.22)
		_outcome_hint.text = "Нажмите [Backspace] чтобы возродиться у Костра Пепла"


func clear_outcome() -> void:
	_match_ended = false
	_outcome_overlay.visible = false
	_combat_timer = 4.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu"):
		if _is_bonfire_open:
			close_bonfire_menu()
		elif _is_merchant_open:
			close_merchant_menu()
		else:
			_toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart_fight") and (_is_paused or _match_ended or _is_bonfire_open or _is_merchant_open):
		if _is_bonfire_open:
			close_bonfire_menu()
		if _is_merchant_open:
			close_merchant_menu()
		if _is_paused:
			_toggle_pause()
		emit_signal("restart_requested")
		get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	_is_paused = not _is_paused
	get_tree().paused = _is_paused
	_pause_overlay.visible = _is_paused
	if _is_paused:
		_refresh_pause_belt_ui()


func _refresh_pause_belt_ui() -> void:
	if _last_player == null or not is_instance_valid(_last_player):
		return
	var c := _last_player.cores
	for i in range(mini(_pause_slot_buttons.size(), ResourceCores2D.QUICK_SLOT_COUNT)):
		var btn := _pause_slot_buttons[i]
		var it := c.get_quick_slot_item(i)
		var sel_mark := "▶ " if i == _pause_edit_slot else ""
		if it.is_empty():
			btn.text = "%s[%d] Пусто" % [sel_mark, i + 1]
		else:
			btn.text = "%s[%d] %s (%d)" % [sel_mark, i + 1, str(it.get("name", "")), int(it.get("charges", 0))]
	if _pause_bag_label != null:
		_pause_bag_label.text = "Сумка — выбери предмет для ячейки [%d] (на паузе можно только переставлять):" % (_pause_edit_slot + 1)
	var cur_id := c.quick_slots[_pause_edit_slot] if _pause_edit_slot < c.quick_slots.size() else ""
	for entry in _pause_bag_buttons:
		var bid := str(entry["id"])
		var bbtn: Button = entry["btn"]
		if bid == "":
			bbtn.text = "× Пусто"
			bbtn.disabled = (cur_id == "")
		else:
			var it := c.get_item_by_id(bid)
			var ch := int(it.get("charges", 0))
			var tag := " [вне боя]" if not bool(it.get("combat_allowed", true)) else ""
			bbtn.text = "%s (%d)%s" % [str(it.get("name", "")), ch, tag]
			bbtn.disabled = (cur_id == bid)


func _on_pause_assign_bag_item(item_id: String) -> void:
	if _last_player == null or not is_instance_valid(_last_player):
		return
	_last_player.cores.set_quick_slot(_pause_edit_slot, item_id)
	_refresh_pause_belt_ui()
	_sync_belt_cells(_last_player)


func update_state(
	delta: float,
	player: Player2D,
	enemies: Array[Node2D],
	cam: Camera2D,
	viewport_size: Vector2i,
	screen_rect: Rect2,
	nearest_interact: Dictionary = {},
	pouch_info: Dictionary = {}
) -> void:
	if player == null:
		return
	_last_player = player

	if _combat_timer > 0.0:
		_combat_timer = maxf(0.0, _combat_timer - delta)
	if _hot_break_timer > 0.0:
		_hot_break_timer = maxf(0.0, _hot_break_timer - delta)
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_label.visible = false
		elif _toast_timer < 0.6:
			_toast_label.modulate.a = _toast_timer / 0.6
	if _switch_hint_timer > 0.0:
		_switch_hint_timer = maxf(0.0, _switch_hint_timer - delta)
		if _switch_hint_timer <= 0.0:
			_switch_hint_label.visible = false
		elif _switch_hint_timer < 0.45:
			_switch_hint_label.modulate.a = _switch_hint_timer / 0.45

	var c := player.cores
	var ult_info := player.get_active_ultimate()
	var ult_ready := c.is_ultimate_ready()
	var ult_tint: Color = ult_info.get("tint", Color(1.0, 0.86, 0.42))
	var any_alerted := false
	for e in enemies:
		if is_instance_valid(e) and bool(e.get("is_alerted")) and not bool(e.call("is_dead")):
			any_alerted = true
			break

	var active_need := (
		_combat_timer > 0.0
		or c.hp < c.max_hp - 0.5
		or c.stamina < c.max_stamina - 1.5
		or c.focus < c.max_focus - 1.5
		or c.hp_hot_remaining > 0.1
		or c.focus_hot_remaining > 0.1
		or c.is_focus_depleted
		or ult_ready
		or player.is_counter_ready()
		or player.is_stealth
		or player.is_blocking
		or player.lock_on_target != null
		or any_alerted
		or not nearest_interact.is_empty()
	)
	var target_alpha := 1.0 if active_need else 0.72
	_hud_alpha = lerpf(_hud_alpha, target_alpha, clampf(delta * (8.0 if target_alpha > 0.8 else 2.2), 0.0, 1.0))
	_hud_root.modulate.a = _hud_alpha

	# Top-Left: Core Badges + Vital Bars
	_hp_badge.ratio = c.get_core_ratio("hp")
	_hp_badge.gold = c.hp_core_gold
	_hp_badge.pulse_time += delta
	_hp_badge.queue_redraw()

	_stam_badge.ratio = c.get_core_ratio("stamina")
	_stam_badge.gold = c.stamina_core_gold
	_stam_badge.pulse_time += delta
	_stam_badge.queue_redraw()

	_focus_badge.ratio = c.get_core_ratio("focus")
	_focus_badge.gold = c.focus_core_gold
	_focus_badge.ready_tint = ult_tint
	_focus_badge.pulse_time += delta
	_focus_badge.queue_redraw()

	var hp_ratio := clampf(c.hp / maxf(c.max_hp, 1.0), 0.0, 1.0)
	_hp_fill.size.x = 186.0 * hp_ratio
	if c.hp_hot_remaining > 0.1:
		var hot_end := clampf((c.hp + c.hp_hot_remaining) / maxf(c.max_hp, 1.0), hp_ratio, 1.0)
		_hp_hot_fill.visible = true
		_hp_hot_fill.position.x = 2.0 + _hp_fill.size.x
		_hp_hot_fill.size.x = maxf(0.0, (hot_end - hp_ratio) * 186.0)
	else:
		_hp_hot_fill.visible = false

	_hp_break_flash.visible = _hot_break_timer > 0.0
	if _hot_break_timer > 0.0:
		_hp_break_flash.color.a = clampf(_hot_break_timer / 0.45, 0.0, 1.0) * 0.75

	_stam_fill.size.x = 158.0 * clampf(c.stamina / maxf(c.max_stamina, 1.0), 0.0, 1.0)

	var focus_ratio := clampf(c.focus / maxf(c.max_focus, 1.0), 0.0, 1.0)
	_focus_fill.size.x = 144.0 * focus_ratio
	_focus_fill.color = Color(0.86, 0.30, 0.42, 1.0) if c.is_focus_depleted else Color(0.20, 0.56, 0.90, 1.0)
	if c.focus_hot_remaining > 0.1:
		var f_end := clampf((c.focus + c.focus_hot_remaining) / maxf(c.max_focus, 1.0), focus_ratio, 1.0)
		_focus_hot_fill.visible = true
		_focus_hot_fill.position.x = 2.0 + _focus_fill.size.x
		_focus_hot_fill.size.x = maxf(0.0, (f_end - focus_ratio) * 144.0)
	else:
		_focus_hot_fill.visible = false

	# Top-Left Compact Status Icon Strip (zero text walls!)
	_update_status_icons(player, c)

	# Bottom-Left Circular Ultimate Medallion
	_ult_medallion.fill_ratio = c.get_core_ratio("focus")
	_ult_medallion.tint = ult_tint
	_ult_medallion.icon_region = _icon_rect(str(ult_info.get("id", "ult_steel_sunder")))
	_ult_medallion.pulse_time += delta
	_ult_medallion.queue_redraw()
	if ult_ready:
		_ult_key_label.text = "ПКМ+ЛКМ"
		_ult_key_label.modulate = ult_tint
	else:
		_ult_key_label.text = "%d%%" % int(round(c.get_core_ratio("focus") * 100.0))
		_ult_key_label.modulate = Color(0.68, 0.74, 0.82, 0.90)

	# Bottom-Left Combat Cards: [Q] | [Weapon] | [E]
	var q_sk := player.get_active_q_skill()
	if not q_sk.is_empty():
		var q_cost := float(q_sk.get("cost", 0.0))
		_slot_q.icon_region = _icon_rect(str(q_sk.get("icon", "skill_earth")))
		_slot_q.icon_tint = Color.WHITE if c.focus >= q_cost else Color(0.42, 0.45, 0.52, 0.75)
		_slot_q.queue_redraw()
		_slot_q_cost.text = "%d" % int(q_cost)
		_slot_q_cost.modulate = Color(0.56, 0.86, 1.0) if c.focus >= q_cost else Color(0.75, 0.35, 0.35)

	if player.current_weapon != null:
		var w_tag := "weapon_ash_greataxe" if player.current_weapon.id == "ash_greataxe" else "weapon_north_sword"
		_slot_weapon.icon_region = _icon_rect(w_tag)
		if c.oil_buff_timer > 0.0:
			_slot_weapon.overlay_glow = Color(1.0, 0.46, 0.16, 0.22)
		elif player.empowered_strike:
			_slot_weapon.overlay_glow = Color(1.0, 0.86, 0.38, 0.22)
		else:
			_slot_weapon.overlay_glow = Color(0, 0, 0, 0)
		_slot_weapon.queue_redraw()

	var e_sk := player.get_active_e_skill()
	if not c.relic_unlocked:
		_slot_e.icon_region = _icon_rect("icon_lock")
		_slot_e.icon_tint = Color(0.55, 0.58, 0.65, 0.75)
		_slot_e.queue_redraw()
		_slot_e_cost.text = ""
	elif not e_sk.is_empty():
		var e_cost := float(e_sk.get("cost", 0.0))
		_slot_e.icon_region = _icon_rect(str(e_sk.get("icon", "skill_ember")))
		_slot_e.icon_tint = Color.WHITE if c.focus >= e_cost else Color(0.42, 0.45, 0.52, 0.75)
		_slot_e.queue_redraw()
		_slot_e_cost.text = "%d" % int(e_cost)
		_slot_e_cost.modulate = Color(0.56, 0.86, 1.0) if c.focus >= e_cost else Color(0.75, 0.35, 0.35)

	# Bottom-Left Belt Row (4 Sekiro quick-access slots with combat dimming for food)
	_sync_belt_cells(player)

	var cast_prog := player.get_item_cast_progress()
	_belt_cast_bg.visible = player._state == Player2D.State.USING_ITEM
	_belt_cast_fill.size.x = 160.0 * cast_prog

	# Bottom-Center Counter Prompt
	if player.is_counter_ready():
		_counter_box.visible = true
		_counter_label.text = "КОНТРАТАКА [ЛКМ]"
		var ct: Color = player.current_weapon.counter_tint if player.current_weapon != null else Color(0.70, 0.96, 1.0)
		_counter_label.modulate = ct
		_counter_icon.icon_tint = ct
		_counter_icon.queue_redraw()
	else:
		_counter_box.visible = false

	# Bottom-Right Gold & Dropped Pouch Compass
	_gold_label.text = "%d" % c.gold
	if bool(pouch_info.get("active", false)):
		var p_pos: Vector2 = pouch_info.get("pos", Vector2.ZERO)
		var delta_p := p_pos - player.global_position
		var dist_tiles := int(round(IsoMath.iso_distance(player.global_position, p_pos) / 18.0))
		_pouch_compass_label.visible = true
		_pouch_compass_label.text = "%s %dм (%d)" % [_dir_arrow(delta_p), maxi(1, dist_tiles), int(pouch_info.get("amount", 0))]
	else:
		_pouch_compass_label.visible = false

	# Nearest World Prompt [F]
	if not nearest_interact.is_empty() and cam != null and not _is_bonfire_open and not _is_merchant_open:
		var ipos: Vector2 = nearest_interact["pos"]
		var i_vp := cam.get_canvas_transform() * (ipos + Vector2(0.0, -40.0))
		var ix := screen_rect.position.x + (i_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
		var iy := screen_rect.position.y + (i_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
		_interact_prompt.visible = true
		_interact_prompt.text = str(nearest_interact.get("prompt", "[F]"))
		_interact_prompt.position = Vector2(ix - 80.0, iy - 16.0)
	else:
		_interact_prompt.visible = false

	_update_enemy_bars(enemies, player.lock_on_target, cam, viewport_size, screen_rect)


func _sync_belt_cells(player: Player2D) -> void:
	if player == null:
		return
	var c := player.cores
	var item_frame_idle := _frame_rect("slot_item")
	var item_frame_active := _frame_rect("slot_item_active")
	for idx in range(_belt_cells.size()):
		var cell: Dictionary = _belt_cells[idx]
		var b_item: Dictionary = c.get_quick_slot_item(idx)
		var slot: HudSlotControl = cell["slot"]
		var cnt_lbl: Label = cell["count"]
		var r_lbl: Label = cell["key"]
		var is_sel := (idx == c.belt_index)
		slot.frame_region = item_frame_active if is_sel else item_frame_idle
		r_lbl.visible = is_sel
		if b_item.is_empty():
			slot.icon_tex = null
			slot.queue_redraw()
			cnt_lbl.text = ""
			continue
		var charges := int(b_item.get("charges", 0))
		var combat_blocked := player.in_combat and not bool(b_item.get("combat_allowed", true))
		slot.icon_tex = _ui_tex
		slot.icon_region = _icon_rect(str(b_item.get("icon", "item_bandage")))
		if charges <= 0:
			slot.icon_tint = Color(0.38, 0.40, 0.46, 0.50)
		elif combat_blocked:
			slot.icon_tint = Color(0.52, 0.34, 0.34, 0.50)
		else:
			slot.icon_tint = Color.WHITE
		slot.queue_redraw()
		cnt_lbl.text = "%d" % charges
		cnt_lbl.modulate = Color(0.98, 0.94, 0.82) if (charges > 0 and not combat_blocked) else Color(0.55, 0.35, 0.35)


func _update_status_icons(player: Player2D, c: ResourceCores2D) -> void:
	var active: Array[Dictionary] = []
	if player.soul_in_shadow:
		active.append({"icon": "vessel_broken", "txt": "ТЕНЬ", "col": Color(0.68, 0.70, 0.78)})
	if player.is_stealth:
		active.append({"icon": "icon_stealth", "txt": "", "col": Color(0.62, 0.80, 0.98)})
	if player.empowered_strike:
		active.append({"icon": "icon_counter", "txt": "+30%", "col": Color(1.0, 0.88, 0.42)})
	if c.is_focus_depleted:
		active.append({"icon": "status_dazed", "txt": "0 ОК", "col": Color(0.92, 0.42, 0.56)})
	if c.frost_active_timer > 0.0:
		active.append({"icon": "status_frost", "txt": "%.0fс" % c.frost_active_timer, "col": Color(0.48, 0.86, 1.0)})
	elif c.frost_buildup > 2.0:
		active.append({"icon": "status_frost", "txt": "%d%%" % int(round(c.frost_buildup)), "col": Color(0.66, 0.88, 1.0)})
	if c.bleed_active_timer > 0.0:
		active.append({"icon": "status_bleed", "txt": "%.0fс" % c.bleed_active_timer, "col": Color(0.96, 0.30, 0.34)})
	elif c.bleed_buildup > 2.0:
		active.append({"icon": "status_bleed", "txt": "%d%%" % int(round(c.bleed_buildup)), "col": Color(0.94, 0.52, 0.54)})
	if c.poison_active_timer > 0.0:
		active.append({"icon": "status_poison", "txt": "%.0fс" % c.poison_active_timer, "col": Color(0.46, 0.90, 0.48)})
	if c.toxicity >= 1.0:
		active.append({"icon": "status_toxicity", "txt": "%d%%" % int(round(c.toxicity)), "col": Color(0.76, 0.54, 0.94)})
	if c.oil_buff_timer > 0.0:
		active.append({"icon": "item_ash_resin", "txt": "%.0fс" % c.oil_buff_timer, "col": Color(1.0, 0.60, 0.24)})
	if c.antidote_immune_timer > 0.0:
		active.append({"icon": "item_antidote", "txt": "%.0fс" % c.antidote_immune_timer, "col": Color(0.54, 0.94, 0.62)})

	for i in range(_status_slots.size()):
		var slot: Dictionary = _status_slots[i]
		var box: Control = slot["box"]
		if i < active.size():
			var item: Dictionary = active[i]
			var ic: IconSpriteControl = slot["icon"]
			var lb: Label = slot["lbl"]
			box.visible = true
			ic.region = _icon_rect(str(item["icon"]))
			ic.queue_redraw()
			lb.text = str(item["txt"])
			lb.modulate = item["col"]
			lb.visible = str(item["txt"]) != ""
		else:
			box.visible = false


func _dir_arrow(v: Vector2) -> String:
	if v.length_squared() < 1.0:
		return "•"
	var ang := atan2(v.y, v.x)
	var sector := int(round(ang / (PI / 4.0)))
	match posmod(sector, 8):
		0: return "→"
		1: return "↘"
		2: return "↓"
		3: return "↙"
		4: return "←"
		5: return "↖"
		6: return "↑"
		_: return "↗"


func _update_enemy_bars(
	enemies: Array[Node2D],
	locked_target: Node2D,
	cam: Camera2D,
	viewport_size: Vector2i,
	screen_rect: Rect2
) -> void:
	for b in _enemy_bars_pool:
		(b["root"] as Control).visible = false
	_lock_dot.visible = false

	if cam == null:
		return

	var bar_idx := 0
	for enemy in enemies:
		if not is_instance_valid(enemy) or bool(enemy.call("is_dead")):
			continue
		var e_hp := float(enemy.get("hp"))
		var e_max_hp := float(enemy.get("max_hp")) if enemy.get("max_hp") != null else EnemyKnight2D.MAX_HP
		var e_pos := float(enemy.get("posture"))
		var e_max_pos := float(enemy.get("max_posture")) if enemy.get("max_posture") != null else EnemyKnight2D.MAX_POSTURE
		var e_stun := float(enemy.get("stun_buildup"))
		var e_alerted := bool(enemy.get("is_alerted"))

		var show_bar := e_alerted or e_hp < e_max_hp - 0.5 or e_pos > 1.0 or e_stun > 1.0
		if show_bar and bar_idx < _enemy_bars_pool.size():
			var slot := _enemy_bars_pool[bar_idx]
			bar_idx += 1
			var root: Control = slot["root"]
			var hp_fill: ColorRect = slot["hp"]
			var pos_fill: ColorRect = slot["pos"]
			var stun_fill: ColorRect = slot["stun"]
			var st_lbl: Label = slot["lbl"]

			var top_vp := cam.get_canvas_transform() * (enemy.global_position + Vector2(0.0, -48.0))
			var sx := screen_rect.position.x + (top_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
			var sy := screen_rect.position.y + (top_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
			root.visible = true
			root.position = Vector2(sx - 60.0, sy - 20.0)
			hp_fill.size.x = 116.0 * clampf(e_hp / maxf(e_max_hp, 1.0), 0.0, 1.0)
			pos_fill.size.x = 116.0 * clampf(e_pos / maxf(e_max_pos, 1.0), 0.0, 1.0)
			pos_fill.color = Color(1.0, 0.52, 0.18, 1.0) if (e_hp / maxf(e_max_hp, 1.0)) <= 0.35 else Color(0.92, 0.74, 0.26, 1.0)
			stun_fill.size.x = 116.0 * clampf(e_stun / 100.0, 0.0, 1.0)
			stun_fill.visible = e_stun > 1.0

			if bool(enemy.call("is_posture_broken")):
				st_lbl.text = "КАЗНЬ [ЛКМ]"
				st_lbl.modulate = Color(0.98, 0.82, 0.32)
				st_lbl.visible = true
			elif bool(enemy.call("is_stunned")):
				st_lbl.text = "ОГЛУШЁН"
				st_lbl.modulate = Color(1.0, 0.65, 0.25)
				st_lbl.visible = true
			elif enemy.has_method("is_guarding") and bool(enemy.call("is_guarding")):
				st_lbl.text = "БЛОК"
				st_lbl.modulate = Color(0.68, 0.84, 0.98)
				st_lbl.visible = true
			else:
				st_lbl.visible = false

		if locked_target == enemy:
			var chest_vp := cam.get_canvas_transform() * (enemy.global_position + Vector2(0.0, -22.0))
			var cx := screen_rect.position.x + (chest_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
			var cy := screen_rect.position.y + (chest_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
			_lock_dot.visible = true
			_lock_dot.position = Vector2(cx - 3.0, cy - 3.0)


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.name = "HudRoot"
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	# ── TOP-LEFT: Vital Cores + Sleek Bars ─────────────────────────────────
	var top_left := Control.new()
	top_left.name = "TopLeftVitals"
	top_left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(top_left)

	_hp_badge = CoreBadgeControl.new(_ui_tex, _icon_rect("core_hp"))
	_hp_badge.position = Vector2(18.0, 16.0)
	top_left.add_child(_hp_badge)

	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0.05, 0.055, 0.08, 0.92)
	hp_bg.position = Vector2(44.0, 21.0)
	hp_bg.size = Vector2(190.0, 11.0)
	top_left.add_child(hp_bg)

	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.74, 0.16, 0.19, 1.0)
	_hp_fill.position = Vector2(2.0, 2.0)
	_hp_fill.size = Vector2(186.0, 7.0)
	hp_bg.add_child(_hp_fill)

	_hp_hot_fill = ColorRect.new()
	_hp_hot_fill.color = Color(0.95, 0.56, 0.56, 0.55)
	_hp_hot_fill.position = Vector2(2.0, 2.0)
	_hp_hot_fill.size = Vector2(0.0, 7.0)
	_hp_hot_fill.visible = false
	hp_bg.add_child(_hp_hot_fill)

	_hp_break_flash = ColorRect.new()
	_hp_break_flash.color = Color(1.0, 0.20, 0.20, 0.0)
	_hp_break_flash.size = hp_bg.size
	_hp_break_flash.visible = false
	hp_bg.add_child(_hp_break_flash)

	_stam_badge = CoreBadgeControl.new(_ui_tex, _icon_rect("core_stamina"))
	_stam_badge.position = Vector2(18.0, 41.0)
	top_left.add_child(_stam_badge)

	var stam_bg := ColorRect.new()
	stam_bg.color = Color(0.05, 0.055, 0.08, 0.92)
	stam_bg.position = Vector2(44.0, 47.0)
	stam_bg.size = Vector2(162.0, 9.0)
	top_left.add_child(stam_bg)

	_stam_fill = ColorRect.new()
	_stam_fill.color = Color(0.24, 0.60, 0.34, 1.0)
	_stam_fill.position = Vector2(2.0, 2.0)
	_stam_fill.size = Vector2(158.0, 5.0)
	stam_bg.add_child(_stam_fill)

	_focus_badge = CoreBadgeControl.new(_ui_tex, _icon_rect("core_focus"))
	_focus_badge.is_focus_ult_core = true
	_focus_badge.position = Vector2(18.0, 66.0)
	top_left.add_child(_focus_badge)

	var focus_bg := ColorRect.new()
	focus_bg.color = Color(0.05, 0.055, 0.08, 0.92)
	focus_bg.position = Vector2(44.0, 72.0)
	focus_bg.size = Vector2(148.0, 9.0)
	top_left.add_child(focus_bg)

	_focus_fill = ColorRect.new()
	_focus_fill.color = Color(0.20, 0.56, 0.90, 1.0)
	_focus_fill.position = Vector2(2.0, 2.0)
	_focus_fill.size = Vector2(144.0, 5.0)
	focus_bg.add_child(_focus_fill)

	_focus_hot_fill = ColorRect.new()
	_focus_hot_fill.color = Color(0.55, 0.84, 1.0, 0.55)
	_focus_hot_fill.position = Vector2(2.0, 2.0)
	_focus_hot_fill.size = Vector2(0.0, 5.0)
	_focus_hot_fill.visible = false
	focus_bg.add_child(_focus_hot_fill)

	# Compact Status Icon Strip (icon + mini timer, zero text clutter)
	_status_strip = HBoxContainer.new()
	_status_strip.name = "StatusIconStrip"
	_status_strip.position = Vector2(18.0, 94.0)
	_status_strip.add_theme_constant_override("separation", 6)
	_status_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(_status_strip)

	for _i in range(6):
		var sb := ColorRect.new()
		sb.color = Color(0.05, 0.055, 0.08, 0.88)
		sb.custom_minimum_size = Vector2(24.0, 24.0)
		sb.visible = false
		sb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_status_strip.add_child(sb)

		var ic := IconSpriteControl.new(_ui_tex, _icon_rect("status_frost"), 16.0)
		ic.position = Vector2(4.0, 2.0)
		sb.add_child(ic)

		var lb := Label.new()
		lb.position = Vector2(-4.0, 14.0)
		lb.custom_minimum_size = Vector2(32.0, 12.0)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 9)
		sb.add_child(lb)

		_status_slots.append({"box": sb, "icon": ic, "lbl": lb})

	# ── BOTTOM-LEFT: Minimalist Souls Cluster (Exact User Mockup) ──────────
	var bottom_left := Control.new()
	bottom_left.name = "BottomLeftCombatCluster"
	bottom_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(bottom_left)

	# 1. Circular Ultimate Medallion at far bottom-left corner
	_ult_medallion = UltimateMedallionControl.new(66.0)
	_ult_medallion.name = "UltimateMedallion"
	_ult_medallion.frame_tex = _frames_tex
	_ult_medallion.ring_region = _frame_rect("ult_ring")
	_ult_medallion.ring_ready_region = _frame_rect("ult_ring_ready")
	_ult_medallion.icon_tex = _ui_tex
	_ult_medallion.icon_region = _icon_rect("ult_steel_sunder")
	_ult_medallion.position = Vector2(18.0, -94.0)
	bottom_left.add_child(_ult_medallion)

	_ult_key_label = Label.new()
	_ult_key_label.position = Vector2(12.0, -26.0)
	_ult_key_label.custom_minimum_size = Vector2(78.0, 16.0)
	_ult_key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ult_key_label.add_theme_font_size_override("font_size", 10)
	_ult_key_label.text = "0%"
	bottom_left.add_child(_ult_key_label)

	# 2. Top-Row Cards: [Skill Q] | [Tall Weapon] | [Skill E]
	var cluster_x := 96.0

	_slot_q = HudSlotControl.new(Vector2(48.0, 62.0), 26.0)
	_slot_q.name = "SlotSkillQ"
	_slot_q.frame_tex = _frames_tex
	_slot_q.frame_region = _frame_rect("slot_skill")
	_slot_q.icon_tex = _ui_tex
	_slot_q.icon_region = _icon_rect("skill_earth")
	_slot_q.position = Vector2(cluster_x + 14.0, -138.0)
	bottom_left.add_child(_slot_q)

	var q_key := _make_key_badge("Q", Vector2(6.0, 3.0), Color(0.96, 0.84, 0.48))
	_slot_q.add_child(q_key)
	_slot_q_cost = _make_key_badge("22", Vector2(28.0, 46.0), Color(0.56, 0.86, 1.0))
	_slot_q.add_child(_slot_q_cost)

	_slot_weapon = HudSlotControl.new(Vector2(58.0, 84.0), 34.0)
	_slot_weapon.name = "SlotWeapon"
	_slot_weapon.frame_tex = _frames_tex
	_slot_weapon.frame_region = _frame_rect("slot_weapon")
	_slot_weapon.icon_tex = _ui_tex
	_slot_weapon.icon_region = _icon_rect("weapon_north_sword")
	_slot_weapon.position = Vector2(cluster_x + 68.0, -152.0)
	bottom_left.add_child(_slot_weapon)

	var w_key := _make_key_badge("1·2", Vector2(20.0, 66.0), Color(0.84, 0.86, 0.92, 0.85))
	_slot_weapon.add_child(w_key)

	_slot_e = HudSlotControl.new(Vector2(48.0, 62.0), 26.0)
	_slot_e.name = "SlotSkillE"
	_slot_e.frame_tex = _frames_tex
	_slot_e.frame_region = _frame_rect("slot_skill")
	_slot_e.icon_tex = _ui_tex
	_slot_e.icon_region = _icon_rect("icon_lock")
	_slot_e.position = Vector2(cluster_x + 132.0, -138.0)
	bottom_left.add_child(_slot_e)

	var e_key := _make_key_badge("E", Vector2(6.0, 3.0), Color(0.56, 0.86, 1.0))
	_slot_e.add_child(e_key)
	_slot_e_cost = _make_key_badge("", Vector2(28.0, 46.0), Color(0.56, 0.86, 1.0))
	_slot_e.add_child(_slot_e_cost)

	# 3. Bottom-Row Belt Items (4 Sekiro quick-access cells + subtle Z / X hints)
	var belt_start_x := cluster_x + 14.0
	var z_hint := _make_key_badge("Z", Vector2(belt_start_x - 12.0, -48.0), Color(0.70, 0.74, 0.82, 0.72))
	bottom_left.add_child(z_hint)

	for i in range(ResourceCores2D.QUICK_SLOT_COUNT):
		var cell_slot := HudSlotControl.new(Vector2(38.0, 38.0), 20.0)
		cell_slot.name = "BeltCell_%d" % i
		cell_slot.frame_tex = _frames_tex
		cell_slot.frame_region = _frame_rect("slot_item")
		cell_slot.icon_tex = _ui_tex
		cell_slot.position = Vector2(belt_start_x + float(i) * 42.0, -61.0)
		bottom_left.add_child(cell_slot)

		var r_key := _make_key_badge("R", Vector2(5.0, 2.0), Color(1.0, 0.86, 0.42))
		r_key.visible = (i == 0)
		cell_slot.add_child(r_key)

		var cnt := Label.new()
		cnt.position = Vector2(14.0, 21.0)
		cnt.custom_minimum_size = Vector2(18.0, 14.0)
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cnt.add_theme_font_size_override("font_size", 10)
		cnt.text = "0"
		cell_slot.add_child(cnt)

		_belt_cells.append({"slot": cell_slot, "count": cnt, "key": r_key})

	var x_hint := _make_key_badge("X", Vector2(belt_start_x + 4.0 * 42.0 + 2.0, -48.0), Color(0.70, 0.74, 0.82, 0.72))
	bottom_left.add_child(x_hint)

	# Thin cast bar right below belt cells when using an item
	_belt_cast_bg = ColorRect.new()
	_belt_cast_bg.color = Color(0.05, 0.055, 0.08, 0.92)
	_belt_cast_bg.position = Vector2(belt_start_x, -19.0)
	_belt_cast_bg.size = Vector2(164.0, 6.0)
	_belt_cast_bg.visible = false
	bottom_left.add_child(_belt_cast_bg)

	_belt_cast_fill = ColorRect.new()
	_belt_cast_fill.color = Color(0.95, 0.78, 0.34, 1.0)
	_belt_cast_fill.position = Vector2(2.0, 1.0)
	_belt_cast_fill.size = Vector2(0.0, 4.0)
	_belt_cast_bg.add_child(_belt_cast_fill)

	# Auto-fading short switch hint (invisible during combat, fades in 1.6s on swap)
	_switch_hint_label = Label.new()
	_switch_hint_label.position = Vector2(cluster_x + 2.0, -172.0)
	_switch_hint_label.custom_minimum_size = Vector2(188.0, 18.0)
	_switch_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_switch_hint_label.add_theme_font_size_override("font_size", 11)
	_switch_hint_label.visible = false
	bottom_left.add_child(_switch_hint_label)

	# ── BOTTOM-CENTER: Clean Counter Banner & Toasts ───────────────────────
	_counter_box = HBoxContainer.new()
	_counter_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_counter_box.position = Vector2(-110.0, -96.0)
	_counter_box.custom_minimum_size = Vector2(220.0, 24.0)
	_counter_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_counter_box.add_theme_constant_override("separation", 6)
	_counter_box.visible = false
	_counter_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_counter_box)

	_counter_icon = IconSpriteControl.new(_ui_tex, _icon_rect("icon_counter"), 18.0)
	_counter_box.add_child(_counter_icon)

	_counter_label = Label.new()
	_counter_label.add_theme_font_size_override("font_size", 13)
	_counter_box.add_child(_counter_label)

	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_label.position = Vector2(-280.0, -64.0)
	_toast_label.custom_minimum_size = Vector2(560.0, 24.0)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 12)
	_toast_label.visible = false
	_hud_root.add_child(_toast_label)

	# ── BOTTOM-RIGHT: Minimal Dark Souls Gold Counter ──────────────────────
	var gold_bg := ColorRect.new()
	gold_bg.name = "BottomRightGold"
	gold_bg.color = Color(0.06, 0.065, 0.09, 0.90)
	gold_bg.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gold_bg.position = Vector2(-124.0, -46.0)
	gold_bg.size = Vector2(106.0, 26.0)
	gold_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(gold_bg)

	var gold_border := ReferenceRect.new()
	gold_border.set_anchors_preset(Control.PRESET_FULL_RECT)
	gold_border.border_color = Color(0.45, 0.38, 0.24, 0.85)
	gold_border.editor_only = false
	gold_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_bg.add_child(gold_border)

	var g_ic := IconSpriteControl.new(_ui_tex, _icon_rect("icon_gold"), 16.0)
	g_ic.position = Vector2(8.0, 5.0)
	gold_bg.add_child(g_ic)

	_gold_label = Label.new()
	_gold_label.position = Vector2(28.0, 4.0)
	_gold_label.custom_minimum_size = Vector2(70.0, 18.0)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gold_label.add_theme_font_size_override("font_size", 13)
	_gold_label.modulate = Color(0.98, 0.86, 0.42)
	gold_bg.add_child(_gold_label)

	_pouch_compass_label = Label.new()
	_pouch_compass_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pouch_compass_label.position = Vector2(-180.0, -70.0)
	_pouch_compass_label.custom_minimum_size = Vector2(162.0, 18.0)
	_pouch_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pouch_compass_label.add_theme_font_size_override("font_size", 11)
	_pouch_compass_label.modulate = Color(1.0, 0.86, 0.38)
	_pouch_compass_label.visible = false
	_hud_root.add_child(_pouch_compass_label)

	# World Interact Prompt [F]
	_interact_prompt = Label.new()
	_interact_prompt.custom_minimum_size = Vector2(160.0, 20.0)
	_interact_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_prompt.add_theme_font_size_override("font_size", 12)
	_interact_prompt.modulate = Color(1.0, 0.86, 0.44)
	_interact_prompt.visible = false
	add_child(_interact_prompt)


func _make_key_badge(txt: String, pos: Vector2, col: Color) -> Label:
	var lb := Label.new()
	lb.text = txt
	lb.position = pos
	lb.add_theme_font_size_override("font_size", 9)
	lb.modulate = col
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _build_enemy_world_ui() -> void:
	_enemy_bars_root = Control.new()
	_enemy_bars_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_enemy_bars_root)

	for _i in range(8):
		var bar_root := Control.new()
		bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_root.visible = false
		_enemy_bars_root.add_child(bar_root)

		var bg := ColorRect.new()
		bg.color = Color(0.05, 0.05, 0.07, 0.88)
		bg.size = Vector2(120.0, 16.0)
		bar_root.add_child(bg)

		var hp_fill := ColorRect.new()
		hp_fill.color = Color(0.72, 0.16, 0.18, 1.0)
		hp_fill.position = Vector2(2.0, 2.0)
		hp_fill.size = Vector2(116.0, 5.0)
		bg.add_child(hp_fill)

		var pos_fill := ColorRect.new()
		pos_fill.color = Color(0.92, 0.74, 0.26, 1.0)
		pos_fill.position = Vector2(2.0, 8.0)
		pos_fill.size = Vector2(0.0, 3.0)
		bg.add_child(pos_fill)

		var stun_fill := ColorRect.new()
		stun_fill.color = Color(1.0, 0.56, 0.22, 1.0)
		stun_fill.position = Vector2(2.0, 12.0)
		stun_fill.size = Vector2(0.0, 2.0)
		stun_fill.visible = false
		bg.add_child(stun_fill)

		var st_lbl := Label.new()
		st_lbl.text = "КАЗНЬ [ЛКМ]"
		st_lbl.position = Vector2(12.0, -18.0)
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.visible = false
		bar_root.add_child(st_lbl)

		_enemy_bars_pool.append({
			"root": bar_root,
			"hp": hp_fill,
			"pos": pos_fill,
			"stun": stun_fill,
			"lbl": st_lbl,
		})

	_lock_dot = ColorRect.new()
	_lock_dot.color = Color(0.96, 0.96, 0.98, 0.95)
	_lock_dot.size = Vector2(6.0, 6.0)
	_lock_dot.visible = false
	_lock_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lock_dot)


func _build_pause_menu() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.color = Color(0.03, 0.04, 0.06, 0.80)
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.position = Vector2(-290.0, -285.0)
	vbox.custom_minimum_size = Vector2(580.0, 570.0)
	vbox.add_theme_constant_override("separation", 7)
	_pause_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(0.88, 0.90, 0.94)
	vbox.add_child(title)

	# Sekiro-style Quick-Access Belt Configurator (4 slots <-> Bag)
	var belt_hdr := Label.new()
	belt_hdr.text = "ПОЯС БЫСТРОГО ДОСТУПА (4 ЯЧЕЙКИ — КЛИК ДЛЯ НАСТРОЙКИ)"
	belt_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	belt_hdr.add_theme_font_size_override("font_size", 11)
	belt_hdr.modulate = Color(0.96, 0.84, 0.44)
	vbox.add_child(belt_hdr)

	var slots_row := HBoxContainer.new()
	slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_row.add_theme_constant_override("separation", 6)
	vbox.add_child(slots_row)

	_pause_slot_buttons.clear()
	for i in range(ResourceCores2D.QUICK_SLOT_COUNT):
		var sbtn := Button.new()
		sbtn.custom_minimum_size = Vector2(138.0, 28.0)
		sbtn.add_theme_font_size_override("font_size", 11)
		var slot_idx := i
		sbtn.pressed.connect(func() -> void:
			_pause_edit_slot = slot_idx
			_refresh_pause_belt_ui()
		)
		slots_row.add_child(sbtn)
		_pause_slot_buttons.append(sbtn)

	_pause_bag_label = Label.new()
	_pause_bag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_bag_label.add_theme_font_size_override("font_size", 10)
	_pause_bag_label.modulate = Color(0.76, 0.82, 0.90)
	vbox.add_child(_pause_bag_label)

	_pause_bag_box = HBoxContainer.new()
	_pause_bag_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_bag_box.add_theme_constant_override("separation", 5)
	vbox.add_child(_pause_bag_box)

	var bag_ids: Array[String] = ["bandage", "ration", "focus_salt", "antidote", "ash_resin", ""]
	_pause_bag_buttons.clear()
	for bid in bag_ids:
		var bbtn := Button.new()
		bbtn.add_theme_font_size_override("font_size", 10)
		var item_id := bid
		bbtn.pressed.connect(func() -> void: _on_pause_assign_bag_item(item_id))
		_pause_bag_box.add_child(bbtn)
		_pause_bag_buttons.append({"id": bid, "btn": bbtn})

	var sep := HSeparator.new()
	vbox.add_child(sep)

	var btn_resume := Button.new()
	btn_resume.text = "Продолжить (Esc)"
	btn_resume.pressed.connect(_toggle_pause)
	vbox.add_child(btn_resume)

	var btn_restart := Button.new()
	btn_restart.text = "Возродиться у Костра (Backspace)"
	btn_restart.pressed.connect(func() -> void:
		_toggle_pause()
		emit_signal("restart_requested")
	)
	vbox.add_child(btn_restart)

	var btn_full_reset := Button.new()
	btn_full_reset.text = "Сбросить мир заново (Новая попытка)"
	btn_full_reset.pressed.connect(func() -> void:
		_toggle_pause()
		emit_signal("full_reset_requested")
	)
	vbox.add_child(btn_full_reset)

	_res_btn = Button.new()
	_res_btn.text = "2D Рендер: 480×270 (F2)"
	_res_btn.pressed.connect(func() -> void: emit_signal("toggle_resolution_requested"))
	vbox.add_child(_res_btn)

	var btn_quit := Button.new()
	btn_quit.text = "Выход"
	btn_quit.pressed.connect(func() -> void: get_tree().quit())
	vbox.add_child(btn_quit)

	var controls := Label.new()
	controls.text = (
		"WASD — ход | Shift — бег | Tab — Lock-on | F — Взаимодействие\n"
		+ "Shift+Колесо / 1-2 — Оружие | Q/E + Колесо Вверх/Вниз — Навыки\n"
		+ "Z/X или ←/→ — листать 4 ячейки пояса | R — применить | Пробел — уворот | Ctrl — стелс\n"
		+ "ЛКМ — комбо / Удерж. ЛКМ — тяжёлый / Казнь | ПКМ — парирование/блок\n"
		+ "Идеальный уворот или парирование → ЛКМ: КОНТРАТАКА (с рывком)\n"
		+ "ПКМ + ЛКМ при 100% Ядра ОК: УЛЬТИМЕЙТ (смесь Души и Реликвии)\n"
		+ "На паузе можно переставлять пояс, но нельзя есть и пить (только в живом мире)"
	)
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_theme_font_size_override("font_size", 11)
	controls.modulate = Color(0.72, 0.76, 0.82)
	vbox.add_child(controls)


func _build_bonfire_menu() -> void:
	_bonfire_overlay = ColorRect.new()
	_bonfire_overlay.color = Color(0.04, 0.03, 0.03, 0.84)
	_bonfire_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bonfire_overlay.visible = false
	add_child(_bonfire_overlay)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.position = Vector2(-250.0, -210.0)
	vbox.custom_minimum_size = Vector2(500.0, 420.0)
	vbox.add_theme_constant_override("separation", 8)
	_bonfire_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "КОСТЁР ПЕПЛА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(1.0, 0.78, 0.38)
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Отдых завершён: Шкалы 100%, Ядра HP/Стам ≥ 55%, Ядро ОК копится в бою."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(0.84, 0.82, 0.76)
	vbox.add_child(sub)

	_bonfire_cores_label = Label.new()
	_bonfire_cores_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bonfire_cores_label.add_theme_font_size_override("font_size", 11)
	_bonfire_cores_label.modulate = Color(0.95, 0.84, 0.44)
	vbox.add_child(_bonfire_cores_label)

	_bonfire_ing_label = Label.new()
	_bonfire_ing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bonfire_ing_label.add_theme_font_size_override("font_size", 11)
	_bonfire_ing_label.modulate = Color(0.74, 0.88, 0.78)
	vbox.add_child(_bonfire_ing_label)

	var btn_venison := Button.new()
	btn_venison.text = "Приготовить: Жареная оленина [1 Оленина] (HP/Стам 100% + Золотое Ядро HP)"
	btn_venison.pressed.connect(func() -> void: emit_signal("bonfire_meal_requested", "venison"))
	vbox.add_child(btn_venison)

	var btn_stew := Button.new()
	btn_stew.text = "Приготовить: Северная похлёбка [1 Оленина + 1 Травы] (HP/Стам 100% + Золотой буфер ОК)"
	btn_stew.pressed.connect(func() -> void: emit_signal("bonfire_meal_requested", "stew"))
	vbox.add_child(btn_stew)

	var btn_soul := Button.new()
	btn_soul.text = "Закалка и Душа (Следующий этап MVP)"
	btn_soul.disabled = true
	vbox.add_child(btn_soul)

	var btn_meditate := Button.new()
	btn_meditate.text = "Медитация: Возврат Души (Следующий этап MVP)"
	btn_meditate.disabled = true
	vbox.add_child(btn_meditate)

	var btn_reflect := Button.new()
	btn_reflect.text = "Отражение Битвы: Реванш с боссом (Следующий этап MVP)"
	btn_reflect.disabled = true
	vbox.add_child(btn_reflect)

	var btn_leave := Button.new()
	btn_leave.text = "Встать от костра [F / Esc]"
	btn_leave.pressed.connect(close_bonfire_menu)
	vbox.add_child(btn_leave)


func _build_merchant_menu() -> void:
	_merchant_overlay = ColorRect.new()
	_merchant_overlay.color = Color(0.03, 0.04, 0.05, 0.85)
	_merchant_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_merchant_overlay.visible = false
	add_child(_merchant_overlay)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.position = Vector2(-240.0, -220.0)
	vbox.custom_minimum_size = Vector2(480.0, 440.0)
	vbox.add_theme_constant_override("separation", 7)
	_merchant_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "СТРАННИК У КОСТРА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.modulate = Color(0.92, 0.80, 0.46)
	vbox.add_child(title)

	var quote := Label.new()
	quote.text = "«Холод пробирает до костей, путник. Запасись едой и солью, прежде чем идти к туману.»"
	quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quote.add_theme_font_size_override("font_size", 11)
	quote.modulate = Color(0.76, 0.78, 0.84)
	vbox.add_child(quote)

	_merchant_gold_label = Label.new()
	_merchant_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_merchant_gold_label.add_theme_font_size_override("font_size", 12)
	_merchant_gold_label.modulate = Color(1.0, 0.84, 0.36)
	vbox.add_child(_merchant_gold_label)

	var tmp_cores := ResourceCores2D.new()
	for entry in tmp_cores.get_merchant_catalog():
		var item_id: String = str(entry["id"])
		var price: int = int(entry["price"])
		var btn := Button.new()
		btn.text = "%s — %d Золота (%s)" % [str(entry["name"]), price, str(entry["desc"])]
		btn.pressed.connect(func() -> void: emit_signal("merchant_buy_requested", item_id))
		vbox.add_child(btn)
		_merchant_buttons.append({"btn": btn, "price": price})

	var btn_close := Button.new()
	btn_close.text = "Отойти [F / Esc]"
	btn_close.pressed.connect(close_merchant_menu)
	vbox.add_child(btn_close)


func _build_outcome_banner() -> void:
	_outcome_overlay = ColorRect.new()
	_outcome_overlay.color = Color(0.02, 0.02, 0.04, 0.52)
	_outcome_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outcome_overlay.visible = false
	_outcome_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_outcome_overlay)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-210.0, -45.0)
	box.custom_minimum_size = Vector2(420.0, 90.0)
	_outcome_overlay.add_child(box)

	_outcome_label = Label.new()
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_label.add_theme_font_size_override("font_size", 28)
	box.add_child(_outcome_label)

	_outcome_hint = Label.new()
	_outcome_hint.text = "Нажмите [Backspace] чтобы возродиться у Костра Пепла"
	_outcome_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_hint.add_theme_font_size_override("font_size", 12)
	_outcome_hint.modulate = Color(0.78, 0.80, 0.85)
	box.add_child(_outcome_hint)
