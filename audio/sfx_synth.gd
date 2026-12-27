class_name SfxSynth
extends Node

# 44.1 кГц: полосовые фильтры остаются устойчивыми до ~7 кГц (свист клинка, искры).
const SAMPLE_RATE: int = 44100
# 16 голосов: удар, искры и замах врага могут звучать одновременно, не обрывая друг друга.
const POOL_SIZE: int = 16

# Работающий синтезатор сцены: звук можно попросить откуда угодно через play_sound().
static var _current: SfxSynth = null

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _rng := RandomNumberGenerator.new()


static func play_sound(sfx_name: String, pitch_jitter: float = 0.08, volume_db: float = -3.0) -> void:
	if _current != null:
		_current.play(sfx_name, pitch_jitter, volume_db)


func _exit_tree() -> void:
	if _current == self:
		_current = null


func _ready() -> void:
	_current = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		_players.append(p)
	_build_all_streams()


func play(sfx_name: String, pitch_jitter: float = 0.08, volume_db: float = -3.0) -> void:
	if not _streams.has(sfx_name):
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % POOL_SIZE
	p.stream = _streams[sfx_name]
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	p.volume_db = volume_db
	p.play()


func _build_all_streams() -> void:
	_streams["parry_clang"] = _gen_parry_clang()
	_streams["block_thud"] = _gen_block_thud()
	_streams["sword_swing"] = _gen_swing(0.18, 2100.0, 750.0, 2.2)
	_streams["heavy_swing"] = _gen_swing(0.30, 1100.0, 260.0, 1.6)
	_streams["swing_dagger"] = _gen_swing(0.11, 4200.0, 1900.0, 3.0)
	_streams["swing_kick"] = _gen_swing_kick()
	# Узнаваемые замахи: у каждого врага своя «подпись», опасная атака — отдельный звон.
	_streams["windup_footman"] = _gen_windup_footman()
	_streams["windup_crossbow"] = _gen_windup_crossbow()
	_streams["windup_stalker"] = _gen_windup_stalker()
	_streams["windup_knight"] = _gen_windup_knight()
	_streams["perilous_tell"] = _gen_perilous_tell()
	_streams["bolt_release"] = _gen_bolt_release()
	# Попадания и парирование.
	_streams["parry_spark"] = _gen_parry_spark()
	_streams["hit_flesh"] = _gen_hit_flesh(false)
	_streams["hit_flesh_heavy"] = _gen_hit_flesh(true)
	_streams["player_hurt"] = _gen_player_hurt()
	_streams["hit_impact"] = _gen_hit_impact()
	_streams["posture_break"] = _gen_posture_break()
	_streams["riposte_boom"] = _gen_riposte_boom()
	_streams["enemy_windup"] = _gen_enemy_windup()
	_streams["footstep"] = _gen_footstep()
	_streams["item_use"] = _gen_item_use()
	_streams["heal_break"] = _gen_heal_break()
	_streams["status_proc"] = _gen_status_proc()
	_streams["bonfire_rest"] = _gen_bonfire_rest()
	_streams["ui_click"] = _gen_ui_click()
	_streams["perfect_dodge"] = _gen_perfect_dodge()
	_streams["counter_strike"] = _gen_counter_strike()
	_streams["ultimate_cast"] = _gen_ultimate_cast()
	_streams["focus_ready"] = _gen_focus_ready()


func _samples_to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s := clampf(samples[i], -1.0, 1.0)
		var v := int(round(s * 32767.0))
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _gen_parry_clang() -> AudioStreamWAV:
	var dur := 0.55
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var freqs := [1180.0, 1840.0, 2790.0, 4120.0]
	var amps := [0.42, 0.32, 0.22, 0.16]
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 8.5)
		var click := exp(-t * 220.0) * _rng.randf_range(-0.9, 0.9)
		var tone := 0.0
		for k in range(freqs.size()):
			tone += sin(TAU * freqs[k] * t) * amps[k] * exp(-t * (4.0 + k * 2.5))
		out[i] = clampf((tone * env + click) * 0.85, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_block_thud() -> AudioStreamWAV:
	var dur := 0.22
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var thump := sin(TAU * (145.0 - t * 240.0) * t) * exp(-t * 22.0) * 0.7
		var clack := sin(TAU * 620.0 * t) * exp(-t * 45.0) * 0.3
		var grit := _rng.randf_range(-0.25, 0.25) * exp(-t * 36.0)
		out[i] = clampf(thump + clack + grit, -1.0, 1.0)
	return _samples_to_wav(out)


# --- Помощники синтеза (в духе sfxr: шум/осцилляторы + фильтр + огибающая) ---

# Полосовой фильтр Чемберлина. state = [low, band]. Возвращает band-выход.
func _svf_band(state: PackedFloat32Array, x: float, fc: float, q: float) -> float:
	var fcl := clampf(fc, 20.0, float(SAMPLE_RATE) / 6.5)
	var f := 2.0 * sin(PI * fcl / float(SAMPLE_RATE))
	var damp := 1.0 / maxf(q, 0.5)
	state[0] += f * state[1]
	var high := x - state[0] - damp * state[1]
	state[1] += f * high
	return state[1]


func _new_svf() -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(2)
	return s


func _alloc(dur: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur * SAMPLE_RATE))
	return out


