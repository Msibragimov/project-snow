class_name HudClassMenu2D
extends Control

## Меню класса (C): 3 Души × 2 Стиля. Карточка показывает вес, защиту, оружие 1/2 и навыки Q.
## Клик по карточке (или клавиши 1–6) сразу меняет Стиль. Пока открыто — пауза.

signal class_selected(style_id: String)
signal relic_selected(soul_id: String)
signal menu_closed

var is_open: bool = false

var _ui_tex: Texture2D
var _icon_resolver: Callable
var _overlay: ColorRect
var _center: CenterContainer
var _cards: Dictionary = {}  # style_id -> {"panel": PanelContainer, "btn": Button}
var _current_style: String = ""
var _footer: Label
var _player: Player2D
var _relic_buttons: Dictionary = {}  # soul_id ("" = снять) -> Button


func setup(ui_tex: Texture2D, icon_resolver: Callable) -> void:
	_ui_tex = ui_tex
	_icon_resolver = icon_resolver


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


func _icon_rect(tag_name: String) -> Rect2:
	if _icon_resolver.is_valid():
		var r: Variant = _icon_resolver.call(tag_name)
		if r is Rect2:
			return r as Rect2
	return Rect2(0, 0, 16, 16)


func open_menu(player: Player2D) -> void:
	_player = player
	_sync_sizes()
	is_open = true
	_overlay.visible = true
	get_tree().paused = true
	refresh(player.defense_style)


func close_menu() -> void:
	if not is_open:
		return
	is_open = false
	_overlay.visible = false
	get_tree().paused = false
	emit_signal("menu_closed")


func refresh(current_style: String) -> void:
	_current_style = current_style
	for style_id in _cards.keys():
		var entry: Dictionary = _cards[style_id]
		var panel: PanelContainer = entry["panel"]
		var soul := ClassLoadouts2D.get_soul(str(ClassLoadouts2D.get_style(style_id).get("soul", "warrior")))
		var tint: Color = soul.get("tint", Color.WHITE)
		var active: bool = style_id == current_style
		var border := tint if active else Color(tint.r * 0.45, tint.g * 0.45, tint.b * 0.45, 0.9)
		var bg := Color(0.09, 0.08, 0.11, 0.97) if active else Color(0.05, 0.055, 0.08, 0.94)
		var sb := HudWidgets2D.make_dark_panel_style(border, bg)
		sb.set_border_width_all(2 if active else 1)
		panel.add_theme_stylebox_override("panel", sb)
		var btn: Button = entry["btn"]
		btn.text = "✓ Выбран" if active else "Выбрать [%d]" % (DefenseProfiles2D.ORDER.find(style_id) + 1)
		btn.disabled = active
	var own_soul := ClassLoadouts2D.get_style_soul(current_style)
	var equipped := _player.cores.equipped_relic if _player != null else ""
	for soul_id in _relic_buttons.keys():
		var rb: Button = _relic_buttons[soul_id]
		if soul_id == "":
			rb.disabled = equipped == ""
			continue
		var rel := ClassLoadouts2D.get_relic(soul_id)
		var names := ClassLoadouts2D.get_relic_skill_names(soul_id)
		var mark := "✓ " if soul_id == equipped else ""
		rb.text = "%s%s: %s" % [mark, str(rel.get("name", "")), ", ".join(names)]
		rb.disabled = soul_id == own_soul or soul_id == equipped
		rb.tooltip_text = "Своя Душа — надеть нельзя" if soul_id == own_soul else ""
	if _footer != null:
		var prof := DefenseProfiles2D.get_profile(current_style)
		_footer.text = "Сейчас: %s · %s   |   [C / Esc] закрыть   |   1–6 — быстрый выбор" % [
			str(prof.get("name", "")),
			str(ClassLoadouts2D.get_soul(str(prof.get("soul", "warrior"))).get("name", "")),
		]


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var code := (event as InputEventKey).physical_keycode
		if code >= KEY_1 and code <= KEY_6:
			_select(DefenseProfiles2D.ORDER[int(code - KEY_1)])
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("pause_menu") or event.is_action_pressed("class_menu"):
		close_menu()
		get_viewport().set_input_as_handled()


func _select(style_id: String) -> void:
	if style_id == _current_style:
		return
	emit_signal("class_selected", style_id)
	refresh(style_id)


