extends Node3D
## Dekorace krajiny a okolí domu (nic z toho nejde použít, je to jen pro oko):
## - kouř z komína, zeleninová záhonky, dřevník, malý sad a světýlka na plotě,
## - větrný mlýn v polích (dominanta, je vidět z dálky),
## - dřevěné ohrady podél silnice v polích.
## Dům samotný je v house.gd – tady se nic z něj nemění, jen se staví kolem.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const MeshMerge := preload("res://scripts/util/mesh_merge.gd")
const WeatherFx := preload("res://scripts/world/weather_fx.gd")
const PARTICLE_SHADER := preload("res://shaders/weather_particle.gdshader")

var _world: Node3D
var _sails: Node3D
var _fairy_mat: StandardMaterial3D
var _fairy_light: OmniLight3D


func build(world: Node3D) -> void:
	_world = world
	add_to_group("night_lights")
	_build_homestead()
	_build_windmill()
	_build_field_fences()
	# Statické tvary sloučit (lopatky mlýna se točí, ty ne).
	var skip: Array[Node] = []
	if _sails:
		skip.append(_sails)
	MeshMerge.merge(self, skip)


func _process(delta: float) -> void:
	if _sails:
		_sails.rotate_object_local(Vector3.FORWARD, delta * (0.35 + Weather.storm * 0.6 + Weather.rain * 0.2))


func set_night(night: float) -> void:
	if _fairy_mat:
		_fairy_mat.emission_energy_multiplier = night * 3.0
		_fairy_mat.albedo_color.a = 0.4 + night * 0.6
		_fairy_light.light_energy = night * 0.8
		_fairy_light.visible = night > 0.1


# --- Okolí domu ----------------------------------------------------------------------