# Атака-затухание: быстрый подъём за `atk` секунд, затем экспонента.
func _env_ad(t: float, atk: float, decay: float) -> float:
	if t < atk:
		return t / maxf(atk, 0.0001)
	return exp(-(t - atk) * decay)


func _normalize(out: PackedFloat32Array, peak: float) -> void:
	var m := 0.0001
	for v in out:
		m = maxf(m, absf(v))
	var k := peak / m
	for i in range(out.size()):
		out[i] = clampf(out[i] * k, -1.0, 1.0)


# Свист клинка: полосовой шум, центр частоты едет вниз (доплер), асимметричная огибающая.
func _gen_swing(dur: float, f_start: float, f_end: float, q: float = 2.0) -> AudioStreamWAV:
	var out := _alloc(dur)
	var bp := _new_svf()
	var bp2 := _new_svf()
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		# Пик на ~35% длины: резкий подъём, хвост длиннее.
		var env := pow(sin(PI * pow(u, 0.62)), 1.6)
		var fc := lerpf(f_start, f_end, u * u)
		var noise := _rng.randf_range(-1.0, 1.0)
		var body := _svf_band(bp, noise, fc, q)
		var air := _svf_band(bp2, noise, fc * 2.1, q * 1.4) * 0.35
		out[i] = (body + air) * env
	_normalize(out, 0.62)
	return _samples_to_wav(out)


func _gen_swing_kick() -> AudioStreamWAV:
	var dur := 0.20
	var out := _alloc(dur)
	var bp := _new_svf()
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		var whoosh := _svf_band(bp, _rng.randf_range(-1.0, 1.0), lerpf(700.0, 220.0, u), 1.4) * sin(PI * u)
		var thud := sin(TAU * maxf(55.0, 130.0 - 260.0 * t) * t) * _env_ad(t, 0.004, 26.0) * 0.8
		out[i] = whoosh * 0.6 + thud
	_normalize(out, 0.7)
	return _samples_to_wav(out)


# Пехотинец: лязг кольчуги/щита + короткий низкий «хуп».
func _gen_windup_footman() -> AudioStreamWAV:
	var dur := 0.34
	var out := _alloc(dur)
	var bp := _new_svf()
	var vox := _new_svf()
	var pings: Array[float] = [0.0, 0.045, 0.085, 0.14]
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var rattle := 0.0
		for k in range(pings.size()):
			var tk: float = t - pings[k]
			if tk >= 0.0:
				var fr := 2400.0 + 520.0 * float(k)
				rattle += (sin(TAU * fr * tk) + 0.5 * sin(TAU * fr * 1.47 * tk)) * exp(-tk * 55.0) * 0.30
		rattle += _svf_band(bp, _rng.randf_range(-1.0, 1.0), 3200.0, 3.0) * exp(-t * 14.0) * 0.25
		# «Хуп»: пилообразный тон 105→150 Гц через форманту ~650 Гц.
		var f0 := lerpf(105.0, 150.0, minf(t / 0.2, 1.0))
		var saw := fposmod(f0 * t, 1.0) * 2.0 - 1.0
		var grunt := _svf_band(vox, saw, 650.0, 4.0) * sin(PI * clampf((t - 0.08) / 0.24, 0.0, 1.0)) * 0.8
		out[i] = rattle + grunt
	_normalize(out, 0.7)
	return _samples_to_wav(out)


