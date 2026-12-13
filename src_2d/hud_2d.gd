class_name Hud2D
extends CanvasLayer

signal restart_requested
signal full_reset_requested
signal toggle_resolution_requested
signal bonfire_rest_requested
signal bonfire_closed
signal merchant_buy_requested(item_id: String)
signal merchant_closed
signal pause_closed
signal inventory_use_item_requested(item_id: String)
signal weapon_equip_requested(weapon_id: String)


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
var _focus_ult_ready_label: Label

var _hp_fill: ColorRect
var _hp_hot_fill: ColorRect
var _hp_break_flash: ColorRect
var _stam_fill: ColorRect
var _focus_fill: ColorRect
var _focus_hot_fill: ColorRect

var _status_strip: HBoxContainer
var _status_slots: Array[Dictionary] = []

# Bottom-Left Minimalist Souls Cluster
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

# Modal Menus (Sekiro-style 3-tab Esc, Bonfire Rest, Merchant)
var _pause_overlay: ColorRect
var _pause_tab_btns: Array[Button] = []
var _pause_tab_pages: Array[Control] = []
var _pause_active_tab: int = 0
var _pause_stats_label: Label
var _pause_skills_label: Label
var _pause_char_weapon_icon: IconSpriteControl
var _pause_char_weapon_label: Label
var _pause_char_weapon_btn: Button
var _pause_quick_slots: Array[Dictionary] = []
var _pause_picker_panel: PanelContainer
var _pause_picker_title: Label
var _pause_picker_grid: GridContainer
var _pause_edit_slot: int = 0

var _inv_subtab_btns: Array[Button] = []
var _inv_subtab: String = "consumable"
var _inv_list_vbox: VBoxContainer
var _inv_selected_id: String = "bandage"
var _inv_detail_icon: IconSpriteControl
var _inv_detail_name: Label
var _inv_detail_meta: Label
var _inv_detail_desc: Label
var _inv_use_btn: Button
var _inv_equip_btn: Button
var _inv_assign_row: HBoxContainer
var _inv_assign_slot_btns: Array[Button] = []

var _res_btn: Button
var _last_player: Player2D = null
var _bonfire_overlay: ColorRect
var _bonfire_cores_label: Label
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
			"Ядро ОЗ: %d / %d (%d%%)   |   Ядро Стам: %d%%   |   Ядро ОК (Ульт): %d%%"
			% [
				int(round(c.hp_core)),
				int(round(c.get_core_max("hp"))),
				int(round(c.get_core_ratio("hp") * 100.0)),
				int(round(c.get_core_ratio("stamina") * 100.0)),
				int(round(c.get_core_ratio("focus") * 100.0)),
			]
		)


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
	emit_signal("merchant_closed")


func refresh_merchant_menu(player: Player2D) -> void:
	if player == null:
		return
	_last_player = player
	var c := player.cores
	if _merchant_gold_label != null:
		_merchant_gold_label.text = "Ваше Золото: %d" % c.gold
	for entry in _merchant_buttons:
		var btn: Button = entry["btn"]
		var item_id: String = str(entry.get("id", ""))
		var item_name: String = str(entry.get("name", ""))
		var desc: String = str(entry.get("desc", ""))
		var price := int(entry["price"])
		var owned := c.get_item_total_count(item_id)
		btn.text = "      %s (%d в сумке) — %d з.  |  %s" % [item_name, owned, price, desc]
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
		if _pause_picker_panel != null:
			_pause_picker_panel.visible = false
		_set_pause_tab(0)
	else:
		if _pause_picker_panel != null:
			_pause_picker_panel.visible = false
		emit_signal("pause_closed")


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

	if _focus_ult_ready_label != null:
		if ult_ready:
			var pulse := 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.008)
			_focus_ult_ready_label.visible = true
			_focus_ult_ready_label.text = "✦ УЛЬТ [ПКМ+ЛКМ]"
			_focus_ult_ready_label.modulate = Color(ult_tint.r, ult_tint.g, ult_tint.b, pulse)
		else:
			_focus_ult_ready_label.visible = false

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
	if c.candy_buff_timer > 0.0:
		active.append({"icon": "item_north_candy", "txt": "%.0fс" % c.candy_buff_timer, "col": Color(0.56, 0.92, 1.0)})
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

	_focus_ult_ready_label = Label.new()
	_focus_ult_ready_label.position = Vector2(198.0, 68.0)
	_focus_ult_ready_label.add_theme_font_size_override("font_size", 10)
	_focus_ult_ready_label.text = "✦ УЛЬТ [ПКМ+ЛКМ]"
	_focus_ult_ready_label.visible = false
	top_left.add_child(_focus_ult_ready_label)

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

	# ── BOTTOM-LEFT: Minimalist Souls Cluster ──────────────────────────────
	var bottom_left := Control.new()
	bottom_left.name = "BottomLeftCombatCluster"
	bottom_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(bottom_left)

	# Top-Row Cards: [Skill Q] | [Tall Weapon] | [Skill E]
	var cluster_x := 18.0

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


