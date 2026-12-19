class_name ShadowMemory2D
extends RefCounted

## Память Тени: копит привычки игрока в бою и превращает их в профиль,
## по которому Тень (ShadowDuelist2D) повторяет и наказывает шаблоны.
## Счётчики «затухают» перед каждой дуэлью, поэтому свежие привычки весят больше.
## Хранится в user://shadow_memory.json и переживает перезапуск игры.

const SAVE_PATH := "user://shadow_memory.json"
const DECAY_PER_DUEL := 0.75
const CHAIN_GAP_SEC := 1.0
const MAX_CHAINS := 24
const LOW_HP_RATIO := 0.35

# Исход вражеских атак, дошедших до игрока.
var parried: float = 0.0
var blocked: float = 0.0
var dodged: float = 0.0
var hit: float = 0.0
# Нажатия ПКМ (окна парирования) — для оценки «спама» парирования.
var parry_presses: float = 0.0
# Перекаты относительно ближайшего врага.
var roll_left: float = 0.0
var roll_right: float = 0.0
var roll_back: float = 0.0
var roll_forward: float = 0.0
# Лёгкие атаки: длина серий без паузы (спам ЛКМ).
var chains: Array[int] = []
var heavy_attacks: float = 0.0
# Перевязки: сколько из них на низком HP.
var heals_total: float = 0.0
var heals_low_hp: float = 0.0
# Снаряды Реликвии (E): как часто игрок воюет издалека.
var ranged_casts: float = 0.0
# Обучение Тени: какие её приёмы проходят по игроку (слабые места игрока).
var move_uses: Dictionary = {}
var move_hits: Dictionary = {}
var duels: int = 0

var _chain_len: int = 0
var _chain_last_t: float = -100.0


func load_from_disk() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	parried = float(d.get("parried", 0.0))
	blocked = float(d.get("blocked", 0.0))
	dodged = float(d.get("dodged", 0.0))
	hit = float(d.get("hit", 0.0))
	parry_presses = float(d.get("parry_presses", 0.0))
	roll_left = float(d.get("roll_left", 0.0))
	roll_right = float(d.get("roll_right", 0.0))
	roll_back = float(d.get("roll_back", 0.0))
	roll_forward = float(d.get("roll_forward", 0.0))
	heavy_attacks = float(d.get("heavy_attacks", 0.0))
	heals_total = float(d.get("heals_total", 0.0))
	heals_low_hp = float(d.get("heals_low_hp", 0.0))
	ranged_casts = float(d.get("ranged_casts", 0.0))
	move_uses = d.get("move_uses", {}) if d.get("move_uses", {}) is Dictionary else {}
	move_hits = d.get("move_hits", {}) if d.get("move_hits", {}) is Dictionary else {}
	duels = int(d.get("duels", 0))
	chains.clear()
	for v in d.get("chains", []):
		chains.append(int(v))


func save_to_disk() -> void:
	_flush_chain()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"parried": parried, "blocked": blocked, "dodged": dodged, "hit": hit,
		"parry_presses": parry_presses,
		"roll_left": roll_left, "roll_right": roll_right,
		"roll_back": roll_back, "roll_forward": roll_forward,
		"heavy_attacks": heavy_attacks,
		"heals_total": heals_total, "heals_low_hp": heals_low_hp,
		"ranged_casts": ranged_casts, "move_uses": move_uses, "move_hits": move_hits,
		"duels": duels, "chains": chains,
	}))


func reset_all() -> void:
	parried = 0.0
	blocked = 0.0
	dodged = 0.0
	hit = 0.0
	parry_presses = 0.0
	roll_left = 0.0
	roll_right = 0.0
	roll_back = 0.0
	roll_forward = 0.0
	heavy_attacks = 0.0
	heals_total = 0.0
	heals_low_hp = 0.0
	ranged_casts = 0.0
	move_uses.clear()
	move_hits.clear()
	duels = 0
	chains.clear()
	_chain_len = 0


