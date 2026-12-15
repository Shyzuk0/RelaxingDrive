extends Node3D
## Ranní mlha v údolích: dvě průsvitné vrstvy nízko nad zemí, které jezdí s kamerou.
## Sílu a barvu posílá DayNightCycle přes skupinu "valley_mist" (set_mist).
## Na nízké kvalitě jen jedna vrstva.

const SHADER := preload("res://shaders/mist.gdshader")
const LAYERS := [[1.2, 1.4], [3.0, 2.5]]  # [výška vrstvy, měkkost]
const SIZE := 1100.0

var _mats: Array[ShaderMaterial] = []
var _layers: Array[MeshInstance3D] = []
var _amount := 0.0
var _drift := Vector2.ZERO


func build(world: Node3D) -> void:
	name = "ValleyMist"
	add_to_group("valley_mist")
	var height_tex: ImageTexture = world.make_grid_texture(true)
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	for spec: Array in LAYERS:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("height_map", height_tex)
		m.set_shader_parameter("noise_tex", world.noise_texture())
		m.set_shader_parameter("terrain_half_size", world.terrain_half_size)
		m.set_shader_parameter("grid_side", float(world.grid_side()))
		m.set_shader_parameter("layer_y", spec[0])
		m.set_shader_parameter("softness", spec[1])
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position.y = spec[0]
		mi.visible = false
		add_child(mi)
		_mats.append(m)
		_layers.append(mi)
	Settings.changed.connect(_update_visibility)


func set_mist(amount: float, color: Color) -> void:
	_amount = amount
	for m in _mats:
		m.set_shader_parameter("amount", amount)
		m.set_shader_parameter("mist_color", color)
	_update_visibility()


func _update_visibility() -> void:
	var low: bool = Settings.quality == Settings.Quality.LOW
	for i in _layers.size():
		_layers[i].visible = _amount > 0.01 and (i == 0 or not low)


func _process(delta: float) -> void:
	if _amount <= 0.01:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		# Posun po krocích, ať šum ve světě "nejede" s kamerou (šum je ve světových souřadnicích).
		var p := cam.global_position
		position = Vector3(snappedf(p.x, 50.0), 0.0, snappedf(p.z, 50.0))
	_drift += Vector2(0.0016, 0.0009) * delta
	for m in _mats:
		m.set_shader_parameter("drift", _drift)
