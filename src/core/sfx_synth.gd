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
