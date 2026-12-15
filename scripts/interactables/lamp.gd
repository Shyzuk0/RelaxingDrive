extends Node3D
## Stolní lampa – rozsvítit/zhasnout.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

@export var is_on := true
@export var light_color := Color("ffcf8a")

var _light: OmniLight3D
var _shade_mat: StandardMaterial3D
var _interactable: Interactable


func _ready() -> void:
	MeshKit.cylinder(self, 0.12, 0.04, Vector3(0, 0.02, 0), Color("3b3f52"))
	MeshKit.cylinder(self, 0.02, 0.35, Vector3(0, 0.2, 0), Color("3b3f52"))
	_shade_mat = MeshKit.unique_mat(light_color, 0.0)
	MeshKit.cylinder(self, 0.2, 0.22, Vector3(0, 0.45, 0), light_color, 0.1, 12, _shade_mat)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.4, 0)
	_light.omni_range = 6.0
	_light.light_color = light_color
	_light.shadow_enabled = not Graphics.low_quality
	add_child(_light)
	_interactable = Interactable.attach(self, "", Vector3(0.5, 0.6, 0.5), Vector3(0, 0.3, 0))
	_interactable.interacted.connect(_toggle)
	_apply()


func _toggle(_by: Node) -> void:
	is_on = not is_on
	_apply()


func _apply() -> void:
	_light.visible = is_on
	_light.light_energy = 1.4
	_shade_mat.emission_energy_multiplier = 2.0 if is_on else 0.0
	_interactable.prompt = "Zhasnout lampu" if is_on else "Rozsvítit lampu"
