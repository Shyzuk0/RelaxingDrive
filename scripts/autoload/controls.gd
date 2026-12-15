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
	"handbrake": [KEY_SPACE],
	"exit_vehicle": [KEY_F],
	"radio_toggle": [KEY_R],
	"radio_prev": [KEY_Q],
	"radio_next": [KEY_E],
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
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("debug_time_forward"):
		Clock.advance(1.0)
		GameEvents.toast("Čas: %s" % Clock.get_clock_text())
