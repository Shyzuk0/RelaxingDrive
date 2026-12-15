extends Node3D
## Věc, kterou jde sebrat: starý foťák (v domě) nebo cestovní deník (v autě).
## Po sebrání vyletí kousek nahoru, zmenší se a zmizí.

signal picked

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")
const Lore := preload("res://scripts/discovery/lore.gd")

## "camera", "journal", "souvenir" nebo "story"
var kind := "camera"
## U suvenýru a stránky: id druhu místa, u kterého leží.
var data := ""

var _taken := false
var _sparkle: MeshInstance3D
var _sparkle_mat: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	if kind == "camera":
		_build_camera()
		var it = Interactable.attach(self, "Vzít starý foťák", Vector3(0.4, 0.3, 0.4), Vector3(0, 0.1, 0))
		it.interacted.connect(pick)
	elif kind == "journal":
		_build_journal()
		var it = Interactable.attach(self, "Vzít cestovní deník", Vector3(0.4, 0.2, 0.45), Vector3(0, 0.05, 0))
		it.interacted.connect(pick)
	elif kind == "souvenir":
		var s: Dictionary = Lore.SOUVENIRS.get(data, {})
		_build_souvenir(s)
		var it = Interactable.attach(self, "Sebrat suvenýr: %s" % s.get("name", "?"), Vector3(0.7, 0.8, 0.7), Vector3(0, 0.35, 0))
		it.interacted.connect(pick)
	else:
		_build_story_page()
		var it = Interactable.attach(self, "Sebrat starou stránku", Vector3(0.7, 0.8, 0.7), Vector3(0, 0.35, 0))
		it.interacted.connect(pick)
	# Jemné třpytky, ať si věci všimneš.
	_sparkle_mat = StandardMaterial3D.new()
	_sparkle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sparkle_mat.albedo_color = Color(1.0, 0.95, 0.75, 0.0)
	_sparkle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var big := kind == "souvenir" or kind == "story"
	_sparkle = MeshKit.sphere(self, 0.04 if big else 0.012,
			Vector3(0.1, 0.62, 0.05) if big else Vector3(0.09, 0.15, 0.04), Color.WHITE, _sparkle_mat)
	_sparkle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	if _taken:
		return
	_t += delta
	var pulse := pow(maxf(sin(_t * 1.7), 0.0), 8.0)
	_sparkle_mat.albedo_color.a = pulse
	_sparkle.scale = Vector3.ONE * (0.6 + pulse * 1.2)


func pick(_by: Node = null) -> void:
	if _taken:
		return
	_taken = true
	var it := get_node_or_null("Interactable")
	if it:
		it.queue_free()
	GameEvents.interaction_prompt_changed.emit("")
	var t := create_tween().set_parallel()
	t.tween_property(self, "position", position + Vector3(0, 0.35, 0), 0.35) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "scale", Vector3.ONE * 0.01, 0.35).set_delay(0.15)
	t.chain().tween_callback(queue_free)
	picked.emit()


func _build_camera() -> void:
	# Retro foťák s koženým potahem, objektivem a bleskem. Předek (objektiv) míří po +Z.
	var body := Color("2f2f36")
	var leather := Color("6b4a35")
	var metal := Color("c9c9d1")
	MeshKit.box(self, Vector3(0.2, 0.11, 0.07), Vector3(0, 0.055, 0), body)
	MeshKit.box(self, Vector3(0.202, 0.06, 0.072), Vector3(0, 0.05, 0), leather)
	MeshKit.box(self, Vector3(0.2, 0.025, 0.07), Vector3(0, 0.122, 0), metal)
	var lens := MeshKit.cylinder(self, 0.04, 0.06, Vector3(0, 0.055, 0.06), body, 0.036, 16)
	lens.rotation.x = PI * 0.5
	var glass := MeshKit.cylinder(self, 0.028, 0.005, Vector3(0, 0.055, 0.091), Color("3a5a8a"), -1.0, 16)
	glass.rotation.x = PI * 0.5
	MeshKit.box(self, Vector3(0.05, 0.03, 0.04), Vector3(-0.055, 0.15, 0), metal)
	MeshKit.cylinder(self, 0.012, 0.015, Vector3(0.07, 0.142, 0), Color("c75c5c"))
	MeshKit.box(self, Vector3(0.035, 0.025, 0.01), Vector3(0.06, 0.09, 0.036), Color("e8e2d0"))
	# Řemínek
	MeshKit.box(self, Vector3(0.012, 0.012, 0.12), Vector3(-0.1, 0.06, -0.06), Color("8a5a3a")).rotation.y = 0.4


## Malý kamenný podstavec, ať věc v trávě není schovaná.
func _pedestal() -> void:
	var stone := MeshKit.cylinder(self, 0.28, 0.42, Vector3(0, 0.21, 0), Color("a9a294"), 0.22, 8)
	stone.name = "Pedestal"


func _build_souvenir(s: Dictionary) -> void:
	_pedestal()
	var col: Color = s.get("color", Color.WHITE)
	match s.get("shape", "box"):
		"sphere":
			MeshKit.sphere(self, 0.08, Vector3(0, 0.5, 0), col)
		"flat":
			MeshKit.box(self, Vector3(0.18, 0.02, 0.12), Vector3(0, 0.43, 0), col).rotation.y = 0.4
		"jar":
			MeshKit.cylinder(self, 0.06, 0.12, Vector3(0, 0.48, 0), col)
			MeshKit.cylinder(self, 0.062, 0.025, Vector3(0, 0.55, 0), col.darkened(0.3))
		_:
			MeshKit.box(self, Vector3(0.12, 0.09, 0.1), Vector3(0, 0.47, 0), col).rotation.y = 0.3
	# Mašlička, ať je jasné, že je to dárek kraje
	MeshKit.box(self, Vector3(0.03, 0.03, 0.03), Vector3(0.08, 0.45, 0.08), Color("c8423a"))


func _build_story_page() -> void:
	_pedestal()
	var roll := MeshKit.cylinder(self, 0.035, 0.24, Vector3(0, 0.47, 0), Color("efe4c8"))
	roll.rotation.z = PI * 0.5
	MeshKit.cylinder(self, 0.04, 0.03, Vector3(0, 0.47, 0), Color("b8443a")).rotation.z = PI * 0.5


func _build_journal() -> void:
	# Kožený deník s gumičkou a záložkou, leží naplocho.
	var leather := Color("7a4a32")
	MeshKit.box(self, Vector3(0.24, 0.045, 0.32), Vector3(0, 0.0225, 0), leather)
	MeshKit.box(self, Vector3(0.225, 0.035, 0.305), Vector3(0.008, 0.0225, 0), Color("efe4c8"))
	MeshKit.box(self, Vector3(0.244, 0.006, 0.324), Vector3(0, 0.046, 0), leather)
	MeshKit.box(self, Vector3(0.244, 0.006, 0.324), Vector3(0, 0.0, 0), leather)
	MeshKit.box(self, Vector3(0.012, 0.05, 0.33), Vector3(0.07, 0.024, 0), Color("2f2a28"))
	MeshKit.box(self, Vector3(0.02, 0.002, 0.08), Vector3(-0.04, 0.0, -0.18), Color("c75c5c"))
	MeshKit.box(self, Vector3(0.09, 0.002, 0.06), Vector3(-0.03, 0.05, 0.05), Color("e0b64a"))
