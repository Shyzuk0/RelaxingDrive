extends Node3D
## Pomalu plující mraky z kulatých "obláčků". Ve dne bílé, při západu
## růžové, v noci tmavě modré a skoro průhledné.

@export var cloud_count := 22
@export var height := 170.0
@export var spread := 650.0
@export var drift_speed := 0.004

var _material: StandardMaterial3D


func _ready() -> void:
	add_to_group("night_lights")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var buf := PackedFloat32Array()
	var count := 0
	for c in cloud_count:
		var center := Vector3(rng.randf_range(-spread, spread), height + rng.randf_range(-25, 35),
				rng.randf_range(-spread, spread))
		var puffs := rng.randi_range(4, 7)
		for p in puffs:
			var off := Vector3(rng.randf_range(-22, 22), rng.randf_range(-3, 5), rng.randf_range(-9, 9))
			var s := rng.randf_range(9.0, 16.0)
			var b := Basis.IDENTITY.scaled(Vector3(s * 1.3, s * 0.6, s))
			var o := center + off
			buf.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
			count += 1
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 5
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere
	mm.instance_count = count
	mm.buffer = buf
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(1, 1, 1, 0.92)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _process(delta: float) -> void:
	rotation.y += drift_speed * delta


func set_night(night: float) -> void:
	var t := Clock.time
	var sunset := 1.0 - absf(clampf((t - 19.0) / 1.5, -1.0, 1.0))
	var sunrise := 1.0 - absf(clampf((t - 6.3) / 1.2, -1.0, 1.0))
	var c := Color(1.0, 1.0, 1.0).lerp(Color("ffc2b0"), maxf(sunset, sunrise) * 0.8)
	c = c.lerp(Color("2a3170"), night)
	c.a = lerpf(0.92, 0.55, night)
	_material.albedo_color = c
