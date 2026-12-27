class_name MusicLayers2D
extends Node

# Боевая музыка из трёх синхронных слоёв (ре минор, 90 BPM, 16 долей ≈ 10.7с).
# Слои синтезируются в фоновом потоке при старте, поэтому загрузка не тормозит.
#  0 «Гул»     — бурдон и ветер: звучит, пока идёт бой.
#  1 «Барабаны» — военные барабаны: Ядро ОК (Поток, перелитый в Ядро) ≥ 25%.
#  2 «Струны»  — остинато струнных: Ядро ОК ≥ 70% (ульта близко).
# Если шкала ОК падает ниже 25% (игрок «плывёт»), остаётся только гул.

const RATE: int = 22050
const BPM: float = 90.0
const BEATS: int = 16
const LAYER_DB: Array[float] = [-15.0, -13.0, -15.0]
const SILENT_DB: float = -60.0
const FADE_IN_PER_SEC: float = 24.0
const FADE_OUT_PER_SEC: float = 14.0

var _players: Array[AudioStreamPlayer] = []
var _streams: Array = []
var _task_id: int = -1
var _ready_to_play: bool = false
var _current_db: Array[float] = [SILENT_DB, SILENT_DB, SILENT_DB]
var _drums_on: bool = false
var _strings_on: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(3):
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)
	if DisplayServer.get_name() == "headless":
		return
	_task_id = WorkerThreadPool.add_task(_build_streams, false, "MusicLayers2D")


func _exit_tree() -> void:
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1


# in_combat — идёт ли бой; focus_ratio — шкала ОК 0..1; core_ratio — Ядро ОК 0..1.
func update_music(delta: float, in_combat: bool, focus_ratio: float, core_ratio: float) -> void:
	if not _ready_to_play:
		if _task_id >= 0 and WorkerThreadPool.is_task_completed(_task_id):
			WorkerThreadPool.wait_for_task_completion(_task_id)
			_task_id = -1
			_start_all()
		return

	# Гистерезис, чтобы слой не мигал на границе порога.
	if _drums_on:
		_drums_on = core_ratio >= 0.18
	else:
		_drums_on = core_ratio >= 0.25
	if _strings_on:
		_strings_on = core_ratio >= 0.62
	else:
		_strings_on = core_ratio >= 0.70
	var flowing := focus_ratio >= 0.25

	var targets: Array[bool] = [
		in_combat,
		in_combat and flowing and _drums_on,
		in_combat and flowing and _strings_on,
	]
	for i in range(3):
		var target := LAYER_DB[i] if targets[i] else SILENT_DB
		var rate := FADE_IN_PER_SEC if target > _current_db[i] else FADE_OUT_PER_SEC
		_current_db[i] = move_toward(_current_db[i], target, rate * delta)
		_players[i].volume_db = _current_db[i]


func _start_all() -> void:
	for i in range(3):
		_players[i].stream = _streams[i]
	# Запуск в одном кадре: длина слоёв одинаковая, они остаются синхронны.
	for p in _players:
		p.play()
	_ready_to_play = true


# --- Синтез (работает в фоновом потоке, сцену не трогает) ---

func _build_streams() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	var beat := 60.0 / BPM
	var n := int(beat * float(BEATS) * RATE)
	_streams = [
		_to_wav(_gen_drone(n, rng)),
		_to_wav(_gen_drums(n, beat, rng)),
		_to_wav(_gen_strings(n, beat)),
	]


