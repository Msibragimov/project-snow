class_name SandboxClassPage2D
extends VBoxContainer
## Вкладка «Класс и навыки»: Стиль → оружие → навыки (Q) → Реликвия и её навыки (E). Кнопки строятся из данных
## combat/, новый навык или Стиль появится сам. Меняет героя sandbox_2d.gd по сигналу requested.

## action: style, weapon, node, equip_q, equip_e, relic, learn_all, reset, points.
signal requested(action: String, id: String)

@onready var _styles: GridContainer = %Styles
@onready var _style_info: Label = %StyleInfo
@onready var _weapons: HBoxContainer = %Weapons
@onready var _skills_title: Label = %SkillsTitle
@onready var _skills: VBoxContainer = %Skills
@onready var _relics: HBoxContainer = %Relics
@onready var _relic_skills: HBoxContainer = %RelicSkills


func _ready() -> void:
	(%LearnAll as Button).pressed.connect(requested.emit.bind("learn_all", ""))
	(%Reset as Button).pressed.connect(requested.emit.bind("reset", ""))
	(%Points as Button).pressed.connect(requested.emit.bind("points", ""))


func refresh(player: Player2D) -> void:
	for box: Node in [_styles, _weapons, _skills, _relics, _relic_skills]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_fill_styles(player)
	for weapon_id in player.loadout.weapon_ids:
		_add_button(_weapons, WeaponDb2D.get_weapon(weapon_id).display_name, "weapon", weapon_id, player.current_weapon.id == weapon_id)
	_skills_title.text = "Навыки    (очков для Костра: %d)" % player.cores.skill_points
	var own_soul := player.loadout.get_soul_id()
	var q_skills := player.loadout.q_skills
	_add_tree(player, own_soul, "Q", "" if q_skills.is_empty() else str(q_skills[player.loadout.q_skill_index]["id"]))
	_fill_relics(player, own_soul)
	if player.cores.equipped_relic != "":
		_add_tree(player, player.cores.equipped_relic, "E", player.cores.equipped_e)
	else:
		var hint := Label.new()
		hint.text = "Выбери Реликвию — здесь появятся её навыки."
		hint.add_theme_font_size_override("font_size", 12)
		hint.modulate = Color(0.7, 0.72, 0.78)
		_relic_skills.add_child(hint)
	_relic_skills.custom_minimum_size.y = 28.0


func _fill_styles(player: Player2D) -> void:
	for soul in ClassLoadouts2D.SOULS:
		var label := Label.new()
		label.text = str(soul["name"])
		label.modulate = soul["tint"]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_styles.add_child(label)
	var max_rows := 0
	for soul in ClassLoadouts2D.SOULS:
		max_rows = maxi(max_rows, (soul["styles"] as Array).size())
	for row in max_rows:
		for soul in ClassLoadouts2D.SOULS:
			var list: Array = soul["styles"]
			if row < list.size():
				var style_id := str(list[row])
				_add_button(_styles, str(DefenseProfiles2D.get_profile(style_id)["name"]), "style", style_id, player.defense_style == style_id)
			else:
				var spacer := Control.new()
				spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				_styles.add_child(spacer)
	var prof := DefenseProfiles2D.get_profile(player.defense_style)
	var parry := float(prof["parry_counter_mult"])
	_style_info.text = "%s\nРывков: %d, %s. Блок пропускает %d%%. Парирование: %s." % [
		ClassLoadouts2D.get_style(player.defense_style)["tagline"],
		int(prof["charges"]),
		"есть идеальное уклонение" if bool(prof["perfect_dodge"]) else "без идеального уклонения",
		roundi(float(prof["block_chip"]) * 100.0),
		"контратака ×%.1f" % parry if parry > 0.0 else "только отбивает",
	]


func _fill_relics(player: Player2D, own_soul: String) -> void:
	_add_button(_relics, "Нет", "relic", "", player.cores.equipped_relic == "")
	for soul_id: String in ClassLoadouts2D.RELICS:
		if soul_id != own_soul:
			_add_button(_relics, str(ClassLoadouts2D.get_relic(soul_id)["name"]), "relic", soul_id, player.cores.equipped_relic == soul_id)


## Только то, что этот Стиль может использовать. Активному навыку — кнопка слота Q или E.
## Навыки Реликвии (E) стоят одним рядом сразу под её кнопкой.
func _add_tree(player: Player2D, soul_id: String, slot: String, equipped: String) -> void:
	for node: Dictionary in SkillTrees2D.get_nodes(soul_id):
		if not SkillTrees2D.is_node_usable(node, soul_id, player.loadout.get_soul_id(), player.defense_style, player.cores.equipped_relic):
			continue
		var node_id := str(node["id"])
		var learned := player.cores.learned_nodes.has(node_id)
		var is_active := str(node["kind"]) == "active"
		var row := _relic_skills
		if slot == "Q":
			row = HBoxContainer.new()
			_skills.add_child(row)
		var button := _add_button(row, "%s   %s" % [node["name"], "" if is_active else "· пассив"], "node", node_id, learned)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = str(SkillDb2D.get_skill(str(node["skill"]))["desc"]) if is_active else str(node["desc"])
		if int(node["cost"]) == 0:
			button.disabled = true
			button.tooltip_text += "\nСтартовый навык, есть всегда."
		if is_active:
			var skill_id := str(node["skill"])
			var equip := _add_button(row, slot, "equip_" + slot.to_lower(), skill_id, learned and equipped == skill_id)
			equip.size_flags_horizontal = Control.SIZE_FILL
			equip.custom_minimum_size.x = 40.0
			equip.disabled = not learned
			equip.tooltip_text = "Поставить на клавишу " + slot


func _add_button(parent: Node, text: String, action: String, id: String, is_on: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_pressed = is_on
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 28.0
	button.pressed.connect(requested.emit.bind(action, id))
	parent.add_child(button)
	return button