func _build_homestead() -> void:
	var site: Transform3D = _world.house_site
	var home := Node3D.new()
	home.name = "Homestead"
	home.transform = site
	add_child(home)
	# Souřadnice níž jsou v prostoru domu: +Z = dveře/silnice, plot vepředu v z = 14.
	_chimney_smoke(home, Vector3(2.0, 6.1, -2.2))
	_house_details(home)

	# Drobnosti (listy zeleniny, polena, jablka, koruny) jako MultiMesh – pár draw callů.
	var balls := []
	var logs := []
	# Záhonky se zeleninou vedle domu.
	var soil := Color("7a5a40")
	for i in 3:
		var bed := Vector3(-6.6, 0.0, -2.5 + i * 2.2)
		MeshKit.box(home, Vector3(1.4, 0.25, 1.6), bed + Vector3(0, 0.12, 0), Color("8a6446"))
		MeshKit.box(home, Vector3(1.25, 0.06, 1.45), bed + Vector3(0, 0.26, 0), soil)
		for k in 6:
			var leaf: Color = [Color("6fae4f"), Color("8cc35a"), Color("5c9a48")][(i + k) % 3]
			balls.append([bed + Vector3(-0.35 + (k % 2) * 0.7, 0.36, -0.55 + (k / 2) * 0.55), 0.16, leaf])
	# Dřevník u zadní stěny.
	var pile := Vector3(3.2, 0, -6.2)
	MeshKit.box(home, Vector3(2.4, 0.1, 1.0), pile + Vector3(0, 1.75, 0), Color("6e4a35"))
	for x in [-1.1, 1.1]:
		for z in [0.4, -0.4]:
			MeshKit.box(home, Vector3(0.1, 1.7, 0.1), pile + Vector3(x, 0.85, z), Color("6e4a35"))
	for row in 4:
		for k in 7:
			logs.append([pile + Vector3(-0.9 + k * 0.3, 0.15 + row * 0.27, 0),
					Color("b08a62").darkened(((k + row) % 3) * 0.08)])
	# Malý sad za domem.
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in 4:
		var tp := Vector3(-8.0 + i * 4.5 + rng.randf_range(-0.6, 0.6), 0, -11.0 + rng.randf_range(-1, 1))
		MeshKit.cylinder(home, 0.14, 1.6, tp + Vector3(0, 0.8, 0), Color("7a5236"), 0.1, 6)
		balls.append([tp + Vector3(0, 2.2, 0), 1.1, Color("6fa852")])
		balls.append([tp + Vector3(0.6, 1.9, 0.3), 0.8, Color("7db85a")])
		for k in 5:
			var a := k * 1.3 + i
			balls.append([tp + Vector3(cos(a) * 0.95, 1.9 + sin(a * 2.0) * 0.4, sin(a) * 0.95), 0.08, Color("d9483b")])
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10
	ball.rings = 5
	var xf := []
	var cols := []
	for b in balls:
		xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * b[1]), b[0]))
		cols.append(b[2])
	_colored_mm(home, "GardenDetails", ball, xf, cols)
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.13
	log_mesh.bottom_radius = 0.13
	log_mesh.height = 0.8
	log_mesh.radial_segments = 7
	log_mesh.rings = 0
	xf = []
	cols = []
	for l in logs:
		xf.append(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), l[0]))
		cols.append(l[1])
	_colored_mm(home, "WoodPile", log_mesh, xf, cols)

	# Světýlka na předním plotě (v noci svítí, útulné jako na referenci).
	_fairy_mat = StandardMaterial3D.new()
	_fairy_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fairy_mat.vertex_color_use_as_albedo = true
	_fairy_mat.emission_enabled = true
	_fairy_mat.emission = Color("ffcf8a")
	var pts := PackedVector3Array()
	for side in [-1.0, 1.0]:
		for k in 16:
			var x: float = side * (2.0 + k * 0.45)
			pts.append(Vector3(x, 0.95 - sin(fposmod(k * 0.45, 1.8) / 1.8 * PI) * 0.12, 14.0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bulb := SphereMesh.new()
	bulb.radius = 0.05
	bulb.height = 0.1
	bulb.radial_segments = 6
	bulb.rings = 3
	mm.mesh = bulb
	mm.instance_count = pts.size()
	var colors := [Color("ffd27a"), Color("ff9f7a"), Color("9fd6ff"), Color("c7f08a")]
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pts[i]))
		mm.set_instance_color(i, colors[i % colors.size()])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FairyLights"
	mmi.multimesh = mm
	mmi.material_override = _fairy_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	home.add_child(mmi)
	_fairy_light = OmniLight3D.new()
	_fairy_light.position = Vector3(0, 1.2, 14.0)
	_fairy_light.omni_range = 6.0
	_fairy_light.light_color = Color("ffc98a")
	home.add_child(_fairy_light)
	set_night(0.0)


