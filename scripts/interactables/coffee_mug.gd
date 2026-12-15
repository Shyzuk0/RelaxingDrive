extends Node3D
## Hrnek kafe. Nic zásadního – jen malá radost.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

const LINES := [
	"Usrkneš kafe. Pořád teplé.",
	"Kafe voní. Venku zpívají ptáci.",
	"Dopil jsi. Čas vyrazit na cestu?",
	"Ještě doušek. Nikam nespěcháš.",
]

var _sips := 0


func _ready() -> void:
	MeshKit.cylinder(self, 0.05, 0.1, Vector3(0, 0.05, 0), Color("e8e2f0"))
	MeshKit.cylinder(self, 0.042, 0.005, Vector3(0, 0.098, 0), Color("4a2f22"))
	var handle := MeshKit.box(self, Vector3(0.02, 0.06, 0.03), Vector3(0.06, 0.05, 0), Color("e8e2f0"))
	handle.name = "Handle"
	var it: Interactable = Interactable.attach(self, "Napít se kafe", Vector3(0.25, 0.25, 0.25), Vector3(0, 0.06, 0))
	it.interacted.connect(_on_interacted)


func _on_interacted(_by: Node) -> void:
	GameEvents.toast(LINES[_sips % LINES.size()])
	_sips += 1
