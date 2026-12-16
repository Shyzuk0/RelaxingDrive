extends Node3D
## Procedurální svět: krajina s kopci, okružní silnice (nekonečná smyčka),
## jezírko, lampy a místo pro dům. Vegetaci sází vegetation.gd, mraky clouds.gd.
## Vše se generuje z `world_seed` – jiný seed = jiná krajina.
##
## Biomy: kolem smyčky se střídají louka (u domu), les, pole s levandulí
## a slunečnicemi, vrchovina a znovu les. Váhy biomů jsou v mřížce
## (_biome) a jako textura je čtou shadery terénu a trávy.
##
## Rychlost: výšky a vzdálenost od silnice se spočítají jednou do mřížky
## (_heights, _road_dist) a vše ostatní z ní jen čte. Terén se staví přímo
## z polí (bez SurfaceTool) a kolize je jedna HeightMapShape3D.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Vegetation := preload("res://scripts/world/vegetation.gd")
const Clouds := preload("res://scripts/world/clouds.gd")
const WeatherFx := preload("res://scripts/world/weather_fx.gd")
const Scenery := preload("res://scripts/world/scenery.gd")
const GasStation := preload("res://scripts/world/gas_station.gd")
const ValleyMist := preload("res://scripts/world/valley_mist.gd")
const LookoutTower := preload("res://scripts/world/lookout_tower.gd")
const Bridge := preload("res://scripts/world/bridge.gd")
const SoundZone := preload("res://scripts/audio/sound_zone.gd")
const WATER_SHADER := preload("res://shaders/water.gdshader")
const TERRAIN_SHADER := preload("res://shaders/terrain.gdshader")
const ROAD_SHADER := preload("res://shaders/road.gdshader")

enum Biome { MEADOW, FOREST, FIELDS, HIGHLAND }
## Úsek smyčky pro každý biom: [úhel středu (rad), biom]. Dům je v úhlu 0.
const BIOME_SECTORS := [
	[0.0, Biome.MEADOW], [1.05, Biome.FOREST], [2.1, Biome.FIELDS],
	[3.15, Biome.HIGHLAND], [4.2, Biome.FOREST], [5.25, Biome.MEADOW],
]
## Jak moc jsou kopce vysoké v jednotlivých biomech.
const BIOME_HILLS := [1.0, 1.25, 0.45, 2.3]

## Výška silnice nad nulou a o kolik je terén pod silnicí propadlý.
## Dost velký rozestup = žádné blikání (z-fighting) ani z kabiny auta.
const ROAD_Y := 0.08
const ROAD_SINK := 0.35
const HOUSE_DISTANCE_FROM_ROAD := 30.0
## Velikost kusu terénu v buňkách a kusu silnice ve vzorcích.
const CHUNK_CELLS := 24  # 192 m – méně draw callů; víc by narazilo na limit 8 světel na objekt
const ROAD_CHUNK_SAMPLES := 30
const LAKE_RADIUS := 42.0
## Do jaké vzdálenosti od silnice se vzdálenost počítá přesně (m).
const EXACT_ROAD_RANGE := 70.0
const WATER_Y := -0.7
## Kopec s rozhlednou: poloměr a výška (hladký "zvon", serpentiny po jeho svahu).
const HILL_RADIUS := 190.0
const HILL_HEIGHT := 30.0
## Kolem jakého úhlu smyčky hledat odbočku (vrchovina je kolem 3.15).
const BRANCH_ANGLE := 3.15
## Řeka: hladina (o kousek pod jezírkem, ať se v ústí nepere), poloviční šířka, dno.
const RIVER_Y := WATER_Y - 0.03
const RIVER_HALF := 6.0
const RIVER_BED := -2.0
## Most přes řeku: o kolik se silnice zvedne nad řekou a na jaké délce.
const BRIDGE_HUMP := 1.1
const BRIDGE_HALF_LEN := 34.0

@export var world_seed := 2026

@export_group("Silnice")
@export var loop_radius := 380.0
## Jak moc se silnice vlní (0 = kruh).
@export_range(0.0, 0.4) var loop_wobble := 0.22
@export var road_width := 7.0
@export var road_samples := 640
@export var lamp_spacing := 70.0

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
## Benzínka u silnice: počátek = střed plochy u kraje silnice, +Z = od silnice,
## +X = podél silnice. Terén kolem je srovnaný.
var gas_station_site := Transform3D.IDENTITY
## Odbočka do hor: serpentiny na kopec s rozhlednou (otevřená cesta, y = výška asfaltu).
var branch_points := PackedVector3Array()
## Rozhledna na vrcholu kopce (+Z = směrem, odkud přijíždí silnice).
var lookout_site := Transform3D.IDENTITY
var _hill_center := Vector2(1e6, 1e6)
## Řeka z hor přes smyčku (most) a přes odbočku (brod) do jezírka.
var river_points := PackedVector3Array()
var bridge_index := -1
var ford_point := Vector2(1e6, 1e6)
var _river_dist := PackedFloat32Array()
## Srovnaná místa (stavby): [Vector2 střed, poloměr rovné plochy].
var _flat_sites: Array = []
## Příjezdová cesta: [začátek u domu, konec u silnice] v rovině XZ.
var driveway: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]

var _road_noise := FastNoiseLite.new()
var _hill_noise := FastNoiseLite.new()
var _biome_noise := FastNoiseLite.new()
var _house_xz := Vector2.ZERO
var _lamp_lights: Array[OmniLight3D] = []
var _lamp_material: StandardMaterial3D
var _water_material: ShaderMaterial

# Mřížka (side × side bodů) s výškami a vzdáleností od silnice.
var _side := 0
var _heights := PackedFloat32Array()
var _road_dist := PackedFloat32Array()
## Výška nejbližší silnice (odbočka do hor stoupá; smyčka je v ROAD_Y).
var _road_y := PackedFloat32Array()
## Váhy biomů v mřížce: r = les, g = pole, b = vrchovina, a = louka.
var _biome := PackedColorArray()
var _noise_tex: NoiseTexture2D


