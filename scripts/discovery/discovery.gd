extends Node
## Objevování krajiny: foťák, cestovní deník a místa podél silnice.
## Jediný vstupní bod je uzel "Discovery" v main.tscn – zbytek si poskládá sám:
##   - PoiManager   (poi_manager.gd)  generuje místa a "momenty" při jízdě
##   - PhotoCamera  (photo_camera.gd) hledáček (držet RMB) a focení (LMB)
##   - JournalUI    (journal_ui.gd)   kniha s fotkami (B)
##   - foťák na stole v domě a deník na sedadle spolujezdce (pickup_item.gd)
##   - Stargazing  (stargazing.gd)   souhvězdí dalekohledem (v noci)
## Navíc: suvenýry u míst, zápisky mapaře (příběh), mapa, která se kreslí.
## Stav (co máš, co jsi vyfotil) se ukládá do user://discovery/.

signal changed
signal photo_added(photo: Dictionary)

const PoiManager := preload("res://scripts/discovery/poi_manager.gd")
const PhotoCamera := preload("res://scripts/discovery/photo_camera.gd")
const JournalUI := preload("res://scripts/discovery/journal_ui.gd")
const PickupItem := preload("res://scripts/discovery/pickup_item.gd")
const Sfx := preload("res://scripts/discovery/sfx.gd")
const Lore := preload("res://scripts/discovery/lore.gd")
const Stargazing := preload("res://scripts/discovery/stargazing.gd")

const SAVE_DIR := "user://discovery/"
const SAVE_FILE := "user://discovery/journal.json"

## Klávesy této části. Registrují se tady (ne v controls.gd), ať se větve
## ostatních částí hry nepotkávají v jednom souboru.
const KEY_ACTIONS := {
	"journal_toggle": [KEY_B],
	"camera_filter": [KEY_TAB],
}
const MOUSE_ACTIONS := {
	"camera_aim": MOUSE_BUTTON_RIGHT,
	"camera_shoot": MOUSE_BUTTON_LEFT,
	"camera_zoom_in": MOUSE_BUTTON_WHEEL_UP,
	"camera_zoom_out": MOUSE_BUTTON_WHEEL_DOWN,
}

## Kde v domě leží foťák (lokálně vůči domu: na stole u lampy).
const CAMERA_SPOT := Vector3(2.0, 0.78, -1.62)
## Sedadlo spolujezdce, když auto nemá Marker3D "PassengerSeat".
const PASSENGER_SEAT_FALLBACK := Vector3(-0.38, 0.95, -0.3)

var has_camera := false
var has_journal := false
## Den cesty (počítá se, kolikrát přešla půlnoc).
var day := 1
## Všechny fotky: {id, file, kind ("" = volný snímek), day, time}.
var photos: Array = []
## Druhy míst v pořadí, v jakém byly poprvé vyfoceny.
var kinds_found: Array = []
## Nalezené kazety (z vlákna rádia): {id, title}.
var cassettes: Array = []
var in_vehicle := false
## Projeté vzorky silnice (1 = projeto) – z toho se kreslí mapa.
var visited := PackedByteArray()
## Indexy stálých míst, která už hráč viděl (kvůli značkám v mapě).
var seen_landmarks := {}
## Sebrané suvenýry (id druhu místa).
var souvenirs: Array = []
## Kolik stránek mapařových zápisků máš.
var story_pages := 0
## Nalezená souhvězdí (id).
var constellations: Array = []

var poi_manager: Node
var photo_camera: CanvasLayer
var journal_ui: CanvasLayer
var stargazing: Node

var _next_id := 1
var _tex_cache := {}
var _last_time := -1.0
var _journal_item: Node3D
var _dirty := false
var _autosave := 20.0


func _enter_tree() -> void:
	add_to_group("discovery")
	for action: String in KEY_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			for key: int in KEY_ACTIONS[action]:
				var ev := InputEventKey.new()
				ev.physical_keycode = key as Key
				InputMap.action_add_event(action, ev)
	for action: String in MOUSE_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var mb := InputEventMouseButton.new()
			mb.button_index = MOUSE_ACTIONS[action]
			InputMap.action_add_event(action, mb)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	GameEvents.player_vehicle_changed.connect(_on_vehicle_changed)
	if GameEvents.has_signal("cassette_found"):
		GameEvents.connect("cassette_found", _on_cassette_found)

	var main := get_parent()
	poi_manager = Node3D.new()
	poi_manager.name = "PoiManager"
	poi_manager.set_script(PoiManager)
	add_child(poi_manager)
	poi_manager.setup(self, main.get_node_or_null("World"), main.get_node_or_null("Car"))

	photo_camera = CanvasLayer.new()
	photo_camera.name = "PhotoCamera"
	photo_camera.set_script(PhotoCamera)
	add_child(photo_camera)
	photo_camera.setup(self)

	journal_ui = CanvasLayer.new()
	journal_ui.name = "JournalUI"
	journal_ui.set_script(JournalUI)
	add_child(journal_ui)
	journal_ui.setup(self)

	stargazing = Node3D.new()
	stargazing.name = "Stargazing"
	stargazing.set_script(Stargazing)
	add_child(stargazing)
	stargazing.setup(self)

	_place_items.call_deferred(main)


