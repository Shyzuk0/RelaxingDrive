extends CanvasLayer
## Cestovní deník: kniha se dvěma stránkami. B otevře/zavře, A/D (šipky, kolečko) listuje.
## Obsah: úvod se statistikou, seznam všech druhů míst (neobjevené jako "· · ·"),
## pak stránka pro každé vyfocené místo s fotkou, volné snímky a nalezené kazety.
## Při otevřené knize se hra pozastaví.

const Catalog := preload("res://scripts/discovery/poi_catalog.gd")
const Sfx := preload("res://scripts/discovery/sfx.gd")
const Lore := preload("res://scripts/discovery/lore.gd")
const UiKit := preload("res://scripts/discovery/ui_kit.gd")

const BOOK_SIZE := Vector2(1280, 760)
const PAGE_SIZE := Vector2(600, 710)
const INK := Color("3b2f2a")
const INK_SOFT := Color("7a6a5c")
const PEN := Color("34508a")
const ACCENT := Color("a8553a")
const PAPER := Color("f4ecd8")

var is_open := false

var _discovery: Node
var _dim: ColorRect
var _book: Control
var _pages_root: Array[Control] = []
var _page_numbers: Array[Label] = []
var _pages: Array = []
var _spread := 0
var _paused_by_me := false
var _no_journal_hint_shown := false


func setup(discovery: Node) -> void:
	_discovery = discovery
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	discovery.photo_added.connect(_on_photo_added)
	get_viewport().size_changed.connect(_layout)


func _input(event: InputEvent) -> void:
	if is_open:
		if event.is_action_pressed("journal_toggle") or event.is_action_pressed("pause_menu"):
			get_viewport().set_input_as_handled()
			close()
		elif event.is_action_pressed("move_right") or event.is_action_pressed("camera_zoom_out"):
			get_viewport().set_input_as_handled()
			_turn(1)
		elif event.is_action_pressed("move_left") or event.is_action_pressed("camera_zoom_in"):
			get_viewport().set_input_as_handled()
			_turn(-1)
		elif event is InputEventKey or event is InputEventMouseButton:
			# Ostatní klávesy hra při otevřené knize nedostane.
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("journal_toggle") and not get_tree().paused:
		if _discovery.has_journal:
			get_viewport().set_input_as_handled()
			open()
		elif not _discovery.in_vehicle and not _no_journal_hint_shown:
			_no_journal_hint_shown = true
			GameEvents.toast("Deník zatím nemáš. Možná ho najdeš v autě…")


func open() -> void:
	if is_open:
		return
	is_open = true
	_rebuild_pages()
	_spread = clampi(_spread, 0, _spread_count() - 1)
	_show_spread()
	_layout()
	visible = true
	if _discovery.photo_camera:
		_discovery.photo_camera.hide_preview()
	if not get_tree().paused:
		get_tree().paused = true
		_paused_by_me = true
	_book.modulate.a = 0.0
	_book.position.y += 30.0
	var t := create_tween().set_parallel()
	t.tween_property(_book, "modulate:a", 1.0, 0.25)
	t.tween_property(_book, "position:y", _book.position.y - 30.0, 0.3) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(_dim, "color:a", 0.55, 0.25)
	Sfx.play(self, Sfx.page(), -8.0)


func close() -> void:
	if not is_open:
		return
	is_open = false
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	var t := create_tween().set_parallel()
	t.tween_property(_book, "modulate:a", 0.0, 0.18)
	t.tween_property(_dim, "color:a", 0.0, 0.18)
	t.chain().tween_callback(func() -> void:
		if not is_open:
			visible = false)


func _on_photo_added(photo: Dictionary) -> void:
	# Příště otevřít rovnou na stránce s nejnovější fotkou.
	_rebuild_pages()
	for i in _pages.size():
		var p: Dictionary = _pages[i]
		if photo.kind != "" and p.type == "entry" and p.kind == photo.kind:
			_spread = i / 2
			return
		if photo.kind == "" and p.type == "album" and (p.photos as Array).has(photo):
			_spread = i / 2
			return


