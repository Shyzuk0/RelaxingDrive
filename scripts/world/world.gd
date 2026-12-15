extends Node3D
## Procedurální svět: krajina s kopci, okružní silnice (nekonečná smyčka),
## jezírko, lampy a místo pro dům. Vegetaci sází vegetation.gd, mraky clouds.gd.
## Vše se generuje z `world_seed` – jiný seed = jiná krajina.
##
## Rychlost: výšky a vzdálenost od silnice se spočítají jednou do mřížky
## (_heights, _road_dist) a vše ostatní z ní jen čte. Terén se staví přímo
## z polí (bez SurfaceTool) a kolize je jedna HeightMapShape3D.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Vegetation := preload("res://scripts/world/vegetation.gd")
const Clouds := preload("res://scripts/world/clouds.gd")
const WATER_SHADER := preload("res://shaders/water.gdshader")
const TERRAIN_SHADER := preload("res://shaders/terrain.gdshader")

const ROAD_Y := 0.03
const HOUSE_DISTANCE_FROM_ROAD := 30.0
## Velikost kusu terénu v buňkách a kusu silnice ve vzorcích.
const CHUNK_CELLS := 16
const ROAD_CHUNK_SAMPLES := 30
const LAKE_RADIUS := 42.0
const WATER_Y := -0.7

@export var world_seed := 2026

@export_group("Silnice")
@export var loop_radius := 380.0
## Jak moc se silnice vlní (0 = kruh).
@export_range(0.0, 0.4) var loop_wobble := 0.22
@export var road_width := 7.0
@export var road_samples := 640
@export var lamp_spacing := 55.0

@export_group("Krajina")
@export var terrain_half_size := 704.0
@export var terrain_step := 8.0
@export var hill_height := 24.0

## Body středové čáry silnice (uzavřená smyčka).
var road_points := PackedVector3Array()
## Kam postavit dům (+Z domu míří k silnici) a kam auto.
var house_site := Transform3D.IDENTITY
var car_spawn := Transform3D.IDENTITY
var lake_center := Vector2.ZERO
## Příjezdová cesta: [začátek u domu, konec u silnice] v rovině XZ.
var driveway: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]

var _road_noise := FastNoiseLite.new()
var _hill_noise := FastNoiseLite.new()
var _color_noise := FastNoiseLite.new()
var _house_xz := Vector2.ZERO
var _lamp_lights: Array[OmniLight3D] = []
var _lamp_material: StandardMaterial3D
var _water_material: ShaderMaterial

# Mřížka (side × side bodů) s výškami a vzdáleností od silnice.
var _side := 0
var _heights := PackedFloat32Array()
var _road_dist := PackedFloat32Array()
# Pracovní pole při stavbě kusu terénu.
var _tv := PackedVector3Array()
var _tn := PackedVector3Array()
var _tc := PackedColorArray()


func _ready() -> void:
	add_to_group("night_lights")
	var t0 := Time.get_ticks_msec()
	_setup_noise()
	_build_road_points()
	_compute_sites()
	_compute_grid()
	_build_terrain()
	_build_terrain_collision()
	_build_road()
	_build_driveway()
	_build_lake()
	_place_lamps()
	var veg := Node3D.new()
	veg.name = "Vegetation"
	veg.set_script(Vegetation)
	add_child(veg)
	veg.build(self)
	var clouds := Node3D.new()
	clouds.name = "Clouds"
	clouds.set_script(Clouds)
	add_child(clouds)
	print("Svět vygenerován za %d ms" % (Time.get_ticks_msec() - t0))


# --- Tvar světa ----------------------------------------------------------------

func _setup_noise() -> void:
	_road_noise.seed = world_seed
	_road_noise.frequency = 0.01
	_road_noise.fractal_octaves = 2
	_hill_noise.seed = world_seed + 1
	_hill_noise.frequency = 0.004
	_hill_noise.fractal_octaves = 3
	_color_noise.seed = world_seed + 2
	_color_noise.frequency = 0.015


## Poloměr silnice v daném úhlu (silnice je "zvlněný kruh").
func road_radius_at(angle: float) -> float:
	var n := _road_noise.get_noise_2d(cos(angle) * 150.0, sin(angle) * 150.0)
	return loop_radius * (1.0 + loop_wobble * n * 1.5)


