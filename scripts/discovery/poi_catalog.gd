extends RefCounted
## Katalog míst k objevení: jména, popisy do deníku a jak se každé místo postaví.
## Modely jsou zatím skládané z jednoduchých tvarů (stejný styl jako zbytek hry).
## Lokální +Z místa míří k silnici (hráč ho vidí "zepředu").
##
## Nové místo: přidej záznam do KINDS a větev do build(). Hotovo – samo se začne
## generovat podél silnice a objeví se v deníku.

const MeshKit := preload("res://scripts/util/mesh_kit.gd")

## landmark = stálé místo u silnice, moment = něco, co se objeví při jízdě a zase zmizí,
## lake = místo na břehu jezírka.
## radius = přibližná velikost (pro "je v záběru"), aim = výška středu nad zemí,
## solid = kolizní krabice (auto jím neprojede), offset = vzdálenost od kraje silnice.
const KINDS := [
	{id = "windmill", type = "landmark", name = "Starý větrný mlýn", radius = 5.0, aim = 5.0, solid = Vector3(4, 8, 4), offset = Vector2(16, 34),
		desc = "Lopatky se pomalu točí, i když skoro nefouká. Říká se, že se tu kdysi mlela mouka na nejlepší koláče v kraji."},
	{id = "chapel", type = "landmark", name = "Kaplička u cesty", radius = 3.5, aim = 2.5, solid = Vector3(3, 4, 4), offset = Vector2(8, 18),
		desc = "Malá bílá kaple se zvoncem. Někdo sem pořád nosí čerstvé kytky a nikdo neví kdo."},
	{id = "wayside_cross", type = "landmark", name = "Boží muka", radius = 1.8, aim = 1.5, solid = Vector3(0.8, 3, 0.8), offset = Vector2(4, 9),
		desc = "Kamenný sloupek s křížkem. Poutníci se tu kdysi zastavovali na chvíli ticha a dnes se tu zastavuješ ty."},
	{id = "lookout", type = "landmark", name = "Dřevěná rozhledna", radius = 6.0, aim = 6.0, solid = Vector3(3.5, 12, 3.5), offset = Vector2(18, 38),
		desc = "Schody vržou, ale vydrží. Z vrcholu prý dohlédneš až k modrým horám na okraji světa."},
	{id = "oak", type = "landmark", name = "Památný dub", radius = 7.0, aim = 5.0, solid = Vector3(1.6, 6, 1.6), offset = Vector2(14, 30),
		desc = "Strom starší než všechny silnice okolo. Ve stínu jeho koruny se zastaví i vítr."},
	{id = "stones", type = "landmark", name = "Kamenný kruh", radius = 6.0, aim = 1.2, solid = Vector3.ZERO, offset = Vector2(14, 30),
		desc = "Sedm kamenů v kruhu. Za úplňku mezi nimi prý tiše bzučí vzduch."},
	{id = "ruin", type = "landmark", name = "Zřícenina strážní věže", radius = 5.5, aim = 3.5, solid = Vector3(5, 6, 5), offset = Vector2(18, 36),
		desc = "Zbytky staré věže zarostlé mechem. Kdysi hlídala cestu, dnes hlídá jen západy slunce."},
	{id = "barn", type = "landmark", name = "Červená stodola", radius = 6.0, aim = 3.0, solid = Vector3(7, 6, 5), offset = Vector2(16, 32),
		desc = "Voní senem a létem. Před vraty čekají balíky slámy, jako by měl každou chvíli přijet traktor."},
	{id = "beehives", type = "landmark", name = "Včelín", radius = 3.0, aim = 0.8, solid = Vector3.ZERO, offset = Vector2(8, 20),
		desc = "Barevné úly v řadě a tiché bzučení. Kdo se tu zastaví, tomu prý včely nechají lžičku medu."},
	{id = "well", type = "landmark", name = "Studánka se stříškou", radius = 2.0, aim = 1.2, solid = Vector3(1.6, 2.5, 1.6), offset = Vector2(6, 14),
		desc = "Voda je tu ledová i v srpnu. Na trámku visí plecháček pro pocestné."},
	{id = "scarecrow", type = "landmark", name = "Strašák v poli", radius = 3.5, aim = 1.4, solid = Vector3.ZERO, offset = Vector2(8, 20),
		desc = "Starý klobouk a kostkovaná košile. Vrány se ho nebojí, spíš si s ním povídají."},
	{id = "bus_stop", type = "landmark", name = "Opuštěná zastávka", radius = 2.5, aim = 1.3, solid = Vector3(3, 2.6, 1.4), offset = Vector2(2.5, 4),
		desc = "Autobus tu nejel roky, ale jízdní řád pořád visí. Dobré místo, kde chvíli počkat na nic."},
	{id = "caravan", type = "landmark", name = "Zapomenutý karavan", radius = 3.5, aim = 1.5, solid = Vector3(2.4, 2.8, 5), offset = Vector2(10, 24),
		desc = "Někdo tu kdysi žil na cestách. Na šňůře mezi stromem a karavanem pořád svítí žárovičky."},
	{id = "swing", type = "landmark", name = "Houpačka na stromě", radius = 4.0, aim = 2.5, solid = Vector3(1.0, 5, 1.0), offset = Vector2(10, 24),
		desc = "Dvě lana a prkýnko. Houpe se samo, když fouká od jezera."},
	{id = "cairns", type = "landmark", name = "Kamenní mužíci", radius = 2.0, aim = 0.6, solid = Vector3.ZERO, offset = Vector2(5, 14),
		desc = "Komínky z plochých kamenů. Každý, kdo jde kolem, přidá jeden a něco si přeje."},
	{id = "old_car", type = "landmark", name = "Zarostlý veterán", radius = 2.8, aim = 0.8, solid = Vector3(1.8, 1.5, 3.8), offset = Vector2(10, 24),
		desc = "Staré auto, ze kterého roste kapradí. Možná taky jednou jezdilo krajem jen tak pro radost."},
	{id = "bench", type = "landmark", name = "Lavička s výhledem", radius = 1.6, aim = 0.6, solid = Vector3(1.8, 1.0, 0.6), offset = Vector2(4, 10),
		desc = "Někdo ji postavil přesně tam, kde je to nejhezčí. Na opěradle je vyryto: Zastav se."},
	{id = "bear", type = "landmark", name = "Dřevěný medvěd", radius = 1.6, aim = 1.0, solid = Vector3(1.2, 2.2, 1.2), offset = Vector2(4, 12),
		desc = "Vyřezávaný medvěd s miskou v tlapách. Děti mu do ní nosí šišky."},
	{id = "pumpkins", type = "landmark", name = "Dýňové pole", radius = 5.0, aim = 0.4, solid = Vector3.ZERO, offset = Vector2(6, 18),
		desc = "Oranžové koule mezi listy. Ta největší by vydala aspoň na tři koláče."},
	{id = "phone_booth", type = "landmark", name = "Telefonní budka", radius = 1.6, aim = 1.3, solid = Vector3(1.1, 2.6, 1.1), offset = Vector2(3, 8),
		desc = "Červená budka uprostřed ničeho. Když zazvoní, prý to volá krajina."},
	{id = "fairy_house", type = "landmark", name = "Domek pro skřítky", radius = 1.2, aim = 0.4, solid = Vector3.ZERO, offset = Vector2(4, 10),
		desc = "Maličký domek u kamene. Večer se v okýnku rozsvítí a nikdo neví, kdo tam bydlí."},
	{id = "picnic", type = "landmark", name = "Místo na piknik", radius = 2.4, aim = 0.7, solid = Vector3(1.8, 1.0, 1.6), offset = Vector2(8, 20),
		desc = "Stůl s kostkovaným ubrusem a košík. Někdo tu nechal i termosku – ještě je teplá."},
	{id = "pier", type = "lake", name = "Molo s loďkou", radius = 5.0, aim = 0.5, solid = Vector3.ZERO, offset = Vector2.ZERO,
		desc = "Dřevěné molo a uvázaná loďka. Voda tu šplouchá tišeji než jinde."},
	{id = "deer", type = "moment", name = "Srnky na pastvě", radius = 3.0, aim = 0.9, solid = Vector3.ZERO, offset = Vector2(14, 30),
		desc = "Zvedly hlavy, chvíli se dívaly a pak se zase pásly. Nikam nespěchají."},
	{id = "fox", type = "moment", name = "Liška", radius = 1.4, aim = 0.4, solid = Vector3.ZERO, offset = Vector2(8, 18),
		desc = "Zrzavý ocas mezi trávou. Prošla kolem, jako by tahle krajina patřila jí."},
	{id = "hare", type = "moment", name = "Zajíc", radius = 1.2, aim = 0.3, solid = Vector3.ZERO, offset = Vector2(6, 16),
		desc = "Sedí v trávě a hýbe ušima. Za chvíli bude pryč – stihl jsi ho."},
	{id = "balloon", type = "moment", name = "Horkovzdušný balón", radius = 9.0, aim = 0.0, solid = Vector3.ZERO, offset = Vector2(60, 120), range = 450.0,
		desc = "Pomalu pluje nad krajinou. Odtamtud musí být vidět všechno najednou."},
	{id = "birds", type = "moment", name = "Kroužící ptáci", radius = 10.0, aim = 0.0, solid = Vector3.ZERO, offset = Vector2(20, 50), range = 220.0,
		desc = "Hejno krouží nad loukou a hledá teplý vzduch. Jednou za čas jeden zakřičí."},
	{id = "wisp", type = "moment", name = "Bludička", radius = 1.5, aim = 1.2, solid = Vector3.ZERO, offset = Vector2(10, 24), night_only = true,
		desc = "Modré světýlko nad trávou, jen v noci. Kdo ho vyfotí, ten prý nikdy nezabloudí."},
]

