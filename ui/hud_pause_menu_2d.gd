class_name HudPauseMenu2D
extends ColorRect

## Sekiro-style 3-tab pause menu: Character | Inventory | Settings (with 2-column Keyboard/Mouse rebinds).

signal resume_requested
signal toggle_resolution_requested
signal restart_requested
signal full_reset_requested
signal inventory_use_item_requested(item_id: String)
signal weapon_equip_requested(weapon_id: String)
signal quick_slots_changed
signal bindings_changed

var _ui_tex: Texture2D
var _icon_resolver: Callable
var _player_ref: Player2D = null

var _center_root: CenterContainer
var _frame_panel: PanelContainer
var _tab_btns: Array[Button] = []
var _tab_pages: Array[Control] = []
var _active_tab: int = 0

var _stats_label: Label
var _skills_label: Label
var _char_weapon_icon: HudWidgets2D.IconSpriteControl
var _char_weapon_label: Label
var _char_weapon_btn: Button
var _quick_slots: Array[Dictionary] = []
var _picker_panel: PanelContainer
var _picker_title: Label
var _picker_grid: GridContainer

var _inv_subtab_btns: Array[Button] = []
var _inv_subtab: String = "consumable"
var _inv_list_vbox: VBoxContainer
var _inv_selected_id: String = "bandage"
var _inv_detail_icon: HudWidgets2D.IconSpriteControl
var _inv_detail_name: Label
var _inv_detail_meta: Label
var _inv_detail_desc: Label
var _inv_use_btn: Button
var _inv_equip_btn: Button
var _inv_assign_row: HBoxContainer
var _inv_assign_slot_btns: Array[Button] = []

var _res_btn: Button
var _bind_status_label: Label
var _bind_rows: Array[Dictionary] = []
var _listening_action: String = ""
var _listening_is_mouse: bool = false


func setup(ui_tex: Texture2D, icon_resolver: Callable) -> void:
	_ui_tex = ui_tex
	_icon_resolver = icon_resolver


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	color = Color(0.02, 0.025, 0.04, 0.84)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _icon_rect(tag_name: String) -> Rect2:
	if _icon_resolver.is_valid():
		var r: Variant = _icon_resolver.call(tag_name)
		if r is Rect2:
			return r as Rect2
	return Rect2(0, 0, 16, 16)


func is_listening_for_bind() -> bool:
	return _listening_action != ""


func cancel_listening() -> void:
	_listening_action = ""
	_listening_is_mouse = false
	_refresh_bindings_table()


func open_menu(player: Player2D) -> void:
	_player_ref = player
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _center_root != null:
		_center_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = true
	cancel_listening()
	if _picker_panel != null:
		_picker_panel.visible = false
	_set_tab(0)


func close_menu() -> void:
	cancel_listening()
	if _picker_panel != null:
		_picker_panel.visible = false
	visible = false


func set_resolution_label(w: int, h: int) -> void:
	if _res_btn != null:
		_res_btn.text = "2D Рендер: %d×%d (F2)" % [w, h]


