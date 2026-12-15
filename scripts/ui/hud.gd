extends CanvasLayer
## HUD: nápověda k interakci, hodiny s dnem a počasím, rádio, rychlost,
## krátké zprávy, nápověda kláves (F1) a zatmívačka při spaní.
## Skládá se v kódu z průhledných "kartiček" (UiStyle), ať nezakrývá krajinu.
## Klávesy v textech se berou z Controls, takže sedí i po přemapování.
##
## Zen režim (Settings.zen_mode): HUD i zprávy zmizí, zůstane jen tichá
## nápověda k věci, na kterou se díváš.

const RadioStation := preload("res://scripts/radio/radio_station.gd")
const UiStyle := preload("res://scripts/ui/ui_style.gd")

const MARGIN := 22.0
## Jak dlouho je nápověda kláves vidět po nastoupení / vystoupení.
const HELP_SECONDS := 10.0
const LMB := "#lmb"

## Nápověda: [akce (nebo pole akcí), popis]. Další části hry sem můžou přidat řádek.
var walk_help: Array = [
	[["move_forward", "move_left", "move_back", "move_right"], "chůze"],
	["sprint", "běh"],
	["interact", "použít věc"],
	["travel_home", "domů (drž)"],
	["zen_mode", "zen režim"],
	["toggle_hud", "skrýt HUD"],
	["pause_menu", "menu"],
]
var drive_help: Array = [
	["throttle", "plyn"],
	["brake", "brzda"],
	["clutch", "spojka"],
	[LMB, "drž a táhni = řazení"],
	[["move_left", "move_right"], "zatáčení"],
	["handbrake", "ruční brzda"],
	[["headlights", "high_beams"], "světla / dálková"],
	[["turn_left", "turn_right"], "blinkry"],
	["hazard", "výstražná světla"],
	["horn", "klakson"],
	["wipers", "stěrače"],
	["gearbox_mode", "automat / manuál"],
	["cruise_control", "tempomat"],
	["car_window", "okýnko"],
	[["radio_toggle", "radio_prev", "radio_next"], "rádio / stanice"],
	["cassette", "kazeta"],
	["camera_toggle", "kamera"],
	["exit_vehicle", "vystoupit"],
]

var _root: Control
var _hud: Control
var _prompt_box: PanelContainer
var _prompt_key: PanelContainer
var _prompt_text: Label
var _zen_prompt: Label
var _clock: Label
var _clock_info: Label
var _radio_card: PanelContainer
var _radio_head: Label
var _radio_text: Label
var _speed_card: PanelContainer
var _speed: Label
var _toast_card: PanelContainer
var _toast: Label
var _help_card: PanelContainer
var _help_list: VBoxContainer
var _help_hint: Label
var _fade: ColorRect
var _toast_tween: Tween
var _help_tween: Tween
var _in_vehicle := false
var _help_pinned := false
var _was_zen := false
var _prompt := ""
var _info_timer := 0.0


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_hud = _full_rect(_root)
	_build_center()
	_build_corners()
	_build_toast()
	_build_help()

	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.02, 0.06, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fade)

	GameEvents.interaction_prompt_changed.connect(_on_prompt)
	GameEvents.toast_requested.connect(_on_toast)
	GameEvents.sleep_requested.connect(_on_sleep)
	GameEvents.player_vehicle_changed.connect(_on_vehicle_changed)
	GameEvents.vehicle_speed_changed.connect(func(kmh: float) -> void: _speed.text = str(roundi(kmh)))
	Radio.station_changed.connect(_on_station_changed)
	Radio.now_playing_changed.connect(_set_radio_text)
	Settings.changed.connect(_on_settings_changed)
	Controls.bindings_changed.connect(func() -> void:
		_rebuild_help()
		_on_prompt(_prompt))
	GameEvents.photo_mode_changed.connect(func(on: bool) -> void:
		_update_visibility()
		if on:
			_flash("Foto režim – %s pro návrat" % Controls.key_label("photo_mode")))
	Game.menu_changed.connect(func(open: bool) -> void:
		if not open:
			_show_help_for(HELP_SECONDS))
	_was_zen = Settings.zen_mode
	_rebuild_help()
	_set_radio_text(Radio.source_label() if Radio.is_on else "")
	_update_visibility()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("help_toggle") and not get_tree().paused:
		_help_pinned = not _help_pinned
		if _help_pinned:
			_show_help_for(-1.0)
		else:
			_show_help_for(0.0)


func _process(delta: float) -> void:
	_clock.text = Clock.get_clock_text()
	# "F1 nápověda" jen když je nápověda schovaná.
	_help_hint.visible = _help_card.modulate.a < 0.05
	_info_timer -= delta
	if _info_timer <= 0.0:
		_info_timer = 1.0
		_clock_info.text = "Den %d · %s · %s" % [Weather.day + 1, Weather.season_name(), Weather.state_name()]