# Арбалетчик: трещотка взвода (ускоряющиеся щелчки) + скрип ложа.
func _gen_windup_crossbow() -> AudioStreamWAV:
	var dur := 0.40
	var out := _alloc(dur)
	var bp := _new_svf()
	var creak_f := _new_svf()
	var clicks: Array[float] = [0.0, 0.07, 0.13, 0.18, 0.22, 0.255, 0.285]
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var click_in := 0.0
		for c in clicks:
			var tc: float = t - c
			if tc >= 0.0 and tc < 0.012:
				click_in += _rng.randf_range(-1.0, 1.0) * exp(-tc * 520.0)
		var ratchet := _svf_band(bp, click_in, 2600.0, 5.0) * 2.2
		var cf := lerpf(170.0, 260.0, t / dur)
		var saw := fposmod(cf * t + 0.002 * sin(TAU * 31.0 * t), 1.0) * 2.0 - 1.0
		var creak := _svf_band(creak_f, saw, 950.0, 6.0) * 0.35 * sin(PI * (t / dur))
		out[i] = ratchet + creak
	_normalize(out, 0.68)
	return _samples_to_wav(out)


# Ассасин: резкий вдох-шипение и «дзынь» обнажаемого клинка.
func _gen_windup_stalker() -> AudioStreamWAV:
	var dur := 0.28
	var out := _alloc(dur)
	var bp := _new_svf()
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		var hiss := _svf_band(bp, _rng.randf_range(-1.0, 1.0), lerpf(2600.0, 6200.0, u), 2.5) * sin(PI * u) * 0.7
		var ring_t := maxf(t - 0.09, 0.0)
		var shing := 0.0
		if t >= 0.09:
			shing = (sin(TAU * 5200.0 * ring_t) * 0.5 + sin(TAU * 6930.0 * ring_t) * 0.3) * _env_ad(ring_t, 0.003, 18.0)
		out[i] = hiss + shing * 0.55
	_normalize(out, 0.6)
	return _samples_to_wav(out)


# Босс: низкий нарастающий рык-гул и стон металла — слышно издалека.
func _gen_windup_knight() -> AudioStreamWAV:
	var dur := 0.52
	var out := _alloc(dur)
	var lp := 0.0
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		var f0 := lerpf(52.0, 84.0, u * u)
		var saw := fposmod(f0 * t, 1.0) * 2.0 - 1.0
		lp = lerpf(lp, saw, 0.035)
		var groan := sin(TAU * (228.0 + 9.0 * sin(TAU * 6.0 * t)) * t) * 0.32
		var env := minf(u / 0.65, 1.0) * (1.0 - smoothstep(0.85, 1.0, u))
		out[i] = (lp * 1.4 + groan) * env
	_normalize(out, 0.78)
	return _samples_to_wav(out)


# Опасная (непарируемая) атака: яркий короткий звон-предупреждение, ни на что не похожий.
func _gen_perilous_tell() -> AudioStreamWAV:
	var dur := 0.62
	var out := _alloc(dur)
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var e := _env_ad(t, 0.002, 6.5)
		var bell := sin(TAU * 2217.0 * t) * 0.45 + sin(TAU * 3326.0 * t) * 0.25 + sin(TAU * 5540.0 * t) * 0.12 * exp(-t * 14.0)
		var beat := 1.0 + 0.25 * sin(TAU * 7.0 * t)
		out[i] = bell * e * beat
	_normalize(out, 0.66)
	return _samples_to_wav(out)


# Спуск тетивы: щипок по Карплусу–Стронгу + щелчок замка.
func _gen_bolt_release() -> AudioStreamWAV:
	var dur := 0.32
	var out := _alloc(dur)
	var period := int(float(SAMPLE_RATE) / 150.0)
	var buf := PackedFloat32Array()
	buf.resize(period)
	for k in range(period):
		buf[k] = _rng.randf_range(-1.0, 1.0)
	var idx := 0
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var nxt := (idx + 1) % period
		var v := buf[idx]
		buf[idx] = (buf[idx] + buf[nxt]) * 0.5 * 0.994
		idx = nxt
		var click := _rng.randf_range(-1.0, 1.0) * exp(-t * 300.0)
		out[i] = v * 0.8 + click * 0.6
	_normalize(out, 0.7)
	return _samples_to_wav(out)


