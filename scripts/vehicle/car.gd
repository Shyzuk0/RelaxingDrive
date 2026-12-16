extends VehicleBody3D
## Auto s manuální převodovkou, řízené z první osoby.
##
## Ovládání (viz Controls): W plyn, mezerník/S brzda, Shift spojka, A/D zatáčení,
## X ruční brzda, LEVÉ TLAČÍTKO MYŠI držet = ruka na řadicí páce (myš pak
## posouvá páku ve schématu H), L světla, V dálková, C pohled zvenku,
## F vystoupit, R rádio, Q/E stanice (E použije věc, na kterou se díváš).
##
## Pozn.: Godot bere +Z jako předek VehicleBody3D a kladné `steering` = doleva.
## Řidič sedí vlevo, tj. na +X.

const Interactable := preload("res://scripts/interaction/interactable.gd")
const ENGINE_SOUND := preload("res://scripts/vehicle/engine_sound.gd")
const Drivetrain := preload("res://scripts/vehicle/drivetrain.gd")
const CarModel := preload("res://scripts/vehicle/car_model.gd")
const MeshMerge := preload("res://scripts/util/mesh_merge.gd")
const CAR_SOUNDS := preload("res://scripts/vehicle/car_sounds.gd")
const GearOverlay := preload("res://scripts/vehicle/gear_overlay.gd")

## Schéma H: převod -> (sloupec, řada); řada -1 = dopředu (nahoru), 1 = dozadu.
const GATES_5 := {1: Vector2(-1, -1), 2: Vector2(-1, 1), 3: Vector2(0, -1),
		4: Vector2(0, 1), 5: Vector2(1, -1), -1: Vector2(1, 1)}
const GATES_6 := {-1: Vector2(-2, -1), 1: Vector2(-1, -1), 2: Vector2(-1, 1),
		3: Vector2(0, -1), 4: Vector2(0, 1), 5: Vector2(1, -1), 6: Vector2(1, 1)}
## Jak daleko od neutrálu se páka bez spojky dostane, než zaskřípe.
const GRIND_LIMIT := 0.35
const NEUTRAL_BAND := 0.2
const CHASE_OFFSET := Vector2(6.0, 2.2)

@export_group("Převodovka")
## Počet rychlostí vpřed (5 nebo 6).
@export_range(5, 6) var gear_count := 5
@export var peak_torque := 120.0
## Citlivost páky (kolik "brány" ujede jeden pixel myši).
@export var lever_sensitivity := 0.008
## Ladění síly motoru (násobí sílu na kola).
@export var power_scale := 1.6

@export_group("Jízda")
@export var brake_force := 70.0
@export var handbrake_force := 18.0
@export var rolling_brake := 0.15
## Odpor vzduchu (síla = k · v²).
@export var air_drag := 0.42
## Valivý odpor pneumatik v N.
@export var rolling_resistance := 160.0
@export var max_steer := 0.45
@export var steer_speed := 2.2
@export var max_exit_speed_kmh := 6.0

@export_group("Vzhled")
@export var body_color := Color("5fa8a0")
@export_enum("Hatchback", "Kombi") var body_style := 0
## Pes v autě (sedí vzadu, po sebrání deníku přeskočí dopředu).
@export var has_dog := false

## Hráč, který řídí (null = auto stojí prázdné).
var driver = null
## 0 = z kabiny (výchozí), 1 = zvenku. Přepíná se klávesou C.
var camera_mode := 0
var drivetrain := Drivetrain.new()
var low_beams_on := false
var high_beams_on := false
var handbrake_on := true

var _gates := {}
var _knob := Vector2.ZERO
var _grabbing := false
var _grind_cooldown := 0.0
var _look_yaw := 0.0
var _look_pitch := -0.08
var _sway := Vector3.ZERO
var _prev_velocity := Vector3.ZERO
var _enter_t := 1.0
var _enter_from := Transform3D.IDENTITY
var _traction_wheels := 2
var _brake_input := 0.0
var _engine  # engine_sound.gd
var _model := {}
var _overlay_layer: CanvasLayer
var _overlay  # gear_overlay.gd
var _door  # Interactable pro nastoupení
var _focus  # Interactable v kabině, na který se řidič dívá
var _last_prompt := ""
var _radio_text := ""

