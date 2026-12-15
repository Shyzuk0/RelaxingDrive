class_name RadioStation
extends Resource
## Jedna rozhlasová stanice. Nové stanice = nový .tres v res://resources/radio_stations/.

@export var station_name := "Stanice"
@export var frequency_mhz := 88.0
## Skladby. Pokud je prázdné i tracks_folder, hraje procedurální placeholder hudba.
@export var tracks: Array[AudioStream] = []
## Složka se skladbami (.ogg/.mp3/.wav) – načte se automaticky.
@export_dir var tracks_folder := ""

@export_group("Procedurální placeholder")
## Akordy jako MIDI noty, např. [PackedInt32Array(57, 60, 64), ...].
@export var chords: Array = []
@export var chord_seconds := 4.0
## Interval arpeggia v sekundách (0 = bez arpeggia).
@export var arp_interval := 0.5
## 0..1 – jak "jasně" zní (víc vyšších harmonických).
@export_range(0.0, 1.0) var brightness := 0.5
@export_range(0.0, 1.0) var volume := 0.6


func get_label() -> String:
	return "%s  %.1f FM" % [station_name, frequency_mhz]
