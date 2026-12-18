extends Node3D
## Pes v autě: sedí vzadu za spolujezdcem, a jakmile vezmeš deník ze sedadla
## spolujezdce, přeskočí dopředu. Kouká z okna, vrtí ocasem, za jízdy vyplazuje
## jazyk. E (při pohledu na něj z kabiny) = pohladit.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

const REAR_SPOT := Vector3(-0.4, 0.8, -1.12)
const FRONT_SPOT := Vector3(-0.38, 0.81, -0.3)

var car: Node3D
var _head: Node3D
var _tail: Node3D
var _tongue: Node3D
var _t := 0.0
var _happy := 0.0
var _look_target := 0.0
var _look_timer := 0.0
var _front := false
var _check := 0.0


func _ready() -> void:
	position = REAR_SPOT
	var fur := Color("c98f5a")
	var light := Color("f1dcc0")
	var dark := Color("3a2a22")
	# Tělo (sedí), hruď, tlapky.
	var body := MeshKit.sphere(self, 0.16, Vector3(0, 0.14, -0.04), fur)
	body.scale = Vector3(0.9, 1.15, 1.1)
	MeshKit.sphere(self, 0.1, Vector3(0, 0.2, 0.08), light).scale = Vector3(1.0, 1.3, 0.8)
	for x in [-0.06, 0.06]:
		MeshKit.cylinder(self, 0.03, 0.18, Vector3(x, 0.06, 0.1), light, -1.0, 8)
	# Hlava s čenichem a ušima.
	_head = Node3D.new()
	_head.position = Vector3(0, 0.36, 0.06)
	add_child(_head)
	MeshKit.sphere(_head, 0.1, Vector3.ZERO, fur)
	var snout := MeshKit.sphere(_head, 0.055, Vector3(0, -0.03, 0.09), light)
	snout.scale = Vector3(1.0, 0.8, 1.3)
	MeshKit.sphere(_head, 0.02, Vector3(0, -0.01, 0.16), dark)
	for x in [-0.04, 0.04]:
		MeshKit.sphere(_head, 0.014, Vector3(x, 0.03, 0.085), dark)
		var ear := MeshKit.box(_head, Vector3(0.04, 0.09, 0.02), Vector3(x * 2.0, 0.02, -0.01), fur.darkened(0.25))
		ear.rotation.z = 0.5 * signf(x)
	_tongue = MeshKit.box(_head, Vector3(0.03, 0.005, 0.05), Vector3(0, -0.07, 0.12), Color("e2747c"))
	_tongue.visible = false
	# Ocas.
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.08, -0.18)
	add_child(_tail)
	var tail_mesh := MeshKit.cylinder(_tail, 0.02, 0.16, Vector3(0, 0.08, 0), fur, 0.01, 6)
	tail_mesh.rotation.x = -0.4
	var it = Interactable.attach(self, "Pohladit psa", Vector3(0.3, 0.45, 0.4), Vector3(0, 0.22, 0))
	it.interacted.connect(_on_pet)


func _on_pet(_by: Node) -> void:
	_happy = 3.0
	GameEvents.toast(["Hodnej pes.", "Pes spokojeně funí.", "Vrtí ocasem jako o život."][randi() % 3])


func _process(delta: float) -> void:
	_t += delta
	_happy = maxf(_happy - delta, 0.0)
	var speed := 0.0
	if car is RigidBody3D:
		speed = (car as RigidBody3D).linear_velocity.length()
	# Ocas: rychleji, když je šťastný nebo se jede.
	var wag := 4.0 + (10.0 if _happy > 0.0 else 0.0) + clampf(speed * 0.3, 0.0, 4.0)
	_tail.rotation.z = sin(_t * wag) * (0.5 if _happy > 0.0 else 0.25)
	# Občas se podívá jinam (z okna, dopředu, na řidiče).
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = randf_range(1.5, 4.5)
		_look_target = [0.0, -0.8, -0.5, 0.6, 0.0][randi() % 5]
	_head.rotation.y = lerpf(_head.rotation.y, _look_target, 1.0 - exp(-3.0 * delta))
	_head.position.y = 0.36 + sin(_t * 1.7) * 0.004 + (sin(_t * 14.0) * 0.006 if speed > 8.0 else 0.0)
	_tongue.visible = speed > 8.0 or _happy > 0.0
	# Jakmile je sedadlo spolujezdce volné (deník sebraný), přeskočí dopředu.
	_check -= delta
	if not _front and _check <= 0.0:
		_check = 1.0
		var d := get_tree().get_first_node_in_group("discovery")
		if d == null or d.get("has_journal") == true:
			_front = true
			var tw := create_tween()
			tw.tween_property(self, "position", (position + FRONT_SPOT) * 0.5 + Vector3.UP * 0.25, 0.3)
			tw.tween_property(self, "position", FRONT_SPOT, 0.3)
