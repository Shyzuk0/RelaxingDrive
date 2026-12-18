extends Node3D
## Vegetace: stromy, keře, kameny, levandule, slunečnice, tráva a květiny.
## Všechno je MultiMesh po kusech mapy s omezeným dohledem (visibility range),
## takže se kreslí jen to, co je blízko. Instance se zapisují rovnou do bufferu
## MultiMeshe (16 floatů na instanci), což je mnohem rychlejší než po jedné.
##
## Co kde roste, určuje biom (world.biome_weights_at): les = hlavně smrky,
## louka = listnáče a břízy, pole = topoly, keře a řady levandule, vrchovina
## = borovice, vřes a kameny. Barvy podle období řeší foliage.gdshader.

const GRASS_SHADER := preload("res://shaders/grass.gdshader")
const FOLIAGE_SHADER := preload("res://shaders/foliage.gdshader")

## Velikost kusu pro stromy a kameny (m).
const TREE_CELL := 352.0
## Kolik stromů podle kvality (nízká, střední, vysoká).
const TREE_COUNT := [1600, 3200, 4400]
## Tráva kolem kamery: počet trsů, květin a velikost "koberce" (m).
const GRASS_COUNT := [5000, 14000, 24000]
const FLOWER_COUNT := [500, 1400, 2400]
const GRASS_PATCH := [50.0, 70.0, 84.0]
const ROCK_COUNT := [350, 600, 800]

enum Kind { FIR, ROUND, BIRCH, POPLAR, PINE, BUSH, ROCK, LAVENDER, SUNFLOWER, HAY }
const KIND_NAMES := ["Firs", "RoundTrees", "Birches", "Poplars", "Pines", "Bushes", "Rocks",
		"Lavender", "Sunflowers", "HayBales"]
## Dohled (m) a stíny pro každý druh.
const KIND_RANGE := [560.0, 520.0, 460.0, 560.0, 560.0, 240.0, 320.0, 170.0, 170.0, 300.0]
const KIND_SHADOW := [true, true, true, true, true, false, false, false, false, true]
## Do jaké vzdálenosti se kreslí detailní model; dál jednodušší (LOD).
## Šetří trojúhelníky na slabé grafice. 0 = druh nemá zjednodušený model.
const KIND_LOD := [90.0, 90.0, 80.0, 90.0, 90.0, 0.0, 0.0, 0.0, 0.0, 0.0]

## Pravděpodobnost druhu stromu v biomu: [les, pole, vrchovina, louka].
const BIOME_TREES := {
	Kind.FIR: [0.62, 0.0, 0.2, 0.08],
	Kind.ROUND: [0.15, 0.25, 0.0, 0.45],
	Kind.BIRCH: [0.06, 0.0, 0.05, 0.2],
	Kind.POPLAR: [0.0, 0.35, 0.0, 0.05],
	Kind.PINE: [0.12, 0.0, 0.4, 0.0],
	Kind.BUSH: [0.05, 0.4, 0.35, 0.22],
}
## Hustota stromů v biomu (les, pole, vrchovina, louka).
const BIOME_DENSITY := [1.0, 0.1, 0.22, 0.3]

var _patch_materials: Array[ShaderMaterial] = []
var _night_materials: Array[ShaderMaterial] = []
var _world: Node3D


func build(world: Node3D) -> void:
	_world = world
	add_to_group("night_lights")
	var q: int = Settings.quality
	var rng := RandomNumberGenerator.new()
	rng.seed = world.world_seed + 7
	var bufs := {}
	_place_trees(rng, TREE_COUNT[q], bufs)
	_place_rocks(rng, ROCK_COUNT[q], bufs)
	_place_fields(rng, bufs, q)
	_build_multimeshes(bufs)
	_build_grass(world, rng, GRASS_COUNT[q], FLOWER_COUNT[q], GRASS_PATCH[q])


func set_night(night: float) -> void:
	for m in _night_materials:
		m.set_shader_parameter("night", night)


