extends Node3D
## Vizuál počasí a ročních období. Čte autoload Weather a nastavuje:
## - globální parametry shaderů (barva listí a trávy, sníh, mokro, vítr),
##   které čtou terén, tráva, stromy, silnice a voda (palette.gdshaderinc),
## - částice kolem kamery: déšť, sníh, padající listí (podzim), okvětní
##   lístky (jaro),
## - jemnou vinětaci přes obraz.
## Počty částic se řídí Settings.quality.

const PARTICLE_SHADER := preload("res://shaders/weather_particle.gdshader")
const VIGNETTE_SHADER := preload("res://shaders/vignette.gdshader")

## Barvy podle období: [listí (rgb, síla), tráva (rgb, síla), podzim, květy]
const SEASON_LOOK := {
	Weather.Season.SPRING: [Color("a3d66b"), 0.35, Color("96d06c"), 0.35, 0.0, 1.0],
	Weather.Season.SUMMER: [Color("7db85a"), 0.1, Color("8cc164"), 0.1, 0.0, 0.0],
	Weather.Season.AUTUMN: [Color("a7a84e"), 0.3, Color("bfae5c"), 0.55, 0.9, 0.0],
	Weather.Season.WINTER: [Color("8e9a86"), 0.55, Color("a9ae8e"), 0.45, 0.35, 0.0],
}
## Počty částic podle kvality (nízká, střední, vysoká).
const RAIN_AMOUNT := [500, 1400, 2200]
const SNOW_AMOUNT := [350, 900, 1500]
const LEAF_AMOUNT := [30, 80, 130]

var _rain: GPUParticles3D
var _snow: GPUParticles3D
var _leaves: GPUParticles3D
var _petals: GPUParticles3D
var _particle_mats: Array[ShaderMaterial] = []
var _vignette: ShaderMaterial

# Plynulé hodnoty období.
var _leaf := Color("7db85a")
var _leaf_k := 0.1
var _ground := Color("8cc164")
var _ground_k := 0.1
var _autumn := 0.0
var _blossom := 0.0
var _in_vehicle := false


func _ready() -> void:
	var q: int = Settings.quality
	_rain = _make_particles("Rain", RAIN_AMOUNT[q], 1.1, Vector3(18, 8, 18), _rain_process(),
			Vector2(0.025, 0.7), _streak_tex(), 1, 0.6)
	_snow = _make_particles("Snow", SNOW_AMOUNT[q], 7.0, Vector3(20, 9, 20), _snow_process(),
			Vector2(0.09, 0.09), _dot_tex(), 0, 0.95)
	_leaves = _make_particles("Leaves", LEAF_AMOUNT[q], 9.0, Vector3(22, 8, 22),
			_flutter_process([Color("e0893a"), Color("c8553d"), Color("e8c14a"), Color("b8733a")]),
			Vector2(0.16, 0.1), _dot_tex(), 0, 1.0)
	_petals = _make_particles("Petals", LEAF_AMOUNT[q], 9.0, Vector3(22, 8, 22),
			_flutter_process([Color("f7c3d4"), Color("fbe3ea"), Color("ffffff")]),
			Vector2(0.08, 0.06), _dot_tex(), 0, 1.0)
	_build_vignette()
	GameEvents.player_vehicle_changed.connect(func(v: bool) -> void: _in_vehicle = v)
	_apply_season(true)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var c := cam.global_position
		for p in [_rain, _snow, _leaves, _petals]:
			(p as GPUParticles3D).global_position = c + Vector3(0, 5.0, 0)
	_apply_season(false, delta)
	RenderingServer.global_shader_parameter_set("snow_cover", Weather.snow_cover)
	RenderingServer.global_shader_parameter_set("wetness", Weather.wetness)
	RenderingServer.global_shader_parameter_set("wind",
			1.0 + Weather.rain * 0.6 + Weather.storm * 1.6 + Weather.snow * 0.3)

	_set_amount(_rain, Weather.rain)
	_set_amount(_snow, Weather.snow)
	var season: int = Weather.season
	var calm := 1.0 - maxf(Weather.rain, Weather.snow)
	_set_amount(_leaves, (1.0 if season == Weather.Season.AUTUMN else 0.0) * calm)
	_set_amount(_petals, (0.7 if season == Weather.Season.SPRING else 0.0) * calm)
	# V autě schováme částice těsně u kamery (jinak by pršelo do kabiny).
	var fade := 2.2 if _in_vehicle else 0.3
	var night := 1.0 - Clock.get_daylight()
	for m in _particle_mats:
		m.set_shader_parameter("near_fade", fade)
		m.set_shader_parameter("emission", night * 0.15)

	_vignette.set_shader_parameter("tint", Color("2a1a10").lerp(Color("0a0c2a"), night))
	_vignette.set_shader_parameter("strength", lerpf(0.28, 0.45, night))


