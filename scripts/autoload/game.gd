extends Node
## Stav hry (autoload "Game"): hlavní menu, ukládání celé hry, cesta domů, nová hra.
##
## Uložená hra = user://savegame.json: čas, počasí a období, kde stojí hráč
## a auta (a jestli hráč sedí v autě), světla aut, rádio. Deník s fotkami
## (Discovery) a sbírka kazet (Radio) se ukládají samy do svých souborů.
##
## Jak napojit další systém na ukládání (třeba benzínka, mapa, suvenýry):
##   add_to_group("saveable") a dvě metody:
##     func save_state() -> Dictionary      # jen JSON typy (čísla, texty, pole, slovníky)
##     func load_state(data: Dictionary) -> void
##   Volitelně func get_save_key() -> String (jinak se klíčem stane cesta uzlu).
##   Uzel, který vznikne až později (call_deferred), si data vyzvedne sám přes
##   Game.get_saved(klíč).
##
## Hlavní menu běží přímo nad světem: main.gd po startu zavolá register_main(),
## Game strom pozastaví (get_tree().paused) a ukáže menu s kamerou kolem domu.

signal menu_changed(open: bool)
signal saved

const SAVE_PATH := "user://savegame.json"
const SAVE_VERSION := 1
const LOADING_SCENE := "res://scenes/ui/loading_screen.tscn"
const MainMenu := preload("res://scripts/ui/main_menu.gd")
## Jak často se hra sama ukládá (reálné sekundy).
const AUTOSAVE_SECONDS := 90.0
## Jak dlouho držet klávesu cesty domů.
const TRAVEL_HOLD_SECONDS := 1.0
## Další stav aut, který se uloží, pokud ho auto má.
const OPTIONAL_CAR_PROPS := ["automatic", "wiper_mode"]

var in_menu := false
## Hlavní scéna (main.gd), když běží.
var main: Node3D
## Příště po načtení main přeskočit menu (nová hra, `-- --play`).
var skip_menu_once := false

var _data := {}
var _autosave_left := AUTOSAVE_SECONDS
var _travel_hold := 0.0
var _busy := false
var _fade: ColorRect
var _menu  # main_menu.gd


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.03, 0.03, 0.08, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	if "--play" in OS.get_cmdline_user_args():
		skip_menu_once = true
	GameEvents.player_vehicle_changed.connect(func(in_vehicle: bool) -> void:
		if not in_vehicle:
			_autosave_soon())
	GameEvents.sleep_requested.connect(func(_h: float) -> void: _autosave_soon())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


func _process(delta: float) -> void:
	if main == null or in_menu or get_tree().paused:
		_travel_hold = 0.0
		return
	_autosave_left -= delta
	if _autosave_left <= 0.0:
		save_game()
	# Cesta domů: držet klávesu.
	if Input.is_action_pressed("travel_home") and not _busy:
		if _travel_hold == 0.0:
			GameEvents.toast("Drž %s… cesta domů" % Controls.key_label("travel_home"))
		_travel_hold += delta
		if _travel_hold >= TRAVEL_HOLD_SECONDS:
			_travel_hold = 0.0
			travel_home()
	else:
		_travel_hold = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quick_save") and main and not in_menu and not get_tree().paused:
		save_game()
		GameEvents.toast("Hra uložena.")


# --- Hlavní scéna a menu -------------------------------------------------------

## Volá main.gd na konci _ready(): načte uloženou hru a ukáže menu.
func register_main(m: Node3D) -> void:
	main = m
	_busy = false
	_autosave_left = AUTOSAVE_SECONDS
	_data = _read_save()
	if not _data.is_empty():
		_apply_world(_data)
	_menu = MainMenu.new()
	_menu.name = "MainMenu"
	m.add_child(_menu)
	if skip_menu_once:
		skip_menu_once = false
		_start_playing(false)
	else:
		open_menu(false)
	m.tree_exiting.connect(func() -> void:
		main = null
		in_menu = false
		get_tree().paused = false)


func open_menu(save_first := true) -> void:
	if main == null:
		return
	if save_first:
		save_game()
	in_menu = true
	get_tree().paused = true
	_set_ambience_in_menu(true)
	var hud := main.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = false
	_menu.open()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_changed.emit(true)


## "Pokračovat" / "Začít cestu" v menu.
func continue_game() -> void:
	if not in_menu or _busy:
		return
	_busy = true
	_menu.close()
	await _menu.fly_to(_target_camera())
	_start_playing(true)
	fade(0.0, 0.7)
	_busy = false


func _start_playing(from_menu: bool) -> void:
	in_menu = false
	get_tree().paused = false
	_set_ambience_in_menu(false)
	if _menu:
		_menu.hide_now()
	var hud := main.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = true
	var player: Node = main.get_node("Player")
	var car := _car_for_player()
	if car and car.is_occupied():
		car.get_camera().current = true
	elif car:
		# Hráč seděl v autě → posadit zpět (sám nastartuje).
		car.call("_on_enter_requested", player)
	else:
		if not player.active:
			player.set_active(true)
		player.camera.current = true
	_apply_radio(_data.get("radio", {}))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_changed.emit(false)
	if _data.is_empty():
		GameEvents.toast("Vítej doma. Auto čeká venku – dojdi k němu a zmáčkni %s." % Controls.key_label("interact"))
	elif from_menu:
		GameEvents.toast("Vítej zpět. Je %s, %s." % [Clock.get_clock_text(), Weather.state_name().to_lower()])


