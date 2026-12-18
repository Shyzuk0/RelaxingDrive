extends RefCounted
## Sloučí statické placeholder tvary (MeshKit) pod jedním uzlem do pár meshů –
## jeden mesh na materiál. Každý MeshInstance3D je jeden draw call, takže stavba
## ze sta krabic je pro slabou grafiku zbytečně drahá; po sloučení je to ~10 volání.
##
## Použití: postav všechno přes MeshKit a nakonec `MeshMerge.merge(koren)`.
## Sloučí se jen MeshInstance3D s `material_override`, které nejsou v `skip`
## (pohyblivé části, např. lopatky mlýna) a nemají vlastní skript.
## Materiály zůstanou stejné objekty, takže měnit záři (set_night) jde dál.


static func merge(root: Node3D, skip: Array[Node] = [], visibility_end := 0.0) -> int:
	var groups := {}  # Material -> Array[MeshInstance3D]
	_collect(root, root, skip, groups)
	var inv := root.global_transform.affine_inverse() if root.is_inside_tree() else Transform3D.IDENTITY
	var merged := 0
	for mat: Material in groups:
		var list: Array = groups[mat]
		if list.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi: MeshInstance3D in list:
			var xf := _relative_transform(root, mi, inv)
			for s in mi.mesh.get_surface_count():
				st.append_from(mi.mesh, s, xf)
		var out := MeshInstance3D.new()
		out.name = "Merged%d" % merged
		out.mesh = st.commit()
		out.material_override = mat
		if visibility_end > 0.0:
			out.visibility_range_end = visibility_end
		root.add_child(out)
		for mi: MeshInstance3D in list:
			mi.get_parent().remove_child(mi)
			mi.free()
		merged += 1
	return merged


static func _collect(root: Node3D, node: Node, skip: Array[Node], groups: Dictionary) -> void:
	for child in node.get_children():
		if child in skip or child.get_script() != null:
			continue
		# Mesh s potomky (kolize, světlo…) necháme být, ať o ně nepřijdeme.
		if child is MeshInstance3D and child.material_override and child.mesh \
				and child.mesh.get_surface_count() > 0 and child.get_child_count() == 0:
			var mat: Material = child.material_override
			if not groups.has(mat):
				groups[mat] = []
			groups[mat].append(child)
		_collect(root, child, skip, groups)


## Transformace uzlu vůči kořeni (funguje i mimo strom scény).
static func _relative_transform(root: Node3D, node: Node3D, inv: Transform3D) -> Transform3D:
	if root.is_inside_tree() and node.is_inside_tree():
		return inv * node.global_transform
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != root and n is Node3D:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Uzly ze slovníku (např. výsledek CarModel.build), které se hýbou a nesmí se slučovat:
## každá hodnota typu Node a každý Node v poli.
static func nodes_in(dict: Dictionary) -> Array[Node]:
	var out: Array[Node] = []
	for v in dict.values():
		if v is Node:
			out.append(v)
		elif v is Array:
			for item in v:
				if item is Node:
					out.append(item)
	return out
