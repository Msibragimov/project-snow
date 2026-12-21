class_name Hud2D
extends CanvasLayer

signal restart_requested
signal full_reset_requested
signal toggle_resolution_requested
signal bonfire_rest_requested
signal bonfire_meditate_requested
signal bonfire_closed
signal merchant_buy_requested(item_id: String)
signal merchant_closed
signal pause_opened
signal pause_closed
signal inventory_use_item_requested(item_id: String)
signal weapon_equip_requested(weapon_id: String)
signal class_style_selected(style_id: String)
signal class_relic_selected(soul_id: String)

var _ui_tex: Texture2D
var _frames_tex: Texture2D

var _hud_root: Control
var _hp_badge: HudWidgets2D.CoreBadgeControl
var _focus_badge: HudWidgets2D.CoreBadgeControl
var _focus_ult_ready_label: Label

var _hp_fill: ColorRect
var _hp_hot_fill: ColorRect
var _hp_break_flash: ColorRect
var _focus_fill: ColorRect

var _dodge_pips: Array[HudWidgets2D.DodgePipControl] = []
var _dodge_key_label: Label

var _status_strip: HBoxContainer
var _status_slots: Array[Dictionary] = []

# Bottom-Left Minimalist Souls Cluster
var _slot_q: HudWidgets2D.HudSlotControl
var _slot_q_key: Label
var _slot_q_cost: Label
var _slot_weapon: HudWidgets2D.HudSlotControl
var _slot_e: HudWidgets2D.HudSlotControl
var _slot_e_key: Label
var _slot_e_cost: Label
var _belt_cells: Array[Dictionary] = []
var _belt_cast_bg: ColorRect
var _belt_cast_fill: ColorRect
var _switch_hint_label: Label
var _switch_hint_timer: float = 0.0

# Bottom-Center & Bottom-Right
var _counter_box: HBoxContainer
var _counter_icon: HudWidgets2D.IconSpriteControl
var _counter_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0
var _gold_label: Label
var _pouch_compass_label: Label
var _interact_prompt: Label

# Delegated UI Modules
var _enemy_overlay: HudEnemyOverlay2D
var _pause_menu: HudPauseMenu2D
var _modals: HudModals2D
var _class_menu: HudClassMenu2D
var _skill_tree: HudSkillTree2D

var _last_player: Player2D = null
var _combat_timer: float = 4.0
var _hud_alpha: float = 1.0
var _hot_break_timer: float = 0.0
var _is_paused: bool = false
var _last_q_id: String = ""
var _last_e_id: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	InputBindings2D.ensure_initialized()
	_ui_tex = AssetCache2D.get_texture("res://assets/sprites_2d/ui_icons.png")
	_frames_tex = AssetCache2D.get_texture("res://assets/sprites_2d/ui_hud_frames.png")
	_build_hud()
	_build_submodules()
	_refresh_keybind_hints()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_sync_overlay_rects)
	_sync_overlay_rects()