## Перед дуэлью: старые привычки весят меньше новых.
func decay() -> void:
	_flush_chain()
	parried *= DECAY_PER_DUEL
	blocked *= DECAY_PER_DUEL
	dodged *= DECAY_PER_DUEL
	hit *= DECAY_PER_DUEL
	parry_presses *= DECAY_PER_DUEL
	roll_left *= DECAY_PER_DUEL
	roll_right *= DECAY_PER_DUEL
	roll_back *= DECAY_PER_DUEL
	roll_forward *= DECAY_PER_DUEL
	heavy_attacks *= DECAY_PER_DUEL
	heals_total *= DECAY_PER_DUEL
	heals_low_hp *= DECAY_PER_DUEL
	ranged_casts *= DECAY_PER_DUEL
	for k in move_uses.keys():
		move_uses[k] = float(move_uses[k]) * DECAY_PER_DUEL
	for k in move_hits.keys():
		move_hits[k] = float(move_hits[k]) * DECAY_PER_DUEL


# --- Запись событий (вызывает Player2D) ---

func record_defense(result: String) -> void:
	match result:
		"parried":
			parried += 1.0
		"blocked":
			blocked += 1.0
		"dodged":
			dodged += 1.0
		"hit":
			hit += 1.0


func record_parry_press() -> void:
	parry_presses += 1.0


## roll_dir и to_enemy — экранные направления; side считается в «изо-плоскости».
func record_roll(roll_dir: Vector2, to_enemy: Vector2) -> void:
	if to_enemy.length_squared() < 0.01 or roll_dir.length_squared() < 0.01:
		return
	var r := Vector2(roll_dir.x, roll_dir.y * 2.0).normalized()
	var e := Vector2(to_enemy.x, to_enemy.y * 2.0).normalized()
	var fwd := r.dot(e)
	var side := e.cross(r)  # >0 — вправо от линии на врага (экранные оси, Y вниз)
	if fwd > 0.55:
		roll_forward += 1.0
	elif fwd < -0.55:
		roll_back += 1.0
	elif side > 0.0:
		roll_right += 1.0
	else:
		roll_left += 1.0


func record_light_attack(now_sec: float) -> void:
	if now_sec - _chain_last_t > CHAIN_GAP_SEC:
		_flush_chain()
	_chain_len += 1
	_chain_last_t = now_sec


func record_heavy_attack() -> void:
	_flush_chain()
	heavy_attacks += 1.0


func record_ranged_cast() -> void:
	ranged_casts += 1.0


## Тень отмечает, прошёл ли её приём по игроку.
func record_shadow_move(move_name: String, landed: bool) -> void:
	move_uses[move_name] = float(move_uses.get(move_name, 0.0)) + 1.0
	if landed:
		move_hits[move_name] = float(move_hits.get(move_name, 0.0)) + 1.0


## Доля попаданий приёма (со сглаживанием: новый приём ≈ 30%).
func move_hit_rate(move_name: String) -> float:
	return (float(move_hits.get(move_name, 0.0)) + 0.9) / (float(move_uses.get(move_name, 0.0)) + 3.0)


func record_heal(hp_ratio: float) -> void:
	heals_total += 1.0
	if hp_ratio <= LOW_HP_RATIO:
		heals_low_hp += 1.0


func _flush_chain() -> void:
	if _chain_len > 0:
		chains.append(_chain_len)
		while chains.size() > MAX_CHAINS:
			chains.remove_at(0)
	_chain_len = 0


# --- Профиль для ИИ Тени ---

