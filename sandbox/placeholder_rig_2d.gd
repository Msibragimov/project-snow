class_name PlaceholderRig2D
extends SpriteRig2D
## Графика-заглушка для сцены механик: фигура вместо спрайта.
## Шкала удара одна — зона на земле: заливка дошла до края = удар. Контур побелел = пора
## парировать. Жёлтая зона — блок держит, красная — пробивает блок. Над фигурой только слово.
## Принимает те же вызовы, что и SpriteRig2D, поэтому ставится на его место без правок
## в герое и врагах. На бой не влияет: только показывает то, что механика уже решила.

const COL_BODY_HERO := Color(0.42, 0.66, 0.92)
const COL_BODY_ALLY := Color(0.76, 0.92, 1.0)
const COL_BODY_ENEMY := Color(0.62, 0.44, 0.44)
# Удар врага: жёлтый — можно блокировать, красный — пробивает блок.
const COL_WINDUP := Color(1.0, 0.80, 0.24)
const COL_STRIKE := Color(1.0, 0.56, 0.14)
const COL_PERILOUS := Color(1.0, 0.18, 0.22)
# Удар героя — холодный, чтобы не путать со своей угрозой.
const COL_HERO_WINDUP := Color(0.62, 0.80, 1.0)
const COL_HERO_STRIKE := Color(0.92, 0.97, 1.0)
const COL_RECOVERY := Color(0.50, 0.50, 0.56)
const COL_BLOCK := Color(0.30, 0.90, 0.96)
const COL_DODGE := Color(0.50, 0.94, 0.52)
const COL_STAGGER := Color(0.80, 0.50, 0.94)
const COL_DEATH := Color(0.28, 0.28, 0.32)
const COL_CALM_TEXT := Color(0.72, 0.74, 0.80)

const SHOUT_SEC := 0.6
const SHOUT_SHIFT := 16.0
const SHOT_LENGTH := 170.0
const SHOT_HALF_WIDTH := 6.0

## Начало имени позы → подпись над фигурой. Что надо заметить в бою — большими буквами.
const POSE_LABELS := {
	"windup": "ЗАМАХ",
	"attack": "УДАР",
	"recovery": "возврат",
	"block": "БЛОК",
	"dodge": "ПЕРЕКАТ",
	"stagger": "шатается",
	"kneel": "СЛОМЛЕН",
	"death": "мёртв",
	"meditate": "отдых",
	"use_item": "предмет",
	"oath": "клятва",
	"walk": "шаг",
	"run": "бег",
	"idle": "",
}

## Уточнение после имени позы ("windup_slam") → подпись.
const POSE_EXTRAS := {"aim": "", "cleave": "", "slam": "сверху"}

var body_radius: float = 7.0
var body_height: float = 30.0
var is_ally_body: bool = false

var _pose: String = "idle"
var _progress: float = -1.0
var _flash: float = 0.0
var _strike: Dictionary = {}  # Удар врага: EnemyBase2D.get_attack_view(). Пусто — не бьёт.
var _is_evading: bool = false
var _shout: String = ""  # Короткое слово о парировании или уклонении, на время заменяет подпись действия.
var _shout_color: Color = Color.WHITE
var _shout_left: float = 0.0
var _shout_shift: float = 0.0
var _is_parried: bool = false  # Этот удар врага уже отбит: зона больше не грозит.
var _is_dodged: bool = false  # От этого удара герой идеально уклонился: зона бледнеет.
var _is_exposed: bool = false  # Враг открыт для контратаки: белая обводка фигуры.
var _reward_label: Label  # «+1 рывок» под героем.
var _label: Label
var _ground: Node2D
var _figure: Node2D


func _enter_tree() -> void:
	var actor := get_parent()
	if actor.has_signal("combat_event") and not actor.is_connected("combat_event", _on_combat_event):
		actor.connect("combat_event", _on_combat_event)


func _on_combat_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"perfect_parry":  # Герой отбил удар врага.
			_shout_out("ПАРРИ!", Color.WHITE)
			_spawn_parry_wave(data["toward"])
			_mark_attacker(data["toward"])
		&"perfect_dodge":  # Герой идеально уклонился.
			_shout_out("УКЛОНИЛСЯ!", COL_DODGE.lerp(Color.WHITE, 0.35))
			_reward_label.visible = int(data["refunded"]) > 0
			_spawn_dodge_ghost(data["from"])
			_mark_missed(data["attacker"], data["from"])
		&"hit_deflected":  # Враг отбил удар героя. Волну пускает сам враг.
			_shout_out("ОТБИТО!", COL_STRIKE)
		&"deflected", &"guard_riposte", &"counter_windup":  # Отбили Тень, моб, Рыцарь.
			_spawn_parry_wave(_facing)


