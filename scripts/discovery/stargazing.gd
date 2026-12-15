extends Node3D
## Pozorování hvězd dalekohledem (v noci). Myší se rozhlížíš po obloze, kolečkem
## přibližuješ. Když chvíli míříš na souhvězdí, hvězdy se spojí čarami a souhvězdí
## se zapíše do deníku. E / Esc / B = konec. Souhvězdí jsou v lore.gd.

const Lore := preload("res://scripts/discovery/lore.gd")
const Sfx := preload("res://scripts/discovery/sfx.gd")

const SKY_DISTANCE := 500.0
## Jak přesně (ve stupních) musíš mířit na střed souhvězdí a jak dlouho.
const AIM_TOLERANCE := 7.0
const AIM_HINT := 18.0
const HOLD_SECONDS := 1.2

var active := false

var _discovery: Node
var _player: Node
var _cam: Camera3D
var _yaw := 0.0
var _pitch := 0.6
var _hold := 0.0
var _star_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _sky_root: Node3D
var _groups := {}  # id → {lines: Node3D, center: Vector3}
var _ui: CanvasLayer
var _ring: Control
var _hint: Label
var _info: Label
var _title: Label


func setup(discovery: Node) -> void:
	_discovery = discovery
	_star_mat = StandardMaterial3D.new()
	_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_mat.albedo_color = Color("fff4d6")
	_star_mat.disable_fog = true
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.albedo_color = Color(0.65, 0.82, 1.0, 0.7)
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_mat.disable_fog = true
	_build_ui()


## Volá dalekohled. `telescope` = uzel dalekohledu, `player` = hráč pěšky.
func start(telescope: Node3D, player: Node) -> void:
	if active or player == null or not player.has_method("set_active"):
		return
	active = true
	_player = player
	_player.set_active(false)
	# Oko dáme nad střechu domu, ať do výhledu nezasahuje strop (dalekohled stojí u okna).
	var eye := telescope.global_position + Vector3.UP * 9.0
	if _discovery.photo_camera:
		_discovery.photo_camera.hide_preview()
	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.far = 2000.0
	add_child(_cam)
	_cam.global_position = eye
	_cam.current = true
	# Začni u souhvězdí, které ještě neznáš.
	_yaw = 0.0
	_pitch = deg_to_rad(40.0)
	for c: Dictionary in Lore.CONSTELLATIONS:
		if not _discovery.constellations.has(c.id):
			_yaw = -deg_to_rad(c.az + 25.0)
			_pitch = deg_to_rad(c.el - 6.0)
			break
	_build_sky(eye)
	_apply_look()
	_ui.visible = true
	_hold = 0.0
	_update_info()
	GameEvents.interaction_prompt_changed.emit("")


func stop() -> void:
	if not active:
		return
	active = false
	if _sky_root:
		_sky_root.queue_free()
		_sky_root = null
	_groups.clear()
	if _cam:
		_cam.queue_free()
		_cam = null
	_ui.visible = false
	if is_instance_valid(_player):
		_player.set_active(true)
	_player = null


func _input(event: InputEvent) -> void:
	if not active or get_tree().paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var k := Settings.mouse_sensitivity * (_cam.fov / 70.0)
		_yaw -= event.relative.x * k
		_pitch = clampf(_pitch - event.relative.y * k, deg_to_rad(5.0), deg_to_rad(88.0))
		_apply_look()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") or event.is_action_pressed("pause_menu") \
			or event.is_action_pressed("journal_toggle"):
		get_viewport().set_input_as_handled()
		stop()
	elif event.is_action_pressed("camera_zoom_in"):
		_cam.fov = clampf(_cam.fov - 3.0, 14.0, 50.0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera_zoom_out"):
		_cam.fov = clampf(_cam.fov + 3.0, 14.0, 50.0)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()


func _apply_look() -> void:
	_cam.global_basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)


func _process(delta: float) -> void:
	if not active or get_tree().paused:
		return
	var fwd := -_cam.global_basis.z
	var best_id := ""
	var best_angle := 999.0
	for id: String in _groups:
		var a := rad_to_deg(fwd.angle_to((_groups[id].center as Vector3)))
		if a < best_angle:
			best_angle = a
			best_id = id
	var known: bool = _discovery.constellations.has(best_id)
	if best_angle < AIM_TOLERANCE and not known:
		_hold += delta
		_hint.text = "Hvězdy se skládají do obrazce…"
		if _hold >= HOLD_SECONDS:
			_reveal(best_id)
	else:
		_hold = maxf(_hold - delta * 2.0, 0.0)
		if best_angle < AIM_TOLERANCE and known:
			_hint.text = Lore.constellation(best_id).name
		elif best_angle < AIM_HINT and not known:
			_hint.text = "Něco tu je…"
		else:
			_hint.text = ""
	_ring.queue_redraw()