func _ready() -> void:
	add_to_group("night_lights")
	add_to_group("world")
	var t0 := Time.get_ticks_msec()
	_setup_noise()
	_build_road_points()
	_compute_sites()
	_compute_branch()
	_compute_river()
	_compute_grid()
	_build_terrain()
	_build_terrain_collision()
	_build_road()
	_build_driveway()
	_build_lake()
	_build_river()
	_place_lamps()
	var veg := Node3D.new()
	veg.name = "Vegetation"
	veg.set_script(Vegetation)
	add_child(veg)
	veg.build(self)
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	scenery.set_script(Scenery)
	add_child(scenery)
	scenery.build(self)
	var station := Node3D.new()
	station.set_script(GasStation)
	add_child(station)
	station.build(gas_station_site)
	if not branch_points.is_empty():
		# Postavit přesně na terén (mřížka terénu je po 8 m, vrchol se trochu zaobluje).
		lookout_site.origin.y = height_at(lookout_site.origin.x, lookout_site.origin.z)
		var tower := Node3D.new()
		tower.set_script(LookoutTower)
		add_child(tower)
		tower.build(lookout_site)
		_build_branch_sign()
	var mist := Node3D.new()
	mist.set_script(ValleyMist)
	add_child(mist)
	mist.build(self)
	var clouds := Node3D.new()
	clouds.name = "Clouds"
	clouds.set_script(Clouds)
	add_child(clouds)
	var fx := Node3D.new()
	fx.name = "WeatherFx"
	fx.set_script(WeatherFx)
	add_child(fx)
	print("Svět vygenerován za %d ms" % (Time.get_ticks_msec() - t0))


# --- Tvar světa ----------------------------------------------------------------

func _setup_noise() -> void:
	_road_noise.seed = world_seed
	_road_noise.frequency = 0.01
	_road_noise.fractal_octaves = 2
	_hill_noise.seed = world_seed + 1
	_hill_noise.frequency = 0.004
	_hill_noise.fractal_octaves = 3
	_biome_noise.seed = world_seed + 3
	_biome_noise.frequency = 0.003
	_biome_noise.fractal_octaves = 2


## Poloměr silnice v daném úhlu (silnice je "zvlněný kruh").
func road_radius_at(angle: float) -> float:
	var n := _road_noise.get_noise_2d(cos(angle) * 150.0, sin(angle) * 150.0)
	return loop_radius * (1.0 + loop_wobble * n * 1.5)


## Přibližná vzdálenost bodu od středu silnice (přesný výpočet, pomalejší).
func distance_to_road(x: float, z: float) -> float:
	return absf(Vector2(x, z).length() - road_radius_at(atan2(z, x)))


## Výška terénu (přesný výpočet). Pro hromadné dotazy použij height_at().
func terrain_height(x: float, z: float) -> float:
	return _height_formula(x, z, distance_to_road(x, z), biome_weights(x, z))


## Váhy biomů v bodě (přesný výpočet): r = les, g = pole, b = vrchovina, a = louka.
func biome_weights(x: float, z: float) -> Color:
	var a := atan2(z, x) + _biome_noise.get_noise_2d(x, z) * 0.55
	var w := [0.0, 0.0, 0.0, 0.0]
	var total := 0.0
	for sector: Array in BIOME_SECTORS:
		var d := absf(angle_difference(a, sector[0]))
		var k := clampf(1.0 - (d - 0.28) / 0.5, 0.0, 1.0)
		w[sector[1]] += k
		total += k
	# U domu vždycky louka.
	var home := 1.0 - smoothstep(60.0, 130.0, Vector2(x, z).distance_to(_house_xz))
	var c := Color(w[Biome.FOREST], w[Biome.FIELDS], w[Biome.HIGHLAND], w[Biome.MEADOW]) / maxf(total, 0.001)
	return c.lerp(Color(0, 0, 0, 1), home)


## Rychlé váhy biomů z mřížky.
func biome_weights_at(x: float, z: float) -> Color:
	var fx := clampf((x + terrain_half_size) / terrain_step, 0.0, _side - 1.001)
	var fz := clampf((z + terrain_half_size) / terrain_step, 0.0, _side - 1.001)
	var i := int(fz) * _side + int(fx)
	var a := _biome[i].lerp(_biome[i + 1], fx - int(fx))
	var b := _biome[i + _side].lerp(_biome[i + _side + 1], fx - int(fx))
	return a.lerp(b, fz - int(fz))


## Převládající biom v bodě (Biome.*).
func biome_id_at(x: float, z: float) -> int:
	var w := biome_weights_at(x, z)
	var best := Biome.MEADOW
	var v := w.a
	for pair in [[w.r, Biome.FOREST], [w.g, Biome.FIELDS], [w.b, Biome.HIGHLAND]]:
		if pair[0] > v:
			v = pair[0]
			best = pair[1]
	return best


## Název místa pro zvuky a jiné systémy: "meadow", "forest", "field",
## "mountain" nebo "lake".
func biome_at(x: float, z: float) -> String:
	if is_in_lake(x, z, 10.0):
		return "lake"
	return ["meadow", "forest", "field", "mountain"][biome_id_at(x, z)]