## Přibližná vzdálenost bodu od středu silnice (přesný výpočet, pomalejší).
func distance_to_road(x: float, z: float) -> float:
	return absf(Vector2(x, z).length() - road_radius_at(atan2(z, x)))


## Výška terénu (přesný výpočet). Pro hromadné dotazy použij height_at().
func terrain_height(x: float, z: float) -> float:
	return _height_formula(x, z, distance_to_road(x, z))


func _height_formula(x: float, z: float, d_road: float) -> float:
	var n := _hill_noise.get_noise_2d(x, z) * 0.5 + 0.5
	var h := pow(clampf(n, 0.0, 1.0), 1.6) * hill_height
	var flat := smoothstep(14.0, 60.0, d_road)
	flat *= smoothstep(20.0, 45.0, Vector2(x, z).distance_to(_house_xz))
	h *= flat
	# Jezírko: mělká prohlubeň.
	var d_lake := Vector2(x, z).distance_to(lake_center)
	h = lerpf(h, -2.2, 1.0 - smoothstep(LAKE_RADIUS * 0.75, LAKE_RADIUS * 1.35, d_lake))
	var edge := maxf(absf(x), absf(z))
	h += smoothstep(terrain_half_size * 0.72, terrain_half_size, edge) * 50.0
	return h


## Rychlá výška z předpočítané mřížky (bilineárně).
func height_at(x: float, z: float) -> float:
	return _grid_sample(_heights, x, z)


## Rychlá vzdálenost od silnice z mřížky.
func road_distance_at(x: float, z: float) -> float:
	return _grid_sample(_road_dist, x, z)


func grid_side() -> int:
	return _side


func house_xz() -> Vector2:
	return _house_xz


## Mřížka jako textura pro shadery (true = výšky, false = vzdálenost od silnice).
func make_grid_texture(heights: bool) -> ImageTexture:
	var img := Image.create_from_data(_side, _side, false, Image.FORMAT_RF,
			(_heights if heights else _road_dist).to_byte_array())
	return ImageTexture.create_from_image(img)


func is_near_house(x: float, z: float, radius: float) -> bool:
	return Vector2(x, z).distance_to(_house_xz) < radius


func is_in_lake(x: float, z: float, margin := 0.0) -> bool:
	return Vector2(x, z).distance_to(lake_center) < LAKE_RADIUS * 1.05 + margin


func _grid_sample(arr: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + terrain_half_size) / terrain_step, 0.0, _side - 1.001)
	var fz := clampf((z + terrain_half_size) / terrain_step, 0.0, _side - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * _side + ix
	var a := lerpf(arr[i], arr[i + 1], tx)
	var b := lerpf(arr[i + _side], arr[i + _side + 1], tx)
	return lerpf(a, b, tz)


func _build_road_points() -> void:
	road_points.resize(road_samples)
	for i in road_samples:
		var a := TAU * float(i) / road_samples
		var r := road_radius_at(a)
		road_points[i] = Vector3(cos(a) * r, ROAD_Y, sin(a) * r)


func road_right(i: int) -> Vector3:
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
	var car_pos := p0 + outward * (road_width * 0.5 + 8.0) + facing_road.x * 2.5
	car_pos.y = 0.6
	car_spawn = Transform3D(facing_road, car_pos)
	# Jezírko je uvnitř smyčky, kousek od domu – je vidět přes silnici.
	var a := 0.32
	var r := road_radius_at(a) - 95.0
	lake_center = Vector2(cos(a) * r, sin(a) * r)


func _compute_grid() -> void:
	_side = int(terrain_half_size * 2.0 / terrain_step) + 1
	_heights.resize(_side * _side)
	_road_dist.resize(_side * _side)
	for iz in _side:
		var z := -terrain_half_size + iz * terrain_step
		for ix in _side:
			var x := -terrain_half_size + ix * terrain_step
			var d := distance_to_road(x, z)
			_road_dist[iz * _side + ix] = d
			_heights[iz * _side + ix] = _height_formula(x, z, d)


# --- Terén -----------------------------------------------------------------------

func _build_terrain() -> void:
	# Terén je rozdělený na kusy: kamera nekreslí, co nevidí, a v rendereru
	# Compatibility má každý kus jen pár lamp v dosahu (limit světel na objekt).
	var parent := Node3D.new()
	parent.name = "Terrain"
	add_child(parent)
	var m := ShaderMaterial.new()
	m.shader = TERRAIN_SHADER
	var cells := _side - 1
	for cz in range(0, cells, CHUNK_CELLS):
		for cx in range(0, cells, CHUNK_CELLS):
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cz]
			mi.mesh = _terrain_chunk_mesh(cx, cz, mini(cx + CHUNK_CELLS, cells), mini(cz + CHUNK_CELLS, cells))
			mi.material_override = m
			parent.add_child(mi)


