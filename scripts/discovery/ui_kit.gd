extends RefCounted
## Drobnosti pro UI objevování: kreslené hvězdičky hodnocení.


## Control, který nakreslí `count` plných hvězdiček z `total`.
static func stars(count: int, total := 3, size := 18.0, color := Color("e0a63a")) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(total * size * 1.15, size)
	c.size = c.custom_minimum_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		for i in total:
			var center := Vector2(size * 0.55 + i * size * 1.15, size * 0.5)
			var pts := star_points(center, size * 0.5, size * 0.21)
			if i < count:
				c.draw_colored_polygon(pts, color)
			var outline := pts.duplicate()
			outline.append(pts[0])
			c.draw_polyline(outline, color.darkened(0.25), 1.5, true))
	return c


static func star_points(center: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI * 0.5 + k * PI / 5.0
		var r := r_out if k % 2 == 0 else r_in
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts
