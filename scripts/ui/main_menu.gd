extends CanvasLayer
## Hlavní menu (homescreen). Běží nad živým světem: svět je pozastavený,
## kamera pomalu krouží kolem domu, hraje příroda. Vytváří ho Game.register_main().
## Pokračovat → kamera doletí k hráči (nebo do kabiny auta) a hra se rozběhne.

const UiStyle := preload("res://scripts/ui/ui_style.gd")
const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const ControlsPanel := preload("res://scripts/ui/controls_panel.gd")

## Kamera v menu: poloměr a výška nad terénem kolem domu, rychlost kroužení.
const ORBIT_RADIUS := 26.0
const ORBIT_HEIGHT := 9.0
const ORBIT_SPEED := 0.035

var _root: Control
var _side: Control
var _buttons: VBoxContainer
var _continue: Button
var _new: Button
var _summary: Label
var _page_panel: PanelContainer
var _page_title: Label
var _pages := {}
var _confirm: PanelContainer
var _camera: Camera3D
var _angle := 0.0
var _flying := false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_camera = Camera3D.new()
	_camera.name = "MenuCamera"
	_camera.fov = 60.0
	_camera.far = 1500.0
	_camera.process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().add_child.call_deferred(_camera)
	_build()
	_root.visible = false
	# Úvodní úhel tak, aby byl dům vidět zepředu (od silnice).
	var house := _house()
	if house:
		var f := house.global_basis.z
		_angle = atan2(f.x, f.z) + 0.6


func open() -> void:
	_flying = false
	_root.visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.6)
	_show_page("")
	_confirm.visible = false
	var has := Game.has_save()
	_continue.text = "Pokračovat" if has else "Začít cestu"
	_new.visible = has
	_summary.text = Game.save_summary()
	_summary.visible = has
	if not _camera.is_inside_tree():
		await _camera.tree_entered
	_update_camera(0.0)
	_camera.current = true
	_continue.grab_focus.call_deferred()


func close() -> void:
	var t := create_tween()
	t.tween_property(_root, "modulate:a", 0.0, 0.35)
	t.tween_callback(func() -> void: _root.visible = false)


func hide_now() -> void:
	_root.visible = false
	_flying = false


## Plynule přeletí kamerou na cílové místo (pak předá řízení hře).
func fly_to(target: Transform3D) -> void:
	_flying = true
	var start := _camera.global_transform
	var t := create_tween()
	t.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_method(func(k: float) -> void:
		_camera.global_transform = start.interpolate_with(target, k)
		_camera.fov = lerpf(60.0, 72.0, k), 0.0, 1.0, 1.6)
	# Ke konci letu krátké zatmění (kamera by jinak proletěla střechou domu).
	t.parallel().tween_callback(func() -> void: Game.fade(1.0, 0.45)).set_delay(1.15)
	await t.finished


func _process(delta: float) -> void:
	if _root.visible and not _flying and _camera.is_inside_tree():
		_update_camera(delta)


func _update_camera(delta: float) -> void:
	var house := _house()
	if house == null:
		return
	_angle += delta * ORBIT_SPEED
	var c := house.global_position
	var world = get_parent().get_node_or_null("World")
	var pos := c + Vector3(sin(_angle), 0.0, cos(_angle)) * ORBIT_RADIUS
	var ground: float = world.height_at(pos.x, pos.z) if world else c.y
	pos.y = maxf(ground, c.y) + ORBIT_HEIGHT + sin(_angle * 2.0) * 1.2
	_camera.global_position = pos
	_camera.look_at(c + Vector3(0, 3.0, 0) - (pos - c).normalized() * 6.0, Vector3.UP)


func _house() -> Node3D:
	return get_parent().get_node_or_null("House") as Node3D


