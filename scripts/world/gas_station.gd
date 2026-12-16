extends Node3D
## Klidná benzínka u silnice na druhé straně smyčky.
## Retro stojany pod stříškou, obchůdek s kafem a koláčem, lavička, automat
## a vysoký svítící poutač "BENZÍNA" (je vidět z dálky, v noci svítí).
##
## Souřadnice jsou v prostoru `world.gas_station_site`:
## +X = podél silnice, +Z = od silnice (z = 0 je kousek za krajem asfaltu).

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")
const MeshMerge := preload("res://scripts/util/mesh_merge.gd")

const CONCRETE := Color("aaa398")
const CONCRETE_DARK := Color("8f897f")
const RETRO_RED := Color("c4473a")
const CREAM := Color("efe3c8")
const TEAL := Color("3f8f8a")
const WOOD := Color("8a6446")
const WARM_LIGHT := Color("ffd9a0")

const TANK_LINES := [
	"Natankováno. Pán u pokladny jen mávl: „Šťastnou cestu!“",
	"Plná nádrž. Voní to benzínem a létem.",
	"Natankováno. Kolem bzučí neonka, jinak ticho.",
]
const CAFE_LINES := [
	"Kafe z hrnku s puklinou a borůvkový koláč. Chvíli jen tak koukáš z okna.",
	"Paní ti k jablečnému koláči přidala ještě jeden „na cestu“.",
	"Hrnek horké čokolády a tvarohový koláč. Čas tu běží pomaleji.",
]

var _glow_mats: Array[StandardMaterial3D] = []
var _glow_base: Array[float] = []
var _lights: Array[OmniLight3D] = []
var _light_base: Array[float] = []
var _tanks := 0
var _cafes := 0


func build(site: Transform3D) -> void:
	name = "GasStation"
	transform = site
	add_to_group("night_lights")
	_build_apron()
	_build_canopy()
	_build_pumps()
	_build_shop()
	_build_sign()
	_build_props()
	# Stovka krabic → pár meshů (jeden na materiál), ať to nestojí stovku draw callů.
	MeshMerge.merge(self, [], 600.0)


func set_night(night: float) -> void:
	for i in _glow_mats.size():
		_glow_mats[i].emission_energy_multiplier = 0.15 + night * _glow_base[i]
	for i in _lights.size():
		_lights[i].light_energy = night * _light_base[i]
		_lights[i].visible = night > 0.05


# --- Stavba --------------------------------------------------------------------------

func _build_apron() -> void:
	# Betonová plocha ve výšce silnice (horní hrana 0.1 m nad 0), sjezd ze silnice.
	MeshKit.box(self, Vector3(36.0, 0.5, 22.6), Vector3(0, -0.15, 10.7), CONCRETE)
	MeshKit.solid_box(self, Vector3(36.0, 0.5, 22.6), Vector3(0, -0.15, 10.7))
	# Obrubníky a tmavší spáry, ať plocha nepůsobí jako jedna deska.
	for x in [-18.1, 18.1]:
		MeshKit.box(self, Vector3(0.25, 0.22, 22.6), Vector3(x, 0.05, 10.7), CREAM)
	MeshKit.box(self, Vector3(36.4, 0.22, 0.25), Vector3(0, 0.05, 22.1), CREAM)
	for i in 5:
		MeshKit.box(self, Vector3(0.08, 0.012, 22.0), Vector3(-12.0 + i * 6.0, 0.106, 10.7), CONCRETE_DARK)
	# Parkovací čáry před obchodem.
	for i in 4:
		MeshKit.box(self, Vector3(0.12, 0.012, 4.2), Vector3(5.0 + i * 3.0, 0.106, 18.0), CREAM)


