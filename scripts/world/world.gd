extends Node3D
## Procedurální svět: krajina s kopci, okružní silnice (nekonečná smyčka),
## stromy, pouliční lampy a místo pro dům.
## Vše se generuje z `world_seed` – jiný seed = jiná krajina.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")

const ROAD_Y := 0.05
const HOUSE_DISTANCE_FROM_ROAD := 30.0
## Velikost kusu terénu v buňkách a kusu silnice ve vzorcích.
const CHUNK_CELLS := 14
const ROAD_CHUNK_SAMPLES := 30

@export var world_seed := 2026

@export_group("Silnice")
@export var loop_radius := 380.0
## Jak moc se silnice vlní (0 = kruh).
@export_range(0.0, 0.4) var loop_wobble := 0.22
@export var road_width := 7.0
@export var road_samples := 600
@export var lamp_spacing := 60.0

@export_group("Krajina")
@export var terrain_half_size := 700.0
@export var terrain_step := 10.0
@export var hill_height := 22.0
@export var tree_count := 2200

## Body středové čáry silnice (uzavřená smyčka).
var road_points := PackedVector3Array()
## Kam postavit dům (+Z domu míří k silnici) a kam auto.
var house_site := Transform3D.IDENTITY
var car_spawn := Transform3D.IDENTITY

var _road_noise := FastNoiseLite.new()
var _hill_noise := FastNoiseLite.new()
var _color_noise := FastNoiseLite.new()
var _house_xz := Vector2.ZERO
var _lamp_lights: Array[OmniLight3D] = []
var _lamp_material: StandardMaterial3D


func _ready() -> void:
	add_to_group("night_lights")
	if Graphics.low_quality:
		tree_count = int(tree_count * 0.5)
	_setup_noise()
	_build_road_points()
	_compute_sites()
	_build_terrain()
	_build_road()
	_build_driveway()
	_scatter_trees()
	_place_lamps()


# --- Tvar světa ----------------------------------------------------------------

func _setup_noise() -> void:
	_road_noise.seed = world_seed
	_road_noise.frequency = 0.01
	_road_noise.fractal_octaves = 2
	_hill_noise.seed = world_seed + 1
	_hill_noise.frequency = 0.004
	_hill_noise.fractal_octaves = 3
	_color_noise.seed = world_seed + 2
	_color_noise.frequency = 0.02


## Poloměr silnice v daném úhlu (silnice je "zvlněný kruh").
func road_radius_at(angle: float) -> float:
	var n := _road_noise.get_noise_2d(cos(angle) * 150.0, sin(angle) * 150.0)
	return loop_radius * (1.0 + loop_wobble * n * 1.5)


## Přibližná vzdálenost bodu od středu silnice (rychlá, stačí pro krajinu).
func distance_to_road(x: float, z: float) -> float:
	return absf(Vector2(x, z).length() - road_radius_at(atan2(z, x)))


## Výška terénu. U silnice a domu je rovina, dál kopce, na okraji hory.
func terrain_height(x: float, z: float) -> float:
	var n := _hill_noise.get_noise_2d(x, z) * 0.5 + 0.5
	var h := pow(clampf(n, 0.0, 1.0), 1.6) * hill_height
	var flat := smoothstep(16.0, 60.0, distance_to_road(x, z))
	flat *= smoothstep(20.0, 45.0, Vector2(x, z).distance_to(_house_xz))
	h *= flat
	var edge := maxf(absf(x), absf(z))
	h += smoothstep(terrain_half_size * 0.75, terrain_half_size, edge) * 45.0
	return h


func _build_road_points() -> void:
	road_points.resize(road_samples)
	for i in road_samples:
		var a := TAU * float(i) / road_samples
		var r := road_radius_at(a)
		road_points[i] = Vector3(cos(a) * r, ROAD_Y, sin(a) * r)