func get_profile() -> Dictionary:
	_flush_chain()
	# Сглаживание: «пустая» память = осторожная, средняя Тень.
	var faced := parried + blocked + dodged + hit
	var denom := faced + 4.0
	var parry_rate := (parried + 0.6) / denom
	var block_rate := (blocked + 1.0) / denom
	var dodge_rate := (dodged + 1.2) / denom
	var parry_spam := parry_presses / maxf(parried, 1.0)

	var rolls := roll_left + roll_right + roll_back + roll_forward
	var fav_side := "none"
	var fav_share := 0.0
	if rolls >= 3.0:
		var sides := {"left": roll_left, "right": roll_right, "back": roll_back, "forward": roll_forward}
		for k in sides.keys():
			var share := float(sides[k]) / rolls
			if share > fav_share:
				fav_share = share
				fav_side = str(k)
		if fav_share < 0.45:
			fav_side = "none"

	var avg_chain := 1.5
	var long_chain_share := 0.0
	if not chains.is_empty():
		var s := 0
		var longc := 0
		for c in chains:
			s += c
			if c >= 3:
				longc += 1
		avg_chain = float(s) / float(chains.size())
		long_chain_share = float(longc) / float(chains.size())

	var low_heal_share := heals_low_hp / maxf(heals_total, 1.0)

	var move_rates := {}
	for m in ["light", "heavy", "delayed", "guard_break", "lunge", "catch", "fireball"]:
		move_rates[m] = move_hit_rate(m)
	var weakest := ""
	var weakest_rate := 0.0
	for m in move_rates.keys():
		if float(move_uses.get(m, 0.0)) >= 2.0 and float(move_rates[m]) > weakest_rate:
			weakest_rate = float(move_rates[m])
			weakest = str(m)

	return {
		"samples": faced,
		"hit_rate": (hit + 0.4) / denom,
		"move_rates": move_rates,
		"weak_vs": weakest if weakest_rate >= 0.4 else "",
		"ranged": ranged_casts >= 3.0,
		"parry_rate": parry_rate,
		"block_rate": block_rate,
		"dodge_rate": dodge_rate,
		"parry_spam": parry_spam,
		"fav_side": fav_side,
		"fav_share": fav_share,
		"rolls": rolls,
		"avg_chain": avg_chain,
		"long_chain_share": long_chain_share,
		"heals_total": heals_total,
		"low_heal_share": low_heal_share,
		# Шаблоны, которые Тень будет наказывать:
		"punish_mash": chains.size() >= 3 and (avg_chain >= 2.6 or long_chain_share >= 0.5),
		"punish_parry": parried + parry_presses >= 4.0 and (parry_rate >= 0.30 or parry_spam >= 2.5),
		"punish_block": faced >= 4.0 and block_rate >= 0.35,
		"punish_dodge": fav_side != "none",
		"punish_heal": heals_total >= 2.0 and low_heal_share >= 0.5,
	}


static func move_name_ru(move_name: String) -> String:
	match move_name:
		"light":
			return "серии"
		"heavy":
			return "тяжёлые удары"
		"delayed":
			return "задержанные удары"
		"guard_break":
			return "пробой блока"
		"lunge":
			return "выпады"
		"catch":
			return "удар на выходе из переката"
		"fireball":
			return "огненные шары"
	return move_name


static func side_name_ru(side: String) -> String:
	match side:
		"left":
			return "влево"
		"right":
			return "вправо"
		"back":
			return "назад"
		"forward":
			return "вперёд"
	return "куда попало"


## Короткая сводка «что Тень запомнила» для экрана астрала.
static func describe_profile(p: Dictionary) -> String:
	var parts: Array[String] = []
	if bool(p.get("punish_heal", false)):
		parts.append("лечишься на низком HP")
	if bool(p.get("punish_mash", false)):
		parts.append("спамишь ЛКМ (серии по %.1f)" % float(p.get("avg_chain", 0.0)))
	if bool(p.get("punish_dodge", false)):
		parts.append("уходишь %s (%d%%)" % [side_name_ru(str(p.get("fav_side", ""))), int(round(float(p.get("fav_share", 0.0)) * 100.0))])
	if bool(p.get("punish_parry", false)):
		parts.append("ловишь парирования (%d%%)" % int(round(float(p.get("parry_rate", 0.0)) * 100.0)))
	if bool(p.get("punish_block", false)):
		parts.append("прячешься в блоке")
	if bool(p.get("ranged", false)):
		parts.append("бьёшь издалека")
	var weak := str(p.get("weak_vs", ""))
	if weak != "":
		parts.append("пропускаешь %s" % move_name_ru(weak))
	if parts.is_empty():
		return "Тень ещё не знает твоих привычек"
	return "Тень запомнила: " + ", ".join(parts)