func _sync_overlay_rects() -> void:
	for ctrl in [_hud_root, _enemy_overlay, _pause_menu, _modals, _class_menu, _skill_tree]:
		if ctrl != null and is_instance_valid(ctrl):
			(ctrl as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Плейсхолдеры для иконок, которых ещё нет в ui_icons (их рисует тред графики).
const ICON_PLACEHOLDERS: Dictionary = {
	"status_burn": "skill_ember",
	"weapon_warden_mace": "weapon_north_sword",
	"weapon_twin_cleavers": "weapon_ash_greataxe",
	"weapon_twin_daggers": "weapon_north_sword",
	"weapon_viper_sickle": "weapon_north_sword",
	"weapon_katana": "weapon_north_sword",
	"weapon_naginata": "weapon_ash_greataxe",
	"weapon_frost_staff": "skill_frost",
	"weapon_rune_blade": "weapon_north_sword",
	"weapon_cinder_gauntlet": "skill_ember",
	"weapon_ember_staff": "skill_ember",
	"skill_shield_ram": "skill_rush",
	"skill_warden_oath": "icon_counter",
	"skill_blood_whirl": "status_bleed",
	"skill_shadow_step": "icon_stealth",
	"skill_smoke_veil": "icon_stealth",
	"skill_iaido": "skill_rush",
	"skill_blade_wave": "skill_rush",
	"skill_frost_ring": "skill_frost",
	"skill_fire_fan": "skill_ember",
	"skill_venom_dagger": "status_poison",
	"item_throwing_knives": "weapon_north_sword",
	"item_fire_flask": "item_ash_resin",
	"item_frost_salt": "status_frost",
	"item_poison_oil": "status_poison",
	"item_smoke_bomb": "icon_stealth",
}


func _icon_rect(tag_name: String) -> Rect2:
	if not AssetCache2D.get_sprite_meta("ui_icons").get("tags", {}).has(tag_name):
		tag_name = str(ICON_PLACEHOLDERS.get(tag_name, tag_name))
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
	return _modals != null and _modals.is_bonfire_open


func is_merchant_open() -> bool:
	return _modals != null and _modals.is_merchant_open


func is_match_ended() -> bool:
	return _modals != null and _modals.match_ended


func is_any_modal_open() -> bool:
	return _is_paused or is_bonfire_open() or is_merchant_open() or is_match_ended() or is_class_menu_open()


func is_menu_open() -> bool:
	return _is_paused or is_bonfire_open() or is_merchant_open() or is_class_menu_open()


func is_class_menu_open() -> bool:
	return _class_menu != null and _class_menu.is_open


func is_skill_tree_open() -> bool:
	return _skill_tree != null and _skill_tree.is_open


func open_skill_tree(player: Player2D) -> void:
	if player == null or _skill_tree == null:
		return
	_skill_tree.open_menu(player)


func open_class_menu(player: Player2D) -> void:
	if player == null or _class_menu == null:
		return
	_last_player = player
	_sync_overlay_rects()
	player.lock_combat_input(0.25)
	_class_menu.open_menu(player)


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
		_show_switch_hint("[%s] %s" % [InputBindings2D.get_compact_hint("skill_q"), str(q_sk.get("name", ""))], Color(0.96, 0.82, 0.44))
	elif e_id != _last_e_id and _last_e_id != "":
		if player.cores.relic_unlocked:
			_show_switch_hint("[%s] %s" % [InputBindings2D.get_compact_hint("skill_e"), str(e_sk.get("name", ""))], Color(0.56, 0.86, 1.0))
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
	if _pause_menu != null:
		_pause_menu.set_resolution_label(w, h)


func set_weapon_info(weapon_def: WeaponDb2D.WeaponDef, silent: bool = false) -> void:
	if weapon_def == null:
		return
	if _slot_weapon != null:
		_slot_weapon.icon_region = _icon_rect(weapon_def.icon_tag)
		_slot_weapon.queue_redraw()
	if not silent:
		_show_switch_hint(weapon_def.display_name, Color(0.95, 0.90, 0.76))


func open_bonfire_menu(player: Player2D) -> void:
	_last_player = player
	_is_paused = false
	_sync_overlay_rects()
	if _pause_menu != null:
		_pause_menu.close_menu()
	if _modals != null:
		_modals.open_bonfire_menu(player)


func close_bonfire_menu() -> void:
	if is_skill_tree_open():
		_skill_tree.close_menu()
	if _modals != null:
		_modals.close_bonfire_menu()


func refresh_bonfire_menu(player: Player2D) -> void:
	if _modals != null:
		_modals.refresh_bonfire_menu(player)


func open_merchant_menu(player: Player2D) -> void:
	_last_player = player
	_is_paused = false
	_sync_overlay_rects()
	if _pause_menu != null:
		_pause_menu.close_menu()
	if _modals != null:
		_modals.open_merchant_menu(player)


func close_merchant_menu() -> void:
	if _modals != null:
		_modals.close_merchant_menu()


func refresh_merchant_menu(player: Player2D) -> void:
	if _modals != null:
		_modals.refresh_merchant_menu(player)


func show_outcome(victory: bool) -> void:
	_sync_overlay_rects()
	if _modals != null:
		_modals.show_outcome(victory)


func clear_outcome() -> void:
	if _modals != null:
		_modals.clear_outcome()
	_combat_timer = 4.0


func _unhandled_input(event: InputEvent) -> void:
	if _pause_menu != null and _pause_menu.is_listening_for_bind():
		return
	if event.is_action_pressed("class_menu") and not is_any_modal_open() and _last_player != null:
		if _last_player._state != Player2D.State.DEAD:
			open_class_menu(_last_player)
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause_menu"):
		if is_bonfire_open():
			close_bonfire_menu()
		elif is_merchant_open():
			close_merchant_menu()
		else:
			_toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart_fight") and (_is_paused or is_match_ended() or is_bonfire_open() or is_merchant_open()):
		if is_bonfire_open():
			close_bonfire_menu()
		if is_merchant_open():
			close_merchant_menu()
		if _is_paused:
			_toggle_pause()
		emit_signal("restart_requested")
		get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	_is_paused = not _is_paused
	get_tree().paused = _is_paused
	if _is_paused:
		_sync_overlay_rects()
		if _last_player != null:
			_last_player.lock_combat_input(0.25)
		_pause_menu.open_menu(_last_player)
		emit_signal("pause_opened")
	else:
		_pause_menu.close_menu()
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
	var ult_info := player.get_charged_skill()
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
		or c.focus < c.max_focus - 1.5
		or c.dodge_charges < c.max_dodge_charges
		or c.hp_hot_remaining > 0.1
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

	# Top-Left: 2 Combat Cores + 2 Vital Bars + 2 Dodge Pips
	_hp_badge.ratio = c.get_core_ratio("hp")
	_hp_badge.gold = c.get_core_gold("hp")
	_hp_badge.pulse_time += delta
	_hp_badge.queue_redraw()

	_focus_badge.ratio = c.get_core_ratio("focus")
	_focus_badge.gold = c.get_core_gold("focus")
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

	var focus_ratio := clampf(c.focus / maxf(c.max_focus, 1.0), 0.0, 1.0)
	_focus_fill.size.x = 162.0 * focus_ratio
	_focus_fill.color = Color(0.86, 0.30, 0.42, 1.0) if c.is_focus_depleted else Color(0.20, 0.56, 0.90, 1.0)

	if _focus_ult_ready_label != null:
		if ult_ready:
			var pulse := 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.008)
			_focus_ult_ready_label.visible = true
			_focus_ult_ready_label.text = "✦ ПОТОК +15%% | [Q] ЗАРЯЖЕН: %s" % str(ult_info.get("name", "—"))
			_focus_ult_ready_label.modulate = Color(ult_tint.r, ult_tint.g, ult_tint.b, pulse)
		else:
			_focus_ult_ready_label.visible = false

	for i in range(_dodge_pips.size()):
		var pip := _dodge_pips[i]
		pip.visible = i < c.max_dodge_charges
		pip.fill_ratio = c.get_dodge_pip_fill(i)
		pip.is_poisoned = c.poison_active_timer > 0.0
		pip.queue_redraw()

	_update_status_icons(player, c)

	# Bottom-Left Combat Cards: [Q] | [Weapon] | [E]
	var q_sk := player.get_active_q_skill()
	if not q_sk.is_empty():
		var q_cost := float(q_sk.get("cost", 0.0))
		_slot_q.icon_region = _icon_rect(str(q_sk.get("icon", "skill_earth")))
		var q_charged := player.is_charged_ready()
		_slot_q.icon_tint = Color.WHITE if (c.focus >= q_cost or q_charged) else Color(0.42, 0.45, 0.52, 0.75)
		_slot_q.overlay_glow = Color(ult_tint.r, ult_tint.g, ult_tint.b, 0.20 + 0.12 * sin(Time.get_ticks_msec() * 0.008)) if q_charged else Color(0, 0, 0, 0)
		_slot_q.queue_redraw()
		_slot_q_cost.text = "✦" if q_charged else "%d" % int(q_cost)
		_slot_q_cost.modulate = ult_tint if q_charged else (Color(0.56, 0.86, 1.0) if c.focus >= q_cost else Color(0.75, 0.35, 0.35))

	if player.current_weapon != null:
		_slot_weapon.icon_region = _icon_rect(player.current_weapon.icon_tag)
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

	_sync_belt_cells(player)

	var cast_prog := player.get_item_cast_progress()
	_belt_cast_bg.visible = player._state == Player2D.State.USING_ITEM
	_belt_cast_fill.size.x = 160.0 * cast_prog

	if player.is_counter_ready():
		_counter_box.visible = true
		_counter_label.text = "КОНТРАТАКА [%s]" % InputBindings2D.get_compact_hint("attack_primary")
		var ct: Color = player.current_weapon.counter_tint if player.current_weapon != null else Color(0.70, 0.96, 1.0)
		_counter_label.modulate = ct
		_counter_icon.icon_tint = ct
		_counter_icon.queue_redraw()
	else:
		_counter_box.visible = false

	_gold_label.text = "%d" % c.gold
	if bool(pouch_info.get("active", false)):
		var p_pos: Vector2 = pouch_info.get("pos", Vector2.ZERO)
		var delta_p := p_pos - player.global_position
		var dist_tiles := int(round(IsoMath.iso_distance(player.global_position, p_pos) / 18.0))
		_pouch_compass_label.visible = true
		_pouch_compass_label.text = "%s %dм (%d)" % [_dir_arrow(delta_p), maxi(1, dist_tiles), int(pouch_info.get("amount", 0))]
	else:
		_pouch_compass_label.visible = false

	if not nearest_interact.is_empty() and cam != null and not is_bonfire_open() and not is_merchant_open():
		var ipos: Vector2 = nearest_interact["pos"]
		var i_vp := cam.get_canvas_transform() * (ipos + Vector2(0.0, -40.0))
		var ix := screen_rect.position.x + (i_vp.x / float(maxi(viewport_size.x, 1))) * screen_rect.size.x
		var iy := screen_rect.position.y + (i_vp.y / float(maxi(viewport_size.y, 1))) * screen_rect.size.y
		_interact_prompt.visible = true
		_interact_prompt.text = str(nearest_interact.get("prompt", "[%s]" % InputBindings2D.get_compact_hint("interact")))
		_interact_prompt.position = Vector2(ix - 80.0, iy - 16.0)
	else:
		_interact_prompt.visible = false

	if _enemy_overlay != null:
		_enemy_overlay.update_enemies(delta, enemies, player.lock_on_target, cam, viewport_size, screen_rect)