func _make_dark_panel_style(border_col: Color = Color(0.36, 0.32, 0.24, 0.90), bg_col: Color = Color(0.06, 0.065, 0.09, 0.96)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_content_margin_all(10)
	return sb


func _build_pause_menu() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.color = Color(0.02, 0.025, 0.04, 0.84)
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.position = Vector2(-430.0, -280.0)
	frame.custom_minimum_size = Vector2(860.0, 560.0)
	frame.add_theme_stylebox_override("panel", _make_dark_panel_style(Color(0.54, 0.44, 0.26, 0.95), Color(0.05, 0.055, 0.08, 0.96)))
	_pause_overlay.add_child(frame)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	frame.add_child(root_vb)

	# Top Navigation Bar (Sekiro 3-section header + Resume)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_vb.add_child(header)

	var tab_names: Array[String] = ["ПЕРСОНАЖ", "ИНВЕНТАРЬ", "НАСТРОЙКИ"]
	_pause_tab_btns.clear()
	for i in range(tab_names.size()):
		var tbtn := Button.new()
		tbtn.text = tab_names[i]
		tbtn.custom_minimum_size = Vector2(150.0, 32.0)
		tbtn.add_theme_font_size_override("font_size", 13)
		var idx := i
		tbtn.pressed.connect(func() -> void: _set_pause_tab(idx))
		header.add_child(tbtn)
		_pause_tab_btns.append(tbtn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var btn_resume := Button.new()
	btn_resume.text = "Продолжить [Esc]"
	btn_resume.custom_minimum_size = Vector2(150.0, 32.0)
	btn_resume.add_theme_font_size_override("font_size", 12)
	btn_resume.pressed.connect(_toggle_pause)
	header.add_child(btn_resume)

	root_vb.add_child(HSeparator.new())

	var content_holder := Control.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_child(content_holder)

	_pause_tab_pages.clear()
	_build_pause_char_page(content_holder)
	_build_pause_inventory_page(content_holder)
	_build_pause_settings_page(content_holder)


func _build_pause_char_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_pause_tab_pages.append(page)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	page.add_child(cols)

	# Left card: Vitals, Cores & Progression
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", _make_dark_panel_style())
	cols.add_child(left_panel)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 6)
	left_panel.add_child(left_vb)

	var l_hdr := Label.new()
	l_hdr.text = "СОСУД, ЯДРА И ДУША"
	l_hdr.add_theme_font_size_override("font_size", 13)
	l_hdr.modulate = Color(0.96, 0.84, 0.44)
	left_vb.add_child(l_hdr)

	_pause_stats_label = Label.new()
	_pause_stats_label.add_theme_font_size_override("font_size", 12)
	_pause_stats_label.modulate = Color(0.86, 0.88, 0.92)
	_pause_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_vb.add_child(_pause_stats_label)

	# Right card: Active Weapon & Unlocked Skills
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _make_dark_panel_style())
	cols.add_child(right_panel)

	var right_vb := VBoxContainer.new()
	right_vb.add_theme_constant_override("separation", 8)
	right_panel.add_child(right_vb)

	var r_hdr := Label.new()
	r_hdr.text = "СНАРЯЖЕНИЕ И НАВЫКИ"
	r_hdr.add_theme_font_size_override("font_size", 13)
	r_hdr.modulate = Color(0.56, 0.86, 1.0)
	right_vb.add_child(r_hdr)

	var weap_row := HBoxContainer.new()
	weap_row.add_theme_constant_override("separation", 8)
	right_vb.add_child(weap_row)

	_pause_char_weapon_icon = IconSpriteControl.new(_ui_tex, _icon_rect("weapon_north_sword"), 24.0)
	weap_row.add_child(_pause_char_weapon_icon)

	_pause_char_weapon_label = Label.new()
	_pause_char_weapon_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_char_weapon_label.add_theme_font_size_override("font_size", 12)
	weap_row.add_child(_pause_char_weapon_label)

	_pause_char_weapon_btn = Button.new()
	_pause_char_weapon_btn.text = "Сменить"
	_pause_char_weapon_btn.add_theme_font_size_override("font_size", 11)
	_pause_char_weapon_btn.pressed.connect(func() -> void:
		if _last_player != null and _last_player.current_weapon != null:
			var next_w := "ash_greataxe" if _last_player.current_weapon.id == "north_sword" else "north_sword"
			emit_signal("weapon_equip_requested", next_w)
			_refresh_pause_char_page()
	)
	weap_row.add_child(_pause_char_weapon_btn)

	_pause_skills_label = Label.new()
	_pause_skills_label.add_theme_font_size_override("font_size", 11)
	_pause_skills_label.modulate = Color(0.82, 0.86, 0.92)
	_pause_skills_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_vb.add_child(_pause_skills_label)

	# Bottom section: 4 Quick-Access Slots (Sekiro style: click slot -> picker)
	var quick_panel := PanelContainer.new()
	quick_panel.add_theme_stylebox_override("panel", _make_dark_panel_style())
	page.add_child(quick_panel)

	var quick_vb := VBoxContainer.new()
	quick_vb.add_theme_constant_override("separation", 6)
	quick_panel.add_child(quick_vb)

	var q_hdr := Label.new()
	q_hdr.text = "ЯЧЕЙКИ БЫСТРОГО ДОСТУПА (НАЖМИ НА ЯЧЕЙКУ, ЧТОБЫ ПОСТАВИТЬ ПРЕДМЕТ)"
	q_hdr.add_theme_font_size_override("font_size", 11)
	q_hdr.modulate = Color(0.96, 0.84, 0.44)
	quick_vb.add_child(q_hdr)

	var slots_row := HBoxContainer.new()
	slots_row.add_theme_constant_override("separation", 8)
	quick_vb.add_child(slots_row)

	_pause_quick_slots.clear()
	for i in range(ResourceCores2D.QUICK_SLOT_COUNT):
		var sbtn := Button.new()
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.custom_minimum_size = Vector2(0.0, 44.0)
		var slot_idx := i
		sbtn.pressed.connect(func() -> void: _open_quick_slot_picker(slot_idx))
		slots_row.add_child(sbtn)

		var hb := HBoxContainer.new()
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 6)
		sbtn.add_child(hb)

		var ic := IconSpriteControl.new(_ui_tex, _icon_rect("item_bandage"), 20.0)
		hb.add_child(ic)

		var lb := Label.new()
		lb.add_theme_font_size_override("font_size", 11)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lb)

		_pause_quick_slots.append({"btn": sbtn, "icon": ic, "lbl": lb})

	# Inline Quick-Slot Picker popup
	_pause_picker_panel = PanelContainer.new()
	_pause_picker_panel.add_theme_stylebox_override("panel", _make_dark_panel_style(Color(0.75, 0.62, 0.34, 0.95), Color(0.08, 0.085, 0.12, 0.98)))
	_pause_picker_panel.visible = false
	quick_vb.add_child(_pause_picker_panel)

	var pick_vb := VBoxContainer.new()
	pick_vb.add_theme_constant_override("separation", 6)
	_pause_picker_panel.add_child(pick_vb)

	var pick_top := HBoxContainer.new()
	pick_vb.add_child(pick_top)

	_pause_picker_title = Label.new()
	_pause_picker_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_picker_title.add_theme_font_size_override("font_size", 11)
	_pause_picker_title.modulate = Color(0.96, 0.84, 0.44)
	pick_top.add_child(_pause_picker_title)

	var close_pick := Button.new()
	close_pick.text = "Закрыть"
	close_pick.add_theme_font_size_override("font_size", 10)
	close_pick.pressed.connect(func() -> void: _pause_picker_panel.visible = false)
	pick_top.add_child(close_pick)

	_pause_picker_grid = GridContainer.new()
	_pause_picker_grid.columns = 4
	_pause_picker_grid.add_theme_constant_override("h_separation", 6)
	_pause_picker_grid.add_theme_constant_override("v_separation", 6)
	pick_vb.add_child(_pause_picker_grid)