## Kamera, ke které má menu doletět (kabina auta, nebo oči hráče).
func _target_camera() -> Transform3D:
	var car := _car_for_player()
	if car:
		return car.cockpit_camera.global_transform
	var player: Node = main.get_node("Player")
	return player.camera.global_transform


func _car_for_player() -> VehicleBody3D:
	var name_in: String = _data.get("player", {}).get("in_car", "")
	if name_in == "":
		return null
	return main.get_node_or_null(name_in) as VehicleBody3D


func _set_ambience_in_menu(on: bool) -> void:
	# Ať v menu hraje příroda, i když je svět pozastavený.
	var amb := main.get_node_or_null("Ambience")
	if amb:
		amb.process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT


# --- Ukládání -----------------------------------------------------------------

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## Krátký popis uložené hry pro menu ("Den 3 · 21:40 · Podzim").
func save_summary() -> String:
	var d := _data if not _data.is_empty() else _read_save()
	if d.is_empty():
		return ""
	var w: Dictionary = d.get("weather", {})
	var t: float = d.get("clock", {}).get("time", 9.5)
	var minutes := floori(t * 60.0)
	var season: int = clampi(int(w.get("season", 1)), 0, 3)
	var txt := "Den %d · %02d:%02d · %s" % [int(w.get("day", 0)) + 1, minutes / 60, minutes % 60,
			Weather.SEASON_NAMES[season]]
	var ago := int(Time.get_unix_time_from_system() - float(d.get("saved_at", 0)))
	if ago < 90:
		txt += " · uloženo teď"
	elif ago < 3600:
		txt += " · uloženo před %d min" % (ago / 60)
	elif ago < 86400:
		txt += " · uloženo před %d h" % (ago / 3600)
	return txt


func save_game() -> void:
	if main == null or _busy and not in_menu:
		return
	_autosave_left = AUTOSAVE_SECONDS
	var d := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"clock": {"time": Clock.time},
		"weather": {
			"state": Weather.state, "season": Weather.season, "day": Weather.day,
			"locked": Weather.locked, "snow_cover": Weather.snow_cover,
		},
		"player": {},
		"cars": {},
		"radio": {
			"on": Radio.is_on, "station": Radio.current,
			"cassette": Radio.cassette_id if Radio.source == Radio.Source.CASSETTE else "",
		},
		"extra": {},
	}
	var player: Node3D = main.get_node("Player")
	var in_car := ""
	for car in _cars():
		d.cars[str(car.name)] = {
			"xform": var_to_str(car.global_transform),
			"low": car.low_beams_on, "high": car.high_beams_on, "handbrake": car.handbrake_on,
		}
		# Volitelné vlastnosti (automat, stěrače) – jen pokud je auto má.
		for prop in OPTIONAL_CAR_PROPS:
			if prop in car:
				d.cars[str(car.name)][prop] = car.get(prop)
		if car.driver == player:
			in_car = str(car.name)
	d.player = {
		"xform": var_to_str(player.global_transform),
		"pitch": player.head.rotation.x,
		"in_car": in_car,
	}
	# Menu: hráč "sedí" v autě, i když je kamera v menu – zachovat stav ze souboru.
	if in_menu and not _data.is_empty():
		d.player = _data.get("player", d.player)
	for n in get_tree().get_nodes_in_group("saveable"):
		if n.has_method("save_state"):
			d.extra[_key_of(n)] = n.call("save_state")
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Hru se nepodařilo uložit: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, SAVE_PATH)
	_data = d
	saved.emit()


## Data uloženého systému (pro uzly, které vznikly až po načtení).
func get_saved(key: String) -> Dictionary:
	return _data.get("extra", {}).get(key, {})


func _read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Uložená hra je poškozená, začíná se nanovo.")
		return {}
	return parsed


func _apply_world(d: Dictionary) -> void:
	Clock.set_time(float(d.get("clock", {}).get("time", Clock.start_hour)))
	var w: Dictionary = d.get("weather", {})
	if not w.is_empty():
		Weather.day = int(w.get("day", 0))
		Weather.locked = bool(w.get("locked", false))
		Weather.set_season(int(w.get("season", Weather.season)), true)
		Weather.set_weather(int(w.get("state", Weather.state)), true)
		Weather.snow_cover = float(w.get("snow_cover", Weather.snow_cover))
	for car in _cars():
		var c: Dictionary = d.get("cars", {}).get(str(car.name), {})
		if c.is_empty():
			continue
		var xf = str_to_var(str(c.get("xform", "")))
		if xf is Transform3D:
			_teleport(car, xf)
		car.low_beams_on = bool(c.get("low", false))
		car.high_beams_on = bool(c.get("high", false))
		car.handbrake_on = bool(c.get("handbrake", true))
		for prop in OPTIONAL_CAR_PROPS:
			if c.has(prop) and prop in car:
				# JSON vrací čísla jako float – vrátit typ podle auta.
				var v = c[prop]
				match typeof(car.get(prop)):
					TYPE_INT: v = int(v)
					TYPE_BOOL: v = bool(v)
				car.set(prop, v)
		car.call("_update_lights")
	var p: Dictionary = d.get("player", {})
	var player: Node3D = main.get_node("Player")
	var pxf = str_to_var(str(p.get("xform", "")))
	if pxf is Transform3D:
		player.global_transform = pxf
		player.head.rotation.x = float(p.get("pitch", 0.0))
	var extra: Dictionary = d.get("extra", {})
	for n in get_tree().get_nodes_in_group("saveable"):
		var key := _key_of(n)
		if extra.has(key) and n.has_method("load_state"):
			n.call("load_state", extra[key])


