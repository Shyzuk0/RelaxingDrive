extends VBoxContainer
## Přemapování kláves (menu Ovládání). Klikni na klávesu u akce a stiskni novou
## klávesu nebo tlačítko myši; Esc zruší. Ukládá autoload Controls.

const UiStyle := preload("res://scripts/ui/ui_style.gd")

var _list: VBoxContainer
var _capturing := ""
var _capture_button: Button
var _hint: Label


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hint = UiStyle.label("Klikni na klávesu a stiskni novou. Esc zruší.", 14, UiStyle.TEXT_DIM)
	add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(500, 390)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	var reset := Button.new()
	reset.text = "Obnovit výchozí klávesy"
	reset.pressed.connect(func() -> void:
		Controls.reset_all()
		_refresh())
	add_child(reset)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			Controls.apply_overrides()
			_refresh()
		else:
			_capturing = "")
	_refresh()


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	for g: Array in Controls.groups_for_menu():
		var head := UiStyle.label(str(g[0]).to_upper(), 14, UiStyle.ACCENT)
		if _list.get_child_count() > 0:
			head.custom_minimum_size = Vector2(0, 30)
			head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_list.add_child(head)
		for item: Array in g[1]:
			_row(item[0], item[1])


func _row(action: String, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := UiStyle.label(text, 16)
	l.custom_minimum_size = Vector2(190, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var clash := Controls.conflicts(action)
	if not clash.is_empty():
		var warn := UiStyle.label("koliduje", 13, Color(1.0, 0.6, 0.5))
		warn.tooltip_text = "Stejná klávesa: " + ", ".join(clash)
		warn.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(warn)
	var b := Button.new()
	b.text = Controls.key_label(action)
	b.custom_minimum_size = Vector2(130, 34)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(func() -> void: _start_capture(action, b))
	row.add_child(b)
	var alt := UiStyle.label(Controls.alt_label(action), 13, UiStyle.TEXT_DIM)
	alt.custom_minimum_size = Vector2(70, 0)
	row.add_child(alt)
	var reset := Button.new()
	reset.text = "↺"
	reset.tooltip_text = "Vrátit výchozí"
	reset.custom_minimum_size = Vector2(34, 34)
	reset.disabled = not Controls.is_remapped(action)
	reset.modulate.a = 1.0 if Controls.is_remapped(action) else 0.25
	reset.pressed.connect(func() -> void:
		Controls.reset_action(action)
		_refresh())
	row.add_child(reset)
	_list.add_child(row)


func _start_capture(action: String, b: Button) -> void:
	if _capture_button and is_instance_valid(_capture_button):
		_capture_button.text = Controls.key_label(_capturing)
	_capturing = action
	_capture_button = b
	b.text = "Stiskni…"


func _input(event: InputEvent) -> void:
	if _capturing == "" or not is_visible_in_tree():
		return
	var done := false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			done = true
		else:
			Controls.rebind(_capturing, event)
			done = true
	elif event is InputEventMouseButton and event.pressed:
		Controls.rebind(_capturing, event)
		done = true
	if done:
		get_viewport().set_input_as_handled()
		_capturing = ""
		_refresh.call_deferred()
