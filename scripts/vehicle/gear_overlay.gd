extends Control
## Malá nápověda k řazení: schéma "H" s polohou páky a pedály (spojka, brzda, plyn).
## Ukáže se, když držíš páku (levé tlačítko myši), a chvíli po zařazení.
## Vpravo dole je pořád převod a otáčky. Auto sem každý snímek zapisuje stav.

## Brány převodovky: převod -> Vector2(sloupec, řada), řada -1 = nahoře, 1 = dole.
var gates := {}
var knob := Vector2.ZERO
var gear := 0
var rpm := 0.0
var redline := 5800.0
var clutch := 0.0
var brake := 0.0
var throttle := 0.0
var engine_on := true
var grabbing := false
var lights_text := ""

var _show := 0.0
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()


func flash() -> void:
	_show = 2.0


func _process(delta: float) -> void:
	if grabbing:
		_show = 2.0
	else:
		_show = maxf(_show - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	var vp := size
	# Převod a otáčky – vpravo dole nad rychlostí.
	var gear_txt := "R" if gear < 0 else ("N" if gear == 0 else str(gear))
	var info := "%s   ·   %d ot/min" % [gear_txt, int(rpm / 50.0) * 50]
	if not engine_on:
		info = "%s   ·   motor stojí" % gear_txt
	_text(Vector2(vp.x - 20.0, vp.y - 62.0), info, 20, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 1, 1, 0.9))
	if lights_text != "":
		_text(Vector2(vp.x - 20.0, vp.y - 92.0), lights_text, 16, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 1, 1, 0.75))

	var a := clampf(_show / 0.5, 0.0, 1.0)
	if a <= 0.0:
		return
	var cell := 34.0
	var cols: Array[float] = []
	for g in gates:
		cols.append(gates[g].x)
	var min_c: float = cols.min()
	var max_c: float = cols.max()
	var center := Vector2(vp.x * 0.5 - (min_c + max_c) * 0.5 * cell, vp.y - 120.0)
	var line := Color(1, 1, 1, 0.55 * a)
	var bg := Rect2(center + Vector2(min_c * cell - 30.0, -cell - 30.0),
			Vector2((max_c - min_c) * cell + 60.0 + 150.0, cell * 2.0 + 60.0))
	draw_rect(bg, Color(0.05, 0.06, 0.1, 0.45 * a))
	draw_line(center + Vector2(min_c * cell, 0), center + Vector2(max_c * cell, 0), line, 3.0)
	for g: int in gates:
		var gp: Vector2 = gates[g]
		var p := center + gp * cell
		draw_line(center + Vector2(gp.x * cell, 0), p, line, 3.0)
		var label := "R" if g < 0 else str(g)
		var col := Color(1.0, 0.85, 0.5, a) if g == gear else Color(1, 1, 1, 0.8 * a)
		_text(p + Vector2(0, -12.0 if gp.y < 0 else 26.0), label, 16, HORIZONTAL_ALIGNMENT_CENTER, col)
	var kp := center + knob * cell
	draw_circle(kp, 9.0, Color(0.95, 0.88, 0.7, a))
	draw_circle(kp, 9.0, Color(0, 0, 0, 0.4 * a), false, 2.0)

	# Pedály: spojka, brzda, plyn.
	var px := center.x + max_c * cell + 50.0
	var names := ["S", "B", "P"]
	var vals := [clutch, brake, throttle]
	var cols_c := [Color("8fc7ff"), Color("ff8a7a"), Color("9be38f")]
	for i in 3:
		var x := px + i * 34.0
		var r := Rect2(Vector2(x, center.y - cell), Vector2(16.0, cell * 2.0))
		draw_rect(r, Color(1, 1, 1, 0.15 * a))
		var h: float = r.size.y * vals[i]
		draw_rect(Rect2(Vector2(x, r.end.y - h), Vector2(16.0, h)), Color(cols_c[i], 0.85 * a))
		_text(Vector2(x + 8.0, r.end.y + 20.0), names[i], 14, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.8 * a))


func _text(pos: Vector2, txt: String, fsize: int, align: HorizontalAlignment, color: Color) -> void:
	var w := 400.0
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w * 0.5
	draw_string_outline(_font, Vector2(x, pos.y), txt, align, w, fsize, 5, Color(0, 0, 0, 0.5 * color.a))
	draw_string(_font, Vector2(x, pos.y), txt, align, w, fsize, color)