## Blinkry: "" / "left" / "right"; výstražná světla zvlášť.
var turn_signal := ""
var hazard_on := false
## Stěrače: 0 vyp, 1 pomalu (s přestávkou), 2 rychle.
var wiper_mode := 0
var _blink_t := 0.0
var _blink_lit := false
var _turn_armed := false
var _wiper_phase := 0.0
var _wiper_pause := 0.0
var _drops := 0.0
var _drop_seed := 0.0
var _sounds  # car_sounds.gd

## Automatická převodovka (volba, J když auto stojí). Režim "N" / "D" / "R".
var automatic := false
var _auto_mode := "N"
var _auto_shift_t := 0.0
var _auto_pending := 0
var _auto_cooldown := 0.0
## Tempomat (U): cílová rychlost v m/s, 0 = vypnuto.
var cruise_speed := 0.0
var window_open := false

@onready var chase_camera: Camera3D = $ChaseCamera
@onready var visual: Node3D = $Visual
var cockpit_camera: Camera3D


func _ready() -> void:
	add_to_group("player_cars")
	# Výchozí tlumení z projektu (0.1) by auto brzdilo jako kotva (~3 kN při 90 km/h)
	# a vyšší převody by nešly použít. Odpor řeší air_drag a rolling_resistance.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	_model = CarModel.build(self, visual, body_color, body_style)
	# ~150 krabic karoserie a interiéru → pár meshů (pohyblivé části zůstanou samostatně).
	MeshMerge.merge(visual, MeshMerge.nodes_in(_model))
	_limit_detail_range.call_deferred()
	_gates = GATES_6 if gear_count >= 6 else GATES_5
	drivetrain.gear_count = gear_count
	drivetrain.peak_torque = peak_torque
	_traction_wheels = 0
	for w in get_children():
		if w is VehicleWheel3D:
			if w.use_as_traction:
				_traction_wheels += 1
			drivetrain.wheel_radius = w.wheel_radius
	_traction_wheels = maxi(_traction_wheels, 1)

	# Nastupuje se dveřmi řidiče (levý bok = +X).
	_door = Interactable.attach(self, "Nastoupit do auta", Vector3(0.7, 1.4, 2.2), Vector3(1.05, 1.0, -0.1))
	_door.interacted.connect(_on_enter_requested)

	cockpit_camera = Camera3D.new()
	cockpit_camera.name = "CockpitCamera"
	cockpit_camera.fov = 72.0
	cockpit_camera.near = 0.06
	cockpit_camera.far = 1500.0
	add_child(cockpit_camera)
	_apply_cockpit_transform()
	chase_camera.current = false

	_engine = AudioStreamPlayer3D.new()
	_engine.name = "EngineSound"
	_engine.set_script(ENGINE_SOUND)
	_engine.position = Vector3(0, 0.8, 1.4)
	add_child(_engine)
	_sounds = AudioStreamPlayer3D.new()
	_sounds.name = "CarSounds"
	_sounds.set_script(CAR_SOUNDS)
	_sounds.position = Vector3(0, 0.9, 0.6)
	add_child(_sounds)

	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 2
	_overlay_layer.visible = false
	add_child(_overlay_layer)
	_overlay = GearOverlay.new()
	_overlay.gates = _gates
	_overlay.redline = drivetrain.redline_rpm
	_overlay_layer.add_child(_overlay)

	drivetrain.stalled.connect(func() -> void:
		GameEvents.toast("Motor chcípl. Sešlápni spojku (Shift) a znovu naskočí."))
	drivetrain.started.connect(func() -> void: _engine.clunk(0.6))
	drivetrain.grind.connect(_on_grind)
	drivetrain.over_rev.connect(func() -> void:
		if _grind_cooldown <= 0.0:
			_grind_cooldown = 0.8
			GameEvents.toast("Na tenhle převod jedeš moc rychle."))
	drivetrain.gear_changed.connect(func(_g: int) -> void:
		_engine.clunk(1.0)
		_overlay.flash())
	Settings.changed.connect(_update_overlay_visibility)
	GameEvents.photo_mode_changed.connect(func(_on: bool) -> void: _update_overlay_visibility())
	_update_lights()
	if Settings.get("automatic_gearbox") == true:
		automatic = true
	if has_dog:
		var dog := Node3D.new()
		dog.name = "Dog"
		dog.set_script(preload("res://scripts/vehicle/car_dog.gd"))
		dog.car = self
		add_child(dog)


