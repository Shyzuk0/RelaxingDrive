extends CanvasLayer
## Loading screen (hlavní scéna projektu). Na pozadí načte svět (main.tscn),
## ukazuje postup a tipy, pak svět postaví, předá mu řízení a zmizí.
## Svět se staví na hlavním vlákně (generování terénu, stromů) – na pár vteřin
## se obraz zastaví, proto předtím vypíše "Stavím krajinu…".

const UiStyle := preload("res://scripts/ui/ui_style.gd")
const MAIN_SCENE := "res://scenes/main.tscn"
const BG_SHADER := preload("res://shaders/loading_bg.gdshader")

const TIPS := [
	"Na manuál: sešlápni spojku ({clutch}), drž levé tlačítko myši a táhni páku.",
	"Do rána se vyspíš v posteli. V noci je krajina pohádková.",
	"Kazety leží podél cest. V autě je přepínáš klávesou {cassette}.",
	"Podržením {travel_home} se kdykoli vrátíš domů.",
	"Zen režim ({zen_mode}) schová všechno kromě krajiny a hudby.",
	"Klávesy si můžeš změnit v menu Ovládání.",
	"Hra se ukládá sama. Rychlé uložení: {quick_save}.",
	"Některé stanice hrají jen v noci, místní chytíš jen v jejich kraji.",
	"Foťák leží doma na stole – fotky se lepí do deníku ({journal_toggle}).",
	"Nápovědu kláves ukáže {help_toggle}.",
]

var _bg: ColorRect
var _bar_fill: Panel
var _bar_value := 0.0
var _target := 0.0
var _status: Label
var _tip: Label
var _root: Control
var _tip_index := 0
var _tip_timer := 0.0
var _building := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_tip_index = randi() % TIPS.size()
	_show_tip()
	ResourceLoader.load_threaded_request(MAIN_SCENE)


func _process(delta: float) -> void:
	_bg.material.set_shader_parameter("aspect", _bg.size.x / maxf(_bg.size.y, 1.0))
	_bar_value = move_toward(_bar_value, _target, delta * 1.2)
	_bar_fill.anchor_right = _bar_value
	_tip_timer += delta
	if _tip_timer > 5.0:
		_tip_timer = 0.0
		_tip_index = (_tip_index + 1) % TIPS.size()
		_show_tip()
	if _building:
		return
	var progress := []
	var st := ResourceLoader.load_threaded_get_status(MAIN_SCENE, progress)
	match st:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_target = 0.1 + float(progress[0]) * 0.55
		ResourceLoader.THREAD_LOAD_LOADED:
			_building = true
			_build_world()
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_building = true
			_status.text = "Svět se nepodařilo načíst. Zkus hru spustit znovu."


func _build_world() -> void:
	_target = 0.7
	_status.text = "Stavím krajinu…"
	# Nech obrazovku překreslit, než se hlavní vlákno na chvíli zaměstná.
	while _bar_value < 0.69:
		await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var ps := ResourceLoader.load_threaded_get(MAIN_SCENE) as PackedScene
	var t0 := Time.get_ticks_msec()
	var world := ps.instantiate()
	var tree := get_tree()
	var old_scene := tree.current_scene
	tree.root.add_child(world)
	tree.current_scene = world
	print("Svět postaven za %d ms" % (Time.get_ticks_msec() - t0))
	if old_scene != self and old_scene != null:
		old_scene.queue_free()
	_status.text = "Hotovo"
	_target = 1.0
	_bar_value = 1.0
	_bar_fill.anchor_right = 1.0
	await tree.process_frame
	await tree.process_frame
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.9)
	await tw.finished
	queue_free()


func _show_tip() -> void:
	var text: String = TIPS[_tip_index]
	for action: String in Controls.BINDINGS.keys() + ["journal_toggle"]:
		text = text.replace("{%s}" % action, Controls.key_label(action))
	_tip.text = text
	_tip.modulate.a = 0.0
	create_tween().tween_property(_tip, "modulate:a", 1.0, 0.6)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = BG_SHADER
	_bg.material = mat
	_root.add_child(_bg)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 110
	box.offset_right = -110
	box.offset_top = 150
	box.offset_bottom = -70
	box.add_theme_constant_override("separation", 6)
	_root.add_child(box)
	box.add_child(UiStyle.label("Relaxing Drive", 72, UiStyle.TEXT, true))
	box.add_child(UiStyle.label("klidná cesta krajinou", 24, UiStyle.ACCENT, true))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)

	_tip = UiStyle.label("", 19, UiStyle.TEXT, true)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_tip)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	box.add_child(gap)
	var bar := Panel.new()
	bar.custom_minimum_size = Vector2(0, 8)
	bar.add_theme_stylebox_override("panel", UiStyle.box(Color(1, 1, 1, 0.18), 4))
	box.add_child(bar)
	_bar_fill = Panel.new()
	_bar_fill.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.ACCENT, 4))
	_bar_fill.anchor_bottom = 1.0
	_bar_fill.anchor_right = 0.0
	bar.add_child(_bar_fill)
	_status = UiStyle.label("Načítám…", 15, UiStyle.TEXT_DIM, true)
	box.add_child(_status)
