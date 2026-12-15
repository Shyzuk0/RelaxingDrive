extends Node
## Zvuky prostředí (uzel "Ambience" v main.tscn).
##
## Míchá smyčky a jednorázové zvuky podle toho, kde hráč je a co se děje:
##  - místo: biom ze světa (world.biome_at), uzly sound_zone.gd, dům (uvnitř)
##  - denní doba (Clock), počasí a roční období (Weather)
##  - auto: zavřené okýnko tlumí přírodu, déšť bubnuje na střechu
## Navíc: kroky hráče podle povrchu, hrom po blesku a rozmístění kazet ve světě.
##
## Všechny zvuky jsou v assets/sfx/ (vygenerované skriptem tools/audio_gen/build_sfx.py).

const SoundZone := preload("res://scripts/audio/sound_zone.gd")
const CASSETTE_SCENE := preload("res://scenes/interactables/cassette.tscn")
const SFX := "res://assets/sfx/"
const OUTSIDE_BUS := "AmbienceOutside"
const TICK := 0.25
## Jak rychle se hlasitost smyček přibližuje cíli (za sekundu).
const FADE_SPEED := 0.35

## Smyčka -> sběrnice (venkovní zvuky se v autě a doma tlumí filtrem).
const LOOPS := {
	"wind_soft": OUTSIDE_BUS, "wind_strong": OUTSIDE_BUS, "leaves": OUTSIDE_BUS,
	"stream": OUTSIDE_BUS, "lake": OUTSIDE_BUS, "surf": OUTSIDE_BUS,
	"rain_light": OUTSIDE_BUS, "rain_heavy": OUTSIDE_BUS, "drips": OUTSIDE_BUS,
	"crickets": OUTSIDE_BUS, "grasshoppers": OUTSIDE_BUS, "frogs": OUTSIDE_BUS,
	"rain_roof": "Ambience", "rain_car": "Ambience",
}
## Kde podél silnice leží kazety (podíl délky smyčky).
const CASSETTE_SPOTS := [0.05, 0.13, 0.21, 0.29, 0.37, 0.45, 0.53, 0.61, 0.69, 0.77, 0.85, 0.93]

var window_open := false

var _loops := {}
var _levels := {}
var _targets := {}
var _shots: Array[AudioStreamPlayer3D] = []
var _thunder: AudioStreamPlayer
var _steps: AudioStreamPlayer
var _lowpass: AudioEffectLowPassFilter
var _rng := RandomNumberGenerator.new()
var _tick_left := 0.0
var _in_vehicle := false
var _ctx := {}
var _step_dist := 0.0
var _last_hour := -1
var _rooster_day := -1
var _streams := {}


func _ready() -> void:
	_rng.randomize()
	_setup_bus()
	for loop_name: String in LOOPS:
		var p := AudioStreamPlayer.new()
		p.bus = LOOPS[loop_name]
		p.stream = _stream(loop_name + "_loop", true)
		p.volume_db = -80.0
		add_child(p)
		_loops[loop_name] = p
		_levels[loop_name] = 0.0
		_targets[loop_name] = 0.0
	for i in 4:
		var s := AudioStreamPlayer3D.new()
		s.bus = OUTSIDE_BUS
		s.unit_size = 12.0
		s.max_distance = 160.0
		s.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(s)
		_shots.append(s)
	_thunder = AudioStreamPlayer.new()
	_thunder.bus = OUTSIDE_BUS
	add_child(_thunder)
	_steps = AudioStreamPlayer.new()
	_steps.bus = "Effects"
	add_child(_steps)

	GameEvents.player_vehicle_changed.connect(func(v: bool) -> void: _in_vehicle = v)
	GameEvents.vehicle_window_changed.connect(func(o: bool) -> void: window_open = o)
	GameEvents.lightning.connect(_on_lightning)
	Clock.hour_changed.connect(_on_hour)
	_spawn_cassettes.call_deferred()