func _sync_belt_cells(player: Player2D) -> void:
	if player == null:
		return
	var c := player.cores
	var item_frame_idle := _frame_rect("slot_item")
	var item_frame_active := _frame_rect("slot_item_active")
	for idx in range(_belt_cells.size()):
		var cell: Dictionary = _belt_cells[idx]
		var b_item: Dictionary = c.get_quick_slot_item(idx)
		var slot: HudWidgets2D.HudSlotControl = cell["slot"]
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
		var base_tint: Color = b_item.get("icon_tint", Color.WHITE)
		slot.icon_tex = _ui_tex
		slot.icon_region = _icon_rect(str(b_item.get("icon", "item_bandage")))
		if charges <= 0:
			slot.icon_tint = Color(base_tint.r * 0.38, base_tint.g * 0.40, base_tint.b * 0.46, 0.50)
		elif combat_blocked:
			slot.icon_tint = Color(base_tint.r * 0.52, base_tint.g * 0.34, base_tint.b * 0.34, 0.50)
		else:
			slot.icon_tint = base_tint
		slot.queue_redraw()
		cnt_lbl.text = "∞" if bool(b_item.get("infinite", false)) else "%d" % charges
		cnt_lbl.modulate = Color(0.98, 0.94, 0.82) if (charges > 0 and not combat_blocked) else Color(0.55, 0.35, 0.35)


