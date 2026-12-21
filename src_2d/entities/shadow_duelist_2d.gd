class_name ShadowDuelist2D
extends EnemyBase2D

## Тень — дуэлянт астрала. Не лечится.
##
## 1) СТИЛЬ КЛАССА игрока (Рыцарь/Берсерк/Тень/Самурай/Маги): набор защиты и атак
##    берётся из его защитного стиля и смешивается с его привычками (как часто он
##    парирует, блокирует, уворачивается, кидает Реликвию).
## 2) СЛАБОСТИ ИГРОКА ТЕНЬ НЕ КОПИРУЕТ, А БЬЁТ В НИХ: она запоминает, какие её приёмы
##    проходят по игроку, и использует их чаще (между дуэлями тоже). Плюс наказывает
##    шаблоны: спам ЛКМ, любимая сторона переката, лечение на низком HP, глухой блок.
## 3) ЧИТАЕМОСТЬ: у каждого приёма фиксированный замах и свой цвет «телеграфа» на земле;
##    заливка доходит до края ровно в момент удара, перед ударом — блик.
##    Белый — лёгкая серия (точки над головой = сколько ударов), оранжевый — тяжёлый,
##    фиолетовый мигающий — задержанный удар, красный — пробой блока / крит,
##    голубой — выпад, огненный луч — огненный шар.

signal shadow_defeated
signal shadow_taunt(text: String)
signal projectile_requested(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float, tint: Color)

enum Move { LIGHT, HEAVY, DELAYED, GUARD_BREAK, LUNGE, CATCH, RIPOSTE, FIREBALL }

const MAX_HP: float = 150.0
const MAX_POSTURE: float = 110.0
const TAUNT_COOLDOWN: float = 7.0
const MOVE_NAMES := ["light", "heavy", "delayed", "guard_break", "lunge", "catch", "riposte", "fireball"]
const DELAY_HOLD: float = 0.40

# Фиксированные тайминги — чтобы их можно было выучить.
const MOVE_DATA := {
	Move.LIGHT: {"windup": 0.42, "active": 0.16, "recovery": 0.42, "dmg": 12.0, "pos": 20.0, "reach": 42.0, "lunge": 62.0, "col": Color(0.92, 0.94, 1.0)},
	Move.HEAVY: {"windup": 0.78, "active": 0.20, "recovery": 0.62, "dmg": 24.0, "pos": 34.0, "reach": 48.0, "lunge": 80.0, "col": Color(1.0, 0.58, 0.20)},
	Move.DELAYED: {"windup": 0.46, "active": 0.18, "recovery": 0.50, "dmg": 16.0, "pos": 26.0, "reach": 44.0, "lunge": 70.0, "col": Color(0.78, 0.46, 1.0)},
	Move.GUARD_BREAK: {"windup": 0.72, "active": 0.20, "recovery": 0.62, "dmg": 14.0, "pos": 30.0, "reach": 46.0, "lunge": 90.0, "col": Color(1.0, 0.24, 0.30)},
	Move.LUNGE: {"windup": 0.46, "active": 0.18, "recovery": 0.50, "dmg": 15.0, "pos": 22.0, "reach": 46.0, "lunge": 200.0, "col": Color(0.40, 0.84, 1.0)},
	Move.CATCH: {"windup": 0.32, "active": 0.16, "recovery": 0.46, "dmg": 14.0, "pos": 22.0, "reach": 50.0, "lunge": 170.0, "col": Color(0.40, 0.84, 1.0)},
	Move.RIPOSTE: {"windup": 0.48, "active": 0.18, "recovery": 0.55, "dmg": 30.0, "pos": 30.0, "reach": 50.0, "lunge": 110.0, "col": Color(1.0, 0.24, 0.30)},
	Move.FIREBALL: {"windup": 0.62, "active": 0.10, "recovery": 0.45, "dmg": 16.0, "pos": 18.0, "reach": 170.0, "lunge": 0.0, "col": Color(1.0, 0.50, 0.16)},
}
const CHAIN_GAP_WINDUP: float = 0.30

var profile: Dictionary = {}
var memory: ShadowMemory2D = null

