class_name InputBindings2D
extends RefCounted

## Sekiro-style dual-column input binding manager (Keyboard | Mouse) with JSON persistence.

const SAVE_PATH := "user://input_bindings.json"

const BINDABLE_ACTIONS: Array[Dictionary] = [
	{"action": "move_up", "label": "Движение вверх"},
	{"action": "move_down", "label": "Движение вниз"},
	{"action": "move_left", "label": "Движение влево"},
	{"action": "move_right", "label": "Движение вправо"},
	{"action": "attack_primary", "label": "Атака / Казнь"},
	{"action": "block_parry", "label": "Парирование / Блок"},
	{"action": "dodge", "label": "Рывок / Уклонение"},
	{"action": "sprint", "label": "Бег"},
	{"action": "lock_on", "label": "Захват цели (Lock-On)"},
	{"action": "skill_q", "label": "Навык Главной Души"},
	{"action": "skill_e", "label": "Навык Реликвии"},
	{"action": "use_belt", "label": "Применить предмет"},
	{"action": "belt_prev", "label": "Пред. ячейка пояса"},
	{"action": "belt_next", "label": "След. ячейка пояса"},
	{"action": "interact", "label": "Взаимодействие"},
	{"action": "stealth_toggle", "label": "Скрытность"},
	{"action": "class_menu", "label": "Меню Души и Стиля"},
]

const VALID_MOUSE_BUTTONS: Array[int] = [
	MOUSE_BUTTON_LEFT,
	MOUSE_BUTTON_RIGHT,
	MOUSE_BUTTON_MIDDLE,
	MOUSE_BUTTON_XBUTTON1,
	MOUSE_BUTTON_XBUTTON2,
]

static var _defaults_captured: bool = false
static var _defaults: Dictionary = {}


static func ensure_initialized() -> void:
	if not _defaults_captured:
		_capture_defaults()
		_defaults_captured = true
		_load_overrides()


static func _capture_defaults() -> void:
	_defaults.clear()
	for entry in BINDABLE_ACTIONS:
		var action: String = str(entry.get("action", ""))
		if action == "" or not InputMap.has_action(action):
			continue
		var key_ev: InputEventKey = null
		var mouse_ev: InputEventMouseButton = null
		var extra_keys: Array[InputEventKey] = []
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				var kev := ev.duplicate() as InputEventKey
				if key_ev == null:
					key_ev = kev
				else:
					extra_keys.append(kev)
			elif ev is InputEventMouseButton and mouse_ev == null:
				mouse_ev = ev.duplicate() as InputEventMouseButton
		_defaults[action] = {
			"key": key_ev,
			"mouse": mouse_ev,
			"extra_keys": extra_keys,
		}


static func _get_slot_event(action: String, is_mouse_slot: bool) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	for ev in InputMap.action_get_events(action):
		if is_mouse_slot and ev is InputEventMouseButton:
			return ev
		if not is_mouse_slot and ev is InputEventKey:
			return ev
	return null


static func set_binding(action: String, is_mouse_slot: bool, event: InputEvent) -> bool:
	ensure_initialized()
	if not InputMap.has_action(action) or event == null:
		return false

	var new_ev: InputEvent = null
	if is_mouse_slot:
		if not (event is InputEventMouseButton):
			return false
		var mb := event as InputEventMouseButton
		if not VALID_MOUSE_BUTTONS.has(int(mb.button_index)):
			return false
		var clean_mb := InputEventMouseButton.new()
		clean_mb.button_index = mb.button_index
		new_ev = clean_mb
	else:
		if not (event is InputEventKey):
			return false
		var kb := event as InputEventKey
		var phys := kb.physical_keycode if kb.physical_keycode != KEY_NONE else kb.keycode
		if phys == KEY_NONE or phys == KEY_ESCAPE:
			return false
		var clean_kb := InputEventKey.new()
		clean_kb.physical_keycode = phys
		clean_kb.keycode = kb.keycode
		new_ev = clean_kb

	var other_ev: InputEvent = _get_slot_event(action, not is_mouse_slot)
	InputMap.action_erase_events(action)
	if is_mouse_slot:
		if other_ev != null:
			InputMap.action_add_event(action, other_ev.duplicate())
		InputMap.action_add_event(action, new_ev)
	else:
		InputMap.action_add_event(action, new_ev)
		if other_ev != null:
			InputMap.action_add_event(action, other_ev.duplicate())

	_save_overrides()
	return true


static func clear_binding(action: String, is_mouse_slot: bool) -> void:
	ensure_initialized()
	if not InputMap.has_action(action):
		return
	var other_ev: InputEvent = _get_slot_event(action, not is_mouse_slot)
	InputMap.action_erase_events(action)
	if other_ev != null:
		InputMap.action_add_event(action, other_ev.duplicate())
	_save_overrides()


