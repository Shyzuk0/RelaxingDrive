extends CanvasLayer
## Menu pauzy (Esc): pokračovat, uložit, cesta domů, nastavení, ovládání,
## hlavní menu, konec. Nastavení a ovládání jsou sdílené panely (settings_panel.gd,
## controls_panel.gd) – stejné jako v hlavním menu.

const UiStyle := preload("res://scripts/ui/ui_style.gd")
const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const ControlsPanel := preload("res://scripts/ui/controls_panel.gd")

var _root: Control
var _panel: PanelContainer
var _title: Label
var _main_box: VBoxContainer
var _pages := {}
var _back: Button
var _info: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause_menu") or Game.in_menu:
		return
	get_viewport().set_input_as_handled()
	if _root.visible and _back.visible:
		_show_page("")
	elif _root.visible or not get_tree().paused:
		set_open(not _root.visible)


func set_open(open: bool) -> void:
	_root.visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		_show_page("")
		_info.text = "%s · %s · %s" % [Clock.get_clock_text(), Weather.season_name(), Weather.state_name()]


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiStyle.theme()
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.07, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiStyle.panel(30))
	center.add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_back = Button.new()
	_back.text = "←"
	_back.custom_minimum_size = Vector2(44, 40)
	_back.pressed.connect(func() -> void: _show_page(""))
	head.add_child(_back)
	_title = UiStyle.label("Pauza", 32)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(_title)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(44, 0)
	head.add_child(spacer)
	_info = UiStyle.label("", 15, UiStyle.TEXT_DIM)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_info)

	_main_box = VBoxContainer.new()
	_main_box.custom_minimum_size = Vector2(340, 0)
	_main_box.add_theme_constant_override("separation", 10)
	box.add_child(_main_box)
	_button("Pokračovat", func() -> void: set_open(false))
	_button("Uložit hru", func() -> void:
		Game.save_game()
		_info.text = "Uloženo ✓")
	_button("Cesta domů", func() -> void:
		set_open(false)
		Game.travel_home())
	_button("Nastavení", func() -> void: _show_page("settings"))
	_button("Ovládání", func() -> void: _show_page("controls"))
	_button("Hlavní menu", func() -> void:
		_root.visible = false
		Game.open_menu())
	_button("Uložit a ukončit", func() -> void: Game.quit_game())
	var hint := UiStyle.label("%s cesta domů · %s zen · %s foto režim · %s rychlé uložení" % [
			_k("travel_home") + " (drž)", _k("zen_mode"), _k("photo_mode"), _k("quick_save")],
			13, UiStyle.TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_box.add_child(hint)

	var settings := SettingsPanel.new()
	box.add_child(settings)
	_pages["settings"] = settings
	var controls := ControlsPanel.new()
	box.add_child(controls)
	_pages["controls"] = controls


func _k(action: String) -> String:
	return Controls.key_label(action)


func _show_page(page: String) -> void:
	_main_box.visible = page == ""
	_info.visible = page == ""
	_back.visible = page != ""
	for p: String in _pages:
		_pages[p].visible = p == page
	_title.text = {"": "Pauza", "settings": "Nastavení", "controls": "Ovládání"}[page]


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(on_press)
	_main_box.add_child(b)
	return b
