extends AudioStreamPlayer3D
## Tichý, klidný zvuk motoru generovaný za běhu. Výška tónu podle otáček
## z převodovky (`rpm`), hlasitost podle plynu. Navíc krátké "cvaknutí"
## při zařazení a skřípění při řazení bez spojky. Sběrnice "Effects".

const MIX_RATE := 11025.0

## 0..1 – jak moc se šlape na plyn.
var throttle := 0.0
## Rychlost v m/s (jen pro šum větru/pneumatik).
var speed := 0.0
## Otáčky motoru (z drivetrain.gd).
var rpm := 0.0
var running := false

var _playback: AudioStreamGeneratorPlayback
var _phase := 0.0
var _rpm_smooth := 0.0
var _noise_lp := 0.0
var _volume := 0.0
var _clunk := 0.0
var _grind := 0.0
var _grind_phase := 0.0


func _ready() -> void:
	bus = "Effects"
	unit_size = 8.0
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.15
	stream = gen
	play()
	_playback = get_stream_playback()


## Krátké mechanické cvaknutí (zařazení, nastartování).
func clunk(strength := 1.0) -> void:
	_clunk = maxf(_clunk, strength)


## Skřípění převodovky.
func grind() -> void:
	_grind = 1.0


func _process(delta: float) -> void:
	if _playback == null:
		return
	_rpm_smooth = lerpf(_rpm_smooth, rpm, 1.0 - exp(-10.0 * delta))
	var target_vol := (0.45 + throttle * 0.55) if running else 0.0
	var dt := 1.0 / MIX_RATE
	# Čtyřválec: zapalování 2× za otáčku.
	var base := maxf(_rpm_smooth, 0.0) / 60.0 * 2.0
	for i in _playback.get_frames_available():
		_volume = lerpf(_volume, target_vol, 0.0006)
		_phase = fmod(_phase + TAU * base * dt, TAU)
		_noise_lp += (randf_range(-1.0, 1.0) - _noise_lp) * 0.1
		var s := sin(_phase) * 0.5 + sin(_phase * 2.0) * 0.22 + sin(_phase * 0.5) * 0.18
		s += _noise_lp * (0.12 + throttle * 0.1)
		s *= 0.12 * _volume
		if _clunk > 0.001:
			s += randf_range(-1.0, 1.0) * _clunk * 0.18
			_clunk *= 0.993
		if _grind > 0.001:
			_grind_phase = fmod(_grind_phase + TAU * 900.0 * dt, TAU)
			s += (sin(_grind_phase) * 0.5 + randf_range(-0.6, 0.6)) * _grind * 0.12
			_grind *= 0.9995
		_playback.push_frame(Vector2.ONE * s)