func _turn(dir: int) -> void:
	var next := clampi(_spread + dir, 0, _spread_count() - 1)
	if next == _spread:
		return
	_spread = next
	Sfx.play(self, Sfx.page(), -8.0)
	for root in _pages_root:
		root.modulate.a = 0.0
	_show_spread()
	var t := create_tween().set_parallel()
	for root in _pages_root:
		t.tween_property(root, "modulate:a", 1.0, 0.2)


func _spread_count() -> int:
	return maxi(1, ceili(_pages.size() / 2.0))


# --- Obsah ---------------------------------------------------------------------------

func _rebuild_pages() -> void:
	_pages = [{type = "intro"}, {type = "contents"}, {type = "map"}, {type = "souvenirs"}]
	for k: String in _discovery.kinds_found:
		_pages.append({type = "entry", kind = k})
	for i in _discovery.story_pages:
		_pages.append({type = "story", index = i})
	_pages.append({type = "sky"})
	var free: Array = _discovery.photos_of("")
	for i in range(0, free.size(), 4):
		_pages.append({type = "album", photos = free.slice(i, i + 4)})
	if not _discovery.cassettes.is_empty():
		_pages.append({type = "cassettes"})
	if _pages.size() % 2 == 1:
		_pages.append({type = "blank"})


func _show_spread() -> void:
	for side in 2:
		var root := _pages_root[side]
		for c in root.get_children():
			c.queue_free()
		var idx := _spread * 2 + side
		if idx < _pages.size():
			_fill_page(root, _pages[idx])
		_page_numbers[side].text = str(idx + 1)


