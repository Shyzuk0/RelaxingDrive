extends Node
## Zvuky přírody generované za běhu (žádné soubory): jemný vítr,
## ve dne ptáci, v noci cvrčci. Hraje na sběrnici "Ambience".

const MIX_RATE := 16000.0

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _wind_lp := 0.0
var _wind_lp2 := 0.0
# Ptáci: zbývající délka trylku, fáze, frekvence a její změna.
var _bird_left := 0.0
var _bird_phase := 0.0
var _bird_freq := 3000.0
var _bird_sweep := 0.0
var _bird_wait := 1.0
var _bird_pan := 0.5
var _cricket_phase := 0.0


func _ready() -> void:
	_rng.randomize()
	_player = AudioStreamPlayer.new()
	_player.bus = "Ambience"
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.25
	_player.stream = gen
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback()


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var day := Clock.get_daylight()
	var night := 1.0 - day
	var dt := 1.0 / MIX_RATE
	for i in _playback.get_frames_available():
		# Vítr: dvakrát vyhlazený šum s pomalou vlnou síly.
		var gust := 0.6 + 0.4 * sin(_t * 0.23) * sin(_t * 0.071)
		_wind_lp += (_rng.randf_range(-1.0, 1.0) - _wind_lp) * 0.02
		_wind_lp2 += (_wind_lp - _wind_lp2) * 0.05
		var l := _wind_lp2 * 0.5 * gust
		var r := l

		# Ptáci (ve dne)
		if _bird_left > 0.0:
			_bird_left -= dt
			_bird_freq += _bird_sweep * dt
			_bird_phase = fmod(_bird_phase + TAU * _bird_freq * dt, TAU)
			var env := sin(clampf(_bird_left / 0.12, 0.0, 1.0) * PI)
			var b := sin(_bird_phase) * env * 0.05 * day
			l += b * (1.0 - _bird_pan)
			r += b * _bird_pan
		else:
			_bird_wait -= dt
			if _bird_wait <= 0.0:
				_start_chirp()

		# Cvrčci (v noci): vysoký tón v rychlých pulzech.
		if night > 0.05:
			_cricket_phase = fmod(_cricket_phase + TAU * 4400.0 * dt, TAU)
			var pulse := maxf(sin(_t * TAU * 28.0), 0.0)
			var group := maxf(sin(_t * TAU * 0.9), 0.0)
			var c := sin(_cricket_phase) * pulse * group * 0.012 * night
			l += c
			r += c * 0.7
		_playback.push_frame(Vector2(l, r))
		_t += dt


func _start_chirp() -> void:
	_bird_left = _rng.randf_range(0.06, 0.14)
	_bird_freq = _rng.randf_range(2400.0, 4200.0)
	_bird_sweep = _rng.randf_range(-9000.0, 9000.0)
	_bird_pan = _rng.randf()
	# Občas rychlá série tónů, občas delší pauza.
	_bird_wait = _rng.randf_range(0.05, 0.15) if _rng.randf() < 0.6 else _rng.randf_range(1.0, 4.0)