func _apply_radio(r: Dictionary) -> void:
	if r.is_empty():
		return
	var cassette: String = r.get("cassette", "")
	if cassette != "" and Radio.has_item(cassette):
		Radio.insert_cassette(cassette)
	elif int(r.get("station", 0)) != Radio.current:
		Radio.set_station(int(r.get("station", 0)))
	if bool(r.get("on", false)) != Radio.is_on:
		Radio.set_on(bool(r.get("on", false)))
	# Stav rádia platí jen jednou po načtení.
	_data.erase("radio")


func _key_of(n: Node) -> String:
	if n.has_method("get_save_key"):
		return str(n.call("get_save_key"))
	return str(main.get_path_to(n)) if main else str(n.get_path())


func _cars() -> Array[VehicleBody3D]:
	var res: Array[VehicleBody3D] = []
	if main:
		for c in main.get_children():
			if c is VehicleBody3D and "driver" in c:
				res.append(c)
	return res


func _teleport(body: RigidBody3D, xf: Transform3D) -> void:
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.global_transform = xf
	PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)


func _autosave_soon() -> void:
	if main and not in_menu:
		_autosave_left = minf(_autosave_left, 2.0)


# --- Cesta domů ----------------------------------------------------------------

## Zatmí obraz, hráče postaví doma u dveří a auta, která zůstala daleko,
## vrátí na příjezdovou cestu.
func travel_home() -> void:
	if main == null or in_menu or _busy:
		return
	_busy = true
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.7)
	await t.finished
	var player: Node = main.get_node("Player")
	for car in _cars():
		if car.driver == player:
			car.linear_velocity = Vector3.ZERO
			car.angular_velocity = Vector3.ZERO
			car.call("_exit_car")
	var house: Node3D = main.get_node("House")
	for car in _cars():
		var spawn: Transform3D = main.call("car_spawn_of", car)
		if car.global_position.distance_to(spawn.origin) > 12.0:
			_teleport(car, spawn)
			car.handbrake_on = true
	var spawn_p: Node3D = house.get_node("PlayerSpawn")
	player.global_transform = spawn_p.global_transform
	player.velocity = Vector3.ZERO
	player.head.rotation.x = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	GameEvents.toast("Jsi doma.")
	var t2 := create_tween()
	t2.tween_interval(0.3)
	t2.tween_property(_fade, "color:a", 0.0, 1.0)
	await t2.finished
	_busy = false
	save_game()


# --- Nová hra a konec -------------------------------------------------------------

## Smaže uloženou hru, deník i sbírku kazet a načte svět znovu.
func new_game() -> void:
	DirAccess.remove_absolute(SAVE_PATH)
	_data = {}
	for d in get_tree().get_nodes_in_group("discovery"):
		if d.has_method("reset_progress"):
			d.call("reset_progress")
	# Sbírka: zůstanou jen desky (ty jsou doma od začátku).
	DirAccess.remove_absolute(Radio.COLLECTION_PATH)
	Radio.owned.clear()
	for id: String in Radio.collection_catalog:
		if Radio.collection_catalog[id]["kind"] == "record":
			Radio.owned.append(id)
	if Radio.source == Radio.Source.CASSETTE:
		Radio.eject_cassette()
	if Radio.is_on:
		Radio.set_on(false)
	Clock.set_time(Clock.start_hour)
	Weather.locked = false
	Weather.day = 0
	Weather.set_season(Weather.Season.SUMMER, true)
	Weather.set_weather(Weather.State.CLEAR, true)
	skip_menu_once = true
	await fade_out(0.6)
	reload_world()


## Znovu načte svět přes loading screen.
func reload_world() -> void:
	in_menu = false
	main = null
	get_tree().paused = false
	get_tree().change_scene_to_file(LOADING_SCENE)
	_fade.color.a = 0.0


## Plynule zatmí (alpha 1) nebo rozjasní (alpha 0) celou obrazovku.
func fade(alpha: float, seconds: float) -> void:
	create_tween().tween_property(_fade, "color:a", alpha, seconds)


func fade_out(seconds: float) -> void:
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, seconds)
	await t.finished


func quit_game() -> void:
	if main and not _busy:
		save_game()
	get_tree().quit()