func _build_canopy() -> void:
	var c := Vector3(-5.0, 0.0, 8.0)
	for p in [Vector3(-5.2, 0, -2.4), Vector3(5.2, 0, -2.4), Vector3(-5.2, 0, 2.4), Vector3(5.2, 0, 2.4)]:
		var pos: Vector3 = c + p
		MeshKit.box(self, Vector3(0.35, 4.4, 0.35), pos + Vector3(0, 2.3, 0), CREAM)
		MeshKit.box(self, Vector3(0.5, 0.3, 0.5), pos + Vector3(0, 0.25, 0), RETRO_RED)
		MeshKit.solid_box(self, Vector3(0.4, 4.4, 0.4), pos + Vector3(0, 2.3, 0))
	# Střecha: bílá deska s červeným lemem a svítícím podhledem.
	MeshKit.box(self, Vector3(13.0, 0.35, 7.6), c + Vector3(0, 4.75, 0), CREAM)
	MeshKit.box(self, Vector3(13.2, 0.55, 0.12), c + Vector3(0, 4.7, -3.86), RETRO_RED)
	MeshKit.box(self, Vector3(13.2, 0.55, 0.12), c + Vector3(0, 4.7, 3.86), RETRO_RED)
	MeshKit.box(self, Vector3(0.12, 0.55, 7.8), c + Vector3(-6.56, 4.7, 0), RETRO_RED)
	MeshKit.box(self, Vector3(0.12, 0.55, 7.8), c + Vector3(6.56, 4.7, 0), RETRO_RED)
	MeshKit.box(self, Vector3(12.2, 0.04, 6.8), c + Vector3(0, 4.56, 0), Color.WHITE, _glow(Color("fff2dc"), 2.2))
	_light(c + Vector3(0, 4.2, 0), WARM_LIGHT, 2.2, 13.0)


func _build_pumps() -> void:
	var c := Vector3(-5.0, 0.0, 8.0)
	# Ostrůvek pod stojany.
	MeshKit.box(self, Vector3(9.0, 0.2, 1.6), c + Vector3(0, 0.2, 0), CREAM)
	MeshKit.solid_box(self, Vector3(9.0, 0.4, 1.6), c + Vector3(0, 0.2, 0))
	var colors := [RETRO_RED, TEAL]
	for i in 2:
		var p: Vector3 = c + Vector3(-2.2 + i * 4.4, 0.3, 0)
		var body_color: Color = colors[i]
		var pump := Node3D.new()
		pump.position = p
		add_child(pump)
		MeshKit.box(pump, Vector3(0.85, 1.55, 0.6), Vector3(0, 0.78, 0), body_color)
		MeshKit.box(pump, Vector3(0.95, 0.12, 0.7), Vector3(0, 1.6, 0), CREAM)
		# Kulatá hlava s ciferníkem (retro).
		MeshKit.cylinder(pump, 0.36, 0.2, Vector3(0, 1.95, 0), CREAM, -1.0, 16).rotation.x = PI * 0.5
		MeshKit.cylinder(pump, 0.29, 0.22, Vector3(0, 1.95, 0), Color.WHITE, -1.0, 16,
				_glow(Color("fff6e0"), 1.6)).rotation.x = PI * 0.5
		MeshKit.box(pump, Vector3(0.5, 0.3, 0.04), Vector3(0, 1.1, -0.31), Color("2d3436"))
		MeshKit.box(pump, Vector3(0.42, 0.18, 0.02), Vector3(0, 1.12, -0.34), Color.WHITE,
				_glow(Color("ffb866"), 1.2))
		# Pistole a hadice.
		MeshKit.box(pump, Vector3(0.14, 0.3, 0.12), Vector3(0.5, 0.95, 0), Color("2d3436"))
		var hose := MeshKit.cylinder(pump, 0.03, 0.9, Vector3(0.55, 0.5, -0.05), Color("2d3436"), -1.0, 6)
		hose.rotation.z = 0.25
		var it = Interactable.attach(pump, "Natankovat", Vector3(1.2, 2.2, 1.2), Vector3(0, 1.1, 0))
		it.interacted.connect(_on_tank)