# --- Pomocníci ---------------------------------------------------------------------

## Přidá instanci do bufferu MultiMeshe (formát TRANSFORM_3D + barvy).
## (Buffer je obyčejné Array, protože Packed pole se do funkcí předávají kopií.)
static func _push(buf: Array, t: Transform3D, c: Color) -> void:
	var b := t.basis
	buf.append_array([b.x.x, b.y.x, b.z.x, t.origin.x,
			b.x.y, b.y.y, b.z.y, t.origin.y,
			b.x.z, b.y.z, b.z.z, t.origin.z,
			c.r, c.g, c.b, c.a])


## Instanci zařadí do bufferu svého kusu mapy.
func _push_kind(bufs: Dictionary, kind: int, t: Transform3D, c: Color) -> void:
	var half: float = _world.terrain_half_size
	var key := Vector3i(kind, int((t.origin.x + half) / TREE_CELL), int((t.origin.z + half) / TREE_CELL))
	if not bufs.has(key):
		bufs[key] = []
	_push(bufs[key], t, c)


func _add_mm(node_name: String, mesh: Mesh, buf: Array, material: Material,
		range_end: float, shadows: bool) -> MultiMeshInstance3D:
	var count := int(buf.size() / 16.0)
	if count == 0:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.buffer = PackedFloat32Array(buf)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.visibility_range_end = range_end
	mmi.visibility_range_end_margin = range_end * 0.15
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


static func _foliage_material(trunk: Color, seasonal: bool, sway: float, rim := 0.35) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FOLIAGE_SHADER
	m.set_shader_parameter("trunk_color", trunk)
	m.set_shader_parameter("seasonal", seasonal)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("rim_strength", rim)
	return m


# --- Modely ------------------------------------------------------------------------
# Modely se skládají z primitiv. Každý díl nese v UV.x, jestli je to dřevo (0),
# nebo listí (1), a v UV.y výšku v dílu (spodek tmavší).

class MeshBuilder:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var noise := FastNoiseLite.new()

	func _init() -> void:
		noise.frequency = 1.3
		noise.seed = 3

	## Přidá díl. lump = jak moc je povrch hrbolatý (koruny stromů).
	func add(prim: PrimitiveMesh, xf: Transform3D, part: float, shade_lo := 0.0,
			shade_hi := 1.0, lump := 0.0) -> void:
		var arr := prim.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var lo := INF
		var hi := -INF
		for p in v:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		var base := verts.size()
		for i in v.size():
			var p := v[i]
			if lump > 0.0:
				var d := noise.get_noise_3dv(xf * p * 1.0)
				p += n[i] * d * lump
			var t := clampf((v[i].y - lo) / maxf(hi - lo, 0.001), 0.0, 1.0)
			verts.append(xf * p)
			normals.append((xf.basis * n[i]).normalized())
			uvs.append(Vector2(part, lerpf(shade_lo, shade_hi, t)))
		for i in idx:
			indices.append(base + i)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


static func _cyl(bottom: float, top: float, height: float, segments := 7, caps := true) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = height
	c.radial_segments = segments
	c.rings = 0
	c.cap_top = caps and top > 0.0
	c.cap_bottom = caps
	return c


static func _ball(radius: float, squash := 0.85, segments := 8, rings := 5) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0 * squash
	s.radial_segments = segments
	s.rings = rings
	return s


static func _at(pos: Vector3, rot := Vector3.ZERO, scale := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot).scaled(scale), pos)