func _colored_mm(parent: Node3D, node_name: String, mesh: Mesh, xforms: Array, colors: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = m
	parent.add_child(mmi)


## Detaily domku zvenku (dům je 8 × 10 m, zdi 3 m, střecha 30°, dveře na +Z):
## komín, hřeben střechy, kamenný sokl, parapety s truhlíky a stříška nad dveřmi.
func _house_details(home: Node3D) -> void:
	var brick := Color("a0563f")
	var stone := Color("9a948a")
	var wood := Color("f1e6cf")
	var dark_wood := Color("6b4c34")
	var roof := Color("8f3f2e")
	# Komín (kouř z něj už stoupá).
	MeshKit.box(home, Vector3(0.75, 2.6, 0.75), Vector3(2.0, 4.6, -2.2), brick)
	MeshKit.box(home, Vector3(0.95, 0.16, 0.95), Vector3(2.0, 5.95, -2.2), Color("6f6a62"))
	# Hřeben střechy.
	MeshKit.box(home, Vector3(0.36, 0.2, 11.1), Vector3(0, 5.45, 0), roof)
	# Kamenný sokl kolem domu (zvenku, vepředu s mezerou pro dveře).
	var hw := 4.0
	var hl := 5.0
	MeshKit.box(home, Vector3(0.14, 0.5, hl * 2.0 + 0.28), Vector3(-hw - 0.07, 0.2, 0), stone)
	MeshKit.box(home, Vector3(0.14, 0.5, hl * 2.0 + 0.28), Vector3(hw + 0.07, 0.2, 0), stone)
	MeshKit.box(home, Vector3(hw * 2.0, 0.5, 0.14), Vector3(0, 0.2, -hl - 0.07), stone)
	for sx in [-1.0, 1.0]:
		MeshKit.box(home, Vector3(hw - 0.7, 0.5, 0.14), Vector3(sx * (hw + 0.7) * 0.5, 0.2, hl + 0.07), stone)
	# Parapety a truhlíky s kytkami pod předními okny.
	var flowers := [Color("e86a8a"), Color("f2c14e"), Color("ffffff"), Color("b07ad9")]
	for x in [-2.6, 2.6]:
		MeshKit.box(home, Vector3(1.6, 0.08, 0.22), Vector3(x, 0.92, hl + 0.11), wood)
		MeshKit.box(home, Vector3(1.6, 0.08, 0.08), Vector3(x, 2.1, hl + 0.04), wood)
		MeshKit.box(home, Vector3(1.3, 0.24, 0.3), Vector3(x, 0.78, hl + 0.2), dark_wood)
		for k in 5:
			MeshKit.sphere(home, 0.12, Vector3(x - 0.5 + k * 0.25, 0.97, hl + 0.2), flowers[(k + int(x > 0.0)) % 4])
	# Stříška nad dveřmi na dvou sloupcích.
	for sx in [-1.0, 1.0]:
		MeshKit.box(home, Vector3(0.12, 2.5, 0.12), Vector3(sx * 1.05, 1.25, hl + 1.15), wood)
	for sx in [-1.0, 1.0]:
		var slab := MeshKit.box(home, Vector3(1.45, 0.1, 1.6), Vector3(sx * 0.62, 2.72, hl + 0.7), roof)
		slab.rotation.z = -sx * 0.45
	MeshKit.box(home, Vector3(2.5, 0.12, 0.12), Vector3(0, 2.5, hl + 1.15), wood)
	MeshKit.solid_box(home, Vector3(0.15, 2.5, 0.15), Vector3(-1.05, 1.25, hl + 1.15))
	MeshKit.solid_box(home, Vector3(0.15, 2.5, 0.15), Vector3(1.05, 1.25, hl + 1.15))


func _chimney_smoke(parent: Node3D, pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.name = "ChimneySmoke"
	p.position = pos
	p.amount = 24 if Settings.low_quality else 40
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-15, -2, -15), Vector3(30, 30, 30))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.15, 1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0.12, 0.05, 0.05)
	pm.angle_max = 360.0
	pm.angular_velocity_min = -20.0
	pm.angular_velocity_max = 20.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.6))
	var gt := CurveTexture.new()
	gt.curve = grow
	pm.scale_curve = gt
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(0.9, 0.9, 0.92, 0), Color(0.9, 0.9, 0.92, 0.35), Color(0.8, 0.82, 0.88, 0)])
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	var m := ShaderMaterial.new()
	m.shader = PARTICLE_SHADER
	m.set_shader_parameter("shape_tex", WeatherFx._dot_tex())
	m.set_shader_parameter("near_fade", 0.2)
	quad.material = m
	p.draw_pass_1 = quad
	parent.add_child(p)


# --- Větrný mlýn -----------------------------------------------------------------------

