extends Node3D
## "Kazetová budka" u silnice: dřevěná budka na kůlu, uvnitř svítí kazeta.
## E = sebrat kazetu do sbírky (Radio). V autě se pak pustí klávesou K.
## Rozmisťuje je scripts/audio/ambience.gd; jde je ale vložit i ručně do scény.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

## Id kazety = název souboru v assets/music/ bez .ogg (např. "kazeta_bistro").
@export var cassette_id := ""

const TAPE_COLORS := [Color("e8734a"), Color("5fa8a0"), Color("e0b64a"), Color("8a7bd1"),
		Color("d9667f"), Color("6fae7a"), Color("4f86c6"), Color("c98a4b")]

var _tape: Node3D
var _glow_mat: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	add_to_group("night_lights")
	if cassette_id.is_empty() or Radio.has_item(cassette_id):
		queue_free()
		return
	var wood := Color("8a6446")
	MeshKit.box(self, Vector3(0.12, 1.1, 0.12), Vector3(0, 0.55, 0), wood)
	# Budka se stříškou, otevřená dopředu (+Z).
	MeshKit.box(self, Vector3(0.62, 0.04, 0.42), Vector3(0, 1.12, 0), wood)
	MeshKit.box(self, Vector3(0.04, 0.4, 0.42), Vector3(-0.29, 1.32, 0), wood)
	MeshKit.box(self, Vector3(0.04, 0.4, 0.42), Vector3(0.29, 1.32, 0), wood)
	MeshKit.box(self, Vector3(0.62, 0.4, 0.04), Vector3(0, 1.32, -0.19), wood)
	var roof := MeshKit.box(self, Vector3(0.75, 0.05, 0.55), Vector3(0, 1.56, 0.02), Color("b5533c"))
	roof.rotation.x = -0.12

	var idx := absi(cassette_id.hash()) % TAPE_COLORS.size()
	_tape = Node3D.new()
	_tape.position = Vector3(0, 1.28, 0.02)
	add_child(_tape)
	_glow_mat = MeshKit.unique_mat(TAPE_COLORS[idx], 0.4)
	MeshKit.box(_tape, Vector3(0.3, 0.19, 0.04), Vector3.ZERO, Color.WHITE, _glow_mat)
	MeshKit.box(_tape, Vector3(0.2, 0.07, 0.045), Vector3(0, 0.02, 0), Color("f4efe4"))
	for x in [-0.05, 0.05]:
		var reel := MeshKit.cylinder(_tape, 0.022, 0.05, Vector3(x, 0.02, 0), Color("2b2b30"))
		reel.rotation.x = PI / 2.0

	var it = Interactable.attach(self, "Sebrat kazetu „%s“" % Radio.item_title(cassette_id),
			Vector3(0.8, 0.8, 0.8), Vector3(0, 1.3, 0))
	it.interacted.connect(_on_take)


func _process(delta: float) -> void:
	if _tape:
		_t += delta
		_tape.rotation.y = sin(_t * 0.8) * 0.35
		_tape.position.y = 1.28 + sin(_t * 1.6) * 0.015


func set_night(night: float) -> void:
	if _glow_mat:
		_glow_mat.emission_energy_multiplier = lerpf(0.4, 2.2, night)


func _on_take(_by: Node) -> void:
	Radio.add_to_collection(cassette_id)
	var chime := AudioStreamPlayer.new()
	chime.bus = "Effects"
	chime.stream = load("res://assets/sfx/pickup_chime.ogg")
	get_tree().current_scene.add_child(chime)
	chime.play()
	chime.finished.connect(chime.queue_free)
	GameEvents.toast("Našel jsi kazetu „%s“. V autě ji pustíš klávesou K, doma na gramofonu."
			% Radio.item_title(cassette_id))
	queue_free()