## Zjednodušený model pro velkou vzdálenost (stejný obrys, málo trojúhelníků).
func _make_lod_mesh(kind: int) -> ArrayMesh:
	var mb := MeshBuilder.new()
	match kind:
		Kind.FIR:
			mb.add(_cyl(0.28, 0.16, 1.6, 4, false), _at(Vector3(0, 0.8, 0)), 0.0)
			mb.add(_cyl(2.2, 0.05, 3.0, 6), _at(Vector3(0, 2.0, 0)), 1.0, 0.25, 0.8)
			mb.add(_cyl(1.5, 0.05, 2.6, 6), _at(Vector3(0, 3.6, 0)), 1.0, 0.4, 0.9)
			mb.add(_cyl(0.8, 0.02, 2.0, 5), _at(Vector3(0, 5.1, 0)), 1.0, 0.55, 1.0)
		Kind.ROUND:
			mb.add(_cyl(0.3, 0.17, 2.6, 4, false), _at(Vector3(0, 1.3, 0)), 0.0)
			mb.add(_ball(2.1, 0.9, 7, 4), _at(Vector3(0, 3.8, 0)), 1.0, 0.15, 1.0)
		Kind.BIRCH:
			mb.add(_cyl(0.16, 0.08, 4.6, 4, false), _at(Vector3(0, 2.3, 0)), 0.0, 0.7, 1.0)
			mb.add(_ball(1.1, 1.6, 6, 4), _at(Vector3(0, 4.4, 0)), 1.0, 0.2, 1.0)
		Kind.POPLAR:
			mb.add(_ball(1.1, 3.6, 6, 5), _at(Vector3(0, 4.4, 0)), 1.0, 0.15, 1.0)
		Kind.PINE:
			mb.add(_cyl(0.24, 0.12, 5.0, 4, false), _at(Vector3(0, 2.5, 0)), 0.0, 0.5, 1.0)
			mb.add(_ball(1.8, 0.6, 7, 4), _at(Vector3(0, 5.4, 0)), 1.0, 0.2, 1.0)
	return mb.commit()


