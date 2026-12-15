extends ScrollContainer
## Nastavení hry (grafika, zvuk, myš, den, počasí, HUD, zen) – sdílí ho
## hlavní menu i pauza. Všechno se hned ukládá přes autoload Settings.

const UiStyle := preload("res://scripts/ui/ui_style.gd")

var _box: VBoxContainer
var _hud: CheckBox
var _zen: CheckBox


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	custom_minimum_size = Vector2(500, 430)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 10)
	add_child(_box)
	_build()
	Settings.changed.connect(_sync)


func _build() -> void:
	_header("Obraz")
	var quality := OptionButton.new()
	for q in 3:
		quality.add_item("Grafika: " + Settings.quality_name(q), q)
	quality.selected = Settings.quality
	quality.item_selected.connect(func(i: int) -> void: Settings.set_quality(i))
	_box.add_child(quality)
	_note("Nízká = víc FPS na slabším notebooku. Hustota stromů a trávy se změní po restartu hry.")

	_header("Zvuk")
	for bus in [["Music", "Rádio a hudba"], ["Ambience", "Příroda"], ["Effects", "Motor a efekty"]]:
		var bus_name: String = bus[0]
		_slider(bus[1], Settings.volumes[bus_name], 0.0, 1.0,
				func(v: float) -> void: Settings.set_volume(bus_name, v))

	_header("Hra")
	_slider("Citlivost myši", Settings.mouse_sensitivity, 0.0008, 0.006,
			func(v: float) -> void: Settings.set_mouse_sensitivity(v))
	_slider("Délka dne (min)", Settings.day_length_minutes, 5.0, 60.0,
			func(v: float) -> void: Settings.set_day_length(v), true)
	_weather_options()

	_header("Rozhraní")
	_hud = CheckBox.new()
	_hud.text = "Zobrazit HUD (%s)" % Controls.key_label("toggle_hud")
	_hud.button_pressed = Settings.hud_visible
	_hud.toggled.connect(func(on: bool) -> void: Settings.set_hud_visible(on))
	_box.add_child(_hud)
	_zen = CheckBox.new()
	_zen.text = "Zen režim (%s) – jen krajina a hudba, žádné nápovědy" % Controls.key_label("zen_mode")
	_zen.button_pressed = Settings.zen_mode
	_zen.toggled.connect(func(on: bool) -> void: Settings.set_zen_mode(on))
	_box.add_child(_zen)


func _sync() -> void:
	_hud.set_pressed_no_signal(Settings.hud_visible)
	_zen.set_pressed_no_signal(Settings.zen_mode)


## Počasí a roční období: "samo" = mění se samo, jinak se zamkne na vybraném.
func _weather_options() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	var weather := OptionButton.new()
	weather.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weather.add_item("Počasí: samo", 0)
	for i in Weather.STATE_NAMES.size():
		weather.add_item("Počasí: " + Weather.STATE_NAMES[i], i + 1)
	weather.selected = Weather.state + 1 if Weather.locked else 0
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
	season.selected = Weather.season + 1 if Weather.locked else 0
	season.item_selected.connect(func(i: int) -> void:
		if i > 0:
			Weather.set_season(i - 1)
			Weather.locked = true
		else:
			Weather.locked = weather.selected > 0)
	row.add_child(season)


func _header(text: String) -> void:
	var l := UiStyle.label(text.to_upper(), 14, UiStyle.ACCENT)
	if _box.get_child_count() > 0:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 4)
		_box.add_child(gap)
	_box.add_child(l)


func _note(text: String) -> void:
	var l := UiStyle.label(text, 13, UiStyle.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(l)


func _slider(text: String, value: float, min_v: float, max_v: float,
		on_change: Callable, whole := false) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := UiStyle.label(text, 17)
	l.custom_minimum_size = Vector2(170, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = 1.0 if whole else (max_v - min_v) / 100.0
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val := UiStyle.label("", 15, UiStyle.TEXT_DIM)
	val.custom_minimum_size = Vector2(44, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var show_value := func(v: float) -> void:
		val.text = str(int(v)) if whole else "%d %%" % roundi((v - min_v) / (max_v - min_v) * 100.0)
	show_value.call(value)
	s.value_changed.connect(func(v: float) -> void:
		show_value.call(v)
		on_change.call(v))
	row.add_child(s)
	row.add_child(val)
	_box.add_child(row)