func _shout_out(text: String, color: Color) -> void:
	_shout = text
	_shout_color = color
	_shout_left = SHOUT_SEC
	_shout_shift = 0.0


func _spawn_parry_wave(toward: Vector2) -> void:
	var wave := ParryWave2D.new()
	wave.toward = toward if toward.length_squared() > 0.0001 else _facing
	wave.z_index = -1
	add_child(PixelGroup2D.wrap(wave, true))


func _spawn_dodge_ghost(from: Vector2) -> void:
	var ghost := DodgeGhost2D.new()
	ghost.hero = get_parent() as Node2D
	ghost.body_radius = body_radius
	ghost.body_height = body_height
	ghost.color = COL_DODGE
	var group := PixelGroup2D.wrap(ghost, true)
	group.top_level = true  # Стоит на месте, хотя висит на герое.
	add_child(group)
	group.global_position = from
	group.reset_physics_interpolation()


func _mark_missed(enemy: EnemyBase2D, from: Vector2) -> void:
	var their_rig := enemy.rig as PlaceholderRig2D if enemy != null else null
	if their_rig != null:
		their_rig._is_dodged = true
		their_rig._shout_out("ПРОМАХ", COL_CALM_TEXT)
		_part_shouts(their_rig, from)


## Кто бил: событие героя даёт только направление, поэтому ищем врага в этой точке.
func _mark_attacker(toward: Vector2) -> void:
	var spot := (get_parent() as Node2D).global_position + toward
	for enemy in get_tree().get_nodes_in_group("enemy"):
		var their_rig := enemy.get("rig") as PlaceholderRig2D
		if their_rig != null and (enemy as Node2D).global_position.is_equal_approx(spot) and their_rig._is_striking():
			their_rig._is_parried = true
			their_rig._shout_out("ОТБИТ", COL_STAGGER)
			_part_shouts(their_rig, global_position)


## Вплотную слова героя и врага налезают друг на друга: разводим их в стороны.
func _part_shouts(their_rig: PlaceholderRig2D, from: Vector2) -> void:
	var side := 1.0 if their_rig.global_position.x >= from.x else -1.0
	their_rig._shout_shift = side * SHOUT_SHIFT
	if absf(their_rig.global_position.x - global_position.x) < 60.0:
		_shout_shift = -side * SHOUT_SHIFT


func setup(asset_name: String, is_enemy: bool = false, _weapon: String = "", _offhand: String = "") -> void:
	body_asset = asset_name
	is_enemy_body = is_enemy
	names_actions = true
	bars_height = body_height + 26.0  # Полоски врага — выше подписи.
	if _label != null:
		return
	material = CanvasItemMaterial.new()
	(material as CanvasItemMaterial).light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	# Зона удара лежит на земле, под фигурами.
	_ground = Node2D.new()
	_ground.z_index = -2
	_ground.draw.connect(_draw_ground)
	add_child(PixelGroup2D.wrap(_ground, true))
	_figure = Node2D.new()
	_figure.draw.connect(_draw_figure)
	add_child(PixelGroup2D.wrap(_figure, true))
	_label = Label.new()
	_label.use_parent_material = true
	_label.z_index = 7
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 3)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.size = Vector2(80.0, 12.0)
	_reward_label = _label.duplicate() as Label
	_reward_label.text = "+1 рывок"
	_reward_label.modulate = COL_DODGE.lerp(Color.WHITE, 0.35)
	_reward_label.position = Vector2(-40.0, 5.0)
	_reward_label.visible = false
	add_child(_reward_label)
	_label.position = Vector2(-40.0, -body_height - 18.0)
	add_child(_label)


## У заглушки есть любая поза: новую механику видно сразу, до появления кадров.
func has_pose(_anim_base: String, _dir: Vector2 = Vector2.ZERO) -> bool:
	return true


func has_baked_weapon() -> bool:
	return false


func equip_weapon(weapon_tag: String, offhand_tag: String = "") -> void:
	_weapon_tag = weapon_tag
	_offhand_tag = offhand_tag


