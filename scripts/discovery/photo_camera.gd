extends CanvasLayer
## Foťák: drž pravé tlačítko myši = hledáček (kolečko = zoom), levé tlačítko = vyfotit.
## Funguje pěšky i v autě. Snímek se pořídí z druhé kamery do SubViewportu, takže
## na fotce není HUD ani rámeček hledáčku. Když je v záběru místo k objevení,
## uloží se do deníku k němu, jinak jako volný snímek.

const Catalog := preload("res://scripts/discovery/poi_catalog.gd")
const Sfx := preload("res://scripts/discovery/sfx.gd")
const UiKit := preload("res://scripts/discovery/ui_kit.gd")
const FILTER_SHADER := preload("res://shaders/photo_filter.gdshader")
const FILTERS := ["Bez filtru", "Teplý film", "Černobílý", "Sépie", "Pastel", "Snový", "Modrá hodinka"]

const PHOTO_SIZE := Vector2i(768, 432)
const ZOOM_MIN := 1.0
const ZOOM_MAX := 4.0
## Jak velké musí místo na fotce být (poloměr v polovinách výšky obrazu, 0.15 =
## místo zabírá aspoň 12 % výšky záběru), aby se počítalo.
const MIN_SCREEN_RADIUS := 0.12
## Jak daleko od středového křížku smí střed místa být (v polovinách výšky obrazu).
const CENTER_TOLERANCE_MIN := 0.1
const CENTER_TOLERANCE_MAX := 0.3

var aiming := false
var zoom := 1.0
var filter := 0

var _discovery: Node
var _frame: Control
var _target_label: Label
var _info_label: Label
var _hint_label: Label
var _flash: ColorRect
var _preview: PanelContainer
var _preview_tex: TextureRect
var _preview_label: Label
var _preview_tween: Tween
var _sub: SubViewport
var _sub_cam: Camera3D
var _busy := false
var _cam: Camera3D
var _saved_fov := -1.0
var _cur_fov := 70.0
var _target: Dictionary = {}
var _detect_timer := 0.0
var _aim_blend := 0.0
var _live_filter: ColorRect
var _filter_vp: SubViewport
var _filter_rect: TextureRect
var _preview_stars: Control


func setup(discovery: Node) -> void:
	_discovery = discovery
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_sub = SubViewport.new()
	_sub.name = "PhotoViewport"
	_sub.size = PHOTO_SIZE
	_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sub.msaa_3d = Viewport.MSAA_2X
	add_child(_sub)
	_sub_cam = Camera3D.new()
	_sub.add_child(_sub_cam)
	_sub_cam.current = true
	# Druhý SubViewport: přes hotovou fotku přetáhne filtr (shader) a vrátí obrázek.
	_filter_vp = SubViewport.new()
	_filter_vp.name = "FilterViewport"
	_filter_vp.size = PHOTO_SIZE
	_filter_vp.disable_3d = true
	_filter_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_filter_vp)
	_filter_rect = TextureRect.new()
	_filter_rect.size = Vector2(PHOTO_SIZE)
	_filter_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var fm := ShaderMaterial.new()
	fm.shader = FILTER_SHADER
	fm.set_shader_parameter("from_screen", false)
	_filter_rect.material = fm
	_filter_vp.add_child(_filter_rect)
	discovery.changed.connect(_update_hint)
	Settings.changed.connect(_update_hint)
	GameEvents.photo_mode_changed.connect(func(_on: bool) -> void: _update_hint())
	_update_hint()