# --- Stavba -------------------------------------------------------------------------

func _full_rect(parent: Control) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


func _card(parent: Control, preset: Control.LayoutPreset, grow_h: Control.GrowDirection,
		grow_v: Control.GrowDirection, offset: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiStyle.card())
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	p.set_anchors_and_offsets_preset(preset)
	p.grow_horizontal = grow_h
	p.grow_vertical = grow_v
	p.position += offset
	return p


func _build_center() -> void:
	var dot := UiStyle.label("·", 30, Color(1, 1, 1, 0.8), true)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	dot.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dot.grow_vertical = Control.GROW_DIRECTION_BOTH
	_hud.add_child(dot)

	# Nápověda k interakci: [E] Nastoupit do auta
	_prompt_box = PanelContainer.new()
	_prompt_box.add_theme_stylebox_override("panel", UiStyle.card(10))
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_prompt_box.add_child(row)
	_prompt_key = UiStyle.key_badge("E", 17)
	row.add_child(_prompt_key)
	_prompt_text = UiStyle.label("", 20)
	row.add_child(_prompt_text)
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.offset_top = -170
	holder.offset_bottom = -110
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_prompt_box)
	_hud.add_child(holder)
	_prompt_box.visible = false

	# V zen režimu jen tichý text bez kartičky.
	_zen_prompt = UiStyle.label("", 17, Color(1, 1, 1, 0.55), true)
	_zen_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zen_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_zen_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_zen_prompt.offset_left = -300
	_zen_prompt.offset_right = 300
	_zen_prompt.offset_top = -150
	_zen_prompt.offset_bottom = -120
	_root.add_child(_zen_prompt)


func _build_corners() -> void:
	# Vpravo nahoře: hodiny, den, období, počasí.
	var clock_card := _card(_hud, Control.PRESET_TOP_RIGHT, Control.GROW_DIRECTION_BEGIN,
			Control.GROW_DIRECTION_END, Vector2(-MARGIN, MARGIN))
	var cb := VBoxContainer.new()
	cb.add_theme_constant_override("separation", -4)
	clock_card.add_child(cb)
	_clock = UiStyle.label("", 30)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cb.add_child(_clock)
	_clock_info = UiStyle.label("", 14, UiStyle.TEXT_DIM)
	_clock_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cb.add_child(_clock_info)

	# Vlevo dole: co hraje.
	_radio_card = _card(_hud, Control.PRESET_BOTTOM_LEFT, Control.GROW_DIRECTION_END,
			Control.GROW_DIRECTION_BEGIN, Vector2(MARGIN, -MARGIN))
	var rb := VBoxContainer.new()
	rb.add_theme_constant_override("separation", -2)
	_radio_card.add_child(rb)
	_radio_head = UiStyle.label("", 13, UiStyle.ACCENT)
	rb.add_child(_radio_head)
	_radio_text = UiStyle.label("", 18)
	rb.add_child(_radio_text)

	# Vpravo dole: rychlost (nad ní kreslí auto převod a otáčky).
	_speed_card = _card(_hud, Control.PRESET_BOTTOM_RIGHT, Control.GROW_DIRECTION_BEGIN,
			Control.GROW_DIRECTION_BEGIN, Vector2(-MARGIN, -12.0))
	var sb := HBoxContainer.new()
	sb.add_theme_constant_override("separation", 6)
	_speed_card.add_child(sb)
	_speed = UiStyle.label("0", 26)
	_speed.custom_minimum_size = Vector2(44, 0)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sb.add_child(_speed)
	var unit := UiStyle.label("km/h", 14, UiStyle.TEXT_DIM)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	sb.add_child(unit)


func _build_toast() -> void:
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_CENTER_TOP)
	holder.grow_horizontal = Control.GROW_DIRECTION_BOTH
	holder.offset_top = 30
	holder.offset_bottom = 80
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)
	_toast_card = PanelContainer.new()
	_toast_card.add_theme_stylebox_override("panel", UiStyle.card(12))
	_toast_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_toast_card)
	_toast = UiStyle.label("", 19)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_card.add_child(_toast)
	_toast_card.modulate.a = 0.0


func _build_help() -> void:
	_help_card = _card(_hud, Control.PRESET_TOP_LEFT, Control.GROW_DIRECTION_END,
			Control.GROW_DIRECTION_END, Vector2(MARGIN, MARGIN))
	_help_list = VBoxContainer.new()
	_help_list.add_theme_constant_override("separation", 3)
	_help_card.add_child(_help_list)
	_help_card.modulate.a = 0.0
	_help_hint = UiStyle.label("", 13, Color(1, 1, 1, 0.45), true)
	_help_hint.position = Vector2(MARGIN, MARGIN)
	_hud.add_child(_help_hint)


