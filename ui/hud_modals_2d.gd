class_name HudModals2D
extends Control

## Manages Bonfire Rest menu, Merchant shop modal, and victory banner.

signal bonfire_rest_requested
signal bonfire_meditate_requested
signal bonfire_learn_requested
signal bonfire_closed
signal merchant_buy_requested(item_id: String)
signal merchant_closed

const VICTORY_SHOW_SEC: float = 4.0

var is_bonfire_open: bool = false
var is_merchant_open: bool = false
var _victory_tween: Tween = null

var _ui_tex: Texture2D
var _icon_resolver: Callable

var _bonfire_overlay: ColorRect
var _bonfire_center: CenterContainer
var _bonfire_panel: PanelContainer
var _bonfire_cores_label: Label
var _bonfire_meditate_btn: Button
var _merchant_overlay: ColorRect
var _merchant_center: CenterContainer
var _merchant_panel: PanelContainer
var _merchant_gold_label: Label
var _merchant_buttons: Array[Dictionary] = []
var _outcome_overlay: ColorRect
var _outcome_center: CenterContainer
var _outcome_box: VBoxContainer
var _outcome_label: Label
var _outcome_hint: Label


func setup(ui_tex: Texture2D, icon_resolver: Callable) -> void:
	_ui_tex = ui_tex
	_icon_resolver = icon_resolver


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bonfire_menu()
	_build_merchant_menu()
	_build_outcome_banner()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_sync_modal_sizes)
	_sync_modal_sizes()


