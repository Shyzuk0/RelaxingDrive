extends Node3D
## Provoz: pár klidných aut, která jezdí dokola po okružní silnici.
## Nejsou to fyzikální auta – jedou po křivce silnice (levné), mají ale kolizi
## (AnimatableBody3D), takže do nich nejde projet. Zpomalí za jiným autem,
## za hráčovým autem i před chodcem a rozsvítí brzdová světla.
## Počet aut podle Settings.quality. V noci svítí.

const CarModel := preload("res://scripts/vehicle/car_model.gd")
const MeshMerge := preload("res://scripts/util/mesh_merge.gd")
const ENGINE_SOUND := preload("res://scripts/vehicle/engine_sound.gd")

const COLORS := [Color("e6b8a2"), Color("9cc5a1"), Color("f2d388"), Color("a8c6e0"),
		Color("d9a5b3"), Color("c9c1e8"), Color("e8e3d3"), Color("b85c4a"), Color("6f8fa6")]
## Kolik metrů od středu silnice jede auto (pravý jízdní pruh).
const LANE_OFFSET := 1.75
const SAFE_GAP := 9.0
const RIDE_HEIGHT := 0.1

var _world
var _cars: Array[Dictionary] = []
var _points := PackedVector3Array()
var _rights := PackedVector3Array()
var _seg_len := PackedFloat32Array()
var _night := 0.0
var _sound: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("night_lights")
	_world = get_node_or_null("../World")
	if _world == null or not ("road_points" in _world) or _world.road_points.size() < 8:
		set_physics_process(false)
		return
	_rng.seed = 4242
	_points = _world.road_points
	var n := _points.size()
	_rights.resize(n)
	_seg_len.resize(n)
	for i in n:
		_rights[i] = _world.road_right(i)
		_seg_len[i] = maxf(_points[i].distance_to(_points[(i + 1) % n]), 0.01)
	_sound = AudioStreamPlayer3D.new()
	_sound.set_script(ENGINE_SOUND)
	_sound.volume_db = -4.0
	add_child(_sound)
	_spawn()
	Settings.changed.connect(_on_settings_changed)


func _target_count() -> int:
	match Settings.quality:
		Settings.Quality.LOW:
			return 3
		Settings.Quality.HIGH:
			return 8
	return 5


func _on_settings_changed() -> void:
	if _cars.size() != _target_count():
		for c in _cars:
			(c.body as Node).queue_free()
		_cars.clear()
		_spawn()


func _spawn() -> void:
	var n := _points.size()
	var count := _target_count()
	# Rozmístit rovnoměrně, ale ne u domu (auto by vyjelo hráči přímo před nos).
	var home := Vector3.ZERO
	if "car_spawn" in _world:
		home = _world.car_spawn.origin
	var placed := 0
	var tries := 0
	while placed < count and tries < 200:
		tries += 1
		var u := float(n) * (float(placed) + _rng.randf_range(0.1, 0.9)) / count
		var p := _points[int(u) % n]
		if Vector2(p.x - home.x, p.z - home.z).length() < 90.0:
			continue
		var dir := 1 if placed % 2 == 0 else -1
		_cars.append(_make_car(u, dir))
		placed += 1


func _make_car(u: float, dir: int) -> Dictionary:
	var body := AnimatableBody3D.new()
	body.name = "TrafficCar"
	body.sync_to_physics = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.75, 1.0, 3.9)
	shape.shape = box
	shape.position = Vector3(0, 0.9, 0)
	body.add_child(shape)
	var visual := Node3D.new()
	body.add_child(visual)
	add_child(body)
	var color: Color = COLORS[_rng.randi() % COLORS.size()]
	var model := CarModel.build(body, visual, color, _rng.randi() % 2, true)
	MeshMerge.merge(visual, MeshMerge.nodes_in(model), 450.0)
	var cruise := _rng.randf_range(13.0, 20.0)  # 47–72 km/h
	var car := {"body": body, "model": model, "u": u, "dir": dir,
			"speed": cruise * 0.8, "cruise": cruise, "braking": false}
	_place(car)
	_apply_lights(car)
	return car