func _input(event: InputEvent) -> void:
	if not visible or _listening_action == "":
		return
	if event is InputEventKey:
		var kb := event as InputEventKey
		if not kb.pressed or kb.echo:
			return
		var code := kb.physical_keycode if kb.physical_keycode != KEY_NONE else kb.keycode
		if code == KEY_ESCAPE:
			cancel_listening()
			get_viewport().set_input_as_handled()
			return
		if not _listening_is_mouse:
			if InputBindings2D.set_binding(_listening_action, false, kb):
				_listening_action = ""
				_refresh_bindings_table()
				emit_signal("bindings_changed")
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if _listening_is_mouse:
			if InputBindings2D.set_binding(_listening_action, true, mb):
				_listening_action = ""
				_refresh_bindings_table()
				emit_signal("bindings_changed")
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_center_root = CenterContainer.new()
	_center_root.name = "PauseCenter"
	add_child(_center_root)
	_center_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center_root.mouse_filter = Control.MOUSE_FILTER_PASS

	_frame_panel = PanelContainer.new()
	_frame_panel.name = "PauseFrame"
	_frame_panel.custom_minimum_size = Vector2(860.0, 540.0)
	_frame_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style(Color(0.54, 0.44, 0.26, 0.95), Color(0.05, 0.055, 0.08, 0.96)))
	_center_root.add_child(_frame_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	_frame_panel.add_child(root_vb)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_vb.add_child(header)

	var tab_names: Array[String] = ["ПЕРСОНАЖ", "ИНВЕНТАРЬ", "НАСТРОЙКИ"]
	_tab_btns.clear()
	for i in range(tab_names.size()):
		var tbtn := Button.new()
		tbtn.text = tab_names[i]
		tbtn.custom_minimum_size = Vector2(150.0, 32.0)
		tbtn.add_theme_font_size_override("font_size", 13)
		var idx := i
		tbtn.pressed.connect(func() -> void: _set_tab(idx))
		header.add_child(tbtn)
		_tab_btns.append(tbtn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var btn_resume := Button.new()
	btn_resume.text = "Продолжить [Esc]"
	btn_resume.custom_minimum_size = Vector2(150.0, 32.0)
	btn_resume.add_theme_font_size_override("font_size", 12)
	btn_resume.pressed.connect(func() -> void: emit_signal("resume_requested"))
	header.add_child(btn_resume)

	root_vb.add_child(HSeparator.new())

	var content_holder := Control.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_child(content_holder)

	_tab_pages.clear()
	_build_char_page(content_holder)
	_build_inventory_page(content_holder)
	_build_settings_page(content_holder)


func _build_char_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_tab_pages.append(page)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	page.add_child(cols)

	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style())
	cols.add_child(left_panel)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 6)
	left_panel.add_child(left_vb)

	var l_hdr := Label.new()
	l_hdr.text = "СОСУД, БОЕВЫЕ ЯДРА И ДУША"
	l_hdr.add_theme_font_size_override("font_size", 13)
	l_hdr.modulate = Color(0.96, 0.84, 0.44)
	left_vb.add_child(l_hdr)

	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 12)
	_stats_label.modulate = Color(0.86, 0.88, 0.92)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_vb.add_child(_stats_label)

	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style())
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

	_char_weapon_icon = HudWidgets2D.IconSpriteControl.new(_ui_tex, _icon_rect("weapon_north_sword"), 24.0)
	weap_row.add_child(_char_weapon_icon)

	_char_weapon_label = Label.new()
	_char_weapon_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_weapon_label.add_theme_font_size_override("font_size", 12)
	weap_row.add_child(_char_weapon_label)

	_char_weapon_btn = Button.new()
	_char_weapon_btn.text = "Сменить"
	_char_weapon_btn.add_theme_font_size_override("font_size", 11)
	_char_weapon_btn.pressed.connect(func() -> void:
		if _player_ref != null and _player_ref.current_weapon != null:
			var ids := _player_ref.loadout.weapon_ids
			var next_w := ids[(ids.find(_player_ref.current_weapon.id) + 1) % ids.size()]
			emit_signal("weapon_equip_requested", next_w)
			_refresh_char_page()
	)
	weap_row.add_child(_char_weapon_btn)

	_skills_label = Label.new()
	_skills_label.add_theme_font_size_override("font_size", 11)
	_skills_label.modulate = Color(0.82, 0.86, 0.92)
	_skills_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_vb.add_child(_skills_label)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 8)
	right_vb.add_child(slot_row)
	for slot in ["q", "e"]:
		var sb := Button.new()
		sb.text = "Сменить навык [%s]" % slot.to_upper()
		sb.add_theme_font_size_override("font_size", 11)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var slot_id: String = slot
		sb.pressed.connect(func() -> void: _cycle_skill_slot(slot_id))
		slot_row.add_child(sb)

	var quick_panel := PanelContainer.new()
	quick_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style())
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

	_quick_slots.clear()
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

		var ic := HudWidgets2D.IconSpriteControl.new(_ui_tex, _icon_rect("item_bandage"), 20.0)
		hb.add_child(ic)

		var lb := Label.new()
		lb.add_theme_font_size_override("font_size", 11)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lb)

		_quick_slots.append({"btn": sbtn, "icon": ic, "lbl": lb})

	_picker_panel = PanelContainer.new()
	_picker_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style(Color(0.75, 0.62, 0.34, 0.95), Color(0.08, 0.085, 0.12, 0.98)))
	_picker_panel.visible = false
	quick_vb.add_child(_picker_panel)

	var pick_vb := VBoxContainer.new()
	pick_vb.add_theme_constant_override("separation", 6)
	_picker_panel.add_child(pick_vb)

	var pick_top := HBoxContainer.new()
	pick_vb.add_child(pick_top)

	_picker_title = Label.new()
	_picker_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker_title.add_theme_font_size_override("font_size", 11)
	_picker_title.modulate = Color(0.96, 0.84, 0.44)
	pick_top.add_child(_picker_title)

	var close_pick := Button.new()
	close_pick.text = "Закрыть"
	close_pick.add_theme_font_size_override("font_size", 10)
	close_pick.pressed.connect(func() -> void: _picker_panel.visible = false)
	pick_top.add_child(close_pick)

	_picker_grid = GridContainer.new()
	_picker_grid.columns = 3
	_picker_grid.add_theme_constant_override("h_separation", 6)
	_picker_grid.add_theme_constant_override("v_separation", 6)
	pick_vb.add_child(_picker_grid)