func _make_mesh(kind: int) -> ArrayMesh:
	var mb := MeshBuilder.new()
	match kind:
		Kind.FIR:
			mb.add(_cyl(0.28, 0.16, 1.6, 6, false), _at(Vector3(0, 0.8, 0)), 0.0)
			# Patra větví: každé trochu povislé, nahoru menší.
			var tiers := [[2.3, 2.2, 1.3], [1.9, 2.0, 2.5], [1.5, 1.8, 3.6], [1.05, 1.6, 4.6], [0.6, 1.3, 5.5]]
			for i in tiers.size():
				var tr: Array = tiers[i]
				mb.add(_cyl(tr[0], 0.05, tr[1], 8), _at(Vector3(0, tr[2], 0), Vector3(0, i * 0.4, 0)),
						1.0, 0.25 + i * 0.1, 0.75 + i * 0.06)
		Kind.ROUND:
			mb.add(_cyl(0.3, 0.17, 2.6, 6, false), _at(Vector3(0, 1.3, 0)), 0.0)
			mb.add(_cyl(0.12, 0.06, 1.3, 5, false), _at(Vector3(0.45, 2.5, 0), Vector3(0, 0, -0.7)), 0.0)
			mb.add(_cyl(0.1, 0.05, 1.1, 5, false), _at(Vector3(-0.35, 2.6, 0.2), Vector3(0.3, 0, 0.8)), 0.0)
			for b in [[1.75, Vector3(0, 3.7, 0)], [1.3, Vector3(1.15, 3.2, 0.35)],
					[1.25, Vector3(-1.0, 3.3, -0.5)], [1.15, Vector3(0.2, 4.7, 0.1)],
					[1.0, Vector3(-0.3, 3.4, 1.1)], [0.95, Vector3(0.5, 3.0, -1.0)]]:
				mb.add(_ball(b[0]), _at(b[1]), 1.0, 0.15, 1.0, 0.25)
		Kind.BIRCH:
			mb.add(_cyl(0.16, 0.08, 4.6, 6, false), _at(Vector3(0, 2.3, 0)), 0.0, 0.7, 1.0)
			for b in [[1.0, Vector3(0, 4.4, 0), 1.5], [0.85, Vector3(0.45, 3.7, 0.2), 1.3],
					[0.8, Vector3(-0.4, 3.9, -0.25), 1.3], [0.7, Vector3(0.05, 5.3, 0.05), 1.2]]:
				mb.add(_ball(b[0], b[2]), _at(b[1]), 1.0, 0.2, 1.0, 0.18)
		Kind.POPLAR:
			mb.add(_cyl(0.22, 0.12, 1.4, 6, false), _at(Vector3(0, 0.7, 0)), 0.0)
			mb.add(_ball(1.1, 3.4, 9, 8), _at(Vector3(0, 4.6, 0)), 1.0, 0.15, 1.0, 0.18)
			mb.add(_ball(0.75, 2.6, 8, 6), _at(Vector3(0.25, 3.4, 0.2)), 1.0, 0.1, 0.8, 0.15)
		Kind.PINE:
			mb.add(_cyl(0.24, 0.12, 5.0, 6, false), _at(Vector3(0, 2.5, 0)), 0.0, 0.5, 1.0)
			for b in [[1.5, Vector3(0, 5.4, 0)], [1.1, Vector3(1.0, 4.7, 0.3)],
					[1.0, Vector3(-0.9, 4.9, -0.4)], [0.8, Vector3(0.1, 6.2, 0.1)]]:
				mb.add(_ball(b[0], 0.55), _at(b[1]), 1.0, 0.2, 1.0, 0.2)
		Kind.BUSH:
			for b in [[1.1, Vector3(0, 0.6, 0)], [0.85, Vector3(0.8, 0.45, 0.3)],
					[0.8, Vector3(-0.7, 0.45, -0.35)], [0.7, Vector3(0.1, 0.5, 0.8)]]:
				mb.add(_ball(b[0], 0.8), _at(b[1]), 1.0, 0.1, 1.0, 0.2)
		Kind.ROCK:
			mb.add(_ball(0.8, 0.75, 7, 4), _at(Vector3(0, 0.2, 0)), 1.0, 0.45, 1.0, 0.35)
			mb.add(_ball(0.5, 0.7, 6, 4), _at(Vector3(0.7, 0.1, 0.3)), 1.0, 0.45, 1.0, 0.25)
		Kind.LAVENDER:
			# Trs stonků: dole zelený, nahoře fialový klas (málo trojúhelníků).
			for i in 4:
				var ang := i * TAU / 4.0 + 0.4
				var p := Vector3(cos(ang), 0.0, sin(ang)) * 0.12
				var tilt := Vector3(sin(ang) * 0.3, 0, -cos(ang) * 0.3)
				mb.add(_cyl(0.05, 0.03, 0.42, 3, false), _at(p + Vector3(0, 0.2, 0), tilt), 0.0)
				mb.add(_cyl(0.07, 0.0, 0.32, 4, false), _at(p * 1.9 + Vector3(0, 0.55, 0), tilt), 1.0, 0.5, 1.0)
		Kind.SUNFLOWER:
			mb.add(_cyl(0.035, 0.025, 1.5, 4, false), _at(Vector3(0, 0.75, 0)), 0.0)
			mb.add(_ball(0.16, 0.15, 6, 2), _at(Vector3(0.15, 0.8, 0), Vector3(0, 0, -0.4)), 0.0)
			mb.add(_cyl(0.3, 0.3, 0.04, 8), _at(Vector3(0, 1.55, 0.06), Vector3(1.2, 0, 0)), 1.0, 1.0, 1.0)
			mb.add(_cyl(0.13, 0.13, 0.07, 6, false), _at(Vector3(0, 1.56, 0.09), Vector3(1.2, 0, 0)), 1.0, 0.12, 0.12)
		Kind.HAY:
			mb.add(_cyl(0.65, 0.65, 1.2, 14), _at(Vector3(0, 0.62, 0), Vector3(0, 0, PI * 0.5)), 1.0, 0.55, 1.0)
	return mb.commit()


