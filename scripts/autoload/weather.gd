extends Node
## Počasí a roční období (autoload "Weather"). Jen data, jako Clock:
## vizuál řeší world/weather_fx.gd a další, zvuk audio systémy.
## Všichni jen čtou plynulé hodnoty rain/snow/fog/storm/wetness (0..1).
##
## Stav se mění sám zhruba každé 2–5 herní hodiny (přechod pár minut),
## období po DAYS_PER_SEASON herních dnech. Obojí jde zamknout (locked).

enum State { CLEAR, FOG, RAIN, STORM, SNOW, AFTER_RAIN }
enum Season { SPRING, SUMMER, AUTUMN, WINTER }

const STATE_NAMES := ["Jasno", "Mlha", "Déšť", "Bouřka v dálce", "Sněžení", "Po dešti"]
const SEASON_NAMES := ["Jaro", "Léto", "Podzim", "Zima"]
## Kolik herních dní trvá jedno období.
const DAYS_PER_SEASON := 3
## Jak dlouho (reálné sekundy) trvá plynulý přechod mezi stavy.
const TRANSITION_SECONDS := 150.0

## Cílové hodnoty pro každý stav: [rain, snow, fog, storm]
const TARGETS := {
	State.CLEAR: [0.0, 0.0, 0.0, 0.0],
	State.FOG: [0.0, 0.0, 1.0, 0.0],
	State.RAIN: [1.0, 0.0, 0.35, 0.0],
	State.STORM: [0.7, 0.0, 0.3, 1.0],
	State.SNOW: [0.0, 1.0, 0.4, 0.0],
	State.AFTER_RAIN: [0.0, 0.0, 0.1, 0.0],
}

var season: Season = Season.SUMMER
var state: State = State.CLEAR
## Zamknuté počasí/období se samo nemění (volba v menu).
var locked := false

## Plynulé hodnoty 0..1.
var rain := 0.0
var snow := 0.0
var fog := 0.0
var storm := 0.0
## Mokrost silnice: roste v dešti, po dešti pomalu schne.
var wetness := 0.0
## Pokrytí sněhem (krajina, stromy) – v zimě roste, jinak taje.
var snow_cover := 0.0

var day := 0
var _hours_left := 3.0
var _last_hour := -1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	Clock.hour_changed.connect(_on_hour)


func _process(delta: float) -> void:
	var k := clampf(delta / TRANSITION_SECONDS * 2.0, 0.0, 1.0)
	var t: Array = TARGETS[state]
	rain = move_toward(rain, t[0], k)
	snow = move_toward(snow, t[1], k)
	fog = move_toward(fog, t[2], k)
	storm = move_toward(storm, t[3], k)
	var wet_target := maxf(rain, 0.35 if state == State.AFTER_RAIN else 0.0)
	wetness = move_toward(wetness, wet_target, delta / (40.0 if wet_target > wetness else 240.0))
	var cover_target := 1.0 if season == Season.WINTER else 0.0
	snow_cover = move_toward(snow_cover, cover_target, delta / 60.0)
	if storm > 0.5 and _rng.randf() < delta * 0.12 * storm:
		# Blesk vždy daleko na obzoru, nikdy nad hráčem.
		var a := _rng.randf() * TAU
		GameEvents.lightning.emit(Vector3(cos(a), 0.12 + _rng.randf() * 0.1, sin(a)).normalized())


func set_weather(new_state: int, instant := false) -> void:
	if new_state != state:
		state = new_state as State
		GameEvents.weather_changed.emit(state)
	if instant:
		var t: Array = TARGETS[state]
		rain = t[0]
		snow = t[1]
		fog = t[2]
		storm = t[3]
		wetness = maxf(rain, 0.35 if state == State.AFTER_RAIN else 0.0)


func set_season(new_season: int, instant := false) -> void:
	if new_season != season:
		season = new_season as Season
		GameEvents.season_changed.emit(season)
		# Sníh mimo zimu nedává smysl a naopak.
		if season != Season.WINTER and state == State.SNOW:
			set_weather(State.CLEAR)
	if instant:
		snow_cover = 1.0 if season == Season.WINTER else 0.0


func state_name() -> String:
	return STATE_NAMES[state]


func season_name() -> String:
	return SEASON_NAMES[season]


func _on_hour(hour: int) -> void:
	if _last_hour == 23 and hour == 0:
		day += 1
		if not locked and day % DAYS_PER_SEASON == 0:
			set_season((season + 1) % 4)
	_last_hour = hour
	if locked:
		return
	_hours_left -= 1.0
	if _hours_left <= 0.0:
		_hours_left = _rng.randf_range(2.0, 5.0)
		set_weather(_pick_next(hour))


func _pick_next(hour: int) -> State:
	# Po dešti přijde "po dešti" (kaluže, duha), ráno častěji mlha.
	if state == State.RAIN or state == State.STORM:
		return State.AFTER_RAIN
	var r := _rng.randf()
	if hour >= 4 and hour <= 8 and r < 0.4:
		return State.FOG
	match season:
		Season.WINTER:
			return State.SNOW if r < 0.45 else (State.FOG if r < 0.6 else State.CLEAR)
		Season.SUMMER:
			return State.STORM if r < 0.12 else (State.RAIN if r < 0.25 else State.CLEAR)
		Season.AUTUMN:
			return State.RAIN if r < 0.35 else (State.FOG if r < 0.5 else State.CLEAR)
		_:
			return State.RAIN if r < 0.3 else State.CLEAR
