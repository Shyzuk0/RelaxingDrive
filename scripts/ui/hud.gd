extends CanvasLayer
## HUD: nápověda k interakci, hodiny, rádio, rychlost, krátké zprávy
## a zatmívačka při spaní. Skládá se v kódu, ať se snadno mění.

const RadioStation := preload("res://scripts/radio/radio_station.gd")

const MARGIN := 20.0
const WALK_HELP := "WASD chůze · myš rozhled · E použít · H skrýt HUD · Esc menu"
const DRIVE_HELP := "W plyn · mezerník brzda · Shift spojka · drž LMB a táhni = řazení · A/D zatáčení · X ruční · L světla · V dálková · 1/3 blinkry · 2 výstražná · G klakson · N stěrače · J automat · U tempomat · O okýnko · F vystoupit · R rádio · Q/E stanice · K kazeta · C kamera"

var _prompt: Label
var _clock: Label
var _radio: Label
var _speed: Label
var _toast: Label
var _help: Label
var _fade: ColorRect
var _toast_tween: Tween
var _root: Control


func _ready() -> void:
	var root := Control.new()
	_root = root
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var left := HORIZONTAL_ALIGNMENT_LEFT
	var center := HORIZONTAL_ALIGNMENT_CENTER
	var right := HORIZONTAL_ALIGNMENT_RIGHT
	var top := VERTICAL_ALIGNMENT_TOP
	var mid := VERTICAL_ALIGNMENT_CENTER
	var bottom := VERTICAL_ALIGNMENT_BOTTOM
	_label(root, "·", 28, center, mid)
	_prompt = _label(root, "", 22, center, bottom, 90.0)
	_clock = _label(root, "", 26, right, top)
	_radio = _label(root, "", 20, left, bottom)
	_speed = _label(root, "", 26, right, bottom)
	_speed.visible = false
	_toast = _label(root, "", 22, center, top, 0.0, 40.0)
	_help = _label(root, WALK_HELP, 15, left, top)
	_help.modulate.a = 0.7

	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.02, 0.06, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)

	GameEvents.interaction_prompt_changed.connect(_on_prompt)
	GameEvents.toast_requested.connect(_on_toast)
	GameEvents.sleep_requested.connect(_on_sleep)
	GameEvents.player_vehicle_changed.connect(_on_vehicle_changed)
	GameEvents.vehicle_speed_changed.connect(func(kmh: float) -> void: _speed.text = "%d km/h" % roundi(kmh))
	Radio.station_changed.connect(_on_station_changed)
	Radio.now_playing_changed.connect(func(text: String) -> void: _radio.text = text)
	Settings.changed.connect(_update_visibility)
	GameEvents.photo_mode_changed.connect(func(on: bool) -> void:
		_update_visibility()
		if on:
			_flash("Foto režim – P pro návrat"))
	_update_visibility()


func _update_visibility() -> void:
	var show := Settings.hud_visible and not GameEvents.photo_mode
	for c in _root.get_children():
		if c != _fade and c != _toast:
			c.visible = show
	if show:
		_speed.visible = _in_vehicle


## Krátká zpráva, která je vidět i se skrytým HUD.
func _flash(text: String) -> void:
	_on_toast(text)


func _process(_delta: float) -> void:
	_clock.text = Clock.get_clock_text()


## Label přes celou obrazovku s okraji; kam se text "přilepí", určuje zarovnání.
func _label(parent: Control, text: String, size: int, h: HorizontalAlignment,
		v: VerticalAlignment, extra_bottom := 0.0, extra_top := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = h
	l.vertical_alignment = v
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_left = MARGIN
	l.offset_right = -MARGIN
	l.offset_top = MARGIN + extra_top
	l.offset_bottom = -MARGIN - extra_bottom
	parent.add_child(l)
	return l


func _on_prompt(text: String) -> void:
	_prompt.text = "[E]  %s" % text if text != "" else ""


func _on_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(3.5)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 1.0)


func _on_station_changed(station: RadioStation, is_on: bool) -> void:
	_radio.text = Radio.source_label() if is_on else ""


var _in_vehicle := false


func _on_vehicle_changed(in_vehicle: bool) -> void:
	_in_vehicle = in_vehicle
	_speed.visible = in_vehicle and Settings.hud_visible and not GameEvents.photo_mode
	_speed.text = "0 km/h"
	_help.text = DRIVE_HELP if in_vehicle else WALK_HELP


func _on_sleep(target_hour: float) -> void:
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.8)
	t.tween_callback(func() -> void:
		Clock.set_time(target_hour)
		GameEvents.toast("Dobré ráno." if target_hour < 12.0 else "Venku se stmívá. Je krásná noc."))
	t.tween_interval(0.6)
	t.tween_property(_fade, "color:a", 0.0, 1.2)
