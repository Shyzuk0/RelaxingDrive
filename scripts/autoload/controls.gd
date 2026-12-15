extends Node
## Ovládání (autoload "Controls").
## Akce se registrují v kódu, aby byly na jednom místě a čitelné pro diff.
## Používáme physical_keycode, takže na české QWERTZ klávesnici sedí pozice kláves.
##
## Přemapování: hráč si v menu (Ovládání) změní hlavní klávesu akce. Změny se
## ukládají do user://controls.cfg; druhá klávesa (šipky apod.) zůstává výchozí.
## Akce, které registrují jiné části hry (např. deník), se přemapují taky –
## main.gd po startu zavolá `apply_overrides()`.

signal bindings_changed

const PATH := "user://controls.cfg"

const BINDINGS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"jump": [KEY_SPACE],
	"interact": [KEY_E],
	# Auto (manuál): plyn W, brzda mezerník/S, spojka Shift, ruční brzda X.
	"throttle": [KEY_W, KEY_UP],
	"brake": [KEY_SPACE, KEY_S, KEY_DOWN],
	"clutch": [KEY_SHIFT],
	"handbrake": [KEY_X],
	"headlights": [KEY_L],
	"high_beams": [KEY_V],
	"turn_left": [KEY_1],
	"hazard": [KEY_2],
	"turn_right": [KEY_3],
	"horn": [KEY_G],
	"wipers": [KEY_N],
	"gearbox_mode": [KEY_J],
	"cruise_control": [KEY_U],
	"car_window": [KEY_O],
	"exit_vehicle": [KEY_F],
	"radio_toggle": [KEY_R],
	"radio_prev": [KEY_Q],
	"radio_next": [KEY_E],
	"cassette": [KEY_K],
	"camera_toggle": [KEY_C],
	"toggle_hud": [KEY_H],
	"photo_mode": [KEY_P],
	"pause_menu": [KEY_ESCAPE],
	"debug_time_forward": [KEY_T],
	# Pohodlí: zen režim, cesta domů (držet), rychlé uložení, nápověda.
	"zen_mode": [KEY_Z],
	"travel_home": [KEY_HOME],
	"quick_save": [KEY_F5],
	"help_toggle": [KEY_F1],
}

## Popisky akcí v menu Ovládání, po skupinách. Akce, které tu nejsou
## (přidané jinou částí hry), se ukážou ve skupině "Ostatní" pod svým jménem.
const GROUPS := [
	["Chůze", [
		["move_forward", "Dopředu"], ["move_back", "Dozadu"], ["move_left", "Doleva"],
		["move_right", "Doprava"], ["sprint", "Běh"], ["jump", "Skok"], ["interact", "Použít"],
	]],
	["Auto", [
		["throttle", "Plyn"], ["brake", "Brzda"], ["clutch", "Spojka"],
		["handbrake", "Ruční brzda"], ["headlights", "Světla"], ["high_beams", "Dálková"],
		["turn_left", "Blinkr vlevo"], ["turn_right", "Blinkr vpravo"],
		["hazard", "Výstražná světla"], ["horn", "Klakson"], ["wipers", "Stěrače"],
		["gearbox_mode", "Automat / manuál"], ["cruise_control", "Tempomat"],
		["car_window", "Okýnko"],
		["camera_toggle", "Kamera zvenku"], ["exit_vehicle", "Vystoupit"],
	]],
	["Rádio", [
		["radio_toggle", "Zapnout / vypnout"], ["radio_prev", "Předchozí stanice"],
		["radio_next", "Další stanice"], ["cassette", "Kazeta"],
	]],
	["Foťák a deník", [
		["camera_aim", "Hledáček (držet)"], ["camera_shoot", "Vyfotit"],
		["camera_zoom_in", "Přiblížit"], ["camera_zoom_out", "Oddálit"],
		["camera_filter", "Filtr foťáku"],
		["journal_toggle", "Deník"],
	]],
	["Hra", [
		["pause_menu", "Menu"], ["toggle_hud", "Skrýt HUD"], ["zen_mode", "Zen režim"],
		["photo_mode", "Foto režim"], ["travel_home", "Cesta domů (držet)"],
		["quick_save", "Rychlé uložení"], ["help_toggle", "Nápověda"],
		["debug_time_forward", "Posunout čas"],
	]],
]

