extends Node3D
## Místa k objevení podél silnice.
##  - Stálá místa (mlýn, kaple, rozhledna…) se rozmístí podél celé smyčky podle
##    seedu světa, ale postaví se až když se k nim přiblížíš (a zase zmizí, když
##    odjedeš daleko) – na slabém PC se tak kreslí jen pár najednou.
##  - "Momenty" (srnky, liška, balón, ptáci, bludička) se generují za jízdy kus
##    před tebou a po čase zmizí. Každé kolo je tak trochu jiné.
## Potřebuje od světa: road_points, road_right(i), road_width, height_at(x, z),
## is_near_house(x, z, r), is_in_lake(x, z, margin), lake_center, world_seed.

const Catalog := preload("res://scripts/discovery/poi_catalog.gd")
const Lore := preload("res://scripts/discovery/lore.gd")
const PickupItem := preload("res://scripts/discovery/pickup_item.gd")

## Průměrná vzdálenost mezi stálými místy podél silnice (m).
@export var landmark_spacing := Vector2(42.0, 72.0)
## Postavit místo, když je kamera blíž než tohle; zbourat, když je dál než *_free.
@export var build_distance := 240.0
@export var free_distance := 300.0
## Po kolika sekundách (náhodně v rozmezí) se při jízdě objeví nový moment.
@export var moment_interval := Vector2(18.0, 40.0)
@export var max_moments := 4

## Seznam instancí: {kind, pos, basis, node, anims, seen, moment, born}.
var landmarks: Array = []
var moments: Array = []

var _discovery: Node
var _world: Node3D
var _car: Node3D
var _rng := RandomNumberGenerator.new()
var _glow: StandardMaterial3D
var _t := 0.0
var _scan_timer := 0.0
var _moment_timer := 8.0
var _toast_cooldown := 0.0
## Index prvního stálého místa každého druhu (tam leží suvenýr / stránka zápisků).
var _first_of_kind := {}


func setup(discovery: Node, world: Node3D, car: Node3D) -> void:
	_discovery = discovery
	_world = world
	_car = car
	add_to_group("night_lights")
	_glow = StandardMaterial3D.new()
	_glow.albedo_color = Color("ffd59a")
	_glow.emission_enabled = true
	_glow.emission = Color("ffcf88")
	_glow.emission_energy_multiplier = 0.3
	if Settings.quality == Settings.Quality.LOW:
		build_distance = 180.0
		free_distance = 230.0
	if _world == null or not ("road_points" in _world) or _world.road_points.is_empty():
		push_warning("PoiManager: svět bez silnice, místa se negenerují.")
		return
	_rng.seed = int(_world.get("world_seed")) + 7700 if _world.get("world_seed") != null else 7700
	_generate_landmarks()
	_place_lake_spots()
	for i in landmarks.size():
		landmarks[i].index = i
		if not _first_of_kind.has(landmarks[i].kind):
			_first_of_kind[landmarks[i].kind] = i
	discovery.changed.connect(_refresh_extras)
	print("Místa k objevení: %d podél silnice" % landmarks.size())


# --- Rozmístění -----------------------------------------------------------------

func _generate_landmarks() -> void:
	var pts: PackedVector3Array = _world.road_points
	var n := pts.size()
	var road_half: float = _world.road_width * 0.5
	var bag: Array[String] = []
	var next_at := _rng.randf_range(landmark_spacing.x, landmark_spacing.y) * 0.6
	var dist := 0.0
	for i in n:
		dist += pts[i].distance_to(pts[(i + 1) % n])
		if dist < next_at:
			continue
		if bag.is_empty():
			bag = Catalog.ids_of_type("landmark")
			_shuffle(bag)
		var first_side := 1.0 if _rng.randf() < 0.5 else -1.0
		var id := _pick_from_bag(bag, pts[i] + _world.road_right(i) * first_side * (road_half + 22.0))
		var k := Catalog.kind(id)
		var placed := false
		# Zkusíme obě strany a pár vzdáleností, než to vzdáme.
		for attempt in 6:
			var side := first_side if attempt < 3 else -first_side
			var off: Vector2 = k.offset
			var d := road_half + _rng.randf_range(off.x, off.y)
			var right: Vector3 = _world.road_right(i)
			var p: Vector3 = pts[i] + right * side * d
			if _spot_free(p, 26.0):
				landmarks.append(_make_instance(id, p, Basis.looking_at(right * side, Vector3.UP), false))
				placed = true
				break
		if placed:
			dist = 0.0
			next_at = _rng.randf_range(landmark_spacing.x, landmark_spacing.y)
		else:
			bag.push_front(id)


