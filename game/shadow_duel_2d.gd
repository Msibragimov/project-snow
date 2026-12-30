class_name ShadowDuel2D
extends Node
## Смерть → дуэль с Тенью в астрале → возвращение (docs/RULES.md, «Костёр и смерть»).
## Как дерётся сама Тень: enemies/shadow_duelist_2d.gd. Что она помнит о герое:
## enemies/shadow_memory_2d.gd.

signal shadow_spawned(shadow: ShadowDuelist2D)
signal shadow_leaving(shadow: ShadowDuelist2D)

const SHADOW_SCENE := preload("res://enemies/shadow_duelist.tscn")
const ASTRAL_ARENA_SCENE := preload("res://world/astral_arena.tscn")
# Астрал стоит далеко за краем уровня.
const ASTRAL_ORIGIN := Vector2(0.0, -6000.0)
const ASTRAL_ENTER_DELAY := 1.3
const ASTRAL_EXIT_DELAY := 1.5
const ASTRAL_MODULATE := Color(0.78, 0.72, 0.96, 1.0)
const SHOCKWAVE_RADIUS := 120.0

## Снять галочку, чтобы Тень забывала всё после выхода (так в песочнице).
@export var keep_memory_on_disk: bool = true

var memory: ShadowMemory2D = ShadowMemory2D.new()
var is_active: bool = false
var shadow: ShadowDuelist2D = null

@onready var game: GameMain2D = get_parent() as GameMain2D

var _astral: AstralArena2D = null
var _origin: String = ""  # "death" — смерть в мире, "meditation" — Медитация у Костра, "training" — проба из песочницы
var _training_style: String = ""
var _return_pos: Vector2 = Vector2.ZERO
var _gold: int = 0
var _belt_snapshot: Dictionary = {}
var _summon_charges_snapshot: int = -1
var _duel_summons: Array = []
var _pending: String = ""  # "start" / "win" / "lose"
var _pending_timer: float = 0.0
var _twilight: CanvasModulate = null
var _twilight_base: Color = Color.WHITE


## Вызывает game_main, когда уровень и герой готовы.
func setup() -> void:
	memory.keep_on_disk = keep_memory_on_disk
	memory.load_from_disk()
	game.player.habit_memory = memory
	_twilight = game.arena.get_node_or_null("TwilightModulate") as CanvasModulate
	if _twilight != null:
		_twilight_base = _twilight.color


## Дуэль идёт или вот-вот начнётся / закончится.
func is_busy() -> bool:
	return is_active or _pending != ""


## Переходная пауза перед входом в астрал или выходом из него (в этот момент призывать нельзя).
func is_transitioning() -> bool:
	return _pending != ""


## Призванный во время дуэли страж удерживается внутри эллипса астрала.
func track_summon(soldier: SoulSoldier2D) -> void:
	if not is_active or _astral == null or not is_instance_valid(_astral) or soldier == null or not is_instance_valid(soldier):
		return
	_astral.track(soldier)
	if _origin == "training" and not _duel_summons.has(soldier):
		_duel_summons.append(soldier)


func on_player_died() -> void:
	if _pending != "":
		return  # Исход уже решён: кто пал первым, тот и проиграл.
	if is_active:
		# Пал в астрале — Тень победила.
		_pending = "lose"
		_pending_timer = ASTRAL_EXIT_DELAY
		return
	# Смерть в мире = сразу дуэль с Тенью. Золото «держим» до исхода дуэли:
	# победа — остаётся при игроке, поражение — падает мешком на месте смерти.
	_origin = "death"
	_return_pos = game.player.global_position
	_gold = game.player.cores.gold
	game.player.cores.gold = 0
	_pending = "start"
	_pending_timer = ASTRAL_ENTER_DELAY
	game.hud.show_toast("Сосуд пал... Тень забирает твою Душу", Color(0.72, 0.58, 1.0), 2.0)


## Backspace во время дуэли = сдаться (как поражение от Тени).
func surrender() -> void:
	_finish_duel(_pending == "win")


## Каждый кадр из game_main: отсчёт до входа в астрал или выхода из него.
func tick(real_delta: float) -> void:
	if _pending == "":
		return
	_pending_timer -= real_delta
	if _pending_timer > 0.0:
		return
	var action := _pending
	_pending = ""
	match action:
		"start":
			_start_duel()
		"win":
			_finish_duel(true)
		"lose":
			_finish_duel(false)