func _road_right(i: int) -> Vector3:
	var n := road_points.size()
	var tangent := road_points[(i + 1) % n] - road_points[(i - 1 + n) % n]
	return tangent.normalized().cross(Vector3.UP).normalized()


func _compute_sites() -> void:
	var p0 := road_points[0]
	var outward := Vector3(p0.x, 0.0, p0.z).normalized()
	var to_road := -outward
	var house_pos := p0 + outward * HOUSE_DISTANCE_FROM_ROAD
	house_pos.y = 0.05
	_house_xz = Vector2(house_pos.x, house_pos.z)
	# Basis.looking_at míří -Z na cíl; my chceme +Z (dveře) k silnici.
	var facing_road := Basis.looking_at(-to_road, Vector3.UP)
	house_site = Transform3D(facing_road, house_pos)
	var car_pos := p0 + outward * (road_width * 0.5 + 8.0)
	car_pos.y = 0.6
	car_spawn = Transform3D(facing_road, car_pos)


# --- Terén -----------------------------------------------------------------------

func _build_terrain() -> void:
	var cells := int(terrain_half_size * 2.0 / terrain_step)
	var side := cells + 1
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	for iz in side:
		for ix in side:
			var x := -terrain_half_size + ix * terrain_step
			var z := -terrain_half_size + iz * terrain_step
			heights[iz * side + ix] = terrain_height(x, z)

	# Terén je rozdělený na kusy: kamera nekreslí, co nevidí, a v rendereru
	# Compatibility má každý kus jen pár lamp v dosahu (limit světel na objekt).
	var parent := Node3D.new()
	parent.name = "Terrain"
	add_child(parent)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	for cz in range(0, cells, CHUNK_CELLS):
		for cx in range(0, cells, CHUNK_CELLS):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_smooth_group(-1)  # ploché stínování = low-poly vzhled
			for iz in range(cz, mini(cz + CHUNK_CELLS, cells)):
				for ix in range(cx, mini(cx + CHUNK_CELLS, cells)):
					var v00 := _grid_vertex(ix, iz, heights, side)
					var v10 := _grid_vertex(ix + 1, iz, heights, side)
					var v01 := _grid_vertex(ix, iz + 1, heights, side)
					var v11 := _grid_vertex(ix + 1, iz + 1, heights, side)
					_add_tri(st, v00, v10, v01)
					_add_tri(st, v10, v11, v01)
			st.generate_normals()
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cz]
			mi.mesh = st.commit()
			mi.material_override = m
			parent.add_child(mi)
			mi.create_trimesh_collision()


func _grid_vertex(ix: int, iz: int, heights: PackedFloat32Array, side: int) -> Vector3:
	return Vector3(-terrain_half_size + ix * terrain_step, heights[iz * side + ix],
			-terrain_half_size + iz * terrain_step)


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_color(_grass_color((a + b + c) / 3.0))
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _grass_color(p: Vector3) -> Color:
	var n := clampf(_color_noise.get_noise_2d(p.x, p.z) * 0.5 + 0.5, 0.0, 1.0)
	var c := Color("78ad66").lerp(Color("a6c968"), n)
	c = c.lerp(Color("cfdc8e"), clampf(p.y / (hill_height * 1.5), 0.0, 1.0) * 0.45)
	c = c.lerp(Color("8f9ab0"), smoothstep(28.0, 45.0, p.y))
	return c


# --- Silnice ---------------------------------------------------------------------

