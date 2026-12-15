extends Node3D
## Postel – vyspat se do rána, nebo si zdřímnout do večera (ať vidíš noc).

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

@export var morning_hour := 7.0
@export var evening_hour := 21.0

var _interactable: Interactable


func _ready() -> void:
	MeshKit.box(self, Vector3(1.6, 0.35, 2.2), Vector3(0, 0.2, 0), Color("8a5a3c"))
	MeshKit.box(self, Vector3(1.5, 0.18, 2.1), Vector3(0, 0.46, 0), Color("f1ece2"))
	MeshKit.box(self, Vector3(1.52, 0.2, 1.3), Vector3(0, 0.5, 0.35), Color("6b8fd6"))
	MeshKit.box(self, Vector3(0.9, 0.14, 0.4), Vector3(0, 0.62, -0.8), Color("ffffff"))
	MeshKit.box(self, Vector3(1.6, 0.9, 0.1), Vector3(0, 0.45, -1.1), Color("8a5a3c"))
	MeshKit.solid_box(self, Vector3(1.6, 0.6, 2.2), Vector3(0, 0.3, 0))
	_interactable = Interactable.attach(self, "", Vector3(1.8, 1.0, 2.4), Vector3(0, 0.5, 0))
	_interactable.interacted.connect(_on_interacted)


func _process(_delta: float) -> void:
	_interactable.prompt = "Vyspat se do rána" if Clock.is_night() else "Zdřímnout si do večera"


func _on_interacted(_by: Node) -> void:
	GameEvents.sleep_requested.emit(morning_hour if Clock.is_night() else evening_hour)
