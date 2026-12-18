extends Node3D
## Dalekohled u okna. V noci hvězdy, ve dne ptáci a mraky.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

const NIGHT_LINES := [
	"Hvězdy jsou dnes ostré jako špendlíky.",
	"Zahlédl jsi padající hvězdu. Něco si přej.",
	"Měsíc je tenký srpek. Krásně svítí.",
]
const DAY_LINES := [
	"Na kopci se pase pár ovcí. Asi.",
	"Vidíš silnici, jak se vine mezi stromy.",
	"Ve dne moc hvězd neuvidíš. V noci tu prý jdou najít souhvězdí.",
]

var _looks := 0


func _ready() -> void:
	var metal := Color("d7dbe6")
	for i in 3:
		var leg := MeshKit.cylinder(self, 0.02, 1.1, Vector3.ZERO, Color("3b3f52"))
		var a := TAU * i / 3.0
		leg.position = Vector3(cos(a) * 0.18, 0.52, sin(a) * 0.18)
		leg.rotation = Vector3(sin(a) * 0.3, 0, -cos(a) * 0.3)
	var tube := MeshKit.cylinder(self, 0.07, 0.9, Vector3(0, 1.15, 0.1), metal, 0.05)
	tube.rotation.x = deg_to_rad(-60.0)
	var it: Interactable = Interactable.attach(self, "Podívat se dalekohledem", Vector3(0.6, 1.5, 0.6), Vector3(0, 0.75, 0))
	it.interacted.connect(_on_interacted)


func _on_interacted(by: Node) -> void:
	# V noci se díváš na souhvězdí (scripts/discovery/stargazing.gd).
	var discovery := get_tree().get_first_node_in_group("discovery")
	if Clock.is_night() and discovery and discovery.stargazing:
		discovery.stargazing.start(self, by)
		return
	var lines: Array = NIGHT_LINES if Clock.is_night() else DAY_LINES
	GameEvents.toast(lines[_looks % lines.size()])
	_looks += 1