func set_class_tint(col: Color) -> void:
	class_tint = col
	if _figure != null:
		_figure.queue_redraw()


func set_pose(anim_base: String, facing: Vector2, normalized_progress: float = -1.0, _weapon_angle: float = 0.0, delta: float = 0.0) -> void:
	_pose = anim_base
	_progress = normalized_progress
	_read_actor()
	if facing.length_squared() > 0.0001:
		_facing = facing
	_flash = maxf(0.0, _flash - delta)
	_shout_left = maxf(0.0, _shout_left - delta)
	if _is_winding_up() or not _is_striking():
		_is_parried = false
		_is_dodged = false
	if _reward_label != null and _shout_left <= 0.0:
		_reward_label.visible = false
	var is_shouting := _shout_left > 0.0 and not _is_winding_up() and not _is_evading
	if _label != null:
		_label.position.x = -40.0 + (_shout_shift if is_shouting else 0.0)
	if _label != null and is_shouting:
		_label.text = _shout
		_label.modulate = _shout_color
	elif _label != null:
		_label.text = _action_label()
		_label.modulate = COL_CALM_TEXT if _is_calm() else _action_color().lerp(Color.WHITE, 0.25)
	if _ground != null:
		_figure.queue_redraw()
		_ground.queue_redraw()


func play_slash(_tag: String, _aim: Vector2, _tint: Color = Color.WHITE) -> void:
	pass  # Вместо следа удара рисуется настоящая зона попадания.


## Уклонение показывают силуэт и след, лишнее кольцо не нужно.
func spawn_perfect_dodge_vfx() -> void:
	pass


func trigger_hit_flash(duration: float = 0.11) -> void:
	_flash = maxf(_flash, duration)


func set_paperdoll_layer(_slot: String, _asset: String, _z: int = 0) -> void:
	pass


## Красный знак игры здесь лишний: об этом говорят цвет зоны и подпись.
func spawn_perilous_warning(_duration: float = 0.48) -> void:
	pass


## Поза не всегда говорит правду (толчок щитом стоит в позе блока), поэтому удар
## и уворот врага спрашиваем у него самого.
func _read_actor() -> void:
	var enemy := get_parent() as EnemyBase2D
	if enemy == null:
		return
	_strike = enemy.get_attack_view()
	_is_evading = enemy._state == EnemyBase2D.AIState.EVADE
	_is_exposed = enemy.is_exposed()


func _is_winding_up() -> bool:
	return _pose.begins_with("windup") if _strike.is_empty() else not bool(_strike["active"])


func _is_striking() -> bool:
	return _pose.begins_with("attack") if _strike.is_empty() else bool(_strike["active"])


func _is_blocking() -> bool:
	return _pose == "block" and _strike.is_empty()


## Герой держит кнопку удара: зона уже видна, но заливка пойдёт только с замахом.
func _is_hero_charging() -> bool:
	var hero := get_parent() as Player2D
	return hero != null and hero._state == Player2D.State.CHARGING_HEAVY


func _is_calm() -> bool:
	return _strike.is_empty() and not _is_evading and _pose in ["idle", "walk", "run", "recovery", "meditate"]


func _action_label() -> String:
	if _is_evading:
		return "УВОРОТ"
	if _is_hero_charging():
		return "ЗАРЯД"
	if not _strike.is_empty() and not bool(_strike["active"]):
		if bool(_strike["perilous"]):
			return "ПРОБОЙ"
		if bool(_strike["ranged"]):
			return "ЦЕЛИТСЯ"
		if int(_strike["hits_left"]) > 1:
			return "ЗАМАХ ×%d" % int(_strike["hits_left"])
	if _is_striking() and not _strike.is_empty():
		return "УДАР"
	for key: String in POSE_LABELS:
		if _pose.begins_with(key):
			var extra := _pose.trim_prefix(key).trim_prefix("_")
			if extra.length() == 2 and extra.begins_with("c"):
				extra = extra.substr(1)  # Номер удара серии: "attack_c3" → «УДАР 3».
			extra = str(POSE_EXTRAS.get(extra, extra))
			return str(POSE_LABELS[key]) + ((" " + extra) if extra != "" else "")
	return _pose


