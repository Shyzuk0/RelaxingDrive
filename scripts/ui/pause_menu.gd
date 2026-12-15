extends CanvasLayer
## Menu pauzy (Esc): pokračovat, grafika, hlasitosti, HUD, myš, délka dne, konec.
## Všechno se hned ukládá přes autoload Settings.

var _panel: PanelContainer


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
		set_open(not _panel.visible)


func set_open(open: bool) -> void:
	_panel.visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(460, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.2, 0.9)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(26)
	style.border_color = Color(1.0, 0.85, 0.6, 0.35)
	style.set_border_width_all(2)
	_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)

	var title := Label.new()
	title.text = "Pauza"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)

	var resume := _button(box, "Pokračovat")
	resume.pressed.connect(func() -> void: set_open(false))

	var quality := OptionButton.new()
	for q in 3:
		quality.add_item("Grafika: " + Settings.quality_name(q), q)
	quality.selected = Settings.quality
	quality.item_selected.connect(func(i: int) -> void: Settings.set_quality(i))
	box.add_child(quality)
	var note := Label.new()
	note.text = "Hustota stromů a trávy se změní po restartu hry."
	note.add_theme_font_size_override("font_size", 13)
	note.modulate.a = 0.6
	box.add_child(note)

	for bus in [["Music", "Rádio"], ["Ambience", "Příroda"], ["Effects", "Motor a efekty"]]:
		var bus_name: String = bus[0]
		_slider(box, bus[1], Settings.volumes[bus_name], 0.0, 1.0,
				func(v: float) -> void: Settings.set_volume(bus_name, v))

	_slider(box, "Citlivost myši", Settings.mouse_sensitivity, 0.0008, 0.006,
			func(v: float) -> void: Settings.set_mouse_sensitivity(v))
	_slider(box, "Délka dne (minuty)", Settings.day_length_minutes, 5.0, 60.0,
			func(v: float) -> void: Settings.set_day_length(v))
	_weather_options(box)

	var hud := CheckBox.new()
	hud.text = "Zobrazit HUD (klávesa H)"
	hud.button_pressed = Settings.hud_visible
	hud.toggled.connect(func(on: bool) -> void: Settings.set_hud_visible(on))
	Settings.changed.connect(func() -> void: hud.set_pressed_no_signal(Settings.hud_visible))
	box.add_child(hud)

	var help := Label.new()
	help.text = "P – foto režim (skryje HUD a zastaví čas)\nC – kamera v autě   T – posunout čas"
	help.add_theme_font_size_override("font_size", 14)
	help.modulate.a = 0.75
	box.add_child(help)

	var quit := _button(box, "Ukončit hru")
	quit.pressed.connect(func() -> void: get_tree().quit())


## Počasí a roční období: "Samo" = mění se samo, jinak se zamkne na vybraném.
func _weather_options(box: Control) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	var weather := OptionButton.new()
	weather.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weather.add_item("Počasí: samo", 0)
	for i in Weather.STATE_NAMES.size():
		weather.add_item("Počasí: " + Weather.STATE_NAMES[i], i + 1)
	weather.item_selected.connect(func(i: int) -> void:
		Weather.locked = i > 0
		if i > 0:
			Weather.set_weather(i - 1))
	row.add_child(weather)
	var season := OptionButton.new()
	season.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	season.add_item("Období: samo", 0)
	for i in Weather.SEASON_NAMES.size():
		season.add_item("Období: " + Weather.SEASON_NAMES[i], i + 1)
	season.item_selected.connect(func(i: int) -> void:
		if i > 0:
			Weather.set_season(i - 1)
			Weather.locked = true
		else:
			Weather.locked = weather.selected > 0)
	row.add_child(season)


func _button(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", 18)
	parent.add_child(b)
	return b


func _slider(parent: Control, text: String, value: float, min_v: float, max_v: float,
		on_change: Callable) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(190, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = (max_v - min_v) / 100.0
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(on_change)
	row.add_child(s)
	parent.add_child(row)
