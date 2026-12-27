class_name SandboxPanel2D
extends CanvasLayer
## Панель песочницы (F1), четыре вкладки. Только кнопки и выбранные настройки: сама ничего в бою не меняет,
## всё исполняет sandbox_2d.gd. Вид и расположение — в sandbox_panel.tscn.

signal spawn_requested(enemy_id: String)
signal clear_requested
signal restart_requested
signal drill_changed
signal speed_changed(scale: float)
signal close_requested
signal hero_hp_requested(part: float)
signal status_requested(on_hero: bool, status_id: String)  # "clear" — снять всё
signal shadow_requested(style_id: String)  # "" — стиль героя
signal zone_requested(zone_name: String)
signal view_changed

## Кого можно вызвать и какие удары он умеет повторять. Имя ключа = имя ряда в сцене.
## Новый враг: добавь строку сюда и ряд в сцену.
const ENEMIES := {
	"Footman": {
		"scene": preload("res://enemies/footman.tscn"),
		"attacks": {
			"Удар": EnemyMob2D.MobAttackKind.NORMAL,
			"Толчок щитом": EnemyMob2D.MobAttackKind.SHIELD_BASH,
			"Ответный крит": EnemyMob2D.MobAttackKind.RIPOSTE_CRIT,
		},
	},
	"Crossbow": {
		"scene": preload("res://enemies/crossbow.tscn"),
		"attacks": {
			"Выстрел": EnemyMob2D.MobAttackKind.NORMAL,
			"Быстрый выстрел": EnemyMob2D.MobAttackKind.QUICK_SHOT,
			"Пинок": EnemyMob2D.MobAttackKind.KICK,
		},
	},
	"Stalker": {
		"scene": preload("res://enemies/stalker.tscn"),
		"attacks": {"Удар": EnemyMob2D.MobAttackKind.NORMAL},
	},
	"AshKnight": {
		"scene": preload("res://enemies/ash_knight.tscn"),
		"attacks": {
			"Размашистый": EnemyKnight2D.AttackKind.WIDE_CLEAVE,
			"Двойной": EnemyKnight2D.AttackKind.DOUBLE_STEP_1,
			"Сверху": EnemyKnight2D.AttackKind.OVERHEAD_SLAM,
		},
	},
}
const SPEEDS: Array[float] = [1.0, 0.5, 0.25]

var is_open: bool = false
var drill_mode: EnemyBase2D.Drill = EnemyBase2D.Drill.NONE
var speed: float = 1.0

@onready var class_page: SandboxClassPage2D = %Pages/Class
@onready var show_numbers: Button = %ShowNumbers
@onready var show_log: Button = %ShowLog
@onready var show_windows: Button = %ShowWindows
@onready var immortal: Button = %Immortal
@onready var endless_focus: Button = %EndlessFocus
@onready var endless_core: Button = %EndlessCore
@onready var endless_dodge: Button = %EndlessDodge
@onready var endless_belt: Button = %EndlessBelt
@onready var _drill_buttons: Array[Node] = %DrillModes.get_children()  # Порядок = EnemyBase2D.Drill
@onready var _speed_buttons: Array[Node] = %Speeds.get_children()  # Порядок = SPEEDS


func _ready() -> void:
	visible = false
	for id: String in ENEMIES:
		var row := %Enemies.get_node(id)
		(row.get_node("Spawn") as Button).pressed.connect(spawn_requested.emit.bind(id))
		var attacks := row.get_node("Attack") as OptionButton
		for attack_name: String in ENEMIES[id]["attacks"]:
			attacks.add_item(attack_name, int(ENEMIES[id]["attacks"][attack_name]))
		attacks.disabled = attacks.item_count < 2
		# Выбрал удар — значит, хочет его увидеть.
		attacks.item_selected.connect(func(_index: int) -> void: set_drill_mode(EnemyBase2D.Drill.ATTACK))
	for i in _drill_buttons.size():
		(_drill_buttons[i] as Button).pressed.connect(func() -> void: set_drill_mode(i as EnemyBase2D.Drill))
	for i in _speed_buttons.size():
		(_speed_buttons[i] as Button).pressed.connect(func() -> void: set_speed(SPEEDS[i]))
	for i in %Tabs.get_child_count():
		(%Tabs.get_child(i) as Button).pressed.connect(open_tab.bind(i))
	for part: Array in [["Full", 1.0], ["Half", 0.5], ["Low", 0.1]]:
		(%Hp.get_node(str(part[0])) as Button).pressed.connect(hero_hp_requested.emit.bind(part[1]))
	# Имя кнопки статуса = его id, имя кнопки площадки = маркер в Markers/Zones уровня.
	for button: Button in %HeroStatuses.get_children():
		button.pressed.connect(status_requested.emit.bind(true, str(button.name)))
	for button: Button in %EnemyStatuses.get_children():
		button.pressed.connect(status_requested.emit.bind(false, str(button.name)))
	for button: Button in %Zones.get_children():
		button.pressed.connect(zone_requested.emit.bind(str(button.name)))
	var styles := %ShadowStyle as OptionButton
	styles.add_item("Стиль как у героя")
	for style_id: String in DefenseProfiles2D.ORDER:
		styles.add_item(str(DefenseProfiles2D.get_profile(style_id)["name"]))
	(%ShadowStart as Button).pressed.connect(func() -> void:
		shadow_requested.emit("" if styles.selected == 0 else str(DefenseProfiles2D.ORDER[styles.selected - 1]))
	)
	for button: Button in [show_numbers, show_log, show_windows]:
		button.pressed.connect(view_changed.emit)
	(%Clear as Button).pressed.connect(clear_requested.emit)
	(%Restart as Button).pressed.connect(restart_requested.emit)
	(%Close as Button).pressed.connect(close_requested.emit)


func set_open(open: bool) -> void:
	is_open = open
	visible = open


## Порядок вкладок = порядок страниц в сцене.
func open_tab(index: int) -> void:
	(%Tabs.get_child(index) as Button).button_pressed = true
	for i in %Pages.get_child_count():
		(%Pages.get_child(i) as Control).visible = i == index


func set_drill_mode(mode: EnemyBase2D.Drill) -> void:
	drill_mode = mode
	(_drill_buttons[mode] as Button).button_pressed = true
	drill_changed.emit()


func set_speed(value: float) -> void:
	speed = value
	(_speed_buttons[SPEEDS.find(value)] as Button).button_pressed = true
	speed_changed.emit(value)


func next_speed() -> void:
	set_speed(SPEEDS[(SPEEDS.find(speed) + 1) % SPEEDS.size()])


## Удар, выбранный в ряду этого врага.
func selected_attack(enemy_id: String) -> int:
	return (%Enemies.get_node(enemy_id).get_node("Attack") as OptionButton).get_selected_id()
