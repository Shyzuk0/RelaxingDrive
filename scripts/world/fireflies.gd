extends GPUParticles3D
## Světlušky kolem kamery – v noci se rozsvítí, ve dne zmizí.

@export var area_size := Vector3(35.0, 2.5, 35.0)
@export var color := Color(1.0, 0.85, 0.4)


func _ready() -> void:
	amount = 260
	lifetime = 8.0
	local_coords = false
	visibility_aabb = AABB(-area_size * 1.5, area_size * 3.0)

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = area_size
	pm.gravity = Vector3.ZERO
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 4.0
	quad.material = m
	draw_pass_1 = quad


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position + Vector3(0.0, -0.5, 0.0)
	var night := 1.0 - Clock.get_daylight()
	amount_ratio = night
	emitting = night > 0.02
