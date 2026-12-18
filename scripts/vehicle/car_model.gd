extends RefCounted
## Vzhled auta skládaný v kódu: zaoblená karoserie (loft – průřezy podél auta),
## skla, světla, kola a interiér pro pohled z první osoby (palubka s budíky,
## volant, řadicí páka, sedačky). Styl: klidné retro autíčko, měkké tvary.
## Auto míří po +Z, řidič sedí vlevo = +X.
##
## `build()` vrací slovník s uzly a materiály, které auto za běhu mění
## (volant, páka, ručičky budíků, světla).

const MeshKit := preload("res://scripts/util/mesh_kit.gd")

## 0 = hatchback, 1 = kombi (delší střecha).
enum Style { HATCH, WAGON }

## Pozice očí řidiče (lokálně v autě).
const DRIVER_EYE := Vector3(0.38, 1.3, -0.3)
const LEVER_POS := Vector3(0.0, 0.7, 0.12)
const PASSENGER_SEAT := Vector3(-0.38, 0.83, -0.32)

const INTERIOR := Color("4a3f38")
const INTERIOR_DARK := Color("2e2824")
const FABRIC := Color("8c6a52")
const CREAM := Color("efe4c8")
const CHROME := Color("d6d8dc")
const RUBBER := Color("26262b")