func _action_color() -> Color:
	if _is_evading:
		return COL_DODGE
	if _is_winding_up() or _is_striking():
		return _strike_color()
	if _pose.begins_with("recovery"):
		return COL_RECOVERY
	match _pose:
		"block":
			return COL_BLOCK
		"dodge":
			return COL_DODGE
		"stagger", "kneel":
			return COL_STAGGER
		"death":
			return COL_DEATH
	if is_enemy_body:
		return COL_BODY_ENEMY
	if is_ally_body:
		return COL_BODY_ALLY
	if class_tint != Color.WHITE:
		return Color(
			clampf(COL_BODY_HERO.r * class_tint.r, 0.04, 1.0),
			clampf(COL_BODY_HERO.g * class_tint.g, 0.06, 1.0),
			clampf(COL_BODY_HERO.b * class_tint.b, 0.12, 1.0)
		)
	return COL_BODY_HERO


func _strike_color() -> Color:
	if not is_enemy_body:
		return COL_HERO_STRIKE if _is_striking() else COL_HERO_WINDUP
	if bool(_strike.get("perilous", false)):
		return COL_PERILOUS
	return COL_STRIKE if _is_striking() else COL_WINDUP


func _draw_figure() -> void:
	var col := Color.WHITE if _flash > 0.0 else _action_color()
	var h := body_height
	if _pose == "death":
		h = lerpf(body_height, 6.0, clampf(_progress, 0.0, 1.0))
	elif _pose == "dodge" or _is_evading:
		h *= 0.6
	elif _pose == "kneel" or _pose == "meditate":
		h *= 0.7
	var dir := IsoMath.iso_dir_normalized(_facing)
	var in_front := dir.y >= 0.0
	if not in_front:
		_draw_weapon(dir, h)
	# Столбик: низ, стенка, крышка.
	var r := body_radius
	if _is_exposed:  # Белое — «жми сейчас», как и контур зоны.
		_figure.draw_colored_polygon(_ellipse(Vector2.ZERO, r + 2.0), Color.WHITE)
		_figure.draw_rect(Rect2(-r - 2.0, -h, r * 2.0 + 4.0, h), Color.WHITE)
		_figure.draw_colored_polygon(_ellipse(Vector2(0.0, -h), r + 2.0), Color.WHITE)
	_figure.draw_colored_polygon(_ellipse(Vector2.ZERO, r), col.darkened(0.45))
	_figure.draw_rect(Rect2(-r, -h, r * 2.0, h), col.darkened(0.22))
	_figure.draw_colored_polygon(_ellipse(Vector2(0.0, -h), r), col)
	if in_front:
		_draw_weapon(dir, h)


## Силуэт действия: занесённое оружие, выпад, щит. Читается и без цвета.
func _draw_weapon(dir: Vector2, h: float) -> void:
	if _pose == "death":
		return
	var chest := Vector2(0.0, -h * 0.6)
	if _is_blocking():
		var center := chest + dir * (body_radius + 4.0)
		var side := IsoMath.iso_side(dir) * (body_radius + 2.0)
		var up := Vector2(0.0, -h * 0.32)
		var plate := PackedVector2Array([center - side - up, center + side - up, center + side + up, center - side + up])
		_figure.draw_colored_polygon(plate, Color(COL_BLOCK, 0.85))
		plate.append(plate[0])
		_figure.draw_polyline(plate, Color.WHITE, 1.0)
	elif _is_winding_up():
		var hand := chest - dir * body_radius
		_figure.draw_line(hand, hand - dir * 7.0 + Vector2(0.0, -h * 0.65), Color.WHITE, 3.0)
	elif _is_striking():
		_figure.draw_line(chest + dir * body_radius, chest + dir * (body_radius + 20.0), Color.WHITE, 3.0)
	else:
		var tip := chest + dir * (body_radius + 7.0)
		var side := dir.orthogonal() * 3.0
		_figure.draw_line(chest, tip, Color.WHITE, 2.0)
		_figure.draw_colored_polygon(PackedVector2Array([tip + dir * 4.0, tip + side, tip - side]), Color.WHITE)


# ------------------------------------------------------------------ зона удара на земле