func _height_formula(x: float, z: float, d_road: float, bw := Color(0, 0, 0, 1),
		road_y := ROAD_Y, d_river := EXACT_ROAD_RANGE) -> float:
	var n := _hill_noise.get_noise_2d(x, z) * 0.5 + 0.5
	var hills: float = bw.a * BIOME_HILLS[0] + bw.r * BIOME_HILLS[1] + bw.g * BIOME_HILLS[2] \
			+ bw.b * BIOME_HILLS[3]
	var h := pow(clampf(n, 0.0, 1.0), 1.6) * hill_height * hills
	# Vrchovina: ostřejší hřebeny.
	if bw.b > 0.01:
		var ridge := 1.0 - absf(_hill_noise.get_noise_2d(x * 2.1 + 300.0, z * 2.1))
		h += pow(ridge, 3.0) * 14.0 * bw.b
	var flat := smoothstep(14.0, 60.0 + 50.0 * bw.b, d_road)
	flat *= smoothstep(20.0, 45.0, Vector2(x, z).distance_to(_house_xz))
	var in_site := 0.0
	for site: Array in _flat_sites:
		var r: float = site[1]
		var ds := Vector2(x, z).distance_to(site[0])
		flat *= smoothstep(r, r * 1.9, ds)
		in_site = maxf(in_site, 1.0 - smoothstep(r, r * 1.2, ds))
	# Řeka teče rovným údolím.
	flat *= smoothstep(RIVER_HALF + 4.0, RIVER_HALF + 45.0, d_river)
	h *= flat
	# Kopec s rozhlednou má být nejvyšší v okolí: přírodní kopce kolem něj ztlumíme.
	var r_hill := Vector2(x, z).distance_to(_hill_center)
	h *= lerpf(0.25, 1.0, smoothstep(HILL_RADIUS * 0.6, HILL_RADIUS * 1.3, r_hill))
	h += hill_at(x, z)
	# U silnice terén převezme její výšku (odbočka do hor stoupá), ať asfalt nezapadne do svahu.
	h = lerpf(h, road_y - ROAD_Y, 1.0 - smoothstep(road_width * 0.5 + 3.0, road_width * 0.5 + 12.0, d_road))
	# Koryto řeky (vyhraje i nad silnicí: pod mostem teče voda, přes brod jede auto po asfaltu).
	if d_river < EXACT_ROAD_RANGE - 1.0:
		var bank := lerpf(RIVER_BED, 0.2, smoothstep(RIVER_HALF - 3.0, RIVER_HALF + 5.0, d_river)) \
				+ maxf(d_river - RIVER_HALF - 5.0, 0.0) * 0.3
		h = minf(h, bank)
	# Pod silnicí terén propadneme, ať se s ní nikdy nepere o hloubku.
	# U staveb (benzínka) jen pod asfaltem a krajnicí, ať betonová plocha nevisí nad dírou.
	var sink := 1.0 - smoothstep(road_width * 0.5 + 2.0, 10.0, d_road)
	var sink_site := 1.0 - smoothstep(road_width * 0.5 + 1.0, road_width * 0.5 + 1.8, d_road)
	h -= ROAD_SINK * lerpf(sink, sink_site, in_site)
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


## Textura s váhami biomů pro shadery (r les, g pole, b vrchovina, a louka).
func make_biome_texture() -> ImageTexture:
	var img := Image.create(_side, _side, false, Image.FORMAT_RGBA8)
	for iz in _side:
		for ix in _side:
			img.set_pixel(ix, iz, _biome[iz * _side + ix])
	return ImageTexture.create_from_image(img)


## Sdílená šumová textura (barevné skvrny terénu a trávy).
func noise_texture() -> NoiseTexture2D:
	if _noise_tex == null:
		var n := FastNoiseLite.new()
		n.seed = world_seed + 11
		n.frequency = 0.02
		n.fractal_octaves = 3
		_noise_tex = NoiseTexture2D.new()
		_noise_tex.width = 256
		_noise_tex.height = 256
		_noise_tex.seamless = true
		_noise_tex.generate_mipmaps = true
		_noise_tex.noise = n
	return _noise_tex


## Mřížka jako textura pro shadery (true = výšky, false = vzdálenost od silnice).
func make_grid_texture(heights: bool) -> ImageTexture:
	var img := Image.create_from_data(_side, _side, false, Image.FORMAT_RF,
			(_heights if heights else _road_dist).to_byte_array())
	return ImageTexture.create_from_image(img)


## Blízko domu nebo jiné stavby (benzínka…)? Stromy, kameny a místa
## k objevení se tam nesází. U staveb se k `radius` přičte jejich velikost.
func is_near_house(x: float, z: float, radius: float) -> bool:
	if Vector2(x, z).distance_to(_house_xz) < radius:
		return true
	return is_near_site(x, z, radius * 0.5)


func is_near_site(x: float, z: float, margin := 0.0) -> bool:
	for site: Array in _flat_sites:
		if Vector2(x, z).distance_to(site[0]) < float(site[1]) + margin:
			return true
	return false


## Stavby jako vec3(x, z, poloměr) pro masku trávy (max 4).
func clear_sites() -> PackedVector3Array:
	var out := PackedVector3Array()
	for site: Array in _flat_sites:
		var c: Vector2 = site[0]
		out.append(Vector3(c.x, c.y, float(site[1]) * 0.75))
	while out.size() < 4:
		out.append(Vector3(1e6, 1e6, 0.0))
	return out


func is_in_lake(x: float, z: float, margin := 0.0) -> bool:
	if Vector2(x, z).distance_to(lake_center) < LAKE_RADIUS * 1.05 + margin:
		return true
	return not _river_dist.is_empty() and _grid_sample(_river_dist, x, z) < RIVER_HALF + 3.0 + margin


## Vzdálenost od středu řeky (z mřížky, do 70 m).
func river_distance_at(x: float, z: float) -> float:
	return _grid_sample(_river_dist, x, z)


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
	# Benzínka: na louce na druhé straně smyčky (asi 5 minut jízdy od domu).
	var n := road_points.size()
	var gi := int(round(5.55 / TAU * n)) % n
	var gp := road_points[gi]
	var right := road_right(gi)
	var out_dir := Vector3(gp.x, 0, gp.z).normalized()
	if right.dot(out_dir) < 0.0:
		right = -right
	var along := right.cross(Vector3.UP).normalized()
	var origin := gp + right * (road_width * 0.5 + 1.2)
	origin.y = 0.0  # beton benzínky má horní hranu 0.1 m, silnice 0.08 m
	gas_station_site = Transform3D(Basis(along, Vector3.UP, right), origin)
	_flat_sites.append([Vector2(origin.x, origin.z) + Vector2(right.x, right.z) * 11.0, 24.0])