## `simple` = auto do provozu: bez interiéru, reflektorů (světel), stěračů
## a VehicleWheel3D – kola jsou obyčejné uzly v out.wheels.
static func build(car: Node3D, visual: Node3D, body_color: Color, style: int, simple := false) -> Dictionary:
	var out := {}
	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.roughness = 0.45
	paint.metallic_specular = 0.6
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim := _mat(CREAM, 0.5)
	var chrome := _mat(CHROME, 0.25)
	chrome.metallic = 0.6
	var dark := _mat(RUBBER, 0.9)

	var roof_end := -1.35 if style == Style.HATCH else -1.72
	var rear_end := -1.88 if style == Style.HATCH else -1.95

	# --- Karoserie --------------------------------------------------------
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _lower_body_mesh(rear_end, -1.5 if style == Style.HATCH else -1.82)
	body.material_override = paint
	visual.add_child(body)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.68, 0.8, 0.32)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 1.0
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cabin := MeshInstance3D.new()
	cabin.name = "Glass"
	cabin.mesh = _greenhouse_mesh(roof_end, rear_end)
	cabin.material_override = glass
	cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(cabin)

	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	roof.mesh = _loft(_roof_slices(roof_end), 18)
	roof.material_override = paint
	visual.add_child(roof)

	# Blinkry: jeden materiál na stranu (přední, zadní, boční i kontrolka).
	var turn_mats := {}
	for side in ["left", "right"]:
		var tm := MeshKit.unique_mat(Color("ffa22e"), 0.0)
		tm.albedo_color = Color("c98a3a")
		turn_mats[side] = tm
	out.turn_mats = turn_mats

	# Sloupky (A, B, C) – tenké nosníky podél hran skel.
	for s in [1.0, -1.0]:
		_beam(visual, Vector3(0.8 * s, 0.98, 0.8), Vector3(0.66 * s, 1.55, 0.06), 0.05, paint)
		_beam(visual, Vector3(0.81 * s, 0.98, -0.56), Vector3(0.68 * s, 1.55, -0.56), 0.08, paint)
		if style == Style.HATCH:
			_beam(visual, Vector3(0.67 * s, 1.55, roof_end), Vector3(0.8 * s, 1.0, rear_end + 0.02), 0.16, paint)
		else:
			_beam(visual, Vector3(0.68 * s, 1.55, -1.2), Vector3(0.8 * s, 0.98, -1.2), 0.07, paint)
			_beam(visual, Vector3(0.68 * s, 1.55, roof_end), Vector3(0.79 * s, 1.0, rear_end + 0.04), 0.12, paint)
		# Spáry dveří a klika.
		MeshKit.box(visual, Vector3(0.01, 0.42, 0.012), Vector3(0.875 * s, 0.73, 0.74), Color.BLACK, dark)
		MeshKit.box(visual, Vector3(0.01, 0.42, 0.012), Vector3(0.875 * s, 0.73, -0.6), Color.BLACK, dark)
		MeshKit.box(visual, Vector3(0.03, 0.03, 0.14), Vector3(0.885 * s, 0.9, -0.4), CHROME, chrome)
		# Zrcátko.
		MeshKit.box(visual, Vector3(0.06, 0.03, 0.03), Vector3(0.88 * s, 1.03, 0.66), Color.BLACK, paint)
		var mirror := MeshKit.box(visual, Vector3(0.16, 0.11, 0.06), Vector3(0.97 * s, 1.07, 0.64), Color.BLACK, paint)
		MeshKit.box(mirror, Vector3(0.13, 0.08, 0.01), Vector3(0, 0, -0.031), Color("9fb4c4"), _mat(Color("9fb4c4"), 0.1))
		# Boční blinkr na blatníku.
		MeshKit.box(visual, Vector3(0.02, 0.04, 0.09), Vector3(0.87 * s, 0.82, 1.45), Color.ORANGE,
				turn_mats["left" if s > 0.0 else "right"])
		# Lišta pod okny.
		MeshKit.box(visual, Vector3(0.015, 0.02, 2.4), Vector3(0.83 * s, 0.99, -0.45), CHROME, chrome)

	# Podvozek a podběhy (ať není vidět skrz auto).
	MeshKit.box(visual, Vector3(1.5, 0.12, 3.6), Vector3(0, 0.46, 0), RUBBER, dark)
	for zc in [1.35, -1.3]:
		MeshKit.box(visual, Vector3(1.2, 0.5, 0.95), Vector3(0, 0.72, zc), RUBBER, dark)

	# Nárazníky, maska, značka.
	MeshKit.box(visual, Vector3(1.8, 0.13, 0.14), Vector3(0, 0.55, 2.03), CHROME, chrome)
	MeshKit.box(visual, Vector3(1.8, 0.13, 0.14), Vector3(0, 0.55, rear_end - 0.08), CHROME, chrome)
	MeshKit.box(visual, Vector3(0.7, 0.16, 0.05), Vector3(0, 0.72, 2.0), RUBBER, dark)
	for i in 4:
		MeshKit.box(visual, Vector3(0.66, 0.012, 0.02), Vector3(0, 0.66 + i * 0.04, 2.022), CHROME, chrome)
	MeshKit.box(visual, Vector3(0.44, 0.12, 0.02), Vector3(0, 0.66, rear_end - 0.01), CREAM, trim)

	# Přední světla – kulatá, retro.
	var head_mat := MeshKit.unique_mat(Color("fff4d6"), 0.0)
	out.headlight_mat = head_mat
	for x in [-0.62, 0.62]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.11
		torus.outer_radius = 0.14
		torus.rings = 16
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = chrome
		ring.position = Vector3(x, 0.8, 1.96)
		ring.rotation.x = PI / 2.0
		visual.add_child(ring)
		var lamp := MeshKit.sphere(visual, 0.115, Vector3(x, 0.8, 1.95), Color.WHITE, head_mat)
		lamp.scale = Vector3(1, 1, 0.45)
		# Blinkr pod světlem (levý = +X).
		var side := "left" if x > 0.0 else "right"
		MeshKit.box(visual, Vector3(0.14, 0.05, 0.03), Vector3(x * 1.05, 0.64, 2.0), Color("f2a33a"), turn_mats[side])

	# Zadní světla: obrysová + brzdová (jeden materiál, mění se jas) a couvací.
	var tail_mat := MeshKit.unique_mat(Color("e8322f"), 0.15)
	var reverse_mat := MeshKit.unique_mat(Color("f4f1ea"), 0.0)
	out.tail_mat = tail_mat
	out.reverse_mat = reverse_mat
	for x in [-0.66, 0.66]:
		MeshKit.box(visual, Vector3(0.26, 0.16, 0.05), Vector3(x, 0.86, rear_end + 0.005), Color.RED, tail_mat)
		MeshKit.box(visual, Vector3(0.26, 0.06, 0.05), Vector3(x, 0.74, rear_end + 0.01), Color.WHITE, reverse_mat)
		MeshKit.box(visual, Vector3(0.1, 0.16, 0.05), Vector3(x * 1.2, 0.86, rear_end + 0.04), Color.ORANGE,
				turn_mats["left" if x > 0.0 else "right"])
	if simple:
		# Místo interiéru jen tmavé sedačky, ať auto není skrz okna prázdné.
		MeshKit.box(visual, Vector3(1.5, 0.08, 2.4), Vector3(0, 0.6, -0.35), INTERIOR_DARK, _mat(INTERIOR_DARK, 1.0))
		for sz in [-0.5, -1.2]:
			MeshKit.box(visual, Vector3(1.4, 0.55, 0.14), Vector3(0, 0.95, sz), FABRIC, _mat(FABRIC, 1.0))
		MeshKit.box(visual, Vector3(1.5, 0.2, 0.3), Vector3(0, 0.92, 0.62), INTERIOR, _mat(INTERIOR, 0.8))
		out.wheels = _build_simple_wheels(visual)
		return out
	var brake_light := OmniLight3D.new()
	brake_light.position = Vector3(0, 0.85, rear_end - 0.4)
	brake_light.light_color = Color("ff3a2a")
	brake_light.omni_range = 3.5
	brake_light.light_energy = 0.0
	brake_light.visible = false
	visual.add_child(brake_light)
	out.brake_light = brake_light

	# Reflektory: potkávací (do země) a dálková (daleko).
	var low: Array[SpotLight3D] = []
	var high: Array[SpotLight3D] = []
	for x in [-0.62, 0.62]:
		low.append(_spot(visual, Vector3(x, 0.8, 2.05), -7.0, 38.0, 34.0, 3.0))
	high.append(_spot(visual, Vector3(0, 0.82, 2.05), -1.5, 110.0, 22.0, 6.0))
	out.low_beams = low
	out.high_beams = high

	_build_wipers(visual, out)
	out.cabin_back = -1.5 if style == Style.HATCH else -1.82
	_build_interior(car, visual, out)
	_build_wheels(car)
	return out