## Vezme z pytle druh, který se hodí do biomu v daném místě (když svět biomy zná).
func _pick_from_bag(bag: Array[String], probe: Vector3) -> String:
	if _world.has_method("biome_at"):
		var biome: String = _world.biome_at(probe.x, probe.z)
		for j in range(bag.size() - 1, -1, -1):
			if Catalog.fits_biome(bag[j], biome):
				var id := bag[j]
				bag.remove_at(j)
				return id
	return bag.pop_back()


func _place_lake_spots() -> void:
	if not ("lake_center" in _world):
		return
	var lc: Vector2 = _world.lake_center
	var house: Vector2 = _world.house_xz() if _world.has_method("house_xz") else Vector2.ZERO
	var out := (house - lc).normalized().rotated(0.7)
	if out == Vector2.ZERO:
		out = Vector2.RIGHT
	var r: float = _world.get("LAKE_RADIUS") if _world.get("LAKE_RADIUS") != null else 42.0
	var shore := lc + out * r * 0.92
	var water_y: float = _world.get("WATER_Y") if _world.get("WATER_Y") != null else -0.7
	var outward := Vector3(out.x, 0, out.y)
	var inst := _make_instance("pier", Vector3(shore.x, 0, shore.y), Basis.looking_at(-outward, Vector3.UP), false)
	inst.pos.y = water_y + 0.05
	inst.fixed_y = true
	landmarks.append(inst)


func _spot_free(p: Vector3, min_gap: float) -> bool:
	if _world.is_near_house(p.x, p.z, 45.0) or _world.is_in_lake(p.x, p.z, 10.0):
		return false
	if _world.has_method("road_distance_at") and _world.road_distance_at(p.x, p.z) < _world.road_width * 0.5 + 1.5:
		return false
	for l: Dictionary in landmarks:
		if (l.pos as Vector3).distance_to(p) < min_gap:
			return false
	for m: Dictionary in moments:
		if (m.pos as Vector3).distance_to(p) < 12.0:
			return false
	return true


func _make_instance(id: String, p: Vector3, b: Basis, is_moment: bool) -> Dictionary:
	p.y = _world.height_at(p.x, p.z) - 0.08
	return {kind = id, pos = p, basis = b, node = null, anims = [], seen = false,
			moment = is_moment, born = _t, seed = _rng.randi(), fixed_y = false, index = -1}


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


# --- Běh ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_t += delta
	_toast_cooldown -= delta
	_animate(delta)
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = 0.4
		_stream()
	_update_moments(delta)


func _view_pos() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else Vector3.ZERO


func _stream() -> void:
	var eye := _view_pos()
	_track_visited(eye)
	for l: Dictionary in landmarks:
		var d := eye.distance_to(l.pos)
		if l.node == null and d < build_distance:
			_build(l)
		elif l.node != null and d > free_distance:
			l.node.queue_free()
			l.node = null
			l.anims = []
		if l.node != null:
			_check_notice(l, d)
	for m: Dictionary in moments:
		_check_notice(m, eye.distance_to(m.pos))