## Výchozí události akcí (snímek před přemapováním).
var _defaults := {}
## action -> "key:<physical_keycode>" nebo "mouse:<button_index>"
var _overrides := {}


func _enter_tree() -> void:
	for action: String in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: int in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK and cfg.has_section("bindings"):
		for action in cfg.get_section_keys("bindings"):
			_overrides[action] = str(cfg.get_value("bindings", action))
	apply_overrides()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("toggle_hud"):
		Settings.set_hud_visible(not Settings.hud_visible)
	elif event.is_action_pressed("zen_mode"):
		Settings.set_zen_mode(not Settings.zen_mode)
	elif event.is_action_pressed("photo_mode"):
		var on := not GameEvents.photo_mode
		GameEvents.photo_mode = on
		Clock.paused = on
		GameEvents.photo_mode_changed.emit(on)
	elif event.is_action_pressed("debug_time_forward"):
		Clock.advance(1.0)
		GameEvents.toast("Čas: %s" % Clock.get_clock_text())


# --- Přemapování -------------------------------------------------------------

## Projde všechny akce (i ty přidané jinými skripty) a použije uložené změny.
func apply_overrides() -> void:
	for action in InputMap.get_actions():
		if str(action).begins_with("ui_"):
			continue
		if not _defaults.has(action):
			_defaults[action] = InputMap.action_get_events(action).duplicate()
	for action: String in _overrides:
		if InputMap.has_action(action):
			_rebuild(action)


## Nastaví hlavní vstup akce na `event` (klávesa nebo tlačítko myši) a uloží.
func rebind(action: String, event: InputEvent) -> void:
	var spec := _spec(event)
	if spec == "" or not InputMap.has_action(action):
		return
	if not _defaults.has(action):
		_defaults[action] = InputMap.action_get_events(action).duplicate()
	_overrides[action] = spec
	_rebuild(action)
	_save()


func reset_action(action: String) -> void:
	_overrides.erase(action)
	if _defaults.has(action):
		InputMap.action_erase_events(action)
		for ev: InputEvent in _defaults[action]:
			InputMap.action_add_event(action, ev)
	_save()


func reset_all() -> void:
	for action: String in _overrides.keys():
		reset_action(action)


func is_remapped(action: String) -> bool:
	return _overrides.has(action)


## Akce, které hrají společně (stejná klávesa je tam schválně): ty se nehlásí jako kolize.
const SHARED := [
	["move_forward", "throttle"], ["move_back", "brake"], ["sprint", "clutch"],
	["jump", "brake"], ["interact", "radio_next"], ["camera_shoot", "camera_aim"],
]


## Jiné akce se stejnou hlavní klávesou (kromě těch, co ji sdílejí schválně).
func conflicts(action: String) -> Array[String]:
	var res: Array[String] = []
	var mine := _primary_spec(action)
	if mine == "":
		return res
	for other in InputMap.get_actions():
		var o := str(other)
		if o == action or o.begins_with("ui_") or _is_shared(action, o):
			continue
		for ev in InputMap.action_get_events(o):
			if _spec(ev) == mine:
				res.append(o)
				break
	return res