# --- Stěrače a kapky na skle --------------------------------------------------

## Čelní sklo jde od (y 0.99, z 0.8) nahoru dozadu k (y 1.56, z 0.06).
const GLASS_BOTTOM := Vector3(0, 1.0, 0.79)
const GLASS_TOP := Vector3(0, 1.555, 0.07)

static func _build_wipers(visual: Node3D, out: Dictionary) -> void:
	var up := (GLASS_TOP - GLASS_BOTTOM).normalized()
	var normal := Vector3.RIGHT.cross(up).normalized()  # míří ven a dopředu
	var glass_basis := Basis(Vector3.RIGHT, up, normal)
	var arm_mat := _mat(Color("1d1d22"), 0.6)
	var wipers: Array[Node3D] = []
	# Dva stěrače, parkují vodorovně dole a míří ke spolujezdci (-X).
	for px in [0.62, 0.02]:
		var pivot := Node3D.new()
		pivot.transform = Transform3D(glass_basis, GLASS_BOTTOM + Vector3(px, 0, 0) + normal * 0.03 + up * 0.03)
		visual.add_child(pivot)
		var arm := Node3D.new()
		pivot.add_child(arm)
		MeshKit.box(arm, Vector3(0.48, 0.016, 0.012), Vector3(-0.24, 0, 0), Color.BLACK, arm_mat)
		MeshKit.box(arm, Vector3(0.5, 0.01, 0.02), Vector3(-0.27, 0.0, 0.01), Color.BLACK, arm_mat)
		MeshKit.cylinder(pivot, 0.02, 0.03, Vector3.ZERO, Color.BLACK, -1.0, 8, arm_mat).rotation.x = PI / 2.0
		wipers.append(arm)
	out.wipers = wipers

	# Kapky deště: průhledný čtverec těsně pod sklem, kreslí je shader.
	var quad := QuadMesh.new()
	var length := GLASS_BOTTOM.distance_to(GLASS_TOP)
	quad.size = Vector2(1.5, length)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	var mid := (GLASS_BOTTOM + GLASS_TOP) * 0.5 - normal * 0.012
	mi.transform = Transform3D(glass_basis, mid)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/windshield_rain.gdshader")
	mi.material_override = sm
	visual.add_child(mi)
	out.drops_mat = sm