func _build(inst: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Poi_%s" % inst.kind
	add_child(root)
	root.global_transform = Transform3D(inst.basis, inst.pos)
	var rng := RandomNumberGenerator.new()
	rng.seed = inst.seed
	inst.anims = Catalog.build(inst.kind, root, rng, _glow)
	var k := Catalog.kind(inst.kind)
	var solid: Vector3 = k.get("solid", Vector3.ZERO)
	if solid != Vector3.ZERO:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = solid
		shape.shape = box
		shape.position = Vector3(0, solid.y * 0.5, 0)
		body.add_child(shape)
		root.add_child(body)
	inst.node = root
	if not inst.moment:
		_add_extras(inst)


## Mapa: zapamatuje si, kudy hráč jel (nejbližší vzorek silnice do 30 m).
func _track_visited(eye: Vector3) -> void:
	var pts: PackedVector3Array = _world.road_points
	var best := INF
	var idx := -1
	for i in range(0, pts.size(), 2):
		var d := Vector2(eye.x - pts[i].x, eye.z - pts[i].z).length_squared()
		if d < best:
			best = d
			idx = i
	if idx >= 0 and best < 900.0:
		_discovery.mark_visited(idx, pts.size())
		_discovery.mark_visited((idx + 1) % pts.size(), pts.size())


## Suvenýr a stránka zápisků u prvního místa každého druhu.
func _add_extras(inst: Dictionary) -> void:
	var root: Node3D = inst.node
	if root == null or _first_of_kind.get(inst.kind, -1) != inst.get("index", -2):
		return
	var on_pier: bool = inst.kind == "pier"
	if Lore.SOUVENIRS.has(inst.kind) and not _discovery.has_souvenir(inst.kind) \
			and root.get_node_or_null("Souvenir") == null:
		var local := Vector3(0.35, 0.42, -2.0) if on_pier else Vector3(1.6, 0, 2.2)
		_spawn_pickup(root, "Souvenir", "souvenir", inst.kind, local, not on_pier)
	if _discovery.next_story_kind() == inst.kind and root.get_node_or_null("StoryPage") == null:
		var local := Vector3(-0.35, 0.42, -3.2) if on_pier else Vector3(-1.6, 0, 2.4)
		_spawn_pickup(root, "StoryPage", "story", inst.kind, local, not on_pier)


func _spawn_pickup(root: Node3D, node_name: String, kind: String, poi_kind: String,
		local: Vector3, snap_ground: bool) -> void:
	var item := Node3D.new()
	item.name = node_name
	item.set_script(PickupItem)
	item.kind = kind
	item.data = poi_kind
	root.add_child(item)
	item.position = local
	if snap_ground:
		var g := item.global_position
		g.y = _world.height_at(g.x, g.z) + 0.02
		item.global_position = g
	item.picked.connect(func() -> void:
		if kind == "souvenir":
			_discovery.collect_souvenir(poi_kind)
		else:
			_discovery.collect_story_page())


func _refresh_extras() -> void:
	for l: Dictionary in landmarks:
		if l.node != null:
			_add_extras(l)

## Jednou za instanci: když se k neobjevenému druhu přiblížíš, hra tě jemně upozorní.
func _check_notice(inst: Dictionary, d: float) -> void:
	if inst.seen:
		return
	var k := Catalog.kind(inst.kind)
	var notice: float = maxf(55.0, k.radius * 9.0)
	if inst.kind == "balloon":
		notice = 320.0
	if d > notice or not _is_visible(inst):
		return
	inst.seen = true
	if not inst.moment:
		_discovery.mark_seen(inst.index)
	if _discovery.is_found(inst.kind) or _toast_cooldown > 0.0:
		return
	_toast_cooldown = 9.0
	if _discovery.has_camera:
		GameEvents.toast("%s! Vyfoť to do deníku (drž pravé tlačítko myši)." % k.name)
	else:
		GameEvents.toast("%s. Škoda, že nemáš foťák – leží doma na stole." % k.name)


## Je místo vidět (před kamerou a nezakryté zdí nebo kopcem)?
func _is_visible(inst: Dictionary) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or inst.node == null:
		return false
	var aim: Vector3 = (inst.node as Node3D).global_position + Vector3.UP * (float(Catalog.kind(inst.kind).aim) + 0.5)
	if inst.kind in ["balloon", "birds", "wisp"]:
		aim = (inst.node as Node3D).get_child(0).global_position
	if not cam.is_position_in_frustum(aim):
		return false
	var exclude: Array[RID] = []
	if _car is CollisionObject3D:
		exclude.append((_car as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, aim, 1, exclude)
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	return (inst.node as Node).is_ancestor_of(hit.collider)


func _animate(delta: float) -> void:
	for list: Array in [landmarks, moments]:
		for inst: Dictionary in list:
			if inst.node == null:
				continue
			for a: Dictionary in inst.anims:
				var n: Node3D = a.n
				if not is_instance_valid(n):
					continue
				var speed: float = a.get("speed", 1.0)
				match a.t:
					"spin":
						n.rotate_object_local(Vector3.BACK, speed * delta)
					"bob":
						if not a.has("base"):
							a.base = n.position.y
						n.position.y = a.base + sin(_t * speed * TAU) * a.get("amp", 0.1)
					"sway":
						n.rotation.x = sin(_t * speed * TAU * 0.5) * a.get("amp", 0.2)
					"orbit":
						n.rotate_y(speed * delta)
					"graze":
						var g := sin(_t * speed + a.get("phase", 0.0)) * 0.5 + 0.5
						n.rotation.x = smoothstep(0.3, 0.7, g) * 1.15
					"wander":
						var r: float = a.get("range", 5.0)
						var s := sin(_t * speed * 0.25)
						n.position.x = s * r
						n.rotation.y = PI * 0.5 if cos(_t * speed * 0.25) > 0.0 else -PI * 0.5
					"hop":
						var ph := fmod(_t * speed * 0.4, 4.0)
						if ph < 1.0:
							n.position.z += delta * speed * 0.5
							n.position.y = sin(ph * PI) * 0.25
						else:
							n.position.y = 0.0
					"drift":
						n.position += n.global_basis.x * speed * delta
						inst.pos = n.global_position
					"wisp":
						if not a.has("base"):
							a.base = n.position
						var base: Vector3 = a.base
						n.position = base + Vector3(sin(_t * speed) * 2.0, sin(_t * speed * 2.3) * 0.35, cos(_t * speed * 0.7) * 2.0)


# --- Momenty (generované za jízdy) -----------------------------------------------

func _update_moments(delta: float) -> void:
	var eye := _view_pos()
	# Úklid: daleko za námi nebo moc staré. Bludičky zmizí ráno.
	for i in range(moments.size() - 1, -1, -1):
		var m: Dictionary = moments[i]
		var old: float = _t - m.born
		var far := eye.distance_to(m.pos) > 450.0 and old > 20.0
		var day_wisp: bool = m.kind == "wisp" and not Clock.is_night()
		if far or old > 300.0 or day_wisp:
			if m.node:
				m.node.queue_free()
			moments.remove_at(i)

	_moment_timer -= delta
	if _moment_timer > 0.0:
		return
	_moment_timer = _rng.randf_range(moment_interval.x, moment_interval.y)
	if moments.size() >= max_moments:
		return
	var speed := 0.0
	if _discovery.in_vehicle and _car is RigidBody3D:
		speed = (_car as RigidBody3D).linear_velocity.length()
	if not _discovery.in_vehicle:
		# Pěšky se momenty objevují méně často.
		if _rng.randf() < 0.5:
			return
	_spawn_moment(eye, speed)


func _spawn_moment(eye: Vector3, speed: float) -> void:
	var pts: PackedVector3Array = _world.road_points
	var n := pts.size()
	var nearest := 0
	var best := INF
	for i in n:
		var d := eye.distance_squared_to(pts[i])
		if d < best:
			best = d
			nearest = i
	# Směr jízdy (nebo pohledu, když jdeš pěšky).
	var tangent := (pts[(nearest + 1) % n] - pts[nearest]).normalized()
	var dir := 1
	if speed > 1.0 and _car is RigidBody3D:
		dir = 1 if (_car as RigidBody3D).linear_velocity.dot(tangent) >= 0.0 else -1
	else:
		var cam := get_viewport().get_camera_3d()
		if cam and (-cam.global_basis.z).dot(tangent) < 0.0:
			dir = -1
	var step := pts[0].distance_to(pts[1])
	var ahead := _rng.randf_range(150.0, 230.0) if speed > 4.0 else _rng.randf_range(60.0, 110.0)
	var idx := posmod(nearest + dir * int(ahead / step), n)

	var id := _pick_moment_kind()
	var k := Catalog.kind(id)
	for attempt in 5:
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var off: Vector2 = k.offset
		var right: Vector3 = _world.road_right(idx)
		var p: Vector3 = pts[idx] + right * side * (_world.road_width * 0.5 + _rng.randf_range(off.x, off.y))
		if id == "balloon" or _spot_free(p, 14.0):
			if _world.is_in_lake(p.x, p.z, 4.0) and id != "balloon" and id != "birds":
				continue
			var b := Basis(Vector3.UP, _rng.randf() * TAU)
			var inst := _make_instance(id, p, b, true)
			moments.append(inst)
			_build(inst)
			return


func _pick_moment_kind() -> String:
	var night := Clock.is_night()
	var pool: Array[String] = ["deer", "deer", "fox", "hare", "hare"]
	if night:
		pool.append_array(["wisp", "wisp", "wisp"])
	else:
		pool.append_array(["balloon", "birds", "birds"])
	# Neobjevené druhy mají přednost, ať je co přidat do deníku.
	var fresh := pool.filter(func(id: String) -> bool: return not _discovery.is_found(id))
	if not fresh.is_empty() and _rng.randf() < 0.6:
		return fresh[_rng.randi() % fresh.size()]
	return pool[_rng.randi() % pool.size()]


# --- Pro foťák -----------------------------------------------------------------------

## Všechna místa, která jsou právě postavená: {kind, aim (světová pozice), radius, range, node}.
func photo_candidates() -> Array:
	var out := []
	for list: Array in [landmarks, moments]:
		for inst: Dictionary in list:
			var node: Node3D = inst.node
			if node == null or not is_instance_valid(node):
				continue
			var k := Catalog.kind(inst.kind)
			var aim: Vector3 = node.global_position + Vector3.UP * float(k.aim)
			# Pohyblivé věci: míříme na jejich živou pozici.
			match inst.kind:
				"balloon":
					aim = node.get_child(0).global_position
				"birds":
					aim = node.get_child(0).global_position
				"wisp":
					aim = node.get_child(0).global_position
				"fox", "hare":
					aim = node.get_child(0).global_position + Vector3.UP * float(k.aim)
			out.append({kind = inst.kind, aim = aim, radius = float(k.radius),
					range = float(k.get("range", 90.0)), node = node})
	return out


## Volá DayNightCycle přes skupinu "night_lights".
func set_night(night: float) -> void:
	_glow.emission_energy_multiplier = 0.3 + night * 3.5