## Kde se místo hodí nejlíp (biomy z world.biome_at, když svět biomy má).
## Druh, který tu není, se hodí kamkoli.
const BIOMES := {
	"windmill": ["field", "meadow"], "barn": ["field", "meadow"], "scarecrow": ["field"],
	"pumpkins": ["field", "meadow"], "beehives": ["meadow", "field"],
	"lookout": ["mountain", "meadow"], "ruin": ["mountain", "forest"], "cairns": ["mountain"],
	"stones": ["mountain", "meadow"], "fairy_house": ["forest"], "bear": ["forest"],
	"oak": ["meadow", "forest"], "swing": ["meadow", "lake"], "bench": ["mountain", "lake", "meadow"],
	"picnic": ["meadow", "lake", "forest"], "well": ["forest", "meadow"], "caravan": ["forest", "meadow"],
}

static var _by_id := {}


static func kind(id: String) -> Dictionary:
	if _by_id.is_empty():
		for k: Dictionary in KINDS:
			_by_id[k.id] = k
	return _by_id.get(id, {})


static func fits_biome(id: String, biome: String) -> bool:
	return not BIOMES.has(id) or (BIOMES[id] as Array).has(biome)


static func ids_of_type(t: String) -> Array[String]:
	var out: Array[String] = []
	for k: Dictionary in KINDS:
		if k.type == t:
			out.append(k.id)
	return out


# --- Stavba -------------------------------------------------------------------