func _build_pause_inventory_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 8)
	page.visible = false
	parent.add_child(page)
	_pause_tab_pages.append(page)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 6)
	page.add_child(sub_row)

	var subtabs: Array[Dictionary] = [
		{"id": "consumable", "label": "Расходники"},
		{"id": "weapon", "label": "Оружие"},
		{"id": "key", "label": "Ключевые"},
		{"id": "material", "label": "Материалы"},
	]
	_inv_subtab_btns.clear()
	for st in subtabs:
		var b := Button.new()
		b.text = str(st["label"])
		b.custom_minimum_size = Vector2(125.0, 28.0)
		b.add_theme_font_size_override("font_size", 11)
		var sid := str(st["id"])
		b.pressed.connect(func() -> void: _set_inventory_subtab(sid))
		sub_row.add_child(b)
		_inv_subtab_btns.append(b)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	page.add_child(split)

	# Left item list
	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(360.0, 0.0)
	list_panel.add_theme_stylebox_override("panel", _make_dark_panel_style())
	split.add_child(list_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_child(scroll)

	_inv_list_vbox = VBoxContainer.new()
	_inv_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_list_vbox.add_theme_constant_override("separation", 5)
	scroll.add_child(_inv_list_vbox)

	# Right detail panel
	var det_panel := PanelContainer.new()
	det_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	det_panel.add_theme_stylebox_override("panel", _make_dark_panel_style())
	split.add_child(det_panel)

	var det_vb := VBoxContainer.new()
	det_vb.add_theme_constant_override("separation", 8)
	det_panel.add_child(det_vb)

	var top_det := HBoxContainer.new()
	top_det.add_theme_constant_override("separation", 10)
	det_vb.add_child(top_det)

	_inv_detail_icon = IconSpriteControl.new(_ui_tex, _icon_rect("item_bandage"), 36.0)
	top_det.add_child(_inv_detail_icon)

	var name_vb := VBoxContainer.new()
	name_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_det.add_child(name_vb)

	_inv_detail_name = Label.new()
	_inv_detail_name.add_theme_font_size_override("font_size", 15)
	_inv_detail_name.modulate = Color(0.96, 0.88, 0.56)
	name_vb.add_child(_inv_detail_name)

	_inv_detail_meta = Label.new()
	_inv_detail_meta.add_theme_font_size_override("font_size", 11)
	_inv_detail_meta.modulate = Color(0.68, 0.78, 0.88)
	name_vb.add_child(_inv_detail_meta)

	det_vb.add_child(HSeparator.new())

	_inv_detail_desc = Label.new()
	_inv_detail_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inv_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inv_detail_desc.add_theme_font_size_override("font_size", 12)
	_inv_detail_desc.modulate = Color(0.86, 0.88, 0.92)
	det_vb.add_child(_inv_detail_desc)

	_inv_use_btn = Button.new()
	_inv_use_btn.text = "Использовать (выйдет из паузы и проиграет анимацию)"
	_inv_use_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_inv_use_btn.pressed.connect(_on_inventory_use_pressed)
	det_vb.add_child(_inv_use_btn)

	_inv_equip_btn = Button.new()
	_inv_equip_btn.text = "Экипировать оружие"
	_inv_equip_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_inv_equip_btn.pressed.connect(_on_inventory_equip_pressed)
	det_vb.add_child(_inv_equip_btn)

	_inv_assign_row = HBoxContainer.new()
	_inv_assign_row.add_theme_constant_override("separation", 6)
	det_vb.add_child(_inv_assign_row)

	var assign_lbl := Label.new()
	assign_lbl.text = "В пояс:"
	assign_lbl.add_theme_font_size_override("font_size", 11)
	assign_lbl.modulate = Color(0.92, 0.82, 0.48)
	_inv_assign_row.add_child(assign_lbl)

	_inv_assign_slot_btns.clear()
	for i in range(ResourceCores2D.QUICK_SLOT_COUNT):
		var sb := Button.new()
		sb.text = "Ячейка [%d]" % (i + 1)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.add_theme_font_size_override("font_size", 11)
		var slot_idx := i
		sb.pressed.connect(func() -> void: _assign_selected_to_quick_slot(slot_idx))
		_inv_assign_row.add_child(sb)
		_inv_assign_slot_btns.append(sb)


func _build_pause_settings_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 8)
	page.visible = false
	parent.add_child(page)
	_pause_tab_pages.append(page)

	var vis_hdr := Label.new()
	vis_hdr.text = "ВИДЕО И РАЗРЕШЕНИЕ"
	vis_hdr.add_theme_font_size_override("font_size", 12)
	vis_hdr.modulate = Color(0.96, 0.84, 0.44)
	page.add_child(vis_hdr)

	_res_btn = Button.new()
	_res_btn.text = "2D Рендер: 480×270 (F2)"
	_res_btn.pressed.connect(func() -> void: emit_signal("toggle_resolution_requested"))
	page.add_child(_res_btn)

	var ctrl_hdr := Label.new()
	ctrl_hdr.text = "УПРАВЛЕНИЕ"
	ctrl_hdr.add_theme_font_size_override("font_size", 12)
	ctrl_hdr.modulate = Color(0.56, 0.86, 1.0)
	page.add_child(ctrl_hdr)

	var controls := Label.new()
	controls.text = (
		"WASD — ход | Shift — бег | Tab — Lock-on | F — Взаимодействие\n"
		+ "Shift+Колесо / 1-2 — Оружие | Q/E + Колесо Вверх/Вниз — Навыки\n"
		+ "Z/X или ←/→ — листать 4 ячейки пояса | R — применить | Пробел — уворот | Ctrl — стелс\n"
		+ "ЛКМ — комбо / Удерж. ЛКМ — тяжёлый / Казнь | ПКМ — парирование/блок\n"
		+ "Идеальный уворот или парирование → ЛКМ: КОНТРАТАКА | ПКМ + ЛКМ при 100% Ядра ОК: УЛЬТИМЕЙТ"
	)
	controls.add_theme_font_size_override("font_size", 11)
	controls.modulate = Color(0.76, 0.80, 0.86)
	page.add_child(controls)

	page.add_child(HSeparator.new())

	var act_hdr := Label.new()
	act_hdr.text = "ДЕЙСТВИЯ СЕССИИ"
	act_hdr.add_theme_font_size_override("font_size", 12)
	act_hdr.modulate = Color(0.92, 0.72, 0.48)
	page.add_child(act_hdr)

	var btn_restart := Button.new()
	btn_restart.text = "Возродиться у Костра (Backspace)"
	btn_restart.pressed.connect(func() -> void:
		_toggle_pause()
		emit_signal("restart_requested")
	)
	page.add_child(btn_restart)

	var btn_full_reset := Button.new()
	btn_full_reset.text = "Сбросить мир заново (Новая попытка)"
	btn_full_reset.pressed.connect(func() -> void:
		_toggle_pause()
		emit_signal("full_reset_requested")
	)
	page.add_child(btn_full_reset)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)

	var btn_quit := Button.new()
	btn_quit.text = "Выход из игры"
	btn_quit.custom_minimum_size = Vector2(0.0, 34.0)
	btn_quit.modulate = Color(1.0, 0.65, 0.65)
	btn_quit.pressed.connect(func() -> void: get_tree().quit())
	page.add_child(btn_quit)


