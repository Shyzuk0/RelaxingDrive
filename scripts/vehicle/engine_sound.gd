extends AudioStreamPlayer3D
## Tichý, klidný zvuk motoru generovaný za běhu. Výška tónu podle rychlosti
## a plynu. Hraje na sběrnici "Effects".

const MIX_RATE := 11025.0

## 0..1 – jak moc se šlape na plyn.
var throttle := 0.0
## Rychlost v m/s.
var speed := 0.0
var running := false

var _playback: AudioStreamGeneratorPlayback
var _phase := 0.0
var _rpm := 0.0
var _noise_lp := 0.0
var _volume := 0.0


func _ready() -> void:
	bus = "Effects"
	unit_size = 8.0
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.15
	stream = gen
	play()
	_playback = get_stream_playback()


func _process(delta: float) -> void:
	if _playback == null:
		return
	# Jednoduchá "převodovka": otáčky rostou s rychlostí a při řazení klesnou.
	var gear_speed := fmod(absf(speed), 9.0) / 9.0
	var target_rpm := 0.2 + gear_speed * 0.6 + throttle * 0.2
	_rpm = lerpf(_rpm, target_rpm, 1.0 - exp(-4.0 * delta))
	var target_vol := (0.5 + throttle * 0.5) if running else 0.0
	var dt := 1.0 / MIX_RATE
	var base := 38.0 + _rpm * 70.0
	for i in _playback.get_frames_available():
		_volume = lerpf(_volume, target_vol, 0.0005)
		_phase = fmod(_phase + TAU * base * dt, TAU)
		_noise_lp += (randf_range(-1.0, 1.0) - _noise_lp) * 0.1
		var s := sin(_phase) * 0.5 + sin(_phase * 2.0) * 0.25 + sin(_phase * 3.0) * 0.1
		s += _noise_lp * 0.15
		_playback.push_frame(Vector2.ONE * s * 0.12 * _volume)
