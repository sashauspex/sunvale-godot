extends Node

## Procedural SFX (ported from sunvale-city-builder/src/audio.js)
## and seamless looping city ambience (daytime birds, evening crickets, soft hum).
## Uses pure PCM 16-bit AudioStreamWAV for WebGL/WASM and desktop compatibility.

const MIX_RATE: int = 22050

var muted: bool = false

var _sfx_build: AudioStreamWAV
var _sfx_bulldoze: AudioStreamWAV
var _sfx_error: AudioStreamWAV
var _sfx_milestone: AudioStreamWAV
var _sfx_upgrade: AudioStreamWAV
var _sfx_growth: AudioStreamWAV
var _sfx_click: AudioStreamWAV

var _sfx_players: Array = []
var _sfx_idx: int = 0

var _birds_player: AudioStreamPlayer
var _crickets_player: AudioStreamPlayer
var _hum_player: AudioStreamPlayer

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "AudioManager"
	_rng.seed = 202604
	_build_sfx_streams()
	_build_players()


func _make_wav(samples: PackedFloat32Array, looping: bool = false) -> AudioStreamWAV:
	var n: int = samples.size()
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var s: int = clampi(int(roundf(samples[i] * 32767.0)), -32768, 32767)
		buf.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = buf
	if looping:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


func _osc(phase: float, wave_type: String) -> float:
	var p: float = fposmod(phase, 1.0)
	if wave_type == "triangle":
		return 4.0 * absf(p - 0.5) - 1.0
	if wave_type == "sawtooth":
		return 2.0 * p - 1.0
	return sin(p * TAU)


func _mix_tone(dst: PackedFloat32Array, start_sec: float, freq: float, dur_sec: float, wave_type: String, gain: float) -> void:
	var i0: int = clampi(int(roundf(start_sec * float(MIX_RATE))), 0, dst.size())
	var count: int = int(roundf(dur_sec * float(MIX_RATE)))
	var i1: int = mini(dst.size(), i0 + count)
	var phase: float = 0.0
	var step: float = freq / float(MIX_RATE)
	for i in range(i0, i1):
		var t: float = float(i - i0) / maxf(1.0, float(count))
		var env: float = exp(-4.8 * t) * minf(1.0, t * 25.0)
		dst[i] = clampf(dst[i] + _osc(phase, wave_type) * gain * env, -0.95, 0.95)
		phase += step