## Venkovní zvuky jdou přes vlastní sběrnici s filtrem (zavřené auto / dům).
func _setup_bus() -> void:
	if AudioServer.get_bus_index(OUTSIDE_BUS) == -1:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, OUTSIDE_BUS)
		AudioServer.set_bus_send(idx, "Ambience")
		_lowpass = AudioEffectLowPassFilter.new()
		_lowpass.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(idx, _lowpass)
	else:
		_lowpass = AudioServer.get_bus_effect(AudioServer.get_bus_index(OUTSIDE_BUS), 0)


func _stream(file: String, loop := false) -> AudioStream:
	if _streams.has(file):
		return _streams[file]
	var path := SFX + file + ".ogg"
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
		if loop and s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
	_streams[file] = s
	return s


func _process(delta: float) -> void:
	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left = TICK
		_ctx = _context()
		_update_targets(_ctx)
		_random_events(_ctx)
	_apply_levels(delta)
	_update_footsteps(delta)


# --- Kde jsem a co se děje ------------------------------------------------------

func _context() -> Dictionary:
	var c := {"pos": Vector3.ZERO, "indoor": false, "biomes": {}, "zones": {}}
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return c
	var p := cam.global_position
	c["pos"] = p
	var scene := get_tree().current_scene
	var house: Node3D = scene.get_node_or_null("House") if scene else null
	if house:
		var lp := house.global_transform.affine_inverse() * p
		var hw: float = house.get("width") if house.get("width") != null else 8.0
		var hl: float = house.get("length") if house.get("length") != null else 10.0
		c["indoor"] = absf(lp.x) < hw * 0.5 and absf(lp.z) < hl * 0.5 and lp.y < 3.5
	# Biomy: bod pod hráčem + kruh kolem (plynulé přechody).
	var world := _world()
	var weights := {}
	var offsets := [Vector2.ZERO, Vector2(35, 0), Vector2(-35, 0), Vector2(0, 35), Vector2(0, -35)]
	for o: Vector2 in offsets:
		var b := _biome_at(world, p.x + o.x, p.z + o.y)
		if not b.is_empty():
			weights[b] = weights.get(b, 0.0) + (0.4 if o == Vector2.ZERO else 0.15)
	for z in get_tree().get_nodes_in_group("sound_zones"):
		if z.has_method("weight_at"):
			var w: float = z.weight_at(p)
			if w > 0.0:
				c["zones"][z.kind] = maxf(c["zones"].get(z.kind, 0.0), w)
				weights[z.kind] = maxf(weights.get(z.kind, 0.0), w)
	if world and world.has_method("height_at") and not weights.has("mountain"):
		weights["mountain"] = smoothstep(14.0, 30.0, world.height_at(p.x, p.z)) * 0.6
	c["biomes"] = weights
	return c


func _world() -> Node:
	var w := get_tree().get_first_node_in_group("world")
	if w:
		return w
	var scene := get_tree().current_scene
	return scene.get_node_or_null("World") if scene else null


func _biome_at(world: Node, x: float, z: float) -> String:
	if world == null:
		return ""
	if world.has_method("biome_at"):
		return world.biome_at(x, z)
	# Odhad pro svět bez biomů.
	if "lake_center" in world and Vector2(x, z).distance_to(world.lake_center) < 75.0:
		return "lake"
	if world.has_method("road_distance_at") and world.road_distance_at(x, z) > 70.0:
		return "forest"
	return "meadow"


func _b(c: Dictionary, key: String) -> float:
	return clampf(c["biomes"].get(key, 0.0), 0.0, 1.0)


func _season_factor(values: Array) -> float:
	return values[int(Weather.season)]


