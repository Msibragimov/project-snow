class_name PlayerLoadout2D
extends Node
## Что надето на герое: навыки Q и E, пассивы, Реликвия, оружие на клавишах 1 и 2.
## Списки навыков и оружия — данные в combat/ (skill_db, skill_trees, class_loadouts).

var q_skills: Array[Dictionary] = []
var e_skills: Array[Dictionary] = []
var q_skill_index: int = 0
var e_skill_index: int = 0
var weapon_ids: Array[String] = ["north_sword", "ash_greataxe"]

@onready var player: Player2D = get_parent() as Player2D


## Сменился Стиль: другое оружие и другое древо навыков.
func apply_style() -> void:
	weapon_ids = ClassLoadouts2D.get_weapon_ids(player.defense_style)
	validate_relic()
	rebuild_skills()


## Колесо мыши: следующий навык в слоте. false — листать нечего.
func cycle_skill(slot: String) -> bool:
	if slot == "q":
		if q_skills.is_empty():
			return false
		q_skill_index = (q_skill_index + 1) % q_skills.size()
		player.cores.equipped_q = str(q_skills[q_skill_index].get("id", ""))
	else:
		if e_skills.is_empty():
			return false
		e_skill_index = (e_skill_index + 1) % e_skills.size()
		player.cores.equipped_e = str(e_skills[e_skill_index].get("id", ""))
	return true


## Навыки Q/E из изученных узлов древ (SkillTrees2D): Q — своё древо (свой Стиль),
## E — древо надетой Реликвии (до середины). Надетый навык — player.cores.equipped_q / equipped_e.
func rebuild_skills() -> void:
	q_skills = SkillDb2D.get_skills(_usable_active_skill_ids(get_soul_id()))
	e_skills = SkillDb2D.get_skills(_usable_active_skill_ids(player.cores.equipped_relic)) if player.cores.equipped_relic != "" else ([] as Array[Dictionary])
	q_skill_index = _index_of_skill(q_skills, player.cores.equipped_q)
	e_skill_index = _index_of_skill(e_skills, player.cores.equipped_e)
	player.cores.equipped_q = str(q_skills[q_skill_index].get("id", "")) if not q_skills.is_empty() else ""
	player.cores.equipped_e = str(e_skills[e_skill_index].get("id", "")) if not e_skills.is_empty() else ""


func _usable_active_skill_ids(soul_id: String) -> Array[String]:
	var out: Array[String] = []
	for n in SkillTrees2D.get_nodes(soul_id):
		if str(n.get("kind", "")) != "active" or not player.cores.learned_nodes.has(str(n["id"])):
			continue
		if SkillTrees2D.is_node_usable(n, soul_id, get_soul_id(), player.defense_style, player.cores.equipped_relic):
			out.append(str(n.get("skill", "")))
	return out


func _index_of_skill(list: Array[Dictionary], skill_id: String) -> int:
	for i in range(list.size()):
		if str(list[i].get("id", "")) == skill_id:
			return i
	return 0


## Пассив изучен и работает (своё древо своего Стиля или надетая Реликвия).
func has_passive(passive_id: String) -> bool:
	for soul_id in [get_soul_id(), player.cores.equipped_relic]:
		if soul_id == "":
			continue
		for n in SkillTrees2D.get_nodes(soul_id):
			if str(n.get("passive", "")) == passive_id and player.cores.learned_nodes.has(str(n["id"])):
				if SkillTrees2D.is_node_usable(n, soul_id, get_soul_id(), player.defense_style, player.cores.equipped_relic):
					return true
	return false


## Надеть навык в слот Q или E (Esc → Снаряжение).
func equip_skill(slot: String, skill_id: String) -> void:
	if slot == "q":
		player.cores.equipped_q = skill_id
	else:
		player.cores.equipped_e = skill_id
	rebuild_skills()
	player.skills_changed.emit()


## Костёр → Изучить навык.
func learn_skill_node(node_id: String) -> String:
	var reason := player.cores.learn_node(node_id, get_soul_id())
	if reason == "":
		rebuild_skills()
		player.skills_changed.emit()
	return reason


func get_soul_id() -> String:
	return ClassLoadouts2D.get_style_soul(player.defense_style)


## Надеть Реликвию чужой Души (E). Если своя Душа — отказ.
func equip_relic(soul_id: String) -> bool:
	if not player.cores.equip_relic(soul_id, get_soul_id()):
		return false
	rebuild_skills()
	player.skills_changed.emit()
	return true


## После лута: если Реликвия не надета, надеть найденную (чужой Души).
func on_loot_gained() -> void:
	if player.cores.equipped_relic == "" and not player.cores.relics_owned.is_empty():
		validate_relic()
		rebuild_skills()
		player.skills_changed.emit()


## Названия изученных и работающих пассивов (для Esc → Снаряжение).
func get_active_passive_names() -> Array[String]:
	var out: Array[String] = []
	for soul_id in [get_soul_id(), player.cores.equipped_relic]:
		if soul_id == "":
			continue
		for n in SkillTrees2D.get_nodes(soul_id):
			if str(n.get("kind", "")) == "passive" and player.cores.learned_nodes.has(str(n["id"])):
				if SkillTrees2D.is_node_usable(n, soul_id, get_soul_id(), player.defense_style, player.cores.equipped_relic):
					out.append(str(n.get("name", "")))
	return out


## Реликвия своей Души не работает: снять её, если сменили Стиль на эту Душу,
## и надеть любую другую найденную.
func validate_relic() -> void:
	if player.cores.equipped_relic != "" and player.cores.equipped_relic != get_soul_id():
		return
	var fallback := ""
	for r in player.cores.relics_owned:
		if r != get_soul_id():
			fallback = r
			break
	player.cores.equip_relic(fallback, get_soul_id())


func get_active_q_skill() -> Dictionary:
	if q_skills.is_empty():
		return {}
	q_skill_index = clampi(q_skill_index, 0, q_skills.size() - 1)
	return q_skills[q_skill_index]


func get_active_e_skill() -> Dictionary:
	if e_skills.is_empty():
		return {}
	e_skill_index = clampi(e_skill_index, 0, e_skills.size() - 1)
	return e_skills[e_skill_index]


## Ультимейт = заряженная форма навыка Души (Q). Когда Ядро ОК полное, Q бьёт вдвое
## сильнее и ярче (SkillDb2D.CHARGED) и тратит Ядро вместо ОК. Навыки Реликвии (E) не заряжаются.
func get_charged_skill() -> Dictionary:
	var q := get_active_q_skill()
	if q.is_empty() or not SkillDb2D.has_charged(str(q.get("id", ""))):
		return {}
	return SkillDb2D.get_charged(str(q.get("id", "")))


func is_charged_ready() -> bool:
	return player.cores.is_ultimate_ready() and not get_charged_skill().is_empty() and not player.soul_in_shadow
