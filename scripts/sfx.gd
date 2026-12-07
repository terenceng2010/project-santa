extends Node

# Placeholder sound effects synthesised at startup, so there are no audio files yet.

const RATE := 22050
const VOICES := 32
const NEAR_DIST := 6.0
const MAX_FALLOFF_DB := 30.0
# With only phones playing, the TV shows the overview, so every player's sounds are a little quieter.
const OVERVIEW_DB := 8.0

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioServer.set_bus_volume_db(0, -4.0)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# Gentle palette: sines and low-passed noise, soft attacks, modest levels.
	_streams["shoot"] = _make(0.14, func(t, _i): return (_noise() * 0.5 + sin(TAU * (260.0 - t * 700.0) * t) * 0.5) * _env(t, 0.14, 22.0) * 0.35, 0.18, 0.3)
	_streams["throw"] = _make(0.18, func(t, _i): return _noise() * sin(t * PI / 0.18) * 0.35, 0.08, 0.3)
	_streams["heal"] = _make(0.16, func(t, _i): return sin(TAU * (520.0 + t * 260.0) * t) * sin(t * PI / 0.16) * 0.12, 1.0, 0.15)
	_streams["hit"] = _make(0.09, func(t, _i): return (sin(TAU * 880.0 * t) * 0.6 + sin(TAU * 1320.0 * t) * 0.2) * _env(t, 0.09, 35.0) * 0.18, 1.0, 0.22)
	_streams["hurt"] = _make(0.16, func(t, _i): return sin(TAU * (220.0 - t * 300.0) * t) * _env(t, 0.16, 14.0) * 0.25, 1.0, 0.25)
	_streams["splat"] = _make(0.5, func(t, _i): return (_noise() * 0.6 + sin(TAU * (160.0 - t * 160.0) * t) * 0.5) * _env(t, 0.5, 7.0) * 0.4, 0.06)
	_streams["pickup"] = _make(0.45, func(t, _i): return _bell(t, [784.0, 988.0, 1175.0], 0.1) * 0.6, 0.5)
	_streams["capture"] = _make(1.0, func(t, _i): return _bell(t, [523.0, 659.0, 784.0, 1047.0], 0.12) * 0.7, 0.5)
	_streams["drop"] = _make(0.25, func(t, _i): return sin(TAU * (420.0 - t * 900.0) * t) * _env(t, 0.25, 12.0) * 0.25, 1.0, 0.3)
	_streams["splash"] = _make(0.8, func(t, _i): return (_noise() * _env(t, 0.8, 4.5) * 0.7 + sin(TAU * (150.0 - t * 90.0) * t) * _env(t, 0.8, 8.0) * 0.3) * minf(1.0, t * 30.0) * 0.55, 0.12)
	_streams["stroke"] = _make(0.45, func(t, _i): return _noise() * sin(t * PI / 0.45) * 0.4, 0.05, 0.3)
	_streams["bubble"] = _make(0.1, func(t, _i): return sin(TAU * (350.0 + t * 3000.0) * t) * sin(t * PI / 0.1) * 0.12, 1.0, 0.15)
	_streams["slide"] = _make(0.5, func(t, _i): return _noise() * sin(t * PI / 0.5) * 0.2, 0.04, 0.25)
	_streams["step_snow"] = _make(0.11, func(t, _i): return _noise() * _env(t, 0.11, 30.0) * minf(1.0, t * 300.0) * 0.5, 0.1, 0.18)
	_streams["step_ice"] = _make(0.08, func(t, _i): return (sin(TAU * 1100.0 * t) * 0.3 + _noise() * 0.3) * _env(t, 0.08, 45.0) * 0.35, 0.35, 0.15)
	_streams["empty"] = _make(0.06, func(t, _i): return sin(TAU * 600.0 * t) * _env(t, 0.06, 50.0), 0.5, 0.15)
	_streams["glide"] = _make(0.8, func(t, _i): return _noise() * sin(t * PI / 0.8) * 0.3 + _bell(t, [1568.0, 2093.0], 0.25) * 0.5, 0.3, 0.25)
	_streams["swing"] = _make(0.22, func(t, _i): return _noise() * sin(t * PI / 0.22), 0.12, 0.3)
	_streams["bonk"] = _make(0.18, func(t, _i): return (sin(TAU * (240.0 - t * 400.0) * t) + _noise() * 0.3) * _env(t, 0.18, 18.0), 0.4, 0.4)
	_streams["jingle"] = _make(1.0, func(t, _i): return _bell(t, [1319.0, 1319.0, 1319.0, 1568.0, 1047.0], 0.09) * 0.5, 0.5)
	_streams["start"] = _make(1.2, func(t, _i): return _bell(t, [659.0, 659.0, 659.0, 523.0, 784.0], 0.15) * 0.6, 0.5)
	# Web plays sounds as browser-side samples (no per-frame mixing, so no crackle); register them up front.
	if OS.has_feature("web"):
		for st in _streams.values():
			AudioServer.register_stream_as_sample(st)


# Set by the match: world positions of players the room is watching on screen.
var listener_source := Callable()


# Quieter with distance from the nearest on-screen player; full volume up close.
func play_at(sound: String, pos: Vector3, pitch := 1.0, volume_db := 0.0) -> void:
	var listeners: Array = listener_source.call() if listener_source.is_valid() else []
	if listeners.is_empty():
		play(sound, pitch, volume_db - OVERVIEW_DB)
		return
	var d := INF
	for l in listeners:
		d = minf(d, pos.distance_to(l))
	var falloff := 0.0 if d <= NEAR_DIST else 20.0 * log(d / NEAR_DIST) / log(10.0)
	if falloff > MAX_FALLOFF_DB:
		return
	play(sound, pitch, volume_db - falloff)


func play(sound: String, pitch := 1.0, volume_db := 0.0) -> void:
	if not _streams.has(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound]
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.volume_db = volume_db
	p.play()


# lowpass is a one-pole smoothing factor: 1.0 = unfiltered, smaller = darker and softer.
# Output is normalised to peak so filtering doesn't change loudness.
func _make(length: float, gen: Callable, lowpass := 1.0, peak := 0.4) -> AudioStreamWAV:
	var n := int(length * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var y := 0.0
	var mx := 0.0001
	for i in n:
		var t := float(i) / RATE
		y += (float(gen.call(t, i)) - y) * lowpass
		buf[i] = y * minf(1.0, t * 400.0)
		mx = maxf(mx, absf(buf[i]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i] / mx * peak, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


func _noise() -> float:
	return randf_range(-1.0, 1.0)


func _env(t: float, length: float, decay: float) -> float:
	return exp(-t * decay) * clampf((length - t) * 50.0, 0.0, 1.0)



# Sequence of decaying bell notes, each `step` seconds apart.
func _bell(t: float, notes: Array, step: float) -> float:
	var v := 0.0
	for k in notes.size():
		var nt := t - k * step
		if nt >= 0.0:
			var f: float = notes[k]
			v += (sin(TAU * f * nt) + 0.15 * sin(TAU * f * 2.0 * nt)) * exp(-nt * 7.0) * 0.3
	return v
