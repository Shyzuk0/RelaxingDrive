# Objevování: foťák, cestovní deník, místa k objevení

Všechno startuje z uzlu **Discovery** v `scenes/main.tscn` (`scripts/discovery/discovery.gd`).
Do auta, domu ani HUD se nesahá – foťák a deník se do nich přidají z kódu.

## Jak to hraje
1. Na stole v domě (u lampy) leží **starý foťák** – sebereš ho klávesou E.
2. Na **sedadle spolujezdce** v autě leží **cestovní deník** – v autě ho vezmeš klávesou **B**
   (nebo E, když se na něj díváš z kabiny).
3. Podél silnice je přes 50 **stálých míst** (mlýn, kaple, rozhledna, studánka, dýňové pole…).
   Při jízdě se kus před tebou navíc generují **momenty** – srnky, liška, zajíc,
   horkovzdušný balón, kroužící ptáci, v noci bludička. Každé kolo je jiné.
4. Když se k novému místu přiblížíš, hra tě jemně upozorní.
5. **Drž pravé tlačítko myši** = hledáček (kolečko = zoom), **levé tlačítko** = vyfotit.
   Když je místo v rámečku (rohy zezlátnou a nahoře je jeho jméno), fotka se uloží
   do deníku k němu. Jinak jako volný snímek do alba.
   Místo se uzná jen když na něj míříš středovým křížkem, je blízko (do ~90 m, se zoomem dál)
   a v záběru je dost velké – věc daleko v pozadí se nepočítá. Ladí se konstantami
   `MIN_SCREEN_RADIUS` a `CENTER_TOLERANCE_*` v `photo_camera.gd`.
6. **B** otevře deník (hra se pozastaví), **A/D** nebo šipky listují, **B/Esc** zavře.

## Soubory (`scripts/discovery/`)
- `discovery.gd` – stav (máš foťák/deník, fotky, den cesty), ukládání, klávesy, sebrání věcí.
- `poi_catalog.gd` – **katalog míst**: jméno, popis do deníku, model z tvarů, biomy.
- `poi_manager.gd` – rozmístění podél silnice, stavění/bourání podle vzdálenosti, momenty, animace.
- `photo_camera.gd` – hledáček, zoom, co je v záběru, snímek přes SubViewport (bez HUD).
- `journal_ui.gd` – kniha.
- `pickup_item.gd` – foťák a deník jako věci ke sebrání.
- `sfx.gd` – generované zvuky (spoušť, stránka, cinknutí).

## Ukládání
`user://discovery/journal.json` + `photo_XXXX.png`. Na Windows je `user://` v
`%APPDATA%\Godot\app_userdata\Relaxing Drive\`. Smazáním složky `discovery` začneš od nuly.

## Nové místo
Přidej záznam do `KINDS` v `poi_catalog.gd` (id, type, name, desc, radius, aim, solid, offset)
a větev do `build()`. Samo se začne generovat a objeví se v seznamu v deníku.
Volitelně ho přidej do `BIOMES`, ať se staví jen tam, kam se hodí.

## Napojení na ostatní části
- Svět: potřebuje `road_points`, `road_right()`, `road_width`, `height_at()`, `is_near_house()`,
  `is_in_lake()`, `lake_center`. Když má `biome_at()`, místa se řídí biomy.
- Auto: deník se dá na `Marker3D "PassengerSeat"`, když ho auto má.
- LMB je v autě řadicí páka – foťák si ho bere jen během míření (v `_input`).
- Rádio: když existuje signál `GameEvents.cassette_found(id, title)`, kazety se zapisují do deníku.