func _kind_material(kind: int) -> ShaderMaterial:
	match kind:
		Kind.FIR:
			return _foliage_material(Color("5a3d2c"), false, 0.6)
		Kind.ROUND:
			var m := _foliage_material(Color("7a5236"), true, 1.0)
			m.set_shader_parameter("can_bloom", true)
			return m
		Kind.BIRCH:
			return _foliage_material(Color("ebe6da"), true, 1.2)
		Kind.POPLAR:
			return _foliage_material(Color("6e5038"), true, 0.8)
		Kind.PINE:
			return _foliage_material(Color("8a5a3c"), false, 0.6)
		Kind.BUSH:
			return _foliage_material(Color("6e5038"), true, 0.6)
		Kind.ROCK:
			return _foliage_material(Color("8d8f96"), false, 0.0, 0.2)
		Kind.LAVENDER:
			return _foliage_material(Color("6f8f5a"), false, 1.5, 0.5)
		Kind.SUNFLOWER:
			return _foliage_material(Color("5f8c45"), false, 0.8, 0.3)
	return _foliage_material(Color("7a5236"), false, 0.0, 0.2)


func _build_multimeshes(bufs: Dictionary) -> void:
	var meshes := {}
	var mats := {}
	var shadows: bool = Settings.quality != Settings.Quality.LOW
	var lods := {}
	for key: Vector3i in bufs:
		var kind := key.x
		if not meshes.has(kind):
			meshes[kind] = _make_mesh(kind)
			mats[kind] = _kind_material(kind)
			if KIND_LOD[kind] > 0.0:
				lods[kind] = _make_lod_mesh(kind)
		var node_name := "%s_%d_%d" % [KIND_NAMES[kind], key.y, key.z]
		var lod: float = KIND_LOD[kind]
		var near := _add_mm(node_name, meshes[kind], bufs[key], mats[kind],
				lod if lod > 0.0 else KIND_RANGE[kind], shadows and KIND_SHADOW[kind])
		if lod > 0.0 and near:
			# Detail blízko, jednoduchý model dál – plynule se prolnou.
			near.visibility_range_end_margin = 10.0
			var far := _add_mm(node_name + "_far", lods[kind], bufs[key], mats[kind],
					KIND_RANGE[kind], false)
			far.visibility_range_begin = lod
			far.visibility_range_begin_margin = 10.0


# --- Stromy ------------------------------------------------------------------------

func _pick_kind(rng: RandomNumberGenerator, bw: Color) -> int:
	var weights := [bw.r, bw.g, bw.b, bw.a]
	var r := rng.randf()
	var acc := 0.0
	var total := 0.0
	for kind: int in BIOME_TREES:
		var p: Array = BIOME_TREES[kind]
		for i in 4:
			total += p[i] * weights[i]
	r *= total
	for kind: int in BIOME_TREES:
		var p: Array = BIOME_TREES[kind]
		for i in 4:
			acc += p[i] * weights[i]
		if r <= acc:
			return kind
	return Kind.ROUND


func _leaf_color(rng: RandomNumberGenerator, kind: int, bw: Color) -> Color:
	match kind:
		Kind.FIR:
			return Color("3f7a5a").lerp(Color("2b5d4b"), rng.randf())
		Kind.PINE:
			return Color("4f7d55").lerp(Color("3a6a4c"), rng.randf())
		Kind.BIRCH:
			return Color("a9cf6a").lerp(Color("c4dc78"), rng.randf())
		Kind.POPLAR:
			return Color("6fa452").lerp(Color("8cb85c"), rng.randf())
		Kind.BUSH:
			# Na vrchovině kvete vřes.
			if bw.b > 0.5 and rng.randf() < 0.6:
				return Color("b07bb0").lerp(Color("c995c4"), rng.randf())
			return Color("5f9a52").lerp(Color("88b55e"), rng.randf())
	return Color("8cc060").lerp(Color("5f9c50"), rng.randf())


