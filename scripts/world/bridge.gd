extends Node3D
## Kamenný most, kde smyčka přechází řeku. Silnice sama je zvednutá (world.gd,
## BRIDGE_HUMP); tady jsou jen zídky (s kolizí, ať auto nespadne), oblouk pod
## silnicí, pilíře a pár kamenů u břehu.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const MeshMerge := preload("res://scripts/util/mesh_merge.gd")

const STONE := Color("a39d92")
const STONE_DARK := Color("847e74")
const CAP := Color("c2bcb0")
## Kolik metrů mostu má zídky (na každou stranu od středu řeky).
const PARAPET_HALF := 13.0


func build(world: Node3D) -> void:
	name = "Bridge"
	var pts: PackedVector3Array = world.road_points
	var n := pts.size()
	var bi: int = world.bridge_index
	var w: float = world.road_width * 0.5
	var center := pts[bi]
	# Vybrat body silnice v dosahu zídek.
	var idx: Array[int] = []
	for k in range(-12, 13):
		var i := (bi + k + n) % n
		if Vector2(pts[i].x - center.x, pts[i].z - center.z).length() <= PARAPET_HALF:
			idx.append(i)
	for side in [-1.0, 1.0]:
		var off: float = (w + 1.35) * side
		for j in idx.size() - 1:
			var i0 := idx[j]
			var i1 := idx[j + 1]
			var r0: Vector3 = world.road_right(i0)
			var r1: Vector3 = world.road_right(i1)
			var a := pts[i0] + r0 * off
			var b := pts[i1] + r1 * off
			# Zídka: kamenný pás + světlejší hrana nahoře; kolize stejně velká.
			_segment(a + Vector3(0, 0.35, 0), b + Vector3(0, 0.35, 0), Vector3(0.45, 0.9, 0), STONE, true)
			_segment(a + Vector3(0, 0.84, 0), b + Vector3(0, 0.84, 0), Vector3(0.55, 0.1, 0), CAP, false)
			# Bok mostu pod zídkou až k vodě (čelo oblouku).
			_segment(a + Vector3(0, -0.9, 0), b + Vector3(0, -0.9, 0), Vector3(0.4, 1.6, 0), STONE_DARK, false)
		# Sloupky na koncích zídek.
		for e in [idx[0], idx[idx.size() - 1]]:
			var p: Vector3 = pts[e] + world.road_right(e) * off
			MeshKit.box(self, Vector3(0.7, 1.3, 0.7), p + Vector3(0, 0.5, 0), STONE)
			MeshKit.box(self, Vector3(0.8, 0.12, 0.8), p + Vector3(0, 1.2, 0), CAP)
	# Pilíře v řece pod mostem a oblouk (spodní hrana mostovky).
	var along := (pts[(bi + 1) % n] - pts[(bi - 1 + n) % n]).normalized()
	var right: Vector3 = world.road_right(bi)
	for k in [-1.0, 1.0]:
		var p: Vector3 = center + along * 4.2 * k
		var pier := MeshKit.box(self, Vector3(world.road_width + 2.4, 2.4, 1.2), Vector3.ZERO, STONE_DARK)
		pier.basis = Basis(right, Vector3.UP, along)
		pier.position = Vector3(p.x, center.y - 1.9, p.z)
	var deck := MeshKit.box(self, Vector3(world.road_width + 3.0, 0.5, PARAPET_HALF * 1.3), Vector3.ZERO, STONE)
	deck.basis = Basis(right, Vector3.UP, along)
	deck.position = center + Vector3(0, -0.5, 0)
	# Pár valounů u břehů.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 10:
		var side := -1.0 if i % 2 == 0 else 1.0
		var p := center + along * rng.randf_range(6.0, 11.0) * side + right * rng.randf_range(-8.0, 8.0)
		p.y = world.height_at(p.x, p.z)
		MeshKit.sphere(self, rng.randf_range(0.3, 0.7), p, STONE_DARK if i % 3 else STONE)
	MeshMerge.merge(self, [], 700.0)


## Kvádr natažený z bodu a do bodu b (průřez size.x × size.y), volitelně s kolizí.
func _segment(a: Vector3, b: Vector3, size: Vector3, color: Color, collide: bool) -> void:
	var len := a.distance_to(b)
	if len < 0.01:
		return
	var fwd := (b - a) / len
	var x := Vector3.UP.cross(fwd).normalized()
	var basis := Basis(x, fwd.cross(x), fwd)
	var m := MeshKit.box(self, Vector3(size.x, size.y, len + 0.05), Vector3.ZERO, color)
	m.basis = basis
	m.position = (a + b) * 0.5
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, size.y, len + 0.05)
		cs.shape = box
		body.add_child(cs)
		body.transform = Transform3D(basis, (a + b) * 0.5)
		add_child(body)