func _update_status_icons(player: Player2D, c: ResourceCores2D) -> void:
	var active: Array[Dictionary] = []
	if player.soul_in_shadow:
		active.append({"icon": "vessel_broken", "txt": "ТЕНЬ", "col": Color(0.68, 0.70, 0.78)})
	if player.is_stealth:
		active.append({"icon": "icon_stealth", "txt": "", "col": Color(0.62, 0.80, 0.98)})
	if player.empowered_strike:
		active.append({"icon": "icon_counter", "txt": "+30%", "col": Color(1.0, 0.88, 0.42)})
	if player.is_parry_stunned():
		active.append({"icon": "status_stun", "txt": "ПАРИР", "col": Color(1.0, 0.42, 0.28)})
	if c.is_focus_depleted:
		active.append({"icon": "status_dazed", "txt": "0 ОК", "col": Color(0.92, 0.42, 0.56)})
	if c.is_hp_gold_active():
		active.append({"icon": "meal_venison", "txt": "%.0fс" % c.meal_buff_timer, "col": Color(1.0, 0.84, 0.38)})
	elif c.is_focus_gold_active():
		active.append({"icon": "item_ration", "txt": "%.0fс" % c.meal_buff_timer, "col": Color(1.0, 0.84, 0.38)})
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
	if c.burn_active_timer > 0.0:
		active.append({"icon": "status_burn", "txt": "%.0fс" % c.burn_active_timer, "col": Color(1.0, 0.56, 0.22)})
	if player.oath_timer > 0.0:
		active.append({"icon": "skill_warden_oath", "txt": "%.0fс" % player.oath_timer, "col": Color(1.0, 0.90, 0.56)})
	if c.frost_salt_timer > 0.0:
		active.append({"icon": "item_frost_salt", "txt": "%.0fс" % c.frost_salt_timer, "col": Color(0.60, 0.90, 1.0)})
	if c.poison_oil_timer > 0.0:
		active.append({"icon": "item_poison_oil", "txt": "%.0fс" % c.poison_oil_timer, "col": Color(0.52, 0.88, 0.36)})
	if c.meal_buff_timer > 0.0 and c.active_meal_id == "fish_stew":
		active.append({"icon": "meal_stew", "txt": "%.0fс" % c.meal_buff_timer, "col": Color(0.84, 0.78, 0.62)})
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
			var ic: HudWidgets2D.IconSpriteControl = slot["icon"]
			var lb: Label = slot["lbl"]
			box.visible = true
			ic.region = _icon_rect(str(item["icon"]))
			ic.icon_tint = item.get("icon_tint", Color.WHITE)
			ic.queue_redraw()
			lb.text = str(item["txt"])
			lb.modulate = item["col"]
			lb.visible = str(item["txt"]) != ""
		else:
			box.visible = false