func _place_trees(rng: RandomNumberGenerator, count: int, bufs: Dictionary) -> void:
	var world := _world
	var half: float = world.terrain_half_size
	var limit := half * 0.95
	var placed := 0
	var attempts := 0
	while placed < count and attempts < count * 10:
		attempts += 1
		var x := rng.randf_range(-limit, limit)
		var z := rng.randf_range(-limit, limit)
		if world.road_distance_at(x, z) < 10.0 or world.is_near_house(x, z, 26.0) \
				or world.is_in_lake(x, z, 4.0):
			continue
		var bw: Color = world.biome_weights_at(x, z)
		var density: float = bw.r * BIOME_DENSITY[0] + bw.g * BIOME_DENSITY[1] \
				+ bw.b * BIOME_DENSITY[2] + bw.a * BIOME_DENSITY[3]
		# Háje a mýtiny: hustota podle šumu.
		var grove: float = world._hill_noise.get_noise_2d(x * 2.3 + 500.0, z * 2.3) * 0.5 + 0.5
		density *= smoothstep(0.25, 0.65, grove) * 1.4 + 0.15
		if rng.randf() > density:
			continue
		var y: float = world.height_at(x, z)
		# Vysoké hory na okraji bez stromů.
		if y > 40.0:
			continue
		placed += 1
		var kind := _pick_kind(rng, bw)
		var s := rng.randf_range(0.75, 1.35)
		if kind == Kind.BUSH:
			s *= 0.7
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.2), s))
		# Na svahu se strom trochu zanoří, ať nevisí kořeny ve vzduchu.
		_push_kind(bufs, kind, Transform3D(b, Vector3(x, y - 0.2, z)), _leaf_color(rng, kind, bw))
	# Topoly v řadě podél silnice v polích – vidět z dálky, krásné při západu.
	var pts: PackedVector3Array = world.road_points
	for i in range(0, pts.size(), 3):
		var p := pts[i]
		var bw: Color = world.biome_weights_at(p.x, p.z)
		if bw.g < 0.6 or rng.randf() < 0.35:
			continue
		var side := 1.0 if (i / 3) % 2 == 0 else -1.0
		var q: Vector3 = p + world.road_right(i) * side * (world.road_width * 0.5 + 4.5)
		if world.is_near_house(q.x, q.z, 30.0):
			continue
		var s := rng.randf_range(0.9, 1.2)
		_push_kind(bufs, Kind.POPLAR, Transform3D(Basis.IDENTITY.scaled(Vector3(s, s * 1.1, s)),
				Vector3(q.x, world.height_at(q.x, q.z) - 0.2, q.z)), _leaf_color(rng, Kind.POPLAR, bw))


# --- Kameny ------------------------------------------------------------------------

func _place_rocks(rng: RandomNumberGenerator, count: int, bufs: Dictionary) -> void:
	var world := _world
	var half: float = world.terrain_half_size
	for i in count:
		var x := rng.randf_range(-half * 0.92, half * 0.92)
		var z := rng.randf_range(-half * 0.92, half * 0.92)
		if world.road_distance_at(x, z) < 8.0 or world.is_near_house(x, z, 16.0):
			continue
		var bw: Color = world.biome_weights_at(x, z)
		# Většina kamenů na vrchovině, v lese mechové.
		if rng.randf() > 0.25 + bw.b * 0.75:
			continue
		var s := rng.randf_range(0.5, 1.8) * (1.0 + bw.b * rng.randf() * 1.5)
		var b := Basis.from_euler(Vector3(rng.randf() * 0.3, rng.randf() * TAU, rng.randf() * 0.3)) \
				.scaled(Vector3(s * rng.randf_range(1.0, 1.5), s * rng.randf_range(0.6, 1.0), s))
		var t := Transform3D(b, Vector3(x, world.height_at(x, z) - 0.15 * s, z))
		var c := Color("a3a6ad").lerp(Color("b9b4a6"), rng.randf())
		if bw.r > 0.5:
			c = c.lerp(Color("7f9a64"), 0.35)
		_push_kind(bufs, Kind.ROCK, t, c)


