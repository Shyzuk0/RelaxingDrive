extends VehicleBody3D
## Auto: nastoupit (E), řídit (WASD), ruční brzda (mezerník), vystoupit (F),
## rádio (R zap/vyp, Q/E stanice). Kamera jede za autem.
## Pozn.: Godot bere +Z jako předek VehicleBody3D a kladné `steering` = doleva.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")
const ENGINE_SOUND := preload("res://scripts/vehicle/engine_sound.gd")
const CAMERA_PRESETS := [Vector2(6.5, 2.4), Vector2(4.6, 1.8)]

@export_group("Jízda")
@export var engine_power := 1800.0
@export var reverse_power := 1000.0
## Maximální rychlost vpřed v m/s (25 m/s = 90 km/h – pohodové tempo).
@export var max_speed := 25.0
@export var max_reverse_speed := 6.0
@export var brake_force := 30.0
@export var rolling_brake := 1.0
@export var max_steer := 0.45
@export var steer_speed := 2.5
@export var max_exit_speed_kmh := 8.0

@export_group("Kamera")
@export var camera_distance := 6.5
@export var camera_height := 2.4
@export var camera_smoothing := 6.0
@export var mouse_look_return_delay := 1.5

@export_group("Vzhled")
@export var body_color := Color("5fa8a0")

## Hráč, který řídí (null = auto stojí prázdné).
var driver = null
## Režim kamery: 0 = za autem, 1 = blíž, 2 = z kabiny. Přepíná se klávesou C.
var camera_mode := 0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _since_mouse := 99.0
var _engine  # engine_sound.gd
var _headlights: Array[SpotLight3D] = []
var _headlight_mat: StandardMaterial3D

@onready var camera: Camera3D = $ChaseCamera
@onready var visual: Node3D = $Visual


func _ready() -> void:
	add_to_group("night_lights")
	_build_placeholder_visual()
	var door: Interactable = Interactable.attach(self, "Nastoupit do auta", Vector3(2.4, 2.0, 4.6), Vector3(0, 1.0, 0))
	door.interacted.connect(_on_enter_requested)
	camera.current = false
	_engine = AudioStreamPlayer3D.new()
	_engine.name = "EngineSound"
	_engine.set_script(ENGINE_SOUND)
	_engine.position = Vector3(0, 0.8, 1.4)
	add_child(_engine)


func is_occupied() -> bool:
	return driver != null


func get_speed_kmh() -> float:
	return linear_velocity.length() * 3.6


# --- Nastupování -------------------------------------------------------------

func _on_enter_requested(by: Node) -> void:
	if driver or not by.has_method("set_active"):
		return
	driver = by
	driver.set_active(false)
	_snap_camera()
	camera.current = true
	GameEvents.player_vehicle_changed.emit(true)
	GameEvents.toast("F – vystoupit   R – rádio   Q/E – stanice")


func _exit_car() -> void:
	if get_speed_kmh() > max_exit_speed_kmh:
		GameEvents.toast("Nejdřív zastav.")
		return
	# Řidič vystupuje na levé straně (auto míří po +Z, takže vlevo je +X).
	var side := global_basis.x.normalized()
	var exit_pos := global_position + side * 2.2 + Vector3.UP * 0.3
	driver.place(exit_pos, global_basis.z)
	driver.set_active(true)
	driver = null
	camera.current = false
	GameEvents.player_vehicle_changed.emit(false)


func _unhandled_input(event: InputEvent) -> void:
	if not driver:
		return
	if event.is_action_pressed("exit_vehicle"):
		_exit_car()
	elif event.is_action_pressed("radio_toggle"):
		Radio.toggle()
	elif event.is_action_pressed("radio_next"):
		Radio.next_station()
	elif event.is_action_pressed("radio_prev"):
		Radio.prev_station()
	elif event.is_action_pressed("camera_toggle"):
		camera_mode = (camera_mode + 1) % 3
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_yaw -= event.relative.x * Settings.mouse_sensitivity
		_look_pitch = clampf(_look_pitch - event.relative.y * Settings.mouse_sensitivity, -0.5, 0.6)
		_since_mouse = 0.0


# --- Fyzika ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_engine.speed = linear_velocity.length()
	_engine.running = driver != null
	if not driver:
		engine_force = 0.0
		brake = 5.0
		steering = move_toward(steering, 0.0, steer_speed * delta)
		_engine.throttle = 0.0
		return

	var forward_speed := linear_velocity.dot(global_basis.z)
	var throttle := Input.get_axis("move_back", "move_forward")
	var steer_input := Input.get_axis("move_right", "move_left")

	# Čím rychleji, tím menší rejd – auto je klidnější a stabilnější.
	var speed_ratio := clampf(absf(forward_speed) / max_speed, 0.0, 1.0)
	var steer_limit := lerpf(max_steer, max_steer * 0.35, speed_ratio)
	steering = move_toward(steering, steer_input * steer_limit, steer_speed * delta)

	engine_force = 0.0
	brake = 0.0
	if throttle > 0.0:
		if forward_speed < -1.0:
			brake = brake_force * throttle
		else:
			engine_force = throttle * engine_power * clampf(1.0 - forward_speed / max_speed, 0.0, 1.0)
	elif throttle < 0.0:
		if forward_speed > 1.0:
			brake = brake_force * -throttle
		else:
			engine_force = throttle * reverse_power * clampf(1.0 + forward_speed / max_reverse_speed, 0.0, 1.0)
	else:
		brake = rolling_brake
	if Input.is_action_pressed("handbrake"):
		brake = brake_force
	_engine.throttle = absf(throttle)

	_update_camera(delta)
	GameEvents.vehicle_speed_changed.emit(get_speed_kmh())