func _reveal(id: String) -> void:
	_hold = 0.0
	_discovery.add_constellation(id)
	var c := Lore.constellation(id)
	var lines: Node3D = _groups[id].lines
	lines.visible = true
	lines.scale = Vector3.ONE
	Sfx.play(self, Sfx.chime())
	_title.text = c.name
	_title.modulate.a = 1.0
	var t := create_tween()
	t.tween_interval(2.5)
	t.tween_property(_title, "modulate:a", 0.0, 1.0)
	GameEvents.toast("Souhvězdí %s! Zapsáno do deníku (%d/%d)." % [c.name, _discovery.constellations.size(), Lore.CONSTELLATIONS.size()])
	_update_info()


func _update_info() -> void:
	_info.text = "myš rozhled  ·  kolečko zoom  ·  E konec      souhvězdí %d / %d" % [
		_discovery.constellations.size(), Lore.CONSTELLATIONS.size()]


# --- Obloha ---------------------------------------------------------------------

static func sky_dir(az_deg: float, el_deg: float) -> Vector3:
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))


func _build_sky(eye: Vector3) -> void:
	_sky_root = Node3D.new()
	_sky_root.top_level = true
	add_child(_sky_root)
	_sky_root.global_position = eye
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 1.0
	star_mesh.height = 2.0
	star_mesh.radial_segments = 8
	star_mesh.rings = 4
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# Souhvězdí
	for c: Dictionary in Lore.CONSTELLATIONS:
		var pts: Array[Vector3] = []
		for s: Vector2 in c.stars:
			var el: float = c.el + s.y
			var az: float = c.az + s.x / maxf(cos(deg_to_rad(el)), 0.2)
			var p := sky_dir(az, el) * SKY_DISTANCE
			pts.append(p)
			_star(star_mesh, p, 1.7 + rng.randf() * 0.9)
		var lines := Node3D.new()
		_sky_root.add_child(lines)
		for pair: Array in c.lines:
			var a: Vector3 = pts[pair[0]]
			var b: Vector3 = pts[pair[1]]
			var box := BoxMesh.new()
			box.size = Vector3(1.3, 1.3, a.distance_to(b) - 4.0)
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = _line_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lines.add_child(mi)
			mi.position = (a + b) * 0.5
			mi.basis = Basis.looking_at(b - a, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT)
		lines.visible = _discovery.constellations.has(c.id)
		_groups[c.id] = {lines = lines, center = sky_dir(c.az, c.el)}
	# Výplňové hvězdy, ať souhvězdí nejsou hned poznat
	for i in 160:
		var p := sky_dir(rng.randf() * 360.0, rng.randf_range(8.0, 88.0)) * SKY_DISTANCE
		_star(star_mesh, p, 0.6 + rng.randf() * 1.1)


func _star(mesh: Mesh, p: Vector3, r: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _star_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = p
	mi.scale = Vector3.ONE * r
	_sky_root.add_child(mi)


# --- UI -------------------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 6
	_ui.visible = false
	add_child(_ui)
	_ring = Control.new()
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	_ui.add_child(_ring)
	_hint = _label(22, VERTICAL_ALIGNMENT_CENTER, 0.0)
	_hint.offset_top = 260
	_hint.add_theme_color_override("font_color", Color("cfe4ff"))
	_info = _label(16, VERTICAL_ALIGNMENT_BOTTOM, 30.0)
	_title = _label(40, VERTICAL_ALIGNMENT_TOP, 130.0)
	_title.add_theme_color_override("font_color", Color("ffe2a0"))
	_title.modulate.a = 0.0


func _label(size: int, v: VerticalAlignment, margin: float) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = v
	l.offset_top = margin
	l.offset_bottom = -margin
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(l)
	return l


## Kulatý výřez okuláru: tma kolem kruhu a jemný ukazatel míření.
func _draw_ring() -> void:
	var s := _ring.size
	var c := s * 0.5
	var r := minf(s.x, s.y) * 0.46
	var dark := Color(0.0, 0.0, 0.03, 0.92)
	# Tmavé okolí z pruhů kolem kruhu
	var steps := 64
	for i in steps:
		var a0 := TAU * i / steps
		var a1 := TAU * (i + 1) / steps
		var p0 := c + Vector2(cos(a0), sin(a0)) * r
		var p1 := c + Vector2(cos(a1), sin(a1)) * r
		var far := maxf(s.x, s.y)
		var q0 := c + Vector2(cos(a0), sin(a0)) * far
		var q1 := c + Vector2(cos(a1), sin(a1)) * far
		_ring.draw_colored_polygon(PackedVector2Array([p0, q0, q1, p1]), dark)
	_ring.draw_arc(c, r, 0.0, TAU, 96, Color(0.6, 0.7, 0.9, 0.5), 3.0, true)
	var k := clampf(_hold / HOLD_SECONDS, 0.0, 1.0)
	_ring.draw_arc(c, 26.0, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 1.5, true)
	if k > 0.0:
		_ring.draw_arc(c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * k, 48, Color("ffe2a0"), 3.0, true)