func _place_items(main: Node) -> void:
	var house: Node3D = main.get_node_or_null("House")
	if house and not has_camera:
		var cam := Node3D.new()
		cam.name = "OldCamera"
		cam.set_script(PickupItem)
		cam.kind = "camera"
		cam.position = CAMERA_SPOT
		cam.rotation.y = 0.5
		house.add_child(cam)
		cam.picked.connect(_on_camera_picked)
		get_tree().create_timer(7.0).timeout.connect(func() -> void:
			if not has_camera and not in_vehicle:
				GameEvents.toast("Na stole u lampy leží starý foťák. Mohl by se hodit."))
	var car: Node3D = main.get_node_or_null("Car")
	if car and not has_journal:
		var book := Node3D.new()
		book.name = "TravelJournal"
		book.set_script(PickupItem)
		book.kind = "journal"
		var seat := car.get_node_or_null("PassengerSeat") as Node3D
		if seat:
			seat.add_child(book)
		else:
			book.position = PASSENGER_SEAT_FALLBACK
			car.add_child(book)
		book.rotation = Vector3(0, 0.35, 0)
		book.picked.connect(_on_journal_picked)
		_journal_item = book


func _process(delta: float) -> void:
	# Půlnoc = nový den cesty (i když hráč přespí).
	if _last_time >= 0.0 and Clock.time + 1.0 < _last_time:
		day += 1
		_save()
	_last_time = Clock.time
	_autosave -= delta
	if _autosave <= 0.0:
		_autosave = 20.0
		if _dirty:
			_dirty = false
			_save()


func _unhandled_input(event: InputEvent) -> void:
	# Sebrání deníku klávesou B, když sedíš v autě a deník ještě leží na sedadle.
	if event.is_action_pressed("journal_toggle") and not has_journal and in_vehicle \
			and is_instance_valid(_journal_item) and not get_tree().paused:
		get_viewport().set_input_as_handled()
		_journal_item.pick(null)


# --- Sebrání věcí ---------------------------------------------------------------

func _on_camera_picked() -> void:
	has_camera = true
	_save()
	Sfx.play(self, Sfx.chime())
	GameEvents.toast("Máš foťák! Drž pravé tlačítko myši = hledáček, levé = vyfotit.")
	changed.emit()


func _on_journal_picked() -> void:
	has_journal = true
	_save()
	Sfx.play(self, Sfx.chime())
	var extra := ""
	if not photos.is_empty():
		extra = " Tvoje fotky už v něm jsou."
	GameEvents.toast("Cestovní deník! Otevřeš ho klávesou B." + extra)
	changed.emit()


func _on_vehicle_changed(on: bool) -> void:
	in_vehicle = on
	if on and not has_journal and is_instance_valid(_journal_item):
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			if in_vehicle and not has_journal:
				GameEvents.toast("Na sedadle spolujezdce leží deník. Vezmi ho klávesou B."))


func _on_cassette_found(id: String, title: String) -> void:
	for c: Dictionary in cassettes:
		if c.id == id:
			return
	cassettes.append({id = id, title = title})
	_save()
	changed.emit()


# --- Fotky ---------------------------------------------------------------------

## Uloží snímek do deníku. kind_id = druh vyfoceného místa ("" = nic zvláštního).
func add_photo(img: Image, kind_id: String, extra := {}) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var id := _next_id
	_next_id += 1
	var file := "%sphoto_%04d.png" % [SAVE_DIR, id]
	if img:
		img.save_png(file)
		_tex_cache[file] = ImageTexture.create_from_image(img)
	var photo := {id = id, file = file, kind = kind_id, day = day, time = Clock.get_clock_text()}
	photo.merge(extra)
	photos.append(photo)
	var first := kind_id != "" and not kinds_found.has(kind_id)
	if first:
		kinds_found.append(kind_id)
	photo["first"] = first
	_save()
	photo_added.emit(photo)
	changed.emit()
	return photo


# --- Mapa, suvenýry, příběh, souhvězdí ------------------------------------------

func mark_visited(index: int, total: int) -> void:
	if visited.size() != total:
		var old := visited
		visited = PackedByteArray()
		visited.resize(total)
		for i in mini(old.size(), total):
			visited[i] = old[i]
	if visited[index] == 0:
		visited[index] = 1
		_dirty = true