func _set_pause_tab(tab_idx: int) -> void:
	_pause_active_tab = clampi(tab_idx, 0, _pause_tab_pages.size() - 1)
	for i in range(_pause_tab_pages.size()):
		_pause_tab_pages[i].visible = (i == _pause_active_tab)
	for i in range(_pause_tab_btns.size()):
		var b := _pause_tab_btns[i]
		b.modulate = Color(1.0, 0.88, 0.48) if i == _pause_active_tab else Color(0.76, 0.80, 0.86)
	if _pause_picker_panel != null:
		_pause_picker_panel.visible = false
	if _pause_active_tab == 0:
		_refresh_pause_char_page()
	elif _pause_active_tab == 1:
		_set_inventory_subtab(_inv_subtab)


func _refresh_pause_char_page() -> void:
	if _last_player == null or not is_instance_valid(_last_player):
		return
	var c := _last_player.cores
	var ult := _last_player.get_active_ultimate()
	if _pause_stats_label != null:
		var ult_status := "ГОТОВ [ПКМ+ЛКМ]" if c.is_ultimate_ready() else ("%d%%" % int(round(c.get_core_ratio("focus") * 100.0)))
		var relic_status := "Открыта [E]" if c.relic_unlocked else "Не найдена (сундук Зоны 2)"
		_pause_stats_label.text = (
			"Главная Душа: Душа Воина\n"
			+ "Реликвия Мага: %s\n\n" % relic_status
			+ "Здоровье (ОЗ): %d / %d\n" % [int(round(c.hp)), int(round(c.max_hp))]
			+ "Ядро ОЗ (×%.1f): %d / %d (%d%%)\n" % [c.hp_core_capacity_mult, int(round(c.hp_core)), int(round(c.get_core_max("hp"))), int(round(c.get_core_ratio("hp") * 100.0))]
			+ "Стамина: %d / %d  |  Ядро Стам: %d%%\n" % [int(round(c.stamina)), int(round(c.max_stamina)), int(round(c.get_core_ratio("stamina") * 100.0))]
			+ "Шкала ОК: %d / %d  |  Ядро ОК (Ульт): %s\n" % [int(round(c.focus)), int(round(c.max_focus)), ult_status]
			+ "Золото: %d" % c.gold
		)

	if _last_player.current_weapon != null and _pause_char_weapon_icon != null:
		var wid := _last_player.current_weapon.id
		_pause_char_weapon_icon.region = _icon_rect("weapon_ash_greataxe" if wid == "ash_greataxe" else "weapon_north_sword")
		_pause_char_weapon_icon.queue_redraw()
		_pause_char_weapon_label.text = "%s — %s" % [_last_player.current_weapon.display_name, _last_player.current_weapon.passive_desc]

	if _pause_skills_label != null:
		var q_act := _last_player.get_active_q_skill()
		var q_lines: Array[String] = []
		for q in _last_player.q_skills:
			var mark := "▶ " if str(q.get("id", "")) == str(q_act.get("id", "")) else "  • "
			q_lines.append("%s[Q] %s (%d ОК)" % [mark, str(q.get("name", "")), int(q.get("cost", 0))])
		var e_lines: Array[String] = []
		if c.relic_unlocked:
			var e_act := _last_player.get_active_e_skill()
			for e in _last_player.e_skills:
				var mark := "▶ " if str(e.get("id", "")) == str(e_act.get("id", "")) else "  • "
				e_lines.append("%s[E] %s (%d ОК)" % [mark, str(e.get("name", "")), int(e.get("cost", 0))])
		else:
			e_lines.append("  • [E] Заблокировано (нужна Реликвия Мага)")
		_pause_skills_label.text = (
			"Навыки Главной Души (Q, колесо вверх):\n"
			+ "\n".join(q_lines)
			+ "\n\nНавыки Реликвии (E, колесо вниз):\n"
			+ "\n".join(e_lines)
			+ "\n\nУльтимейт [ПКМ+ЛКМ]: %s (%s)" % [str(ult.get("name", "")), str(ult.get("subtitle", ""))]
		)

	for i in range(mini(_pause_quick_slots.size(), ResourceCores2D.QUICK_SLOT_COUNT)):
		var entry: Dictionary = _pause_quick_slots[i]
		var ic: IconSpriteControl = entry["icon"]
		var lb: Label = entry["lbl"]
		var it := c.get_quick_slot_item(i)
		if it.is_empty():
			ic.visible = false
			lb.text = "[%d] Пусто" % (i + 1)
			lb.modulate = Color(0.58, 0.62, 0.70)
		else:
			ic.visible = true
			ic.region = _icon_rect(str(it.get("icon", "item_bandage")))
			ic.queue_redraw()
			var tot := c.get_item_total_count(str(it.get("id", "")))
			lb.text = "[%d] %s (%d)" % [i + 1, str(it.get("name", "")), tot]
			lb.modulate = Color(0.96, 0.92, 0.82)