func _build_road() -> void:
	var w := road_width * 0.5
	var parent := Node3D.new()
	parent.name = "Road"
	add_child(parent)
	var n := road_points.size()
	for first in range(0, n, ROAD_CHUNK_SAMPLES):
		var last := mini(first + ROAD_CHUNK_SAMPLES, n)
		var chunk := Node3D.new()
		chunk.name = "RoadChunk_%d" % first
		parent.add_child(chunk)
		_add_mesh(chunk, "Asphalt", _strip_mesh([[-w, w]], ROAD_Y, false, first, last),
				Color("55586a"), true)
		_add_mesh(chunk, "Shoulders", _strip_mesh([[-w - 1.2, -w], [w, w + 1.2]],
				ROAD_Y - 0.01, false, first, last), Color("c2b48e"), true)
		_add_mesh(chunk, "EdgeLines", _strip_mesh([[-w + 0.3, -w + 0.45], [w - 0.45, w - 0.3]],
				ROAD_Y + 0.01, false, first, last), Color("f0ece0"), false)
		_add_mesh(chunk, "CenterLine", _strip_mesh([[-0.08, 0.08]], ROAD_Y + 0.01, true, first, last),
				Color("f3d27a"), false)


## Pás podél silnice mezi vzorky `first` a `last`.
## `ranges` = seznam [od, do] bočních offsetů (doprava kladně).
func _strip_mesh(ranges: Array, y: float, dashed: bool, first: int, last: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var n := road_points.size()
	var dist := 0.0
	for i in range(first, last):
		var j := (i + 1) % n
		var pa := road_points[i]
		var pb := road_points[j]
		var seg := pa.distance_to(pb)
		if dashed and (i / 2) % 2 == 1:
			dist += seg
			continue
		var ra := _road_right(i)
		var rb := _road_right(j)
		for r: Array in ranges:
			var o0: float = r[0]
			var o1: float = r[1]
			var a0 := pa + ra * o0
			var a1 := pa + ra * o1
			var b0 := pb + rb * o0
			var b1 := pb + rb * o1
			a0.y = y; a1.y = y; b0.y = y; b1.y = y
			# Pořadí vrcholů je ve směru hodinových ručiček při pohledu shora (líc nahoru).
			st.set_uv(Vector2(1, dist)); st.add_vertex(a1)
			st.set_uv(Vector2(0, dist)); st.add_vertex(a0)
			st.set_uv(Vector2(1, dist + seg)); st.add_vertex(b1)
			st.set_uv(Vector2(0, dist)); st.add_vertex(a0)
			st.set_uv(Vector2(0, dist + seg)); st.add_vertex(b0)
			st.set_uv(Vector2(1, dist + seg)); st.add_vertex(b1)
		dist += seg
	return st.commit()


func _add_mesh(parent: Node, node_name: String, mesh: Mesh, color: Color,
		collide: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = MeshKit.mat(color)
	parent.add_child(mi)
	if collide:
		mi.create_trimesh_collision()
	return mi


func _build_driveway() -> void:
	var house_pos := house_site.origin
	var p0 := road_points[0]
	var dir := Vector3(p0.x - house_pos.x, 0.0, p0.z - house_pos.z)
	var length := dir.length() - road_width * 0.5 - 4.5
	var mid := house_pos + dir.normalized() * (4.5 + length * 0.5 + 0.5)
	mid.y = 0.035
	var drive := MeshKit.box(self, Vector3(3.0, 0.05, length), mid, Color("c2b48e"))
	drive.name = "Driveway"
	drive.basis = house_site.basis


# --- Stromy ------------------------------------------------------------------------

func _scatter_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed + 7
	var firs: Array[Transform3D] = []
	var fir_colors: Array[Color] = []
	var rounds: Array[Transform3D] = []
	var round_colors: Array[Color] = []
	var limit := terrain_half_size * 0.92
	var attempts := 0
	while firs.size() + rounds.size() < tree_count and attempts < tree_count * 6:
		attempts += 1
		var x := rng.randf_range(-limit, limit)
		var z := rng.randf_range(-limit, limit)
		if distance_to_road(x, z) < 12.0 or Vector2(x, z).distance_to(_house_xz) < 22.0:
			continue
		# Stromy tvoří háje, mezi nimi louky.
		if _hill_noise.get_noise_2d(x * 2.3, z * 2.3) < -0.1 and rng.randf() < 0.8:
			continue
		var s := rng.randf_range(0.7, 1.5)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.3), s))
		var t := Transform3D(b, Vector3(x, terrain_height(x, z) - 0.1, z))
		if rng.randf() < 0.6:
			firs.append(t)
			fir_colors.append(Color("3f7d5c").lerp(Color("2c6650"), rng.randf()))
		else:
			rounds.append(t)
			var c := Color("8fbf5f").lerp(Color("6fa356"), rng.randf())
			if rng.randf() < 0.06:
				c = Color("f2b5c8")  # občas kvetoucí strom
			round_colors.append(c)

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.2
	trunk_mesh.bottom_radius = 0.3
	trunk_mesh.height = 2.0
	trunk_mesh.radial_segments = 6
	var all_trees: Array[Transform3D] = []
	all_trees.append_array(firs)
	all_trees.append_array(rounds)
	var trunk_colors: Array[Color] = []
	for i in all_trees.size():
		trunk_colors.append(Color("7a5236"))
	_add_multimesh("Trunks", trunk_mesh, all_trees, trunk_colors, Vector3(0, 1.0, 0))

	var fir_low := CylinderMesh.new()
	fir_low.top_radius = 0.0
	fir_low.bottom_radius = 1.9
	fir_low.height = 3.2
	fir_low.radial_segments = 7
	_add_multimesh("FirsLow", fir_low, firs, fir_colors, Vector3(0, 3.0, 0))
	var fir_top := CylinderMesh.new()
	fir_top.top_radius = 0.0
	fir_top.bottom_radius = 1.3
	fir_top.height = 2.4
	fir_top.radial_segments = 7
	_add_multimesh("FirsTop", fir_top, firs, fir_colors, Vector3(0, 4.7, 0))

	var crown := SphereMesh.new()
	crown.radius = 1.8
	crown.height = 3.2
	crown.radial_segments = 8
	crown.rings = 5
	_add_multimesh("RoundCrowns", crown, rounds, round_colors, Vector3(0, 3.3, 0))


