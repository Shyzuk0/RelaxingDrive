extends Node3D
## Místo se zvukem (potok, vodopád, vesnice, pobřeží…). Vlož ho do scény
## nebo vytvoř v kódu a nastav `kind` a `radius`. Ambience si ho najde
## přes skupinu "sound_zones" a pustí odpovídající zvuk – čím blíž, tím hlasitěji.
##
## Známé druhy: "stream" (potok), "waterfall", "lake", "coast", "village", "forest", "indoor".

@export var kind := "stream"
@export var radius := 40.0


func _ready() -> void:
	add_to_group("sound_zones")


## 0..1 podle vzdálenosti posluchače.
func weight_at(pos: Vector3) -> float:
	return 1.0 - smoothstep(radius * 0.3, radius, global_position.distance_to(pos))
