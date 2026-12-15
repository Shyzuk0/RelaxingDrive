extends AudioStreamPlayer3D
## Drobné zvuky auta generované za běhu: klakson (podrž), tikání blinkru
## a cvaknutí přepínačů. Sběrnice "Effects".

const MIX_RATE := 22050.0

var horn := false
## Výška klaksonu (každé auto trochu jiná).
var horn_pitch := 1.0

var _playback: AudioStreamGeneratorPlayback
var _horn_vol := 0.0
var _ph1 := 0.0
var _ph2 := 0.0
var _click := 0.0
var _click_pitch := 1.0
var _click_phase := 0.0


func _ready() -> void:
	bus = "Effects"
	unit_size = 6.0
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.12
	stream = gen
	play()
	_playback = get_stream_playback()


## Tik blinkru (`high` = tik, jinak tak).
func tick(high: bool) -> void:
	_click = 1.0
	_click_pitch = 1.0 if high else 0.75


func switch_click() -> void:
	_click = 0.7
	_click_pitch = 1.4


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var dt := 1.0 / MIX_RATE
	var f1 := 410.0 * horn_pitch
	var f2 := 515.0 * horn_pitch
	for i in _playback.get_frames_available():
		_horn_vol = move_toward(_horn_vol, 1.0 if horn else 0.0, 0.0025)
		var s := 0.0
		if _horn_vol > 0.0:
			_ph1 = fmod(_ph1 + f1 * dt, 1.0)
			_ph2 = fmod(_ph2 + f2 * dt, 1.0)
			# Měkký "čtverec" – dvoutónový klakson, ne moc ostrý.
			var a := clampf(sin(_ph1 * TAU) * 3.0, -1.0, 1.0)
			var b := clampf(sin(_ph2 * TAU) * 3.0, -1.0, 1.0)
			s += (a + b) * 0.09 * _horn_vol
		if _click > 0.001:
			_click_phase = fmod(_click_phase + 1800.0 * _click_pitch * dt, 1.0)
			s += sin(_click_phase * TAU) * _click * 0.25
			_click *= 0.992
		_playback.push_frame(Vector2.ONE * s)
