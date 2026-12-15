extends Node3D
## Dveře na pantu. Počátek uzlu = pant, dveře vedou po +X.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

@export var door_width := 1.2
@export var door_height := 2.15
@export var open_angle_deg := 100.0
@export var open_time := 0.6

var is_open := false
var _pivot: Node3D
var _interactable: Interactable
var _tween: Tween


func _ready() -> void:
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	var body := MeshKit.solid_box(_pivot, Vector3(door_width, door_height, 0.08),
			Vector3(door_width * 0.5, door_height * 0.5, 0))
	body.name = "Panel"
	MeshKit.box(_pivot, Vector3(door_width, door_height, 0.08),
			Vector3(door_width * 0.5, door_height * 0.5, 0), Color("6e4a35"))
	MeshKit.sphere(_pivot, 0.05, Vector3(door_width - 0.12, 1.0, 0.07), Color("e0c060"))
	MeshKit.sphere(_pivot, 0.05, Vector3(door_width - 0.12, 1.0, -0.07), Color("e0c060"))
	_interactable = Interactable.attach(_pivot, "Otevřít dveře",
			Vector3(door_width, door_height, 0.3), Vector3(door_width * 0.5, door_height * 0.5, 0))
	_interactable.interacted.connect(_on_interacted)


func _on_interacted(_by: Node) -> void:
	is_open = not is_open
	_interactable.prompt = "Zavřít dveře" if is_open else "Otevřít dveře"
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var target := deg_to_rad(open_angle_deg) if is_open else 0.0
	_tween.tween_property(_pivot, "rotation:y", target, open_time)