func _update_targets(c: Dictionary) -> void:
	var day := Clock.get_daylight()
	var night := 1.0 - day
	var rain := Weather.rain
	var storm := Weather.storm
	var winter := int(Weather.season) == 3
	var forest := _b(c, "forest")
	var meadow := _b(c, "meadow") + _b(c, "village") * 0.5
	var field := _b(c, "field")
	var mountain := _b(c, "mountain")
	var lake := maxf(_b(c, "lake"), c["zones"].get("lake", 0.0))
	var coast := _b(c, "coast")
	var open_land := clampf(meadow + field, 0.0, 1.0)
	var quiet := clampf(1.0 - rain * 1.2, 0.0, 1.0)

	_targets["wind_soft"] = clampf(0.35 + 0.35 * mountain + 0.2 * field - 0.15 * forest, 0.1, 0.8)
	_targets["wind_strong"] = clampf(storm * 0.55 + Weather.snow * 0.35 + (0.25 if winter else 0.0) + mountain * 0.2, 0.0, 0.8)
	_targets["leaves"] = (forest * 0.7 + meadow * 0.15) * (0.0 if winter else (1.3 if int(Weather.season) == 2 else 1.0))
	_targets["stream"] = maxf(c["zones"].get("stream", 0.0), c["zones"].get("waterfall", 0.0)) + forest * 0.12
	_targets["lake"] = lake * 0.8 * (0.0 if winter else 1.0)
	_targets["surf"] = coast
	_targets["rain_light"] = clampf(rain * 0.9, 0.0, 1.0)
	_targets["rain_heavy"] = clampf(rain * storm * 0.9 + maxf(rain - 0.6, 0.0) * 0.6, 0.0, 1.0)
	_targets["drips"] = clampf(Weather.wetness * 0.9 - rain * 2.0, 0.0, 0.7)
	_targets["crickets"] = night * _season_factor([0.5, 1.0, 0.35, 0.0]) * quiet * (1.0 - mountain * 0.5) * 0.7
	_targets["grasshoppers"] = smoothstep(0.6, 1.0, day) * _season_factor([0.25, 1.0, 0.2, 0.0]) * open_land * quiet * 0.6
	_targets["frogs"] = night * lake * _season_factor([1.0, 0.8, 0.2, 0.0]) * (1.0 - rain * 0.4)

	# Uvnitř: venkovní zvuky tlumeně, déšť na střeše.
	var inside_car := _in_vehicle and not window_open
	_targets["rain_roof"] = rain * (1.0 if c["indoor"] else 0.0)
	_targets["rain_car"] = rain * (1.0 if _in_vehicle else 0.0) * (0.8 if window_open else 1.0)
	var muffle := 1.0
	var cutoff := 20000.0
	if c["indoor"]:
		muffle = 0.35
		cutoff = 900.0
	elif inside_car:
		muffle = 0.5
		cutoff = 1300.0
	elif _in_vehicle:
		muffle = 0.9
	for loop_name: String in _targets:
		if LOOPS[loop_name] == OUTSIDE_BUS:
			_targets[loop_name] *= muffle
	if _lowpass:
		_lowpass.cutoff_hz = lerpf(_lowpass.cutoff_hz, cutoff, 0.5)


func _apply_levels(delta: float) -> void:
	for loop_name: String in _loops:
		var cur: float = _levels[loop_name]
		cur = move_toward(cur, _targets[loop_name], FADE_SPEED * delta)
		_levels[loop_name] = cur
		var p: AudioStreamPlayer = _loops[loop_name]
		if cur > 0.003:
			p.volume_db = linear_to_db(cur)
			if not p.playing and p.stream:
				p.play(_rng.randf() * maxf(p.stream.get_length() - 1.0, 0.0))
		elif p.playing:
			p.stop()


# --- Náhodné zvuky (ptáci, datel, racci, sova…) -----------------------------------