func _build_windmill() -> void:
	var best := Vector3.ZERO
	var best_score := -INF
	var rng := RandomNumberGenerator.new()
	rng.seed = _world.world_seed + 21
	var half: float = _world.terrain_half_size
	for i in 400:
		var x := rng.randf_range(-half * 0.8, half * 0.8)
		var z := rng.randf_range(-half * 0.8, half * 0.8)
		var bw: Color = _world.biome_weights_at(x, z)
		var d: float = _world.road_distance_at(x, z)
		if bw.g < 0.8 or d < 35.0 or d > 90.0 or _world.is_in_lake(x, z, 20.0):
			continue
		# Nejlépe na mírném návrší.
		var score: float = _world.height_at(x, z) - d * 0.05
		if score > best_score:
			best_score = score
			best = Vector3(x, _world.height_at(x, z), z)
	if best_score == -INF:
		return
	var mill := Node3D.new()
	mill.name = "Windmill"
	mill.position = best - Vector3(0, 0.3, 0)
	# Lopatky natočené k silnici, ať jsou vidět z auta.
	var to_center := Vector3(-best.x, 0, -best.z).normalized()
	mill.basis = Basis.looking_at(to_center, Vector3.UP)
	add_child(mill)
	var stone := Color("efe6d4")
	MeshKit.cylinder(mill, 3.2, 1.0, Vector3(0, 0.5, 0), Color("b9ad98"), 3.1, 12)
	MeshKit.cylinder(mill, 2.9, 10.0, Vector3(0, 6.0, 0), stone, 2.1, 12)
	MeshKit.cylinder(mill, 2.35, 3.2, Vector3(0, 12.6, 0), Color("a4503c"), 0.3, 12)
	MeshKit.box(mill, Vector3(1.2, 2.0, 0.3), Vector3(0, 1.5, -2.85), Color("6e4a35"))
	for y in [5.5, 8.5]:
		MeshKit.box(mill, Vector3(0.8, 0.9, 0.2), Vector3(0, y, -2.45 + (y - 5.5) * 0.12), Color("4d6f8a"))
	# Hřídel a lopatky (otáčí se v _process).
	MeshKit.cylinder(mill, 0.22, 1.6, Vector3(0, 11.6, -2.6), Color("5a3d2c"), -1.0, 8).rotation.x = PI * 0.5
	_sails = Node3D.new()
	_sails.position = Vector3(0, 11.6, -3.4)
	mill.add_child(_sails)
	MeshKit.sphere(_sails, 0.35, Vector3.ZERO, Color("5a3d2c"))
	for k in 4:
		var arm := Node3D.new()
		arm.rotation.z = k * PI * 0.5
		_sails.add_child(arm)
		MeshKit.box(arm, Vector3(0.18, 8.0, 0.12), Vector3(0, 4.0, 0), Color("6e4a35"))
		MeshKit.box(arm, Vector3(1.5, 6.2, 0.05), Vector3(0.85, 4.6, 0.05), Color("f4eee2"))
		for j in 5:
			MeshKit.box(arm, Vector3(1.6, 0.06, 0.08), Vector3(0.85, 1.7 + j * 1.45, 0.0), Color("6e4a35"))
	var body := MeshKit.solid_box(mill, Vector3(5.0, 10.0, 5.0), Vector3(0, 5.0, 0))
	body.name = "Collision"


# --- Ohrady v polích -------------------------------------------------------------------

func _build_field_fences() -> void:
	var pts: PackedVector3Array = _world.road_points
	var n := pts.size()
	var posts := []
	var rails := []
	for side in [-1.0, 1.0]:
		for i in n:
			var p := pts[i]
			var bw: Color = _world.biome_weights_at(p.x, p.z)
			if bw.g < 0.75 or _world.is_near_house(p.x, p.z, 60.0):
				continue
			var j := (i + 1) % n
			var off: float = side * (_world.road_width * 0.5 + 2.6)
			var a: Vector3 = p + _world.road_right(i) * off
			var b: Vector3 = pts[j] + _world.road_right(j) * off
			a.y = _world.height_at(a.x, a.z)
			b.y = _world.height_at(b.x, b.z)
			posts.append(Transform3D(Basis.IDENTITY, a + Vector3(0, 0.5, 0)))
			var mid := (a + b) * 0.5
			var len := a.distance_to(b)
			for h in [0.45, 0.85]:
				var t := Transform3D(Basis.looking_at(b - a, Vector3.UP) * Basis.from_scale(Vector3(1, 1, len)),
						mid + Vector3(0, h, 0))
				rails.append(t)
	_fence_mm("FencePosts", Vector3(0.12, 1.0, 0.12), posts)
	_fence_mm("FenceRails", Vector3(0.06, 0.08, 1.0), rails)


func _fence_mm(node_name: String, size: Vector3, xforms: Array) -> void:
	if xforms.is_empty():
		return
	var box := BoxMesh.new()
	box.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = MeshKit.mat(Color("8a6446"))
	mmi.visibility_range_end = 300.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
