extends Node3D
## Domek, ve kterém hráč začíná. Skořápka (zdi, okna, střecha) se staví z CSG
## v kódu podle rozměrů níže; nábytek a interaktivní věci jsou ve scéně house.tscn.
## Lokální +Z = přední strana se dveřmi.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")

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
	_interior_light.light_energy = 0.5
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

	var rug := MeshKit.box(self, Vector3(3.0, 0.02, 2.0), Vector3(-0.5, 0.01, 1.0), Color("7b6fb0"))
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


## Volá DayNightCycle přes skupinu "night_lights".
func set_night(night: float) -> void:
	_window_mat.emission_energy_multiplier = night * 2.5
	_interior_light.light_energy = 0.5 + night * 0.6