## Výška kopce s rozhlednou v bodě (hladký zvon, mimo kopec 0).
func hill_at(x: float, z: float) -> float:
	var r := Vector2(x, z).distance_to(_hill_center) / HILL_RADIUS
	if r >= 1.0:
		return 0.0
	return HILL_HEIGHT * 0.5 * (1.0 + cos(PI * r))


## Odbočka ze smyčky do vrchoviny: serpentiny po svahu kopce až k rozhledně.
## Výška silnice = výška kopce, takže terén a silnice k sobě sedí samy.
func _compute_branch() -> void:
	var n := road_points.size()
	# Ve vrchovině najdi místo, kde se smyčka nejvíc stáčí dovnitř – odtud se
	# smyčka od kopce vzdaluje a serpentiny se jí nedotknou.
	var ji := 0
	var best := INF
	for k in 41:
		var ang := BRANCH_ANGLE + lerpf(-0.45, 0.45, k / 40.0)
		var idx := int(round(fposmod(ang, TAU) / TAU * n)) % n
		var rr := Vector2(road_points[idx].x, road_points[idx].z).length()
		if rr < best:
			best = rr
			ji = idx
	var jp := road_points[ji]
	var j2 := Vector2(jp.x, jp.z)
	var inward := -j2.normalized()  # dovnitř smyčky
	_hill_center = j2 + inward * (HILL_RADIUS + 55.0)
	# Serpentiny nesmí křížit smyčku: když se k ní přiblíží, zmenšíme je.
	var scale := 1.0
	var coarse: Array[Vector2] = []
	for _try in 8:
		coarse = _branch_coarse(j2, inward, scale)
		var ok := true
		for i in range(2, coarse.size()):
			if distance_to_road(coarse[i].x, coarse[i].y) < 40.0:
				ok = false
				break
		if ok:
			break
		scale *= 0.9
	# Zaoblení zatáček (Chaikin), první a poslední bod zůstanou.
	for _it in 4:
		var sm: Array[Vector2] = [coarse[0]]
		for i in coarse.size() - 1:
			var a: Vector2 = coarse[i]
			var b: Vector2 = coarse[i + 1]
			if i > 0:
				sm.append(a.lerp(b, 0.25))
			if i < coarse.size() - 2:
				sm.append(a.lerp(b, 0.75))
		sm.append(coarse[coarse.size() - 1])
		coarse = sm
	# Rovnoměrné vzorky po ~4 m, výška podle kopce.
	var pts := PackedVector3Array()
	var acc := 0.0
	pts.append(Vector3(coarse[0].x, ROAD_Y + 0.004, coarse[0].y))
	for i in range(1, coarse.size()):
		var a: Vector2 = coarse[i - 1]
		var b: Vector2 = coarse[i]
		var seg := a.distance_to(b)
		var d := 4.0 - acc
		while d <= seg:
			var p := a.lerp(b, d / seg)
			pts.append(Vector3(p.x, ROAD_Y + hill_at(p.x, p.y), p.y))
			d += 4.0
		acc = seg - (d - 4.0)
	var last: Vector2 = coarse[coarse.size() - 1]
	if Vector2(pts[pts.size() - 1].x, pts[pts.size() - 1].z).distance_to(last) < 1.5:
		pts.remove_at(pts.size() - 1)  # žádný mini úsek na konci
	pts.append(Vector3(last.x, ROAD_Y + hill_at(last.x, last.y), last.y))
	# Vyhladit výšku (klouzavý průměr ±24 m), ať vracečky nejsou prudké.
	# Terén pod silnicí si výšku silnice převezme (_road_y), takže k sobě sedí.
	var smooth := pts.duplicate()
	for i in range(1, pts.size()):
		var sum := 0.0
		var cnt := 0
		for k in range(maxi(i - 6, 0), mini(i + 7, pts.size())):
			sum += pts[k].y
			cnt += 1
		smooth[i].y = maxf(sum / cnt, ROAD_Y + 0.004)
	branch_points = smooth
	# Rozhledna kousek za koncem silnice, na rovném temeni.
	var top := _hill_center + inward * 2.0
	var facing := Basis.looking_at(Vector3(inward.x, 0.0, inward.y), Vector3.UP)  # +Z k silnici
	lookout_site = Transform3D(facing, Vector3(top.x, HILL_HEIGHT, top.y))
	_flat_sites.append([top, 12.0])


## Hrubé body odbočky: rovně od smyčky, pak serpentiny – oblouky kolem kopce
## (stoupají pozvolna), na koncích vracečky (krok dovnitř o 2× poloměr zatáčky).
func _branch_coarse(j2: Vector2, inward: Vector2, scale: float) -> Array[Vector2]:
	var w := road_width * 0.5
	var coarse: Array[Vector2] = [j2 + inward * w, j2 + inward * (w + 18.0), j2 + inward * 45.0]
	var axis := -inward  # od středu kopce k odbočce
	var legs := 5
	var theta := 0.95 * scale
	var hairpin := 22.0
	var r := HILL_RADIUS * 0.85 * scale
	var leg_drop := (r - 24.0 - hairpin * (legs - 1)) / legs
	for k in legs:
		var dir := 1.0 if k % 2 == 0 else -1.0
		var steps := 12
		for st in steps + 1:
			var a := lerpf(theta * dir, -theta * dir, float(st) / steps)
			var rr := r - leg_drop * float(st) / steps
			coarse.append(_hill_center + axis.rotated(a) * rr)
		r -= leg_drop
		if k < legs - 1:
			r -= hairpin
	coarse.append(_hill_center + axis * 10.0)
	return coarse