## Postaví místo pod `root`. Vrací seznam animací pro správce míst:
## {n = uzel, t = "spin"/"bob"/"orbit"/"sway"/"graze"/"flicker"/"wander", ...}.
## `glow` je sdílený svítící materiál, který se v noci rozzáří.
static func build(id: String, root: Node3D, rng: RandomNumberGenerator, glow: StandardMaterial3D) -> Array:
	var anims := []
	match id:
		"windmill":
			var stone := Color("d9cdb4")
			MeshKit.cylinder(root, 2.0, 6.5, Vector3(0, 3.25, 0), stone, 1.4, 10)
			MeshKit.cylinder(root, 1.7, 2.0, Vector3(0, 7.4, 0), Color("8b4a3a"), 0.1, 10)
			_box(root, Vector3(0.9, 1.6, 0.1), Vector3(0, 0.8, 1.85), Color("6b4a35"))
			_box(root, Vector3(0.6, 0.6, 0.1), Vector3(0, 4.0, 1.55), Color("2f3a55"))
			var hub := Node3D.new()
			hub.position = Vector3(0, 6.3, 1.7)
			root.add_child(hub)
			MeshKit.sphere(hub, 0.3, Vector3.ZERO, Color("5a4030"))
			for i in 4:
				var arm := Node3D.new()
				arm.rotation.z = i * PI * 0.5
				hub.add_child(arm)
				_box(arm, Vector3(0.12, 5.0, 0.08), Vector3(0, 2.5, 0), Color("6b4a35"))
				_box(arm, Vector3(1.0, 4.0, 0.04), Vector3(0.55, 2.9, 0.06), Color("f2ead8"))
			anims.append({n = hub, t = "spin", speed = 0.5})
		"chapel":
			var white := Color("f4efe4")
			_box(root, Vector3(2.6, 2.6, 3.4), Vector3(0, 1.3, 0), white)
			_roof(root, 2.6, 3.8, Vector3(0, 2.6, 0), Color("6e5a8a"))
			_box(root, Vector3(0.9, 0.9, 0.9), Vector3(0, 3.9, 1.0), white)
			MeshKit.cylinder(root, 0.65, 1.2, Vector3(0, 4.95, 1.0), Color("6e5a8a"), 0.0, 8)
			_box(root, Vector3(0.06, 0.6, 0.06), Vector3(0, 5.8, 1.0), Color("e0b64a"))
			_box(root, Vector3(0.35, 0.06, 0.06), Vector3(0, 5.8, 1.0), Color("e0b64a"))
			_box(root, Vector3(1.0, 1.7, 0.1), Vector3(0, 0.85, 1.71), Color("7a4f35"))
			MeshKit.sphere(root, 0.25, Vector3(0, 3.95, 1.46), Color.WHITE, glow)
			_flowers(root, rng, Vector3(0, 0, 2.2), 1.2, 10)
		"wayside_cross":
			_box(root, Vector3(0.6, 0.3, 0.6), Vector3(0, 0.15, 0), Color("a8a39a"))
			_box(root, Vector3(0.32, 1.8, 0.32), Vector3(0, 1.2, 0), Color("c9c2b4"))
			_box(root, Vector3(0.5, 0.5, 0.4), Vector3(0, 2.3, 0), Color("c9c2b4"))
			_box(root, Vector3(0.2, 0.3, 0.05), Vector3(0, 2.3, 0.21), Color("3a4f8a"))
			_box(root, Vector3(0.06, 0.5, 0.06), Vector3(0, 2.8, 0), Color("4a4a52"))
			_box(root, Vector3(0.3, 0.06, 0.06), Vector3(0, 2.88, 0), Color("4a4a52"))
			_flowers(root, rng, Vector3(0, 0, 0.6), 0.6, 6)
		"lookout":
			var wood := Color("8a6446")
			for x in [-1.4, 1.4]:
				for z in [-1.4, 1.4]:
					var leg := _box(root, Vector3(0.2, 10.5, 0.2), Vector3(x * 0.85, 5.2, z * 0.85), wood)
					leg.rotation = Vector3(z * 0.04, 0, -x * 0.04)
			for y in [2.5, 5.0, 7.5]:
				_box(root, Vector3(2.6, 0.12, 0.12), Vector3(0, y, 1.1), wood.darkened(0.15))
				_box(root, Vector3(2.6, 0.12, 0.12), Vector3(0, y, -1.1), wood.darkened(0.15))
				_box(root, Vector3(0.12, 0.12, 2.6), Vector3(1.1, y, 0), wood.darkened(0.15))
				_box(root, Vector3(0.12, 0.12, 2.6), Vector3(-1.1, y, 0), wood.darkened(0.15))
			_box(root, Vector3(3.2, 0.2, 3.2), Vector3(0, 10.4, 0), wood)
			_box(root, Vector3(3.2, 0.9, 0.08), Vector3(0, 10.9, 1.6), wood.lightened(0.1))
			_box(root, Vector3(3.2, 0.9, 0.08), Vector3(0, 10.9, -1.6), wood.lightened(0.1))
			_box(root, Vector3(0.08, 0.9, 3.2), Vector3(1.6, 10.9, 0), wood.lightened(0.1))
			_box(root, Vector3(0.08, 0.9, 3.2), Vector3(-1.6, 10.9, 0), wood.lightened(0.1))
			MeshKit.cylinder(root, 2.4, 1.6, Vector3(0, 12.6, 0), Color("4f6b4a"), 0.0, 4).rotation.y = PI / 4.0
			_box(root, Vector3(0.6, 0.04, 0.4), Vector3(0, 13.6, 0), Color("d94f4f")).position.x = 0.3
		"oak":
			MeshKit.cylinder(root, 0.9, 5.0, Vector3(0, 2.5, 0), Color("6b4f3a"), 0.6, 8)
			var branch := _box(root, Vector3(0.4, 3.0, 0.4), Vector3(1.2, 4.6, 0), Color("6b4f3a"))
			branch.rotation.z = -0.8
			var greens := [Color("4f8a45"), Color("5e9a4e"), Color("6fae5a")]
			for i in 9:
				var a := i * TAU / 9.0 + rng.randf() * 0.4
				var r := 2.2 + rng.randf() * 1.6
				MeshKit.sphere(root, 2.2 + rng.randf() * 1.0,
						Vector3(cos(a) * r, 6.6 + rng.randf() * 1.8, sin(a) * r), greens[i % 3])
			MeshKit.sphere(root, 3.0, Vector3(0, 8.4, 0), greens[2])
			_flowers(root, rng, Vector3.ZERO, 4.0, 14)
		"stones":
			for i in 7:
				var a := i * TAU / 7.0
				var h := 1.6 + rng.randf() * 1.2
				var s := _box(root, Vector3(0.9, h, 0.55), Vector3(cos(a) * 4.0, h * 0.45, sin(a) * 4.0), Color("9ea3a8").lerp(Color("b9b29e"), rng.randf()))
				s.rotation = Vector3(rng.randf_range(-0.08, 0.08), -a, rng.randf_range(-0.08, 0.08))
			_box(root, Vector3(1.4, 0.4, 0.9), Vector3(0, 0.2, 0), Color("8f948f"))
			MeshKit.sphere(root, 0.12, Vector3(0, 0.55, 0), Color.WHITE, glow)
		"ruin":
			var stone := Color("a9a294")
			MeshKit.cylinder(root, 2.4, 4.0, Vector3(0, 2.0, 0), stone, 2.2, 10)
			for i in 6:
				var a := i * TAU / 6.0
				_box(root, Vector3(0.9, 0.8 + rng.randf() * 1.6, 0.9), Vector3(cos(a) * 2.0, 4.4, sin(a) * 2.0), stone)
			_box(root, Vector3(1.0, 2.0, 0.3), Vector3(0, 1.0, 2.25), Color("2b2f3a"))
			for i in 5:
				var p := Vector3(rng.randf_range(-4, 4), 0.2, rng.randf_range(-4, 4))
				_box(root, Vector3(0.7, 0.4, 0.6), p, stone.darkened(0.1)).rotation.y = rng.randf() * PI
			for i in 6:
				var a := rng.randf() * TAU
				MeshKit.sphere(root, 0.6 + rng.randf() * 0.4, Vector3(cos(a) * 2.3, 1.0 + rng.randf() * 3.0, sin(a) * 2.3), Color("5e8a4a"))
		"barn":
			var red := Color("b54a3c")
			_box(root, Vector3(6.0, 3.6, 4.4), Vector3(0, 1.8, 0), red)
			_roof(root, 6.6, 4.8, Vector3(0, 3.6, 0), Color("4f4f5a"), red)
			_box(root, Vector3(2.4, 2.8, 0.1), Vector3(0, 1.4, 2.22), Color("8e3a30"))
			_box(root, Vector3(2.5, 0.12, 0.14), Vector3(0, 1.4, 2.29), Color("f4efe4")).rotation.z = 0.86
			_box(root, Vector3(2.5, 0.12, 0.14), Vector3(0, 1.4, 2.29), Color("f4efe4")).rotation.z = -0.86
			_box(root, Vector3(0.9, 0.7, 0.1), Vector3(0, 4.3, 2.22), Color("f4efe4"))
			for i in 4:
				var bale := MeshKit.cylinder(root, 0.55, 1.0, Vector3(-3.6 + (i % 2) * 1.1, 0.55 + (i / 2) * 1.0, 3.2), Color("e2c46a"), -1.0, 12)
				bale.rotation.z = PI * 0.5
		"beehives":
			var cols := [Color("f2c14e"), Color("7fb3d5"), Color("e88a6a"), Color("9ccf8a"), Color("f4efe4")]
			for i in 5:
				var hive := Node3D.new()
				hive.position = Vector3(-2.4 + i * 1.2, 0, rng.randf_range(-0.2, 0.2))
				root.add_child(hive)
				_box(hive, Vector3(0.12, 0.4, 0.12), Vector3(0, 0.2, 0), Color("6b4a35"))
				_box(hive, Vector3(0.7, 0.75, 0.6), Vector3(0, 0.78, 0), cols[i])
				_box(hive, Vector3(0.8, 0.08, 0.7), Vector3(0, 1.2, 0), Color("6b5a4a"))
				_box(hive, Vector3(0.3, 0.06, 0.05), Vector3(0, 0.5, 0.31), Color("2a2a30"))
			_flowers(root, rng, Vector3(0, 0, 1.5), 3.0, 16)
		"well":
			MeshKit.cylinder(root, 0.8, 0.8, Vector3(0, 0.4, 0), Color("a9a294"), -1.0, 10)
			MeshKit.cylinder(root, 0.62, 0.05, Vector3(0, 0.78, 0), Color("3a6fa0"), -1.0, 10)
			for x in [-0.75, 0.75]:
				_box(root, Vector3(0.12, 1.8, 0.12), Vector3(x, 1.3, 0), Color("7a5a40"))
			_box(root, Vector3(1.7, 0.1, 0.1), Vector3(0, 1.9, 0), Color("7a5a40"))
			_roof(root, 1.9, 1.6, Vector3(0, 2.15, 0), Color("b5533c"))
			MeshKit.cylinder(root, 0.12, 0.2, Vector3(0.3, 1.6, 0), Color("c7ccd6"))
		"scarecrow":
			# Malé pole s řádky
			for i in 5:
				_box(root, Vector3(5.5, 0.12, 0.35), Vector3(0, 0.06, -2.0 + i * 1.0), Color("8a6a45"))
				for j in 6:
					MeshKit.sphere(root, 0.22, Vector3(-2.4 + j * 0.95, 0.2, -2.0 + i * 1.0), Color("6fae5a"))
			_box(root, Vector3(0.1, 2.3, 0.1), Vector3(0, 1.15, 0.5), Color("7a5a40"))
			_box(root, Vector3(1.6, 0.1, 0.1), Vector3(0, 1.7, 0.5), Color("7a5a40"))
			_box(root, Vector3(0.6, 0.7, 0.3), Vector3(0, 1.55, 0.5), Color("c75c5c"))
			_box(root, Vector3(0.62, 0.12, 0.32), Vector3(0, 1.35, 0.5), Color("3a5a8a"))
			MeshKit.sphere(root, 0.24, Vector3(0, 2.15, 0.5), Color("e2c46a"))
			MeshKit.cylinder(root, 0.42, 0.05, Vector3(0, 2.32, 0.5), Color("7a5a35"))
			MeshKit.cylinder(root, 0.2, 0.25, Vector3(0, 2.45, 0.5), Color("7a5a35"), 0.17)
			var crow := MeshKit.sphere(root, 0.12, Vector3(0.75, 1.82, 0.5), Color("2a2a35"))
			anims.append({n = crow, t = "bob", amp = 0.03, speed = 3.0})
		"bus_stop":
			_box(root, Vector3(2.8, 0.1, 1.2), Vector3(0, 2.4, 0), Color("4f7fc2"))
			_box(root, Vector3(2.8, 2.35, 0.06), Vector3(0, 1.2, -0.55), Color(0.8, 0.9, 1.0))
			for x in [-1.35, 1.35]:
				_box(root, Vector3(0.08, 2.4, 0.08), Vector3(x, 1.2, 0.5), Color("3b3f52"))
				_box(root, Vector3(0.08, 2.4, 0.08), Vector3(x, 1.2, -0.5), Color("3b3f52"))
			_box(root, Vector3(2.2, 0.08, 0.4), Vector3(0, 0.5, -0.3), Color("8a6446"))
			_box(root, Vector3(0.06, 2.6, 0.06), Vector3(1.8, 1.3, 0.5), Color("8a8f9a"))
			MeshKit.cylinder(root, 0.25, 0.04, Vector3(1.8, 2.5, 0.5), Color("e0b64a")).rotation.x = PI * 0.5
			_box(root, Vector3(0.5, 0.6, 0.02), Vector3(-0.8, 1.6, -0.5), Color("f4efe4"))
		"caravan":
			_box(root, Vector3(2.2, 2.0, 4.4), Vector3(0, 1.4, 0), Color("e9dcc0"))
			_box(root, Vector3(2.22, 0.5, 4.42), Vector3(0, 0.9, 0), Color("6aa0a8"))
			MeshKit.cylinder(root, 1.1, 4.4, Vector3(0, 2.4, 0), Color("e9dcc0"), -1.0, 12).rotation.x = PI * 0.5
			_box(root, Vector3(0.05, 0.6, 0.9), Vector3(1.12, 1.8, 0.6), Color("ffd59a"), glow)
			_box(root, Vector3(0.05, 1.5, 0.7), Vector3(1.12, 1.25, -1.0), Color("7a5a40"))
			for z in [-1.4, 1.4]:
				MeshKit.cylinder(root, 0.4, 0.2, Vector3(1.05, 0.4, z * 0.6), Color("2a2a30")).rotation.z = PI * 0.5
			# Šňůra se žárovičkami
			for i in 8:
				var t := i / 7.0
				var p := Vector3(1.2 + t * 3.0, 2.6 - sin(t * PI) * 0.5, 2.0 - t * 1.0)
				MeshKit.sphere(root, 0.08, p, Color.WHITE, glow)
			_box(root, Vector3(0.12, 2.8, 0.12), Vector3(4.2, 1.4, 1.0), Color("7a5a40"))
			MeshKit.cylinder(root, 0.35, 0.15, Vector3(2.8, 0.08, 2.4), Color("6b6f7a"))
		"swing":
			MeshKit.cylinder(root, 0.4, 4.5, Vector3(0, 2.25, 0), Color("6b4f3a"), 0.3, 8)
			var limb := _box(root, Vector3(3.2, 0.25, 0.25), Vector3(1.4, 3.8, 0), Color("6b4f3a"))
			limb.rotation.z = 0.08
			for i in 6:
				MeshKit.sphere(root, 1.6 + rng.randf() * 0.6, Vector3(rng.randf_range(-1.5, 2.5), 5.0 + rng.randf() * 1.0, rng.randf_range(-1.2, 1.2)), Color("5e9a4e"))
			var pivot := Node3D.new()
			pivot.position = Vector3(2.0, 3.75, 0)
			root.add_child(pivot)
			for z in [-0.3, 0.3]:
				_box(pivot, Vector3(0.03, 2.6, 0.03), Vector3(0, -1.3, z), Color("d9cdb4"))
			_box(pivot, Vector3(0.35, 0.06, 0.75), Vector3(0, -2.6, 0), Color("8a6446"))
			anims.append({n = pivot, t = "sway", amp = 0.22, speed = 1.1})
		"cairns":
			for c in 4:
				var base := Vector3(rng.randf_range(-1.6, 1.6), 0, rng.randf_range(-1.2, 1.2))
				var y := 0.0
				for i in 3 + rng.randi() % 4:
					var w := 0.5 - i * 0.06
					var s := _box(root, Vector3(w, 0.14, w * 0.8), base + Vector3(0, y + 0.07, 0), Color("a9a294").lerp(Color("d9d2c2"), rng.randf()))
					s.rotation.y = rng.randf() * PI
					y += 0.14
		"old_car":
			var rust := Color("b07a5a")
			_box(root, Vector3(1.7, 0.55, 3.6), Vector3(0, 0.55, 0), rust)
			_box(root, Vector3(1.5, 0.5, 1.8), Vector3(0, 1.07, -0.3), rust.darkened(0.1))
			_box(root, Vector3(1.4, 0.38, 0.05), Vector3(0, 1.08, 0.61), Color("3a4a4a"))
			for x in [-0.85, 0.85]:
				for z in [-1.2, 1.2]:
					MeshKit.cylinder(root, 0.32, 0.22, Vector3(x, 0.25, z), Color("3a3530")).rotation.z = PI * 0.5
			for i in 7:
				MeshKit.sphere(root, 0.35 + rng.randf() * 0.3, Vector3(rng.randf_range(-0.9, 0.9), 0.4 + rng.randf() * 0.9, rng.randf_range(-1.8, 1.8)), Color("5e9a4e").lerp(Color("88b860"), rng.randf()))
			_flowers(root, rng, Vector3.ZERO, 2.4, 10)
		"bench":
			var wood := Color("8a6446")
			_box(root, Vector3(1.7, 0.07, 0.45), Vector3(0, 0.46, 0), wood)
			_box(root, Vector3(1.7, 0.4, 0.06), Vector3(0, 0.75, -0.21), wood)
			for x in [-0.75, 0.75]:
				_box(root, Vector3(0.07, 0.46, 0.42), Vector3(x, 0.23, 0), Color("3b3f52"))
			# Lavička se dívá od silnice do krajiny.
			root.rotation.y = PI
			_flowers(root, rng, Vector3(0, 0, 0.6), 1.0, 8)
		"bear":
			var wood := Color("9a6b45")
			MeshKit.cylinder(root, 0.45, 0.3, Vector3(0, 0.15, 0), wood.darkened(0.2))
			MeshKit.cylinder(root, 0.38, 1.1, Vector3(0, 0.85, 0), wood, 0.3)
			MeshKit.sphere(root, 0.3, Vector3(0, 1.6, 0.05), wood)
			MeshKit.sphere(root, 0.12, Vector3(0, 1.55, 0.3), wood.lightened(0.15))
			for x in [-0.2, 0.2]:
				MeshKit.sphere(root, 0.09, Vector3(x, 1.85, 0), wood)
				MeshKit.sphere(root, 0.03, Vector3(x * 0.6, 1.66, 0.3), Color("2a2a30"))
			MeshKit.cylinder(root, 0.22, 0.08, Vector3(0, 1.0, 0.38), Color("c7a070"), 0.26)
			for i in 3:
				MeshKit.sphere(root, 0.05, Vector3(-0.08 + i * 0.08, 1.06, 0.38), Color("6b4a35"))
		"pumpkins":
			for i in 14:
				var p := Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-3, 3))
				var r := 0.18 + rng.randf() * 0.25
				if i == 0:
					r = 0.6
					p = Vector3(0, 0, 1.0)
				var pk := MeshKit.sphere(root, r, p + Vector3(0, r * 0.8, 0), Color("e8873a"))
				pk.scale = Vector3(1.15, 0.85, 1.15)
				_box(root, Vector3(0.05, 0.12, 0.05), p + Vector3(0, r * 1.6, 0), Color("5a7a35"))
				MeshKit.sphere(root, r * 0.9, p + Vector3(r, 0.1, r * 0.5), Color("5e9a4e")).scale = Vector3(1, 0.3, 1)
		"phone_booth":
			_box(root, Vector3(1.0, 2.4, 1.0), Vector3(0, 1.2, 0), Color("c8423a"))
			_box(root, Vector3(0.8, 1.6, 0.05), Vector3(0, 1.2, 0.5), Color(0.8, 0.9, 1.0))
			_box(root, Vector3(0.7, 0.18, 0.05), Vector3(0, 2.22, 0.51), Color("f4efe4"), glow)
			_box(root, Vector3(1.1, 0.12, 1.1), Vector3(0, 2.46, 0), Color("a8352e"))
			_box(root, Vector3(0.25, 0.35, 0.15), Vector3(0, 1.4, -0.38), Color("2a2a30"))
		"fairy_house":
			MeshKit.sphere(root, 0.7, Vector3(-0.6, 0.3, -0.3), Color("8f948f")).scale = Vector3(1.3, 0.8, 1)
			MeshKit.cylinder(root, 0.3, 0.55, Vector3(0.3, 0.28, 0), Color("f4e4c0"), 0.27)
			MeshKit.cylinder(root, 0.42, 0.4, Vector3(0.3, 0.75, 0), Color("c75c5c"), 0.0)
			for i in 4:
				MeshKit.sphere(root, 0.04, Vector3(0.3 + cos(i * 1.6) * 0.25, 0.68, sin(i * 1.6) * 0.25), Color.WHITE)
			_box(root, Vector3(0.12, 0.2, 0.02), Vector3(0.3, 0.1, 0.3), Color("7a4f35"))
			MeshKit.sphere(root, 0.06, Vector3(0.42, 0.36, 0.27), Color.WHITE, glow)
			for i in 5:
				var m := MeshKit.cylinder(root, 0.03, 0.12, Vector3(rng.randf_range(-1, 1), 0.06, rng.randf_range(0.2, 0.9)), Color("f4efe4"))
				MeshKit.sphere(m, 0.07, Vector3(0, 0.07, 0), Color("e88a6a")).scale = Vector3(1, 0.5, 1)
		"picnic":
			var wood := Color("9a6b45")
			_box(root, Vector3(1.6, 0.07, 0.8), Vector3(0, 0.75, 0), wood)
			_box(root, Vector3(1.4, 0.02, 0.7), Vector3(0, 0.79, 0), Color("e46a6a"))
			for x in [-0.6, 0.6]:
				_box(root, Vector3(0.08, 0.75, 0.7), Vector3(x, 0.37, 0), wood.darkened(0.15))
			for z in [-0.7, 0.7]:
				_box(root, Vector3(1.6, 0.06, 0.3), Vector3(0, 0.45, z), wood)
			_box(root, Vector3(0.35, 0.22, 0.25), Vector3(0.3, 0.92, 0), Color("c7a070"))
			MeshKit.cylinder(root, 0.06, 0.28, Vector3(-0.3, 0.94, 0.1), Color("4f7fc2"))
			MeshKit.cylinder(root, 0.07, 0.02, Vector3(-0.1, 0.81, -0.15), Color("f4efe4"))
		"pier":
			var wood := Color("8a6446")
			_box(root, Vector3(1.8, 0.12, 9.0), Vector3(0, 0.35, -4.5), wood)
			for i in 5:
				for x in [-0.85, 0.85]:
					_box(root, Vector3(0.18, 1.8, 0.18), Vector3(x, -0.4, -i * 2.2 - 0.3), wood.darkened(0.25))
			var boat := Node3D.new()
			boat.position = Vector3(1.9, -0.05, -6.5)
			root.add_child(boat)
			_box(boat, Vector3(1.1, 0.35, 2.8), Vector3(0, 0, 0), Color("f4efe4"))
			_box(boat, Vector3(1.0, 0.1, 2.6), Vector3(0, 0.16, 0), Color("4f7fc2"))
			_box(boat, Vector3(1.0, 0.06, 0.25), Vector3(0, 0.22, 0.2), wood)
			anims.append({n = boat, t = "bob", amp = 0.05, speed = 1.2})
			MeshKit.cylinder(root, 0.12, 0.6, Vector3(0.8, 0.7, -8.8), Color("3b3f52"))
			MeshKit.sphere(root, 0.14, Vector3(0.8, 1.05, -8.8), Color.WHITE, glow)
		"deer":
			for i in 2 + rng.randi() % 2:
				var deer := _deer(root, Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-2, 2)), rng)
				anims.append({n = deer.get_child(deer.get_child_count() - 1), t = "graze", speed = 0.6 + rng.randf() * 0.5, phase = rng.randf() * TAU})
		"fox":
			var fox := Node3D.new()
			root.add_child(fox)
			var orange := Color("e07a3a")
			_box(fox, Vector3(0.28, 0.25, 0.7), Vector3(0, 0.38, 0), orange)
			for x in [-0.1, 0.1]:
				for z in [-0.25, 0.25]:
					_box(fox, Vector3(0.06, 0.28, 0.06), Vector3(x, 0.14, z), Color("3a2a25"))
			var head := Node3D.new()
			head.position = Vector3(0, 0.55, 0.4)
			fox.add_child(head)
			_box(head, Vector3(0.24, 0.2, 0.22), Vector3.ZERO, orange)
			_box(head, Vector3(0.1, 0.09, 0.16), Vector3(0, -0.04, 0.17), Color("f4efe4"))
			for x in [-0.07, 0.07]:
				MeshKit.cylinder(head, 0.05, 0.12, Vector3(x, 0.15, 0), orange, 0.0, 4)
			var tail := _box(fox, Vector3(0.14, 0.14, 0.55), Vector3(0, 0.45, -0.55), orange)
			tail.rotation.x = 0.5
			MeshKit.sphere(tail, 0.08, Vector3(0, 0, -0.3), Color("f4efe4"))
			anims.append({n = fox, t = "wander", speed = 0.9, range = 6.0})
		"hare":
			var hare := Node3D.new()
			root.add_child(hare)
			var fur := Color("a08a70")
			MeshKit.sphere(hare, 0.2, Vector3(0, 0.2, 0), fur).scale = Vector3(1, 0.9, 1.3)
			MeshKit.sphere(hare, 0.12, Vector3(0, 0.36, 0.2), fur)
			for x in [-0.04, 0.04]:
				_box(hare, Vector3(0.04, 0.22, 0.03), Vector3(x, 0.55, 0.18), fur).rotation.x = -0.2
			MeshKit.sphere(hare, 0.06, Vector3(0, 0.22, -0.26), Color("f4efe4"))
			anims.append({n = hare, t = "hop", speed = 2.5})
		"balloon":
			var b := Node3D.new()
			b.position = Vector3(0, 55.0 + rng.randf() * 25.0, 0)
			root.add_child(b)
			var cols := [Color("e46a6a"), Color("f2c14e"), Color("7fb3d5"), Color("9ccf8a")]
			var c1: Color = cols[rng.randi() % 4]
			var c2: Color = cols[(rng.randi() % 3 + 1 + cols.find(c1)) % 4]
			MeshKit.sphere(b, 4.2, Vector3(0, 0, 0), c1).scale = Vector3(1, 1.15, 1)
			for i in 6:
				var stripe := MeshKit.sphere(b, 4.25, Vector3.ZERO, c2)
				stripe.scale = Vector3(0.18, 1.16, 1.0)
				stripe.rotation.y = i * PI / 6.0
			MeshKit.cylinder(b, 1.0, 1.5, Vector3(0, -4.8, 0), c1, 2.0)
			_box(b, Vector3(1.2, 1.0, 1.2), Vector3(0, -7.6, 0), Color("8a6446"))
			for x in [-0.5, 0.5]:
				for z in [-0.5, 0.5]:
					_box(b, Vector3(0.03, 2.2, 0.03), Vector3(x, -6.2, z), Color("4a3a30"))
			MeshKit.sphere(b, 0.3, Vector3(0, -6.0, 0), Color("ffb347"), glow)
			anims.append({n = b, t = "bob", amp = 1.2, speed = 0.25})
			anims.append({n = root, t = "drift", speed = 1.2})
		"birds":
			var flock := Node3D.new()
			flock.position = Vector3(0, 22.0 + rng.randf() * 10.0, 0)
			root.add_child(flock)
			for i in 9:
				var bird := Node3D.new()
				var a := i * TAU / 9.0
				var r := 6.0 + rng.randf() * 5.0
				bird.position = Vector3(cos(a) * r, rng.randf_range(-2, 2), sin(a) * r)
				bird.rotation.y = -a
				flock.add_child(bird)
				_box(bird, Vector3(0.12, 0.1, 0.5), Vector3.ZERO, Color("f4efe4"))
				for s in [-1.0, 1.0]:
					_box(bird, Vector3(0.9, 0.03, 0.22), Vector3(s * 0.45, 0.05, 0), Color("2a2a35")).rotation.z = s * 0.25
			anims.append({n = flock, t = "orbit", speed = 0.25})
		"wisp":
			var w := Node3D.new()
			w.position = Vector3(0, 1.2, 0)
			root.add_child(w)
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("8fd4ff")
			m.emission_enabled = true
			m.emission = Color("8fd4ff")
			m.emission_energy_multiplier = 4.0
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			MeshKit.sphere(w, 0.18, Vector3.ZERO, Color.WHITE, m)
			var halo := StandardMaterial3D.new()
			halo.albedo_color = Color(0.55, 0.85, 1.0, 0.25)
			halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			MeshKit.sphere(w, 0.5, Vector3.ZERO, Color.WHITE, halo)
			var light := OmniLight3D.new()
			light.light_color = Color("8fd4ff")
			light.omni_range = 6.0
			light.light_energy = 1.5
			w.add_child(light)
			anims.append({n = w, t = "wisp", speed = 0.6})
	return anims