func _build_shop() -> void:
	var c := Vector3(9.5, 0.1, 16.0)
	var w := 10.0
	var d := 7.0
	var h := 3.4
	var walls := Color("e9dcc2")
	# Zdi: vepředu pás oken, jinak plné.
	MeshKit.box(self, Vector3(w, h, d - 0.2), c + Vector3(0, h * 0.5, 0.1), walls)
	MeshKit.solid_box(self, Vector3(w, h, d), c + Vector3(0, h * 0.5, 0))
	MeshKit.box(self, Vector3(w, 0.6, 0.2), c + Vector3(0, 0.3, -d * 0.5 + 0.1), RETRO_RED)
	# Velká okna a dveře – zevnitř teple svítí.
	var window_mat := _glow(WARM_LIGHT, 1.8, Color("7f969c"))
	for x in [-3.2, -1.1, 2.6]:
		MeshKit.box(self, Vector3(1.8, 1.6, 0.06), c + Vector3(x, 1.65, -d * 0.5 - 0.02), Color.WHITE, window_mat)
		MeshKit.box(self, Vector3(1.95, 0.1, 0.12), c + Vector3(x, 0.82, -d * 0.5 - 0.05), CREAM)
	MeshKit.box(self, Vector3(1.1, 2.3, 0.06), c + Vector3(0.9, 1.15, -d * 0.5 - 0.02), Color.WHITE, window_mat)
	MeshKit.box(self, Vector3(1.25, 0.1, 0.1), c + Vector3(0.9, 2.35, -d * 0.5 - 0.05), CREAM)
	# Pruhovaná markýza nad okny.
	for i in 10:
		var stripe: Color = RETRO_RED if i % 2 == 0 else CREAM
		var m := MeshKit.box(self, Vector3(w / 10.0, 0.06, 1.5),
				c + Vector3(-w * 0.5 + w / 20.0 + i * w / 10.0, 2.85, -d * 0.5 - 0.65), stripe)
		m.rotation.x = -0.32
	# Plochá střecha s přesahem a nápis.
	MeshKit.box(self, Vector3(w + 0.6, 0.3, d + 0.6), c + Vector3(0, h + 0.15, 0), Color("6d5a4b"))
	var sign_board := MeshKit.box(self, Vector3(4.6, 0.7, 0.15), c + Vector3(0, h + 0.65, -d * 0.5 + 0.2), CREAM)
	sign_board.name = "ShopSign"
	var label := _label(self, "KAFE · KOLÁČE", 0.0085, RETRO_RED)
	label.position = c + Vector3(0, h + 0.65, -d * 0.5 + 0.11)
	label.rotation.y = 0.0
	_light(c + Vector3(0.0, 2.6, -d * 0.5 - 1.6), WARM_LIGHT, 1.2, 7.0)
	var it = Interactable.attach(self, "Dát si kafe a koláč", Vector3(1.6, 2.4, 1.0),
			c + Vector3(0.9, 1.2, -d * 0.5 - 0.5))
	it.interacted.connect(_on_cafe)


func _build_sign() -> void:
	# Vysoký poutač u silnice – svítí v noci a je vidět z dálky. Stojí kolmo
	# k silnici, takže je čitelný z obou směrů jízdy.
	var pivot := Node3D.new()
	pivot.position = Vector3(-15.5, 0.0, 1.2)
	pivot.rotation.y = PI * 0.5
	add_child(pivot)
	MeshKit.cylinder(pivot, 0.16, 7.0, Vector3(0, 3.5, 0), Color("6b6f73"), -1.0, 8)
	MeshKit.solid_box(pivot, Vector3(0.35, 7.0, 0.35), Vector3(0, 3.5, 0))
	MeshKit.box(pivot, Vector3(3.4, 1.5, 0.35), Vector3(0, 7.2, 0), RETRO_RED)
	MeshKit.box(pivot, Vector3(3.1, 1.2, 0.38), Vector3(0, 7.2, 0), Color.WHITE, _glow(CREAM, 1.6))
	MeshKit.box(pivot, Vector3(1.6, 1.1, 0.2), Vector3(0, 5.6, 0), Color("2d3436"))
	for side in [-1.0, 1.0]:
		var label := _label(pivot, "BENZÍNA", 0.0105, RETRO_RED)
		label.position = Vector3(0, 7.22, 0.21 * side)
		label.rotation.y = PI if side > 0.0 else 0.0
		var price := _label(pivot, "Natural 95\n38,90", 0.0045, Color("ffcf6e"))
		price.position = Vector3(0, 5.6, 0.11 * side)
		price.rotation.y = PI if side > 0.0 else 0.0