func _input(event: InputEvent) -> void:
	if not _discovery.has_camera or get_tree().paused:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed("camera_aim"):
		_set_aiming(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_released("camera_aim"):
		_set_aiming(false)
		get_viewport().set_input_as_handled()
	elif aiming and event.is_action_pressed("camera_shoot"):
		# LMB během míření patří foťáku (jinak by ho dostala řadicí páka v autě).
		get_viewport().set_input_as_handled()
		_shoot()
	elif aiming and event.is_action_released("camera_shoot"):
		get_viewport().set_input_as_handled()
	elif aiming and event.is_action_pressed("camera_filter"):
		filter = (filter + 1) % FILTERS.size()
		(_live_filter.material as ShaderMaterial).set_shader_parameter("mode", filter)
		get_viewport().set_input_as_handled()
	elif aiming and event.is_action_pressed("camera_zoom_in"):
		zoom = clampf(zoom * 1.15, ZOOM_MIN, ZOOM_MAX)
		get_viewport().set_input_as_handled()
	elif aiming and event.is_action_pressed("camera_zoom_out"):
		zoom = clampf(zoom / 1.15, ZOOM_MIN, ZOOM_MAX)
		get_viewport().set_input_as_handled()


func _set_aiming(on: bool) -> void:
	if aiming == on:
		return
	aiming = on
	if on:
		zoom = 1.0
		_target = {}
	_frame.queue_redraw()


func _process(delta: float) -> void:
	if get_tree().paused and aiming:
		_set_aiming(false)
	_aim_blend = move_toward(_aim_blend, 1.0 if aiming else 0.0, delta * 6.0)
	_frame.visible = _aim_blend > 0.01
	_live_filter.visible = aiming and filter != 0
	_frame.modulate.a = _aim_blend
	_update_camera_fov(delta)
	if aiming:
		_detect_timer -= delta
		if _detect_timer <= 0.0:
			_detect_timer = 0.12
			var t := _find_target()
			if t.get("kind", "") != _target.get("kind", ""):
				_target = t
				_frame.queue_redraw()
			_target = t
		var title := ""
		if not _target.is_empty():
			title = Catalog.kind(_target.kind).name
			if not _discovery.is_found(_target.kind):
				title += "   (nové!)"
		_target_label.text = title
		_info_label.text = "zoom %.1f×   ·   filtr: %s (Tab)   ·   levé tlačítko vyfotit   ·   kolečko zoom" % [zoom, FILTERS[filter]]


## Zoom = užší zorné pole aktivní kamery. Původní hodnotu po puštění vrátíme.
func _update_camera_fov(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != _cam:
		if is_instance_valid(_cam) and _saved_fov > 0.0:
			_cam.fov = _saved_fov
		_cam = cam
		_saved_fov = -1.0
	if _cam == null:
		return
	if _aim_blend > 0.0:
		if _saved_fov < 0.0:
			_saved_fov = _cam.fov
			_cur_fov = _cam.fov
		var base := _saved_fov
		var target := rad_to_deg(2.0 * atan(tan(deg_to_rad(base) * 0.5) / zoom)) if aiming else base
		_cur_fov = lerpf(_cur_fov, target, 1.0 - exp(-10.0 * delta))
		_cam.fov = _cur_fov
	elif _saved_fov > 0.0:
		_cam.fov = _saved_fov
		_saved_fov = -1.0


# --- Co je v záběru --------------------------------------------------------------

func _find_target() -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _discovery.poi_manager == null:
		return {}
	var vp := get_viewport().get_visible_rect().size
	var fov := deg_to_rad(cam.fov)
	var space := cam.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	for n in ["Car", "Player"]:
		var co := _discovery.get_parent().get_node_or_null(n) as CollisionObject3D
		if co:
			exclude.append(co.get_rid())
	var best := {}
	var best_score := 0.0
	for c: Dictionary in _discovery.poi_manager.photo_candidates():
		var aim: Vector3 = c.aim
		var dist := cam.global_position.distance_to(aim)
		# Daleko v pozadí se nepočítá – zoom dosah prodlouží.
		if dist > c.range * zoom or dist < 0.5:
			continue
		if cam.is_position_behind(aim) or not cam.is_position_in_frustum(aim):
			continue
		# Pozice a velikost na obrazovce v jednotkách poloviny výšky obrazu.
		var off: Vector2 = (cam.unproject_position(aim) - vp * 0.5) / (vp.y * 0.5)
		var screen_r: float = (c.radius / dist) / tan(fov * 0.5)
		# Místo musí v záběru něco znamenat (ne tečka na obzoru)…
		if screen_r < MIN_SCREEN_RADIUS:
			continue
		# …a křížek uprostřed musí mířit přímo na něj.
		var max_off := clampf(screen_r * 0.85, CENTER_TOLERANCE_MIN, CENTER_TOLERANCE_MAX)
		if off.length() > max_off:
			continue
		# Nezakrývá ho kopec nebo dům?
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, aim, 1, exclude)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hd := cam.global_position.distance_to(hit.position)
			var collider: Node = hit.collider
			var own: bool = collider and (c.node as Node).is_ancestor_of(collider)
			if hd < dist - c.radius and not own:
				continue
		var score := 1.0 - off.length() / max_off
		if score > best_score:
			best_score = score
			best = c.duplicate()
			best.centered = score
			best.screen_r = screen_r
	return best


# --- Focení ----------------------------------------------------------------------

func _shoot() -> void:
	if _busy:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_busy = true
	var target := _find_target()
	var kind_id: String = target.get("kind", "")
	Sfx.play(self, Sfx.shutter(), -4.0)

	_sub_cam.global_transform = cam.global_transform
	_sub_cam.fov = cam.fov
	_sub_cam.near = cam.near
	_sub_cam.far = cam.far
	_sub_cam.cull_mask = cam.cull_mask
	_sub_cam.environment = cam.environment
	_sub.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := _sub.get_texture().get_image()
	_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if img and img.is_empty():
		img = null
	if img and filter != 0:
		img = await _apply_filter(img)
	if img:
		img.convert(Image.FORMAT_RGB8)

	# Záblesk
	_flash.color.a = 0.85
	create_tween().tween_property(_flash, "color:a", 0.0, 0.45)

	var extra := {filter = FILTERS[filter], stars = 0, tags = []}
	if kind_id != "":
		var tags := _moment_tags()
		extra.tags = tags
		extra.stars = _rate(target, tags)
	var photo: Dictionary = _discovery.add_photo(img, kind_id, extra)
	_show_preview(photo)
	_busy = false


func _apply_filter(img: Image) -> Image:
	_filter_rect.texture = ImageTexture.create_from_image(img)
	(_filter_rect.material as ShaderMaterial).set_shader_parameter("mode", filter)
	_filter_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var out := _filter_vp.get_texture().get_image()
	_filter_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return out if out and not out.is_empty() else img


## Co dělá záběr výjimečným (vzácná verze fotky).
static func _moment_tags() -> Array:
	var tags := []
	var t := Clock.time
	var w: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Weather")
	var night := Clock.is_night()
	if night:
		tags.append("v noci")
	elif (t >= 5.5 and t <= 8.0) or (t >= 17.5 and t <= 20.3):
		tags.append("ve zlaté hodince")
	if w:
		if w.rain > 0.5:
			tags.append("v dešti")
		if w.snow > 0.5 or w.snow_cover > 0.6:
			tags.append("ve sněhu")
		if w.fog > 0.6:
			tags.append("v mlze")
		if w.state == w.State.AFTER_RAIN and Clock.get_daylight() > 0.6:
			tags.append("s duhou")
		if w.season == w.Season.WINTER and night:
			tags.append("s polární září")
	return tags


## Hodnocení 1–3 hvězdičky: kompozice (střed, velikost v záběru) a výjimečná chvíle.
static func _rate(target: Dictionary, tags: Array) -> int:
	var centered: float = target.get("centered", 0.0)
	var r: float = target.get("screen_r", 0.0)
	var stars := 1
	if centered >= 0.5 and r >= 0.2:
		stars += 1
	if (centered >= 0.8 and r >= 0.28 and r <= 0.95) or not tags.is_empty():
		stars += 1
	return mini(stars, 3)


func _show_preview(photo: Dictionary) -> void:
	var tex: Texture2D = _discovery.photo_texture(photo)
	_preview_tex.texture = tex
	var text := "Volný snímek"
	if photo.kind != "":
		text = Catalog.kind(photo.kind).name
		if photo.get("first", false):
			text = "Nový zápis: " + text
	var tags: Array = photo.get("tags", [])
	if not tags.is_empty():
		text += "\nVzácný snímek: " + ", ".join(tags)
	if not _discovery.has_journal:
		text += "\n(deník leží v autě na sedadle spolujezdce)"
	else:
		text += "\nuloženo do deníku (B)"
	_preview_label.text = text
	if _preview_stars:
		_preview_stars.queue_free()
		_preview_stars = null
	if int(photo.get("stars", 0)) > 0:
		_preview_stars = UiKit.stars(int(photo.stars), 3, 22.0)
		_preview_stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_preview_label.get_parent().add_child(_preview_stars)
	if _preview_tween:
		_preview_tween.kill()
	_preview.modulate.a = 0.0
	_preview.rotation = deg_to_rad(-6.0)
	_preview_tween = create_tween()
	_preview_tween.tween_property(_preview, "modulate:a", 1.0, 0.25)
	_preview_tween.parallel().tween_property(_preview, "rotation", deg_to_rad(-2.5), 0.4) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_preview_tween.tween_interval(3.2)
	_preview_tween.tween_property(_preview, "modulate:a", 0.0, 0.8)


func hide_preview() -> void:
	if _preview_tween:
		_preview_tween.kill()
	_preview.modulate.a = 0.0


# --- UI --------------------------------------------------------------------------

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Živý náhled filtru v hledáčku (čte obrazovku).
	_live_filter = ColorRect.new()
	_live_filter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_live_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lm := ShaderMaterial.new()
	lm.shader = FILTER_SHADER
	lm.set_shader_parameter("from_screen", true)
	_live_filter.material = lm
	_live_filter.visible = false
	root.add_child(_live_filter)

	_frame = Control.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.visible = false
	_frame.draw.connect(_draw_frame)
	_frame.resized.connect(_frame.queue_redraw)
	root.add_child(_frame)

	_target_label = _label(_frame, 26, VERTICAL_ALIGNMENT_TOP, 70.0)
	_target_label.add_theme_color_override("font_color", Color("ffe2a0"))
	_info_label = _label(_frame, 16, VERTICAL_ALIGNMENT_BOTTOM, 60.0)
	_info_label.modulate.a = 0.85

	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 15)
	_hint_label.add_theme_constant_override("outline_size", 6)
	_hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	_hint_label.position = Vector2(20, 44)
	_hint_label.modulate.a = 0.7
	root.add_child(_hint_label)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash)

	# Polaroid náhled vpravo dole
	_preview = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("fbf7ee")
	st.set_content_margin_all(10)
	st.content_margin_bottom = 12
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 10
	st.set_corner_radius_all(3)
	_preview.add_theme_stylebox_override("panel", st)
	_preview.anchor_left = 1.0
	_preview.anchor_top = 1.0
	_preview.anchor_right = 1.0
	_preview.anchor_bottom = 1.0
	_preview.offset_left = -360
	_preview.offset_top = -300
	_preview.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_preview.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_preview.offset_right = -40
	_preview.offset_bottom = -90
	_preview.pivot_offset = Vector2(160, 105)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.modulate.a = 0.0
	root.add_child(_preview)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_preview.add_child(vb)
	_preview_tex = TextureRect.new()
	_preview_tex.custom_minimum_size = Vector2(300, 169)
	_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	vb.add_child(_preview_tex)
	_preview_label = Label.new()
	_preview_label.add_theme_color_override("font_color", Color("3b2f2a"))
	_preview_label.add_theme_font_size_override("font_size", 14)
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_preview_label)