# --- Interiér ---------------------------------------------------------------

static func _build_interior(car: Node3D, visual: Node3D, out: Dictionary) -> void:
	var interior := Node3D.new()
	interior.name = "Interior"
	visual.add_child(interior)
	var im := _mat(INTERIOR, 0.8)
	var idark := _mat(INTERIOR_DARK, 0.9)
	var fabric := _mat(FABRIC, 1.0)
	var cream := _mat(CREAM, 0.6)
	var chrome := _mat(CHROME, 0.3)

	# Podlaha, čalounění dveří, strop.
	MeshKit.box(interior, Vector3(1.55, 0.04, 2.6), Vector3(0, 0.56, -0.3), INTERIOR_DARK, idark)
	for s in [1.0, -1.0]:
		MeshKit.box(interior, Vector3(0.05, 0.38, 1.35), Vector3(0.8 * s, 0.78, 0.07), INTERIOR, im)
		MeshKit.box(interior, Vector3(0.09, 0.04, 1.2), Vector3(0.77 * s, 0.96, 0.05), FABRIC, fabric)
	MeshKit.box(interior, Vector3(1.3, 0.02, 1.35), Vector3(0, 1.505, -0.62), CREAM, _mat(Color("ddd2b8"), 1.0))

	# Palubní deska.
	MeshKit.box(interior, Vector3(1.62, 0.2, 0.3), Vector3(0, 0.9, 0.64), INTERIOR, im)
	var top := MeshKit.box(interior, Vector3(1.62, 0.06, 0.34), Vector3(0, 1.0, 0.62), INTERIOR_DARK, idark)
	top.rotation.x = deg_to_rad(-6.0)
	MeshKit.box(interior, Vector3(1.4, 0.03, 0.02), Vector3(0, 0.93, 0.485), CREAM, cream)  # dřevěná/krémová lišta
	MeshKit.box(interior, Vector3(0.36, 0.12, 0.02), Vector3(-0.42, 0.88, 0.49), INTERIOR_DARK, idark)  # schránka

	# Přístrojový štít s budíky (tachometr, otáčkoměr).
	var binnacle := MeshKit.box(interior, Vector3(0.46, 0.15, 0.14), Vector3(0.38, 1.03, 0.52), INTERIOR_DARK, idark)
	binnacle.rotation.x = deg_to_rad(-12.0)
	var face_mat := MeshKit.unique_mat(CREAM, 0.0)
	out.gauge_mat = face_mat
	var needles: Array[Node3D] = []
	for gx in [0.48, 0.28]:
		var gauge := Node3D.new()
		gauge.position = Vector3(gx, 1.035, 0.448)
		gauge.rotation.x = deg_to_rad(-12.0)
		interior.add_child(gauge)
		var face := MeshKit.cylinder(gauge, 0.058, 0.01, Vector3.ZERO, CREAM, -1.0, 20, face_mat)
		face.rotation.x = PI / 2.0
		var rim := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.056
		torus.outer_radius = 0.066
		torus.rings = 20
		torus.ring_segments = 5
		rim.mesh = torus
		rim.material_override = chrome
		rim.rotation.x = PI / 2.0
		gauge.add_child(rim)
		# Dílky stupnice.
		for i in 9:
			var a := deg_to_rad(-135.0 + i * 33.75)
			var tick := MeshKit.box(gauge, Vector3(0.004, 0.012, 0.004), Vector3(sin(a), cos(a), 0) * 0.046 + Vector3(0, 0, -0.007), Color("3a3330"))
			tick.rotation.z = -a
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 0, -0.009)
		gauge.add_child(pivot)
		MeshKit.box(pivot, Vector3(0.004, 0.05, 0.003), Vector3(0, 0.02, 0), Color("d6402f"), _mat(Color("d6402f"), 0.3))
		needles.append(pivot)
	out.speed_needle = needles[0]
	out.rpm_needle = needles[1]

	# Kontrolky: potkávací, dálková, ruční brzda, motor.
	var lamps := {}
	var lamp_defs := {"low": Color("57d26b"), "high": Color("4a8cff"), "handbrake": Color("ff4b3a"), "engine": Color("ffb03a")}
	var lx := 0.26
	for key: String in lamp_defs:
		var m := MeshKit.unique_mat(lamp_defs[key], 0.0)
		m.albedo_color = lamp_defs[key].darkened(0.75)
		MeshKit.sphere(interior, 0.008, Vector3(lx, 0.965, 0.455), Color.WHITE, m)
		lamps[key] = m
		lx += 0.07
	out.lamps = lamps
	# Šipky blinkrů na štítu (zelené trojúhelníčky; svítí s blinkry).
	for side in ["left", "right"]:
		var sx := 0.56 if side == "left" else 0.2
		var arrow := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.02, 0.016, 0.004)
		arrow.mesh = pm
		arrow.position = Vector3(sx, 1.075, 0.452)
		# Hrot míří do strany (z pohledu řidiče: levá = +X).
		arrow.rotation = Vector3(deg_to_rad(-12.0), 0, -PI / 2.0 if side == "left" else PI / 2.0)
		var am := MeshKit.unique_mat(Color("5ae06c"), 0.0)
		am.albedo_color = Color("1f3a24")
		arrow.material_override = am
		interior.add_child(arrow)
		lamps["turn_" + side] = am

	# Rádio uprostřed palubky s malým displejem.
	MeshKit.box(interior, Vector3(0.26, 0.09, 0.03), Vector3(0, 0.9, 0.49), INTERIOR_DARK, idark)
	var display := Label3D.new()
	display.name = "RadioDisplay"
	display.position = Vector3(0, 0.905, 0.474)
	display.rotation.y = PI
	display.pixel_size = 0.0009
	display.font_size = 28
	display.modulate = Color("9ff0c8")
	display.outline_size = 0
	display.text = ""
	interior.add_child(display)
	out.radio_display = display
	for kx in [-0.1, 0.1]:
		MeshKit.cylinder(interior, 0.012, 0.02, Vector3(kx, 0.875, 0.47), CHROME, -1.0, 10, chrome).rotation.x = PI / 2.0

	# Volant (otáčí se podle zatočení kol).
	var column := MeshKit.cylinder(interior, 0.03, 0.4, Vector3(0.38, 0.93, 0.4), INTERIOR_DARK, -1.0, 8, idark)
	column.rotation.x = deg_to_rad(62.0)
	var wheel_mount := Node3D.new()
	wheel_mount.position = Vector3(0.38, 1.0, 0.2)
	wheel_mount.rotation.x = deg_to_rad(-62.0)
	interior.add_child(wheel_mount)
	var wheel := Node3D.new()
	wheel_mount.add_child(wheel)
	var rim := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.165
	t.outer_radius = 0.19
	t.rings = 28
	t.ring_segments = 8
	rim.mesh = t
	rim.material_override = _mat(Color("3a2c24"), 0.6)
	wheel.add_child(rim)
	MeshKit.cylinder(wheel, 0.035, 0.03, Vector3.ZERO, INTERIOR_DARK, -1.0, 14, idark)
	MeshKit.cylinder(wheel, 0.018, 0.035, Vector3.ZERO, CREAM, -1.0, 12, cream)
	for a in [0.0, PI * 0.75, -PI * 0.75]:
		var spoke := MeshKit.box(wheel, Vector3(0.018, 0.012, 0.16), Vector3(sin(a), 0, cos(a)) * 0.095, CHROME, chrome)
		spoke.rotation.y = a
	out.steering_wheel = wheel

	# Středový tunel a řadicí páka (kloub v LEVER_POS).
	MeshKit.box(interior, Vector3(0.24, 0.16, 0.7), Vector3(0, 0.62, 0.12), INTERIOR, im)
	MeshKit.cylinder(interior, 0.07, 0.06, LEVER_POS + Vector3(0, -0.02, 0), RUBBER, 0.035, 10, _mat(RUBBER, 1.0))
	var lever := Node3D.new()
	lever.name = "GearLever"
	lever.position = LEVER_POS
	interior.add_child(lever)
	MeshKit.cylinder(lever, 0.012, 0.3, Vector3(0, 0.15, 0), CHROME, -1.0, 8, chrome)
	MeshKit.sphere(lever, 0.038, Vector3(0, 0.31, 0), CREAM, _mat(Color("6b4a33"), 0.4))
	out.gear_lever = lever
	# Ruční brzda.
	var hb := MeshKit.box(interior, Vector3(0.04, 0.03, 0.26), Vector3(0, 0.73, -0.25), INTERIOR_DARK, idark)
	hb.rotation.x = deg_to_rad(10.0)
	out.handbrake_lever = hb

	# Sedačky vpředu a lavice vzadu.
	for sx in [0.38, -0.38]:
		MeshKit.box(interior, Vector3(0.5, 0.14, 0.52), Vector3(sx, 0.74, -0.32), FABRIC, fabric)
		var back := MeshKit.box(interior, Vector3(0.5, 0.62, 0.13), Vector3(sx, 1.08, -0.64), FABRIC, fabric)
		back.rotation.x = deg_to_rad(-12.0)
		var head := MeshKit.box(interior, Vector3(0.26, 0.16, 0.1), Vector3(sx, 1.47, -0.73), FABRIC, fabric)
		head.rotation.x = deg_to_rad(-12.0)
	MeshKit.box(interior, Vector3(1.4, 0.14, 0.48), Vector3(0, 0.74, -1.12), FABRIC, fabric)
	MeshKit.box(interior, Vector3(1.4, 0.55, 0.12), Vector3(0, 1.05, -1.4), FABRIC, fabric).rotation.x = deg_to_rad(-10.0)

	# Zadní stěna kabiny (kufr / kryt zavazadlového prostoru).
	var back_z: float = out.get("cabin_back", -1.5)
	MeshKit.box(interior, Vector3(1.6, 0.5, 0.04), Vector3(0, 0.75, back_z - 0.02), INTERIOR_DARK, idark)
	MeshKit.box(interior, Vector3(1.55, 0.03, 0.4), Vector3(0, 0.99, back_z - 0.2), INTERIOR, im)

	# Vnitřní zpětné zrcátko.
	MeshKit.box(interior, Vector3(0.02, 0.06, 0.02), Vector3(0, 1.49, 0.36), INTERIOR_DARK, idark)
	MeshKit.box(interior, Vector3(0.24, 0.07, 0.025), Vector3(0, 1.44, 0.35), INTERIOR_DARK, idark)
	MeshKit.box(interior, Vector3(0.22, 0.055, 0.005), Vector3(0, 1.44, 0.336), Color("aebfcc"), _mat(Color("aebfcc"), 0.1))

	# Místo na sedadle spolujezdce (sem patří deník).
	var seat := Marker3D.new()
	seat.name = "PassengerSeat"
	seat.position = PASSENGER_SEAT
	car.add_child(seat)