## Řeka: z hor za smyčkou přes smyčku (most), přes začátek odbočky (brod) a kolem
## kopce do jezírka. Zvedne smyčku nad řekou (most) a sníží odbočku k hladině (brod).
func _compute_river() -> void:
	if branch_points.size() < 10:
		return
	var b0 := Vector2(branch_points[0].x, branch_points[0].z)
	var inward := -b0.normalized()
	var side := Vector2(-inward.y, inward.x)
	var aj := atan2(b0.y, b0.x)
	var ab := aj + 0.4
	var dir_b := Vector2(cos(ab), sin(ab))
	var rl := road_radius_at(ab)
	ford_point = b0 + inward * 30.0
	# Strana brodu, ze které řeka přitéká (k mostu).
	var toward_bridge := side if side.dot(dir_b * rl - b0) > 0.0 else -side
	var coarse: Array[Vector2] = [
		dir_b * minf(rl + 230.0, terrain_half_size * 0.9),
		dir_b * (rl + 70.0),
		dir_b * (rl - 60.0),
		ford_point + toward_bridge * 45.0,
		ford_point,
		ford_point - toward_bridge * 45.0,
	]
	# Kolem kopce (ne blíž než jeho okraj) směrem k jezírku.
	var la := atan2(lake_center.y, lake_center.x)
	var step := -0.3 if angle_difference(aj, la) < 0.0 else 0.3
	var a := aj + step
	var guard := 0
	while absf(angle_difference(a, la)) > 0.45 and guard < 30:
		var p := Vector2(cos(a), sin(a)) * (road_radius_at(a) - 90.0)
		var to_hill := p - _hill_center
		if to_hill.length() < HILL_RADIUS + 30.0:
			p = _hill_center + to_hill.normalized() * (HILL_RADIUS + 30.0)
		coarse.append(p)
		a += step
		guard += 1
	coarse.append(lake_center)
	for _it in 3:
		var sm: Array[Vector2] = [coarse[0]]
		for i in coarse.size() - 1:
			sm.append(coarse[i].lerp(coarse[i + 1], 0.25))
			sm.append(coarse[i].lerp(coarse[i + 1], 0.75))
		sm.append(coarse[coarse.size() - 1])
		coarse = sm
	var pts := PackedVector3Array()
	for i in coarse.size() - 1:
		var seg := coarse[i].distance_to(coarse[i + 1])
		var cnt := maxi(int(seg / 6.0), 1)
		for k in cnt:
			var p := coarse[i].lerp(coarse[i + 1], float(k) / cnt)
			pts.append(Vector3(p.x, RIVER_Y, p.y))
	var last := coarse[coarse.size() - 1]
	pts.append(Vector3(last.x, RIVER_Y, last.y))
	river_points = pts
	# Most: nejbližší bod smyčky k řece, silnice se nad ní zvedne.
	var n := road_points.size()
	var best := INF
	for i in n:
		var rp := Vector2(road_points[i].x, road_points[i].z)
		if rp.distance_to(dir_b * rl) > 120.0:
			continue
		for k in pts.size() - 1:
			var d := rp.distance_to(Geometry2D.get_closest_point_to_segment(rp,
					Vector2(pts[k].x, pts[k].z), Vector2(pts[k + 1].x, pts[k + 1].z)))
			if d < best:
				best = d
				bridge_index = i
	var lengths := _path_lengths(road_points, true)
	var total := lengths[n]
	for i in n:
		var d := absf(lengths[i] - lengths[bridge_index])
		d = minf(d, total - d)
		if d < BRIDGE_HALF_LEN:
			road_points[i].y = ROAD_Y + BRIDGE_HUMP * 0.5 * (1.0 + cos(PI * d / BRIDGE_HALF_LEN))
	# Brod: odbočka klesne pod hladinu (asi 15 cm vody nad asfaltem).
	var ford_y := RIVER_Y - 0.15
	for i in branch_points.size():
		var d := Vector2(branch_points[i].x, branch_points[i].z).distance_to(ford_point)
		var wgt := 1.0 - smoothstep(RIVER_HALF + 1.0, RIVER_HALF + 16.0, d)
		branch_points[i].y = lerpf(branch_points[i].y, ford_y, wgt)


## Dřevěný ukazatel u odbočky do hor ("Rozhledna"), čitelný z obou směrů smyčky.
func _build_branch_sign() -> void:
	var b0 := branch_points[0]
	var inward := (branch_points[4] - b0)
	inward.y = 0.0
	inward = inward.normalized()
	var side := inward.cross(Vector3.UP).normalized()
	var sign := Node3D.new()
	sign.name = "BranchSign"
	sign.position = Vector3(b0.x, 0.0, b0.z) + inward * 3.0 + side * (road_width * 0.5 + 3.0)
	sign.basis = Basis(inward, Vector3.UP, side)  # deska kolmo ke smyčce
	add_child(sign)
	var wood := Color("8a6446")
	MeshKit.box(sign, Vector3(0.14, 2.2, 0.14), Vector3(0, 1.1, 0), Color("6b4c34"))
	MeshKit.box(sign, Vector3(1.9, 0.5, 0.08), Vector3(0.35, 1.9, 0), wood)
	MeshKit.solid_box(sign, Vector3(0.2, 2.2, 0.2), Vector3(0, 1.1, 0))
	for s in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "Rozhledna  →" if s > 0.0 else "←  Rozhledna"
		l.font_size = 64
		l.pixel_size = 0.005
		l.modulate = Color("f4ead2")
		l.outline_size = 0
		l.position = Vector3(0.35, 1.9, 0.05 * s)
		l.rotation.y = 0.0 if s > 0.0 else PI
		sign.add_child(l)


func _compute_grid() -> void:
	_side = int(terrain_half_size * 2.0 / terrain_step) + 1
	_heights.resize(_side * _side)
	_road_dist.resize(_side * _side)
	_road_y.resize(_side * _side)
	_road_y.fill(ROAD_Y)
	_river_dist.resize(_side * _side)
	_river_dist.fill(EXACT_ROAD_RANGE)
	_biome.resize(_side * _side)
	# Vzdálenost od silnice: daleko stačí odhad podle poloměru, blízko silnice
	# ji spočítáme přesně od úseček (v ostrých zatáčkách se odhad plete).
	for iz in _side:
		var z := -terrain_half_size + iz * terrain_step
		for ix in _side:
			var x := -terrain_half_size + ix * terrain_step
			_road_dist[iz * _side + ix] = maxf(distance_to_road(x, z), EXACT_ROAD_RANGE)
	_exact_road_distances()
	_exact_river_distances()
	for iz in _side:
		var z := -terrain_half_size + iz * terrain_step
		for ix in _side:
			var x := -terrain_half_size + ix * terrain_step
			var i := iz * _side + ix
			var bw := biome_weights(x, z)
			_biome[i] = bw
			_heights[i] = _height_formula(x, z, _road_dist[i], bw, _road_y[i], _river_dist[i])