func is_occupied() -> bool:
	return driver != null


func get_speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func get_camera() -> Camera3D:
	return cockpit_camera if camera_mode == 0 else chase_camera


# --- Nastupování -------------------------------------------------------------

func _on_enter_requested(by: Node) -> void:
	if driver or not by.has_method("set_active"):
		return
	var from_cam: Camera3D = get_viewport().get_camera_3d()
	_enter_from = from_cam.global_transform if from_cam else cockpit_camera.global_transform
	driver = by
	driver.set_active(false)
	camera_mode = 0
	_look_yaw = 0.0
	_look_pitch = -0.08
	_enter_t = 0.0
	cockpit_camera.current = true
	handbrake_on = true
	drivetrain.start_engine()
	_door.enabled = false
	_update_overlay_visibility()
	GameEvents.player_vehicle_changed.emit(true)
	GameEvents.toast("Shift spojka · drž levé tlačítko myši a řaď · X ruční brzda · L světla")


func _exit_car() -> void:
	if get_speed_kmh() > max_exit_speed_kmh:
		GameEvents.toast("Nejdřív zastav.")
		return
	_grabbing = false
	var side := global_basis.x.normalized()
	var exit_pos := global_position + side * 1.9 + Vector3.UP * 0.3
	driver.place(exit_pos, global_basis.z)
	driver.set_active(true)
	driver = null
	handbrake_on = true
	drivetrain.stop_engine()
	cockpit_camera.current = false
	chase_camera.current = false
	_door.enabled = true
	_set_focus(null)
	_update_overlay_visibility()
	GameEvents.player_vehicle_changed.emit(false)


func _update_overlay_visibility() -> void:
	_overlay_layer.visible = driver != null and Settings.hud_visible and not GameEvents.photo_mode


# --- Vstup -------------------------------------------------------------------