func _build_inventory_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 8)
	page.visible = false
	parent.add_child(page)
	_tab_pages.append(page)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 6)
	page.add_child(sub_row)

	var subtabs: Array[Dictionary] = [
		{"id": "consumable", "label": "Расходники"},
		{"id": "weapon", "label": "Оружие"},
		{"id": "key", "label": "Ключевые"},
	]
	_inv_subtab_btns.clear()
	for st in subtabs:
		var b := Button.new()
		b.text = str(st["label"])
		b.custom_minimum_size = Vector2(130.0, 28.0)
		b.add_theme_font_size_override("font_size", 11)
		var sid := str(st["id"])
		b.pressed.connect(func() -> void: _set_inventory_subtab(sid))
		sub_row.add_child(b)
		_inv_subtab_btns.append(b)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	page.add_child(split)

	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(360.0, 0.0)
	list_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style())
	split.add_child(list_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_child(scroll)

	_inv_list_vbox = VBoxContainer.new()
	_inv_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_list_vbox.add_theme_constant_override("separation", 5)
	scroll.add_child(_inv_list_vbox)

	var det_panel := PanelContainer.new()
	det_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	det_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style())
	split.add_child(det_panel)

	var det_vb := VBoxContainer.new()
	det_vb.add_theme_constant_override("separation", 8)
	det_panel.add_child(det_vb)

	var top_det := HBoxContainer.new()
	top_det.add_theme_constant_override("separation", 10)
	det_vb.add_child(top_det)

	_inv_detail_icon = HudWidgets2D.IconSpriteControl.new(_ui_tex, _icon_rect("item_bandage"), 36.0)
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