func _gen_drone(n: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var dur := float(n) / RATE
	var lp1 := 0.0
	var lp2 := 0.0
	var wind := 0.0
	for i in range(n):
		var t := float(i) / RATE
		# Целое число периодов LFO на цикл — без щелчка на стыке петли.
		var swell := 0.75 + 0.25 * sin(TAU * 2.0 * t / dur)
		var s1 := fposmod(73.42 * t, 1.0) * 2.0 - 1.0
		var s2 := fposmod(110.0 * t + 0.31, 1.0) * 2.0 - 1.0
		lp1 = lerpf(lp1, s1, 0.02)
		lp2 = lerpf(lp2, s2, 0.015)
		wind = lerpf(wind, rng.randf_range(-1.0, 1.0), 0.01 + 0.006 * sin(TAU * 3.0 * t / dur))
		out[i] = (lp1 * 0.9 + lp2 * 0.5) * swell + wind * 0.9
	_fade_edges(out)
	_normalize(out, 0.8)
	return out


func _gen_drums(n: int, beat: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	# Тайко на 1, «и» 2, 3, 3¾ каждого такта; обод на 2 и 4.
	var taiko_steps: Array[float] = [0.0, 1.5, 2.0, 2.75]
	var taiko_amp: Array[float] = [1.0, 0.55, 0.85, 0.5]
	var rim_steps: Array[float] = [1.0, 3.0]
	for bar in range(int(BEATS / 4.0)):
		for k in range(taiko_steps.size()):
			_add_taiko(out, (float(bar) * 4.0 + taiko_steps[k]) * beat, taiko_amp[k] * (1.1 if bar == 3 and k == 0 else 1.0), rng)
		for r in rim_steps:
			_add_rim(out, (float(bar) * 4.0 + r) * beat, rng)
	_normalize(out, 0.85)
	return out


func _add_taiko(out: PackedFloat32Array, start: float, amp: float, rng: RandomNumberGenerator) -> void:
	var s0 := int(start * RATE)
	var ln := int(0.5 * RATE)
	var lp := 0.0
	for j in range(ln):
		var idx := (s0 + j) % out.size()
		var t := float(j) / RATE
		var body := sin(TAU * maxf(48.0, 92.0 - 120.0 * t) * t) * exp(-t * 7.5)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.08)
		var skin := lp * exp(-t * 28.0) * 0.6
		out[idx] += (body + skin) * amp


func _add_rim(out: PackedFloat32Array, start: float, rng: RandomNumberGenerator) -> void:
	var s0 := int(start * RATE)
	var ln := int(0.12 * RATE)
	var prev := 0.0
	for j in range(ln):
		var idx := (s0 + j) % out.size()
		var t := float(j) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		var hp := x - prev
		prev = x
		out[idx] += (hp * 0.35 + sin(TAU * 820.0 * t) * 0.25) * exp(-t * 45.0)


func _gen_strings(n: int, beat: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	# Аккорды по тактам: Dm, B♭, Gm, A. Остинато восьмыми: корень, корень, терция, корень, квинта, корень, терция, задержание.
	var chords: Array = [
		[146.83, 174.61, 220.0, 164.81],
		[116.54, 146.83, 174.61, 130.81],
		[98.0, 116.54, 146.83, 110.0],
		[110.0, 138.59, 164.81, 123.47],
	]
	var pattern: Array[int] = [0, 0, 1, 0, 2, 0, 1, 3]
	var eighth := beat * 0.5
	var note_len := int(eighth * 0.85 * RATE)
	for bar in range(4):
		var ch: Array = chords[bar]
		for step in range(8):
			var f: float = ch[pattern[step]]
			var accent := 1.0 if step % 2 == 0 else 0.7
			_add_bow_note(out, int((float(bar) * 4.0 * beat + float(step) * eighth) * RATE), note_len, f, accent)
			_add_bow_note(out, int((float(bar) * 4.0 * beat + float(step) * eighth) * RATE), note_len, f * 2.0, accent * 0.35)
		# Высокая «хоровая» квинта на весь такт.
		_add_pad(out, int(float(bar) * 4.0 * beat * RATE), int(4.0 * beat * RATE), float(ch[0]) * 4.0)
	_normalize(out, 0.75)
	return out


func _add_bow_note(out: PackedFloat32Array, s0: int, ln: int, f: float, amp: float) -> void:
	for j in range(ln):
		var idx := (s0 + j) % out.size()
		var t := float(j) / RATE
		var u := float(j) / float(ln)
		var env := minf(t / 0.012, 1.0) * (1.0 - smoothstep(0.55, 1.0, u))
		var vib := 1.0 + 0.004 * sin(TAU * 5.5 * t)
		var ph := f * vib * t
		var v := sin(TAU * ph) + 0.5 * sin(TAU * 2.0 * ph) + 0.33 * sin(TAU * 3.0 * ph) + 0.2 * sin(TAU * 4.0 * ph)
		out[idx] += v * env * amp * 0.5


func _add_pad(out: PackedFloat32Array, s0: int, ln: int, f: float) -> void:
	for j in range(ln):
		var idx := (s0 + j) % out.size()
		var t := float(j) / RATE
		var u := float(j) / float(ln)
		var env := sin(PI * u)
		out[idx] += (sin(TAU * f * t) + 0.6 * sin(TAU * f * 1.5 * t)) * env * 0.12


func _fade_edges(out: PackedFloat32Array) -> void:
	var k := int(0.02 * RATE)
	var n := out.size()
	for j in range(k):
		var g := float(j) / float(k)
		out[j] *= g
		out[n - 1 - j] *= g


func _normalize(out: PackedFloat32Array, peak: float) -> void:
	var m := 0.0001
	for v in out:
		m = maxf(m, absf(v))
	var g := peak / m
	for i in range(out.size()):
		out[i] = clampf(out[i] * g, -1.0, 1.0)


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		bytes.encode_s16(i * 2, int(round(clampf(samples[i], -1.0, 1.0) * 32767.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples.size()
	return wav
