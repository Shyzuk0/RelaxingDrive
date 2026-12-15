extends Node3D
## Gramofon na skříňce. E: pustit desku → další deska → … → zastavit.
## Hraje všechno ze sbírky (desky, které jsou doma od začátku, a nalezené kazety).
## Zvuk jde z gramofonu (3D), s jemným praskáním desky.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")
const Interactable := preload("res://scripts/interaction/interactable.gd")

var _interactable: Interactable
var _player: AudioStreamPlayer3D
var _crackle: AudioStreamPlayer3D
var _fx: AudioStreamPlayer3D
var _platter: Node3D
var _arm: Node3D
var _current := ""
var _wow := 0.0


func _ready() -> void:
	var wood := Color("6e4a32")
	# Skříňka s deskami
	MeshKit.box(self, Vector3(0.7, 0.72, 0.5), Vector3(0, 0.36, 0), wood)
	MeshKit.box(self, Vector3(0.6, 0.02, 0.4), Vector3(0, 0.5, 0.251), wood.darkened(0.25))
	MeshKit.solid_box(self, Vector3(0.7, 0.72, 0.5), Vector3(0, 0.36, 0))
	for i in 5:
		MeshKit.box(self, Vector3(0.015, 0.3, 0.3), Vector3(-0.22 + i * 0.1, 0.2, 0.05),
				[Color("c75c5c"), Color("2b2b30"), Color("e0b64a"), Color("5c8ac7"), Color("2b2b30")][i])
	# Gramofon
	MeshKit.box(self, Vector3(0.5, 0.1, 0.42), Vector3(0, 0.77, 0), Color("8c5a3a"))
	_platter = Node3D.new()
	_platter.position = Vector3(-0.04, 0.83, 0)
	add_child(_platter)
	MeshKit.cylinder(_platter, 0.17, 0.02, Vector3.ZERO, Color("1d1d22"), -1.0, 24)
	MeshKit.cylinder(_platter, 0.05, 0.022, Vector3.ZERO, Color("d9667f"), -1.0, 16)
	MeshKit.box(_platter, Vector3(0.03, 0.024, 0.01), Vector3(0.03, 0, 0), Color("f4efe4"))
	_arm = Node3D.new()
	_arm.position = Vector3(0.19, 0.85, -0.14)
	add_child(_arm)
	MeshKit.box(_arm, Vector3(0.02, 0.02, 0.22), Vector3(0, 0, 0.1), Color("c9b27a"))
	# Trubka (zlatý trychtýř)
	var brass := Color("d4a84a")
	MeshKit.cylinder(self, 0.02, 0.3, Vector3(0.17, 0.95, -0.16), brass)
	var horn := MeshKit.cylinder(self, 0.03, 0.32, Vector3(0.12, 1.15, -0.02), brass, 0.2, 16)
	horn.rotation = Vector3(-0.9, 0.0, 0.35)

	_player = _make_player(-4.0)
	_crackle = _make_player(-24.0)
	var vinyl := load("res://assets/sfx/vinyl_loop.ogg") as AudioStream
	if vinyl is AudioStreamOggVorbis:
		(vinyl as AudioStreamOggVorbis).loop = true
	_crackle.stream = vinyl
	_fx = _make_player(-8.0)
	_player.finished.connect(_on_finished)

	_interactable = Interactable.attach(self, "", Vector3(0.75, 1.3, 0.55), Vector3(0, 0.6, 0))
	_interactable.interacted.connect(_on_interacted)
	Radio.collection_changed.connect(_update_prompt)
	Radio.station_changed.connect(func(_st, on: bool) -> void:
		# Rádio a gramofon naráz by se pralo – rádio vyhrává.
		if on and not _current.is_empty():
			_stop())
	_update_prompt()


func _make_player(db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Music"
	p.position = Vector3(0.12, 1.1, 0.0)
	p.unit_size = 4.0
	p.max_distance = 35.0
	p.volume_db = db
	add_child(p)
	return p


func _process(delta: float) -> void:
	if _current.is_empty():
		_arm.rotation.y = lerpf(_arm.rotation.y, 0.0, delta * 3.0)
		return
	_platter.rotation.y -= delta * TAU * 33.3 / 60.0
	_arm.rotation.y = lerpf(_arm.rotation.y, 0.45, delta * 3.0)
	_wow += delta
	_player.pitch_scale = 1.0 + 0.003 * sin(_wow * TAU * 0.555)


func _on_interacted(_by: Node) -> void:
	var list := Radio.owned_of_kind("")
	if list.is_empty():
		return
	var i := list.find(_current)
	if _current.is_empty():
		_play(list[0])
	elif i == list.size() - 1:
		_stop()
	else:
		_play(list[i + 1])


func _play(id: String) -> void:
	if Radio.is_on:
		Radio.set_on(false)
	_current = id
	_player.stream = Radio.item_stream(id)
	_fx.stream = load("res://assets/sfx/needle_drop.ogg")
	_fx.play()
	_player.play()
	if _crackle.stream:
		_crackle.play()
	GameEvents.toast("♪ Gramofon: %s" % Radio.item_title(id))
	_update_prompt()


func _stop() -> void:
	_current = ""
	_player.stop()
	_crackle.stop()
	_update_prompt()


func _on_finished() -> void:
	# Deska dohrála: další ze sbírky, po poslední znovu od začátku.
	var list := Radio.owned_of_kind("")
	if list.is_empty() or _current.is_empty():
		return
	var i := list.find(_current)
	_play(list[(i + 1) % list.size()])


func _update_prompt() -> void:
	var list := Radio.owned_of_kind("")
	if list.is_empty():
		_interactable.prompt = "Gramofon (žádné desky)"
	elif _current.is_empty():
		_interactable.prompt = "Pustit desku „%s“" % Radio.item_title(list[0])
	else:
		var i := list.find(_current)
		if i == list.size() - 1:
			_interactable.prompt = "Zastavit gramofon"
		else:
			_interactable.prompt = "Další deska: „%s“" % Radio.item_title(list[i + 1])
