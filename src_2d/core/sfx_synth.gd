class_name SfxSynth
extends Node

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 8

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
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
	_streams["sword_swing"] = _gen_swing(0.18, 850.0, 260.0)
	_streams["heavy_swing"] = _gen_swing(0.28, 520.0, 140.0)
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
		var click := exp(-t * 160.0) * _rng.randf_range(-0.6, 0.6)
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


func _gen_swing(dur: float, f_start: float, f_end: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		var env := sin(PI * u)
		var noise := _rng.randf_range(-1.0, 1.0)
		var alpha := clampf((lerpf(f_start, f_end, u) * TAU) / float(SAMPLE_RATE), 0.02, 0.8)
		lp = lerpf(lp, noise, alpha)
		out[i] = lp * env * 0.65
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