func _start_duel() -> void:
	game.stop_fight()
	game.set_world_frozen(true)
	game.hud.clear_outcome()
	if game.hud.is_bonfire_open():
		game.hud.close_bonfire_menu()

	_duel_summons.clear()
	_summon_charges_snapshot = game.summon_charges_remaining if _origin == "training" else -1

	memory.decay()
	memory.duels += 1
	var profile := memory.get_profile()
	# Тень бьётся стилем класса игрока.
	profile["style"] = _training_style if _origin == "training" else game.player.defense_style

	_astral = ASTRAL_ARENA_SCENE.instantiate() as AstralArena2D
	_astral.position = ASTRAL_ORIGIN
	game.arena.add_child(_astral)
	game.arena.astral_zone = _astral

	var hero_pos := ASTRAL_ORIGIN + Vector2(-70.0, 30.0)
	if _origin == "death":
		# Цена смерти: Ядро ОК 0, баффы сгорают. ОЗ и Ядро ОЗ полные.
		game.player.respawn_at_bonfire(hero_pos)
	else:
		game.player.restore_with_clarity(hero_pos)
	game.player.set_resting_pose(false)
	game.player.lock_combat_input(0.6)
	# Расходники, потраченные в астрале, вернутся (снимок после сброса).
	_belt_snapshot = _snapshot_belt()

	shadow = SHADOW_SCENE.instantiate() as ShadowDuelist2D
	shadow.profile = profile
	shadow.player_ref = game.player
	shadow.memory = memory
	shadow.position = ASTRAL_ORIGIN + Vector2(70.0, -30.0)
	game.arena.y_sort_root.add_child(shadow)
	shadow.shadow_defeated.connect(_on_shadow_defeated)
	var shadow_ref := shadow
	shadow.projectile_requested.connect(func(origin: Vector2, dir: Vector2, tag: String, dmg: float, pos_dmg: float, tint: Color) -> void:
		var proj := game.spawn_projectile(tag, origin, dir, 230.0, dmg, pos_dmg, false, tint, shadow_ref)
		proj.resolved.connect(func(hit: bool) -> void: memory.record_shadow_move("fireball", hit))
	)
	shadow.shadow_taunt.connect(func(text: String) -> void:
		game.hud.show_toast(text, Color(0.76, 0.62, 1.0), 3.0)
	)
	_astral.track(game.player)
	_astral.track(shadow)
	game.player.lock_on_target = shadow
	# В Медитации уже поднятых у Костра стражей переносим в астрал вместе с героем.
	if _origin == "meditation":
		game.teleport_summons_to_hero(true)
		for s in game.summons:
			if s is SoulSoldier2D and is_instance_valid(s):
				_astral.track(s as SoulSoldier2D)

	if _twilight != null:
		_twilight.color = ASTRAL_MODULATE
	game.screen.snap_camera_to(game.player.global_position)
	is_active = true
	shadow_spawned.emit(shadow)
	SfxSynth.play_sound("ultimate_cast", 0.03, -4.0)
	var head := "АСТРАЛ — верни Душу у Тени. " if _origin == "death" else "МЕДИТАЦИЯ — Тень ждёт. "
	if _origin == "training":
		head = "ПРОБНАЯ ДУЭЛЬ. "
	var style_name := str(DefenseProfiles2D.get_profile(str(profile["style"])).get("name", ""))
	game.hud.show_toast(head + "Стиль: %s. " % style_name + ShadowMemory2D.describe_profile(profile), Color(0.80, 0.68, 1.0), 5.5)


func _on_shadow_defeated() -> void:
	if not is_active or _pending != "":
		return
	_pending = "win"
	_pending_timer = ASTRAL_EXIT_DELAY
	game.hud.show_toast("Тень рассеялась — Душа возвращается", Color(1.0, 0.86, 0.46), 2.0)


func _close_astral() -> void:
	is_active = false
	_pending = ""
	game.stop_fight()  # Снаряды Тени не летят дальше в мир.
	if _origin == "training" and not _duel_summons.is_empty():
		game.dismiss_summon_list(_duel_summons.duplicate())
	_duel_summons.clear()
	if shadow != null:
		shadow_leaving.emit(shadow)
		shadow.queue_free()
	shadow = null
	if _astral != null:
		_astral.untrack_all()
		_astral.queue_free()
	_astral = null
	game.arena.astral_zone = null
	game.player.lock_on_target = null
	if _twilight != null:
		_twilight.color = _twilight_base
	game.set_world_frozen(false)
	memory.save_to_disk()