## Kola pro auto v provozu (bez fyziky). Střed kola ve výšce 0.28 nad počátkem.
static func _build_simple_wheels(visual: Node3D) -> Array[Node3D]:
	var tire_mat := _mat(RUBBER, 0.95)
	var cap_mat := _mat(CREAM, 0.4)
	var wheels: Array[Node3D] = []
	for p in [Vector3(0.85, 0.28, 1.35), Vector3(-0.85, 0.28, 1.35), Vector3(0.85, 0.28, -1.3), Vector3(-0.85, 0.28, -1.3)]:
		var w := Node3D.new()
		w.position = p
		visual.add_child(w)
		var tire := MeshKit.cylinder(w, 0.38, 0.24, Vector3.ZERO, RUBBER, -1.0, 14, tire_mat)
		tire.rotation.z = PI / 2.0
		MeshKit.cylinder(tire, 0.23, 0.26, Vector3.ZERO, CREAM, -1.0, 12, cap_mat)
		wheels.append(w)
	return wheels


static func _build_wheels(car: Node3D) -> void:
	var tire_mat := _mat(RUBBER, 0.95)
	var cap_mat := _mat(CREAM, 0.4)
	var hub_mat := _mat(CHROME, 0.3)
	for wheel in car.get_children():
		if wheel is VehicleWheel3D:
			var r: float = wheel.wheel_radius
			var tire := MeshKit.cylinder(wheel, r, 0.24, Vector3.ZERO, RUBBER, -1.0, 22, tire_mat)
			tire.rotation.z = PI / 2.0
			MeshKit.cylinder(tire, r * 0.92, 0.26, Vector3.ZERO, RUBBER, -1.0, 22, _mat(Color("1c1c20"), 1.0))
			MeshKit.cylinder(tire, r * 0.6, 0.27, Vector3.ZERO, CREAM, -1.0, 18, cap_mat)
			MeshKit.cylinder(tire, r * 0.25, 0.285, Vector3.ZERO, CHROME, -1.0, 12, hub_mat)