var _kit: Dictionary = {}
var _move: int = Move.LIGHT
var _chain_left: int = 0
var _is_chain_followup: bool = false
var _hold_left: float = 0.0
var _hit_streak: int = 0
var _hit_streak_timer: float = 0.0
var _taunt_cd: Dictionary = {}
var _player_was_rolling: bool = false
var _catch_cd: float = 0.0
var _heal_punish_cd: float = 0.0
var _evade_dir: Vector2 = Vector2.ZERO
var _active_time: float = 0.18
var _windup_total: float = 0.4
var _windup_elapsed: float = 0.0
var _telegraph: TelegraphFx


# ------------------------------------------------------------------ телеграф

class TelegraphFx:
	extends Node2D
	var active: bool = false
	var dir: Vector2 = Vector2.RIGHT
	var reach: float = 40.0
	var prog: float = 0.0
	var col: Color = Color.WHITE
	var half_angle: float = 0.85
	var pips: int = 0
	var hold: bool = false
	var flash: float = 0.0
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		flash = maxf(0.0, flash - delta * 5.0)
		queue_redraw()

	func _sector(r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		pts.append(Vector2.ZERO)
		var base := atan2(dir.y * 2.0, dir.x)
		var n := 12
		for i in range(n + 1):
			var a := base - half_angle + 2.0 * half_angle * float(i) / float(n)
			pts.append(Vector2(cos(a), sin(a) * 0.5) * r)
		return pts

	func _draw() -> void:
		# Точки серии над головой: сколько ударов осталось.
		for i in range(pips):
			var x := -float(pips - 1) * 3.0 + float(i) * 6.0
			draw_rect(Rect2(x - 1.5, -46.0, 3.0, 3.0), Color(1.0, 1.0, 1.0, 0.95))
		if not active and flash <= 0.0:
			return
		var c := col
		if hold:
			c.a = 0.5 + 0.5 * sin(_t * 22.0)
		draw_colored_polygon(_sector(reach), Color(c.r, c.g, c.b, 0.14))
		var outline := _sector(reach)
		outline.remove_at(0)
		draw_polyline(outline, Color(c.r, c.g, c.b, 0.55), 1.0)
		if prog > 0.02:
			draw_colored_polygon(_sector(reach * clampf(prog, 0.0, 1.0)), Color(c.r, c.g, c.b, 0.38 * c.a + 0.1))
		# Блик перед ударом — «сейчас».
		if prog > 0.84 and active:
			var g := Vector2(dir.x, dir.y) * 6.0 + Vector2(0.0, -30.0)
			draw_line(g + Vector2(-4, 0), g + Vector2(4, 0), Color(1, 1, 1, 0.95), 1.0)
			draw_line(g + Vector2(0, -4), g + Vector2(0, 4), Color(1, 1, 1, 0.95), 1.0)
		if flash > 0.0:
			draw_colored_polygon(_sector(reach), Color(c.r, c.g, c.b, 0.45 * flash))


# ------------------------------------------------------------------ настройка

func _init() -> void:
	max_hp = MAX_HP
	max_posture = MAX_POSTURE
	gold_reward = 0


func _ready() -> void:
	_rng.randomize()
	_ensure_base_nodes(7.0)
	rig = SpriteRig2D.new()
	rig.name = "ShadowRig"
	rig.setup("hero_warrior", true, "north_sword")
	# «Негатив» героя: тёмно-фиолетовый силуэт.
	rig.modulate = Color(0.46, 0.34, 0.78, 0.92)
	add_child(rig)
	_telegraph = TelegraphFx.new()
	_telegraph.z_index = -1
	add_child(_telegraph)
	var glow := PointLight2D.new()
	glow.texture = AssetCache2D.get_texture("res://assets/sprites_2d/light_radial_dither.png")
	glow.texture_scale = 1.1
	glow.color = Color(0.62, 0.42, 1.0)
	glow.energy = 0.9
	glow.position = Vector2(0.0, -14.0)
	add_child(glow)
	add_to_group("enemy")
	add_to_group("shadow")
	_kit = build_kit(profile)
	spawn_pos = global_position
	_reset_common_state(spawn_pos, Vector2(-1.0, 0.5).normalized())
	is_alerted = true
	_state = AIState.IDLE_PATROL
	_state_timer = 1.1
	_attack_cooldown = 0.4


## Набор Тени: стиль класса игрока + его привычки (50/50).
static func build_kit(p: Dictionary) -> Dictionary:
	var style := str(p.get("style", DefenseProfiles2D.DEFAULT_STYLE))
	var dp := DefenseProfiles2D.get_profile(style)
	var soul := str(dp.get("soul", "warrior"))
	var weight := str(dp.get("weight", ""))
	var k := {
		"style": style, "style_name": str(dp.get("name", style)), "soul": soul,
		"parry": 0.20, "block": 0.25, "evade": 0.20, "evade_cd": 1.4,
		"chain_max": 2, "speed": 76.0, "ranged": false, "keep_dist": 0.0,
		"w": {Move.LIGHT: 1.0, Move.HEAVY: 0.5, Move.DELAYED: 0.25, Move.LUNGE: 0.35, Move.FIREBALL: 0.0},
	}
	if weight.begins_with("тяжёлый"):
		# Рыцарь/Берсерк: крепкий блок и парирование, один перекат, тяжёлые удары.
		k["parry"] = 0.28; k["block"] = 0.42; k["evade"] = 0.10; k["evade_cd"] = 2.2
		k["chain_max"] = 2; k["speed"] = 68.0
		k["w"] = {Move.LIGHT: 0.9, Move.HEAVY: 0.9, Move.DELAYED: 0.25, Move.LUNGE: 0.25, Move.FIREBALL: 0.0}
	elif style == "shadow":
		# Убийца-Тень: живёт уворотами (3 заряда), блок и парирование слабые, быстрые серии.
		k["parry"] = 0.06; k["block"] = 0.05; k["evade"] = 0.45; k["evade_cd"] = 0.7
		k["chain_max"] = 3; k["speed"] = 88.0
		k["w"] = {Move.LIGHT: 1.2, Move.HEAVY: 0.2, Move.DELAYED: 0.35, Move.LUNGE: 0.7, Move.FIREBALL: 0.0}
	elif soul == "assassin":
		# Самурай: середина — и парирует, и уворачивается, задержанные удары.
		k["parry"] = 0.24; k["block"] = 0.16; k["evade"] = 0.26; k["evade_cd"] = 1.1
		k["chain_max"] = 3; k["speed"] = 80.0
		k["w"] = {Move.LIGHT: 1.0, Move.HEAVY: 0.45, Move.DELAYED: 0.55, Move.LUNGE: 0.45, Move.FIREBALL: 0.0}
	elif soul == "mage":
		# Маг: держит дистанцию и кидает огненные шары, в ближнем бою короткие серии.
		k["parry"] = 0.08; k["block"] = 0.15; k["evade"] = 0.32; k["evade_cd"] = 1.1
		k["chain_max"] = 2; k["speed"] = 74.0; k["ranged"] = true; k["keep_dist"] = 95.0
		k["w"] = {Move.LIGHT: 0.8, Move.HEAVY: 0.3, Move.DELAYED: 0.2, Move.LUNGE: 0.2, Move.FIREBALL: 1.2}
	# Привычки игрока: сильные стороны копируем (частота защиты).
	k["parry"] = clampf(0.5 * float(k["parry"]) + 0.5 * float(p.get("parry_rate", k["parry"])), 0.04, 0.45)
	k["block"] = clampf(0.5 * float(k["block"]) + 0.5 * float(p.get("block_rate", k["block"])), 0.04, 0.50)
	k["evade"] = clampf(0.5 * float(k["evade"]) + 0.5 * float(p.get("dodge_rate", k["evade"])), 0.05, 0.50)
	if bool(p.get("ranged", false)):
		k["ranged"] = true
		var w: Dictionary = k["w"]
		w[Move.FIREBALL] = maxf(float(w[Move.FIREBALL]), 0.5)
	return k


func _p(key: String, def: Variant = 0.0) -> Variant:
	return profile.get(key, def)


# ------------------------------------------------------------------ основной цикл

func _physics_process(delta: float) -> void:
	if _state == AIState.DEAD:
		velocity = Vector2.ZERO
		rig.set_pose("death", _facing, 1.0, 0.0, delta)
		_telegraph.active = false
		_telegraph.pips = 0
		return

	_tick_common_timers(delta)
	_catch_cd = maxf(0.0, _catch_cd - delta)
	_heal_punish_cd = maxf(0.0, _heal_punish_cd - delta)
	for k in _taunt_cd.keys():
		_taunt_cd[k] = maxf(0.0, float(_taunt_cd[k]) - delta)
	if _hit_streak_timer > 0.0:
		_hit_streak_timer -= delta
		if _hit_streak_timer <= 0.0:
			_hit_streak = 0

	if _state != AIState.WINDUP:
		_telegraph.active = false
		_telegraph.hold = false
	if _state != AIState.WINDUP and _state != AIState.ATTACK_ACTIVE:
		_telegraph.pips = 0

	if not _process_disabled_states(delta):
		_watch_player()
		match _state:
			AIState.IDLE_PATROL:
				_state_timer -= delta
				velocity = Vector2.ZERO
				_face_player()
				rig.set_pose("meditate" if _state_timer > 0.5 else "idle", _facing, -1.0, 0.0, delta)
				if _state_timer <= 0.0:
					_state = AIState.CHASE
			AIState.CHASE:
				_process_chase(delta)
			AIState.STRAFE:
				_process_strafe(delta)
			AIState.GUARD:
				_process_guard(delta)
			AIState.EVADE:
				_process_evade(delta)
			AIState.WINDUP:
				_process_windup(delta)
			AIState.ATTACK_ACTIVE:
				_process_attack_active(delta)
			AIState.RECOVERY:
				_process_recovery(delta)
	velocity *= status_speed_mult()
	move_and_slide()


func _player_ok() -> bool:
	return player_ref != null and is_instance_valid(player_ref) and int(player_ref.get("_state")) != Player2D.State.DEAD


func _player_state() -> int:
	return int(player_ref.get("_state")) if player_ref != null and is_instance_valid(player_ref) else -1


func _dist_to_player() -> float:
	if player_ref == null or not is_instance_valid(player_ref):
		return 9999.0
	return IsoMath.iso_distance(global_position, player_ref.global_position)


func _face_player() -> void:
	if player_ref != null and is_instance_valid(player_ref):
		_facing = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)


