extends Node3D
## Vegetace: stromy, keře, kameny, tráva a květiny.
## Všechno je MultiMesh po kusech mapy s omezeným dohledem (visibility range),
## takže se kreslí jen to, co je blízko. Instance se zapisují rovnou do bufferu
## MultiMeshe (16 floatů na instanci), což je mnohem rychlejší než po jedné.

const GRASS_SHADER := preload("res://shaders/grass.gdshader")

## Velikost kusu pro stromy a kameny (m).
const TREE_CELL := 176.0
## Kolik stromů podle kvality (nízká, střední, vysoká).
const TREE_COUNT := [1300, 2600, 3200]
## Tráva kolem kamery: počet trsů, květin a velikost "koberce" (m).
const GRASS_COUNT := [5000, 14000, 24000]
const FLOWER_COUNT := [500, 1400, 2400]
const GRASS_PATCH := [50.0, 70.0, 84.0]
const ROCK_COUNT := 420

var _patch_materials: Array[ShaderMaterial] = []
var _night_materials: Array[ShaderMaterial] = []


func build(world: Node3D) -> void:
	add_to_group("night_lights")
	var q: int = Settings.quality
	var rng := RandomNumberGenerator.new()
	rng.seed = world.world_seed + 7
	_build_trees(world, rng, TREE_COUNT[q])
	_build_rocks(world, rng)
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


static func _vc_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m


static func _cone(radius: float, height: float, y: float, segments := 7) -> ArrayMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = segments
	c.rings = 0
	return _offset_mesh(c, Vector3(0, y, 0))


static func _blob(radius: float, center: Vector3, squash := 0.85) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0 * squash
	s.radial_segments = 8
	s.rings = 5
	return _offset_mesh(s, center)


## Posune primitivní mesh (aby měl počátek u země) a spojí víc tvarů do jednoho.
static func _offset_mesh(src: PrimitiveMesh, offset: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.append_from(src, 0, Transform3D(Basis.IDENTITY, offset))
	return st.commit()


static func _merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	for p: Mesh in parts:
		st.append_from(p, 0, Transform3D.IDENTITY)
	return st.commit()


# --- Stromy ------------------------------------------------------------------------

func _build_trees(world: Node3D, rng: RandomNumberGenerator, count: int) -> void:
	var half: float = world.terrain_half_size
	var cells := int(ceil(half * 2.0 / TREE_CELL))
	# Buffery po kusech: [jehličnany, listnaté, kmeny, keře]
	var bufs := {}
	var limit := half * 0.94
	var placed := 0
	var attempts := 0
	while placed < count and attempts < count * 8:
		attempts += 1
		var x := rng.randf_range(-limit, limit)
		var z := rng.randf_range(-limit, limit)
		if world.road_distance_at(x, z) < 11.0 or world.is_near_house(x, z, 24.0) \
				or world.is_in_lake(x, z, 4.0):
			continue
		# Háje a louky: hustota podle šumu.
		var grove: float = world._hill_noise.get_noise_2d(x * 2.3 + 500.0, z * 2.3)
		if grove < -0.05 and rng.randf() < 0.85:
			continue
		placed += 1
		var key := Vector2i(int((x + half) / TREE_CELL), int((z + half) / TREE_CELL))
		if not bufs.has(key):
			bufs[key] = [[], [], [], []]
		var y: float = world.height_at(x, z) - 0.15
		var s := rng.randf_range(0.75, 1.45)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.25), s))
		var t := Transform3D(b, Vector3(x, y, z))
		var kind := rng.randf()
		if kind < 0.12:
			# Keř
			var bush := Color("5f9a52").lerp(Color("86b35c"), rng.randf())
			_push(bufs[key][3], Transform3D(b.scaled(Vector3.ONE * 0.6), t.origin), bush)
			continue
		_push(bufs[key][2], t, Color("7a5236").lerp(Color("5e4030"), rng.randf()))
		if kind < 0.55:
			_push(bufs[key][0], t, Color("3d7a5a").lerp(Color("2a5f4c"), rng.randf()))
		else:
			var c := Color("8cc060").lerp(Color("5f9c50"), rng.randf())
			if rng.randf() < 0.07:
				c = Color("f2b5c8").lerp(Color("f7d1dc"), rng.randf())  # kvetoucí strom
			elif rng.randf() < 0.1:
				c = Color("e3b84e")  # žlutý podzimní
			_push(bufs[key][1], t, c)

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.3
	trunk.height = 2.4
	trunk.radial_segments = 6
	trunk.rings = 0
	var trunk_mesh := _offset_mesh(trunk, Vector3(0, 1.2, 0))
	var fir_mesh := _merge([_cone(2.1, 3.4, 2.7), _cone(1.6, 2.8, 4.2), _cone(1.0, 2.2, 5.6)])
	var round_mesh := _merge([_blob(1.9, Vector3(0, 3.6, 0)), _blob(1.4, Vector3(1.1, 3.1, 0.4)),
			_blob(1.3, Vector3(-0.9, 3.2, -0.6)), _blob(1.2, Vector3(0.1, 4.6, 0.2))])
	var bush_mesh := _merge([_blob(1.2, Vector3(0, 0.7, 0)), _blob(0.9, Vector3(0.8, 0.5, 0.3)),
			_blob(0.8, Vector3(-0.7, 0.5, -0.4))])
	var mat := _vc_material()
	var shadows: bool = Settings.quality != Settings.Quality.LOW
	var meshes := [fir_mesh, round_mesh, trunk_mesh, bush_mesh]
	var names := ["Firs", "RoundTrees", "Trunks", "Bushes"]
	var ranges := [520.0, 520.0, 300.0, 220.0]
	for key: Vector2i in bufs:
		for k in 4:
			_add_mm("%s_%d_%d" % [names[k], key.x, key.y], meshes[k], bufs[key][k], mat,
					ranges[k], shadows and k < 2)


# --- Kameny ------------------------------------------------------------------------

func _build_rocks(world: Node3D, rng: RandomNumberGenerator) -> void:
	var half: float = world.terrain_half_size
	var buf := []
	for i in ROCK_COUNT:
		var x := rng.randf_range(-half * 0.9, half * 0.9)
		var z := rng.randf_range(-half * 0.9, half * 0.9)
		if world.road_distance_at(x, z) < 8.0 or world.is_near_house(x, z, 16.0):
			continue
		var s := rng.randf_range(0.4, 1.6)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.7, s))
		var t := Transform3D(b, Vector3(x, world.height_at(x, z) - 0.1, z))
		_push(buf, t, Color("9aa0a8").lerp(Color("b8b6a8"), rng.randf()))
	var rock := SphereMesh.new()
	rock.radius = 0.6
	rock.height = 1.0
	rock.radial_segments = 6
	rock.rings = 3
	_add_mm("Rocks", rock, buf, _vc_material(), 260.0, false)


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
		"terrain_half_size": world.terrain_half_size,
		"grid_side": float(world.grid_side()),
		"patch_size": patch,
		"road_clear": world.road_width * 0.5 + 1.3,
		"house_pos": world.house_xz(),
		"lake_pos": world.lake_center,
		"lake_radius": world.LAKE_RADIUS * 1.0,
		"drive_a": world.driveway[0],
		"drive_b": world.driveway[1],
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
