extends Node
## Ovládání (autoload "Controls").
## Akce se registrují v kódu, aby byly na jednom místě a čitelné pro diff.
## Používáme physical_keycode, takže na české QWERTZ klávesnici sedí pozice kláves.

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
}


func _enter_tree() -> void:
	for action: String in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: int in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("toggle_hud"):
		Settings.set_hud_visible(not Settings.hud_visible)
	elif event.is_action_pressed("photo_mode"):
		var on := not GameEvents.photo_mode
		GameEvents.photo_mode = on
		Clock.paused = on
		GameEvents.photo_mode_changed.emit(on)
	elif event.is_action_pressed("debug_time_forward"):
		Clock.advance(1.0)
		GameEvents.toast("Čas: %s" % Clock.get_clock_text())