## Jeden kus terénu: každý trojúhelník má vlastní vrcholy a normálu
## (ploché stínování = low-poly vzhled) a barvu podle výšky, sklonu a šumu.
func _terrain_chunk_mesh(x0: int, z0: int, x1: int, z1: int) -> ArrayMesh:
	var tri_count := (x1 - x0) * (z1 - z0) * 2
	# Packed pole se do funkcí předávají kopií, proto jsou to členské proměnné.
	_tv = PackedVector3Array()
	_tn = PackedVector3Array()
	_tc = PackedColorArray()
	_tv.resize(tri_count * 3)
	_tn.resize(tri_count * 3)
	_tc.resize(tri_count * 3)
	var k := 0
	for iz in range(z0, z1):
		for ix in range(x0, x1):
			var v00 := _grid_vertex(ix, iz)
			var v10 := _grid_vertex(ix + 1, iz)
			var v01 := _grid_vertex(ix, iz + 1)
			var v11 := _grid_vertex(ix + 1, iz + 1)
			# Úhlopříčku střídáme, ať terén nevypadá "pruhovaně".
			if (ix + iz) % 2 == 0:
				k = _put_tri(k, v00, v10, v01)
				k = _put_tri(k, v10, v11, v01)
			else:
				k = _put_tri(k, v00, v11, v01)
				k = _put_tri(k, v00, v10, v11)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _tv
	arrays[Mesh.ARRAY_NORMAL] = _tn
	arrays[Mesh.ARRAY_COLOR] = _tc
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _grid_vertex(ix: int, iz: int) -> Vector3:
	return Vector3(-terrain_half_size + ix * terrain_step, _heights[iz * _side + ix],
			-terrain_half_size + iz * terrain_step)


## Zapíše trojúhelník (pořadí po směru hodinových ručiček shora = líc nahoru).
func _put_tri(k: int, a: Vector3, b: Vector3, c: Vector3) -> int:
	var n := (c - a).cross(b - a).normalized()
	var col := _ground_color((a + b + c) / 3.0, n.y)
	_tv[k] = a
	_tv[k + 1] = b
	_tv[k + 2] = c
	for j in 3:
		_tn[k + j] = n
		_tc[k + j] = col
	return k + 3


func _ground_color(p: Vector3, up: float) -> Color:
	var n := clampf(_color_noise.get_noise_2d(p.x, p.z) * 0.5 + 0.5, 0.0, 1.0)
	var c := Color("6fa85f").lerp(Color("a8cc6a"), n)
	# Vyšší místa jsou sušší a světlejší.
	c = c.lerp(Color("d3dc8f"), clampf(p.y / (hill_height * 1.4), 0.0, 1.0) * 0.4)
	# Strmé svahy tmavší, do hlíny.
	c = c.lerp(Color("7d8f55"), clampf((0.97 - up) * 6.0, 0.0, 0.6))
	# Hory na okraji do modrošeda.
	c = c.lerp(Color("9aa6bd"), smoothstep(30.0, 50.0, p.y))
	# Břeh jezírka: písek a tmavší vlhká tráva.
	c = c.lerp(Color("d8c99a"), clampf((-0.2 - p.y) * 1.2, 0.0, 1.0))
	return c