func _open_quick_slot_picker(slot_idx: int) -> void:
	if _last_player == null or not is_instance_valid(_last_player):
		return
	_pause_edit_slot = slot_idx
	_pause_picker_title.text = "Выбери предмет для ячейки [%d]:" % (slot_idx + 1)
	for ch in _pause_picker_grid.get_children():
		ch.queue_free()

	var c := _last_player.cores
	for it in c.belt_items:
		var iid := str(it.get("id", ""))
		var tot := c.get_item_total_count(iid)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180.0, 28.0)
		btn.add_theme_font_size_override("font_size", 10)
		var tag := " [вне боя]" if not bool(it.get("combat_allowed", true)) else ""
		btn.text = "%s (%d)%s" % [str(it.get("name", "")), tot, tag]
		btn.pressed.connect(func() -> void:
			c.set_quick_slot(slot_idx, iid)
			_pause_picker_panel.visible = false
			_refresh_pause_char_page()
			_sync_belt_cells(_last_player)
		)
		_pause_picker_grid.add_child(btn)

	var clear_btn := Button.new()
	clear_btn.custom_minimum_size = Vector2(180.0, 28.0)
	clear_btn.add_theme_font_size_override("font_size", 10)
	clear_btn.text = "× Очистить ячейку"
	clear_btn.pressed.connect(func() -> void:
		c.set_quick_slot(slot_idx, "")
		_pause_picker_panel.visible = false
		_refresh_pause_char_page()
		_sync_belt_cells(_last_player)
	)
	_pause_picker_grid.add_child(clear_btn)
	_pause_picker_panel.visible = true