## Myš pro páku se čte v _input (před GUI a ostatními uzly), ať ji nic
## nesebere – řazení pak funguje stejně z kabiny i s kamerou zvenku.
func _input(event: InputEvent) -> void:
	if not driver or get_tree().paused:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if _grabbing:
				_grabbing = false
				_release_lever()
		elif captured:
			_grabbing = true
	elif event is InputEventMouseMotion and _grabbing:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			# Puštění tlačítka se někde ztratilo – pusť páku.
			_grabbing = false
			_release_lever()
			return
		move_lever(event.relative * lever_sensitivity)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not driver:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured and not _grabbing:
		_look_yaw = clampf(_look_yaw - event.relative.x * Settings.mouse_sensitivity, -2.2, 2.2)
		_look_pitch = clampf(_look_pitch - event.relative.y * Settings.mouse_sensitivity, -1.1, 0.75)
	elif event.is_action_pressed("exit_vehicle"):
		_exit_car()
	elif event.is_action_pressed("radio_next") and _focus:
		_focus.interact(driver)
	elif event.is_action_pressed("radio_toggle"):
		Radio.toggle()
	elif event.is_action_pressed("radio_next"):
		Radio.next_station()
	elif event.is_action_pressed("radio_prev"):
		Radio.prev_station()
	elif event.is_action_pressed("camera_toggle"):
		camera_mode = 1 - camera_mode
		cockpit_camera.current = camera_mode == 0
		chase_camera.current = camera_mode == 1
		if camera_mode == 1:
			chase_camera.global_position = _chase_target()
	elif event.is_action_pressed("headlights"):
		low_beams_on = not low_beams_on
		if not low_beams_on:
			high_beams_on = false
		_update_lights()
	elif event.is_action_pressed("high_beams"):
		high_beams_on = not high_beams_on
		_update_lights()
	elif event.is_action_pressed("handbrake"):
		handbrake_on = not handbrake_on
	elif event.is_action_pressed("turn_left"):
		set_turn_signal("" if turn_signal == "left" else "left")
	elif event.is_action_pressed("turn_right"):
		set_turn_signal("" if turn_signal == "right" else "right")
	elif event.is_action_pressed("hazard"):
		hazard_on = not hazard_on
		_sounds.switch_click()
	elif event.is_action_pressed("gearbox_mode"):
		if get_speed_kmh() > 3.0:
			GameEvents.toast("Převodovku přepneš, až auto stojí.")
		else:
			automatic = not automatic
			_auto_mode = "N"
			drivetrain.try_shift(0)
			_knob = Vector2.ZERO
			GameEvents.toast("Automat: plyn W, páka dopředu = D, zpátečka = R. Spojka netřeba." if automatic \
					else "Manuál: řaď myší se spojkou (Shift).")
	elif event.is_action_pressed("cruise_control"):
		if cruise_speed > 0.0:
			_cruise_off("Tempomat vypnutý")
		elif linear_velocity.dot(global_basis.z) < 8.0:
			GameEvents.toast("Tempomat jde zapnout od 30 km/h.")
		else:
			cruise_speed = linear_velocity.dot(global_basis.z)
			GameEvents.toast("Tempomat %d km/h" % roundi(cruise_speed * 3.6))
	elif event.is_action_pressed("car_window"):
		window_open = not window_open
		_sounds.switch_click()
		if GameEvents.has_signal("vehicle_window_changed"):
			GameEvents.vehicle_window_changed.emit(window_open)
		GameEvents.toast("Okýnko stažené – je slyšet venek." if window_open else "Okýnko zavřené.")
	elif event.is_action_pressed("wipers"):
		wiper_mode = (wiper_mode + 1) % 3
		_sounds.switch_click()
		GameEvents.toast(["Stěrače vypnuté", "Stěrače pomalu", "Stěrače rychle"][wiper_mode])


# --- Řadicí páka -------------------------------------------------------------

## Posune páku o `d` (v jednotkách brány: sloupec = 1, cesta do převodu = 1).
func move_lever(d: Vector2) -> void:
	var k := _knob
	if absf(k.y) <= NEUTRAL_BAND:
		# V neutrálu jde páka do stran.
		k.x = clampf(k.x + d.x, _min_col(), _max_col())
	var ny := clampf(k.y + d.y, -1.0, 1.0)
	if absf(ny) > NEUTRAL_BAND:
		var col := roundf(k.x)
		var g := _gear_at(col, signf(ny))
		if g == 0:
			ny = signf(ny) * NEUTRAL_BAND
		else:
			k.x = col
			# Bez spojky se páka do převodu nedostane (zaskřípe).
			if absf(ny) > GRIND_LIMIT and absf(k.y) <= GRIND_LIMIT and drivetrain.clutch < 0.7 and not automatic \
					and drivetrain.gear != g:
				ny = signf(ny) * GRIND_LIMIT
				_on_grind()
			# Zařadí se až na konci dráhy. Už zařazený převod páku nedrží
			# "přicvaknutou" – i pomalým tahem myši jde vždycky vyřadit.
			if absf(ny) >= 0.9 and drivetrain.gear != g:
				if automatic:
					if _auto_select(g):
						ny = signf(ny)
					else:
						ny = signf(ny) * GRIND_LIMIT
				elif drivetrain.try_shift(g):
					ny = signf(ny)
				else:
					ny = signf(ny) * GRIND_LIMIT
	k.y = ny
	if absf(k.y) < 0.6 and drivetrain.gear != 0 and (not automatic or absf(_knob.y) >= 0.6):
		drivetrain.try_shift(0)
		_auto_mode = "N"
	_knob = k