static func _box(parent: Node, size: Vector3, pos: Vector3, color: Color,
		material: Material = null) -> MeshInstance3D:
	return MeshKit.box(parent, size, pos, color, material)


## Sedlová střecha ze dvou desek, hřeben po ose Z, štíty vpředu a vzadu.
static func _roof(parent: Node, width: float, length: float, base: Vector3, color: Color,
		gable_color := Color("f4efe4")) -> void:
	var pitch := deg_to_rad(35.0)
	var half := width * 0.5
	var slab_len := half / cos(pitch) + 0.25
	for side in [-1.0, 1.0]:
		var slab := MeshKit.box(parent, Vector3(slab_len, 0.14, length), Vector3.ZERO, color)
		slab.position = base + Vector3(side * half * 0.5, half * 0.5 * tan(pitch) + 0.05, 0)
		slab.rotation.z = -side * pitch
	var tip := half * tan(pitch)
	for z in [-length * 0.5 + 0.08, length * 0.5 - 0.08]:
		var poly := CSGPolygon3D.new()
		poly.polygon = PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(0, tip)])
		poly.depth = 0.1
		poly.position = base + Vector3(0, 0, z + 0.05)
		poly.material = MeshKit.mat(gable_color)
		parent.add_child(poly)


static func _flowers(parent: Node, rng: RandomNumberGenerator, center: Vector3, spread: float, count: int) -> void:
	var cols := [Color("f2a7c3"), Color("ffe066"), Color("b9a4f0"), Color("ffffff"), Color("ff8a7a")]
	for i in count:
		var p := center + Vector3(rng.randf_range(-spread, spread), 0, rng.randf_range(-spread, spread))
		MeshKit.sphere(parent, 0.07, p + Vector3(0, 0.18, 0), cols[rng.randi() % cols.size()])