func _is_neutral() -> bool:
	return _state == AIState.CHASE or _state == AIState.STRAFE or _state == AIState.GUARD or _state == AIState.RECOVERY


func _aggressive() -> bool:
	if not _player_ok():
		return false
	var hp_ratio := float(player_ref.get("hp")) / Player2D.MAX_HP
	return bool(_p("punish_heal", false)) and hp_ratio <= ShadowMemory2D.LOW_HP_RATIO


func _taunt(key: String, text: String) -> void:
	if float(_taunt_cd.get(key, 0.0)) > 0.0:
		return
	_taunt_cd[key] = TAUNT_COOLDOWN
	emit_signal("shadow_taunt", text)


## Реакции на игрока вне собственной атаки: лечение и конец переката.
func _watch_player() -> void:
	if not _player_ok():
		return
	var st := _player_state()
	var dist := _dist_to_player()

	if st == Player2D.State.USING_ITEM and _heal_punish_cd <= 0.0 and dist < 150.0 and _is_neutral():
		var habit := bool(_p("punish_heal", false))
		_heal_punish_cd = 3.0
		if habit or _rng.randf() < 0.45:
			_start_move(Move.LUNGE)
			if habit:
				_taunt("heal", "Тень: «Ты снова лечишься на низком здоровье...»")
			return

	var rolling := st == Player2D.State.ROLL
	if _player_was_rolling and not rolling and bool(_p("punish_dodge", false)):
		if _catch_cd <= 0.0 and dist < 80.0 and _is_neutral():
			_catch_cd = 2.6
			_start_move(Move.CATCH)
			_taunt("dodge", "Тень: «Опять %s? Я уже там.»" % ShadowMemory2D.side_name_ru(str(_p("fav_side", ""))))
	_player_was_rolling = rolling