func _random_events(c: Dictionary) -> void:
	var day := Clock.get_daylight()
	var night := 1.0 - day
	var h := Clock.time
	var rain := Weather.rain
	var season := int(Weather.season)
	var forest := _b(c, "forest")
	var lake := _b(c, "lake")
	var coast := _b(c, "coast")
	var field := _b(c, "field")
	var mountain := _b(c, "mountain")
	var dawn := 1.0 + 1.5 * (smoothstep(4.5, 6.0, h) - smoothstep(8.0, 9.5, h))
	var after_rain := 1.4 if int(Weather.state) == 5 else 1.0
	var birds := day * (1.0 - rain * 0.85) * (0.15 if season == 3 else 1.0) * dawn * after_rain \
			* (0.5 + forest * 0.7 + _b(c, "meadow") * 0.4 + lake * 0.3 - mountain * 0.3)
	var muffle := 0.5 if (c["indoor"] or (_in_vehicle and not window_open)) else 1.0

	_maybe(birds * 0.22, "bird_%d" % _rng.randi_range(0, 5), c, 12.0, 45.0, -8.0, muffle)
	_maybe(forest * day * (1.0 - rain) * 0.025, "woodpecker_%d" % _rng.randi_range(0, 1), c, 25.0, 60.0, -10.0, muffle)
	_maybe(maxf(coast, lake * 0.25) * day * 0.06, "gull_%d" % _rng.randi_range(0, 2), c, 25.0, 70.0, -8.0, muffle)
	_maybe(night * (forest * 0.8 + 0.2) * (1.0 - rain) * 0.02, "owl_%d" % _rng.randi_range(0, 1), c, 30.0, 80.0, -8.0, muffle)
	_maybe(day * (field + mountain * 0.5) * (1.0 if season >= 2 else 0.3) * 0.02, "crow_%d" % _rng.randi_range(0, 1), c, 30.0, 80.0, -10.0, muffle)
	_maybe((_b(c, "village") * 0.05 + field * 0.006) * (1.0 - rain), "dog_%d" % _rng.randi_range(0, 1), c, 70.0, 140.0, -14.0, muffle)
	if h > 4.8 and h < 6.5 and _rooster_day != Weather.day and _rng.randf() < 0.05:
		_rooster_day = Weather.day
		_play_shot("rooster", c, 90.0, 150.0, -16.0, muffle)


func _maybe(rate_per_second: float, file: String, c: Dictionary, dmin: float, dmax: float,
		db: float, muffle: float) -> void:
	if rate_per_second > 0.0 and _rng.randf() < rate_per_second * TICK:
		_play_shot(file, c, dmin, dmax, db, muffle)


func _play_shot(file: String, c: Dictionary, dmin: float, dmax: float, db: float, muffle := 1.0) -> void:
	var s := _stream(file)
	if s == null:
		return
	var player: AudioStreamPlayer3D = null
	for p in _shots:
		if not p.playing:
			player = p
			break
	if player == null:
		return
	var a := _rng.randf() * TAU
	var d := _rng.randf_range(dmin, dmax)
	var pos: Vector3 = c["pos"]
	player.global_position = pos + Vector3(cos(a) * d, _rng.randf_range(2.0, 10.0), sin(a) * d)
	player.stream = s
	player.volume_db = db + linear_to_db(muffle)
	player.pitch_scale = _rng.randf_range(0.93, 1.07)
	player.play()


func _on_hour(hour: int) -> void:
	if _last_hour == hour:
		return
	_last_hour = hour
	# Zvon z dálky: ráno, v poledne a večer (z vesnice hlasitěji).
	if hour in [7, 12, 18] and not _ctx.is_empty():
		var near := _b(_ctx, "village")
		var strikes := 3 if hour == 12 else 2
		for i in strikes:
			get_tree().create_timer(i * 2.6 + 0.5).timeout.connect(func() -> void:
				_play_shot("church_bell", _ctx, 120.0 - near * 80.0, 200.0 - near * 100.0, -12.0 + near * 6.0,
						0.5 if _ctx["indoor"] else 1.0))