func _refresh_keybind_hints() -> void:
	if _slot_q_key != null:
		_slot_q_key.text = InputBindings2D.get_compact_hint("skill_q")
	if _slot_e_key != null:
		_slot_e_key.text = InputBindings2D.get_compact_hint("skill_e")
	if _dodge_key_label != null:
		_dodge_key_label.text = "РЫВОК [%s]" % InputBindings2D.get_compact_hint("dodge")
	var belt_key := InputBindings2D.get_compact_hint("use_belt")
	for cell in _belt_cells:
		var r_lbl: Label = cell["key"]
		r_lbl.text = belt_key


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


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.name = "HudRoot"
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# ── TOP-LEFT: 2 Combat Cores + 2 Vital Bars + 2 Dodge Charges ───────────
	var top_left := Control.new()
	top_left.name = "TopLeftVitals"
	top_left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(top_left)

	_hp_badge = HudWidgets2D.CoreBadgeControl.new(_ui_tex, _icon_rect("core_hp"))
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

	_focus_badge = HudWidgets2D.CoreBadgeControl.new(_ui_tex, _icon_rect("core_focus"))
	_focus_badge.is_focus_ult_core = true
	_focus_badge.position = Vector2(18.0, 42.0)
	top_left.add_child(_focus_badge)

	var focus_bg := ColorRect.new()
	focus_bg.color = Color(0.05, 0.055, 0.08, 0.92)
	focus_bg.position = Vector2(44.0, 48.0)
	focus_bg.size = Vector2(166.0, 9.0)
	top_left.add_child(focus_bg)

	_focus_fill = ColorRect.new()
	_focus_fill.color = Color(0.20, 0.56, 0.90, 1.0)
	_focus_fill.position = Vector2(2.0, 2.0)
	_focus_fill.size = Vector2(162.0, 5.0)
	focus_bg.add_child(_focus_fill)

	_focus_ult_ready_label = Label.new()
	_focus_ult_ready_label.position = Vector2(216.0, 44.0)
	_focus_ult_ready_label.add_theme_font_size_override("font_size", 10)
	_focus_ult_ready_label.text = "✦ ПОТОК +15% | УЛЬТ [ПКМ+ЛКМ]"
	_focus_ult_ready_label.visible = false
	top_left.add_child(_focus_ult_ready_label)

	# Dodge Charges Row (2 slanted diamond pips)
	_dodge_pips.clear()
	for i in range(ResourceCores2D.DODGE_PIP_CAP):
		var pip := HudWidgets2D.DodgePipControl.new()
		pip.position = Vector2(18.0 + float(i) * 28.0, 69.0)
		top_left.add_child(pip)
		_dodge_pips.append(pip)

	_dodge_key_label = Label.new()
	_dodge_key_label.position = Vector2(18.0 + float(ResourceCores2D.DODGE_PIP_CAP) * 28.0 + 4.0, 66.0)
	_dodge_key_label.add_theme_font_size_override("font_size", 9)
	_dodge_key_label.modulate = Color(0.70, 0.82, 0.92, 0.85)
	_dodge_key_label.text = "РЫВОК [Пробел]"
	top_left.add_child(_dodge_key_label)

	# Compact Status Icon Strip
	_status_strip = HBoxContainer.new()
	_status_strip.name = "StatusIconStrip"
	_status_strip.position = Vector2(18.0, 88.0)
	_status_strip.add_theme_constant_override("separation", 6)
	_status_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(_status_strip)

	for _i in range(8):
		var sb := ColorRect.new()
		sb.color = Color(0.05, 0.055, 0.08, 0.88)
		sb.custom_minimum_size = Vector2(24.0, 24.0)
		sb.visible = false
		sb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_status_strip.add_child(sb)

		var ic := HudWidgets2D.IconSpriteControl.new(_ui_tex, _icon_rect("status_frost"), 16.0)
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

	var cluster_x := 18.0
	_slot_q = HudWidgets2D.HudSlotControl.new(Vector2(48.0, 62.0), 26.0)
	_slot_q.frame_tex = _frames_tex
	_slot_q.frame_region = _frame_rect("slot_skill")
	_slot_q.icon_tex = _ui_tex
	_slot_q.icon_region = _icon_rect("skill_earth")
	_slot_q.position = Vector2(cluster_x + 14.0, -138.0)
	bottom_left.add_child(_slot_q)
	_slot_q_key = _make_key_badge("Q", Vector2(5.0, 3.0), Color(0.96, 0.84, 0.44))
	_slot_q.add_child(_slot_q_key)
	_slot_q_cost = _make_key_badge("22", Vector2(28.0, 44.0), Color(0.56, 0.86, 1.0))
	_slot_q.add_child(_slot_q_cost)

	_slot_weapon = HudWidgets2D.HudSlotControl.new(Vector2(56.0, 82.0), 30.0)
	_slot_weapon.frame_tex = _frames_tex
	_slot_weapon.frame_region = _frame_rect("slot_weapon")
	_slot_weapon.icon_tex = _ui_tex
	_slot_weapon.icon_region = _icon_rect("weapon_north_sword")
	_slot_weapon.position = Vector2(cluster_x + 68.0, -148.0)
	bottom_left.add_child(_slot_weapon)

	_slot_e = HudWidgets2D.HudSlotControl.new(Vector2(48.0, 62.0), 26.0)
	_slot_e.frame_tex = _frames_tex
	_slot_e.frame_region = _frame_rect("slot_skill")
	_slot_e.icon_tex = _ui_tex
	_slot_e.icon_region = _icon_rect("icon_lock")
	_slot_e.position = Vector2(cluster_x + 130.0, -138.0)
	bottom_left.add_child(_slot_e)
	_slot_e_key = _make_key_badge("E", Vector2(5.0, 3.0), Color(0.56, 0.86, 1.0))
	_slot_e.add_child(_slot_e_key)
	_slot_e_cost = _make_key_badge("", Vector2(28.0, 44.0), Color(0.56, 0.86, 1.0))
	_slot_e.add_child(_slot_e_cost)

	var item_frame := _frame_rect("slot_item")
	_belt_cells.clear()
	for i in range(ResourceCores2D.QUICK_SLOT_COUNT):
		var cell := HudWidgets2D.HudSlotControl.new(Vector2(42.0, 42.0), 22.0)
		cell.frame_tex = _frames_tex
		cell.frame_region = item_frame
		cell.position = Vector2(cluster_x + 6.0 + float(i) * 46.0, -60.0)
		bottom_left.add_child(cell)

		var k_lbl := _make_key_badge("R", Vector2(4.0, 2.0), Color(0.96, 0.84, 0.44))
		k_lbl.visible = (i == 0)
		cell.add_child(k_lbl)

		var c_lbl := Label.new()
		c_lbl.position = Vector2(22.0, 25.0)
		c_lbl.custom_minimum_size = Vector2(16.0, 14.0)
		c_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		c_lbl.add_theme_font_size_override("font_size", 10)
		cell.add_child(c_lbl)

		_belt_cells.append({"slot": cell, "key": k_lbl, "count": c_lbl})

	_belt_cast_bg = ColorRect.new()
	_belt_cast_bg.color = Color(0.05, 0.055, 0.08, 0.90)
	_belt_cast_bg.position = Vector2(cluster_x + 14.0, -70.0)
	_belt_cast_bg.size = Vector2(164.0, 5.0)
	_belt_cast_bg.visible = false
	bottom_left.add_child(_belt_cast_bg)

	_belt_cast_fill = ColorRect.new()
	_belt_cast_fill.color = Color(0.96, 0.82, 0.36, 1.0)
	_belt_cast_fill.position = Vector2(2.0, 1.0)
	_belt_cast_fill.size = Vector2(0.0, 3.0)
	_belt_cast_bg.add_child(_belt_cast_fill)

	_switch_hint_label = Label.new()
	_switch_hint_label.position = Vector2(cluster_x + 10.0, -168.0)
	_switch_hint_label.custom_minimum_size = Vector2(240.0, 18.0)
	_switch_hint_label.add_theme_font_size_override("font_size", 11)
	_switch_hint_label.visible = false
	bottom_left.add_child(_switch_hint_label)

	# ── BOTTOM-CENTER: Counter Prompt & Toasts ─────────────────────────────
	_counter_box = HBoxContainer.new()
	_counter_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_counter_box.add_theme_constant_override("separation", 6)
	_counter_box.visible = false
	_hud_root.add_child(_counter_box)
	_counter_box.anchor_left = 0.5
	_counter_box.anchor_right = 0.5
	_counter_box.anchor_top = 1.0
	_counter_box.anchor_bottom = 1.0
	_counter_box.offset_left = -130.0
	_counter_box.offset_right = 130.0
	_counter_box.offset_top = -100.0
	_counter_box.offset_bottom = -74.0

	_counter_icon = HudWidgets2D.IconSpriteControl.new(_ui_tex, _icon_rect("icon_counter"), 18.0)
	_counter_box.add_child(_counter_icon)

	_counter_label = Label.new()
	_counter_label.add_theme_font_size_override("font_size", 13)
	_counter_box.add_child(_counter_label)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 12)
	_toast_label.visible = false
	_hud_root.add_child(_toast_label)
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_top = 1.0
	_toast_label.anchor_bottom = 1.0
	_toast_label.offset_left = -280.0
	_toast_label.offset_right = 280.0
	_toast_label.offset_top = -68.0
	_toast_label.offset_bottom = -42.0

	# ── BOTTOM-RIGHT: Minimal Dark Souls Gold Counter ──────────────────────
	var gold_bg := ColorRect.new()
	gold_bg.name = "BottomRightGold"
	gold_bg.color = Color(0.06, 0.065, 0.09, 0.90)
	gold_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(gold_bg)
	gold_bg.anchor_left = 1.0
	gold_bg.anchor_right = 1.0
	gold_bg.anchor_top = 1.0
	gold_bg.anchor_bottom = 1.0
	gold_bg.offset_left = -124.0
	gold_bg.offset_right = -18.0
	gold_bg.offset_top = -46.0
	gold_bg.offset_bottom = -20.0

	var gold_border := ReferenceRect.new()
	gold_border.set_anchors_preset(Control.PRESET_FULL_RECT)
	gold_border.border_color = Color(0.45, 0.38, 0.24, 0.85)
	gold_border.editor_only = false
	gold_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_bg.add_child(gold_border)

	var g_ic := HudWidgets2D.IconSpriteControl.new(_ui_tex, _icon_rect("icon_gold"), 16.0)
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
	_pouch_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pouch_compass_label.add_theme_font_size_override("font_size", 11)
	_pouch_compass_label.modulate = Color(1.0, 0.86, 0.38)
	_pouch_compass_label.visible = false
	_hud_root.add_child(_pouch_compass_label)
	_pouch_compass_label.anchor_left = 1.0
	_pouch_compass_label.anchor_right = 1.0
	_pouch_compass_label.anchor_top = 1.0
	_pouch_compass_label.anchor_bottom = 1.0
	_pouch_compass_label.offset_left = -180.0
	_pouch_compass_label.offset_right = -18.0
	_pouch_compass_label.offset_top = -70.0
	_pouch_compass_label.offset_bottom = -52.0

	_interact_prompt = Label.new()
	_interact_prompt.custom_minimum_size = Vector2(160.0, 20.0)
	_interact_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_prompt.add_theme_font_size_override("font_size", 12)
	_interact_prompt.modulate = Color(1.0, 0.86, 0.44)
	_interact_prompt.visible = false
	add_child(_interact_prompt)