func _finish_duel(won: bool) -> void:
	if not is_active and _pending == "":
		return
	var was_started := is_active or _astral != null
	_close_astral()
	if not was_started:
		# Сдался ещё до входа в астрал — поражение без дуэли, пояс добирается как обычно.
		_belt_snapshot = {}

	if _origin == "training":
		game.player.restore_with_clarity(_return_pos)
		_restore_belt(_belt_snapshot)
		if _summon_charges_snapshot >= 0:
			game.summon_charges_remaining = _summon_charges_snapshot
			_summon_charges_snapshot = -1
		game.player.lock_combat_input(0.35)
		game.screen.snap_camera_to(_return_pos)
		game.hud.show_toast("Пробная дуэль: %s" % ("победа" if won else "Тень сильнее"), Color(0.80, 0.68, 1.0), 3.0)
	elif won:
		game.player.soul_in_shadow = false
		if _origin == "death":
			# Возвращение на место смерти: Ясность Духа — ОЗ и ОК полные, враги рядом ошеломлены.
			game.player.restore_with_clarity(_return_pos)
			game.player.cores.gold += _gold
			game.player.lock_combat_input(0.35)
			for m in game.mobs:
				if not m.is_dead() and IsoMath.iso_distance(m.global_position, _return_pos) < SHOCKWAVE_RADIUS:
					m.astral_shockwave(_return_pos)
			if game.boss != null and not game.boss.is_dead() and IsoMath.iso_distance(game.boss.global_position, _return_pos) < SHOCKWAVE_RADIUS:
				game.boss.astral_shockwave(_return_pos)
			game.player.combat_event.emit(&"soul_returned", {})
		else:
			game.player.restore_with_clarity(game.arena.player_spawn_pos)
		# Выжившие в астрале стражи возвращаются в мир рядом с героем (заряды остаются потраченными).
		game.teleport_summons_to_hero()
		_restore_belt(_belt_snapshot)
		game.screen.snap_camera_to(game.player.global_position)
		SfxSynth.play_sound("focus_ready", 0.03, -1.0)
		game.hud.show_toast("Душа возвращена! Ясность Духа: ОЗ и ОК 100%", Color(1.0, 0.86, 0.46), 3.5)
	else:
		if _origin == "death":
			if _gold > 0:
				game.arena.spawn_gold_pouch(_return_pos, _gold)
			else:
				game.arena.clear_gold_pouch()
		game.respawn_after_death()
		game.player.soul_in_shadow = true
		_restore_belt(_belt_snapshot)
		game.hud.show_toast("Пустой Сосуд: Душа осталась у Тени. Медитация у Костра — бросить вызов снова (без штрафа)", Color(0.72, 0.62, 0.95), 5.0)
	_gold = 0


## Сброс мира во время дуэли (Esc → Полный сброс): просто убираем астрал.
func abort() -> void:
	if is_active or _pending != "" or _astral != null:
		_close_astral()
	_duel_summons.clear()
	_summon_charges_snapshot = -1
	_gold = 0


## Медитация у Костра: вернуть Душу, если Тень победила.
func start_meditation() -> void:
	if not game.player.soul_in_shadow or is_active or _pending != "":
		return
	if game.hud.is_bonfire_open():
		game.hud.close_bonfire_menu()
	_origin = "meditation"
	_return_pos = game.arena.player_spawn_pos
	_gold = 0
	_pending = "start"
	_pending_timer = 0.6


## Дуэль для проверки (песочница): Тень в выбранном стиле, без цены и награды.
func start_training(style_id: String) -> void:
	if is_busy():
		return
	_origin = "training"
	_training_style = style_id
	_return_pos = game.player.global_position
	_gold = 0
	_pending = "start"
	_pending_timer = 0.3


func _snapshot_belt() -> Dictionary:
	var charges: Array = []
	for it in game.player.cores.belt_items:
		charges.append(int(it.get("charges", 0)))
	return {"charges": charges, "stash": game.player.cores.stash.duplicate()}


func _restore_belt(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	var charges: Array = snap.get("charges", [])
	for i in range(mini(charges.size(), game.player.cores.belt_items.size())):
		game.player.cores.belt_items[i]["charges"] = int(charges[i])
	game.player.cores.stash = (snap.get("stash", {}) as Dictionary).duplicate()
	game.player.emit_signal("belt_changed")