func _set_inventory_subtab(sub_id: String) -> void:
	_inv_subtab = sub_id
	var order: Array[String] = ["consumable", "weapon", "key", "material"]
	for i in range(mini(_inv_subtab_btns.size(), order.size())):
		_inv_subtab_btns[i].modulate = Color(1.0, 0.88, 0.48) if order[i] == sub_id else Color(0.76, 0.80, 0.86)
	_refresh_inventory_list()


func _get_inventory_entries(sub_id: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if _last_player == null or not is_instance_valid(_last_player):
		return entries
	var c := _last_player.cores
	match sub_id:
		"consumable":
			for it in c.belt_items:
				var iid := str(it.get("id", ""))
				var in_belt := int(it.get("charges", 0))
				var in_stash := int(c.stash.get(iid, 0))
				entries.append({
					"id": iid,
					"kind": "consumable",
					"name": str(it.get("name", "")),
					"icon": str(it.get("icon", "item_bandage")),
					"count": in_belt + in_stash,
					"meta": "В поясе: %d/%d  |  В запасе: %d  |  %s" % [
						in_belt,
						int(it.get("max_charges", 1)),
						in_stash,
						"Можно в бою" if bool(it.get("combat_allowed", true)) else "Только вне боя",
					],
					"desc": str(it.get("desc", "")),
					"combat_allowed": bool(it.get("combat_allowed", true)),
				})
		"weapon":
			var weapon_ids: Array[String] = ["north_sword", "ash_greataxe"]
			for wid in weapon_ids:
				var w: WeaponDb2D.WeaponDef = WeaponDb2D.get_weapon(wid)
				var eq: bool = (_last_player.current_weapon != null and _last_player.current_weapon.id == wid)
				entries.append({
					"id": wid,
					"kind": "weapon",
					"name": w.display_name + (" [В руках]" if eq else ""),
					"icon": "weapon_ash_greataxe" if wid == "ash_greataxe" else "weapon_north_sword",
					"count": 1,
					"equipped": eq,
					"meta": "Пассив: %s  |  Оффхэнд: %s" % [w.passive_name, "Щит" if w.has_offhand_shield else "Двуручный хват"],
					"desc": "%s\nКонтратаки: %s / %s." % [w.passive_desc, w.dodge_counter_name, w.parry_counter_name],
				})
		"key":
			entries.append({
				"id": "soul_warrior",
				"kind": "key",
				"name": "Душа Воина",
				"icon": "vessel_full",
				"count": 1,
				"meta": "Ключевой предмет — Главная Душа",
				"desc": "Основная Душа Сосуда. Открывает навыки [Q] (Рассечение Земли, Железный Натиск) и базовый Ультимейт «Раскол Стали».",
			})
			if c.relic_unlocked:
				entries.append({
					"id": "mage_relic",
					"kind": "key",
					"name": "Реликвия Мага",
					"icon": "icon_relic",
					"count": 1,
					"meta": "Ключевой предмет — Реликвия Саб-класса [E]",
					"desc": "Открывает заклинания [E] (Искра Пепла, Морозный Шип) и преобразует Ультимейт [ПКМ+ЛКМ] в стихийную связку.",
				})
		"material":
			if c.meat_count > 0:
				entries.append({
					"id": "mat_meat",
					"kind": "material",
					"name": "Сырая оленина",
					"icon": "ing_meat",
					"count": c.meat_count,
					"meta": "Материал для будущего крафта у Костра",
					"desc": "Свежее мясо северного зверя. Понадобится для походного крафта у Костра Пепла.",
				})
			if c.herb_count > 0:
				entries.append({
					"id": "mat_herb",
					"kind": "material",
					"name": "Северные травы",
					"icon": "ing_herb",
					"count": c.herb_count,
					"meta": "Материал для будущего крафта у Костра",
					"desc": "Морозостойкие коренья и травы. Понадобятся для алхимии и варки настоек у Костра.",
				})
	return entries


func _refresh_inventory_list() -> void:
	for ch in _inv_list_vbox.get_children():
		ch.queue_free()
	var entries := _get_inventory_entries(_inv_subtab)
	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "В этой категории пока пусто."
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.modulate = Color(0.60, 0.64, 0.72)
		_inv_list_vbox.add_child(empty_lbl)
		_inv_selected_id = ""
		_refresh_inventory_detail(entries)
		return

	var found_sel := false
	for e in entries:
		if str(e["id"]) == _inv_selected_id:
			found_sel = true
			break
	if not found_sel:
		_inv_selected_id = str(entries[0]["id"])

	for e in entries:
		var eid := str(e["id"])
		var cnt := int(e["count"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0.0, 32.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = "      %s  ×%d" % [str(e["name"]), cnt] if str(e["kind"]) != "weapon" else ("      " + str(e["name"]))
		if eid == _inv_selected_id:
			btn.modulate = Color(1.0, 0.90, 0.56)
		elif cnt <= 0:
			btn.modulate = Color(0.56, 0.58, 0.64)
		var ic := IconSpriteControl.new(_ui_tex, _icon_rect(str(e["icon"])), 18.0)
		ic.position = Vector2(6.0, 7.0)
		btn.add_child(ic)
		btn.pressed.connect(func() -> void:
			_inv_selected_id = eid
			_refresh_inventory_list()
		)
		_inv_list_vbox.add_child(btn)

	_refresh_inventory_detail(entries)


func _refresh_inventory_detail(entries: Array[Dictionary]) -> void:
	var sel: Dictionary = {}
	for e in entries:
		if str(e["id"]) == _inv_selected_id:
			sel = e
			break
	if sel.is_empty():
		_inv_detail_icon.visible = false
		_inv_detail_name.text = "Ничего не выбрано"
		_inv_detail_meta.text = ""
		_inv_detail_desc.text = ""
		_inv_use_btn.visible = false
		_inv_equip_btn.visible = false
		_inv_assign_row.visible = false
		return

	_inv_detail_icon.visible = true
	_inv_detail_icon.region = _icon_rect(str(sel["icon"]))
	_inv_detail_icon.queue_redraw()
	_inv_detail_name.text = str(sel["name"])
	_inv_detail_meta.text = str(sel["meta"])
	_inv_detail_desc.text = str(sel["desc"])

	var kind := str(sel["kind"])
	if kind == "consumable":
		var cnt := int(sel["count"])
		var combat_blocked := _last_player != null and _last_player.in_combat and not bool(sel.get("combat_allowed", true))
		_inv_use_btn.visible = true
		_inv_use_btn.disabled = (cnt <= 0 or combat_blocked)
		_inv_use_btn.text = "Нельзя есть в бою" if combat_blocked else ("Нет зарядов" if cnt <= 0 else "Использовать (с анимацией в мире)")
		_inv_equip_btn.visible = false
		_inv_assign_row.visible = true
		for i in range(mini(_inv_assign_slot_btns.size(), ResourceCores2D.QUICK_SLOT_COUNT)):
			var cur_q: String = _last_player.cores.quick_slots[i] if (_last_player != null and i < _last_player.cores.quick_slots.size()) else ""
			_inv_assign_slot_btns[i].disabled = (cur_q == _inv_selected_id)
	elif kind == "weapon":
		_inv_use_btn.visible = false
		_inv_assign_row.visible = false
		_inv_equip_btn.visible = true
		_inv_equip_btn.disabled = bool(sel.get("equipped", false))
	else:
		_inv_use_btn.visible = false
		_inv_equip_btn.visible = false
		_inv_assign_row.visible = false


func _on_inventory_use_pressed() -> void:
	if _inv_selected_id == "" or _last_player == null:
		return
	var target_id := _inv_selected_id
	_toggle_pause()
	emit_signal("inventory_use_item_requested", target_id)


func _on_inventory_equip_pressed() -> void:
	if _inv_selected_id == "":
		return
	emit_signal("weapon_equip_requested", _inv_selected_id)
	_refresh_inventory_list()


func _assign_selected_to_quick_slot(slot_idx: int) -> void:
	if _last_player == null or _inv_selected_id == "":
		return
	_last_player.cores.set_quick_slot(slot_idx, _inv_selected_id)
	_sync_belt_cells(_last_player)
	_refresh_inventory_list()


func _build_bonfire_menu() -> void:
	_bonfire_overlay = ColorRect.new()
	_bonfire_overlay.color = Color(0.04, 0.03, 0.03, 0.84)
	_bonfire_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bonfire_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_bonfire_overlay.visible = false
	add_child(_bonfire_overlay)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.position = Vector2(-260.0, -195.0)
	vbox.custom_minimum_size = Vector2(520.0, 390.0)
	vbox.add_theme_constant_override("separation", 8)
	_bonfire_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "КОСТЁР ПЕПЛА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(1.0, 0.78, 0.38)
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Нажмите «Отдохнуть», чтобы обновить карту, врагов и восстановить силы."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(0.84, 0.82, 0.76)
	vbox.add_child(sub)

	_bonfire_cores_label = Label.new()
	_bonfire_cores_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bonfire_cores_label.add_theme_font_size_override("font_size", 11)
	_bonfire_cores_label.modulate = Color(0.95, 0.84, 0.44)
	vbox.add_child(_bonfire_cores_label)

	var btn_rest := Button.new()
	btn_rest.text = "Отдохнуть (Шкалы 100%, все Ядра ≥ 50%, респаун врагов)"
	btn_rest.custom_minimum_size = Vector2(0.0, 34.0)
	btn_rest.pressed.connect(func() -> void: emit_signal("bonfire_rest_requested"))
	vbox.add_child(btn_rest)

	var btn_soul := Button.new()
	btn_soul.text = "Закалка Сосуда и Боевая Мощь (Бусины / Воспоминания — скоро)"
	btn_soul.disabled = true
	vbox.add_child(btn_soul)

	var btn_craft := Button.new()
	btn_craft.text = "Крафт у костра (скоро)"
	btn_craft.disabled = true
	vbox.add_child(btn_craft)

	var btn_time := Button.new()
	btn_time.text = "Перемотка времени — сутки (скоро)"
	btn_time.disabled = true
	vbox.add_child(btn_time)

	var btn_leave := Button.new()
	btn_leave.text = "Встать от костра [F / Esc]"
	btn_leave.custom_minimum_size = Vector2(0.0, 32.0)
	btn_leave.pressed.connect(close_bonfire_menu)
	vbox.add_child(btn_leave)


func _build_merchant_menu() -> void:
	_merchant_overlay = ColorRect.new()
	_merchant_overlay.color = Color(0.03, 0.04, 0.05, 0.85)
	_merchant_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_merchant_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_merchant_overlay.visible = false
	add_child(_merchant_overlay)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.position = Vector2(-280.0, -220.0)
	vbox.custom_minimum_size = Vector2(560.0, 440.0)
	vbox.add_theme_constant_override("separation", 7)
	_merchant_overlay.add_child(vbox)

	var title := Label.new()
	title.text = "СТРАННИК У КОСТРА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.modulate = Color(0.92, 0.80, 0.46)
	vbox.add_child(title)

	var quote := Label.new()
	quote.text = "«Холод пробирает до костей, путник. Запасись леденцами, едой и солью.»"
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
		var item_name: String = str(entry["name"])
		var desc: String = str(entry["desc"])
		var icon_tag: String = str(entry["icon"])
		var price: int = int(entry["price"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0.0, 32.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "      %s — %d з.  |  %s" % [item_name, price, desc]
		var ic := IconSpriteControl.new(_ui_tex, _icon_rect(icon_tag), 18.0)
		ic.position = Vector2(7.0, 7.0)
		btn.add_child(ic)
		btn.pressed.connect(func() -> void: emit_signal("merchant_buy_requested", item_id))
		vbox.add_child(btn)
		_merchant_buttons.append({
			"btn": btn,
			"id": item_id,
			"name": item_name,
			"desc": desc,
			"price": price,
		})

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