## Zařadí převod rovnou (pro testy a případné ovládání klávesnicí).
func shift_to(g: int) -> bool:
	if g == 0:
		_knob = Vector2(0, 0)
		return drivetrain.try_shift(0)
	if not _gates.has(g):
		return false
	if drivetrain.try_shift(g):
		_knob = _gates[g]
		return true
	return false


func _release_lever() -> void:
	# Napůl zasunutá páka se vrátí do neutrálu.
	if drivetrain.gear == 0 and absf(_knob.y) > NEUTRAL_BAND:
		_knob.y = 0.0


func _gear_at(col: float, row: float) -> int:
	for g: int in _gates:
		var p: Vector2 = _gates[g]
		if is_equal_approx(p.x, col) and is_equal_approx(p.y, row):
			return g
	return 0


func _min_col() -> float:
	var m := 0.0
	for g in _gates:
		m = minf(m, _gates[g].x)
	return m


func _max_col() -> float:
	var m := 0.0
	for g in _gates:
		m = maxf(m, _gates[g].x)
	return m


func _on_grind() -> void:
	if _grind_cooldown > 0.0:
		return
	_grind_cooldown = 0.6
	_engine.grind()
	GameEvents.toast("Skřííp! Při řazení drž spojku (Shift).")


# --- Fyzika ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_grind_cooldown = maxf(_grind_cooldown - delta, 0.0)
	var forward_speed := linear_velocity.dot(global_basis.z)
	var throttle_in := 0.0
	var clutch_in := 0.0
	var steer_input := 0.0
	_brake_input = 0.0
	if driver:
		throttle_in = Input.get_action_strength("throttle")
		clutch_in = Input.get_action_strength("clutch")
		_brake_input = Input.get_action_strength("brake")
		steer_input = Input.get_axis("move_right", "move_left")

	if driver:
		if cruise_speed > 0.0:
			if _brake_input > 0.05 or (not automatic and clutch_in > 0.5) or handbrake_on:
				_cruise_off("Tempomat vypnutý")
			else:
				throttle_in = maxf(throttle_in, clampf(0.25 + (cruise_speed - forward_speed) * 0.3, 0.0, 1.0))
		if automatic:
			clutch_in = _auto_update(delta, throttle_in, forward_speed)
			if _auto_shift_t > 0.0:
				throttle_in = 0.0
	var force: float = drivetrain.update(delta, throttle_in, clutch_in, forward_speed)
	engine_force = force * power_scale / _traction_wheels

	# Čím rychleji, tím menší rejd – auto je klidnější a stabilnější.
	var speed_ratio := clampf(absf(forward_speed) / 30.0, 0.0, 1.0)
	var steer_limit := lerpf(max_steer, max_steer * 0.35, speed_ratio)
	steering = move_toward(steering, steer_input * steer_limit, steer_speed * delta)

	brake = rolling_brake + _brake_input * brake_force
	if handbrake_on or not driver:
		brake = maxf(brake, handbrake_force)
	var v := linear_velocity
	if v.length_squared() > 0.01:
		apply_central_force(-v * v.length() * air_drag)
		if v.length_squared() > 0.25:
			apply_central_force(-v.normalized() * rolling_resistance)

	_engine.speed = absf(forward_speed)
	_engine.throttle = drivetrain.throttle
	_engine.rpm = drivetrain.rpm
	_engine.running = drivetrain.engine_on or drivetrain.is_starting()

	_update_brake_lights()
	if driver:
		_update_sway(delta)
		_update_cockpit_focus()
		GameEvents.vehicle_speed_changed.emit(get_speed_kmh())
	_prev_velocity = linear_velocity


func _process(delta: float) -> void:
	_update_interior_visuals(delta)
	_update_blinkers(delta)
	_update_wipers(delta)
	_sounds.horn = driver != null and Input.is_action_pressed("horn")
	if not driver:
		return
	if camera_mode == 0:
		_apply_cockpit_transform()
		if _enter_t < 1.0:
			_enter_t = minf(_enter_t + delta / 0.55, 1.0)
			var target := cockpit_camera.global_transform
			var t := ease(_enter_t, -2.0)
			cockpit_camera.global_transform = _enter_from.interpolate_with(target, t)
	else:
		var k := 1.0 - exp(-5.0 * delta)
		chase_camera.global_position = chase_camera.global_position.lerp(_chase_target(), k)
		chase_camera.look_at(global_position + Vector3.UP * 1.1 + _flat_forward() * 3.0)
	_update_overlay()