# Шипение искр поверх звона парирования: редкие яркие импульсы, затухающие за 0.25с.
func _gen_parry_spark() -> AudioStreamWAV:
	var dur := 0.28
	var out := _alloc(dur)
	var bp := _new_svf()
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var dens := 0.12 * exp(-t * 9.0)
		var imp := _rng.randf_range(-1.0, 1.0) if _rng.randf() < dens else 0.0
		var crackle := _svf_band(bp, imp, 5600.0, 1.6)
		out[i] = crackle * 2.0 + _rng.randf_range(-1.0, 1.0) * exp(-t * 90.0) * 0.4
	_normalize(out, 0.55)
	return _samples_to_wav(out)


# Попадание по телу: глухой удар + хруст; тяжёлое — ниже, длиннее, с треском.
func _gen_hit_flesh(heavy: bool) -> AudioStreamWAV:
	var dur := 0.30 if heavy else 0.20
	var out := _alloc(dur)
	var bp := _new_svf()
	var f_hi := 95.0 if heavy else 130.0
	var f_lo := 42.0 if heavy else 60.0
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var thud := sin(TAU * maxf(f_lo, f_hi - 420.0 * t) * t) * _env_ad(t, 0.002, 16.0 if heavy else 24.0)
		var crunch := _svf_band(bp, _rng.randf_range(-1.0, 1.0), 1300.0 if heavy else 1700.0, 1.8) * exp(-t * (30.0 if heavy else 42.0)) * 1.3
		var slice := sin(TAU * 3100.0 * t) * exp(-t * 70.0) * 0.18
		var crack := 0.0
		if heavy and t > 0.012:
			crack = _rng.randf_range(-1.0, 1.0) * exp(-(t - 0.012) * 120.0) * 0.6
		out[i] = thud + crunch + slice + crack
	_normalize(out, 0.85 if heavy else 0.78)
	return _samples_to_wav(out)


