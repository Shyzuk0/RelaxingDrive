extends Node3D
## Pomalu plující mraky z kulatých obláčků (jeden MultiMesh).
## Ve dne bílé s modravým stínem, při západu růžové, v noci tmavě modré
## a průhlednější. Při dešti se jich ukáže víc a zešednou (Weather).

const CLOUD_SHADER := preload("res://shaders/clouds.gdshader")

@export var cloud_count := 60
@export var height := 170.0
@export var spread := 700.0
@export var drift_speed := 0.004

var _material: ShaderMaterial


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var buf := PackedFloat32Array()
	var count := 0
	for c in cloud_count:
		# Pořadí mraku = kdy se ukáže (jasno ~ prvních 40 %, zataženo všechny).
		var order := float(c) / cloud_count
		var center := Vector3(rng.randf_range(-spread, spread), height + rng.randf_range(-25, 40),
				rng.randf_range(-spread, spread))
		var size := rng.randf_range(0.7, 1.4)
		var puffs := rng.randi_range(5, 9)
		for p in puffs:
			# Velké obláčky uprostřed, menší po stranách = kupovitý tvar.
			var f := float(p) / puffs
			var off := Vector3(rng.randf_range(-26, 26) * size, rng.randf_range(-2, 6), rng.randf_range(-10, 10) * size)
			var s := rng.randf_range(10.0, 17.0) * size * (1.15 - absf(off.x) / (40.0 * size))
			var b := Basis.IDENTITY.scaled(Vector3(s * 1.25, s * 0.62, s))
			var o := center + off
			buf.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
					1.0, 1.0, 1.0, order + f * 0.001])
			count += 1
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sphere
	mm.instance_count = count
	mm.buffer = buf
	_material = ShaderMaterial.new()
	_material.shader = CLOUD_SHADER
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-2000, 0, -2000), Vector3(4000, 600, 4000))
	add_child(mmi)


func _process(delta: float) -> void:
	rotation.y += drift_speed * delta * (1.0 + Weather.storm * 2.0)
	var night := 1.0 - Clock.get_daylight()
	var t := Clock.time
	var overcast := _overcast()
	var sunset := 1.0 - absf(clampf((t - 19.0) / 1.5, -1.0, 1.0))
	var sunrise := 1.0 - absf(clampf((t - 6.3) / 1.2, -1.0, 1.0))
	var glow := maxf(sunset, sunrise) * (1.0 - overcast * 0.7)
	var lit := Color(1.0, 0.99, 0.97).lerp(Color("ffc8b4"), glow * 0.85)
	var shade := Color("b9c6dc").lerp(Color("c99aae"), glow * 0.8)
	var grey := Color("aab1bb").lerp(Color("7d8592"), Weather.storm)
	lit = lit.lerp(grey.lightened(0.15), overcast * 0.8)
	shade = shade.lerp(grey.darkened(0.25), overcast * 0.8)
	lit = lit.lerp(Color("3a4182"), night * 0.92)
	shade = shade.lerp(Color("1c2150"), night * 0.92)
	_material.set_shader_parameter("lit_color", lit)
	_material.set_shader_parameter("shade_color", shade)
	_material.set_shader_parameter("opacity", lerpf(0.95, 0.6, night) + overcast * 0.05)
	_material.set_shader_parameter("coverage", lerpf(0.4, 1.01, overcast))


static func _overcast() -> float:
	return clampf(maxf(maxf(Weather.rain, Weather.storm), Weather.snow * 0.85) + Weather.fog * 0.3, 0.0, 1.0)