# ------------------------------------------------------------------ движение

func _process_chase(delta: float) -> void:
	if not _player_ok():
		velocity = velocity.lerp(Vector2.ZERO, 8.0 * delta)
		rig.set_pose("idle", _facing, -1.0, 0.0, delta)
		return
	var dist := _dist_to_player()
	_face_player()
	var keep := float(_kit.get("keep_dist", 0.0))
	# Маг: держит дистанцию и стреляет.
	if keep > 0.0 and not _aggressive():
		if _attack_cooldown <= 0.0 and dist >= 60.0 and dist <= 170.0 and _rng.randf() < 0.6:
			_start_move(Move.FIREBALL)
			return
		if dist < keep * 0.7 and _rng.randf() < 0.5:
			velocity = IsoMath.iso_move_velocity(-_facing, float(_kit.get("speed", 76.0)) * 0.8)
			rig.set_pose("walk", _facing, -1.0, 0.0, delta)
			if dist < 34.0 and _attack_cooldown <= 0.0:
				_choose_attack(dist)
			return
	var engage := 34.0 if _aggressive() else 40.0
	if dist > engage:
		var spd := float(_kit.get("speed", 76.0)) * (1.2 if _aggressive() else 1.0)
		velocity = IsoMath.iso_move_velocity(_facing, spd)
		rig.set_pose("walk", _facing, -1.0, 0.0, delta)
		if _attack_cooldown <= 0.0 and dist < 70.0 and _rng.randf() < 0.03:
			_start_move(Move.LUNGE)
		elif _attack_cooldown <= 0.0 and bool(_kit.get("ranged", false)) and dist > 80.0 and _rng.randf() < 0.02:
			_start_move(Move.FIREBALL)
	elif _attack_cooldown <= 0.0:
		_choose_attack(dist)
	else:
		_state = AIState.STRAFE
		_state_timer = _rng.randf_range(0.4, 0.8)
		_strafe_dir = 1.0 if _rng.randf() > 0.5 else -1.0


