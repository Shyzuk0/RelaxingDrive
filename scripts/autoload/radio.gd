extends Node
## Rádio a kazeťák (autoload "Radio"). Sdílí ho auto i rádio v domě.
##
## Stanice se načítají z res://resources/radio_stations/*.tres. Každá stanice
## "vysílá pořád": když přeladíš pryč a vrátíš se, skladba mezitím běžela dál.
## Mezi skladbami občas promluví moderátor (čas, počasí, roční období, znělka).
## Noční stanice vysílá jen v noci, místní stanice se chytají jen v okolí
## (u vody, v kopcích) – jinak je slyšet šum.
##
## Kazety: sbírají se ve světě (Radio.add_to_collection), v autě se pouští
## klávesou K. Gramofon v domě hraje ze stejné sbírky (desky + kazety).
## Sbírka se ukládá do user://collection.cfg.
##
## Když stanice nemá skladby, hraje jednoduchou generovanou hudbu (záloha).

const RadioStation := preload("res://scripts/radio/radio_station.gd")

signal station_changed(station: RadioStation, is_on: bool)
## Text pro displej / HUD ("" = nic nehraje).
signal now_playing_changed(text: String)
## Změnila se sbírka kazet a desek.
signal collection_changed

enum Source { RADIO, CASSETTE }

const STATIONS_DIR := "res://resources/radio_stations"
const MUSIC_DIR := "res://assets/music"
const TITLES_PATH := "res://assets/radio/tracks.json"
const COLLECTION_PATH := "user://collection.cfg"
const SFX := "res://assets/sfx/"
const MIX_RATE := 22050.0
const STATIC_SECONDS := 0.35
const AUDIO_EXTENSIONS := ["ogg", "mp3", "wav"]
const WEATHER_KEYS := ["clear", "fog", "rain", "storm", "snow", "after_rain"]
const SEASON_KEYS := ["spring", "summer", "autumn", "winter"]
## Slova v názvu souboru, podle kterých sezónní stanice vybírá skladby.
const SEASON_WORDS := [
	["spring", "blossom", "bloom", "petals", "garden"],
	["summer", "hammock", "lemonade", "picnic", "palm"],
	["autumn", "leaves", "amber"],
	["winter", "snow", "fireplace"],
]
const WEATHER_WORDS := {"rain": ["rain", "puddles", "showers"], "fog": ["mist", "fog"]}
## Kategorie "pro radost" – moderátor je občas zamíchá mezi běžné hlášky.
const FUN_CATEGORIES := ["traffic", "tip", "greeting", "story"]
## Akordy pro stanici bez vlastních akordů (Am F C G).
const DEFAULT_CHORDS := [
	[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62],
]

var stations: Array[RadioStation] = []
var current := 0
var is_on := false
var source: Source = Source.RADIO
## Síla signálu aktuální stanice 0..1.
var signal_strength := 1.0
## Sbírka: id -> {"title", "path", "kind" ("cassette"/"record")}
var collection_catalog := {}
## Id, které hráč vlastní (pořadí = pořadí nalezení).
var owned: Array[String] = []
var cassette_id := ""

var _music: AudioStreamPlayer
var _static: AudioStreamPlayer
var _hiss: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _synth: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _use_synth := false
var _titles := {}
var _track_cache := {}
var _dj_cache := {}
## Stav vysílání každé stanice: {"queue": Array, "idx": int, "path": String,
## "is_dj": bool, "started": float (s), "length": float, "last_hour": int, "last_weather": int}
var _broadcast := {}
var _in_vehicle := false
var _signal_timer := 0.0
var _now_text := ""
var _wow_t := 0.0
var _off_air := false
# Záložní syntéza
var _t := 0.0
var _phases: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _static_left := 0.0
var _midi_hz := PackedFloat32Array()
var _chord_idx := -1
var _chord: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_midi_hz.resize(128)
	for n in 128:
		_midi_hz[n] = 440.0 * pow(2.0, (n - 69) / 12.0)
	_load_titles()
	_load_stations()
	_load_catalog()
	_load_collection()

	_music = _make_player("Music")
	_music.finished.connect(_on_item_finished)
	_static = _make_player("Music", _loop(SFX + "radio_static_loop.ogg"))
	_hiss = _make_player("Music", _loop(SFX + "tape_hiss_loop.ogg"))
	_fx = _make_player("Effects")

	_synth = _make_player("Music")
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.3
	_synth.stream = gen

	GameEvents.player_vehicle_changed.connect(func(v: bool) -> void: _in_vehicle = v)