func _exact_road_distances() -> void:
	_exact_path_distances(road_points, true)
	if branch_points.size() > 1:
		_exact_path_distances(branch_points, false)


func _exact_river_distances() -> void:
	var reach := int(ceil(EXACT_ROAD_RANGE / terrain_step)) + 1
	for i in river_points.size() - 1:
		var a := Vector2(river_points[i].x, river_points[i].z)
		var b := Vector2(river_points[i + 1].x, river_points[i + 1].z)
		var cx := int(round((a.x + terrain_half_size) / terrain_step))
		var cz := int(round((a.y + terrain_half_size) / terrain_step))
		for iz in range(maxi(cz - reach, 0), mini(cz + reach + 1, _side)):
			var z := -terrain_half_size + iz * terrain_step
			for ix in range(maxi(cx - reach, 0), mini(cx + reach + 1, _side)):
				var p := Vector2(-terrain_half_size + ix * terrain_step, z)
				var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				var k := iz * _side + ix
				if d < _river_dist[k]:
					_river_dist[k] = d


func _exact_path_distances(pts: PackedVector3Array, closed: bool) -> void:
	var n := pts.size() if closed else pts.size() - 1
	var count := pts.size()
	var reach := int(ceil(EXACT_ROAD_RANGE / terrain_step)) + 1
	for i in n:
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[(i + 1) % count].x, pts[(i + 1) % count].z)
		var cx := int(round((a.x + terrain_half_size) / terrain_step))
		var cz := int(round((a.y + terrain_half_size) / terrain_step))
		for iz in range(maxi(cz - reach, 0), mini(cz + reach + 1, _side)):
			var z := -terrain_half_size + iz * terrain_step
			for ix in range(maxi(cx - reach, 0), mini(cx + reach + 1, _side)):
				var p := Vector2(-terrain_half_size + ix * terrain_step, z)
				var q := Geometry2D.get_closest_point_to_segment(p, a, b)
				var d := p.distance_to(q)
				var k := iz * _side + ix
				if d < _road_dist[k]:
					_road_dist[k] = d
					var seg := a.distance_to(b)
					var t := a.distance_to(q) / seg if seg > 0.001 else 0.0
					_road_y[k] = lerpf(pts[i].y, pts[(i + 1) % count].y, t)


# --- Terén -----------------------------------------------------------------------

func _build_terrain() -> void:
	# Terén je rozdělený na kusy: kamera nekreslí, co nevidí, a v rendereru
	# Compatibility má každý kus jen pár lamp v dosahu (limit světel na objekt).
	var parent := Node3D.new()
	parent.name = "Terrain"
	add_child(parent)
	var m := ShaderMaterial.new()
	m.shader = TERRAIN_SHADER
	m.set_shader_parameter("biome_map", make_biome_texture())
	m.set_shader_parameter("road_map", make_grid_texture(false))
	m.set_shader_parameter("noise_tex", noise_texture())
	m.set_shader_parameter("terrain_half_size", terrain_half_size)
	m.set_shader_parameter("grid_side", float(_side))
	var cells := _side - 1
	for cz in range(0, cells, CHUNK_CELLS):
		for cx in range(0, cells, CHUNK_CELLS):
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cz]
			mi.mesh = _terrain_chunk_mesh(cx, cz, mini(cx + CHUNK_CELLS, cells), mini(cz + CHUNK_CELLS, cells))
			mi.material_override = m
			# Terén stíny nevrhá (kopce jsou mimo dosah stínů a byl by to druhý průchod navíc).
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)


## Jeden kus terénu: sdílené vrcholy s hladkými normálami (měkký, "malovaný"
## vzhled). Barvu dopočítá shader podle biomu, výšky a sklonu.
func _terrain_chunk_mesh(x0: int, z0: int, x1: int, z1: int) -> ArrayMesh:
	var w := x1 - x0 + 1
	var d := z1 - z0 + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	verts.resize(w * d)
	normals.resize(w * d)
	var k := 0
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			verts[k] = Vector3(-terrain_half_size + ix * terrain_step, _heights[iz * _side + ix],
					-terrain_half_size + iz * terrain_step)
			normals[k] = _grid_normal(ix, iz)
			k += 1
	indices.resize((w - 1) * (d - 1) * 6)
	k = 0
	for jz in d - 1:
		for jx in w - 1:
			var i00 := jz * w + jx
			var i10 := i00 + 1
			var i01 := i00 + w
			var i11 := i01 + 1
			# Úhlopříčku střídáme, ať terén nevypadá "pruhovaně".
			if (jx + jz + x0 + z0) % 2 == 0:
				indices[k] = i00; indices[k + 1] = i10; indices[k + 2] = i01
				indices[k + 3] = i10; indices[k + 4] = i11; indices[k + 5] = i01
			else:
				indices[k] = i00; indices[k + 1] = i11; indices[k + 2] = i01
				indices[k + 3] = i00; indices[k + 4] = i10; indices[k + 5] = i11
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Hladká normála z okolních výšek mřížky.
func _grid_normal(ix: int, iz: int) -> Vector3:
	var l := _heights[iz * _side + maxi(ix - 1, 0)]
	var r := _heights[iz * _side + mini(ix + 1, _side - 1)]
	var b := _heights[maxi(iz - 1, 0) * _side + ix]
	var f := _heights[mini(iz + 1, _side - 1) * _side + ix]
	return Vector3(l - r, 2.0 * terrain_step, b - f).normalized()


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
	_build_road_path("Road", road_points, true)
	if branch_points.size() > 1:
		_build_road_path("BranchRoad", branch_points, false)