func _on_lightning(_dir: Vector3) -> void:
	# Blesk je daleko – hrom přijde se zpožděním a je tlumený.
	var delay := _rng.randf_range(1.5, 6.0)
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		var s := _stream("thunder_%d" % _rng.randi_range(0, 3))
		if s == null:
			return
		_thunder.stream = s
		_thunder.volume_db = -6.0 - delay * 1.2 + linear_to_db(maxf(Weather.storm, 0.2))
		_thunder.pitch_scale = _rng.randf_range(0.85, 1.05)
		_thunder.play())


# --- Kroky ------------------------------------------------------------------------

func _update_footsteps(delta: float) -> void:
	var scene := get_tree().current_scene
	var player: CharacterBody3D = scene.get_node_or_null("Player") if scene else null
	if player == null or not player.get("active") or not player.is_on_floor():
		_step_dist = 0.0
		return
	var v := Vector2(player.velocity.x, player.velocity.z).length()
	if v < 0.6:
		_step_dist = 0.0
		return
	_step_dist += v * delta
	var stride := 0.75 if v < 5.0 else 1.05
	if _step_dist < stride:
		return
	_step_dist = 0.0
	var surface := _surface(player.global_position)
	var s := _stream("step_%s_%d" % [surface, _rng.randi_range(0, 3)])
	if s:
		_steps.stream = s
		_steps.volume_db = (-14.0 if surface == "grass" else -11.0) + (2.0 if v > 5.0 else 0.0)
		_steps.pitch_scale = _rng.randf_range(0.9, 1.1)
		_steps.play()


func _surface(p: Vector3) -> String:
	if _ctx.get("indoor", false):
		return "wood"
	if Weather.snow_cover > 0.5:
		return "snow"
	var world := _world()
	if world and world.has_method("road_distance_at"):
		var half: float = world.get("road_width") * 0.5 if world.get("road_width") != null else 3.5
		if world.road_distance_at(p.x, p.z) < half + 0.8:
			return "gravel"
	if world and "driveway" in world and world.driveway.size() == 2:
		var a: Vector2 = world.driveway[0]
		var b: Vector2 = world.driveway[1]
		var q := Vector2(p.x, p.z)
		var t := clampf((q - a).dot(b - a) / maxf((b - a).length_squared(), 0.001), 0.0, 1.0)
		if q.distance_to(a.lerp(b, t)) < 2.0:
			return "gravel"
	return "grass"


# --- Kazety ve světě ---------------------------------------------------------------

## Rozmístí nenalezené kazety do "kazetových budek" podél silnice.
func _spawn_cassettes() -> void:
	var world := _world()
	if world == null or not ("road_points" in world):
		return
	var pts: PackedVector3Array = world.road_points
	if pts.size() < 8:
		return
	var ids: Array[String] = []
	for id: String in Radio.collection_catalog:
		if Radio.collection_catalog[id]["kind"] == "cassette":
			ids.append(id)
	ids.sort()
	var road_w: float = world.get("road_width") if world.get("road_width") != null else 7.0
	for i in mini(ids.size(), CASSETTE_SPOTS.size()):
		if Radio.has_item(ids[i]):
			continue
		var k := int(CASSETTE_SPOTS[i] * pts.size()) % pts.size()
		var right: Vector3 = world.road_right(k) if world.has_method("road_right") else Vector3.RIGHT
		var side := 1.0 if i % 2 == 0 else -1.0
		var p: Vector3 = pts[k] + right * side * (road_w * 0.5 + 3.0)
		if world.has_method("height_at"):
			p.y = world.height_at(p.x, p.z)
		var c: Node3D = CASSETTE_SCENE.instantiate()
		c.set("cassette_id", ids[i])
		get_tree().current_scene.add_child(c)
		c.global_position = p
		# Budka čelem k silnici.
		c.look_at(Vector3(pts[k].x, p.y, pts[k].z), Vector3.UP, true)
