extends Node3D
## Lucerna na sloupku u dveří. V noci se sama rozsvítí, E ji zhasne/rozsvítí.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

@export var light_color := Color("ffb46b")

var _manual := false
var _is_on := false
var _light: OmniLight3D
var _glass: StandardMaterial3D
var _interactable: Interactable


func _ready() -> void:
	add_to_group("night_lights")
	var dark := Color("3b2f2f")
	var red := Color("b8423a")
	MeshKit.box(self, Vector3(0.1, 1.2, 0.1), Vector3(0, 0.6, 0), Color("6e4a35"))
	MeshKit.cylinder(self, 0.16, 0.06, Vector3(0, 1.23, 0), red, 0.18)
	_glass = MeshKit.unique_mat(light_color, 0.0)
	MeshKit.cylinder(self, 0.11, 0.24, Vector3(0, 1.38, 0), light_color, 0.11, 10, _glass)
	MeshKit.cylinder(self, 0.05, 0.12, Vector3(0, 1.56, 0), red, 0.24, 10)
	MeshKit.cylinder(self, 0.02, 0.06, Vector3(0, 1.64, 0), dark)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 1.4, 0)
	_light.omni_range = 7.0
	_light.light_color = light_color
	_light.light_energy = 1.6
	add_child(_light)
	_interactable = Interactable.attach(self, "", Vector3(0.5, 1.8, 0.5), Vector3(0, 0.9, 0))
	_interactable.interacted.connect(_on_interacted)
	_apply(false)


func _on_interacted(_by: Node) -> void:
	_manual = true
	_apply(not _is_on)


func set_night(night: float) -> void:
	if not _manual:
		_apply(night > 0.5)


func _apply(on: bool) -> void:
	_is_on = on
	_light.visible = on
	_glass.emission_energy_multiplier = 3.0 if on else 0.0
	_interactable.prompt = "Zhasnout lucernu" if on else "Rozsvítit lucernu"