static func _deer(parent: Node, pos: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var d := Node3D.new()
	d.position = pos
	d.rotation.y = rng.randf() * TAU
	parent.add_child(d)
	var fur := Color("b07a50")
	_box(d, Vector3(0.4, 0.45, 1.0), Vector3(0, 0.95, 0), fur)
	MeshKit.sphere(d, 0.12, Vector3(0, 1.05, -0.5), Color("f4efe4"))
	for x in [-0.14, 0.14]:
		for z in [-0.38, 0.38]:
			_box(d, Vector3(0.07, 0.75, 0.07), Vector3(x, 0.37, z), fur.darkened(0.25))
	var neck := Node3D.new()
	neck.position = Vector3(0, 1.1, 0.45)
	d.add_child(neck)
	var n := _box(neck, Vector3(0.18, 0.55, 0.18), Vector3(0, 0.25, 0.08), fur)
	n.rotation.x = 0.35
	_box(neck, Vector3(0.2, 0.2, 0.36), Vector3(0, 0.55, 0.25), fur)
	MeshKit.sphere(neck, 0.04, Vector3(0, 0.55, 0.45), Color("2a2a30"))
	for x in [-0.1, 0.1]:
		_box(neck, Vector3(0.05, 0.16, 0.1), Vector3(x, 0.72, 0.15), fur).rotation.z = x * 3.0
	return d