static func reset_to_defaults() -> void:
	ensure_initialized()
	for entry in BINDABLE_ACTIONS:
		var action: String = str(entry.get("action", ""))
		if not _defaults.has(action) or not InputMap.has_action(action):
			continue
		var def_data: Dictionary = _defaults[action]
		InputMap.action_erase_events(action)
		var key_ev: Variant = def_data.get("key", null)
		if key_ev is InputEventKey:
			InputMap.action_add_event(action, (key_ev as InputEventKey).duplicate())
		var extra_keys: Variant = def_data.get("extra_keys", [])
		if extra_keys is Array:
			for ek in extra_keys:
				if ek is InputEventKey:
					InputMap.action_add_event(action, (ek as InputEventKey).duplicate())
		var mouse_ev: Variant = def_data.get("mouse", null)
		if mouse_ev is InputEventMouseButton:
			InputMap.action_add_event(action, (mouse_ev as InputEventMouseButton).duplicate())

	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


static func get_slot_label(action: String, is_mouse_slot: bool) -> String:
	ensure_initialized()
	var ev := _get_slot_event(action, is_mouse_slot)
	if ev == null:
		return "—"
	return _format_event_label(ev)


static func get_compact_hint(action: String) -> String:
	ensure_initialized()
	var k_ev := _get_slot_event(action, false)
	var m_ev := _get_slot_event(action, true)
	var parts: Array[String] = []
	if k_ev != null:
		parts.append(_format_event_label(k_ev))
	if m_ev != null:
		parts.append(_format_event_label(m_ev))
	if parts.is_empty():
		return "—"
	return "/".join(parts)


static func _format_event_label(ev: InputEvent) -> String:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		match int(mb.button_index):
			MOUSE_BUTTON_LEFT:
				return "ЛКМ"
			MOUSE_BUTTON_RIGHT:
				return "ПКМ"
			MOUSE_BUTTON_MIDDLE:
				return "СКМ"
			MOUSE_BUTTON_XBUTTON1:
				return "Мышь 4"
			MOUSE_BUTTON_XBUTTON2:
				return "Мышь 5"
			_:
				return "М%d" % int(mb.button_index)
	if ev is InputEventKey:
		var kb := ev as InputEventKey
		var code: Key = kb.physical_keycode if kb.physical_keycode != KEY_NONE else kb.keycode
		match code:
			KEY_SPACE:
				return "Пробел"
			KEY_SHIFT:
				return "Shift"
			KEY_CTRL:
				return "Ctrl"
			KEY_ALT:
				return "Alt"
			KEY_TAB:
				return "Tab"
			KEY_LEFT:
				return "←"
			KEY_RIGHT:
				return "→"
			KEY_UP:
				return "↑"
			KEY_DOWN:
				return "↓"
			KEY_BACKSPACE:
				return "Backspace"
			_:
				var txt := OS.get_keycode_string(code)
				return txt if txt != "" else "?"
	return "?"


static func _save_overrides() -> void:
	var data: Dictionary = {}
	for entry in BINDABLE_ACTIONS:
		var action: String = str(entry.get("action", ""))
		if not InputMap.has_action(action):
			continue
		var k_ev := _get_slot_event(action, false) as InputEventKey
		var m_ev := _get_slot_event(action, true) as InputEventMouseButton
		var k_code: int = 0
		if k_ev != null:
			k_code = int(k_ev.physical_keycode if k_ev.physical_keycode != KEY_NONE else k_ev.keycode)
		var m_btn: int = int(m_ev.button_index) if m_ev != null else 0
		data[action] = {
			"key": k_code,
			"mouse": m_btn,
		}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()


static func _load_overrides() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return
	var dict := parsed as Dictionary
	for entry in BINDABLE_ACTIONS:
		var action: String = str(entry.get("action", ""))
		if not dict.has(action) or not InputMap.has_action(action):
			continue
		var row_v: Variant = dict.get(action, null)
		if not (row_v is Dictionary):
			continue
		var row := row_v as Dictionary
		var k_code := int(row.get("key", 0))
		var m_btn := int(row.get("mouse", 0))
		InputMap.action_erase_events(action)
		if k_code > 0:
			var kb := InputEventKey.new()
			kb.physical_keycode = k_code as Key
			InputMap.action_add_event(action, kb)
		if VALID_MOUSE_BUTTONS.has(m_btn):
			var mb := InputEventMouseButton.new()
			mb.button_index = m_btn as MouseButton
			InputMap.action_add_event(action, mb)