func _process_strafe(delta: float) -> void:
	if not _player_ok():
		_state = AIState.CHASE
		return
	_state_timer -= delta
	var dist := _dist_to_player()
	_face_player()
	var perp := Vector2(-_facing.y, _facing.x) * _strafe_dir
	var keep := (_facing * 0.4) if dist > 46.0 else (-_facing * 0.3)
	velocity = IsoMath.iso_move_velocity((perp + keep).normalized(), 46.0)
	rig.set_pose("walk", _facing, -1.0, 0.0, delta)
	if _attack_cooldown <= 0.0 and dist <= 52.0:
		_choose_attack(dist)
	elif _def_cooldown <= 0.0 and dist <= 60.0 and _rng.randf() < float(_kit.get("block", 0.2)) * 0.05:
		_state = AIState.GUARD
		_state_timer = 0.55
	elif _state_timer <= 0.0 or dist > 70.0:
		_state = AIState.CHASE


func _process_guard(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 9.0 * delta)
	_face_player()
	rig.set_pose("block", _facing, 0.0, 0.0, delta)
	if _state_timer <= 0.0:
		if _attack_cooldown <= 0.0 and _dist_to_player() <= 52.0:
			_choose_attack(_dist_to_player())
		else:
			_state = AIState.CHASE


func _process_evade(delta: float) -> void:
	_state_timer -= delta
	velocity = IsoMath.iso_move_velocity(_evade_dir, 175.0)
	rig.set_pose("dodge", _evade_dir, 1.0 - clampf(_state_timer / 0.26, 0.0, 1.0), 0.0, delta)
	if _state_timer <= 0.0:
		_state = AIState.CHASE
		_attack_cooldown = minf(_attack_cooldown, 0.25)


# ------------------------------------------------------------------ выбор атаки

## Вес приёма = стиль класса × насколько он проходит по игроку (обучение).
func _learned_mult(move: int) -> float:
	var rate := 0.3
	var rates: Dictionary = _p("move_rates", {})
	rate = float(rates.get(MOVE_NAMES[move], 0.3))
	return 0.4 + rate * 2.4  # 30% попаданий ≈ ×1.1; 70% ≈ ×2.1


