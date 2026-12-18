extends Resource
## Jedna rozhlasová stanice. Nové stanice = nový .tres v res://resources/radio_stations/.

@export var station_name := "Stanice"
@export var frequency_mhz := 88.0
## Skladby. Pokud je prázdné i tracks_folder, hraje procedurální placeholder hudba.
@export var tracks: Array[AudioStream] = []
## Složka se skladbami (.ogg/.mp3/.wav) – načte se automaticky.
@export_dir var tracks_folder := ""

@export_group("Moderátor")
## Složka s hláškami moderátora (prázdné = tracks_folder/dj).
## Názvy souborů: ident_0.ogg, time_morning_0.ogg, weather_rain_0.ogg,
## season_winter_0.ogg, hour_08_0.ogg, back_<skladba>_0.ogg (viz tools/audio_gen/build_dj.py).
@export_dir var dj_folder := ""
## Šance (0..1), že mezi dvěma skladbami promluví moderátor.
@export_range(0.0, 1.0) var dj_chance := 0.45

@export_group("Vysílání")
## Stanice dává přednost skladbám, které sedí k ročnímu období a počasí
## (podle slov v názvu souboru, viz Radio.SEASON_WORDS).
@export var seasonal := false
## Stanice vysílá jen v noci (od soumraku do svítání). Ve dne je na frekvenci šum.
@export var night_only := false
## Místní stanice: chytí se jen v okolí vysílače (a/nebo výš v kopcích).
@export var is_local := false
## Biomy, kde je místní stanice slyšet naplno (např. "lake", "coast", "mountain").
@export var home_biomes: PackedStringArray = []
## Vysílač: poloha a dosah (pro místní stanice bez biomu).
@export var tower_position := Vector3.ZERO
@export var tower_range := 0.0
## Výška, od které se signál začne chytat / kdy je čistý (horské stanice). 0 = nepoužít.
@export var altitude_min := 0.0
@export var altitude_full := 0.0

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


func get_dj_folder() -> String:
	if not dj_folder.is_empty():
		return dj_folder
	if tracks_folder.is_empty():
		return ""
	return tracks_folder.path_join("dj")