# --- Tvary karoserie ----------------------------------------------------------

## Spodní část karoserie: od nárazníku po linii oken, s podběhy kol.
static func _lower_body_mesh(rear_end: float, cabin_back: float) -> ArrayMesh:
	var slices: Array = []
	var front := 2.02
	var n := 44
	for i in n + 1:
		var z := lerpf(rear_end, front, float(i) / n)
		var y0 := 0.44
		for zc in [1.35, -1.3]:
			var d: float = (z - zc) / 0.52
			if absf(d) < 1.0:
				y0 = maxf(y0, 0.44 + 0.48 * sqrt(1.0 - d * d))
		var y1 := 1.0
		if z > 0.78:
			var k := (z - 0.78) / (front - 0.78)
			y1 = 1.0 - 0.14 * k * k
		elif z < rear_end + 0.3:
			y1 = 1.0 - 0.04 * (rear_end + 0.3 - z) / 0.3
		# Zaoblení čela a zádi.
		var e := 1.0
		var edge := minf(front - z, z - rear_end)
		if edge < 0.18:
			e = sqrt(clampf(1.0 - pow((0.18 - edge) / 0.19, 2.0), 0.0, 1.0))
		var mid := (y0 + y1) * 0.5
		var h := (y1 - y0) * 0.5 * lerpf(0.82, 1.0, e)
		slices.append([z, mid - h, mid + h, 0.875 * lerpf(0.86, 1.0, e), 0.84 * lerpf(0.86, 1.0, e)])
	return _loft(slices, 24, 4.0, Vector2(cabin_back, 0.74))


