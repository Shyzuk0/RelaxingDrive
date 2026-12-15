extends Area3D
## Komponenta "s tímhle jde něco udělat".
## Přidej ji jako potomka libovolného objektu (s CollisionShape3D uvnitř),
## připoj se na signál `interacted` a hotovo. Hráč ji najde paprskem z kamery.

signal interacted(by: Node)

## Fyzikální vrstva 4 = "interactable" (viz project.godot).
const LAYER := 1 << 3

## Text, který se ukáže hráči: "[E] <prompt>".
@export var prompt := "Použít"
@export var enabled := true


func _ready() -> void:
	collision_layer = LAYER
	collision_mask = 0


func interact(by: Node) -> void:
	if enabled:
		interacted.emit(by)


## Pomocník pro objekty skládané v kódu: vytvoří Interactable s krabicovým tvarem.
## Vrací Interactable (typ nejde napsat, skript se nemůže preloadovat sám).
static func attach(parent: Node3D, prompt_text: String, size: Vector3,
		offset := Vector3.ZERO):
	# Bez class_name (viz CLAUDE.md), proto načtení přes cestu.
	var it = load("res://scripts/interaction/interactable.gd").new()
	it.name = "Interactable"
	it.prompt = prompt_text
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = offset
	it.add_child(shape)
	parent.add_child(it)
	return it
