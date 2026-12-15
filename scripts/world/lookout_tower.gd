extends Node3D
## Dřevěná rozhledna na vrcholu kopce u konce odbočky do hor.
## Schodiště vede dokola po obvodu (4 ramena, odpočívadla v rozích), nahoře
## je vyhlídková plošina se stříškou. E na plošině = rozhlédnout se.
##
## Souřadnice v prostoru `world.lookout_site`: +Z = směrem k silnici, vstup
## je v rohu (+X, +Z). Kolize schodů jsou neviditelné rampy (chůze bez drhnutí).

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const MeshMerge := preload("res://scripts/util/mesh_merge.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

const HALF := 3.5          # polovina půdorysu
const STAIR_W := 1.2       # šířka ramene
const RISE := 2.6          # výška jednoho ramene
const FLIGHTS := 4
const STEPS := 9
const WOOD := Color("8a6446")
const WOOD_DARK := Color("6b4c34")
const WOOD_LIGHT := Color("a97f5a")
const ROOF := Color("6d4a3a")

const LOOK_LINES := [
	"Celý kraj jako na dlani. Dole se klikatí silnice, kterou jsi přijel.",
	"Vítr tu nahoře voní jinak. Někde daleko štěká pes.",
	"Mraky plují skoro na dosah. Chvíli jen tak stojíš a díváš se.",
]

var _lantern_mat: StandardMaterial3D
var _lantern_light: OmniLight3D
var _looks := 0


func build(site: Transform3D) -> void:
	name = "LookoutTower"
	transform = site
	add_to_group("night_lights")
	var d := HALF - STAIR_W * 0.5
	# Rohy obvodu (střed ramene), schodiště jde proti směru hodinových ručiček.
	var corners: Array[Vector3] = [Vector3(d, 0, d), Vector3(-d, 0, d), Vector3(-d, 0, -d), Vector3(d, 0, -d)]
	var top := RISE * FLIGHTS
	_build_frame(top)
	for k in FLIGHTS:
		var c0: Vector3 = corners[k]
		var c1: Vector3 = corners[(k + 1) % 4]
		var dir := (c1 - c0).normalized()
		var h0 := RISE * k
		var a := c0 + dir * STAIR_W * 0.5 + Vector3(0, h0, 0)
		var b := c1 - dir * STAIR_W * 0.5 + Vector3(0, h0 + RISE, 0)
		_build_flight(a, b, dir)
		# Odpočívadlo v rohu na konci ramene (to poslední je součást plošiny).
		if k < FLIGHTS - 1:
			var land := c1 + Vector3(0, h0 + RISE, 0)
			MeshKit.box(self, Vector3(STAIR_W, 0.12, STAIR_W), land + Vector3(0, -0.06, 0), WOOD_LIGHT)
			MeshKit.solid_box(self, Vector3(STAIR_W, 0.2, STAIR_W), land + Vector3(0, -0.1, 0))
			_landing_rails(land, c1)
	_build_deck(top, corners)
	_build_roof(top)
	MeshMerge.merge(self, [], 900.0)


func set_night(night: float) -> void:
	if _lantern_mat:
		_lantern_mat.emission_energy_multiplier = 0.2 + night * 3.0
		_lantern_light.light_energy = night * 1.4
		_lantern_light.visible = night > 0.05


# --- Stavba --------------------------------------------------------------------------

func _build_frame(top: float) -> void:
	var h := top + 3.6
	for x in [-HALF, HALF]:
		for z in [-HALF, HALF]:
			MeshKit.box(self, Vector3(0.32, h, 0.32), Vector3(x, h * 0.5, z), WOOD_DARK)
			MeshKit.solid_box(self, Vector3(0.32, h, 0.32), Vector3(x, h * 0.5, z))
			# Kamenná patka.
			MeshKit.box(self, Vector3(0.6, 0.5, 0.6), Vector3(x, 0.15, z), Color("8f8a80"))
	# Křížové výztuhy na bocích (jen pro oko).
	var levels := [0.4, top * 0.5, top]
	for side in 4:
		var rot := side * PI * 0.5
		for i in levels.size() - 1:
			var y0: float = levels[i]
			var y1: float = levels[i + 1]
			var p0 := Vector3(-HALF, y0, HALF + 0.05).rotated(Vector3.UP, rot)
			var p1 := Vector3(HALF, y1, HALF + 0.05).rotated(Vector3.UP, rot)
			var p2 := Vector3(HALF, y0, HALF + 0.05).rotated(Vector3.UP, rot)
			var p3 := Vector3(-HALF, y1, HALF + 0.05).rotated(Vector3.UP, rot)
			_beam(p0, p1, Vector2(0.12, 0.12), WOOD)
			_beam(p2, p3, Vector2(0.12, 0.12), WOOD)
		# Vodorovné trámy.
		for y: float in levels:
			_beam(Vector3(-HALF, y, HALF).rotated(Vector3.UP, rot), Vector3(HALF, y, HALF).rotated(Vector3.UP, rot),
					Vector2(0.18, 0.18), WOOD_DARK)


func _build_flight(a: Vector3, b: Vector3, dir: Vector3) -> void:
	var run := Vector2(b.x - a.x, b.z - a.z).length()
	# Viditelné stupně.
	for i in STEPS:
		var t := (i + 0.5) / STEPS
		var p := a.lerp(b, t)
		var tread := Vector3(STAIR_W, 0.06, run / STEPS + 0.05)
		var m := MeshKit.box(self, tread, Vector3.ZERO, WOOD_LIGHT)
		m.basis = _basis_along(dir)
		m.position = Vector3(p.x, a.y + (i + 1) * (b.y - a.y) / STEPS - 0.03, p.z)
	# Schodnice po stranách.
	var right := dir.cross(Vector3.UP).normalized()
	for s in [-1.0, 1.0]:
		var off: Vector3 = right * (STAIR_W * 0.5) * s
		_beam(a + off + Vector3(0, -0.15, 0), b + off + Vector3(0, -0.15, 0), Vector2(0.08, 0.3), WOOD_DARK)
	# Neviditelná rampa – po ní hráč chodí.
	_ramp(a, b, STAIR_W)
	# Zábradlí na obou stranách (vnější i u šachty uprostřed).
	for s in [-1.0, 1.0]:
		var off: Vector3 = right * (STAIR_W * 0.5 + 0.02) * s
		var rail_a := a + off + Vector3(0, 1.0, 0)
		var rail_b := b + off + Vector3(0, 1.0, 0)
		_beam(rail_a, rail_b, Vector2(0.07, 0.07), WOOD)
		for i in 3:
			var p := (a + off).lerp(b + off, (i + 0.5) / 3.0)
			MeshKit.box(self, Vector3(0.06, 1.0, 0.06), p + Vector3(0, 0.5, 0), WOOD)
		_wall(a + off, b + off, 1.1)


func _landing_rails(land: Vector3, corner: Vector3) -> void:
	# Zábradlí na dvou vnějších stranách rohového odpočívadla.
	var sx := signf(corner.x)
	var sz := signf(corner.z)
	var e := STAIR_W * 0.5 + 0.02
	var p0 := land + Vector3(sx * e, 0, -sz * e)
	var p1 := land + Vector3(sx * e, 0, sz * e)
	var p2 := land + Vector3(-sx * e, 0, sz * e)
	for seg: Array in [[p0, p1], [p1, p2]]:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		_beam(a + Vector3(0, 1.0, 0), b + Vector3(0, 1.0, 0), Vector2(0.07, 0.07), WOOD)
		_wall(a, b, 1.1)


func _build_deck(top: float, corners: Array[Vector3]) -> void:
	# Plošina přes celý půdorys kromě otvoru nad posledním ramenem (strana +X).
	var open_x := HALF - STAIR_W
	var main_w := open_x + HALF
	var main_c := Vector3((open_x - HALF) * 0.5, top, 0)
	MeshKit.box(self, Vector3(main_w, 0.14, HALF * 2.0), main_c + Vector3(0, -0.07, 0), WOOD_LIGHT)
	MeshKit.solid_box(self, Vector3(main_w, 0.2, HALF * 2.0), main_c + Vector3(0, -0.1, 0))
	var land: Vector3 = corners[0] + Vector3(0, top, 0)
	MeshKit.box(self, Vector3(STAIR_W, 0.14, STAIR_W), land + Vector3(0, -0.07, 0), WOOD_LIGHT)
	MeshKit.solid_box(self, Vector3(STAIR_W, 0.2, STAIR_W), land + Vector3(0, -0.1, 0))
	# Prkna (spáry) – jen pro oko.
	for i in 7:
		var z := -HALF + (i + 0.5) * HALF * 2.0 / 7.0
		MeshKit.box(self, Vector3(main_w, 0.02, 0.03), Vector3(main_c.x, top + 0.005, z), WOOD_DARK)
	# Zábradlí po obvodu plošiny + kolem otvoru.
	var y := top
	var o := HALF + 0.02
	var outline := [Vector3(-o, y, -o), Vector3(o, y, -o), Vector3(o, y, o), Vector3(-o, y, o)]
	for i in 4:
		var a: Vector3 = outline[i]
		var b: Vector3 = outline[(i + 1) % 4]
		_beam(a + Vector3(0, 1.05, 0), b + Vector3(0, 1.05, 0), Vector2(0.08, 0.08), WOOD)
		_beam(a + Vector3(0, 0.5, 0), b + Vector3(0, 0.5, 0), Vector2(0.05, 0.05), WOOD)
		_wall(a, b, 1.15)
	var hole_end := corners[0].z - STAIR_W * 0.5
	_beam(Vector3(open_x, y + 1.0, -HALF), Vector3(open_x, y + 1.0, hole_end), Vector2(0.07, 0.07), WOOD)
	_wall(Vector3(open_x, y, -HALF), Vector3(open_x, y, hole_end), 1.1)
	# Rozhlédnout se.
	var it = Interactable.attach(self, "Rozhlédnout se", Vector3(HALF * 1.6, 1.6, HALF * 1.6),
			Vector3(-0.6, top + 0.9, 0))
	it.interacted.connect(_on_look)


func _build_roof(top: float) -> void:
	var y := top + 3.6
	# Jehlanová střecha (válec se 4 stěnami, natočený o 45°).
	var roof := MeshKit.cylinder(self, (HALF + 0.9) * sqrt(2.0), 2.0, Vector3(0, y + 1.0, 0), ROOF, 0.05, 4)
	roof.rotation.y = PI * 0.25
	MeshKit.box(self, Vector3(HALF * 2.0 + 0.4, 0.2, HALF * 2.0 + 0.4), Vector3(0, y, 0), WOOD_DARK)
	# Lucerna pod střechou – v noci svítí, je vidět z údolí.
	_lantern_mat = MeshKit.unique_mat(Color("ffd08a"), 0.2)
	MeshKit.sphere(self, 0.22, Vector3(0, y - 0.6, 0), Color.WHITE, _lantern_mat)
	MeshKit.cylinder(self, 0.03, 0.5, Vector3(0, y - 0.3, 0), WOOD_DARK, -1.0, 6)
	_lantern_light = OmniLight3D.new()
	_lantern_light.position = Vector3(0, y - 0.8, 0)
	_lantern_light.light_color = Color("ffcf8a")
	_lantern_light.omni_range = 9.0
	_lantern_light.visible = false
	add_child(_lantern_light)


# --- Interakce ------------------------------------------------------------------------

func _on_look(_by: Node) -> void:
	GameEvents.toast(LOOK_LINES[_looks % LOOK_LINES.size()])
	_looks += 1


# --- Pomocníci ------------------------------------------------------------------------

## Báze, kde +Z míří po `dir` (vodorovně).
func _basis_along(dir: Vector3) -> Basis:
	var z := Vector3(dir.x, 0, dir.z).normalized()
	return Basis(Vector3.UP.cross(z).normalized(), Vector3.UP, z)


## Trám z bodu a do bodu b (průřez `size`).
func _beam(a: Vector3, b: Vector3, size: Vector2, color: Color) -> void:
	var len := a.distance_to(b)
	if len < 0.01:
		return
	var m := MeshKit.box(self, Vector3(size.x, size.y, len), Vector3.ZERO, color)
	var fwd := (b - a) / len
	var up := Vector3.UP if absf(fwd.y) < 0.99 else Vector3.FORWARD
	var x := up.cross(fwd).normalized()
	m.basis = Basis(x, fwd.cross(x), fwd)
	m.position = (a + b) * 0.5


## Neviditelná šikmá rampa: horní plocha prochází body a a b.
func _ramp(a: Vector3, b: Vector3, width: float) -> void:
	var len := a.distance_to(b)
	var fwd := (b - a) / len
	var x := Vector3.UP.cross(fwd).normalized()
	var up := fwd.cross(x)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 0.2, len + 0.3)
	cs.shape = box
	body.add_child(cs)
	body.transform = Transform3D(Basis(x, up, fwd), (a + b) * 0.5 - up * 0.1)
	add_child(body)


## Neviditelná stěna (zábradlí) mezi body a a b na podlaze, vysoká `height`.
func _wall(a: Vector3, b: Vector3, height: float) -> void:
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var len := flat.length()
	if len < 0.01:
		return
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.08, height + absf(b.y - a.y), len)
	cs.shape = box
	body.add_child(cs)
	var mid := (a + b) * 0.5
	body.transform = Transform3D(_basis_along(flat), mid + Vector3(0, height * 0.5, 0))
	add_child(body)