func _build_submodules() -> void:
	_enemy_overlay = HudEnemyOverlay2D.new()
	_enemy_overlay.name = "EnemyWorldOverlay"
	add_child(_enemy_overlay)

	_pause_menu = HudPauseMenu2D.new()
	_pause_menu.name = "PauseMenu"
	_pause_menu.setup(_ui_tex, Callable(self, "_icon_rect"))
	_pause_menu.resume_requested.connect(_toggle_pause)
	_pause_menu.toggle_resolution_requested.connect(func() -> void: emit_signal("toggle_resolution_requested"))
	_pause_menu.restart_requested.connect(func() -> void: emit_signal("restart_requested"))
	_pause_menu.full_reset_requested.connect(func() -> void: emit_signal("full_reset_requested"))
	_pause_menu.inventory_use_item_requested.connect(func(item_id: String) -> void: emit_signal("inventory_use_item_requested", item_id))
	_pause_menu.weapon_equip_requested.connect(func(weapon_id: String) -> void: emit_signal("weapon_equip_requested", weapon_id))
	_pause_menu.quick_slots_changed.connect(func() -> void:
		if _last_player != null:
			_sync_belt_cells(_last_player)
	)
	_pause_menu.bindings_changed.connect(_refresh_keybind_hints)
	add_child(_pause_menu)

	_modals = HudModals2D.new()
	_modals.name = "WorldModals"
	_modals.setup(_ui_tex, Callable(self, "_icon_rect"))
	_modals.bonfire_rest_requested.connect(func() -> void: emit_signal("bonfire_rest_requested"))
	_modals.bonfire_meditate_requested.connect(func() -> void: emit_signal("bonfire_meditate_requested"))
	_modals.bonfire_closed.connect(func() -> void: emit_signal("bonfire_closed"))
	_modals.merchant_buy_requested.connect(func(item_id: String) -> void: emit_signal("merchant_buy_requested", item_id))
	_modals.merchant_closed.connect(func() -> void: emit_signal("merchant_closed"))
	add_child(_modals)

	_class_menu = HudClassMenu2D.new()
	_class_menu.name = "ClassMenu"
	_class_menu.setup(_ui_tex, Callable(self, "_icon_rect"))
	_class_menu.class_selected.connect(func(style_id: String) -> void: emit_signal("class_style_selected", style_id))
	_class_menu.relic_selected.connect(func(soul_id: String) -> void: emit_signal("class_relic_selected", soul_id))
	_class_menu.menu_closed.connect(func() -> void:
		if _last_player != null:
			_last_player.lock_combat_input(0.25)
	)
	add_child(_class_menu)

	_skill_tree = HudSkillTree2D.new()
	_skill_tree.name = "SkillTreeMenu"
	_skill_tree.menu_closed.connect(func() -> void:
		if _last_player != null and is_bonfire_open():
			refresh_bonfire_menu(_last_player)
	)
	add_child(_skill_tree)
	_modals.bonfire_learn_requested.connect(func() -> void:
		if _last_player != null:
			open_skill_tree(_last_player)
	)


func _make_key_badge(txt: String, pos: Vector2, col: Color) -> Label:
	var lb := Label.new()
	lb.text = txt
	lb.position = pos
	lb.add_theme_font_size_override("font_size", 9)
	lb.modulate = col
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb
