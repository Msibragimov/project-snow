class_name HudSkillTree2D
extends Control

## Костёр → «Изучить навык» (как в Sekiro): вкладки-древа Душ, 4 ступени узлов.
## Своё древо — целиком (активные навыки и пассивы-механики). Чужое — только с найденной Реликвией
## и только обычные навыки, отмеченные relic. Клик по узлу — изучить за очки навыка (1 очко = 1 уровень опыта). Пока открыто — пауза (её держит меню Костра).

signal menu_closed

var is_open: bool = false

var _player: Player2D
var _overlay: ColorRect
var _center: CenterContainer
var _title: Label
var _ash_label: Label
var _status_label: Label
var _desc_label: Label
var _tabs_row: HBoxContainer
var _grid: HBoxContainer
var _tab_buttons: Dictionary = {}
var _current_tree: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_sync_sizes)
	_sync_sizes()


func _sync_sizes() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for node in [_overlay, _center]:
		if node != null and is_instance_valid(node):
			(node as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func open_menu(player: Player2D) -> void:
	_player = player
	_current_tree = player.get_soul_id()
	_status_label.text = ""
	_desc_label.text = "Наведи на навык, чтобы прочитать описание. Клик — изучить."
	_sync_sizes()
	is_open = true
	_overlay.visible = true
	refresh()


func close_menu() -> void:
	if not is_open:
		return
	is_open = false
	_overlay.visible = false
	emit_signal("menu_closed")


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("pause_menu"):
		close_menu()
		get_viewport().set_input_as_handled()


func refresh() -> void:
	if _player == null:
		return
	var c := _player.cores
	var own := _player.get_soul_id()
	_ash_label.text = "Очки навыка: %d   ·   Опыт %d / %d" % [c.skill_points, c.xp, c.xp_to_next_level()]
	for soul_id in _tab_buttons.keys():
		var b: Button = _tab_buttons[soul_id]
		var tree_name := str(SkillTrees2D.get_soul_tree(soul_id).get("name", ""))
		if soul_id == own:
			b.text = "%s (своё)" % tree_name
		elif c.relics_owned.has(soul_id):
			b.text = "%s (Реликвия: обычные навыки)" % tree_name
		else:
			b.text = "%s — нужна Реликвия" % tree_name
		b.button_pressed = soul_id == _current_tree
	_title.text = str(SkillTrees2D.get_soul_tree(_current_tree).get("name", "")).to_upper()
	for ch in _grid.get_children():
		ch.queue_free()
	for tier in range(1, 5):
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.custom_minimum_size = Vector2(190.0, 0.0)
		_grid.add_child(col)
		var hdr := Label.new()
		var locked_tier := _current_tree != own and tier > 2
		hdr.text = "Ступень %d%s" % [tier, " · только своя Душа" if locked_tier else ""]
		hdr.add_theme_font_size_override("font_size", 11)
		hdr.modulate = Color(0.70, 0.70, 0.76) if locked_tier else Color(0.94, 0.84, 0.56)
		col.add_child(hdr)
		for n in SkillTrees2D.get_nodes(_current_tree):
			if int(n.get("tier", 1)) == tier:
				col.add_child(_make_node_button(n, own))


func _make_node_button(n: Dictionary, own: String) -> Button:
	var c := _player.cores
	var node_id := str(n["id"])
	var learned := c.learned_nodes.has(node_id)
	var reason := SkillTrees2D.learn_block_reason(node_id, c.learned_nodes, own, c.relics_owned, c.skill_points)
	var kind := ("навык [Q] + заряд" if _current_tree == own else "навык [E]") if str(n.get("kind", "")) == "active" else "механика (всегда)"
	var style_id := str(n.get("style", ""))
	var style_txt := ""
	if style_id != "":
		style_txt = " · " + str(DefenseProfiles2D.get_profile(style_id).get("name", style_id))
	var state_txt := "✓ изучено" if learned else ("%d очк." % int(n.get("cost", 0)) if reason == "" else reason)
	var b := Button.new()
	b.custom_minimum_size = Vector2(190.0, 54.0)
	b.add_theme_font_size_override("font_size", 11)
	b.text = "%s\n%s%s\n%s" % [str(n.get("name", "")), kind, style_txt, state_txt]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if learned:
		b.modulate = Color(0.80, 1.0, 0.80)
	elif reason != "":
		b.modulate = Color(0.62, 0.62, 0.68)
	var desc := str(n.get("desc", ""))
	if desc == "" and n.has("skill"):
		var sk := SkillDb2D.get_skill(str(n["skill"]))
		desc = "%s (%d ОК)" % [str(sk.get("desc", "")), int(sk.get("cost", 0))]
		var sid := str(n["skill"])
		if SkillDb2D.has_charged(sid) and _current_tree == own:
			var ch := SkillDb2D.get_charged(sid)
			desc += ". Заряженная форма (полное Ядро ОК): %s — %s" % [str(ch.get("name", "")), str(ch.get("desc", ""))]
	b.mouse_entered.connect(func() -> void: _desc_label.text = "%s — %s" % [str(n.get("name", "")), desc])
	b.pressed.connect(func() -> void: _on_node_pressed(node_id))
	return b


func _on_node_pressed(node_id: String) -> void:
	if _player == null:
		return
	var reason := _player.learn_skill_node(node_id)
	var n := SkillTrees2D.get_tree_node(node_id)
	if reason == "":
		_status_label.text = "Изучено: %s" % str(n.get("name", ""))
		_status_label.modulate = Color(0.70, 1.0, 0.70)
		if _player.sfx != null:
			_player.sfx.play("focus_ready", 0.04, -4.0)
	else:
		_status_label.text = reason
		_status_label.modulate = Color(1.0, 0.62, 0.50)
	refresh()


func _build() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(0.03, 0.025, 0.03, 0.90)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)

	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_PASS
	_overlay.add_child(_center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style(Color(0.62, 0.46, 0.24, 0.95), Color(0.05, 0.045, 0.06, 0.97)))
	_center.add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 20)
	_title.modulate = Color(1.0, 0.78, 0.38)
	top.add_child(_title)
	_ash_label = Label.new()
	_ash_label.add_theme_font_size_override("font_size", 14)
	_ash_label.modulate = Color(0.92, 0.88, 0.80)
	top.add_child(_ash_label)

	_tabs_row = HBoxContainer.new()
	_tabs_row.add_theme_constant_override("separation", 6)
	root.add_child(_tabs_row)
	for soul in ClassLoadouts2D.SOULS:
		var soul_id := str(soul["id"])
		var tb := Button.new()
		tb.toggle_mode = true
		tb.add_theme_font_size_override("font_size", 11)
		tb.pressed.connect(func() -> void:
			_current_tree = soul_id
			refresh()
		)
		_tabs_row.add_child(tb)
		_tab_buttons[soul_id] = tb

	_grid = HBoxContainer.new()
	_grid.add_theme_constant_override("separation", 10)
	root.add_child(_grid)

	_desc_label = Label.new()
	_desc_label.custom_minimum_size = Vector2(790.0, 36.0)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.add_theme_font_size_override("font_size", 11)
	_desc_label.modulate = Color(0.84, 0.82, 0.76)
	root.add_child(_desc_label)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 12)
	root.add_child(_status_label)

	var hint := Label.new()
	hint.text = "Своё древо всегда при себе: навыки [Q] с заряженной формой и механики боя. Древо чужой Души — с её Реликвией, только обычные навыки для [E]. Очки навыка — за уровни опыта с врагов. Надеть навыки: Esc → Снаряжение. [Esc] назад к Костру"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(790.0, 0.0)
	hint.add_theme_font_size_override("font_size", 10)
	hint.modulate = Color(0.66, 0.66, 0.72)
	root.add_child(hint)

	var close_btn := Button.new()
	close_btn.text = "Назад к Костру [Esc]"
	close_btn.custom_minimum_size = Vector2(0.0, 30.0)
	close_btn.pressed.connect(close_menu)
	root.add_child(close_btn)