func mark_seen(landmark_index: int) -> void:
	if not seen_landmarks.has(landmark_index):
		seen_landmarks[landmark_index] = true
		_dirty = true


func has_souvenir(kind_id: String) -> bool:
	return souvenirs.has(kind_id)


func collect_souvenir(kind_id: String) -> void:
	if souvenirs.has(kind_id):
		return
	souvenirs.append(kind_id)
	_save()
	Sfx.play(self, Sfx.chime())
	var s: Dictionary = Lore.SOUVENIRS.get(kind_id, {})
	GameEvents.toast("Suvenýr: %s (%d/%d). Najdeš ho v deníku." % [s.get("name", "?"), souvenirs.size(), Lore.SOUVENIRS.size()])
	changed.emit()


## Druh místa, u kterého teď leží další stránka zápisků ("" = všechny nalezené).
func next_story_kind() -> String:
	if story_pages >= Lore.STORY.size():
		return ""
	return Lore.STORY[story_pages].kind


func collect_story_page() -> void:
	if story_pages >= Lore.STORY.size():
		return
	story_pages += 1
	_save()
	Sfx.play(self, Sfx.chime())
	if story_pages == 1:
		GameEvents.toast("Stará stránka zápisků! Někdo tu kdysi mapoval kraj. Přečti si ji v deníku (B).")
	elif story_pages >= Lore.STORY.size():
		GameEvents.toast("Poslední stránka mapařových zápisků. Příběh je celý v deníku.")
	else:
		GameEvents.toast("Další stránka zápisků (%d/%d). Je v deníku." % [story_pages, Lore.STORY.size()])
	changed.emit()


func add_constellation(id: String) -> void:
	if constellations.has(id):
		return
	constellations.append(id)
	_save()
	changed.emit()


func total_stars() -> int:
	var n := 0
	for k: String in kinds_found:
		n += best_stars(k)
	return n


## Nejlepší hodnocení snímku daného místa (0–3).
func best_stars(kind_id: String) -> int:
	var best := 0
	for p: Dictionary in photos_of(kind_id):
		best = maxi(best, int(p.get("stars", 1)))
	return best


func photo_texture(photo: Dictionary) -> Texture2D:
	var file: String = photo.get("file", "")
	if _tex_cache.has(file):
		return _tex_cache[file]
	if not FileAccess.file_exists(file):
		return null
	var img := Image.load_from_file(file)
	if img == null:
		return null
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[file] = tex
	return tex


func photos_of(kind_id: String) -> Array:
	return photos.filter(func(p: Dictionary) -> bool: return p.kind == kind_id)


func is_found(kind_id: String) -> bool:
	return kinds_found.has(kind_id)


# --- Ukládání -------------------------------------------------------------------

func _save() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		version = 1, has_camera = has_camera, has_journal = has_journal, day = day,
		next_id = _next_id, photos = photos, kinds_found = kinds_found, cassettes = cassettes,
		visited = Marshalls.raw_to_base64(visited) if not visited.is_empty() else "", seen_landmarks = seen_landmarks.keys(),
		souvenirs = souvenirs, story_pages = story_pages, constellations = constellations,
	}, "\t"))


func _load() -> void:
	if not FileAccess.file_exists(SAVE_FILE):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_FILE))
	if typeof(data) != TYPE_DICTIONARY:
		return
	has_camera = data.get("has_camera", false)
	has_journal = data.get("has_journal", false)
	day = int(data.get("day", 1))
	_next_id = int(data.get("next_id", 1))
	photos = data.get("photos", [])
	for p: Dictionary in photos:
		p.id = int(p.id)
		p.day = int(p.day)
		p.stars = int(p.get("stars", 1 if p.kind != "" else 0))
	kinds_found = data.get("kinds_found", [])
	cassettes = data.get("cassettes", [])
	var v: String = data.get("visited", "")
	if v != "":
		visited = Marshalls.base64_to_raw(v)
	for i in data.get("seen_landmarks", []):
		seen_landmarks[int(i)] = true
	souvenirs = data.get("souvenirs", [])
	story_pages = int(data.get("story_pages", 0))
	constellations = data.get("constellations", [])


## Smaže celý deník a začne znovu (volat třeba z konzole při ladění).
func reset_progress() -> void:
	for p: Dictionary in photos:
		DirAccess.remove_absolute(p.file)
	photos.clear()
	kinds_found.clear()
	cassettes.clear()
	visited = PackedByteArray()
	seen_landmarks.clear()
	souvenirs.clear()
	story_pages = 0
	constellations.clear()
	has_camera = false
	has_journal = false
	day = 1
	_next_id = 1
	_tex_cache.clear()
	_save()
	changed.emit()