## Popisek hlavní klávesy akce pro HUD a menu ("E", "Mezerník", "Levé tl.").
func key_label(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	var events := InputMap.action_get_events(action)
	return event_label(events[0]) if not events.is_empty() else "—"


## Popisek druhé (náhradní) klávesy, nebo "".
func alt_label(action: String) -> String:
	if not InputMap.has_action(action):
		return ""
	var events := InputMap.action_get_events(action)
	var labels: Array[String] = []
	for i in range(1, events.size()):
		labels.append(event_label(events[i]))
	return ", ".join(labels)


func event_label(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k: Key = ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
		match k:
			KEY_SPACE: return "Mezerník"
			KEY_SHIFT: return "Shift"
			KEY_CTRL: return "Ctrl"
			KEY_ALT: return "Alt"
			KEY_ESCAPE: return "Esc"
			KEY_ENTER: return "Enter"
			KEY_TAB: return "Tab"
			KEY_BACKSPACE: return "Backspace"
			KEY_HOME: return "Home"
			KEY_UP: return "↑"
			KEY_DOWN: return "↓"
			KEY_LEFT: return "←"
			KEY_RIGHT: return "→"
		# Písmeno podle rozložení klávesnice (na QWERTZ je fyzické Z vidět jako Y).
		var local := KEY_NONE
		if DisplayServer.get_name() != "headless":
			local = DisplayServer.keyboard_get_keycode_from_physical(k)
		var txt := OS.get_keycode_string(local if local != KEY_NONE else k)
		return txt if txt != "" else OS.get_keycode_string(k)
	if ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_LEFT: return "Levé tl."
			MOUSE_BUTTON_RIGHT: return "Pravé tl."
			MOUSE_BUTTON_MIDDLE: return "Kolečko (stisk)"
			MOUSE_BUTTON_WHEEL_UP: return "Kolečko ↑"
			MOUSE_BUTTON_WHEEL_DOWN: return "Kolečko ↓"
		return "Myš %d" % ev.button_index
	return "?"


## Všechny akce pro menu: [[skupina, [[akce, popisek], ...]], ...]
func groups_for_menu() -> Array:
	var res: Array = []
	var known := {}
	for g: Array in GROUPS:
		var items: Array = []
		for item: Array in g[1]:
			known[item[0]] = true
			if InputMap.has_action(item[0]):
				items.append(item)
		if not items.is_empty():
			res.append([g[0], items])
	var other: Array = []
	for action in InputMap.get_actions():
		var a := str(action)
		if not a.begins_with("ui_") and not known.has(a) \
				and not InputMap.action_get_events(a).is_empty():
			other.append([a, a.capitalize()])
	if not other.is_empty():
		res.append(["Ostatní", other])
	return res


# --- Interní -----------------------------------------------------------------

func _rebuild(action: String) -> void:
	var ev := _event_from_spec(_overrides[action])
	if ev == null:
		return
	var defaults: Array = _defaults.get(action, [])
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, ev)
	for i in range(1, defaults.size()):
		if _spec(defaults[i]) != _overrides[action]:
			InputMap.action_add_event(action, defaults[i])
	bindings_changed.emit()


func _primary_spec(action: String) -> String:
	var events := InputMap.action_get_events(action)
	return _spec(events[0]) if not events.is_empty() else ""


func _is_shared(a: String, b: String) -> bool:
	for pair: Array in SHARED:
		if pair.has(a) and pair.has(b):
			return true
	return false


func _spec(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k: int = ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
		return "key:%d" % k
	if ev is InputEventMouseButton:
		return "mouse:%d" % ev.button_index
	return ""


func _event_from_spec(spec: String) -> InputEvent:
	var parts := spec.split(":")
	if parts.size() != 2:
		return null
	if parts[0] == "key":
		var ev := InputEventKey.new()
		ev.physical_keycode = int(parts[1]) as Key
		return ev
	if parts[0] == "mouse":
		var mb := InputEventMouseButton.new()
		mb.button_index = int(parts[1]) as MouseButton
		return mb
	return null


func _save() -> void:
	var cfg := ConfigFile.new()
	for action: String in _overrides:
		cfg.set_value("bindings", action, _overrides[action])
	cfg.save(PATH)
	bindings_changed.emit()