# --- Stavba UI ---------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiStyle.theme()
	add_child(_root)

	# Levý pruh s přechodem do průhledna (krajina zůstává vidět).
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.04, 0.04, 0.12, 0.82))
	grad.set_color(1, Color(0.04, 0.04, 0.12, 0.0))
	grad.add_point(0.55, Color(0.04, 0.04, 0.12, 0.6))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 4
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 760
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)

	_side = VBoxContainer.new()
	_side.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_side.offset_left = 90
	_side.offset_right = 520
	_side.offset_top = 0
	_side.alignment = BoxContainer.ALIGNMENT_CENTER
	_side.add_theme_constant_override("separation", 10)
	_root.add_child(_side)

	var title := UiStyle.label("Relaxing Drive", 64, UiStyle.TEXT, true)
	_side.add_child(title)
	var sub := UiStyle.label("klidná cesta krajinou", 22, UiStyle.ACCENT)
	_side.add_child(sub)
	_summary = UiStyle.label("", 15, UiStyle.TEXT_DIM)
	_side.add_child(_summary)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	_side.add_child(gap)

	_buttons = VBoxContainer.new()
	_buttons.custom_minimum_size = Vector2(300, 0)
	_buttons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_buttons.add_theme_constant_override("separation", 10)
	_side.add_child(_buttons)
	_continue = _button("Pokračovat", func() -> void: Game.continue_game())
	_new = _button("Nová hra", func() -> void: _confirm.visible = true)
	_button("Nastavení", func() -> void: _show_page("settings"))
	_button("Ovládání", func() -> void: _show_page("controls"))
	_button("Ukončit", func() -> void: Game.quit_game())

	var foot := UiStyle.label("Esc v jízdě = pauza · %s zen režim · %s cesta domů (drž)" % [
			Controls.key_label("zen_mode"), Controls.key_label("travel_home")], 13, UiStyle.TEXT_DIM)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 90
	foot.offset_top = -50
	foot.offset_bottom = -26
	_root.add_child(foot)

	# Pravý panel pro nastavení / ovládání.
	_page_panel = PanelContainer.new()
	_page_panel.add_theme_stylebox_override("panel", UiStyle.panel(26))
	_page_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_page_panel.offset_left = -640
	_page_panel.offset_right = -70
	_page_panel.offset_top = 70
	_page_panel.offset_bottom = -70
	_root.add_child(_page_panel)
	var pbox := VBoxContainer.new()
	pbox.add_theme_constant_override("separation", 12)
	_page_panel.add_child(pbox)
	var phead := HBoxContainer.new()
	pbox.add_child(phead)
	_page_title = UiStyle.label("", 28)
	_page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phead.add_child(_page_title)
	var close_b := Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(42, 40)
	close_b.pressed.connect(func() -> void: _show_page(""))
	phead.add_child(close_b)
	var settings := SettingsPanel.new()
	pbox.add_child(settings)
	_pages["settings"] = settings
	var controls := ControlsPanel.new()
	pbox.add_child(controls)
	_pages["controls"] = controls

	_build_confirm()


func _build_confirm() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	_confirm = PanelContainer.new()
	_confirm.add_theme_stylebox_override("panel", UiStyle.panel(30))
	center.add_child(_confirm)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_confirm.add_child(box)
	box.add_child(UiStyle.label("Začít novou hru?", 28))
	var l := UiStyle.label("Smaže se uložená cesta, fotky v deníku i nalezené kazety.\nNastavení a klávesy zůstanou.", 16, UiStyle.TEXT_DIM)
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	var no := Button.new()
	no.text = "Zpět"
	no.custom_minimum_size = Vector2(130, 42)
	no.pressed.connect(func() -> void: _confirm.visible = false)
	row.add_child(no)
	var yes := Button.new()
	yes.text = "Ano, začít znovu"
	yes.custom_minimum_size = Vector2(200, 42)
	yes.pressed.connect(func() -> void:
		_confirm.visible = false
		Game.new_game())
	row.add_child(yes)


func _show_page(page: String) -> void:
	_page_panel.visible = page != ""
	for p: String in _pages:
		_pages[p].visible = p == page
	_page_title.text = {"": "", "settings": "Nastavení", "controls": "Ovládání"}[page]


func _unhandled_input(event: InputEvent) -> void:
	if not _root.visible:
		return
	if event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
		if _confirm.visible:
			_confirm.visible = false
		elif _page_panel.visible:
			_show_page("")


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 50)
	b.add_theme_font_size_override("font_size", 21)
	b.pressed.connect(on_press)
	_buttons.add_child(b)
	return b