# --- Pole: levandule, slunečnice, balíky sena ------------------------------------------

func _place_fields(rng: RandomNumberGenerator, bufs: Dictionary, quality: int) -> void:
	var world := _world
	var half: float = world.terrain_half_size
	var max_fields: int = [8, 12, 16][quality]
	var made := 0
	var tries := 0
	while made < max_fields and tries < 600:
		tries += 1
		var cx := rng.randf_range(-half * 0.85, half * 0.85)
		var cz := rng.randf_range(-half * 0.85, half * 0.85)
		var bw: Color = world.biome_weights_at(cx, cz)
		var d: float = world.road_distance_at(cx, cz)
		if bw.g < 0.7 or d < 22.0 or d > 140.0 or world.is_in_lake(cx, cz, 10.0):
			continue
		made += 1
		var kind := Kind.LAVENDER if made % 3 != 0 else Kind.SUNFLOWER
		if made % 5 == 0:
			_hay_field(rng, bufs, Vector2(cx, cz))
			continue
		# Obdélníkové pole s řadami, natočené náhodně.
		var ang := rng.randf() * PI
		var dir := Vector2(cos(ang), sin(ang))
		var side := Vector2(-dir.y, dir.x)
		var length := rng.randf_range(30.0, 55.0)
		var rows := rng.randi_range(7, 12)
		var row_gap := 1.8 if kind == Kind.LAVENDER else 1.4
		var step := 1.0 if kind == Kind.LAVENDER else 0.9
		if quality == Settings.Quality.LOW:
			step *= 1.5
		for r in rows:
			var off := (r - rows * 0.5) * row_gap
			var n := int(length / step)
			for k in n:
				var p := Vector2(cx, cz) + side * off + dir * (k * step - length * 0.5)
				p += Vector2(rng.randf_range(-0.1, 0.1), rng.randf_range(-0.1, 0.1))
				if world.road_distance_at(p.x, p.y) < 9.0:
					continue
				var y: float = world.height_at(p.x, p.y)
				var s := rng.randf_range(0.85, 1.2)
				var c: Color
				var b: Basis
				if kind == Kind.LAVENDER:
					c = Color("8f72c9").lerp(Color("a98ad8"), rng.randf())
					b = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.6, s, s * 1.6))
				else:
					c = Color("f2c230").lerp(Color("f7d65a"), rng.randf())
					# Slunečnice koukají jedním směrem (k jihovýchodu).
					b = Basis(Vector3.UP, 2.3 + rng.randf_range(-0.3, 0.3)).scaled(Vector3.ONE * s)
				_push_kind(bufs, kind, Transform3D(b, Vector3(p.x, y - 0.05, p.y)), c)


func _hay_field(rng: RandomNumberGenerator, bufs: Dictionary, center: Vector2) -> void:
	for i in rng.randi_range(6, 12):
		var p := center + Vector2(rng.randf_range(-25, 25), rng.randf_range(-25, 25))
		if _world.road_distance_at(p.x, p.y) < 10.0:
			continue
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		_push_kind(bufs, Kind.HAY, Transform3D(b, Vector3(p.x, _world.height_at(p.x, p.y) - 0.05, p.y)),
				Color("dcc27a").lerp(Color("cdb065"), rng.randf()))


# --- Tráva a květiny -----------------------------------------------------------------
# Tráva je jeden "koberec" kolem kamery. Instance mají pevné místo v čtverci
# patch_size × patch_size a shader je posouvá s kamerou (s přetékáním), bere
# výšku terénu z textury a schová stébla na silnici, v jezírku a v domě.
# Na GPU je to pár draw callů a na CPU skoro nic.

