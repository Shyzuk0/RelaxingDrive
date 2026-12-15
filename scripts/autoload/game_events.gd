extends Node
## Globální sběrnice signálů (autoload "GameEvents").
## Systémy o sobě navzájem nemusí vědět – jeden vyšle signál, HUD/zvuk/... ho chytí.

## Text nápovědy u předmětu, na který se hráč dívá ("" = nic).
signal interaction_prompt_changed(text: String)
## Krátká zpráva nahoře na obrazovce.
signal toast_requested(text: String)
## Hráč jde spát – HUD udělá zatmívačku a posune čas na target_hour.
signal sleep_requested(target_hour: float)
## Hráč nastoupil (true) / vystoupil (false).
signal player_vehicle_changed(in_vehicle: bool)
## Rychlost řízeného auta v km/h.
signal vehicle_speed_changed(kmh: float)
## Foto režim: skrytý HUD a zastavený čas.
signal photo_mode_changed(on: bool)
## Počasí se změnilo (Weather.State) / nové roční období (Weather.Season).
signal weather_changed(state: int)
signal season_changed(season: int)
## Blesk v dálce: směr od hráče k blesku (záblesk na obloze, hrom se zpožděním).
signal lightning(direction: Vector3)
## Hráč našel kazetu / desku (id ze sbírky Radio, název skladby).
signal cassette_found(id: String, title: String)
## Okýnko auta stažené (true) / vytažené (false) – mění, jak moc je slyšet příroda.
signal vehicle_window_changed(open: bool)

var photo_mode := false


func toast(text: String) -> void:
	toast_requested.emit(text)
