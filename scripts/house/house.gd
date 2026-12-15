extends Node3D
## Domek, ve kterém hráč začíná. Skořápka (zdi, okna, střecha) se staví z CSG
## v kódu podle rozměrů níže; nábytek a interaktivní věci jsou ve scéně house.tscn.
## Lokální +Z = přední strana se dveřmi.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const MeshMerge := preload("res://scripts/util/mesh_merge.gd")

@export var width := 8.0
@export var length := 10.0
@export var wall_height := 3.0
@export var wall_color := Color("efe3c8")
@export var interior_color := Color("d8bfa0")
@export var roof_color := Color("b5533c")

var _window_mat: StandardMaterial3D
var _interior_light: OmniLight3D


func _ready() -> void:
	add_to_group("night_lights")
	_build_shell()
	_build_furniture()
	_build_yard()
	# Nábytek a dvorek z krabic sloučit (věci se skriptem – dveře, rádio… – zůstanou).
	MeshMerge.merge(self)


func _build_shell() -> void:
	var shell := CSGCombiner3D.new()
	shell.name = "Shell"
	shell.use_collision = true
	add_child(shell)

	var h := wall_height
	_csg_box(shell, Vector3(width, h + 0.2, length), Vector3(0, (h - 0.2) * 0.5, 0),
			MeshKit.mat(wall_color), CSGShape3D.OPERATION_UNION)
	_csg_box(shell, Vector3(width - 0.4, h - 0.2, length - 0.4), Vector3(0, (h - 0.2) * 0.5, 0),
			MeshKit.mat(interior_color), CSGShape3D.OPERATION_SUBTRACTION)
	# Dveře (vepředu uprostřed).
	_csg_box(shell, Vector3(1.3, 2.2, 1.0), Vector3(0, 1.1, length * 0.5),
			null, CSGShape3D.OPERATION_SUBTRACTION)

	_window_mat = MeshKit.unique_mat(Color("ffd9a0"), 0.0)
	_window_mat.albedo_color = Color(0.75, 0.85, 0.95, 0.35)
	_window_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var windows := [
		[Vector3(-2.6, 1.5, length * 0.5), Vector3(1.4, 1.1, 1.0)],
		[Vector3(2.6, 1.5, length * 0.5), Vector3(1.4, 1.1, 1.0)],
		[Vector3(0.0, 1.5, -length * 0.5), Vector3(1.6, 1.1, 1.0)],
		[Vector3(-width * 0.5, 1.5, -1.0), Vector3(1.0, 1.1, 1.6)],
		[Vector3(width * 0.5, 1.5, -1.0), Vector3(1.0, 1.1, 1.6)],
	]
	for w: Array in windows:
		var pos: Vector3 = w[0]
		var size: Vector3 = w[1]
		_csg_box(shell, size, pos, null, CSGShape3D.OPERATION_SUBTRACTION)
		var pane_size := size
		if size.z > size.x:
			pane_size.x = 0.04
		else:
			pane_size.z = 0.04
		MeshKit.box(self, pane_size, pos, Color.WHITE, _window_mat)

	# Sedlová střecha ze dvou desek + štíty.
	var pitch := deg_to_rad(30.0)
	var half := width * 0.5
	var slab_len := half / cos(pitch) + 0.6
	var roof := MeshKit.mat(roof_color)
	for side in [-1.0, 1.0]:
		var slab := _csg_box(shell, Vector3(slab_len, 0.2, length + 1.0),
				Vector3(side * half * 0.5, h + 0.1 + half * 0.5 * tan(pitch), 0),
				roof, CSGShape3D.OPERATION_UNION)
		slab.rotation.z = -side * pitch
	for z in [-length * 0.5 + 0.1, length * 0.5 - 0.1]:
		var gable := CSGPolygon3D.new()
		gable.polygon = PackedVector2Array([Vector2(-half, h), Vector2(half, h), Vector2(0, h + half * tan(pitch))])
		gable.depth = 0.2
		gable.position = Vector3(0, 0, z + 0.1)
		gable.material = MeshKit.mat(wall_color)
		shell.add_child(gable)

	_interior_light = OmniLight3D.new()
	_interior_light.position = Vector3(0, h - 0.5, 0)
	_interior_light.omni_range = 9.0
	_interior_light.light_color = Color("ffd7a8")
	_interior_light.light_energy = 0.35
	add_child(_interior_light)