func _build_settings_page(parent: Control) -> void:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 8)
	page.visible = false
	parent.add_child(page)
	_tab_pages.append(page)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)
	page.add_child(top_bar)

	_res_btn = Button.new()
	_res_btn.text = "2D Рендер: 480×270 (F2)"
	_res_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_btn.pressed.connect(func() -> void: emit_signal("toggle_resolution_requested"))
	top_bar.add_child(_res_btn)

	var reset_binds_btn := Button.new()
	reset_binds_btn.text = "Сбросить управление по умолчанию"
	reset_binds_btn.pressed.connect(func() -> void:
		cancel_listening()
		InputBindings2D.reset_to_defaults()
		_refresh_bindings_table()
		emit_signal("bindings_changed")
	)
	top_bar.add_child(reset_binds_btn)

	var bind_hdr_row := HBoxContainer.new()
	bind_hdr_row.add_theme_constant_override("separation", 8)
	page.add_child(bind_hdr_row)

	var h_act := Label.new()
	h_act.text = "НАСТРОЙКА УПРАВЛЕНИЯ (БЕЗ КУРСОРА, СТИЛЬ SEKIRO)"
	h_act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_act.add_theme_font_size_override("font_size", 12)
	h_act.modulate = Color(0.56, 0.86, 1.0)
	bind_hdr_row.add_child(h_act)

	var h_kb := Label.new()
	h_kb.text = "КЛАВИАТУРА"
	h_kb.custom_minimum_size = Vector2(150.0, 18.0)
	h_kb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_kb.add_theme_font_size_override("font_size", 11)
	h_kb.modulate = Color(0.96, 0.84, 0.44)
	bind_hdr_row.add_child(h_kb)

	var h_ms := Label.new()
	h_ms.text = "МЫШЬ"
	h_ms.custom_minimum_size = Vector2(150.0, 18.0)
	h_ms.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_ms.add_theme_font_size_override("font_size", 11)
	h_ms.modulate = Color(0.96, 0.84, 0.44)
	bind_hdr_row.add_child(h_ms)

	_bind_status_label = Label.new()
	_bind_status_label.text = "Подсказка: в бою курсор скрыт. Прицел [СКМ / Tab] меняет цель рывком мыши или удержанием + WASD."
	_bind_status_label.add_theme_font_size_override("font_size", 10)
	_bind_status_label.modulate = Color(0.76, 0.80, 0.86)
	page.add_child(_bind_status_label)

	var bind_panel := PanelContainer.new()
	bind_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bind_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style())
	page.add_child(bind_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bind_panel.add_child(scroll)

	var bind_vbox := VBoxContainer.new()
	bind_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bind_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(bind_vbox)

	_bind_rows.clear()
	for entry in InputBindings2D.BINDABLE_ACTIONS:
		var act := str(entry.get("action", ""))
		var lbl_txt := str(entry.get("label", act))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		bind_vbox.add_child(row)

		var act_lbl := Label.new()
		act_lbl.text = lbl_txt
		act_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_lbl.add_theme_font_size_override("font_size", 11)
		act_lbl.modulate = Color(0.88, 0.90, 0.94)
		row.add_child(act_lbl)

		var kb_btn := Button.new()
		kb_btn.custom_minimum_size = Vector2(146.0, 24.0)
		kb_btn.add_theme_font_size_override("font_size", 11)
		kb_btn.pressed.connect(func() -> void: _begin_listen(act, false))
		row.add_child(kb_btn)

		var ms_btn := Button.new()
		ms_btn.custom_minimum_size = Vector2(146.0, 24.0)
		ms_btn.add_theme_font_size_override("font_size", 11)
		ms_btn.pressed.connect(func() -> void: _begin_listen(act, true))
		row.add_child(ms_btn)

		_bind_rows.append({
			"action": act,
			"kb_btn": kb_btn,
			"ms_btn": ms_btn,
		})

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	page.add_child(footer)

	var btn_restart := Button.new()
	btn_restart.text = "Возродиться у Костра (Backspace)"
	btn_restart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_restart.pressed.connect(func() -> void:
		emit_signal("resume_requested")
		emit_signal("restart_requested")
	)
	footer.add_child(btn_restart)

	var btn_full_reset := Button.new()
	btn_full_reset.text = "Сбросить мир заново"
	btn_full_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_full_reset.pressed.connect(func() -> void:
		emit_signal("resume_requested")
		emit_signal("full_reset_requested")
	)
	footer.add_child(btn_full_reset)

	var btn_quit := Button.new()
	btn_quit.text = "Выход"
	btn_quit.custom_minimum_size = Vector2(110.0, 30.0)
	btn_quit.modulate = Color(1.0, 0.65, 0.65)
	btn_quit.pressed.connect(func() -> void: get_tree().quit())
	footer.add_child(btn_quit)


func _begin_listen(action: String, is_mouse: bool) -> void:
	_listening_action = action
	_listening_is_mouse = is_mouse
	_refresh_bindings_table()


func _refresh_bindings_table() -> void:
	for row in _bind_rows:
		var act: String = str(row["action"])
		var kb_btn: Button = row["kb_btn"]
		var ms_btn: Button = row["ms_btn"]

		if _listening_action == act and not _listening_is_mouse:
			kb_btn.text = "Клавиша... [Esc]"
			kb_btn.modulate = Color(1.0, 0.86, 0.36)
		else:
			kb_btn.text = InputBindings2D.get_slot_label(act, false)
			kb_btn.modulate = Color.WHITE

		if _listening_action == act and _listening_is_mouse:
			ms_btn.text = "Кнопка мыши... [Esc]"
			ms_btn.modulate = Color(1.0, 0.86, 0.36)
		else:
			ms_btn.text = InputBindings2D.get_slot_label(act, true)
			ms_btn.modulate = Color.WHITE

	if _bind_status_label != null:
		if _listening_action != "":
			_bind_status_label.text = "Ожидание ввода... Нажмите клавишу/кнопку мыши для назначения (Esc — отмена)."
			_bind_status_label.modulate = Color(1.0, 0.86, 0.38)
		else:
			_bind_status_label.text = "Подсказка: в бою курсор скрыт. Прицел [СКМ / Tab] меняет цель рывком мыши или удержанием + WASD."
			_bind_status_label.modulate = Color(0.76, 0.80, 0.86)


func _set_tab(tab_idx: int) -> void:
	cancel_listening()
	_active_tab = clampi(tab_idx, 0, _tab_pages.size() - 1)
	for i in range(_tab_pages.size()):
		_tab_pages[i].visible = (i == _active_tab)
	for i in range(_tab_btns.size()):
		var b := _tab_btns[i]
		b.modulate = Color(1.0, 0.88, 0.48) if i == _active_tab else Color(0.76, 0.80, 0.86)
	if _picker_panel != null:
		_picker_panel.visible = false
	if _active_tab == 0:
		_refresh_char_page()
	elif _active_tab == 1:
		_set_inventory_subtab(_inv_subtab)
	elif _active_tab == 2:
		_refresh_bindings_table()


## Esc → Снаряжение: надеть следующий изученный навык в слот Q (своя Душа) или E (Реликвия).
func _cycle_skill_slot(slot: String) -> void:
	if _player_ref == null:
		return
	var list: Array[Dictionary] = _player_ref.loadout.q_skills if slot == "q" else _player_ref.loadout.e_skills
	if list.size() < 2:
		return
	var cur := _player_ref.loadout.get_active_q_skill() if slot == "q" else _player_ref.loadout.get_active_e_skill()
	var idx := 0
	for i in range(list.size()):
		if str(list[i].get("id", "")) == str(cur.get("id", "")):
			idx = i
	_player_ref.loadout.equip_skill(slot, str(list[(idx + 1) % list.size()].get("id", "")))
	_refresh_char_page()


func _refresh_char_page() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	var c := _player_ref.cores
	var ult := _player_ref.loadout.get_charged_skill()
	if _stats_label != null:
		var ult_status := "ПОЛНОЕ — навык [Q] заряжен (Поток +15% Стойке)" if c.is_ultimate_ready() else ("%d%%" % int(round(c.get_core_ratio("focus") * 100.0)))
		var relic_status := ("%s [E]" % str(ClassLoadouts2D.get_relic(c.equipped_relic).get("name", ""))) if c.relic_unlocked else ("Не надета" if not c.relics_owned.is_empty() else "Не найдена (сундук Зоны 2)")
		var hp_gold_tag := "  [Золотое Ядро]" if c.is_hp_gold_active() else ""
		var fo_gold_tag := "  [Золотое Ядро]" if c.is_focus_gold_active() else ""
		var meal_line := "Нет активного баффа еды"
		if c.meal_buff_timer > 0.0:
			var m_item := c.get_item_by_id(c.active_meal_id)
			meal_line = "%s (осталось %.0fс)" % [str(m_item.get("name", c.active_meal_id)), c.meal_buff_timer]
		_stats_label.text = (
			"Главная Душа: %s (%s)\n" % [str(ClassLoadouts2D.get_soul(_player_ref.loadout.get_soul_id()).get("name", "")), str(DefenseProfiles2D.get_profile(_player_ref.defense_style).get("name", ""))]
			+ "Реликвия: %s\n" % relic_status
			+ "Опыт: %d / %d · Очки навыка: %d (Костёр → Изучить навык)\n\n" % [c.xp, c.xp_to_next_level(), c.skill_points]
			+ "Здоровье (ОЗ): %d / %d\n" % [int(round(c.hp)), int(round(c.max_hp))]
			+ "Ядро ОЗ (×%.1f): %d / %d (%d%%)%s\n" % [c.hp_core_capacity_mult, int(round(c.hp_core)), int(round(c.get_core_max("hp"))), int(round(c.get_core_ratio("hp") * 100.0)), hp_gold_tag]
			+ "Шкала ОК: %d / %d\n" % [int(round(c.focus)), int(round(c.max_focus))]
			+ "Ядро ОК (Ульт): %s%s\n" % [ult_status, fo_gold_tag]
			+ "Заряды Рывка: %d / %d (КД %.2fс)\n" % [c.dodge_charges, c.max_dodge_charges, c.get_dodge_recharge_duration()]
			+ "Бафф еды: %s\n" % meal_line
			+ "Золото: %d" % c.gold
		)

	if _player_ref.current_weapon != null and _char_weapon_icon != null:
		_char_weapon_icon.region = _icon_rect(_player_ref.current_weapon.icon_tag)
		_char_weapon_icon.queue_redraw()
		_char_weapon_label.text = "%s — %s" % [_player_ref.current_weapon.display_name, _player_ref.current_weapon.passive_desc]

	if _skills_label != null:
		var q_act := _player_ref.loadout.get_active_q_skill()
		var q_lines: Array[String] = []
		for q in _player_ref.loadout.q_skills:
			var mark := "▶ " if str(q.get("id", "")) == str(q_act.get("id", "")) else "  • "
			q_lines.append("%s[Q] %s (%d ОК)" % [mark, str(q.get("name", "")), int(q.get("cost", 0))])
		var e_lines: Array[String] = []
		if c.relic_unlocked:
			var e_act := _player_ref.loadout.get_active_e_skill()
			for e in _player_ref.loadout.e_skills:
				var mark := "▶ " if str(e.get("id", "")) == str(e_act.get("id", "")) else "  • "
				e_lines.append("%s[E] %s (%d ОК)" % [mark, str(e.get("name", "")), int(e.get("cost", 0))])
		else:
			e_lines.append("  • [E] Нет Реликвии (надень Реликвию чужой Души)")
		_skills_label.text = (
			"Навыки Главной Души (Q, колесо вверх):\n"
			+ "\n".join(q_lines)
			+ "\n\nНавыки Реликвии (E, колесо вниз):\n"
			+ "\n".join(e_lines)
			+ "\n\nПассивы: %s" % (", ".join(_player_ref.loadout.get_active_passive_names()) if not _player_ref.loadout.get_active_passive_names().is_empty() else "нет (Костёр → Изучить навык)")
			+ "\n\nУльтимейт = заряженный [Q] (при полном Ядре ОК): %s — %s" % [str(ult.get("name", "нет")), str(ult.get("desc", ""))]
		)

	for i in range(mini(_quick_slots.size(), ResourceCores2D.QUICK_SLOT_COUNT)):
		var entry: Dictionary = _quick_slots[i]
		var ic: HudWidgets2D.IconSpriteControl = entry["icon"]
		var lb: Label = entry["lbl"]
		var it := c.get_quick_slot_item(i)
		if it.is_empty():
			ic.visible = false
			lb.text = "[%d] Пусто" % (i + 1)
			lb.modulate = Color(0.58, 0.62, 0.70)
		else:
			ic.visible = true
			ic.region = _icon_rect(str(it.get("icon", "item_bandage")))
			ic.icon_tint = it.get("icon_tint", Color.WHITE)
			ic.queue_redraw()
			var tot := c.get_item_total_count(str(it.get("id", "")))
			lb.text = "[%d] %s (%d)" % [i + 1, str(it.get("name", "")), tot]
			lb.modulate = Color(0.96, 0.92, 0.82)


func _open_quick_slot_picker(slot_idx: int) -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	_picker_title.text = "Выбери предмет для ячейки [%d]:" % (slot_idx + 1)
	for ch in _picker_grid.get_children():
		ch.queue_free()

	var c := _player_ref.cores
	for it in c.belt_items:
		var iid := str(it.get("id", ""))
		var tot := c.get_item_total_count(iid)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(210.0, 28.0)
		btn.add_theme_font_size_override("font_size", 10)
		var tag := " [вне боя]" if not bool(it.get("combat_allowed", true)) else ""
		btn.text = "%s (%d)%s" % [str(it.get("name", "")), tot, tag]
		btn.pressed.connect(func() -> void:
			c.set_quick_slot(slot_idx, iid)
			_picker_panel.visible = false
			_refresh_char_page()
			emit_signal("quick_slots_changed")
		)
		_picker_grid.add_child(btn)

	var clear_btn := Button.new()
	clear_btn.custom_minimum_size = Vector2(210.0, 28.0)
	clear_btn.add_theme_font_size_override("font_size", 10)
	clear_btn.text = "× Очистить ячейку"
	clear_btn.pressed.connect(func() -> void:
		c.set_quick_slot(slot_idx, "")
		_picker_panel.visible = false
		_refresh_char_page()
		emit_signal("quick_slots_changed")
	)
	_picker_grid.add_child(clear_btn)
	_picker_panel.visible = true


func _set_inventory_subtab(sub_id: String) -> void:
	_inv_subtab = sub_id
	var order: Array[String] = ["consumable", "weapon", "key"]
	for i in range(mini(_inv_subtab_btns.size(), order.size())):
		_inv_subtab_btns[i].modulate = Color(1.0, 0.88, 0.48) if order[i] == sub_id else Color(0.76, 0.80, 0.86)
	_refresh_inventory_list()


func _get_inventory_entries(sub_id: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if _player_ref == null or not is_instance_valid(_player_ref):
		return entries
	var c := _player_ref.cores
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
					"icon_tint": it.get("icon_tint", Color.WHITE),
					"count": in_belt + in_stash,
					"meta": ("Бесконечно  |  Тратит только Ядро ОЗ  |  Можно в бою" if bool(it.get("infinite", false)) else "В поясе: %d/%d  |  В запасе: %d  |  %s" % [
						in_belt,
						int(it.get("max_charges", 1)),
						in_stash,
						"Можно в бою" if bool(it.get("combat_allowed", true)) else "Только вне боя",
					]),
					"desc": str(it.get("desc", "")),
					"combat_allowed": bool(it.get("combat_allowed", true)),
				})
		"weapon":
			for wid in _player_ref.loadout.weapon_ids:
				var w: WeaponDb2D.WeaponDef = WeaponDb2D.get_weapon(wid)
				var eq: bool = (_player_ref.current_weapon != null and _player_ref.current_weapon.id == wid)
				entries.append({
					"id": wid,
					"kind": "weapon",
					"name": w.display_name + (" [В руках]" if eq else ""),
					"icon": w.icon_tag,
					"count": 1,
					"equipped": eq,
					"meta": "Пассив: %s  |  Оффхэнд: %s" % [w.passive_name, "Щит" if w.has_offhand_shield else "Двуручный хват"],
					"desc": "%s\nКонтратаки: %s / %s." % [w.passive_desc, w.dodge_counter_name, w.parry_counter_name],
				})
		"key":
			var soul_info := ClassLoadouts2D.get_soul(_player_ref.loadout.get_soul_id())
			var q_names: Array[String] = []
			for q in _player_ref.loadout.q_skills:
				q_names.append(str(q.get("name", "")))
			entries.append({
				"id": "soul_" + _player_ref.loadout.get_soul_id(),
				"kind": "key",
				"name": "%s — %s" % [str(soul_info.get("name", "")), _player_ref.get_defense_style_name()],
				"icon": "vessel_full",
				"count": 1,
				"meta": "Ключевой предмет — Главная Душа",
				"desc": "Основная Душа Сосуда. Открывает навыки [Q] (%s) и базовый Ультимейт." % ", ".join(q_names),
			})
			for rid in c.relics_owned:
				var rel := ClassLoadouts2D.get_relic(rid)
				var rel_names := ClassLoadouts2D.get_relic_skill_names(rid)
				entries.append({
					"id": "relic_" + rid,
					"kind": "key",
					"name": str(rel.get("name", "")) + (" [Надета]" if rid == c.equipped_relic else ""),
					"icon": "icon_relic",
					"count": 1,
					"meta": "Ключевой предмет — Реликвия [E]. Надеть можно только Реликвию чужой Души",
					"desc": "Даёт базовые навыки [E]: %s." % ", ".join(rel_names),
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
		var ic := HudWidgets2D.IconSpriteControl.new(_ui_tex, _icon_rect(str(e["icon"])), 18.0)
		ic.icon_tint = e.get("icon_tint", Color.WHITE)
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
	_inv_detail_icon.icon_tint = sel.get("icon_tint", Color.WHITE)
	_inv_detail_icon.queue_redraw()
	_inv_detail_name.text = str(sel["name"])
	_inv_detail_meta.text = str(sel["meta"])
	_inv_detail_desc.text = str(sel["desc"])

	var kind := str(sel["kind"])
	if kind == "consumable":
		var cnt := int(sel["count"])
		var combat_blocked := _player_ref != null and _player_ref.in_combat and not bool(sel.get("combat_allowed", true))
		_inv_use_btn.visible = true
		_inv_use_btn.disabled = (cnt <= 0 or combat_blocked)
		_inv_use_btn.text = "Нельзя есть в бою" if combat_blocked else ("Нет зарядов" if cnt <= 0 else "Использовать (с анимацией в мире)")
		_inv_equip_btn.visible = false
		_inv_assign_row.visible = true
		for i in range(mini(_inv_assign_slot_btns.size(), ResourceCores2D.QUICK_SLOT_COUNT)):
			var cur_q: String = _player_ref.cores.quick_slots[i] if (_player_ref != null and i < _player_ref.cores.quick_slots.size()) else ""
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
	if _inv_selected_id == "" or _player_ref == null:
		return
	var target_id := _inv_selected_id
	emit_signal("resume_requested")
	emit_signal("inventory_use_item_requested", target_id)


func _on_inventory_equip_pressed() -> void:
	if _inv_selected_id == "":
		return
	emit_signal("weapon_equip_requested", _inv_selected_id)
	_refresh_inventory_list()


func _assign_selected_to_quick_slot(slot_idx: int) -> void:
	if _player_ref == null or _inv_selected_id == "":
		return
	_player_ref.cores.set_quick_slot(slot_idx, _inv_selected_id)
	emit_signal("quick_slots_changed")
	_refresh_inventory_list()
