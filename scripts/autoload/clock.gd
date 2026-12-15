extends Node
## Herní čas (autoload "Clock"). Jen data – vizuál řeší DayNightCycle.

signal hour_changed(hour: int)

## Kolik reálných minut trvá jeden herní den.
@export var day_length_minutes := 20.0
@export var start_hour := 9.5

## Aktuální čas v hodinách 0..24.
var time := 9.5
var paused := false
var _last_hour := -1


func _ready() -> void:
	set_time(start_hour)


func _process(delta: float) -> void:
	if not paused:
		advance(delta * 24.0 / (day_length_minutes * 60.0))


func advance(hours: float) -> void:
	time = fposmod(time + hours, 24.0)
	var h := floori(time)
	if h != _last_hour:
		_last_hour = h
		hour_changed.emit(h)


func set_time(hour: float) -> void:
	time = fposmod(hour, 24.0)
	_last_hour = -1
	advance(0.0)


## 0 = noc, 1 = plný den (plynulé svítání a soumrak).
func get_daylight() -> float:
	if time < 12.0:
		return smoothstep(5.0, 7.5, time)
	return 1.0 - smoothstep(18.0, 20.5, time)


func is_night() -> bool:
	return get_daylight() < 0.5


func get_clock_text() -> String:
	var total_minutes := floori(time * 60.0)
	return "%02d:%02d" % [floori(total_minutes / 60.0), total_minutes % 60]
