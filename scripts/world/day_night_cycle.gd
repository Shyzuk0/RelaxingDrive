extends Node3D
## Vizuál dne a noci: obloha, slunce, měsíc, mlha, ambient.
## Čas bere z autoloadu Clock. Paletu ladíš v KEYFRAMES níže.
## Všechny uzly ve skupině "night_lights" dostanou set_night(0..1).
## Počasí (autoload Weather) paletu zešedí, přidá mlhu, duhu a blesky.

const SKY_SHADER := preload("res://shaders/sky.gdshader")

## Klíčové snímky palety. h = hodina. Mezi nimi se plynule míchá.
## Den: pastelový, měkký, klidný. Noc: indigo/fialová, pohádková, čitelná.
var keyframes := [
	{h = 0.0, top = Color("0b1035"), horizon = Color("2d2a6e"), ambient = Color("3b4a8c"), fog = Color("1f2560")},
	{h = 4.5, top = Color("0d1238"), horizon = Color("33306f"), ambient = Color("3b4a8c"), fog = Color("22285f")},
	{h = 6.0, top = Color("3a4a8a"), horizon = Color("f0a07a"), ambient = Color("8a7aa0"), fog = Color("c79a94")},
	{h = 7.5, top = Color("6aa2dc"), horizon = Color("f6dcc0"), ambient = Color("b9c8d8"), fog = Color("d8dde0")},
	{h = 12.0, top = Color("5d9ee6"), horizon = Color("cfe8f5"), ambient = Color("c8dcec"), fog = Color("cfe2ee")},
	{h = 17.0, top = Color("6198d8"), horizon = Color("f3dcb8"), ambient = Color("c8c8cc"), fog = Color("e0d8c8")},
	{h = 18.8, top = Color("3c4a8e"), horizon = Color("ff9a66"), ambient = Color("a07a8a"), fog = Color("d98e72")},
	{h = 20.2, top = Color("141a48"), horizon = Color("4a3a82"), ambient = Color("3d4682"), fog = Color("2a2a62")},
]

var _env: Environment
var _sky_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _last_night := -1.0
## Záblesk blesku (0..1), rychle doznívá.
var _flash := 0.0
var _flash_dir := Vector3.RIGHT
var _rainbow := 0.0
var _aurora := 0.0
var _mist := 0.0
var _last_mist := -1.0
## Den od spuštění – podle něj se losuje, jestli bude ráno mlha a v noci polární záře.
var _day := 0
var _last_time := -1.0
var _mist_today := 0.0
var _aurora_tonight := 0.0


func _ready() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	# Ambient i odrazy počítáme bez oblohy, takže se nemusí přepočítávat
	# radiance mapa (drahé). Obloha se jen kreslí na pozadí.
	sky.radiance_size = Sky.RADIANCE_SIZE_32

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.05
	_env.tonemap_white = 6.0
	_env.glow_intensity = 0.7
	_env.glow_bloom = 0.05
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.12
	_env.fog_aerial_perspective = 0.3
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.04
	_env.adjustment_contrast = 1.04
	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 80.0
	add_child(_sun)

	_moon = DirectionalLight3D.new()
	_moon.name = "Moon"
	_moon.light_color = Color("9fb4ff")
	# Stíny jen od slunce – dvě stínová světla jsou zbytečně drahá.
	_moon.shadow_enabled = false
	add_child(_moon)

	_apply_quality()
	Settings.changed.connect(_apply_quality)
	GameEvents.lightning.connect(_on_lightning)
	GameEvents.season_changed.connect(func(_s: int) -> void: _roll_day())
	_update(Clock.time)