func _set_amount(p: GPUParticles3D, value: float) -> void:
	p.amount_ratio = clampf(value, 0.0, 1.0)
	p.emitting = value > 0.01


func _apply_season(instant: bool, delta := 0.0) -> void:
	var look: Array = SEASON_LOOK[Weather.season]
	var k := 1.0 if instant else clampf(delta / 20.0, 0.0, 1.0)
	_leaf = _leaf.lerp(look[0], k)
	_leaf_k = lerpf(_leaf_k, look[1], k)
	_ground = _ground.lerp(look[2], k)
	_ground_k = lerpf(_ground_k, look[3], k)
	_autumn = lerpf(_autumn, look[4], k)
	_blossom = lerpf(_blossom, look[5], k)
	RenderingServer.global_shader_parameter_set("leaf_tint", Color(_leaf, _leaf_k))
	RenderingServer.global_shader_parameter_set("ground_tint", Color(_ground, _ground_k))
	RenderingServer.global_shader_parameter_set("autumn", _autumn)
	RenderingServer.global_shader_parameter_set("blossom", _blossom)


# --- Částice -----------------------------------------------------------------------

func _make_particles(node_name: String, amount: int, lifetime: float, box: Vector3,
		process: ParticleProcessMaterial, size: Vector2, tex: Texture2D, billboard: int,
		opacity: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(-box * 2.0 - Vector3(0, 20, 0), box * 4.0 + Vector3(0, 30, 0))
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = box
	p.process_material = process
	var quad := QuadMesh.new()
	quad.size = size
	var m := ShaderMaterial.new()
	m.shader = PARTICLE_SHADER
	m.set_shader_parameter("shape_tex", tex)
	m.set_shader_parameter("billboard", billboard)
	m.set_shader_parameter("opacity", opacity)
	quad.material = m
	_particle_mats.append(m)
	p.draw_pass_1 = quad
	add_child(p)
	return p


func _rain_process() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.08, -1, 0.04)
	pm.spread = 2.0
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 20.0
	pm.gravity = Vector3(0, -4, 0)
	pm.color = Color(0.78, 0.84, 0.95, 0.55)
	return pm


func _snow_process() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.1, -1, 0)
	pm.spread = 15.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, -0.4, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.color = Color(1, 1, 1, 0.95)
	return pm


## Padající listí / lístky: pomalu se točí a plachtí ve větru.
func _flutter_process(colors: Array) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(1, -0.4, 0.3)
	pm.spread = 40.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, -0.5, 0)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.2
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for i in colors.size():
		g.add_point(float(i) / maxf(colors.size() - 1, 1), colors[i])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 0.85, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	return pm


static func _dot_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t


static func _streak_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 16
	t.height = 4
	return t


# --- Vinětace ------------------------------------------------------------------------

func _build_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Vignette"
	layer.layer = 0
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette = ShaderMaterial.new()
	_vignette.shader = VIGNETTE_SHADER
	rect.material = _vignette
	layer.add_child(rect)
	add_child(layer)
