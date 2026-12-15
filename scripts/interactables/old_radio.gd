extends Node3D
## Staré rádio na stole. E: zapnout → další stanice → ... → vypnout.
## Hraje stejné rádio jako v autě (autoload Radio).

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")
const RadioStation := preload("res://scripts/radio/radio_station.gd")

var _interactable: Interactable
var _dial_mat: StandardMaterial3D


func _ready() -> void:
	MeshKit.box(self, Vector3(0.5, 0.3, 0.22), Vector3(0, 0.15, 0), Color("8c5a3a"))
	MeshKit.box(self, Vector3(0.22, 0.2, 0.02), Vector3(-0.1, 0.15, 0.11), Color("d9c9a3"))
	_dial_mat = MeshKit.unique_mat(Color("ffc46b"), 0.0)
	MeshKit.box(self, Vector3(0.14, 0.06, 0.02), Vector3(0.14, 0.2, 0.11), Color.WHITE, _dial_mat)
	for x in [0.1, 0.18]:
		var knob := MeshKit.cylinder(self, 0.03, 0.03, Vector3(x, 0.08, 0.12), Color("2b2b30"))
		knob.rotation.x = PI / 2.0
	_interactable = Interactable.attach(self, "", Vector3(0.6, 0.45, 0.4), Vector3(0, 0.15, 0))
	_interactable.interacted.connect(_on_interacted)
	Radio.station_changed.connect(_on_station_changed)
	_on_station_changed(Radio.current_station(), Radio.is_on)


func _on_interacted(_by: Node) -> void:
	if not Radio.is_on:
		Radio.set_on(true)
	elif Radio.current == Radio.stations.size() - 1:
		Radio.set_on(false)
	else:
		Radio.next_station()


func _on_station_changed(_station: RadioStation, is_on: bool) -> void:
	_dial_mat.emission_energy_multiplier = 2.0 if is_on else 0.0
	if not is_on:
		_interactable.prompt = "Zapnout rádio"
	elif Radio.current == Radio.stations.size() - 1:
		_interactable.prompt = "Vypnout rádio"
	else:
		_interactable.prompt = "Přeladit stanici"
