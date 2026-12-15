extends CharacterBody3D
## Hráč pěšky: pohled první osoby, chůze, interakce (E).

const Interactable := preload("res://scripts/interaction/interactable.gd")

@export var walk_speed := 3.5
@export var sprint_speed := 6.5
@export var jump_velocity := 4.2
@export var acceleration := 12.0
@export var head_bob := 0.035

## Je hráč pod kontrolou? (false = sedí v autě)
var active := true

var _bob_time := 0.0
var _focus: Interactable
var _last_prompt := ""

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * Settings.mouse_sensitivity)
		head.rotate_x(-event.relative.y * Settings.mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))
	elif event.is_action_pressed("interact") and _focus:
		get_viewport().set_input_as_handled()
		_focus.interact(self)


func _physics_process(delta: float) -> void:
	if not active:
		return
	if not is_on_floor():
		velocity += get_gravity() * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target := dir * speed
	var k := 1.0 - exp(-acceleration * delta)
	velocity.x = lerpf(velocity.x, target.x, k)
	velocity.z = lerpf(velocity.z, target.z, k)
	move_and_slide()
	_update_head_bob(delta)
	_update_focus()


## Jemné pohupování hlavy při chůzi (klidné, žádná nevolnost).
func _update_head_bob(delta: float) -> void:
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and flat_speed > 0.5:
		_bob_time += delta * flat_speed * 1.8
	var target := sin(_bob_time) * head_bob * clampf(flat_speed / walk_speed, 0.0, 1.5)
	camera.position.y = lerpf(camera.position.y, target, 1.0 - exp(-10.0 * delta))


func _update_focus() -> void:
	var hit: Object = ray.get_collider() if ray.is_colliding() else null
	var it := hit as Interactable
	if it and not it.enabled:
		it = null
	_focus = it
	var prompt := it.prompt if it else ""
	if prompt != _last_prompt:
		_last_prompt = prompt
		GameEvents.interaction_prompt_changed.emit(prompt)


## Zapne/vypne hráče (při nastupování do auta a vystupování).
func set_active(on: bool) -> void:
	active = on
	visible = on
	shape.set_deferred("disabled", not on)
	camera.current = on
	velocity = Vector3.ZERO
	if not on:
		_focus = null
		_last_prompt = ""
		GameEvents.interaction_prompt_changed.emit("")


## Postaví hráče na místo a natočí ho ve směru `look_dir`.
func place(pos: Vector3, look_dir: Vector3) -> void:
	global_position = pos
	look_dir.y = 0.0
	if look_dir.length_squared() > 0.001:
		rotation.y = atan2(-look_dir.x, -look_dir.z)
	head.rotation.x = 0.0