func _rebuild_help() -> void:
	for c in _help_list.get_children():
		c.queue_free()
	var items: Array = drive_help if _in_vehicle else walk_help
	for item: Array in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		var actions: Array = item[0] if item[0] is Array else [item[0]]
		var keys := HBoxContainer.new()
		keys.add_theme_constant_override("separation", 3)
		keys.custom_minimum_size = Vector2(118, 0)
		for a: String in actions:
			keys.add_child(UiStyle.key_badge("Levé tl." if a == LMB else Controls.key_label(a), 13))
		row.add_child(keys)
		row.add_child(UiStyle.label(item[1], 14))
		_help_list.add_child(row)
	_help_hint.text = "%s nápověda" % Controls.key_label("help_toggle")


## Ukáže nápovědu kláves na `seconds` (-1 = natrvalo, 0 = schovat).
func _show_help_for(seconds: float) -> void:
	if _help_tween:
		_help_tween.kill()
	_help_tween = create_tween()
	if seconds == 0.0:
		_help_tween.tween_property(_help_card, "modulate:a", 0.0, 0.4)
	else:
		_help_tween.tween_property(_help_card, "modulate:a", 1.0, 0.4)
		if seconds > 0.0:
			_help_tween.tween_interval(seconds)
			_help_tween.tween_property(_help_card, "modulate:a", 0.0, 1.2)
	_help_pinned = seconds < 0.0


# --- Viditelnost --------------------------------------------------------------------

func _update_visibility() -> void:
	var show := Settings.hud_visible and not GameEvents.photo_mode
	_hud.visible = show
	_speed_card.visible = _in_vehicle
	_radio_card.visible = _radio_text.text != ""
	_zen_prompt.visible = Settings.zen_mode and not GameEvents.photo_mode
	if Settings.zen_mode:
		_toast_card.modulate.a = 0.0


func _on_settings_changed() -> void:
	_update_visibility()
	if Settings.zen_mode != _was_zen:
		_was_zen = Settings.zen_mode
		if Settings.zen_mode:
			_flash("Zen režim · %s pro návrat" % Controls.key_label("zen_mode"), true)


## Krátká zpráva, která je vidět i se skrytým HUD.
func _flash(text: String, force := false) -> void:
	_on_toast(text, force)


# --- Události -------------------------------------------------------------------------

func _on_prompt(text: String) -> void:
	_prompt = text
	var key := Controls.key_label("radio_next" if _in_vehicle else "interact")
	_prompt_box.visible = text != ""
	_prompt_text.text = text
	(_prompt_key.get_child(0) as Label).text = key
	_zen_prompt.text = "%s · %s" % [key, text] if text != "" else ""


func _on_toast(text: String, force := false) -> void:
	if Settings.zen_mode and not force:
		return
	_toast.text = text
	# Dlouhé zprávy zalomit, krátké nechat v jednom řádku.
	var long := text.length() > 70
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if long else TextServer.AUTOWRAP_OFF
	_toast.custom_minimum_size.x = 640.0 if long else 0.0
	_toast_card.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(3.5 + text.length() * 0.02)
	_toast_tween.tween_property(_toast_card, "modulate:a", 0.0, 1.0)


func _on_station_changed(_station: RadioStation, is_on: bool) -> void:
	_set_radio_text(Radio.source_label() if is_on else "")


func _set_radio_text(text: String) -> void:
	text = text.strip_edges()
	if not Radio.is_on:
		text = ""
	if text == "":
		_radio_text.text = ""
	elif Radio.source == Radio.Source.CASSETTE:
		_radio_head.text = "▣  KAZETA"
		_radio_text.text = text.trim_prefix("▣ Kazeta:").strip_edges()
	else:
		# "♪  Stanice  ·  skladba" → nadpis stanice, pod ním skladba.
		var parts := text.trim_prefix("♪").strip_edges().split("  ·  ", false, 1)
		_radio_head.text = "♪  " + parts[0].to_upper()
		_radio_text.text = parts[1] if parts.size() > 1 else "ladím…"
	_radio_card.visible = _radio_text.text != ""


func _on_vehicle_changed(in_vehicle: bool) -> void:
	_in_vehicle = in_vehicle
	_speed.text = "0"
	_rebuild_help()
	_update_visibility()
	if not _help_pinned and not Game.in_menu:
		_show_help_for(HELP_SECONDS)


func _on_sleep(target_hour: float) -> void:
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.8)
	t.tween_callback(func() -> void:
		Clock.set_time(target_hour)
		GameEvents.toast("Dobré ráno." if target_hour < 12.0 else "Venku se stmívá. Je krásná noc."))
	t.tween_interval(0.6)
	t.tween_property(_fade, "color:a", 0.0, 1.2)