func _physics_process(delta: float) -> void:
	var n := _points.size()
	var obstacles := _obstacles()
	var listener := _listener_pos()
	var nearest: Dictionary = {}
	var nearest_d := 1e9
	for car in _cars:
		var body: Node3D = car.body
		var fwd := body.global_basis.z
		var gap := 1e9
		# Ostatní auta v provozu ve stejném směru.
		for other in _cars:
			if other == car:
				continue
			var d := _ahead(body.global_position, fwd, (other.body as Node3D).global_position)
			gap = minf(gap, d)
		# Hráčova auta a hráč (kamera).
		for o: Vector3 in obstacles:
			gap = minf(gap, _ahead(body.global_position, fwd, o))
		var target: float = car.cruise
		# V ostrých zatáčkách trochu zpomalit.
		var i := int(car.u) % n
		var t0 := (_points[(i + 1) % n] - _points[i]).normalized()
		var t1 := (_points[(i + 8) % n] - _points[(i + 7) % n]).normalized()
		target *= lerpf(0.65, 1.0, clampf((t0.dot(t1) - 0.9) / 0.1, 0.0, 1.0))
		if gap < 40.0:
			target = minf(target, maxf((gap - SAFE_GAP) * 0.8, 0.0))
		var speed: float = car.speed
		var rate := 2.5 if target > speed else 7.0
		var new_speed := move_toward(speed, target, rate * delta)
		car.braking = new_speed < speed - 0.5 * delta or (new_speed < 0.3 and gap < 20.0)
		car.speed = new_speed
		# Posun po křivce silnice (u = index bodu, desetinná část = mezi body).
		var step: float = new_speed * delta / _seg_len[int(car.u) % n] * car.dir
		car.u = fposmod(car.u + step, float(n))
		_place(car)
		for w: Node3D in car.model.wheels:
			w.rotate_x(new_speed * delta / 0.38)
		_apply_lights(car)
		var dl := body.global_position.distance_squared_to(listener)
		if dl < nearest_d:
			nearest_d = dl
			nearest = car
	# Zvuk motoru jen u nejbližšího auta (generovaný zvuk je drahý).
	if not nearest.is_empty() and nearest_d < 70.0 * 70.0:
		var nb: Node3D = nearest.body
		_sound.global_position = nb.global_position + Vector3.UP * 0.6
		_sound.running = true
		_sound.speed = nearest.speed
		_sound.rpm = 1200.0 + nearest.speed * 110.0
		_sound.throttle = 0.0 if nearest.braking else 0.35
	else:
		_sound.running = false


## Vzdálenost k bodu před autem v jeho pruhu (1e9 = není před ním).
func _ahead(pos: Vector3, fwd: Vector3, other: Vector3) -> float:
	var rel := other - pos
	rel.y = 0.0
	var f := rel.dot(fwd)
	if f <= 0.5 or f > 45.0:
		return 1e9
	var lateral := absf(rel.dot(fwd.cross(Vector3.UP)))
	return f if lateral < 2.4 else 1e9


func _obstacles() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c in get_tree().get_nodes_in_group("player_cars"):
		out.append((c as Node3D).global_position)
	var cam := get_viewport().get_camera_3d()
	if cam:
		out.append(cam.global_position)
	return out


func _listener_pos() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else Vector3.ZERO


func _place(car: Dictionary) -> void:
	var n := _points.size()
	var u: float = car.u
	var i := int(u) % n
	var j := (i + 1) % n
	var f := u - floorf(u)
	var center := _points[i].lerp(_points[j], f)
	var right := _rights[i].lerp(_rights[j], f).normalized()
	var dir: int = car.dir
	var tangent := (_points[j] - _points[i]).normalized() * dir
	var pos := center + right * LANE_OFFSET * dir + Vector3.UP * RIDE_HEIGHT
	var basis := Basis.looking_at(-tangent, Vector3.UP)
	(car.body as Node3D).global_transform = Transform3D(basis, pos)


func _apply_lights(car: Dictionary) -> void:
	var m: Dictionary = car.model
	(m.headlight_mat as StandardMaterial3D).emission_energy_multiplier = 2.5 * _night
	var tail: StandardMaterial3D = m.tail_mat
	tail.emission_energy_multiplier = 3.5 if car.braking else 0.15 + _night * 0.9


## Volá DayNightCycle přes skupinu "night_lights".
func set_night(night: float) -> void:
	_night = night
