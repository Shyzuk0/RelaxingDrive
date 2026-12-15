extends Node3D
## Hlavní scéna: poskládá svět dohromady (dům, auto, hráč) podle toho,
## co vygeneroval World.

@onready var world = $World  # world.gd (bez typu kvůli vlastním vlastnostem)
@onready var house: Node3D = $House
@onready var car: VehicleBody3D = $Car
@onready var player: CharacterBody3D = $Player


func _ready() -> void:
	# World._ready() už proběhl (potomci jsou "ready" dřív než rodič).
	house.global_transform = world.house_site
	car.global_transform = world.car_spawn
	player.global_transform = house.get_node("PlayerSpawn").global_transform
	GameEvents.toast.call_deferred("Vítej doma. Auto čeká venku – dojdi k němu a zmáčkni E.")