func _sync_modal_sizes() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for node in [_bonfire_overlay, _bonfire_center, _merchant_overlay, _merchant_center, _outcome_overlay, _outcome_center]:
		if node != null and is_instance_valid(node):
			(node as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _icon_rect(tag_name: String) -> Rect2:
	if _icon_resolver.is_valid():
		var r: Variant = _icon_resolver.call(tag_name)
		if r is Rect2:
			return r as Rect2
	return Rect2(0, 0, 16, 16)


func open_bonfire_menu(player: Player2D) -> void:
	_sync_modal_sizes()
	is_bonfire_open = true
	is_merchant_open = false
	_merchant_overlay.visible = false
	_bonfire_overlay.visible = true
	get_tree().paused = true
	refresh_bonfire_menu(player)


func close_bonfire_menu() -> void:
	if not is_bonfire_open:
		return
	is_bonfire_open = false
	_bonfire_overlay.visible = false
	get_tree().paused = false
	emit_signal("bonfire_closed")


func refresh_bonfire_menu(player: Player2D) -> void:
	if player == null:
		return
	var c := player.cores
	if _bonfire_meditate_btn != null:
		_bonfire_meditate_btn.disabled = not player.soul_in_shadow
		_bonfire_meditate_btn.text = (
			"Медитация: бросить вызов Тени и вернуть Душу (попытки не ограничены)"
			if player.soul_in_shadow
			else "Медитация (Душа при тебе — Тени нечего возвращать)"
		)
	if _bonfire_cores_label != null:
		_bonfire_cores_label.text = (
			"Ядро ОЗ: %d / %d (%d%%)   |   Ядро ОК (Ульт): %d%%   |   Рывки: %d/%d"
			% [
				int(round(c.hp_core)),
				int(round(c.get_core_max("hp"))),
				int(round(c.get_core_ratio("hp") * 100.0)),
				int(round(c.get_core_ratio("focus") * 100.0)),
				c.dodge_charges,
				c.max_dodge_charges,
			]
		)


func open_merchant_menu(player: Player2D) -> void:
	_sync_modal_sizes()
	is_merchant_open = true
	is_bonfire_open = false
	_bonfire_overlay.visible = false
	_merchant_overlay.visible = true
	get_tree().paused = true
	refresh_merchant_menu(player)


func close_merchant_menu() -> void:
	if not is_merchant_open:
		return
	is_merchant_open = false
	_merchant_overlay.visible = false
	get_tree().paused = false
	emit_signal("merchant_closed")


func refresh_merchant_menu(player: Player2D) -> void:
	if player == null:
		return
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


## Надпись о победе над боссом. Ничего не блокирует и гаснет сама.
func show_victory() -> void:
	clear_outcome()
	_sync_modal_sizes()
	_outcome_overlay.modulate.a = 1.0
	_outcome_overlay.visible = true
	_victory_tween = create_tween()
	_victory_tween.tween_interval(VICTORY_SHOW_SEC)
	_victory_tween.tween_property(_outcome_overlay, "modulate:a", 0.0, 0.8)
	_victory_tween.tween_callback(clear_outcome)


func clear_outcome() -> void:
	if _victory_tween != null:
		_victory_tween.kill()
		_victory_tween = null
	_outcome_overlay.visible = false


func _build_bonfire_menu() -> void:
	_bonfire_overlay = ColorRect.new()
	_bonfire_overlay.color = Color(0.04, 0.03, 0.03, 0.84)
	_bonfire_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_bonfire_overlay.visible = false
	add_child(_bonfire_overlay)
	_bonfire_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_bonfire_center = CenterContainer.new()
	_bonfire_center.mouse_filter = Control.MOUSE_FILTER_PASS
	_bonfire_overlay.add_child(_bonfire_center)
	_bonfire_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_bonfire_panel = PanelContainer.new()
	_bonfire_panel.name = "BonfirePanel"
	_bonfire_panel.custom_minimum_size = Vector2(540.0, 260.0)
	_bonfire_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style(Color(0.62, 0.46, 0.24, 0.95), Color(0.05, 0.045, 0.06, 0.96)))
	_bonfire_center.add_child(_bonfire_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_bonfire_panel.add_child(vbox)

	var title := Label.new()
	title.text = "КОСТЁР ПЕПЛА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(1.0, 0.78, 0.38)
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Отдых наполняет Сосуд (ОЗ, ОК и Ядро ОЗ 100%), обновляет пояс и возрождает врагов."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(0.84, 0.82, 0.76)
	vbox.add_child(sub)

	_bonfire_cores_label = Label.new()
	_bonfire_cores_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bonfire_cores_label.add_theme_font_size_override("font_size", 11)
	_bonfire_cores_label.modulate = Color(0.95, 0.84, 0.44)
	vbox.add_child(_bonfire_cores_label)

	var btn_rest := Button.new()
	btn_rest.text = "Отдохнуть (Шкалы и Ядро ОЗ 100%, респаун врагов)"
	btn_rest.custom_minimum_size = Vector2(0.0, 36.0)
	btn_rest.pressed.connect(func() -> void: emit_signal("bonfire_rest_requested"))
	vbox.add_child(btn_rest)

	_bonfire_meditate_btn = Button.new()
	_bonfire_meditate_btn.custom_minimum_size = Vector2(0.0, 34.0)
	_bonfire_meditate_btn.pressed.connect(func() -> void: emit_signal("bonfire_meditate_requested"))
	vbox.add_child(_bonfire_meditate_btn)

	var btn_learn := Button.new()
	btn_learn.text = "Изучить навык (древа Душ, за очки навыка)"
	btn_learn.custom_minimum_size = Vector2(0.0, 34.0)
	btn_learn.pressed.connect(func() -> void: emit_signal("bonfire_learn_requested"))
	vbox.add_child(btn_learn)

	var btn_soul := Button.new()
	btn_soul.text = "Закалка Сосуда и Боевая Мощь (Бусины / Воспоминания — Этап 2)"
	btn_soul.disabled = true
	vbox.add_child(btn_soul)

	var btn_leave := Button.new()
	btn_leave.text = "Встать от костра [F / Esc]"
	btn_leave.custom_minimum_size = Vector2(0.0, 34.0)
	btn_leave.pressed.connect(close_bonfire_menu)
	vbox.add_child(btn_leave)


func _build_merchant_menu() -> void:
	_merchant_overlay = ColorRect.new()
	_merchant_overlay.color = Color(0.03, 0.04, 0.05, 0.85)
	_merchant_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_merchant_overlay.visible = false
	add_child(_merchant_overlay)
	_merchant_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_merchant_center = CenterContainer.new()
	_merchant_center.mouse_filter = Control.MOUSE_FILTER_PASS
	_merchant_overlay.add_child(_merchant_center)
	_merchant_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_merchant_panel = PanelContainer.new()
	_merchant_panel.name = "MerchantPanel"
	_merchant_panel.custom_minimum_size = Vector2(600.0, 380.0)
	_merchant_panel.add_theme_stylebox_override("panel", HudWidgets2D.make_dark_panel_style(Color(0.54, 0.44, 0.26, 0.95), Color(0.05, 0.055, 0.08, 0.96)))
	_merchant_center.add_child(_merchant_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_merchant_panel.add_child(vbox)

	var title := Label.new()
	title.text = "СТРАННИК У КОСТРА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.modulate = Color(0.92, 0.80, 0.46)
	vbox.add_child(title)

	var quote := Label.new()
	quote.text = "«Холод пробирает до костей, путник. Запасись леденцами, смолой и олениной.»"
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
		btn.custom_minimum_size = Vector2(0.0, 34.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "      %s — %d з.  |  %s" % [item_name, price, desc]
		var ic := HudWidgets2D.IconSpriteControl.new(_ui_tex, _icon_rect(icon_tag), 18.0)
		ic.icon_tint = entry.get("icon_tint", Color.WHITE)
		ic.position = Vector2(7.0, 8.0)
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
	_outcome_overlay.visible = false
	_outcome_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_outcome_overlay)
	_outcome_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_outcome_center = CenterContainer.new()
	_outcome_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outcome_overlay.add_child(_outcome_center)
	_outcome_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_outcome_box = VBoxContainer.new()
	_outcome_box.custom_minimum_size = Vector2(460.0, 100.0)
	_outcome_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outcome_center.add_child(_outcome_box)

	_outcome_label = Label.new()
	_outcome_label.text = "СТРАЖ ПОВЕРЖЕН"
	_outcome_label.modulate = Color(0.92, 0.80, 0.42)
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_label.add_theme_font_size_override("font_size", 28)
	_outcome_box.add_child(_outcome_label)

	_outcome_hint = Label.new()
	_outcome_hint.text = "Путь открыт: исследуй мир"
	_outcome_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_hint.add_theme_font_size_override("font_size", 12)
	_outcome_hint.modulate = Color(0.78, 0.80, 0.85)
	_outcome_box.add_child(_outcome_hint)