func _csg_box(parent: Node, size: Vector3, pos: Vector3, material: Material,
		operation: CSGShape3D.Operation) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.size = size
	b.position = pos
	b.operation = operation
	if material:
		b.material = material
	parent.add_child(b)
	return b


## Placeholder nábytek bez interakce (stůl, koberec, police).
func _build_furniture() -> void:
	var wood := Color("9a6b45")
	var table := Node3D.new()
	table.name = "Table"
	table.position = Vector3(2.4, 0, -2.0)
	add_child(table)
	MeshKit.box(table, Vector3(1.8, 0.08, 0.9), Vector3(0, 0.74, 0), wood)
	for x in [-0.8, 0.8]:
		for z in [-0.38, 0.38]:
			MeshKit.box(table, Vector3(0.08, 0.7, 0.08), Vector3(x, 0.35, z), wood)
	MeshKit.solid_box(table, Vector3(1.8, 0.78, 0.9), Vector3(0, 0.39, 0))

	var rug := MeshKit.box(self, Vector3(3.0, 0.02, 2.0), Vector3(-0.5, 0.035, 1.0), Color("7b6fb0"))
	rug.name = "Rug"

	var shelf := Node3D.new()
	shelf.name = "Shelf"
	shelf.position = Vector3(-3.55, 0, 1.5)
	add_child(shelf)
	MeshKit.box(shelf, Vector3(0.4, 1.8, 1.4), Vector3(0, 0.9, 0), wood.darkened(0.2))
	var book_colors := [Color("c75c5c"), Color("5c8ac7"), Color("e0b64a"), Color("6fae7a")]
	for i in 8:
		MeshKit.box(shelf, Vector3(0.25, 0.3, 0.08), Vector3(0.05, 1.25, -0.55 + i * 0.14), book_colors[i % 4])
	MeshKit.solid_box(shelf, Vector3(0.4, 1.8, 1.4), Vector3(0, 0.9, 0))