func _build_props() -> void:
	# Lavička před obchodem.
	var b := Vector3(4.0, 0.1, 11.9)
	MeshKit.box(self, Vector3(2.0, 0.08, 0.5), b + Vector3(0, 0.45, 0), WOOD)
	MeshKit.box(self, Vector3(2.0, 0.45, 0.07), b + Vector3(0, 0.75, 0.25), WOOD)
	for x in [-0.85, 0.85]:
		MeshKit.box(self, Vector3(0.08, 0.45, 0.45), b + Vector3(x, 0.22, 0), Color("4a4a4a"))
	MeshKit.solid_box(self, Vector3(2.0, 0.9, 0.6), b + Vector3(0, 0.45, 0.05))
	# Truhlíky s kytkami.
	var flowers := [Color("e86a8a"), Color("f2c14e"), Color("b07ad9")]
	for i in 3:
		var f := Vector3(6.0 + i * 3.6, 0.1, 12.0)
		if i == 2:
			f = Vector3(14.9, 0.1, 12.0)
		MeshKit.box(self, Vector3(1.2, 0.45, 0.5), f + Vector3(0, 0.22, 0), WOOD)
		for k in 4:
			MeshKit.sphere(self, 0.17, f + Vector3(-0.42 + k * 0.28, 0.55, 0), flowers[(i + k) % 3])
	# Automat na limonády.
	var v := Vector3(15.8, 0.1, 13.6)
	MeshKit.box(self, Vector3(1.1, 1.9, 0.8), v + Vector3(0, 0.95, 0), TEAL)
	MeshKit.box(self, Vector3(0.7, 1.2, 0.04), v + Vector3(-0.1, 1.15, -0.42), Color.WHITE, _glow(Color("bff3ff"), 1.5))
	MeshKit.solid_box(self, Vector3(1.1, 1.9, 0.8), v + Vector3(0, 0.95, 0))
	# Kompresor na huštění pneumatik a koš.
	MeshKit.box(self, Vector3(0.5, 1.2, 0.4), Vector3(-12.5, 0.7, 9.0), Color("e0b84a"))
	MeshKit.cylinder(self, 0.28, 0.8, Vector3(-11.6, 0.5, 9.0), Color("4f6d5a"), 0.3, 10)
	# Hromádka pneumatik u zdi.
	for i in 3:
		var tyre := MeshKit.cylinder(self, 0.36, 0.22, Vector3(15.6, 0.22 + i * 0.23, 17.0), Color("2b2b2b"), -1.0, 12)
		tyre.rotation.y = i * 0.4


# --- Interakce ------------------------------------------------------------------------

func _on_tank(_by: Node) -> void:
	GameEvents.toast(TANK_LINES[_tanks % TANK_LINES.size()])
	_tanks += 1


func _on_cafe(_by: Node) -> void:
	GameEvents.toast(CAFE_LINES[_cafes % CAFE_LINES.size()])
	_cafes += 1
	Clock.advance(0.5)


# --- Pomocníci ------------------------------------------------------------------------

func _glow(color: Color, energy: float, albedo := Color(0, 0, 0, 0)) -> StandardMaterial3D:
	var m := MeshKit.unique_mat(color, 0.15)
	if albedo.a > 0.0:
		m.albedo_color = albedo
	_glow_mats.append(m)
	_glow_base.append(energy)
	return m


func _light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.omni_range = light_range
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.visible = false
	add_child(l)
	_lights.append(l)
	_light_base.append(energy)


func _label(parent: Node3D, text: String, pixel: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = pixel
	l.font_size = 64
	l.modulate = color
	l.outline_size = 0
	l.double_sided = true
	l.shaded = false
	parent.add_child(l)
	return l