func _update_camera(delta: float) -> void:
	# Pohled myší se po chvíli sám vrátí za auto.
	_since_mouse += delta
	if _since_mouse > mouse_look_return_delay:
		var k := 1.0 - exp(-2.0 * delta)
		_look_yaw = lerpf(_look_yaw, 0.0, k)
		_look_pitch = lerpf(_look_pitch, 0.0, k)
	var kmh := get_speed_kmh()
	camera.fov = lerpf(camera.fov, 70.0 + clampf(kmh / 90.0, 0.0, 1.0) * 8.0, 1.0 - exp(-2.0 * delta))
	if camera_mode == 2:
		var cabin := global_transform * Transform3D(Basis.IDENTITY, Vector3(0.38, 1.45, -0.1))
		var look := Basis(Vector3.UP, _look_yaw) * Basis(Vector3.RIGHT, _look_pitch)
		# Kamera míří po -Z, auto po +Z → otočit o 180°.
		camera.global_transform = Transform3D(cabin.basis * Basis(Vector3.UP, PI) * look, cabin.origin)
		return
	var target := _camera_target()
	camera.global_position = camera.global_position.lerp(target, 1.0 - exp(-camera_smoothing * delta))
	camera.look_at(global_position + Vector3.UP * 1.2 + _flat_forward() * 3.0)


func _snap_camera() -> void:
	camera.global_position = _camera_target()
	camera.look_at(global_position + Vector3.UP * 1.2 + _flat_forward() * 3.0)


func _camera_target() -> Vector3:
	var preset: Vector2 = CAMERA_PRESETS[mini(camera_mode, 1)]
	var back := (-_flat_forward()).rotated(Vector3.UP, _look_yaw)
	var dist := preset.x * cos(_look_pitch)
	var height := preset.y + preset.x * sin(_look_pitch)
	return global_position + back * dist + Vector3.UP * height


func _flat_forward() -> Vector3:
	var f := global_basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.001 else Vector3.FORWARD


# --- Noc ---------------------------------------------------------------------

## Volá DayNightCycle přes skupinu "night_lights". night: 0 = den, 1 = noc.
func set_night(night: float) -> void:
	for l in _headlights:
		l.light_energy = night * 4.0
		l.visible = night > 0.05
	_headlight_mat.emission_energy_multiplier = 0.3 + night * 4.0


# --- Placeholder vzhled (nahradit modelem auta) -----------------------------

func _build_placeholder_visual() -> void:
	var paint := MeshKit.mat(body_color)
	MeshKit.box(visual, Vector3(1.8, 0.6, 4.0), Vector3(0, 0.75, 0), body_color, paint)
	MeshKit.box(visual, Vector3(1.6, 0.55, 2.0), Vector3(0, 1.32, -0.3), body_color, paint)
	var glass := Color("2b3a5c")
	MeshKit.box(visual, Vector3(1.5, 0.42, 0.05), Vector3(0, 1.33, 0.71), glass)
	MeshKit.box(visual, Vector3(1.5, 0.42, 0.05), Vector3(0, 1.33, -1.31), glass)
	MeshKit.box(visual, Vector3(1.62, 0.4, 1.7), Vector3(0, 1.33, -0.3), glass)
	MeshKit.box(visual, Vector3(1.85, 0.12, 0.2), Vector3(0, 0.5, 2.02), Color("d9d4c7"))
	MeshKit.box(visual, Vector3(1.85, 0.12, 0.2), Vector3(0, 0.5, -2.02), Color("d9d4c7"))

	_headlight_mat = MeshKit.unique_mat(Color("fff1c4"), 0.3)
	var tail_mat := MeshKit.mat(Color("ff4d4d"), 1.5)
	for x in [-0.6, 0.6]:
		MeshKit.sphere(visual, 0.13, Vector3(x, 0.82, 2.0), Color.WHITE, _headlight_mat)
		MeshKit.box(visual, Vector3(0.3, 0.12, 0.05), Vector3(x, 0.85, -2.01), Color.RED, tail_mat)
		var spot := SpotLight3D.new()
		spot.position = Vector3(x, 0.82, 2.1)
		spot.rotation.y = PI  # SpotLight svítí po -Z, auto míří po +Z.
		spot.rotation.x = deg_to_rad(-4.0)
		spot.spot_range = 40.0
		spot.spot_angle = 32.0
		spot.light_color = Color("ffe9b8")
		spot.light_energy = 0.0
		spot.visible = false
		visual.add_child(spot)
		_headlights.append(spot)

	for wheel in get_children():
		if wheel is VehicleWheel3D:
			var tire := MeshKit.cylinder(wheel, wheel.wheel_radius, 0.28, Vector3.ZERO, Color("2a2a30"), -1.0, 14)
			tire.rotation.z = PI / 2.0
			MeshKit.cylinder(tire, wheel.wheel_radius * 0.55, 0.3, Vector3.ZERO, Color("cfcfd6"))
