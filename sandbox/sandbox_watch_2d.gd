class_name SandboxWatch2D
extends CanvasLayer
## Наблюдатель песочницы: цифры ударов, журнал боя, окна героя. Раз в тик сравнивает ОЗ, Стойку
## и ОК с прошлым тиком и слушает combat_event. Сам бой о нём не знает.

const LOG_LINES := 14
const NUMBER_TIME := 0.8
const COL_ENEMY_HP := Color(1.0, 1.0, 1.0)
const COL_HERO_HP := Color(1.0, 0.36, 0.34)
const COL_POSTURE := Color(1.0, 0.84, 0.36)
const COL_FOCUS := Color(0.50, 0.78, 1.0)

## Событие боя → слово в журнале. Остальные события в журнал не идут.
const HERO_WORDS := {
	&"perfect_parry": "парировал", &"guard_hit": "заблокировал", &"perfect_dodge": "идеально уклонился",
	&"hurt": "пропустил удар", &"counter_landed": "попал контратакой", &"mikiri": "Микири",
	&"focus_broken": "ОК сломлен", &"kick_off": "Отскок", &"shove": "Толчок Плечом",
	&"parried_by_enemy": "его удар отбит", &"status_procced": "сработал статус",
}
const ENEMY_WORDS := {
	&"guard_hit": "заблокировал", &"evaded": "увернулся", &"deflected": "отбил удар",
	&"posture_broken": "Стойка сломлена", &"stun_procced": "оглушён", &"waver_started": "Колебание",
	&"status_procced": "сработал статус",
}
const MOB_NAMES := {"footman": "Пехотинец", "crossbow": "Арбалетчик", "stalker": "Ассасин"}

var show_numbers: bool = true

var _seen: Dictionary = {}  # id бойца → прошлые значения и слова этого тика
var _lines: Array[String] = []
var _time: float = 0.0
var _window_peaks: Array[float] = [0.0, 0.0, 0.0]

@onready var _log: Label = %Log
@onready var _windows: Control = %Windows


func set_log_shown(shown: bool) -> void:
	_log.visible = shown


func set_windows_shown(shown: bool) -> void:
	_windows.visible = shown


## Значения поменяла панель, а не бой: начать сравнение заново.
func forget(actor: Node2D) -> void:
	_seen.erase(actor.get_instance_id())


## Раз в тик физики, когда все уже походили.
func tick(delta: float, player: Player2D, enemies: Array[Node2D]) -> void:
	_time += delta
	var alive_ids := {}
	var actors: Array[Node2D] = [player]
	actors.append_array(enemies)
	for actor in actors:
		alive_ids[actor.get_instance_id()] = true
		_check(actor)
	for id: int in _seen.keys():
		if not alive_ids.has(id):
			_seen.erase(id)
	_update_windows(player)


func _check(actor: Node2D) -> void:
	var id := actor.get_instance_id()
	var is_hero := actor is Player2D
	var hp := float(actor.get("hp"))
	var second := float(actor.get("focus" if is_hero else "posture"))
	if not _seen.has(id):
		_seen[id] = {"hp": hp, "second": second, "words": [] as Array[String], "drip": 0.0}
		var listener := _on_event.bind(id, HERO_WORDS if is_hero else ENEMY_WORDS)
		if not actor.has_meta(&"sandbox_watched"):
			actor.set_meta(&"sandbox_watched", true)
			actor.connect("combat_event", listener)
		return
	var was: Dictionary = _seen[id]
	var parts: Array[String] = []
	parts.append_array(was["words"])
	(was["words"] as Array).clear()
	var hp_loss := float(was["hp"]) - hp
	# Яд и Горение капают долями: собираем по 2 ОЗ, чтобы не сыпать цифрами каждый кадр.
	if hp_loss > 0.0 and hp_loss < 1.0:
		was["drip"] = float(was["drip"]) + hp_loss
		hp_loss = 0.0
		if float(was["drip"]) >= 2.0:
			hp_loss = float(was["drip"])
			was["drip"] = 0.0
	if hp_loss >= 1.0:
		parts.append("−%d ОЗ" % roundi(hp_loss))
		_pop_number(actor, roundi(hp_loss), COL_HERO_HP if is_hero else COL_ENEMY_HP, 0)
	var second_hit := float(was["second"]) - second if is_hero else second - float(was["second"])
	if second_hit >= 1.5 and not parts.is_empty():
		parts.append(("−%d ОК" if is_hero else "+%d Стойка") % roundi(second_hit))
		_pop_number(actor, roundi(second_hit), COL_FOCUS if is_hero else COL_POSTURE, 1)
	if hp <= 0.0 and float(was["hp"]) > 0.0:
		parts.append("погиб")
	was["hp"] = hp
	was["second"] = second
	if not parts.is_empty():
		_write("%s: %s" % [_name_of(actor), ", ".join(parts)])


func _on_event(event: StringName, _data: Dictionary, id: int, words: Dictionary) -> void:
	if words.has(event) and _seen.has(id):
		var said: Array = _seen[id]["words"]
		if not said.has(words[event]):
			said.append(words[event])


func _name_of(actor: Node2D) -> String:
	if actor is Player2D:
		return "Герой"
	if actor is EnemyKnight2D:
		return "Рыцарь"
	if actor is EnemyMob2D:
		return "Манекен" if actor.name.begins_with("Dummy") else str(MOB_NAMES.get((actor as EnemyMob2D).archetype, actor.name))
	return "Тень"


func _write(line: String) -> void:
	_lines.append("%.2f  %s" % [_time, line])
	if _lines.size() > LOG_LINES:
		_lines.pop_front()
	_log.text = "\n".join(_lines)


## Цифра всплывает за спиной бойца: перед ним противник со своей подписью.
func _pop_number(actor: Node2D, value: int, color: Color, row: int) -> void:
	if not show_numbers:
		return
	var label := Label.new()
	label.text = str(value)
	label.material = CanvasItemMaterial.new()
	(label.material as CanvasItemMaterial).light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	label.z_index = 8
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	label.size = Vector2(24.0, 12.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var behind := -1.0 if (actor.get("_facing") as Vector2).x >= 0.0 else 1.0
	label.position = actor.position + Vector2(20.0 * behind - 12.0, -30.0 + 11.0 * float(row))
	actor.get_parent().add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y - 12.0, NUMBER_TIME)
	tween.parallel().tween_property(label, "modulate:a", 0.0, NUMBER_TIME * 0.4).set_delay(NUMBER_TIME * 0.6)
	tween.tween_callback(label.queue_free)


## Порядок рядов в сцене: парирование, неуязвимость, контратака.
func _update_windows(player: Player2D) -> void:
	if not _windows.visible:
		return
	var left: Array[float] = [
		player._parry_window_timer, player._iframe_timer,
		maxf(player._counter_window_timer, player._block_counter_timer),
	]
	for i in left.size():
		_window_peaks[i] = maxf(_window_peaks[i], left[i]) if left[i] > 0.0 else 0.0
		var row := _windows.get_node("Rows").get_child(i)
		(row.get_node("Bar") as ProgressBar).value = left[i] / _window_peaks[i] if left[i] > 0.0 else 0.0
		(row.get_node("Time") as Label).text = "%.2f с" % left[i] if left[i] > 0.0 else ""