## Kvalita grafiky jde měnit za běhu v menu.
func _apply_quality() -> void:
	var q: int = Settings.quality
	_env.glow_enabled = q != Settings.Quality.LOW
	_sun.shadow_enabled = q != Settings.Quality.LOW
	_sun.directional_shadow_max_distance = 120.0 if q == Settings.Quality.HIGH else 60.0
	# Střední kvalita: jeden stínový průchod místo dvou.
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS \
			if q == Settings.Quality.HIGH else DirectionalLight3D.SHADOW_ORTHOGONAL


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta * 2.5, 0.0)
	# Duha: po dešti ve dne, když slunce není moc vysoko ani pod obzorem.
	var t := Clock.time
	var first := _last_time < 0.0
	if first or t < _last_time - 12.0:
		if not first:
			_day += 1
		_roll_day()
	_last_time = t
	if first:
		delta = 1000.0  # na začátku hned cílový stav, žádné pomalé najíždění
	# Duha: po dešti nebo při slábnoucí přeháňce, když slunce svítí a není moc vysoko
	# (duha je 42° naproti slunci, takže v poledne by byla pod obzorem).
	var showers := Weather.rain > 0.04 and Weather.rain < 0.45 and Weather.storm < 0.2
	var daytime := t > 6.8 and t < 18.3
	var want_rainbow := 1.0 if daytime and (Weather.state == Weather.State.AFTER_RAIN or showers) else 0.0
	_rainbow = move_toward(_rainbow, want_rainbow, delta / 20.0)
	# Polární záře: jasné noci, v zimě skoro vždy, jinak jen občas (losuje se každý den).
	var want_aurora := _aurora_tonight * (1.0 - smoothstep(0.2, 0.6, overcast()))
	_aurora = move_toward(_aurora, want_aurora, delta / 30.0)
	# Ranní mlha v údolích: od svítání do dopoledne, ne každý den.
	var morning := smoothstep(4.0, 5.5, t) * (1.0 - smoothstep(7.6, 9.6, t))
	_mist = move_toward(_mist, _mist_today * morning * (1.0 - Weather.storm), delta / 10.0)
	_update(t)


func _roll_day() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_day * 7919 + 17)
	# Mlha: na podzim a na jaře častěji, v létě méně.
	var mist_chance: float = [0.65, 0.45, 0.85, 0.5][Weather.season]
	_mist_today = rng.randf_range(0.55, 1.0) if rng.randf() < mist_chance else 0.0
	if _day == 0:
		_mist_today = 0.8  # první ráno ať je vidět, jak to vypadá
	var aurora_chance: float = [0.15, 0.08, 0.2, 0.85][Weather.season]
	_aurora_tonight = rng.randf_range(0.6, 1.0) if rng.randf() < aurora_chance else 0.0


## Síla ranní mlhy (0..1) – pro jiné systémy (zvuky, mraky).
func mist() -> float:
	return _mist


func _on_lightning(direction: Vector3) -> void:
	_flash_dir = direction
	_flash = 1.0


## Jak moc je zataženo (0..1) – sdílí i mraky.
static func overcast() -> float:
	return clampf(maxf(maxf(Weather.rain, Weather.storm), Weather.snow * 0.85) + Weather.fog * 0.3, 0.0, 1.0)