func _build_sfx_streams() -> void:
	# Port of audio.js playBuild() -> 440Hz + 587Hz (+35ms) triangle
	var build_buf := PackedFloat32Array()
	build_buf.resize(int(0.14 * float(MIX_RATE)))
	build_buf.fill(0.0)
	_mix_tone(build_buf, 0.0, 440.0, 0.055, "triangle", 0.24)
	_mix_tone(build_buf, 0.035, 587.0, 0.085, "triangle", 0.21)
	_sfx_build = _make_wav(build_buf)

	# Port of audio.js playBulldoze() -> 170Hz sawtooth
	var doz_buf := PackedFloat32Array()
	doz_buf.resize(int(0.11 * float(MIX_RATE)))
	doz_buf.fill(0.0)
	_mix_tone(doz_buf, 0.0, 170.0, 0.095, "sawtooth", 0.16)
	_sfx_bulldoze = _make_wav(doz_buf)

	# Port of audio.js playError() -> 190Hz sine
	var err_buf := PackedFloat32Array()
	err_buf.resize(int(0.10 * float(MIX_RATE)))
	err_buf.fill(0.0)
	_mix_tone(err_buf, 0.0, 190.0, 0.085, "sine", 0.18)
	_sfx_error = _make_wav(err_buf)

	# Gentle celebratory chord for reaching a population milestone
	var ms_buf := PackedFloat32Array()
	ms_buf.resize(int(0.65 * float(MIX_RATE)))
	ms_buf.fill(0.0)
	_mix_tone(ms_buf, 0.00, 392.0, 0.30, "triangle", 0.14)
	_mix_tone(ms_buf, 0.09, 494.0, 0.32, "triangle", 0.14)
	_mix_tone(ms_buf, 0.18, 587.0, 0.35, "triangle", 0.15)
	_mix_tone(ms_buf, 0.27, 784.0, 0.38, "sine", 0.14)
	_sfx_milestone = _make_wav(ms_buf)

	# Subtle ascending chime for road upgrades & transit stops
	var upg_buf := PackedFloat32Array()
	upg_buf.resize(int(0.24 * float(MIX_RATE)))
	upg_buf.fill(0.0)
	_mix_tone(upg_buf, 0.00, 523.0, 0.08, "triangle", 0.16)
	_mix_tone(upg_buf, 0.055, 659.0, 0.09, "triangle", 0.15)
	_mix_tone(upg_buf, 0.11, 784.0, 0.12, "sine", 0.14)
	_sfx_upgrade = _make_wav(upg_buf)

	# Soft wooden-bell chime when a zone levels up organically
	var grw_buf := PackedFloat32Array()
	grw_buf.resize(int(0.28 * float(MIX_RATE)))
	grw_buf.fill(0.0)
	_mix_tone(grw_buf, 0.00, 392.0, 0.14, "sine", 0.12)
	_mix_tone(grw_buf, 0.08, 523.0, 0.18, "triangle", 0.10)
	_sfx_growth = _make_wav(grw_buf)

	# Subtle UI click
	var clk_buf := PackedFloat32Array()
	clk_buf.resize(int(0.03 * float(MIX_RATE)))
	clk_buf.fill(0.0)
	_mix_tone(clk_buf, 0.0, 660.0, 0.025, "sine", 0.09)
	_sfx_click = _make_wav(clk_buf)