func _add_multimesh(node_name: String, mesh: Mesh, xforms: Array[Transform3D],
		colors: Array[Color], offset: Vector3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var t := xforms[i]
		mm.set_instance_transform(i, Transform3D(t.basis, t.origin + t.basis * offset))
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	mmi.material_override = m
	add_child(mmi)


# --- Lampy ---------------------------------------------------------------------------

func _place_lamps() -> void:
	_lamp_material = MeshKit.unique_mat(Color("ffd59a"), 0.2)
	var pole_color := Color("3b3f52")
	var n := road_points.size()
	var since_last := lamp_spacing * 0.5  # první lampa ne přímo u příjezdové cesty
	for i in n:
		since_last += road_points[i].distance_to(road_points[(i + 1) % n])
		if since_last < lamp_spacing:
			continue
		since_last = 0.0
		var pos := road_points[i] + _road_right(i) * (road_width * 0.5 + 1.8)
		pos.y = 0.0
		var lamp := Node3D.new()
		lamp.name = "Lamp%d" % _lamp_lights.size()
		lamp.position = pos
		add_child(lamp)
		MeshKit.cylinder(lamp, 0.08, 4.5, Vector3(0, 2.25, 0), pole_color, 0.06, 6)
		MeshKit.sphere(lamp, 0.28, Vector3(0, 4.65, 0), Color.WHITE, _lamp_material)
		var light := OmniLight3D.new()
		light.position = Vector3(0, 4.3, 0)
		light.omni_range = 14.0
		light.light_color = Color("ffd59a")
		light.light_energy = 0.0
		light.visible = false
		lamp.add_child(light)
		_lamp_lights.append(light)


## Volá DayNightCycle přes skupinu "night_lights".
func set_night(night: float) -> void:
	for l in _lamp_lights:
		l.light_energy = night * 2.2
		l.visible = night > 0.05
	_lamp_material.emission_energy_multiplier = 0.2 + night * 5.0