# Урон по игроку: тупой удар с провалом вниз — отличается от звука своих попаданий.
func _gen_player_hurt() -> AudioStreamWAV:
	var dur := 0.26
	var out := _alloc(dur)
	var bp := _new_svf()
	for i in range(out.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var thud := sin(TAU * maxf(48.0, 110.0 - 260.0 * t) * t) * _env_ad(t, 0.002, 14.0)
		var muff := _svf_band(bp, _rng.randf_range(-1.0, 1.0), lerpf(900.0, 300.0, t / dur), 1.5) * exp(-t * 20.0)
		out[i] = thud + muff * 0.9
	_normalize(out, 0.8)
	return _samples_to_wav(out)


func _gen_hit_impact() -> AudioStreamWAV:
	var dur := 0.24
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var body := sin(TAU * (120.0 - 180.0 * t) * t) * exp(-t * 18.0) * 0.75
		var crunch := _rng.randf_range(-0.55, 0.55) * exp(-t * 32.0)
		out[i] = clampf(body + crunch, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_posture_break() -> AudioStreamWAV:
	var dur := 0.65
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var crack := _rng.randf_range(-0.8, 0.8) * exp(-t * 28.0)
		var bell := (sin(TAU * 420.0 * t) + 0.6 * sin(TAU * 635.0 * t)) * exp(-t * 5.5) * 0.55
		var sub := sin(TAU * 90.0 * t) * exp(-t * 8.0) * 0.45
		out[i] = clampf(crack + bell + sub, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_riposte_boom() -> AudioStreamWAV:
	var dur := 0.70
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var sub := sin(TAU * maxf(45.0, 130.0 - 140.0 * t) * t) * exp(-t * 6.0) * 0.85
		var metal := sin(TAU * 890.0 * t) * exp(-t * 14.0) * 0.3
		var burst := _rng.randf_range(-0.6, 0.6) * exp(-t * 24.0)
		out[i] = clampf(sub + metal + burst, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_enemy_windup() -> AudioStreamWAV:
	var dur := 0.25
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := sin(PI * (t / dur))
		var scrape := sin(TAU * (780.0 + 360.0 * (t / dur)) * t) * 0.25
		var hiss := _rng.randf_range(-0.2, 0.2)
		out[i] = (scrape + hiss) * env * 0.55
	return _samples_to_wav(out)


func _gen_footstep() -> AudioStreamWAV:
	var dur := 0.11
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 28.0)
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.25)
		out[i] = lp * env * 0.35
	return _samples_to_wav(out)


func _gen_item_use() -> AudioStreamWAV:
	var dur := 0.32
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var rustle := _rng.randf_range(-0.35, 0.35) * sin(PI * minf(t / 0.16, 1.0))
		lp = lerpf(lp, rustle, 0.3)
		var chime := (sin(TAU * 540.0 * t) * 0.30 + sin(TAU * 810.0 * t) * 0.20) * exp(-maxf(t - 0.06, 0.0) * 11.0)
		out[i] = clampf((lp + chime) * 0.80, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_heal_break() -> AudioStreamWAV:
	var dur := 0.36
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var snap := _rng.randf_range(-0.7, 0.7) * exp(-t * 24.0)
		var drop := sin(TAU * maxf(110.0, 480.0 - 900.0 * t) * t) * exp(-t * 9.5) * 0.55
		out[i] = clampf(snap + drop, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_status_proc() -> AudioStreamWAV:
	var dur := 0.42
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 7.5)
		var glass := (sin(TAU * 1320.0 * t) * 0.25 + sin(TAU * 1890.0 * t) * 0.22 + sin(TAU * 2410.0 * t) * 0.15)
		var hiss := _rng.randf_range(-0.45, 0.45) * exp(-t * 14.0)
		out[i] = clampf(glass * env + hiss, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_bonfire_rest() -> AudioStreamWAV:
	var dur := 0.85
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var rumble := sin(TAU * (85.0 + 20.0 * sin(t * 6.0)) * t) * exp(-t * 3.2) * 0.45
		var bell := (sin(TAU * 392.0 * t) * 0.28 + sin(TAU * 588.0 * t) * 0.18) * exp(-t * 4.5)
		lp = lerpf(lp, _rng.randf_range(-0.35, 0.35), 0.12)
		var embers := lp * exp(-t * 2.5)
		out[i] = clampf(rumble + bell + embers, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_ui_click() -> AudioStreamWAV:
	var dur := 0.06
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 65.0)
		out[i] = clampf(sin(TAU * 920.0 * t) * env * 0.45, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_perfect_dodge() -> AudioStreamWAV:
	var dur := 0.30
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		var whoosh_env := sin(PI * minf(u * 1.4, 1.0)) * exp(-t * 7.0)
		lp = lerpf(lp, _rng.randf_range(-0.7, 0.7), 0.35)
		var shimmer := (sin(TAU * (1120.0 + 480.0 * u) * t) * 0.32 + sin(TAU * 1680.0 * t) * 0.22) * exp(-t * 9.5)
		out[i] = clampf(lp * whoosh_env * 0.55 + shimmer, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_counter_strike() -> AudioStreamWAV:
	var dur := 0.45
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var sub := sin(TAU * maxf(65.0, 165.0 - 220.0 * t) * t) * exp(-t * 10.0) * 0.72
		var steel := (sin(TAU * 1240.0 * t) * 0.34 + sin(TAU * 2380.0 * t) * 0.22) * exp(-t * 11.0)
		var snap := _rng.randf_range(-0.75, 0.75) * exp(-t * 42.0)
		out[i] = clampf((sub + steel + snap) * 0.88, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_ultimate_cast() -> AudioStreamWAV:
	var dur := 0.85
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		var sub := sin(TAU * maxf(48.0, 145.0 - 110.0 * t) * t) * exp(-t * 4.2) * 0.78
		var chord := (
			sin(TAU * 440.0 * t) * 0.24
			+ sin(TAU * 660.0 * t) * 0.20
			+ sin(TAU * (880.0 + 180.0 * u) * t) * 0.16
		) * exp(-t * 3.8)
		var burst := _rng.randf_range(-0.65, 0.65) * exp(-t * 16.0)
		out[i] = clampf((sub + chord + burst) * 0.90, -1.0, 1.0)
	return _samples_to_wav(out)


func _gen_focus_ready() -> AudioStreamWAV:
	var dur := 0.50
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var bell1 := sin(TAU * 784.0 * t) * exp(-t * 6.5) * 0.36
		var bell2 := sin(TAU * 1175.0 * t) * exp(-maxf(t - 0.05, 0.0) * 7.5) * 0.30
		var bell3 := sin(TAU * 1568.0 * t) * exp(-maxf(t - 0.10, 0.0) * 8.5) * 0.22
		out[i] = clampf(bell1 + bell2 + bell3, -1.0, 1.0)
	return _samples_to_wav(out)