func _build_birds_loop() -> AudioStreamWAV:
	var dur: float = 4.0
	var n: int = int(dur * float(MIX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	buf.fill(0.0)
	var chirps := [
		{"t": 0.35, "f0": 2600.0, "f1": 3450.0, "d": 0.09},
		{"t": 0.48, "f0": 3100.0, "f1": 2700.0, "d": 0.08},
		{"t": 1.65, "f0": 2900.0, "f1": 3800.0, "d": 0.11},
		{"t": 2.85, "f0": 2400.0, "f1": 3250.0, "d": 0.09},
		{"t": 2.98, "f0": 3200.0, "f1": 3600.0, "d": 0.07},
	]
	for ch in chirps:
		var i0: int = int(float(ch.t) * float(MIX_RATE))
		var cnt: int = int(float(ch.d) * float(MIX_RATE))
		var phase: float = 0.0
		for k in range(cnt):
			var idx: int = i0 + k
			if idx >= n:
				break
			var u: float = float(k) / float(cnt)
			var freq: float = lerpf(float(ch.f0), float(ch.f1), u)
			var env: float = sin(u * PI)
			buf[idx] = clampf(buf[idx] + sin(phase * TAU) * env * 0.075, -0.95, 0.95)
			phase += freq / float(MIX_RATE)
	return _make_wav(buf, true)


func _build_crickets_loop() -> AudioStreamWAV:
	var dur: float = 3.0
	var n: int = int(dur * float(MIX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	buf.fill(0.0)
	var phase: float = 0.0
	for i in range(n):
		var sec: float = float(i) / float(MIX_RATE)
		# Gentle pulsing evening trill (quiet burst every 0.75s)
		var burst_u: float = fposmod(sec, 0.75) / 0.75
		var burst_env: float = sin(clampf(burst_u / 0.42, 0.0, 1.0) * PI) if burst_u < 0.42 else 0.0
		var flutter: float = 0.5 + 0.5 * sin(sec * TAU * 34.0)
		var val: float = sin(phase * TAU) * burst_env * flutter * 0.042
		buf[i] = val
		phase += 4250.0 / float(MIX_RATE)
	return _make_wav(buf, true)


func _build_city_hum_loop() -> AudioStreamWAV:
	var dur: float = 3.0
	var n: int = int(dur * float(MIX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var white: float = _rng.randf_range(-1.0, 1.0)
		lp = lp * 0.965 + white * 0.035
		buf[i] = lp * 0.55
	# Crossfade tail into head for click-free loop
	var xf: int = int(0.25 * float(MIX_RATE))
	for j in range(xf):
		var a: float = float(j) / float(xf)
		buf[j] = lerpf(buf[n - xf + j], buf[j], a)
	return _make_wav(buf, true)


var _last_amb_evening: float = -1.0
var _last_amb_pop: int = -1


func _build_players() -> void:
	for _i in range(4):
		var sp := AudioStreamPlayer.new()
		sp.volume_db = -4.0
		add_child(sp)
		_sfx_players.append(sp)

	_birds_player = AudioStreamPlayer.new()
	_birds_player.stream = _build_birds_loop()
	_birds_player.volume_db = -28.0
	add_child(_birds_player)

	_crickets_player = AudioStreamPlayer.new()
	_crickets_player.stream = _build_crickets_loop()
	_crickets_player.volume_db = -42.0
	add_child(_crickets_player)

	_hum_player = AudioStreamPlayer.new()
	_hum_player.stream = _build_city_hum_loop()
	_hum_player.volume_db = -30.0
	add_child(_hum_player)

	# Respect initial muted state so ambience never flickers on before set_muted()
	if muted:
		_birds_player.stream_paused = true
		_crickets_player.stream_paused = true
		_hum_player.stream_paused = true
	elif is_inside_tree():
		# Safe start (browser autoplay policies ignore silently until user gesture)
		_birds_player.play()
		_crickets_player.play()
		_hum_player.play()


func set_muted(is_muted: bool) -> void:
	muted = is_muted
	for p_var in [_birds_player, _crickets_player, _hum_player]:
		var p: AudioStreamPlayer = p_var
		if p == null:
			continue
		p.stream_paused = muted
		if not muted and not p.playing and p.is_inside_tree():
			p.play()
	if not muted:
		_last_amb_evening = -1.0
		_last_amb_pop = -1


func update_ambience(evening_factor: float, population: int) -> void:
	if muted or _birds_player == null or _crickets_player == null or _hum_player == null:
		return
	if absf(evening_factor - _last_amb_evening) < 0.005 and population == _last_amb_pop:
		return
	_last_amb_evening = evening_factor
	_last_amb_pop = population
	var day_w: float = clampf(1.0 - evening_factor * 1.15, 0.0, 1.0)
	var eve_w: float = clampf((evening_factor - 0.25) / 0.70, 0.0, 1.0)
	var pop_w: float = clampf(float(population) / 600.0, 0.08, 1.0)

	_birds_player.volume_db = linear_to_db(maxf(0.0005, day_w * 0.22))
	_crickets_player.volume_db = linear_to_db(maxf(0.0005, eve_w * 0.18))
	_hum_player.volume_db = linear_to_db(maxf(0.0005, pop_w * 0.14))


func _play_sfx(stream: AudioStreamWAV, gain_db: float = -3.0) -> void:
	if muted or stream == null or _sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_idx % _sfx_players.size()]
	_sfx_idx += 1
	p.stream = stream
	p.volume_db = gain_db
	p.play()


func play_build() -> void:
	_play_sfx(_sfx_build, -2.5)


func play_bulldoze() -> void:
	_play_sfx(_sfx_bulldoze, -3.5)


func play_error() -> void:
	_play_sfx(_sfx_error, -4.0)


func play_milestone() -> void:
	_play_sfx(_sfx_milestone, -1.5)


func play_upgrade() -> void:
	_play_sfx(_sfx_upgrade, -3.0)


func play_growth() -> void:
	_play_sfx(_sfx_growth, -9.5)


func play_click() -> void:
	_play_sfx(_sfx_click, -8.0)