func _make_player(bus: String, stream: AudioStream = null) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.stream = stream
	add_child(p)
	return p


func _loop(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStream
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	return s


# --- Ovládání ----------------------------------------------------------------

func current_station() -> RadioStation:
	return stations[current]


func toggle() -> void:
	set_on(not is_on)


func set_on(on: bool) -> void:
	is_on = on
	_click()
	if on:
		_static_left = STATIC_SECONDS
	_apply()


func next_station() -> void:
	_switch(1)


func prev_station() -> void:
	_switch(-1)


func set_station(index: int) -> void:
	current = wrapi(index, 0, stations.size())
	source = Source.RADIO
	is_on = true
	_static_left = STATIC_SECONDS
	_apply()


func _switch(direction: int) -> void:
	if source == Source.CASSETTE:
		# Přeladění vysune kazetu a vrátí rádio.
		source = Source.RADIO
		_play_sfx("cassette_out")
	else:
		current = wrapi(current + direction, 0, stations.size())
	is_on = true
	_static_left = STATIC_SECONDS
	_chord = []
	_click()
	_apply()


## Vloží kazetu (id ze sbírky) do přehrávače v autě.
func insert_cassette(id: String) -> void:
	if not owned.has(id):
		return
	cassette_id = id
	source = Source.CASSETTE
	is_on = true
	_play_sfx("cassette_in")
	_apply()


func eject_cassette() -> void:
	if source != Source.CASSETTE:
		return
	_play_sfx("cassette_out")
	source = Source.RADIO
	cassette_id = ""
	_apply()


## K v autě: další kazeta → … → vysunout (zpět rádio).
func next_cassette() -> void:
	var tapes := owned_of_kind("cassette")
	if tapes.is_empty():
		GameEvents.toast("Nemáš žádnou kazetu. Hledej je podél cest.")
		return
	if source != Source.CASSETTE:
		insert_cassette(tapes[0])
		return
	var i := tapes.find(cassette_id)
	if i == -1 or i == tapes.size() - 1:
		eject_cassette()
	else:
		_play_sfx("cassette_out")
		insert_cassette(tapes[i + 1])


func source_label() -> String:
	return _now_text


# --- Sbírka -----------------------------------------------------------------

func owned_of_kind(kind: String) -> Array[String]:
	var res: Array[String] = []
	for id in owned:
		if collection_catalog.has(id) and (kind.is_empty() or collection_catalog[id]["kind"] == kind):
			res.append(id)
	return res


func has_item(id: String) -> bool:
	return owned.has(id)


func item_title(id: String) -> String:
	return collection_catalog[id]["title"] if collection_catalog.has(id) else id


func item_stream(id: String) -> AudioStream:
	if not collection_catalog.has(id):
		return null
	return load(collection_catalog[id]["path"]) as AudioStream


## Přidá kazetu/desku do sbírky (např. po sebrání ve světě).
func add_to_collection(id: String) -> void:
	if owned.has(id) or not collection_catalog.has(id):
		return
	owned.append(id)
	_save_collection()
	collection_changed.emit()
	if GameEvents.has_signal("cassette_found"):
		GameEvents.cassette_found.emit(id, item_title(id))


func _load_catalog() -> void:
	if not DirAccess.dir_exists_absolute(MUSIC_DIR):
		return
	for file in ResourceLoader.list_directory(MUSIC_DIR):
		if file.get_extension().to_lower() not in AUDIO_EXTENSIONS:
			continue
		var id := file.get_basename()
		var path := MUSIC_DIR.path_join(file)
		collection_catalog[id] = {
			"title": _titles.get(path, id.capitalize()),
			"path": path,
			"kind": "record" if id.begins_with("deska_") else "cassette",
		}


func _load_collection() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(COLLECTION_PATH) == OK:
		for id in cfg.get_value("collection", "owned", []):
			if collection_catalog.has(id) and not owned.has(id):
				owned.append(id)
	# Desky jsou doma od začátku.
	for id: String in collection_catalog:
		if collection_catalog[id]["kind"] == "record" and not owned.has(id):
			owned.append(id)


func _save_collection() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("collection", "owned", owned)
	cfg.save(COLLECTION_PATH)


# --- Přehrávání ---------------------------------------------------------------

func _apply() -> void:
	_music.stop()
	_hiss.stop()
	_music.pitch_scale = 1.0
	if not is_on:
		_static.stop()
		_synth.stop()
		_playback = null
		_set_now("")
		station_changed.emit(current_station(), false)
		return
	if source == Source.CASSETTE:
		_static.stop()
		_synth.stop()
		_playback = null
		_music.stream = item_stream(cassette_id)
		_music.volume_db = -2.0
		_music.play()
		if _hiss.stream:
			_hiss.volume_db = -20.0
			_hiss.play()
		_set_now("▣ Kazeta: %s" % item_title(cassette_id))
		station_changed.emit(current_station(), true)
		return

	var st := current_station()
	_use_synth = _tracks_for(st).is_empty()
	if _use_synth:
		if not _synth.playing:
			_synth.play()
			_playback = _synth.get_stream_playback()
	else:
		_synth.stop()
		_playback = null
		_tune_in(st)
	if _static.stream and not _static.playing:
		_static.play()
	_update_signal(true)
	station_changed.emit(st, true)


## Naladí stanici: když skladba "mezitím" ještě běží, pokračuje od místa, kde je.
func _tune_in(st: RadioStation) -> void:
	_off_air = not _is_broadcasting(st)
	if _off_air:
		_music.stop()
		_update_now_text()
		return
	var b: Dictionary = _state(st)
	var now := Time.get_ticks_msec() / 1000.0
	if not b["path"].is_empty() and not b["is_dj"] and now - b["started"] < b["length"] - 2.0:
		_music.stream = load(b["path"])
		_music.volume_db = _station_db(st)
		_music.play(now - b["started"])
	else:
		_play_next(st, false)
	_update_now_text()


func _state(st: RadioStation) -> Dictionary:
	if not _broadcast.has(st):
		_broadcast[st] = {"queue": [], "idx": 0, "path": "", "is_dj": false, "started": 0.0,
				"length": 0.0, "last_hour": -1, "last_weather": -1, "last_track": ""}
	return _broadcast[st]


func _play_next(st: RadioStation, allow_dj := true) -> void:
	var b: Dictionary = _state(st)
	var dj_path := ""
	if allow_dj and not b["is_dj"] and randf() < st.dj_chance:
		dj_path = _pick_dj(st, b)
	var path := dj_path
	if path.is_empty():
		path = _next_track_path(st, b)
	if path.is_empty():
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	b["path"] = path
	b["is_dj"] = not dj_path.is_empty()
	b["started"] = Time.get_ticks_msec() / 1000.0
	b["length"] = stream.get_length()
	if not b["is_dj"]:
		b["last_track"] = path
	_music.stream = stream
	_music.volume_db = _station_db(st) + (1.5 if b["is_dj"] else 0.0)
	_music.play()
	_update_now_text()


func _next_track_path(st: RadioStation, b: Dictionary) -> String:
	var tracks := _track_paths(st)
	if tracks.is_empty():
		return ""
	var queue: Array = b["queue"]
	if b["idx"] >= queue.size():
		# Zamíchat, ale ať nezačne stejnou skladbou, jakou právě skončila.
		queue = tracks.duplicate()
		queue.shuffle()
		if queue.size() > 1 and queue[0] == b["last_track"]:
			queue.append(queue.pop_front())
		b["queue"] = queue
		b["idx"] = 0
	if st.seasonal:
		# Přednost skladbám, které sedí k období/počasí (pokud nějaká zbývá ve frontě).
		var words: Array = SEASON_WORDS[int(Weather.season)].duplicate()
		var wkey: String = WEATHER_KEYS[int(Weather.state)]
		if WEATHER_WORDS.has(wkey):
			words.append_array(WEATHER_WORDS[wkey])
		if randf() < 0.7:
			for j in range(b["idx"], queue.size()):
				var file := String(queue[j]).get_file()
				if words.any(func(w: String) -> bool: return file.contains(w)):
					var tmp = queue[b["idx"]]
					queue[b["idx"]] = queue[j]
					queue[j] = tmp
					break
	var p: String = queue[b["idx"]]
	b["idx"] += 1
	return p


func _on_item_finished() -> void:
	if not is_on:
		return
	if source == Source.CASSETTE:
		# Auto-reverse: kazeta hraje pořád dokola.
		_music.play()
		return
	var st := current_station()
	if not _use_synth and not _off_air:
		_play_next(st)


func _station_db(st: RadioStation) -> float:
	return linear_to_db(maxf(st.volume / 0.6, 0.001)) - 3.0


func _set_now(text: String) -> void:
	if text != _now_text:
		_now_text = text
		now_playing_changed.emit(text)


func _update_now_text() -> void:
	if not is_on or source != Source.RADIO:
		return
	var st := current_station()
	var text := "♪  %s" % st.get_label()
	if _off_air:
		text += "  ·  vysílá od soumraku do svítání"
	elif signal_strength < 0.15:
		text += "  ·  jen šum"
	else:
		var b: Dictionary = _state(st)
		if b["is_dj"]:
			text += "  ·  moderátor"
		elif not b["path"].is_empty():
			text += "  ·  %s" % _titles.get(b["path"], b["path"].get_file().get_basename())
		if signal_strength < 0.6:
			text += "  ·  slabý signál"
	_set_now(text)


# --- Moderátor -------------------------------------------------------------------

func _pick_dj(st: RadioStation, b: Dictionary) -> String:
	var clips := _dj_clips(st)
	if clips.is_empty():
		return ""
	var hour := floori(Clock.time)
	var weather := int(Weather.state)
	var cats: Array[String] = []
	if hour != b["last_hour"] and Clock.time - hour < 0.35:
		cats.append("hour_%02d" % hour)
		b["last_hour"] = hour
	elif weather != b["last_weather"] and not (b["last_weather"] == -1 and weather == 0):
		cats.append("weather_" + WEATHER_KEYS[weather])
	b["last_weather"] = weather
	if cats.is_empty():
		var r := randf()
		if r < 0.3 and not b["last_track"].is_empty():
			cats.append("back_" + String(b["last_track"]).get_file().get_basename())
		elif r < 0.55:
			cats.append("time_" + _period())
		elif r < 0.7:
			cats.append("season_" + SEASON_KEYS[int(Weather.season)])
		elif r < 0.78:
			cats.append("weather_" + WEATHER_KEYS[weather])
		else:
			cats.append(FUN_CATEGORIES[randi() % FUN_CATEGORIES.size()])
		cats.append("ident")
	for c in cats:
		if clips.has(c):
			var arr: Array = clips[c]
			return arr[randi() % arr.size()]
	return ""


func _period() -> String:
	var h := Clock.time
	if h >= 5.0 and h < 10.0:
		return "morning"
	if h >= 10.0 and h < 14.0:
		return "noon"
	if h >= 14.0 and h < 18.0:
		return "afternoon"
	if h >= 18.0 and h < 21.5:
		return "evening"
	return "night"


## Hlášky moderátora: kategorie -> pole cest. Kategorie = název bez "_<číslo>".
func _dj_clips(st: RadioStation) -> Dictionary:
	if _dj_cache.has(st):
		return _dj_cache[st]
	var res := {}
	var folder := st.get_dj_folder()
	if not folder.is_empty() and DirAccess.dir_exists_absolute(folder):
		for file in ResourceLoader.list_directory(folder):
			if file.get_extension().to_lower() not in AUDIO_EXTENSIONS:
				continue
			var base := file.get_basename()
			var cut := base.rfind("_")
			var cat := base.substr(0, cut) if cut > 0 and base.substr(cut + 1).is_valid_int() else base
			if not res.has(cat):
				res[cat] = []
			res[cat].append(folder.path_join(file))
	_dj_cache[st] = res
	return res


# --- Signál ------------------------------------------------------------------------

func _is_broadcasting(st: RadioStation) -> bool:
	return not st.night_only or Clock.get_daylight() < 0.35


func _listener_pos() -> Variant:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else null


## 0..1 – jak dobře je stanice slyšet na místě, kde hráč je.
func compute_signal(st: RadioStation) -> float:
	if not st.is_local:
		return 1.0
	var pos = _listener_pos()
	if pos == null:
		return 0.0
	var p: Vector3 = pos
	var s := 0.0
	var world := get_tree().get_first_node_in_group("world")
	if not st.home_biomes.is_empty():
		s = maxf(s, _biome_fraction(world, st.home_biomes, p))
	if st.tower_range > 0.0:
		s = maxf(s, 1.0 - smoothstep(st.tower_range * 0.5, st.tower_range, p.distance_to(st.tower_position)))
	if st.altitude_full > st.altitude_min:
		s = maxf(s, smoothstep(st.altitude_min, st.altitude_full, p.y))
	return clampf(s, 0.0, 1.0)


func _biome_fraction(world: Node, biomes: PackedStringArray, p: Vector3) -> float:
	var hits := 0.0
	var samples := [Vector2.ZERO, Vector2(90, 0), Vector2(-90, 0), Vector2(0, 90), Vector2(0, -90)]
	for o: Vector2 in samples:
		var b := _biome_at(world, p.x + o.x, p.z + o.y)
		if b in biomes:
			hits += 2.0 if o == Vector2.ZERO else 1.0
	return clampf(hits / 4.0, 0.0, 1.0)


## Biom na místě; když ho svět neumí, odhad z jezírka a výšky.
func _biome_at(world: Node, x: float, z: float) -> String:
	if world and world.has_method("biome_at"):
		return world.biome_at(x, z)
	var w := get_tree().current_scene.get_node_or_null("World") if get_tree().current_scene else null
	if w == null:
		return ""
	if "lake_center" in w and Vector2(x, z).distance_to(w.lake_center) < 110.0:
		return "lake"
	if w.has_method("height_at") and w.height_at(x, z) > 12.0:
		return "mountain"
	return "meadow"


func _update_signal(instant := false) -> void:
	if not is_on or source != Source.RADIO:
		return
	var st := current_station()
	var target := compute_signal(st)
	signal_strength = target if instant else lerpf(signal_strength, target, 0.35)
	# Noční stanice: rozjede se / utichne podle času.
	var off := not _is_broadcasting(st)
	if off != _off_air and not _use_synth:
		_off_air = off
		if off:
			_music.stop()
		else:
			_play_next(st)
	var s := 0.0 if _off_air else signal_strength
	# Mírné "dýchání" signálu na hraně dosahu.
	if s > 0.05 and s < 0.85:
		s = clampf(s + randf_range(-0.12, 0.12), 0.0, 1.0)
	var music_lin := smoothstep(0.08, 0.5, s)
	if not _use_synth and not _off_air:
		_music.volume_db = _station_db(st) + linear_to_db(maxf(music_lin, 0.0005)) \
				+ (1.5 if _state(st)["is_dj"] else 0.0)
	_static.volume_db = linear_to_db(maxf(pow(1.0 - s, 1.6) * 0.55, 0.0005)) - 6.0
	_update_now_text()


func _process(delta: float) -> void:
	if _playback:
		_fill_buffer()
	if not is_on:
		return
	_signal_timer -= delta
	if _signal_timer <= 0.0:
		_signal_timer = 0.3
		_update_signal()
	if source == Source.CASSETTE:
		# Kolísání pásku (wow & flutter).
		_wow_t += delta
		_music.pitch_scale = 1.0 + 0.0035 * sin(_wow_t * TAU * 0.55) + 0.001 * sin(_wow_t * TAU * 6.1)


func _unhandled_input(event: InputEvent) -> void:
	if _in_vehicle and event.is_action_pressed("cassette") and not get_tree().paused:
		next_cassette()
		get_viewport().set_input_as_handled()


func _click() -> void:
	_play_sfx("radio_click")


func _play_sfx(sfx_name: String) -> void:
	var path := SFX + sfx_name + ".ogg"
	if _fx and ResourceLoader.exists(path):
		_fx.stream = load(path)
		_fx.play()


# --- Načítání ---------------------------------------------------------------

func _load_titles() -> void:
	if not FileAccess.file_exists(TITLES_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(TITLES_PATH))
	if data is Dictionary:
		_titles = data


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


func _track_paths(st: RadioStation) -> Array:
	if _track_cache.has(st):
		return _track_cache[st]
	var found: Array = []
	for t in st.tracks:
		if t and not t.resource_path.is_empty():
			found.append(t.resource_path)
	if found.is_empty() and not st.tracks_folder.is_empty() \
			and DirAccess.dir_exists_absolute(st.tracks_folder):
		for file in ResourceLoader.list_directory(st.tracks_folder):
			if file.get_extension().to_lower() in AUDIO_EXTENSIONS:
				found.append(st.tracks_folder.path_join(file))
	_track_cache[st] = found
	return found


func _tracks_for(st: RadioStation) -> Array:
	return _track_paths(st)


# --- Procedurální záložní hudba ----------------------------------------------------

func _fill_buffer() -> void:
	var st := current_station()
	var dt := 1.0 / MIX_RATE
	for i in _playback.get_frames_available():
		var s := _synth_sample(st, dt) if _use_synth and source == Source.RADIO else 0.0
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