func _build() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(0.03, 0.03, 0.05, 0.86)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)

	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_PASS
	_overlay.add_child(_center)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_center.add_child(root)

	var title := Label.new()
	title.text = "ДУША И СТИЛЬ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(0.94, 0.84, 0.56)
	root.add_child(title)

	var sub := Label.new()
	sub.text = "Стиль задаёт защиту, оружие [1]/[2] и навыки [Q]. Смена бесплатная."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(0.78, 0.78, 0.82)
	root.add_child(sub)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	root.add_child(row)

	for soul in ClassLoadouts2D.SOULS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		row.add_child(col)

		var soul_lbl := Label.new()
		soul_lbl.text = str(soul.get("name", "")).to_upper()
		soul_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		soul_lbl.add_theme_font_size_override("font_size", 15)
		soul_lbl.modulate = soul.get("tint", Color.WHITE)
		col.add_child(soul_lbl)

		for style_id in soul.get("styles", []):
			col.add_child(_build_card(str(style_id), soul.get("tint", Color.WHITE)))

	var relic_title := Label.new()
	relic_title.text = "РЕЛИКВИЯ [E] — базовые навыки чужой Души (в разработке все Реликвии открыты)"
	relic_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	relic_title.add_theme_font_size_override("font_size", 12)
	relic_title.modulate = Color(0.94, 0.84, 0.56)
	root.add_child(relic_title)

	var relic_row := HBoxContainer.new()
	relic_row.add_theme_constant_override("separation", 8)
	relic_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(relic_row)
	for soul_id in ["warrior", "assassin", "mage", ""]:
		var rb := Button.new()
		rb.custom_minimum_size = Vector2(0.0, 28.0)
		rb.add_theme_font_size_override("font_size", 11)
		rb.text = "Снять" if soul_id == "" else ""
		if soul_id != "":
			rb.modulate = ClassLoadouts2D.get_relic(soul_id).get("tint", Color.WHITE).lerp(Color.WHITE, 0.4)
		var sid: String = soul_id
		rb.pressed.connect(func() -> void:
			emit_signal("relic_selected", sid)
			refresh(_current_style)
		)
		relic_row.add_child(rb)
		_relic_buttons[soul_id] = rb

	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 8)
	dev_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(dev_row)
	for spec in [["+5 очков навыка", "points"], ["Изучить всё доступное (бесплатно)", "learn_all"], ["Сбросить навыки", "reset"]]:
		var db := Button.new()
		db.text = str(spec[0])
		db.custom_minimum_size = Vector2(0.0, 26.0)
		db.add_theme_font_size_override("font_size", 11)
		var act: String = str(spec[1])
		db.pressed.connect(func() -> void: _dev_action(act))
		dev_row.add_child(db)

	_footer = Label.new()
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.add_theme_font_size_override("font_size", 11)
	_footer.modulate = Color(0.70, 0.72, 0.78)
	root.add_child(_footer)


func _build_card(style_id: String, soul_tint: Color) -> PanelContainer:
	var prof := DefenseProfiles2D.get_profile(style_id)
	var style := ClassLoadouts2D.get_style(style_id)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(290.0, 0.0)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(10.0, 18.0)
	var ht: Color = style.get("hero_tint", Color.WHITE)
	swatch.color = Color(soul_tint.r * ht.r, soul_tint.g * ht.g, soul_tint.b * ht.b, 1.0)
	head.add_child(swatch)
	var name_lbl := Label.new()
	name_lbl.text = "  %s" % str(prof.get("name", style_id))
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.modulate = Color(0.96, 0.93, 0.86)
	head.add_child(name_lbl)
	var weight_lbl := Label.new()
	weight_lbl.text = "  · %s" % str(prof.get("weight", ""))
	weight_lbl.add_theme_font_size_override("font_size", 11)
	weight_lbl.modulate = Color(0.70, 0.70, 0.76)
	weight_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(weight_lbl)

	v.add_child(_small_label(str(style.get("tagline", "")), Color(0.84, 0.82, 0.76), 11, true))

	var parry_mult := float(prof.get("parry_counter_mult", 0.0))
	var dodge_txt := "идеальный ×%.2f" % float(prof.get("dodge_counter_mult", 0.0)) if bool(prof.get("perfect_dodge", false)) else "без идеального"
	v.add_child(_small_label("Перекаты: %d · %s" % [int(prof.get("charges", 1)), dodge_txt], Color(0.64, 0.86, 1.0), 10))
	v.add_child(_small_label("Блок пропускает %d%% · парирование: %s" % [
		int(round(float(prof.get("block_chip", 0.15)) * 100.0)),
		"контратака ×%.1f" % parry_mult if parry_mult > 0.0 else "только отбивает",
	], Color(0.64, 0.86, 1.0), 10))

	var weapons: Array = style.get("weapons", [])
	for i in range(weapons.size()):
		var wid := str(weapons[i])
		var wname := WeaponDb2D.get_weapon(wid).display_name if WeaponDb2D.has_weapon(wid) else "%s (скоро)" % wid
		v.add_child(_small_label("[%d] %s" % [i + 1, wname], Color(0.95, 0.86, 0.62), 10))
	v.add_child(_small_label("[Q] древо: %s" % ", ".join(ClassLoadouts2D.get_style_skill_names(style_id)), Color(0.96, 0.78, 0.44), 10, true))

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0.0, 28.0)
	btn.pressed.connect(func() -> void: _select(style_id))
	v.add_child(btn)

	_cards[style_id] = {"panel": panel, "btn": btn}
	return panel


## Кнопки разработчика: Пепел и навыки без фарма.
func _dev_action(act: String) -> void:
	if _player == null:
		return
	var c := _player.cores
	match act:
		"points":
			c.skill_points += 5
		"learn_all":
			var own := _player.get_soul_id()
			for _pass in range(4):
				for soul_id in ["warrior", "assassin", "mage"]:
					for n in SkillTrees2D.get_nodes(soul_id):
						var nid := str(n["id"])
						if not c.learned_nodes.has(nid) and SkillTrees2D.learn_block_reason(nid, c.learned_nodes, own, c.relics_owned, 1000000) == "":
							c.learned_nodes.append(nid)
		"reset":
			c.learned_nodes = SkillTrees2D.get_start_nodes()
	_player.equip_skill("q", c.equipped_q)
	refresh(_current_style)


func _small_label(txt: String, col: Color, size: int, wrap: bool = false) -> Label:
	var lb := Label.new()
	lb.text = txt
	lb.add_theme_font_size_override("font_size", size)
	lb.modulate = col
	if wrap:
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.custom_minimum_size = Vector2(270.0, 0.0)
	return lb