func _label(parent: Control, size: int, v: VerticalAlignment, margin: float) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = v
	l.offset_top = margin
	l.offset_bottom = -margin
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## Rámeček hledáčku: ztmavené okraje, rohy, středový křížek.
func _draw_frame() -> void:
	var s := _frame.size
	var inset := Vector2(s.x * 0.1, s.y * 0.12)
	var dark := Color(0.03, 0.03, 0.06, 0.45)
	_frame.draw_rect(Rect2(0, 0, s.x, inset.y), dark)
	_frame.draw_rect(Rect2(0, s.y - inset.y, s.x, inset.y), dark)
	_frame.draw_rect(Rect2(0, inset.y, inset.x, s.y - inset.y * 2.0), dark)
	_frame.draw_rect(Rect2(s.x - inset.x, inset.y, inset.x, s.y - inset.y * 2.0), dark)
	var col := Color("ffd27a") if not _target.is_empty() else Color(1, 1, 1, 0.85)
	var a := inset
	var b := s - inset
	var l := 46.0
	var w := 3.0
	for corner in [Vector2(a.x, a.y), Vector2(b.x, a.y), Vector2(a.x, b.y), Vector2(b.x, b.y)]:
		var dx := l if corner.x == a.x else -l
		var dy := l if corner.y == a.y else -l
		_frame.draw_line(corner, corner + Vector2(dx, 0), col, w)
		_frame.draw_line(corner, corner + Vector2(0, dy), col, w)
	var c := s * 0.5
	_frame.draw_line(c - Vector2(14, 0), c - Vector2(4, 0), col, 2.0)
	_frame.draw_line(c + Vector2(4, 0), c + Vector2(14, 0), col, 2.0)
	_frame.draw_line(c - Vector2(0, 14), c - Vector2(0, 4), col, 2.0)
	_frame.draw_line(c + Vector2(0, 4), c + Vector2(0, 14), col, 2.0)
	# Červená tečka "REC" pro retro pocit
	_frame.draw_circle(Vector2(a.x + 26, a.y + 26), 6.0, Color("e05a4a"))


func _update_hint() -> void:
	var parts: Array[String] = []
	if _discovery.has_camera:
		parts.append("pravé tl. myši foťák")
	if _discovery.has_journal:
		parts.append("B deník")
	_hint_label.text = "  ·  ".join(parts)
	_hint_label.visible = Settings.hud_visible and not GameEvents.photo_mode and not parts.is_empty()