func _build_terrain_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = _side
	hm.map_depth = _side
	# Tvar se škáluje rovnoměrně krokem mřížky, výšky proto dělíme krokem.
	var data := PackedFloat32Array()
	data.resize(_heights.size())
	for i in _heights.size():
		data[i] = _heights[i] / terrain_step
	hm.map_data = data
	shape.shape = hm
	shape.scale = Vector3.ONE * terrain_step
	body.add_child(shape)
	add_child(body)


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
				Color("54586b"))
		_add_mesh(chunk, "Shoulders", _strip_mesh([[-w - 1.2, -w], [w, w + 1.2]],
				ROAD_Y - 0.01, false, first, last), Color("c9b98f"))
		_add_mesh(chunk, "EdgeLines", _strip_mesh([[-w + 0.3, -w + 0.45], [w - 0.45, w - 0.3]],
				ROAD_Y + 0.01, false, first, last), Color("f0ece0"))
		_add_mesh(chunk, "CenterLine", _strip_mesh([[-0.08, 0.08]], ROAD_Y + 0.01, true, first, last),
				Color("f3d27a"))


## Pás podél silnice mezi vzorky `first` a `last`.
## `ranges` = seznam [od, do] bočních offsetů (doprava kladně).
func _strip_mesh(ranges: Array, y: float, dashed: bool, first: int, last: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var n := road_points.size()
	for i in range(first, last):
		if dashed and (i / 2) % 2 == 1:
			continue
		var j := (i + 1) % n
		var pa := road_points[i]
		var pb := road_points[j]
		var ra := road_right(i)
		var rb := road_right(j)
		for r: Array in ranges:
			var o0: float = r[0]
			var o1: float = r[1]
			var a0 := pa + ra * o0
			var a1 := pa + ra * o1
			var b0 := pb + rb * o0
			var b1 := pb + rb * o1
			a0.y = y
			a1.y = y
			b0.y = y
			b1.y = y
			verts.append_array([a1, a0, b1, a0, b0, b1])
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_mesh(parent: Node, node_name: String, mesh: Mesh, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = MeshKit.mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_driveway() -> void:
	var house_pos := house_site.origin
	var p0 := road_points[0]
	var dir := Vector3(p0.x - house_pos.x, 0.0, p0.z - house_pos.z)
	var length := dir.length() - road_width * 0.5 - 4.5
	var mid := house_pos + dir.normalized() * (4.5 + length * 0.5 + 0.5)
	mid.y = 0.02
	var a := house_pos + dir.normalized() * 4.5
	var b := house_pos + dir.normalized() * (5.0 + length)
	driveway = [Vector2(a.x, a.z), Vector2(b.x, b.z)]
	var drive := MeshKit.box(self, Vector3(3.0, 0.04, length), mid, Color("b8a987"))
	drive.name = "Driveway"
	drive.basis = house_site.basis
	drive.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Jezírko -------------------------------------------------------------------------

func _build_lake() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * LAKE_RADIUS * 2.9
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	_water_material = ShaderMaterial.new()
	_water_material.shader = WATER_SHADER
	var water := MeshInstance3D.new()
	water.name = "Lake"
	water.mesh = plane
	water.material_override = _water_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position = Vector3(lake_center.x, WATER_Y, lake_center.y)
	add_child(water)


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
		var right := road_right(i)
		var pos := road_points[i] + right * (road_width * 0.5 + 1.8)
		pos.y = 0.0
		var lamp := Node3D.new()
		lamp.name = "Lamp%d" % _lamp_lights.size()
		lamp.position = pos
		# Rameno lampy míří nad silnici.
		lamp.basis = Basis.looking_at(-right, Vector3.UP)
		add_child(lamp)
		MeshKit.cylinder(lamp, 0.08, 4.6, Vector3(0, 2.3, 0), pole_color, 0.06, 6)
		MeshKit.box(lamp, Vector3(0.08, 0.08, 1.1), Vector3(0, 4.55, -0.5), pole_color)
		MeshKit.cylinder(lamp, 0.22, 0.3, Vector3(0, 4.35, -1.0), Color.WHITE, 0.12, 8, _lamp_material)
		var light := OmniLight3D.new()
		light.position = Vector3(0, 4.0, -1.0)
		light.omni_range = 15.0
		light.omni_attenuation = 1.4
		light.light_color = Color("ffd59a")
		light.light_energy = 0.0
		light.visible = false
		lamp.add_child(light)
		_lamp_lights.append(light)


## Volá DayNightCycle přes skupinu "night_lights".
func set_night(night: float) -> void:
	for l in _lamp_lights:
		l.light_energy = night * 2.4
		l.visible = night > 0.05
	_lamp_material.emission_energy_multiplier = 0.2 + night * 5.0
	_water_material.set_shader_parameter("night", night)