func _apply_cockpit_transform() -> void:
	# Kamera se při držení páky nehýbe – myš ovládá jen páku.
	var basis := Basis(Vector3.UP, PI + _look_yaw) * Basis(Vector3.RIGHT, _look_pitch)
	cockpit_camera.transform = Transform3D(basis, CarModel.DRIVER_EYE + _sway)


## Hlava se jemně pohupuje při zrychlování, brzdění a v zatáčkách.
func _update_sway(delta: float) -> void:
	var acc := (linear_velocity - _prev_velocity) / maxf(delta, 0.001)
	var local_acc := global_basis.inverse() * acc
	var target := Vector3(local_acc.x, local_acc.y * 0.5, local_acc.z) * -0.006
	target = target.limit_length(0.06)
	_sway = _sway.lerp(target, 1.0 - exp(-3.0 * delta))


func _chase_target() -> Vector3:
	return global_position - _flat_forward() * CHASE_OFFSET.x + Vector3.UP * CHASE_OFFSET.y


func _flat_forward() -> Vector3:
	var f := global_basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.001 else Vector3.FORWARD


## Paprsek z očí řidiče: věci uvnitř auta (např. deník) jde použít klávesou E.
func _update_cockpit_focus() -> void:
	if camera_mode != 0:
		_set_focus(null)
		return
	var from := cockpit_camera.global_position
	var to := from - cockpit_camera.global_basis.z * 1.6
	var q := PhysicsRayQueryParameters3D.create(from, to, Interactable.LAYER)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.exclude = [_door.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var it = hit.get("collider") if hit else null
	if it and not (it.get_script() == Interactable and it.enabled):
		it = null
	_set_focus(it)


func _set_focus(it) -> void:
	_focus = it
	var prompt: String = it.prompt if it else ""
	if prompt != _last_prompt:
		_last_prompt = prompt
		GameEvents.interaction_prompt_changed.emit(prompt)


# --- Světla a interiér --------------------------------------------------------

func _update_lights() -> void:
	for l: SpotLight3D in _model.low_beams:
		l.visible = low_beams_on or high_beams_on
	for l: SpotLight3D in _model.high_beams:
		l.visible = high_beams_on
	var on := low_beams_on or high_beams_on
	(_model.headlight_mat as StandardMaterial3D).emission_energy_multiplier = \
			4.0 if high_beams_on else (2.0 if on else 0.0)
	(_model.gauge_mat as StandardMaterial3D).emission_energy_multiplier = 0.35 if on else 0.0
	_set_lamp("low", on)
	_set_lamp("high", high_beams_on)


func set_turn_signal(side: String) -> void:
	turn_signal = side
	_turn_armed = false
	_sounds.switch_click()


## Blikání ~1,4 Hz. Blinkr se sám vypne, když volant po zatočení vrátíš zpět.
func _update_blinkers(delta: float) -> void:
	var active := turn_signal != "" or hazard_on
	if active:
		_blink_t += delta
	else:
		_blink_t = 0.0
	var lit := active and fmod(_blink_t, 0.72) < 0.38
	if lit != _blink_lit:
		_blink_lit = lit
		if driver:
			_sounds.tick(lit)
	var left := lit and (hazard_on or turn_signal == "left")
	var right := lit and (hazard_on or turn_signal == "right")
	var mats: Dictionary = _model.turn_mats
	(mats["left"] as StandardMaterial3D).emission_energy_multiplier = 3.0 if left else 0.0
	(mats["right"] as StandardMaterial3D).emission_energy_multiplier = 3.0 if right else 0.0
	_set_lamp("turn_left", left)
	_set_lamp("turn_right", right)
	if turn_signal != "":
		var into := steering if turn_signal == "left" else -steering
		if into > max_steer * 0.4:
			_turn_armed = true
		elif _turn_armed and absf(steering) < max_steer * 0.08:
			turn_signal = ""
			_turn_armed = false


## Stěrače a kapky na skle. Kapky přibývají podle deště, stěrač je setře.
func _update_wipers(delta: float) -> void:
	var rain: float = Weather.rain if "rain" in Weather else 0.0
	var snow: float = Weather.snow if "snow" in Weather else 0.0
	var wet := clampf(rain + snow * 0.6, 0.0, 1.0)
	var speed_bonus := clampf(get_speed_kmh() / 60.0, 0.0, 1.0)
	_drops = clampf(_drops + wet * (0.12 + speed_bonus * 0.25) * delta - (1.0 - wet) * 0.015 * delta, 0.0, 1.0)

	var arms: Array = _model.wipers
	if wiper_mode == 0 and _wiper_phase <= 0.0:
		pass
	elif _wiper_pause > 0.0:
		_wiper_pause -= delta
	else:
		var period := 1.5 if wiper_mode == 1 else 0.9
		var before := _wiper_phase
		_wiper_phase += delta / period
		if before < 0.5 and _wiper_phase >= 0.5:
			# Rameno nahoře – sklo setřené.
			_drops *= 0.08
			_drop_seed += 1.0
		if _wiper_phase >= 1.0:
			_wiper_phase = 0.0
			if wiper_mode == 1:
				_wiper_pause = 1.2
	var angle := sin(clampf(_wiper_phase, 0.0, 1.0) * PI) * 1.75
	for arm: Node3D in arms:
		arm.rotation.z = -angle
	var dm: ShaderMaterial = _model.drops_mat
	dm.set_shader_parameter("drops", _drops)
	dm.set_shader_parameter("time_seed", _drop_seed)


func _cruise_off(msg: String) -> void:
	cruise_speed = 0.0
	GameEvents.toast(msg)


## Automat zvolený pákou: dopředu = D, R = zpátečka (jen když auto skoro stojí).
func _auto_select(g: int) -> bool:
	var speed := linear_velocity.dot(global_basis.z)
	if g < 0:
		if speed > 1.5:
			GameEvents.toast("Na zpátečku až zastavíš.")
			return false
		_auto_mode = "R"
		return drivetrain.try_shift(-1, true)
	if speed < -1.5:
		GameEvents.toast("Nejdřív zastav.")
		return false
	_auto_mode = "D"
	return drivetrain.try_shift(1 if drivetrain.gear <= 0 else drivetrain.gear, true)


## Řídí převody a spojku automatu. Vrací, jak moc má být sešlápnutá spojka.
func _auto_update(delta: float, throttle_in: float, speed: float) -> float:
	if _auto_mode == "N" and throttle_in > 0.1 and absf(speed) < 1.0 and _brake_input < 0.05:
		_auto_mode = "D"
		drivetrain.try_shift(1, true)
		_knob = _gates[1]
	if not drivetrain.engine_on or _auto_mode == "N":
		return 1.0
	if _auto_shift_t > 0.0:
		_auto_shift_t -= delta
		if _auto_shift_t <= 0.15 and _auto_pending != 0:
			drivetrain.try_shift(_auto_pending, true)
			_auto_pending = 0
		return 1.0
	var g := drivetrain.gear
	# Rozhoduje se podle otáček kol (ne motoru – ten při řazení vyletí).
	var rpm := drivetrain.wheel_rpm(speed)
	_auto_cooldown = maxf(_auto_cooldown - delta, 0.0)
	if _auto_mode == "D":
		if absf(speed) < 2.0 and g > 1:
			drivetrain.try_shift(1, true)
		elif _auto_cooldown <= 0.0 and drivetrain.engagement() > 0.95:
			var up_rpm := 2600.0 + throttle_in * 2600.0
			if g < gear_count and rpm > up_rpm:
				_auto_pending = g + 1
				_auto_shift_t = 0.3
				_auto_cooldown = 1.0
				return 1.0
			if g > 1 and rpm < 1300.0 + throttle_in * 900.0:
				_auto_pending = g - 1
				_auto_shift_t = 0.3
				_auto_cooldown = 1.0
				return 1.0
	# Skoro stojí a nešlape se na plyn → spojka ven (jako měnič, nechcípne).
	if absf(speed) < 2.0 and throttle_in < 0.1 and rpm < 1100.0:
		return 1.0
	return 0.0


func _update_brake_lights() -> void:
	var braking := _brake_input > 0.05
	var on := low_beams_on or high_beams_on
	(_model.tail_mat as StandardMaterial3D).emission_energy_multiplier = \
			3.5 if braking else (1.0 if on else 0.15)
	var bl: OmniLight3D = _model.brake_light
	bl.visible = braking
	bl.light_energy = 1.2 if braking else 0.0
	var reversing := drivetrain.gear < 0 and drivetrain.engine_on
	(_model.reverse_mat as StandardMaterial3D).emission_energy_multiplier = 2.5 if reversing else 0.0


func _set_lamp(key: String, on: bool) -> void:
	var m: StandardMaterial3D = _model.lamps[key]
	m.emission_energy_multiplier = 2.5 if on else 0.0


func _update_interior_visuals(delta: float) -> void:
	var wheel: Node3D = _model.steering_wheel
	wheel.rotation.y = steering / max_steer * 1.7
	var lever: Node3D = _model.gear_lever
	var target := Vector3(-_knob.y * 0.32, 0.0, _knob.x * 0.28)
	lever.rotation = lever.rotation.lerp(target, 1.0 - exp(-25.0 * delta))
	(_model.handbrake_lever as Node3D).rotation.x = deg_to_rad(28.0 if handbrake_on else 6.0)
	var kmh := absf(linear_velocity.dot(global_basis.z)) * 3.6
	(_model.speed_needle as Node3D).rotation.z = deg_to_rad(lerpf(-135.0, 135.0, clampf(kmh / 180.0, 0.0, 1.0)))
	(_model.rpm_needle as Node3D).rotation.z = deg_to_rad(lerpf(-135.0, 135.0, clampf(drivetrain.rpm / 7000.0, 0.0, 1.0)))
	_set_lamp("handbrake", handbrake_on and driver != null)
	_set_lamp("engine", driver != null and not drivetrain.engine_on)
	var txt := _radio_label()
	if txt != _radio_text:
		_radio_text = txt
		(_model.radio_display as Label3D).text = txt


func _radio_label() -> String:
	if Radio.has_method("source_label"):
		return str(Radio.call("source_label"))
	if not Radio.is_on:
		return ""
	var st = Radio.current_station()
	return st.get_label() if st else ""


func _update_overlay() -> void:
	_overlay.knob = _knob
	_overlay.gear = drivetrain.gear
	_overlay.rpm = drivetrain.rpm
	_overlay.clutch = drivetrain.clutch
	_overlay.brake = _brake_input
	_overlay.throttle = drivetrain.throttle
	_overlay.engine_on = drivetrain.engine_on
	_overlay.grabbing = _grabbing
	var parts: PackedStringArray = []
	if high_beams_on:
		parts.append("dálková")
	elif low_beams_on:
		parts.append("světla")
	if handbrake_on:
		parts.append("ruční brzda")
	if cruise_speed > 0.0:
		parts.append("tempomat %d km/h" % roundi(cruise_speed * 3.6))
	if automatic:
		parts.append("automat " + _auto_mode)
	_overlay.lights_text = " · ".join(parts)


## Drobnosti v kabině (budíky, volant, páka, pes, deník…) jsou z dálky vidět jen
## jako pár pixelů – dál než pár desítek metrů se nekreslí (míň draw callů).
func _limit_detail_range() -> void:
	for path in ["Visual/Interior", "Dog", "PassengerSeat"]:
		var n := get_node_or_null(path)
		if n:
			_set_range(n, 35.0)


func _set_range(n: Node, dist: float) -> void:
	if n is GeometryInstance3D and (n as GeometryInstance3D).visibility_range_end == 0.0:
		(n as GeometryInstance3D).visibility_range_end = dist
	for c in n.get_children():
		_set_range(c, dist)