## Skleněná nástavba: čelní sklo, boční okna, zadní okno.
static func _greenhouse_mesh(roof_end: float, rear_end: float) -> ArrayMesh:
	var slices: Array = []
	var n := 30
	var front := 0.8
	var back := rear_end + 0.06
	for i in n + 1:
		var z := lerpf(back, front, float(i) / n)
		var y1 := 1.56
		if z > 0.06:
			y1 = lerpf(1.56, 0.99, smoothstep(0.06, front, z))
		elif z < roof_end:
			y1 = lerpf(1.56, 1.02, clampf((roof_end - z) / (roof_end - back), 0.0, 1.0))
		slices.append([z, 0.97, maxf(y1, 0.995), 0.82, 0.66])
	return _loft(slices, 20, 6.0, Vector2(INF, -INF), true)


static func _roof_slices(roof_end: float) -> Array:
	var slices: Array = []
	var n := 16
	for i in n + 1:
		var z := lerpf(roof_end - 0.05, 0.1, float(i) / n)
		var e := minf(z - (roof_end - 0.05), 0.1 - z)
		var k := clampf(e / 0.12, 0.25, 1.0)
		slices.append([z, 1.5, 1.5 + 0.08 * sqrt(k), 0.7, 0.62])
	return slices


## Loft: průřezy (z, y_dole, y_nahoře, polovina šířky dole, nahoře) spojí
## do hladkého tělesa. Průřez je "superelipsa" – zaoblený obdélník.
## `open_top` = rozsah z, kde loft nemá horní stranu (kabina je pak dutá),
## `open_bottom` vynechá spodní stranu (skla nemají "podlahu").
static func _loft(slices: Array, seg: int, roundness := 4.0,
		open_top := Vector2(INF, -INF), open_bottom := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	var p := 2.0 / roundness
	for s: Array in slices:
		var ring := PackedVector3Array()
		var z: float = s[0]
		var y0: float = s[1]
		var y1: float = s[2]
		for j in seg:
			var t := TAU * float(j) / seg
			var cx := cos(t)
			var sy := sin(t)
			var ex := signf(cx) * pow(absf(cx), p)
			var ey := signf(sy) * pow(absf(sy), p)
			var y := lerpf(y0, y1, (ey + 1.0) * 0.5)
			var w := lerpf(s[3], s[4], (ey + 1.0) * 0.5)
			ring.append(Vector3(ex * w, y, z))
		rings.append(ring)
	for r in rings.size() - 1:
		var a := rings[r]
		var b := rings[r + 1]
		var za: float = a[0].z
		var zb: float = b[0].z
		var in_open := za >= open_top.x and zb <= open_top.y
		for j in seg:
			var j2 := (j + 1) % seg
			var mid_t := TAU * (j + 0.5) / seg
			if in_open and sin(mid_t) > 0.45:
				continue
			if open_bottom and sin(mid_t) < -0.45:
				continue
			# Pořadí vrcholů tak, aby normály mířily ven (Godot: přední strana po směru hodin).
			st.add_vertex(a[j]); st.add_vertex(a[j2]); st.add_vertex(b[j])
			st.add_vertex(b[j]); st.add_vertex(a[j2]); st.add_vertex(b[j2])
	st.generate_normals()
	var mesh := st.commit()
	# Víčka na koncích (ploché normály).
	var caps := SurfaceTool.new()
	caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for end in [0, rings.size() - 1]:
		var ring := rings[end]
		var c := Vector3.ZERO
		for v in ring:
			c += v
		c /= ring.size()
		var nrm := Vector3(0, 0, -1.0 if end == 0 else 1.0)
		caps.set_normal(nrm)
		for j in seg:
			var j2 := (j + 1) % seg
			if end == 0:
				caps.add_vertex(c); caps.add_vertex(ring[j]); caps.add_vertex(ring[j2])
			else:
				caps.add_vertex(c); caps.add_vertex(ring[j2]); caps.add_vertex(ring[j])
	caps.commit(mesh)
	return mesh


## Nosník (sloupek) mezi dvěma body.
static func _beam(parent: Node3D, a: Vector3, b: Vector3, thickness: float, material: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = Vector3(thickness, a.distance_to(b), thickness)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD)
	if side.length_squared() < 0.001:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var fwd := side.cross(up).normalized()
	mi.transform = Transform3D(Basis(side, up, fwd), (a + b) * 0.5)
	parent.add_child(mi)
	return mi


static func _spot(parent: Node3D, pos: Vector3, pitch_deg: float, range_m: float,
		angle: float, energy: float) -> SpotLight3D:
	var spot := SpotLight3D.new()
	spot.position = pos
	spot.rotation.y = PI  # SpotLight svítí po -Z, auto míří po +Z.
	spot.rotation.x = deg_to_rad(pitch_deg)
	spot.spot_range = range_m
	spot.spot_angle = angle
	spot.spot_attenuation = 0.8
	spot.light_color = Color("ffeac0")
	spot.light_energy = energy
	spot.set_meta("energy", energy)
	spot.visible = false
	parent.add_child(spot)
	return spot


## Sdílené (cache) – stejný materiál = jeden draw call po sloučení (MeshMerge).
## Kdo chce materiál měnit za běhu, musí si ho zduplikovat.
static var _mat_cache := {}


static func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var key := "%s|%s" % [color.to_html(), roughness]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	_mat_cache[key] = m
	return m