func _draw_ground() -> void:
	var striking := _is_striking()
	if _is_parried or (not striking and not _is_winding_up()):
		return
	var done := 1.0
	if _is_hero_charging():
		done = 0.0
	elif not striking:
		done = clampf(float(_strike["progress"]) if is_enemy_body and not _strike.is_empty() else _progress, 0.0, 1.0)
	var zone := _hit_zone(1.0)
	if zone.size() < 3:
		return
	var col := _strike_color()
	var is_threat := is_enemy_body
	if _is_dodged:  # Удар уже мимо: только бледный след.
		_ground.draw_colored_polygon(zone, Color(col, 0.16))
		return
	_ground.draw_colored_polygon(zone, Color(col, 0.14 if is_threat else 0.06))
	if striking:
		_ground.draw_colored_polygon(zone, Color(col, 0.62 if is_threat else 0.30))
	elif done > 0.04:
		_ground.draw_colored_polygon(_hit_zone(done), Color(col, 0.42 if is_threat else 0.16))
	# Белый контур: нажатый сейчас блок станет парированием, а Рывок — идеальным уклонением.
	var parry_now := is_threat and (striking or float(_strike.get("time_left", 1.0)) <= DefenseProfiles2D.PARRY_WINDOW_SEC)
	zone.append(zone[0])
	_ground.draw_polyline(zone, Color.WHITE if parry_now else Color(col, 0.9 if is_threat else 0.5), 2.0 if parry_now else 1.0)


## Граница зоны, в которой удар засчитается. part — заполненная доля: 1 = вся зона.
func _hit_zone(part: float) -> PackedVector2Array:
	var hero := get_parent() as Player2D
	if hero != null:
		var pts := _hero_zone(hero)
		for i in pts.size():
			pts[i] *= part
		return pts
	if _strike.is_empty():
		return PackedVector2Array()
	return _shot_lane(part) if bool(_strike["ranged"]) else _swing_zone(part)


## Полоса, по которой полетит снаряд.
func _shot_lane(part: float) -> PackedVector2Array:
	var along := IsoMath.screen_dir_to_iso_velocity(_facing, SHOT_LENGTH * part)
	var side := IsoMath.screen_dir_to_iso_velocity(IsoMath.iso_side(_facing), SHOT_HALF_WIDTH)
	return PackedVector2Array([side, along + side, along - side, -side])


## Полукруг перед врагом, протянутый на его рывок вперёд: та же проверка, что
## в _process_attack_active врага. Не нарисовано одно: вплотную (ближе 16) бьёт и назад.
func _swing_zone(part: float) -> PackedVector2Array:
	var reach := float(_strike["reach"]) * part
	var lunge: Vector2 = (_strike["lunge"] as Vector2) * part
	var forward := Vector2(_facing.x, _facing.y * 2.0).angle()
	var half := acos(-0.05)
	var pts := PackedVector2Array([_on_ground(forward - half, reach)])
	for i in 25:
		pts.append(lunge + _on_ground(forward - half + 2.0 * half * float(i) / 24.0, reach))
	pts.append(_on_ground(forward + half, reach))
	return pts


func _on_ground(angle: float, distance: float) -> Vector2:
	return Vector2(cos(angle), sin(angle) * 0.5) * distance


func _hero_zone(p: Player2D) -> PackedVector2Array:
	if p.current_weapon == null:
		return PackedVector2Array()
	if _is_hero_charging():
		var heavy := p.current_weapon.heavy_attack
		return _trace_zone(func(offset: Vector2) -> bool:
			return CombatTypes.zone_contains(heavy, _facing, offset, p.current_weapon.reach_px + 8.0))
	if p._current_attack == null or p._projectile_attack:
		return PackedVector2Array()
	var reach := p.current_weapon.reach_px + (8.0 if p._current_attack.is_heavy else 0.0)
	if p._is_skill_attack:
		reach = p._current_skill_reach
	elif p._is_counter_attack:
		reach = p.current_weapon.counter_reach_px
	if p._current_attack_360:
		return _ellipse(Vector2.ZERO, reach)
	return _trace_zone(func(offset: Vector2) -> bool:
		return CombatTypes.zone_contains(p._current_attack, _facing, offset, reach))


## Идёт лучами от центра и берёт самую дальнюю точку, где проверка ещё проходит.
func _trace_zone(contains: Callable) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 48:
		var ray := _on_ground(TAU * float(i) / 48.0, 1.0)
		var far := 1.0
		for d in range(2, 160, 2):
			if bool(contains.call(ray * float(d))):
				far = float(d)
		pts.append(ray * far)
	return pts


func _ellipse(center: Vector2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 24:
		pts.append(center + _on_ground(TAU * float(i) / 24.0, radius))
	return pts
