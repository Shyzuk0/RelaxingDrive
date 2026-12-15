extends Node
## Nastavení hry (autoload "Settings"): kvalita grafiky, hlasitosti, HUD, zen, myš.
## Ukládá se do user://settings.cfg. Kdo chce reagovat na změnu, připojí se
## na signál `changed`.
##
## Kvalitu jde vynutit z příkazové řádky: `-- --low`, `-- --medium`, `-- --high`.

signal changed

enum Quality { LOW, MEDIUM, HIGH }

const PATH := "user://settings.cfg"
const BUSES := ["Music", "Ambience", "Effects"]
## Podíl rozlišení 3D podle kvality (HUD zůstává ostrý).
const RENDER_SCALE := [0.6, 0.85, 1.0]

var quality: Quality = Quality.MEDIUM
var hud_visible := true
## Zen režim: žádné UI ani nápovědy, jen krajina a hudba (klávesa Z / menu).
var zen_mode := false
var _hud_before_zen := true
var mouse_sensitivity := 0.0025
## Délka herního dne v minutách.
var day_length_minutes := 20.0
var volumes := {"Music": 0.8, "Ambience": 0.7, "Effects": 0.7}
## Běží grafika na procesoru (llvmpipe)? Pak doporučujeme LOW.
var software_rendering := false

## Zkratka pro systémy, které řeší jen "slabý stroj ano/ne".
var low_quality: bool:
	get:
		return quality == Quality.LOW


func _enter_tree() -> void:
	_create_buses()
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	software_rendering = adapter.contains("llvmpipe") or adapter.contains("software") \
			or adapter.contains("swiftshader")
	var has_saved := _load()
	if not has_saved and software_rendering:
		quality = Quality.LOW
	var args := OS.get_cmdline_user_args()
	if "--low" in args:
		quality = Quality.LOW
	elif "--medium" in args:
		quality = Quality.MEDIUM
	elif "--high" in args:
		quality = Quality.HIGH
	print("Grafika: %s (%s)" % [quality_name(quality), adapter])
	_apply_audio()


func _ready() -> void:
	Clock.day_length_minutes = day_length_minutes
	_apply_viewport()


func quality_name(q: Quality) -> String:
	return ["nízká", "střední", "vysoká"][q]


func set_quality(q: Quality) -> void:
	quality = q
	_apply_viewport()
	_save_and_notify()


func set_volume(bus: String, value: float) -> void:
	volumes[bus] = clampf(value, 0.0, 1.0)
	_apply_audio()
	_save_and_notify()


func set_hud_visible(on: bool) -> void:
	hud_visible = on
	# Zobrazení HUDu zen režim ukončí.
	if on:
		zen_mode = false
	_save_and_notify()


func set_zen_mode(on: bool) -> void:
	if on == zen_mode:
		return
	zen_mode = on
	if on:
		_hud_before_zen = hud_visible
		hud_visible = false
	else:
		hud_visible = _hud_before_zen
	_save_and_notify()


func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = value
	_save_and_notify()


func set_day_length(minutes: float) -> void:
	day_length_minutes = minutes
	Clock.day_length_minutes = minutes
	_save_and_notify()


# --- Interní -----------------------------------------------------------------

func _create_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master")


func _apply_audio() -> void:
	for bus in BUSES:
		var idx := AudioServer.get_bus_index(bus)
		var v: float = volumes.get(bus, 0.8)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(idx, v <= 0.001)


func _apply_viewport() -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = RENDER_SCALE[quality]
	vp.msaa_3d = Viewport.MSAA_2X if quality == Quality.HIGH else Viewport.MSAA_DISABLED


func _save_and_notify() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("ui", "hud_visible", hud_visible)
	cfg.set_value("ui", "zen_mode", zen_mode)
	cfg.set_value("ui", "hud_before_zen", _hud_before_zen)
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("game", "day_length_minutes", day_length_minutes)
	for bus in BUSES:
		cfg.set_value("audio", bus, volumes[bus])
	cfg.save(PATH)
	changed.emit()


func _load() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return false
	quality = cfg.get_value("graphics", "quality", quality)
	hud_visible = cfg.get_value("ui", "hud_visible", hud_visible)
	zen_mode = cfg.get_value("ui", "zen_mode", zen_mode)
	_hud_before_zen = cfg.get_value("ui", "hud_before_zen", true)
	mouse_sensitivity = cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity)
	day_length_minutes = cfg.get_value("game", "day_length_minutes", day_length_minutes)
	for bus in BUSES:
		volumes[bus] = cfg.get_value("audio", bus, volumes[bus])
	return true