func _blade_mesh(blades: int, height: float, width: float, lean: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in blades:
		var a := k * TAU / blades + rng.randf() * 0.6
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x) * width
		var off := dir * rng.randf_range(0.0, 0.08)
		var hh := height * rng.randf_range(0.7, 1.1)
		var tip := off + dir * lean + Vector3(0, hh, 0)
		verts.append_array([off - side, off + side, tip])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _flower_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	# Stonek (tenký trojúhelník) a kvítek (malý šestiúhelník nahoře).
	verts.append_array([Vector3(-0.012, 0, 0), Vector3(0.012, 0, 0), Vector3(0, 0.32, 0)])
	var top := Vector3(0, 0.32, 0)
	for k in 6:
		var a0 := k * TAU / 6.0
		var a1 := (k + 1) * TAU / 6.0
		verts.append_array([top, top + Vector3(cos(a1), 0.02, sin(a1)) * 0.075,
				top + Vector3(cos(a0), 0.02, sin(a0)) * 0.075])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_grass(world: Node3D, rng: RandomNumberGenerator, count: int,
		flower_count: int, patch: float) -> void:
	var height_tex: ImageTexture = world.make_grid_texture(true)
	var road_tex: ImageTexture = world.make_grid_texture(false)
	var common := {
		"height_map": height_tex,
		"road_map": road_tex,
		"biome_map": world.make_biome_texture(),
		"noise_tex": world.noise_texture(),
		"terrain_half_size": world.terrain_half_size,
		"grid_side": float(world.grid_side()),
		"patch_size": patch,
		"road_clear": world.road_width * 0.5 + 1.3,
		"house_pos": world.house_xz(),
		"lake_pos": world.lake_center,
		"lake_radius": world.LAKE_RADIUS * 1.0,
		"drive_a": world.driveway[0],
		"drive_b": world.driveway[1],
		"clear_sites": world.clear_sites(),
	}
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = GRASS_SHADER
	grass_mat.set_shader_parameter("blade_height", 0.42)
	var flower_mat := ShaderMaterial.new()
	flower_mat.shader = GRASS_SHADER
	for key: String in common:
		grass_mat.set_shader_parameter(key, common[key])
		flower_mat.set_shader_parameter(key, common[key])
	flower_mat.set_shader_parameter("blade_height", 0.34)
	flower_mat.set_shader_parameter("night_glow", 1.2)
	flower_mat.set_shader_parameter("wind_strength", 0.04)
	flower_mat.set_shader_parameter("use_instance_color", true)
	# Květiny hlavně na loukách, v lese málo, na vrchovině vřes.
	flower_mat.set_shader_parameter("biome_density", Vector4(0.15, 0.45, 0.5, 1.0))
	_night_materials.append(flower_mat)
	_patch_materials.append(grass_mat)
	_patch_materials.append(flower_mat)

	var gbuf := []
	for i in count:
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.75, 1.35),
				Vector3(rng.randf() * patch, 0.0, rng.randf() * patch))
		_push(gbuf, t, Color.WHITE)
	var fbuf := []
	var flower_colors := [Color("ffffff"), Color("ffe066"), Color("f7a8c4"), Color("b9a4f0"), Color("8fd3ff")]
	for i in flower_count:
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.8, 1.2),
				Vector3(rng.randf() * patch, 0.0, rng.randf() * patch))
		_push(fbuf, t, flower_colors[rng.randi() % flower_colors.size()])
	for pair in [["Grass", _blade_mesh(6, 0.42, 0.028, 0.1), gbuf, grass_mat],
			["Flowers", _flower_mesh(), fbuf, flower_mat]]:
		var mmi := _add_mm(pair[0], pair[1], pair[2], pair[3], 0.0, false)
		if mmi:
			# Instance se kreslí kolem kamery, ne na svém místě – vypneme ořez.
			mmi.custom_aabb = AABB(Vector3(-2000, -100, -2000), Vector3(4000, 400, 4000))
			mmi.visibility_range_end = 0.0


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		for m in _patch_materials:
			m.set_shader_parameter("camera_center", cam.global_position)