func _choose_attack(dist: float) -> void:
	var p_blocking := _player_ok() and bool(player_ref.get("is_blocking"))
	if bool(_p("punish_block", false)) and p_blocking and _rng.randf() < 0.6:
		_start_move(Move.GUARD_BREAK)
		return
	if dist > 50.0:
		_start_move(Move.LUNGE)
		return
	var w: Dictionary = (_kit.get("w", {}) as Dictionary).duplicate()
	if bool(_p("punish_parry", false)):
		w[Move.DELAYED] = float(w.get(Move.DELAYED, 0.25)) + 0.5
	var total := 0.0
	var cands: Array = []
	for m in [Move.LIGHT, Move.HEAVY, Move.DELAYED, Move.LUNGE, Move.FIREBALL]:
		var base := float(w.get(m, 0.0))
		if base <= 0.0:
			continue
		var ww := base * _learned_mult(m)
		cands.append([m, ww])
		total += ww
	var r := _rng.randf() * total
	var pick: int = Move.LIGHT
	for c in cands:
		r -= float(c[1])
		if r <= 0.0:
			pick = int(c[0])
			break
	if pick == Move.LIGHT:
		_chain_left = _rng.randi_range(1, int(_kit.get("chain_max", 2))) - 1
	_start_move(pick)


func _start_move(move: int, chain_followup: bool = false) -> void:
	_move = move
	_did_hit_this_swing = false
	_is_chain_followup = chain_followup
	if move != Move.LIGHT:
		_chain_left = 0
	var data: Dictionary = MOVE_DATA[move]
	var windup := CHAIN_GAP_WINDUP if chain_followup else float(data["windup"])
	_hold_left = DELAY_HOLD if move == Move.DELAYED else 0.0
	_windup_total = windup
	_windup_elapsed = 0.0
	_windup_duration = windup + _hold_left
	_state = AIState.WINDUP
	_state_timer = _windup_duration
	_face_player()
	_telegraph.active = true
	_telegraph.col = data["col"]
	_telegraph.reach = float(data["reach"])
	_telegraph.half_angle = 0.14 if move == Move.FIREBALL else (0.45 if move == Move.LUNGE or move == Move.CATCH else 0.85)
	_telegraph.prog = 0.0
	_telegraph.pips = (_chain_left + 1) if move == Move.LIGHT else 0
	_telegraph.dir = _facing
	if rig != null and (move == Move.GUARD_BREAK or move == Move.RIPOSTE):
		rig.spawn_perilous_warning(_windup_duration)
	if sfx:
		match move:
			Move.GUARD_BREAK, Move.RIPOSTE:
				sfx.play("perilous_tell", 0.02, -2.0)
			Move.HEAVY:
				sfx.play("windup_knight", 0.03, -3.0)
			Move.LUNGE, Move.CATCH:
				sfx.play("windup_stalker", 0.04, -4.0)
			Move.FIREBALL:
				sfx.play("windup_crossbow", 0.04, -4.0)
			_:
				if not chain_followup:
					sfx.play("windup_footman", 0.06, -5.0)