func _fill_page(root: Control, page: Dictionary) -> void:
	match page.type:
		"intro":
			_fill_intro(root)
		"contents":
			_fill_contents(root)
		"entry":
			_fill_entry(root, page.kind)
		"album":
			_fill_album(root, page.photos)
		"cassettes":
			_fill_cassettes(root)
		"map":
			_fill_map(root)
		"souvenirs":
			_fill_souvenirs(root)
		"story":
			_fill_story(root, page.index)
		"sky":
			_fill_sky(root)
		"blank":
			var l := _text(root, "Tady je ještě místo\nna další cesty…", 20, Vector2(0, 300), PAGE_SIZE.x, INK_SOFT)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _fill_intro(root: Control) -> void:
	var total := Catalog.KINDS.size()
	var found: int = _discovery.kinds_found.size()
	var t := _text(root, "Cestovní deník", 44, Vector2(0, 70), PAGE_SIZE.x, INK)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _text(root, "zápisky z klidných cest", 18, Vector2(0, 130), PAGE_SIZE.x, INK_SOFT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Malá kresba krajiny perem
	var doodle := Control.new()
	doodle.position = Vector2(150, 180)
	doodle.size = Vector2(300, 130)
	doodle.draw.connect(func() -> void:
		var hills := PackedVector2Array()
		for i in 31:
			var x := i * 10.0
			hills.append(Vector2(x, 95.0 - sin(i * 0.35) * 22.0 - sin(i * 0.9) * 6.0))
		doodle.draw_polyline(hills, PEN, 2.0, true)
		doodle.draw_arc(Vector2(230, 30), 16.0, 0.0, TAU, 24, ACCENT, 2.0)
		for k in 8:
			var a := k * TAU / 8.0
			doodle.draw_line(Vector2(230, 30) + Vector2(cos(a), sin(a)) * 21.0,
					Vector2(230, 30) + Vector2(cos(a), sin(a)) * 27.0, ACCENT, 2.0)
		doodle.draw_line(Vector2(60, 70), Vector2(60, 40), PEN, 2.0)
		doodle.draw_circle(Vector2(60, 34), 10.0, Color(PEN, 0.25)))
	root.add_child(doodle)
	_line(root, 340.0)
	var stats := "Den cesty:  %d\nObjevená místa:  %d z %d\nHvězdičky za záběry:  %d z %d\nSuvenýry:  %d z %d\nZápisky mapaře:  %d z %d\nSouhvězdí:  %d z %d" % [
		_discovery.day, found, total, _discovery.total_stars(), total * 3,
		_discovery.souvenirs.size(), Lore.SOUVENIRS.size(),
		_discovery.story_pages, Lore.STORY.size(),
		_discovery.constellations.size(), Lore.CONSTELLATIONS.size()]
	_text(root, stats, 19, Vector2(60, 362), PAGE_SIZE.x - 120, INK)
	_text(root, "Drž pravé tlačítko myši a levým cvakni. Tab mění filtr. " +
			"Míř přesně a počkej na hezkou chvíli – za dobrý záběr jsou hvězdičky.",
			16, Vector2(60, 560), PAGE_SIZE.x - 120, INK_SOFT)
	var nav := _text(root, "A / D listovat   ·   B zavřít", 15, Vector2(0, 672), PAGE_SIZE.x, INK_SOFT)
	nav.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _fill_contents(root: Control) -> void:
	_text(root, "Místa k objevení", 30, Vector2(40, 36), PAGE_SIZE.x - 80, INK)
	_line(root, 86.0)
	var kinds := Catalog.KINDS
	var half := ceili(kinds.size() / 2.0)
	for i in kinds.size():
		var k: Dictionary = kinds[i]
		var col := i / half
		var row := i % half
		var pos := Vector2(40 + col * 270, 104 + row * 38)
		var found: bool = _discovery.is_found(k.id)
		var txt := "·  ·  ·"
		var color := Color(INK_SOFT, 0.6)
		if found:
			txt = "✓ %s" % k.name
			var n: int = _discovery.photos_of(k.id).size()
			if n > 1:
				txt += "  ×%d" % n
			color = INK
		var l := _text(root, txt, 16, pos, 262, color)
		l.clip_text = true
	var n_found: int = _discovery.kinds_found.size()
	var foot := _text(root, "%d / %d" % [n_found, kinds.size()], 18, Vector2(0, 680), PAGE_SIZE.x, ACCENT)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _fill_entry(root: Control, kind_id: String) -> void:
	var k := Catalog.kind(kind_id)
	var shots: Array = _discovery.photos_of(kind_id)
	var type_name := {landmark = "místo u cesty", moment = "setkání na cestě", lake = "u jezírka"}
	_text(root, str(type_name.get(k.type, "")).to_upper(), 13, Vector2(40, 30), 400, ACCENT)
	_text(root, k.name, 30, Vector2(40, 48), PAGE_SIZE.x - 80, INK)
	var latest: Dictionary = {}
	for p: Dictionary in shots:
		if latest.is_empty() or int(p.get("stars", 1)) >= int(latest.get("stars", 1)):
			latest = p
	var st := UiKit.stars(int(latest.get("stars", 1)), 3, 22.0)
	st.position = Vector2(PAGE_SIZE.x - 44 - st.size.x, 58)
	root.add_child(st)
	var tilt := deg_to_rad(float(hash(kind_id) % 5 - 2) * 0.8)
	_polaroid(root, latest, Vector2(44, 108), Vector2(512, 288), tilt,
			"Den %d · %s" % [latest.get("day", 1), latest.get("time", "")] if not latest.is_empty() else "")
	var desc := _text(root, k.desc, 18, Vector2(44, 470), PAGE_SIZE.x - 88, INK)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tags: Array = latest.get("tags", [])
	var notes: Array[String] = []
	if not tags.is_empty():
		notes.append("Vzácný snímek: " + ", ".join(tags))
	if str(latest.get("filter", "Bez filtru")) != "Bez filtru":
		notes.append("Filtr: " + str(latest.filter))
	if not notes.is_empty():
		_text(root, "   ·   ".join(notes), 14, Vector2(44, 548), PAGE_SIZE.x - 88, ACCENT)
	if shots.size() > 1:
		_text(root, "Další snímky (%d)" % (shots.size() - 1), 14, Vector2(44, 588), 300, INK_SOFT)
		var others := shots.slice(maxi(0, shots.size() - 5), shots.size() - 1)
		others.reverse()
		for i in mini(others.size(), 4):
			var tr := TextureRect.new()
			tr.texture = _discovery.photo_texture(others[i])
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.position = Vector2(44 + i * 130, 610)
			tr.size = Vector2(120, 68)
			root.add_child(tr)
	else:
		var first := _text(root, "Poprvé vyfoceno: den %d v %s" % [latest.get("day", 1), latest.get("time", "")],
				14, Vector2(44, 650), PAGE_SIZE.x - 88, INK_SOFT)
		first.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _fill_album(root: Control, photos: Array) -> void:
	_text(root, "Volné snímky", 30, Vector2(40, 36), PAGE_SIZE.x - 80, INK)
	_line(root, 86.0)
	for i in photos.size():
		var p: Dictionary = photos[i]
		var pos := Vector2(40 + (i % 2) * 272, 112 + (i / 2) * 290)
		var tilt := deg_to_rad(float((p.id * 7) % 5 - 2) * 1.1)
		_polaroid(root, p, pos, Vector2(236, 133), tilt, "Den %d · %s" % [p.day, p.time])


func _fill_souvenirs(root: Control) -> void:
	_text(root, "Suvenýry z cest", 30, Vector2(40, 36), PAGE_SIZE.x - 80, INK)
	_line(root, 86.0)
	var ids := Lore.SOUVENIRS.keys()
	var half := ceili(ids.size() / 2.0)
	for i in ids.size():
		var id: String = ids[i]
		var pos := Vector2(40 + (i / half) * 270, 102 + (i % half) * 44)
		var has: bool = _discovery.has_souvenir(id)
		var s: Dictionary = Lore.SOUVENIRS[id]
		var dot := ColorRect.new()
		dot.color = s.color if has else Color(INK_SOFT, 0.25)
		dot.size = Vector2(12, 12)
		dot.position = pos + Vector2(0, 6)
		root.add_child(dot)
		var l := _text(root, s.name if has else "·  ·  ·", 15, pos + Vector2(20, 0), 240, INK if has else Color(INK_SOFT, 0.6))
		l.clip_text = true
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		if has:
			var d := _text(root, Catalog.kind(id).get("name", ""), 11, pos + Vector2(20, 20), 240, INK_SOFT)
			d.autowrap_mode = TextServer.AUTOWRAP_OFF
			d.clip_text = true
	var foot := _text(root, "Suvenýry leží u míst podél cest – na malém kamenném podstavci.", 14,
			Vector2(40, 640), PAGE_SIZE.x - 80, INK_SOFT)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _fill_story(root: Control, index: int) -> void:
	_text(root, "ZÁPISKY STARÉHO MAPAŘE", 13, Vector2(44, 30), 400, ACCENT)
	_text(root, "List %d" % (index + 1), 30, Vector2(44, 48), PAGE_SIZE.x - 88, INK)
	_line(root, 98.0)
	var body := _text(root, Lore.STORY[index].text, 20, Vector2(52, 124), PAGE_SIZE.x - 104, PEN)
	body.add_theme_constant_override("line_spacing", 10)
	if index == _discovery.story_pages - 1 and _discovery.story_pages < Lore.STORY.size():
		var hint := _text(root, "(další list ještě nemáš)", 14, Vector2(44, 650), PAGE_SIZE.x - 88, INK_SOFT)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _fill_sky(root: Control) -> void:
	_text(root, "Souhvězdí", 30, Vector2(40, 36), PAGE_SIZE.x - 80, INK)
	_line(root, 86.0)
	var cs := Lore.CONSTELLATIONS
	for i in cs.size():
		var c: Dictionary = cs[i]
		var found: bool = _discovery.constellations.has(c.id)
		var cell := Control.new()
		cell.position = Vector2(40 + (i % 2) * 270, 100 + (i / 2) * 180)
		cell.size = Vector2(250, 170)
		cell.draw.connect(func() -> void:
			var center := Vector2(125, 70)
			var pts: Array[Vector2] = []
			for sv: Vector2 in c.stars:
				pts.append(center + Vector2(sv.x, -sv.y) * 5.5)
			if found:
				for pair: Array in c.lines:
					cell.draw_line(pts[pair[0]], pts[pair[1]], Color(PEN, 0.6), 1.5, true)
				for p in pts:
					cell.draw_circle(p, 3.5, PEN)
			else:
				cell.draw_string(ThemeDB.fallback_font, center + Vector2(-8, 12), "?",
						HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color(INK_SOFT, 0.4)))
		root.add_child(cell)
		var name_l := _text(cell, c.name if found else "·  ·  ·", 15, Vector2(0, 128), 250, INK if found else INK_SOFT)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var foot := _text(root, "Hledej je v noci dalekohledem u domu.", 14, Vector2(40, 650), PAGE_SIZE.x - 80, INK_SOFT)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Mapa, která se kreslí: jen projeté úseky silnice, viděná místa a domov.
func _fill_map(root: Control) -> void:
	_text(root, "Mapa kraje", 30, Vector2(40, 36), PAGE_SIZE.x - 80, INK)
	_line(root, 86.0)
	var pm = _discovery.poi_manager
	var world = pm._world if pm else null
	if world == null or not ("road_points" in world):
		return
	var pts: PackedVector3Array = world.road_points
	var visited: PackedByteArray = _discovery.visited
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	var span := maxf(hi.x - lo.x, hi.y - lo.y) * 1.12
	var mid := (lo + hi) * 0.5
	var area := Rect2(50, 100, 500, 500)
	var to_page := func(x: float, z: float) -> Vector2:
		return area.position + (Vector2(x, z) - mid + Vector2(span, span) * 0.5) / span * area.size
	var map := Control.new()
	map.size = PAGE_SIZE
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count := 0
	for b in visited:
		count += b
	map.draw.connect(func() -> void:
		# Jezírko a domov
		if "lake_center" in world:
			var lc: Vector2 = world.lake_center
			var lp: Vector2 = to_page.call(lc.x, lc.y)
			var lr: float = 42.0 / span * area.size.x
			map.draw_circle(lp, lr, Color("9cc4dd", 0.55))
			map.draw_arc(lp, lr, 0.0, TAU, 32, Color(PEN, 0.5), 1.5, true)
		if world.has_method("house_xz"):
			var h: Vector2 = world.house_xz()
			var hp: Vector2 = to_page.call(h.x, h.y)
			map.draw_colored_polygon(PackedVector2Array([hp + Vector2(-7, 2), hp + Vector2(0, -7), hp + Vector2(7, 2)]), ACCENT)
			map.draw_rect(Rect2(hp + Vector2(-5, 2), Vector2(10, 7)), ACCENT)
			map.draw_string(ThemeDB.fallback_font, hp + Vector2(10, 6), "domov", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_SOFT)
		# Projeté úseky silnice perem (s lehkým "ručním" chvěním)
		var n := pts.size()
		var run := PackedVector2Array()
		for i in n + 1:
			var j: int = i % n
			var on: bool = j < visited.size() and visited[j] == 1
			if on:
				var w: Vector2 = Vector2(sin(j * 1.7), cos(j * 2.3)) * 0.8
				run.append(to_page.call(pts[j].x, pts[j].z) + w)
			if (not on or i == n) and run.size() > 1:
				map.draw_polyline(run, PEN, 3.0, true)
			if not on:
				run = PackedVector2Array()
		# Viděná místa: plné = vyfocené, prázdné = zatím ne
		if pm:
			for l: Dictionary in pm.landmarks:
				if not _discovery.seen_landmarks.has(int(l.index)):
					continue
				var mp: Vector2 = to_page.call(l.pos.x, l.pos.z)
				if _discovery.is_found(l.kind):
					map.draw_circle(mp, 4.5, ACCENT)
				else:
					map.draw_arc(mp, 4.5, 0.0, TAU, 12, ACCENT, 1.5, true)
		# Kde jsi teď
		var cam := get_viewport().get_camera_3d()
		if cam:
			var cp: Vector2 = to_page.call(cam.global_position.x, cam.global_position.z)
			map.draw_circle(cp, 6.0, Color("d94f4f"))
			map.draw_arc(cp, 9.0, 0.0, TAU, 16, Color("d94f4f", 0.5), 1.5, true)
		# Sever
		var np := Vector2(area.end.x - 20, area.position.y + 10)
		map.draw_line(np + Vector2(0, 22), np, INK, 2.0, true)
		map.draw_colored_polygon(PackedVector2Array([np, np + Vector2(-5, 9), np + Vector2(5, 9)]), INK)
		map.draw_string(ThemeDB.fallback_font, np + Vector2(-5, 40), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK))
	root.add_child(map)
	var pct := roundi(100.0 * count / maxf(1.0, pts.size()))
	var foot := _text(root, "Projeto %d %% silnic   ·   ● vyfocené místo   ○ zatím jen viděné" % pct,
			14, Vector2(40, 640), PAGE_SIZE.x - 80, INK_SOFT)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _fill_cassettes(root: Control) -> void:
	_text(root, "Nalezené kazety", 30, Vector2(40, 36), PAGE_SIZE.x - 80, INK)
	_line(root, 86.0)
	var y := 110.0
	for c: Dictionary in _discovery.cassettes:
		_text(root, "▣  %s" % c.get("title", c.get("id", "?")), 19, Vector2(50, y), PAGE_SIZE.x - 100, INK)
		y += 36.0


# --- Stavební kousky stránek ----------------------------------------------------------

func _text(parent: Control, txt: String, size: int, pos: Vector2, width: float, color: Color) -> Label:
	var l := Label.new()
	# Zalamování musí být zapnuté dřív, než se nastaví šířka (jinak se label roztáhne).
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = txt
	l.position = pos
	l.size = Vector2(width, 0)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _line(parent: Control, y: float) -> void:
	var r := ColorRect.new()
	r.color = Color(ACCENT, 0.5)
	r.position = Vector2(40, y)
	r.size = Vector2(PAGE_SIZE.x - 80, 2)
	parent.add_child(r)


## Fotka v bílém rámečku s páskou a popiskem perem.
func _polaroid(parent: Control, photo: Dictionary, pos: Vector2, img_size: Vector2, tilt: float, caption: String) -> void:
	var pad := 12.0
	var bottom := 44.0
	var frame := Panel.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("fffdf7")
	st.set_corner_radius_all(2)
	st.shadow_color = Color(0.25, 0.18, 0.1, 0.28)
	st.shadow_size = 8
	st.shadow_offset = Vector2(2, 4)
	frame.add_theme_stylebox_override("panel", st)
	frame.position = pos
	frame.size = img_size + Vector2(pad * 2.0, pad + bottom)
	frame.pivot_offset = frame.size * 0.5
	frame.rotation = tilt
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(frame)
	var tex: Texture2D = _discovery.photo_texture(photo) if not photo.is_empty() else null
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(pad, pad)
		tr.size = img_size
		frame.add_child(tr)
		# Teplý filmový nádech
		var warm := ColorRect.new()
		warm.color = Color(1.0, 0.85, 0.6, 0.08)
		warm.position = tr.position
		warm.size = img_size
		frame.add_child(warm)
	else:
		var empty := ColorRect.new()
		empty.color = Color("ddd3bd")
		empty.position = Vector2(pad, pad)
		empty.size = img_size
		frame.add_child(empty)
		var q := _text(frame, "(fotka se nenačetla)", 14, Vector2(pad, pad + img_size.y * 0.45), img_size.x, INK_SOFT)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cap := _text(frame, caption, 16 if img_size.x > 300 else 13, Vector2(pad, pad + img_size.y + 8), img_size.x, PEN)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Lepicí páska
	var tape := ColorRect.new()
	tape.color = Color(0.98, 0.93, 0.7, 0.7)
	tape.size = Vector2(minf(110.0, img_size.x * 0.4), 26)
	tape.position = Vector2(frame.size.x * 0.5 - tape.size.x * 0.5, -12)
	tape.pivot_offset = tape.size * 0.5
	tape.rotation = -tilt * 2.0 + 0.04
	frame.add_child(tape)


# --- Kniha ---------------------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.04, 0.03, 0.06, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_dim)

	_book = Control.new()
	_book.size = BOOK_SIZE
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_book)

	var cover := Panel.new()
	var cs := StyleBoxFlat.new()
	cs.bg_color = Color("6e4330")
	cs.set_corner_radius_all(22)
	cs.border_color = Color("4e2e20")
	cs.set_border_width_all(4)
	cs.shadow_color = Color(0, 0, 0, 0.45)
	cs.shadow_size = 30
	cs.shadow_offset = Vector2(0, 12)
	cover.add_theme_stylebox_override("panel", cs)
	cover.size = BOOK_SIZE
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(cover)

	for side in 2:
		var page := Panel.new()
		var ps := StyleBoxFlat.new()
		ps.bg_color = PAPER
		ps.corner_radius_top_left = 8 if side == 0 else 2
		ps.corner_radius_bottom_left = 8 if side == 0 else 2
		ps.corner_radius_top_right = 2 if side == 0 else 8
		ps.corner_radius_bottom_right = 2 if side == 0 else 8
		page.add_theme_stylebox_override("panel", ps)
		page.position = Vector2(30 + side * 620, 25)
		page.size = PAGE_SIZE
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.clip_contents = true
		_book.add_child(page)
		# Stín u hřbetu
		var shade := ColorRect.new()
		shade.color = Color(0.45, 0.32, 0.2, 0.18)
		shade.size = Vector2(22, PAGE_SIZE.y)
		shade.position = Vector2(PAGE_SIZE.x - 22 if side == 0 else 0, 0)
		page.add_child(shade)
		var content := Control.new()
		content.size = PAGE_SIZE
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(content)
		_pages_root.append(content)
		var num := Label.new()
		num.add_theme_font_size_override("font_size", 14)
		num.add_theme_color_override("font_color", INK_SOFT)
		num.position = Vector2(24 if side == 0 else PAGE_SIZE.x - 50, PAGE_SIZE.y - 32)
		num.size = Vector2(30, 20)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(num)
		_page_numbers.append(num)

	# Záložka
	var ribbon := ColorRect.new()
	ribbon.color = Color("b8443a")
	ribbon.position = Vector2(BOOK_SIZE.x * 0.5 + 40, BOOK_SIZE.y - 30)
	ribbon.size = Vector2(18, 70)
	_book.add_child(ribbon)
	_layout()


func _layout() -> void:
	if _book == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var s := minf(minf(vp.x / (BOOK_SIZE.x + 80.0), vp.y / (BOOK_SIZE.y + 110.0)), 1.25)
	_book.scale = Vector2.ONE * s
	_book.position = (vp - BOOK_SIZE * s) * 0.5 - Vector2(0, 10)
