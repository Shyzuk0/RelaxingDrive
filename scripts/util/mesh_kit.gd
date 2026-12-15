class_name MeshKit
extends RefCounted
## Rychlé placeholder tvary. Až budou hotové modely (.glb), stačí je
## vložit do scény a placeholder kód smazat.

static var _materials := {}


## Sdílený matný materiál dané barvy (cache, ať se nevytváří tisíckrát).
static func mat(color: Color, emission_energy := 0.0) -> StandardMaterial3D:
	var key := "%s|%s" % [color.to_html(), emission_energy]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission_energy
	_materials[key] = m
	return m


## Nový (nesdílený) materiál – pro věci, které mění barvu/záři za běhu.
static func unique_mat(color: Color, emission_energy := 0.0) -> StandardMaterial3D:
	var m := mat(color, emission_energy).duplicate() as StandardMaterial3D
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = emission_energy
	return m


static func box(parent: Node, size: Vector3, pos: Vector3, color: Color,
		material: Material = null) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(parent, m, pos, material if material else mat(color))


static func cylinder(parent: Node, radius: float, height: float, pos: Vector3,
		color: Color, top_radius := -1.0, segments := 12,
		material: Material = null) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top_radius < 0.0 else top_radius
	m.height = height
	m.radial_segments = segments
	m.rings = 0
	return _add(parent, m, pos, material if material else mat(color))


static func sphere(parent: Node, radius: float, pos: Vector3, color: Color,
		material: Material = null) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 6
	return _add(parent, m, pos, material if material else mat(color))


## Statická kolize ve tvaru krabice (stůl, postel...).
static func solid_box(parent: Node, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	body.add_child(shape)
	body.position = pos
	parent.add_child(body)
	return body


static func _add(parent: Node, mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = material
	parent.add_child(mi)
	return mi
