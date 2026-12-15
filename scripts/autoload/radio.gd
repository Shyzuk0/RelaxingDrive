extends Node
## Rádio (autoload "Radio"). Sdílí ho auto i rádio v domě.
## Stanice se načítají z res://resources/radio_stations/*.tres.
## Když stanice nemá skladby, hraje jednoduchou generovanou ambient hudbu,
## takže hra zní i bez jediného zvukového souboru.

const RadioStation := preload("res://scripts/radio/radio_station.gd")

signal station_changed(station: RadioStation, is_on: bool)

const STATIONS_DIR := "res://resources/radio_stations"
const MIX_RATE := 22050.0
const STATIC_SECONDS := 0.35
const AUDIO_EXTENSIONS := ["ogg", "mp3", "wav"]
## Akordy pro stanici bez vlastních akordů (Am F C G).
const DEFAULT_CHORDS := [
	[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62],
]

var stations: Array[RadioStation] = []
var current := 0
var is_on := false

var _music: AudioStreamPlayer
var _synth: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _use_synth := true
var _t := 0.0
var _phases: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _static_left := 0.0
var _midi_hz := PackedFloat32Array()
var _track_cache := {}
var _chord_idx := -1
var _chord: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_midi_hz.resize(128)
	for n in 128:
		_midi_hz[n] = 440.0 * pow(2.0, (n - 69) / 12.0)
	_load_stations()

	_music = AudioStreamPlayer.new()
	add_child(_music)
	_music.finished.connect(_on_track_finished)

	_synth = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.3
	_synth.stream = gen
	add_child(_synth)


func current_station() -> RadioStation:
	return stations[current]


func toggle() -> void:
	set_on(not is_on)


func set_on(on: bool) -> void:
	is_on = on
	if on:
		_static_left = STATIC_SECONDS
	_apply()


func next_station() -> void:
	_switch(1)


func prev_station() -> void:
	_switch(-1)


func _switch(direction: int) -> void:
	current = wrapi(current + direction, 0, stations.size())
	is_on = true
	_static_left = STATIC_SECONDS
	_chord = []
	_apply()


func _apply() -> void:
	_music.stop()
	if not is_on:
		_synth.stop()
		_playback = null
		station_changed.emit(current_station(), false)
		return
	if not _synth.playing:
		_synth.play()
		_playback = _synth.get_stream_playback()
	var st := current_station()
	var tracks := _tracks_for(st)
	_use_synth = tracks.is_empty()
	if not _use_synth:
		_music.stream = tracks[randi() % tracks.size()]
		_music.volume_db = linear_to_db(maxf(st.volume, 0.001))
		_music.play()
	station_changed.emit(st, true)


func _on_track_finished() -> void:
	if is_on and not _use_synth:
		var tracks := _tracks_for(current_station())
		_music.stream = tracks[randi() % tracks.size()]
		_music.play()


func _process(_delta: float) -> void:
	if _playback:
		_fill_buffer()


# --- Načítání ---------------------------------------------------------------

func _load_stations() -> void:
	if DirAccess.dir_exists_absolute(STATIONS_DIR):
		for file in ResourceLoader.list_directory(STATIONS_DIR):
			if file.ends_with(".tres") or file.ends_with(".res"):
				var st := load(STATIONS_DIR.path_join(file)) as RadioStation
				if st:
					stations.append(st)
	stations.sort_custom(func(a: RadioStation, b: RadioStation) -> bool:
		return a.frequency_mhz < b.frequency_mhz)
	if stations.is_empty():
		var st := RadioStation.new()
		st.station_name = "Záložní vlna"
		stations.append(st)


func _tracks_for(st: RadioStation) -> Array[AudioStream]:
	if not st.tracks.is_empty() or st.tracks_folder.is_empty():
		return st.tracks
	if _track_cache.has(st):
		return _track_cache[st]
	var found: Array[AudioStream] = []
	if DirAccess.dir_exists_absolute(st.tracks_folder):
		for file in ResourceLoader.list_directory(st.tracks_folder):
			if file.get_extension().to_lower() in AUDIO_EXTENSIONS:
				var stream := load(st.tracks_folder.path_join(file)) as AudioStream
				if stream:
					found.append(stream)
	_track_cache[st] = found
	return found


# --- Procedurální placeholder hudba ----------------------------------------

func _fill_buffer() -> void:
	var st := current_station()
	var dt := 1.0 / MIX_RATE
	for i in _playback.get_frames_available():
		var s := _synth_sample(st, dt) if _use_synth else 0.0
		if _static_left > 0.0:
			var k := clampf(_static_left / STATIC_SECONDS, 0.0, 1.0)
			s = lerpf(s, randf_range(-0.2, 0.2), k)
			_static_left -= dt
		_playback.push_frame(Vector2(s, s))
		_t += dt


func _synth_sample(st: RadioStation, dt: float) -> float:
	var chords: Array = st.chords if not st.chords.is_empty() else DEFAULT_CHORDS
	var chord_len := maxf(st.chord_seconds, 0.5)
	var idx := int(_t / chord_len) % chords.size()
	if idx != _chord_idx or _chord.is_empty():
		_chord_idx = idx
		_chord = Array(chords[idx])
	var chord := _chord
	var local := fmod(_t, chord_len)
	var env := minf(local / 0.8, 1.0) * minf((chord_len - local) / 0.8, 1.0)

	var s := 0.0
	for v in mini(chord.size(), 4):
		var f := _midi_hz[clampi(chord[v], 0, 127)]
		_phases[v] = fmod(_phases[v] + TAU * f * dt, TAU)
		var ph := _phases[v]
		s += (sin(ph) + st.brightness * 0.35 * sin(ph * 2.0)) * 0.07
	s *= env

	if st.arp_interval > 0.0:
		var step := int(_t / st.arp_interval)
		var note: int = clampi(chord[step % chord.size()] + 12, 0, 127)
		var at := fmod(_t, st.arp_interval)
		_phases[4] = fmod(_phases[4] + TAU * _midi_hz[note] * dt, TAU)
		s += sin(_phases[4]) * exp(-at * 5.0) * 0.05 * (0.5 + st.brightness)
	return s * st.volume * 1.6