## Okolí domu: komín, plot, lavička, schránka, květináče.
func _build_yard() -> void:
	var wood := Color("8a6446")
	var white := Color("f4efe4")
	# Komín
	MeshKit.box(self, Vector3(0.7, 1.8, 0.7), Vector3(2.0, wall_height + 2.0, -2.2), Color("a35a44"))
	# Podlaha z prken uvnitř
	var floor_mesh := MeshKit.box(self, Vector3(width - 0.45, 0.02, length - 0.45), Vector3(0, 0.01, 0), Color("b98a5e"))
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sokl kolem domu
	MeshKit.box(self, Vector3(width + 0.1, 0.35, length + 0.1), Vector3(0, 0.12, 0), Color("b7aa96"))
	# Schod před dveřmi
	MeshKit.box(self, Vector3(1.8, 0.12, 0.8), Vector3(0, 0.06, length * 0.5 + 0.4), Color("b7aa96"))

	# Plot kolem předzahrádky (mezera pro cestu uprostřed).
	var yard_x := 9.0
	var yard_front := length * 0.5 + 9.0
	var pickets := []
	var rails: Array[Array] = []
	for side in [-1.0, 1.0]:
		# přední část: od cesty (x = ±1.8) k rohu
		rails.append([Vector3(side * 1.8, 0, yard_front), Vector3(side * yard_x, 0, yard_front)])
		# boční část: od rohu dozadu k domu
		rails.append([Vector3(side * yard_x, 0, yard_front), Vector3(side * yard_x, 0, length * 0.5 - 1.0)])
	for r in rails:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var steps := int(a.distance_to(b) / 0.3)
		for i in steps + 1:
			pickets.append(a.lerp(b, float(i) / steps))
		for y in [0.35, 0.75]:
			var mid: Vector3 = (a + b) * 0.5
			var rail := MeshKit.box(self, Vector3(0.05, 0.07, a.distance_to(b)), mid + Vector3(0, y, 0), white)
			rail.look_at_from_position(rail.position, b + Vector3(0, y, 0), Vector3.UP)
	_picket_multimesh(pickets, white)
	MeshKit.solid_box(self, Vector3(yard_x - 1.8, 1.0, 0.2), Vector3((yard_x + 1.8) * 0.5, 0.5, yard_front))
	MeshKit.solid_box(self, Vector3(yard_x - 1.8, 1.0, 0.2), Vector3(-(yard_x + 1.8) * 0.5, 0.5, yard_front))

	# Lavička
	var bench := Node3D.new()
	bench.position = Vector3(-4.5, 0, length * 0.5 + 3.5)
	bench.rotation.y = PI * 0.1
	add_child(bench)
	MeshKit.box(bench, Vector3(1.6, 0.06, 0.45), Vector3(0, 0.45, 0), wood)
	MeshKit.box(bench, Vector3(1.6, 0.4, 0.05), Vector3(0, 0.72, -0.22), wood)
	for x in [-0.7, 0.7]:
		MeshKit.box(bench, Vector3(0.06, 0.45, 0.4), Vector3(x, 0.22, 0), Color("3b3f52"))
	MeshKit.solid_box(bench, Vector3(1.6, 0.9, 0.5), Vector3(0, 0.45, 0))

	# Poštovní schránka u silnice
	var post := Vector3(2.3, 0, length * 0.5 + 19.5)
	MeshKit.box(self, Vector3(0.1, 1.1, 0.1), post + Vector3(0, 0.55, 0), wood)
	MeshKit.box(self, Vector3(0.35, 0.3, 0.55), post + Vector3(0, 1.2, 0), Color("4f7fc2"))
	MeshKit.box(self, Vector3(0.04, 0.2, 0.06), post + Vector3(0.19, 1.35, 0.15), Color("d94f4f"))

	# Květináče u dveří
	var pot_colors := [Color("f2a7c3"), Color("ffe066"), Color("b9a4f0")]
	for i in 3:
		var p := Vector3(-1.6 - i * 0.55, 0, length * 0.5 + 0.35)
		MeshKit.cylinder(self, 0.18, 0.3, p + Vector3(0, 0.15, 0), Color("c46a4a"), 0.22)
		MeshKit.sphere(self, 0.22, p + Vector3(0, 0.42, 0), Color("5e9a4e"))
		for k in 4:
			var a := k * TAU / 4.0 + i
			MeshKit.sphere(self, 0.06, p + Vector3(cos(a) * 0.15, 0.55, sin(a) * 0.15), pot_colors[i])

	# Okenice / rámy oken vepředu
	for x in [-2.6, 2.6]:
		MeshKit.box(self, Vector3(1.6, 0.1, 0.12), Vector3(x, 0.92, length * 0.5 + 0.05), white)
		MeshKit.box(self, Vector3(0.35, 1.2, 0.06), Vector3(x - 0.95, 1.5, length * 0.5 + 0.04), Color("5f8f7a"))
		MeshKit.box(self, Vector3(0.35, 1.2, 0.06), Vector3(x + 0.95, 1.5, length * 0.5 + 0.04), Color("5f8f7a"))


func _picket_multimesh(points: Array, color: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(0.09, 1.0, 0.04)
	mm.mesh = box
	mm.instance_count = points.size()
	for i in points.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i] + Vector3(0, 0.5, 0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Fence"
	mmi.multimesh = mm
	mmi.material_override = MeshKit.mat(color)
	add_child(mmi)


## Volá DayNightCycle přes skupinu "night_lights".
func set_night(night: float) -> void:
	_window_mat.emission_energy_multiplier = night * 1.3
	_interior_light.light_energy = 0.35 + night * 0.6
