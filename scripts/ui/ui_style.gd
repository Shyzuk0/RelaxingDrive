extends RefCounted
## Sdílený vzhled UI (menu, pauza, HUD, loading screen): barvy, panely, tlačítka.
## Používá se přes `const UiStyle := preload("res://scripts/ui/ui_style.gd")`.
## Písmo Nunito je nastavené pro celý projekt v project.godot (gui/theme/custom_font).

const INK := Color(0.07, 0.08, 0.17)
const PANEL := Color(0.07, 0.08, 0.18, 0.86)
const PANEL_SOFT := Color(0.06, 0.07, 0.15, 0.5)
const ACCENT := Color(1.0, 0.82, 0.55)
const TEXT := Color(0.97, 0.95, 0.9)
const TEXT_DIM := Color(0.97, 0.95, 0.9, 0.62)

static var _theme: Theme


## Téma pro menu: zakulacená tlačítka, posuvníky, zaškrtávátka v barvách hry.
static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 18

	var normal := box(Color(1, 1, 1, 0.07), 12, Color(1, 1, 1, 0.1))
	normal.set_content_margin_all(10)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1.0, 0.82, 0.55, 0.2)
	hover.border_color = Color(1.0, 0.82, 0.55, 0.6)
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(1.0, 0.82, 0.55, 0.32)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(1, 1, 1, 0.03)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(12)
	focus.set_border_width_all(2)
	focus.border_color = Color(1.0, 0.82, 0.55, 0.8)
	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, ACCENT)
		t.set_color("font_focus_color", type, Color.WHITE)
		t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.35))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(s, "CheckBox", empty)

	# Posuvník: tenká dráha, světlá výplň.
	var track := box(Color(1, 1, 1, 0.15), 4)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := box(Color(1.0, 0.82, 0.55, 0.85), 4)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _dot(18, TEXT))
	t.set_icon("grabber_highlight", "HSlider", _dot(18, ACCENT))

	var popup := box(Color(0.09, 0.1, 0.21, 0.97), 10, Color(1, 1, 1, 0.12))
	popup.set_content_margin_all(6)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", box(Color(1.0, 0.82, 0.55, 0.25), 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	var scroll := box(Color(1, 1, 1, 0.05), 4)
	t.set_stylebox("scroll", "VScrollBar", scroll)
	t.set_stylebox("grabber", "VScrollBar", box(Color(1, 1, 1, 0.3), 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(1, 1, 1, 0.45), 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(Color(1.0, 0.82, 0.55, 0.6), 4))
	t.set_stylebox("panel", "PanelContainer", panel())
	_theme = t
	return t


## Zakulacený obdélník.
static func box(color: Color, radius := 14, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(1)
	return s


## Hlavní panel menu (tmavě indigo, jemný teplý okraj).
static func panel(margin := 26) -> StyleBoxFlat:
	var s := box(PANEL, 20, Color(1.0, 0.85, 0.6, 0.28))
	s.set_border_width_all(2)
	s.set_content_margin_all(margin)
	s.shadow_color = Color(0, 0, 0, 0.25)
	s.shadow_size = 18
	return s


## Malá "kartička" HUDu – průhledná, ať nezakrývá krajinu.
static func card(margin := 12) -> StyleBoxFlat:
	var s := box(PANEL_SOFT, 14)
	s.content_margin_left = margin + 4
	s.content_margin_right = margin + 4
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	return s


## Štítek klávesy, např. [E].
static func key_badge(text: String, size := 16) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(Color(1, 1, 1, 0.9), 6)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func label(text: String, size := 18, color := TEXT, outline := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func _dot(size: int, color: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length()
			var a := clampf(c - d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(color, a))
	return ImageTexture.create_from_image(img)