func _update(t: float) -> void:
	var p := _sample_palette(t)
	var night := 1.0 - Clock.get_daylight()
	var oc := overcast()
	var fog_amount: float = Weather.fog
	# Zataženo: paleta do šeda (v noci do tmavě modrošeda).
	var grey := Color("a7afba").lerp(Color("2a2f4a"), night)
	p.top = (p.top as Color).lerp(grey.darkened(0.1), oc * 0.75)
	p.horizon = (p.horizon as Color).lerp(grey.lightened(0.1), oc * 0.75)
	p.fog = (p.fog as Color).lerp(grey, maxf(oc, fog_amount) * 0.8)
	p.ambient = (p.ambient as Color).lerp(grey.lightened(0.2), oc * 0.5)

	# Slunce obíhá: 6:00 východ, 12:00 nahoře (ne úplně kolmo), 18:00 západ.
	var a := (t - 6.0) / 12.0 * PI
	var to_sun := Vector3(cos(a), sin(a) * 0.85, 0.45).normalized()
	var to_moon := Vector3(-cos(a), -sin(a) * 0.85, 0.45).normalized()
	_sun.basis = Basis.looking_at(-to_sun, Vector3.UP)
	_moon.basis = Basis.looking_at(-to_moon, Vector3.UP)

	var sun_height := to_sun.y
	var low := 1.0 - clampf(sun_height * 3.0, 0.0, 1.0)
	var sun_color := Color("fff2dc").lerp(Color("ffa060"), low)
	_sun.light_color = sun_color
	_sun.light_energy = clampf(sun_height * 2.5, 0.0, 0.9) * (1.0 - oc * 0.65)
	_sun.shadow_opacity = 1.0 - oc * 0.6
	_sun.visible = sun_height > -0.02
	_moon.light_energy = clampf(to_moon.y * 2.0, 0.0, 1.0) * 0.45 * night
	_moon.visible = _moon.light_energy > 0.01

	_sky_mat.set_shader_parameter("top_color", p.top)
	_sky_mat.set_shader_parameter("horizon_color", p.horizon)
	_sky_mat.set_shader_parameter("ground_color", p.fog.darkened(0.3))
	_sky_mat.set_shader_parameter("sun_color", sun_color)
	_sky_mat.set_shader_parameter("sun_dir", to_sun)
	_sky_mat.set_shader_parameter("moon_dir", to_moon)
	_sky_mat.set_shader_parameter("night", night)
	_sky_mat.set_shader_parameter("overcast", oc)
	_sky_mat.set_shader_parameter("overcast_color", grey)
	_sky_mat.set_shader_parameter("rainbow", _rainbow * (1.0 - oc * 0.55))
	_sky_mat.set_shader_parameter("aurora", _aurora * (1.0 - oc))
	_sky_mat.set_shader_parameter("flash", _flash * (0.6 + 0.4 * sin(_flash * 40.0)))
	_sky_mat.set_shader_parameter("flash_dir", _flash_dir)
	RenderingServer.global_shader_parameter_set("night_amount", night)

	_env.ambient_light_color = p.ambient
	_env.ambient_light_energy = lerpf(0.42, 0.6, night) + oc * 0.12 + _flash * 0.8
	_env.fog_light_color = p.fog
	_env.fog_density = lerpf(0.0011, 0.0026, night) + fog_amount * 0.011 + Weather.rain * 0.003 \
			+ Weather.snow * 0.004 + _mist * 0.0038
	# Ranní mlha: vrstvy v údolích (valley_mist.gd) + jemný opar dole.
	_env.fog_height = 2.0
	_env.fog_height_density = _mist * 0.04
	if _mist > 0.0:
		_env.fog_light_color = p.fog.lerp(Color("e6e4ea"), _mist * 0.5 * Clock.get_daylight())
	if absf(_mist - _last_mist) > 0.002 or (_mist > 0.0 and Engine.get_process_frames() % 10 == 0):
		_last_mist = _mist
		var mist_color: Color = (p.fog as Color).lerp(Color("eceaf0").lerp(Color("f4cdb8"), 1.0 - Clock.get_daylight()), 0.7)
		mist_color = mist_color * lerpf(1.0, 0.75, night)
		get_tree().call_group("valley_mist", "set_mist", _mist, mist_color)
	_env.glow_intensity = lerpf(0.5, 1.0, night)

	if absf(night - _last_night) > 0.005:
		_last_night = night
		get_tree().call_group("night_lights", "set_night", night)


func _sample_palette(t: float) -> Dictionary:
	var count := keyframes.size()
	for i in count:
		var k0: Dictionary = keyframes[i]
		var k1: Dictionary = keyframes[(i + 1) % count]
		var h0: float = k0.h
		var h1: float = k1.h if i + 1 < count else k1.h + 24.0
		var tt := t
		if i + 1 == count and tt < h0:
			tt += 24.0
		if tt >= h0 and tt < h1:
			var f := (tt - h0) / (h1 - h0)
			return {
				top = (k0.top as Color).lerp(k1.top, f),
				horizon = (k0.horizon as Color).lerp(k1.horizon, f),
				ambient = (k0.ambient as Color).lerp(k1.ambient, f),
				fog = (k0.fog as Color).lerp(k1.fog, f),
			}
	return (keyframes[0] as Dictionary).duplicate()