func _process_windup(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
	# Задержанный удар: замах «зависает» на 60% на фиксированные 0.4с.
	var holding := false
	if _hold_left > 0.0 and _windup_elapsed >= _windup_total * 0.6:
		_hold_left -= delta
		holding = true
	else:
		_windup_elapsed += delta
	var prog := clampf(_windup_elapsed / maxf(_windup_total, 0.01), 0.0, 1.0)
	# Прицел честный: доводится только до 70% замаха.
	if _player_ok() and prog < 0.7:
		_face_player()
	_telegraph.dir = _facing
	_telegraph.prog = prog
	_telegraph.hold = holding
	rig.set_pose("windup", _facing, prog, 0.0, delta)
	if _state_timer <= 0.0:
		_release_attack()


func _release_attack() -> void:
	var data: Dictionary = MOVE_DATA[_move]
	_state = AIState.ATTACK_ACTIVE
	_active_time = float(data["active"])
	_state_timer = _active_time
	_did_hit_this_swing = false
	_telegraph.active = false
	_telegraph.flash = 1.0
	if _move == Move.LIGHT:
		_telegraph.pips = _chain_left
	if _move == Move.FIREBALL:
		_did_hit_this_swing = true
		emit_signal("projectile_requested", global_position + _facing * 8.0, _facing, "skill_ember", float(data["dmg"]), float(data["pos"]), Color(1.0, 0.48, 0.16))
		if memory != null:
			memory.record_shadow_move("fireball", false)
		if sfx:
			sfx.play("heavy_swing", 0.08, -5.0)
		return
	var tint: Color = data["col"]
	rig.play_slash("slash_sword", _facing, tint)
	if sfx:
		sfx.play("heavy_swing" if (_move == Move.HEAVY or _move == Move.GUARD_BREAK) else "sword_swing", 0.08, -3.0)


func _move_flags() -> Dictionary:
	match _move:
		Move.GUARD_BREAK:
			return {"focus_loss_override": 48.0, "guard_break_push": true, "knockback_speed": 140.0, "custom_stun_dur": 0.45}
		Move.RIPOSTE:
			return {"is_crit": true, "knockback_speed": 115.0}
	return {}


func _process_attack_active(delta: float) -> void:
	_state_timer -= delta
	var data: Dictionary = MOVE_DATA[_move]
	var prog := 1.0 - clampf(_state_timer / maxf(_active_time, 0.01), 0.0, 1.0)
	velocity = IsoMath.iso_move_velocity(_facing, float(data["lunge"])) * (1.0 - prog * 0.6)
	rig.set_pose("attack", _facing, prog, 0.0, delta)

	if not _did_hit_this_swing and _player_ok():
		var dist := _dist_to_player()
		if dist <= float(data["reach"]):
			var to_pl := Vector2(player_ref.global_position.x - global_position.x, (player_ref.global_position.y - global_position.y) * 2.0).normalized()
			var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
			if dist < 16.0 or fwd.dot(to_pl) >= -0.05:
				_did_hit_this_swing = true
				var was_blocking := bool(player_ref.get("is_blocking"))
				var res := str(player_ref.call("receive_enemy_attack", float(data["dmg"]), float(data["pos"]), _facing, "", 0.0, self, _move_flags()))
				if memory != null:
					memory.record_shadow_move(MOVE_NAMES[_move], res == "hit" or res == "killed")
				if res == "parried":
					_chain_left = 0
					_telegraph.pips = 0
					posture = minf(max_posture, posture + 30.0 * waver_posture_mult())
					_posture_decay_delay = 2.0
					if posture >= max_posture:
						_trigger_posture_break(2.6)
						return
					_state = AIState.STAGGER
					_state_timer = 0.44
					return
				if _move == Move.DELAYED and (res == "hit" or (res == "blocked" and was_blocking)) and bool(_p("punish_parry", false)):
					_taunt("parry", "Тень: «Ты жмёшь блок раньше, чем я бью.»")
				if _move == Move.GUARD_BREAK and res == "blocked":
					_taunt("block", "Тень: «Прячешься за щитом. Как всегда.»")
		elif _state_timer <= 0.0 and memory != null:
			memory.record_shadow_move(MOVE_NAMES[_move], false)

	if _state_timer <= 0.0:
		if _move == Move.LIGHT and _chain_left > 0:
			_chain_left -= 1
			_start_move(Move.LIGHT, true)
			return
		_state = AIState.RECOVERY
		_state_timer = float(data["recovery"])
		var cd := _rng.randf_range(0.5, 0.95)
		_attack_cooldown = cd * (0.55 if _aggressive() else 1.0)


func _process_recovery(delta: float) -> void:
	_state_timer -= delta
	velocity = velocity.lerp(Vector2.ZERO, 9.0 * delta)
	rig.set_pose("recovery", _facing, 1.0, 0.0, delta)
	if _state_timer <= 0.0:
		_state = AIState.CHASE


# ------------------------------------------------------------------ получение урона

func receive_attack(
	damage: float,
	posture_dmg: float,
	stun_add: float,
	push_dir: Vector2,
	atk: CombatTypes.AttackData
) -> Dictionary:
	if _state == AIState.DEAD:
		return {"broken": false, "stun_procced": false}

	var special := atk.is_riposte or atk.is_backstab
	var disabled := _state == AIState.POSTURE_BROKEN or _state == AIState.STUNNED or _state == AIState.STAGGER
	var hard_disabled := _state == AIState.POSTURE_BROKEN or _state == AIState.STUNNED
	var fwd := Vector2(_facing.x, _facing.y * 2.0).normalized()
	var to_atk := Vector2(-push_dir.x, -push_dir.y * 2.0).normalized()
	var from_front := fwd.dot(to_atk) >= -0.15

	if not atk.is_heavy and not special:
		_hit_streak += 1
		_hit_streak_timer = 1.1

	# Наказание спама ЛКМ: 3-й лёгкий удар подряд парируется (даже из стаггера), следом крит.
	if bool(_p("punish_mash", false)) and not atk.is_heavy and not special and _hit_streak >= 3 and from_front \
			and not hard_disabled and not is_wavering() and _state != AIState.ATTACK_ACTIVE:
		_hit_streak = 0
		_def_cooldown = 1.0
		_face_player()
		if rig != null:
			rig.spawn_deflect_clash(-push_dir)
		_taunt("mash", "Тень: «Три удара подряд. Ты всегда бьёшь до конца.»")
		_start_move(Move.RIPOSTE)
		return {"broken": false, "stun_procced": false, "parried_player": true, "stun_dur": 1.0}

	# Защита по стилю класса + привычкам игрока. В начале замаха ещё может передумать.
	# Колебание: воля сломлена — никакой защиты.
	var early_windup := _state == AIState.WINDUP and _windup_elapsed < _windup_total * 0.4 and not _is_chain_followup
	var can_defend := not special and not disabled and from_front and not is_wavering() and _state != AIState.ATTACK_ACTIVE and (_state != AIState.WINDUP or early_windup)
	if can_defend and _def_cooldown <= 0.0:
		var parry_c := float(_kit.get("parry", 0.15))
		var block_c := float(_kit.get("block", 0.2))
		var dodge_c := float(_kit.get("evade", 0.2))
		var roll := _rng.randf()
		if roll < parry_c and not atk.is_heavy:
			_def_cooldown = 1.1
			posture = minf(max_posture, posture + posture_dmg * 0.15)
			if rig != null:
				rig.spawn_deflect_clash(-push_dir)
			_chain_left = 0
			_start_move(Move.LIGHT)
			return {"broken": false, "stun_procced": false, "deflected": true}
		roll -= parry_c
		if roll < dodge_c:
			_def_cooldown = float(_kit.get("evade_cd", 1.2))
			_evade_dir = _mirror_evade_dir()
			_state = AIState.EVADE
			_state_timer = 0.26
			if rig != null:
				rig.spawn_perfect_dodge_vfx()
			return {"broken": false, "stun_procced": false, "evaded": true}
		roll -= dodge_c
		if roll < block_c or _state == AIState.GUARD:
			_def_cooldown = 0.9
			_state = AIState.GUARD
			_state_timer = 0.5
			# Тяжёлый стиль держит удар крепче.
			var blk_mult := 0.45 if str(_kit.get("soul", "")) == "warrior" else 0.75
			return _apply_frontal_guard_block(damage, posture_dmg, stun_add, push_dir, atk, 2.0, 1.2, blk_mult)

	# Лёгкие удары не сбивают Тень с замаха/удара (размен), тяжёлые — сбивают.
	# Колебание снимает эту стойкость.
	var committed := _state == AIState.WINDUP or _state == AIState.ATTACK_ACTIVE
	var in_hyperarmor := committed and not is_wavering() and (not atk.is_heavy or _move == Move.HEAVY)
	var res := _apply_direct_damage_and_statuses(
		damage, posture_dmg, stun_add, push_dir, atk,
		false, 2.0, 1.2, not in_hyperarmor, 0.26
	)
	if _state != AIState.WINDUP and _state != AIState.ATTACK_ACTIVE:
		_chain_left = 0
	return res


## Уворот Тени — в ту же сторону, куда обычно уходит игрок (зеркало).
func _mirror_evade_dir() -> Vector2:
	var to_pl := _facing
	if player_ref != null and is_instance_valid(player_ref):
		to_pl = IsoMath.iso_dir_normalized(player_ref.global_position - global_position)
	var right := Vector2(-to_pl.y, to_pl.x)  # экранные оси, Y вниз
	match str(_p("fav_side", "none")):
		"left":
			return (-right - to_pl * 0.2).normalized()
		"right":
			return (right - to_pl * 0.2).normalized()
		"back", "forward":
			return (-to_pl).normalized()
	var side := 1.0 if _rng.randf() > 0.5 else -1.0
	return (right * side - to_pl * 0.25).normalized()


func _die() -> void:
	_disable_corpse_physics()
	if _telegraph != null:
		_telegraph.active = false
		_telegraph.pips = 0
	if rig != null:
		rig.spawn_shockwave_ring(Color(0.70, 0.48, 1.0), 64.0, 0.5)
		rig.spawn_hit_burst(Color(0.70, 0.48, 1.0), 24)
	emit_signal("shadow_defeated")