## Postaví silnici podél cesty `pts` (y bodů = výška asfaltu) po kusech:
## asfalt (s čarami ve shaderu), krajnice, šikmé okraje do terénu a kolize,
## takže auto jede přesně po asfaltu, ne po terénu pod ním.
func _build_road_path(node_name: String, pts: PackedVector3Array, closed: bool) -> void:
	var w := road_width * 0.5
	var parent := Node3D.new()
	parent.name = node_name
	add_child(parent)
	var lengths := _path_lengths(pts, closed)
	var n := pts.size() if closed else pts.size() - 1
	var skirt := -(ROAD_Y + ROAD_SINK + 0.25)
	for first in range(0, n, ROAD_CHUNK_SAMPLES):
		var last := mini(first + ROAD_CHUNK_SAMPLES, n)
		var chunk := Node3D.new()
		chunk.name = "RoadChunk_%d" % first
		parent.add_child(chunk)
		var asphalt := _strip_mesh(pts, closed, lengths, [[-w, w]], [0.0, 0.0], first, last)
		var shoulders := _strip_mesh(pts, closed, lengths, [[-w - 1.2, -w], [w, w + 1.2]],
				[-0.005, -0.005], first, last)
		var skirts := _strip_mesh(pts, closed, lengths, [[-w - 2.4, -w - 1.2], [w + 1.2, w + 2.4]],
				[skirt, -0.005], first, last)
		_add_mesh(chunk, "Asphalt", asphalt, _road_mat("asphalt"))
		# Krajnice a okraje mají stejný materiál → jeden mesh (o draw call míň na kus).
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(shoulders, 0, Transform3D.IDENTITY)
		st.append_from(skirts, 0, Transform3D.IDENTITY)
		_add_mesh(chunk, "Shoulders", st.commit(), _road_mat("shoulder"))
		var faces := PackedVector3Array()
		for m: ArrayMesh in [asphalt, shoulders, skirts]:
			faces.append_array(m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		var body := StaticBody3D.new()
		body.name = "Collision"
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		chunk.add_child(body)


static func _path_lengths(pts: PackedVector3Array, closed: bool) -> PackedFloat32Array:
	var n := pts.size()
	var out := PackedFloat32Array()
	out.resize(n + 1)
	out[0] = 0.0
	for i in n:
		var j := (i + 1) % n if closed else mini(i + 1, n - 1)
		out[i + 1] = out[i] + pts[i].distance_to(pts[j])
	return out


static func _path_right(pts: PackedVector3Array, i: int, closed: bool) -> Vector3:
	var n := pts.size()
	var a: Vector3
	var b: Vector3
	if closed:
		a = pts[(i - 1 + n) % n]
		b = pts[(i + 1) % n]
	else:
		a = pts[maxi(i - 1, 0)]
		b = pts[mini(i + 1, n - 1)]
	var t := b - a
	t.y = 0.0
	return t.normalized().cross(Vector3.UP).normalized()


var _road_mats := {}


## Materiály silnice (sdílené všemi kusy).
func _road_mat(kind: String) -> ShaderMaterial:
	if _road_mats.has(kind):
		return _road_mats[kind]
	var spec: Array = {
		"asphalt": [Color("4d5160"), 0.04, 1.0],
		"shoulder": [Color("bfae86"), 0.85, 0.6],
	}[kind]
	var m := ShaderMaterial.new()
	m.shader = ROAD_SHADER
	m.set_shader_parameter("base_color", spec[0])
	m.set_shader_parameter("snow_amount", spec[1])
	m.set_shader_parameter("wet_amount", spec[2])
	m.set_shader_parameter("noise_tex", noise_texture())
	m.set_shader_parameter("lines", kind == "asphalt")
	m.set_shader_parameter("half_width", road_width * 0.5)
	_road_mats[kind] = m
	return m


## Pás podél cesty `pts` mezi vzorky `first` a `last`.
## `ranges` = seznam [od, do] bočních offsetů (doprava kladně), `offsets` = výška
## vnějšího a vnitřního okraje pásu vůči bodu cesty (pro šikmé okraje).
## UV.x = boční offset v metrech, UV.y = vzdálenost podél silnice (pro čáry).
func _strip_mesh(pts: PackedVector3Array, closed: bool, lengths: PackedFloat32Array,
		ranges: Array, offsets: Array, first: int, last: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var n := pts.size()
	for i in range(first, last):
		var j := (i + 1) % n
		var pa := pts[i]
		var pb := pts[j]
		var ra := _path_right(pts, i, closed)
		var rb := _path_right(pts, j, closed)
		var va := lengths[i]
		var vb := lengths[i + 1]
		for r: Array in ranges:
			var o0: float = r[0]
			var o1: float = r[1]
			# Vnitřní okraj (blíž ke středu) má offsets[1], vnější offsets[0].
			var inner_first := absf(o0) < absf(o1)
			var y0: float = offsets[1] if inner_first else offsets[0]
			var y1: float = offsets[0] if inner_first else offsets[1]
			var a0 := pa + ra * o0 + Vector3(0, y0, 0)
			var a1 := pa + ra * o1 + Vector3(0, y1, 0)
			var b0 := pb + rb * o0 + Vector3(0, y0, 0)
			var b1 := pb + rb * o1 + Vector3(0, y1, 0)
			verts.append_array([a1, a0, b1, a0, b0, b1])
			uvs.append_array([Vector2(o1, va), Vector2(o0, va), Vector2(o1, vb),
					Vector2(o0, va), Vector2(o0, vb), Vector2(o1, vb)])
			var nrm := (b1 - a1).cross(a0 - a1).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			for k in 6:
				normals.append(nrm)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_mesh(parent: Node, node_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_driveway() -> void:
	var house_pos := house_site.origin
	var p0 := road_points[0]
	var dir := Vector3(p0.x - house_pos.x, 0.0, p0.z - house_pos.z)
	var length := dir.length() - road_width * 0.5 - 4.5
	var mid := house_pos + dir.normalized() * (4.5 + length * 0.5 + 0.5)
	mid.y = 0.04
	var a := house_pos + dir.normalized() * 4.5
	var b := house_pos + dir.normalized() * (5.0 + length)
	driveway = [Vector2(a.x, a.z), Vector2(b.x, b.z)]
	var drive := MeshKit.box(self, Vector3(3.0, 0.16, length), mid, Color("b8a987"),
			_road_mat("shoulder"))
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


func _build_river() -> void:
	if river_points.size() < 2:
		return
	var parent := Node3D.new()
	parent.name = "River"
	add_child(parent)
	var lengths := _path_lengths(river_points, false)
	var n := river_points.size() - 1
	var w := RIVER_HALF + 1.5
	for first in range(0, n, 40):
		var last := mini(first + 40, n)
		var m := _strip_mesh(river_points, false, lengths, [[-w, w]], [0.0, 0.0], first, last)
		var mi := _add_mesh(parent, "Water_%d" % first, m, _water_material)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Šumění vody podél řeky (Ambience si zóny najde samo).
	for i in range(0, river_points.size(), 10):
		var zone := Node3D.new()
		zone.set_script(SoundZone)
		zone.set("kind", "stream")
		zone.set("radius", 45.0)
		zone.position = river_points[i]
		parent.add_child(zone)
	if bridge_index >= 0:
		var bridge := Node3D.new()
		bridge.set_script(Bridge)
		add_child(bridge)
		bridge.build(self)


# --- Lampy ---------------------------------------------------------------------------

func _place_lamps() -> void:
	_lamp_material = MeshKit.unique_mat(Color("ffd59a"), 0.2)
	var lamp_mesh := _lamp_mesh(MeshKit.mat(Color("2f3d3a")))
	var n := road_points.size()
	var since_last := lamp_spacing * 0.5  # první lampa ne přímo u příjezdové cesty
	for i in n:
		since_last += road_points[i].distance_to(road_points[(i + 1) % n])
		if since_last < lamp_spacing:
			continue
		var right := road_right(i)
		var pos := road_points[i] + right * (road_width * 0.5 + 1.8)
		if is_near_site(pos.x, pos.z, 2.0):
			continue  # benzínka má vlastní světla
		if not branch_points.is_empty() and Vector2(pos.x, pos.z).distance_to(
				Vector2(branch_points[0].x, branch_points[0].z)) < 14.0:
			continue  # ne doprostřed odbočky
		if river_distance_at(pos.x, pos.z) < RIVER_HALF + 8.0:
			continue  # ne do řeky ani na most
		since_last = 0.0
		pos.y = 0.0
		var lamp := Node3D.new()
		lamp.name = "Lamp%d" % _lamp_lights.size()
		lamp.position = pos
		# Rameno lampy míří nad silnici.
		lamp.basis = Basis.looking_at(-right, Vector3.UP)
		add_child(lamp)
		var mi := MeshInstance3D.new()
		mi.mesh = lamp_mesh
		mi.visibility_range_end = 320.0
		lamp.add_child(mi)
		var light := OmniLight3D.new()
		light.position = Vector3(0, 4.1, -1.0)
		light.omni_range = 15.0
		light.omni_attenuation = 1.4
		light.light_color = Color("ffd59a")
		light.light_energy = 0.0
		light.visible = false
		lamp.add_child(light)
		_lamp_lights.append(light)


## Stará litinová lampa (sloupek s patkou, zahnuté rameno a lucerna) jako jeden
## mesh se dvěma povrchy (kov a svítící sklo) = 2 draw cally na lampu.
func _lamp_mesh(metal: Material) -> ArrayMesh:
	var parts := [
		[_lamp_cyl(0.2, 0.12, 0.5, 8), Vector3(0, 0.25, 0), 0.0],
		[_lamp_cyl(0.07, 0.05, 4.4, 6), Vector3(0, 2.6, 0), 0.0],
		[_lamp_cyl(0.1, 0.0, 0.2, 6), Vector3(0, 4.9, 0), 0.0],
		[_lamp_box(Vector3(0.06, 0.06, 1.0)), Vector3(0, 4.75, -0.5), 0.0],
		[_lamp_box(Vector3(0.05, 0.5, 0.05)), Vector3(0, 4.55, -0.18), -0.8],
		[_lamp_cyl(0.03, 0.03, 0.2, 6), Vector3(0, 4.62, -1.0), 0.0],
		[_lamp_cyl(0.26, 0.08, 0.12, 8), Vector3(0, 4.48, -1.0), 0.0],
		[_lamp_cyl(0.12, 0.15, 0.06, 8), Vector3(0, 4.05, -1.0), 0.0],
	]
	var st := SurfaceTool.new()
	for part: Array in parts:
		st.append_from(part[0], 0, Transform3D(Basis(Vector3.RIGHT, part[2]), part[1]))
	var mesh := st.commit()
	mesh.surface_set_material(0, metal)
	var glass := SurfaceTool.new()
	glass.append_from(_lamp_cyl(0.15, 0.2, 0.36, 8), 0, Transform3D(Basis.IDENTITY, Vector3(0, 4.25, -1.0)))
	glass.commit(mesh)
	mesh.surface_set_material(1, _lamp_material)
	return mesh


static func _lamp_cyl(bottom: float, top: float, height: float, segments: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = height
	c.radial_segments = segments
	c.rings = 0
	return c


static func _lamp_box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


## Volá DayNightCycle přes skupinu "night_lights".
func set_night(night: float) -> void:
	for l in _lamp_lights:
		l.light_energy = night * 2.4
		l.visible = night > 0.05
	_lamp_material.emission_energy_multiplier = 0.2 + night * 2.2
	_water_material.set_shader_parameter("night", night)
